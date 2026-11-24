//! Desktop Notifications Daemon (org.freedesktop.Notifications).
//!
//! Captures and manages system toast notifications streamed from the user
//! D-Bus session bus, supporting `notify-send` and desktop applications.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, OnceLock, RwLock};
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use crate::error::NotificationError;

/// Contract for desktop notification management.
pub trait NotificationController: Send + Sync {
    /// Retrieve all active desktop notifications.
    fn list_active(&self) -> Result<Vec<NotificationItem>, NotificationError>;

    /// Retrieve all historical notifications.
    fn list_history(&self) -> Result<Vec<NotificationItem>, NotificationError>;

    /// Retrieve count of active notifications.
    fn count(&self) -> Result<usize, NotificationError>;

    /// Create or insert a notification programmatically.
    #[allow(clippy::too_many_arguments)]
    fn notify(
        &self,
        app_name: String,
        replaces_id: u32,
        app_icon: String,
        summary: String,
        body: String,
        actions: Vec<String>,
        urgency: u8,
        expire_timeout_ms: i32,
    ) -> Result<u32, NotificationError>;

    /// Close notification by ID.
    fn close(&self, id: u32) -> Result<(), NotificationError>;

    /// Invoke default action on notification and dismiss it.
    fn invoke(&self, id: u32) -> Result<(), NotificationError> {
        let _ = id;
        Ok(())
    }

    /// Dismiss all active notifications.
    fn clear_all(&self) -> Result<(), NotificationError>;

    /// Clear all historical notifications.
    fn clear_history(&self) -> Result<(), NotificationError>;
}

/// Structured representation of a desktop notification toast.
#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub struct NotificationItem {
    pub id: u32,
    pub app_name: String,
    pub app_icon: String,
    pub summary: String,
    pub body: String,
    pub actions: Vec<String>,
    pub urgency: u8, // 0 = low, 1 = normal, 2 = critical
    pub timestamp_secs: u64,
    pub expire_timeout_ms: i32,
}

struct NotificationState {
    next_id: u32,
    active: Vec<NotificationItem>,
    history: Vec<NotificationItem>,
    last_invoked: Option<(u32, String)>,
}

static STATE: OnceLock<Arc<RwLock<NotificationState>>> = OnceLock::new();
static SERVER_STARTED: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
static CHANGE_LISTENER: OnceLock<Arc<dyn Fn() + Send + Sync>> = OnceLock::new();
static DND_ENABLED: AtomicBool = AtomicBool::new(false);
static DBUS_CONN: std::sync::RwLock<Option<zbus::blocking::Connection>> = std::sync::RwLock::new(None);
/// Id da última notificação que deve aparecer na tela (toast); 0 = nada pendente.
/// Silenciadas pelo Não Perturbe não entram (vão só para o histórico).
static PENDING_TOAST: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);

/// Service provider for desktop notifications.
pub struct NotificationService;

impl NotificationService {
    /// Cleans expired notifications without spawning operating system threads.
    pub fn clean_expired() -> usize {
        let state = Self::get_state();
        let now = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_secs();
        let mut expired = 0;
        if let Ok(mut w) = state.write() {
            let before = w.active.len();
            w.active.retain(|item| {
                if item.expire_timeout_ms > 0 {
                    let expire_secs = (item.expire_timeout_ms as u64).div_ceil(1000);
                    if now >= item.timestamp_secs + expire_secs {
                        return false;
                    }
                }
                true
            });
            expired = before.saturating_sub(w.active.len());
            if expired > 0 {
                drop(w);
                Self::notify_change();
            }
        }
        expired
    }

    /// Retrieve all active notifications with explicit error handling and automatic expiration cleanup.
    pub fn try_list_active() -> Result<Vec<NotificationItem>, NotificationError> {
        let _ = Self::clean_expired();
        let state = Self::get_state();
        let r = state.read().map_err(|e| NotificationError::LockPoisoned(e.to_string()))?;
        Ok(r.active.clone())
    }

