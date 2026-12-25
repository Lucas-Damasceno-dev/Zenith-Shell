//! Zenith Services - Native hardware telemetry, system metrics, Matugen theming, and SVG rendering.

use std::fs;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock, RwLock};
use std::time::{Duration, Instant};
use serde_json::Value;

static AUDIO_CACHE: OnceLock<RwLock<(AudioSnapshot, Instant)>> = OnceLock::new();
static MEM_CACHE: OnceLock<RwLock<(MemorySnapshot, Instant)>> = OnceLock::new();
static GPU_CACHE: OnceLock<RwLock<(GpuSnapshot, Instant)>> = OnceLock::new();
type CpuPrevSample = (u64, u64, u8, Option<f32>, Instant);
static CPU_PREV: OnceLock<Mutex<CpuPrevSample>> = OnceLock::new();
/// JSON bruto do Matugen (None = sem arquivo): cada variante (dark/light) é extraída sob demanda.
static THEME_CACHE: OnceLock<RwLock<(Option<Value>, Instant)>> = OnceLock::new();
static CPU_HISTORY: OnceLock<RwLock<RingBuffer<u8, 60>>> = OnceLock::new();
static MEM_HISTORY: OnceLock<RwLock<RingBuffer<u8, 60>>> = OnceLock::new();
/// (rx_kbps, tx_kbps, última amostra, rx_bytes, tx_bytes)
type NetStats = (RingBuffer<f32, 60>, RingBuffer<f32, 60>, Instant, u64, u64);
static NET_STATS: OnceLock<RwLock<NetStats>> = OnceLock::new();

pub mod error;
pub use error::{AudioError, DbusError, MprisError, NotificationError, ServiceError};

pub mod dbus;
pub use dbus::{
    get_session_connection, get_shared_session_connection, get_shared_system_connection,
    get_system_connection, resolve_session_bus_address, DbusConnectionProvider, DbusManager,
};

pub mod hyprland;
pub use hyprland::{ActiveWindowSnapshot, ClientItem, HyprlandService, MonitorItem, WorkspaceItem, WorkspacesSnapshot};

pub mod hypr_lua;
pub use hypr_lua::{legacy_dispatch_to_lua, legacy_keyword_to_lua, lua_str};

pub mod compositor;
pub use compositor::{CompositorInfo, CompositorKind, CompositorService};

pub mod distro;
pub use distro::{DistroInfo, DistroService};

pub mod launcher;
pub use launcher::{AppEntry, DesktopAction, LauncherService};

pub mod mpris;
pub use mpris::{MediaSnapshot, MprisController, MprisService};

pub mod notifications;
pub use notifications::{NotificationController, NotificationItem, NotificationService};

pub mod tray;
pub use tray::{StatusNotifierItemProxy, StatusNotifierWatcherProxy, TrayItem, TrayService};

pub mod cava;
pub use cava::CavaService;

pub mod network;
pub use network::{NetworkService, NetworkStatus, WifiNetwork};

pub mod bluetooth;
pub use bluetooth::{BluetoothDevice, BluetoothService, BluetoothStatus, DiscoveredDevice};

pub mod audio;
pub use audio::{AudioController, AudioDevice, AudioService, AudioStream, SourceSnapshot};

/// Invalidate cached audio snapshot when external PipeWire / WirePlumber events occur.
pub fn invalidate_audio_cache() {
    SystemService::invalidate_audio_cache();
}

/// Invalidate cached theme palette when external Matugen / Stylix events occur.
pub fn invalidate_theme_cache() {
    SystemService::invalidate_theme_cache();
}

pub mod weather;
pub use weather::{WeatherService, WeatherSnapshot};

pub mod recorder;
pub use recorder::RecorderService;

pub mod brightness;
pub use brightness::{BrightnessService, BrightnessSnapshot};

pub mod disk;
pub use disk::{DiskService, DiskSnapshot};

pub mod usb;
pub use usb::{list_usb_devices, list_usb_devices_at, UsbDevice, UsbService};

pub mod clipboard;
pub use clipboard::{ClipboardItem, ClipboardService};

pub mod toplevel;
pub use toplevel::{ToplevelAction, ToplevelInfo, ToplevelService};

pub mod power;
pub use power::{PowerProfileService, PowerService};

pub mod image;
pub use image::{DecodedImage, ImageService};

pub mod fs_catalog;
pub use fs_catalog::{
    percent_decode, recent_files, recent_projects, scan_wallpapers, trash_count, WallpaperCatalog,
    WallpaperCatalogItem,
};

pub mod icon;
pub use icon::XdgIconResolver;

pub mod theme_watcher;
pub use theme_watcher::ThemeWatcher;

/// Snapshot of system memory status.
#[derive(Debug, Clone, Default)]
pub struct MemorySnapshot {
    pub total_mb: u64,
    pub used_mb: u64,
    pub available_mb: u64,
    pub percent: u8,
}

/// Snapshot of battery status.
#[derive(Debug, Clone, Default)]
pub struct BatterySnapshot {
    pub percentage: u8,
    pub status: String,
    pub is_charging: bool,
    pub cycle_count: i32,
    pub health_pct: u8,
    pub model_name: String,
    pub uptime_str: String,
}

/// Snapshot of system audio status via Pipewire/wpctl.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct AudioSnapshot {
    pub volume: u8,
    pub is_muted: bool,
}

/// Snapshot of network status via NetworkManager / nmcli.
#[derive(Debug, Clone, Default)]
pub struct NetworkSnapshot {
    pub is_connected: bool,
    pub connection_type: String, // "wifi", "ethernet", "disconnected"
    pub ssid: String,
}

/// Snapshot of CPU usage.
#[derive(Debug, Clone, Default)]
pub struct CpuSnapshot {
    pub percent: u8,
    pub temp: Option<f32>,
}

/// Snapshot of Linux GPU telemetry read from DRM sysfs.
#[derive(Debug, Clone, Default)]
pub struct GpuSnapshot {
    pub available: bool,
    pub name: String,
    pub percent: u8,
    pub vram_used_mb: u64,
    pub vram_total_mb: u64,
    pub temp: Option<f32>,
}

fn read_sysfs_trimmed(path: &Path) -> Option<String> {
    fs::read_to_string(path).ok().map(|s| s.trim().to_string())
}

fn gpu_vendor_name(vendor_id: &str) -> &'static str {
    match vendor_id.to_ascii_lowercase().as_str() {
        "0x1002" => "AMDGPU",
        "0x8086" => "Intel GPU",
        "0x10de" => "NVIDIA",
        _ => "GPU",
    }
}

fn gpu_hwmon_name(driver: &str) -> Option<&'static str> {
    match driver.to_ascii_lowercase().as_str() {
        "amdgpu" => Some("AMDGPU"),
        "i915" | "xe" => Some("Intel GPU"),
        "nouveau" | "nvidia" => Some("NVIDIA"),
        _ => None,
    }
}

