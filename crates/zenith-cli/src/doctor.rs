//! Diagnóstico de ambiente (`zenith doctor`) e bootstrap de configuração (`zenith init`).

use std::ffi::CString;
use std::fs;
use std::os::unix::ffi::OsStrExt;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::Command;

use serde_json::{json, Value};
use zenith_services::compositor::{CompositorInfo, CompositorService};

/// Nível de resultado de uma verificação do `zenith doctor`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CheckStatus {
    Ok,
    Warn,
    Fail,
}

impl CheckStatus {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Ok => "ok",
            Self::Warn => "warn",
            Self::Fail => "fail",
        }
    }

    pub fn badge(self) -> &'static str {
        match self {
            Self::Ok => "[OK]",
            Self::Warn => "[WARN]",
            Self::Fail => "[FAIL]",
        }
    }
}

/// Resultado individual de uma verificação (fonte ou dependência opcional).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CheckItem {
    pub name: String,
    pub status: CheckStatus,
    pub detail: String,
}

impl CheckItem {
    fn to_json(&self) -> Value {
        json!({
            "name": self.name,
            "status": self.status.as_str(),
            "detail": self.detail,
        })
    }
}

/// Estado da verificação de `WAYLAND_DISPLAY`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WaylandCheck {
    pub value: Option<String>,
    pub status: CheckStatus,
    pub detail: String,
}

/// Estado da verificação de diretório de configuração, `bar.luau` e `config.json`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ConfigCheck {
    pub dir: Option<PathBuf>,
    pub bar_luau_exists: bool,
    pub config_json_exists: bool,
    pub config_json_valid: bool,
    pub status: CheckStatus,
    pub detail: String,
}

/// Estado da verificação de escrita no diretório de estado.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StateDirCheck {
    pub path: Option<PathBuf>,
    pub writable: bool,
    pub status: CheckStatus,
    pub detail: String,
}

/// Relatório estruturado emitido por `zenith doctor [--json]`.
#[derive(Debug, Clone)]
pub struct DoctorReport {
    pub wayland_display: WaylandCheck,
    pub compositor: CompositorInfo,
    pub config: ConfigCheck,
    pub state_dir: StateDirCheck,
    pub fonts: Vec<CheckItem>,
    pub dependencies: Vec<CheckItem>,
}

impl DoctorReport {
    /// Retorna `true` se houver qualquer falha fatal (`FAIL`).
    pub fn has_failures(&self) -> bool {
        let core_fail = self.wayland_display.status == CheckStatus::Fail
            || self.config.status == CheckStatus::Fail
            || self.state_dir.status == CheckStatus::Fail;
        core_fail
            || self.fonts.iter().any(|c| c.status == CheckStatus::Fail)
            || self.dependencies.iter().any(|c| c.status == CheckStatus::Fail)
    }

    pub fn counts(&self) -> (usize, usize, usize) {
        let mut ok = 0;
        let mut warn = 0;
        let mut fail = 0;
        let mut count = |s: CheckStatus| match s {
            CheckStatus::Ok => ok += 1,
            CheckStatus::Warn => warn += 1,
            CheckStatus::Fail => fail += 1,
        };
        count(self.wayland_display.status);
        count(CheckStatus::Ok); // compositor info
        count(self.config.status);
        count(self.state_dir.status);
        for item in &self.fonts {
            count(item.status);
        }
        for item in &self.dependencies {
            count(item.status);
        }
        (ok, warn, fail)
    }