    /// Retrieve all active notifications.
    pub fn list_active() -> Vec<NotificationItem> {
        Self::try_list_active().unwrap_or_default()
    }

    /// Retrieve all historical notifications with explicit error handling.
    pub fn try_list_history() -> Result<Vec<NotificationItem>, NotificationError> {
        let state = Self::get_state();
        let r = state.read().map_err(|e| NotificationError::LockPoisoned(e.to_string()))?;
        Ok(r.history.clone())
    }

    /// Retrieve all historical notifications.
    pub fn list_history() -> Vec<NotificationItem> {
        Self::try_list_history().unwrap_or_default()
    }

    /// Whether Do Not Disturb (DND) mode is active.
    pub fn is_dnd() -> bool {
        DND_ENABLED.load(Ordering::SeqCst)
    }

    /// Toggle Do Not Disturb (DND) mode.
    pub fn toggle_dnd() -> bool {
        let old = DND_ENABLED.fetch_xor(true, Ordering::SeqCst);
        let new_state = !old;
        Self::notify_change();
        new_state
    }

    /// Set Do Not Disturb (DND) mode.
    pub fn set_dnd(enabled: bool) {
        DND_ENABLED.store(enabled, Ordering::SeqCst);
        Self::notify_change();
    }

    /// Retrieve count of active notifications with explicit error handling.
    pub fn try_count() -> Result<usize, NotificationError> {
        let state = Self::get_state();
        let r = state.read().map_err(|e| NotificationError::LockPoisoned(e.to_string()))?;
        Ok(r.active.len())
    }

    /// Retrieve count of active notifications.
    pub fn count() -> usize {
        Self::try_count().unwrap_or(0)
    }

    /// Create or insert a notification programmatically with explicit error handling.
    #[allow(clippy::too_many_arguments)]
    pub fn try_notify(
        app_name: String,
        replaces_id: u32,
        app_icon: String,
        summary: String,
        body: String,
        actions: Vec<String>,
        urgency: u8,
        expire_timeout_ms: i32,
    ) -> Result<u32, NotificationError> {
        let state = Self::get_state();
        let mut w = state.write().map_err(|e| NotificationError::LockPoisoned(e.to_string()))?;

        let id = if replaces_id > 0 {
            replaces_id
        } else {
            let next = w.next_id;
            w.next_id += 1;
            next
        };

        let now = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_secs();

        let item = NotificationItem {
            id,
            app_name: if app_name.is_empty() { "System".to_string() } else { app_name },
            app_icon,
            summary,
            body,
            actions,
            urgency,
            timestamp_secs: now,
            expire_timeout_ms,
        };

        if !Self::should_toast(Self::is_dnd(), urgency) {
            // Under DND, silence non-critical notifications into history only
            w.history.insert(0, item);
            if w.history.len() > 50 {
                w.history.truncate(50);
            }
            drop(w);
            Self::notify_change();
            return Ok(id);
        }

        // If replacing an existing item, update it in place
        if let Some(pos) = w.active.iter().position(|n| n.id == id) {
            w.active[pos] = item.clone();
        } else {
            w.active.insert(0, item.clone());
            // Keep active limit reasonable (up to 15 toasts); o histórico já tem o item desde a chegada
            if w.active.len() > 15 {
                w.active.pop();
            }
        }

        // Histórico (mais recente primeiro) recebe cada id uma vez: substituição atualiza no lugar
        if let Some(pos) = w.history.iter().position(|n| n.id == id) {
            w.history[pos] = item;
        } else {
            w.history.insert(0, item);
            if w.history.len() > 50 {
                w.history.truncate(50);
            }
        }

        drop(w);
        PENDING_TOAST.store(id, Ordering::SeqCst);
        Self::notify_change();

        Ok(id)
    }

