//! Hyprland IPC client and event streaming service.
//!
//! Connects to Hyprland's UNIX sockets (`.socket.sock` and `.socket2.sock`)
//! under `$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/`.
//! Provides real-time workspace and active window telemetry with graceful
//! fallback when not running inside a Hyprland compositor session.

use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::sync::{Arc, OnceLock, RwLock};
use std::time::Duration;

use serde::{Deserialize, Serialize};
use serde_json::Value;
use tracing::{debug, info, warn};

pub use crate::hypr_lua::{legacy_dispatch_to_lua, legacy_keyword_to_lua, lua_str};

/// Individual monitor/output item.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MonitorItem {
    pub id: i64,
    pub name: String,
    pub width: u32,
    pub height: u32,
    pub refresh_rate: f32,
    pub scale: f32,
    pub focused: bool,
    #[serde(default)]
    pub x: i32,
    #[serde(default)]
    pub y: i32,
}

/// Individual workspace status item.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct WorkspaceItem {
    pub id: i32,
    pub name: String,
    pub monitor: String,
    pub active: bool,
    pub urgent: bool,
    pub windows: u32,
}

/// Snapshot of all workspaces and current active workspace id.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct WorkspacesSnapshot {
    pub active: i32,
    pub workspaces: Vec<WorkspaceItem>,
    /// Workspace visível em cada monitor (barra por monitor destaca o seu, não o focado global)
    #[serde(default)]
    pub visible_by_monitor: std::collections::HashMap<String, i32>,
}

/// Snapshot of currently focused window.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct ActiveWindowSnapshot {
    pub title: String,
    pub class: String,
    pub address: String,
}

/// Individual client window status item.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ClientItem {
    pub address: String,
    pub title: String,
    pub class: String,
    pub initial_class: String,
    pub workspace_id: i32,
    pub workspace_name: String,
    pub floating: bool,
    pub fullscreen: bool,
    pub hidden: bool,
    pub monitor: i64,
    pub pid: i32,
    pub at: (i32, i32),
    pub size: (i32, i32),
}

/// Internal shared state.
struct HyprlandState {
    is_hyprland: bool,
    active_workspace: i32,
    workspaces: Vec<WorkspaceItem>,
    active_window: ActiveWindowSnapshot,
    clients: Vec<ClientItem>,
    monitors: Vec<MonitorItem>,
    gaps_out: u32,
    active_layout: String,
    socket_dir: Option<PathBuf>,
    /// Workspace visível em cada monitor (nome → id): `active` só marca o focado globalmente
    visible_by_monitor: std::collections::HashMap<String, i32>,
}

static STATE: OnceLock<Arc<RwLock<HyprlandState>>> = OnceLock::new();
static CHANGE_LISTENER: OnceLock<Arc<dyn Fn() + Send + Sync>> = OnceLock::new();
static FOCUS_CHANGE_LISTENER: OnceLock<Arc<dyn Fn() + Send + Sync>> = OnceLock::new();

/// Hyprland IPC service provider.
pub struct HyprlandService;

impl HyprlandService {
    /// Retrieve current workspaces snapshot.
    pub fn workspaces_snapshot() -> WorkspacesSnapshot {
        let state = Self::get_state();
        let r = state.read().unwrap_or_else(std::sync::PoisonError::into_inner);
        WorkspacesSnapshot {
            active: r.active_workspace,
            workspaces: r.workspaces.clone(),
            visible_by_monitor: r.visible_by_monitor.clone(),
        }
    }

    /// Retrieve current active window snapshot.
    pub fn active_window_snapshot() -> ActiveWindowSnapshot {
        let state = Self::get_state();
        let r = state.read().unwrap_or_else(std::sync::PoisonError::into_inner);
        r.active_window.clone()
    }

    /// Nome completo do layout de teclado ativo (ex.: "Portuguese (Brazil)").
    pub fn active_layout_name() -> String {
        Self::get_state().read().unwrap_or_else(std::sync::PoisonError::into_inner).active_layout.clone()
    }

    /// Retrieve active keyboard layout abbreviated to 2-letter ISO code.
    pub fn active_layout() -> String {
        let state = Self::get_state();
        let r = state.read().unwrap_or_else(std::sync::PoisonError::into_inner);
        let raw = &r.active_layout;
        let lower = raw.to_ascii_lowercase();
        if lower.contains("brazil") || lower.contains("abnt") || lower.contains("portuguese") {
            "BR".to_string()
        } else if lower.contains("english") || lower.contains("us") {
            "US".to_string()
        } else if lower.contains("spanish") || lower.contains("es") {
            "ES".to_string()
        } else if lower.contains("german") || lower.contains("de") {
            "DE".to_string()
        } else if lower.contains("french") || lower.contains("fr") {
            "FR".to_string()
        } else if lower.contains("japanese") || lower.contains("jp") {
            "JP".to_string()
        } else if lower.contains("russian") || lower.contains("ru") {
            "RU".to_string()
        } else {
            let code: String = raw.chars().filter(|c| c.is_alphabetic()).take(2).collect();
            if code.is_empty() {
                "BR".to_string()
            } else {
                code.to_uppercase()
            }
        }
    }

    /// Retrieve current client windows snapshot without synchronous socket blocks.
    pub fn clients_snapshot() -> Vec<ClientItem> {
        let state = Self::get_state();
        let r = state.read().unwrap_or_else(std::sync::PoisonError::into_inner);
        r.clients.clone()
    }

    /// Retrieve dynamic gaps_out configured in Hyprland.
    pub fn gaps_out() -> u32 {
        let state = Self::get_state();
        let r = state.read().unwrap_or_else(std::sync::PoisonError::into_inner);
        r.gaps_out
    }

    /// `activeWorkspace.id` de cada monitor em `j/monitors` (nome → id)
    pub fn parse_monitor_active_workspaces(resp: &str) -> std::collections::HashMap<String, i32> {
        let mut out = std::collections::HashMap::new();
        if let Ok(Value::Array(items)) = serde_json::from_str::<Value>(resp) {
            for m in items {
                if let (Some(name), Some(id)) = (m["name"].as_str(), m["activeWorkspace"]["id"].as_i64()) {
                    out.insert(name.to_string(), id as i32);
                }
            }
        }
        out
    }

    /// Parses JSON array from `j/monitors` into a list of MonitorItems.
    pub fn parse_monitors_json(resp: &str) -> Vec<MonitorItem> {
        #[derive(Deserialize)]
        struct RawMonitorJson {
            #[serde(default)]
            id: i64,
            #[serde(default)]
            name: String,
            #[serde(default = "default_width")]
            width: u32,
            #[serde(default = "default_height")]
            height: u32,
            #[serde(rename = "refreshRate", default = "default_refresh_rate")]
            refresh_rate: f32,
            #[serde(default = "default_scale")]
            scale: f32,
            #[serde(default)]
            focused: bool,
            #[serde(default)]
            x: i32,
            #[serde(default)]
            y: i32,
        }
        fn default_width() -> u32 { 1920 }
        fn default_height() -> u32 { 1080 }
        fn default_refresh_rate() -> f32 { 60.0 }
        fn default_scale() -> f32 { 1.0 }

        if let Ok(items) = serde_json::from_str::<Vec<RawMonitorJson>>(resp) {
            items.into_iter().map(|item| MonitorItem {
                id: item.id,
                name: item.name,
                width: item.width,
                height: item.height,
                refresh_rate: item.refresh_rate,
                scale: item.scale,
                focused: item.focused,
                x: item.x,
                y: item.y,
            }).collect()
        } else {
            Vec::new()
        }
    }

    /// Retrieve current monitors snapshot from non-blocking Hyprland state cache.
    pub fn monitors() -> Vec<MonitorItem> {
        let state_arc = Self::get_state();
        let r = state_arc.read().unwrap_or_else(std::sync::PoisonError::into_inner);
        if !r.monitors.is_empty() {
            r.monitors.clone()
        } else {
            vec![MonitorItem {
                id: 0,
                name: "DP-1".to_string(),
                width: 1366,
                height: 768,
                refresh_rate: 60.0,
                scale: 1.0,
                focused: true,
                x: 0,
                y: 0,
            }]
        }
    }

    /// Focus a window by address (e.g. `0x1234abcd`).
    pub fn focus_window(address: &str) -> Result<(), String> {
        let arg = if address.starts_with("address:") {
            address.to_string()
        } else {
            format!("address:{}", address)
        };
        Self::dispatch("focuswindow", &arg)
    }