    /// Serializa o relatório em `serde_json::Value` para saída `--json` e testes.
    pub fn to_json(&self) -> Value {
        let (ok, warn, fail) = self.counts();
        json!({
            "wayland_display": {
                "value": self.wayland_display.value,
                "status": self.wayland_display.status.as_str(),
                "detail": self.wayland_display.detail,
            },
            "compositor": {
                "kind": self.compositor.kind.as_str(),
                "name": self.compositor.name,
                "supports_hypr_config": self.compositor.supports_hypr_config,
            },
            "config_dir": self.config.dir.as_ref().map(|p| p.display().to_string()),
            "bar_luau_exists": self.config.bar_luau_exists,
            "config_json_exists": self.config.config_json_exists,
            "config_json_valid": self.config.config_json_valid,
            "config_status": self.config.status.as_str(),
            "config_detail": self.config.detail,
            "state_dir": self.state_dir.path.as_ref().map(|p| p.display().to_string()),
            "state_dir_writable": self.state_dir.writable,
            "state_dir_status": self.state_dir.status.as_str(),
            "state_dir_detail": self.state_dir.detail,
            "fonts": self.fonts.iter().map(CheckItem::to_json).collect::<Vec<_>>(),
            "dependencies": self.dependencies.iter().map(CheckItem::to_json).collect::<Vec<_>>(),
            "summary": {
                "ok": ok,
                "warn": warn,
                "fail": fail,
            },
        })
    }

    /// Formata o relatório em texto legível com marcadores `[OK]`, `[WARN]` e `[FAIL]`.
    pub fn format_text(&self) -> String {
        let mut out = String::new();
        out.push_str("Zenith-Shell Doctor\n");
        out.push_str("───────────────────\n");
        out.push_str(&format!(
            "{:<6} wayland_display: {}\n",
            self.wayland_display.status.badge(),
            self.wayland_display.detail
        ));
        out.push_str(&format!(
            "{:<6} compositor: {} (hypr_config: {})\n",
            CheckStatus::Ok.badge(),
            self.compositor.name,
            if self.compositor.supports_hypr_config { "sim" } else { "não" }
        ));
        out.push_str(&format!(
            "{:<6} config: {}\n",
            self.config.status.badge(),
            self.config.detail
        ));
        out.push_str(&format!(
            "{:<6} state_dir: {}\n",
            self.state_dir.status.badge(),
            self.state_dir.detail
        ));
        out.push_str("\nFontes:\n");
        for font in &self.fonts {
            out.push_str(&format!("  {:<6} {}: {}\n", font.status.badge(), font.name, font.detail));
        }
        out.push_str("\nDependências opcionais:\n");
        for dep in &self.dependencies {
            out.push_str(&format!("  {:<6} {}: {}\n", dep.status.badge(), dep.name, dep.detail));
        }
        let (ok, warn, fail) = self.counts();
        out.push_str(&format!(
            "\nResumo: {} ok, {} warn, {} fail\n",
            ok, warn, fail
        ));
        out
    }
}

/// Resumo da operação `zenith init`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct InitReport {
    pub template_dir: PathBuf,
    pub target_dir: PathBuf,
    pub created: usize,
    pub overwritten: usize,
    pub skipped: usize,
}

impl InitReport {
    pub fn format_text(&self) -> String {
        let mut msg = format!(
            "Zenith-Shell init concluído em {}\n  template: {}\n  criados: {}\n",
            self.target_dir.display(),
            self.template_dir.display(),
            self.created
        );
        if self.overwritten > 0 {
            msg.push_str(&format!("  sobrescritos: {}\n", self.overwritten));
        }
        msg.push_str(&format!(
            "  ignorados (já existiam): {}\n\nPróximo passo: execute `zenith doctor`.\n",
            self.skipped
        ));
        msg
    }
}

const OPTIONAL_DEPS: [&str; 8] = [
    "wpctl",
    "cliphist",
    "wl-copy",
    "matugen",
    "grim",
    "slurp",
    "swappy",
    "loginctl",
];

fn env_non_empty(name: &str) -> Option<String> {
    std::env::var(name)
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
}

/// Resolve o diretório de configuração ativo para diagnóstico (`ZENITH_CONFIG_DIR`, XDG, `~/.config/zenith` ou `./config/zenith`).
pub fn resolve_config_dir() -> Option<PathBuf> {
    let mut candidates = Vec::new();
    if let Some(dir) = env_non_empty("ZENITH_CONFIG_DIR") {
        candidates.push(PathBuf::from(dir));
    }
    if let Some(xdg) = env_non_empty("XDG_CONFIG_HOME") {
        candidates.push(PathBuf::from(xdg).join("zenith"));
    }
    if let Some(home) = env_non_empty("HOME") {
        candidates.push(PathBuf::from(home).join(".config/zenith"));
    }
    candidates.push(PathBuf::from("config/zenith"));
    candidates.into_iter().find(|p| p.is_dir())
}

