//! Camada agnóstica de compositor Wayland (`CompositorService`).
//!
//! Detecta automaticamente o compositor ativo (`Hyprland`, `Niri`, `Sway` / wlroots i3-IPC,
//! ou `GenericWayland`) e oferece uma API unificada para workspaces, janela ativa, janelas
//! abertas, monitores e dispatch de ações básicas.

use std::io::{BufRead, BufReader, Read, Write};
use std::os::unix::net::UnixStream;
use std::path::Path;
use std::time::Duration;

use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::hyprland::{
    ActiveWindowSnapshot, ClientItem, HyprlandService, MonitorItem, WorkspaceItem, WorkspacesSnapshot,
};

/// Compositor Wayland detectado no ambiente.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum CompositorKind {
    Hyprland,
    Niri,
    Sway,
    GenericWayland,
}

impl CompositorKind {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Hyprland => "hyprland",
            Self::Niri => "niri",
            Self::Sway => "sway",
            Self::GenericWayland => "wayland",
        }
    }

    pub fn display_name(self) -> &'static str {
        match self {
            Self::Hyprland => "Hyprland",
            Self::Niri => "Niri",
            Self::Sway => "Sway / i3-IPC",
            Self::GenericWayland => "Wayland",
        }
    }

    pub fn supports_hypr_config(self) -> bool {
        matches!(self, Self::Hyprland)
    }
}

/// Metadados do compositor ativo expostos para a shell Luau (`Zenith.Services.Compositor()`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CompositorInfo {
    pub kind: CompositorKind,
    pub name: String,
    pub supports_hypr_config: bool,
}

/// Ação agnóstica de gerenciamento de janela ativa no compositor Wayland.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum WindowAction {
    CloseActive,
    ToggleFloating,
    ToggleFullscreen,
    MoveToWorkspace(i32),
}

pub struct CompositorService;

impl CompositorService {
    /// Detecta o compositor ativo a partir das variáveis de ambiente padrão.
    pub fn detect_from_env(
        hypr_sig: Option<&str>,
        niri_sock: Option<&str>,
        sway_sock: Option<&str>,
    ) -> CompositorKind {
        if hypr_sig.is_some_and(|s| !s.trim().is_empty()) {
            return CompositorKind::Hyprland;
        }
        if niri_sock.is_some_and(|s| !s.trim().is_empty()) {
            return CompositorKind::Niri;
        }
        if sway_sock.is_some_and(|s| !s.trim().is_empty()) {
            return CompositorKind::Sway;
        }
        CompositorKind::GenericWayland
    }

    /// Detecta o compositor rodando na sessão atual (memoizado por sessão).
    pub fn detect() -> CompositorKind {
        static DETECTED: std::sync::OnceLock<CompositorKind> = std::sync::OnceLock::new();
        *DETECTED.get_or_init(|| {
            let hypr = std::env::var("HYPRLAND_INSTANCE_SIGNATURE").ok();
            let niri = std::env::var("NIRI_SOCKET").ok();
            let sway = std::env::var("SWAYSOCK").ok();
            Self::detect_from_env(hypr.as_deref(), niri.as_deref(), sway.as_deref())
        })
    }

    pub fn info() -> CompositorInfo {
        let kind = Self::detect();
        CompositorInfo {
            kind,
            name: kind.display_name().to_string(),
            supports_hypr_config: kind.supports_hypr_config(),
        }
    }

    /// Snapshot de workspaces no compositor ativo.
    pub fn workspaces() -> WorkspacesSnapshot {
        match Self::detect() {
            CompositorKind::Hyprland => HyprlandService::workspaces_snapshot(),
            CompositorKind::Niri => niri_query("\"Workspaces\"")
                .and_then(|raw| parse_niri_workspaces(&raw))
                .unwrap_or_default(),
            CompositorKind::Sway => sway_ipc_query(1, "")
                .and_then(|raw| parse_sway_workspaces(&raw))
                .unwrap_or_default(),
            CompositorKind::GenericWayland => WorkspacesSnapshot::default(),
        }
    }

    /// Janela focada no compositor ativo.
    pub fn active_window() -> ActiveWindowSnapshot {
        match Self::detect() {
            CompositorKind::Hyprland => HyprlandService::active_window_snapshot(),
            CompositorKind::Niri => niri_query("\"FocusedWindow\"")
                .and_then(|raw| parse_niri_focused_window(&raw))
                .unwrap_or_default(),
            CompositorKind::Sway => sway_ipc_query(4, "")
                .and_then(|raw| parse_sway_focused_window(&raw))
                .unwrap_or_default(),
            CompositorKind::GenericWayland => ActiveWindowSnapshot::default(),
        }
    }

    /// Monitores/saídas no compositor ativo.
    pub fn monitors() -> Vec<MonitorItem> {
        match Self::detect() {
            CompositorKind::Hyprland => HyprlandService::monitors(),
            CompositorKind::Niri => niri_query("\"Outputs\"")
                .and_then(|raw| parse_niri_outputs(&raw))
                .unwrap_or_default(),
            CompositorKind::Sway => sway_ipc_query(3, "")
                .and_then(|raw| parse_sway_outputs(&raw))
                .unwrap_or_default(),
            CompositorKind::GenericWayland => Vec::new(),
        }
    }

    /// Janelas abertas no compositor ativo.
    pub fn clients() -> Vec<ClientItem> {
        match Self::detect() {
            CompositorKind::Hyprland => HyprlandService::clients_snapshot(),
            CompositorKind::Niri => niri_query("\"Windows\"")
                .and_then(|raw| parse_niri_windows(&raw))
                .unwrap_or_default(),
            CompositorKind::Sway => sway_ipc_query(4, "")
                .and_then(|raw| parse_sway_clients(&raw))
                .unwrap_or_default(),
            CompositorKind::GenericWayland => Vec::new(),
        }
    }

    /// Troca para o workspace indicado no compositor ativo.
    pub fn focus_workspace(id: i32) -> Result<(), String> {
        Self::focus_workspace_for(Self::detect(), id)
    }

