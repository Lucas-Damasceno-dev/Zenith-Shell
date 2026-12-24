//! Ações nativas dos serviços (BlueZ, NetworkManager, PipeWire, MPRIS) expostas em `Zenith.Services`.
//!
//! Substituem `Zenith.spawn("bluetoothctl"|"nmcli"|"wpctl"|"pactl"|"playerctl", ...)` nos overlays.
//! Operações que levam segundos (varredura, pareamento) rodam no worker pool e devolvem `Zenith.Promise`;
//! o resto é instantâneo (fila do worker de áudio ou chamada D-Bus curta).

use std::sync::Arc;

use mlua::prelude::*;

use crate::async_bridge::promise_for_task;
use crate::worker::{TaskOutput, WorkerThreadPool};

/// Nomes das ações com efeito colateral ou leitura de segredos: `LuauRuntime::new_isolated` as torna inertes (testes).
pub const MUTATING_ACTIONS: &[&str] = &[
    "BluetoothScan",
    "BluetoothPair",
    "BluetoothRemove",
    "WifiDisconnect",
    "WifiForget",
    "WifiRescan",
    "WifiGetPassword",
    "wifi_get_password",
    "ConnectHiddenWifi",
    "SetSourceVolume",
    "ToggleSourceMute",
    "SetStreamVolume",
    "ToggleStreamMute",
    "MediaSeek",
    "HyprKeyword",
    "HyprSaveOverrides",
    "HyprReload",
    "ScanWallpapers",
    "RecentFiles",
    "RecentProjects",
    "TrashCount",
    "DominantColor",
    "HyprKeybinds",
    "UsbMount",
    "usb_mount",
    "UsbUnmount",
    "usb_unmount",
    "UsbPowerOff",
    "usb_power_off",
    "EmptyTrash",
    "empty_trash",
];

fn done(res: Result<(), String>) -> Result<TaskOutput, String> {
    res.map(|()| TaskOutput::Empty)
}

/// Registra a função sob o nome PascalCase e o alias snake_case (convenção de `Zenith.Services`).
fn set_both(services: &LuaTable, name: &str, alias: &str, f: LuaFunction) -> LuaResult<()> {
    services.set(name, f.clone())?;
    services.set(alias, f)
}

/// Promise de uma tarefa no pool.
fn submit<F>(lua: &Lua, pool: &Arc<WorkerThreadPool>, f: F) -> LuaResult<LuaTable>
where
    F: FnOnce() -> Result<TaskOutput, String> + Send + 'static,
{
    promise_for_task(lua, pool.submit(f))
}