    /// Não Perturbe silencia tudo, exceto urgência crítica (2), que ainda aparece na tela.
    pub fn should_toast(dnd: bool, urgency: u8) -> bool {
        !dnd || urgency >= 2
    }

    /// Consome a notificação pendente de exibição (toast), se houver.
    pub fn take_pending_toast() -> Option<u32> {
        match PENDING_TOAST.swap(0, Ordering::SeqCst) {
            0 => None,
            id => Some(id),
        }
    }

    /// Create or insert a notification programmatically.
    // Preserves the D-Bus freedesktop notifications parameter mapping and public API compatibility.
    #[allow(clippy::too_many_arguments)]
    pub fn notify(
        app_name: String,
        replaces_id: u32,
        app_icon: String,
        summary: String,
        body: String,
        actions: Vec<String>,
        urgency: u8,
        expire_timeout_ms: i32,
    ) -> u32 {
        Self::try_notify(
            app_name,
            replaces_id,
            app_icon,
            summary,
            body,
            actions,
            urgency,
            expire_timeout_ms,
        ).unwrap_or(0)
    }

    /// Emit the D-Bus signal ActionInvoked(id, action_key) if the server is active.
    pub fn emit_action_invoked(id: u32, action: &str) {
        if let Ok(guard) = DBUS_CONN.read() {
            if let Some(conn) = guard.as_ref() {
                let _ = conn.emit_signal(
                    Option::<zbus::names::BusName>::None,
                    "/org/freedesktop/Notifications",
                    "org.freedesktop.Notifications",
                    "ActionInvoked",
                    &(id, action),
                );
            }
        }
    }

    /// Emit the D-Bus signal NotificationClosed(id, reason) if the server is active.
    /// Reason 2 = dismissed by user.
    pub fn emit_notification_closed(id: u32, reason: u32) {
        if let Ok(guard) = DBUS_CONN.read() {
            if let Some(conn) = guard.as_ref() {
                let _ = conn.emit_signal(
                    Option::<zbus::names::BusName>::None,
                    "/org/freedesktop/Notifications",
                    "org.freedesktop.Notifications",
                    "NotificationClosed",
                    &(id, reason),
                );
            }
        }
    }

    /// Close a notification by id with explicit error handling and emit NotificationClosed signal (reason 2: dismissed by user).
    pub fn try_close(id: u32) -> Result<(), NotificationError> {
        let state = Self::get_state();
        let mut w = state.write().map_err(|e| NotificationError::LockPoisoned(e.to_string()))?;
        // Só sai da fila ativa: o histórico já registrou o item na chegada (antes duplicava)
        w.active.retain(|n| n.id != id);
        drop(w);
        Self::notify_change();
        Self::emit_notification_closed(id, 2);
        Ok(())
    }

    /// Close a notification by id.
    pub fn close(id: u32) {
        let _ = Self::try_close(id);
    }

    /// Invoke a notification by id with explicit error handling:
    /// emits ActionInvoked(id, "default"), dismisses the notification and emits NotificationClosed(id, 2).
    pub fn try_invoke(id: u32) -> Result<(), NotificationError> {
        let state = Self::get_state();
        let mut w = state.write().map_err(|e| NotificationError::LockPoisoned(e.to_string()))?;
        w.last_invoked = Some((id, "default".to_string()));
        w.active.retain(|n| n.id != id);
        drop(w);
        Self::notify_change();
        Self::emit_action_invoked(id, "default");
        Self::emit_notification_closed(id, 2);
        Ok(())
    }

    /// Invoke a notification by id (emits ActionInvoked and dismisses).
    pub fn invoke(id: u32) {
        let _ = Self::try_invoke(id);
    }

    /// Retrieve the last invoked notification (id, action) if any (for observability/tests).
    pub fn last_invoked() -> Option<(u32, String)> {
        let state = Self::get_state();
        state.read().ok().and_then(|r| r.last_invoked.clone())
    }

