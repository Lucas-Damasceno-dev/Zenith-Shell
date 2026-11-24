//! System Tray (StatusNotifierItem - SNI) service for Zenith Shell.
//!
//! Provides a standalone `org.kde.StatusNotifierWatcher` on the session D-Bus when no
//! external watcher is active (or attaches as a `StatusNotifierHost` to an existing watcher),
//! cleans up disconnected items via `NameOwnerChanged`, converts `IconPixmap` ARGB32 payloads
//! to cached RGBA8 PNGs, and dispatches `ItemIsMenu`-aware activations.

use std::os::unix::fs::{DirBuilderExt, OpenOptionsExt, PermissionsExt};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, OnceLock, RwLock};
use std::time::{Duration, Instant};
use serde::{Deserialize, Serialize};

/// Individual System Tray icon item.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TrayItem {
    pub id: String,
    pub title: String,
    /// Resolved icon path (including generated `IconPixmap` PNG path when `IconName` is empty or fails to resolve) or icon name.
    #[serde(default)]
    pub icon: String,
    pub icon_name: String,
    #[serde(default)]
    pub item_is_menu: bool,
    pub service: String,
}

#[zbus::proxy(
    interface = "org.kde.StatusNotifierWatcher",
    default_service = "org.kde.StatusNotifierWatcher",
    default_path = "/StatusNotifierWatcher"
)]
pub trait StatusNotifierWatcher {
    /// RegisteredStatusNotifierItems property
    #[zbus(property)]
    fn registered_status_notifier_items(&self) -> zbus::Result<Vec<String>>;

    /// IsStatusNotifierHostRegistered property
    #[zbus(property)]
    fn is_status_notifier_host_registered(&self) -> zbus::Result<bool>;

    /// ProtocolVersion property
    #[zbus(property)]
    fn protocol_version(&self) -> zbus::Result<i32>;

    /// RegisterStatusNotifierItem method
    fn register_status_notifier_item(&self, service: &str) -> zbus::Result<()>;

    /// RegisterStatusNotifierHost method
    fn register_status_notifier_host(&self, service: &str) -> zbus::Result<()>;

    /// StatusNotifierItemRegistered signal
    #[zbus(signal)]
    fn status_notifier_item_registered(&self, service: &str) -> zbus::Result<()>;

    /// StatusNotifierItemUnregistered signal
    #[zbus(signal)]
    fn status_notifier_item_unregistered(&self, service: &str) -> zbus::Result<()>;
}

#[zbus::proxy(
    interface = "org.kde.StatusNotifierItem",
    default_path = "/StatusNotifierItem"
)]
pub trait StatusNotifierItem {
    /// ContextMenu method
    fn context_menu(&self, x: i32, y: i32) -> zbus::Result<()>;

    /// Activate method
    fn activate(&self, x: i32, y: i32) -> zbus::Result<()>;

    /// SecondaryActivate method
    fn secondary_activate(&self, x: i32, y: i32) -> zbus::Result<()>;

    /// Scroll method
    fn scroll(&self, delta: i32, orientation: &str) -> zbus::Result<()>;

    /// Id property
    #[zbus(property)]
    fn id(&self) -> zbus::Result<String>;

    /// Title property
    #[zbus(property)]
    fn title(&self) -> zbus::Result<String>;

    /// IconName property
    #[zbus(property)]
    fn icon_name(&self) -> zbus::Result<String>;

    /// IconPixmap property: `a(iiay)` in ARGB32 network byte order (big-endian).
    #[zbus(property)]
    fn icon_pixmap(&self) -> zbus::Result<Vec<(i32, i32, Vec<u8>)>>;

    /// IconThemePath property
    #[zbus(property)]
    fn icon_theme_path(&self) -> zbus::Result<String>;

    /// Status property
    #[zbus(property)]
    fn status(&self) -> zbus::Result<String>;

    /// Category property
    #[zbus(property)]
    fn category(&self) -> zbus::Result<String>;

    /// WindowId property
    #[zbus(property)]
    fn window_id(&self) -> zbus::Result<i32>;

    /// ItemIsMenu property
    #[zbus(property)]
    fn item_is_menu(&self) -> zbus::Result<bool>;

    /// Menu property
    #[zbus(property)]
    fn menu(&self) -> zbus::Result<zbus::zvariant::OwnedObjectPath>;

    /// AttentionIconName property
    #[zbus(property)]
    fn attention_icon_name(&self) -> zbus::Result<String>;
}

/// Tracked StatusNotifierItem entry inside Zenith's standalone watcher.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RegisteredSniEntry {
    pub item: String,
    pub bus_name: String,
    pub sender: Option<String>,
}

/// Pure, deterministic state machine for `org.kde.StatusNotifierWatcher`.
#[derive(Debug, Clone)]
pub struct StatusNotifierWatcherState {
    entries: Vec<RegisteredSniEntry>,
    hosts: Vec<String>,
    self_host_active: bool,
}

impl Default for StatusNotifierWatcherState {
    fn default() -> Self {
        Self::new(true)
    }
}

impl StatusNotifierWatcherState {
    pub fn new(self_host_active: bool) -> Self {
        Self {
            entries: Vec::new(),
            hosts: Vec::new(),
            self_host_active,
        }
    }

    pub const fn protocol_version(&self) -> i32 {
        0
    }

    pub fn is_host_registered(&self) -> bool {
        self.self_host_active || !self.hosts.is_empty()
    }

    pub fn registered_items(&self) -> Vec<String> {
        self.entries.iter().map(|e| e.item.clone()).collect()
    }

