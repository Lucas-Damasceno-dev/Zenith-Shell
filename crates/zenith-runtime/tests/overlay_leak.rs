//! Teste automatizado de vazamento de memória (overlay leak test).
//!
//! Automatiza o item 10.3 de `docs/EMPIRICAL_TESTING_CHECKLIST.md`:
//! "Teste de Estresse de Abertura/Fechamento (Ciclo Rápido)".
//!
//! Avalia repetidamente todos os overlays e a barra no runtime Luau isolado e prova
//! que a memória da VM e do processo não cresce linearmente (sem leak de módulos,
//! sinais, subscriptions do Store ou closures).

use std::fs;
use std::path::PathBuf;
use std::time::Instant;
use zenith_runtime::LuauRuntime;

/// Mocks de serviços para avaliação determinística em ambiente de teste headless.
/// Substitui serviços de hardware/D-Bus/IPC por funções puras e mockadas em Luau.
const WIDGET_MOCKS: &str = r#"
    Zenith.Services.Workspaces = function()
        return { active = 2, workspaces = {
            { id = 1, name = "1", windows = 2, urgent = false },
            { id = 2, name = "2", windows = 1, urgent = false },
            { id = 4, name = "4", windows = 0, urgent = true },
            { id = -98, name = "special:scratch", windows = 1, urgent = false },
        } }
    end
    Zenith.Services.ActiveWindow = function()
        return { title = "ação — um título bem comprido para truncar no widget", class = "kitty", address = "0x1" }
    end
    Zenith.Services.Audio = function() return { volume = 55, muted = false, is_muted = false } end
    Zenith.Services.Network = function()
        return { connected = true, type = "wifi", ssid = "MinhaRede", ip = "10.0.0.7", signal = 80 }
    end
    Zenith.Services.Battery = function()
        return { percent = 15, percentage = 15, charging = false, is_charging = false, status = "Discharging" }
    end
    Zenith.Services.Media = function()
        return { is_available = true, player_name = "spotify", status = "Playing", title = "Faixa Muito Longa Para Caber", artist = "Artista", album = "Álbum" }
    end
    Zenith.Services.Tray = function()
        return {
            { id = "discord", title = "Discord", icon_name = "discord", action = "tray:activate:a", context_action = "tray:context:a", secondary_action = "tray:secondary:a" },
            { id = "steam", title = "Steam", icon_name = "steam", icon_path = "/nonexistent/steam.png", action = "tray:activate:b", context_action = "tray:context:b", secondary_action = "tray:secondary:b" },
        }
    end
    Zenith.Services.Bluetooth = function()
        return { powered = true, connected = true, device_name = "Fone XM4", devices = { { name = "Fone XM4", connected = true, battery = 80 } } }
    end
    Zenith.Services.Brightness = function() return { percent = 60, current = 600, max = 1000, device = "intel_backlight" } end
    Zenith.Services.KeyboardLayout = function() return { short = "BR", name = "Portuguese (Brazil)" } end
    Zenith.Services.NotificationHistory = function()
        return { { id = 1, app_name = "Firefox", summary = "Download concluído", body = "arquivo.iso", urgency = 1 },
                 { id = 2, app_name = "Slack", summary = "Mensagem", body = "oi", urgency = 2 } }
    end
    Zenith.Services.IsDND = function() return false end
    Zenith.Services.PowerProfile = function() return "balanced" end
    Zenith.Services.Weather = function() return { temp = 27.6, condition = "Ensolarado", icon = "󰖙", city = "Recife" } end
    Zenith.Services.ClipboardHistory = function() return { { id = "7", text = "olá\nmundo", is_image = false }, { id = "8", text = "", is_image = true } } end
    Zenith.Services.IsRecording = function() return true end
    Zenith.Services.Disk = function(_mount) return { total_gb = 100, used_gb = 93, free_gb = 7, percent = 93, mount = "/" } end
    Zenith.Services.AudioSinks = function() return { { id = 41, name = "Alto-falantes", is_default = true }, { id = 52, name = "HDMI", is_default = false } } end
    local Store = Zenith.import("core/store")
"#;