    /// Dismiss/clear all active notifications with explicit error handling.
    pub fn try_clear_all() -> Result<(), NotificationError> {
        let state = Self::get_state();
        let mut w = state.write().map_err(|e| NotificationError::LockPoisoned(e.to_string()))?;
        w.active.clear();
        drop(w);
        Self::notify_change();
        Ok(())
    }

    /// Dismiss/clear all active notifications.
    pub fn clear_all() {
        let _ = Self::try_clear_all();
    }

    /// Remove um item do histórico (dispensar na central), e da fila ativa se ainda estiver lá.
    pub fn forget(id: u32) {
        let state = Self::get_state();
        if let Ok(mut w) = state.write() {
            w.history.retain(|n| n.id != id);
            w.active.retain(|n| n.id != id);
        }
        Self::notify_change();
    }

    /// Clear all historical notifications with explicit error handling.
    pub fn try_clear_history() -> Result<(), NotificationError> {
        let state = Self::get_state();
        let mut w = state.write().map_err(|e| NotificationError::LockPoisoned(e.to_string()))?;
        w.history.clear();
        drop(w);
        Self::notify_change();
        Ok(())
    }

    /// Clear all historical notifications.
    pub fn clear_history() {
        let _ = Self::try_clear_history();
    }

    /// Register change notification listener.
    pub fn set_change_listener<F>(callback: F)
    where
        F: Fn() + Send + Sync + 'static,
    {
        let _ = CHANGE_LISTENER.set(Arc::new(callback));
    }

    fn notify_change() {
        if let Some(cb) = CHANGE_LISTENER.get() {
            cb();
        }
    }

    fn get_state() -> &'static Arc<RwLock<NotificationState>> {
        STATE.get_or_init(|| {
            Arc::new(RwLock::new(NotificationState {
                next_id: 1,
                active: Vec::new(),
                history: Vec::new(),
                last_invoked: None,
            }))
        })
    }

    /// Registra o daemon `org.freedesktop.Notifications` (opt-in: `notifications.daemon`).
    /// Ler o estado nunca toma o nome no barramento: sem UI de notificações elas seriam engolidas.
    pub fn start_server() {
        if !SERVER_STARTED.swap(true, std::sync::atomic::Ordering::AcqRel) {
            Self::spawn_bus_monitor(Self::get_state().clone());
        }
    }

    /// Indica se o servidor D-Bus foi solicitado neste processo.
    pub fn server_requested() -> bool {
        SERVER_STARTED.load(std::sync::atomic::Ordering::Acquire)
    }

    #[allow(dead_code)]
    fn resolve_dbus_address_arg() -> Option<String> {
        crate::dbus::resolve_session_bus_address()
    }
}

impl NotificationController for NotificationService {
    fn list_active(&self) -> Result<Vec<NotificationItem>, NotificationError> {
        Self::try_list_active()
    }

    fn list_history(&self) -> Result<Vec<NotificationItem>, NotificationError> {
        Self::try_list_history()
    }

    fn count(&self) -> Result<usize, NotificationError> {
        Self::try_count()
    }

    fn notify(
        &self,
        app_name: String,
        replaces_id: u32,
        app_icon: String,
        summary: String,
        body: String,
        actions: Vec<String>,
        urgency: u8,
        expire_timeout_ms: i32,
    ) -> Result<u32, NotificationError> {
        Self::try_notify(
            app_name,
            replaces_id,
            app_icon,
            summary,
            body,
            actions,
            urgency,
            expire_timeout_ms,
        )
    }

    fn close(&self, id: u32) -> Result<(), NotificationError> {
        Self::try_close(id)
    }

    fn invoke(&self, id: u32) -> Result<(), NotificationError> {
        Self::try_invoke(id)
    }

    fn clear_all(&self) -> Result<(), NotificationError> {
        Self::try_clear_all()
    }

    fn clear_history(&self) -> Result<(), NotificationError> {
        Self::try_clear_history()
    }
}

