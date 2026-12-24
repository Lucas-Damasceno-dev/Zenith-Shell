use std::collections::HashMap;
use std::collections::hash_map::DefaultHasher;
use std::hash::{Hash, Hasher};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, PoisonError, RwLock};
use std::time::{Duration, Instant};

use mlua::prelude::*;
use tracing::info;
use zenith_layout::UiNode;

pub mod async_bridge;
pub mod native_actions;
pub mod reactive;
mod services_bindings;
pub mod spawner;
pub mod storage;
pub mod worker;
pub use async_bridge::{poll_async_completions, setup_async_bridge};
pub use reactive::{BoundProperty, EffectId, MountedTree, NodeBinding, ReactiveGraph, SignalId};
pub use spawner::{build_detached_command, parse_command_line, spawn_detached};
pub use storage::StorageEngine;
pub use worker::{TaskCompletion, TaskOutput, WorkerThreadPool};

pub mod security;
pub use security::{LockoutManager, SecurePasswordBuffer};

/// Core reactive system signal IDs tracked by LuauRuntime.
#[derive(Clone, Copy, Debug)]
pub struct SystemSignals {
    pub time: SignalId,
    pub date: SignalId,
    pub cpu: SignalId,
    pub memory: SignalId,
    pub active_window: SignalId,
    pub brightness: SignalId,
    pub keyboard: SignalId,
}

type ModuleFileEntry = (
    std::path::PathBuf,
    Option<std::time::SystemTime>,
    u64,
    std::rc::Rc<Vec<u8>>,
);

thread_local! {
    /// Bytecode Luau por hash do código-fonte (sobrevive a `clear_module_cache`).
    static MODULE_BYTECODE: std::cell::RefCell<HashMap<u64, std::rc::Rc<Vec<u8>>>> = std::cell::RefCell::new(HashMap::new());
    /// Cache de resolução de arquivo + mtime/tamanho → bytecode para `Zenith.import` (1 `stat` por módulo no hot-reload).
    static MODULE_FILE_CACHE: std::cell::RefCell<HashMap<String, ModuleFileEntry>> = std::cell::RefCell::new(HashMap::new());
}

/// Compila (ou reaproveita) o bytecode de um módulo `Zenith.import`.
fn compiled_module_bytecode(source: &str) -> Result<std::rc::Rc<Vec<u8>>, LuaError> {
    let mut hasher = DefaultHasher::new();
    source.hash(&mut hasher);
    let key = hasher.finish();
    if let Some(hit) = MODULE_BYTECODE.with(|c| c.borrow().get(&key).cloned()) {
        return Ok(hit);
    }
    let bytecode = std::rc::Rc::new(mlua::chunk::Compiler::new().compile(source)?);
    MODULE_BYTECODE.with(|c| {
        let mut cache = c.borrow_mut();
        // Teto simples: edições sucessivas não acumulam versões antigas indefinidamente
        if cache.len() > 512 {
            cache.clear();
        }
        cache.insert(key, bytecode.clone());
    });
    Ok(bytecode)
}

/// Orçamento padrão por entrada na VM (render de árvore, callback, eval): interrompe loops
/// infinitos sem congelar o event loop Wayland. O `pcall` do script não suprime a interrupção.
pub const DEFAULT_LUAU_BUDGET: Duration = Duration::from_millis(1000);
/// Teto do heap Luau (a shell clean slate usa poucos MB).
pub const LUAU_MEMORY_LIMIT: usize = 128 * 1024 * 1024;

/// Prazo de execução compartilhado com o callback de interrupção da VM Luau.
struct ExecBudget {
    base: Instant,
    deadline_ns: AtomicU64,
    budget_ns: AtomicU64,
}

impl ExecBudget {
    fn new(budget: Duration) -> Self {
        Self { base: Instant::now(), deadline_ns: AtomicU64::new(0), budget_ns: AtomicU64::new(budget.as_nanos() as u64) }
    }

    fn now_ns(&self) -> u64 {
        self.base.elapsed().as_nanos() as u64 + 1
    }

    /// Arma o prazo na entrada mais externa; chamadas aninhadas reutilizam o prazo vigente.
    fn arm(self: &Arc<Self>) -> Option<BudgetGuard> {
        let deadline = self.now_ns() + self.budget_ns.load(Ordering::Relaxed);
        self.deadline_ns
            .compare_exchange(0, deadline, Ordering::AcqRel, Ordering::Relaxed)
            .ok()
            .map(|_| BudgetGuard(self.clone()))
    }

    fn exceeded(&self) -> bool {
        let d = self.deadline_ns.load(Ordering::Acquire);
        d != 0 && self.now_ns() > d
    }
}

struct BudgetGuard(Arc<ExecBudget>);

impl Drop for BudgetGuard {
    fn drop(&mut self) {
        self.0.deadline_ns.store(0, Ordering::Release);
    }
}

/// Runtime environment executing user Luau configs.
pub struct LuauRuntime {
    lua: Lua,
    exec_budget: Arc<ExecBudget>,
    /// Grafo reativo vive na thread da VM Luau (não é Send/Sync): Rc, não Arc.
    pub reactive: std::rc::Rc<ReactiveGraph>,
    pub worker_pool: Arc<WorkerThreadPool>,
    pub storage: Arc<StorageEngine>,
    pub is_idle: Arc<AtomicBool>,
    pub close_requested: Arc<AtomicBool>,
    /// Ações do engine pedidas por callbacks Luau (`Zenith.action`), drenadas pelo app Wayland após o clique
    pub requested_actions: Arc<std::sync::Mutex<Vec<String>>>,
    search_query: Arc<RwLock<String>>,
    selected_index: Arc<RwLock<usize>>,
    current_output: Arc<RwLock<String>>,
    current_geometry: Arc<RwLock<(u32, u32)>>,
    script_cache: Arc<RwLock<HashMap<u64, mlua::RegistryKey>>>,
    focused_input_id: Arc<RwLock<Option<String>>>,
    input_buffers: Arc<RwLock<HashMap<String, String>>>,
    editor_engines: Arc<RwLock<HashMap<String, zenith_layout::TextEditorEngine>>>,
    pub lock_password: Arc<RwLock<SecurePasswordBuffer>>,
    pub lockout: Arc<RwLock<LockoutManager>>,
    pub system_signals: SystemSignals,
    /// false em `new_isolated()`: cliques nas ações `cmd:`/`copy:`/`open:` não lançam processos (testes)
    pub spawn_enabled: bool,
}

/// Chave de contagem de uso de um `exec` do Launcher: bytes fora de `[A-Za-z0-9_-]` viram `_`
/// (mesma regra do Luau: `string.gsub(exec, "[^%w_%-]", "_")`), no máximo 64 bytes.
pub fn launch_count_key(exec: &str) -> String {
    exec.bytes()
        .take(64)
        .map(|b| if b.is_ascii_alphanumeric() || b == b'_' || b == b'-' { b as char } else { '_' })
        .collect()
}

impl LuauRuntime {
    /// Initialize the Luau virtual machine with Zenith standard library bindings.
    pub fn new() -> Result<Self, LuaError> {
        Self::with_storage(StorageEngine::new(None))
    }

    /// Runtime com storage isolado em diretório temporário (testes e HeadlessEngine).
    pub fn new_isolated() -> Result<Self, LuaError> {
        let mut runtime = Self::with_storage(StorageEngine::new_isolated())?;
        runtime.spawn_enabled = false;
        // Testes avaliam overlays e acionam handlers de verdade: Zenith.spawn/exec não podem
        // lançar processos no desktop de quem roda a suíte (scripts de wallpaper, xdg-open, matugen...).
        runtime
            .lua
            .load(
                r#"local function no_process() return Zenith.Promise.resolve({ stdout = "", stderr = "", code = 0 }) end
                Zenith.spawn = no_process
                Zenith.exec = no_process
                Zenith.dispatch = function() end"#,
            )
            .exec()?;
        // Ações nativas (BlueZ/NM/PipeWire/MPRIS) também não tocam o desktop real nos testes
        let services: LuaTable = runtime.lua.globals().get::<LuaTable>("Zenith")?.get("Services")?;
        let inert = runtime
            .lua
            .load("return function() return Zenith.Promise.resolve(nil) end")
            .eval::<LuaFunction>()?;
        for name in native_actions::MUTATING_ACTIONS {
            services.set(*name, inert.clone())?;
        }
        Ok(runtime)
    }