/// Resolve o diretório de estado padrão (`$XDG_STATE_HOME/zenith` ou `~/.local/state/zenith`).
pub fn resolve_state_dir() -> Option<PathBuf> {
    if let Some(xdg) = env_non_empty("XDG_STATE_HOME") {
        return Some(PathBuf::from(xdg).join("zenith"));
    }
    env_non_empty("HOME").map(|h| PathBuf::from(h).join(".local/state/zenith"))
}

/// Resolve o diretório de destino padrão para `zenith init`.
pub fn resolve_init_target_dir(explicit: Option<&Path>) -> Result<PathBuf, String> {
    if let Some(dir) = explicit {
        return Ok(dir.to_path_buf());
    }
    if let Some(xdg) = env_non_empty("XDG_CONFIG_HOME") {
        return Ok(PathBuf::from(xdg).join("zenith"));
    }
    if let Some(home) = env_non_empty("HOME") {
        return Ok(PathBuf::from(home).join(".config/zenith"));
    }
    Err("Não foi possível determinar o diretório de destino (defina HOME ou XDG_CONFIG_HOME, ou passe o caminho explicitamente).".to_string())
}

/// Localiza a fonte de templates `config/zenith` para `zenith init`.
pub fn find_template_dir() -> Option<PathBuf> {
    let mut candidates = Vec::new();
    if let Some(dir) = env_non_empty("ZENITH_TEMPLATE_DIR") {
        candidates.push(PathBuf::from(dir));
    }
    candidates.push(PathBuf::from("config/zenith"));
    if let Ok(exe) = std::env::current_exe() {
        if let Some(exe_dir) = exe.parent() {
            candidates.push(exe_dir.join("../share/zenith-shell/config/zenith"));
            candidates.push(exe_dir.join("../share/zenith"));
        }
    }
    candidates.push(PathBuf::from("/usr/share/zenith-shell/config/zenith"));
    candidates.push(PathBuf::from("/run/current-system/sw/share/zenith"));
    candidates.into_iter().find(|p| p.is_dir())
}

fn find_in_path(bin: &str) -> Option<PathBuf> {
    let path_var = std::env::var_os("PATH")?;
    for dir in std::env::split_paths(&path_var) {
        let candidate = dir.join(bin);
        if let Ok(meta) = fs::metadata(&candidate) {
            if meta.is_file() && (meta.permissions().mode() & 0o111 != 0) {
                return Some(candidate);
            }
        }
    }
    None
}

fn is_path_writable(path: &Path) -> bool {
    let Ok(c_path) = CString::new(path.as_os_str().as_bytes()) else {
        return false;
    };
    // SAFETY: `c_path` é uma string C válida e terminada em NUL; `libc::access` apenas consulta permissões.
    unsafe { libc::access(c_path.as_ptr(), libc::W_OK) == 0 }
}

fn check_state_dir(path: Option<PathBuf>) -> StateDirCheck {
    let Some(target) = path else {
        return StateDirCheck {
            path: None,
            writable: false,
            status: CheckStatus::Warn,
            detail: "XDG_STATE_HOME e HOME ausentes".to_string(),
        };
    };

    if target.is_dir() {
        let writable = is_path_writable(&target);
        return StateDirCheck {
            detail: if writable {
                format!("{} (gravável)", target.display())
            } else {
                format!("{} (sem permissão de escrita)", target.display())
            },
            status: if writable { CheckStatus::Ok } else { CheckStatus::Fail },
            writable,
            path: Some(target),
        };
    }

    if let Some(ancestor) = target.ancestors().find(|p| p.is_dir()) {
        let writable = is_path_writable(ancestor);
        return StateDirCheck {
            detail: if writable {
                format!("{} (ainda não existe; pai {} gravável)", target.display(), ancestor.display())
            } else {
                format!("{} (ainda não existe; pai {} sem escrita)", target.display(), ancestor.display())
            },
            status: if writable { CheckStatus::Ok } else { CheckStatus::Fail },
            writable,
            path: Some(target),
        };
    }

    StateDirCheck {
        path: Some(target),
        writable: false,
        status: CheckStatus::Fail,
        detail: "nenhum diretório ancestral existente encontrado".to_string(),
    }
}

