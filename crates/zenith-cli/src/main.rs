//! Zenith Desktop Shell CLI & Entrypoint with Sub-ms Hot-Reload & IPC Control Socket.

use std::fs;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use calloop::EventLoop;
use calloop_wayland_source::WaylandSource;
use notify::{Config, EventKind, RecommendedWatcher, RecursiveMode, Watcher};
use tracing::{error, info};
use zenith_core::{init_logging, ReloadCoalescer};
use zenith_wayland::WaylandApp;
use zenith_cli::ShellCommand;

enum AppEvent {
    Reload(String),
    ReloadActiveTrees,
    /// `config.json` editado fora do engine (editor, `git pull`): recarrega a camada declarativa.
    ConfigChanged,
    Tick,
    StateChanged,
    DismissPopup,
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<String> = std::env::args().collect();
    let subcmd = args.get(1).map(|s| s.as_str()).unwrap_or("daemon");
    let inspect_flag = args.iter().any(|a| a == "--inspect");

    match subcmd {
        "reload" => send_socket_command("reload"),
        "toggle" => {
            let target = args.get(2).map(|s| s.as_str()).unwrap_or("Launcher");
            send_socket_command(&format!("toggle {}", target))
        }
        "open" => {
            let target = args.get(2).map(|s| s.as_str()).unwrap_or("Launcher");
            send_socket_command(&format!("open {}", target))
        }
        "close" => send_socket_command("close"),
        "action" => match args.get(2) {
            Some(action) => send_socket_command(&format!("action {}", action)),
            None => {
                eprintln!("Usage: zenith action <ação>  (ex.: audio:volume_step:5, screenshot:area)");
                std::process::exit(1);
            }
        },
        "lock" => send_socket_command("lock"),
        "inspect" => send_socket_command("inspect"),
        "inspect:toggle" | "inspect-toggle" => send_socket_command("inspect:toggle"),
        "eval" => {
            let code = args[2..].join(" ");
            send_socket_command(&format!("eval {}", code))
        }
        "repl" => run_repl(),
        "doctor" => {
            let json = args.iter().skip(2).any(|a| a == "--json");
            match zenith_cli::run_doctor(json) {
                Ok(0) => Ok(()),
                Ok(code) => std::process::exit(code),
                Err(e) => {
                    eprintln!("{}", e);
                    std::process::exit(1);
                }
            }
        }
        "init" => {
            let force = args.iter().skip(2).any(|a| a == "--force");
            let target = args.iter().skip(2).find(|a| !a.starts_with("--")).map(PathBuf::from);
            if let Err(e) = zenith_cli::run_init(target.as_deref(), force) {
                eprintln!("{}", e);
                std::process::exit(1);
            }
            Ok(())
        }
        "sync" => send_socket_command("settings:sync"),
        "reset-defaults" => send_socket_command("settings:reset_defaults"),
        "bluetooth-toggle" => {
            let _ = zenith_services::BluetoothService::toggle_power();
            Ok(())
        }
        "wallpaper" => {
            let action = args.get(2).map(|s| s.as_str()).unwrap_or("pick");
            if action == "pick" {
                let script = std::env::var("HOME")
                    .map(|h| format!("{}/.config/hypr/scripts/random-wallpaper.sh", h))
                    .unwrap_or_else(|_| "config/hypr/scripts/random-wallpaper.sh".to_string());
                let _ = std::process::Command::new("bash").arg(script).arg("--next").status();
            }
            Ok(())
        }
        "theme" => {
            let action = args.get(2).map(|s| s.as_str()).unwrap_or("generate");
            if action == "generate" {
                let script = std::env::var("HOME")
                    .map(|h| format!("{}/.config/hypr/scripts/random-wallpaper.sh", h))
                    .unwrap_or_else(|_| "config/hypr/scripts/random-wallpaper.sh".to_string());
                let _ = std::process::Command::new("bash").arg(script).arg("--reload-colors").status();
            }
            Ok(())
        }
        "launcher" => {
            if args.get(2).map(|s| s.as_str()) == Some("filter") {
                if let Some(cat) = args.get(3) {
                    send_socket_command(&format!("settings:set ui.launcher.category {}", cat))?;
                }
            }
            Ok(())
        }
        "help" | "--help" | "-h" => {
            print_help();
            Ok(())
        }
        "settings" | "config" => {
            let action = args.get(2).map(|s| s.as_str()).unwrap_or("list");
            match action {
                "get" => {
                    if let Some(key) = args.get(3) {
                        send_socket_command(&format!("settings:get {}", key))
                    } else {
                        eprintln!("Usage: zenith settings get <key>");
                        std::process::exit(1);
                    }
                }
                "set" => {
                    if let (Some(key), Some(val)) = (args.get(3), args.get(4)) {
                        send_socket_command(&format!("settings:set {} {}", key, val))
                    } else {
                        eprintln!("Usage: zenith settings set <key> <val>");
                        std::process::exit(1);
                    }
                }
                "list" | "all" => send_socket_command("settings:list"),
                "sync" => send_socket_command("settings:sync"),
                "reload" => send_socket_command("settings:reload"),
                "reset-defaults" | "reset_defaults" => send_socket_command("settings:reset_defaults"),
                "profile" | "profiles" => {
                    let op = args.get(3).map(|s| s.as_str()).unwrap_or("list");
                    let name = args.iter().skip(4).cloned().collect::<Vec<_>>().join(" ");
                    match op {
                        "list" => send_socket_command("settings:profile list"),
                        "save" | "load" | "delete" if !name.is_empty() => send_socket_command(&format!("settings:profile {} {}", op, name)),
                        _ => {
                            eprintln!("Usage: zenith settings profile <list|save|load|delete> [nome]");
                            std::process::exit(1);
                        }
                    }
                }
                _ => {
                    eprintln!("Unknown settings action: '{}'. Valid actions: get, set, list, sync, reload, reset-defaults, profile.", action);
                    std::process::exit(1);
                }
            }
        }
        "daemon" | "run" => {
            let custom_cfg = args.iter().skip(2).find(|a| !a.starts_with("--")).map(PathBuf::from);
            run_daemon(custom_cfg, inspect_flag)
        }
        _ => {
            let p = PathBuf::from(subcmd);
            if p.exists() || p.extension().and_then(|s| s.to_str()) == Some("luau") {
                run_daemon(Some(p), inspect_flag)
            } else {
                eprintln!("Unknown command: '{}'. Run 'zenith help' for usage.", subcmd);
                std::process::exit(1);
            }
        }
    }
}