    /// Initialize the Luau VM backed by the given storage engine.
    pub fn with_storage(storage: StorageEngine) -> Result<Self, LuaError> {
        let lua = Lua::new();
        // Isolamento de recursos: heap limitado + interrupção por prazo (loop infinito em widget).
        lua.set_memory_limit(LUAU_MEMORY_LIMIT)?;
        let exec_budget = Arc::new(ExecBudget::new(DEFAULT_LUAU_BUDGET));
        let interrupt_budget = exec_budget.clone();
        lua.set_interrupt(move |_| {
            if interrupt_budget.exceeded() {
                Err(LuaError::runtime("Zenith: script Luau excedeu o orçamento de execução (loop infinito?)"))
            } else {
                Ok(mlua::VmState::Continue)
            }
        });
        let is_idle = Arc::new(AtomicBool::new(false));
        let close_requested = Arc::new(AtomicBool::new(false));
        let requested_actions: Arc<std::sync::Mutex<Vec<String>>> = Arc::new(std::sync::Mutex::new(Vec::new()));
        let storage = Arc::new(storage);
        let search_query = Arc::new(RwLock::new(String::new()));
        let selected_index = Arc::new(RwLock::new(1usize));
        let current_output = Arc::new(RwLock::new("default".to_string()));
        let current_geometry = Arc::new(RwLock::new((1366u32, 768u32)));
        let focused_input_id = Arc::new(RwLock::new(None));
        let input_buffers = Arc::new(RwLock::new(HashMap::new()));
        let editor_engines = Arc::new(RwLock::new(HashMap::new()));
        let reactive = std::rc::Rc::new(crate::reactive::ReactiveGraph::new());
        let lock_password = Arc::new(RwLock::new(SecurePasswordBuffer::new()));
        let lockout = Arc::new(RwLock::new(LockoutManager::new()));


        // Inject global `Zenith` module
        let zenith_table = lua.create_table()?;

        let co_clone1 = current_output.clone();
        let get_co_fn = lua.create_function(move |_, ()| {
            let out = co_clone1.read().unwrap_or_else(PoisonError::into_inner).clone();
            Ok(out)
        })?;
        zenith_table.set("current_output", get_co_fn.clone())?;
        zenith_table.set("get_current_output", get_co_fn)?;

        let co_clone2 = current_output.clone();
        let set_co_fn = lua.create_function(move |_, out: String| {
            *co_clone2.write().unwrap_or_else(PoisonError::into_inner) = out;
            Ok(())
        })?;
        zenith_table.set("set_current_output", set_co_fn)?;

        let geom_clone1 = current_geometry.clone();
        let co_clone_screen = current_output.clone();
        let screen_fn = lua.create_function(move |lua, ()| {
            let tbl = lua.create_table()?;
            let (w, h) = *geom_clone1.read().unwrap_or_else(PoisonError::into_inner);
            tbl.set("name", co_clone_screen.read().unwrap_or_else(PoisonError::into_inner).clone())?;
            tbl.set("width", w)?;
            tbl.set("height", h)?;
            Ok(tbl)
        })?;
        zenith_table.set("Screen", screen_fn.clone())?;
        zenith_table.set("screen", screen_fn.clone())?;
        zenith_table.set("viewport", screen_fn)?;

        let sq_clone1 = search_query.clone();
        let get_sq_fn = lua.create_function(move |_, ()| {
            let q = sq_clone1.read().unwrap_or_else(PoisonError::into_inner).clone();
            Ok(q)
        })?;
        zenith_table.set("get_search_query", get_sq_fn)?;

        let sq_clone2 = search_query.clone();
        let storage_sq = storage.clone();
        let set_sq_fn = lua.create_function(move |lua, q: String| {
            *sq_clone2.write().unwrap_or_else(PoisonError::into_inner) = q.clone();
            let val = serde_json::Value::String(q.clone());
            let _ = storage_sq.set("search_query", val);
            if let Ok(func) = lua.globals().get::<mlua::Function>("__zenith_on_storage_change") {
                if let Ok(ls) = lua.create_string(&q) {
                    let _ = func.call::<()>(("search_query", mlua::Value::String(ls)));
                }
            }
            Ok(())
        })?;
        zenith_table.set("set_search_query", set_sq_fn)?;

        let si_clone1 = selected_index.clone();
        let get_si_fn = lua.create_function(move |_, ()| {
            let idx = *si_clone1.read().unwrap_or_else(PoisonError::into_inner);
            Ok(idx)
        })?;
        zenith_table.set("get_selected_index", get_si_fn)?;

        let si_clone2 = selected_index.clone();
        let storage_si = storage.clone();
        let set_si_fn = lua.create_function(move |lua, idx: usize| {
            *si_clone2.write().unwrap_or_else(PoisonError::into_inner) = idx;
            let val = serde_json::Value::Number(serde_json::Number::from(idx));
            let _ = storage_si.set("selected_index", val);
            if let Ok(func) = lua.globals().get::<mlua::Function>("__zenith_on_storage_change") {
                let _ = func.call::<()>(("selected_index", mlua::Value::Integer(idx as i64)));
            }
            Ok(())
        })?;
        zenith_table.set("set_selected_index", set_si_fn)?;

        let foc_clone1 = focused_input_id.clone();
        let get_foc_fn = lua.create_function(move |_, ()| {
            let id = foc_clone1.read().unwrap_or_else(PoisonError::into_inner).clone();
            Ok(id)
        })?;
        zenith_table.set("get_focused_input", get_foc_fn.clone())?;
        zenith_table.set("get_focus", get_foc_fn)?;

        let foc_clone2 = focused_input_id.clone();
        let set_foc_fn = lua.create_function(move |_, id_opt: Option<String>| {
            *foc_clone2.write().unwrap_or_else(PoisonError::into_inner) = id_opt;
            Ok(())
        })?;
        zenith_table.set("set_focused_input", set_foc_fn.clone())?;
        zenith_table.set("set_focus", set_foc_fn)?;

        let buf_clone1 = input_buffers.clone();
        let get_buf_fn = lua.create_function(move |_, id: String| {
            let text = buf_clone1.read().unwrap_or_else(PoisonError::into_inner).get(&id).cloned().unwrap_or_default();
            Ok(text)
        })?;
        zenith_table.set("get_input_text", get_buf_fn)?;

        let buf_clone2 = input_buffers.clone();
        let set_buf_fn = lua.create_function(move |_, (id, text): (String, String)| {
            buf_clone2.write().unwrap_or_else(PoisonError::into_inner).insert(id, text);
            Ok(())
        })?;
        zenith_table.set("set_input_text", set_buf_fn)?;

        // LockScreen Secure Password & Anti-Brute-Force Bindings
        let lp_clone1 = lock_password.clone();
        let lock_len_fn = lua.create_function(move |_, ()| {
            let len = lp_clone1.read().unwrap_or_else(PoisonError::into_inner).len();
            Ok(len)
        })?;
        zenith_table.set("lock_pass_len", lock_len_fn.clone())?;
        zenith_table.set("get_lock_password_len", lock_len_fn.clone())?;

        let lp_clone2 = lock_password.clone();
        let lock_disp_fn = lua.create_function(move |_, ()| {
            let len = lp_clone2.read().unwrap_or_else(PoisonError::into_inner).len();
            if len > 0 {
                Ok(format!("{}▎", "● ".repeat(len)))
            } else {
                Ok("Enter password to unlock...▎".to_string())
            }
        })?;
        zenith_table.set("lock_pass_display", lock_disp_fn.clone())?;

        let lo_clone1 = lockout.clone();
        let is_locked_fn = lua.create_function(move |_, ()| {
            Ok(lo_clone1.read().unwrap_or_else(PoisonError::into_inner).is_locked_out())
        })?;
        zenith_table.set("is_locked_out", is_locked_fn.clone())?;

        let lo_clone2 = lockout.clone();
        let lock_rem_fn = lua.create_function(move |_, ()| {
            Ok(lo_clone2.read().unwrap_or_else(PoisonError::into_inner).remaining_lockout_secs())
        })?;
        zenith_table.set("lockout_remaining_secs", lock_rem_fn.clone())?;

        let sec_table = lua.create_table()?;
        sec_table.set("pass_length", lock_len_fn)?;
        sec_table.set("get_display_dots", lock_disp_fn)?;
        sec_table.set("is_locked_out", is_locked_fn)?;
        sec_table.set("remaining_lockout_secs", lock_rem_fn)?;
        zenith_table.set("Security", sec_table)?;

        let user_fn = lua.create_function(|_, ()| {
            static CACHED_USER: std::sync::OnceLock<String> = std::sync::OnceLock::new();
            let user = CACHED_USER.get_or_init(|| {
                std::env::var("USER").unwrap_or_else(|_| "Zenith User".to_string())
            });
            Ok(user.clone())
        })?;

        zenith_table.set("user", user_fn.clone())?;
        zenith_table.set("User", user_fn)?;

        let host_fn = lua.create_function(|_, ()| {
            static CACHED_HOST: std::sync::OnceLock<String> = std::sync::OnceLock::new();
            let host = CACHED_HOST.get_or_init(|| {
                std::fs::read_to_string("/etc/hostname")
                    .map(|s| s.trim().to_string())
                    .or_else(|_| std::env::var("HOSTNAME"))
                    .unwrap_or_else(|_| "zenith".to_string())
            });
            Ok(host.clone())
        })?;

        zenith_table.set("host", host_fn.clone())?;
        zenith_table.set("hostname", host_fn)?;

        // Zenith.env(key) -> string? (safe non-secret desktop environment variables)
        let env_fn = lua.create_function(|_, key: String| -> mlua::Result<Option<String>> {
            let allowed = matches!(
                key.as_str(),
                "HOME"
                    | "TERMINAL"
                    | "USER"
                    | "XDG_CONFIG_HOME"
                    | "XDG_DATA_HOME"
                    | "XDG_STATE_HOME"
                    | "XDG_CACHE_HOME"
                    | "XDG_RUNTIME_DIR"
            );
            if !allowed {
                return Ok(None);
            }
            Ok(std::env::var(&key).ok().filter(|s| !s.trim().is_empty()))
        })?;
        zenith_table.set("env", env_fn)?;

        // Zenith.file_exists(path) -> boolean (expands leading `~/`)
        let file_exists_fn = lua.create_function(|_, raw_path: String| -> mlua::Result<bool> {
            let trimmed = raw_path.trim();
            if trimmed.is_empty() {
                return Ok(false);
            }
            let expanded = if let Some(rest) = trimmed.strip_prefix("~/") {
                if let Ok(home) = std::env::var("HOME") {
                    std::path::PathBuf::from(home).join(rest)
                } else {
                    std::path::PathBuf::from(trimmed)
                }
            } else if trimmed == "~" {
                std::env::var("HOME")
                    .map(std::path::PathBuf::from)
                    .unwrap_or_else(|_| std::path::PathBuf::from(trimmed))
            } else {
                std::path::PathBuf::from(trimmed)
            };
            Ok(expanded.exists())
        })?;
        zenith_table.set("file_exists", file_exists_fn)?;

        // Zenith.rgba(r, g, b, a)
        let rgba_fn = lua.create_function(|lua, (r, g, b, a): (u8, u8, u8, Option<u8>)| {
            let table = lua.create_table()?;
            table.set("__type", "Color")?;
            table.set("r", r)?;
            table.set("g", g)?;
            table.set("b", b)?;
            table.set("a", a.unwrap_or(255))?;
            Ok(table)
        })?;
        zenith_table.set("rgba", rgba_fn)?;

        // Zenith.hex(str, alpha_override)
        let hex_fn = lua.create_function(|lua, (hex_opt, alpha_opt): (Option<String>, Option<u8>)| {
            let table = lua.create_table()?;
            let hex = hex_opt.unwrap_or_else(|| "#ffffff".to_string());
            let hex_clean = hex.trim_start_matches('#');
            let (r, g, b, mut a) = if hex_clean.len() == 6 {
                let r = u8::from_str_radix(&hex_clean[0..2], 16).unwrap_or(0);
                let g = u8::from_str_radix(&hex_clean[2..4], 16).unwrap_or(0);
                let b = u8::from_str_radix(&hex_clean[4..6], 16).unwrap_or(0);
                (r, g, b, 255)
            } else if hex_clean.len() == 8 {
                let r = u8::from_str_radix(&hex_clean[0..2], 16).unwrap_or(0);
                let g = u8::from_str_radix(&hex_clean[2..4], 16).unwrap_or(0);
                let b = u8::from_str_radix(&hex_clean[4..6], 16).unwrap_or(0);
                let a = u8::from_str_radix(&hex_clean[6..8], 16).unwrap_or(255);
                (r, g, b, a)
            } else {
                (255, 255, 255, 255)
            };
            if let Some(alpha) = alpha_opt {
                a = alpha;
            }
            table.set("__type", "Color")?;
            table.set("r", r)?;
            table.set("g", g)?;
            table.set("b", b)?;
            table.set("a", a)?;
            Ok(table)
        })?;
        zenith_table.set("hex", hex_fn)?;

        // Zenith.Box(props)
        let box_fn = lua.create_function(|_, props: LuaTable| {
            props.set("__type", "Box")?;
            Ok(props)
        })?;
        zenith_table.set("Box", box_fn)?;

        // Zenith.Window(props)
        let window_fn = lua.create_function(|_, props: LuaTable| {
            props.set("__type", "Window")?;
            Ok(props)
        })?;
        zenith_table.set("Window", window_fn)?;

        // Zenith.Spring(initial, target, stiffness, damping)
        let spring_fn = lua.create_function(|lua, (initial, target, stiffness, damping): (f32, f32, Option<f32>, Option<f32>)| {
            let mut anim = zenith_core::SpringAnimation::new(initial, target);
            if let Some(k) = stiffness {
                anim.config.stiffness = k;
            }
            if let Some(c) = damping {
                anim.config.damping = c;
            }
            let table = lua.create_table()?;
            table.set("current", anim.current)?;
            table.set("target", anim.target)?;
            table.set("is_settled", anim.is_settled())?;
            Ok(table)
        })?;
        zenith_table.set("Spring", spring_fn)?;

        // Zenith.signal(initial_value) and Zenith.Signal
        let reactive_sig = reactive.clone();
        let signal_fn = lua.create_function(move |lua, initial: LuaValue| {
            let sig_id = crate::reactive::ReactiveGraph::next_signal_id();
            reactive_sig.register_tree_signal(sig_id);
            let sig_tbl = lua.create_table()?;
            sig_tbl.set("__type", "Signal")?;
            sig_tbl.set("__signal_id", sig_id)?;
            sig_tbl.set("value", initial.clone())?;

            let val_holder = std::rc::Rc::new(std::cell::RefCell::new(initial));

            let v1 = val_holder.clone();
            let r1 = reactive_sig.clone();
            let get_fn = lua.create_function(move |_, _self: Option<LuaValue>| {
                r1.track_access(sig_id);
                Ok(v1.borrow().clone())
            })?;
            sig_tbl.set("get", get_fn)?;

            let sig_clone = sig_tbl.clone();
            let v2 = val_holder.clone();
            let r2 = reactive_sig.clone();
            let set_fn = lua.create_function(move |lua, (first, second): (LuaValue, Option<LuaValue>)| {
                let new_val = second.unwrap_or(first);
                *v2.borrow_mut() = new_val.clone();
                let _ = sig_clone.set("value", new_val.clone());
                let sig_val = match &new_val {
                    LuaValue::Number(n) => crate::reactive::SignalValue::Float(*n as f32),
                    LuaValue::Integer(i) => crate::reactive::SignalValue::Float(*i as f32),
                    LuaValue::String(s) => crate::reactive::SignalValue::Text(s.to_string_lossy()),
                    LuaValue::Boolean(b) => crate::reactive::SignalValue::Boolean(*b),
                    _ => crate::reactive::SignalValue::Text(String::new()),
                };
                r2.notify_signal_value_change(lua, sig_id, sig_val);
                Ok(())
            })?;
            sig_tbl.set("set", set_fn.clone())?;

            let v3 = val_holder.clone();
            let r3 = reactive_sig.clone();
            let call_fn = lua.create_function(move |_, _self: LuaValue| {
                r3.track_access(sig_id);
                Ok(v3.borrow().clone())
            })?;

            let v4 = val_holder.clone();
            let r4 = reactive_sig.clone();
            let index_fn = lua.create_function(move |_, (tbl, key): (LuaTable, String)| {
                if key == "value" {
                    r4.track_access(sig_id);
                    return Ok(v4.borrow().clone());
                }
                tbl.raw_get::<LuaValue>(key)
            })?;

            let mt = lua.create_table()?;
            mt.set("__call", call_fn)?;
            mt.set("__index", index_fn)?;
            let _ = sig_tbl.set_metatable(Some(mt));

            // Returns tuple (Signal, setter) per specification
            Ok(mlua::MultiValue::from_vec(vec![LuaValue::Table(sig_tbl), LuaValue::Function(set_fn)]))
        })?;
        zenith_table.set("Signal", signal_fn.clone())?;
        zenith_table.set("signal", signal_fn)?;

        // Zenith.effect(callback) and Zenith.Effect
        let reactive_eff = reactive.clone();
        let effect_fn = lua.create_function(move |lua, callback: LuaFunction| {
            reactive_eff.register_effect(lua, callback)?;
            Ok(())
        })?;
        zenith_table.set("Effect", effect_fn.clone())?;
        zenith_table.set("effect", effect_fn)?;

        // Zenith.batch(callback) and Zenith.Batch
        let reactive_batch = reactive.clone();
        let batch_fn = lua.create_function(move |lua, callback: LuaFunction| {
            reactive_batch.batch(lua, || {
                callback.call::<()>(())
            })?;
            Ok(())
        })?;
        zenith_table.set("Batch", batch_fn.clone())?;
        zenith_table.set("batch", batch_fn)?;

        // Zenith.Signals (reactive system getters)
        let signals_table = lua.create_table()?;

        let (initial_time, initial_date) = zenith_services::SystemService::current_time();
        let initial_cpu = format!("{}%", zenith_services::SystemService::cpu_snapshot().percent);
        let initial_ram = format!("{}%", zenith_services::SystemService::memory_snapshot().percent);
        let initial_win = zenith_services::HyprlandService::active_window_snapshot().title;
        let initial_bright = format!("{}%", zenith_services::BrightnessService::get_brightness().percent);
        let initial_kb = zenith_services::HyprlandService::active_layout();

        let sig_time_id = crate::reactive::ReactiveGraph::next_signal_id();
        let sig_date_id = crate::reactive::ReactiveGraph::next_signal_id();
        let sig_cpu_id = crate::reactive::ReactiveGraph::next_signal_id();
        let sig_ram_id = crate::reactive::ReactiveGraph::next_signal_id();
        let sig_win_id = crate::reactive::ReactiveGraph::next_signal_id();
        let sig_bright_id = crate::reactive::ReactiveGraph::next_signal_id();
        let sig_kb_id = crate::reactive::ReactiveGraph::next_signal_id();

        let system_signals = SystemSignals {
            time: sig_time_id,
            date: sig_date_id,
            cpu: sig_cpu_id,
            memory: sig_ram_id,
            active_window: sig_win_id,
            brightness: sig_bright_id,
            keyboard: sig_kb_id,
        };

        let time_sig = Self::make_str_system_signal(&lua, &reactive, sig_time_id, &initial_time)?;
        signals_table.set("Time", time_sig.clone())?;
        signals_table.set("time", time_sig)?;

        let date_sig = Self::make_str_system_signal(&lua, &reactive, sig_date_id, &initial_date)?;
        signals_table.set("Date", date_sig.clone())?;
        signals_table.set("date", date_sig)?;

        let cpu_sig = Self::make_str_system_signal(&lua, &reactive, sig_cpu_id, &initial_cpu)?;
        signals_table.set("Cpu", cpu_sig.clone())?;
        signals_table.set("cpu", cpu_sig)?;

        let ram_sig = Self::make_str_system_signal(&lua, &reactive, sig_ram_id, &initial_ram)?;
        signals_table.set("Memory", ram_sig.clone())?;
        signals_table.set("memory", ram_sig)?;

        let win_sig = Self::make_str_system_signal(&lua, &reactive, sig_win_id, &initial_win)?;
        signals_table.set("ActiveWindow", win_sig.clone())?;
        signals_table.set("active_window", win_sig)?;

        let bright_sig = Self::make_str_system_signal(&lua, &reactive, sig_bright_id, &initial_bright)?;
        signals_table.set("Brightness", bright_sig.clone())?;
        signals_table.set("brightness", bright_sig)?;

        let idle_bool_sig = is_idle.clone();
        let idle_sig = lua.create_function(move |_, ()| {
            Ok(idle_bool_sig.load(Ordering::Relaxed))
        })?;
        signals_table.set("Idle", idle_sig.clone())?;
        signals_table.set("idle", idle_sig.clone())?;
        signals_table.set("IsIdle", idle_sig.clone())?;
        signals_table.set("is_idle", idle_sig)?;

        let kb_sig_tbl = Self::make_str_system_signal(&lua, &reactive, sig_kb_id, &initial_kb)?;
        signals_table.set("Keyboard", kb_sig_tbl.clone())?;
        signals_table.set("keyboard", kb_sig_tbl)?;

        let kb_fn = lua.create_function(|_, ()| {
            Ok(zenith_services::HyprlandService::active_layout())
        })?;
        signals_table.set("KeyboardLayout", kb_fn.clone())?;
        signals_table.set("keyboard_layout", kb_fn)?;

        zenith_table.set("Signals", signals_table)?;

        // Zenith.Text(props)
        let text_fn = lua.create_function(|_, props: LuaTable| {
            props.set("__type", "Text")?;
            Ok(props)
        })?;
        zenith_table.set("Text", text_fn)?;

        // Zenith.TextInput(props)
        let text_input_fn = lua.create_function(|_, props: LuaTable| {
            props.set("__type", "TextInput")?;
            Ok(props)
        })?;
        zenith_table.set("TextInput", text_input_fn.clone())?;
        zenith_table.set("text_input", text_input_fn)?;

        // Zenith.Image(props)
        let image_fn = lua.create_function(|_, props: LuaTable| {
            props.set("__type", "Image")?;
            Ok(props)
        })?;
        zenith_table.set("Image", image_fn.clone())?;
        zenith_table.set("image", image_fn)?;

        // Zenith.Shader(props)
        let shader_fn = lua.create_function(|_, props: LuaTable| {
            props.set("__type", "Shader")?;
            Ok(props)
        })?;
        zenith_table.set("Shader", shader_fn.clone())?;
        zenith_table.set("shader", shader_fn)?;

        // Zenith.Slider(props)
        let slider_fn = lua.create_function(|_, props: LuaTable| {
            props.set("__type", "Slider")?;
            Ok(props)
        })?;
        zenith_table.set("Slider", slider_fn.clone())?;
        zenith_table.set("slider", slider_fn)?;

        // Zenith.Switch(props)
        let switch_fn = lua.create_function(|_, props: LuaTable| {
            props.set("__type", "Switch")?;
            Ok(props)
        })?;
        zenith_table.set("Switch", switch_fn.clone())?;
        zenith_table.set("switch", switch_fn)?;

        // Zenith.VirtualList(props)
        let virtual_list_fn = lua.create_function(|_, props: LuaTable| {
            props.set("__type", "VirtualList")?;
            Ok(props)
        })?;
        zenith_table.set("VirtualList", virtual_list_fn.clone())?;
        zenith_table.set("virtual_list", virtual_list_fn)?;

        // Zenith.Services & Zenith.Theme (modularizados em services_bindings.rs)
        services_bindings::register_services_bindings(
            &lua,
            &zenith_table,
            &storage,
            &current_geometry,
            &current_output,
            &is_idle,
        )?;

        // Zenith.dispatch(dispatcher, arg)
        let dispatch_fn = lua.create_function(|_, (dispatcher, arg): (String, LuaValue)| {
            let arg_str = match arg {
                LuaValue::String(s) => s.to_str()?.to_string(),
                LuaValue::Integer(i) => i.to_string(),
                LuaValue::Number(n) => (n as i64).to_string(),
                LuaValue::Boolean(b) => b.to_string(),
                _ => String::new(),
            };
            if let Err(e) = zenith_services::CompositorService::dispatch(&dispatcher, &arg_str) {
                tracing::error!("Zenith.dispatch error: {}", e);
            }
            Ok(())
        })?;
        zenith_table.set("dispatch", dispatch_fn)?;

        // Zenith.exec(command)
        let exec_fn = lua.create_function(|_, cmd: String| {
            let _ = spawner::spawn_detached(&cmd);
            Ok(())
        })?;
        zenith_table.set("exec", exec_fn)?;

        // Zenith.close() - in-process request flag (zero disk/socket blocking)
        let close_req = close_requested.clone();
        let close_fn = lua.create_function(move |_, ()| {
            close_req.store(true, Ordering::Release);
            Ok(())
        })?;
        zenith_table.set("close", close_fn)?;

        // Zenith.action("popup:toggle:X") - pede ao engine uma ação de clique a partir de um callback Luau
        let actions_req = requested_actions.clone();
        let action_fn = lua.create_function(move |_, action: String| {
            let mut q = actions_req.lock().unwrap_or_else(PoisonError::into_inner);
            q.push(action);
            Ok(())
        })?;
        zenith_table.set("action", action_fn)?;

        // In-memory module cache for Zenith.import
        let modules_cache = lua.create_table()?;
        lua.globals().set("__zenith_modules", modules_cache)?;

        // Zenith.import(module_path)
        let import_fn = lua.create_function(|lua, path: String| {
            let modules_tbl: LuaTable = lua.globals().get("__zenith_modules")?;
            if let Ok(cached) = modules_tbl.get::<LuaValue>(path.as_str()) {
                if !matches!(cached, LuaValue::Nil) {
                    return Ok(cached);
                }
            }

            static CONFIG_BASE_DIRS: std::sync::OnceLock<Vec<std::path::PathBuf>> = std::sync::OnceLock::new();
            let base_dirs = CONFIG_BASE_DIRS.get_or_init(|| {
                let dirs = zenith_core::paths::config_dirs();
                if dirs.is_empty() { vec![std::path::PathBuf::from(".")] } else { dirs }
            });

            // Fast-path: se já sabemos o caminho no disco e (mtime, tamanho) não mudaram, pula busca e leitura
            let mut cached_bytecode = MODULE_FILE_CACHE.with(|fc| {
                let cache = fc.borrow();
                let (resolved_path, prev_mtime, prev_len, bc) = cache.get(&path)?;
                let meta = std::fs::metadata(resolved_path).ok()?;
                if meta.len() == *prev_len && meta.modified().ok() == *prev_mtime {
                    Some(bc.clone())
                } else {
                    None
                }
            });

            if cached_bytecode.is_none() {
                let mut found_file: Option<(std::path::PathBuf, String)> = None;
                let direct_path = std::path::Path::new(&path);
                if direct_path.is_file() {
                    if let Ok(c) = std::fs::read_to_string(direct_path) {
                        found_file = Some((direct_path.to_path_buf(), c));
                    }
                }

                if found_file.is_none() {
                    let test_subpaths = [
                        format!("{}.luau", path),
                        format!("{}.lua", path),
                        format!("{}/init.luau", path),
                        format!("{}/init.lua", path),
                        format!("lib/{}.luau", path),
                        format!("lib/{}.lua", path),
                        format!("overlays/{}.luau", path),
                        format!("overlays/{}.lua", path),
                    ];

                    'outer: for base in base_dirs {
                        for s in &test_subpaths {
                            let cand = base.join(s);
                            if cand.is_file() {
                                if let Ok(content) = std::fs::read_to_string(&cand) {
                                    found_file = Some((cand, content));
                                    break 'outer;
                                }
                            }
                        }

                        let widget_name = path.strip_prefix("widgets/").unwrap_or(&path);
                        for domain in &["system", "desktop", "media", "tools", "shared"] {
                            for ext in &["init.luau", "widget.luau", "popup.luau"] {
                                let cand = base.join("widgets").join(domain).join(widget_name).join(ext);
                                if cand.is_file() {
                                    if let Ok(content) = std::fs::read_to_string(&cand) {
                                        found_file = Some((cand, content));
                                        break 'outer;
                                    }
                                }
                            }
                            let cand = base.join("widgets").join(domain).join(format!("{}.luau", widget_name));
                            if cand.is_file() {
                                if let Ok(content) = std::fs::read_to_string(&cand) {
                                    found_file = Some((cand, content));
                                    break 'outer;
                                }
                            }
                        }
                    }
                }

                if let Some((file_path, content)) = found_file {
                    let bc = compiled_module_bytecode(&content)?;
                    let (mtime, len) = std::fs::metadata(&file_path)
                        .map(|m| (m.modified().ok(), m.len()))
                        .unwrap_or((None, 0));
                    MODULE_FILE_CACHE.with(|fc| {
                        let mut cache = fc.borrow_mut();
                        if cache.len() > 512 {
                            cache.clear();
                        }
                        cache.insert(path.clone(), (file_path, mtime, len, bc.clone()));
                    });
                    cached_bytecode = Some(bc);
                }
            }

            if let Some(bytecode) = cached_bytecode {
                let chunk = lua.load(&bytecode[..]).set_name(format!("@{}", path));
                // Modules cached in __zenith_modules outlive individual tree mounts; suspend tree scope
                // while evaluating module top-level so shared module signals/effects are not reaped by clear_tree.
                let prev_tree = crate::reactive::CURRENT_MOUNTING_TREE.with(|t| t.borrow_mut().take());
                let eval_res = chunk.eval::<LuaValue>();
                crate::reactive::CURRENT_MOUNTING_TREE.with(|t| {
                    *t.borrow_mut() = prev_tree;
                });
                let val: LuaValue = eval_res?;
                let _ = modules_tbl.set(path.as_str(), val.clone());
                Ok(val)
            } else {
                Err(LuaError::runtime(format!("Cannot resolve Zenith module '{}'", path)))
            }
        })?;
        zenith_table.set("import", import_fn)?;