    /// Toggle window minimize (via special:minimized) or focus window if on another workspace.
    pub fn toggle_minimize_or_focus(address: &str) -> Result<(), String> {
        let clean_addr = if let Some(stripped) = address.strip_prefix("address:") {
            stripped
        } else {
            address
        };

        let state_arc = Self::get_state();
        let (active_ws, client_ws, is_focused) = {
            let r = state_arc.read().unwrap_or_else(std::sync::PoisonError::into_inner);
            let active_ws = r.active_workspace;
            let client = r.clients.iter().find(|c| {
                let a1 = c.address.trim_start_matches("0x");
                let a2 = clean_addr.trim_start_matches("0x");
                !a1.is_empty() && a1.eq_ignore_ascii_case(a2)
            });
            let client_ws = client.map(|c| (c.workspace_id, c.workspace_name.clone()));
            let is_focused = {
                let a1 = clean_addr.trim_start_matches("0x");
                let a2 = r.active_window.address.trim_start_matches("0x");
                !a1.is_empty() && a1.eq_ignore_ascii_case(a2)
            };
            (active_ws, client_ws, is_focused)
        };

        let target_arg = if clean_addr.starts_with("0x") {
            format!("address:{}", clean_addr)
        } else {
            format!("address:0x{}", clean_addr)
        };

        let res = if let Some((ws_id, ws_name)) = client_ws {
            if ws_name.starts_with("special") || ws_id < 0 {
                // Restore from minimized special workspace back to original workspace
                let target_restore_ws = if let Some(stripped) = ws_name.strip_prefix("special:minimized_") {
                    stripped.parse::<i32>().unwrap_or(active_ws)
                } else {
                    active_ws
                };
                let _ = Self::dispatch("movetoworkspace", &format!("{},{}", target_restore_ws, target_arg));
                Self::dispatch("focuswindow", &target_arg)
            } else if is_focused {
                // Currently focused on active workspace -> minimize to special:minimized_{active_ws}
                Self::dispatch("movetoworkspacesilent", &format!("special:minimized_{},{}", active_ws, target_arg))
            } else {
                // Not focused or in another workspace -> focus window
                Self::dispatch("focuswindow", &target_arg)
            }
        } else {
            Self::dispatch("focuswindow", &target_arg)
        };

        notify_change();
        res
    }

    /// Dispatch a compositor command (e.g. `workspace`, `movetoworkspace`, `focuswindow`).
    pub fn dispatch(dispatcher: &str, arg: &str) -> Result<(), String> {
        let state_arc = Self::get_state();
        let (is_hypr, socket_dir) = {
            let r = state_arc.read().unwrap_or_else(std::sync::PoisonError::into_inner);
            (r.is_hyprland, r.socket_dir.clone())
        };

        if is_hypr {
            let lua_expr = legacy_dispatch_to_lua(dispatcher, arg).map_err(|e| {
                warn!("Failed to translate Hyprland dispatch '{dispatcher} {arg}': {e}");
                e
            })?;
            let cmd = format!("dispatch {lua_expr}");
            let mut sent = false;
            if let Some(ref dir) = socket_dir {
                let cmd_sock = dir.join(".socket.sock");
                if let Ok(resp) = send_socket_command(&cmd_sock, &cmd) {
                    debug!("Hyprland dispatch socket response: {}", resp.trim());
                    sent = true;
                }
            }

            if !sent {
                // Direct socket rediscovery (zero-subprocess)
                if let Some(fresh_dir) = resolve_hypr_dir() {
                    let cmd_sock = fresh_dir.join(".socket.sock");
                    let _ = send_socket_command(&cmd_sock, &cmd);
                }
            }
        } else {
            // Forward command to Sway IPC if active
            if let Ok(sway_sock) = std::env::var("SWAYSOCK") {
                if dispatcher == "workspace" {
                    let _ = send_sway_ipc(Path::new(&sway_sock), 0, &format!("workspace {}", arg));
                }
            }

            // Fallback / mock mode: update internal state so UI responds reactively
            if dispatcher == "workspace" {
                if let Ok(id) = arg.parse::<i32>() {
                    let mut w = state_arc.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                    w.active_workspace = id;
                    for item in &mut w.workspaces {
                        item.active = item.id == id;
                    }
                    ensure_active_workspace(&mut w.workspaces, id);
                }
            } else if dispatcher == "focuswindow" {
                let addr = arg.strip_prefix("address:").unwrap_or(arg);
                let mut w = state_arc.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                if let Some(target) = w.clients.iter().find(|c| c.address == addr).cloned() {
                    w.active_window = ActiveWindowSnapshot {
                        title: target.title,
                        class: target.class,
                        address: target.address,
                    };
                    w.active_workspace = target.workspace_id;
                    let target_ws = target.workspace_id;
                    for item in &mut w.workspaces {
                        item.active = item.id == target_ws;
                    }
                }
            }
            notify_change();
        }

        Ok(())
    }

    /// Send a keyword configuration command to Hyprland (e.g. dynamic layerrule).
    pub fn keyword(key: &str, value: &str) -> Result<(), String> {
        let state_arc = Self::get_state();
        let (is_hypr, socket_dir) = {
            let r = state_arc.read().unwrap_or_else(std::sync::PoisonError::into_inner);
            (r.is_hyprland, r.socket_dir.clone())
        };

        if is_hypr {
            let lua_code = legacy_keyword_to_lua(key, value).map_err(|e| {
                warn!("Failed to translate Hyprland keyword '{key} {value}': {e}");
                e
            })?;
            let cmd = format!("eval {}", lua_code);
            let mut sent = false;
            if let Some(ref dir) = socket_dir {
                let cmd_sock = dir.join(".socket.sock");
                if let Ok(resp) = send_socket_command(&cmd_sock, &cmd) {
                    debug!("Hyprland keyword socket response: {}", resp.trim());
                    sent = true;
                }
            }

            if !sent {
                // Direct socket rediscovery (zero-subprocess)
                if let Some(fresh_dir) = resolve_hypr_dir() {
                    let cmd_sock = fresh_dir.join(".socket.sock");
                    sent = send_socket_command(&cmd_sock, &cmd).is_ok();
                }
            }
            if !sent {
                return Err(format!("Hyprland socket indisponível para keyword '{key}'"));
            }
            return Ok(());
        }

        // Fora do Hyprland nada é aplicado: o chamador (ex.: Services.HyprKeyword) precisa saber
        Err("not running under Hyprland".to_string())
    }

    /// Parseia resposta JSON de `j/getoption <key>` do Hyprland 0.57 para valor escalar simples.
    pub fn parse_option_json(raw: &str) -> Result<Value, String> {
        let v: Value = serde_json::from_str(raw.trim())
            .map_err(|e| format!("invalid getoption json: {e}"))?;
        let obj = v.as_object().ok_or_else(|| "getoption response is not an object".to_string())?;
        if let Some(n) = obj.get("int").and_then(Value::as_i64) {
            return Ok(Value::Number(n.into()));
        }
        if let Some(f) = obj.get("float").and_then(Value::as_f64) {
            if let Some(num) = serde_json::Number::from_f64(f) {
                return Ok(Value::Number(num));
            }
        }
        if let Some(s) = obj.get("str").and_then(Value::as_str) {
            return Ok(Value::String(s.to_string()));
        }
        if let Some(css) = obj.get("css").and_then(Value::as_str) {
            let parts: Vec<&str> = css.split_whitespace().collect();
            if !parts.is_empty() && parts.iter().all(|p| *p == parts[0]) {
                if let Ok(n) = parts[0].parse::<i64>() {
                    return Ok(Value::Number(n.into()));
                }
            }
            return Ok(Value::String(css.to_string()));
        }
        Err("getoption response had no scalar value".to_string())
    }

    /// Consulta o valor atual de uma opção do compositor via `.socket.sock` (`j/getoption`).
    pub fn get_option(key: &str) -> Result<Value, String> {
        let key = key.trim();
        if key.is_empty() || key.contains('\n') || key.contains('\r') {
            return Err("invalid option key".to_string());
        }
        let state_arc = Self::get_state();
        let (is_hypr, socket_dir) = {
            let r = state_arc.read().unwrap_or_else(std::sync::PoisonError::into_inner);
            (r.is_hyprland, r.socket_dir.clone())
        };
        if !is_hypr {
            return Err("not running under Hyprland".to_string());
        }
        let cmd = format!("j/getoption {key}");
        let resp = socket_dir
            .as_ref()
            .and_then(|d| send_socket_command(&d.join(".socket.sock"), &cmd).ok())
            .or_else(|| {
                resolve_hypr_dir()
                    .and_then(|d| send_socket_command(&d.join(".socket.sock"), &cmd).ok())
            })
            .ok_or_else(|| format!("Hyprland socket indisponível para getoption '{key}'"))?;
        Self::parse_option_json(&resp)
    }

    /// Recarrega a configuração do compositor via `.socket.sock` (`reload`).
    pub fn reload() -> Result<(), String> {
        let state_arc = Self::get_state();
        let (is_hypr, socket_dir) = {
            let r = state_arc.read().unwrap_or_else(std::sync::PoisonError::into_inner);
            (r.is_hyprland, r.socket_dir.clone())
        };
        if !is_hypr {
            return Err("not running under Hyprland".to_string());
        }
        let sent = socket_dir
            .as_ref()
            .and_then(|d| send_socket_command(&d.join(".socket.sock"), "reload").ok())
            .or_else(|| {
                resolve_hypr_dir()
                    .and_then(|d| send_socket_command(&d.join(".socket.sock"), "reload").ok())
            })
            .is_some();
        if sent {
            Ok(())
        } else {
            Err("Hyprland socket indisponível para reload".to_string())
        }
    }