    /// Normalizes a `RegisterStatusNotifierItem` argument + optional D-Bus sender into `(item_id, bus_name)`.
    pub fn normalize_item(service: &str, sender: Option<&str>) -> Option<(String, String)> {
        let trimmed = service.trim();
        if trimmed.is_empty() {
            return None;
        }
        if trimmed.starts_with('/') {
            let sdr = sender?.trim();
            if sdr.is_empty() {
                return None;
            }
            Some((format!("{}{}", sdr, trimmed), sdr.to_string()))
        } else if let Some((bus, path)) = trimmed.split_once('/') {
            let bus = bus.trim();
            if bus.is_empty() {
                return None;
            }
            let norm_path = path.trim_start_matches('/');
            let item = if norm_path.is_empty() {
                format!("{}/StatusNotifierItem", bus)
            } else {
                format!("{}/{}", bus, norm_path)
            };
            Some((item, bus.to_string()))
        } else {
            Some((format!("{}/StatusNotifierItem", trimmed), trimmed.to_string()))
        }
    }

    /// Registers an SNI item; returns `Some(canonical_item)` if newly added, `None` if duplicate or invalid.
    pub fn register_item(&mut self, service: &str, sender: Option<&str>) -> Option<String> {
        let (item, bus_name) = Self::normalize_item(service, sender)?;
        if let Some(existing) = self.entries.iter_mut().find(|e| e.item == item) {
            if sender.is_some() {
                existing.sender = sender.map(|s| s.to_string());
            }
            return None;
        }
        self.entries.push(RegisteredSniEntry {
            item: item.clone(),
            bus_name,
            sender: sender.map(|s| s.to_string()),
        });
        Some(item)
    }

    /// Registers a `StatusNotifierHost`; returns `true` if newly added.
    pub fn register_host(&mut self, service: &str, sender: Option<&str>) -> bool {
        let host = if service.trim().is_empty() {
            sender.unwrap_or("").trim().to_string()
        } else {
            service.trim().to_string()
        };
        if host.is_empty() || self.hosts.contains(&host) {
            return false;
        }
        self.hosts.push(host);
        true
    }

    /// Processes `org.freedesktop.DBus.NameOwnerChanged(name, old_owner, new_owner)`.
    /// When `new_owner` is empty, removes all items belonging to `name` or `old_owner` and returns their canonical strings.
    pub fn handle_name_owner_changed(&mut self, name: &str, old_owner: &str, new_owner: &str) -> Vec<String> {
        if !new_owner.is_empty() {
            return Vec::new();
        }
        let mut removed = Vec::new();
        self.entries.retain(|e| {
            let matches_name = !name.is_empty()
                && (e.bus_name == name || e.sender.as_deref() == Some(name));
            let matches_old = !old_owner.is_empty()
                && (e.bus_name == old_owner || e.sender.as_deref() == Some(old_owner));
            if matches_name || matches_old {
                removed.push(e.item.clone());
                false
            } else {
                true
            }
        });
        self.hosts.retain(|h| h != name && (old_owner.is_empty() || h != old_owner));
        removed
    }
}

struct EmbeddedWatcherServer {
    state: Arc<RwLock<StatusNotifierWatcherState>>,
}

#[zbus::interface(name = "org.kde.StatusNotifierWatcher")]
impl EmbeddedWatcherServer {
    async fn register_status_notifier_item(
        &self,
        #[zbus(header)] hdr: zbus::message::Header<'_>,
        #[zbus(signal_context)] ctxt: zbus::object_server::SignalContext<'_>,
        service: &str,
    ) -> zbus::fdo::Result<()> {
        let sender = hdr.sender().map(|s| s.as_str().to_string());
        let added = self
            .state
            .write()
            .ok()
            .and_then(|mut w| w.register_item(service, sender.as_deref()));
        if let Some(item) = added {
            let _ = Self::status_notifier_item_registered(&ctxt, &item).await;
            let _ = self.registered_status_notifier_items_changed(&ctxt).await;
            TrayService::trigger_refresh();
        }
        Ok(())
    }

    async fn register_status_notifier_host(
        &self,
        #[zbus(header)] hdr: zbus::message::Header<'_>,
        #[zbus(signal_context)] ctxt: zbus::object_server::SignalContext<'_>,
        service: &str,
    ) -> zbus::fdo::Result<()> {
        let sender = hdr.sender().map(|s| s.as_str().to_string());
        let changed = self
            .state
            .write()
            .ok()
            .is_some_and(|mut w| w.register_host(service, sender.as_deref()));
        if changed {
            let _ = Self::status_notifier_host_registered(&ctxt).await;
            let _ = self.is_status_notifier_host_registered_changed(&ctxt).await;
        }
        Ok(())
    }

    #[zbus(property)]
    fn registered_status_notifier_items(&self) -> Vec<String> {
        self.state
            .read()
            .map(|r| r.registered_items())
            .unwrap_or_default()
    }

    #[zbus(property)]
    fn is_status_notifier_host_registered(&self) -> bool {
        self.state
            .read()
            .map(|r| r.is_host_registered())
            .unwrap_or(true)
    }

    #[zbus(property)]
    fn protocol_version(&self) -> i32 {
        0
    }

    #[zbus(signal)]
    async fn status_notifier_item_registered(
        ctxt: &zbus::object_server::SignalContext<'_>,
        service: &str,
    ) -> zbus::Result<()>;

    #[zbus(signal)]
    async fn status_notifier_item_unregistered(
        ctxt: &zbus::object_server::SignalContext<'_>,
        service: &str,
    ) -> zbus::Result<()>;

    #[zbus(signal)]
    async fn status_notifier_host_registered(
        ctxt: &zbus::object_server::SignalContext<'_>,
    ) -> zbus::Result<()>;
}

/// Sanitizes an arbitrary SNI ID / bus name into a safe filename stem (preventing path traversal).
pub fn sanitize_tray_id(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len().min(96));
    for ch in raw.chars() {
        if out.len() >= 96 {
            break;
        }
        if ch.is_ascii_alphanumeric() || matches!(ch, '.' | '_' | '-') {
            out.push(ch);
        } else {
            out.push('_');
        }
    }
    let trimmed = out.trim_matches(|c| matches!(c, '.' | '_' | '-'));
    if trimmed.is_empty() {
        "tray_item".to_string()
    } else {
        trimmed.to_string()
    }
}