fn print_help() {
    println!("Zenith-Shell (Engine Base v3) — Wayland Desktop Shell Framework");
    println!();
    println!("USAGE:");
    println!("    zenith [COMMAND] [OPTIONS]");
    println!();
    println!("COMMANDS:");
    println!("    daemon [path] [--inspect] Run shell daemon (default: config/zenith/bar.luau)");
    println!("    reload                    Trigger sub-10ms hot-reload of active Luau configuration");
    println!("    toggle <popup_id>         Toggle an overlay popup (Launcher, Settings, Calendar, Media, Audio, Power, Notifications, OSD, Network, Bluetooth, Toast)");
    println!("    open <popup_id>           Open specified overlay popup");
    println!("    close                     Close currently open overlay popup");
    println!("    action <ação>             Run an engine action (audio:volume_step:5, brightness:step:-5, screenshot:area)");
    println!("    lock                      Activate screen locker overlay");
    println!("    inspect                   Display live shell telemetry (RSS, heap, popups)");
    println!("    inspect:toggle            Toggle on-screen visual bounding box overlays");
    println!("    settings get <key>        Get configuration setting value via IPC");
    println!("    settings set <key> <val>  Set configuration setting and persist atomically");
    println!("    settings list             List all configuration key-values as JSON");
    println!("    settings sync             Promote runtime overrides (storage.json) into config.json");
    println!("    settings reload           Reload config.json from disk into live state");
    println!("    settings reset-defaults   Discard runtime overrides (back to config.json)");
    println!("    settings profile list     List saved profiles ($XDG_STATE_HOME/zenith/profiles)");
    println!("    settings profile save|load|delete <nome>  Save/apply/remove a named set of overrides");
    println!("    eval <code>               Evaluate arbitrary Luau expression via daemon");
    println!("    repl                      Start interactive live Luau shell session");
    println!("    doctor [--json]           Check Wayland session, compositor, config, fonts and optional tools");
    println!("    init [dir] [--force]      Bootstrap config/zenith templates into target directory");
    println!("    help                      Show this help message");
}

fn resolve_socket_path() -> PathBuf {
    zenith_cli::resolve_socket_path()
}

fn send_socket_command(cmd: &str) -> Result<(), Box<dyn std::error::Error>> {
    let sock_path = resolve_socket_path();
    match zenith_cli::send_socket_command_to(&sock_path, cmd) {
        Ok(resp) => {
            if !resp.is_empty() {
                println!("{}", resp);
            }
            Ok(())
        }
        Err(e) => {
            eprintln!("{}", e);
            std::process::exit(1);
        }
    }
}