fn check_config_dir(dir: Option<PathBuf>) -> ConfigCheck {
    let Some(dir) = dir else {
        return ConfigCheck {
            dir: None,
            bar_luau_exists: false,
            config_json_exists: false,
            config_json_valid: false,
            status: CheckStatus::Fail,
            detail: "diretório de configuração não encontrado (execute `zenith init`)".to_string(),
        };
    };

    let bar_path = dir.join("bar.luau");
    let bar_luau_exists = bar_path.is_file();
    let config_json_path = dir.join("config.json");
    let config_json_exists = config_json_path.is_file();

    let (config_json_valid, json_err) = if config_json_exists {
        match fs::read_to_string(&config_json_path) {
            Ok(raw) => match serde_json::from_str::<Value>(&raw) {
                Ok(_) => (true, None),
                Err(e) => (false, Some(format!("JSON inválido: {}", e))),
            },
            Err(e) => (false, Some(format!("erro ao ler config.json: {}", e))),
        }
    } else {
        (false, None)
    };

    let (status, detail) = if !bar_luau_exists {
        (
            CheckStatus::Fail,
            format!("{} (bar.luau ausente)", dir.display()),
        )
    } else if config_json_exists && !config_json_valid {
        (
            CheckStatus::Fail,
            format!("{} (config.json corrompido: {})", dir.display(), json_err.unwrap_or_default()),
        )
    } else if !config_json_exists {
        (
            CheckStatus::Warn,
            format!("{} (bar.luau ok; config.json ausente)", dir.display()),
        )
    } else {
        (
            CheckStatus::Ok,
            format!("{} (bar.luau e config.json válidos)", dir.display()),
        )
    };

    ConfigCheck {
        dir: Some(dir),
        bar_luau_exists,
        config_json_exists,
        config_json_valid,
        status,
        detail,
    }
}

fn check_fonts() -> Vec<CheckItem> {
    let required = [
        ("Inter", &["inter"][..]),
        ("JetBrainsMono", &["jetbrainsmono", "jetbrains mono"][..]),
    ];

    if find_in_path("fc-list").is_none() {
        return required
            .iter()
            .map(|(name, _)| CheckItem {
                name: (*name).to_string(),
                status: CheckStatus::Warn,
                detail: "fc-list não encontrado no PATH".to_string(),
            })
            .collect();
    }

    let output = Command::new("fc-list").args([":", "family"]).output();
    let Ok(out) = output else {
        return required
            .iter()
            .map(|(name, _)| CheckItem {
                name: (*name).to_string(),
                status: CheckStatus::Warn,
                detail: "falha ao executar fc-list".to_string(),
            })
            .collect();
    };

    if !out.status.success() {
        return required
            .iter()
            .map(|(name, _)| CheckItem {
                name: (*name).to_string(),
                status: CheckStatus::Warn,
                detail: format!("fc-list retornou status {}", out.status),
            })
            .collect();
    }

    let families_lower = String::from_utf8_lossy(&out.stdout).to_ascii_lowercase();
    required
        .iter()
        .map(|(name, needles)| {
            let found = families_lower
                .lines()
                .any(|line| needles.iter().any(|&n| line.contains(n)));
            CheckItem {
                name: (*name).to_string(),
                status: if found { CheckStatus::Ok } else { CheckStatus::Warn },
                detail: if found {
                    "disponível".to_string()
                } else {
                    "não encontrada (opcional; fallback do sistema será usado)".to_string()
                },
            }
        })
        .collect()
}