/// Converts ARGB32 network byte order (big-endian `[A, R, G, B]`) into RGBA8 `[R, G, B, A]`.
pub fn argb32_to_rgba8(width: i32, height: i32, argb: &[u8]) -> Option<(u32, u32, Vec<u8>)> {
    if width <= 0 || height <= 0 || width > 512 || height > 512 {
        return None;
    }
    let w = width as usize;
    let h = height as usize;
    let expected = w.checked_mul(h)?.checked_mul(4)?;
    if argb.len() < expected {
        return None;
    }
    let mut rgba = Vec::with_capacity(expected);
    for px in argb[..expected].chunks_exact(4) {
        let a = px[0];
        let r = px[1];
        let g = px[2];
        let b = px[3];
        rgba.extend_from_slice(&[r, g, b, a]);
    }
    Some((width as u32, height as u32, rgba))
}

/// Encodes raw RGBA8 pixel buffer into a valid PNG byte vector.
pub fn encode_rgba8_png(width: u32, height: u32, rgba: &[u8]) -> Result<Vec<u8>, String> {
    let expected = (width as usize)
        .checked_mul(height as usize)
        .and_then(|n| n.checked_mul(4))
        .ok_or_else(|| "PNG dimensions overflow".to_string())?;
    if width == 0 || height == 0 || rgba.len() < expected {
        return Err("Invalid RGBA8 buffer dimensions".to_string());
    }
    let mut out = Vec::new();
    {
        let mut encoder = png::Encoder::new(&mut out, width, height);
        encoder.set_color(png::ColorType::Rgba);
        encoder.set_depth(png::BitDepth::Eight);
        let mut writer = encoder.write_header().map_err(|e| e.to_string())?;
        writer.write_image_data(&rgba[..expected]).map_err(|e| e.to_string())?;
    }
    Ok(out)
}

/// Resolves `$XDG_RUNTIME_DIR/zenith-tray-icons` (with safe per-UID fallback).
pub fn resolve_tray_icon_dir() -> PathBuf {
    if let Ok(xdg) = std::env::var("XDG_RUNTIME_DIR") {
        let trimmed = xdg.trim();
        if !trimmed.is_empty() {
            return PathBuf::from(trimmed).join("zenith-tray-icons");
        }
    }
    let uid = zenith_core::current_uid();
    let run_user = PathBuf::from(format!("/run/user/{}", uid));
    if run_user.is_dir() {
        run_user.join("zenith-tray-icons")
    } else {
        PathBuf::from(format!("/tmp/zenith-tray-icons-{}", uid))
    }
}

/// Selects the best `IconPixmap` frame, converts ARGB32 -> RGBA8, ensures `dir` has `0700`
/// permissions, atomically writes `<dir>/<sanitized_id>.png`, and returns its absolute path.
pub fn save_icon_pixmap_png(
    dir: &Path,
    raw_id: &str,
    pixmaps: &[(i32, i32, Vec<u8>)],
) -> Option<PathBuf> {
    let best = pixmaps
        .iter()
        .filter(|(w, h, data)| {
            *w > 0
                && *h > 0
                && *w <= 512
                && *h <= 512
                && (*w as usize)
                    .checked_mul(*h as usize)
                    .and_then(|n| n.checked_mul(4))
                    .is_some_and(|exp| data.len() >= exp)
        })
        .max_by_key(|(w, h, _)| {
            let side = (*w).max(*h);
            // Prefer crisp icons up to 64px, otherwise pick smallest valid above 64px
            if side <= 64 {
                10_000 + side
            } else {
                10_000 - side
            }
        })?;

    let (w, h, rgba) = argb32_to_rgba8(best.0, best.1, &best.2)?;
    let png_bytes = encode_rgba8_png(w, h, &rgba).ok()?;

    let mut builder = std::fs::DirBuilder::new();
    builder.recursive(true).mode(0o700);
    builder.create(dir).ok()?;
    let _ = std::fs::set_permissions(dir, std::fs::Permissions::from_mode(0o700));

    let sanitized = sanitize_tray_id(raw_id);
    let final_path = dir.join(format!("{}.png", sanitized));
    let tmp_path = dir.join(format!(".{}.tmp.{}", sanitized, std::process::id()));

    {
        use std::io::Write;
        let mut f = std::fs::OpenOptions::new()
            .write(true)
            .create(true)
            .truncate(true)
            .mode(0o600)
            .open(&tmp_path)
            .ok()?;
        if f.write_all(&png_bytes).is_err() {
            let _ = std::fs::remove_file(&tmp_path);
            return None;
        }
        let _ = f.sync_all();
    }

    if std::fs::rename(&tmp_path, &final_path).is_err() {
        let _ = std::fs::remove_file(&tmp_path);
        return None;
    }
    std::fs::canonicalize(&final_path).ok().or(Some(final_path))
}

/// Pure `ItemIsMenu`-aware primary click router:
/// calls `context_menu` directly when `item_is_menu == true`, otherwise tries `activate` and falls back to `context_menu` on error.
pub fn dispatch_primary_click<FAct, FCtx, E>(
    item_is_menu: bool,
    activate_fn: FAct,
    context_menu_fn: FCtx,
) -> Result<(), E>
where
    FAct: FnOnce() -> Result<(), E>,
    FCtx: FnOnce() -> Result<(), E>,
{
    if item_is_menu {
        context_menu_fn()
    } else {
        activate_fn().or_else(|_| context_menu_fn())
    }
}

struct TrayCache {
    items: Vec<TrayItem>,
    last_query: Instant,
}

static TRAY_CACHE: OnceLock<Arc<Mutex<TrayCache>>> = OnceLock::new();
static IS_UPDATING: AtomicBool = AtomicBool::new(false);
static DAEMON_STARTED: AtomicBool = AtomicBool::new(false);
static OWNS_WATCHER: AtomicBool = AtomicBool::new(false);
static EMBEDDED_WATCHER: OnceLock<Arc<RwLock<StatusNotifierWatcherState>>> = OnceLock::new();
static CHANGE_LISTENER: OnceLock<Arc<dyn Fn() + Send + Sync>> = OnceLock::new();