    fn focus_workspace_for(kind: CompositorKind, id: i32) -> Result<(), String> {
        match kind {
            CompositorKind::Hyprland => HyprlandService::dispatch("workspace", &id.to_string()),
            CompositorKind::Niri => {
                let req = format!(r#"{{"Action":{{"FocusWorkspace":{{"reference":{{"Index":{id}}}}}}}}}"#);
                niri_query(&req).map(|_| ()).ok_or_else(|| "niri IPC unavailable".to_string())
            }
            CompositorKind::Sway => {
                let cmd = format!("workspace number {id}");
                sway_ipc_query(0, &cmd).map(|_| ()).ok_or_else(|| "sway IPC unavailable".to_string())
            }
            CompositorKind::GenericWayland => Err("generic wayland does not expose workspace IPC".to_string()),
        }
    }

    /// Foca a janela indicada pelo endereço/ID no compositor ativo.
    pub fn focus_window(address: &str) -> Result<(), String> {
        Self::focus_window_for(Self::detect(), address)
    }

    fn focus_window_for(kind: CompositorKind, address: &str) -> Result<(), String> {
        match kind {
            CompositorKind::Hyprland => HyprlandService::focus_window(address),
            CompositorKind::Niri => {
                let req = build_niri_focus_window_req(address)?;
                niri_query(&req).map(|_| ()).ok_or_else(|| "niri IPC unavailable".to_string())
            }
            CompositorKind::Sway => {
                let cmd = build_sway_focus_window_cmd(address)?;
                sway_ipc_query(0, &cmd).map(|_| ()).ok_or_else(|| "sway IPC unavailable".to_string())
            }
            CompositorKind::GenericWayland => Err("generic wayland does not expose window focus IPC".to_string()),
        }
    }

    /// Executa um dispatcher estilo Hyprland roteando para o compositor ativo.
    pub fn dispatch(dispatcher: &str, arg: &str) -> Result<(), String> {
        Self::dispatch_for(Self::detect(), dispatcher, arg)
    }

    fn dispatch_for(kind: CompositorKind, dispatcher: &str, arg: &str) -> Result<(), String> {
        match kind {
            CompositorKind::Hyprland => HyprlandService::dispatch(dispatcher, arg),
            CompositorKind::Sway | CompositorKind::Niri => {
                let disp = dispatcher.trim();
                if disp == "workspace" {
                    let id = arg
                        .trim()
                        .parse::<i32>()
                        .map_err(|_| format!("argumento inválido para workspace em {}: '{}'", kind.display_name(), arg))?;
                    return Self::focus_workspace_for(kind, id);
                }
                if disp == "focuswindow" {
                    let addr = arg.trim();
                    let addr = addr.strip_prefix("address:").unwrap_or(addr);
                    return Self::focus_window_for(kind, addr);
                }
                if let Some(action) = parse_dispatch_to_window_action(disp, arg) {
                    return Self::dispatch_window_action_for(kind, action);
                }
                if disp == "closewindow" {
                    return match kind {
                        CompositorKind::Sway => {
                            let cmd = build_sway_close_window_cmd(arg)?;
                            sway_ipc_query(0, &cmd)
                                .map(|_| ())
                                .ok_or_else(|| "sway IPC unavailable".to_string())
                        }
                        CompositorKind::Niri => {
                            let req = build_niri_close_window_req(arg)?;
                            niri_query(&req)
                                .map(|_| ())
                                .ok_or_else(|| "niri IPC unavailable".to_string())
                        }
                        _ => unreachable!(),
                    };
                }
                if disp == "exit" {
                    return match kind {
                        CompositorKind::Sway => sway_ipc_query(0, build_sway_exit_cmd())
                            .map(|_| ())
                            .ok_or_else(|| "sway IPC unavailable".to_string()),
                        CompositorKind::Niri => niri_query(build_niri_exit_req())
                            .map(|_| ())
                            .ok_or_else(|| "niri IPC unavailable".to_string()),
                        _ => unreachable!(),
                    };
                }
                Err(format!(
                    "dispatcher '{}' não suportado em {}",
                    dispatcher,
                    kind.display_name()
                ))
            }
            CompositorKind::GenericWayland => {
                Err("nenhum compositor Wayland suportado detectado".to_string())
            }
        }
    }

    /// Executa uma ação de gerenciamento de janela ativa no compositor detectado.
    pub fn dispatch_window_action(action: WindowAction) -> Result<(), String> {
        Self::dispatch_window_action_for(Self::detect(), action)
    }

    fn dispatch_window_action_for(kind: CompositorKind, action: WindowAction) -> Result<(), String> {
        match kind {
            CompositorKind::Hyprland => {
                let (dispatcher, arg) = build_hypr_window_action_dispatch(action);
                HyprlandService::dispatch(dispatcher, &arg)
            }
            CompositorKind::Sway => {
                let cmd = build_sway_window_action_cmd(action);
                sway_ipc_query(0, &cmd)
                    .map(|_| ())
                    .ok_or_else(|| "sway IPC unavailable".to_string())
            }
            CompositorKind::Niri => {
                let req = build_niri_window_action_req(action);
                niri_query(&req)
                    .map(|_| ())
                    .ok_or_else(|| "niri IPC unavailable".to_string())
            }
            CompositorKind::GenericWayland => {
                Err("nenhum compositor Wayland suportado detectado".to_string())
            }
        }
    }
}

/// Constrói o dispatcher e argumento do Hyprland para uma `WindowAction`.
pub fn build_hypr_window_action_dispatch(action: WindowAction) -> (&'static str, String) {
    match action {
        WindowAction::CloseActive => ("killactive", String::new()),
        WindowAction::ToggleFloating => ("togglefloating", String::new()),
        WindowAction::ToggleFullscreen => ("fullscreen", "0".to_string()),
        WindowAction::MoveToWorkspace(n) => ("movetoworkspace", n.to_string()),
    }
}

/// Constrói o comando i3-IPC/Sway (`RUN_COMMAND`) para uma `WindowAction`.
pub fn build_sway_window_action_cmd(action: WindowAction) -> String {
    match action {
        WindowAction::CloseActive => "kill".to_string(),
        WindowAction::ToggleFloating => "floating toggle".to_string(),
        WindowAction::ToggleFullscreen => "fullscreen toggle".to_string(),
        WindowAction::MoveToWorkspace(n) => format!("move container to workspace number {n}"),
    }
}

/// Constrói a linha JSON de requisição IPC do Niri para uma `WindowAction`.
pub fn build_niri_window_action_req(action: WindowAction) -> String {
    match action {
        WindowAction::CloseActive => r#"{"Action":{"CloseWindow":{"id":null}}}"#.to_string(),
        WindowAction::ToggleFloating => {
            r#"{"Action":{"ToggleWindowFloating":{"id":null}}}"#.to_string()
        }
        WindowAction::ToggleFullscreen => {
            r#"{"Action":{"FullscreenWindow":{"id":null}}}"#.to_string()
        }
        WindowAction::MoveToWorkspace(n) => format!(
            r#"{{"Action":{{"MoveWindowToWorkspace":{{"window_id":null,"reference":{{"Index":{n}}},"focus":false}}}}}}"#
        ),
    }
}

/// Converte um dispatcher estilo Hyprland em `WindowAction`, quando equivalente.
pub fn parse_dispatch_to_window_action(dispatcher: &str, arg: &str) -> Option<WindowAction> {
    match dispatcher.trim() {
        "killactive" => Some(WindowAction::CloseActive),
        "togglefloating" => Some(WindowAction::ToggleFloating),
        "fullscreen" => Some(WindowAction::ToggleFullscreen),
        "movetoworkspace" | "movetoworkspacesilent" => {
            let n = arg.split(',').next()?.trim().parse::<i32>().ok()?;
            Some(WindowAction::MoveToWorkspace(n))
        }
        _ => None,
    }
}

/// Constrói o comando i3-IPC/Sway para fechar um container por con_id (aceita prefixo `address:`).
pub fn build_sway_close_window_cmd(address: &str) -> Result<String, String> {
    let raw = address.trim();
    let id_str = raw.strip_prefix("address:").unwrap_or(raw);
    let id = id_str
        .trim()
        .parse::<i64>()
        .map_err(|_| "invalid sway con_id".to_string())?;
    Ok(format!("[con_id={id}] kill"))
}

/// Constrói a linha JSON de requisição IPC do Niri para fechar uma janela por ID (aceita prefixo `address:`).
pub fn build_niri_close_window_req(address: &str) -> Result<String, String> {
    let raw = address.trim();
    let id_str = raw.strip_prefix("address:").unwrap_or(raw);
    let id = id_str
        .trim()
        .parse::<u64>()
        .map_err(|_| "invalid niri window id".to_string())?;
    Ok(format!(r#"{{"Action":{{"CloseWindow":{{"id":{id}}}}}}}"#))
}

/// Constrói o comando i3-IPC/Sway para encerrar a sessão.
pub fn build_sway_exit_cmd() -> &'static str {
    "exit"
}

/// Constrói a linha JSON de requisição IPC do Niri para encerrar a sessão.
pub fn build_niri_exit_req() -> &'static str {
    r#"{"Action":{"Quit":{"skip_confirmation":true}}}"#
}

// ── Cliente IPC Niri (JSON-lines em $NIRI_SOCKET) ────────────────────────────

fn niri_query(request_line: &str) -> Option<String> {
    let sock = std::env::var("NIRI_SOCKET").ok()?;
    let mut stream = UnixStream::connect(Path::new(&sock)).ok()?;
    let _ = stream.set_read_timeout(Some(Duration::from_millis(200)));
    let _ = stream.set_write_timeout(Some(Duration::from_millis(200)));
    writeln!(stream, "{request_line}").ok()?;
    let _ = stream.flush();
    let mut reader = BufReader::new(stream);
    let mut line = String::new();
    reader.read_line(&mut line).ok()?;
    Some(line)
}

/// Parseia `{"Ok":{"Workspaces":[...]}}` do IPC do Niri.
pub fn parse_niri_workspaces(raw: &str) -> Option<WorkspacesSnapshot> {
    let root: Value = serde_json::from_str(raw).ok()?;
    let arr = root.get("Ok")?.get("Workspaces")?.as_array()?;
    let mut active = 1;
    let mut visible_by_monitor = std::collections::HashMap::new();
    let mut workspaces = Vec::with_capacity(arr.len());
    for ws in arr {
        let id = ws.get("idx").and_then(Value::as_i64).unwrap_or(1) as i32;
        let name = ws
            .get("name")
            .and_then(Value::as_str)
            .map(str::to_string)
            .unwrap_or_else(|| id.to_string());
        let monitor = ws.get("output").and_then(Value::as_str).unwrap_or("").to_string();
        let is_focused = ws.get("is_focused").and_then(Value::as_bool).unwrap_or(false);
        let is_active = ws.get("is_active").and_then(Value::as_bool).unwrap_or(false);
        let is_urgent = ws.get("is_urgent").and_then(Value::as_bool).unwrap_or(false);
        if is_focused {
            active = id;
        }
        if is_active && !monitor.is_empty() {
            visible_by_monitor.insert(monitor.clone(), id);
        }
        workspaces.push(WorkspaceItem {
            id,
            name,
            monitor,
            active: is_focused,
            urgent: is_urgent,
            windows: if ws.get("active_window_id").is_some_and(|v| !v.is_null()) { 1 } else { 0 },
        });
    }
    Some(WorkspacesSnapshot {
        active,
        workspaces,
        visible_by_monitor,
    })
}

/// Parseia `{"Ok":{"FocusedWindow":{...}}}` do IPC do Niri.
pub fn parse_niri_focused_window(raw: &str) -> Option<ActiveWindowSnapshot> {
    let root: Value = serde_json::from_str(raw).ok()?;
    let win = root.get("Ok")?.get("FocusedWindow")?;
    if win.is_null() {
        return Some(ActiveWindowSnapshot::default());
    }
    Some(ActiveWindowSnapshot {
        title: win.get("title").and_then(Value::as_str).unwrap_or("").to_string(),
        class: win.get("app_id").and_then(Value::as_str).unwrap_or("").to_string(),
        address: win.get("id").and_then(Value::as_u64).map(|id| id.to_string()).unwrap_or_default(),
    })
}

/// Parseia `{"Ok":{"Windows":[...]}}` do IPC do Niri.
pub fn parse_niri_windows(raw: &str) -> Option<Vec<ClientItem>> {
    let root: Value = serde_json::from_str(raw).ok()?;
    let arr = root.get("Ok")?.get("Windows")?.as_array()?;
    let mut out = Vec::with_capacity(arr.len());
    for w in arr {
        let app_id = w.get("app_id").and_then(Value::as_str).unwrap_or("").to_string();
        let ws_id = w.get("workspace_id").and_then(Value::as_i64).unwrap_or(1) as i32;
        out.push(ClientItem {
            address: w.get("id").and_then(Value::as_u64).map(|id| id.to_string()).unwrap_or_default(),
            title: w.get("title").and_then(Value::as_str).unwrap_or("").to_string(),
            class: app_id.clone(),
            initial_class: app_id,
            workspace_id: ws_id,
            workspace_name: ws_id.to_string(),
            floating: w.get("is_floating").and_then(Value::as_bool).unwrap_or(false),
            fullscreen: false,
            hidden: false,
            monitor: 0,
            pid: w.get("pid").and_then(Value::as_i64).unwrap_or(0) as i32,
            at: (0, 0),
            size: (0, 0),
        });
    }
    Some(out)
}

/// Parseia `{"Ok":{"Outputs":{...}}}` do IPC do Niri.
pub fn parse_niri_outputs(raw: &str) -> Option<Vec<MonitorItem>> {
    let root: Value = serde_json::from_str(raw).ok()?;
    let obj = root.get("Ok")?.get("Outputs")?.as_object()?;
    let mut out = Vec::with_capacity(obj.len());
    for (idx, (name, info)) in obj.iter().enumerate() {
        let logical = info.get("logical");
        let width = logical.and_then(|l| l.get("width")).and_then(Value::as_u64).unwrap_or(0) as u32;
        let height = logical.and_then(|l| l.get("height")).and_then(Value::as_u64).unwrap_or(0) as u32;
        let scale = logical.and_then(|l| l.get("scale")).and_then(Value::as_f64).unwrap_or(1.0) as f32;
        let x = logical.and_then(|l| l.get("x")).and_then(Value::as_i64).unwrap_or(0) as i32;
        let y = logical.and_then(|l| l.get("y")).and_then(Value::as_i64).unwrap_or(0) as i32;
        out.push(MonitorItem {
            id: idx as i64,
            name: name.clone(),
            width,
            height,
            refresh_rate: 60.0,
            scale,
            focused: idx == 0,
            x,
            y,
        });
    }
    Some(out)
}

/// Constrói a linha de requisição IPC do Niri para focar uma janela por ID.
pub fn build_niri_focus_window_req(address: &str) -> Result<String, String> {
    let id = address
        .trim()
        .parse::<u64>()
        .map_err(|_| "invalid niri window id".to_string())?;
    Ok(format!(r#"{{"Action":{{"FocusWindow":{{"id":{id}}}}}}}"#))
}

// ── Cliente i3-IPC / Sway ($SWAYSOCK) ────────────────────────────────────────

fn sway_ipc_query(msg_type: u32, payload: &str) -> Option<String> {
    let sock = std::env::var("SWAYSOCK").ok()?;
    let mut stream = UnixStream::connect(Path::new(&sock)).ok()?;
    let _ = stream.set_read_timeout(Some(Duration::from_millis(200)));
    let _ = stream.set_write_timeout(Some(Duration::from_millis(200)));

    let mut frame = Vec::with_capacity(14 + payload.len());
    frame.extend_from_slice(b"i3-ipc");
    frame.extend_from_slice(&(payload.len() as u32).to_ne_bytes());
    frame.extend_from_slice(&msg_type.to_ne_bytes());
    frame.extend_from_slice(payload.as_bytes());
    stream.write_all(&frame).ok()?;

    let mut header = [0u8; 14];
    stream.read_exact(&mut header).ok()?;
    if &header[0..6] != b"i3-ipc" {
        return None;
    }
    let len = u32::from_ne_bytes([header[6], header[7], header[8], header[9]]) as usize;
    if len > 4 * 1024 * 1024 {
        return None;
    }
    let mut body = vec![0u8; len];
    stream.read_exact(&mut body).ok()?;
    String::from_utf8(body).ok()
}

/// Parseia resposta `GET_WORKSPACES` do Sway/i3-IPC.
pub fn parse_sway_workspaces(raw: &str) -> Option<WorkspacesSnapshot> {
    let arr: Vec<Value> = serde_json::from_str(raw).ok()?;
    let mut active = 1;
    let mut visible_by_monitor = std::collections::HashMap::new();
    let mut workspaces = Vec::with_capacity(arr.len());
    for ws in arr {
        let id = ws.get("num").and_then(Value::as_i64).unwrap_or(1) as i32;
        let name = ws.get("name").and_then(Value::as_str).unwrap_or("1").to_string();
        let monitor = ws.get("output").and_then(Value::as_str).unwrap_or("").to_string();
        let focused = ws.get("focused").and_then(Value::as_bool).unwrap_or(false);
        let visible = ws.get("visible").and_then(Value::as_bool).unwrap_or(false);
        let urgent = ws.get("urgent").and_then(Value::as_bool).unwrap_or(false);
        if focused {
            active = id;
        }
        if visible && !monitor.is_empty() {
            visible_by_monitor.insert(monitor.clone(), id);
        }
        workspaces.push(WorkspaceItem {
            id,
            name,
            monitor,
            active: focused,
            urgent,
            windows: 1,
        });
    }
    Some(WorkspacesSnapshot {
        active,
        workspaces,
        visible_by_monitor,
    })
}

fn find_sway_focused(node: &Value) -> Option<&Value> {
    if node.get("focused").and_then(Value::as_bool).unwrap_or(false)
        && node.get("type").and_then(Value::as_str).is_some_and(|t| t == "con" || t == "floating_con")
    {
        return Some(node);
    }
    for key in ["nodes", "floating_nodes"] {
        if let Some(arr) = node.get(key).and_then(Value::as_array) {
            for child in arr {
                if let Some(hit) = find_sway_focused(child) {
                    return Some(hit);
                }
            }
        }
    }
    None
}

/// Parseia janela focada a partir de `GET_TREE` do Sway/i3-IPC.
pub fn parse_sway_focused_window(raw: &str) -> Option<ActiveWindowSnapshot> {
    let root: Value = serde_json::from_str(raw).ok()?;
    let Some(win) = find_sway_focused(&root) else {
        return Some(ActiveWindowSnapshot::default());
    };
    let class = win
        .get("app_id")
        .and_then(Value::as_str)
        .or_else(|| win.get("window_properties").and_then(|p| p.get("class")).and_then(Value::as_str))
        .unwrap_or("")
        .to_string();
    Some(ActiveWindowSnapshot {
        title: win.get("name").and_then(Value::as_str).unwrap_or("").to_string(),
        class,
        address: win.get("id").and_then(Value::as_i64).map(|id| id.to_string()).unwrap_or_default(),
    })
}

/// Parseia `GET_OUTPUTS` do Sway/i3-IPC.
pub fn parse_sway_outputs(raw: &str) -> Option<Vec<MonitorItem>> {
    let arr: Vec<Value> = serde_json::from_str(raw).ok()?;
    let mut out = Vec::with_capacity(arr.len());
    for (idx, o) in arr.iter().enumerate() {
        let rect = o.get("rect");
        let mode = o.get("current_mode");
        out.push(MonitorItem {
            id: idx as i64,
            name: o.get("name").and_then(Value::as_str).unwrap_or("unknown").to_string(),
            width: rect.and_then(|r| r.get("width")).and_then(Value::as_u64).unwrap_or(0) as u32,
            height: rect.and_then(|r| r.get("height")).and_then(Value::as_u64).unwrap_or(0) as u32,
            refresh_rate: mode.and_then(|m| m.get("refresh")).and_then(Value::as_u64).unwrap_or(60000) as f32 / 1000.0,
            scale: o.get("scale").and_then(Value::as_f64).unwrap_or(1.0) as f32,
            focused: o.get("focused").and_then(Value::as_bool).unwrap_or(false),
            x: rect.and_then(|r| r.get("x")).and_then(Value::as_i64).unwrap_or(0) as i32,
            y: rect.and_then(|r| r.get("y")).and_then(Value::as_i64).unwrap_or(0) as i32,
        });
    }
    Some(out)
}

/// Constrói o comando i3-IPC/Sway para focar um container por con_id.
pub fn build_sway_focus_window_cmd(address: &str) -> Result<String, String> {
    let id = address
        .trim()
        .parse::<i64>()
        .map_err(|_| "invalid sway con_id".to_string())?;
    Ok(format!("[con_id={id}] focus"))
}

fn collect_sway_clients(
    node: &Value,
    current_ws_id: i32,
    current_ws_name: &str,
    in_floating: bool,
    out: &mut Vec<ClientItem>,
) {
    let node_type = node.get("type").and_then(Value::as_str).unwrap_or("");
    let (ws_id, ws_name) = if node_type == "workspace" {
        let num = if node.get("name").and_then(Value::as_str) == Some("__i3_scratch") {
            -1
        } else {
            node.get("num").and_then(Value::as_i64).unwrap_or(1) as i32
        };
        let name = node
            .get("name")
            .and_then(Value::as_str)
            .map(str::to_string)
            .unwrap_or_else(|| num.to_string());
        (num, name)
    } else {
        (current_ws_id, current_ws_name.to_string())
    };

    let is_con = node_type == "con" || node_type == "floating_con";
    let has_pid = node.get("pid").and_then(Value::as_i64).is_some_and(|p| p > 0);
    let has_app_id = node.get("app_id").is_some_and(|v| !v.is_null());
    let has_window = node.get("window").is_some_and(|v| !v.is_null());

    if is_con && (has_pid || has_app_id || has_window) {
        let address = node
            .get("id")
            .and_then(Value::as_i64)
            .map(|id| id.to_string())
            .unwrap_or_default();
        let title = node.get("name").and_then(Value::as_str).unwrap_or("").to_string();
        let class = node
            .get("app_id")
            .and_then(Value::as_str)
            .or_else(|| {
                node.get("window_properties")
                    .and_then(|p| p.get("class"))
                    .and_then(Value::as_str)
            })
            .unwrap_or("")
            .to_string();
        let rect = node.get("rect");
        let x = rect.and_then(|r| r.get("x")).and_then(Value::as_i64).unwrap_or(0) as i32;
        let y = rect.and_then(|r| r.get("y")).and_then(Value::as_i64).unwrap_or(0) as i32;
        let width = rect.and_then(|r| r.get("width")).and_then(Value::as_i64).unwrap_or(0) as i32;
        let height = rect.and_then(|r| r.get("height")).and_then(Value::as_i64).unwrap_or(0) as i32;
        let fullscreen = node.get("fullscreen_mode").and_then(Value::as_i64).unwrap_or(0) > 0;
        let pid = node.get("pid").and_then(Value::as_i64).unwrap_or(0) as i32;

        out.push(ClientItem {
            address,
            title,
            class: class.clone(),
            initial_class: class,
            workspace_id: ws_id,
            workspace_name: ws_name,
            floating: node_type == "floating_con" || in_floating,
            fullscreen,
            hidden: false,
            monitor: 0,
            pid,
            at: (x, y),
            size: (width, height),
        });
        return;
    }

    if let Some(nodes) = node.get("nodes").and_then(Value::as_array) {
        for child in nodes {
            collect_sway_clients(
                child,
                ws_id,
                &ws_name,
                in_floating || node_type == "floating_con",
                out,
            );
        }
    }
    if let Some(floating_nodes) = node.get("floating_nodes").and_then(Value::as_array) {
        for child in floating_nodes {
            collect_sway_clients(child, ws_id, &ws_name, true, out);
        }
    }
}

/// Parseia lista de janelas a partir de `GET_TREE` do Sway/i3-IPC.
pub fn parse_sway_clients(raw: &str) -> Option<Vec<ClientItem>> {
    let root: Value = serde_json::from_str(raw).ok()?;
    let mut out = Vec::new();
    collect_sway_clients(&root, 1, "1", false, &mut out);
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_detect_compositor_priority() {
        assert_eq!(CompositorService::detect_from_env(Some("sig"), Some("/tmp/n"), Some("/tmp/s")), CompositorKind::Hyprland);
        assert_eq!(CompositorService::detect_from_env(None, Some("/tmp/niri.sock"), Some("/tmp/s")), CompositorKind::Niri);
        assert_eq!(CompositorService::detect_from_env(Some(""), None, Some("/tmp/sway.sock")), CompositorKind::Sway);
        assert_eq!(CompositorService::detect_from_env(None, None, None), CompositorKind::GenericWayland);
    }

    #[test]
    fn test_parse_niri_workspaces_and_window() {
        let ws_raw = r#"{"Ok":{"Workspaces":[{"idx":1,"name":"code","output":"eDP-1","is_focused":true,"is_active":true,"is_urgent":false,"active_window_id":10},{"idx":2,"name":null,"output":"eDP-1","is_focused":false,"is_active":false,"is_urgent":true,"active_window_id":null}]}}"#;
        let snap = parse_niri_workspaces(ws_raw).unwrap();
        assert_eq!(snap.active, 1);
        assert_eq!(snap.workspaces.len(), 2);
        assert_eq!(snap.workspaces[0].name, "code");
        assert!(snap.workspaces[1].urgent);
        assert_eq!(snap.visible_by_monitor.get("eDP-1"), Some(&1));

        let win_raw = r#"{"Ok":{"FocusedWindow":{"id":42,"title":"nvim","app_id":"foot"}}}"#;
        let win = parse_niri_focused_window(win_raw).unwrap();
        assert_eq!(win.title, "nvim");
        assert_eq!(win.class, "foot");
        assert_eq!(win.address, "42");
    }

    #[test]
    fn test_parse_sway_workspaces_tree_and_outputs() {
        let ws_raw = r#"[{"num":2,"name":"2:web","output":"HDMI-A-1","focused":true,"visible":true,"urgent":false}]"#;
        let snap = parse_sway_workspaces(ws_raw).unwrap();
        assert_eq!(snap.active, 2);
        assert_eq!(snap.visible_by_monitor.get("HDMI-A-1"), Some(&2));

        let tree_raw = r#"{"type":"root","nodes":[{"type":"output","nodes":[{"type":"con","id":7,"name":"Brave","app_id":"brave-browser","focused":true,"nodes":[]}]}]}"#;
        let win = parse_sway_focused_window(tree_raw).unwrap();
        assert_eq!(win.title, "Brave");
        assert_eq!(win.class, "brave-browser");

        let out_raw = r#"[{"name":"eDP-1","focused":true,"scale":1.0,"rect":{"x":0,"y":0,"width":1366,"height":768},"current_mode":{"refresh":60020}}]"#;
        let outs = parse_sway_outputs(out_raw).unwrap();
        assert_eq!(outs.len(), 1);
        assert_eq!(outs[0].width, 1366);
        assert!((outs[0].refresh_rate - 60.02).abs() < 0.05);
    }

    #[test]
    fn test_parse_sway_clients_from_tree() {
        let tree_raw = r#"{
            "type": "root",
            "nodes": [
                {
                    "type": "output",
                    "name": "eDP-1",
                    "nodes": [
                        {
                            "type": "workspace",
                            "num": 1,
                            "name": "1",
                            "nodes": [
                                {
                                    "type": "con",
                                    "id": 100,
                                    "layout": "splith",
                                    "nodes": [
                                        {
                                            "type": "con",
                                            "id": 101,
                                            "name": "Terminal",
                                            "app_id": "foot",
                                            "pid": 1111,
                                            "fullscreen_mode": 0,
                                            "rect": {"x": 10, "y": 20, "width": 800, "height": 600}
                                        },
                                        {
                                            "type": "con",
                                            "id": 102,
                                            "name": "GNU Image Manipulation Program",
                                            "app_id": null,
                                            "window": 54321,
                                            "window_properties": {"class": "Gimp"},
                                            "pid": 2222,
                                            "fullscreen_mode": 1,
                                            "rect": {"x": 810, "y": 20, "width": 800, "height": 600}
                                        }
                                    ]
                                }
                            ],
                            "floating_nodes": [
                                {
                                    "type": "floating_con",
                                    "id": 103,
                                    "name": "Calculator",
                                    "app_id": "gnome-calculator",
                                    "pid": 3333,
                                    "fullscreen_mode": 0,
                                    "rect": {"x": 200, "y": 150, "width": 400, "height": 500}
                                }
                            ]
                        },
                        {
                            "type": "workspace",
                            "num": 2,
                            "name": "2:web",
                            "nodes": [
                                {
                                    "type": "con",
                                    "id": 104,
                                    "name": "Firefox",
                                    "app_id": "firefox",
                                    "pid": 4444,
                                    "fullscreen_mode": 0,
                                    "rect": {"x": 0, "y": 0, "width": 1920, "height": 1080}
                                }
                            ],
                            "floating_nodes": []
                        },
                        {
                            "type": "workspace",
                            "num": -1,
                            "name": "__i3_scratch",
                            "floating_nodes": [
                                {
                                    "type": "floating_con",
                                    "id": 105,
                                    "name": "Scratchpad Terminal",
                                    "app_id": "foot-scratch",
                                    "pid": 5555,
                                    "fullscreen_mode": 0,
                                    "rect": {"x": 100, "y": 100, "width": 600, "height": 400}
                                }
                            ]
                        }
                    ]
                }
            ]
        }"#;

        let clients = parse_sway_clients(tree_raw).unwrap();
        // Container 100 is a structural container without a window, so it is ignored.
        assert_eq!(clients.len(), 5);

        // 1. Wayland window (foot)
        let foot = clients.iter().find(|c| c.address == "101").unwrap();
        assert_eq!(foot.title, "Terminal");
        assert_eq!(foot.class, "foot");
        assert_eq!(foot.initial_class, "foot");
        assert_eq!(foot.workspace_id, 1);
        assert_eq!(foot.workspace_name, "1");
        assert!(!foot.floating);
        assert!(!foot.fullscreen);
        assert_eq!(foot.pid, 1111);
        assert_eq!(foot.at, (10, 20));
        assert_eq!(foot.size, (800, 600));

        // 2. XWayland window (Gimp via window_properties.class) + fullscreen
        let gimp = clients.iter().find(|c| c.address == "102").unwrap();
        assert_eq!(gimp.title, "GNU Image Manipulation Program");
        assert_eq!(gimp.class, "Gimp");
        assert_eq!(gimp.initial_class, "Gimp");
        assert_eq!(gimp.workspace_id, 1);
        assert_eq!(gimp.workspace_name, "1");
        assert!(!gimp.floating);
        assert!(gimp.fullscreen);
        assert_eq!(gimp.pid, 2222);
        assert_eq!(gimp.at, (810, 20));
        assert_eq!(gimp.size, (800, 600));

        // 3. Floating window (floating_con)
        let calc = clients.iter().find(|c| c.address == "103").unwrap();
        assert_eq!(calc.title, "Calculator");
        assert_eq!(calc.class, "gnome-calculator");
        assert_eq!(calc.workspace_id, 1);
        assert!(calc.floating);
        assert!(!calc.fullscreen);
        assert_eq!(calc.pid, 3333);
        assert_eq!(calc.at, (200, 150));
        assert_eq!(calc.size, (400, 500));

        // 4. Workspace 2 (Firefox)
        let ff = clients.iter().find(|c| c.address == "104").unwrap();
        assert_eq!(ff.title, "Firefox");
        assert_eq!(ff.class, "firefox");
        assert_eq!(ff.workspace_id, 2);
        assert_eq!(ff.workspace_name, "2:web");
        assert!(!ff.floating);
        assert_eq!(ff.pid, 4444);

        // 5. Scratchpad workspace (__i3_scratch -> id -1)
        let scratch = clients.iter().find(|c| c.address == "105").unwrap();
        assert_eq!(scratch.workspace_id, -1);
        assert_eq!(scratch.workspace_name, "__i3_scratch");
        assert!(scratch.floating);
    }

    #[test]
    fn test_parse_niri_windows_and_outputs() {
        let win_raw = r#"{"Ok":{"Windows":[
            {"id":42,"title":"Zenith Docs","app_id":"firefox","workspace_id":2,"is_floating":false,"pid":1234},
            {"id":43,"title":"Floating Note","app_id":"mousepad","workspace_id":1,"is_floating":true,"pid":5678}
        ]}}"#;
        let windows = parse_niri_windows(win_raw).unwrap();
        assert_eq!(windows.len(), 2);