fn check_dependencies() -> Vec<CheckItem> {
    OPTIONAL_DEPS
        .iter()
        .map(|tool| match find_in_path(tool) {
            Some(path) => CheckItem {
                name: (*tool).to_string(),
                status: CheckStatus::Ok,
                detail: path.display().to_string(),
            },
            None => CheckItem {
                name: (*tool).to_string(),
                status: CheckStatus::Warn,
                detail: "não encontrada no PATH (opcional)".to_string(),
            },
        })
        .collect()
}

/// Coleta o relatório do ambiente usando overrides explícitos (ideal para testes determinísticos).
pub fn collect_doctor_report_with(
    wayland_display: Option<String>,
    config_dir: Option<PathBuf>,
    state_dir: Option<PathBuf>,
) -> DoctorReport {
    let wayland_check = match wayland_display.filter(|s| !s.trim().is_empty()) {
        Some(val) => WaylandCheck {
            detail: val.clone(),
            value: Some(val),
            status: CheckStatus::Ok,
        },
        None => WaylandCheck {
            value: None,
            status: CheckStatus::Warn,
            detail: "ausente (sessão headless ou sem Wayland)".to_string(),
        },
    };

    DoctorReport {
        wayland_display: wayland_check,
        compositor: CompositorService::info(),
        config: check_config_dir(config_dir),
        state_dir: check_state_dir(state_dir),
        fonts: check_fonts(),
        dependencies: check_dependencies(),
    }
}

/// Coleta o relatório do ambiente real da sessão atual.
pub fn collect_doctor_report() -> DoctorReport {
    collect_doctor_report_with(
        env_non_empty("WAYLAND_DISPLAY"),
        resolve_config_dir(),
        resolve_state_dir(),
    )
}

/// Executa `zenith doctor [--json]`, imprimindo o relatório e retornando o código de saída (0 ou 1).
pub fn run_doctor(json: bool) -> Result<i32, String> {
    let report = collect_doctor_report();
    if json {
        let formatted = serde_json::to_string_pretty(&report.to_json())
            .map_err(|e| format!("Falha ao serializar relatório JSON: {}", e))?;
        println!("{}", formatted);
    } else {
        print!("{}", report.format_text());
    }
    Ok(if report.has_failures() { 1 } else { 0 })
}

fn copy_dir_recursive(
    src: &Path,
    dst: &Path,
    force: bool,
    report: &mut InitReport,
) -> Result<(), String> {
    if !dst.exists() {
        fs::create_dir_all(dst)
            .map_err(|e| format!("Falha ao criar diretório '{}': {}", dst.display(), e))?;
    }

    let mut entries: Vec<_> = fs::read_dir(src)
        .map_err(|e| format!("Falha ao ler diretório '{}': {}", src.display(), e))?
        .collect::<Result<Vec<_>, _>>()
        .map_err(|e| format!("Falha ao iterar diretório '{}': {}", src.display(), e))?;
    entries.sort_by_key(|e| e.file_name());

    for entry in entries {
        let src_path = entry.path();
        let dst_path = dst.join(entry.file_name());
        let meta = fs::metadata(&src_path)
            .map_err(|e| format!("Falha ao ler metadados de '{}': {}", src_path.display(), e))?;

        if meta.is_dir() {
            copy_dir_recursive(&src_path, &dst_path, force, report)?;
        } else if meta.is_file() {
            if dst_path.exists() {
                if force {
                    fs::copy(&src_path, &dst_path).map_err(|e| {
                        format!(
                            "Falha ao sobrescrever '{}' a partir de '{}': {}",
                            dst_path.display(),
                            src_path.display(),
                            e
                        )
                    })?;
                    report.overwritten += 1;
                } else {
                    report.skipped += 1;
                }
            } else {
                fs::copy(&src_path, &dst_path).map_err(|e| {
                    format!(
                        "Falha ao copiar '{}' para '{}': {}",
                        src_path.display(),
                        dst_path.display(),
                        e
                    )
                })?;
                report.created += 1;
            }
        }
    }

    Ok(())
}

