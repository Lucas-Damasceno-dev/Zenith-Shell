//! MPRIS2 Media Player controller and metadata query service.
//!
//! Communicates with active media players (`org.mpris.MediaPlayer2.*`) over the
//! user D-Bus session bus, exposing metadata (title, artist, album, status) and
//! transport controls (play-pause, next, previous).

use std::sync::{Arc, OnceLock, RwLock};
use std::time::{Duration, Instant};
use crate::error::MprisError;

/// Contract for MPRIS media player controller.
pub trait MprisController: Send + Sync {
    /// Retrieve snapshot of active media player state.
    fn snapshot(&self) -> Result<MediaSnapshot, MprisError>;

    /// Send playback transport control command ("play-pause", "next", "prev", "stop", etc.).
    fn control(&self, cmd: &str) -> Result<(), MprisError>;
}

/// Snapshot of the current active media player state.
#[derive(Debug, Clone, serde::Serialize, serde::Deserialize, PartialEq, Eq)]
pub struct MediaSnapshot {
    pub is_available: bool,
    pub player_name: String,
    pub status: String, // "Playing", "Paused", "Stopped"
    pub title: String,
    pub artist: String,
    pub album: String,
    pub art_url: String,
    pub length_seconds: u64,
    #[serde(default)]
    pub position_seconds: Option<u64>,
}

impl Default for MediaSnapshot {
    fn default() -> Self {
        Self {
            is_available: false,
            player_name: String::new(),
            status: "Stopped".to_string(),
            // Vazio: cada UI mostra o próprio estado vazio (pt-BR). Um título fixo fazia o ControlCenter
            // e o Dock tratarem "nada tocando" como mídia (`title ~= ""`) e exibir cartão falso.
            title: String::new(),
            artist: "".to_string(),
            album: "".to_string(),
            art_url: "".to_string(),
            length_seconds: 0,
            position_seconds: None,
        }
    }
}

struct CachedState {
    last_query: Instant,
    snapshot: MediaSnapshot,
    active_bus_name: Option<String>,
}

static CACHE: OnceLock<Arc<RwLock<CachedState>>> = OnceLock::new();
static IS_QUERYING: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
static MONITOR_INITIALIZED: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
static MPRIS_LISTENER: OnceLock<Arc<dyn Fn() + Send + Sync>> = OnceLock::new();

/// MPRIS2 Media Controller service.
pub struct MprisService;

