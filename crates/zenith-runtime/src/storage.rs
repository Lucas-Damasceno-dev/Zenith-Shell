//! Persistent State Storage Engine for Zenith Shell.
//!
//! Modelo de duas camadas (fonte única de verdade por camada):
//! - `config.json` (declarativo, versionado): padrões e configuração do usuário. O engine só o
//!   escreve em `sync_to_config()` explícito, que promove os overrides para o arquivo.
//! - `storage.json` (`$XDG_STATE_HOME/zenith`): apenas os overrides feitos em runtime
//!   (`Zenith.Storage.set`), como árvore aninhada `{ "version": 2, "overrides": { ... } }`.
//!
//! O cache em memória é sempre `flatten(config ⊕ overrides)`: cada caminho pontuado
//! (`bar.geometry.height`) e cada objeto ancestral (`bar`, `bar.geometry`) ficam coerentes.
//! Chaves efêmeras (busca, índice selecionado, idle) vivem só em memória.

use std::collections::HashMap;
use std::fs::{self, File};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::mpsc::{channel, RecvTimeoutError, Sender};
use std::sync::{Arc, PoisonError, RwLock};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

use mlua::prelude::*;
use serde_json::{Map as JsonMap, Value as JsonValue};
use tracing::{error, info, warn};

/// Versão do formato de `storage.json`. O formato v1 (snapshot achatado do cache inteiro)
/// sobrescrevia o `config.json` a cada boot e é descartado com backup na migração.
const STORAGE_VERSION: u64 = 2;

/// Seção de estado de UI (aba ativa, categoria selecionada): persiste em `storage.json`,
/// mas nunca é promovida ao `config.json` versionado.
const STATE_ONLY_SECTION: &str = "ui";

enum StorageMsg {
    Dirty,
    Flush(Sender<()>),
    Shutdown,
}

type JsonTree = JsonMap<String, JsonValue>;

/// Engine de persistência chave-valor: `config.json` (declarativo) + overrides (`storage.json`).
pub struct StorageEngine {
    file_path: PathBuf,
    config_path: Option<PathBuf>,
    config_root: Arc<RwLock<JsonTree>>,
    overrides: Arc<RwLock<JsonTree>>,
    cache: Arc<RwLock<HashMap<String, JsonValue>>>,
    ephemeral: Arc<RwLock<HashMap<String, JsonValue>>>,
    tx: Sender<StorageMsg>,
    worker: Option<JoinHandle<()>>,
}

fn split_path(key: &str) -> Vec<&str> {
    key.split('.').filter(|p| !p.is_empty()).collect()
}

/// Valor no caminho (None se algum trecho não existir ou não for objeto)
fn tree_get<'a>(map: &'a JsonTree, parts: &[&str]) -> Option<&'a JsonValue> {
    let (last, init) = parts.split_last()?;
    let mut cur = map;
    for p in init {
        cur = cur.get(*p)?.as_object()?;
    }
    cur.get(*last)
}

/// Nome de perfil seguro para arquivo: letras/dígitos (unicode), espaço, `-` e `_`, até 40 caracteres
pub fn valid_profile_name(name: &str) -> bool {
    let n = name.trim();
    !n.is_empty() && n.chars().count() <= 40 && n.chars().all(|c| c.is_alphanumeric() || c == '-' || c == '_' || c == ' ')
}

/// Insere `val` no caminho; objeto sobre objeto faz merge profundo (mesma semântica do cache).
fn tree_set(map: &mut JsonTree, parts: &[&str], val: JsonValue) {
    match parts {
        [] => {}
        [last] => match (map.get_mut(*last), val) {
            (Some(JsonValue::Object(dst)), JsonValue::Object(src)) => deep_merge(dst, &src),
            (_, val) => {
                map.insert((*last).to_string(), val);
            }
        },
        [head, rest @ ..] => {
            let entry = map
                .entry((*head).to_string())
                .or_insert_with(|| JsonValue::Object(JsonMap::new()));
            if !entry.is_object() {
                *entry = JsonValue::Object(JsonMap::new());
            }
            if let JsonValue::Object(sub) = entry {
                tree_set(sub, rest, val);
            }
        }
    }
}

/// Remove o caminho e poda ancestrais que ficaram vazios. Retorna se algo foi removido.
fn tree_remove(map: &mut JsonTree, parts: &[&str]) -> bool {
    match parts {
        [] => false,
        [last] => map.remove(*last).is_some(),
        [head, rest @ ..] => {
            let Some(JsonValue::Object(sub)) = map.get_mut(*head) else {
                return false;
            };
            let removed = tree_remove(sub, rest);
            if removed && sub.is_empty() {
                map.remove(*head);
            }
            removed
        }
    }
}

fn deep_merge(dst: &mut JsonTree, src: &JsonTree) {
    for (k, v) in src {
        match (dst.get_mut(k), v) {
            (Some(JsonValue::Object(d)), JsonValue::Object(s)) => deep_merge(d, s),
            _ => {
                dst.insert(k.clone(), v.clone());
            }
        }
    }
}

/// Remove dos overrides tudo que já é igual ao `config.json` no mesmo caminho (objetos que ficam
/// vazios somem). Override redundante contava como "alteração pendente" sem mudar nada — ex.: aplicar
/// um formato grava o objeto `bar.geometry` inteiro. Retorna se algo foi podado.
fn prune_matching(ovr: &mut JsonTree, cfg: &JsonTree) -> bool {
    let mut changed = false;
    ovr.retain(|k, v| {
        let Some(c) = cfg.get(k) else {
            return true;
        };
        let keep = match (&mut *v, c) {
            (JsonValue::Object(o), JsonValue::Object(co)) => {
                changed |= prune_matching(o, co);
                !o.is_empty()
            }
            (v, c) => *v != *c,
        };
        changed |= !keep;
        keep
    });
    changed
}

/// Achata a árvore: cada objeto e cada folha ganham sua chave pontuada.
fn flatten_into(prefix: &str, val: &JsonValue, out: &mut HashMap<String, JsonValue>) {
    if !prefix.is_empty() {
        out.insert(prefix.to_string(), val.clone());
    }
    if let JsonValue::Object(map) = val {
        for (k, v) in map {
            let next = if prefix.is_empty() { k.clone() } else { format!("{}.{}", prefix, k) };
            flatten_into(&next, v, out);
        }
    }
}

/// Escrita atômica (tmp oculto no mesmo diretório + fsync + rename).
fn atomic_write_json(path: &Path, val: &JsonValue) -> Result<(), std::io::Error> {
    let dir = path.parent().unwrap_or_else(|| Path::new("."));
    fs::create_dir_all(dir)?;
    let name = path.file_name().and_then(|n| n.to_str()).unwrap_or("storage.json");
    let nanos = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let temp_path = dir.join(format!(".{}.tmp.{}.{}", name, std::process::id(), nanos));
    let json_str = serde_json::to_string_pretty(val).map_err(std::io::Error::other)?;
    {
        let mut file = File::create(&temp_path)?;
        file.write_all(json_str.as_bytes())?;
        file.write_all(b"\n")?;
        file.sync_all()?;
    }
    fs::rename(&temp_path, path)
}