    /// Gera o conteúdo determinístico de `zenith-overrides.lua` a partir de pares `(keyword, valor)`.
    pub fn format_overrides_lua(entries: &[(String, String)]) -> Result<String, String> {
        let mut sorted: Vec<(&str, &str)> = entries
            .iter()
            .map(|(k, v)| (k.trim(), v.trim()))
            .filter(|(k, _)| !k.is_empty())
            .collect();
        sorted.sort_by(|a, b| a.0.cmp(b.0));

        let mut out = String::from(
            "-- Generated by Zenith-Shell (Hyprland Settings). Do not edit manually.\n\
             -- Carregue no final do seu hyprland.lua:\n\
             --   pcall(dofile, os.getenv(\"HOME\") .. \"/.config/hypr/zenith-overrides.lua\")\n",
        );
        for (k, v) in sorted {
            let line = legacy_keyword_to_lua(k, v)?;
            out.push_str(&line);
            out.push('\n');
        }
        Ok(out)
    }

    /// Caminho padrão de `zenith-overrides.lua` (`$XDG_CONFIG_HOME/hypr/` ou `$HOME/.config/hypr/`).
    pub fn default_overrides_path() -> Result<PathBuf, String> {
        let base = std::env::var_os("XDG_CONFIG_HOME")
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
            .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))
            .ok_or_else(|| "cannot resolve config directory (HOME/XDG_CONFIG_HOME unset)".to_string())?;
        Ok(base.join("hypr").join("zenith-overrides.lua"))
    }

    /// Grava `zenith-overrides.lua` atomicamente em um caminho explícito.
    pub fn write_overrides_lua_to(path: &Path, entries: &[(String, String)]) -> Result<PathBuf, String> {
        let content = Self::format_overrides_lua(entries)?;
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)
                .map_err(|e| format!("failed to create {}: {e}", parent.display()))?;
        }
        let tmp = path.with_extension(format!("lua.tmp.{}", std::process::id()));
        std::fs::write(&tmp, content.as_bytes())
            .map_err(|e| format!("failed to write {}: {e}", tmp.display()))?;
        std::fs::rename(&tmp, path)
            .map_err(|e| format!("failed to rename {} -> {}: {e}", tmp.display(), path.display()))?;
        Ok(path.to_path_buf())
    }

    /// Grava `~/.config/hypr/zenith-overrides.lua` atomicamente.
    pub fn write_overrides_lua(entries: &[(String, String)]) -> Result<PathBuf, String> {
        let path = Self::default_overrides_path()?;
        Self::write_overrides_lua_to(&path, entries)
    }

    /// Verifica se o arquivo `hyprland.lua` informado já carrega `zenith-overrides.lua` (fora de comentários).
    pub fn is_overrides_wired_in(config_path: &Path) -> bool {
        let Ok(content) = std::fs::read_to_string(config_path) else {
            return false;
        };
        content.lines().any(|line| {
            let trimmed = line.trim();
            !trimmed.starts_with("--") && !trimmed.starts_with('#') && trimmed.contains("zenith-overrides.lua")
        })
    }

    /// Verifica se `~/.config/hypr/hyprland.lua` já referencia `zenith-overrides.lua`.
    pub fn is_overrides_wired() -> bool {
        let Ok(overrides_path) = Self::default_overrides_path() else {
            return false;
        };
        let Some(hypr_dir) = overrides_path.parent() else {
            return false;
        };
        Self::is_overrides_wired_in(&hypr_dir.join("hyprland.lua"))
    }

    /// Automatically configure hardware-accelerated dual-kawase blur layer rules in Hyprland
    /// for Zenith bar, dock, and overlays without CPU/SHM cost.
    pub fn apply_glassmorphism_rules() {
        let rules = Self::glassmorphism_layer_rules();

        for (k, v) in rules {
            let _ = Self::keyword(k, v);
        }
    }

    /// Canonical Hyprland layer rules for Zenith bar, popups, OSD/Toast, and dock.
    pub const fn glassmorphism_layer_rules() -> [(&'static str, &'static str); 8] {
        [
            ("layerrule", "blur, zenith-bar"),
            ("layerrule", "ignorezero, zenith-bar"),
            ("layerrule", "blur, zenith-popup-.*"),
            ("layerrule", "ignorezero, zenith-popup-.*"),
            ("layerrule", "blur, zenith-osd"),
            ("layerrule", "ignorezero, zenith-osd"),
            ("layerrule", "blur, zenith-dock"),
            ("layerrule", "ignorezero, zenith-dock"),
        ]
    }

    /// Queries `j/binds` directly over Hyprland's UNIX command socket without spawning `hyprctl`.
    pub fn keybinds_json() -> String {
        let Some(dir) = resolve_hypr_dir() else {
            return "[]".to_string();
        };
        send_socket_command(&dir.join(".socket.sock"), "j/binds")
            .ok()
            .filter(|s| s.trim_start().starts_with('['))
            .unwrap_or_else(|| "[]".to_string())
    }

    /// Register a callback invoked whenever Hyprland state changes.
    pub fn set_change_listener<F>(callback: F)
    where
        F: Fn() + Send + Sync + 'static,
    {
        let _ = CHANGE_LISTENER.set(Arc::new(callback));
    }

    /// Register a callback invoked whenever window or workspace focus changes in Hyprland.
    pub fn set_focus_change_listener<F>(callback: F)
    where
        F: Fn() + Send + Sync + 'static,
    {
        let _ = FOCUS_CHANGE_LISTENER.set(Arc::new(callback));
    }

    /// Returns whether the service is actively connected to a real Hyprland instance.
    pub fn is_hyprland() -> bool {
        let state = Self::get_state();
        state.read().unwrap_or_else(std::sync::PoisonError::into_inner).is_hyprland
    }

    fn get_state() -> &'static Arc<RwLock<HyprlandState>> {
        STATE.get_or_init(|| {
            let dir_opt = resolve_hypr_dir();

            if let Some(dir) = dir_opt {
                let cmd_sock = dir.join(".socket.sock");
                let event_sock = dir.join(".socket2.sock");

                let mut active_workspace = 1;
                let mut workspaces = Vec::new();
                let mut active_window = ActiveWindowSnapshot::default();

                // Query initial active workspace
                if let Ok(resp) = send_socket_command(&cmd_sock, "j/activeworkspace") {
                    if let Ok(val) = serde_json::from_str::<Value>(&resp) {
                        active_workspace = val["id"].as_i64().unwrap_or(1) as i32;
                    }
                }

                // Query initial workspaces
                if let Ok(resp) = send_socket_command(&cmd_sock, "j/workspaces") {
                    if let Ok(Value::Array(items)) = serde_json::from_str::<Value>(&resp) {
                        for item in items {
                            let id = item["id"].as_i64().unwrap_or(0) as i32;
                            let name = item["name"].as_str().unwrap_or("").to_string();
                            if id < 0 || name.starts_with("special") {
                                continue;
                            }
                            let monitor = item["monitor"].as_str().unwrap_or("").to_string();
                            let windows = item["windows"].as_u64().unwrap_or(0) as u32;
                            let urgent = item["urgent"].as_bool().unwrap_or(false);
                            workspaces.push(WorkspaceItem {
                                id,
                                name,
                                monitor,
                                active: id == active_workspace,
                                urgent,
                                windows,
                            });
                        }
                    }
                }

                ensure_active_workspace(&mut workspaces, active_workspace);

                // Query initial active window
                if let Ok(resp) = send_socket_command(&cmd_sock, "j/activewindow") {
                    if let Ok(val) = serde_json::from_str::<Value>(&resp) {
                        let title = val["title"].as_str().unwrap_or("").to_string();
                        let class = val["class"].as_str().unwrap_or("").to_string();
                        let address = val["address"].as_str().unwrap_or("").to_string();
                        active_window = ActiveWindowSnapshot { title, class, address };
                    }
                }

                // Query initial client windows
                let mut clients = Vec::new();
                if let Ok(resp) = send_socket_command(&cmd_sock, "j/clients") {
                    clients = parse_clients_json(&resp);
                }

                // Query initial monitors
                let mut monitors = Vec::new();
                let mut visible_by_monitor = std::collections::HashMap::new();
                if let Ok(resp) = send_socket_command(&cmd_sock, "j/monitors") {
                    monitors = Self::parse_monitors_json(&resp);
                    visible_by_monitor = Self::parse_monitor_active_workspaces(&resp);
                }

                let gaps_out = query_gaps_out(&cmd_sock);

                info!(
                    "Hyprland IPC detected at {}. Initial workspace: {}, active window: '{}', clients: {}, monitors: {}, gaps: {}",
                    dir.display(),
                    active_workspace,
                    active_window.class,
                    clients.len(),
                    monitors.len(),
                    gaps_out
                );

                let state = Arc::new(RwLock::new(HyprlandState {
                    is_hyprland: true,
                    active_workspace,
                    workspaces,
                    active_window,
                    clients,
                    monitors,
                    gaps_out,
                    active_layout: "Portuguese (Brazil)".to_string(),
                    socket_dir: Some(dir),
                    visible_by_monitor,
                }));

                // Spawn background event listener thread for .socket2.sock
                spawn_event_listener(event_sock, cmd_sock.clone(), state.clone());

                // Auto-configure hardware blur and ignorezero rules in Hyprland
                for (k, v) in Self::glassmorphism_layer_rules() {
                    if let Ok(lua_code) = legacy_keyword_to_lua(k, v) {
                        let cmd = format!("eval {}\n", lua_code);
                        let _ = send_socket_command(&cmd_sock, &cmd);
                    }
                }

                state
            } else {
                let mut active_workspace = 1;
                let mut workspaces = Vec::new();
                let active_window = ActiveWindowSnapshot {
                    title: "Zenith Shell".to_string(),
                    class: "zenith".to_string(),
                    address: String::new(),
                };

                // Check for Sway / i3-ipc compositor socket
                if let Ok(sway_sock_str) = std::env::var("SWAYSOCK") {
                    let sock_path = PathBuf::from(sway_sock_str);
                    if sock_path.exists() {
                        info!("Sway IPC detected at {}. Initializing Sway compositor backend.", sock_path.display());
                        if let Ok(resp) = send_sway_ipc(&sock_path, 1, "") {
                            if let Ok(Value::Array(items)) = serde_json::from_str::<Value>(&resp) {
                                for item in items {
                                    let id = item["num"].as_i64().unwrap_or(item["id"].as_i64().unwrap_or(1)) as i32;
                                    let name = item["name"].as_str().unwrap_or("").to_string();
                                    let monitor = item["output"].as_str().unwrap_or("").to_string();
                                    let active = item["focused"].as_bool().unwrap_or(false);
                                    let urgent = item["urgent"].as_bool().unwrap_or(false);
                                    if active {
                                        active_workspace = id;
                                    }
                                    workspaces.push(WorkspaceItem {
                                        id,
                                        name,
                                        monitor,
                                        active,
                                        urgent,
                                        windows: 1,
                                    });
                                }
                            }
                        }
                    }
                }

                if workspaces.is_empty() {
                    info!("Running Compositor/HyprlandService in fallback mode.");
                    ensure_active_workspace(&mut workspaces, 1);
                }

                Arc::new(RwLock::new(HyprlandState {
                    is_hyprland: false,
                    active_workspace,
                    workspaces,
                    active_window,
                    clients: Vec::new(),
                    monitors: vec![MonitorItem {
                        id: 0,
                        name: "DP-1".to_string(),
                        width: 1366,
                        height: 768,
                        refresh_rate: 60.0,
                        scale: 1.0,
                        focused: true,
                        x: 0,
                        y: 0,
                    }],
                    gaps_out: 10,
                    active_layout: "Portuguese (Brazil)".to_string(),
                    socket_dir: None,
                    visible_by_monitor: std::collections::HashMap::new(),
                }))
            }
        })
    }
}

