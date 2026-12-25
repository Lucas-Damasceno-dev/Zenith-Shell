//! Snapshots visuais (PNG) da shell real: barra em cada preset e cada overlay, renderizados off-screen
//! pelo pipeline SHM com a paleta ativa do usuário (Matugen). Ferramenta de revisão estética, não gate:
//!
//! `ZENITH_SNAPSHOT_DIR=/tmp/zenith-snap just snapshots`
//!
//! Variáveis: `ZENITH_SNAPSHOT_WIDTH` (largura da barra, padrão 1366), `ZENITH_SNAPSHOT_DARK` (0 = claro).

use std::path::Path;
use zenith_tests::use_repo_config;
use zenith_wayland::headless::HeadlessEngine;

const SAMPLE_SERVICES: &str = r#"
    local S = Zenith.Services
    S.Workspaces = function() return { active = 2, workspaces = {
        { id = 1, name = "1", windows = 2, urgent = false }, { id = 2, name = "2", windows = 1, urgent = false },
        { id = 3, name = "3", windows = 0, urgent = false }, { id = 4, name = "4", windows = 1, urgent = true } } } end
    S.ActiveWindow = function() return { title = "zenith-shell — nvim", class = "kitty", address = "0x1" } end
    S.Audio = function() return { volume = 62, muted = false } end
    S.AudioSinks = function() return { { id = 41, name = "Alto-falantes", is_default = true }, { id = 52, name = "Fone USB", is_default = false } } end
    S.Network = function() return { connected = true, type = "wifi", ssid = "Casa", ip = "192.168.0.10", signal = 78 } end
    S.Battery = function() return { percent = 64, charging = false, status = "Discharging" } end
    S.Brightness = function() return { percent = 70, current = 700, max = 1000, device = "intel_backlight" } end
    S.Cpu = function() return { percent = 34, cores = 8, temp = 52 } end
    S.cpu = S.Cpu
    S.Gpu = function() return { available = true, name = "AMDGPU", percent = 24, vram_used_mb = 1420, vram_total_mb = 4096, temp = 56 } end
    S.gpu = S.Gpu
    S.NetStats = function() return { rx_kbps = 1420, tx_kbps = 280, rx_history = { 320, 480, 610, 540, 890, 1120, 980, 1260, 1490, 1340, 1420 }, tx_history = { 80, 120, 95, 140, 210, 180, 240, 220, 260, 250, 280 } } end
    S.net_stats = S.NetStats
    S.Media = function() return { is_available = true, player_name = "spotify", status = "Playing", title = "Clair de Lune", artist = "Debussy", album = "Suite bergamasque", length = 302, position = 118 } end
    S.MediaPosition = function() return 118 end
    S.Spectrum = function() return { 0.18, 0.35, 0.58, 0.82, 0.64, 0.91, 0.72, 0.48, 0.66, 0.85, 0.54, 0.38, 0.62, 0.44, 0.28, 0.16 } end
    S.Weather = function() return { temp = 27, condition = "Ensolarado", icon = "󰖙", city = "Recife",
        feels_like = 30, humidity = 68, wind_kmh = 14, wind_dir = "SE", uv = 7, pressure = 1013, sunrise = "05:02", sunset = "17:31",
        hourly = {
            { time = "12:00", temp = 29, icon = "󰖙", rain = "0" },
            { time = "15:00", temp = 28, icon = "󰖙", rain = "0" },
            { time = "18:00", temp = 26, icon = "󰖕", rain = "10" },
            { time = "21:00", temp = 25, icon = "󰖔", rain = "20" },
            { time = "00:00", temp = 24, icon = "󰖔", rain = "30" },
            { time = "03:00", temp = 23, icon = "󰖔", rain = "15" },
            { time = "06:00", temp = 25, icon = "󰖙", rain = "5" },
        },
        daily = {
            { day = "Hoje", min = 24, max = 29, icon = "󰖙", precip_prob = 5 },
            { day = "Sáb", min = 23, max = 28, icon = "󰖗", precip_prob = 45 },
            { day = "Dom", min = 23, max = 30, icon = "󰖕", precip_prob = 20 },
            { day = "Seg", min = 24, max = 31, icon = "󰖙", precip_prob = 10 },
            { day = "Ter", min = 22, max = 27, icon = "󰖗", precip_prob = 65 },
            { day = "Qua", min = 23, max = 29, icon = "󰖕", precip_prob = 15 },
        } } end
    S.Tray = function() return {} end
    -- Histórico como o serviço entrega: mais recente primeiro
    S.NotificationHistory = function() return {
        { id = 2, app_name = "Calendário", summary = "Reunião em 10 min", body = "Revisão de design da shell", urgency = 2, time = "14:20" },
        { id = 1, app_name = "Firefox", summary = "Download concluído", body = "nixos-25.05.iso", urgency = 1, time = "14:02" } } end
    S.IsDND = function() return false end
    S.ClipboardHistory = function() return { { id = "1", text = "cargo test --workspace", is_image = false }, { id = "2", text = "", is_image = true },
        { id = "3", text = "https://github.com/Lucas-Damasceno-dev", is_image = false } } end
    S.PowerProfile = function() return "balanced" end
    S.Notifications = function() return { { id = 2, app_name = "Calendário", summary = "Reunião em 10 min", body = "Revisão de design da shell", urgency = 1 } } end
    S.Clients = function() return {
        { address = "0x1", title = "nvim", class = "foot", workspace = 1, focused = true },
        { address = "0x2", title = "Docs", class = "org.gnome.Nautilus", workspace = 2, focused = false } } end
    S.WifiEnabled = function() return true end
    S.WifiScan = function() return {
        { ssid = "Casa", signal = 78, security = "WPA2", in_use = true }, { ssid = "Café do Centro", signal = 55, security = "", in_use = false },
        { ssid = "Vizinho 5G", signal = 32, security = "WPA2", in_use = false } } end
    S.Bluetooth = function() return { powered = true, connected = true, device_name = "Fone XM4", devices = {
        { mac = "AA:BB", name = "Fone XM4", connected = true, battery = 80 }, { mac = "CC:DD", name = "Teclado K380", connected = false, battery = 0 } } } end