/// Remove arquivos temporários órfãos (`*.tmp.<pid>.*`) de processos que já morreram
/// (com `panic = "abort"` uma escrita interrompida não tem chance de limpar o próprio tmp).
fn cleanup_stale_temp_files(dir: &Path) {
    let Ok(entries) = fs::read_dir(dir) else {
        return;
    };
    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().into_owned();
        let Some((_, rest)) = name.split_once(".tmp.") else {
            continue;
        };
        let pid_alive = rest
            .split('.')
            .next()
            .and_then(|p| p.parse::<u32>().ok())
            .is_some_and(|pid| pid == std::process::id() || Path::new(&format!("/proc/{}", pid)).exists());
        if !pid_alive {
            let _ = fs::remove_file(entry.path());
        }
    }
}

fn read_json_object(path: &Path) -> Option<JsonTree> {
    let content = fs::read_to_string(path).ok()?;
    match serde_json::from_str::<JsonValue>(&content) {
        Ok(JsonValue::Object(map)) => Some(map),
        _ => None,
    }
}

impl StorageEngine {
    /// Resolves canonical path for central config.json (~/.config/zenith/config.json or project config).
    pub fn resolve_config_path() -> Option<PathBuf> {
        zenith_core::paths::config_dirs()
            .into_iter()
            .map(|d| d.join("config.json"))
            .find(|p| p.exists())
    }

    /// Nomes legados (planos, herdados do Quickshell) → caminho canônico pontuado.
    /// Aplicado em toda leitura/escrita: um único valor por configuração, sem aliases no cache.
    pub fn canonical_key(key: &str) -> &str {
        match key {
            "barAutoHide" => "bar.autoHide",
            "barAutoHideDelayMs" => "bar.autoHideDelayMs",
            "barCompactMode" | "bar.compactMode" => "bar.styling_scope.compact_mode",
            "barHeight" | "bar.height" => "bar.geometry.height",
            "barPosition" => "bar.position",
            "dockEnabled" => "dock.enabled",
            "dockHeight" => "dock.height",
            "dockAutoHide" => "dock.autoHide",
            "dockMagnification" => "dock.magnification",
            "secondPrecision" => "bar.clock.show_seconds",
            "accentColor" => "appearance.accentColor",
            "darkMode" => "appearance.darkMode",
            "weatherUnits" => "services.weatherUnits",
            "weatherCity" => "services.weatherCity",
            "gapsIn" => "compositor.gapsIn",
            "gapsOut" => "compositor.gapsOut",
            "borderSize" => "compositor.borderSize",
            _ => key,
        }
    }

    /// Checks if a key represents ephemeral session runtime state that should not cause disk writes or fsyncs.
    pub fn is_ephemeral_key(key: &str) -> bool {
        matches!(
            key,
            "system_idle"
                | "system_activity"
                | "settings_search_query"
                | "search_query"
                | "searchQuery"
                | "selected_index"
                | "selectedIndex"
                | "services.pomodoro.running"
                | "services.pomodoro.is_break"
                | "services.pomodoro.remaining"
                | "services.pomodoro.duration"
                | "services.pomodoro.session"
                | "services.pomodoro.started_at"
                | "services.pomodoro.target_end_at"
        ) || key.starts_with("ephemeral:")
            || key.starts_with("temp:")
    }

    /// Initialize storage engine from default or explicit file path.
    pub fn new(custom_path: Option<PathBuf>) -> Self {
        let file_path = custom_path.unwrap_or_else(Self::default_storage_path);
        Self::with_paths(file_path, Self::resolve_config_path())
    }

    /// Engine isolada para testes/headless: storage.json e cópia do config.json do repositório
    /// em diretório temporário único. Nunca toca `~/.config/zenith` nem `$XDG_STATE_HOME`.
    pub fn new_isolated() -> Self {
        use std::sync::atomic::{AtomicUsize, Ordering};
        static SEQ: AtomicUsize = AtomicUsize::new(0);
        let dir = std::env::temp_dir().join(format!(
            "zenith_isolated_{}_{}",
            std::process::id(),
            SEQ.fetch_add(1, Ordering::Relaxed)
        ));
        let _ = fs::create_dir_all(&dir);
        let repo_cfg = PathBuf::from(concat!(env!("CARGO_MANIFEST_DIR"), "/../../config/zenith/config.json"));
        let config_path = Some(dir.join("config.json")).filter(|dst| fs::copy(&repo_cfg, dst).is_ok());
        Self::with_paths(dir.join("storage.json"), config_path)
    }

    /// Engine com caminhos explícitos de overrides (`storage.json`) e config declarativo.
    pub fn with_paths(file_path: PathBuf, config_path: Option<PathBuf>) -> Self {
        if let Some(dir) = file_path.parent() {
            cleanup_stale_temp_files(dir);
        }
        let config_root = config_path.as_deref().and_then(read_json_object).unwrap_or_default();
        let mut overrides = Self::load_overrides(&file_path);
        // Overrides gravados antes da canonicalização / da poda: normaliza uma vez no boot
        let normalized = Self::migrate_legacy_keys(&mut overrides) | prune_matching(&mut overrides, &config_root);

        let overrides = Arc::new(RwLock::new(overrides));
        let (tx, worker) = Self::start_worker(overrides.clone(), file_path.clone());
        let engine = Self {
            file_path,
            config_path,
            config_root: Arc::new(RwLock::new(config_root)),
            overrides,
            cache: Arc::new(RwLock::new(HashMap::new())),
            ephemeral: Arc::new(RwLock::new(HashMap::new())),
            tx,
            worker: Some(worker),
        };
        engine.rebuild_all();
        if normalized {
            let _ = engine.tx.send(StorageMsg::Dirty);
        }
        engine
    }

    /// Move folhas gravadas sob nomes legados (`dockMagnification` na raiz) para o caminho canônico;
    /// se o canônico já existir, ele vence. Retorna se algo mudou.
    fn migrate_legacy_keys(ovr: &mut JsonTree) -> bool {
        let mut flat = HashMap::new();
        flatten_into("", &JsonValue::Object(ovr.clone()), &mut flat);
        let mut changed = false;
        for (path, val) in flat {
            let canon = Self::canonical_key(&path);
            if canon == path {
                continue;
            }
            tree_remove(ovr, &split_path(&path));
            let parts = split_path(canon);
            if tree_get(ovr, &parts).is_none() {
                tree_set(ovr, &parts, val);
            }
            changed = true;
        }
        changed
    }

    /// Poda overrides iguais ao config.json; persiste se algo saiu.
    fn prune_redundant(&self) {
        let pruned = prune_matching(&mut self.overrides.write().unwrap_or_else(PoisonError::into_inner), &self.config_root.read().unwrap_or_else(PoisonError::into_inner));
        if pruned {
            self.rebuild_all();
            let _ = self.tx.send(StorageMsg::Dirty);
        }
    }