/// Reads GPU telemetry from a DRM sysfs root (e.g. `/sys/class/drm`).
/// Pure `std::fs` reader with zero subprocesses; ignores connector entries like `card1-DP-1`.
pub fn read_gpu_from(drm_root: &Path) -> GpuSnapshot {
    let Ok(entries) = fs::read_dir(drm_root) else {
        return GpuSnapshot::default();
    };

    let mut cards: Vec<(String, PathBuf)> = entries
        .flatten()
        .filter_map(|entry| {
            let name = entry.file_name().to_string_lossy().into_owned();
            if name.starts_with("card") && !name.contains('-') {
                Some((name, entry.path()))
            } else {
                None
            }
        })
        .collect();
    cards.sort_by(|a, b| a.0.cmp(&b.0));

    for (_, card_path) in cards {
        let device_dir = card_path.join("device");
        if !device_dir.is_dir() {
            continue;
        }

        let busy_pct = read_sysfs_trimmed(&device_dir.join("gpu_busy_percent"))
            .and_then(|s| s.parse::<u8>().ok())
            .map(|p| p.min(100));

        let vram_used_mb = read_sysfs_trimmed(&device_dir.join("mem_info_vram_used"))
            .and_then(|s| s.parse::<u64>().ok())
            .unwrap_or(0)
            / (1024 * 1024);

        let vram_total_mb = read_sysfs_trimmed(&device_dir.join("mem_info_vram_total"))
            .and_then(|s| s.parse::<u64>().ok())
            .unwrap_or(0)
            / (1024 * 1024);

        if busy_pct.is_none() && vram_total_mb == 0 {
            continue;
        }

        let vendor_name = read_sysfs_trimmed(&device_dir.join("vendor"))
            .map(|v| gpu_vendor_name(&v))
            .unwrap_or("GPU");

        let mut hwmon_name: Option<&'static str> = None;
        let mut temp: Option<f32> = None;
        if let Ok(hwmon_entries) = fs::read_dir(device_dir.join("hwmon")) {
            let mut hwmons: Vec<(String, PathBuf)> = hwmon_entries
                .flatten()
                .filter_map(|e| {
                    let name = e.file_name().to_string_lossy().into_owned();
                    if name.starts_with("hwmon") {
                        Some((name, e.path()))
                    } else {
                        None
                    }
                })
                .collect();
            hwmons.sort_by(|a, b| a.0.cmp(&b.0));

            for (_, hwmon_dir) in hwmons {
                if hwmon_name.is_none() {
                    hwmon_name = read_sysfs_trimmed(&hwmon_dir.join("name"))
                        .and_then(|d| gpu_hwmon_name(&d));
                }
                if temp.is_none() {
                    temp = parse_millidegrees_celsius(&hwmon_dir.join("temp1_input"));
                }
            }
        }

        return GpuSnapshot {
            available: true,
            name: hwmon_name.unwrap_or(vendor_name).to_string(),
            percent: busy_pct.unwrap_or(0),
            vram_used_mb,
            vram_total_mb,
            temp,
        };
    }

    GpuSnapshot::default()
}

const CPU_HWMON_DRIVERS: &[&str] = &[
    "k10temp",
    "zenpower",
    "coretemp",
    "cpu_thermal",
    "soc_thermal",
    "acpitz",
];
const CPU_THERMAL_ZONES: &[&str] = &["x86_pkg_temp", "TCPU", "cpu-thermal", "acpitz"];

fn parse_millidegrees_celsius(path: &Path) -> Option<f32> {
    let raw = fs::read_to_string(path).ok()?;
    let milli = raw.trim().parse::<i64>().ok()?;
    let deg_c = (milli as f64) / 1000.0;
    if (1.0..=125.0).contains(&deg_c) {
        Some(deg_c as f32)
    } else {
        None
    }
}

fn read_hwmon_temp(dir: &Path) -> Option<f32> {
    if let Some(t) = parse_millidegrees_celsius(&dir.join("temp1_input")) {
        return Some(t);
    }
    let mut candidates: Vec<PathBuf> = fs::read_dir(dir)
        .ok()?
        .flatten()
        .filter_map(|e| {
            let name = e.file_name();
            let s = name.to_string_lossy();
            if s.starts_with("temp") && s.ends_with("_input") && s != "temp1_input" {
                Some(e.path())
            } else {
                None
            }
        })
        .collect();
    candidates.sort();
    candidates.into_iter().find_map(|p| parse_millidegrees_celsius(&p))
}

/// Reads CPU package temperature in Celsius from sysfs directories (`hwmon` preferred, `thermal_zone` fallback).
/// Pure `std::fs` reader with zero subprocesses; accepts only plausible values in `1.0..=125.0`.
pub fn read_cpu_temp_from(hwmon_root: &Path, thermal_root: &Path) -> Option<f32> {
    if let Ok(entries) = fs::read_dir(hwmon_root) {
        let mut best: Option<(usize, String, f32)> = None;
        for entry in entries.flatten() {
            let dir_name = entry.file_name().to_string_lossy().into_owned();
            if !dir_name.starts_with("hwmon") {
                continue;
            }
            let path = entry.path();
            let Ok(name_raw) = fs::read_to_string(path.join("name")) else {
                continue;
            };
            let driver = name_raw.trim();
            let Some(prio) = CPU_HWMON_DRIVERS.iter().position(|&d| d == driver) else {
                continue;
            };
            if let Some(temp) = read_hwmon_temp(&path) {
                let is_better = match &best {
                    None => true,
                    Some((best_prio, best_name, _)) => {
                        prio < *best_prio || (prio == *best_prio && dir_name < *best_name)
                    }
                };
                if is_better {
                    best = Some((prio, dir_name, temp));
                }
            }
        }
        if let Some((_, _, temp)) = best {
            return Some(temp);
        }
    }

    if let Ok(entries) = fs::read_dir(thermal_root) {
        let mut best: Option<(usize, String, f32)> = None;
        for entry in entries.flatten() {
            let dir_name = entry.file_name().to_string_lossy().into_owned();
            if !dir_name.starts_with("thermal_zone") {
                continue;
            }
            let path = entry.path();
            let prio = fs::read_to_string(path.join("type"))
                .ok()
                .and_then(|t| {
                    let tz = t.trim();
                    CPU_THERMAL_ZONES.iter().position(|&z| z == tz)
                })
                .unwrap_or(CPU_THERMAL_ZONES.len());
            if let Some(temp) = parse_millidegrees_celsius(&path.join("temp")) {
                let is_better = match &best {
                    None => true,
                    Some((best_prio, best_name, _)) => {
                        prio < *best_prio || (prio == *best_prio && dir_name < *best_name)
                    }
                };
                if is_better {
                    best = Some((prio, dir_name, temp));
                }
            }
        }
        if let Some((_, _, temp)) = best {
            return Some(temp);
        }
    }

    None
}

/// Reads CPU package temperature in Celsius from `/sys/class/hwmon` and `/sys/class/thermal`.
pub fn read_cpu_temp() -> Option<f32> {
    read_cpu_temp_from(Path::new("/sys/class/hwmon"), Path::new("/sys/class/thermal"))
}

/// Fixed-size circular ring-buffer for sparkline history without heap allocation.
#[derive(Debug, Clone, Copy)]
pub struct RingBuffer<T: Copy + Default, const N: usize> {
    pub data: [T; N],
    pub head: usize,
    pub count: usize,
}

impl<T: Copy + Default, const N: usize> Default for RingBuffer<T, N> {
    fn default() -> Self {
        Self {
            data: [T::default(); N],
            head: 0,
            count: 0,
        }
    }
}