fn run_daemon(custom_path: Option<PathBuf>, inspect_mode: bool) -> Result<(), Box<dyn std::error::Error>> {
    init_logging();
    zenith_core::process::ensure_runtime_path();
    info!("Starting Zenith Desktop Shell (Engine Base v3)...");

    // Script principal: argumento explícito > config_dirs() (ZENITH_CONFIG_DIR, XDG, ~/.config, repo).
    let script_path = custom_path
        .map(|p| p.canonicalize().unwrap_or(p))
        .or_else(|| zenith_core::paths::find_config_file("bar.luau"));

    // Módulos (`Zenith.import`), overlays e config.json passam a vir do mesmo diretório do script
    // principal. Definido antes de qualquer thread do engine existir.
    if std::env::var_os("ZENITH_CONFIG_DIR").is_none() {
        if let Some(dir) = script_path.as_deref().and_then(Path::parent) {
            std::env::set_var("ZENITH_CONFIG_DIR", dir);
        }
    }
    // Fonte padrão do renderer (lida uma vez, antes do primeiro texto): appearance.fontUI.
    if std::env::var_os("ZENITH_FONT").is_none() {
        if let Some(font) = configured_ui_font() {
            std::env::set_var("ZENITH_FONT", font);
        }
    }

    let (mut app, conn, event_queue) = WaylandApp::init()?;
    if inspect_mode {
        app.set_inspect_mode(true);
        info!("Inspect mode enabled: Taffy bounding box overlays active");
    }

    // Initial load
    if let Some(ref path) = script_path {
        info!("Loading Luau config from: {}", path.display());
        if let Ok(code) = fs::read_to_string(path) {
            if let Err(e) = app.reload_script(&code) {
                error!("Failed to execute Luau script {}: {}", path.display(), e);
            }
        }
    }

    // Auto-launch Dock if enabled in configuration
    // Dock é opt-in (dock.enabled) e exige overlays/Dock.luau; a shell clean slate não traz dock.
    let dock_enabled = app.runtime.storage.get("dock.enabled")
        .and_then(|v| v.as_bool())
        .unwrap_or(false)
        && zenith_core::paths::find_overlay_script("Dock").is_some();

    if dock_enabled {
        info!("Dock enabled in configuration, launching dock overlay...");
        let _ = app.open_dock();
    }

    // Daemon de notificações é opt-in: tomar org.freedesktop.Notifications sem UI engoliria notificações.
    if app.runtime.storage.get("notifications.daemon").and_then(|v| v.as_bool()).unwrap_or(false) {
        zenith_services::NotificationService::start_server();
    }

    // Standalone SNI Tray Watcher / Host: assume org.kde.StatusNotifierWatcher se livre ou registra-se como Host.
    if app.runtime.storage.get("bar.tray.enabled").and_then(|v| v.as_bool()).unwrap_or(true) {
        zenith_services::TrayService::start_daemon();
    }

    // Set up calloop event loop
    let mut event_loop: EventLoop<WaylandApp> = EventLoop::try_new()?;
    let loop_handle = event_loop.handle();

    // Attach Wayland event source to calloop
    WaylandSource::new(conn, event_queue).insert(loop_handle.clone())?;

    // Create channel for UI lifecycle notifications (reload vs redraw)
    let (event_sender, event_channel) = calloop::channel::channel::<AppEvent>();
    let needs_redraw = Arc::new(AtomicBool::new(false));
    let needs_redraw_cb = needs_redraw.clone();
    // Rajadas de eventos (Hyprland/MPRIS/áudio) viram um único re-render por iteração do loop.
    let state_dirty = Arc::new(AtomicBool::new(false));
    let state_dirty_cb = state_dirty.clone();
    // Coalesce rajadas inotify (git pull, Syncthing, matugen) num único reload de árvores.
    let reload_coalescer = Arc::new(Mutex::new(ReloadCoalescer::default_fs()));
    let reload_coalescer_cb = reload_coalescer.clone();
    let reload_trees_queued = Arc::new(AtomicBool::new(false));
    let reload_trees_queued_cb = reload_trees_queued.clone();

    // Fingerprint de áudio/bateria/rede: re-avalia a barra só quando o estado exibido muda.
    let mut last_status_fp: u64 = 0;
    loop_handle.insert_source(event_channel, move |event, _, app: &mut WaylandApp| {
        if let calloop::channel::Event::Msg(app_evt) = event {
            match app_evt {
                AppEvent::Reload(code) => {
                    info!("Hot-reload triggered, recomputing Luau UI tree...");
                    let start = std::time::Instant::now();
                    if let Err(e) = app.reload_script(&code) {
                        error!("Luau script error on hot-reload: {}", e);
                    } else {
                        if let Ok(mut c) = reload_coalescer_cb.lock() {
                            c.cancel();
                        }
                        app.sync_autohide_settings();
                        let _ = app.update_bar_visibility();
                        let _ = app.update_dock_visibility();
                        let elapsed = start.elapsed();
                        info!("Hot-reload successfully applied in {:?}!", elapsed);
                        needs_redraw_cb.store(true, Ordering::Release);
                    }
                }
                AppEvent::ReloadActiveTrees => {
                    reload_trees_queued_cb.store(false, Ordering::Release);
                    if let Ok(mut c) = reload_coalescer_cb.lock() {
                        c.mark_at(Instant::now());
                    }
                }
                AppEvent::ConfigChanged => {
                    match app.runtime.storage.reload_from_config() {
                        Ok(()) => {
                            if let Ok(mut c) = reload_coalescer_cb.lock() {
                                c.cancel();
                            }
                            info!("config.json alterado no disco; configuração recarregada");
                            app.sync_autohide_settings();
                            let _ = app.update_bar_visibility();
                            let _ = app.update_dock_visibility();
                            app.reload_active_trees();
                            needs_redraw_cb.store(true, Ordering::Release);
                        }
                        // Arquivo no meio de uma edição/inválido: mantém a última configuração boa.
                        Err(e) => error!("config.json ignorado: {}", e),
                    }
                }
                AppEvent::Tick => {
                    zenith_services::NotificationService::clean_expired();
                    app.runtime.update_system_signals();
                    let pomo_running = app.runtime.storage.get("services.pomodoro.running").and_then(|v| v.as_bool()).unwrap_or(false);
                    let sw_running = app.runtime.storage.get("ui.calendar.sw_running").and_then(|v| v.as_bool()).unwrap_or(false);
                    let epoch_secs = std::time::SystemTime::now()
                        .duration_since(std::time::UNIX_EPOCH)
                        .map(|d| d.as_secs())
                        .unwrap_or(0);
                    let periodic_poll = epoch_secs.is_multiple_of(10);
                    if pomo_running {
                        let _ = app.runtime.eval_code("Zenith.import('core/pomodoro').tick()");
                    }
                    let status_fp = zenith_services::SystemService::bar_status_fingerprint();
                    if status_fp != last_status_fp || pomo_running || sw_running || periodic_poll {
                        last_status_fp = status_fp;
                        // Estado mudou (volume/bateria/rede/pomodoro/cronômetro): reavalia barra e overlay aberto
                        // com os módulos em cache e DamageRing preservado.
                        let _ = app.refresh_bar();
                        if let Some(id) = app.popup.as_ref().filter(|p| !p.closing).map(|p| p.id.clone()) {
                            let _ = app.reload_popup(&id);
                        }
                        if app.osd.as_ref().is_some_and(|o| !o.closing) {
                            let _ = app.reload_osd();
                        }
                        if app.desktop.as_ref().is_some_and(|d| !d.closing) {
                            let _ = app.reload_desktop();
                        }
                        needs_redraw_cb.store(true, Ordering::Release);
                    }
                    app.sync_autohide_settings();
                    let prev_bar_hidden = app.bar_hidden;
                    let prev_dock_hidden = app.dock_hidden;
                    if app.bar_last_leave.is_none() {
                        let _ = app.update_bar_visibility();
                    }
                    if app.dock_last_leave.is_none() {
                        let _ = app.update_dock_visibility();
                    }
                    let visibility_changed = prev_bar_hidden != app.bar_hidden || prev_dock_hidden != app.dock_hidden;
                    let has_visible = !app.bar_hidden || !app.dock_hidden || app.popup.is_some() || app.osd.is_some() || app.desktop.is_some();
                    if (has_visible || visibility_changed) && !app.runtime.is_idle() {
                        needs_redraw_cb.store(true, Ordering::Release);
                    }
                }
                AppEvent::StateChanged => {
                    state_dirty_cb.store(true, Ordering::Release);
                    // Notificação nova: usa o slot independente `app.osd` ("Toast"), nunca fechando
                    // nem roubando foco de `app.popup` (Launcher/Settings/Audio/Calendar).
                    if zenith_services::NotificationService::take_pending_toast().is_some() {
                        let toasts_on = app.runtime.storage.get("notifications.toasts").and_then(|v| v.as_bool()).unwrap_or(true);
                        let screen_locked = app.session_lock.locked
                            || app.popup.as_ref().is_some_and(|p| p.id.eq_ignore_ascii_case("lock") || p.id.eq_ignore_ascii_case("lockscreen"));
                        if toasts_on && !screen_locked {
                            let _ = app.open_popup("Toast");
                        }
                    }
                }
                AppEvent::DismissPopup => {
                    // Overlays transitórios (auto_close_ms: OSD, Toast) não fecham por troca de foco
                    if let Some(ref popup) = app.popup {
                        let transient = app.popup_deadline.is_some();
                        if !transient && !popup.id.eq_ignore_ascii_case("lock") && !popup.id.eq_ignore_ascii_case("lockscreen") {
                            app.close_popup();
                        }
                    }
                    app.reset_hover_states();
                    if app.bar_last_leave.is_none() {
                        let _ = app.update_bar_visibility();
                    }
                    if app.dock_last_leave.is_none() {
                        let _ = app.update_dock_visibility();
                    }
                    needs_redraw_cb.store(true, Ordering::Release);
                }
            }
        }
    })?;

    // Create channel for IPC socket commands (toggle, open, close)
    let (cmd_sender, cmd_channel) = calloop::channel::channel::<ShellCommand>();

    let cmd_event_sender = event_sender.clone();
    let cmd_script_path = script_path.clone();
    let cmd_needs_redraw = needs_redraw.clone();

    loop_handle.insert_source(cmd_channel, move |event, _, app: &mut WaylandApp| {
        if let calloop::channel::Event::Msg(cmd) = event {
            match cmd {
                ShellCommand::Reload => {
                    if let Some(ref path) = cmd_script_path {
                        if let Ok(code) = fs::read_to_string(path) {
                            let _ = cmd_event_sender.send(AppEvent::Reload(code));
                        }
                    }
                }
                ShellCommand::Toggle(id) => {
                    info!("IPC command: toggle popup/mode '{}'", id);
                    if id == "bar:autohide" {
                        app.execute_action("bar:toggle_autohide");
                    } else if id == "dock:autohide" {
                        app.execute_action("dock:toggle_autohide");
                    } else {
                        app.toggle_popup(&id);
                    }
                    cmd_needs_redraw.store(true, Ordering::Release);
                    let _ = app.request_redraw();
                }
                ShellCommand::Open(id) => {
                    info!("IPC command: open popup '{}'", id);
                    if let Err(e) = app.open_popup(&id) {
                        tracing::warn!("Failed to open popup '{}': {}", id, e);
                    }
                    cmd_needs_redraw.store(true, Ordering::Release);
                    let _ = app.request_redraw();
                }
                ShellCommand::Close => {
                    info!("IPC command: close popup");
                    app.close_popup();
                    cmd_needs_redraw.store(true, Ordering::Release);
                    let _ = app.request_redraw();
                }
                ShellCommand::ToggleInspect => {
                    let current = app.inspect_mode;
                    app.set_inspect_mode(!current);
                    info!("Toggled visual inspector mode to: {}", !current);
                    let _ = app.request_redraw();
                }
                ShellCommand::Eval(code, tx) => {
                    let res = match app.eval_code(&code) {
                        Ok(v) => format!("OK: {}\n", v),
                        Err(e) => format!("ERR: {}\n", e),
                    };
                    let _ = tx.send(res);
                }
                ShellCommand::SettingsGet(key, tx) => {
                    let resp = match app.runtime.storage.get(&key) {
                        Some(val) => format!("OK: {}\n", val),
                        None => format!("ERR: setting '{}' not found\n", key),
                    };
                    let _ = tx.send(resp);
                }
                ShellCommand::SettingsSet(key, val_str, tx) => {
                    let json_val = zenith_runtime::storage::parse_cli_value(&val_str);

                    let res = match app.runtime.storage.set(&key, json_val.clone()) {
                        Ok(_) => {
                            app.runtime.notify_storage_change(&key, &json_val);
                            app.sync_autohide_settings();
                            let _ = app.update_bar_visibility();
                            let _ = app.update_dock_visibility();
                            app.reload_active_trees();
                            cmd_needs_redraw.store(true, Ordering::Release);
                            let _ = app.request_redraw();
                            format!("OK: setting '{}' set to {}\n", key, json_val)
                        }
                        Err(e) => format!("ERR: failed to persist setting '{}': {}\n", key, e),
                    };
                    let _ = tx.send(res);
                }
                ShellCommand::SettingsList(tx) => {
                    let all_map = app.runtime.storage.all();
                    let resp = match serde_json::to_string_pretty(&all_map) {
                        Ok(json_str) => format!("OK: {}\n", json_str),
                        Err(_) => "ERR: failed to serialize settings\n".to_string(),
                    };
                    let _ = tx.send(resp);
                }
                ShellCommand::SettingsSync(tx) => {
                    let resp = match app.runtime.storage.sync_to_config() {
                        Ok(_) => "OK: settings synced to config.json\n".to_string(),
                        Err(e) => format!("ERR: failed to sync settings: {}\n", e),
                    };
                    let _ = tx.send(resp);
                }
                ShellCommand::SettingsReload(tx) => {
                    let resp = match app.runtime.storage.reload_from_config() {
                        Ok(_) => {
                            app.sync_autohide_settings();
                            let _ = app.update_bar_visibility();
                            let _ = app.update_dock_visibility();
                            app.reload_active_trees();
                            cmd_needs_redraw.store(true, Ordering::Release);
                            let _ = app.request_redraw();
                            "OK: settings reloaded from config.json and UI updated\n".to_string()
                        }
                        Err(e) => format!("ERR: failed to reload settings: {}\n", e),
                    };
                    let _ = tx.send(resp);
                }
                ShellCommand::SettingsResetDefaults(tx) => {
                    let _ = app.runtime.storage.clear();
                    let _ = app.runtime.storage.sync_to_config();
                    let resp = match app.runtime.storage.reload_from_config() {
                        Ok(_) => {
                            app.sync_autohide_settings();
                            let _ = app.update_bar_visibility();
                            let _ = app.update_dock_visibility();
                            app.reload_active_trees();
                            cmd_needs_redraw.store(true, Ordering::Release);
                            let _ = app.request_redraw();
                            "OK: settings reset to defaults and UI updated\n".to_string()
                        }
                        Err(e) => format!("ERR: failed to reset settings: {}\n", e),
                    };
                    let _ = tx.send(resp);
                }
                ShellCommand::SettingsProfile(op, name, tx) => {
                    let storage = &app.runtime.storage;
                    let resp = match (op.as_str(), name.as_deref()) {
                        ("list", _) => format!("OK: {}\n", storage.list_profiles().join("\n")),
                        ("save", Some(n)) => match storage.save_profile(n) {
                            Ok(()) => format!("OK: perfil '{}' salvo\n", n),
                            Err(e) => format!("ERR: {}\n", e),
                        },
                        ("load", Some(n)) => match storage.load_profile(n) {
                            Ok(()) => {
                                app.sync_autohide_settings();
                                let _ = app.update_bar_visibility();
                                let _ = app.update_dock_visibility();
                                app.reload_active_trees();
                                cmd_needs_redraw.store(true, Ordering::Release);
                                let _ = app.request_redraw();
                                format!("OK: perfil '{}' aplicado\n", n)
                            }
                            Err(e) => format!("ERR: {}\n", e),
                        },
                        ("delete", Some(n)) => match storage.delete_profile(n) {
                            Ok(true) => format!("OK: perfil '{}' removido\n", n),
                            Ok(false) => format!("ERR: perfil '{}' não existe\n", n),
                            Err(e) => format!("ERR: {}\n", e),
                        },
                        _ => "ERR: uso: settings:profile <list|save|load|delete> [nome]\n".to_string(),
                    };
                    let _ = tx.send(resp);
                }
                ShellCommand::Action(action) => {
                    info!("IPC command: action '{}'", action);
                    app.execute_action(&action);
                    cmd_needs_redraw.store(true, Ordering::Release);
                    let _ = app.request_redraw();
                }
                ShellCommand::Lock => {
                    info!("IPC command: lock screen");
                    app.lock_session();
                    cmd_needs_redraw.store(true, Ordering::Release);
                    let _ = app.request_redraw();
                }
                ShellCommand::Inspect => {
                    info!("IPC command: inspect telemetry");
                }
            }
        }
    })?;

    // Bind UNIX domain control socket using hardened IPC server (0600 perms, SO_PEERCRED, 1s timeout, 64KB cap)
    let sock_path = resolve_socket_path();
    let socket_cmd_sender = cmd_sender.clone();
    let _ipc_handle = zenith_cli::start_ipc_server(sock_path.clone(), move |cmd| {
        let _ = socket_cmd_sender.send(cmd);
        None
    }).map_err(|e| -> Box<dyn std::error::Error> { e })?;

    // Hook Hyprland compositor IPC change listener for sub-10ms UI updates (zero disk I/O)
    let hypr_sender = event_sender.clone();
    zenith_services::HyprlandService::set_change_listener(move || {
        let _ = hypr_sender.send(AppEvent::StateChanged);
    });

    let dismiss_sender = event_sender.clone();
    zenith_services::HyprlandService::set_focus_change_listener(move || {
        let _ = dismiss_sender.send(AppEvent::DismissPopup);
    });

    // Hook Notification Daemon change listener for instant UI updates (zero disk I/O)
    let notif_sender = event_sender.clone();
    zenith_services::NotificationService::set_change_listener(move || {
        let _ = notif_sender.send(AppEvent::StateChanged);
    });

    // Hook Audio change listener for instant volume/mute UI updates (zero polling)
    let audio_sender = event_sender.clone();
    zenith_services::AudioService::set_change_listener(move || {
        let _ = audio_sender.send(AppEvent::StateChanged);
    });

    // Hook MPRIS media change listener for instant track/playback UI updates
    let mpris_sender = event_sender.clone();
    zenith_services::MprisService::set_change_listener(move || {
        let _ = mpris_sender.send(AppEvent::StateChanged);
    });

    // Hook System Tray (SNI Watcher/Host) change listener for instant tray updates
    let tray_sender = event_sender.clone();
    zenith_services::TrayService::set_change_listener(move || {
        let _ = tray_sender.send(AppEvent::StateChanged);
    });

    // Hook Theme change listener for instant theme updates (zero polling)
    let theme_sender = event_sender.clone();
    zenith_services::ThemeWatcher::set_change_listener(move || {
        let _ = theme_sender.send(AppEvent::ReloadActiveTrees);
    });

    // Hook worker pool completion ping to immediately dispatch async callbacks in calloop
    let (worker_ping, worker_ping_source) = calloop::ping::make_ping()?;
    let ping_needs_redraw = needs_redraw.clone();
    loop_handle.insert_source(worker_ping_source, move |(), _, app: &mut WaylandApp| {
        if let Ok(count) = app.poll_async_tasks() {
            if count > 0 {
                ping_needs_redraw.store(true, Ordering::Release);
                let _ = app.request_redraw();
            }
        }
    })?;
    app.runtime.set_worker_completion_notifier(Arc::new(move || {
        worker_ping.ping();
    }));

    // Integrated 1-second calloop timer for clock & hardware telemetry updates (zero wakeups when animations paused)
    let ticker_sender = event_sender.clone();
    let timer = calloop::timer::Timer::from_duration(Duration::from_secs(1));
    loop_handle.insert_source(timer, move |_deadline, _, app: &mut WaylandApp| {
        if !app.should_pause_animations() || !app.bar_hidden || !app.dock_hidden {
            let _ = ticker_sender.send(AppEvent::Tick);
        }
        calloop::timer::TimeoutAction::ToDuration(Duration::from_secs(1))
    })?;

    // Start background file watcher if config exists
    let _watcher = if let Some(ref path) = script_path {
        let watch_path = path.clone();
        let watcher_sender = event_sender.clone();
        let reload_trees_queued_watcher = reload_trees_queued.clone();
        let mut watcher = RecommendedWatcher::new(
            move |res: notify::Result<notify::Event>| {
                let Ok(event) = res else { return };
                if !matches!(event.kind, EventKind::Modify(_) | EventKind::Create(_)) {
                    return;
                }
                let names: Vec<&str> = event
                    .paths
                    .iter()
                    .filter_map(|p| p.file_name().and_then(|n| n.to_str()))
                    .collect();
                // Temporários de escrita atômica (storage/config), Syncthing e backups de editor nunca disparam reload.
                if names.iter().all(|n| {
                    n.contains(".tmp.")
                        || n.ends_with(".tmp")
                        || n.starts_with(".syncthing.")
                        || n.ends_with('~')
                        || *n == "storage.json"
                }) {
                    return;
                }
                let mut queue_tree_reload = false;
                if names.iter().any(|n| matches!(*n, "colors.json" | "theme.json" | "palette.json")) {
                    zenith_services::SystemService::invalidate_theme_cache();
                    queue_tree_reload = true;
                } else if names.contains(&"config.json") {
                    let _ = watcher_sender.send(AppEvent::ConfigChanged);
                } else if event.paths.iter().any(|p| p == &watch_path) {
                    if let Ok(code) = fs::read_to_string(&watch_path) {
                        let _ = watcher_sender.send(AppEvent::Reload(code));
                    }
                } else if event
                    .paths
                    .iter()
                    .any(|p| matches!(p.extension().and_then(|e| e.to_str()), Some("luau") | Some("lua")))
                {
                    queue_tree_reload = true;
                }
                if queue_tree_reload
                    && !reload_trees_queued_watcher.swap(true, Ordering::AcqRel)
                    && watcher_sender.send(AppEvent::ReloadActiveTrees).is_err()
                {
                    reload_trees_queued_watcher.store(false, Ordering::Release);
                }
            },
            Config::default().with_poll_interval(Duration::from_millis(50)),
        )?;
        // Diretório do script (recursivo) captura renames atômicos de editores e módulos aninhados.
        let config_dir = path.parent().unwrap_or(path).to_path_buf();
        watcher.watch(&config_dir, RecursiveMode::Recursive)?;
        info!("Hot-reload watcher active on directory: {} (recursive)", config_dir.display());
        // Paleta Matugen (tema dinâmico) sem polling.
        if let Ok(home) = std::env::var("HOME") {
            let matugen_cache = PathBuf::from(&home).join(".cache/matugen");
            if matugen_cache.exists() {
                let _ = watcher.watch(&matugen_cache, RecursiveMode::Recursive);
            }
        }
        Some(watcher)
    } else {
        None
    };

    info!("Wayland connection established. Entering unified event loop...");

    let mut last_draw = std::time::Instant::now() - Duration::from_millis(100);

    while app.running {
        let autohide_delay = app.get_autohide_delay();
        let leave_timeout = [app.dock_last_leave, app.bar_last_leave]
            .into_iter()
            .flatten()
            .map(|t| autohide_delay.saturating_sub(t.elapsed()))
            .min();

        let any_frame_pending = app.bars.iter().any(|b| b.frame_callback_pending)
            || app.dock.as_ref().map(|d| d.frame_callback_pending).unwrap_or(false)
            || app.popup.as_ref().map(|p| p.frame_callback_pending).unwrap_or(false)
            || app.osd.as_ref().map(|o| o.frame_callback_pending).unwrap_or(false)
            || app.desktop.as_ref().map(|d| d.frame_callback_pending).unwrap_or(false);

        let now = Instant::now();
        let reload_timeout = reload_coalescer
            .lock()
            .ok()
            .and_then(|c| c.time_until_fire(now));

        let next_deadline = [app.popup_deadline, app.osd_deadline].into_iter().flatten().min();

        let base_timeout = if needs_redraw.load(Ordering::Acquire) {
            if !any_frame_pending {
                Some(Duration::ZERO)
            } else {
                Some(Duration::from_millis(8))
            }
        } else if let Some(deadline) = next_deadline {
            Some(deadline.saturating_duration_since(now).max(Duration::from_millis(1)))
        } else if let Some(lt) = leave_timeout {
            Some(lt.max(Duration::from_millis(1)))
        } else if app.tooltip_hover.is_some() {
            Some(Duration::from_millis(50))
        } else {
            None
        };

        let timeout = [base_timeout, reload_timeout].into_iter().flatten().min();

        event_loop.dispatch(timeout, &mut app)?;
        let should_reload_trees = reload_coalescer
            .lock()
            .is_ok_and(|mut c| c.take_ready(Instant::now()));
        if should_reload_trees {
            info!("Hot-reload triggered for module/overlay, refreshing Luau module cache and active trees...");
            let start = Instant::now();
            app.sync_autohide_settings();
            let _ = app.update_bar_visibility();
            let _ = app.update_dock_visibility();
            app.reload_active_trees();
            let elapsed = start.elapsed();
            info!("Active trees and Luau module cache reloaded in {:?}!", elapsed);
            needs_redraw.store(true, Ordering::Release);
        }
        if state_dirty.swap(false, Ordering::AcqRel) {
            app.refresh_state();
            needs_redraw.store(true, Ordering::Release);
        }

        if app.tooltip_hover.is_some() && app.check_tooltip_timer() {
            needs_redraw.store(true, Ordering::Release);
        }

        if app.runtime.check_close_requested() {
            app.close_popup();
            needs_redraw.store(true, Ordering::Release);
        }
        if app.check_popup_auto_close(std::time::Instant::now()) {
            needs_redraw.store(true, Ordering::Release);
        }

        // Handle dock auto-hide debounce timer when cursor leaves dock
        if let Some(leave_time) = app.dock_last_leave {
            if leave_time.elapsed() >= autohide_delay {
                app.dock_last_leave = None;
                if let Err(e) = app.update_dock_visibility() {
                    error!("Failed to update dock auto-hide visibility: {}", e);
                }
                needs_redraw.store(true, Ordering::Release);
            }
        }

        // Handle bar auto-hide debounce timer when cursor leaves bar
        if let Some(leave_time) = app.bar_last_leave {
            if leave_time.elapsed() >= autohide_delay {
                app.bar_last_leave = None;
                if let Err(e) = app.update_bar_visibility() {
                    error!("Failed to update bar auto-hide visibility: {}", e);
                }
                needs_redraw.store(true, Ordering::Release);
            }
        }

        if needs_redraw.load(Ordering::Acquire) && (!any_frame_pending || last_draw.elapsed() >= Duration::from_millis(8)) {
            needs_redraw.store(false, Ordering::Release);
            last_draw = std::time::Instant::now();
            if let Err(e) = app.request_redraw() {
                error!("Failed to redraw surfaces: {}", e);
            }
        }
    }

    if sock_path.exists() {
        let _ = fs::remove_file(&sock_path);
    }

    info!("Zenith Desktop Shell exited cleanly.");
    Ok(())
}