    /// Lê os overrides v2; um `storage.json` v1 ou corrompido é preservado como backup e ignorado.
    fn load_overrides(file_path: &Path) -> JsonTree {
        let Ok(content) = fs::read_to_string(file_path) else {
            return JsonMap::new();
        };
        if let Ok(JsonValue::Object(mut obj)) = serde_json::from_str::<JsonValue>(&content) {
            if obj.get("version").and_then(|v| v.as_u64()) == Some(STORAGE_VERSION) {
                return match obj.remove("overrides") {
                    Some(JsonValue::Object(o)) => o,
                    _ => JsonMap::new(),
                };
            }
        }
        let backup = file_path.with_extension("json.v1.bak");
        warn!(
            "storage.json em formato legado/inválido; movido para {} (config.json passa a ser a fonte)",
            backup.display()
        );
        let _ = fs::rename(file_path, &backup);
        JsonMap::new()
    }

    /// Worker de persistência com debounce por prazo (100ms após a 1ª escrita pendente).
    fn start_worker(overrides: Arc<RwLock<JsonTree>>, file_path: PathBuf) -> (Sender<StorageMsg>, JoinHandle<()>) {
        let (tx, rx) = channel();
        let write = move |overrides: &Arc<RwLock<JsonTree>>| {
            let snapshot = overrides.read().unwrap_or_else(PoisonError::into_inner).clone();
            let doc = serde_json::json!({ "version": STORAGE_VERSION, "overrides": snapshot });
            if let Err(e) = atomic_write_json(&file_path, &doc) {
                error!("Zenith.Storage: falha ao gravar overrides: {}", e);
            }
        };
        let handle = std::thread::Builder::new()
            .name("zenith-storage-debouncer".into())
            .spawn(move || {
                let mut deadline: Option<Instant> = None;
                loop {
                    let msg = match deadline {
                        Some(d) => match rx.recv_timeout(d.saturating_duration_since(Instant::now())) {
                            Ok(m) => Some(m),
                            Err(RecvTimeoutError::Timeout) => None,
                            Err(RecvTimeoutError::Disconnected) => Some(StorageMsg::Shutdown),
                        },
                        None => Some(rx.recv().unwrap_or(StorageMsg::Shutdown)),
                    };
                    match msg {
                        Some(StorageMsg::Dirty) => {
                            deadline.get_or_insert_with(|| Instant::now() + Duration::from_millis(100));
                        }
                        None => {
                            write(&overrides);
                            deadline = None;
                        }
                        Some(StorageMsg::Flush(ack)) => {
                            write(&overrides);
                            deadline = None;
                            let _ = ack.send(());
                        }
                        Some(StorageMsg::Shutdown) => {
                            if deadline.is_some() {
                                write(&overrides);
                            }
                            break;
                        }
                    }
                }
            })
            .expect("Failed to spawn zenith-storage debouncer thread");
        (tx, handle)
    }

    /// Resolves the canonical file path ($XDG_STATE_HOME/zenith/storage.json).
    pub fn default_storage_path() -> PathBuf {
        let base_dir = if let Ok(state_home) = std::env::var("XDG_STATE_HOME") {
            PathBuf::from(state_home)
        } else if let Ok(home) = std::env::var("HOME") {
            PathBuf::from(home).join(".local").join("state")
        } else {
            PathBuf::from("/tmp")
        };
        base_dir.join("zenith").join("storage.json")
    }

    /// Recalcula o cache inteiro: `flatten(config ⊕ overrides)`.
    fn rebuild_all(&self) {
        let mut merged = self.config_root.read().unwrap_or_else(PoisonError::into_inner).clone();
        deep_merge(&mut merged, &self.overrides.read().unwrap_or_else(PoisonError::into_inner));
        let mut cache = self.cache.write().unwrap_or_else(PoisonError::into_inner);
        cache.clear();
        flatten_into("", &JsonValue::Object(merged), &mut cache);
    }

    /// Recalcula só a seção raiz afetada (`bar` para `bar.geometry.height`).
    fn rebuild_section(&self, section: &str) {
        let merged = {
            let cfg = self.config_root.read().unwrap_or_else(PoisonError::into_inner);
            let ov = self.overrides.read().unwrap_or_else(PoisonError::into_inner);
            match (cfg.get(section), ov.get(section)) {
                (Some(JsonValue::Object(c)), Some(JsonValue::Object(o))) => {
                    let mut m = c.clone();
                    deep_merge(&mut m, o);
                    Some(JsonValue::Object(m))
                }
                (_, Some(o)) => Some(o.clone()),
                (Some(c), None) => Some(c.clone()),
                (None, None) => None,
            }
        };
        let prefix = format!("{}.", section);
        let mut cache = self.cache.write().unwrap_or_else(PoisonError::into_inner);
        cache.retain(|k, _| k != section && !k.starts_with(&prefix));
        if let Some(v) = merged {
            flatten_into(section, &v, &mut cache);
        }
    }

    /// Retrieves a value by key.
    pub fn get(&self, key: &str) -> Option<JsonValue> {
        let key = Self::canonical_key(key);
        if Self::is_ephemeral_key(key) {
            return self.ephemeral.read().unwrap_or_else(PoisonError::into_inner).get(key).cloned();
        }
        self.cache.read().unwrap_or_else(PoisonError::into_inner).get(key).cloned()
    }

    /// Retorna o valor original declarado no `config.json` para `key` (ignora overrides de runtime).
    pub fn get_default(&self, key: &str) -> Option<JsonValue> {
        let key = Self::canonical_key(key);
        if Self::is_ephemeral_key(key) {
            return None;
        }
        let parts = split_path(key);
        let cfg = self.config_root.read().unwrap_or_else(PoisonError::into_inner);
        tree_get(&cfg, &parts).cloned()
    }

    /// Define um override (objeto sobre objeto faz merge profundo) e persiste com debounce de 100ms.
    pub fn set(&self, key: &str, val: JsonValue) -> Result<(), std::io::Error> {
        let key = Self::canonical_key(key);
        if Self::is_ephemeral_key(key) {
            self.ephemeral.write().unwrap_or_else(PoisonError::into_inner).insert(key.to_string(), val);
            return Ok(());
        }
        let parts = split_path(key);
        let Some(section) = parts.first().copied() else {
            return Ok(());
        };
        if self.cache.read().unwrap_or_else(PoisonError::into_inner).get(key) == Some(&val) {
            return Ok(());
        }
        // Voltar ao valor do config.json desfaz o override (página deixa de contar como modificada)
        if !val.is_object() && tree_get(&self.config_root.read().unwrap_or_else(PoisonError::into_inner), &parts) == Some(&val) {
            tree_remove(&mut self.overrides.write().unwrap_or_else(PoisonError::into_inner), &parts);
            self.rebuild_section(section);
            let _ = self.tx.send(StorageMsg::Dirty);
            return Ok(());
        }
        let is_object = val.is_object();
        tree_set(&mut self.overrides.write().unwrap_or_else(PoisonError::into_inner), &parts, val);
        // Objeto (formato aplicado, restaurar geometria): só as folhas que diferem do config ficam
        if is_object {
            let mut ovr = self.overrides.write().unwrap_or_else(PoisonError::into_inner);
            if let (Some(JsonValue::Object(o)), Some(JsonValue::Object(c))) =
                (ovr.get_mut(section), self.config_root.read().unwrap_or_else(PoisonError::into_inner).get(section))
            {
                prune_matching(o, c);
                if o.is_empty() {
                    ovr.remove(section);
                }
            }
        }
        self.rebuild_section(section);
        let _ = self.tx.send(StorageMsg::Dirty);
        Ok(())
    }