impl MprisService {
    /// Register a change listener triggered on active media mutations.
    pub fn set_change_listener<F: Fn() + Send + Sync + 'static>(listener: F) {
        let _ = MPRIS_LISTENER.set(Arc::new(listener));
    }

    fn notify_change() {
        if let Some(cb) = MPRIS_LISTENER.get() {
            cb();
        }
    }

    fn ensure_signal_monitor_spawned() {
        if !MONITOR_INITIALIZED.swap(true, std::sync::atomic::Ordering::SeqCst) {
            std::thread::Builder::new()
                .name("zenith-mpris-monitor".into())
                .spawn(|| {
                    if let Ok(conn) = crate::dbus::get_session_connection() {
                        let _ = conn.call_method(
                            Some("org.freedesktop.DBus"),
                            "/org/freedesktop/DBus",
                            Some("org.freedesktop.DBus"),
                            "AddMatch",
                            &("type='signal',interface='org.freedesktop.DBus.Properties',member='PropertiesChanged',arg0='org.mpris.MediaPlayer2.Player'"),
                        );
                        let _ = conn.call_method(
                            Some("org.freedesktop.DBus"),
                            "/org/freedesktop/DBus",
                            Some("org.freedesktop.DBus"),
                            "AddMatch",
                            &("type='signal',interface='org.freedesktop.DBus',member='NameOwnerChanged',arg0namespace='org.mpris.MediaPlayer2'"),
                        );

                        for msg in zbus::blocking::MessageIterator::from(&conn).flatten() {
                            let header = msg.header();
                            if let Some(member) = header.member() {
                                let member_str = member.as_str();
                                if member_str == "PropertiesChanged" || member_str == "NameOwnerChanged" {
                                    let (fresh_snap, bus_name) = Self::query_active_player();
                                    if let Some(cache_arc) = CACHE.get() {
                                        if let Ok(mut writer) = cache_arc.write() {
                                            writer.snapshot = fresh_snap;
                                            writer.active_bus_name = bus_name;
                                            writer.last_query = Instant::now();
                                        }
                                    }
                                    Self::notify_change();
                                }
                            }
                        }
                    }
                })
                .ok();
        }
    }

    /// Retrieve current media player snapshot, returning MprisError if lock poisoned.
    pub fn try_snapshot() -> Result<MediaSnapshot, MprisError> {
        Self::ensure_signal_monitor_spawned();

        let cache_arc = CACHE.get_or_init(|| {
            Arc::new(RwLock::new(CachedState {
                last_query: Instant::now() - Duration::from_secs(10),
                snapshot: MediaSnapshot::default(),
                active_bus_name: None,
            }))
        });

        let need_initial_query = {
            let r = cache_arc.read().map_err(|e| MprisError::LockPoisoned(e.to_string()))?;
            !r.snapshot.is_available && r.last_query.elapsed() >= Duration::from_secs(10)
        };

        if need_initial_query && !IS_QUERYING.swap(true, std::sync::atomic::Ordering::SeqCst) {
            let c_arc = cache_arc.clone();
            std::thread::spawn(move || {
                let (fresh_snap, bus_name) = Self::query_active_player();
                if let Ok(mut writer) = c_arc.write() {
                    writer.snapshot = fresh_snap;
                    writer.active_bus_name = bus_name;
                    writer.last_query = Instant::now();
                }
                IS_QUERYING.store(false, std::sync::atomic::Ordering::SeqCst);
                Self::notify_change();
            });
        }

        let r = cache_arc.read().map_err(|e| MprisError::LockPoisoned(e.to_string()))?;
        Ok(r.snapshot.clone())
    }

    /// Retrieve current media player snapshot, cached non-blockingly.
    pub fn snapshot() -> MediaSnapshot {
        Self::try_snapshot().unwrap_or_default()
    }

    /// Dispatch media transport control command with rich error diagnostics.
    pub fn try_control(cmd: &str) -> Result<(), MprisError> {
        match cmd.to_ascii_lowercase().as_str() {
            "shuffle" => return Self::with_player(|p| {
                let cur = p.get_property::<bool>("Shuffle")?;
                p.set_property("Shuffle", !cur).map_err(zbus::Error::from)?;
                Ok(())
            }),
            "loop" => return Self::with_player(|p| {
                let cur = p.get_property::<String>("LoopStatus")?;
                p.set_property("LoopStatus", Self::next_loop_status(&cur)).map_err(zbus::Error::from)?;
                Ok(())
            }),
            // Volume do player (MPRIS Volume ±5%); player sem Volume → volume do sistema
            c @ ("volume_up" | "volume_down") => {
                let delta = if c == "volume_up" { 0.05 } else { -0.05 };
                let res = Self::with_player(|p| {
                    let cur = p.get_property::<f64>("Volume")?;
                    p.set_property("Volume", (cur + delta).clamp(0.0, 1.0)).map_err(zbus::Error::from)?;
                    Ok(())
                });
                if res.is_err() {
                    crate::AudioService::adjust_volume(if delta > 0.0 { 5 } else { -5 });
                }
                return Ok(());
            }
            // Seek relativo de 10 s (substitui `playerctl position 10±`)
            c @ ("seek_forward" | "seek_back") => {
                let offset: i64 = if c == "seek_forward" { 10_000_000 } else { -10_000_000 };
                return Self::with_player(|p| {
                    p.call_method("Seek", &(offset,))?;
                    Ok(())
                });
            }
            _ => {}
        }
        let dbus_method = match cmd.to_ascii_lowercase().as_str() {
            "play-pause" | "playpause" | "play_pause" | "toggle" => "PlayPause",
            "next" => "Next",
            "prev" | "previous" => "Previous",
            "stop" => "Stop",
            "play" => "Play",
            "pause" => "Pause",
            _ => return Err(MprisError::UnknownCommand(cmd.to_string())),
        };

        let bus_name = {
            let cache_arc = CACHE.get_or_init(|| {
                Arc::new(RwLock::new(CachedState {
                    last_query: Instant::now() - Duration::from_secs(10),
                    snapshot: MediaSnapshot::default(),
                    active_bus_name: None,
                }))
            });
            let r = match cache_arc.read() {
                Ok(g) => g,
                Err(e) => e.into_inner(),
            };
            r.active_bus_name.clone()
        };

        let target_bus = match bus_name {
            Some(b) => b,
            None => {
                let players = Self::find_mpris_players();
                match players.into_iter().next() {
                    Some(p) => p,
                    None => return Err(MprisError::NoPlayerActive),
                }
            }
        };

        let conn = Self::get_session_connection()
            .ok_or_else(|| MprisError::Dbus(crate::error::DbusError::ServiceUnavailable("D-Bus session bus unavailable".into())))?;

        conn.call_method(
            Some(target_bus.as_str()),
            "/org/mpris/MediaPlayer2",
            Some("org.mpris.MediaPlayer2.Player"),
            dbus_method,
            &(),
        )?;

        // Invalidate cache so next read updates immediately
        if let Some(c) = CACHE.get() {
            if let Ok(mut w) = c.write() {
                w.last_query = Instant::now() - Duration::from_secs(5);
            }
        }

        Ok(())
    }

    /// Próximo `LoopStatus` no ciclo None → Track → Playlist → None.
    pub fn next_loop_status(cur: &str) -> &'static str {
        match cur {
            "None" => "Track",
            "Track" => "Playlist",
            _ => "None",
        }
    }

    /// Roda `f` contra o proxy `Player` do player ativo e invalida o cache.
    fn with_player<F>(f: F) -> Result<(), MprisError>
    where
        F: FnOnce(&zbus::blocking::Proxy) -> Result<(), MprisError>,
    {
        let bus = CACHE
            .get()
            .and_then(|c| c.read().ok().and_then(|r| r.active_bus_name.clone()))
            .or_else(|| Self::find_mpris_players().into_iter().next())
            .ok_or(MprisError::NoPlayerActive)?;
        let conn = Self::get_session_connection()
            .ok_or_else(|| MprisError::Dbus(crate::error::DbusError::ServiceUnavailable("D-Bus session bus unavailable".into())))?;
        let proxy = zbus::blocking::Proxy::new(&conn, bus, "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player")?;
        f(&proxy)?;
        if let Some(c) = CACHE.get() {
            if let Ok(mut w) = c.write() {
                w.last_query = Instant::now() - Duration::from_secs(5);
            }
        }
        Ok(())
    }

    /// Vai para `seconds` da faixa atual: `SetPosition(trackid)` e, sem `mpris:trackid`,
    /// `Seek` relativo à posição atual (substitui `playerctl position`).
    pub fn set_position(seconds: f64) -> Result<(), MprisError> {
        let target = (seconds.max(0.0) * 1_000_000.0) as i64;
        Self::with_player(|p| {
            let meta: std::collections::HashMap<String, zbus::zvariant::OwnedValue> =
                p.get_property("Metadata").unwrap_or_default();
            if let Some(zbus::zvariant::Value::ObjectPath(track)) = meta.get("mpris:trackid").map(|v| &**v) {
                p.call_method("SetPosition", &(track.clone(), target))?;
            } else {
                let cur = p.get_property::<i64>("Position")?;
                p.call_method("Seek", &(target - cur))?;
            }
            Ok(())
        })
    }

    /// Dispatch media transport control command ("play-pause", "next", "prev").
    pub fn control(cmd: &str) -> std::io::Result<()> {
        Self::try_control(cmd).map_err(|e| std::io::Error::other(e.to_string()))
    }

    #[allow(dead_code)]
    fn resolve_dbus_address_arg() -> Option<String> {
        crate::dbus::resolve_session_bus_address()
    }

    fn get_session_connection() -> Option<std::sync::Arc<zbus::blocking::Connection>> {
        crate::dbus::get_shared_session_connection().ok()
    }

    fn find_mpris_players() -> Vec<String> {
        if let Some(conn) = Self::get_session_connection() {
            if let Ok(dbus_proxy) = zbus::blocking::fdo::DBusProxy::new(&conn) {
                if let Ok(names) = dbus_proxy.list_names() {
                    return names
                        .into_iter()
                        .filter(|n| n.starts_with("org.mpris.MediaPlayer2."))
                        .map(|n| n.to_string())
                        .collect();
                }
            }
        }
        Vec::new()
    }

    fn extract_metadata_from_map(
        map: &std::collections::HashMap<String, zbus::zvariant::OwnedValue>,
    ) -> (String, String, String, String, u64) {
        let mut artist = String::new();
        let mut length_secs = 0;

        let get_str = |key: &str| -> String {
            if let Some(v) = map.get(key) {
                if let zbus::zvariant::Value::Str(s) = &**v {
                    return s.as_str().to_string();
                }
            }
            String::new()
        };

        let title = get_str("xesam:title");
        let album = get_str("xesam:album");
        let art_url = get_str("mpris:artUrl");

        if let Some(v) = map.get("xesam:artist") {
            match &**v {
                zbus::zvariant::Value::Str(s) => {
                    artist = s.as_str().to_string();
                }
                zbus::zvariant::Value::Array(arr) => {
                    let mut parts = Vec::new();
                    for item in arr.iter() {
                        if let zbus::zvariant::Value::Str(s) = item {
                            parts.push(s.as_str().to_string());
                        }
                    }
                    artist = parts.join(", ");
                }
                _ => {}
            }
        }

        if let Some(v) = map.get("mpris:length") {
            match &**v {
                zbus::zvariant::Value::U64(micro) => {
                    length_secs = micro / 1_000_000;
                }
                zbus::zvariant::Value::I64(micro) => {
                    length_secs = (micro.max(&0) / 1_000_000) as u64;
                }
                _ => {}
            }
        }

        (title, artist, album, art_url, length_secs)
    }

    fn query_active_player() -> (MediaSnapshot, Option<String>) {
        let players = Self::find_mpris_players();
        if players.is_empty() {
            return (MediaSnapshot::default(), None);
        }

        let conn = match Self::get_session_connection() {
            Some(c) => c,
            None => return (MediaSnapshot::default(), None),
        };

        let mut first_match = None;
        for player_bus in players {
            let proxy = match zbus::blocking::Proxy::new(
                &conn,
                player_bus.clone(),
                "/org/mpris/MediaPlayer2",
                "org.mpris.MediaPlayer2.Player",
            ) {
                Ok(p) => p,
                Err(_) => continue,
            };

            let status = proxy.get_property::<String>("PlaybackStatus").unwrap_or_else(|_| "Stopped".to_string());
            let metadata: std::collections::HashMap<String, zbus::zvariant::OwnedValue> =
                proxy.get_property("Metadata").unwrap_or_default();

            let (title, artist, album, art_url, length) = Self::extract_metadata_from_map(&metadata);

            let short_name = player_bus
                .trim_start_matches("org.mpris.MediaPlayer2.")
                .split('.')
                .next()
                .unwrap_or("Media")
                .to_string();

            let position_seconds = proxy
                .get_property::<zbus::zvariant::OwnedValue>("Position")
                .ok()
                .and_then(|v| Self::position_from_value_clamped(&v));

            let snapshot = MediaSnapshot {
                is_available: true,
                player_name: short_name,
                status: status.clone(),
                title: if title.is_empty() { "Unknown Title".to_string() } else { title },
                artist,
                album,
                art_url,
                length_seconds: length,
                position_seconds,
            };

            if status == "Playing" {
                return (snapshot, Some(player_bus));
            }
            if first_match.is_none() {
                first_match = Some((snapshot, Some(player_bus)));
            }
        }

        if let Some(m) = first_match {
            return m;
        }

        (MediaSnapshot::default(), None)
    }

    #[allow(dead_code)]
    fn get_player_property(bus: &str, prop: &str) -> Option<String> {
        let conn = Self::get_session_connection()?;
        let proxy = zbus::blocking::Proxy::new(
            &conn,
            bus,
            "/org/mpris/MediaPlayer2",
            "org.mpris.MediaPlayer2.Player",
        ).ok()?;
        proxy.get_property::<String>(prop).ok()
    }

    /// Retrieve current playback position in seconds of the active player on-demand.
    pub fn position_seconds() -> Option<u64> {
        let bus = {
            let cache_arc = CACHE.get()?;
            let r = cache_arc.read().ok()?;
            if !r.snapshot.is_available {
                return None;
            }
            r.active_bus_name.clone()
        };

        let target_bus = match bus {
            Some(b) => b,
            None => {
                let players = Self::find_mpris_players();
                players.into_iter().next()?
            }
        };

        Self::query_player_position(&target_bus)
    }

    /// Convert MPRIS Position in microseconds to seconds, clamping negative values to `0`.
    pub fn position_micros_to_seconds(micros: i64) -> u64 {
        (micros.max(0) as u64) / 1_000_000
    }

    fn position_from_value_clamped(val: &zbus::zvariant::Value) -> Option<u64> {
        match val {
            zbus::zvariant::Value::I64(micros) => Some(Self::position_micros_to_seconds(*micros)),
            zbus::zvariant::Value::U64(micros) => Some(*micros / 1_000_000),
            _ => None,
        }
    }

    /// Convert MPRIS Position in microseconds to seconds.
    /// Returns None if microseconds is negative or absent.
    pub fn convert_position_micros(micros: Option<i64>) -> Option<u64> {
        match micros {
            Some(m) if m >= 0 => Some((m as u64) / 1_000_000),
            _ => None,
        }
    }

    /// Extract position in seconds from a D-Bus variant value.
    pub fn parse_position_value(val: Option<&zbus::zvariant::Value>) -> Option<u64> {
        match val {
            Some(zbus::zvariant::Value::I64(micros)) => Self::convert_position_micros(Some(*micros)),
            Some(zbus::zvariant::Value::U64(micros)) => Some(*micros / 1_000_000),
            _ => None,
        }
    }

    /// Query player position in seconds on-demand via D-Bus "Position" property.
    pub fn query_player_position(bus: &str) -> Option<u64> {
        let conn = Self::get_session_connection()?;
        let proxy = zbus::blocking::Proxy::new(
            &conn,
            bus,
            "/org/mpris/MediaPlayer2",
            "org.mpris.MediaPlayer2.Player",
        ).ok()?;
        Self::query_position_from_proxy(&proxy)
    }

    fn query_position_from_proxy(proxy: &zbus::blocking::Proxy) -> Option<u64> {
        if let Ok(v) = proxy.get_property::<zbus::zvariant::OwnedValue>("Position") {
            Self::parse_position_value(Some(&v))
        } else {
            None
        }
    }

    pub fn parse_metadata(raw: &str) -> (String, String, String, String, u64) {
        let mut title = String::new();
        let mut artist = String::new();
        let mut album = String::new();
        let mut art_url = String::new();
        let mut length_secs = 0;

        // Parse key-value strings from busctl get-property Metadata format
        // Example: a{sv} 6 "mpris:artUrl" s "file://..." "xesam:title" s "Song" "xesam:artist" as 1 "Artist"
        if let Some(pos) = raw.find("\"xesam:title\"") {
            title = Self::extract_string_after(&raw[pos..]);
        }

        if let Some(pos) = raw.find("\"xesam:artist\"") {
            artist = Self::extract_string_after(&raw[pos..]);
        }

        if let Some(pos) = raw.find("\"xesam:album\"") {
            album = Self::extract_string_after(&raw[pos..]);
        }

        if let Some(pos) = raw.find("\"mpris:artUrl\"") {
            art_url = Self::extract_string_after(&raw[pos..]);
        }

        if let Some(pos) = raw.find("\"mpris:length\"") {
            let slice = &raw[pos..];
            for part in slice.split_whitespace().skip(2) {
                if let Ok(microsecs) = part.parse::<u64>() {
                    length_secs = microsecs / 1_000_000;
                    break;
                }
            }
        }

        (title, artist, album, art_url, length_secs)
    }

    fn extract_string_after(slice: &str) -> String {
        let mut in_quotes = false;
        let mut quote_count = 0;
        let mut result = String::new();

        for c in slice.chars() {
            if c == '\"' {
                quote_count += 1;
                if quote_count == 3 {
                    in_quotes = true;
                    continue;
                } else if quote_count == 4 {
                    break;
                }
            } else if in_quotes {
                result.push(c);
            }
        }

        result
    }
}