fn non_empty_str(val: Option<&serde_json::Value>) -> Option<String> {
    val?.as_str()
        .map(str::trim)
        .filter(|f| !f.is_empty())
        .map(String::from)
}

fn extract_ui_font(obj: &serde_json::Value) -> Option<String> {
    non_empty_str(obj.get("appearance.fontUI"))
        .or_else(|| non_empty_str(obj.get("appearance").and_then(|a| a.get("fontUI"))))
}

fn font_from_storage_json(root: &serde_json::Value) -> Option<String> {
    root.get("overrides")
        .and_then(extract_ui_font)
        .or_else(|| extract_ui_font(root))
}

fn read_json_file(path: &Path) -> Option<serde_json::Value> {
    let raw = fs::read_to_string(path).ok()?;
    serde_json::from_str(&raw).ok()
}

fn configured_ui_font_from(storage_path: Option<&Path>, config_path: Option<&Path>) -> Option<String> {
    if let Some(font) = storage_path
        .and_then(read_json_file)
        .as_ref()
        .and_then(font_from_storage_json)
    {
        return Some(font);
    }
    config_path
        .and_then(read_json_file)
        .as_ref()
        .and_then(extract_ui_font)
}

/// `appearance.fontUI` com precedência para `storage.json` (overrides de runtime) sobre `config.json`.
fn configured_ui_font() -> Option<String> {
    let storage_path = zenith_runtime::StorageEngine::default_storage_path();
    let config_path = zenith_core::paths::find_config_file("config.json");
    configured_ui_font_from(Some(&storage_path), config_path.as_deref())
}