enum TrayCommand {
    Refresh(Arc<Mutex<TrayCache>>),
    Activate(String, i32, i32),
    ContextMenu(String, i32, i32),
    SecondaryActivate(String, i32, i32),
    Scroll(String, i32, String),
}

pub struct TrayService;

impl TrayService {
    fn cache() -> &'static Arc<Mutex<TrayCache>> {
        TRAY_CACHE.get_or_init(|| {
            Arc::new(Mutex::new(TrayCache {
                items: Vec::new(),
                last_query: Instant::now() - Duration::from_secs(10),
            }))
        })
    }

    fn embedded_state() -> &'static Arc<RwLock<StatusNotifierWatcherState>> {
        EMBEDDED_WATCHER.get_or_init(|| Arc::new(RwLock::new(StatusNotifierWatcherState::new(true))))
    }

    /// Registers a listener invoked whenever tray items register, unregister, or refresh.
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

    /// Triggers an immediate asynchronous tray list refresh on the background worker.
    pub fn trigger_refresh() {
        let cache_arc = Self::cache().clone();
        if !IS_UPDATING.swap(true, Ordering::SeqCst) {
            let _ = Self::get_tray_worker().try_send(TrayCommand::Refresh(cache_arc));
        }
    }

    /// Starts the standalone SNI watcher / host background thread (idempotent).
    /// - When `org.kde.StatusNotifierWatcher` has no owner on the session D-Bus, exports
    ///   Zenith's own `StatusNotifierWatcher` and monitors `NameOwnerChanged` to evict dead clients.
    /// - When an external watcher is already active, registers `StatusNotifierHost` on it and
    ///   subscribes to `StatusNotifierItemRegistered` / `StatusNotifierItemUnregistered`.
    pub fn start_daemon() {
        if DAEMON_STARTED.swap(true, Ordering::SeqCst) {
            return;
        }
        let watcher_state = Self::embedded_state().clone();
        let _ = std::thread::Builder::new()
            .name("zenith-tray-watcher".into())
            .spawn(move || {
                let mut backoff = Duration::from_secs(3);
                loop {
                    Self::run_watcher_or_host_session(&watcher_state);
                    OWNS_WATCHER.store(false, Ordering::SeqCst);
                    std::thread::sleep(backoff);
                    backoff = (backoff * 2).min(Duration::from_secs(30));
                }
            });
    }

    fn build_blocking_session() -> zbus::Result<zbus::blocking::Connection> {
        if let Ok(conn) = zbus::blocking::Connection::session() {
            return Ok(conn);
        }
        if let Some(addr) = resolve_bus_address() {
            let path = addr.strip_prefix("unix:path=").unwrap_or(&addr);
            if let Ok(conn) = zbus::blocking::connection::Builder::address(path)?.build() {
                return Ok(conn);
            }
        }
        zbus::blocking::Connection::session()
    }

    fn run_watcher_or_host_session(state: &Arc<RwLock<StatusNotifierWatcherState>>) {
        let Ok(conn) = Self::build_blocking_session() else {
            return;
        };
        let Ok(dbus_proxy) = zbus::blocking::fdo::DBusProxy::new(&conn) else {
            return;
        };

        let host_name = format!("org.kde.StatusNotifierHost-{}", std::process::id());
        if let Ok(well_known_host) = zbus::names::WellKnownName::try_from(host_name.as_str()) {
            let _ = conn.request_name(well_known_host);
        }

        let watcher_bus_name: zbus::names::BusName<'_> =
            zbus::names::BusName::try_from("org.kde.StatusNotifierWatcher").unwrap();
        let external_owner = dbus_proxy.name_has_owner(watcher_bus_name).unwrap_or(false);

        if !external_owner {
            let server = EmbeddedWatcherServer { state: state.clone() };
            let served = conn
                .object_server()
                .at("/StatusNotifierWatcher", server)
                .is_ok();
            let claimed = served
                && conn
                    .request_name_with_flags(
                        "org.kde.StatusNotifierWatcher",
                        zbus::fdo::RequestNameFlags::DoNotQueue.into(),
                    )
                    .is_ok_and(|reply| {
                        matches!(
                            reply,
                            zbus::fdo::RequestNameReply::PrimaryOwner
                                | zbus::fdo::RequestNameReply::AlreadyOwner
                        )
                    });

            if claimed {
                OWNS_WATCHER.store(true, Ordering::SeqCst);
                tracing::info!("Registered standalone D-Bus 'org.kde.StatusNotifierWatcher' in Zenith");
                Self::trigger_refresh();

                if let Ok(signals) = dbus_proxy.receive_name_owner_changed() {
                    for sig in signals {
                        if let Ok(args) = sig.args() {
                            let name = args.name.as_str();
                            let old_owner = args.old_owner.as_deref().unwrap_or("");
                            let new_owner = args.new_owner.as_deref().unwrap_or("");
                            let removed = state
                                .write()
                                .map(|mut w| w.handle_name_owner_changed(name, old_owner, new_owner))
                                .unwrap_or_default();
                            if !removed.is_empty() {
                                for item in &removed {
                                    let _ = conn.emit_signal(
                                        Option::<zbus::names::BusName>::None,
                                        "/StatusNotifierWatcher",
                                        "org.kde.StatusNotifierWatcher",
                                        "StatusNotifierItemUnregistered",
                                        &(item.as_str(),),
                                    );
                                }
                                Self::trigger_refresh();
                            }
                        }
                    }
                }
                return;
            }
        }

        // External watcher owns `org.kde.StatusNotifierWatcher`: register as Host and listen to its signals.
        OWNS_WATCHER.store(false, Ordering::SeqCst);
        if let Ok(watcher) = StatusNotifierWatcherProxyBlocking::new(&conn) {
            let _ = watcher.register_status_notifier_host(&host_name);
            tracing::info!("Attached StatusNotifierHost '{}' to external StatusNotifierWatcher", host_name);
            Self::trigger_refresh();
        }

        if let Ok(rule_watcher) = zbus::MatchRule::builder()
            .msg_type(zbus::message::Type::Signal)
            .interface("org.kde.StatusNotifierWatcher")
            .map(|b| b.build())
        {
            let _ = dbus_proxy.add_match_rule(rule_watcher);
        }
        if let Ok(rule_owner) = zbus::MatchRule::builder()
            .msg_type(zbus::message::Type::Signal)
            .interface("org.freedesktop.DBus")
            .and_then(|b| b.member("NameOwnerChanged"))
            .map(|b| b.build())
        {
            let _ = dbus_proxy.add_match_rule(rule_owner);
        }

        for msg in zbus::blocking::MessageIterator::from(&conn) {
            let Ok(msg) = msg else { break };
            let hdr = msg.header();
            let iface = hdr.interface().map(|i| i.as_str()).unwrap_or("");
            let member = hdr.member().map(|m| m.as_str()).unwrap_or("");

            if iface == "org.kde.StatusNotifierWatcher"
                && matches!(member, "StatusNotifierItemRegistered" | "StatusNotifierItemUnregistered")
            {
                Self::trigger_refresh();
            } else if iface == "org.freedesktop.DBus" && member == "NameOwnerChanged" {
                if let Ok((name, _old_owner, new_owner)) = msg.body().deserialize::<(&str, &str, &str)>() {
                    if name == "org.kde.StatusNotifierWatcher" && new_owner.is_empty() {
                        // External watcher exited — promote Zenith to standalone watcher immediately!
                        break;
                    }
                }
            }
        }
    }

    /// Retrieve list of registered StatusNotifierItem tray icons with non-blocking cache.
    pub fn list() -> Vec<TrayItem> {
        let cache_arc = Self::cache();
        let mut guard = cache_arc.lock().unwrap_or_else(std::sync::PoisonError::into_inner);

        // Asynchronously refresh items if stale (> 3s)
        if guard.last_query.elapsed() >= Duration::from_millis(3000) {
            guard.last_query = Instant::now();
            if !IS_UPDATING.swap(true, Ordering::SeqCst) {
                let _ = Self::get_tray_worker().try_send(TrayCommand::Refresh(cache_arc.clone()));
            }
        }

        guard.items.clone()
    }

    /// Asynchronously retrieve list of registered StatusNotifierItem tray icons.
    pub async fn list_async() -> Vec<TrayItem> {
        Self::start_daemon();
        let Ok(conn) = session_connection().await else {
            return Vec::new();
        };

        let services = if OWNS_WATCHER.load(Ordering::Acquire) {
            Self::embedded_state()
                .read()
                .map(|r| r.registered_items())
                .unwrap_or_default()
        } else {
            match StatusNotifierWatcherProxy::new(&conn).await {
                Ok(watcher) => watcher.registered_status_notifier_items().await.unwrap_or_default(),
                Err(_) => Vec::new(),
            }
        };

        let mut fresh = Vec::new();
        for service in services {
            if let Ok(item) = inspect_item_async(&conn, &service).await {
                fresh.push(item);
            }
        }
        fresh
    }

    /// Build a typed `StatusNotifierItemProxy` for a given service and path.
    pub async fn item_proxy<'a>(
        conn: &'a zbus::Connection,
        service_path: &str,
    ) -> zbus::Result<StatusNotifierItemProxy<'a>> {
        let (dest, path) = parse_service_path(service_path);
        let dest_owned = zbus::names::BusName::try_from(dest.to_string())?;
        let path_owned = zbus::zvariant::ObjectPath::try_from(path)?;
        StatusNotifierItemProxy::builder(conn)
            .destination(dest_owned)?
            .path(path_owned)?
            .build()
            .await
    }

    /// Dispatch primary activation click respecting `ItemIsMenu`
    /// (`ContextMenu(x, y)` when `ItemIsMenu == true`, or as fallback if `Activate(x, y)` fails).
    pub async fn activate_async(service: &str, x: i32, y: i32) -> zbus::Result<()> {
        let conn = session_connection().await?;
        let proxy = Self::item_proxy(&conn, service).await?;
        let cached_is_menu = Self::cache()
            .lock()
            .ok()
            .and_then(|g| g.items.iter().find(|i| i.service == service).map(|i| i.item_is_menu));
        let item_is_menu = match proxy.item_is_menu().await {
            Ok(v) => v,
            Err(_) => cached_is_menu.unwrap_or(false),
        };
        if item_is_menu {
            proxy.context_menu(x, y).await
        } else {
            match proxy.activate(x, y).await {
                Ok(()) => Ok(()),
                Err(_) => proxy.context_menu(x, y).await,
            }
        }
    }

    /// Dispatch context menu click (ContextMenu(x, y)) asynchronously.
    pub async fn context_menu_async(service: &str, x: i32, y: i32) -> zbus::Result<()> {
        let conn = session_connection().await?;
        let proxy = Self::item_proxy(&conn, service).await?;
        proxy.context_menu(x, y).await
    }

    /// Dispatch secondary activation click (SecondaryActivate(x, y)) asynchronously.
    pub async fn secondary_activate_async(service: &str, x: i32, y: i32) -> zbus::Result<()> {
        let conn = session_connection().await?;
        let proxy = Self::item_proxy(&conn, service).await?;
        proxy.secondary_activate(x, y).await
    }

    /// Dispatch scroll event asynchronously.
    pub async fn scroll_async(service: &str, delta: i32, orientation: &str) -> zbus::Result<()> {
        let conn = session_connection().await?;
        let proxy = Self::item_proxy(&conn, service).await?;
        proxy.scroll(delta, orientation).await
    }

    /// Dispatch primary activation click (`ItemIsMenu`-aware).
    pub fn activate(service: &str) {
        let _ = Self::get_tray_worker().try_send(TrayCommand::Activate(service.to_string(), 0, 0));
    }

    /// Dispatch context menu click (ContextMenu(x, y)).
    pub fn context_menu(service: &str) {
        let _ = Self::get_tray_worker().try_send(TrayCommand::ContextMenu(service.to_string(), 0, 0));
    }

    /// Dispatch secondary activation click (SecondaryActivate(x, y)).
    pub fn secondary_activate(service: &str) {
        let _ = Self::get_tray_worker().try_send(TrayCommand::SecondaryActivate(service.to_string(), 0, 0));
    }

    fn get_tray_worker() -> &'static std::sync::mpsc::SyncSender<TrayCommand> {
        static WORKER: std::sync::OnceLock<std::sync::mpsc::SyncSender<TrayCommand>> = std::sync::OnceLock::new();
        WORKER.get_or_init(|| {
            let (tx, rx) = std::sync::mpsc::sync_channel::<TrayCommand>(64);
            std::thread::Builder::new()
                .name("zenith-tray-worker".into())
                .spawn(move || {
                    let mut pending_cmd: Option<TrayCommand> = None;
                    loop {
                        let cmd = match pending_cmd.take() {
                            Some(c) => c,
                            None => match rx.recv() {
                                Ok(c) => c,
                                Err(_) => break,
                            },
                        };
                        match cmd {
                            TrayCommand::Refresh(c_arc) => {
                                let fresh = zbus::block_on(Self::list_async());
                                let changed = if let Ok(mut g) = c_arc.lock() {
                                    let diff = g.items.len() != fresh.len()
                                        || g.items
                                            .iter()
                                            .zip(fresh.iter())
                                            .any(|(a, b)| a.service != b.service || a.icon != b.icon || a.title != b.title);
                                    g.items = fresh;
                                    g.last_query = Instant::now();
                                    diff
                                } else {
                                    false
                                };
                                IS_UPDATING.store(false, Ordering::SeqCst);
                                if changed {
                                    Self::notify_change();
                                }
                            }
                            TrayCommand::Activate(service, x, y) => {
                                let _ = zbus::block_on(Self::activate_async(&service, x, y));
                            }
                            TrayCommand::ContextMenu(service, x, y) => {
                                let _ = zbus::block_on(Self::context_menu_async(&service, x, y));
                            }
                            TrayCommand::SecondaryActivate(service, x, y) => {
                                let _ = zbus::block_on(Self::secondary_activate_async(&service, x, y));
                            }
                            TrayCommand::Scroll(service, mut delta, orientation) => {
                                loop {
                                    match rx.try_recv() {
                                        Ok(TrayCommand::Scroll(s, d, o)) => {
                                            if s == service && o == orientation {
                                                delta += d;
                                            } else {
                                                let _ = zbus::block_on(Self::scroll_async(&service, delta, &orientation));
                                                let _ = zbus::block_on(Self::scroll_async(&s, d, &o));
                                                delta = 0;
                                                break;
                                            }
                                        }
                                        Ok(other) => {
                                            pending_cmd = Some(other);
                                            break;
                                        }
                                        Err(_) => break,
                                    }
                                }
                                if delta != 0 {
                                    let _ = zbus::block_on(Self::scroll_async(&service, delta, &orientation));
                                }
                            }
                        }
                    }
                })
                .expect("Failed to spawn zenith tray worker");
            tx
        })
    }

    /// Dispatch scroll event with channel coalescing.
    pub fn scroll(service: &str, delta: i32, orientation: &str) {
        let _ = Self::get_tray_worker().try_send(TrayCommand::Scroll(service.to_string(), delta, orientation.to_string()));
    }

    /// Dispatch primary activation click (Activate(x, y)) synchronously.
    pub fn activate_blocking(service: &str, x: i32, y: i32) -> zbus::Result<()> {
        zbus::block_on(Self::activate_async(service, x, y))
    }

    /// Dispatch context menu click (ContextMenu(x, y)) synchronously.
    pub fn context_menu_blocking(service: &str, x: i32, y: i32) -> zbus::Result<()> {
        zbus::block_on(Self::context_menu_async(service, x, y))
    }
}