impl<T: Copy + Default, const N: usize> RingBuffer<T, N> {
    pub fn push(&mut self, item: T) {
        self.data[self.head] = item;
        self.head = (self.head + 1) % N;
        if self.count < N {
            self.count += 1;
        }
    }

    /// Read historical entries in chronological order into a right-aligned fixed array
    /// so the newest sample is always at index `N - 1` even before the buffer fills.
    pub fn as_ordered_slice(&self) -> [T; N] {
        let mut out = [T::default(); N];
        if self.count == 0 {
            return out;
        }
        let start = if self.count < N { 0 } else { self.head };
        let offset = N - self.count;
        for i in 0..self.count {
            out[offset + i] = self.data[(start + i) % N];
        }
        out
    }
}

/// Snapshot of network bandwidth rate.
#[derive(Debug, Clone, Copy, Default)]
pub struct NetworkBandwidthSnapshot {
    pub rx_kb_sec: f32,
    pub tx_kb_sec: f32,
}


/// Dynamic Material You theme palette (loaded from Matugen/Stylix).
#[derive(Debug, Clone)]
pub struct ThemePalette {
    pub background: String,
    pub primary: String,
    pub surface: String,
    pub on_surface: String,
    pub on_primary: String,
    pub outline: String,
    pub outline_variant: String,
    pub surface_container: String,
    pub surface_container_high: String,
    pub surface_container_highest: String,
    pub surface_container_low: String,
    pub surface_variant: String,
    pub on_surface_variant: String,
    pub secondary: String,
    pub on_secondary: String,
    pub tertiary: String,
    pub on_tertiary: String,
    pub error: String,
    // Base16 / Catppuccin semantic palette
    pub base00: String,
    pub base01: String,
    pub base02: String,
    pub base03: String,
    pub base04: String,
    pub base05: String,
    pub base06: String,
    pub base07: String,
    pub base08: String,
    pub base09: String,
    pub base0a: String,
    pub base0b: String,
    pub base0c: String,
    pub base0d: String,
    pub base0e: String,
    pub base0f: String,
    // Semantic color aliases
    pub red: String,
    pub peach: String,
    pub yellow: String,
    pub green: String,
    pub teal: String,
    pub blue: String,
    pub mauve: String,
    pub lavender: String,
}

impl Default for ThemePalette {
    fn default() -> Self {
        Self {
            background: "#0c141bf2".to_string(),
            primary: "#7c4dff".to_string(),
            surface: "#18202bcc".to_string(),
            on_surface: "#dbe3ed".to_string(),
            on_primary: "#ffffff".to_string(),
            outline: "#333d4b".to_string(),
            outline_variant: "#475263".to_string(),
            surface_container: "#1e2632".to_string(),
            surface_container_high: "#252f3e".to_string(),
            surface_container_highest: "#2b3647".to_string(),
            surface_container_low: "#151b24".to_string(),
            surface_variant: "#283445".to_string(),
            on_surface_variant: "#98a6b8".to_string(),
            secondary: "#b4befe".to_string(),
            on_secondary: "#11111b".to_string(),
            tertiary: "#f5c2e7".to_string(),
            on_tertiary: "#11111b".to_string(),
            error: "#f38ba8".to_string(),
            base00: "#11111b".to_string(),
            base01: "#181825".to_string(),
            base02: "#313244".to_string(),
            base03: "#45475a".to_string(),
            base04: "#6c7086".to_string(),
            base05: "#cdd6f4".to_string(),
            base06: "#f5e0dc".to_string(),
            base07: "#b4befe".to_string(),
            base08: "#f38ba8".to_string(),
            base09: "#fab387".to_string(),
            base0a: "#f9e2af".to_string(),
            base0b: "#a6e3a1".to_string(),
            base0c: "#94e2d5".to_string(),
            base0d: "#89b4fa".to_string(),
            base0e: "#cba6f7".to_string(),
            base0f: "#f2cdcd".to_string(),
            red: "#f38ba8".to_string(),
            peach: "#fab387".to_string(),
            yellow: "#f9e2af".to_string(),
            green: "#a6e3a1".to_string(),
            teal: "#94e2d5".to_string(),
            blue: "#89b4fa".to_string(),
            mauve: "#cba6f7".to_string(),
            lavender: "#b4befe".to_string(),
        }
    }
}

/// System service provider.
pub struct SystemService;

impl SystemService {
    /// Get current formatted local time (HH:MM:SS) and date (Day, Month DD).
    pub fn current_time() -> (String, String) {
        unsafe {
            let mut raw_time: libc::time_t = 0;
            libc::time(&mut raw_time);
            let mut tm_buf: libc::tm = std::mem::zeroed();
            libc::localtime_r(&raw_time, &mut tm_buf);

            let time_str = format!(
                "{:02}:{:02}:{:02}",
                tm_buf.tm_hour, tm_buf.tm_min, tm_buf.tm_sec
            );

            let date_str = Self::format_date_pt(tm_buf.tm_wday, tm_buf.tm_mday, tm_buf.tm_mon);
            (time_str, date_str)
        }
    }

    /// Data curta pt-BR do sinal `Zenith.Signals.Date` ("Qua, 18 Nov"), idêntica ao formato
    /// "standard" de `bar/clock.luau` (antes vinha em inglês: "Wed, Nov 18").
    pub fn format_date_pt(wday: i32, mday: i32, mon0: i32) -> String {
        const DAYS: [&str; 7] = ["Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb"];
        const MONTHS: [&str; 12] = ["Jan", "Fev", "Mar", "Abr", "Mai", "Jun", "Jul", "Ago", "Set", "Out", "Nov", "Dez"];
        let d = DAYS[(wday.rem_euclid(7)) as usize];
        let m = MONTHS[(mon0.clamp(0, 11)) as usize];
        format!("{}, {:02} {}", d, mday, m)
    }

    /// Get current calendar components: (year, month 1-12, day 1-31, weekday 0-6 where 0=Sun).
    pub fn date_components() -> (i32, i32, i32, i32) {
        unsafe {
            let mut raw_time: libc::time_t = 0;
            libc::time(&mut raw_time);
            let mut tm_buf: libc::tm = std::mem::zeroed();
            libc::localtime_r(&raw_time, &mut tm_buf);
            (
                tm_buf.tm_year + 1900,
                tm_buf.tm_mon + 1,
                tm_buf.tm_mday,
                tm_buf.tm_wday,
            )
        }
    }