    /// Recarrega o `config.json` do disco (edição manual, `git pull`) e recalcula o cache.
    pub fn reload_from_config(&self) -> Result<(), std::io::Error> {
        if let Some(ref cp) = self.config_path {
            match read_json_object(cp) {
                Some(root) => *self.config_root.write().unwrap_or_else(PoisonError::into_inner) = root,
                None => {
                    return Err(std::io::Error::new(
                        std::io::ErrorKind::InvalidData,
                        format!("config.json ilegível ou inválido: {}", cp.display()),
                    ))
                }
            }
        }
        self.rebuild_all();
        // Override que a edição manual tornou igual ao config.json deixa de contar como alteração
        self.prune_redundant();
        Ok(())
    }

    /// Promove os overrides para o `config.json` (merge atômico) e limpa-os do `storage.json`.
    /// Só seções já existentes no config são promovidas; a seção `ui` nunca sai do estado.
    pub fn sync_to_config(&self) -> Result<(), std::io::Error> {
        let Some(ref cp) = self.config_path else {
            return Ok(());
        };
        let mut root = read_json_object(cp).ok_or_else(|| {
            std::io::Error::new(std::io::ErrorKind::InvalidData, format!("config.json inválido: {}", cp.display()))
        })?;
        let promoted: JsonTree = self
            .overrides
            .read()
            .unwrap_or_else(PoisonError::into_inner)
            .iter()
            .filter(|(k, _)| k.as_str() != STATE_ONLY_SECTION && root.contains_key(k.as_str()))
            .map(|(k, v)| (k.clone(), v.clone()))
            .collect();
        if promoted.is_empty() {
            return Ok(());
        }
        deep_merge(&mut root, &promoted);
        atomic_write_json(cp, &JsonValue::Object(root.clone()))?;
        *self.config_root.write().unwrap_or_else(PoisonError::into_inner) = root;
        self.overrides.write().unwrap_or_else(PoisonError::into_inner).retain(|k, _| !promoted.contains_key(k));
        self.rebuild_all();
        self.flush()
    }

    /// Checks if a key exists.
    pub fn has(&self, key: &str) -> bool {
        self.get(key).is_some()
    }

    /// Desfaz o override de `key` (o valor volta ao do `config.json`, se houver).
    pub fn remove(&self, key: &str) -> Result<bool, std::io::Error> {
        let key = Self::canonical_key(key);
        if Self::is_ephemeral_key(key) {
            return Ok(self.ephemeral.write().unwrap_or_else(PoisonError::into_inner).remove(key).is_some());
        }
        let parts = split_path(key);
        let removed = tree_remove(&mut self.overrides.write().unwrap_or_else(PoisonError::into_inner), &parts);
        if removed {
            if let Some(section) = parts.first() {
                self.rebuild_section(section);
            }
            self.flush()?;
        }
        Ok(removed)
    }

    /// Descarta todos os overrides: o estado volta exatamente ao `config.json` (reset real).
    pub fn clear(&self) -> Result<(), std::io::Error> {
        self.overrides.write().unwrap_or_else(PoisonError::into_inner).clear();
        self.ephemeral.write().unwrap_or_else(PoisonError::into_inner).clear();
        self.rebuild_all();
        self.flush()
    }

    /// Returns a copy of all stored key-value pairs.
    pub fn all(&self) -> HashMap<String, JsonValue> {
        let mut all = self.cache.read().unwrap_or_else(PoisonError::into_inner).clone();
        all.extend(self.ephemeral.read().unwrap_or_else(PoisonError::into_inner).iter().map(|(k, v)| (k.clone(), v.clone())));
        all
    }

    /// Overrides atuais (o que difere do `config.json`), como árvore.
    pub fn overrides(&self) -> JsonValue {
        JsonValue::Object(self.overrides.read().unwrap_or_else(PoisonError::into_inner).clone())
    }

    /// Pasta dos perfis: ao lado do `storage.json` ($XDG_STATE_HOME/zenith/profiles)
    pub fn profiles_dir(&self) -> PathBuf {
        self.file_path.parent().map(Path::to_path_buf).unwrap_or_else(|| PathBuf::from(".")).join("profiles")
    }

    fn profile_path(&self, name: &str) -> Result<PathBuf, std::io::Error> {
        if !valid_profile_name(name) {
            return Err(std::io::Error::new(std::io::ErrorKind::InvalidInput, format!("nome de perfil inválido: '{}'", name)));
        }
        Ok(self.profiles_dir().join(format!("{}.json", name.trim())))
    }

    /// Salva os overrides atuais (sem `ui`) como perfil nomeado
    pub fn save_profile(&self, name: &str) -> Result<(), std::io::Error> {
        let path = self.profile_path(name)?;
        fs::create_dir_all(self.profiles_dir())?;
        let mut tree = self.overrides.read().unwrap_or_else(PoisonError::into_inner).clone();
        tree.remove(STATE_ONLY_SECTION);
        atomic_write_json(&path, &serde_json::json!({ "version": 1, "overrides": JsonValue::Object(tree) }))
    }

    /// Troca os overrides pelos do perfil (o estado `ui` atual é mantido)
    pub fn load_profile(&self, name: &str) -> Result<(), std::io::Error> {
        let path = self.profile_path(name)?;
        let root = read_json_object(&path)
            .ok_or_else(|| std::io::Error::new(std::io::ErrorKind::NotFound, format!("perfil '{}' não encontrado", name)))?;
        let mut tree = match root.get("overrides") {
            Some(JsonValue::Object(o)) => o.clone(),
            _ => JsonTree::new(),
        };
        tree.remove(STATE_ONLY_SECTION);
        {
            let mut ovr = self.overrides.write().unwrap_or_else(PoisonError::into_inner);
            if let Some(ui) = ovr.get(STATE_ONLY_SECTION).cloned() {
                tree.insert(STATE_ONLY_SECTION.to_string(), ui);
            }
            Self::migrate_legacy_keys(&mut tree);
            prune_matching(&mut tree, &self.config_root.read().unwrap_or_else(PoisonError::into_inner));
            *ovr = tree;
        }
        self.rebuild_all();
        self.flush()
    }

    /// Perfis salvos, em ordem alfabética
    pub fn list_profiles(&self) -> Vec<String> {
        let mut names: Vec<String> = fs::read_dir(self.profiles_dir())
            .map(|rd| {
                rd.flatten()
                    .filter_map(|e| {
                        let p = e.path();
                        (p.extension().and_then(|x| x.to_str()) == Some("json"))
                            .then(|| p.file_stem().and_then(|s| s.to_str()).map(String::from))
                            .flatten()
                    })
                    .collect()
            })
            .unwrap_or_default();
        names.sort();
        names
    }