fn run_repl() -> Result<(), Box<dyn std::error::Error>> {
    let sock_path = resolve_socket_path();
    if !sock_path.exists() {
        eprintln!(
            "Error: Zenith daemon is not running (socket not found at {}).",
            sock_path.display()
        );
        std::process::exit(1);
    }

    println!("╔══════════════════════════════════════════════════════════╗");
    println!("║  🌟 Zenith Live REPL (Engine Base v3)                    ║");
    println!("║  Interactive Luau shell connected to active daemon       ║");
    println!("║  Commands: Zenith.Storage.all(), toggle <id>, quit      ║");
    println!("╚══════════════════════════════════════════════════════════╝");
    println!();

    let stdin = std::io::stdin();
    loop {
        print!("zenith> ");
        std::io::stdout().flush()?;

        let mut line = String::new();
        if stdin.read_line(&mut line)? == 0 {
            break;
        }

        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }
        if trimmed == "exit" || trimmed == "quit" {
            println!("Goodbye!");
            break;
        }

        let cmd_to_send = if trimmed.starts_with("toggle ")
            || trimmed.starts_with("open ")
            || trimmed == "close"
            || trimmed == "reload"
            || trimmed == "inspect"
            || trimmed == "inspect:toggle"
            || trimmed.starts_with("eval ")
            || trimmed.starts_with("settings:")
        {
            trimmed.to_string()
        } else if let Some(stripped) = trimmed.strip_prefix("settings ") {
            let parts: Vec<&str> = stripped.split_whitespace().collect();
            match parts.as_slice() {
                ["get", key] => format!("settings:get {}", key),
                ["set", key, val] => format!("settings:set {} {}", key, val),
                ["list"] | ["all"] => "settings:list".to_string(),
                ["sync"] => "settings:sync".to_string(),
                ["reload"] => "settings:reload".to_string(),
                ["profile", op, name @ ..] => format!("settings:profile {} {}", op, name.join(" ")),
                _ => format!("eval {}", trimmed),
            }
        } else {
            format!("eval {}", trimmed)
        };

        let mut stream = match UnixStream::connect(&sock_path) {
            Ok(s) => s,
            Err(e) => {
                eprintln!("Lost connection to Zenith daemon: {}", e);
                break;
            }
        };

        stream.set_read_timeout(Some(Duration::from_secs(5)))?;
        stream.write_all(format!("{}\n", cmd_to_send).as_bytes())?;

        let mut reader = BufReader::new(stream);
        let mut response = String::new();
        while let Ok(n) = reader.read_line(&mut response) {
            if n == 0 { break; }
        }

        let trimmed_resp = response.trim();
        if let Some(ok_res) = trimmed_resp.strip_prefix("OK: ") {
            println!("{}", ok_res);
        } else if let Some(err_res) = trimmed_resp.strip_prefix("ERR: ") {
            eprintln!("Error: {}", err_res);
        } else if !trimmed_resp.is_empty() {
            println!("{}", trimmed_resp);
        }
    }

    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicUsize, Ordering as AtomicOrdering};

    fn make_temp_dir(label: &str) -> PathBuf {
        static SEQ: AtomicUsize = AtomicUsize::new(0);
        let dir = std::env::temp_dir().join(format!(
            "zenith_cli_font_test_{}_{}_{}",
            label,
            std::process::id(),
            SEQ.fetch_add(1, AtomicOrdering::Relaxed)
        ));
        fs::create_dir_all(&dir).expect("create temp dir");
        dir
    }

    #[test]
    fn test_configured_ui_font_storage_v2_nested_overrides_config() {
        let dir = make_temp_dir("v2_nested");
        let storage = dir.join("storage.json");
        let config = dir.join("config.json");

        fs::write(&config, r#"{"appearance": {"fontUI": "Inter"}}"#).unwrap();
        fs::write(
            &storage,
            r#"{"version": 2, "overrides": {"appearance": {"fontUI": "Fira Sans"}}}"#,
        )
        .unwrap();

        assert_eq!(
            configured_ui_font_from(Some(&storage), Some(&config)).as_deref(),
            Some("Fira Sans")
        );
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn test_configured_ui_font_storage_flat_and_nested_root_override_config() {
        let dir = make_temp_dir("flat_root");
        let storage = dir.join("storage.json");
        let config = dir.join("config.json");

        fs::write(&config, r#"{"appearance": {"fontUI": "Inter"}}"#).unwrap();

        // Chave plana dentro de overrides (v2)
        fs::write(
            &storage,
            r#"{"version": 2, "overrides": {"appearance.fontUI": "JetBrainsMono Nerd Font"}}"#,
        )
        .unwrap();
        assert_eq!(
            configured_ui_font_from(Some(&storage), Some(&config)).as_deref(),
            Some("JetBrainsMono Nerd Font")
        );

        // Chave plana na raiz do storage.json
        fs::write(&storage, r#"{"appearance.fontUI": "IBM Plex Sans"}"#).unwrap();
        assert_eq!(
            configured_ui_font_from(Some(&storage), Some(&config)).as_deref(),
            Some("IBM Plex Sans")
        );

        // Chave aninhada na raiz do storage.json
        fs::write(&storage, r#"{"appearance": {"fontUI": "Ubuntu"}}"#).unwrap();
        assert_eq!(
            configured_ui_font_from(Some(&storage), Some(&config)).as_deref(),
            Some("Ubuntu")
        );

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn test_configured_ui_font_falls_back_to_config_when_storage_empty_missing_or_invalid() {
        let dir = make_temp_dir("fallback");
        let storage = dir.join("storage.json");
        let config = dir.join("config.json");

        fs::write(&config, r#"{"appearance": {"fontUI": "Inter"}}"#).unwrap();

        // Ausente
        assert_eq!(
            configured_ui_font_from(Some(&storage), Some(&config)).as_deref(),
            Some("Inter")
        );

        // String vazia / espaços em storage.json
        fs::write(
            &storage,
            r#"{"version": 2, "overrides": {"appearance": {"fontUI": "   "}}}"#,
        )
        .unwrap();
        assert_eq!(
            configured_ui_font_from(Some(&storage), Some(&config)).as_deref(),
            Some("Inter")
        );

        // JSON inválido em storage.json
        fs::write(&storage, r#"{not valid json"#).unwrap();
        assert_eq!(
            configured_ui_font_from(Some(&storage), Some(&config)).as_deref(),
            Some("Inter")
        );

        // Sem config.json nem storage.json válidos
        assert_eq!(configured_ui_font_from(Some(&storage), None), None);

        let _ = fs::remove_dir_all(&dir);
    }
}