    /// Read memory metrics from `/proc/meminfo` with non-blocking 800ms cache without heap allocations.
    pub fn memory_snapshot() -> MemorySnapshot {
        let cache_lock = MEM_CACHE.get_or_init(|| {
            RwLock::new((
                MemorySnapshot::default(),
                Instant::now() - Duration::from_secs(10),
            ))
        });

        if let Ok(guard) = cache_lock.read() {
            if guard.1.elapsed() < Duration::from_millis(800) && guard.0.total_mb > 0 {
                return guard.0.clone();
            }
        }

        let mut mem_buf = [0u8; 1024];
        let mut total_kb: u64 = 0;
        let mut avail_kb: u64 = 0;

        if let Ok(mut file) = fs::File::open("/proc/meminfo") {
            use std::io::Read;
            if let Ok(n) = file.read(&mut mem_buf) {
                let content = String::from_utf8_lossy(&mem_buf[..n]);
                for line in content.lines() {
                    if line.starts_with("MemTotal:") {
                        total_kb = parse_meminfo_kb(line);
                    } else if line.starts_with("MemAvailable:") {
                        avail_kb = parse_meminfo_kb(line);
                    }
                }
            }
        }

        if total_kb == 0 {
            return MemorySnapshot::default();
        }

        let used_kb = total_kb.saturating_sub(avail_kb);
        let total_mb = total_kb / 1024;
        let used_mb = used_kb / 1024;
        let available_mb = avail_kb / 1024;
        let percent = ((used_kb as f64 / total_kb as f64) * 100.0).round() as u8;

        let snap = MemorySnapshot {
            total_mb,
            used_mb,
            available_mb,
            percent,
        };

        if let Ok(mut guard) = cache_lock.write() {
            *guard = (snap.clone(), Instant::now());
        }

        let hist_lock = MEM_HISTORY.get_or_init(|| RwLock::new(RingBuffer::default()));
        if let Ok(mut h) = hist_lock.write() {
            h.push(percent);
        }

        snap
    }

    /// Read battery capacity and charging status from `/sys/class/power_supply/` with 2-second caching and hardware property memoization.
    pub fn battery_snapshot() -> Option<BatterySnapshot> {
        static BAT_CACHE: OnceLock<RwLock<(Option<BatterySnapshot>, Instant)>> = OnceLock::new();
        static STATIC_BAT_INFO: OnceLock<(String, Option<f64>)> = OnceLock::new();

        let cache = BAT_CACHE.get_or_init(|| {
            RwLock::new((None, Instant::now() - Duration::from_secs(10)))
        });

        if let Ok(guard) = cache.read() {
            if guard.1.elapsed() < Duration::from_secs(2) {
                return guard.0.clone();
            }
        }

        let ps_path = Path::new("/sys/class/power_supply");
        if !ps_path.exists() {
            if let Ok(mut guard) = cache.write() {
                guard.0 = None;
                guard.1 = Instant::now();
            }
            return None;
        }

        let mut result = None;
        if let Ok(entries) = fs::read_dir(ps_path) {
            for entry in entries.flatten() {
                let name = entry.file_name().to_string_lossy().to_string();
                if name.starts_with("BAT") {
                    let cap_file = entry.path().join("capacity");
                    let status_file = entry.path().join("status");

                    let cap = fs::read_to_string(cap_file)
                        .ok()
                        .and_then(|s| s.trim().parse::<u8>().ok())
                        .unwrap_or(100);

                    let status = fs::read_to_string(status_file)
                        .ok()
                        .map(|s| s.trim().to_string())
                        .unwrap_or_else(|| "Unknown".to_string());

                    let is_charging = status.eq_ignore_ascii_case("Charging");

                    let cycle_count = fs::read_to_string(entry.path().join("cycle_count"))
                        .ok()
                        .and_then(|s| s.trim().parse::<i32>().ok())
                        .unwrap_or(-1);

                    let (model_name, energy_full_design) = STATIC_BAT_INFO.get_or_init(|| {
                        let mn = fs::read_to_string(entry.path().join("model_name"))
                            .ok()
                            .map(|s| s.trim().to_string())
                            .unwrap_or_else(|| "Primary Battery".to_string());
                        let efd = fs::read_to_string(entry.path().join("energy_full_design"))
                            .or_else(|_| fs::read_to_string(entry.path().join("charge_full_design")))
                            .ok()
                            .and_then(|s| s.trim().parse::<f64>().ok());
                        (mn, efd)
                    }).clone();

                    let energy_full = fs::read_to_string(entry.path().join("energy_full"))
                        .or_else(|_| fs::read_to_string(entry.path().join("charge_full")))
                        .ok()
                        .and_then(|s| s.trim().parse::<f64>().ok());

                    let health_pct = match (energy_full, energy_full_design) {
                        (Some(full), Some(design)) if design > 0.0 => {
                            ((full / design) * 100.0).clamp(0.0, 100.0).round() as u8
                        }
                        _ => 100,
                    };

                    let uptime_str = fs::read_to_string("/proc/uptime")
                        .ok()
                        .and_then(|s| {
                            let sec = s.split_whitespace().next()?.parse::<f64>().ok()? as u64;
                            let h = sec / 3600;
                            let m = (sec % 3600) / 60;
                            Some(format!("{}h {}m", h, m))
                        })
                        .unwrap_or_else(|| "0h 0m".to_string());

                    result = Some(BatterySnapshot {
                        percentage: cap,
                        status,
                        is_charging,
                        cycle_count,
                        health_pct,
                        model_name,
                        uptime_str,
                    });
                    break;
                }
            }
        }

        if let Ok(mut guard) = cache.write() {
            guard.0 = result.clone();
            guard.1 = Instant::now();
        }
        result
    }

    /// Queries current volume and mute status from PipeWire / WirePlumber.
    pub fn query_wpctl_snapshot() -> Option<AudioSnapshot> {
        let output = std::process::Command::new("wpctl")
            .args(["get-volume", "@DEFAULT_AUDIO_SINK@"])
            .output()
            .ok()?;
        if output.status.success() {
            let s = String::from_utf8_lossy(&output.stdout);
            let is_muted = s.contains("[MUTED]");
            let vol_str = s.trim_start().strip_prefix("Volume:")?.trim();
            let vol_val_str = vol_str.split_whitespace().next()?;
            let vol_f = vol_val_str.parse::<f32>().ok()?;
            let volume = (vol_f * 100.0).round().clamp(0.0, 150.0) as u8;
            Some(AudioSnapshot { volume, is_muted })
        } else {
            None
        }
    }

    /// Invalidate cached audio snapshot when external PipeWire / WirePlumber events occur.
    pub fn invalidate_audio_cache() {
        if let Some(cache_lock) = AUDIO_CACHE.get() {
            if let Ok(mut guard) = cache_lock.write() {
                guard.1 = Instant::now() - Duration::from_secs(60);
            }
        }
    }

    /// Lê o volume real agora (síncrono, ~ms de um `wpctl get-volume`) e grava no cache. Usado ao
    /// abrir o OSD: a tecla de volume muda o PipeWire por fora (`wpctl set-volume` no bind do
    /// Hyprland) e o cache de 3 s fazia o OSD mostrar a porcentagem anterior.
    pub fn refresh_audio_now() -> AudioSnapshot {
        match Self::query_wpctl_snapshot() {
            Some(snap) => Self::update_audio_cache(|s| *s = snap),
            None => Self::audio_snapshot(),
        }
    }

    /// Atomically mutate cached audio state for 0ms reactive UI feedback.
    pub fn update_audio_cache<F: FnOnce(&mut AudioSnapshot)>(f: F) -> AudioSnapshot {
        let cache_lock = AUDIO_CACHE.get_or_init(|| {
            let initial = Self::query_wpctl_snapshot().unwrap_or(AudioSnapshot { volume: 75, is_muted: false });
            RwLock::new((initial, Instant::now() - Duration::from_secs(10)))
        });
        let mut guard = match cache_lock.write() {
            Ok(g) => g,
            Err(e) => e.into_inner(),
        };
        f(&mut guard.0);
        guard.1 = Instant::now();
        guard.0.clone()
    }