struct NotificationServer {
    #[allow(dead_code)]
    state: Arc<RwLock<NotificationState>>,
}

#[zbus::interface(name = "org.freedesktop.Notifications")]
impl NotificationServer {
    // D-Bus org.freedesktop.Notifications.Notify specification requires 8 arguments.
    #[allow(clippy::too_many_arguments)]
    fn notify(
        &mut self,
        app_name: String,
        replaces_id: u32,
        app_icon: String,
        summary: String,
        body: String,
        actions: Vec<String>,
        _hints: std::collections::HashMap<String, zbus::zvariant::OwnedValue>,
        expire_timeout: i32,
    ) -> u32 {
        let urgency = if let Some(u) = _hints.get("urgency") {
            u.downcast_ref::<u8>().unwrap_or(1)
        } else {
            1
        };
        NotificationService::try_notify(
            app_name,
            replaces_id,
            app_icon,
            summary,
            body,
            actions,
            urgency,
            expire_timeout,
        ).unwrap_or(0)
    }

    fn close_notification(&mut self, id: u32) {
        NotificationService::close(id);
    }

    fn get_capabilities(&self) -> Vec<String> {
        vec![
            "actions".to_string(),
            "body".to_string(),
            "body-hyperlinks".to_string(),
            "body-markup".to_string(),
            "icon-static".to_string(),
        ]
    }

    fn get_server_information(&self) -> (&str, &str, &str, &str) {
        ("Zenith Shell", "Zenith", "2.0", "1.2")
    }