impl MprisController for MprisService {
    fn snapshot(&self) -> Result<MediaSnapshot, MprisError> {
        Self::try_snapshot()
    }

    fn control(&self, cmd: &str) -> Result<(), MprisError> {
        Self::try_control(cmd)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_next_loop_status_cycle() {
        assert_eq!(MprisService::next_loop_status("None"), "Track");
        assert_eq!(MprisService::next_loop_status("Track"), "Playlist");
        assert_eq!(MprisService::next_loop_status("Playlist"), "None");
        assert_eq!(MprisService::next_loop_status("?"), "None");
    }

    #[test]
    fn test_parse_metadata() {
        let raw = r#"a{sv} 6 "mpris:artUrl" s "file:///tmp/art.png" "mpris:length" x 240000000 "xesam:album" s "Discovery" "xesam:artist" as 1 "Daft Punk" "xesam:title" s "One More Time""#;
        let (title, artist, album, art_url, len) = MprisService::parse_metadata(raw);
        assert_eq!(title, "One More Time");
        assert_eq!(artist, "Daft Punk");
        assert_eq!(album, "Discovery");
        assert_eq!(art_url, "file:///tmp/art.png");
        assert_eq!(len, 240);
    }

    #[test]
    fn test_fallback_snapshot() {
        let snap = MediaSnapshot::default();
        assert!(!snap.is_available);
        assert_eq!(snap.status, "Stopped");
        assert_eq!(snap.title, "", "sem player: título vazio (UIs escondem o cartão de mídia)");
    }

    #[test]
    fn test_convert_position_micros() {
        assert_eq!(MprisService::convert_position_micros(Some(83_000_000)), Some(83));
        assert_eq!(MprisService::convert_position_micros(Some(0)), Some(0));
        assert_eq!(MprisService::convert_position_micros(Some(123_456_789)), Some(123));
        assert_eq!(MprisService::convert_position_micros(Some(-1)), None);
        assert_eq!(MprisService::convert_position_micros(None), None);
    }

    #[test]
    fn test_parse_position_value() {
        use zbus::zvariant::Value;
        assert_eq!(MprisService::parse_position_value(Some(&Value::I64(83_000_000))), Some(83));
        assert_eq!(MprisService::parse_position_value(Some(&Value::U64(120_000_000))), Some(120));
        assert_eq!(MprisService::parse_position_value(Some(&Value::I64(-500))), None);
        assert_eq!(MprisService::parse_position_value(None), None);
    }

    #[test]
    fn test_media_snapshot_position_cache_and_serde_compat() {
        let default_snap = MediaSnapshot::default();
        assert_eq!(default_snap.position_seconds, None);

        let legacy_json = r#"{
            "is_available": true,
            "player_name": "spotify",
            "status": "Playing",
            "title": "Track",
            "artist": "Artist",
            "album": "Album",
            "art_url": "",
            "length_seconds": 215
        }"#;
        let parsed: MediaSnapshot = serde_json::from_str(legacy_json).expect("legacy MediaSnapshot JSON");
        assert_eq!(parsed.position_seconds, None);
        assert_eq!(parsed.length_seconds, 215);

        assert_eq!(MprisService::position_micros_to_seconds(83_500_000), 83);
        assert_eq!(MprisService::position_micros_to_seconds(-500), 0);
        assert_eq!(MprisService::position_micros_to_seconds(0), 0);
    }
}