        assert_eq!(windows[0].address, "42");
        assert_eq!(windows[0].title, "Zenith Docs");
        assert_eq!(windows[0].class, "firefox");
        assert_eq!(windows[0].workspace_id, 2);
        assert!(!windows[0].floating);
        assert_eq!(windows[0].pid, 1234);

        assert_eq!(windows[1].address, "43");
        assert_eq!(windows[1].title, "Floating Note");
        assert_eq!(windows[1].class, "mousepad");
        assert_eq!(windows[1].workspace_id, 1);
        assert!(windows[1].floating);
        assert_eq!(windows[1].pid, 5678);

        let out_raw = r#"{"Ok":{"Outputs":{
            "eDP-1":{"logical":{"x":0,"y":0,"width":1920,"height":1080,"scale":1.25}},
            "HDMI-A-1":{"logical":{"x":1920,"y":0,"width":2560,"height":1440,"scale":1.0}}
        }}}"#;
        let outputs = parse_niri_outputs(out_raw).unwrap();
        assert_eq!(outputs.len(), 2);
        let edp = outputs.iter().find(|o| o.name == "eDP-1").unwrap();
        assert_eq!(edp.width, 1920);
        assert_eq!(edp.height, 1080);
        assert!((edp.scale - 1.25).abs() < 0.01);
        assert!((edp.refresh_rate - 60.0).abs() < 0.01);

        let hdmi = outputs.iter().find(|o| o.name == "HDMI-A-1").unwrap();
        assert_eq!(hdmi.width, 2560);
        assert_eq!(hdmi.height, 1440);
        assert!((hdmi.scale - 1.0).abs() < 0.01);
    }

    #[test]
    fn test_parse_sway_focused_window_and_empty_tree() {
        let focused_tree = r#"{"type":"root","nodes":[{"type":"con","id":88,"name":"Code","app_id":"code","focused":true}]}"#;
        let win = parse_sway_focused_window(focused_tree).unwrap();
        assert_eq!(win.title, "Code");
        assert_eq!(win.class, "code");
        assert_eq!(win.address, "88");

        let empty_tree = r#"{"type":"root","nodes":[]}"#;
        let default_win = parse_sway_focused_window(empty_tree).unwrap();
        assert_eq!(default_win.title, "");
        assert_eq!(default_win.class, "");
        assert_eq!(default_win.address, "");

        assert!(parse_sway_focused_window("not json").is_none());
    }

    #[test]
    fn test_focus_window_id_validation_helpers() {
        // Niri: valid u64
        assert_eq!(
            build_niri_focus_window_req("42").unwrap(),
            r#"{"Action":{"FocusWindow":{"id":42}}}"#
        );
        assert_eq!(
            build_niri_focus_window_req("  100\n").unwrap(),
            r#"{"Action":{"FocusWindow":{"id":100}}}"#
        );
        // Niri: invalid / injection
        assert_eq!(
            build_niri_focus_window_req("123; exec rm").unwrap_err(),
            "invalid niri window id"
        );
        assert_eq!(
            build_niri_focus_window_req("-1").unwrap_err(),
            "invalid niri window id"
        );
        assert_eq!(
            build_niri_focus_window_req("").unwrap_err(),
            "invalid niri window id"
        );
        assert_eq!(
            build_niri_focus_window_req("abc").unwrap_err(),
            "invalid niri window id"
        );

        // Sway: valid i64
        assert_eq!(
            build_sway_focus_window_cmd("42").unwrap(),
            "[con_id=42] focus"
        );
        assert_eq!(
            build_sway_focus_window_cmd("  999  ").unwrap(),
            "[con_id=999] focus"
        );
        // Sway: invalid / injection
        assert_eq!(
            build_sway_focus_window_cmd("123; exec rm").unwrap_err(),
            "invalid sway con_id"
        );
        assert_eq!(
            build_sway_focus_window_cmd("").unwrap_err(),
            "invalid sway con_id"
        );
        assert_eq!(
            build_sway_focus_window_cmd("abc").unwrap_err(),
            "invalid sway con_id"
        );
    }

    #[test]
    fn test_window_action_builders_and_generic_wayland() {
        // Hyprland
        assert_eq!(
            build_hypr_window_action_dispatch(WindowAction::CloseActive),
            ("killactive", String::new())
        );
        assert_eq!(
            build_hypr_window_action_dispatch(WindowAction::ToggleFloating),
            ("togglefloating", String::new())
        );
        assert_eq!(
            build_hypr_window_action_dispatch(WindowAction::ToggleFullscreen),
            ("fullscreen", "0".to_string())
        );
        assert_eq!(
            build_hypr_window_action_dispatch(WindowAction::MoveToWorkspace(4)),
            ("movetoworkspace", "4".to_string())
        );

        // Sway
        assert_eq!(build_sway_window_action_cmd(WindowAction::CloseActive), "kill");
        assert_eq!(
            build_sway_window_action_cmd(WindowAction::ToggleFloating),
            "floating toggle"
        );
        assert_eq!(
            build_sway_window_action_cmd(WindowAction::ToggleFullscreen),
            "fullscreen toggle"
        );
        assert_eq!(
            build_sway_window_action_cmd(WindowAction::MoveToWorkspace(4)),
            "move container to workspace number 4"
        );

        // Niri (string exata + JSON válido)
        let niri_cases = [
            (
                WindowAction::CloseActive,
                r#"{"Action":{"CloseWindow":{"id":null}}}"#,
            ),
            (
                WindowAction::ToggleFloating,
                r#"{"Action":{"ToggleWindowFloating":{"id":null}}}"#,
            ),
            (
                WindowAction::ToggleFullscreen,
                r#"{"Action":{"FullscreenWindow":{"id":null}}}"#,
            ),
            (
                WindowAction::MoveToWorkspace(4),
                r#"{"Action":{"MoveWindowToWorkspace":{"window_id":null,"reference":{"Index":4},"focus":false}}}"#,
            ),
        ];
        for (action, expected) in niri_cases {
            let req = build_niri_window_action_req(action);
            assert_eq!(req, expected);
            let parsed: Value = serde_json::from_str(&req).expect("niri request must be valid JSON");
            assert!(parsed.get("Action").is_some());
        }

        // GenericWayland (compositor não suportado)
        for action in [
            WindowAction::CloseActive,
            WindowAction::ToggleFloating,
            WindowAction::ToggleFullscreen,
            WindowAction::MoveToWorkspace(2),
        ] {
            let err =
                CompositorService::dispatch_window_action_for(CompositorKind::GenericWayland, action)
                    .unwrap_err();
            assert_eq!(err, "nenhum compositor Wayland suportado detectado");
        }
    }

    #[test]
    fn test_parse_dispatch_to_window_action() {
        assert_eq!(
            parse_dispatch_to_window_action("killactive", ""),
            Some(WindowAction::CloseActive)
        );
        assert_eq!(
            parse_dispatch_to_window_action("togglefloating", ""),
            Some(WindowAction::ToggleFloating)
        );
        assert_eq!(
            parse_dispatch_to_window_action("fullscreen", "0"),
            Some(WindowAction::ToggleFullscreen)
        );
        assert_eq!(
            parse_dispatch_to_window_action("fullscreen", ""),
            Some(WindowAction::ToggleFullscreen)
        );
        assert_eq!(
            parse_dispatch_to_window_action("movetoworkspace", "2"),
            Some(WindowAction::MoveToWorkspace(2))
        );
        assert_eq!(
            parse_dispatch_to_window_action("movetoworkspace", " 3 , address:0x123"),
            Some(WindowAction::MoveToWorkspace(3))
        );
        assert_eq!(
            parse_dispatch_to_window_action("movetoworkspacesilent", "4"),
            Some(WindowAction::MoveToWorkspace(4))
        );
        assert_eq!(
            parse_dispatch_to_window_action("movetoworkspacesilent", "5,silent"),
            Some(WindowAction::MoveToWorkspace(5))
        );

        assert_eq!(parse_dispatch_to_window_action("movetoworkspace", ""), None);
        assert_eq!(parse_dispatch_to_window_action("movetoworkspace", "special:scratch"), None);
        assert_eq!(parse_dispatch_to_window_action("movetoworkspace", "e+1"), None);
        assert_eq!(parse_dispatch_to_window_action("movetoworkspace", "2abc"), None);
        assert_eq!(parse_dispatch_to_window_action("workspace", "2"), None);
        assert_eq!(parse_dispatch_to_window_action("closewindow", "address:42"), None);
        assert_eq!(parse_dispatch_to_window_action("focuswindow", "address:42"), None);
        assert_eq!(parse_dispatch_to_window_action("exit", ""), None);
    }

    #[test]
    fn test_close_window_and_exit_builders() {
        assert_eq!(build_sway_close_window_cmd("42").unwrap(), "[con_id=42] kill");
        assert_eq!(
            build_sway_close_window_cmd("address:99").unwrap(),
            "[con_id=99] kill"
        );
        assert_eq!(
            build_sway_close_window_cmd("  address: 123  ").unwrap(),
            "[con_id=123] kill"
        );
        assert_eq!(
            build_sway_close_window_cmd("address:123; exec rm").unwrap_err(),
            "invalid sway con_id"
        );
        assert_eq!(
            build_sway_close_window_cmd("address:").unwrap_err(),
            "invalid sway con_id"
        );

        let niri_close = build_niri_close_window_req("address:42").unwrap();
        assert_eq!(niri_close, r#"{"Action":{"CloseWindow":{"id":42}}}"#);
        let parsed_close: Value =
            serde_json::from_str(&niri_close).expect("niri closewindow must be valid JSON");
        assert_eq!(parsed_close["Action"]["CloseWindow"]["id"], 42);
        assert_eq!(
            build_niri_close_window_req("42").unwrap(),
            r#"{"Action":{"CloseWindow":{"id":42}}}"#
        );
        assert_eq!(
            build_niri_close_window_req("address:-1").unwrap_err(),
            "invalid niri window id"
        );
        assert_eq!(
            build_niri_close_window_req("abc").unwrap_err(),
            "invalid niri window id"
        );

        assert_eq!(build_sway_exit_cmd(), "exit");

        let niri_exit = build_niri_exit_req();
        assert_eq!(
            niri_exit,
            r#"{"Action":{"Quit":{"skip_confirmation":true}}}"#
        );
        let parsed_exit: Value =
            serde_json::from_str(niri_exit).expect("niri exit must be valid JSON");
        assert_eq!(parsed_exit["Action"]["Quit"]["skip_confirmation"], true);
    }

    #[test]
    fn test_dispatch_for_routing_and_generic_wayland() {
        for (disp, arg) in [
            ("workspace", "2"),
            ("focuswindow", "address:42"),
            ("killactive", ""),
            ("togglefloating", ""),
            ("fullscreen", "0"),
            ("movetoworkspace", "3"),
            ("closewindow", "address:42"),
            ("exit", ""),
        ] {
            let err = CompositorService::dispatch_for(CompositorKind::GenericWayland, disp, arg)
                .unwrap_err();
            assert_eq!(err, "nenhum compositor Wayland suportado detectado");
        }

        assert_eq!(
            CompositorService::dispatch_for(CompositorKind::Sway, "togglespecialworkspace", "magic")
                .unwrap_err(),
            "dispatcher 'togglespecialworkspace' não suportado em Sway / i3-IPC"
        );
        assert_eq!(
            CompositorService::dispatch_for(CompositorKind::Niri, "togglespecialworkspace", "magic")
                .unwrap_err(),
            "dispatcher 'togglespecialworkspace' não suportado em Niri"
        );
        assert_eq!(
            CompositorService::dispatch_for(CompositorKind::Sway, "movetoworkspace", "special:x")
                .unwrap_err(),
            "dispatcher 'movetoworkspace' não suportado em Sway / i3-IPC"
        );
        assert_eq!(
            CompositorService::dispatch_for(CompositorKind::Sway, "closewindow", "address:bad")
                .unwrap_err(),
            "invalid sway con_id"
        );
        assert_eq!(
            CompositorService::dispatch_for(CompositorKind::Niri, "closewindow", "address:bad")
                .unwrap_err(),
            "invalid niri window id"
        );
        assert!(
            CompositorService::dispatch_for(CompositorKind::Sway, "workspace", "abc").is_err()
        );
        assert!(
            CompositorService::dispatch_for(CompositorKind::Niri, "workspace", "abc").is_err()
        );
    }
}