/// Copia recursivamente os templates de `template_dir` para `target_dir` com proteção contra auto-cópia.
pub fn init_from_template(
    template_dir: &Path,
    target_dir: &Path,
    force: bool,
) -> Result<InitReport, String> {
    if !template_dir.is_dir() {
        return Err(format!(
            "Diretório de templates inválido ou inexistente: {}",
            template_dir.display()
        ));
    }

    let canon_template = template_dir.canonicalize().map_err(|e| {
        format!(
            "Falha ao canonicalizar diretório de templates '{}': {}",
            template_dir.display(),
            e
        )
    })?;

    let abs_target = if target_dir.is_relative() {
        std::env::current_dir()
            .map(|c| c.join(target_dir))
            .unwrap_or_else(|_| target_dir.to_path_buf())
    } else {
        target_dir.to_path_buf()
    };

    if abs_target.exists() {
        let canon_target = abs_target.canonicalize().map_err(|e| {
            format!(
                "Falha ao canonicalizar diretório de destino '{}': {}",
                target_dir.display(),
                e
            )
        })?;
        if canon_target == canon_template || canon_target.starts_with(&canon_template) {
            return Err(format!(
                "Recusado copiar '{}' sobre si mesmo ou subdiretório '{}'",
                template_dir.display(),
                target_dir.display()
            ));
        }
    } else {
        // Verifica ancestral existente para evitar alvo como subdiretório ainda inexistente dentro do template.
        if let Some(ancestor) = abs_target.ancestors().find(|p| p.exists()) {
            if let Ok(canon_ancestor) = ancestor.canonicalize() {
                if canon_ancestor == canon_template || canon_ancestor.starts_with(&canon_template) {
                    return Err(format!(
                        "Recusado copiar '{}' para dentro de si mesmo ('{}')",
                        template_dir.display(),
                        target_dir.display()
                    ));
                }
            }
        }
        fs::create_dir_all(&abs_target).map_err(|e| {
            format!(
                "Falha ao criar diretório de destino '{}': {}",
                target_dir.display(),
                e
            )
        })?;
    }

    let mut report = InitReport {
        template_dir: template_dir.to_path_buf(),
        target_dir: target_dir.to_path_buf(),
        created: 0,
        overwritten: 0,
        skipped: 0,
    };

    copy_dir_recursive(&canon_template, &abs_target, force, &mut report)?;
    Ok(report)
}

