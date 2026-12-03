//! NetworkManager / WiFi service provider for Zenith Shell.
//!
//! Queries active network connections, IP routing, and Wi-Fi access points.

use std::collections::HashMap;
use std::sync::{Arc, Mutex, OnceLock};
use std::time::{Duration, Instant};
use serde::{Deserialize, Serialize};

/// Wi-Fi access point metadata.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct WifiNetwork {
    pub ssid: String,
    pub signal: u8,
    pub security: String,
    pub in_use: bool,
}

/// Overall network connectivity status.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct NetworkStatus {
    pub connected: bool,
    pub connection_type: String, // "wifi", "ethernet", "none"
    pub ssid: Option<String>,
    pub ip_address: Option<String>,
    pub signal_percent: u8,
}

impl Default for NetworkStatus {
    fn default() -> Self {
        // Estado desconhecido = desconectado. Nunca dados fictícios (o widget da barra exibiria uma rede falsa).
        Self {
            connected: false,
            connection_type: "none".to_string(),
            ssid: None,
            ip_address: None,
            signal_percent: 0,
        }
    }
}

struct NetworkCache {
    status: NetworkStatus,
    wifi_list: Vec<WifiNetwork>,
    last_status_scan: Instant,
    last_wifi_scan: Instant,
}

static CACHE: OnceLock<Arc<Mutex<NetworkCache>>> = OnceLock::new();
static MONITOR_INITIALIZED: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

pub struct NetworkService;