/// Resolve the Hyprland runtime directory containing IPC sockets.
fn resolve_hypr_dir() -> Option<PathBuf> {
    let runtime_dir = std::env::var("XDG_RUNTIME_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|_| PathBuf::from(format!("/run/user/{}", zenith_core::current_uid())));

    if let Ok(his) = std::env::var("HYPRLAND_INSTANCE_SIGNATURE") {
        let trimmed = his.trim();
        if !trimmed.is_empty() {
            let dir = runtime_dir.join("hypr").join(trimmed);
            if dir.join(".socket2.sock").exists() {
                return Some(dir);
            }
        }
    }

    // Auto-discovery: check runtime_dir/hypr/
    let hypr_base = runtime_dir.join("hypr");
    if hypr_base.is_dir() {
        if let Ok(entries) = std::fs::read_dir(&hypr_base) {
            for entry in entries.flatten() {
                let path = entry.path();
                if path.is_dir() && path.join(".socket2.sock").exists() {
                    return Some(path);
                }
            }
        }
    }

    None
}

/// Send request to Hyprland command socket (`.socket.sock`) and read full response.
fn send_socket_command(cmd_sock: &Path, cmd: &str) -> std::io::Result<String> {
    let mut stream = UnixStream::connect(cmd_sock)?;
    stream.set_read_timeout(Some(Duration::from_millis(60)))?;
    stream.set_write_timeout(Some(Duration::from_millis(60)))?;
    stream.write_all(cmd.as_bytes())?;
    stream.shutdown(std::net::Shutdown::Write)?;

    let mut response = String::new();
    stream.read_to_string(&mut response)?;
    Ok(response)
}

/// Maximum permissible i3-ipc response payload (16 MB) to prevent runaway memory allocation.
pub const MAX_I3_IPC_PAYLOAD: usize = 16 * 1024 * 1024;

/// Validates an i3-ipc header (14 bytes) checking magic signature and maximum payload size bounds.
pub fn validate_i3_ipc_header(header: &[u8; 14]) -> Result<usize, String> {
    if &header[0..6] != b"i3-ipc" {
        return Err("Invalid i3-ipc magic header".to_string());
    }
    let resp_len = u32::from_ne_bytes(
        header[6..10]
            .try_into()
            .map_err(|e: std::array::TryFromSliceError| e.to_string())?,
    ) as usize;
    if resp_len > MAX_I3_IPC_PAYLOAD {
        return Err(format!(
            "i3-ipc response length {} exceeds safety ceiling of {} bytes",
            resp_len, MAX_I3_IPC_PAYLOAD
        ));
    }
    Ok(resp_len)
}

/// Send request to Sway i3-ipc UNIX socket and read full response.
fn send_sway_ipc(sock_path: &Path, msg_type: u32, payload: &str) -> Result<String, Box<dyn std::error::Error>> {
    let mut stream = UnixStream::connect(sock_path)?;
    stream.set_read_timeout(Some(Duration::from_millis(300)))?;
    stream.set_write_timeout(Some(Duration::from_millis(300)))?;

    let magic = b"i3-ipc";
    let len = payload.len() as u32;
    stream.write_all(magic)?;
    stream.write_all(&len.to_ne_bytes())?;
    stream.write_all(&msg_type.to_ne_bytes())?;
    if !payload.is_empty() {
        stream.write_all(payload.as_bytes())?;
    }

    let mut header = [0u8; 14];
    stream.read_exact(&mut header)?;
    let resp_len = validate_i3_ipc_header(&header)?;
    let mut resp_buf = vec![0u8; resp_len];
    stream.read_exact(&mut resp_buf)?;
    Ok(String::from_utf8(resp_buf)?)
}

/// Resync all Hyprland state snapshots from command socket upon reconnect.
fn resync_hyprland_state(cmd_sock: &Path, state: &Arc<RwLock<HyprlandState>>) {
    let mut active_workspace = 1;
    let mut workspaces = Vec::new();
    let mut active_window = ActiveWindowSnapshot {
        title: "Zenith Shell".to_string(),
        class: "zenith".to_string(),
        address: String::new(),
    };
    let mut clients = Vec::new();

    if let Ok(resp) = send_socket_command(cmd_sock, "j/activeworkspace") {
        if let Ok(val) = serde_json::from_str::<Value>(&resp) {
            if let Some(id) = val["id"].as_i64() {
                active_workspace = id as i32;
            }
        }
    }

    if let Ok(resp) = send_socket_command(cmd_sock, "j/workspaces") {
        if let Ok(Value::Array(items)) = serde_json::from_str::<Value>(&resp) {
            for item in items {
                let id = item["id"].as_i64().unwrap_or(1) as i32;
                let name = item["name"].as_str().unwrap_or("").to_string();
                if id < 0 || name.starts_with("special") {
                    continue;
                }
                let urgent = item["urgent"].as_bool().unwrap_or(false);
                let monitor = item["monitor"].as_str().unwrap_or("").to_string();
                let windows = item["windows"].as_u64().unwrap_or(0) as u32;
                workspaces.push(WorkspaceItem {
                    id,
                    name,
                    monitor,
                    active: id == active_workspace,
                    urgent,
                    windows,
                });
            }
        }
    }
    workspaces.sort_by_key(|w| w.id);
    ensure_active_workspace(&mut workspaces, active_workspace);

    if let Ok(resp) = send_socket_command(cmd_sock, "j/activewindow") {
        if let Ok(val) = serde_json::from_str::<Value>(&resp) {
            active_window = ActiveWindowSnapshot {
                title: val["title"].as_str().unwrap_or("").to_string(),
                class: val["class"].as_str().unwrap_or("").to_string(),
                address: val["address"].as_str().unwrap_or("").to_string(),
            };
        }
    }

    if let Ok(resp) = send_socket_command(cmd_sock, "j/clients") {
        clients = parse_clients_json(&resp);
    }

    let mut monitors = Vec::new();
    let mut visible_by_monitor = std::collections::HashMap::new();
    if let Ok(resp) = send_socket_command(cmd_sock, "j/monitors") {
        monitors = HyprlandService::parse_monitors_json(&resp);
        visible_by_monitor = HyprlandService::parse_monitor_active_workspaces(&resp);
    }
    let gaps_out = query_gaps_out(cmd_sock);

    if let Ok(mut w) = state.write() {
        w.is_hyprland = true;
        w.active_workspace = active_workspace;
        w.workspaces = workspaces;
        w.active_window = active_window;
        w.clients = clients;
        if !visible_by_monitor.is_empty() {
            w.visible_by_monitor = visible_by_monitor;
        }
        if !monitors.is_empty() {
            w.monitors = monitors;
        }
        w.gaps_out = gaps_out;
    }
    notify_change();
}

/// Spawn the background thread streaming events from `.socket2.sock` with resilient auto-reconnect and exponential backoff.
fn spawn_event_listener(
    initial_event_sock: PathBuf,
    initial_cmd_sock: PathBuf,
    state: Arc<RwLock<HyprlandState>>,
) {
    let _ = std::thread::Builder::new()
        .name("hyprland-ipc".to_string())
        .spawn(move || {
            let mut event_sock = initial_event_sock;
            let mut cmd_sock = initial_cmd_sock;
            let mut backoff = Duration::from_millis(50);
            let max_backoff = Duration::from_millis(2000);

            loop {
                // If socket doesn't exist on disk, re-resolve hypr runtime directory
                if !event_sock.exists() {
                    if let Some(dir) = resolve_hypr_dir() {
                        event_sock = dir.join(".socket2.sock");
                        cmd_sock = dir.join(".socket.sock");
                        if let Ok(mut w) = state.write() {
                            w.socket_dir = Some(dir);
                            w.is_hyprland = true;
                        }
                    }
                }

                match UnixStream::connect(&event_sock) {
                    Ok(stream) => {
                        info!("Connected to Hyprland event stream: {}", event_sock.display());
                        backoff = Duration::from_millis(50);

                        // Timeout curto para detectar movimentação/redimensionamento de janelas floating
                        // (Hyprland não emite evento no socket2 ao arrastar ou redimensionar janelas float).
                        let _ = stream.set_read_timeout(Some(Duration::from_millis(200)));

                        // Resynchronize state upon fresh connection
                        resync_hyprland_state(&cmd_sock, &state);

                        let mut reader = BufReader::new(stream);
                        let mut line = String::new();
                        loop {
                            line.clear();
                            match reader.read_line(&mut line) {
                                Ok(0) => {
                                    warn!("Hyprland event socket closed (EOF)");
                                    break;
                                }
                                Ok(_) => {
                                    let trimmed = line.trim_end_matches(&['\r', '\n'][..]);
                                    handle_event_line(trimmed, &cmd_sock, &state);
                                }
                                Err(e)
                                    if e.kind() == std::io::ErrorKind::WouldBlock
                                        || e.kind() == std::io::ErrorKind::TimedOut =>
                                {
                                    if has_floating_client(&state)
                                        && resync_clients_if_geometry_changed(&cmd_sock, &state)
                                    {
                                        notify_change();
                                    }
                                }
                                Err(e) => {
                                    warn!("Hyprland event socket read error: {}", e);
                                    break;
                                }
                            }
                        }
                    }
                    Err(e) => {
                        debug!("Waiting for Hyprland event socket ({}), retry in {:?}...", e, backoff);
                    }
                }

                std::thread::sleep(backoff);
                backoff = (backoff * 2).min(max_backoff);
            }
        });
}

/// Process a single event line from Hyprland event socket (`.socket2.sock`).
/// Eventos do socket2 trazem endereços sem `0x`; o JSON de `j/clients` traz com prefixo.
fn normalize_address(addr: &str) -> &str {
    addr.trim().trim_start_matches("0x")
}

fn handle_event_line(line: &str, cmd_sock: &Path, state: &Arc<RwLock<HyprlandState>>) {
    let line = line.trim();
    if line.is_empty() {
        return;
    }

    if let Some((event, data)) = line.split_once(">>") {
        let mut changed = false;

        match event {
            "workspace" | "workspacev2" => {
                let ws_str = if let Some((id_str, _)) = data.split_once(',') {
                    id_str.trim()
                } else {
                    data.trim()
                };
                let ws_id = ws_str.parse::<i32>().unwrap_or_else(|_| {
                    let r = state.read().unwrap_or_else(std::sync::PoisonError::into_inner);
                    r.workspaces
                        .iter()
                        .find(|w| w.name == ws_str)
                        .map(|w| w.id)
                        .unwrap_or(1)
                });

                {
                    let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                    w.active_workspace = ws_id;
                    for item in &mut w.workspaces {
                        item.active = item.id == ws_id || item.name == ws_str;
                    }
                    ensure_active_workspace(&mut w.workspaces, ws_id);
                    let focused_mon = w.monitors.iter().find(|m| m.focused).map(|m| m.name.clone());
                    let ws_mon = w.workspaces.iter().find(|i| i.id == ws_id).map(|i| i.monitor.clone()).filter(|m| !m.is_empty());
                    if let Some(mon) = ws_mon.or(focused_mon) {
                        if let Some(item) = w.workspaces.iter_mut().find(|i| i.id == ws_id && i.monitor.is_empty()) {
                            item.monitor = mon.clone();
                        }
                        w.visible_by_monitor.insert(mon, ws_id);
                    }
                }
                resync_clients(cmd_sock, state);
                notify_focus_change();
                changed = true;
            }
            "focusedmon" => {
                // Format: MONITOR,WORKSPACENAME
                let mon_name = data.split(',').next().unwrap_or("").trim();
                if let Some((_, ws_name)) = data.split_once(',') {
                    let ws_name = ws_name.trim();
                    let ws_id = ws_name.parse::<i32>().unwrap_or(1);
                    {
                        let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                        w.active_workspace = ws_id;
                        for item in &mut w.workspaces {
                            item.active = item.id == ws_id || item.name == ws_name;
                        }
                        for mon in &mut w.monitors {
                            mon.focused = mon.name == mon_name;
                        }
                        w.visible_by_monitor.insert(mon_name.to_string(), ws_id);
                    }
                    resync_clients(cmd_sock, state);
                    changed = true;
                }
            }
            "monitoradded" | "monitoraddedv2" | "monitorremoved" => {
                if let Ok(resp) = send_socket_command(cmd_sock, "j/monitors") {
                    let new_mons = HyprlandService::parse_monitors_json(&resp);
                    if !new_mons.is_empty() {
                        let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                        w.monitors = new_mons;
                        w.visible_by_monitor = HyprlandService::parse_monitor_active_workspaces(&resp);
                    }
                }
                changed = true;
            }
            "activewindowv2" => {
                let addr = data.split(',').next().unwrap_or("").trim().to_string();
                let has_focused_client = !addr.is_empty() && addr != ",";
                let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                w.active_window.address = addr.clone();
                let client_info = w.clients.iter().find(|c| {
                    let a1 = c.address.trim_start_matches("0x");
                    let a2 = addr.trim_start_matches("0x");
                    !a1.is_empty() && a1.eq_ignore_ascii_case(a2)
                }).map(|c| (c.class.clone(), c.title.clone()));

                if let Some((cls, ttl)) = client_info {
                    w.active_window.class = cls;
                    w.active_window.title = ttl;
                    drop(w);
                } else {
                    drop(w);
                    if has_focused_client {
                        resync_clients(cmd_sock, state);
                        let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                        let client_info = w.clients.iter().find(|c| {
                            let a1 = c.address.trim_start_matches("0x");
                            let a2 = addr.trim_start_matches("0x");
                            !a1.is_empty() && a1.eq_ignore_ascii_case(a2)
                        }).map(|c| (c.class.clone(), c.title.clone()));
                        if let Some((cls, ttl)) = client_info {
                            w.active_window.class = cls;
                            w.active_window.title = ttl;
                        }
                    }
                }
                if has_focused_client {
                    notify_focus_change();
                }
                changed = true;
            }
            "activewindow" => {
                // Format: WINDOWCLASS,WINDOWTITLE
                let (class, title) = if let Some((c, t)) = data.split_once(',') {
                    (c.trim().to_string(), t.trim().to_string())
                } else {
                    (data.trim().to_string(), String::new())
                };

                let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                w.active_window.class = class.clone();
                w.active_window.title = title.clone();
                if let Some(c) = w.clients.iter().find(|c| c.class == class && c.title == title) {
                    w.active_window.address = c.address.clone();
                }
                changed = true;
            }
            // Título mudou sem troca de foco (aba do navegador, cwd do terminal). Formato: ADDRESS,TITLE.
            // `windowtitle` (v1, só endereço) é emitido junto e ignorado.
            "windowtitlev2" => {
                if let Some((addr, title)) = data.split_once(',') {
                    let addr = normalize_address(addr);
                    let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                    for c in w.clients.iter_mut().filter(|c| normalize_address(&c.address) == addr) {
                        c.title = title.to_string();
                    }
                    if normalize_address(&w.active_window.address) == addr {
                        w.active_window.title = title.to_string();
                        changed = true;
                    }
                }
            }
            "activelayout" => {
                let layout = if let Some((_kb, lay)) = data.split_once(',') {
                    lay.trim().to_string()
                } else {
                    data.trim().to_string()
                };
                let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                w.active_layout = layout;
                changed = true;
            }
            "createworkspace" | "createworkspacev2" => {
                let ws_str = if let Some((id_str, _)) = data.split_once(',') {
                    id_str.trim()
                } else {
                    data.trim()
                };
                if let Ok(id) = ws_str.parse::<i32>() {
                    if id > 0 && !data.contains("special") {
                        let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                        if !w.workspaces.iter().any(|item| item.id == id) {
                            let active_id = w.active_workspace;
                            w.workspaces.push(WorkspaceItem {
                                id,
                                name: ws_str.to_string(),
                                monitor: String::new(),
                                active: id == active_id,
                                urgent: false,
                                windows: 0,
                            });
                            w.workspaces.sort_by_key(|item| item.id);
                        }
                    }
                }
                changed = true;
            }
            "destroyworkspace" | "destroyworkspacev2" => {
                let ws_str = if let Some((id_str, _)) = data.split_once(',') {
                    id_str.trim()
                } else {
                    data.trim()
                };
                // Sempre remove: o modo "fixed" da barra já completa 1..N; manter destruídos criava fantasmas.
                if let Ok(id) = ws_str.parse::<i32>() {
                    state.write().unwrap_or_else(std::sync::PoisonError::into_inner).workspaces.retain(|item| item.id != id);
                }
                changed = true;
            }
            "openwindow" | "closewindow" | "movewindow" | "movewindowv2" | "fullscreen" | "changefloatingmode" | "pin" | "urgent" => {
                resync_workspaces(cmd_sock, state);
                resync_clients(cmd_sock, state);
                notify_change();
            }
            "configreloaded" => {
                let gaps = query_gaps_out(cmd_sock);
                {
                    let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
                    w.gaps_out = gaps;
                }
                resync_workspaces(cmd_sock, state);
                resync_clients(cmd_sock, state);
                notify_change();
            }
            _ => {}
        }

        if changed {
            notify_change();
        }
    }
}

/// Query `general:gaps_out` setting from Hyprland IPC command socket.
pub fn query_gaps_out(cmd_sock: &Path) -> u32 {
    if let Ok(resp) = send_socket_command(cmd_sock, "j/getoption general:gaps_out") {
        if let Ok(val) = serde_json::from_str::<Value>(&resp) {
            if let Some(i) = val["int"].as_i64() {
                if i >= 0 {
                    return i as u32;
                }
            }
            if let Some(s) = val["custom"].as_str().or_else(|| val["str"].as_str()) {
                if let Some(first) = s.split_whitespace().next() {
                    if let Ok(parsed) = first.parse::<u32>() {
                        return parsed;
                    }
                }
            }
        }
    }
    8
}

#[derive(Deserialize)]
struct RawWorkspaceRef {
    #[serde(default)]
    id: i64,
    #[serde(default)]
    name: String,
}

#[derive(Deserialize)]
#[serde(untagged)]
enum RawBoolOrInt {
    Bool(bool),
    Int(i64),
}

impl RawBoolOrInt {
    fn is_true(&self) -> bool {
        match self {
            RawBoolOrInt::Bool(b) => *b,
            RawBoolOrInt::Int(i) => *i != 0,
        }
    }
}

#[derive(Deserialize)]
struct RawClientJson {
    #[serde(default)]
    address: String,
    #[serde(default = "default_client_mapped")]
    mapped: bool,
    #[serde(default)]
    title: String,
    #[serde(default)]
    class: String,
    #[serde(rename = "initialClass", default)]
    initial_class: String,
    #[serde(default)]
    workspace: Option<RawWorkspaceRef>,
    #[serde(default)]
    floating: bool,
    #[serde(default)]
    fullscreen: Option<RawBoolOrInt>,
    #[serde(rename = "fullscreenClient", default)]
    fullscreen_client: Option<RawBoolOrInt>,
    #[serde(default)]
    hidden: bool,
    #[serde(default)]
    monitor: i64,
    #[serde(default)]
    pid: i32,
    #[serde(default)]
    at: Option<(i32, i32)>,
    #[serde(default)]
    size: Option<(i32, i32)>,
}
fn default_client_mapped() -> bool { true }

#[derive(Deserialize)]
struct RawWorkspaceJson {
    #[serde(default)]
    id: i32,
    #[serde(default)]
    name: String,
    #[serde(default)]
    monitor: String,
    #[serde(default)]
    windows: u32,
    #[serde(default)]
    urgent: bool,
}

/// Parse JSON output from `j/clients` into structured `ClientItem` vec.
pub fn parse_clients_json(json_str: &str) -> Vec<ClientItem> {
    let mut result = Vec::new();
    if let Ok(items) = serde_json::from_str::<Vec<RawClientJson>>(json_str) {
        for item in items {
            if !item.mapped || item.address.is_empty() {
                continue;
            }
            let (ws_id, ws_name) = item.workspace
                .map(|w| (w.id as i32, w.name))
                .unwrap_or((0, String::new()));
            let fullscreen = item.fullscreen.as_ref().map(|f| f.is_true()).unwrap_or(false)
                || item.fullscreen_client.as_ref().map(|f| f.is_true()).unwrap_or(false);

            result.push(ClientItem {
                address: item.address,
                title: item.title,
                class: item.class,
                initial_class: item.initial_class,
                workspace_id: ws_id,
                workspace_name: ws_name,
                floating: item.floating,
                fullscreen,
                hidden: item.hidden,
                monitor: item.monitor,
                pid: item.pid,
                at: item.at.unwrap_or((0, 0)),
                size: item.size.unwrap_or((0, 0)),
            });
        }
    }
    result
}

/// Re-query client windows via command socket to synchronize active apps.
fn resync_clients(cmd_sock: &Path, state: &Arc<RwLock<HyprlandState>>) {
    if let Ok(resp) = send_socket_command(cmd_sock, "j/clients") {
        let clients = parse_clients_json(&resp);
        let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
        w.clients = clients;
    }
}

/// Retorna `true` se existir ao menos uma janela floating visível no snapshot atual.
fn has_floating_client(state: &Arc<RwLock<HyprlandState>>) -> bool {
    let r = state.read().unwrap_or_else(std::sync::PoisonError::into_inner);
    r.clients.iter().any(|c| c.floating && !c.hidden)
}

/// Compara apenas os campos relevantes para colisão de auto-hide/layout entre dois snapshots de clientes.
pub(crate) fn clients_geometry_changed(prev: &[ClientItem], next: &[ClientItem]) -> bool {
    if prev.len() != next.len() {
        return true;
    }
    prev.iter().zip(next.iter()).any(|(a, b)| {
        a.address != b.address
            || a.workspace_id != b.workspace_id
            || a.at != b.at
            || a.size != b.size
            || a.floating != b.floating
            || a.hidden != b.hidden
            || a.fullscreen != b.fullscreen
    })
}

/// Atualiza `clients` via `j/clients` e retorna `true` apenas se a geometria/estado mudou.
fn resync_clients_if_geometry_changed(cmd_sock: &Path, state: &Arc<RwLock<HyprlandState>>) -> bool {
    if let Ok(resp) = send_socket_command(cmd_sock, "j/clients") {
        let clients = parse_clients_json(&resp);
        let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
        if clients_geometry_changed(&w.clients, &clients) {
            w.clients = clients;
            return true;
        }
    }
    false
}

/// Re-query workspaces list via command socket to synchronize window counts and list.
fn resync_workspaces(cmd_sock: &Path, state: &Arc<RwLock<HyprlandState>>) {
    if let Ok(resp) = send_socket_command(cmd_sock, "j/workspaces") {
        if let Ok(items) = serde_json::from_str::<Vec<RawWorkspaceJson>>(&resp) {
            let active_id = state.read().unwrap_or_else(std::sync::PoisonError::into_inner).active_workspace;
            let mut list = Vec::new();
            for item in items {
                if item.id < 0 || item.name.starts_with("special") {
                    continue;
                }
                let active = item.id == active_id;
                list.push(WorkspaceItem {
                    id: item.id,
                    name: item.name,
                    monitor: item.monitor,
                    active,
                    urgent: item.urgent,
                    windows: item.windows,
                });
            }

            ensure_active_workspace(&mut list, active_id);

            let mut w = state.write().unwrap_or_else(std::sync::PoisonError::into_inner);
            w.workspaces = list;
        }
    }
}

/// Ensure the active workspace (or workspace 1 when empty) is present without inventing extra phantom IDs.
fn ensure_active_workspace(workspaces: &mut Vec<WorkspaceItem>, active_id: i32) {
    let target_id = if active_id > 0 {
        Some(active_id)
    } else if workspaces.is_empty() {
        Some(1)
    } else {
        None
    };

    if let Some(id) = target_id {
        if !workspaces.iter().any(|w| w.id == id) {
            workspaces.push(WorkspaceItem {
                id,
                name: id.to_string(),
                monitor: String::new(),
                active: id == active_id,
                urgent: false,
                windows: 0,
            });
        }
    }

    workspaces.sort_by_key(|w| w.id);
}

fn notify_change() {
    if let Some(cb) = CHANGE_LISTENER.get() {
        cb();
    }
}

fn notify_focus_change() {
    if let Some(cb) = FOCUS_CHANGE_LISTENER.get() {
        cb();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    static FALLBACK_STATE_LOCK: std::sync::Mutex<()> = std::sync::Mutex::new(());

    #[test]
    fn test_fallback_snapshots() {
        let _guard = FALLBACK_STATE_LOCK.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
        if HyprlandService::get_state().read().unwrap().is_hyprland {
            return;
        }
        let _ = HyprlandService::dispatch("workspace", "1");
        let snap = HyprlandService::workspaces_snapshot();
        assert!(!snap.workspaces.is_empty());
        assert_eq!(snap.active, 1);

        let win = HyprlandService::active_window_snapshot();
        assert!(!win.class.is_empty());
    }

    #[test]
    fn test_workspaces_no_phantom_padding_in_dynamic_mode() {
        // 1. Apenas workspaces 1 e 2 reportados (active = 1): não fabrica fantasmas 3 e 4
        let mut ws = vec![
            WorkspaceItem { id: 2, name: "2".into(), monitor: "DP-1".into(), active: false, urgent: false, windows: 1 },
            WorkspaceItem { id: 1, name: "1".into(), monitor: "DP-1".into(), active: true, urgent: false, windows: 2 },
        ];
        ensure_active_workspace(&mut ws, 1);
        let ids: Vec<i32> = ws.iter().map(|w| w.id).collect();
        assert_eq!(ids, vec![1, 2], "não pode fabricar workspaces fantasmas 3 e 4");

        // 2. Lista vazia com active_id <= 0 garante apenas workspace 1
        let mut empty = Vec::new();
        ensure_active_workspace(&mut empty, 0);
        assert_eq!(empty.iter().map(|w| w.id).collect::<Vec<_>>(), vec![1]);

        // 3. resync_workspaces via socket UNIX mockado com apenas workspaces 1 e 2 e active = 1
        let dir = std::env::temp_dir().join(format!("zenith-ws-nophantom-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let sock_path = dir.join(".socket.sock");
        let listener = std::os::unix::net::UnixListener::bind(&sock_path).unwrap();
        let server = std::thread::spawn(move || {
            if let Ok((mut stream, _)) = listener.accept() {
                let mut req = String::new();
                let _ = stream.read_to_string(&mut req);
                let payload = r#"[{"id":1,"name":"1","monitor":"DP-1","windows":2,"urgent":false},{"id":2,"name":"2","monitor":"DP-1","windows":1,"urgent":false}]"#;
                let _ = stream.write_all(payload.as_bytes());
            }
        });

        let state = Arc::new(RwLock::new(HyprlandState {
            is_hyprland: true,
            active_workspace: 1,
            workspaces: Vec::new(),
            active_window: ActiveWindowSnapshot::default(),
            clients: Vec::new(),
            monitors: Vec::new(),
            gaps_out: 0,
            active_layout: String::new(),
            socket_dir: Some(dir.clone()),
            visible_by_monitor: std::collections::HashMap::new(),
        }));
        resync_workspaces(&sock_path, &state);
        let _ = server.join();
        let _ = std::fs::remove_dir_all(&dir);

        let snap = {
            let r = state.read().unwrap();
            WorkspacesSnapshot {
                active: r.active_workspace,
                workspaces: r.workspaces.clone(),
                visible_by_monitor: r.visible_by_monitor.clone(),
            }
        };
        assert_eq!(snap.active, 1);
        assert_eq!(snap.workspaces.len(), 2, "snapshot deve conter exatamente 2 workspaces: {:?}", snap.workspaces);
        assert_eq!(snap.workspaces.iter().map(|w| w.id).collect::<Vec<_>>(), vec![1, 2]);
    }

    #[test]
    fn test_fallback_dispatch() {
        let _guard = FALLBACK_STATE_LOCK.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
        if HyprlandService::get_state().read().unwrap().is_hyprland {
            return;
        }
        let _ = HyprlandService::dispatch("workspace", "3");
        let snap = HyprlandService::workspaces_snapshot();
        assert_eq!(snap.active, 3);
        assert!(snap.workspaces.iter().any(|w| w.id == 3 && w.active));
        // Reset to 1
        let _ = HyprlandService::dispatch("workspace", "1");
    }

    #[test]
    fn test_visible_workspace_per_monitor() {
        let json = r#"[{"name":"DP-1","activeWorkspace":{"id":2}},{"name":"HDMI-A-1","activeWorkspace":{"id":5}}]"#;
        let map = HyprlandService::parse_monitor_active_workspaces(json);
        assert_eq!((map.get("DP-1"), map.get("HDMI-A-1")), (Some(&2), Some(&5)));

        let state = Arc::new(RwLock::new(HyprlandState {
            is_hyprland: true,
            active_workspace: 2,
            workspaces: vec![
                WorkspaceItem { id: 2, name: "2".into(), monitor: "DP-1".into(), active: true, urgent: false, windows: 1 },
                WorkspaceItem { id: 5, name: "5".into(), monitor: "HDMI-A-1".into(), active: false, urgent: false, windows: 1 },
                WorkspaceItem { id: 6, name: "6".into(), monitor: "HDMI-A-1".into(), active: false, urgent: false, windows: 0 },
            ],
            active_window: ActiveWindowSnapshot::default(),
            clients: vec![],
            monitors: vec![],
            gaps_out: 0,
            active_layout: String::new(),
            socket_dir: None,
            visible_by_monitor: map,
        }));
        // Foco vai para o HDMI no workspace 6: só o mapa do HDMI muda; DP-1 continua mostrando o 2
        handle_event_line("focusedmon>>HDMI-A-1,6", std::path::Path::new("/nonexistent"), &state);
        let r = state.read().unwrap();
        assert_eq!((r.visible_by_monitor.get("DP-1"), r.visible_by_monitor.get("HDMI-A-1")), (Some(&2), Some(&6)));
        assert_eq!(r.active_workspace, 6);
    }

    #[test]
    fn test_handle_event_line_parsing() {
        let state = Arc::new(RwLock::new(HyprlandState {
            is_hyprland: true,
            active_workspace: 1,
            workspaces: vec![
                WorkspaceItem { id: 1, name: "1".into(), monitor: "DP-1".into(), active: true, urgent: false, windows: 1 },
                WorkspaceItem { id: 2, name: "2".into(), monitor: "DP-1".into(), active: false, urgent: false, windows: 0 },
            ],
            active_window: ActiveWindowSnapshot::default(),
            clients: vec![],
            monitors: vec![MonitorItem {
                id: 0,
                name: "DP-1".to_string(),
                width: 1920,
                height: 1080,
                refresh_rate: 60.0,
                scale: 1.0,
                x: 0,
                y: 0,
                focused: false,
            }],
            socket_dir: None,
            visible_by_monitor: std::collections::HashMap::new(),
            gaps_out: 0,
            active_layout: "Portuguese (Brazil)".to_string(),
        }));

        let dummy_path = Path::new("/dev/null");
        handle_event_line("workspace>>2", dummy_path, &state);
        {
            let r = state.read().unwrap();
            assert_eq!(r.active_workspace, 2);
            assert!(r.workspaces[1].active);
            assert!(!r.workspaces[0].active);
        }

        handle_event_line("activewindow>>kitty,dev@nixos: ~/test", dummy_path, &state);
        {
            let r = state.read().unwrap();
            assert_eq!(r.active_window.class, "kitty");
            assert_eq!(r.active_window.title, "dev@nixos: ~/test");
        }

        handle_event_line("focusedmon>>DP-1,1", dummy_path, &state);
        {
            let r = state.read().unwrap();
            assert_eq!(r.active_workspace, 1);
        }

        // Título da janela focada muda sem troca de foco (endereço sem/com 0x)
        state.write().unwrap().active_window.address = "0x55aa".to_string();
        handle_event_line("windowtitlev2>>55aa,nvim — main.rs, com vírgula", dummy_path, &state);
        assert_eq!(state.read().unwrap().active_window.title, "nvim — main.rs, com vírgula");
        handle_event_line("windowtitlev2>>77bb,outra janela", dummy_path, &state);
        assert_eq!(state.read().unwrap().active_window.title, "nvim — main.rs, com vírgula");

        // Workspace destruído sai da lista mesmo com poucos workspaces (sem fantasmas no modo dynamic)
        handle_event_line("destroyworkspacev2>>2,2", dummy_path, &state);
        assert!(state.read().unwrap().workspaces.iter().all(|w| w.id != 2));
    }

    #[test]
    fn test_parse_clients_json() {
        let raw_json = r#"[
            {
                "address": "0x55a1b2c3d4e5",
                "mapped": true,
                "title": "Zenith - Terminal",
                "class": "kitty",
                "initialClass": "kitty",
                "workspace": { "id": 1, "name": "1" },
                "floating": false,
                "fullscreen": false,
                "pid": 4321
            },
            {
                "address": "0x55a1b2c3d4f6",
                "mapped": false,
                "title": "Unmapped Window",
                "class": "unmapped",
                "initialClass": "unmapped",
                "workspace": { "id": 1, "name": "1" },
                "floating": false,
                "fullscreen": false,
                "pid": 9999
            }
        ]"#;

        let clients = parse_clients_json(raw_json);
        assert_eq!(clients.len(), 1);
        assert_eq!(clients[0].address, "0x55a1b2c3d4e5");
        assert_eq!(clients[0].class, "kitty");
        assert_eq!(clients[0].workspace_id, 1);
        assert_eq!(clients[0].pid, 4321);
    }

    #[test]
    fn test_glassmorphism_layer_rules_include_dock() {
        let rules = HyprlandService::glassmorphism_layer_rules();
        assert!(rules.contains(&("layerrule", "blur, zenith-bar")));
        assert!(rules.contains(&("layerrule", "blur, zenith-popup-.*")));
        assert!(rules.contains(&("layerrule", "blur, zenith-osd")));
        assert!(rules.contains(&("layerrule", "ignorezero, zenith-osd")));
        assert!(rules.contains(&("layerrule", "blur, zenith-dock")));
        assert!(rules.contains(&("layerrule", "ignorezero, zenith-dock")));
        for (k, v) in rules {
            assert!(
                legacy_keyword_to_lua(k, v).is_ok(),
                "Layerrule must translate cleanly to Hyprland Lua expression: {} {}",
                k,
                v
            );
        }
    }

    #[test]
    fn test_fallback_clients_empty_and_focus_fixture() {
        let _guard = FALLBACK_STATE_LOCK.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
        let state = HyprlandService::get_state();
        if state.read().unwrap().is_hyprland {
            return;
        }
        assert!(
            HyprlandService::clients_snapshot().is_empty(),
            "Outside Hyprland, clients_snapshot must be empty (zero fake clients)"
        );

        // Inject explicit test fixture client to verify focus_window state transition deterministically
        {
            let mut w = state.write().unwrap();
            w.clients.push(ClientItem {
                address: "0xfeedcafe".to_string(),
                title: "Fixture Terminal".to_string(),
                class: "fixture-term".to_string(),
                initial_class: "fixture-term".to_string(),
                workspace_id: 2,
                workspace_name: "2".to_string(),
                floating: false,
                fullscreen: false,
                hidden: false,
                monitor: 0,
                pid: 4242,
                at: (0, 0),
                size: (800, 600),
            });
        }

        let _ = HyprlandService::focus_window("0xfeedcafe");
        let win = HyprlandService::active_window_snapshot();
        assert_eq!(win.class, "fixture-term");
        assert_eq!(win.address, "0xfeedcafe");

        state.write().unwrap().clients.clear();
        let _ = HyprlandService::dispatch("workspace", "1");
    }

    #[test]
    fn test_active_layout_abbreviation() {
        let layout = HyprlandService::active_layout();
        assert_eq!(layout.len(), 2, "Active layout must be abbreviated to 2 ISO chars");
        assert!(layout.chars().all(|c| c.is_ascii_uppercase()));
    }

    #[test]
    fn test_parse_monitors_json_typed() {
        let raw = r#"[
            {
                "id": 0,
                "name": "eDP-1",
                "width": 1920,
                "height": 1080,
                "refreshRate": 144.0,
                "scale": 1.25,
                "focused": true,
                "x": 0,
                "y": 0
            }
        ]"#;
        let mons = HyprlandService::parse_monitors_json(raw);
        assert_eq!(mons.len(), 1);
        assert_eq!(mons[0].id, 0);
        assert_eq!(mons[0].name, "eDP-1");
        assert_eq!(mons[0].width, 1920);
        assert_eq!(mons[0].height, 1080);
        assert_eq!(mons[0].refresh_rate, 144.0);
        assert_eq!(mons[0].scale, 1.25);
        assert!(mons[0].focused);
    }

    #[test]
    fn test_hyprland_state_poison_recovery() {
        let state = Arc::new(RwLock::new(HyprlandState {
            is_hyprland: false,
            active_workspace: 1,
            workspaces: vec![
                WorkspaceItem { id: 1, name: "1".into(), monitor: "DP-1".into(), active: true, urgent: false, windows: 1 },
            ],
            active_window: ActiveWindowSnapshot::default(),
            clients: vec![],
            monitors: vec![],
            gaps_out: 0,
            active_layout: "English (US)".to_string(),
            socket_dir: None,
            visible_by_monitor: std::collections::HashMap::new(),
        }));
        let s_clone = state.clone();
        let handle = std::thread::spawn(move || {
            let _guard = s_clone.write().unwrap();
            panic!("intentional panic to poison hyprland state");
        });
        assert!(handle.join().is_err());
        assert!(state.is_poisoned());

        // Event dispatcher and state handlers must recover from poison without panic
        handle_event_line("workspace>>2", Path::new("/dev/null"), &state);
        handle_event_line("activewindow>>kitty,title", Path::new("/dev/null"), &state);
        handle_event_line("activelayout>>Portuguese (Brazil)", Path::new("/dev/null"), &state);
        handle_event_line("destroyworkspace>>1", Path::new("/dev/null"), &state);

        let guard = state.read().unwrap_or_else(std::sync::PoisonError::into_inner);
        assert_eq!(guard.active_workspace, 2);
        assert_eq!(guard.active_layout, "Portuguese (Brazil)");
    }

    #[test]
    fn test_i3_ipc_header_validation_bounds() {
        // Valid header with 1024 bytes payload
        let mut valid_header = [0u8; 14];
        valid_header[0..6].copy_from_slice(b"i3-ipc");
        valid_header[6..10].copy_from_slice(&1024u32.to_ne_bytes());
        assert_eq!(validate_i3_ipc_header(&valid_header), Ok(1024));

        // Malicious header claiming 4 GB (u32::MAX) payload to trigger OOM
        let mut oom_header = [0u8; 14];
        oom_header[0..6].copy_from_slice(b"i3-ipc");
        oom_header[6..10].copy_from_slice(&u32::MAX.to_ne_bytes());
        let res = validate_i3_ipc_header(&oom_header);
        assert!(res.is_err(), "4 GB payload must be rejected by bounds check");
        assert!(res.unwrap_err().contains("exceeds safety ceiling"));

        // Invalid magic header
        let mut bad_magic = [0u8; 14];
        bad_magic[0..6].copy_from_slice(b"badipc");
        assert!(validate_i3_ipc_header(&bad_magic).is_err());
    }

    #[test]
    fn test_parse_option_json_variants() {
        assert_eq!(
            HyprlandService::parse_option_json(r#"{"option":"general:border_size","int":2,"set":true}"#).unwrap(),
            Value::Number(2.into())
        );
        assert_eq!(
            HyprlandService::parse_option_json(r#"{"option":"decoration:active_opacity","float":0.95,"set":true}"#)
                .unwrap()
                .as_f64()
                .unwrap(),
            0.95
        );
        assert_eq!(
            HyprlandService::parse_option_json(r#"{"option":"general:layout","str":"dwindle","set":true}"#).unwrap(),
            Value::String("dwindle".to_string())
        );
        // Hyprland 0.57 retorna gaps_in como css "4 4 4 4"
        assert_eq!(
            HyprlandService::parse_option_json(r#"{"option":"general:gaps_in","css":"4 4 4 4","set":true}"#).unwrap(),
            Value::Number(4.into())
        );
        assert!(HyprlandService::parse_option_json("not-json").is_err());
    }

    #[test]
    fn test_format_and_write_overrides_lua_and_wired_detection() {
        let entries = vec![
            ("decoration:blur:enabled".to_string(), "false".to_string()),
            ("general:gaps_in".to_string(), "4".to_string()),
            ("input:touchpad:tap-to-click".to_string(), "true".to_string()),
        ];
        let lua_src = HyprlandService::format_overrides_lua(&entries).unwrap();
        assert!(lua_src.contains("hl.config({ decoration = { blur = { enabled = false } } })"));
        assert!(lua_src.contains("hl.config({ general = { gaps_in = 4 } })"));
        assert!(lua_src.contains("hl.config({ input = { touchpad = { [\"tap-to-click\"] = true } } })"));
        // Ordenação determinística: decoration antes de general antes de input
        let pos_dec = lua_src.find("decoration").unwrap();
        let pos_gen = lua_src.find("general").unwrap();
        let pos_inp = lua_src.find("input").unwrap();
        assert!(pos_dec < pos_gen && pos_gen < pos_inp);

        let dir = std::env::temp_dir().join(format!("zenith-hypr-test-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        let overrides_path = dir.join("zenith-overrides.lua");
        HyprlandService::write_overrides_lua_to(&overrides_path, &entries).unwrap();
        assert_eq!(std::fs::read_to_string(&overrides_path).unwrap(), lua_src);

        let hypr_lua = dir.join("hyprland.lua");
        std::fs::write(&hypr_lua, "-- pcall(dofile, \"zenith-overrides.lua\")\n").unwrap();
        assert!(!HyprlandService::is_overrides_wired_in(&hypr_lua), "linha comentada não conta");

        std::fs::write(&hypr_lua, "pcall(dofile, os.getenv(\"HOME\") .. \"/.config/hypr/zenith-overrides.lua\")\n").unwrap();
        assert!(HyprlandService::is_overrides_wired_in(&hypr_lua));

        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn test_clients_geometry_changed_detects_floating_move_and_resize() {
        let base = ClientItem {
            address: "0xabc".to_string(),
            class: "foot".to_string(),
            initial_class: "foot".to_string(),
            title: "Terminal".to_string(),
            workspace_id: 1,
            workspace_name: "1".to_string(),
            monitor: 0,
            pid: 1234,
            floating: true,
            hidden: false,
            fullscreen: false,
            at: (300, 200),
            size: (600, 400),
        };
        assert!(!clients_geometry_changed(
            std::slice::from_ref(&base),
            std::slice::from_ref(&base)
        ));

        let mut moved_to_bar = base.clone();
        moved_to_bar.at = (300, 0);
        assert!(clients_geometry_changed(
            std::slice::from_ref(&base),
            std::slice::from_ref(&moved_to_bar)
        ));

        let mut resized_to_dock = base.clone();
        resized_to_dock.size = (600, 560);
        assert!(clients_geometry_changed(
            std::slice::from_ref(&base),
            std::slice::from_ref(&resized_to_dock)
        ));
    }
}