pub fn parse_service_path(service_path: &str) -> (&str, String) {
    if let Some((s, p)) = service_path.split_once('/') {
        let path = if p.starts_with('/') {
            p.to_string()
        } else {
            format!("/{}", p)
        };
        (s, path)
    } else {
        (service_path, "/StatusNotifierItem".to_string())
    }
}

pub fn resolve_bus_address() -> Option<String> {
    if let Ok(addr) = std::env::var("DBUS_SESSION_BUS_ADDRESS") {
        if !addr.is_empty() && addr != "disabled" {
            return Some(addr);
        }
    }
    let uid = zenith_core::current_uid();
    let candidate = format!("/run/user/{}/bus", uid);
    if std::path::Path::new(&candidate).exists() {
        return Some(format!("unix:path={}", candidate));
    }
    None
}

static SHARED_CONN: Mutex<Option<zbus::Connection>> = Mutex::new(None);

/// Helper to obtain an async session connection with graceful fallback to standard runtime bus socket.
pub async fn session_connection() -> zbus::Result<zbus::Connection> {
    if let Ok(guard) = SHARED_CONN.lock() {
        if let Some(ref conn) = *guard {
            return Ok(conn.clone());
        }
    }

    let conn = if let Ok(conn) = zbus::Connection::session().await {
        conn
    } else if let Some(addr) = resolve_bus_address() {
        let path = addr.strip_prefix("unix:path=").unwrap_or(&addr);
        if let Ok(conn) = zbus::connection::Builder::address(path)?.build().await {
            conn
        } else {
            zbus::Connection::session().await?
        }
    } else {
        zbus::Connection::session().await?
    };

    if let Ok(mut guard) = SHARED_CONN.lock() {
        *guard = Some(conn.clone());
    }

    Ok(conn)
}