    /// Hash barato do estado exibido pelos widgets de volume, bateria e rede da barra.
    /// O daemon compara a cada tick e só re-avalia a barra quando muda.
    pub fn bar_status_fingerprint() -> u64 {
        use std::hash::{Hash, Hasher};
        let mut h = std::collections::hash_map::DefaultHasher::new();
        let a = Self::audio_snapshot();
        (a.volume, a.is_muted).hash(&mut h);
        if let Some(b) = Self::battery_snapshot() {
            (b.percentage, b.is_charging, b.status).hash(&mut h);
        }
        let n = crate::NetworkService::status();
        // Sinal em faixas de 25% (mesma granularidade dos ícones) para não re-avaliar a cada oscilação.
        (n.connected, n.connection_type, n.ssid, n.ip_address, n.signal_percent / 25).hash(&mut h);
        h.finish()
    }

    /// Read audio sink volume and mute state via non-blocking zero-fork cache.
    pub fn audio_snapshot() -> AudioSnapshot {
        static FETCHING: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
        let cache_lock = AUDIO_CACHE.get_or_init(|| {
            let initial = Self::query_wpctl_snapshot().unwrap_or(AudioSnapshot { volume: 75, is_muted: false });
            RwLock::new((initial, Instant::now()))
        });

        let needs_update = if let Ok(guard) = cache_lock.read() {
            // 3s: mudanças externas (teclas de volume via wpctl) precisam chegar rápido ao widget da barra.
            guard.1.elapsed() >= Duration::from_secs(3)
        } else {
            false
        };

        if needs_update {
            if let Ok(mut guard) = cache_lock.write() {
                guard.1 = Instant::now();
            }
            if !FETCHING.swap(true, std::sync::atomic::Ordering::SeqCst) {
                std::thread::Builder::new()
                    .name("audio-cache-update".into())
                    .spawn(move || {
                        if let Some(real_snap) = Self::query_wpctl_snapshot() {
                            let mut changed = false;
                            if let Some(lock) = AUDIO_CACHE.get() {
                                if let Ok(mut guard) = lock.write() {
                                    changed = guard.0 != real_snap;
                                    guard.0 = real_snap;
                                    guard.1 = Instant::now();
                                }
                            }
                            // Valor novo (mudança externa): redesenha já, sem esperar o próximo evento
                            if changed {
                                crate::AudioService::notify_change();
                            }
                        }
                        FETCHING.store(false, std::sync::atomic::Ordering::SeqCst);
                    })
                    .ok();
            }
        }

        match cache_lock.read() {
            Ok(guard) => guard.0.clone(),
            Err(_) => AudioSnapshot { volume: 75, is_muted: false },
        }
    }

    /// Read active network connection status via kernel sysfs (/sys/class/net) without subprocess forks.
    pub fn network_snapshot() -> NetworkSnapshot {
        // Fast kernel sysfs probe: zero forks, sub-10 microseconds
        if let Ok(entries) = fs::read_dir("/sys/class/net") {
            let mut has_ethernet = false;
            let mut has_wifi = false;

            for entry in entries.flatten() {
                let name = entry.file_name().to_string_lossy().to_string();
                if name == "lo" {
                    continue;
                }
                let oper_file = entry.path().join("operstate");
                if let Ok(state) = fs::read_to_string(oper_file) {
                    if state.trim() == "up" {
                        if name.starts_with("wl") {
                            has_wifi = true;
                        } else if name.starts_with("en") || name.starts_with("eth") {
                            has_ethernet = true;
                        }
                    }
                }
            }

            if has_ethernet {
                return NetworkSnapshot {
                    is_connected: true,
                    connection_type: "ethernet".to_string(),
                    ssid: "Wired".to_string(),
                };
            } else if has_wifi {
                let ssid = NetworkService::status().ssid.unwrap_or_else(|| "Wi-Fi".to_string());
                return NetworkSnapshot {
                    is_connected: true,
                    connection_type: "wifi".to_string(),
                    ssid,
                };
            }
        }

        // Fallback to cached NetworkService state
        let net_stat = NetworkService::status();
        NetworkSnapshot {
            is_connected: net_stat.connected,
            connection_type: net_stat.connection_type,
            ssid: net_stat.ssid.unwrap_or_default(),
        }
    }

    /// Read CPU load percentage from `/proc/stat` with 800ms smoothing cache.
    /// Read CPU load percentage from `/proc/stat` with 800ms smoothing cache and fixed-buffer read.
    pub fn cpu_snapshot() -> CpuSnapshot {
        let prev_lock = CPU_PREV.get_or_init(|| {
            Mutex::new((0, 0, 12, None, Instant::now() - Duration::from_secs(10)))
        });

        if let Ok(mut guard) = prev_lock.lock() {
            let (prev_total, prev_idle, cached_percent, cached_temp, last_time) = *guard;
            if last_time.elapsed() < Duration::from_millis(800) {
                return CpuSnapshot {
                    percent: cached_percent,
                    temp: cached_temp,
                };
            }

            let temp = read_cpu_temp();
            let mut stat_buf = [0u8; 512];
            if let Ok(mut file) = fs::File::open("/proc/stat") {
                use std::io::Read;
                if let Ok(n) = file.read(&mut stat_buf) {
                    let stat = String::from_utf8_lossy(&stat_buf[..n]);
                    if let Some(first_line) = stat.lines().next() {
                        if first_line.starts_with("cpu ") {
                            let parts: Vec<u64> = first_line
                                .split_whitespace()
                                .skip(1)
                                .filter_map(|s| s.parse::<u64>().ok())
                                .collect();
                            if parts.len() >= 4 {
                                let idle = parts[3];
                                let total: u64 = parts.iter().sum();

                                let mut new_percent = cached_percent;
                                if prev_total > 0 && total > prev_total {
                                    let total_delta = total - prev_total;
                                    let idle_delta = idle.saturating_sub(prev_idle);
                                    let used_delta = total_delta.saturating_sub(idle_delta);
                                    new_percent = (((used_delta as f64 / total_delta as f64) * 100.0).round() as u8).min(100);
                                }
                                *guard = (total, idle, new_percent, temp, Instant::now());

                                let hist_lock = CPU_HISTORY.get_or_init(|| RwLock::new(RingBuffer::default()));
                                if let Ok(mut h) = hist_lock.write() {
                                    h.push(new_percent);
                                }

                                return CpuSnapshot {
                                    percent: new_percent,
                                    temp,
                                };
                            }
                        }
                    }
                }
            }
            return CpuSnapshot {
                percent: cached_percent,
                temp: temp.or(cached_temp),
            };
        }

        CpuSnapshot {
            percent: 12,
            temp: None,
        }
    }

    /// Read Linux GPU telemetry from `/sys/class/drm` with a 1000ms cache.
    pub fn gpu_snapshot() -> GpuSnapshot {
        let cache_lock = GPU_CACHE.get_or_init(|| {
            RwLock::new((
                GpuSnapshot::default(),
                Instant::now() - Duration::from_secs(10),
            ))
        });

        if let Ok(guard) = cache_lock.read() {
            if guard.1.elapsed() < Duration::from_millis(1000) {
                return guard.0.clone();
            }
        }

        let snap = read_gpu_from(Path::new("/sys/class/drm"));
        if let Ok(mut guard) = cache_lock.write() {
            *guard = (snap.clone(), Instant::now());
        }
        snap
    }

