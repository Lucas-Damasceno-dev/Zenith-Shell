//! Bluetooth device manager service for Zenith Shell.
//!
//! Queries BlueZ natively via D-Bus (`org.bluez`) and kernel sysfs (`/sys/class/rfkill`).
//! Completely zero-subprocess: no forks of `bluetoothctl`.

use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::{Duration, Instant};
use serde::{Deserialize, Serialize};

/// Individual Bluetooth peripheral metadata.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct BluetoothDevice {
    pub mac: String,
    pub name: String,
    pub connected: bool,
    pub battery: Option<u8>,
}

/// Dispositivo conhecido pelo BlueZ após varredura (pareado ou só descoberto).
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct DiscoveredDevice {
    pub mac: String,
    pub name: String,
    pub paired: bool,
}

/// Overall Bluetooth controller status.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[derive(Default)]
pub struct BluetoothStatus {
    pub powered: bool,
    pub devices: Vec<BluetoothDevice>,
}


impl BluetoothStatus {
    #[cfg(test)]
    pub fn mock() -> Self {
        Self {
            powered: true,
            devices: vec![
                BluetoothDevice {
                    mac: "FC:58:FA:12:34:56".to_string(),
                    name: "Sony WH-1000XM5".to_string(),
                    connected: true,
                    battery: Some(80),
                },
                BluetoothDevice {
                    mac: "E8:07:BF:AB:CD:EF".to_string(),
                    name: "Keychron K2 Pro".to_string(),
                    connected: true,
                    battery: Some(95),
                },
                BluetoothDevice {
                    mac: "00:1B:66:88:99:AA".to_string(),
                    name: "Logitech MX Master 3S".to_string(),
                    connected: false,
                    battery: None,
                },
            ],
        }
    }
}

struct BluetoothCache {
    status: BluetoothStatus,
    last_update: Instant,
}

static CACHE: OnceLock<Arc<Mutex<BluetoothCache>>> = OnceLock::new();
static MONITOR_INITIALIZED: AtomicBool = AtomicBool::new(false);

pub struct BluetoothService;