/// Executa `zenith init [target_dir] [--force]`.
pub fn run_init(target_arg: Option<&Path>, force: bool) -> Result<(), String> {
    let target_dir = resolve_init_target_dir(target_arg)?;
    let template_dir = find_template_dir().ok_or_else(|| {
        "Fonte de templates config/zenith não encontrada (defina ZENITH_TEMPLATE_DIR).".to_string()
    })?;
    let report = init_from_template(&template_dir, &target_dir, force)?;
    print!("{}", report.format_text());
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicUsize, Ordering};

    struct TestTempDir(PathBuf);

    impl TestTempDir {
        fn new(label: &str) -> Self {
            static SEQ: AtomicUsize = AtomicUsize::new(0);
            let dir = std::env::temp_dir().join(format!(
                "zenith_doctor_test_{}_{}_{}",
                label,
                std::process::id(),
                SEQ.fetch_add(1, Ordering::Relaxed)
            ));
            fs::create_dir_all(&dir).expect("create temp dir");
            Self(dir)
        }

        fn path(&self) -> &Path {
            &self.0
        }
    }

    impl Drop for TestTempDir {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn test_doctor_report_json_and_config_validation() {
        let valid_cfg = TestTempDir::new("valid_cfg");
        let state_dir = TestTempDir::new("state");
        fs::write(valid_cfg.path().join("bar.luau"), "return Zenith.Box({})").unwrap();
        fs::write(valid_cfg.path().join("config.json"), r#"{"appearance":{"palette":"zenith"}}"#).unwrap();

        let ok_report = collect_doctor_report_with(
            Some("wayland-1".to_string()),
            Some(valid_cfg.path().to_path_buf()),
            Some(state_dir.path().to_path_buf()),
        );
        assert!(ok_report.config.config_json_valid);
        assert_eq!(ok_report.config.status, CheckStatus::Ok);
        assert!(!ok_report.has_failures());

        let json_str = serde_json::to_string_pretty(&ok_report.to_json()).expect("serializar JSON");
        let parsed: Value = serde_json::from_str(&json_str).expect("parsear JSON");
        assert_eq!(parsed["wayland_display"]["value"], "wayland-1");
        assert_eq!(parsed["wayland_display"]["status"], "ok");
        assert_eq!(parsed["config_json_valid"], true);
        assert_eq!(parsed["state_dir_writable"], true);
        assert!(parsed["compositor"]["name"].is_string());
        assert!(parsed["compositor"]["supports_hypr_config"].is_boolean());
        assert!(parsed["fonts"].is_array());
        assert!(parsed["dependencies"].is_array());

        let text = ok_report.format_text();
        assert!(text.contains("[OK]"));
        assert!(text.contains("Resumo:"));

        // config.json corrompido deve falhar com exit lógico != 0
        let bad_cfg = TestTempDir::new("bad_cfg");
        fs::write(bad_cfg.path().join("bar.luau"), "return Zenith.Box({})").unwrap();
        fs::write(bad_cfg.path().join("config.json"), "{not-valid-json").unwrap();

        let fail_report = collect_doctor_report_with(
            None,
            Some(bad_cfg.path().to_path_buf()),
            Some(state_dir.path().to_path_buf()),
        );
        assert_eq!(fail_report.wayland_display.status, CheckStatus::Warn);
        assert!(fail_report.config.config_json_exists);
        assert!(!fail_report.config.config_json_valid);
        assert_eq!(fail_report.config.status, CheckStatus::Fail);
        assert!(fail_report.has_failures());
        assert!(fail_report.format_text().contains("[FAIL]"));

        let bad_json = fail_report.to_json();
        assert_eq!(bad_json["config_json_valid"], false);
        assert_eq!(bad_json["config_status"], "fail");
    }

    #[test]
    fn test_init_creates_skips_and_force_overwrites() {
        let tpl = TestTempDir::new("tpl");
        let target = TestTempDir::new("target");
        let nested_tpl = tpl.path().join("core");
        fs::create_dir_all(&nested_tpl).unwrap();
        fs::write(tpl.path().join("bar.luau"), "-- bar").unwrap();
        fs::write(tpl.path().join("config.json"), r#"{"palette":"zenith"}"#).unwrap();
        fs::write(nested_tpl.join("theme.luau"), "-- theme").unwrap();

        // Diretório de destino novo dentro do tempdir
        let dest = target.path().join("zenith");
        let first = init_from_template(tpl.path(), &dest, false).expect("init inicial");
        assert_eq!(first.created, 3);
        assert_eq!(first.overwritten, 0);
        assert_eq!(first.skipped, 0);
        assert_eq!(
            fs::read_to_string(dest.join("config.json")).unwrap(),
            r#"{"palette":"zenith"}"#
        );

        // Modifica arquivo do usuário e reexecuta sem --force: deve preservar
        fs::write(dest.join("config.json"), r#"{"user":"kept"}"#).unwrap();
        let second = init_from_template(tpl.path(), &dest, false).expect("init sem force");
        assert_eq!(second.created, 0);
        assert_eq!(second.overwritten, 0);
        assert_eq!(second.skipped, 3);
        assert_eq!(
            fs::read_to_string(dest.join("config.json")).unwrap(),
            r#"{"user":"kept"}"#
        );

        // Com --force: deve sobrescrever
        let third = init_from_template(tpl.path(), &dest, true).expect("init com force");
        assert_eq!(third.created, 0);
        assert_eq!(third.overwritten, 3);
        assert_eq!(third.skipped, 0);
        assert_eq!(
            fs::read_to_string(dest.join("config.json")).unwrap(),
            r#"{"palette":"zenith"}"#
        );

        // Proteção contra cópia sobre si mesmo ou subdiretório
        assert!(init_from_template(tpl.path(), tpl.path(), false).is_err());
        assert!(init_from_template(tpl.path(), &tpl.path().join("nested_out"), false).is_err());
    }
}