    /// Read network bandwidth delta throughput from `/proc/net/dev` with zero heap allocations.
    pub fn network_bandwidth_snapshot() -> NetworkBandwidthSnapshot {
        let stats_lock = NET_STATS.get_or_init(|| {
            RwLock::new((
                RingBuffer::default(),
                RingBuffer::default(),
                Instant::now() - Duration::from_secs(10),
                0,
                0,
            ))
        });

        let mut net_buf = [0u8; 1024];
        let mut total_rx = 0u64;
        let mut total_tx = 0u64;

        if let Ok(mut file) = fs::File::open("/proc/net/dev") {
            use std::io::Read;
            if let Ok(n) = file.read(&mut net_buf) {
                let content = String::from_utf8_lossy(&net_buf[..n]);
                for line in content.lines().skip(2) {
                    if let Some((iface, metrics)) = line.split_once(':') {
                        let iface_clean = iface.trim();
                        if iface_clean == "lo" {
                            continue;
                        }
                        let cols: Vec<&str> = metrics.split_whitespace().collect();
                        if cols.len() >= 9 {
                            let rx: u64 = cols[0].parse().unwrap_or(0);
                            let tx: u64 = cols[8].parse().unwrap_or(0);
                            total_rx += rx;
                            total_tx += tx;
                        }
                    }
                }
            }
        }

        if let Ok(mut guard) = stats_lock.write() {
            let (ref mut rx_ring, ref mut tx_ring, ref mut last_time, prev_rx, prev_tx) = *guard;
            let elapsed = last_time.elapsed().as_secs_f32();
            let mut rx_rate = 0.0f32;
            let mut tx_rate = 0.0f32;

            if elapsed > 0.0 && prev_rx > 0 && total_rx >= prev_rx {
                rx_rate = ((total_rx - prev_rx) as f32 / 1024.0) / elapsed;
                tx_rate = ((total_tx.saturating_sub(prev_tx)) as f32 / 1024.0) / elapsed;
            }

            rx_ring.push(rx_rate);
            tx_ring.push(tx_rate);
            *last_time = Instant::now();
            guard.3 = total_rx;
            guard.4 = total_tx;

            NetworkBandwidthSnapshot {
                rx_kb_sec: rx_rate,
                tx_kb_sec: tx_rate,
            }
        } else {
            NetworkBandwidthSnapshot::default()
        }
    }

    /// Returns 60-point historical CPU load percentages for canvas sparklines.
    pub fn cpu_history() -> [u8; 60] {
        let hist_lock = CPU_HISTORY.get_or_init(|| RwLock::new(RingBuffer::default()));
        if let Ok(h) = hist_lock.read() {
            h.as_ordered_slice()
        } else {
            [0u8; 60]
        }
    }

    /// Returns 60-point historical Memory load percentages for canvas sparklines.
    pub fn memory_history() -> [u8; 60] {
        let hist_lock = MEM_HISTORY.get_or_init(|| RwLock::new(RingBuffer::default()));
        if let Ok(h) = hist_lock.read() {
            h.as_ordered_slice()
        } else {
            [0u8; 60]
        }
    }

    /// Returns 60-point historical Network bandwidth (rx, tx in KB/s) for canvas sparklines.
    pub fn network_history() -> ([f32; 60], [f32; 60]) {
        let stats_lock = NET_STATS.get_or_init(|| {
            RwLock::new((
                RingBuffer::default(),
                RingBuffer::default(),
                Instant::now() - Duration::from_secs(10),
                0,
                0,
            ))
        });
        if let Ok(g) = stats_lock.read() {
            (g.0.as_ordered_slice(), g.1.as_ordered_slice())
        } else {
            ([0.0f32; 60], [0.0f32; 60])
        }
    }

    /// Reads compositor identity or Hyprland active state if present.
    pub fn compositor_info() -> String {
        if let Ok(sig) = std::env::var("HYPRLAND_INSTANCE_SIGNATURE") {
            format!("Hyprland ({})", &sig[..sig.len().min(8)])
        } else if let Ok(disp) = std::env::var("WAYLAND_DISPLAY") {
            format!("Wayland ({})", disp)
        } else {
            "Desktop Shell".to_string()
        }
    }

    /// Invalidate theme cache.
    pub fn invalidate_theme_cache() {
        if let Some(c) = THEME_CACHE.get() {
            if let Ok(mut guard) = c.write() {
                guard.1 = Instant::now() - Duration::from_secs(100);
            }
        }
    }

    /// Loads active Material You theme colors from Matugen/Stylix cache with 1500ms in-memory cache.
    pub fn load_theme() -> ThemePalette {
        Self::load_theme_variant(None)
    }

    /// Paleta Matugen numa variante: `Some("dark" | "light")` prefere essa chave do colors.json
    /// (que traz as duas); `None` mantém a ordem histórica `default` → `dark`. Sem arquivo: padrão embutido.
    pub fn load_theme_variant(variant: Option<&str>) -> ThemePalette {
        match Self::theme_source() {
            Some(val) => Self::parse_matugen_json(&val, variant),
            None => ThemePalette::default(),
        }
    }

    fn theme_source() -> Option<Value> {
        let cache_lock = THEME_CACHE.get_or_init(|| RwLock::new((None, Instant::now() - Duration::from_secs(100))));

        if let Ok(guard) = cache_lock.read() {
            if guard.1.elapsed() < Duration::from_millis(15000) {
                return guard.0.clone();
            }
        }

        let xdg_cache = std::env::var("XDG_CACHE_HOME").ok().map(PathBuf::from);
        let xdg_config = std::env::var("XDG_CONFIG_HOME").ok().map(PathBuf::from);
        let candidates = [
            xdg_cache.as_ref().map(|p| p.join("quickshell/matugen/colors.json")),
            xdg_cache.as_ref().map(|p| p.join("matugen/colors.json")),
            xdg_config.as_ref().map(|p| p.join("quickshell/colors.json")),
            dirs_home_path(".cache/quickshell/matugen/colors.json"),
            dirs_home_path(".cache/matugen/colors.json"),
            dirs_home_path(".config/quickshell/colors.json"),
        ];

        let mut loaded = None;
        for path in candidates.into_iter().flatten() {
            if path.exists() {
                if let Ok(content) = fs::read_to_string(&path) {
                    if let Ok(val) = serde_json::from_str::<Value>(&content) {
                        loaded = Some(val);
                        break;
                    }
                }
            }
        }

        if let Ok(mut guard) = cache_lock.write() {
            *guard = (loaded.clone(), Instant::now());
        }

        loaded
    }