pub async fn query_registered_items_async() -> zbus::Result<Vec<String>> {
    if OWNS_WATCHER.load(Ordering::Acquire) {
        return Ok(TrayService::embedded_state()
            .read()
            .map(|r| r.registered_items())
            .unwrap_or_default());
    }
    let conn = session_connection().await?;
    let watcher = StatusNotifierWatcherProxy::new(&conn).await?;
    watcher.registered_status_notifier_items().await
}

pub fn query_registered_items() -> Result<Vec<String>, Box<dyn std::error::Error>> {
    let items = zbus::block_on(query_registered_items_async())?;
    Ok(items)
}

fn resolve_icon_from_theme_or_path(icon_name: &str, icon_theme_path: &str) -> Option<PathBuf> {
    let trimmed = icon_name.trim();
    if trimmed.is_empty() {
        return None;
    }
    let direct = Path::new(trimmed);
    if direct.is_absolute() && direct.is_file() {
        return Some(direct.to_path_buf());
    }
    let theme_dir = icon_theme_path.trim();
    if !theme_dir.is_empty() {
        let base = Path::new(theme_dir);
        for ext in ["", ".png", ".svg"] {
            let candidate = base.join(format!("{}{}", trimmed, ext));
            if candidate.is_file() {
                return Some(candidate);
            }
        }
    }
    crate::XdgIconResolver::resolve(trimmed, 22)
}