pub fn setup_native_actions(lua: &Lua, services: &LuaTable, pool: Arc<WorkerThreadPool>) -> LuaResult<()> {
    use zenith_services::{AudioService, BluetoothService, MprisService, NetworkService};

    // ── Bluetooth (BlueZ D-Bus) ────────────────────────────────────────────────
    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, seconds: Option<u64>| {
        submit(lua, &p, move || {
            let devices = BluetoothService::scan(seconds.unwrap_or(8))?;
            serde_json::to_value(devices).map(TaskOutput::Json).map_err(|e| e.to_string())
        })
    })?;
    set_both(services, "BluetoothScan", "bluetooth_scan", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, mac: String| {
        submit(lua, &p, move || done(BluetoothService::pair_trust_connect(&mac)))
    })?;
    set_both(services, "BluetoothPair", "bluetooth_pair", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, mac: String| {
        submit(lua, &p, move || done(BluetoothService::remove(&mac)))
    })?;
    set_both(services, "BluetoothRemove", "bluetooth_remove", f)?;

    // ── Wi-Fi (NetworkManager D-Bus) ───────────────────────────────────────────
    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, id: String| {
        submit(lua, &p, move || done(NetworkService::disconnect(&id)))
    })?;
    set_both(services, "WifiDisconnect", "wifi_disconnect", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, id: String| {
        submit(lua, &p, move || done(NetworkService::forget(&id)))
    })?;
    set_both(services, "WifiForget", "wifi_forget", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, ()| submit(lua, &p, || done(NetworkService::request_scan())))?;
    set_both(services, "WifiRescan", "wifi_rescan", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, ssid: String| {
        submit(lua, &p, move || NetworkService::wifi_get_password(&ssid).map(TaskOutput::Text))
    })?;
    set_both(services, "WifiGetPassword", "wifi_get_password", f)?;

    let f = lua.create_function(|_, (ssid, password): (String, Option<String>)| {
        NetworkService::connect_hidden_wifi_async(&ssid, password.as_deref());
        Ok(())
    })?;
    set_both(services, "ConnectHiddenWifi", "connect_hidden_wifi", f)?;

    // ── Áudio: fonte padrão e streams por aplicativo ───────────────────────────
    let f = lua.create_function(|lua, ()| {
        let s = AudioService::source();
        let t = lua.create_table()?;
        t.set("volume", s.volume)?;
        t.set("muted", s.muted)?;
        t.set("available", s.available)?;
        Ok(t)
    })?;
    set_both(services, "AudioSource", "audio_source", f)?;

    let f = lua.create_function(|_, pct: f64| {
        let _ = AudioService::set_source_volume(pct.clamp(0.0, 150.0) as u8);
        Ok(())
    })?;
    set_both(services, "SetSourceVolume", "set_source_volume", f)?;

    let f = lua.create_function(|_, ()| {
        let _ = AudioService::toggle_source_mute();
        Ok(())
    })?;
    set_both(services, "ToggleSourceMute", "toggle_source_mute", f)?;

    let f = lua.create_function(|lua, ()| {
        let t = lua.create_table()?;
        for (i, s) in AudioService::streams().into_iter().enumerate() {
            let item = lua.create_table()?;
            item.set("id", s.id)?;
            item.set("name", s.name)?;
            item.set("volume", s.volume)?;
            item.set("muted", s.muted)?;
            t.set(i + 1, item)?;
        }
        Ok(t)
    })?;
    set_both(services, "AudioStreams", "audio_streams", f)?;

    let f = lua.create_function(|_, (id, pct): (u32, f64)| {
        let _ = AudioService::set_stream_volume(id, pct.clamp(0.0, 150.0) as u8);
        Ok(())
    })?;
    set_both(services, "SetStreamVolume", "set_stream_volume", f)?;

    let f = lua.create_function(|_, id: u32| {
        let _ = AudioService::toggle_stream_mute(id);
        Ok(())
    })?;
    set_both(services, "ToggleStreamMute", "toggle_stream_mute", f)?;

    // ── MPRIS: posição absoluta (letra sincronizada) ───────────────────────────
    let f = lua.create_function(|_, seconds: f64| {
        let _ = MprisService::set_position(seconds);
        Ok(())
    })?;
    set_both(services, "MediaSeek", "media_seek", f)?;

    // ── Hyprland: opção de config em runtime (`hyprctl keyword` → hl.config no 0.57) ──
    // Não é dispatcher: `Zenith.dispatch("blur", 0)` falha ("unknown dispatcher").
    let f = lua.create_function(|_, (key, value): (String, String)| {
        Ok(zenith_services::HyprlandService::keyword(&key, &value).is_ok())
    })?;
    set_both(services, "HyprKeyword", "hypr_keyword", f)?;

    // Leitura de opção atual do compositor via socket (`j/getoption`)
    let f = lua.create_function(|lua, key: String| {
        let Ok(val) = zenith_services::HyprlandService::get_option(&key) else {
            return Ok(LuaValue::Nil);
        };
        match val {
            serde_json::Value::Bool(b) => Ok(LuaValue::Boolean(b)),
            serde_json::Value::Number(n) => {
                if let Some(i) = n.as_i64() {
                    Ok(LuaValue::Integer(i))
                } else if let Some(fl) = n.as_f64() {
                    Ok(LuaValue::Number(fl))
                } else {
                    Ok(LuaValue::Nil)
                }
            }
            serde_json::Value::String(s) => Ok(LuaValue::String(lua.create_string(&s)?)),
            _ => Ok(LuaValue::Nil),
        }
    })?;
    set_both(services, "HyprGetOption", "hypr_get_option", f)?;

    // Persistência atômica de overrides em ~/.config/hypr/zenith-overrides.lua
    let f = lua.create_function(|_, entries: LuaTable| {
        let mut pairs: Vec<(String, String)> = Vec::new();
        for pair in entries.pairs::<String, String>() {
            let (k, v) = pair?;
            pairs.push((k, v));
        }
        match zenith_services::HyprlandService::write_overrides_lua(&pairs) {
            Ok(_) => Ok((true, None::<String>)),
            Err(e) => Ok((false, Some(e))),
        }
    })?;
    set_both(services, "HyprSaveOverrides", "hypr_save_overrides", f)?;

    // Verifica se ~/.config/hypr/hyprland.lua já referencia zenith-overrides.lua
    let f = lua.create_function(|_, ()| {
        Ok(zenith_services::HyprlandService::is_overrides_wired())
    })?;
    set_both(services, "HyprOverridesWired", "hypr_overrides_wired", f)?;

    // Recarrega a configuração do Hyprland via socket (`reload`)
    let f = lua.create_function(|_, ()| {
        Ok(zenith_services::HyprlandService::reload().is_ok())
    })?;
    set_both(services, "HyprReload", "hypr_reload", f)?;

    // ── Compositor ativo (Hyprland / Niri / Sway / Wayland genérico) ──────────
    let f = lua.create_function(|lua, ()| {
        let info = zenith_services::CompositorService::info();
        let t = lua.create_table()?;
        t.set("kind", info.kind.as_str())?;
        t.set("name", info.name)?;
        t.set("supports_hypr_config", info.supports_hypr_config)?;
        Ok(t)
    })?;
    set_both(services, "Compositor", "compositor", f)?;

    // ── Distribuição Linux & NixOS (/etc/os-release + geração) ────────────────
    let f = lua.create_function(|lua, ()| {
        let info = zenith_services::DistroService::detect();
        let t = lua.create_table()?;
        t.set("id", info.id)?;
        t.set("name", info.name)?;
        t.set("version", info.version)?;
        t.set("is_nixos", info.is_nixos)?;
        t.set("generation", info.generation)?;
        t.set("nixos_config_path", info.nixos_config_path)?;
        Ok(t)
    })?;
    set_both(services, "Distro", "distro", f)?;

    // ── Catálogos nativos em Rust (substituem spawns de python3 / hyprctl / gio) ──
    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, (dir, limit): (Option<String>, Option<usize>)| {
        submit(lua, &p, move || {
            let cat = zenith_services::scan_wallpapers(dir.as_deref(), limit.unwrap_or(0));
            serde_json::to_value(cat).map(TaskOutput::Json).map_err(|e| e.to_string())
        })
    })?;
    set_both(services, "ScanWallpapers", "scan_wallpapers", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, (query, limit): (Option<String>, Option<usize>)| {
        submit(lua, &p, move || {
            let list = zenith_services::recent_files(&query.unwrap_or_default(), limit.unwrap_or(30));
            serde_json::to_value(list).map(TaskOutput::Json).map_err(|e| e.to_string())
        })
    })?;
    set_both(services, "RecentFiles", "recent_files", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, (query, limit): (Option<String>, Option<usize>)| {
        submit(lua, &p, move || {
            let list = zenith_services::recent_projects(&query.unwrap_or_default(), limit.unwrap_or(30));
            serde_json::to_value(list).map(TaskOutput::Json).map_err(|e| e.to_string())
        })
    })?;
    set_both(services, "RecentProjects", "recent_projects", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, ()| {
        submit(lua, &p, move || {
            Ok(TaskOutput::Json(serde_json::Value::from(zenith_services::trash_count() as u64)))
        })
    })?;
    set_both(services, "TrashCount", "trash_count", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, src: String| {
        submit(lua, &p, move || {
            match zenith_services::ImageService::dominant_color_hex(&src) {
                Some(hex) => Ok(TaskOutput::Json(serde_json::Value::String(hex))),
                None => Ok(TaskOutput::Empty),
            }
        })
    })?;
    set_both(services, "DominantColor", "dominant_color", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, ()| {
        submit(lua, &p, move || {
            Ok(TaskOutput::Json(serde_json::Value::String(zenith_services::HyprlandService::keybinds_json())))
        })
    })?;
    set_both(services, "HyprKeybinds", "hypr_keybinds", f)?;

    // ── Ações nativas USB (UDisks2 D-Bus), lixeira e eventos de calendário ────
    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, dev: String| {
        submit(lua, &p, move || {
            zenith_services::UsbService::mount(&dev).map(TaskOutput::Text)
        })
    })?;
    set_both(services, "UsbMount", "usb_mount", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, dev: String| {
        submit(lua, &p, move || done(zenith_services::UsbService::unmount(&dev)))
    })?;
    set_both(services, "UsbUnmount", "usb_unmount", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, dev: String| {
        submit(lua, &p, move || done(zenith_services::UsbService::power_off(&dev)))
    })?;
    set_both(services, "UsbPowerOff", "usb_power_off", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, ()| {
        submit(lua, &p, move || {
            let removed = zenith_services::fs_catalog::empty_trash()?;
            Ok(TaskOutput::Json(serde_json::Value::from(removed as u64)))
        })
    })?;
    set_both(services, "EmptyTrash", "empty_trash", f)?;

    let p = Arc::clone(&pool);
    let f = lua.create_function(move |lua, ()| {
        submit(lua, &p, move || {
            let events = zenith_services::fs_catalog::read_calendar_events();
            serde_json::to_value(events)
                .map(TaskOutput::Json)
                .map_err(|e| e.to_string())
        })
    })?;
    set_both(services, "CalendarEvents", "calendar_events", f)?;

    Ok(())
}