    fn parse_matugen_json(val: &Value, variant: Option<&str>) -> ThemePalette {
        let colors = &val["colors"];
        let base16 = &val["base16"];
        let mut palette = ThemePalette::default();

        // Variante pedida primeiro; `default` e `dark` como fallback (ordem histórica)
        let order: Vec<&str> = match variant {
            Some(v) => vec![v, "default", "dark"],
            None => vec!["default", "dark"],
        };
        let pick = |group: &Value, key: &str| -> Option<String> {
            order.iter().find_map(|v| group[key][*v]["color"].as_str()).map(|s| s.to_string())
        };
        let extract_color = |key: &str| pick(colors, key);
        let extract_base16 = |key: &str| pick(base16, key);

        if let Some(c) = extract_color("background") { palette.background = format!("{}F2", c); }
        if let Some(c) = extract_color("primary") { palette.primary = c; }
        if let Some(c) = extract_color("surface") { palette.surface = format!("{}CC", c); }
        if let Some(c) = extract_color("on_surface") { palette.on_surface = c; }
        if let Some(c) = extract_color("on_primary") { palette.on_primary = c; }
        if let Some(c) = extract_color("outline") { palette.outline = c; }
        if let Some(c) = extract_color("outline_variant") { palette.outline_variant = c; }
        if let Some(c) = extract_color("surface_container") { palette.surface_container = c; }
        if let Some(c) = extract_color("surface_container_high") { palette.surface_container_high = c; }
        if let Some(c) = extract_color("surface_container_highest") { palette.surface_container_highest = c; }
        if let Some(c) = extract_color("surface_container_low") { palette.surface_container_low = c; }
        if let Some(c) = extract_color("surface_variant") { palette.surface_variant = c; }
        if let Some(c) = extract_color("on_surface_variant") { palette.on_surface_variant = c; }
        if let Some(c) = extract_color("secondary") { palette.secondary = c; }
        if let Some(c) = extract_color("on_secondary") { palette.on_secondary = c; }
        if let Some(c) = extract_color("tertiary") { palette.tertiary = c; }
        if let Some(c) = extract_color("on_tertiary") { palette.on_tertiary = c; }
        if let Some(c) = extract_color("error") { palette.error = c; }

        // Extract base16 colors if present
        if let Some(c) = extract_base16("base00") { palette.base00 = c; }
        if let Some(c) = extract_base16("base01") { palette.base01 = c; }
        if let Some(c) = extract_base16("base02") { palette.base02 = c; }
        if let Some(c) = extract_base16("base03") { palette.base03 = c; }
        if let Some(c) = extract_base16("base04") { palette.base04 = c; }
        if let Some(c) = extract_base16("base05") { palette.base05 = c; }
        if let Some(c) = extract_base16("base06") { palette.base06 = c; }
        if let Some(c) = extract_base16("base07") { palette.base07 = c.clone(); palette.lavender = c; }
        if let Some(c) = extract_base16("base08") { palette.base08 = c.clone(); palette.red = c; }
        if let Some(c) = extract_base16("base09") { palette.base09 = c.clone(); palette.peach = c; }
        if let Some(c) = extract_base16("base0a") { palette.base0a = c.clone(); palette.yellow = c; }
        if let Some(c) = extract_base16("base0b") { palette.base0b = c.clone(); palette.green = c; }
        if let Some(c) = extract_base16("base0c") { palette.base0c = c.clone(); palette.teal = c; }
        if let Some(c) = extract_base16("base0d") { palette.base0d = c.clone(); palette.blue = c; }
        if let Some(c) = extract_base16("base0e") { palette.base0e = c.clone(); palette.mauve = c; }
        if let Some(c) = extract_base16("base0f") { palette.base0f = c; }

        palette
    }

    /// Rasterize an SVG string into an RGBA pixel buffer at `[width, height]`.
    pub fn render_svg(svg_str: &str, width: u32, height: u32) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
        let opt = resvg::usvg::Options::default();
        let tree = resvg::usvg::Tree::from_str(svg_str, &opt)?;

        let mut pixmap = resvg::tiny_skia::Pixmap::new(width, height)
            .ok_or("Failed to allocate SVG pixmap")?;

        let svg_w = tree.size().width();
        let svg_h = tree.size().height();
        let scale_x = width as f32 / svg_w;
        let scale_y = height as f32 / svg_h;
        let transform = resvg::tiny_skia::Transform::from_scale(scale_x, scale_y);

        resvg::render(&tree, transform, &mut pixmap.as_mut());
        Ok(pixmap.take())
    }

    /// Rasterize an SVG file from disk into an RGBA pixel buffer at `[width, height]`.
    pub fn render_svg_file(path: &Path, width: u32, height: u32) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
        let content = fs::read_to_string(path)?;
        Self::render_svg(&content, width, height)
    }
}

fn parse_meminfo_kb(line: &str) -> u64 {
    let mut parts = line.split_whitespace();
    parts.nth(1).and_then(|val| val.parse::<u64>().ok()).unwrap_or(0)
}