    pub fn delete_profile(&self, name: &str) -> Result<bool, std::io::Error> {
        let path = self.profile_path(name)?;
        match fs::remove_file(path) {
            Ok(()) => Ok(true),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(false),
            Err(e) => Err(e),
        }
    }

    /// Explicitly flushes the overrides to disk synchronously.
    pub fn flush(&self) -> Result<(), std::io::Error> {
        let (ack_tx, ack_rx) = channel();
        if self.tx.send(StorageMsg::Flush(ack_tx)).is_ok() {
            let _ = ack_rx.recv();
        }
        Ok(())
    }
}

impl Drop for StorageEngine {
    fn drop(&mut self) {
        let _ = self.tx.send(StorageMsg::Shutdown);
        if let Some(worker) = self.worker.take() {
            let _ = worker.join();
        }
    }
}
/// Converte um valor textual da CLI/IPC/actions (`true`, `42`, `0.5`, `{"a":1}`, `texto`) em JSON.
pub fn parse_cli_value(raw: &str) -> JsonValue {
    match raw {
        "true" => return JsonValue::Bool(true),
        "false" => return JsonValue::Bool(false),
        _ => {}
    }
    if let Ok(num) = raw.parse::<i64>() {
        return JsonValue::from(num);
    }
    if let Ok(num) = raw.parse::<f64>() {
        return serde_json::Number::from_f64(num).map(JsonValue::Number).unwrap_or(JsonValue::Null);
    }
    if (raw.starts_with('{') && raw.ends_with('}')) || (raw.starts_with('[') && raw.ends_with(']')) {
        if let Ok(v) = serde_json::from_str::<JsonValue>(raw) {
            return v;
        }
    }
    JsonValue::String(raw.to_string())
}

/// Converts LuaValue to serde_json::Value.
pub fn lua_to_json(val: LuaValue) -> JsonValue {
    match val {
        LuaValue::Nil => JsonValue::Null,
        LuaValue::Boolean(b) => JsonValue::Bool(b),
        LuaValue::Integer(i) => JsonValue::from(i),
        LuaValue::Number(n) => serde_json::Number::from_f64(n)
            .map(JsonValue::Number)
            .unwrap_or(JsonValue::Null),
        LuaValue::String(s) => JsonValue::String(s.to_str().map(|b| b.to_string()).unwrap_or_default()),
        LuaValue::Table(tbl) => {
            // Check if array or map
            let len = tbl.raw_len();
            if len > 0 {
                let mut vec = Vec::with_capacity(len);
                for i in 1..=len {
                    if let Ok(v) = tbl.raw_get(i) {
                        vec.push(lua_to_json(v));
                    }
                }
                JsonValue::Array(vec)
            } else {
                let mut map = serde_json::Map::new();
                for (k, v) in tbl.pairs::<String, LuaValue>().flatten() {
                    map.insert(k, lua_to_json(v));
                }
                JsonValue::Object(map)
            }
        }
        _ => JsonValue::Null,
    }
}

/// Converts serde_json::Value to mlua::Value.
pub fn json_to_lua(lua: &Lua, val: &JsonValue) -> LuaResult<LuaValue> {
    match val {
        JsonValue::Null => Ok(LuaValue::Nil),
        JsonValue::Bool(b) => Ok(LuaValue::Boolean(*b)),
        JsonValue::Number(n) => {
            if let Some(i) = n.as_i64() {
                Ok(LuaValue::Integer(i))
            } else if let Some(f) = n.as_f64() {
                Ok(LuaValue::Number(f))
            } else {
                Ok(LuaValue::Nil)
            }
        }
        JsonValue::String(s) => Ok(LuaValue::String(lua.create_string(s)?)),
        JsonValue::Array(arr) => {
            let tbl = lua.create_table()?;
            for (idx, item) in arr.iter().enumerate() {
                tbl.raw_set(idx + 1, json_to_lua(lua, item)?)?;
            }
            Ok(LuaValue::Table(tbl))
        }
        JsonValue::Object(obj) => {
            let tbl = lua.create_table()?;
            for (k, v) in obj {
                tbl.set(k.as_str(), json_to_lua(lua, v)?)?;
            }
            Ok(LuaValue::Table(tbl))
        }
    }
}

