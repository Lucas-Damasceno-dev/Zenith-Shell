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
            CompositorKind::Sway => Vec::new(),
            CompositorKind::GenericWayland => Vec::new(),
        }
    }

    /// Troca para o workspace indicado no compositor ativo.
    pub fn focus_workspace(id: i32) -> Result<(), String> {
        match Self::detect() {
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
}