/// Lê a memória residente (VmRSS em kB) do processo via `/proc/self/status`.
///
/// Como LuauRuntime não expõe método público na struct Rust para medição de heap
/// da VM, VmRSS é o padrão canônico do projeto (item 10.3 do checklist e testes de
/// telemetria em `crates/zenith-cli`), mensurando o consumo real de memória do processo.
fn read_vmrss_kb() -> u64 {
    let status = fs::read_to_string("/proc/self/status").expect("Falha ao ler /proc/self/status");
    for line in status.lines() {
        if line.starts_with("VmRSS:") {
            let parts: Vec<&str> = line.split_whitespace().collect();
            if parts.len() >= 2 {
                if let Ok(kb) = parts[1].parse::<u64>() {
                    return kb;
                }
            }
        }
    }
    panic!("Campo VmRSS não encontrado em /proc/self/status");
}

#[test]
fn test_overlay_leak_fast_cycles() {
    let base_dir = std::env::var("ZENITH_CONFIG_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|_| PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../config/zenith"));

    // Overlays padrão de janelas e menus do Zenith-Shell (22 overlays).
    //
    // NOTA DE EXCLUSÃO (conforme especificado no brief e no checklist):
    // Foram excluídos os seguintes módulos de `config/zenith/overlays/`:
    // 1. Dock.luau: superfície fixa e dedicada de layer-shell (`dock.enabled`), acoplada
    //    ao compositor Hyprland para agrupamento de janelas e efeito de ampliação contínua.
    // 2. LockScreen.luau: tela de bloqueio vinculada a protocolo de segurança `ext-session-lock-v1`,
    //    buffers de senha PAM (`lock_password`) e regras de lockout.
    // 3. ScreenFrame.luau: moldura contínua de cockpit com trilhos e cantos côncavos analíticos
    //    atrelados a métricas de display em tela cheia.
    let overlay_names = [
        "Calendar", "Media", "Audio", "Power", "Notifications", "OSD", "Clipboard",
        "Launcher", "Settings", "Toast", "Network", "Bluetooth", "Battery", "DockMenu",
        "USB", "SystemMonitor", "ControlCenter", "DynamicIsland", "Expose", "Scratchpad",
        "DesktopCanvas", "ScreenDraw",
    ];

    // Carrega antecipadamente todos os scripts em memória para isolar a medição de alocações de I/O de disco.
    let mut scripts = Vec::new();
    for name in overlay_names {
        let path = base_dir.join("overlays").join(format!("{}.luau", name));
        let src = fs::read_to_string(&path)
            .unwrap_or_else(|e| panic!("Erro ao ler overlay {}: {}", path.display(), e));
        scripts.push((name.to_string(), format!("{}\n{}", WIDGET_MOCKS, src)));
    }

    // Inclui também a barra de status principal (bar.luau).
    let bar_path = base_dir.join("bar.luau");
    let bar_src = fs::read_to_string(&bar_path)
        .unwrap_or_else(|e| panic!("Erro ao ler barra {}: {}", bar_path.display(), e));
    scripts.push(("bar".to_string(), format!("{}\n{}", WIDGET_MOCKS, bar_src)));

    // Isolamento estrito: NUNCA usar LuauRuntime::new() em testes para não tocar na config do usuário.
    let runtime = LuauRuntime::new_isolated().expect("Falha ao inicializar LuauRuntime::new_isolated");

    let t0 = Instant::now();

    // ── 1. Aquecimento (20 ciclos) ──────────────────────────────────────────────────────────
    // Permite que o cache de módulos (Zenith.import), script_cache e tabelas do Luau atinjam
    // o estado de equilíbrio operacional (steady-state).
    const WARMUP_CYCLES: usize = 20;
    for i in 0..WARMUP_CYCLES {
        let val = serde_json::json!(i);
        let _ = runtime.storage.set("ephemeral:leak.tick", val.clone());
        runtime.notify_storage_change("ephemeral:leak.tick", &val);
        for (name, script) in &scripts {
            let _ = runtime
                .eval_ui(script)
                .unwrap_or_else(|e| panic!("Aquecimento falhou ao avaliar {}: {:?}", name, e));
        }
    }

    let m0 = read_vmrss_kb();

    // ── 2. Fase de Medição (300 ciclos adicionais) ──────────────────────────────────────────
    // Avalia repetidamente todos os 22 overlays + a barra, alternando chaves reativas do Store
    // a cada iteração para forçar notificações de listeners, reavaliação de closures e grafos reativos.
    const MEASURE_CYCLES: usize = 300;
    let mut measurements = Vec::with_capacity(MEASURE_CYCLES);

    for i in 0..MEASURE_CYCLES {
        let cycle_id = WARMUP_CYCLES + i;
        let val = serde_json::json!(cycle_id);
        let _ = runtime.storage.set("ephemeral:leak.tick", val.clone());
        runtime.notify_storage_change("ephemeral:leak.tick", &val);

        for (name, script) in &scripts {
            let _ = runtime
                .eval_ui(script)
                .unwrap_or_else(|e| panic!("Ciclo {} falhou ao avaliar {}: {:?}", i, name, e));
        }

        measurements.push(read_vmrss_kb());
    }

    let elapsed = t0.elapsed();
    let m1 = *measurements.last().unwrap();
    let delta_kb = (m1 as i64) - (m0 as i64);

    // Média móvel das últimas 100 iterações (200..300) vs 100 iterações anteriores (100..200)
    let avg_prev_100 = measurements[100..200].iter().sum::<u64>() as f64 / 100.0;
    let avg_last_100 = measurements[200..300].iter().sum::<u64>() as f64 / 100.0;
    let linear_growth_kb = avg_last_100 - avg_prev_100;

    // Resumo da série a cada 30 iterações para inspeção diagnóstica
    let series_summary: Vec<String> = measurements
        .iter()
        .step_by(30)
        .enumerate()
        .map(|(step, &rss)| format!("ciclo {}: {} KB ({:.2} MB)", step * 30, rss, rss as f64 / 1024.0))
        .collect();

    println!(
        "Overlay Leak Test Concluído em {:.2?} ({} iterações totais):\n\
         M0 (após 20 ciclos de warmup): {} KB ({:.2} MB)\n\
         M1 (após 300 ciclos adicionais): {} KB ({:.2} MB)\n\
         Δ Total (M1 - M0): {:+} KB ({:+.2} MB)\n\
         Média ciclos 100-199: {:.2} KB ({:.2} MB)\n\
         Média ciclos 200-299: {:.2} KB ({:.2} MB)\n\
         Crescimento entre janelas: {:+.2} KB ({:+.2} MB)",
        elapsed,
        WARMUP_CYCLES + MEASURE_CYCLES,
        m0,
        m0 as f64 / 1024.0,
        m1,
        m1 as f64 / 1024.0,
        delta_kb,
        delta_kb as f64 / 1024.0,
        avg_prev_100,
        avg_prev_100 / 1024.0,
        avg_last_100,
        avg_last_100 / 1024.0,
        linear_growth_kb,
        linear_growth_kb / 1024.0,
    );

    // ── 3. Asserções de Ausência de Vazamento (Leak Assertions) ──────────────────────────────
    //
    // Justificativa do Limiar de 4 MB (4096 KB):
    // 1. Alinhado com o SLA de estabilização do item 10.3 de `docs/EMPIRICAL_TESTING_CHECKLIST.md`
    //    e testes de VmRSS em `tests/tests/memory_vmrss.rs` (onde reloads e componentes complexos
    //    usam limiar de 5.0 MB).
    // 2. O Luau executa GC incremental que pode variar a memória residente do allocator do sistema
    //    (jemalloc/glibc malloc arenas) em pequenas margens transitórias (< 2 MB) sem caracterizar leak.
    // 3. Qualquer vazamento contínuo real de nós UiNode, closures ou inscrições no Store geraria
    //    crescimento linear acumulativo proporcional a 300 ciclos × 23 componentes (> 15 MB).
    const THRESHOLD_KB: i64 = 4 * 1024; // 4096 KB (4 MB)
    let max_linear_growth = (THRESHOLD_KB as f64) / 3.0; // ~1.33 MB

    assert!(
        delta_kb < THRESHOLD_KB,
        "Vazamento de memória detectado: M1 - M0 = {} KB ({:.2} MB) excedeu o limiar de {} KB (4 MB).\n\
         M0: {} KB, M1: {} KB\n\
         Série amostrada: {:?}",
        delta_kb,
        delta_kb as f64 / 1024.0,
        THRESHOLD_KB,
        m0,
        m1,
        series_summary
    );

    assert!(
        linear_growth_kb < max_linear_growth,
        "Crescimento linear contínuo detectado: média final ({:.2} KB) - média anterior ({:.2} KB) = {:.2} KB excedeu o limiar/3 ({:.2} KB).\n\
         M0: {} KB, M1: {} KB\n\
         Série amostrada: {:?}",
        avg_last_100,
        avg_prev_100,
        linear_growth_kb,
        max_linear_growth,
        m0,
        m1,
        series_summary
    );

    // O teste completo em debug deve rodar com folga em menos de 60 segundos
    assert!(
        elapsed.as_secs() < 60,
        "O teste demorou mais que 60 segundos ({:.2?})",
        elapsed
    );
}
