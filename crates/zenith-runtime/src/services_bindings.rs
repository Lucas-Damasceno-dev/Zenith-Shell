//! Bindings de `Zenith.Services` e `Zenith.Theme` extraídos de `lib.rs` para modularidade.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, PoisonError, RwLock};

use mlua::prelude::*;

use crate::storage::StorageEngine;

pub(crate) fn register_services_bindings(
    lua: &Lua,
    zenith_table: &LuaTable,
    storage: &Arc<StorageEngine>,
    current_geometry: &Arc<RwLock<(u32, u32)>>,
    current_output: &Arc<RwLock<String>>,
    is_idle: &Arc<AtomicBool>,
) -> LuaResult<()> {
    let services_table = lua.create_table()?;

    let time_fn = lua.create_function(|_, ()| {
        let (time_str, date_str) = zenith_services::SystemService::current_time();
        Ok((time_str, date_str))
    })?;
    services_table.set("time", time_fn)?;

    let date_fn = lua.create_function(|lua, ()| {
        let (year, month, day, weekday) = zenith_services::SystemService::date_components();
        let tbl = lua.create_table()?;
        tbl.set("year", year)?;
        tbl.set("month", month)?;
        tbl.set("day", day)?;
        tbl.set("weekday", weekday)?;
        Ok(tbl)
    })?;
    services_table.set("date", date_fn)?;

    let memory_fn = lua.create_function(|lua, ()| {
        let snap = zenith_services::SystemService::memory_snapshot();
        let tbl = lua.create_table()?;
        tbl.set("total_mb", snap.total_mb)?;
        tbl.set("used_mb", snap.used_mb)?;
        tbl.set("available_mb", snap.available_mb)?;
        tbl.set("percent", snap.percent)?;
        Ok(tbl)
    })?;
    services_table.set("memory", memory_fn.clone())?;
    services_table.set("Memory", memory_fn)?;

    let battery_fn = lua.create_function(|lua, ()| {
        if let Some(bat) = zenith_services::SystemService::battery_snapshot() {
            let tbl = lua.create_table()?;
            tbl.set("percentage", bat.percentage)?;
            tbl.set("percent", bat.percentage)?;
            tbl.set("status", bat.status)?;
            tbl.set("charging", bat.is_charging)?;
            tbl.set("is_charging", bat.is_charging)?;
            tbl.set("cycle_count", bat.cycle_count)?;
            tbl.set("health_pct", bat.health_pct)?;
            tbl.set("model_name", bat.model_name)?;
            tbl.set("uptime_str", bat.uptime_str)?;
            Ok(Some(tbl))
        } else {
            Ok(None)
        }
    })?;
    services_table.set("battery", battery_fn.clone())?;
    services_table.set("Battery", battery_fn)?;

    let compositor_fn = lua.create_function(|_, ()| {
        Ok(zenith_services::SystemService::compositor_info())
    })?;
    services_table.set("compositor", compositor_fn)?;

    let audio_fn = lua.create_function(|lua, ()| {
        let snap = zenith_services::SystemService::audio_snapshot();
        let tbl = lua.create_table()?;
        tbl.set("volume", snap.volume)?;
        tbl.set("is_muted", snap.is_muted)?;
        tbl.set("muted", snap.is_muted)?;
        Ok(tbl)
    })?;
    services_table.set("audio", audio_fn.clone())?;
    services_table.set("Audio", audio_fn)?;

    let network_fn = lua.create_function(|lua, ()| {
        let snap = zenith_services::SystemService::network_snapshot();
        let tbl = lua.create_table()?;
        tbl.set("connected", snap.is_connected)?;
        tbl.set("is_connected", snap.is_connected)?;
        tbl.set("type", snap.connection_type)?;
        tbl.set("ssid", snap.ssid)?;
        Ok(tbl)
    })?;
    services_table.set("network", network_fn)?;

    let cpu_fn = lua.create_function(|lua, ()| {
        let snap = zenith_services::SystemService::cpu_snapshot();
        let tbl = lua.create_table()?;
        tbl.set("percent", snap.percent)?;
        if let Some(temp) = snap.temp {
            tbl.set("temp", temp)?;
        }
        Ok(tbl)
    })?;
    services_table.set("cpu", cpu_fn.clone())?;
    services_table.set("Cpu", cpu_fn)?;

    let gpu_fn = lua.create_function(|lua, ()| {
        let snap = zenith_services::SystemService::gpu_snapshot();
        let tbl = lua.create_table()?;
        tbl.set("available", snap.available)?;
        tbl.set("name", snap.name)?;
        tbl.set("percent", snap.percent)?;
        tbl.set("vram_used_mb", snap.vram_used_mb)?;
        tbl.set("vram_total_mb", snap.vram_total_mb)?;
        if let Some(temp) = snap.temp {
            tbl.set("temp", temp)?;
        }
        Ok(tbl)
    })?;
    services_table.set("gpu", gpu_fn.clone())?;
    services_table.set("Gpu", gpu_fn)?;

    let net_stats_fn = lua.create_function(|lua, ()| {
        let snap = zenith_services::SystemService::network_bandwidth_snapshot();
        let (rx_hist, tx_hist) = zenith_services::SystemService::network_history();
        let tbl = lua.create_table()?;
        tbl.set("rx_kbps", snap.rx_kb_sec)?;
        tbl.set("tx_kbps", snap.tx_kb_sec)?;

        let rx_slice = &rx_hist[rx_hist.len().saturating_sub(20)..];
        let rx_tbl = lua.create_table_with_capacity(rx_slice.len(), 0)?;
        for (i, &val) in rx_slice.iter().enumerate() {
            rx_tbl.raw_set(i + 1, val)?;
        }
        tbl.set("rx_history", rx_tbl)?;

        let tx_slice = &tx_hist[tx_hist.len().saturating_sub(20)..];
        let tx_tbl = lua.create_table_with_capacity(tx_slice.len(), 0)?;
        for (i, &val) in tx_slice.iter().enumerate() {
            tx_tbl.raw_set(i + 1, val)?;
        }
        tbl.set("tx_history", tx_tbl)?;
        Ok(tbl)
    })?;
    services_table.set("net_stats", net_stats_fn.clone())?;
    services_table.set("NetStats", net_stats_fn)?;

    // Theme palette query with VM-level table memoization
    let theme_fn = lua.create_function(|lua, variant: Option<String>| {
        let variant = variant.filter(|v| v == "dark" || v == "light");
        let cache_key = match variant.as_deref() {
            Some(v) => format!("__zenith_cached_theme_{}", v),
            None => "__zenith_cached_theme".to_string(),
        };
        if let Ok(cached) = lua.globals().get::<LuaTable>(cache_key.as_str()) {
            return Ok(cached);
        }
        let palette = zenith_services::SystemService::load_theme_variant(variant.as_deref());
        let tbl = lua.create_table()?;
        tbl.set("background", palette.background)?;
        tbl.set("primary", palette.primary.clone())?;
        tbl.set("surface", palette.surface)?;
        tbl.set("on_surface", palette.on_surface)?;
        tbl.set("on_primary", palette.on_primary)?;
        tbl.set("outline", palette.outline)?;
        tbl.set("outline_variant", palette.outline_variant)?;
        tbl.set("surface_container", palette.surface_container.clone())?;
        tbl.set("surface_container_high", palette.surface_container_high)?;
        tbl.set("surface_container_highest", palette.surface_container_highest)?;
        tbl.set("surface_container_low", palette.surface_container_low)?;
        tbl.set("surface_variant", palette.surface_variant)?;
        tbl.set("on_surface_variant", palette.on_surface_variant)?;
        tbl.set("secondary", palette.secondary)?;
        tbl.set("on_secondary", palette.on_secondary)?;
        tbl.set("tertiary", palette.tertiary)?;
        tbl.set("on_tertiary", palette.on_tertiary)?;
        tbl.set("error", palette.error.clone())?;
        tbl.set("primary_container", palette.surface_container)?;
        tbl.set("base00", palette.base00)?;
        tbl.set("base01", palette.base01)?;
        tbl.set("base02", palette.base02)?;
        tbl.set("base03", palette.base03)?;
        tbl.set("base04", palette.base04)?;
        tbl.set("base05", palette.base05)?;
        tbl.set("base06", palette.base06)?;
        tbl.set("base07", palette.base07)?;
        tbl.set("base08", palette.base08)?;
        tbl.set("base09", palette.base09)?;
        tbl.set("base0a", palette.base0a)?;
        tbl.set("base0b", palette.base0b)?;
        tbl.set("base0c", palette.base0c)?;
        tbl.set("base0d", palette.base0d)?;
        tbl.set("base0e", palette.base0e)?;
        tbl.set("base0f", palette.base0f)?;
        tbl.set("red", palette.red)?;
        tbl.set("peach", palette.peach)?;
        tbl.set("yellow", palette.yellow)?;
        tbl.set("green", palette.green)?;
        tbl.set("teal", palette.teal)?;
        tbl.set("blue", palette.blue)?;
        tbl.set("mauve", palette.mauve)?;
        tbl.set("lavender", palette.lavender)?;
        let _ = lua.globals().set(cache_key.as_str(), tbl.clone());
        Ok(tbl)
    })?;
    services_table.set("theme", theme_fn.clone())?;

    let render_svg_fn = lua.create_function(|_, (svg_str, w, h): (String, u32, u32)| {
        match zenith_services::SystemService::render_svg(&svg_str, w, h) {
            Ok(bytes) => Ok(Some(bytes.len())),
            Err(e) => {
                tracing::error!("SVG render error: {}", e);
                Ok(None)
            }
        }
    })?;
    services_table.set("render_svg", render_svg_fn.clone())?;
    services_table.set("RenderSvg", render_svg_fn)?;

    let render_svg_file_fn = lua.create_function(|_, (path, w, h): (String, u32, u32)| {
        match zenith_services::SystemService::render_svg_file(std::path::Path::new(&path), w, h) {
            Ok(bytes) => Ok(Some(bytes.len())),
            Err(e) => {
                tracing::error!("SVG file render error: {}", e);
                Ok(None)
            }
        }
    })?;
    services_table.set("render_svg_file", render_svg_file_fn.clone())?;
    services_table.set("RenderSvgFile", render_svg_file_fn)?;

    // Compositor Workspaces service (Hyprland / Niri / Sway)
    let workspaces_fn = lua.create_function(|lua, ()| {
        let snap = zenith_services::CompositorService::workspaces();
        let tbl = lua.create_table()?;
        tbl.set("active", snap.active)?;
        let ws_tbl = lua.create_table()?;
        for (i, ws) in snap.workspaces.into_iter().enumerate() {
            let item = lua.create_table()?;
            let visible = snap.visible_by_monitor.get(&ws.monitor).map_or(ws.active, |id| *id == ws.id);
            item.set("visible", visible)?;
            item.set("id", ws.id)?;
            item.set("name", ws.name)?;
            item.set("monitor", ws.monitor)?;
            item.set("active", ws.active)?;
            item.set("urgent", ws.urgent)?;
            item.set("windows", ws.windows)?;
            ws_tbl.raw_set(i + 1, item)?;
        }
        tbl.set("workspaces", ws_tbl)?;
        Ok(tbl)
    })?;
    services_table.set("Workspaces", workspaces_fn.clone())?;
    services_table.set("workspaces", workspaces_fn)?;

    let active_window_fn = lua.create_function(|lua, ()| {
        let snap = zenith_services::CompositorService::active_window();
        let tbl = lua.create_table()?;
        tbl.set("title", snap.title)?;
        tbl.set("class", snap.class)?;
        tbl.set("address", snap.address)?;
        Ok(tbl)
    })?;
    services_table.set("ActiveWindow", active_window_fn.clone())?;
    services_table.set("active_window", active_window_fn.clone())?;
    services_table.set("activewindow", active_window_fn)?;

    let clients_fn = lua.create_function(|lua, ()| {
        let list = zenith_services::CompositorService::clients();
        let active_addr = zenith_services::CompositorService::active_window().address;
        let active_clean = active_addr.trim_start_matches("0x");
        let tbl = lua.create_table()?;
        for (idx, c) in list.into_iter().enumerate() {
            let item = lua.create_table()?;
            let c_clean = c.address.trim_start_matches("0x");
            let is_focused = !active_clean.is_empty() && c_clean.eq_ignore_ascii_case(active_clean);
            item.set("focused", is_focused)?;
            item.set("address", c.address)?;
            item.set("title", c.title)?;
            item.set("class", c.class)?;
            item.set("initial_class", c.initial_class)?;
            item.set("workspace_id", c.workspace_id)?;
            item.set("workspace_name", c.workspace_name)?;
            item.set("floating", c.floating)?;
            item.set("fullscreen", c.fullscreen)?;
            item.set("pid", c.pid)?;
            item.set("x", c.at.0)?;
            item.set("y", c.at.1)?;
            item.set("width", c.size.0)?;
            item.set("height", c.size.1)?;
            tbl.set(idx + 1, item)?;
        }
        Ok(tbl)
    })?;
    services_table.set("Clients", clients_fn.clone())?;
    services_table.set("clients", clients_fn)?;

    let focus_window_fn = lua.create_function(|_, address: String| {
        let _ = zenith_services::CompositorService::focus_window(&address);
        Ok(())
    })?;
    services_table.set("FocusWindow", focus_window_fn.clone())?;
    services_table.set("focus_window", focus_window_fn.clone())?;
    zenith_table.set("focus_window", focus_window_fn)?;

    let gaps_fn = lua.create_function(|lua, ()| {
        let gaps = zenith_services::HyprlandService::gaps_out();
        let tbl = lua.create_table()?;
        tbl.set("gaps_out", gaps)?;
        tbl.set("gaps_in", (gaps / 2).max(4))?;
        Ok(tbl)
    })?;
    services_table.set("HyprlandGaps", gaps_fn.clone())?;
    services_table.set("hyprland_gaps", gaps_fn)?;

    // Wayland Outputs service (Multi-compositor: Hyprland / Niri / Sway + x/y origin)
    let outputs_fn = lua.create_function(|lua, ()| {
        let monitors = zenith_services::CompositorService::monitors();
        let tbl = lua.create_table()?;
        for (idx, mon) in monitors.into_iter().enumerate() {
            let out = lua.create_table()?;
            out.set("id", mon.id)?;
            out.set("name", mon.name)?;
            out.set("width", mon.width)?;
            out.set("height", mon.height)?;
            out.set("refresh_rate", mon.refresh_rate)?;
            out.set("scale", mon.scale)?;
            out.set("focused", mon.focused)?;
            out.set("x", mon.x)?;
            out.set("y", mon.y)?;
            tbl.set(idx + 1, out)?;
        }
        Ok(tbl)
    })?;
    services_table.set("Outputs", outputs_fn.clone())?;
    services_table.set("outputs", outputs_fn)?;

    let geom_clone2 = current_geometry.clone();
    let co_clone4 = current_output.clone();
    let svc_screen_fn = lua.create_function(move |lua, ()| {
        let tbl = lua.create_table()?;
        let (w, h) = *geom_clone2.read().unwrap_or_else(PoisonError::into_inner);
        tbl.set("name", co_clone4.read().unwrap_or_else(PoisonError::into_inner).clone())?;
        tbl.set("width", w)?;
        tbl.set("height", h)?;
        Ok(tbl)
    })?;
    services_table.set("Screen", svc_screen_fn.clone())?;
    services_table.set("screen", svc_screen_fn)?;

    let launcher_fn = lua.create_function(|lua, (query, limit): (Option<String>, Option<usize>)| {
        let q = query.unwrap_or_default();
        let lim = limit.unwrap_or(30);
        let apps = zenith_services::LauncherService::search(&q, lim);
        let tbl = lua.create_table_with_capacity(apps.len(), 0)?;
        for (idx, app) in apps.into_iter().enumerate() {
            let app_tbl = lua.create_table_with_capacity(0, 7)?;
            app_tbl.set("id", app.id)?;
            app_tbl.set("name", app.name)?;
            app_tbl.set("comment", app.comment)?;
            app_tbl.set("exec", app.exec)?;
            app_tbl.set("icon", app.icon)?;
            let cat_tbl = lua.create_table_with_capacity(app.categories.len(), 0)?;
            for (c_idx, cat) in app.categories.into_iter().enumerate() {
                cat_tbl.set(c_idx + 1, cat)?;
            }
            app_tbl.set("categories", cat_tbl)?;

            let act_tbl = lua.create_table_with_capacity(app.actions.len(), 0)?;
            for (a_idx, act) in app.actions.into_iter().enumerate() {
                let a_entry = lua.create_table_with_capacity(0, 4)?;
                a_entry.set("id", act.id)?;
                a_entry.set("name", act.name)?;
                a_entry.set("exec", act.exec)?;
                a_entry.set("icon", act.icon)?;
                act_tbl.set(a_idx + 1, a_entry)?;
            }
            app_tbl.set("actions", act_tbl)?;

            tbl.set(idx + 1, app_tbl)?;
        }
        Ok(tbl)
    })?;
    services_table.set("Launcher", launcher_fn.clone())?;
    services_table.set("launcher", launcher_fn)?;

    let launch_fn = lua.create_function(|_, exec_cmd: String| {
        let _ = zenith_services::LauncherService::launch(&exec_cmd);
        Ok(())
    })?;
    services_table.set("Launch", launch_fn.clone())?;
    services_table.set("launch", launch_fn.clone())?;
    zenith_table.set("launch", launch_fn)?;

    let tray_fn = lua.create_function(|lua, ()| {
        let items = zenith_services::TrayService::list();
        let tbl = lua.create_table()?;
        for (idx, item) in items.into_iter().enumerate() {
            let item_tbl = lua.create_table()?;
            item_tbl.set("id", item.id.clone())?;
            item_tbl.set("title", item.title.clone())?;
            item_tbl.set("icon", item.icon.clone())?;
            item_tbl.set("icon_name", item.icon_name.clone())?;
            item_tbl.set("item_is_menu", item.item_is_menu)?;
            if std::path::Path::new(&item.icon).is_absolute() {
                item_tbl.set("icon_path", item.icon.clone())?;
            } else if let Some(path) = zenith_services::XdgIconResolver::resolve(&item.icon_name, 22) {
                item_tbl.set("icon_path", path.to_string_lossy().into_owned())?;
            }
            item_tbl.set("service", item.service.clone())?;
            item_tbl.set("action", format!("tray:activate:{}", item.service))?;
            item_tbl.set("context_action", format!("tray:context:{}", item.service))?;
            item_tbl.set("secondary_action", format!("tray:secondary:{}", item.service))?;
            tbl.set(idx + 1, item_tbl)?;
        }
        Ok(tbl)
    })?;

    let kb_layout_fn = lua.create_function(|lua, ()| {
        let tbl = lua.create_table()?;
        tbl.set("short", zenith_services::HyprlandService::active_layout())?;
        tbl.set("name", zenith_services::HyprlandService::active_layout_name())?;
        Ok(tbl)
    })?;
    services_table.set("KeyboardLayout", kb_layout_fn.clone())?;
    services_table.set("keyboard_layout", kb_layout_fn)?;

    services_table.set("Tray", tray_fn.clone())?;
    services_table.set("tray", tray_fn)?;

    let tray_act_fn = lua.create_function(|_, service: String| {
        zenith_services::TrayService::activate(&service);
        Ok(())
    })?;
    services_table.set("TrayActivate", tray_act_fn.clone())?;
    services_table.set("tray_activate", tray_act_fn)?;

    let tray_ctx_fn = lua.create_function(|_, service: String| {
        zenith_services::TrayService::context_menu(&service);
        Ok(())
    })?;
    services_table.set("TrayContextMenu", tray_ctx_fn.clone())?;
    services_table.set("tray_context_menu", tray_ctx_fn)?;

    let tray_sec_fn = lua.create_function(|_, service: String| {
        zenith_services::TrayService::secondary_activate(&service);
        Ok(())
    })?;
    services_table.set("TraySecondaryActivate", tray_sec_fn.clone())?;
    services_table.set("tray_secondary_activate", tray_sec_fn)?;

    let tray_scroll_fn = lua.create_function(|_, (service, delta, orientation): (String, i32, Option<String>)| {
        let orient = orientation.unwrap_or_else(|| "vertical".to_string());
        zenith_services::TrayService::scroll(&service, delta, &orient);
        Ok(())
    })?;
    services_table.set("TrayScroll", tray_scroll_fn.clone())?;
    services_table.set("tray_scroll", tray_scroll_fn)?;

    let clip_fn = lua.create_function(|lua, ()| {
        let tbl = lua.create_table()?;
        let items = zenith_services::ClipboardService::get_history();
        for (idx, item) in items.into_iter().enumerate() {
            let entry = lua.create_table()?;
            entry.set("id", item.id)?;
            entry.set("text", item.text.clone())?;
            entry.set("content", item.text)?;
            entry.set("is_image", item.is_image)?;
            tbl.set(idx + 1, entry)?;
        }
        Ok(tbl)
    })?;
    services_table.set("ClipboardHistory", clip_fn.clone())?;
    services_table.set("clipboard_history", clip_fn)?;

    let spectrum_fn = lua.create_function(|lua, count: Option<usize>| {
        let bars = zenith_services::CavaService::spectrum(count.unwrap_or(8));
        let tbl = lua.create_table()?;
        for (idx, val) in bars.into_iter().enumerate() {
            tbl.set(idx + 1, val)?;
        }
        Ok(tbl)
    })?;
    services_table.set("Spectrum", spectrum_fn.clone())?;
    services_table.set("spectrum", spectrum_fn)?;

    let media_fn = lua.create_function(|lua, ()| {
        let snap = zenith_services::MprisService::snapshot();
        let tbl = lua.create_table()?;
        tbl.set("is_available", snap.is_available)?;
        tbl.set("player_name", snap.player_name)?;
        tbl.set("status", snap.status)?;
        tbl.set("title", snap.title)?;
        tbl.set("artist", snap.artist)?;
        tbl.set("album", snap.album)?;
        tbl.set("art_url", snap.art_url)?;
        tbl.set("length", snap.length_seconds)?;
        if let Some(pos) = snap.position_seconds {
            tbl.set("position", pos)?;
        }
        Ok(tbl)
    })?;
    services_table.set("Media", media_fn.clone())?;
    services_table.set("media", media_fn.clone())?;
    services_table.set("Mpris", media_fn.clone())?;
    services_table.set("mpris", media_fn)?;

    let media_position_fn = lua.create_function(|_, ()| {
        Ok(zenith_services::MprisService::position_seconds())
    })?;
    services_table.set("MediaPosition", media_position_fn.clone())?;
    services_table.set("media_position", media_position_fn)?;

    let media_control_fn = lua.create_function(|_, cmd: String| {
        let _ = zenith_services::MprisService::control(&cmd);
        Ok(())
    })?;
    services_table.set("MediaControl", media_control_fn.clone())?;
    services_table.set("media_control", media_control_fn.clone())?;
    zenith_table.set("media_control", media_control_fn)?;

    let notifications_fn = lua.create_function(|lua, ()| {
        let list = zenith_services::NotificationService::list_active();
        let tbl = lua.create_table()?;
        for (idx, n) in list.into_iter().enumerate() {
            let item = lua.create_table()?;
            item.set("id", n.id)?;
            item.set("app_name", n.app_name)?;
            item.set("app_icon", n.app_icon)?;
            item.set("summary", n.summary)?;
            item.set("body", n.body)?;
            item.set("urgency", n.urgency)?;
            item.set("timestamp", n.timestamp_secs)?;
            tbl.set(idx + 1, item)?;
        }
        Ok(tbl)
    })?;
    services_table.set("Notifications", notifications_fn.clone())?;
    services_table.set("notifications", notifications_fn)?;

    let notif_close_fn = lua.create_function(|_, id: u32| {
        zenith_services::NotificationService::close(id);
        Ok(())
    })?;
    services_table.set("NotificationClose", notif_close_fn.clone())?;
    services_table.set("notification_close", notif_close_fn)?;

    let notif_clear_fn = lua.create_function(|_, ()| {
        zenith_services::NotificationService::clear_all();
        Ok(())
    })?;
    services_table.set("NotificationClear", notif_clear_fn.clone())?;
    services_table.set("notification_clear", notif_clear_fn)?;

    let notif_history_fn = lua.create_function(|lua, ()| {
        let list = zenith_services::NotificationService::list_history();
        let tbl = lua.create_table()?;
        for (idx, n) in list.into_iter().enumerate() {
            let item = lua.create_table()?;
            item.set("id", n.id)?;
            item.set("app_name", n.app_name)?;
            item.set("app_icon", n.app_icon)?;
            item.set("summary", n.summary)?;
            item.set("body", n.body)?;
            item.set("urgency", n.urgency)?;
            item.set("timestamp", n.timestamp_secs)?;
            tbl.set(idx + 1, item)?;
        }
        Ok(tbl)
    })?;
    services_table.set("NotificationHistory", notif_history_fn.clone())?;
    services_table.set("notification_history", notif_history_fn)?;

    let notif_dnd_fn = lua.create_function(|_, ()| {
        Ok(zenith_services::NotificationService::is_dnd())
    })?;
    services_table.set("IsDND", notif_dnd_fn.clone())?;
    services_table.set("is_dnd", notif_dnd_fn)?;

    let notif_toggle_dnd_fn = lua.create_function(|_, ()| {
        Ok(zenith_services::NotificationService::toggle_dnd())
    })?;
    services_table.set("ToggleDND", notif_toggle_dnd_fn.clone())?;
    services_table.set("toggle_dnd", notif_toggle_dnd_fn)?;

    let notif_set_dnd_fn = lua.create_function(|_, enabled: bool| {
        zenith_services::NotificationService::set_dnd(enabled);
        Ok(())
    })?;
    services_table.set("SetDND", notif_set_dnd_fn.clone())?;
    services_table.set("set_dnd", notif_set_dnd_fn)?;

    let notif_clear_hist_fn = lua.create_function(|_, ()| {
        zenith_services::NotificationService::clear_history();
        Ok(())
    })?;
    services_table.set("ClearNotificationHistory", notif_clear_hist_fn.clone())?;
    services_table.set("clear_notification_history", notif_clear_hist_fn)?;

    let net_status_fn = lua.create_function(|lua, ()| {
        let s = zenith_services::NetworkService::status();
        let tbl = lua.create_table()?;
        tbl.set("connected", s.connected)?;
        tbl.set("is_connected", s.connected)?;
        tbl.set("type", s.connection_type)?;
        tbl.set("ssid", s.ssid.unwrap_or_default())?;
        tbl.set("ip", s.ip_address.unwrap_or_default())?;
        tbl.set("signal", s.signal_percent)?;
        Ok(tbl)
    })?;
    services_table.set("Network", net_status_fn.clone())?;
    services_table.set("network", net_status_fn)?;

    let wifi_scan_fn = lua.create_function(|lua, ()| {
        let list = zenith_services::NetworkService::scan_wifi();
        let tbl = lua.create_table()?;
        for (idx, w) in list.into_iter().enumerate() {
            let item = lua.create_table()?;
            item.set("ssid", w.ssid)?;
            item.set("signal", w.signal)?;
            item.set("security", w.security)?;
            item.set("in_use", w.in_use)?;
            tbl.set(idx + 1, item)?;
        }
        Ok(tbl)
    })?;
    services_table.set("WifiScan", wifi_scan_fn.clone())?;
    services_table.set("wifi_scan", wifi_scan_fn)?;

    let connect_wifi_fn = lua.create_function(|_, (ssid, password): (String, Option<String>)| {
        zenith_services::NetworkService::connect_wifi_async(&ssid, password.as_deref());
        Ok(())
    })?;
    services_table.set("ConnectWifi", connect_wifi_fn.clone())?;
    services_table.set("connect_wifi", connect_wifi_fn)?;

    let wifi_enabled_fn = lua.create_function(|_, ()| Ok(zenith_services::NetworkService::wifi_enabled()))?;
    services_table.set("WifiEnabled", wifi_enabled_fn.clone())?;
    services_table.set("wifi_enabled", wifi_enabled_fn)?;

    let bt_status_fn = lua.create_function(|lua, ()| {
        let s = zenith_services::BluetoothService::status();
        let tbl = lua.create_table()?;
        tbl.set("powered", s.powered)?;
        let mut connected = false;
        let mut device_name: Option<String> = None;
        let dev_tbl = lua.create_table()?;
        for (idx, d) in s.devices.into_iter().enumerate() {
            if d.connected {
                connected = true;
                if device_name.is_none() {
                    device_name = Some(d.name.clone());
                }
            }
            let item = lua.create_table()?;
            item.set("mac", d.mac)?;
            item.set("name", d.name)?;
            item.set("connected", d.connected)?;
            item.set("battery", d.battery.unwrap_or(0))?;
            dev_tbl.set(idx + 1, item)?;
        }
        tbl.set("devices", dev_tbl)?;
        tbl.set("connected", connected)?;
        if let Some(name) = device_name {
            tbl.set("device_name", name)?;
        }
        Ok(tbl)
    })?;
    services_table.set("Bluetooth", bt_status_fn.clone())?;
    services_table.set("bluetooth", bt_status_fn)?;

    let audio_sinks_fn = lua.create_function(|lua, ()| {
        let sinks = zenith_services::AudioService::list_sinks();
        let tbl = lua.create_table()?;
        for (idx, s) in sinks.into_iter().enumerate() {
            let item = lua.create_table()?;
            item.set("id", s.id)?;
            item.set("name", s.name)?;
            item.set("is_default", s.is_default)?;
            tbl.set(idx + 1, item)?;
        }
        Ok(tbl)
    })?;
    services_table.set("AudioSinks", audio_sinks_fn.clone())?;
    services_table.set("audio_sinks", audio_sinks_fn)?;

    let set_sink_fn = lua.create_function(|_, id: u32| {
        zenith_services::AudioService::set_default_sink(id);
        Ok(())
    })?;
    services_table.set("SetAudioSink", set_sink_fn.clone())?;
    services_table.set("set_audio_sink", set_sink_fn)?;

    let set_volume_fn = lua.create_function(|_, val: u32| {
        zenith_services::AudioService::set_volume(val as u8);
        Ok(())
    })?;
    services_table.set("SetVolume", set_volume_fn.clone())?;
    services_table.set("set_volume", set_volume_fn)?;

    let toggle_mute_fn = lua.create_function(|_, ()| {
        zenith_services::AudioService::toggle_mute();
        Ok(())
    })?;
    services_table.set("ToggleMute", toggle_mute_fn.clone())?;
    services_table.set("toggle_mute", toggle_mute_fn)?;

    let storage_weather = Arc::clone(storage);
    let weather_fn = lua.create_function(move |lua, ()| {
        let city = storage_weather.get("services.weatherCity").and_then(|v| v.as_str().map(|s| s.to_string()));
        let units = storage_weather.get("services.weatherUnits").and_then(|v| v.as_str().map(|s| s.to_string()));
        if let Some(c) = city.as_deref() {
            zenith_services::WeatherService::set_config(c, units.as_deref().unwrap_or("metric"));
        }
        let snap = zenith_services::WeatherService::snapshot();
        let tbl = lua.create_table()?;
        tbl.set("temp", snap.temp_c)?;
        tbl.set("condition", snap.condition)?;
        tbl.set("icon", snap.icon)?;
        tbl.set("city", snap.city)?;

        if let Some(fl) = snap.feels_like {
            tbl.set("feels_like", fl)?;
        }
        if let Some(h) = snap.humidity {
            tbl.set("humidity", h)?;
        }
        if let Some(w) = snap.wind_kmh {
            tbl.set("wind_kmh", w)?;
        }
        if let Some(wd) = snap.wind_dir {
            tbl.set("wind_dir", wd)?;
        }
        if let Some(u) = snap.uv {
            tbl.set("uv", u)?;
        }
        if let Some(p) = snap.pressure {
            tbl.set("pressure", p)?;
        }
        if let Some(sr) = snap.sunrise {
            tbl.set("sunrise", sr)?;
        }
        if let Some(ss) = snap.sunset {
            tbl.set("sunset", ss)?;
        }

        if !snap.hourly.is_empty() {
            let hourly_tbl = lua.create_table()?;
            for (i, h) in snap.hourly.iter().enumerate() {
                let h_item = lua.create_table()?;
                h_item.set("time", h.time.clone())?;
                h_item.set("temp", h.temp)?;
                h_item.set("icon", h.icon.clone())?;
                h_item.set("rain", h.rain.clone())?;
                hourly_tbl.set(i + 1, h_item)?;
            }
            tbl.set("hourly", hourly_tbl)?;
        }

        if !snap.daily.is_empty() {
            let daily_tbl = lua.create_table()?;
            for (i, d) in snap.daily.iter().enumerate() {
                let d_item = lua.create_table()?;
                d_item.set("day", d.day.clone())?;
                d_item.set("min", d.min)?;
                d_item.set("max", d.max)?;
                d_item.set("icon", d.icon.clone())?;
                if let Some(p) = d.precip_prob {
                    d_item.set("precip_prob", p)?;
                }
                daily_tbl.set(i + 1, d_item)?;
            }
            tbl.set("daily", daily_tbl)?;
        }

        Ok(tbl)
    })?;
    services_table.set("Weather", weather_fn.clone())?;
    services_table.set("weather", weather_fn)?;

    let weather_refresh_fn = lua.create_function(|_, ()| {
        zenith_services::WeatherService::refresh();
        Ok(())
    })?;
    services_table.set("RefreshWeather", weather_refresh_fn.clone())?;
    services_table.set("refresh_weather", weather_refresh_fn)?;

    let rec_status_fn = lua.create_function(|_, ()| {
        Ok(zenith_services::RecorderService::is_recording())
    })?;
    services_table.set("IsRecording", rec_status_fn.clone())?;
    services_table.set("is_recording", rec_status_fn)?;

    let rec_toggle_fn = lua.create_function(|_, ()| {
        Ok(zenith_services::RecorderService::toggle_recording())
    })?;
    services_table.set("ToggleRecording", rec_toggle_fn.clone())?;
    services_table.set("toggle_recording", rec_toggle_fn)?;

    let toplevels_fn = lua.create_function(|lua, ()| {
        let list = zenith_services::ToplevelService::get_toplevels();
        let tbl = lua.create_table()?;
        for (idx, t) in list.into_iter().enumerate() {
            let item = lua.create_table()?;
            item.set("id", t.id.to_string())?;
            item.set("title", t.title)?;
            item.set("app_id", t.app_id)?;
            let state_tbl = lua.create_table()?;
            state_tbl.set("active", t.activated)?;
            state_tbl.set("minimized", t.minimized)?;
            state_tbl.set("maximized", t.maximized)?;
            state_tbl.set("fullscreen", t.fullscreen)?;
            item.set("state", state_tbl)?;
            tbl.set(idx + 1, item)?;
        }
        Ok(tbl)
    })?;
    services_table.set("Toplevels", toplevels_fn.clone())?;
    services_table.set("toplevels", toplevels_fn)?;

    let toplevel_activate_fn = lua.create_function(|_, id_str: String| {
        if let Ok(id) = id_str.parse::<u32>() {
            zenith_services::ToplevelService::send_action(zenith_services::ToplevelAction::Activate(id));
        } else {
            let _ = zenith_services::CompositorService::focus_window(&id_str);
        }
        Ok(())
    })?;
    services_table.set("ToplevelActivate", toplevel_activate_fn.clone())?;
    services_table.set("toplevel_activate", toplevel_activate_fn)?;

    let toplevel_close_fn = lua.create_function(|_, id_str: String| {
        if let Ok(id) = id_str.parse::<u32>() {
            zenith_services::ToplevelService::send_action(zenith_services::ToplevelAction::Close(id));
        } else {
            let _ = zenith_services::CompositorService::dispatch("closewindow", &format!("address:{}", id_str));
        }
        Ok(())
    })?;
    services_table.set("ToplevelClose", toplevel_close_fn.clone())?;
    services_table.set("toplevel_close", toplevel_close_fn)?;

    let toplevel_set_minimized_fn = lua.create_function(|_, (id_str, min): (String, bool)| {
        if let Ok(id) = id_str.parse::<u32>() {
            zenith_services::ToplevelService::send_action(zenith_services::ToplevelAction::SetMinimized(id, min));
        }
        Ok(())
    })?;
    services_table.set("ToplevelSetMinimized", toplevel_set_minimized_fn.clone())?;
    services_table.set("toplevel_set_minimized", toplevel_set_minimized_fn)?;

    let toplevel_set_maximized_fn = lua.create_function(|_, (id_str, max): (String, bool)| {
        if let Ok(id) = id_str.parse::<u32>() {
            zenith_services::ToplevelService::send_action(zenith_services::ToplevelAction::SetMaximized(id, max));
        }
        Ok(())
    })?;
    services_table.set("ToplevelSetMaximized", toplevel_set_maximized_fn.clone())?;
    services_table.set("toplevel_set_maximized", toplevel_set_maximized_fn)?;

    let brightness_fn = lua.create_function(|lua, ()| {
        let snap = zenith_services::BrightnessService::get_brightness();
        let tbl = lua.create_table()?;
        tbl.set("percent", snap.percent)?;
        tbl.set("current", snap.current)?;
        tbl.set("max", snap.max)?;
        tbl.set("device", snap.device)?;
        Ok(tbl)
    })?;
    services_table.set("Brightness", brightness_fn.clone())?;
    services_table.set("brightness", brightness_fn)?;

    let set_brightness_fn = lua.create_function(|_, pct: u8| {
        zenith_services::BrightnessService::set_brightness(pct);
        Ok(())
    })?;
    services_table.set("SetBrightness", set_brightness_fn.clone())?;
    services_table.set("set_brightness", set_brightness_fn.clone())?;
    zenith_table.set("set_brightness", set_brightness_fn)?;

    let invalidate_brightness_fn = lua.create_function(|_, ()| {
        zenith_services::BrightnessService::invalidate_cache();
        Ok(())
    })?;
    services_table.set("InvalidateBrightnessCache", invalidate_brightness_fn.clone())?;
    services_table.set("invalidate_brightness_cache", invalidate_brightness_fn.clone())?;
    services_table.set("RefreshBrightness", invalidate_brightness_fn.clone())?;
    services_table.set("refresh_brightness", invalidate_brightness_fn)?;

    let step_brightness_fn = lua.create_function(|_, delta: i16| {
        let cur = zenith_services::BrightnessService::get_brightness().percent as i16;
        let new_pct = (cur + delta).clamp(0, 100) as u8;
        zenith_services::BrightnessService::set_brightness(new_pct);
        Ok(new_pct)
    })?;
    services_table.set("StepBrightness", step_brightness_fn.clone())?;
    services_table.set("step_brightness", step_brightness_fn.clone())?;
    services_table.set("AdjustBrightness", step_brightness_fn.clone())?;
    services_table.set("adjust_brightness", step_brightness_fn)?;

    let disk_fn = lua.create_function(|lua, mount_path: Option<String>| {
        let snap = if let Some(ref path) = mount_path {
            zenith_services::DiskService::query_statvfs(path).unwrap_or_else(zenith_services::DiskService::get_disk_usage)
        } else {
            zenith_services::DiskService::get_disk_usage()
        };
        let tbl = lua.create_table()?;
        tbl.set("total_gb", snap.total_gb)?;
        tbl.set("used_gb", snap.used_gb)?;
        tbl.set("free_gb", snap.free_gb)?;
        tbl.set("percent", snap.percent)?;
        tbl.set("mount", snap.mount)?;
        Ok(tbl)
    })?;
    services_table.set("Disk", disk_fn.clone())?;
    services_table.set("disk", disk_fn)?;

    let usb_fn = lua.create_function(|lua, ()| {
        let devices = zenith_services::list_usb_devices();
        let tbl = lua.create_table()?;
        for (i, dev) in devices.into_iter().enumerate() {
            let item = lua.create_table()?;
            item.set("name", dev.name)?;
            item.set("device", dev.device)?;
            item.set("size", dev.size)?;
            item.set("mounted", dev.mounted)?;
            if let Some(mp) = dev.mount_point {
                item.set("mount_point", mp)?;
            }
            tbl.raw_set(i + 1, item)?;
        }
        Ok(tbl)
    })?;
    services_table.set("Usb", usb_fn.clone())?;
    services_table.set("usb", usb_fn)?;

    let power_fn = lua.create_function(|_, ()| {
        Ok(zenith_services::PowerProfileService::get_profile())
    })?;
    services_table.set("PowerProfile", power_fn.clone())?;
    services_table.set("power_profile", power_fn.clone())?;
    services_table.set("Power", power_fn)?;

    let set_power_fn = lua.create_function(|_, prof: String| {
        zenith_services::PowerProfileService::set_profile(&prof);
        Ok(())
    })?;
    services_table.set("SetPowerProfile", set_power_fn.clone())?;
    services_table.set("set_power_profile", set_power_fn)?;

    let suspend_fn = lua.create_function(|_, ()| {
        zenith_services::PowerProfileService::suspend();
        Ok(())
    })?;
    services_table.set("Suspend", suspend_fn.clone())?;
    services_table.set("suspend", suspend_fn)?;

    let reboot_fn = lua.create_function(|_, ()| {
        zenith_services::PowerProfileService::reboot();
        Ok(())
    })?;
    services_table.set("Reboot", reboot_fn.clone())?;
    services_table.set("reboot", reboot_fn)?;

    let poweroff_fn = lua.create_function(|_, ()| {
        zenith_services::PowerProfileService::poweroff();
        Ok(())
    })?;
    services_table.set("PowerOff", poweroff_fn.clone())?;
    services_table.set("power_off", poweroff_fn)?;

    let set_wifi_fn = lua.create_function(|_, enabled: bool| {
        let _ = zenith_services::NetworkService::set_wifi_enabled(enabled);
        Ok(())
    })?;
    services_table.set("SetWifiEnabled", set_wifi_fn.clone())?;
    services_table.set("set_wifi_enabled", set_wifi_fn)?;

    let idle_bool_svc = is_idle.clone();
    let idle_fn = lua.create_function(move |lua, ()| {
        let cur = idle_bool_svc.load(Ordering::Relaxed);
        let tbl = lua.create_table()?;
        tbl.set("is_idle", cur)?;
        tbl.set("idle", cur)?;
        Ok(tbl)
    })?;
    services_table.set("Idle", idle_fn.clone())?;
    services_table.set("idle", idle_fn)?;

    let idle_bool_is = is_idle.clone();
    let is_idle_fn = lua.create_function(move |_, ()| {
        Ok(idle_bool_is.load(Ordering::Relaxed))
    })?;
    services_table.set("IsIdle", is_idle_fn.clone())?;
    services_table.set("is_idle", is_idle_fn)?;

    let idle_bool_set = is_idle.clone();
    let storage_idle = Arc::clone(storage);
    let set_idle_fn = lua.create_function(move |_, val: bool| {
        idle_bool_set.store(val, Ordering::Relaxed);
        let _ = storage_idle.set("system_idle", serde_json::Value::Bool(val));
        let _ = storage_idle.set("system_activity", serde_json::Value::Bool(!val));
        Ok(())
    })?;
    services_table.set("SetIdle", set_idle_fn.clone())?;
    services_table.set("set_idle", set_idle_fn.clone())?;
    zenith_table.set("set_idle", set_idle_fn)?;

    let notify_fn = lua.create_function(|_, (summary, body, app_name): (String, Option<String>, Option<String>)| {
        let id = zenith_services::NotificationService::notify(
            app_name.unwrap_or_else(|| "Zenith".to_string()),
            0,
            "".to_string(),
            summary,
            body.unwrap_or_default(),
            vec![],
            1,
            5000,
        );
        Ok(id)
    })?;
    zenith_table.set("notify", notify_fn)?;

    zenith_table.set("Services", services_table)?;
    zenith_table.set("Theme", theme_fn)?;
    Ok(())
}