impl BluetoothService {
    fn cache() -> &'static Arc<Mutex<BluetoothCache>> {
        CACHE.get_or_init(|| {
            Arc::new(Mutex::new(BluetoothCache {
                status: BluetoothStatus::default(),
                last_update: Instant::now() - Duration::from_secs(120),
            }))
        })
    }

    fn ensure_signal_monitor_spawned() {
        if !MONITOR_INITIALIZED.swap(true, Ordering::SeqCst) {
            std::thread::Builder::new()
                .name("zenith-bluetooth-monitor".into())
                .spawn(|| {
                    if let Ok(conn) = crate::dbus::get_system_connection() {
                        let _ = conn.call_method(
                            Some("org.freedesktop.DBus"),
                            "/org/freedesktop/DBus",
                            Some("org.freedesktop.DBus"),
                            "AddMatch",
                            &("type='signal',sender='org.bluez'"),
                        );

                        for _msg in zbus::blocking::MessageIterator::from(&conn) {
                            let fresh = Self::query_system_status();
                            let cache_arc = Self::cache();
                            if let Ok(mut g) = cache_arc.lock() {
                                g.status = fresh;
                                g.last_update = Instant::now();
                            }
                        }
                    }
                })
                .ok();
        }
    }

    /// Retrieve current Bluetooth controller and devices state non-blockingly.
    pub fn status() -> BluetoothStatus {
        Self::ensure_signal_monitor_spawned();
        static IS_UPDATING: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
        let cache_arc = Self::cache();
        let mut guard = cache_arc.lock().unwrap_or_else(std::sync::PoisonError::into_inner);

        if guard.last_update.elapsed() > Duration::from_secs(30) {
            guard.last_update = Instant::now();
            if !IS_UPDATING.swap(true, std::sync::atomic::Ordering::SeqCst) {
                let cache_clone = cache_arc.clone();
                std::thread::Builder::new()
                    .name("zenith-bluetooth-status-bg".into())
                    .spawn(move || {
                        let fresh = Self::query_system_status();
                        if let Ok(mut g) = cache_clone.lock() {
                            g.status = fresh;
                            g.last_update = Instant::now();
                        }
                        IS_UPDATING.store(false, std::sync::atomic::Ordering::SeqCst);
                    })
                    .ok();
            }
        }

        guard.status.clone()
    }

    /// Check if physical bluetooth adapter exists on this machine.
    pub fn has_hardware() -> bool {
        std::path::Path::new("/sys/class/bluetooth").exists()
            || std::path::Path::new("/sys/class/rfkill").exists()
    }

    /// Connect to a Bluetooth device by MAC address via native BlueZ D-Bus.
    pub fn connect(mac: &str) -> Result<(), String> {
        if !Self::has_hardware() {
            return Err("No Bluetooth adapter present".to_string());
        }

        let conn = crate::dbus::get_shared_system_connection()
            .map_err(|e| format!("Failed to connect to system D-Bus: {}", e))?;

        let dev_path = Self::find_device_path(&conn, mac)
            .ok_or_else(|| format!("Device {} not found in BlueZ registry", mac))?;

        let dev_proxy = zbus::blocking::Proxy::new(
            &conn,
            "org.bluez",
            dev_path.as_str(),
            "org.bluez.Device1",
        ).map_err(|e| e.to_string())?;

        dev_proxy.call_method("Connect", &())
            .map_err(|e| format!("Failed to connect to {}: {}", mac, e))?;

        Self::invalidate_cache();
        Ok(())
    }

    /// Disconnect from a Bluetooth device by MAC address via native BlueZ D-Bus.
    pub fn disconnect(mac: &str) -> Result<(), String> {
        if !Self::has_hardware() {
            return Err("No Bluetooth adapter present".to_string());
        }

        let conn = crate::dbus::get_shared_system_connection()
            .map_err(|e| format!("Failed to connect to system D-Bus: {}", e))?;

        let dev_path = Self::find_device_path(&conn, mac)
            .ok_or_else(|| format!("Device {} not found in BlueZ registry", mac))?;

        let dev_proxy = zbus::blocking::Proxy::new(
            &conn,
            "org.bluez",
            dev_path.as_str(),
            "org.bluez.Device1",
        ).map_err(|e| e.to_string())?;

        dev_proxy.call_method("Disconnect", &())
            .map_err(|e| format!("Failed to disconnect from {}: {}", mac, e))?;

        Self::invalidate_cache();
        Ok(())
    }

    /// Varredura nativa (`Adapter1.StartDiscovery` por `seconds`, depois `StopDiscovery`) e lista
    /// todos os dispositivos conhecidos do BlueZ. Bloqueante: chamar fora do event loop (worker pool).
    pub fn scan(seconds: u64) -> Result<Vec<DiscoveredDevice>, String> {
        if !Self::has_hardware() {
            return Err("No Bluetooth adapter present".to_string());
        }
        let conn = crate::dbus::get_shared_system_connection()
            .map_err(|e| format!("Failed to connect to system D-Bus: {}", e))?;
        let adapter_path = Self::find_first_adapter_path(&conn).ok_or("No BlueZ adapter")?;
        let adapter = zbus::blocking::Proxy::new(&conn, "org.bluez", adapter_path.as_str(), "org.bluez.Adapter1")
            .map_err(|e| e.to_string())?;
        // InProgress = outra varredura já roda: aproveita-a
        if let Err(e) = adapter.call_method("StartDiscovery", &()) {
            if !e.to_string().contains("InProgress") {
                return Err(format!("StartDiscovery: {}", e));
            }
        }
        std::thread::sleep(Duration::from_secs(seconds.clamp(1, 30)));
        let _ = adapter.call_method("StopDiscovery", &());
        Self::invalidate_cache();
        Ok(Self::query_known_devices(&conn))
    }

    fn query_known_devices(conn: &zbus::blocking::Connection) -> Vec<DiscoveredDevice> {
        let Ok(proxy) = zbus::blocking::Proxy::new(conn, "org.bluez", "/", "org.freedesktop.DBus.ObjectManager") else {
            return Vec::new();
        };
        let Ok(reply) = proxy.call_method("GetManagedObjects", &()) else {
            return Vec::new();
        };
        let Ok(objects) = reply.body().deserialize::<HashMap<
            zbus::zvariant::OwnedObjectPath,
            HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>,
        >>() else {
            return Vec::new();
        };
        let mut out: Vec<DiscoveredDevice> = objects
            .values()
            .filter_map(|ifaces| Self::discovered_from_props(ifaces.get("org.bluez.Device1")?))
            .collect();
        out.sort_by(|a, b| a.mac.cmp(&b.mac));
        out
    }

    /// Extrai `{mac, name, paired}` das propriedades de `org.bluez.Device1` (sem nome → MAC).
    pub fn discovered_from_props(props: &HashMap<String, zbus::zvariant::OwnedValue>) -> Option<DiscoveredDevice> {
        let str_prop = |k: &str| match props.get(k).map(|v| &**v) {
            Some(zbus::zvariant::Value::Str(s)) => Some(s.as_str().to_string()),
            _ => None,
        };
        let mac = str_prop("Address").filter(|m| !m.is_empty())?;
        let name = str_prop("Name").or_else(|| str_prop("Alias")).filter(|n| !n.is_empty()).unwrap_or_else(|| mac.clone());
        let paired = matches!(props.get("Paired").map(|v| &**v), Some(zbus::zvariant::Value::Bool(true)));
        Some(DiscoveredDevice { mac, name, paired })
    }

    /// Pareia, marca como confiável e conecta (equivale a `bluetoothctl pair/trust/connect`).
    /// Bloqueante (o BlueZ pode levar ~15 s): chamar no worker pool.
    pub fn pair_trust_connect(mac: &str) -> Result<(), String> {
        if !Self::has_hardware() {
            return Err("No Bluetooth adapter present".to_string());
        }
        let conn = crate::dbus::get_shared_system_connection()
            .map_err(|e| format!("Failed to connect to system D-Bus: {}", e))?;
        let dev_path = Self::find_device_path(&conn, mac)
            .ok_or_else(|| format!("Device {} not found in BlueZ registry", mac))?;
        let dev = zbus::blocking::Proxy::new(&conn, "org.bluez", dev_path.as_str(), "org.bluez.Device1")
            .map_err(|e| e.to_string())?;
        if let Err(e) = dev.call_method("Pair", &()) {
            if !e.to_string().contains("AlreadyExists") {
                return Err(format!("Pair {}: {}", mac, e));
            }
        }
        dev.set_property("Trusted", true).map_err(|e| format!("Trust {}: {}", mac, e))?;
        dev.call_method("Connect", &()).map_err(|e| format!("Connect {}: {}", mac, e))?;
        Self::invalidate_cache();
        Ok(())
    }

    /// Esquece o dispositivo (`Adapter1.RemoveDevice`), como `bluetoothctl remove`.
    pub fn remove(mac: &str) -> Result<(), String> {
        if !Self::has_hardware() {
            return Err("No Bluetooth adapter present".to_string());
        }
        let conn = crate::dbus::get_shared_system_connection()
            .map_err(|e| format!("Failed to connect to system D-Bus: {}", e))?;
        let dev_path = Self::find_device_path(&conn, mac)
            .ok_or_else(|| format!("Device {} not found in BlueZ registry", mac))?;
        let adapter_path = Self::find_first_adapter_path(&conn).ok_or("No BlueZ adapter")?;
        let adapter = zbus::blocking::Proxy::new(&conn, "org.bluez", adapter_path.as_str(), "org.bluez.Adapter1")
            .map_err(|e| e.to_string())?;
        adapter.call_method("RemoveDevice", &(dev_path,)).map_err(|e| format!("Remove {}: {}", mac, e))?;
        Self::invalidate_cache();
        Ok(())
    }

    /// Toggle Bluetooth controller power state via native BlueZ D-Bus and kernel rfkill.
    pub fn toggle_power() -> bool {
        if !Self::has_hardware() {
            return false;
        }

        let current = Self::status().powered;
        let target = !current;

        // 1. D-Bus BlueZ Adapter1 toggle
        if let Ok(conn) = crate::dbus::get_shared_system_connection() {
            if let Some(adapter_path) = Self::find_first_adapter_path(&conn) {
                if let Ok(adapter_proxy) = zbus::blocking::Proxy::new(
                    &conn,
                    "org.bluez",
                    adapter_path.as_str(),
                    "org.bluez.Adapter1",
                ) {
                    let _ = adapter_proxy.set_property("Powered", target);
                }
            }
        }

        // 2. Direct kernel rfkill control (zero-subprocess)
        if let Ok(entries) = std::fs::read_dir("/sys/class/rfkill") {
            for entry in entries.flatten() {
                let t_path = entry.path().join("type");
                if let Ok(t) = std::fs::read_to_string(t_path) {
                    if t.trim() == "bluetooth" {
                        let state = if target { "0" } else { "1" };
                        let _ = std::fs::write(entry.path().join("soft"), state);
                    }
                }
            }
        }

        Self::invalidate_cache();
        target
    }

    fn invalidate_cache() {
        if let Some(cache_arc) = CACHE.get() {
            if let Ok(mut g) = cache_arc.lock() {
                g.last_update = Instant::now() - Duration::from_secs(10);
            }
        }
    }

    fn find_first_adapter_path(conn: &zbus::blocking::Connection) -> Option<zbus::zvariant::OwnedObjectPath> {
        let proxy = zbus::blocking::Proxy::new(
            conn,
            "org.bluez",
            "/",
            "org.freedesktop.DBus.ObjectManager",
        ).ok()?;

        let objects: HashMap<zbus::zvariant::OwnedObjectPath, HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>> =
            proxy.call_method("GetManagedObjects", &()).ok()?.body().deserialize().ok()?;

        for (path, interfaces) in objects {
            if interfaces.contains_key("org.bluez.Adapter1") {
                return Some(path);
            }
        }
        None
    }

    fn find_device_path(
        conn: &zbus::blocking::Connection,
        mac: &str,
    ) -> Option<zbus::zvariant::OwnedObjectPath> {
        let proxy = zbus::blocking::Proxy::new(
            conn,
            "org.bluez",
            "/",
            "org.freedesktop.DBus.ObjectManager",
        ).ok()?;

        let objects: HashMap<zbus::zvariant::OwnedObjectPath, HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>> =
            proxy.call_method("GetManagedObjects", &()).ok()?.body().deserialize().ok()?;

        for (path, interfaces) in objects {
            if let Some(device_props) = interfaces.get("org.bluez.Device1") {
                if let Some(addr_val) = device_props.get("Address") {
                    if let zbus::zvariant::Value::Str(addr_str) = &**addr_val {
                        if addr_str.as_str().eq_ignore_ascii_case(mac) {
                            return Some(path);
                        }
                    }
                }
            }
        }
        None
    }

    fn query_system_status() -> BluetoothStatus {
        if !Self::has_hardware() {
            return BluetoothStatus::default();
        }

        if let Ok(conn) = crate::dbus::get_shared_system_connection() {
            if let Ok(proxy) = zbus::blocking::Proxy::new(
                &conn,
                "org.bluez",
                "/",
                "org.freedesktop.DBus.ObjectManager",
            ) {
                if let Ok(reply) = proxy.call_method("GetManagedObjects", &()) {
                    if let Ok(objects) = reply.body().deserialize::<HashMap<
                        zbus::zvariant::OwnedObjectPath,
                        HashMap<String, HashMap<String, zbus::zvariant::OwnedValue>>,
                    >>() {
                        let mut powered = true;
                        let mut devices = Vec::new();

                        for (_path, interfaces) in objects {
                            if let Some(adapter_props) = interfaces.get("org.bluez.Adapter1") {
                                if let Some(p_val) = adapter_props.get("Powered") {
                                    if let zbus::zvariant::Value::Bool(b) = &**p_val {
                                        powered = *b;
                                    }
                                }
                            }

                            if let Some(dev_props) = interfaces.get("org.bluez.Device1") {
                                let mut mac = String::new();
                                let mut name = String::new();
                                let mut connected = false;

                                if let Some(addr_val) = dev_props.get("Address") {
                                    if let zbus::zvariant::Value::Str(s) = &**addr_val {
                                        mac = s.as_str().to_string();
                                    }
                                }

                                if let Some(name_val) = dev_props.get("Name").or_else(|| dev_props.get("Alias")) {
                                    if let zbus::zvariant::Value::Str(s) = &**name_val {
                                        name = s.as_str().to_string();
                                    }
                                }

                                if let Some(conn_val) = dev_props.get("Connected") {
                                    if let zbus::zvariant::Value::Bool(b) = &**conn_val {
                                        connected = *b;
                                    }
                                }

                                let mut battery = None;
                                if let Some(bat_props) = interfaces.get("org.bluez.Battery1") {
                                    if let Some(pct_val) = bat_props.get("Percentage") {
                                        match &**pct_val {
                                            zbus::zvariant::Value::U8(pct) => battery = Some(*pct),
                                            zbus::zvariant::Value::U32(pct) => battery = Some(*pct as u8),
                                            zbus::zvariant::Value::I32(pct) => battery = Some(*pct as u8),
                                            _ => {}
                                        }
                                    }
                                }

                                if !mac.is_empty() {
                                    devices.push(BluetoothDevice {
                                        mac,
                                        name: if name.is_empty() { "Bluetooth Device".to_string() } else { name },
                                        connected,
                                        battery,
                                    });
                                }
                            }
                        }

                        // Check rfkill for soft-blocked power status if BlueZ had no adapter
                        if let Ok(entries) = std::fs::read_dir("/sys/class/rfkill") {
                            for entry in entries.flatten() {
                                let t_path = entry.path().join("type");
                                if let Ok(t) = std::fs::read_to_string(t_path) {
                                    if t.trim() == "bluetooth" {
                                        if let Ok(s) = std::fs::read_to_string(entry.path().join("soft")) {
                                            if s.trim() == "1" {
                                                powered = false;
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        return BluetoothStatus { powered, devices };
                    }
                }
            }
        }

        BluetoothStatus::default()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ov<'a>(v: impl Into<zbus::zvariant::Value<'a>>) -> zbus::zvariant::OwnedValue {
        zbus::zvariant::OwnedValue::try_from(v.into()).expect("valor D-Bus")
    }

    #[test]
    fn test_discovered_from_device1_props() {
        let mut props = HashMap::new();
        props.insert("Address".to_string(), ov("AA:BB:CC:DD:EE:01"));
        props.insert("Alias".to_string(), ov("Fone"));
        props.insert("Paired".to_string(), ov(true));
        assert_eq!(
            BluetoothService::discovered_from_props(&props),
            Some(DiscoveredDevice { mac: "AA:BB:CC:DD:EE:01".into(), name: "Fone".into(), paired: true })
        );
        // Sem nome: cai no MAC (o overlay filtra beacons sem nome); sem Paired: não pareado
        let mut bare = HashMap::new();
        bare.insert("Address".to_string(), ov("11:22:33:44:55:66"));
        let d = BluetoothService::discovered_from_props(&bare).expect("dispositivo");
        assert_eq!(d.name, "11:22:33:44:55:66");
        assert!(!d.paired);
        // Sem endereço: descartado
        assert_eq!(BluetoothService::discovered_from_props(&HashMap::new()), None);
    }

    #[test]
    fn test_bluetooth_status_and_devices() {
        let mock = BluetoothStatus::mock();
        assert!(!mock.devices.is_empty());
        assert!(mock.devices.iter().any(|d| !d.mac.is_empty()));

        let status = BluetoothService::status();
        // Hardware query returns gracefully without panic
        let _ = status.powered;
    }
}