"#;

const OVERLAYS: [&str; 30] = [
    "Settings", "Launcher", "Calendar", "Media", "Audio", "Power", "Notifications", "OSD", "Clipboard", "Network", "Bluetooth", "Toast",
    // Paridade Quickshell
    "ControlCenter", "Battery", "SystemMonitor", "USB", "Expose", "Scratchpad", "DynamicIsland", "Weather", "Utility", "RecordingHud",
    "Wallpaper", "CheatSheet", "WorkspaceSwitcher", "Phone", "ErrorLog", "Translator", "WindowLayout", "AiChat",
];

fn save_png(buffer: Vec<u8>, width: u32, height: u32, path: &Path) {
    let size = tiny_skia::IntSize::from_wh(width, height).expect("dimensões válidas");
    let pixmap = tiny_skia::Pixmap::from_vec(buffer, size).expect("buffer RGBA pré-multiplicado");
    pixmap.save_png(path).unwrap_or_else(|e| panic!("{}: {}", path.display(), e));
}

#[test]
#[ignore = "gera PNGs para revisão visual; rode com ZENITH_SNAPSHOT_DIR definido"]
fn render_visual_snapshots() {
    let Ok(out) = std::env::var("ZENITH_SNAPSHOT_DIR") else {
        eprintln!("ZENITH_SNAPSHOT_DIR não definido: nada a fazer");
        return;
    };
    let out = std::path::PathBuf::from(out);
    std::fs::create_dir_all(&out).expect("criar diretório de snapshots");
    let width: u32 = std::env::var("ZENITH_SNAPSHOT_WIDTH").ok().and_then(|v| v.parse().ok()).unwrap_or(1366);
    let dark = std::env::var("ZENITH_SNAPSHOT_DARK").map(|v| v != "0").unwrap_or(true);

    let root = use_repo_config();
    let mut engine = HeadlessEngine::new().expect("HeadlessEngine");
    engine
        .runtime
        .eval_code(&format!("Zenith.Storage.set(\"appearance.darkMode\", {})", dark))
        .expect("modo de cor");
    // Dados fixos: snapshots reproduzíveis e sem conteúdo real da sessão (títulos, clipboard, notificações)
    engine.runtime.eval_code(SAMPLE_SERVICES).expect("serviços de amostra");

    let bar = std::fs::read_to_string(root.join("bar.luau")).expect("bar.luau");
    let presets = engine
        .runtime
        .eval_code(
            "local ids = {} for _, p in ipairs(Zenith.import(\"bar/formats\").list) do table.insert(ids, p.id) end \
             return table.concat(ids, \",\")",
        )
        .expect("lista de presets");
    for (idx, preset) in presets.split(',').filter(|p| !p.is_empty()).enumerate() {
        engine
            .runtime
            .eval_code(&format!(
                "Zenith.import(\"bar/formats\").apply(Zenith.import(\"core/store\"), \"{}\")",
                preset
            ))
            .expect("aplicar preset");
        engine.runtime.clear_module_cache();
        let height: u32 = engine
            .runtime
            .eval_code(
                "local S = Zenith.import(\"core/store\") \
                 return tostring(S.get(\"bar.geometry.height\", 36) + S.get(\"bar.geometry.margin_top\", 0) + S.get(\"bar.geometry.margin_bottom\", 0))",
            )
            .ok()
            .and_then(|v| v.trim().parse::<f64>().ok())
            .map(|v| v.ceil() as u32)
            .unwrap_or(44)
            .max(1);
        let buffer = engine.render_to_buffer(&bar, width, height).expect("render da barra");
        save_png(buffer, width, height, &out.join(format!("bar_{:02}_{}.png", idx + 1, preset)));
    }

    // Configurações também na página Aparência (as demais categorias usam as mesmas primitivas)
    for (name, category, tab) in [
        ("Settings", "bar", "formats"),
        ("Settings_clusters", "bar", "clusters"),
        ("Settings_appearance", "appearance", "formats"),
        ("Settings_dock", "dock", "formats"),
        ("Settings_overlays", "overlays", "formats"),
        ("Settings_system", "system", "formats"),
        ("Settings_volume", "volume", "formats"),
    ] {
        engine.runtime.clear_module_cache();
        engine
            .runtime
            .eval_code(&format!(
                "Zenith.Storage.set(\"ui.settings.category\", \"{}\") Zenith.Storage.set(\"ui.settings.bar_tab\", \"{}\") Zenith.Storage.set(\"dock.enabled\", true)",
                category, tab
            ))
            .expect("categoria");
        let src = std::fs::read_to_string(root.join("overlays/Settings.luau")).expect("Settings");
        let buffer = engine.render_to_buffer(&src, 1040, 660).expect("render das Configurações");
        save_png(buffer, 1040, 660, &out.join(format!("overlay_{}.png", name)));
    }

    // Abaixo da dobra das páginas: quadro de arrastar (Clusters) e cartão comum de estilo/ações do widget
    engine.runtime.clear_module_cache();
    let board = r#"
        local C = Zenith.import("settings/components")
        local Theme = Zenith.import("core/theme")
        return Zenith.Box({ direction = "column", gap = 12, width = 760, height = 720, padding = 10, background = Theme.background,
            children = { C.drag_board(), C.widget_options("volume") } })"#;
    let buffer = engine.render_to_buffer(board, 760, 720).expect("render do quadro");
    save_png(buffer, 760, 720, &out.join("settings_board_and_widget_options.png"));

    // Widget personalizado (instância criada pelo menu) e a página dele
    engine.runtime.clear_module_cache();
    engine
        .runtime
        .eval_code(r#"Zenith.Storage.set("bar.custom_widgets", { "custom_1" })
            Zenith.Storage.set("bar.custom_1", { enabled = true, position = "right", slot = 1, label = "Uptime", icon = "󰔟", command = "uptime -p", interval_s = 60, max_chars = 24 })
            Zenith.Storage.set("ephemeral:custom.custom_1.output", "up 3 hours, 12 minutes")
            Zenith.Storage.set("ephemeral:custom.custom_1.next_run", 4102444800)
            Zenith.Storage.set("ui.settings.category", "custom_1")"#)
        .expect("instância personalizada");
    let src = std::fs::read_to_string(root.join("overlays/Settings.luau")).expect("Settings");
    let buffer = engine.render_to_buffer(&src, 1040, 660).expect("render da página personalizada");
    save_png(buffer, 1040, 660, &out.join("overlay_Settings_custom.png"));

    for name in OVERLAYS.iter().filter(|n| **n != "Settings") {
        engine.runtime.clear_module_cache();
        let src = std::fs::read_to_string(root.join(format!("overlays/{}.luau", name))).expect("overlay");
        let node = engine.runtime.eval_ui(&src).unwrap_or_else(|e| panic!("{}: {:?}", name, e));
        let meta = node.window_meta().expect("overlay declara Zenith.Window");
        let (w, h) = (meta.width.unwrap_or(400), meta.height.unwrap_or(300));
        let buffer = engine.render_to_buffer(&src, w, h).expect("render do overlay");
        save_png(buffer, w, h, &out.join(format!("overlay_{}.png", name)));
    }
    // Dock: superfície própria (Box, não Window), na largura da tela
    engine.runtime.clear_module_cache();
    let dock = std::fs::read_to_string(root.join("overlays/Dock.luau")).expect("Dock");
    let buffer = engine.render_to_buffer(&dock, width, 58).expect("render do dock");
    save_png(buffer, width, 58, &out.join("dock.png"));

    // LockScreen: superfície de tela cheia (`anchor = "all"`, sem width/height fixos)
    engine.runtime.clear_module_cache();
    let lock = std::fs::read_to_string(root.join("overlays/LockScreen.luau")).expect("LockScreen");
    let buffer = engine.render_to_buffer(&lock, width, 768).expect("render do LockScreen");
    save_png(buffer, width, 768, &out.join("overlay_LockScreen.png"));
    eprintln!("snapshots em {}", out.display());
}

fn assert_render_contracts(name: &str, dark: bool, width: u32, height: u32, buffer: &[u8]) {
    use std::collections::HashSet;

    let expected_len = (width as usize) * (height as usize) * 4;
    assert_eq!(
        buffer.len(),
        expected_len,
        "{} ({}): tamanho de buffer inesperado",
        name,
        if dark { "dark" } else { "light" }
    );

    let total_pixels = (width as usize) * (height as usize);
    let mut visible_pixels = 0usize;
    let mut distinct_rgb = HashSet::new();
    let mut min_lum = f64::INFINITY;
    let mut max_lum = f64::NEG_INFINITY;
    let mut opaque_luminances = Vec::new();

    for px in buffer.chunks_exact(4) {
        let a = px[3];
        if a > 0 {
            visible_pixels += 1;
            let af = a as f64;
            let r = ((px[0] as f64 * 255.0) / af).round().clamp(0.0, 255.0) as u8;
            let g = ((px[1] as f64 * 255.0) / af).round().clamp(0.0, 255.0) as u8;
            let b = ((px[2] as f64 * 255.0) / af).round().clamp(0.0, 255.0) as u8;
            distinct_rgb.insert((r, g, b));

            let max_c = r.max(g).max(b) as f64;
            let min_c = r.min(g).min(b) as f64;
            let lum = (max_c + min_c) / (2.0 * 255.0);
            if lum < min_lum {
                min_lum = lum;
            }
            if lum > max_lum {
                max_lum = lum;
            }
            if a >= 240 {
                opaque_luminances.push(lum);
            }
        }
    }

    let visible_ratio = visible_pixels as f64 / total_pixels as f64;
    assert!(
        visible_ratio > 0.10,
        "{} ({}): poucos pixels visíveis ({:.2}% <= 10%)",
        name,
        if dark { "dark" } else { "light" },
        visible_ratio * 100.0
    );
    assert!(
        distinct_rgb.len() >= 10 && (max_lum - min_lum) > 0.05,
        "{} ({}): variância de cor insuficiente (cores distintas={}, delta_L={:.3})",
        name,
        if dark { "dark" } else { "light" },
        distinct_rgb.len(),
        max_lum - min_lum
    );

    if !dark {
        assert!(
            !opaque_luminances.is_empty(),
            "{} (light): nenhum pixel opaco (a >= 240) para verificar contrato Anti-VGA",
            name
        );
        opaque_luminances.sort_by(f64::total_cmp);
        let p98_idx = (((opaque_luminances.len() - 1) as f64) * 0.98).round() as usize;
        let p98_lum = opaque_luminances[p98_idx];
        assert!(
            p98_lum <= 0.89,
            "{} (light): violação Anti-VGA — percentil 98 de L = {:.4} > 0.89",
            name,
            p98_lum
        );
        eprintln!(
            "visual contract {} [light]: {}x{}, visible={:.1}%, distinct={}, p98_L={:.4}",
            name,
            width,
            height,
            visible_ratio * 100.0,
            distinct_rgb.len(),
            p98_lum
        );
    } else {
        eprintln!(
            "visual contract {} [dark]: {}x{}, visible={:.1}%, distinct={}, L=[{:.3},{:.3}]",
            name,
            width,
            height,
            visible_ratio * 100.0,
            distinct_rgb.len(),
            min_lum,
            max_lum
        );
    }
}

#[test]
fn test_visual_antivga_and_render_contracts() {
    let root = use_repo_config();
    let bar_src = std::fs::read_to_string(root.join("bar.luau")).expect("bar.luau");
    let control_center_src =
        std::fs::read_to_string(root.join("overlays/ControlCenter.luau")).expect("ControlCenter.luau");
    let osd_src = std::fs::read_to_string(root.join("overlays/OSD.luau")).expect("OSD.luau");

    let mut engine = HeadlessEngine::new().expect("HeadlessEngine");
    engine.runtime.eval_code(SAMPLE_SERVICES).expect("serviços de amostra");

    for dark in [true, false] {
        engine
            .runtime
            .eval_code(&format!(
                "Zenith.Storage.set(\"appearance.palette\", \"zenith\") \
                 Zenith.Storage.set(\"appearance.darkMode\", {})",
                dark
            ))
            .expect("configurar paleta e modo");
        engine.runtime.clear_module_cache();

        let bar_buf = engine.render_to_buffer(&bar_src, 1366, 44).expect("render bar");
        assert_render_contracts("bar", dark, 1366, 44, &bar_buf);

        for (name, src) in [
            ("ControlCenter", control_center_src.as_str()),
            ("OSD", osd_src.as_str()),
        ] {
            engine.runtime.clear_module_cache();
            let node = engine.runtime.eval_ui(src).unwrap_or_else(|e| panic!("{}: {:?}", name, e));
            let meta = node.window_meta().expect("overlay declara Zenith.Window");
            let (w, h) = (meta.width.unwrap_or(400), meta.height.unwrap_or(300));
            let buf = engine.render_to_buffer(src, w, h).expect("render overlay");
            assert_render_contracts(name, dark, w, h, &buf);
        }
    }
}