        let callbacks_table = lua.create_table()?;
        lua.globals().set("__zenith_callbacks", callbacks_table)?;

        let worker_pool = Arc::new(WorkerThreadPool::new(4));
        setup_async_bridge(&lua, &zenith_table, Arc::clone(&worker_pool))?;
        let services_tbl: LuaTable = zenith_table.get("Services")?;
        native_actions::setup_native_actions(&lua, &services_tbl, Arc::clone(&worker_pool))?;

        storage::setup_storage_bindings(&lua, &zenith_table, Arc::clone(&storage))?;

        lua.globals().set("Zenith", zenith_table)?;

        let script_cache = Arc::new(RwLock::new(HashMap::new()));

        info!("Luau Runtime initialized successfully");
        Ok(Self {
            lua,
            exec_budget,
            reactive,
            worker_pool,
            storage,
            is_idle,
            close_requested,
            requested_actions,
            search_query,
            selected_index,
            current_output,
            current_geometry,
            script_cache,
            focused_input_id,
            input_buffers,
            editor_engines,
            lock_password,
            lockout,
            system_signals,
            spawn_enabled: true,
        })
    }

    /// Efficiently queries and notifies all registered system reactive signals in-place.
    /// Updates bound text and properties on mounted UI trees without Luau VM script re-evaluation.
    pub fn update_system_signals(&self) {
        let _budget = self.exec_budget.arm();
        let (mut t, d) = zenith_services::SystemService::current_time();
        let second_precision = self.storage.get("bar.clock.show_seconds")
            .and_then(|v| v.as_bool())
            .unwrap_or(false);
        if !second_precision && t.len() >= 5 {
            t = t[..5].to_string();
        }
        let c = zenith_services::SystemService::cpu_snapshot();
        let m = zenith_services::SystemService::memory_snapshot();
        let w = zenith_services::HyprlandService::active_window_snapshot();
        let b = zenith_services::BrightnessService::get_brightness();
        let k = zenith_services::HyprlandService::active_layout();

        self.reactive.notify_signal_value_change(&self.lua, self.system_signals.time, crate::reactive::SignalValue::Text(t));
        self.reactive.notify_signal_value_change(&self.lua, self.system_signals.date, crate::reactive::SignalValue::Text(d));
        self.reactive.notify_signal_value_change(&self.lua, self.system_signals.cpu, crate::reactive::SignalValue::Text(format!("{}%", c.percent)));
        self.reactive.notify_signal_value_change(&self.lua, self.system_signals.memory, crate::reactive::SignalValue::Text(format!("{}%", m.percent)));
        self.reactive.notify_signal_value_change(&self.lua, self.system_signals.active_window, crate::reactive::SignalValue::Text(w.title));
        self.reactive.notify_signal_value_change(&self.lua, self.system_signals.brightness, crate::reactive::SignalValue::Text(format!("{}%", b.percent)));
        self.reactive.notify_signal_value_change(&self.lua, self.system_signals.keyboard, crate::reactive::SignalValue::Text(k));
    }

    fn make_str_system_signal(
        lua: &Lua,
        reactive: &std::rc::Rc<crate::reactive::ReactiveGraph>,
        id: SignalId,
        init_val: &str,
    ) -> Result<LuaTable, LuaError> {
        let tbl = lua.create_table()?;
        tbl.set("__type", "Signal")?;
        tbl.set("__signal_id", id)?;
        tbl.set("value", init_val)?;
        reactive.set_signal_value(id, crate::reactive::SignalValue::Text(init_val.to_string()));

        let r_get = reactive.clone();
        let get_fn = lua.create_function(move |_, _self: Option<LuaValue>| {
            r_get.track_access(id);
            if let Some(val) = r_get.get_signal_value(id) {
                Ok(val.as_str().into_owned())
            } else {
                Ok(String::new())
            }
        })?;
        tbl.set("get", get_fn)?;

        let r_call = reactive.clone();
        let call_fn = lua.create_function(move |_, _self: LuaValue| {
            r_call.track_access(id);
            if let Some(val) = r_call.get_signal_value(id) {
                Ok(val.as_str().into_owned())
            } else {
                Ok(String::new())
            }
        })?;

        let r_idx = reactive.clone();
        let index_fn = lua.create_function(move |lua_ctx, (t, key): (LuaTable, String)| {
            if key == "value" {
                r_idx.track_access(id);
                if let Some(val) = r_idx.get_signal_value(id) {
                    return Ok(LuaValue::String(lua_ctx.create_string(&*val.as_str())?));
                }
            }
            t.raw_get::<LuaValue>(key)
        })?;

        let mt = lua.create_table()?;
        mt.set("__call", call_fn)?;
        mt.set("__index", index_fn)?;
        tbl.set_metatable(Some(mt))?;
        Ok(tbl)
    }

    /// Polls completed background workers and triggers Promise resolution callbacks.
    pub fn poll_async_events(&self) -> Result<usize, LuaError> {
        let _budget = self.exec_budget.arm();
        poll_async_completions(&self.lua, &self.worker_pool)
    }

    /// Ajusta o orçamento de execução por entrada na VM (padrão: `DEFAULT_LUAU_BUDGET`).
    pub fn set_execution_budget(&self, budget: Duration) {
        self.exec_budget.budget_ns.store(budget.as_nanos() as u64, Ordering::Relaxed);
    }

    /// Sets an event notifier to wake up the main event loop immediately when an async worker job completes.
    pub fn set_worker_completion_notifier(&self, notifier: Arc<dyn Fn() + Send + Sync>) {
        self.worker_pool.set_completion_notifier(notifier);
    }

    /// Evaluates arbitrary Luau expression or code snippet for Live REPL and diagnostics.
    pub fn eval_code(&self, code: &str) -> Result<String, LuaError> {
        let _budget = self.exec_budget.arm();
        let trimmed = code.trim();
        let attempt = if !trimmed.starts_with("return ") && !trimmed.contains('=') && !trimmed.starts_with("local ") {
            format!("return {}", trimmed)
        } else {
            trimmed.to_string()
        };

        let format_val = |val: LuaValue| -> String {
            match val {
                LuaValue::Nil => "nil".to_string(),
                LuaValue::String(s) => s.to_str().map(|b| b.to_string()).unwrap_or_default(),
                other => {
                    let json_val = crate::storage::lua_to_json(other);
                    serde_json::to_string_pretty(&json_val).unwrap_or_else(|_| format!("{:?}", json_val))
                }
            }
        };

        // 1. Compile as expression or fallback to statement block without executing
        let func = match self.lua.load(&attempt).into_function() {
            Ok(f) => f,
            Err(_) => self.lua.load(trimmed).into_function()?,
        };

        // 2. Execute exactly once
        let val: LuaValue = func.call(())?;
        Ok(format_val(val))
    }

    fn hash_script(s: &str) -> u64 {
        let mut hasher = DefaultHasher::new();
        s.hash(&mut hasher);
        hasher.finish()
    }

    /// Clear loaded module cache and compiled script chunk cache (called during hot-reload).
    pub fn clear_module_cache(&self) {
        if let Ok(tbl) = self.lua.globals().get::<LuaTable>("__zenith_modules") {
            let _ = tbl.clear();
        }
        if let Ok(tbl) = self.lua.globals().get::<LuaTable>("__zenith_callbacks") {
            let _ = tbl.clear();
        }
        for key in ["__zenith_cached_theme", "__zenith_cached_theme_dark", "__zenith_cached_theme_light"] {
            let _ = self.lua.globals().set(key, LuaValue::Nil);
        }
        self.script_cache.write().unwrap_or_else(PoisonError::into_inner).clear();
        self.lua.expire_registry_values();
    }

    /// Checks and resets the close requested flag.
    pub fn check_close_requested(&self) -> bool {
        self.close_requested.swap(false, Ordering::AcqRel)
    }

    /// Drena as ações pedidas por `Zenith.action` desde a última chamada.
    pub fn take_requested_actions(&self) -> Vec<String> {
        let mut q = self.requested_actions.lock().unwrap_or_else(PoisonError::into_inner);
        std::mem::take(&mut *q)
    }

    /// Requests the Wayland app to close active popups/overlays.
    pub fn request_close(&self) {
        self.close_requested.store(true, Ordering::Release);
    }

    /// Clears cached callbacks for a specific UI tree before re-evaluation, preventing memory leaks.
    pub fn clear_tree_callbacks(&self, tree_id: &str) {
        if let Ok(callbacks) = self.lua.globals().get::<LuaTable>("__zenith_callbacks") {
            let _ = callbacks.set(tree_id, LuaValue::Nil);
        }
    }

    /// Completely unmounts a closed UI tree (e.g., dismissed popup or dock), freeing its callbacks,
    /// reactive bindings, tree-local signals, mounted root, and expired Lua registry keys.
    pub fn unmount_tree(&self, tree_id: &str) {
        self.clear_tree_callbacks(tree_id);
        self.reactive.clear_tree(tree_id);
        self.lua.expire_registry_values();
    }

    pub(crate) fn find_callback(lua: &Lua, key: &str) -> Option<LuaFunction> {
        if let Ok(callbacks) = lua.globals().get::<LuaTable>("__zenith_callbacks") {
            if let Ok(f) = callbacks.get::<LuaFunction>(key) {
                return Some(f);
            }
            for (_k, sub_tbl) in callbacks.pairs::<LuaValue, LuaTable>().flatten() {
                if let Ok(f) = sub_tbl.get::<LuaFunction>(key) {
                    return Some(f);
                }
            }
        }
        None
    }

    pub(crate) fn store_callback(lua: &Lua, tree_id: Option<&str>, key: &str, func: LuaFunction) {
        if let Ok(callbacks) = lua.globals().get::<LuaTable>("__zenith_callbacks") {
            let tid = tree_id.unwrap_or("default");
            let target_tbl = if let Ok(sub) = callbacks.get::<LuaTable>(tid) {
                sub
            } else if let Ok(sub) = lua.create_table() {
                let _ = callbacks.set(tid, sub.clone());
                sub
            } else {
                callbacks
            };
            let _ = target_tbl.set(key, func);
        }
    }

    /// Retrieve active current output name from runtime.
    pub fn get_current_output(&self) -> String {
        self.current_output.read().unwrap_or_else(PoisonError::into_inner).clone()
    }

    /// Set active current output name in runtime.
    pub fn set_current_output(&self, name: &str) {
        *self.current_output.write().unwrap_or_else(PoisonError::into_inner) = name.to_string();
    }

    /// Set active current output name and viewport geometry in runtime.
    pub fn set_current_output_geometry(&self, name: &str, width: u32, height: u32) {
        *self.current_output.write().unwrap_or_else(PoisonError::into_inner) = name.to_string();
        *self.current_geometry.write().unwrap_or_else(PoisonError::into_inner) = (width, height);
    }

    /// Retrieve active current viewport dimensions.
    pub fn get_current_viewport(&self) -> (u32, u32) {
        *self.current_geometry.read().unwrap_or_else(PoisonError::into_inner)
    }

    /// Updates the global idle state of the runtime and persists in storage.
    pub fn set_idle(&self, idle: bool) {
        self.is_idle.store(idle, Ordering::Relaxed);
        let _ = self.storage.set("system_idle", serde_json::Value::Bool(idle));
        let _ = self.storage.set("system_activity", serde_json::Value::Bool(!idle));
    }

    /// Returns `true` if system is currently reported as idle.
    pub fn is_idle(&self) -> bool {
        self.is_idle.load(Ordering::Relaxed)
    }

    /// Retrieve active search query string from runtime.
    pub fn get_search_query(&self) -> String {
        self.search_query.read().unwrap_or_else(PoisonError::into_inner).clone()
    }

    /// Set active search query string in runtime.
    pub fn set_search_query(&self, q: &str) {
        *self.search_query.write().unwrap_or_else(PoisonError::into_inner) = q.to_string();
        let val = serde_json::Value::String(q.to_string());
        let _ = self.storage.set("search_query", val.clone());
        self.notify_storage_change("search_query", &val);
        self.set_input_text("launcher_search_input", q);
    }

    /// Retrieve active selected index from runtime.
    pub fn get_selected_index(&self) -> usize {
        *self.selected_index.read().unwrap_or_else(PoisonError::into_inner)
    }

    /// Set active selected index in runtime.
    pub fn set_selected_index(&self, idx: usize) {
        *self.selected_index.write().unwrap_or_else(PoisonError::into_inner) = idx;
        let val = serde_json::Value::Number(serde_json::Number::from(idx));
        let _ = self.storage.set("selected_index", val.clone());
        self.notify_storage_change("selected_index", &val);
    }

    /// Push characters into the volatile zeroized lock password buffer.
    pub fn push_lock_password(&self, s: &str) {
        if self.is_locked_out() {
            return;
        }
        self.lock_password.write().unwrap_or_else(PoisonError::into_inner).push_str(s);
    }

    /// Pop a character from the volatile zeroized lock password buffer.
    pub fn pop_lock_password(&self) {
        self.lock_password.write().unwrap_or_else(PoisonError::into_inner).pop();
    }

    /// Clears and zeroizes the lock password buffer.
    pub fn clear_lock_password(&self) {
        self.lock_password.write().unwrap_or_else(PoisonError::into_inner).clear();
    }

    /// Takes the password for PAM authentication and immediately scrubs the internal buffer.
    pub fn take_lock_password(&self) -> String {
        self.lock_password.write().unwrap_or_else(PoisonError::into_inner).take_password()
    }

    /// Returns length in characters of the current secure lock password.
    pub fn lock_password_len(&self) -> usize {
        self.lock_password.read().unwrap_or_else(PoisonError::into_inner).len()
    }

    /// Checks if authentication is temporarily locked out due to repeated failures.
    pub fn is_locked_out(&self) -> bool {
        self.lockout.read().unwrap_or_else(PoisonError::into_inner).is_locked_out()
    }

    /// Records a failed authentication attempt and returns lockout duration in seconds (if any).
    pub fn record_lock_failure(&self) -> u64 {
        self.lockout.write().unwrap_or_else(PoisonError::into_inner).record_failure()
    }

    /// Notifies registered Luau store signals and bindings of a direct storage mutation.
    pub fn notify_storage_change(&self, key: &str, val: &serde_json::Value) {
        let _budget = self.exec_budget.arm();
        if let Ok(func) = self.lua.globals().get::<mlua::Function>("__zenith_on_storage_change") {
            let lua_val = match val {
                serde_json::Value::Null => mlua::Value::Nil,
                serde_json::Value::Bool(b) => mlua::Value::Boolean(*b),
                serde_json::Value::Number(n) => {
                    if let Some(i) = n.as_i64() {
                        mlua::Value::Integer(i)
                    } else if let Some(f) = n.as_f64() {
                        mlua::Value::Number(f)
                    } else {
                        mlua::Value::Nil
                    }
                }
                serde_json::Value::String(s) => {
                    if let Ok(ls) = self.lua.create_string(s) {
                        mlua::Value::String(ls)
                    } else {
                        mlua::Value::Nil
                    }
                }
                _ => mlua::Value::Nil,
            };
            let _ = func.call::<()>( (key, lua_val) );
        }
    }

    /// Records a successful authentication, resetting failed attempts and lockout timers.
    pub fn record_lock_success(&self) {
        self.lockout.write().unwrap_or_else(PoisonError::into_inner).record_success();
    }

    /// Returns remaining lockout time in seconds.
    pub fn remaining_lockout_secs(&self) -> u64 {
        self.lockout.read().unwrap_or_else(PoisonError::into_inner).remaining_lockout_secs()
    }


    /// Get id of currently focused text input, if any.
    pub fn get_focused_input(&self) -> Option<String> {
        self.focused_input_id.read().unwrap_or_else(PoisonError::into_inner).clone()
    }

    /// Set id of currently focused text input.
    pub fn set_focused_input(&self, id: Option<String>) {
        *self.focused_input_id.write().unwrap_or_else(PoisonError::into_inner) = id;
    }

    /// Get current buffered text for a text input id.
    pub fn get_input_text(&self, id: &str) -> String {
        self.input_buffers.read().unwrap_or_else(PoisonError::into_inner).get(id).cloned().unwrap_or_default()
    }

    /// Set buffered text for a text input id.
    pub fn set_input_text(&self, id: &str, text: &str) {
        self.input_buffers.write().unwrap_or_else(PoisonError::into_inner).insert(id.to_string(), text.to_string());
        if let Some(ed) = self.editor_engines.write().unwrap_or_else(PoisonError::into_inner).get_mut(id) {
            if ed.text() != text {
                ed.set_text(text);
            }
        }
    }

    /// Access and mutate TextEditorEngine for a given text input id.
    pub fn with_editor<F, R>(&self, id: &str, f: F) -> R
    where
        F: FnOnce(&mut zenith_layout::TextEditorEngine) -> R,
    {
        let mut map = self.editor_engines.write().unwrap_or_else(PoisonError::into_inner);
        let cur_txt = self.get_input_text(id);
        let editor = map.entry(id.to_string()).or_insert_with(|| {
            zenith_layout::TextEditorEngine::new(&cur_txt)
        });
        if editor.text() != cur_txt && !cur_txt.is_empty() && editor.text().is_empty() {
            editor.set_text(&cur_txt);
        }
        let res = f(editor);
        let new_text = editor.text().to_string();
        drop(map);
        self.input_buffers.write().unwrap_or_else(PoisonError::into_inner).insert(id.to_string(), new_text);
        res
    }

    /// Insert text into the active editor engine for an input.
    pub fn editor_insert(&self, id: &str, text: &str) {
        self.with_editor(id, |e| e.insert_text(text));
    }

    /// Backspace on the active editor engine for an input.
    pub fn editor_backspace(&self, id: &str) {
        self.with_editor(id, |e| e.backspace());
    }

    /// Delete on the active editor engine for an input.
    pub fn editor_delete(&self, id: &str) {
        self.with_editor(id, |e| e.delete());
    }

    /// Select all text on the active editor engine for an input.
    pub fn editor_select_all(&self, id: &str) {
        self.with_editor(id, |e| e.select_all());
    }

    /// Undo on the active editor engine for an input.
    pub fn editor_undo(&self, id: &str) -> bool {
        self.with_editor(id, |e| e.undo())
    }

    /// Redo on the active editor engine for an input.
    pub fn editor_redo(&self, id: &str) -> bool {
        self.with_editor(id, |e| e.redo())
    }

    /// Copy selected text on the active editor engine.
    pub fn editor_copy(&self, id: &str) -> Option<String> {
        self.with_editor(id, |e| e.copy())
    }

    /// Cut selected text on the active editor engine.
    pub fn editor_cut(&self, id: &str) -> Option<String> {
        self.with_editor(id, |e| e.cut())
    }

    /// Paste text into active editor engine.
    pub fn editor_paste(&self, id: &str, text: &str) {
        self.with_editor(id, |e| e.paste(text));
    }

    /// Move cursor with or without selection extension.
    pub fn editor_move_cursor(&self, id: &str, dir: zenith_layout::CursorDirection, extend_sel: bool) {
        self.with_editor(id, |e| e.move_cursor(dir, extend_sel));
    }

    /// Handle click on editor engine.
    pub fn editor_click(&self, id: &str, char_idx: usize, extend_sel: bool, now: std::time::Instant) {
        self.with_editor(id, |e| e.handle_click(char_idx, extend_sel, now));
    }

    /// Handle drag on editor engine.
    pub fn editor_drag(&self, id: &str, char_idx: usize) {
        self.with_editor(id, |e| e.handle_drag(char_idx));
    }

    /// Get current cursor and selection range for an input.
    pub fn get_editor_state(&self, id: &str) -> (usize, Option<(usize, usize)>) {
        let map = self.editor_engines.read().unwrap_or_else(PoisonError::into_inner);
        if let Some(e) = map.get(id) {
            (e.cursor, e.selection_range())
        } else {
            (self.get_input_text(id).len(), None)
        }
    }

    /// Trigger a registered Lua callback with a single string argument.
    pub fn trigger_callback_with_arg(&self, key: &str, arg: &str) -> Result<(), LuaError> {
        let _budget = self.exec_budget.arm();
        if let Some(cb) = Self::find_callback(&self.lua, key) {
            cb.call::<()>(arg)?;
            return Ok(());
        }
        if let Some(storage_key) = key.strip_prefix("storage:set:") {
            let clean_k = storage_key.trim_end_matches(':');
            let full_action = format!("storage:set:{}:{}", clean_k, arg);
            return self.trigger_click(&full_action);
        } else if let Some(storage_key) = key.strip_prefix("storage:toggle:") {
            let clean_k = storage_key.trim_end_matches(':');
            let full_action = format!("storage:toggle:{}", clean_k);
            return self.trigger_click(&full_action);
        } else if key.contains(':') {
            let clean_k = key.trim_end_matches(':');
            let full_action = format!("{}:{}", clean_k, arg);
            return self.trigger_click(&full_action);
        }
        Ok(())
    }

    /// Evaluates a Luau script string for a specific UI tree, resetting its callback scope to eliminate memory leaks.
    pub fn eval_ui_for_tree(&self, tree_id: &str, script: &str) -> Result<UiNode, LuaError> {
        self.mount_tree(tree_id, script)
    }

    /// Load and evaluate a Luau script string, returning the root UI node with compiled chunk caching.
    pub fn eval_ui(&self, script: &str) -> Result<UiNode, LuaError> {
        self.eval_ui_for_tree("default", script)
    }

    /// Atalho de teclado para a shell Luau: chama `__zenith_on_key(popup, tecla, mods)` se definido.
    /// Retorno Luau: true → "handled"; string ("focus:<input>", "close", ...) → repassada; nil/false → None
    /// (o engine segue com o comportamento padrão).
    pub fn dispatch_key(&self, popup: &str, key: &str, ctrl: bool, shift: bool, alt: bool, input_focused: bool) -> Option<String> {
        let _budget = self.exec_budget.arm();
        let handler: LuaFunction = self.lua.globals().get("__zenith_on_key").ok()?;
        let mods = self.lua.create_table().ok()?;
        let _ = mods.set("ctrl", ctrl);
        let _ = mods.set("shift", shift);
        let _ = mods.set("alt", alt);
        let _ = mods.set("input", input_focused);
        match handler.call::<LuaValue>((popup, key, mods)) {
            Ok(LuaValue::Boolean(true)) => Some("handled".to_string()),
            Ok(LuaValue::String(s)) => s.to_str().ok().map(|s| s.to_string()),
            Ok(_) => None,
            Err(e) => {
                tracing::warn!("__zenith_on_key falhou: {}", e);
                None
            }
        }
    }

    /// Trigger a registered click action by command or function key.
    pub fn trigger_click(&self, action: &str) -> Result<(), LuaError> {
        let _budget = self.exec_budget.arm();
        if let Some(rest) = action.strip_prefix("dispatch:") {
            if self.spawn_enabled {
                let (dispatcher, arg) = rest.split_once(':').unwrap_or((rest, ""));
                if let Err(e) = zenith_services::CompositorService::dispatch(dispatcher, arg) {
                    tracing::error!("Failed to dispatch action {}: {}", action, e);
                }
            }
        } else if let Some(addr) = action.strip_prefix("focus:") {
            if self.spawn_enabled {
                let _ = zenith_services::CompositorService::focus_window(addr);
            }
        } else if let Some(addr) = action.strip_prefix("window:toggle_minimize:") {
            if self.spawn_enabled {
                let _ = zenith_services::HyprlandService::toggle_minimize_or_focus(addr);
            }
        } else if let Some(cmd) = action.strip_prefix("cmd:") {
            if self.spawn_enabled {
                let _ = spawner::spawn_detached(cmd);
            }
        } else if let Some((program, args)) = spawner::data_action_argv(action) {
            if self.spawn_enabled {
                let _ = spawner::spawn_argv_detached(program, &args);
            }
        } else if let Some(cmd) = action.strip_prefix("launch:") {
            let _ = zenith_services::LauncherService::launch(cmd);
            self.record_launcher_launch(cmd);
        } else if let Some(cmd) = action.strip_prefix("media:") {
            let _ = zenith_services::MprisService::control(cmd);
        } else if let Some(id_str) = action.strip_prefix("notification:invoke:") {
            if let Ok(id) = id_str.parse::<u32>() {
                zenith_services::NotificationService::invoke(id);
            }
        } else if let Some(id_str) = action.strip_prefix("notification:close:").or_else(|| action.strip_prefix("notification:dismiss:")) {
            if let Ok(id) = id_str.parse::<u32>() {
                zenith_services::NotificationService::close(id);
            }
        } else if let Some(id_str) = action.strip_prefix("notification:forget:") {
            if let Ok(id) = id_str.parse::<u32>() {
                zenith_services::NotificationService::forget(id);
            }
        } else if action == "notification:clear" {
            zenith_services::NotificationService::clear_all();
        } else if action == "notification:toggle_dnd" {
            let next = zenith_services::NotificationService::toggle_dnd();
            let _ = self.storage.set("dndEnabled", serde_json::Value::Bool(next));
        } else if action == "notification:dnd:on" {
            zenith_services::NotificationService::set_dnd(true);
            let _ = self.storage.set("dndEnabled", serde_json::Value::Bool(true));
        } else if action == "notification:dnd:off" {
            zenith_services::NotificationService::set_dnd(false);
            let _ = self.storage.set("dndEnabled", serde_json::Value::Bool(false));
        } else if action == "notification:clear_history" {
            zenith_services::NotificationService::clear_history();
        } else if action == "weather:refresh" {
            zenith_services::WeatherService::refresh();
        } else if let Some(ssid) = action.strip_prefix("wifi:connect:") {
            zenith_services::NetworkService::connect_wifi_async(ssid, None);
        } else if let Some(enabled_str) = action.strip_prefix("wifi:set_enabled:") {
            let enabled = enabled_str == "true" || enabled_str == "1";
            let _ = zenith_services::NetworkService::set_wifi_enabled(enabled);
        } else if action == "wifi:toggle" {
            // Inverte o rádio (antes: decidia por "conectado", o que desligava o Wi-Fi errado no cabo)
            let on = zenith_services::NetworkService::wifi_enabled()
                .unwrap_or_else(|| zenith_services::NetworkService::status().connection_type == "wifi");
            let _ = zenith_services::NetworkService::set_wifi_enabled(!on);
        } else if let Some(prof) = action.strip_prefix("power:profile:") {
            zenith_services::PowerProfileService::set_profile(prof);
        } else if action == "system:suspend" || action == "power:suspend" {
            zenith_services::PowerProfileService::suspend();
        } else if action == "system:reboot" || action == "power:reboot" {
            zenith_services::PowerProfileService::reboot();
        } else if action == "system:poweroff" || action == "power:poweroff" {
            zenith_services::PowerProfileService::poweroff();
        } else if action == "system:logout" {
            if self.spawn_enabled {
                let _ = zenith_services::CompositorService::dispatch("exit", "");
            }
        } else if action == "bluetooth:toggle" {
            zenith_services::BluetoothService::toggle_power();
        } else if let Some(mac) = action.strip_prefix("bluetooth:connect:") {
            let _ = zenith_services::BluetoothService::connect(mac);
        } else if let Some(mac) = action.strip_prefix("bluetooth:disconnect:") {
            let _ = zenith_services::BluetoothService::disconnect(mac);
        } else if let Some(srv) = action.strip_prefix("tray:activate:") {
            zenith_services::TrayService::activate(srv);
        } else if let Some(srv) = action.strip_prefix("tray:context:") {
            zenith_services::TrayService::context_menu(srv);
        } else if let Some(srv) = action.strip_prefix("tray:secondary:") {
            zenith_services::TrayService::secondary_activate(srv);
        } else if let Some(rest) = action.strip_prefix("tray:scroll:") {
            if let Some((srv, delta_str)) = rest.split_once(':') {
                if let Ok(delta) = delta_str.parse::<i32>() {
                    zenith_services::TrayService::scroll(srv, delta, "vertical");
                }
            }
        } else if let Some(pct_str) = action.strip_prefix("brightness:set:") {
            if let Ok(pct) = pct_str.parse::<f32>() {
                zenith_services::BrightnessService::set_brightness(pct.round().clamp(1.0, 100.0) as u8);
            }
        } else if let Some(step_str) = action.strip_prefix("brightness:step:") {
            if let Ok(delta) = step_str.parse::<i16>() {
                let cur = zenith_services::BrightnessService::get_brightness().percent as i16;
                let new_pct = (cur + delta).clamp(0, 100) as u8;
                zenith_services::BrightnessService::set_brightness(new_pct);
            }
        } else if let Some(val_str) = action.strip_prefix("idle:set:") {
            let val = val_str == "true" || val_str == "1";
            self.set_idle(val);
        } else if action == "idle:toggle" {
            let cur = self.is_idle();
            self.set_idle(!cur);
        } else if let Some(id_str) = action.strip_prefix("audio:set_sink:") {
            if let Ok(id) = id_str.parse::<u32>() {
                zenith_services::AudioService::set_default_sink(id);
            }
        } else if let Some(vol_str) = action.strip_prefix("audio:set_volume:") {
            if let Ok(val) = vol_str.parse::<f32>() {
                zenith_services::AudioService::set_volume(val.round().clamp(0.0, 150.0) as u8);
            }
        } else if let Some(step_str) = action.strip_prefix("audio:volume_step:") {
            if let Ok(delta) = step_str.parse::<i32>() {
                zenith_services::AudioService::adjust_volume(delta);
            }
        } else if action == "audio:toggle_mute" {
            zenith_services::AudioService::toggle_mute();
        } else if let Some(id) = action.strip_prefix("clipboard:copy:") {
            let _ = zenith_services::ClipboardService::copy(id);
        } else if let Some(id) = action.strip_prefix("clipboard:delete:") {
            let _ = zenith_services::ClipboardService::delete(id);
        } else if action == "record:toggle" {
            zenith_services::RecorderService::toggle_recording();
        } else if action == "screenshot:area" {
            zenith_services::RecorderService::take_screenshot(true);
        } else if action == "screenshot:full" {
            zenith_services::RecorderService::take_screenshot(false);
        } else if action == "search:clear" {
            self.set_search_query("");
            self.set_selected_index(1);
        } else if action == "settings:sync" {
            let _ = self.storage.sync_to_config();
        } else if action == "settings:reset_defaults" {
            let _ = self.storage.clear();
            let _ = self.storage.sync_to_config();
            let _ = self.storage.reload_from_config();
        } else if let Some(key_val) = action.strip_prefix("storage:set:") {
            if let Some((k, v)) = key_val.split_once(':') {
                let json_val = crate::storage::parse_cli_value(v);
                let _ = self.storage.set(k, json_val.clone());
                self.notify_storage_change(k, &json_val);
                match crate::storage::StorageEngine::canonical_key(k) {
                    "compositor.gapsIn" => {
                        let _ = zenith_services::HyprlandService::keyword("general:gaps_in", v);
                    }
                    "compositor.gapsOut" => {
                        let _ = zenith_services::HyprlandService::keyword("general:gaps_out", v);
                    }
                    "compositor.borderSize" => {
                        let _ = zenith_services::HyprlandService::keyword("general:border_size", v);
                    }
                    _ => {}
                }
            }
        } else if let Some(k) = action.strip_prefix("storage:toggle:") {
            let cur = self.storage.get(k).and_then(|v| v.as_bool()).unwrap_or(false);
            let next_val = serde_json::Value::Bool(!cur);
            let _ = self.storage.set(k, next_val.clone());
            self.notify_storage_change(k, &next_val);
        } else if action == "bar:toggle_compact" {
            let cur = self.storage.get("bar.styling_scope.compact_mode").and_then(|v| v.as_bool()).unwrap_or(false);
            let _ = self.storage.set("bar.styling_scope.compact_mode", serde_json::Value::Bool(!cur));
        } else if action.starts_with("click_")
            || action.starts_with("right_click_")
            || action.starts_with("middle_click_")
            || action.starts_with("scroll_up_")
            || action.starts_with("scroll_down_")
            || action.starts_with("change_")
            || action.starts_with("submit_")
            || action.starts_with("switch_toggle_")
            || action.starts_with("slider_change_")
        {
            if let Some(func) = Self::find_callback(&self.lua, action) {
                let _ = func.call::<()>(());
                return Ok(());
            }
            tracing::warn!("Callback '{}' not found in __zenith_callbacks", action);
        } else {
            tracing::warn!("Unknown action: {}", action);
        }
        Ok(())
    }

    /// Grava frequência e recência de uso do Launcher (`ui.launcher.counts.<chave>` e `ui.launcher.last.<chave>`),
    /// envelhecendo contadores quando a soma ultrapassar 1000.
    fn record_launcher_launch(&self, cmd: &str) {
        let key_suffix = launch_count_key(cmd);
        let count_key = format!("ui.launcher.counts.{}", key_suffix);
        let n = self
            .storage
            .get(&count_key)
            .and_then(|v| v.as_u64().or_else(|| v.as_f64().map(|f| f as u64)))
            .unwrap_or(0);
        let _ = self.storage.set(&count_key, serde_json::Value::from(n + 1));

        let now_secs = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_secs())
            .unwrap_or(0);
        let last_key = format!("ui.launcher.last.{}", key_suffix);
        let _ = self.storage.set(&last_key, serde_json::Value::from(now_secs));

        if let Some(serde_json::Value::Object(counts_map)) = self.storage.get("ui.launcher.counts") {
            let total: u64 = counts_map
                .values()
                .filter_map(|v| v.as_u64().or_else(|| v.as_f64().map(|f| f as u64)))
                .sum();
            if total > 1000 {
                for (k, v) in counts_map {
                    let count = v.as_u64().or_else(|| v.as_f64().map(|f| f as u64)).unwrap_or(0);
                    let aged = (count as f64 * 0.9).floor() as u64;
                    if aged > 0 {
                        let _ = self.storage.set(&format!("ui.launcher.counts.{}", k), serde_json::Value::from(aged));
                    } else {
                        let _ = self.storage.remove(&format!("ui.launcher.counts.{}", k));
                        let _ = self.storage.remove(&format!("ui.launcher.last.{}", k));
                    }
                }
            }
        }
    }

    /// Mounts a UI tree into the reactive graph, binding signals and persisting the tree across frames.
    pub fn mount_tree(&self, tree_id: &str, script: &str) -> Result<UiNode, LuaError> {
        let _budget = self.exec_budget.arm();
        self.clear_tree_callbacks(tree_id);
        self.reactive.clear_tree(tree_id);
        let hash = Self::hash_script(script);
        let func: LuaFunction = {
            let cache = self.script_cache.read().unwrap_or_else(PoisonError::into_inner);
            if let Some(key) = cache.get(&hash) {
                self.lua.registry_value(key)?
            } else {
                drop(cache);
                let f: LuaFunction = self.lua.load(script).into_function()?;
                let key = self.lua.create_registry_value(f.clone())?;
                self.script_cache.write().unwrap_or_else(PoisonError::into_inner).insert(hash, key);
                f
            }
        };

        crate::reactive::CURRENT_MOUNTING_TREE.with(|t| {
            *t.borrow_mut() = Some(tree_id.to_string());
        });
        let t0 = std::time::Instant::now();
        let val_res = func.call(());
        let t_call = t0.elapsed();
        let val: LuaValue = match val_res {
            Ok(v) => v,
            Err(e) => {
                crate::reactive::CURRENT_MOUNTING_TREE.with(|t| {
                    *t.borrow_mut() = None;
                });
                return Err(e);
            }
        };
        let focused_id = self.focused_input_id.read().unwrap_or_else(PoisonError::into_inner).clone();
        let engines = self.editor_engines.read().unwrap_or_else(PoisonError::into_inner);
        let editor_ctx = Some((&focused_id, &*engines));
        let node_res = match val {
            LuaValue::Table(tbl) => {
                let mut path = Vec::new();
                let node = Self::parse_ui_node_tracked(&self.lua, &tbl, &mut path, Some(&self.reactive), Some(tree_id), editor_ctx)?;
                let t_parse = t0.elapsed();
                self.reactive.mount_tree(tree_id, node.clone());
                tracing::debug!(
                    "mount_tree '{}': script {:?}, parse {:?}, mount {:?}",
                    tree_id,
                    t_call,
                    t_parse - t_call,
                    t0.elapsed() - t_parse
                );
                Ok(node)
            }
            _ => Err(LuaError::runtime("Script must return a Zenith UI node table")),
        };
        crate::reactive::CURRENT_MOUNTING_TREE.with(|t| {
            *t.borrow_mut() = None;
        });
        self.lua.expire_registry_values();
        node_res
    }

    /// Gets the cached/updated UI tree for a given tree id.
    pub fn get_tree(&self, tree_id: &str) -> Option<UiNode> {
        self.reactive.get_tree(tree_id)
    }

    /// Checks if a mounted UI tree was modified by reactive signals.
    pub fn is_tree_dirty(&self, tree_id: &str) -> bool {
        self.reactive.is_tree_dirty(tree_id)
    }

    /// Resets the dirty flag after rendering.
    pub fn mark_tree_clean(&self, tree_id: &str) {
        self.reactive.mark_tree_clean(tree_id);
    }

    /// Marks the UI tree as dirty.
    pub fn mark_tree_dirty(&self, tree_id: &str) {
        self.reactive.mark_tree_dirty(tree_id);
    }
}

pub mod parser;


#[cfg(test)]
mod tests;