pub async fn inspect_item_async(conn: &zbus::Connection, service_path: &str) -> zbus::Result<TrayItem> {
    let (service, path) = parse_service_path(service_path);
    let dest_owned = zbus::names::BusName::try_from(service.to_string())?;
    let path_owned = zbus::zvariant::ObjectPath::try_from(path)?;
    let proxy = StatusNotifierItemProxy::builder(conn)
        .destination(dest_owned)?
        .path(path_owned)?
        .build()
        .await?;

    let raw_id = proxy.id().await.unwrap_or_default();
    let title = proxy.title().await.unwrap_or_default();
    let icon_name = proxy.icon_name().await.unwrap_or_default();
    let icon_theme_path = proxy.icon_theme_path().await.unwrap_or_default();
    let item_is_menu = proxy.item_is_menu().await.unwrap_or(false);

    let effective_id = if raw_id.is_empty() { service.to_string() } else { raw_id };
    let effective_title = if title.is_empty() { effective_id.clone() } else { title };

    let resolved_theme_icon = resolve_icon_from_theme_or_path(&icon_name, &icon_theme_path);
    let icon = if let Some(resolved_path) = resolved_theme_icon {
        resolved_path.to_string_lossy().into_owned()
    } else if let Ok(pixmaps) = proxy.icon_pixmap().await {
        if let Some(png_path) = save_icon_pixmap_png(&resolve_tray_icon_dir(), &effective_id, &pixmaps) {
            png_path.to_string_lossy().into_owned()
        } else if !icon_name.is_empty() {
            icon_name.clone()
        } else {
            "󰀻".to_string()
        }
    } else if !icon_name.is_empty() {
        icon_name.clone()
    } else {
        "󰀻".to_string()
    };

    Ok(TrayItem {
        id: effective_id,
        title: effective_title,
        icon,
        icon_name: if icon_name.is_empty() { "󰀻".to_string() } else { icon_name },
        item_is_menu,
        service: service_path.to_string(),
    })
}