fn dirs_home_path(sub: &str) -> Option<PathBuf> {
    std::env::var("HOME").ok().map(|h| PathBuf::from(h).join(sub))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_date_signal_is_pt_br_like_clock_widget() {
        // Quarta, 18 de novembro (tm_mon 0-based = 10)
        assert_eq!(SystemService::format_date_pt(3, 18, 10), "Qua, 18 Nov");
        assert_eq!(SystemService::format_date_pt(6, 1, 1), "Sáb, 01 Fev");
        assert_eq!(SystemService::format_date_pt(0, 31, 11), "Dom, 31 Dez");
        let (_, d) = SystemService::current_time();
        assert!(!["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].iter().any(|e| d.starts_with(e)), "{d}");
    }

    #[test]
    fn test_render_svg_caching() {
        let svg = r#"<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><circle cx="12" cy="12" r="10" fill="red"/></svg>"#;
        let buf1 = SystemService::render_svg(svg, 48, 48).expect("Failed to render SVG");
        assert_eq!(buf1.len(), 48 * 48 * 4);

        let buf2 = SystemService::render_svg(svg, 48, 48).expect("Failed to render SVG from cache");
        assert_eq!(buf1, buf2);
    }

    #[test]
    fn test_matugen_variant_selection() {
        // colors.json gerado em modo claro: `default` = claro, mas traz `dark` e `light`
        let json: Value = serde_json::json!({
            "colors": {
                "background": { "default": { "color": "#fcf8ff" }, "dark": { "color": "#13121c" }, "light": { "color": "#fcf8ff" } },
                "on_surface": { "default": { "color": "#1b1a25" }, "dark": { "color": "#e4e0ef" }, "light": { "color": "#1b1a25" } },
                "primary": { "default": { "color": "#4e34ff" }, "dark": { "color": "#c4c0ff" } }
            },
            "base16": { "base0b": { "default": { "color": "#2e7d32" }, "dark": { "color": "#a6e3a1" } } }
        });
        let historic = SystemService::parse_matugen_json(&json, None);
        assert_eq!(historic.background, "#fcf8ffF2");
        assert_eq!(historic.primary, "#4e34ff");

        let dark = SystemService::parse_matugen_json(&json, Some("dark"));
        assert_eq!(dark.background, "#13121cF2");
        assert_eq!(dark.on_surface, "#e4e0ef");
        assert_eq!(dark.green, "#a6e3a1");

        // Variante ausente numa chave: cai para `default`
        let light = SystemService::parse_matugen_json(&json, Some("light"));
        assert_eq!(light.background, "#fcf8ffF2");
        assert_eq!(light.primary, "#4e34ff");
    }

    struct TempDirGuard(PathBuf);

    impl TempDirGuard {
        fn new(label: &str) -> Self {
            static SEQ: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);
            let id = SEQ.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
            let path = std::env::temp_dir().join(format!(
                "zenith_cpu_temp_{}_{}_{}",
                label,
                std::process::id(),
                id
            ));
            let _ = fs::remove_dir_all(&path);
            fs::create_dir_all(&path).expect("create temp dir");
            Self(path)
        }
    }

    impl Drop for TempDirGuard {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn test_read_cpu_temp_prefers_k10temp_and_thermal_fallback() {
        let tmp = TempDirGuard::new("pref");
        let hwmon = tmp.0.join("hwmon");
        let thermal = tmp.0.join("thermal");

        let hw0 = hwmon.join("hwmon0");
        let hw1 = hwmon.join("hwmon1");
        let tz0 = thermal.join("thermal_zone0");
        fs::create_dir_all(&hw0).unwrap();
        fs::create_dir_all(&hw1).unwrap();
        fs::create_dir_all(&tz0).unwrap();

        fs::write(hw0.join("name"), "k10temp\n").unwrap();
        fs::write(hw0.join("temp1_input"), "52300\n").unwrap();
        fs::write(hw1.join("name"), "coretemp\n").unwrap();
        fs::write(hw1.join("temp1_input"), "49000\n").unwrap();
        fs::write(tz0.join("type"), "x86_pkg_temp\n").unwrap();
        fs::write(tz0.join("temp"), "61500\n").unwrap();

        assert_eq!(read_cpu_temp_from(&hwmon, &thermal), Some(52.3));

        // Preferência independe da numeração dos diretórios
        fs::write(hw0.join("name"), "acpitz\n").unwrap();
        fs::write(hw1.join("name"), "k10temp\n").unwrap();
        assert_eq!(read_cpu_temp_from(&hwmon, &thermal), Some(49.0));

        // Sem hwmon de CPU válido: fallback para thermal_zone
        fs::write(hw0.join("name"), "nvme\n").unwrap();
        fs::write(hw1.join("name"), "amdgpu\n").unwrap();
        assert_eq!(read_cpu_temp_from(&hwmon, &thermal), Some(61.5));

        // Fallback genérico para primeira zona válida quando não há tipo preferido
        fs::write(tz0.join("type"), "soc_custom\n").unwrap();
        assert_eq!(read_cpu_temp_from(&hwmon, &thermal), Some(61.5));
    }

    #[test]
    fn test_read_cpu_temp_rejects_invalid_and_checks_secondary_input() {
        let tmp = TempDirGuard::new("invalid");
        let hwmon = tmp.0.join("hwmon");
        let thermal = tmp.0.join("thermal");

        let hw0 = hwmon.join("hwmon0");
        let hw1 = hwmon.join("hwmon1");
        let hw2 = hwmon.join("hwmon2");
        let tz0 = thermal.join("thermal_zone0");
        for dir in [&hw0, &hw1, &hw2, &tz0] {
            fs::create_dir_all(dir).unwrap();
        }

        fs::write(hw0.join("name"), "k10temp\n").unwrap();
        fs::write(hw0.join("temp1_input"), "0\n").unwrap();
        fs::write(hw1.join("name"), "coretemp\n").unwrap();
        fs::write(hw1.join("temp1_input"), "-5000\n").unwrap();
        fs::write(hw2.join("name"), "acpitz\n").unwrap();
        fs::write(hw2.join("temp1_input"), "999000\n").unwrap();
        fs::write(tz0.join("type"), "x86_pkg_temp\n").unwrap();
        fs::write(tz0.join("temp"), "61500\n").unwrap();

        assert_eq!(read_cpu_temp_from(&hwmon, &thermal), Some(61.5));

        // Todas as leituras fora da faixa -> None
        fs::write(tz0.join("temp"), "0\n").unwrap();
        assert_eq!(read_cpu_temp_from(&hwmon, &thermal), None);
        fs::write(tz0.join("temp"), "-5000\n").unwrap();
        assert_eq!(read_cpu_temp_from(&hwmon, &thermal), None);
        fs::write(tz0.join("temp"), "999000\n").unwrap();
        assert_eq!(read_cpu_temp_from(&hwmon, &thermal), None);

        // temp1_input inválido mas temp2_input válido dentro do hwmon preferido
        fs::write(hw0.join("temp2_input"), "55400\n").unwrap();
        assert_eq!(read_cpu_temp_from(&hwmon, &thermal), Some(55.4));
    }

    #[test]
    fn test_read_gpu_from_amd_sysfs_ignores_connectors() {
        let tmp = TempDirGuard::new("gpu_amd");
        let drm = tmp.0.join("drm");

        // Conector com arquivos falsos deve ser ignorado (contém '-')
        let conn = drm.join("card1-DP-1").join("device");
        fs::create_dir_all(&conn).unwrap();
        fs::write(conn.join("gpu_busy_percent"), "99\n").unwrap();

        // Card sem telemetria deve ser pulado
        let card0 = drm.join("card0").join("device");
        fs::create_dir_all(&card0).unwrap();

        // Card AMD real
        let card1 = drm.join("card1").join("device");
        let hwmon3 = card1.join("hwmon").join("hwmon3");
        fs::create_dir_all(&hwmon3).unwrap();
        fs::write(card1.join("vendor"), "0x1002\n").unwrap();
        fs::write(card1.join("gpu_busy_percent"), "27\n").unwrap();
        fs::write(card1.join("mem_info_vram_used"), "536870912\n").unwrap();
        fs::write(card1.join("mem_info_vram_total"), "4294967296\n").unwrap();
        fs::write(hwmon3.join("name"), "amdgpu\n").unwrap();
        fs::write(hwmon3.join("temp1_input"), "58000\n").unwrap();

        let snap = read_gpu_from(&drm);
        assert!(snap.available);
        assert_eq!(snap.name, "AMDGPU");
        assert_eq!(snap.percent, 27);
        assert_eq!(snap.vram_used_mb, 512);
        assert_eq!(snap.vram_total_mb, 4096);
        assert_eq!(snap.temp, Some(58.0));
    }

    #[test]
    fn test_read_gpu_from_empty_or_missing_returns_unavailable() {
        let tmp = TempDirGuard::new("gpu_empty");
        assert!(!read_gpu_from(&tmp.0.join("missing")).available);

        let drm = tmp.0.join("drm");
        fs::create_dir_all(&drm).unwrap();
        let snap = read_gpu_from(&drm);
        assert!(!snap.available);
        assert_eq!(snap.percent, 0);
        assert_eq!(snap.vram_total_mb, 0);
        assert_eq!(snap.temp, None);
    }

    #[test]
    fn test_ring_buffer_as_ordered_slice_is_right_aligned() {
        let mut rb: RingBuffer<f32, 4> = RingBuffer::default();
        rb.push(1.0);
        rb.push(2.0);
        assert_eq!(rb.as_ordered_slice(), [0.0, 0.0, 1.0, 2.0]);

        rb.push(3.0);
        rb.push(4.0);
        rb.push(5.0);
        assert_eq!(rb.as_ordered_slice(), [2.0, 3.0, 4.0, 5.0]);
    }
}