    #[zbus(signal)]
    async fn action_invoked(signal_ctxt: &zbus::object_server::SignalContext<'_>, id: u32, action_key: &str) -> zbus::Result<()>;

    #[zbus(signal)]
    async fn notification_closed(signal_ctxt: &zbus::object_server::SignalContext<'_>, id: u32, reason: u32) -> zbus::Result<()>;
}

impl NotificationService {
    fn spawn_bus_monitor(state: Arc<RwLock<NotificationState>>) {
        let state_clone = state.clone();
        let _ = std::thread::Builder::new()
            .name("zenith-notifications-dbus".to_string())
            .spawn(move || {
                // Backoff exponencial (3s → 60s) e aviso único: outro daemon (mako, swaync) pode ser o dono.
                let mut backoff = Duration::from_secs(3);
                let mut warned = false;
                loop {
                    let uid = zenith_core::current_uid();
                    let direct = format!("unix:path=/run/user/{}/bus", uid);

                    let b = if let Ok(addr) = std::env::var("DBUS_SESSION_BUS_ADDRESS") {
                        if !addr.is_empty() && addr != "disabled" {
                            zbus::blocking::connection::Builder::address(addr.as_str())
                        } else {
                            zbus::blocking::connection::Builder::address(direct.as_str())
                        }
                    } else {
                        zbus::blocking::connection::Builder::session().or_else(|_| {
                            zbus::blocking::connection::Builder::address(direct.as_str())
                        })
                    };

                    match b {
                        Ok(builder) => {
                            let server = NotificationServer { state: state_clone.clone() };
                            match builder
                                .name("org.freedesktop.Notifications")
                                .and_then(|b| b.serve_at("/org/freedesktop/Notifications", server))
                                .and_then(|b| b.build())
                            {
                                Ok(conn) => {
                                    if let Ok(mut g) = DBUS_CONN.write() {
                                        *g = Some(conn.clone());
                                    }
                                    tracing::info!("Registered native D-Bus service 'org.freedesktop.Notifications' successfully!");
                                    loop {
                                        std::thread::sleep(Duration::from_secs(3600));
                                    }
                                }
                                Err(e) if !warned => {
                                    if let Ok(mut g) = DBUS_CONN.write() {
                                        *g = None;
                                    }
                                    warned = true;
                                    tracing::warn!("org.freedesktop.Notifications indisponível ({}); tentando em segundo plano", e);
                                }
                                Err(e) => {
                                    if let Ok(mut g) = DBUS_CONN.write() {
                                        *g = None;
                                    }
                                    tracing::debug!("org.freedesktop.Notifications ainda indisponível: {}", e);
                                }
                            }
                        }
                        Err(e) if !warned => {
                            if let Ok(mut g) = DBUS_CONN.write() {
                                *g = None;
                            }
                            warned = true;
                            tracing::warn!("Sessão D-Bus indisponível para notificações: {}", e);
                        }
                        Err(e) => {
                            if let Ok(mut g) = DBUS_CONN.write() {
                                *g = None;
                            }
                            tracing::debug!("Sessão D-Bus indisponível: {}", e);
                        }
                    }
                    std::thread::sleep(backoff);
                    backoff = (backoff * 2).min(Duration::from_secs(60));
                }
            });
    }

    /// Parse a single JSON line emitted by `busctl monitor --json=short`.
    pub fn parse_notification_json(json_str: &str) -> Option<NotificationItem> {
        let val = serde_json::from_str::<serde_json::Value>(json_str).ok()?;

        let member = val["member"].as_str().unwrap_or("");
        if member != "Notify" {
            return None;
        }

        let payload_data = val["payload"]["data"].as_array()?;
        if payload_data.len() < 8 {
            return None;
        }

        let app_name = payload_data[0].as_str().unwrap_or("System").to_string();
        let replaces_id = payload_data[1].as_u64().unwrap_or(0) as u32;
        let mut app_icon = payload_data[2].as_str().unwrap_or("").to_string();
        let summary = payload_data[3].as_str().unwrap_or("").to_string();
        let body = payload_data[4].as_str().unwrap_or("").to_string();

        let mut actions = Vec::new();
        if let Some(arr) = payload_data[5].as_array() {
            for a in arr {
                if let Some(s) = a.as_str() {
                    actions.push(s.to_string());
                }
            }
        }

        let mut urgency = 1u8;
        if let Some(hints) = payload_data[6].as_object() {
            if let Some(u_val) = hints.get("urgency").and_then(|v| v["data"].as_u64()) {
                urgency = (u_val as u8).min(2);
            }
            if app_icon.is_empty() {
                if let Some(icon_path) = hints.get("image-path").and_then(|v| v["data"].as_str()) {
                    app_icon = icon_path.to_string();
                }
            }
        }

        let expire_timeout_ms = payload_data[7].as_i64().unwrap_or(-1) as i32;

        let now = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_secs();

        Some(NotificationItem {
            id: replaces_id,
            app_name,
            app_icon,
            summary,
            body,
            actions,
            urgency,
            timestamp_secs: now,
            expire_timeout_ms,
        })
    }
}

#[cfg(test)]
mod tests {

    #[test]
    fn test_reading_notifications_never_claims_dbus_name() {
        let _ = NotificationService::clean_expired();
        assert!(!NotificationService::server_requested(), "ler estado não pode registrar o daemon D-Bus");
    }

    use super::*;

    #[test]
    fn test_parse_notification_json() {
        let sample = r#"{
            "type": "method_call",
            "member": "Notify",
            "payload": {
                "type": "susssasa{sv}i",
                "data": [
                    "Brave",
                    0,
                    "brave-browser",
                    "New Email Received",
                    "You have 1 new message in your inbox.",
                    ["view", "View Message"],
                    {
                        "urgency": { "type": "y", "data": 2 },
                        "image-path": { "type": "s", "data": "mail-unread" }
                    },
                    5000
                ]
            }
        }"#;

        let item = NotificationService::parse_notification_json(sample)
            .expect("Should parse notification JSON");

        assert_eq!(item.app_name, "Brave");
        assert_eq!(item.summary, "New Email Received");
        assert_eq!(item.body, "You have 1 new message in your inbox.");
        assert_eq!(item.app_icon, "brave-browser");
        assert_eq!(item.urgency, 2);
        assert_eq!(item.actions, vec!["view", "View Message"]);
        assert_eq!(item.expire_timeout_ms, 5000);
    }

    #[test]
    fn test_in_memory_queue() {
        let id1 = NotificationService::notify(
            "TestApp".into(),
            0,
            "".into(),
            "Title 1".into(),
            "Body 1".into(),
            vec![],
            1,
            3000,
        );

        assert!(id1 > 0);
        let items = NotificationService::list_active();
        assert!(items.iter().any(|n| n.id == id1 && n.summary == "Title 1"));

        NotificationService::close(id1);
        let items_after = NotificationService::list_active();
        assert!(!items_after.iter().any(|n| n.id == id1));
    }

    #[test]
    fn test_history_keeps_each_id_once_and_forget_removes() {
        let count = |id: u32| NotificationService::list_history().iter().filter(|n| n.id == id).count();
        let id = NotificationService::notify("HistApp".into(), 0, "".into(), "Uma vez".into(), "".into(), vec![], 1, 3000);
        assert_eq!(count(id), 1, "registrado na chegada");
        // Substituição (replaces_id) atualiza no lugar
        let same = NotificationService::notify("HistApp".into(), id, "".into(), "Atualizada".into(), "".into(), vec![], 1, 3000);
        assert_eq!(same, id);
        assert_eq!(count(id), 1, "substituição não duplica");
        assert!(NotificationService::list_history().iter().any(|n| n.id == id && n.summary == "Atualizada"));
        NotificationService::close(id);
        assert_eq!(count(id), 1, "fechar não duplica no histórico");
        NotificationService::forget(id);
        assert_eq!(count(id), 0, "forget remove do histórico");
    }

    #[test]
    fn test_pending_toast_is_consumed_once_and_respects_dnd() {
        assert!(NotificationService::should_toast(false, 1));
        assert!(!NotificationService::should_toast(true, 1), "não perturbe silencia o normal");
        assert!(NotificationService::should_toast(true, 2), "crítica fura o não perturbe");

        let id = NotificationService::notify("ToastApp".into(), 0, "".into(), "Oi".into(), "".into(), vec![], 1, 3000);
        assert!(id > 0);
        // Outros testes podem notificar em paralelo: só garante que há algo pendente e que foi consumido
        assert!(NotificationService::take_pending_toast().is_some());
        NotificationService::close(id);
    }

    #[test]
    fn test_clean_expired_without_spawning_threads() {
        let id = NotificationService::notify(
            "ExpireApp".into(),
            0,
            "".into(),
            "Expire Me".into(),
            "Body".into(),
            vec![],
            1,
            100,
        );
        assert!(id > 0);

        // Rewind timestamp_secs to test deterministic expiration without sleep
        if let Ok(mut w) = NotificationService::get_state().write() {
            if let Some(item) = w.active.iter_mut().find(|n| n.id == id) {
                item.timestamp_secs = item.timestamp_secs.saturating_sub(2);
            }
        }

        let cleaned = NotificationService::clean_expired();
        assert!(cleaned >= 1);
        let items = NotificationService::list_active();
        assert!(!items.iter().any(|n| n.id == id));
    }

    #[test]
    fn test_notification_invoke_closes_and_records() {
        let id = NotificationService::notify(
            "InvokeApp".into(),
            0,
            "".into(),
            "Click me".into(),
            "Body".into(),
            vec![],
            1,
            5000,
        );
        assert!(id > 0);
        let active_before = NotificationService::list_active();
        assert!(active_before.iter().any(|n| n.id == id));

        NotificationService::invoke(id);

        let active_after = NotificationService::list_active();
        assert!(!active_after.iter().any(|n| n.id == id), "invoked notification must be dismissed/closed");
        assert_eq!(
            NotificationService::last_invoked(),
            Some((id, "default".to_string())),
            "invoked notification must be recorded in service state"
        );
    }
}