/// Binds `Zenith.Storage` table into the given Zenith table.
pub fn setup_storage_bindings(
    lua: &Lua,
    zenith_table: &LuaTable,
    engine: Arc<StorageEngine>,
) -> Result<(), LuaError> {
    let storage_table = lua.create_table()?;

    // Zenith.Storage.get(key, default)
    let eng_get = Arc::clone(&engine);
    let get_fn = lua.create_function(move |lua, (key, default_val): (String, Option<LuaValue>)| {
        if let Some(json_val) = eng_get.get(&key) {
            json_to_lua(lua, &json_val)
        } else {
            Ok(default_val.unwrap_or(LuaValue::Nil))
        }
    })?;
    storage_table.set("get", get_fn)?;

    // Zenith.Storage.get_default(key)
    let eng_def = Arc::clone(&engine);
    let get_default_fn = lua.create_function(move |lua, key: String| {
        if let Some(json_val) = eng_def.get_default(&key) {
            json_to_lua(lua, &json_val)
        } else {
            Ok(LuaValue::Nil)
        }
    })?;
    storage_table.set("get_default", get_default_fn)?;

    // Zenith.Storage.set(key, val)
    let eng_set = Arc::clone(&engine);
    let set_fn = lua.create_function(move |_, (key, val): (String, LuaValue)| {
        let json_val = lua_to_json(val);
        if let Err(e) = eng_set.set(&key, json_val) {
            error!("Zenith.Storage failed to persist key '{}': {}", key, e);
        }
        Ok(())
    })?;
    storage_table.set("set", set_fn)?;

    // Zenith.Storage.has(key)
    let eng_has = Arc::clone(&engine);
    let has_fn = lua.create_function(move |_, key: String| {
        Ok(eng_has.has(&key))
    })?;
    storage_table.set("has", has_fn)?;

    // Zenith.Storage.remove(key)
    let eng_rem = Arc::clone(&engine);
    let remove_fn = lua.create_function(move |_, key: String| {
        let _ = eng_rem.remove(&key);
        Ok(())
    })?;
    storage_table.set("remove", remove_fn.clone())?;
    storage_table.set("delete", remove_fn)?;

    // Zenith.Storage.clear()
    let eng_clr = Arc::clone(&engine);
    let clear_fn = lua.create_function(move |_, ()| {
        let _ = eng_clr.clear();
        Ok(())
    })?;
    storage_table.set("clear", clear_fn)?;

    // Zenith.Storage.all()
    let eng_all = Arc::clone(&engine);
    let all_fn = lua.create_function(move |lua, ()| {
        let data = eng_all.all();
        let tbl = lua.create_table()?;
        for (k, v) in data {
            tbl.set(k.as_str(), json_to_lua(lua, &v)?)?;
        }
        Ok(tbl)
    })?;
    storage_table.set("all", all_fn)?;

    // Zenith.Storage.overrides(): árvore do que difere do config.json (sem a seção `ui`)
    let eng_ovr = Arc::clone(&engine);
    let overrides_fn = lua.create_function(move |lua, ()| {
        let mut tree = eng_ovr.overrides();
        if let JsonValue::Object(ref mut map) = tree {
            map.remove(STATE_ONLY_SECTION);
        }
        json_to_lua(lua, &tree)
    })?;
    storage_table.set("overrides", overrides_fn)?;

    // Zenith.Storage.save_profile/load_profile/delete_profile(nome) → (ok, erro?) e list_profiles()
    let eng_ps = Arc::clone(&engine);
    storage_table.set("save_profile", lua.create_function(move |_, name: String| {
        Ok(match eng_ps.save_profile(&name) { Ok(()) => (true, None), Err(e) => (false, Some(e.to_string())) })
    })?)?;
    let eng_pl = Arc::clone(&engine);
    storage_table.set("load_profile", lua.create_function(move |_, name: String| {
        Ok(match eng_pl.load_profile(&name) { Ok(()) => (true, None), Err(e) => (false, Some(e.to_string())) })
    })?)?;
    let eng_pd = Arc::clone(&engine);
    storage_table.set("delete_profile", lua.create_function(move |_, name: String| {
        Ok(match eng_pd.delete_profile(&name) { Ok(found) => (found, None), Err(e) => (false, Some(e.to_string())) })
    })?)?;
    let eng_pls = Arc::clone(&engine);
    storage_table.set("list_profiles", lua.create_function(move |_, ()| Ok(eng_pls.list_profiles()))?)?;

    // Zenith.Storage.sync_to_config()
    let eng_sync = Arc::clone(&engine);
    let sync_fn = lua.create_function(move |_, ()| {
        let _ = eng_sync.sync_to_config();
        Ok(())
    })?;
    storage_table.set("sync_to_config", sync_fn)?;

    // Zenith.Storage.reload_from_config()
    let eng_reload = Arc::clone(&engine);
    let reload_fn = lua.create_function(move |_, ()| {
        let _ = eng_reload.reload_from_config();
        Ok(())
    })?;
    storage_table.set("reload_from_config", reload_fn)?;

    zenith_table.set("Storage", storage_table.clone())?;
    zenith_table.set("storage", storage_table)?;

    info!("Zenith.Storage engine initialized at {}", engine.file_path.display());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn temp_dir(tag: &str) -> PathBuf {
        use std::sync::atomic::{AtomicUsize, Ordering};
        static SEQ: AtomicUsize = AtomicUsize::new(0);
        let dir = std::env::temp_dir().join(format!(
            "zenith_test_{}_{}_{}",
            tag,
            std::process::id(),
            SEQ.fetch_add(1, Ordering::Relaxed)
        ));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    fn isolated_with_config(tag: &str, cfg: JsonValue) -> (StorageEngine, PathBuf, PathBuf) {
        let dir = temp_dir(tag);
        let config_file = dir.join("config.json");
        fs::write(&config_file, serde_json::to_string_pretty(&cfg).unwrap()).unwrap();
        let engine = StorageEngine::with_paths(dir.join("storage.json"), Some(config_file.clone()));
        (engine, config_file, dir)
    }

    fn read_json(path: &Path) -> JsonValue {
        serde_json::from_str(&fs::read_to_string(path).unwrap()).unwrap()
    }

    #[test]
    fn test_storage_engine_crud() {
        let dir = temp_dir("crud");
        let file_path = dir.join("storage.json");

        let engine = StorageEngine::with_paths(file_path.clone(), None);
        assert!(!engine.has("theme"));
        engine.set("theme", JsonValue::String("catppuccin".into())).unwrap();
        assert!(engine.has("theme"));
        assert_eq!(engine.get("theme").unwrap(), JsonValue::String("catppuccin".into()));
        engine.flush().unwrap();
        drop(engine);

        let loaded = StorageEngine::with_paths(file_path, None);
        assert_eq!(loaded.get("theme").unwrap(), JsonValue::String("catppuccin".into()));
        assert!(loaded.remove("theme").unwrap());
        assert!(!loaded.has("theme"));

        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn test_storage_luau_binding() -> Result<(), LuaError> {
        let dir = temp_dir("lua_binding");
        let engine = Arc::new(StorageEngine::with_paths(dir.join("storage.json"), None));
        let lua = Lua::new();
        let zenith_tbl = lua.create_table()?;

        setup_storage_bindings(&lua, &zenith_tbl, engine)?;
        lua.globals().set("Zenith", zenith_tbl)?;

        let script = r#"
            Zenith.Storage.set("counter", 42)
            Zenith.Storage.set("accent", "lavender")
            local c = Zenith.Storage.get("counter", 0)
            local a = Zenith.Storage.get("accent", "default")
            local def = Zenith.Storage.get("missing", "fallback")
            return c, a, def
        "#;

        let (c, a, def): (i64, String, String) = lua.load(script).eval()?;
        assert_eq!(c, 42);
        assert_eq!(a, "lavender");
        assert_eq!(def, "fallback");

        let _ = fs::remove_dir_all(dir);
        Ok(())
    }

    #[test]
    fn test_storage_overrides_binding_hides_ui_and_remove_restores_config() -> Result<(), LuaError> {
        let cfg = serde_json::json!({ "bar": { "battery": { "low_threshold": 20, "show_percent": true } } });
        let (engine, _config_file, dir) = isolated_with_config("overrides_binding", cfg);
        let lua = Lua::new();
        let zenith_tbl = lua.create_table()?;
        setup_storage_bindings(&lua, &zenith_tbl, Arc::new(engine))?;
        lua.globals().set("Zenith", zenith_tbl)?;

        let out: String = lua
            .load(
                r#"
            local S = Zenith.Storage
            S.set("bar.battery.low_threshold", 30)
            S.set("ui.settings.category", "battery")
            local o = S.overrides()
            local before = tostring(o.bar and o.bar.battery and o.bar.battery.low_threshold) .. "," .. tostring(o.ui)
            S.remove("bar.battery")
            local after = S.overrides()
            return before .. "|" .. tostring(S.get("bar.battery.low_threshold")) .. "," .. tostring(after.bar)
        "#,
            )
            .eval()?;
        // ui nunca aparece; remover o prefixo devolve o valor do config.json
        assert_eq!(out, "30,nil|20,nil");
        let _ = fs::remove_dir_all(dir);
        Ok(())
    }

    #[test]
    fn test_set_back_to_config_value_drops_override_and_profiles_roundtrip() {
        let cfg = serde_json::json!({ "bar": { "geometry": { "height": 36 } }, "appearance": { "darkMode": true } });
        let (engine, _config_file, dir) = isolated_with_config("profiles", cfg);
        engine.set("bar.geometry.height", JsonValue::from(40)).unwrap();
        engine.set("bar.geometry.height", JsonValue::from(36)).unwrap();
        assert_eq!(engine.overrides(), serde_json::json!({}), "valor igual ao config.json não vira override");

        engine.set("bar.geometry.height", JsonValue::from(44)).unwrap();
        engine.set("ui.settings.category", JsonValue::from("bar")).unwrap();
        engine.save_profile("Trabalho").unwrap();
        engine.set("bar.geometry.height", JsonValue::from(28)).unwrap();
        engine.set("appearance.darkMode", JsonValue::from(false)).unwrap();
        engine.save_profile("jogo_2").unwrap();
        assert_eq!(engine.list_profiles(), vec!["Trabalho".to_string(), "jogo_2".to_string()]);

        engine.set("ui.settings.category", JsonValue::from("system")).unwrap();
        engine.load_profile("Trabalho").unwrap();
        assert_eq!(engine.get("bar.geometry.height"), Some(JsonValue::from(44)));
        assert_eq!(engine.get("appearance.darkMode"), Some(JsonValue::from(true)), "perfil sem a chave volta ao config");
        assert_eq!(engine.get("ui.settings.category"), Some(JsonValue::from("system")), "estado de UI é mantido");

        assert!(engine.save_profile("../fora").is_err(), "nome com caminho é recusado");
        assert!(engine.delete_profile("jogo_2").unwrap());
        assert!(!engine.delete_profile("jogo_2").unwrap());
        assert!(engine.load_profile("inexistente").is_err());
        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn test_runtime_set_never_writes_config_json_until_sync() {
        let cfg = serde_json::json!({ "bar": { "geometry": { "height": 36 }, "clock": { "slot": 2 } } });
        let (engine, config_file, dir) = isolated_with_config("no_implicit_write", cfg.clone());

        engine.set("bar.geometry.height", JsonValue::from(40)).unwrap();
        engine.flush().unwrap();
        assert_eq!(read_json(&config_file), cfg, "config.json não pode mudar sem sync explícito");

        let state = read_json(&dir.join("storage.json"));
        assert_eq!(state["version"], STORAGE_VERSION);
        assert_eq!(state["overrides"], serde_json::json!({ "bar": { "geometry": { "height": 40 } } }));

        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn test_sync_promotes_overrides_without_junk_sections() {
        // Regressão: aliases planos ("geometry", "clock", "active_category") reescreviam seções com
        // valores velhos em ordem aleatória de HashMap (teste intermitente 4/12).
        for _ in 0..16 {
            let (engine, config_file, dir) = isolated_with_config(
                "no_junk_sections",
                serde_json::json!({
                    "bar": { "clock": { "slot": 2 }, "geometry": { "height": 36 } },
                    "launcher": { "clear_on_close": false }
                }),
            );
            engine.set("bar.geometry.height", JsonValue::from(40)).unwrap();
            engine.set("ui.settings.category", JsonValue::from("clock")).unwrap();
            engine.set("customRuntimeKey", JsonValue::from(1)).unwrap();
            engine.sync_to_config().unwrap();

            let parsed = read_json(&config_file);
            let mut keys: Vec<_> = parsed.as_object().unwrap().keys().cloned().collect();
            keys.sort();
            assert_eq!(keys, vec!["bar", "launcher"], "seções extras: {:?}", keys);
            assert_eq!(parsed["bar"]["geometry"]["height"], 40);
            assert_eq!(parsed["bar"]["clock"]["slot"], 2);

            // Estado de UI e chaves sem seção no config permanecem só no storage.json
            assert_eq!(engine.get("ui.settings.category").unwrap(), "clock");
            assert_eq!(engine.overrides()["bar"], JsonValue::Null);
            let _ = fs::remove_dir_all(dir);
        }
    }

    #[test]
    fn test_nested_set_keeps_ancestors_and_children_coherent() {
        let (engine, _cfg, dir) = isolated_with_config(
            "nested_coherence",
            serde_json::json!({ "bar": { "clock": { "slot": 2, "enabled": true } } }),
        );

        engine.set("bar.clock.slot", JsonValue::from(3)).unwrap();
        assert_eq!(engine.get("bar.clock").unwrap()["slot"], 3);
        assert_eq!(engine.get("bar").unwrap()["clock"]["slot"], 3);
        assert_eq!(engine.get("bar").unwrap()["clock"]["enabled"], true);

        // Objeto sobre objeto faz merge profundo: campos ausentes mantêm o valor
        engine.set("bar.clock", serde_json::json!({ "slot": 1 })).unwrap();
        assert_eq!(engine.get("bar.clock.slot").unwrap(), 1);
        assert_eq!(engine.get("bar.clock.enabled").unwrap(), true);
        assert_eq!(engine.get("bar").unwrap()["clock"]["slot"], 1);

        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn test_legacy_flat_keys_resolve_to_single_canonical_value() {
        let (engine, _cfg, dir) = isolated_with_config(
            "canonical_keys",
            serde_json::json!({ "bar": { "autoHide": false, "geometry": { "height": 36 } }, "appearance": { "accentColor": "#111111" } }),
        );
        assert_eq!(engine.get("barAutoHide").unwrap(), false);
        assert_eq!(engine.get("barHeight").unwrap(), 36);
        assert_eq!(engine.get("accentColor").unwrap(), "#111111");

        engine.set("barAutoHide", JsonValue::Bool(true)).unwrap();
        engine.set("barHeight", JsonValue::from(44)).unwrap();
        assert_eq!(engine.get("bar.autoHide").unwrap(), true);
        assert_eq!(engine.get("bar.geometry.height").unwrap(), 44);
        assert_eq!(engine.get("bar").unwrap()["geometry"]["height"], 44);
        assert!(!engine.has("geometry"), "nenhum alias plano pode existir no cache");
        assert!(!engine.has("clock"));

        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn test_object_set_and_boot_prune_overrides_equal_to_config() {
        let cfg = serde_json::json!({
            "bar": { "geometry": { "height": 36, "margin_top": 8 }, "format_preset": "split_islands" },
            "dock": { "magnification": true }
        });
        let (engine, config_file, dir) = isolated_with_config("prune_overrides", cfg);

        // Aplicar um formato grava o objeto inteiro: só a folha diferente vira override
        engine.set("bar.geometry", serde_json::json!({ "height": 40, "margin_top": 8 })).unwrap();
        assert_eq!(engine.overrides(), serde_json::json!({ "bar": { "geometry": { "height": 40 } } }));
        assert_eq!(engine.get("bar.geometry.margin_top").unwrap(), 8);
        engine.set("bar.geometry", serde_json::json!({ "height": 36, "margin_top": 8 })).unwrap();
        assert_eq!(engine.overrides(), serde_json::json!({}));

        // storage.json antigo: redundantes somem no boot e a chave legada vai para o caminho canônico
        engine.flush().unwrap();
        drop(engine);
        let storage = dir.join("storage.json");
        fs::write(&storage, serde_json::to_string(&serde_json::json!({
            "version": 2,
            "overrides": {
                "bar": { "format_preset": "split_islands", "geometry": { "height": 36, "margin_top": 4 } },
                "dockMagnification": false,
                "ui": { "settings": { "category": "dock" } }
            }
        })).unwrap()).unwrap();
        let engine = StorageEngine::with_paths(storage.clone(), Some(config_file));
        assert_eq!(engine.overrides(), serde_json::json!({
            "bar": { "geometry": { "margin_top": 4 } },
            "dock": { "magnification": false },
            "ui": { "settings": { "category": "dock" } }
        }));
        assert_eq!(engine.get("dockMagnification").unwrap(), false);
        assert!(engine.remove("dockMagnification").unwrap(), "reset pela chave legada remove o override canônico");
        assert_eq!(engine.get("dock.magnification").unwrap(), true);
        engine.flush().unwrap();
        assert!(read_json(&storage)["overrides"].get("dockMagnification").is_none());

        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn test_reset_restores_config_values_and_reload_picks_manual_edits() {
        let (engine, config_file, dir) = isolated_with_config(
            "reset_reload",
            serde_json::json!({ "bar": { "format_preset": "floating", "geometry": { "height": 36 } } }),
        );
        engine.set("bar.format_preset", JsonValue::from("island")).unwrap();
        engine.set("bar.geometry.height", JsonValue::from(50)).unwrap();
        engine.clear().unwrap();
        assert_eq!(engine.get("bar.format_preset").unwrap(), "floating");
        assert_eq!(engine.get("bar.geometry.height").unwrap(), 36);

        // Edição manual do config.json é aplicada no reload (não é mascarada por snapshot antigo)
        fs::write(&config_file, r#"{ "bar": { "format_preset": "compact", "geometry": { "height": 24 } } }"#).unwrap();
        engine.reload_from_config().unwrap();
        assert_eq!(engine.get("bar.format_preset").unwrap(), "compact");
        assert_eq!(engine.get("bar").unwrap()["geometry"]["height"], 24);

        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn test_legacy_v1_snapshot_is_backed_up_and_ignored() {
        let dir = temp_dir("v1_migration");
        let config_file = dir.join("config.json");
        fs::write(&config_file, r#"{ "bar": { "geometry": { "height": 30 } } }"#).unwrap();
        fs::write(dir.join("storage.json"), r#"{ "bar.geometry.height": 99, "geometry": { "height": 99 } }"#).unwrap();
        fs::write(dir.join("storage.tmp.999999999.1"), "").unwrap();

        let engine = StorageEngine::with_paths(dir.join("storage.json"), Some(config_file));
        assert_eq!(engine.get("bar.geometry.height").unwrap(), 30);
        assert!(dir.join("storage.json.v1.bak").exists());
        assert!(!dir.join("storage.tmp.999999999.1").exists(), "tmp órfão deve ser limpo");

        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn test_ephemeral_keys_never_hit_disk() {
        let dir = temp_dir("ephemeral");
        let engine = StorageEngine::with_paths(dir.join("storage.json"), None);
        engine.set("search_query", JsonValue::from("firefox")).unwrap();
        engine.flush().unwrap();
        assert_eq!(engine.get("search_query").unwrap(), "firefox");
        assert_eq!(read_json(&dir.join("storage.json"))["overrides"], serde_json::json!({}));
        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn test_parse_cli_value_types() {
        assert_eq!(parse_cli_value("true"), JsonValue::Bool(true));
        assert_eq!(parse_cli_value("42"), JsonValue::from(42));
        assert_eq!(parse_cli_value("0.85"), serde_json::json!(0.85));
        assert_eq!(parse_cli_value(r#"{"a":1}"#), serde_json::json!({ "a": 1 }));
        assert_eq!(parse_cli_value("[1"), JsonValue::String("[1".into()));
        assert_eq!(parse_cli_value("pills"), JsonValue::String("pills".into()));
    }

    #[test]
    fn test_isolated_engine_never_touches_user_paths() {
        let engine = StorageEngine::new_isolated();
        let tmp = std::env::temp_dir();
        assert!(engine.file_path.starts_with(&tmp));
        if let Some(ref cp) = engine.config_path {
            assert!(cp.starts_with(&tmp));
        }
    }

    #[test]
    fn test_poisoned_lock_recovery() {
        let engine = StorageEngine::new_isolated();

        let overrides = engine.overrides.clone();
        let _ = std::thread::spawn(move || {
            let _guard = overrides.write().unwrap();
            panic!("force poison overrides write lock");
        }).join();

        let cache = engine.cache.clone();
        let _ = std::thread::spawn(move || {
            let _guard = cache.write().unwrap();
            panic!("force poison cache write lock");
        }).join();

        let config_root = engine.config_root.clone();
        let _ = std::thread::spawn(move || {
            let _guard = config_root.write().unwrap();
            panic!("force poison config_root write lock");
        }).join();

        assert!(engine.overrides.write().is_err());
        assert!(engine.cache.write().is_err());
        assert!(engine.config_root.write().is_err());

        engine.set("bar.poison_test_key", JsonValue::from("survived")).unwrap();
        assert_eq!(engine.get("bar.poison_test_key").unwrap(), "survived");
        assert!(engine.has("bar.poison_test_key"));
        assert!(engine.remove("bar.poison_test_key").unwrap());
        assert!(!engine.has("bar.poison_test_key"));
    }

    #[test]
    fn test_get_default_returns_config_value_before_and_after_set() -> Result<(), LuaError> {
        let cfg = serde_json::json!({
            "bar": { "geometry": { "height": 36 }, "format_preset": "compact" },
            "appearance": { "darkMode": true }
        });
        let (engine, _config_file, dir) = isolated_with_config("get_default", cfg);

        assert_eq!(engine.get_default("bar.geometry.height"), Some(JsonValue::from(36)));
        assert_eq!(engine.get_default("barHeight"), Some(JsonValue::from(36)));
        assert_eq!(engine.get_default("appearance.darkMode"), Some(JsonValue::Bool(true)));
        assert_eq!(engine.get_default("bar.nonexistent"), None);

        engine.set("bar.geometry.height", JsonValue::from(48)).unwrap();
        engine.set("appearance.darkMode", JsonValue::Bool(false)).unwrap();
        engine.set("bar.runtime_only", JsonValue::from("abc")).unwrap();

        assert_eq!(engine.get("bar.geometry.height"), Some(JsonValue::from(48)));
        assert_eq!(engine.get_default("bar.geometry.height"), Some(JsonValue::from(36)));
        assert_eq!(engine.get_default("appearance.darkMode"), Some(JsonValue::Bool(true)));
        assert_eq!(engine.get_default("bar.runtime_only"), None);

        let lua = Lua::new();
        let zenith_tbl = lua.create_table()?;
        setup_storage_bindings(&lua, &zenith_tbl, Arc::new(engine))?;
        lua.globals().set("Zenith", zenith_tbl)?;

        let out: String = lua
            .load(
                r#"
            local S = Zenith.Storage
            local before = tostring(S.get("bar.geometry.height")) .. ":" .. tostring(S.get_default("bar.geometry.height"))
            S.set("bar.geometry.height", 52)
            local after = tostring(S.get("bar.geometry.height")) .. ":" .. tostring(S.get_default("bar.geometry.height"))
            local missing = tostring(S.get_default("bar.runtime_only")) .. ":" .. tostring(S.get_default("missing.key"))
            return before .. "|" .. after .. "|" .. missing
        "#,
            )
            .eval()?;
        assert_eq!(out, "48:36|52:36|nil:nil");

        let _ = fs::remove_dir_all(dir);
        Ok(())
    }
}