pub fn inspect_item(service_path: &str) -> Result<TrayItem, Box<dyn std::error::Error>> {
    let item = zbus::block_on(async {
        let conn = session_connection().await?;
        inspect_item_async(&conn, service_path).await
    })?;
    Ok(item)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_tray_cache_snapshot_retention() {
        let cache = TrayService::cache();
        let fixture = TrayItem {
            id: "sni-fixture-app".to_string(),
            title: "Fixture Tray App".to_string(),
            icon: "network-wireless".to_string(),
            icon_name: "network-wireless".to_string(),
            item_is_menu: false,
            service: "org.kde.StatusNotifierItem-9999-1/StatusNotifierItem".to_string(),
        };
        let prev = {
            let mut guard = cache.lock().unwrap();
            let prev_items = guard.items.clone();
            guard.items = vec![fixture.clone()];
            guard.last_query = Instant::now();
            prev_items
        };

        let listed = TrayService::list();
        assert_eq!(listed.len(), 1);
        assert_eq!(listed[0].id, fixture.id);
        assert_eq!(listed[0].title, fixture.title);
        assert_eq!(listed[0].icon_name, fixture.icon_name);

        {
            let mut guard = cache.lock().unwrap();
            guard.items = prev;
        }
    }

    #[test]
    fn test_parse_service_path() {
        let (dest, path) = parse_service_path("org.kde.StatusNotifierItem-1234-1");
        assert_eq!(dest, "org.kde.StatusNotifierItem-1234-1");
        assert_eq!(path, "/StatusNotifierItem");

        let (dest, path) = parse_service_path(":1.54/org/ayatana/NotificationItem/test");
        assert_eq!(dest, ":1.54");
        assert_eq!(path, "/org/ayatana/NotificationItem/test");
    }

    #[test]
    fn test_resolve_bus_address() {
        let _ = resolve_bus_address();
    }

    #[test]
    fn test_tray_command_coalesce_channel() {
        let (tx, rx) = std::sync::mpsc::sync_channel::<TrayCommand>(16);
        let _ = tx.send(TrayCommand::Scroll("svc".into(), 1, "vertical".into()));
        let _ = tx.send(TrayCommand::Scroll("svc".into(), 2, "vertical".into()));
        let _ = tx.send(TrayCommand::Activate("svc".into(), 10, 20));

        let mut pending_cmd: Option<TrayCommand> = None;
        let mut executed = Vec::new();

        let cmd = pending_cmd.take().or_else(|| rx.try_recv().ok()).unwrap();
        if let TrayCommand::Scroll(svc, mut delta, ori) = cmd {
            loop {
                match rx.try_recv() {
                    Ok(TrayCommand::Scroll(s, d, o)) if s == svc && o == ori => {
                        delta += d;
                    }
                    Ok(other) => {
                        pending_cmd = Some(other);
                        break;
                    }
                    Err(_) => break,
                }
            }
            executed.push(format!("scroll:{}:{}", svc, delta));
        }

        assert_eq!(executed, vec!["scroll:svc:3"]);
        assert!(matches!(pending_cmd, Some(TrayCommand::Activate(..))));
    }

    #[test]
    fn test_sanitize_tray_id_blocks_path_traversal() {
        assert_eq!(sanitize_tray_id("../../etc/passwd"), "etc_passwd");
        assert_eq!(sanitize_tray_id(":1.84/org/ayatana/app"), "1.84_org_ayatana_app");
        assert_eq!(sanitize_tray_id("...___---"), "tray_item");
        assert_eq!(sanitize_tray_id("nm-applet_01.icon"), "nm-applet_01.icon");
    }

    #[test]
    fn test_argb32_network_order_to_rgba8_png_and_0700_dir() {
        // 2x1 pixels in ARGB32 big-endian:
        // Pixel 0: A=0x80, R=0x11, G=0x22, B=0x33 -> RGBA [0x11, 0x22, 0x33, 0x80]
        // Pixel 1: A=0xFF, R=0xAA, G=0xBB, B=0xCC -> RGBA [0xAA, 0xBB, 0xCC, 0xFF]
        let argb = vec![0x80, 0x11, 0x22, 0x33, 0xFF, 0xAA, 0xBB, 0xCC];
        let (w, h, rgba) = argb32_to_rgba8(2, 1, &argb).expect("valid 2x1 ARGB32");
        assert_eq!((w, h), (2, 1));
        assert_eq!(rgba, vec![0x11, 0x22, 0x33, 0x80, 0xAA, 0xBB, 0xCC, 0xFF]);

        let tmp_root = std::env::temp_dir().join(format!("zenith_tray_test_{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&tmp_root);
        let pixmaps = vec![(2, 1, argb)];
        let saved = save_icon_pixmap_png(&tmp_root, "../discord/tray:1", &pixmaps)
            .expect("must save valid PNG");
        assert!(saved.is_absolute());
        assert!(saved.ends_with("discord_tray_1.png"));

        // Verify directory permissions are strictly 0700
        let mode = std::fs::metadata(&tmp_root).unwrap().permissions().mode() & 0o777;
        assert_eq!(mode, 0o700, "zenith-tray-icons directory must enforce 0700 permissions");

        // Decode saved PNG with `png::Decoder` to verify valid RGBA8 pixels
        let decoder = png::Decoder::new(std::io::BufReader::new(std::fs::File::open(&saved).unwrap()));
        let mut reader = decoder.read_info().unwrap();
        let mut decoded = vec![0u8; reader.output_buffer_size().unwrap()];
        let info = reader.next_frame(&mut decoded).unwrap();
        assert_eq!((info.width, info.height), (2, 1));
        assert_eq!(info.color_type, png::ColorType::Rgba);
        assert_eq!(&decoded[..info.buffer_size()], &[0x11, 0x22, 0x33, 0x80, 0xAA, 0xBB, 0xCC, 0xFF]);

        let _ = std::fs::remove_dir_all(&tmp_root);
    }

    #[test]
    fn test_watcher_state_registration_and_name_owner_changed_cleanup() {
        let mut watcher = StatusNotifierWatcherState::new(true);
        assert_eq!(watcher.protocol_version(), 0);
        assert!(watcher.is_host_registered());
        assert!(watcher.registered_items().is_empty());

        // 1. Object-path registration uses sender unique bus name
        let item1 = watcher
            .register_item("/org/ayatana/NotificationItem/nm_applet", Some(":1.42"))
            .expect("register path item");
        assert_eq!(item1, ":1.42/org/ayatana/NotificationItem/nm_applet");
        // Duplicate registration returns None
        assert!(watcher.register_item("/org/ayatana/NotificationItem/nm_applet", Some(":1.42")).is_none());

        // 2. Well-known service name registration keeps both bus name and unique sender
        let item2 = watcher
            .register_item("org.kde.StatusNotifierItem-900-1", Some(":1.99"))
            .expect("register bus item");
        assert_eq!(item2, "org.kde.StatusNotifierItem-900-1/StatusNotifierItem");
        assert_eq!(watcher.registered_items().len(), 2);

        // 3. Process `:1.99` crashes -> NameOwnerChanged removes item2
        let removed = watcher.handle_name_owner_changed(":1.99", ":1.99", "");
        assert_eq!(removed, vec![item2]);
        assert_eq!(watcher.registered_items(), vec![item1.clone()]);

        // 4. Process `:1.42` exits -> NameOwnerChanged removes item1
        let removed2 = watcher.handle_name_owner_changed(":1.42", ":1.42", "");
        assert_eq!(removed2, vec![item1]);
        assert!(watcher.registered_items().is_empty());
    }

    #[test]
    fn test_item_is_menu_and_activate_fallback_routing() {
        let log = std::cell::RefCell::new(Vec::new());

        // 1. ItemIsMenu == true -> calls ContextMenu directly without Activate
        dispatch_primary_click(
            true,
            || -> Result<(), &'static str> {
                log.borrow_mut().push("activate");
                Ok(())
            },
            || {
                log.borrow_mut().push("context_menu");
                Ok(())
            },
        )
        .unwrap();
        assert_eq!(*log.borrow(), vec!["context_menu"]);

        // 2. ItemIsMenu == false and Activate succeeds -> calls Activate only
        log.borrow_mut().clear();
        dispatch_primary_click(
            false,
            || -> Result<(), &'static str> {
                log.borrow_mut().push("activate");
                Ok(())
            },
            || {
                log.borrow_mut().push("context_menu");
                Ok(())
            },
        )
        .unwrap();
        assert_eq!(*log.borrow(), vec!["activate"]);

        // 3. ItemIsMenu == false and Activate fails -> falls back to ContextMenu
        log.borrow_mut().clear();
        dispatch_primary_click(
            false,
            || -> Result<(), &'static str> {
                log.borrow_mut().push("activate_err");
                Err("UnknownMethod")
            },
            || {
                log.borrow_mut().push("context_menu_fallback");
                Ok(())
            },
        )
        .unwrap();
        assert_eq!(*log.borrow(), vec!["activate_err", "context_menu_fallback"]);
    }
}