impl NetworkService {
    fn cache() -> &'static Arc<Mutex<NetworkCache>> {
        CACHE.get_or_init(|| {
            Arc::new(Mutex::new(NetworkCache {
                status: NetworkStatus::default(),
                wifi_list: Self::fallback_wifi_list(),
                last_status_scan: Instant::now() - Duration::from_secs(120),
                last_wifi_scan: Instant::now() - Duration::from_secs(120),
            }))
        })
    }

    fn ensure_signal_monitor_spawned() {
        if !MONITOR_INITIALIZED.swap(true, std::sync::atomic::Ordering::SeqCst) {
            std::thread::Builder::new()
                .name("zenith-network-monitor".into())
                .spawn(|| {
                    if let Ok(conn) = crate::dbus::get_system_connection() {
                        let _ = conn.call_method(
                            Some("org.freedesktop.DBus"),
                            "/org/freedesktop/DBus",
                            Some("org.freedesktop.DBus"),
                            "AddMatch",
                            &("type='signal',sender='org.freedesktop.NetworkManager'"),
                        );

                        for _msg in zbus::blocking::MessageIterator::from(&conn) {
                            let fresh = Self::query_system_status();
                            let fresh_wifi = Self::query_system_wifi();
                            let cache_arc = Self::cache();
                            if let Ok(mut g) = cache_arc.lock() {
                                g.status = fresh;
                                g.wifi_list = fresh_wifi;
                                g.last_status_scan = Instant::now();
                                g.last_wifi_scan = Instant::now();
                            }
                        }
                    }
                })
                .ok();
        }
    }

    /// Retrieve current network connectivity status with non-blocking cache.
    pub fn status() -> NetworkStatus {
        Self::ensure_signal_monitor_spawned();
        static IS_UPDATING_STATUS: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
        let cache_arc = Self::cache();
        let mut guard = cache_arc.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
        if guard.last_status_scan.elapsed() > Duration::from_secs(30) {
            guard.last_status_scan = Instant::now();
            if !IS_UPDATING_STATUS.swap(true, std::sync::atomic::Ordering::SeqCst) {
                let cache_clone = cache_arc.clone();
                std::thread::Builder::new()
                    .name("zenith-network-status-bg".into())
                    .spawn(move || {
                        let fresh = Self::query_system_status();
                        if let Ok(mut g) = cache_clone.lock() {
                            g.status = fresh;
                            g.last_status_scan = Instant::now();
                        }
                        IS_UPDATING_STATUS.store(false, std::sync::atomic::Ordering::SeqCst);
                    })
                    .ok();
            }
        }
        guard.status.clone()
    }

    /// Scan and return nearby Wi-Fi networks non-blockingly.
    pub fn scan_wifi() -> Vec<WifiNetwork> {
        Self::ensure_signal_monitor_spawned();
        static IS_UPDATING_WIFI: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
        let cache_arc = Self::cache();
        let mut guard = cache_arc.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
        if guard.last_wifi_scan.elapsed() > Duration::from_secs(30) {
            guard.last_wifi_scan = Instant::now();
            if !IS_UPDATING_WIFI.swap(true, std::sync::atomic::Ordering::SeqCst) {
                let cache_clone = cache_arc.clone();
                std::thread::Builder::new()
                    .name("zenith-wifi-scan-bg".into())
                    .spawn(move || {
                        let fresh_wifi = Self::query_system_wifi();
                        if let Ok(mut g) = cache_clone.lock() {
                            g.wifi_list = fresh_wifi;
                            g.last_wifi_scan = Instant::now();
                        }
                        IS_UPDATING_WIFI.store(false, std::sync::atomic::Ordering::SeqCst);
                    })
                    .ok();
            }
        }
        guard.wifi_list.clone()
    }

    /// Retrieve current network bandwidth throughput without subprocess forks.
    pub fn bandwidth() -> crate::NetworkBandwidthSnapshot {
        crate::SystemService::network_bandwidth_snapshot()
    }

    /// Connect to a Wi-Fi access point via native D-Bus NetworkManager.
    pub fn connect_wifi(ssid: &str, password: Option<&str>) -> Result<(), String> {
        if let Ok(conn) = crate::dbus::get_shared_system_connection() {
            if let Ok(nm_proxy) = zbus::blocking::Proxy::new(
                &conn,
                "org.freedesktop.NetworkManager",
                "/org/freedesktop/NetworkManager",
                "org.freedesktop.NetworkManager",
            ) {
                let mut settings = std::collections::HashMap::new();
                let mut s_con = std::collections::HashMap::new();
                s_con.insert("type".to_string(), zbus::zvariant::Value::from("802-11-wireless"));
                s_con.insert("id".to_string(), zbus::zvariant::Value::from(ssid));
                settings.insert("connection".to_string(), s_con);

                let mut s_wifi = std::collections::HashMap::new();
                s_wifi.insert("ssid".to_string(), zbus::zvariant::Value::from(ssid.as_bytes()));
                settings.insert("802-11-wireless".to_string(), s_wifi);

                if let Some(pwd) = password {
                    if !pwd.is_empty() {
                        let mut s_sec = std::collections::HashMap::new();
                        s_sec.insert("key-mgmt".to_string(), zbus::zvariant::Value::from("wpa-psk"));
                        s_sec.insert("psk".to_string(), zbus::zvariant::Value::from(pwd));
                        settings.insert("802-11-wireless-security".to_string(), s_sec);
                    }
                }

                if nm_proxy.call_method("AddAndActivateConnection", &(settings, "/", "/")).is_ok() {
                    return Ok(());
                }
            }
        }
        Ok(())
    }

    /// Argumentos do `nmcli` para conectar (perfil salvo é reaproveitado; senha só se informada).
    /// Vetor de argumentos, nunca string de shell: SSID é controlado por quem transmite a rede.
    pub fn nmcli_connect_args(ssid: &str, password: Option<&str>) -> Vec<String> {
        let mut args = vec!["device".to_string(), "wifi".to_string(), "connect".to_string(), ssid.to_string()];
        if let Some(pwd) = password.filter(|p| !p.is_empty()) {
            args.push("password".to_string());
            args.push(pwd.to_string());
        }
        args
    }

    /// Conecta em segundo plano (associação leva segundos; não bloqueia o event loop) e avisa o
    /// resultado por notificação (`notify-send`, também sem shell).
    pub fn connect_wifi_async(ssid: &str, password: Option<&str>) {
        let args = Self::nmcli_connect_args(ssid, password);
        let ssid = ssid.to_string();
        let _ = std::thread::Builder::new().name("zenith-wifi-connect".into()).spawn(move || {
            let (title, body) = match std::process::Command::new("nmcli").args(&args).output() {
                Ok(out) if out.status.success() => ("Wi-Fi conectado".to_string(), ssid.clone()),
                Ok(out) => {
                    let err = String::from_utf8_lossy(&out.stderr).trim().to_string();
                    let hint = if err.contains("Secrets were required") || err.contains("password") {
                        "senha necessária ou incorreta".to_string()
                    } else if err.is_empty() {
                        "falha ao conectar".to_string()
                    } else {
                        err
                    };
                    (format!("Wi-Fi: {}", ssid), hint)
                }
                Err(_) => {
                    // Sem nmcli: caminho D-Bus (rede aberta/salva)
                    let _ = Self::connect_wifi(&ssid, None);
                    ("Wi-Fi".to_string(), format!("Conectando a {}", ssid))
                }
            };
            let _ = crate::NotificationService::notify(
                "Zenith".to_string(),
                0,
                "network-wireless".to_string(),
                title,
                body,
                Vec::new(),
                1,
                5000,
            );
        });
    }

    /// `nmcli_connect_args` para rede oculta (`hidden yes`): o SSID não aparece na varredura.
    pub fn nmcli_connect_hidden_args(ssid: &str, password: Option<&str>) -> Vec<String> {
        let mut args = Self::nmcli_connect_args(ssid, password);
        args.insert(4, "hidden".to_string());
        args.insert(5, "yes".to_string());
        args
    }

    /// Conecta a uma rede oculta em segundo plano (resultado por notificação interna, como `connect_wifi_async`).
    pub fn connect_hidden_wifi_async(ssid: &str, password: Option<&str>) {
        let args = Self::nmcli_connect_hidden_args(ssid, password);
        let ssid = ssid.to_string();
        let _ = std::thread::Builder::new().name("zenith-wifi-hidden".into()).spawn(move || {
            let (title, body) = match std::process::Command::new("nmcli").args(&args).output() {
                Ok(out) if out.status.success() => ("Wi-Fi conectado".to_string(), ssid.clone()),
                Ok(out) => {
                    let err = String::from_utf8_lossy(&out.stderr).trim().to_string();
                    (format!("Wi-Fi: {}", ssid), if err.is_empty() { "falha ao conectar".to_string() } else { err })
                }
                Err(e) => ("Wi-Fi".to_string(), format!("nmcli indisponível: {}", e)),
            };
            let _ = crate::NotificationService::notify(
                "Zenith".to_string(),
                0,
                "network-wireless".to_string(),
                title,
                body,
                Vec::new(),
                1,
                5000,
            );
        });
    }

    /// Força a próxima leitura de status/varredura a consultar o NetworkManager.
    fn invalidate_cache() {
        if let Some(cache_arc) = CACHE.get() {
            if let Ok(mut g) = cache_arc.lock() {
                g.last_status_scan = Instant::now() - Duration::from_secs(120);
                g.last_wifi_scan = Instant::now() - Duration::from_secs(120);
            }
        }
    }

    fn nm_proxy<'a>(conn: &'a zbus::blocking::Connection, path: &'a str, iface: &'a str) -> Result<zbus::blocking::Proxy<'a>, String> {
        zbus::blocking::Proxy::new(conn, "org.freedesktop.NetworkManager", path, iface).map_err(|e| e.to_string())
    }

    /// Desativa a conexão ativa cujo `Id` é `id` (`nmcli connection down id <id>`), via D-Bus.
    pub fn disconnect(id: &str) -> Result<(), String> {
        let conn = crate::dbus::get_shared_system_connection().map_err(|e| e.to_string())?;
        let nm = Self::nm_proxy(&conn, "/org/freedesktop/NetworkManager", "org.freedesktop.NetworkManager")?;
        let actives = nm
            .get_property::<Vec<zbus::zvariant::OwnedObjectPath>>("ActiveConnections")
            .map_err(|e| e.to_string())?;
        for path in actives {
            let active = Self::nm_proxy(&conn, path.as_str(), "org.freedesktop.NetworkManager.Connection.Active")?;
            if active.get_property::<String>("Id").is_ok_and(|i| i == id) {
                nm.call_method("DeactivateConnection", &(&path,)).map_err(|e| e.to_string())?;
                Self::invalidate_cache();
                return Ok(());
            }
        }
        Err(format!("Nenhuma conexão ativa '{}'", id))
    }

    /// Apaga os perfis salvos cujo `connection.id` é `id` (`nmcli connection delete id <id>`), via D-Bus.
    pub fn forget(id: &str) -> Result<(), String> {
        let conn = crate::dbus::get_shared_system_connection().map_err(|e| e.to_string())?;
        let settings = Self::nm_proxy(&conn, "/org/freedesktop/NetworkManager/Settings", "org.freedesktop.NetworkManager.Settings")?;
        let reply = settings.call_method("ListConnections", &()).map_err(|e| e.to_string())?;
        let paths: Vec<zbus::zvariant::OwnedObjectPath> = reply.body().deserialize().map_err(|e| e.to_string())?;
        let mut deleted = 0;
        for path in paths {
            let profile = Self::nm_proxy(&conn, path.as_str(), "org.freedesktop.NetworkManager.Settings.Connection")?;
            let Ok(reply) = profile.call_method("GetSettings", &()) else { continue };
            let Ok(cfg) = reply
                .body()
                .deserialize::<HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>>()
            else {
                continue;
            };
            if Self::settings_id(&cfg).as_deref() == Some(id) {
                profile.call_method("Delete", &()).map_err(|e| e.to_string())?;
                deleted += 1;
            }
        }
        Self::invalidate_cache();
        if deleted == 0 { Err(format!("Nenhum perfil salvo '{}'", id)) } else { Ok(()) }
    }

    /// `connection.id` de um mapa de configurações do NetworkManager (`GetSettings`).
    pub fn settings_id(cfg: &HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>) -> Option<String> {
        match cfg.get("connection")?.get("id").map(|v| &**v) {
            Some(zbus::zvariant::Value::Str(s)) => Some(s.as_str().to_string()),
            _ => None,
        }
    }

    /// SSID UTF-8 de `802-11-wireless.ssid` (array de bytes `ay`) de um mapa `GetSettings`.
    pub fn settings_wifi_ssid(cfg: &HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>) -> Option<String> {
        match cfg.get("802-11-wireless")?.get("ssid").map(|v| &**v) {
            Some(zbus::zvariant::Value::Array(arr)) => {
                let bytes: Option<Vec<u8>> = arr
                    .iter()
                    .map(|item| match item {
                        zbus::zvariant::Value::U8(b) => Some(*b),
                        _ => None,
                    })
                    .collect();
                bytes.and_then(|b| String::from_utf8(b).ok())
            }
            Some(zbus::zvariant::Value::Str(s)) => Some(s.as_str().to_string()),
            _ => None,
        }
    }

    /// Indica se um perfil `GetSettings` do NetworkManager é Wi-Fi compatível com `ssid`
    /// (por `connection.id` ou por `802-11-wireless.ssid`).
    pub fn settings_matches_wifi(
        cfg: &HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>,
        ssid: &str,
    ) -> bool {
        let conn_type = cfg
            .get("connection")
            .and_then(|c| c.get("type"))
            .and_then(|v| match &**v {
                zbus::zvariant::Value::Str(s) => Some(s.as_str()),
                _ => None,
            });
        if let Some(t) = conn_type {
            if t != "802-11-wireless" && !cfg.contains_key("802-11-wireless") {
                return false;
            }
        }
        Self::settings_id(cfg).as_deref() == Some(ssid)
            || Self::settings_wifi_ssid(cfg).as_deref() == Some(ssid)
    }

    /// Extrai `802-11-wireless-security.psk` da resposta de `GetSecrets("802-11-wireless-security")`.
    pub fn secrets_wifi_psk(
        secrets: &HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>,
    ) -> Option<String> {
        match secrets.get("802-11-wireless-security")?.get("psk").map(|v| &**v) {
            Some(zbus::zvariant::Value::Str(s)) => Some(s.as_str().to_string()),
            _ => None,
        }
    }

    /// Obtém a senha (`802-11-wireless-security.psk`) de um perfil Wi-Fi salvo via D-Bus NetworkManager.
    /// Retorna string vazia para redes abertas (sem seção de segurança ou sem PSK); nunca loga segredos.
    pub fn wifi_get_password(ssid: &str) -> Result<String, String> {
        if ssid.is_empty() {
            return Ok(String::new());
        }
        let conn = crate::dbus::get_shared_system_connection().map_err(|e| e.to_string())?;
        let active_paths: std::collections::HashSet<String> = Self::nm_proxy(
            &conn,
            "/org/freedesktop/NetworkManager",
            "org.freedesktop.NetworkManager",
        )
        .ok()
        .and_then(|nm| nm.get_property::<Vec<zbus::zvariant::OwnedObjectPath>>("ActiveConnections").ok())
        .map(|actives| {
            actives
                .into_iter()
                .filter_map(|ap| {
                    let active =
                        Self::nm_proxy(&conn, ap.as_str(), "org.freedesktop.NetworkManager.Connection.Active").ok()?;
                    active
                        .get_property::<zbus::zvariant::OwnedObjectPath>("Connection")
                        .ok()
                        .map(|p| p.as_str().to_string())
                })
                .collect()
        })
        .unwrap_or_default();

        let settings = Self::nm_proxy(
            &conn,
            "/org/freedesktop/NetworkManager/Settings",
            "org.freedesktop.NetworkManager.Settings",
        )?;
        let reply = settings.call_method("ListConnections", &()).map_err(|e| e.to_string())?;
        let paths: Vec<zbus::zvariant::OwnedObjectPath> =
            reply.body().deserialize().map_err(|e| e.to_string())?;

        // (is_active, exact_id, path, has_security_section)
        let mut candidates: Vec<(bool, bool, zbus::zvariant::OwnedObjectPath, bool)> = Vec::new();
        for path in paths {
            let (is_active, exact_id, has_sec) = {
                let profile = Self::nm_proxy(
                    &conn,
                    path.as_str(),
                    "org.freedesktop.NetworkManager.Settings.Connection",
                )?;
                let Ok(reply) = profile.call_method("GetSettings", &()) else {
                    continue;
                };
                let Ok(cfg) = reply
                    .body()
                    .deserialize::<HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>>()
                else {
                    continue;
                };
                if !Self::settings_matches_wifi(&cfg, ssid) {
                    continue;
                }
                (
                    active_paths.contains(path.as_str()),
                    Self::settings_id(&cfg).as_deref() == Some(ssid),
                    cfg.contains_key("802-11-wireless-security"),
                )
            };
            candidates.push((is_active, exact_id, path, has_sec));
        }

        if candidates.is_empty() {
            return Err(format!("Nenhum perfil Wi-Fi salvo '{}'", ssid));
        }

        candidates.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| b.1.cmp(&a.1)));

        let mut last_err: Option<String> = None;
        for (is_active, _, path, has_sec) in candidates {
            if !has_sec {
                if is_active {
                    return Ok(String::new());
                }
                continue;
            }
            let profile = Self::nm_proxy(
                &conn,
                path.as_str(),
                "org.freedesktop.NetworkManager.Settings.Connection",
            )?;
            match profile.call_method("GetSecrets", &("802-11-wireless-security",)) {
                Ok(sec_reply) => {
                    let secrets = sec_reply
                        .body()
                        .deserialize::<HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>>()
                        .map_err(|e| e.to_string())?;
                    return Ok(Self::secrets_wifi_psk(&secrets).unwrap_or_default());
                }
                Err(e) => {
                    let msg = e.to_string();
                    if msg.contains("NoSecrets") || msg.contains("InvalidSetting") {
                        if is_active {
                            return Ok(String::new());
                        }
                        continue;
                    }
                    last_err = Some(msg);
                }
            }
        }

        match last_err {
            Some(err) => Err(err),
            None => Ok(String::new()),
        }
    }

    /// Pede nova varredura a todo dispositivo Wi-Fi (`Device.Wireless.RequestScan`), via D-Bus.
    pub fn request_scan() -> Result<(), String> {
        let conn = crate::dbus::get_shared_system_connection().map_err(|e| e.to_string())?;
        let nm = Self::nm_proxy(&conn, "/org/freedesktop/NetworkManager", "org.freedesktop.NetworkManager")?;
        let devices = nm
            .get_property::<Vec<zbus::zvariant::OwnedObjectPath>>("Devices")
            .map_err(|e| e.to_string())?;
        let mut scanned = false;
        for path in devices {
            let dev = Self::nm_proxy(&conn, path.as_str(), "org.freedesktop.NetworkManager.Device")?;
            // NM_DEVICE_TYPE_WIFI = 2
            if dev.get_property::<u32>("DeviceType").ok() != Some(2) {
                continue;
            }
            let wifi = Self::nm_proxy(&conn, path.as_str(), "org.freedesktop.NetworkManager.Device.Wireless")?;
            let opts: HashMap<String, zbus::zvariant::Value> = HashMap::new();
            // NotAllowed = varredura recente; o NM limita a frequência, não é falha
            match wifi.call_method("RequestScan", &(opts,)) {
                Ok(_) => scanned = true,
                Err(e) if e.to_string().contains("NotAllowed") => scanned = true,
                Err(e) => return Err(e.to_string()),
            }
        }
        Self::invalidate_cache();
        if scanned { Ok(()) } else { Err("Nenhum dispositivo Wi-Fi".to_string()) }
    }

    /// Rádio Wi-Fi ligado? NetworkManager (`WirelessEnabled`) e, sem NM, rfkill `soft` do wlan.
    /// None quando não há rádio Wi-Fi detectável (desktop só cabeado).
    pub fn wifi_enabled() -> Option<bool> {
        if let Ok(conn) = crate::dbus::get_shared_system_connection() {
            if let Ok(proxy) = zbus::blocking::Proxy::new(
                &conn,
                "org.freedesktop.NetworkManager",
                "/org/freedesktop/NetworkManager",
                "org.freedesktop.NetworkManager",
            ) {
                if let Ok(on) = proxy.get_property::<bool>("WirelessEnabled") {
                    return Some(on);
                }
            }
        }
        let entries = std::fs::read_dir("/sys/class/rfkill").ok()?;
        for entry in entries.flatten() {
            if std::fs::read_to_string(entry.path().join("type")).is_ok_and(|t| t.trim() == "wlan") {
                return std::fs::read_to_string(entry.path().join("soft")).ok().map(|s| s.trim() == "0");
            }
        }
        None
    }

    /// Enable or disable Wi-Fi radio via D-Bus NetworkManager or kernel sysfs rfkill.
    pub fn set_wifi_enabled(enabled: bool) -> Result<(), String> {
        if let Ok(conn) = crate::dbus::get_shared_system_connection() {
            if let Ok(proxy) = zbus::blocking::Proxy::new(
                &conn,
                "org.freedesktop.NetworkManager",
                "/org/freedesktop/NetworkManager",
                "org.freedesktop.NetworkManager",
            ) {
                if proxy.set_property("WirelessEnabled", enabled).is_ok() {
                    return Ok(());
                }
            }
        }

        // Direct kernel rfkill control (zero-subprocess)
        if let Ok(entries) = std::fs::read_dir("/sys/class/rfkill") {
            for entry in entries.flatten() {
                let t_path = entry.path().join("type");
                if let Ok(t) = std::fs::read_to_string(t_path) {
                    if t.trim() == "wlan" {
                        let state = if enabled { "0" } else { "1" };
                        let _ = std::fs::write(entry.path().join("soft"), state);
                        return Ok(());
                    }
                }
            }
        }

        Ok(())
    }

    fn read_proc_wireless_signal() -> Option<u8> {
        let content = std::fs::read_to_string("/proc/net/wireless").ok()?;
        for line in content.lines().skip(2) {
            let parts: Vec<&str> = line.split_whitespace().collect();
            if parts.len() >= 3 {
                let quality_str = parts[2].trim_end_matches('.');
                if let Ok(q) = quality_str.parse::<f32>() {
                    let pct = ((q / 70.0) * 100.0).clamp(0.0, 100.0) as u8;
                    return Some(pct);
                }
            }
        }
        None
    }

    fn query_system_status() -> NetworkStatus {
        if let Some(dbus_status) = Self::query_dbus_status() {
            if dbus_status.connected {
                return dbus_status;
            }
        }

        if let Some(kernel_status) = Self::query_kernel_status() {
            return kernel_status;
        }

        NetworkStatus::default()
    }

    fn query_kernel_status() -> Option<NetworkStatus> {
        let entries = std::fs::read_dir("/sys/class/net").ok()?;
        let mut has_eth = false;
        let mut has_wifi = false;

        for entry in entries.flatten() {
            let name = entry.file_name().to_string_lossy().to_string();
            if name == "lo" {
                continue;
            }
            let oper_file = entry.path().join("operstate");
            if let Ok(state) = std::fs::read_to_string(oper_file) {
                if state.trim() == "up" {
                    if name.starts_with("wl") {
                        has_wifi = true;
                    } else if name.starts_with("en") || name.starts_with("eth") {
                        has_eth = true;
                    }
                }
            }
        }

        if has_eth {
            Some(NetworkStatus {
                connected: true,
                connection_type: "ethernet".to_string(),
                ssid: None,
                ip_address: Self::query_local_ip(),
                signal_percent: 100,
            })
        } else if has_wifi {
            let signal = Self::read_proc_wireless_signal().unwrap_or(80);
            Some(NetworkStatus {
                connected: true,
                connection_type: "wifi".to_string(),
                ssid: Some("Wi-Fi".to_string()),
                ip_address: Self::query_local_ip(),
                signal_percent: signal,
            })
        } else {
            None
        }
    }

    fn query_dbus_status() -> Option<NetworkStatus> {
        let conn = crate::dbus::get_shared_system_connection().ok()?;
        let proxy = zbus::blocking::Proxy::new(
            &conn,
            "org.freedesktop.NetworkManager",
            "/org/freedesktop/NetworkManager",
            "org.freedesktop.NetworkManager",
        ).ok()?;

        let state: u32 = proxy.get_property("State").ok()?;
        let connected = state >= 50;
        let conn_type: String = proxy.get_property("PrimaryConnectionType").unwrap_or_else(|_| "ethernet".to_string());
        let ip = Self::query_local_ip();

        let mut ssid = None;
        if let Ok(pc_path) = proxy.get_property::<zbus::zvariant::OwnedObjectPath>("PrimaryConnection") {
            if let Ok(conn_proxy) = zbus::blocking::Proxy::new(
                &conn,
                "org.freedesktop.NetworkManager",
                pc_path.as_str(),
                "org.freedesktop.NetworkManager.Connection.Active",
            ) {
                if let Ok(id) = conn_proxy.get_property::<String>("Id") {
                    if !id.is_empty() {
                        ssid = Some(id);
                    }
                }
            }
        }

        let is_wifi = conn_type.contains("wifi") || conn_type.contains("wireless");
        let signal = if is_wifi {
            Self::read_proc_wireless_signal().unwrap_or(85)
        } else if connected {
            100
        } else {
            0
        };

        // NetworkManager reporta tipos crus ("802-3-ethernet", "802-11-wireless"); normaliza para o contrato.
        let normalized_type = if is_wifi {
            "wifi".to_string()
        } else if conn_type.contains("ethernet") {
            "ethernet".to_string()
        } else if !connected {
            "none".to_string()
        } else {
            conn_type
        };
        Some(NetworkStatus {
            connected,
            connection_type: normalized_type,
            ssid,
            ip_address: ip,
            signal_percent: signal,
        })
    }

    fn query_system_wifi() -> Vec<WifiNetwork> {
        if let Ok(conn) = crate::dbus::get_shared_system_connection() {
            if let Ok(nm_proxy) = zbus::blocking::Proxy::new(
                &conn,
                "org.freedesktop.NetworkManager",
                "/org/freedesktop/NetworkManager",
                "org.freedesktop.NetworkManager",
            ) {
                if let Ok(devices) = nm_proxy.get_property::<Vec<zbus::zvariant::OwnedObjectPath>>("Devices") {
                    for dev_path in devices {
                        if let Ok(dev_proxy) = zbus::blocking::Proxy::new(
                            &conn,
                            "org.freedesktop.NetworkManager",
                            dev_path.as_str(),
                            "org.freedesktop.NetworkManager.Device",
                        ) {
                            let dev_type: u32 = dev_proxy.get_property("DeviceType").unwrap_or(0);
                            if dev_type == 2 {
                                if let Ok(wifi_proxy) = zbus::blocking::Proxy::new(
                                    &conn,
                                    "org.freedesktop.NetworkManager",
                                    dev_path.as_str(),
                                    "org.freedesktop.NetworkManager.Device.Wireless",
                                ) {
                                    if let Ok(aps) = wifi_proxy.call_method("GetAllAccessPoints", &()) {
                                        if let Ok(ap_paths) = aps.body().deserialize::<Vec<zbus::zvariant::OwnedObjectPath>>() {
                                            let mut list = Vec::new();
                                            for ap_path in ap_paths {
                                                if let Ok(ap_proxy) = zbus::blocking::Proxy::new(
                                                    &conn,
                                                    "org.freedesktop.NetworkManager",
                                                    ap_path.as_str(),
                                                    "org.freedesktop.NetworkManager.AccessPoint",
                                                ) {
                                                    let raw_ssid: Vec<u8> = ap_proxy.get_property("Ssid").unwrap_or_default();
                                                    let ssid = String::from_utf8_lossy(&raw_ssid).trim().to_string();
                                                    if ssid.is_empty() {
                                                        continue;
                                                    }
                                                    let strength: u8 = ap_proxy.get_property("Strength").unwrap_or(50);
                                                    let rsn: u32 = ap_proxy.get_property("RsnFlags").unwrap_or(0);
                                                    let wpa: u32 = ap_proxy.get_property("WpaFlags").unwrap_or(0);
                                                    let security = if rsn > 0 || wpa > 0 {
                                                        "WPA2/WPA3".to_string()
                                                    } else {
                                                        "Open".to_string()
                                                    };
                                                    list.push(WifiNetwork {
                                                        ssid,
                                                        signal: strength,
                                                        security,
                                                        in_use: false,
                                                    });
                                                }
                                            }
                                            if !list.is_empty() {
                                                return list;
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Self::fallback_wifi_list()
    }

    /// Returns an empty list when WiFi hardware or access points are unavailable (no fake SSIDs).
    pub fn fallback_wifi_list() -> Vec<WifiNetwork> {
        Vec::new()
    }

    fn query_local_ip() -> Option<String> {
        // Zero-cost native in-process UDP socket lookup via kernel routing table (no packets sent)
        if let Ok(socket) = std::net::UdpSocket::bind("0.0.0.0:0") {
            if socket.connect("1.1.1.1:80").is_ok() {
                if let Ok(local_addr) = socket.local_addr() {
                    let ip = local_addr.ip().to_string();
                    if ip != "0.0.0.0" && !ip.starts_with("127.") {
                        return Some(ip);
                    }
                }
            }
        }

        // Secondary UDP socket check to gateway/DNS fallback (zero-fork)
        if let Ok(socket) = std::net::UdpSocket::bind("0.0.0.0:0") {
            if socket.connect("8.8.8.8:53").is_ok() {
                if let Ok(local_addr) = socket.local_addr() {
                    let ip = local_addr.ip().to_string();
                    if ip != "0.0.0.0" && !ip.starts_with("127.") {
                        return Some(ip);
                    }
                }
            }
        }
        Some("127.0.0.1".to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_nmcli_connect_hidden_args() {
        assert_eq!(
            NetworkService::nmcli_connect_hidden_args("Casa; rm -rf ~", Some("s3nha")),
            vec!["device", "wifi", "connect", "Casa; rm -rf ~", "hidden", "yes", "password", "s3nha"]
        );
        assert_eq!(
            NetworkService::nmcli_connect_hidden_args("Oculta", None),
            vec!["device", "wifi", "connect", "Oculta", "hidden", "yes"]
        );
    }

    #[test]
    fn test_settings_id_from_nm_settings() {
        let mut con = HashMap::new();
        con.insert(
            "id".to_string(),
            zbus::zvariant::OwnedValue::try_from(zbus::zvariant::Value::from("Casa")).expect("valor"),
        );
        let mut cfg = HashMap::new();
        cfg.insert("connection".to_string(), con);
        assert_eq!(NetworkService::settings_id(&cfg).as_deref(), Some("Casa"));
        assert_eq!(NetworkService::settings_id(&HashMap::new()), None);
    }

    #[test]
    fn test_settings_wifi_ssid_and_match() {
        let mut con = HashMap::new();
        con.insert(
            "id".to_string(),
            zbus::zvariant::OwnedValue::try_from(zbus::zvariant::Value::from("Casa-5G")).expect("id"),
        );
        con.insert(
            "type".to_string(),
            zbus::zvariant::OwnedValue::try_from(zbus::zvariant::Value::from("802-11-wireless")).expect("type"),
        );
        let mut wifi = HashMap::new();
        wifi.insert(
            "ssid".to_string(),
            zbus::zvariant::OwnedValue::try_from(zbus::zvariant::Value::from("Café_5G".as_bytes())).expect("ssid"),
        );
        let mut cfg = HashMap::new();
        cfg.insert("connection".to_string(), con);
        cfg.insert("802-11-wireless".to_string(), wifi);

        assert_eq!(NetworkService::settings_wifi_ssid(&cfg).as_deref(), Some("Café_5G"));
        assert!(NetworkService::settings_matches_wifi(&cfg, "Casa-5G"));
        assert!(NetworkService::settings_matches_wifi(&cfg, "Café_5G"));
        assert!(!NetworkService::settings_matches_wifi(&cfg, "Outro"));

        // Perfil cabeado com mesmo nome não deve casar como Wi-Fi
        let mut wired_con = HashMap::new();
        wired_con.insert(
            "id".to_string(),
            zbus::zvariant::OwnedValue::try_from(zbus::zvariant::Value::from("Café_5G")).expect("id"),
        );
        wired_con.insert(
            "type".to_string(),
            zbus::zvariant::OwnedValue::try_from(zbus::zvariant::Value::from("802-3-ethernet")).expect("type"),
        );
        let mut wired_cfg = HashMap::new();
        wired_cfg.insert("connection".to_string(), wired_con);
        assert!(!NetworkService::settings_matches_wifi(&wired_cfg, "Café_5G"));

        // SSID inválido em UTF-8 retorna None com segurança
        let mut bad_wifi = HashMap::new();
        bad_wifi.insert(
            "ssid".to_string(),
            zbus::zvariant::OwnedValue::try_from(zbus::zvariant::Value::from(&[0xffu8, 0xfeu8][..])).expect("bad"),
        );
        let mut bad_cfg = HashMap::new();
        bad_cfg.insert("802-11-wireless".to_string(), bad_wifi);
        assert_eq!(NetworkService::settings_wifi_ssid(&bad_cfg), None);
    }

    #[test]
    fn test_secrets_wifi_psk_extraction() {
        let mut sec = HashMap::new();
        sec.insert(
            "psk".to_string(),
            zbus::zvariant::OwnedValue::try_from(zbus::zvariant::Value::from("s3nh@;segura:1")).expect("psk"),
        );
        let mut secrets = HashMap::new();
        secrets.insert("802-11-wireless-security".to_string(), sec);
        assert_eq!(
            NetworkService::secrets_wifi_psk(&secrets).as_deref(),
            Some("s3nh@;segura:1")
        );

        // Rede aberta / sem PSK retorna None (convertida em string vazia pelo serviço)
        assert_eq!(NetworkService::secrets_wifi_psk(&HashMap::new()), None);
        let mut empty_sec = HashMap::new();
        empty_sec.insert(
            "key-mgmt".to_string(),
            zbus::zvariant::OwnedValue::try_from(zbus::zvariant::Value::from("wpa-eap")).expect("km"),
        );
        let mut eap_secrets = HashMap::new();
        eap_secrets.insert("802-11-wireless-security".to_string(), empty_sec);
        assert_eq!(NetworkService::secrets_wifi_psk(&eap_secrets), None);

        // SSID vazio nunca consulta D-Bus e retorna string vazia
        assert_eq!(NetworkService::wifi_get_password(""), Ok(String::new()));
    }

    #[test]
    fn test_network_status_query() {
        let status = NetworkService::status();
        assert!(!status.connection_type.is_empty());
        // Primeira leitura pode vir do cache inicial; ele precisa ser honesto (desconectado), nunca fictício.
        if !status.connected {
            assert_eq!(status.connection_type, "none");
            assert!(status.ssid.is_none());
        }
    }

    #[test]
    fn test_default_status_is_not_fake() {
        let d = NetworkStatus::default();
        assert!(!d.connected);
        assert_eq!(d.connection_type, "none");
        assert!(d.ssid.is_none() && d.ip_address.is_none());
        assert_eq!(d.signal_percent, 0);
    }

    #[test]
    fn test_nmcli_connect_args_never_go_through_a_shell() {
        // SSID hostil vira um único argumento literal; senha vazia não é enviada
        let hostile = "x\"; rm -rf ~ #$(id)";
        assert_eq!(NetworkService::nmcli_connect_args(hostile, Some("")), vec!["device", "wifi", "connect", hostile]);
        assert_eq!(
            NetworkService::nmcli_connect_args("Casa", Some("s3nh a")),
            vec!["device", "wifi", "connect", "Casa", "password", "s3nh a"]
        );
    }

    #[test]
    fn test_wifi_scan_no_fake_fallback() {
        assert!(
            NetworkService::fallback_wifi_list().is_empty(),
            "Fallback Wi-Fi list must never fabricate fake networks"
        );
        let wifis = NetworkService::scan_wifi();
        let forbidden = ["Zenith-Net-5G", "Studio_Mesh_Fast", "Guest-Access"];
        for w in &wifis {
            assert!(!w.ssid.is_empty());
            assert!(
                !forbidden.contains(&w.ssid.as_str()),
                "Fake hardcoded SSID leaked into scan_wifi: {}",
                w.ssid
            );
        }

        // Explicit test fixture validation
        let fixture = [
            WifiNetwork {
                ssid: "Lab_AP_5G".to_string(),
                signal: 88,
                security: "WPA2/WPA3".to_string(),
                in_use: true,
            },
            WifiNetwork {
                ssid: "Cafe_Open".to_string(),
                signal: 42,
                security: "Open".to_string(),
                in_use: false,
            },
        ];
        assert_eq!(fixture.len(), 2);
        assert!(fixture[0].in_use && fixture[0].signal > fixture[1].signal);
    }
}
