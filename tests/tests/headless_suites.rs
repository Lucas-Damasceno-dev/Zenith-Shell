//! Off-Screen Headless Integration Test Suite (Auto-Hide, Gaussian Curves & Desktop Canvas)

use std::sync::Mutex;
use zenith_tests::{realistic_canvas_script, realistic_dock_magnified_script, use_repo_config};
use zenith_wayland::headless::HeadlessEngine;

static SUITE_MUTEX: Mutex<()> = Mutex::new(());

#[test]
fn test_offscreen_auto_hide_transitions() {
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");

    let script = r##"
        return Zenith.Box({
            width = 1920,
            height = 42,
            background = Zenith.hex("#111318"),
            children = {
                Zenith.Text({ text = "Auto-Hide Status Bar", color = Zenith.hex("#ffffff") })
            }
        })
    "##;

    // 1. Normal state (no window collision): visible, full exclusive_zone
    let visible = engine
        .evaluate_auto_hide(script, 1920, 42, false, false, 2)
        .expect("Visible auto-hide evaluation failed");
    assert_eq!(visible.exclusive_zone, 42);
    assert_eq!(visible.visual_offset_y, 0.0);
    assert!(visible.is_visible);
    assert!(!visible.reveal_strip_active);
    assert_eq!(visible.boxes[0].width, 1920.0);
    assert_eq!(visible.boxes[0].height, 42.0);

    // 2. Window collision without hover: hidden, exclusive_zone 0, reveal strip active
    let hidden = engine
        .evaluate_auto_hide(script, 1920, 42, false, true, 2)
        .expect("Hidden auto-hide evaluation failed");
    assert_eq!(hidden.exclusive_zone, 0);
    assert_eq!(hidden.visual_offset_y, -40.0);
    assert!(!hidden.is_visible);
    assert!(hidden.reveal_strip_active);

    // 3. User cursor hovering reveal strip: revealed, full exclusive_zone
    let revealed = engine
        .evaluate_auto_hide(script, 1920, 42, true, true, 2)
        .expect("Revealed auto-hide evaluation failed");
    assert_eq!(revealed.exclusive_zone, 42);
    assert_eq!(revealed.visual_offset_y, 0.0);
    assert!(revealed.is_visible);
    assert!(!revealed.reveal_strip_active);
}

#[test]
fn test_offscreen_dock_gaussian_magnification() {
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");

    let slot_centers = vec![30.0, 82.0, 134.0, 186.0, 238.0];
    let base_size = 44.0;
    let sigma = 45.0;
    let max_scale = 1.42;

    // Hover center slot (x = 134.0)
    let transforms = HeadlessEngine::compute_gaussian_magnification(
        &slot_centers,
        Some(134.0),
        base_size,
        sigma,
        max_scale,
    );

    assert_eq!(transforms.len(), 5);
    let peak_item = &transforms[2];
    assert!((peak_item.scale - max_scale).abs() < 0.01);
    assert_eq!(peak_item.width, (base_size * max_scale).round());

    // Neighbors should be scaled according to Gaussian decay
    let neighbor_item = &transforms[1];
    assert!(neighbor_item.scale > 1.0 && neighbor_item.scale < peak_item.scale);

    // Evaluate layout with realistic magnified dock script
    let dock_script = realistic_dock_magnified_script(peak_item.scale, neighbor_item.scale);
    let boxes = engine
        .compute_layout(&dock_script, 800, 80)
        .expect("Magnified dock layout computation failed");

    assert!(!boxes.is_empty());
    // Verify children count matches dock slots
    assert!(boxes.len() >= 5);
}

#[test]
fn test_offscreen_canvas_rendering_and_memory() {
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");

    let script = realistic_canvas_script("12:34:56", 24.5, 62.0);

    // Warmup 1 frame
    let buf = engine
        .render_canvas_to_buffer(&script, 1920, 1080)
        .expect("Canvas render failed");
    assert_eq!(buf.len(), 1920 * 1080 * 4);

    // Verify non-empty rendering (has colored pixels)
    let mut non_zero_pixels = 0;
    for chunk in buf.chunks_exact(4) {
        if chunk[3] > 0 {
            non_zero_pixels += 1;
        }
    }
    assert!(
        non_zero_pixels > 1000,
        "Canvas rendering buffer should contain non-empty pixels"
    );

    // Multi-frame off-screen rendering stability loop
    for i in 0..10 {
        let time_str = format!("12:35:{:02}", i);
        let s = realistic_canvas_script(&time_str, 20.0 + (i as f32), 60.0 - (i as f32));
        let b = engine
            .render_canvas_to_buffer(&s, 1920, 1080)
            .expect("Canvas multi-frame render failed");
        assert_eq!(b.len(), 1920 * 1080 * 4);
    }
}

#[test]
fn test_shm_clips_box_fills_to_scroll_container() {
    // O fallback SHM recortava só texto: fundos de itens fora de uma lista rolável vazavam do painel
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");
    let script = r##"
        return Zenith.Box({ width = 100, height = 120, background = "#000000", direction = "column", children = {
            Zenith.Box({ width = 100, height = 50, overflow = "scroll", direction = "column", children = {
                Zenith.Box({ width = 100, height = 40, flex_shrink = 0, background = "#ff0000" }),
                Zenith.Box({ width = 100, height = 40, flex_shrink = 0, background = "#00ff00" }),
            } }),
        } })
    "##;
    let buf = engine.render_to_buffer(script, 100, 120).expect("render");
    let px = |x, y| HeadlessEngine::pixel_at(&buf, 100, x, y).unwrap();
    let (r, g, _, _) = px(50, 20);
    assert!(r > 200 && g < 60, "item visível pintado: {:?}", px(50, 20));
    let (_, g, _, _) = px(50, 46);
    assert!(g > 200, "item cortado pinta só a parte dentro do clip: {:?}", px(50, 46));
    let (r, g, b, _) = px(50, 70);
    assert!(r < 30 && g < 30 && b < 30, "nada pinta fora do container rolável: {:?}", px(50, 70));
}

#[test]
fn test_corner_radii_square_top_round_bottom() {
    // border_radius em tabela: topo reto (colado à tela), base arredondada — sem margem negativa
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");
    let script = r##"
        return Zenith.Box({ width = 100, height = 40, background = "#000000", children = {
            Zenith.Box({ width = 100, height = 40, background = "#ff0000", border_radius = { top = 0, bottom = 20 } }),
        } })
    "##;
    let buf = engine.render_to_buffer(script, 100, 40).expect("render");
    let (r, _, _, _) = HeadlessEngine::pixel_at(&buf, 100, 1, 1).unwrap();
    assert!(r > 200, "canto superior reto: pintado");
    let (r, _, _, _) = HeadlessEngine::pixel_at(&buf, 100, 1, 38).unwrap();
    assert!(r < 60, "canto inferior arredondado: fundo aparece");
    let boxes = engine.compute_layout(script, 100, 40).expect("layout");
    assert_eq!(boxes[1].corner_radii, Some([0.0, 0.0, 20.0, 20.0]));
    assert_eq!(boxes[1].border_radius, 20.0);
}

#[test]
fn test_text_truncate_ellipsizes_to_layout_width() {
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");
    let script = r##"
        return Zenith.Box({ width = 120, height = 20, direction = "row", children = {
            Zenith.Text({ text = "um título de janela bem comprido que não cabe", font_size = 12, truncate = true }),
        } })
    "##;
    let boxes = engine.compute_layout(script, 120, 20).expect("layout");
    let text_box = boxes.iter().find(|b| b.text.is_some()).expect("caixa de texto");
    let shown = text_box.text.as_ref().unwrap().0.to_string();
    assert!(text_box.width <= 120.5, "encolhe até caber: {}", text_box.width);
    assert!(shown.ends_with('…') && shown.starts_with("um t"), "reticências pela largura: {:?}", shown);

    // Cabe inteiro: texto intacto
    let short = engine.compute_layout(&script.replace("um título de janela bem comprido que não cabe", "curto"), 120, 20).expect("layout");
    assert_eq!(short.iter().find(|b| b.text.is_some()).unwrap().text.as_ref().unwrap().0.as_ref(), "curto");
}

#[test]
fn test_hover_background_follows_pointer() {
    // Botão com hover_background: só a caixa sob o cursor troca de cor; fora dela, cor base
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");
    let script = r##"
        return Zenith.Box({ width = 200, height = 40, background = "#000000", direction = "row", children = {
            Zenith.Box({ width = 100, height = 40, background = "#0000ff", hover_background = "#00ff00", on_click = "noop" }),
            Zenith.Box({ width = 100, height = 40, background = "#0000ff", hover_border_color = "#ff0000", border_width = 2 }),
        } })
    "##;
    let idle = engine.render_to_buffer(script, 200, 40).expect("render");
    let (_, g, b, _) = HeadlessEngine::pixel_at(&idle, 200, 50, 20).unwrap();
    assert!(b > 200 && g < 50, "sem cursor: cor base");

    let hovered = engine.render_to_buffer_with_pointer(script, 200, 40, Some((50.0, 20.0))).expect("render");
    let (_, g, b, _) = HeadlessEngine::pixel_at(&hovered, 200, 50, 20).unwrap();
    assert!(g > 200 && b < 50, "cursor em cima: hover_background");
    let (_, _, b, _) = HeadlessEngine::pixel_at(&hovered, 200, 150, 20).unwrap();
    assert!(b > 200, "vizinho sem cursor continua na cor base");

    // Alvo é a caixa mais ao topo com estilo de hover; raiz sem estilo nunca é alvo
    let mut boxes = engine.compute_layout(script, 200, 40).expect("layout");
    assert_eq!(zenith_layout::apply_hover(&mut boxes, Some((150.0, 20.0))), Some(2));
    assert!(boxes[2].hovered && !boxes[1].hovered);
    assert_eq!(zenith_layout::hover_target(&boxes, None), None);
}

#[test]
fn test_flex_basis_zero_centers_middle_without_overlap() {
    // Laterais `flex_grow = 1, flex_basis = 0`: centro no meio exato; lateral maior que a metade empurra
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");
    let row = |left: u32| {
        format!(
            r#"return Zenith.Box({{ width = 300, height = 20, direction = "row", children = {{
                Zenith.Box({{ flex_grow = 1, flex_basis = 0, height = 20, children = {{ Zenith.Box({{ width = {left}, height = 10 }}) }} }}),
                Zenith.Box({{ width = 50, height = 10 }}),
                Zenith.Box({{ flex_grow = 1, flex_basis = 0, height = 20, children = {{ Zenith.Box({{ width = 20, height = 10 }}) }} }}),
            }} }})"#
        )
    };
    // Pré-ordem: raiz, lateral esq., conteúdo esq., centro, lateral dir., conteúdo dir.
    let boxes = engine.compute_layout(&row(100), 300, 20).expect("layout");
    assert_eq!(boxes[3].x + boxes[3].width / 2.0, 150.0, "centro no meio da linha: {:?}", boxes[3].x);
    let boxes = engine.compute_layout(&row(200), 300, 20).expect("layout");
    assert!(boxes[3].x >= boxes[2].x + boxes[2].width, "centro não pode sobrepor a lateral larga");
}

/// Desce wrappers de filho único (superfície → faixa) e a faixa central da bezel (5 filhos)
/// até o nó com os clusters esquerda/centro/direita.
fn bar_cluster_count(node: &zenith_layout::UiNode) -> usize {
    match node {
        zenith_layout::UiNode::Box { children, .. } if children.len() == 1 => bar_cluster_count(&children[0]),
        zenith_layout::UiNode::Box { children, .. } if children.len() == 5 => bar_cluster_count(&children[2]),
        zenith_layout::UiNode::Box { children, .. } => children.len(),
        _ => 0,
    }
}

#[test]
fn test_inspect_bar_layout() {
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let root = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR")).parent().unwrap().to_path_buf();
    let config_dir = root.join("config/zenith");
    let engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");
    let script = std::fs::read_to_string(config_dir.join("bar.luau")).expect("read bar.luau");
    
    // First mount
    let node1 = engine.runtime.mount_tree("bar", &script).expect("mount 1");
    let node_ref = node1.clone();
    match &node1 {
        zenith_layout::UiNode::Box { .. } => {
            let cluster_slots = bar_cluster_count(&node_ref);
            assert_eq!(cluster_slots, 3, "Status bar must contain 3 cluster slots (left, center, right)");
        }
        _ => panic!("Expected root Box node for bar"),
    }

    // Second mount (reload check)
    let node2 = engine.runtime.mount_tree("bar", &script).expect("mount 2");
    let node_ref = node2.clone();
    match &node2 {
        zenith_layout::UiNode::Box { .. } => {
            let cluster_slots = bar_cluster_count(&node_ref);
            assert_eq!(cluster_slots, 3);
        }
        _ => panic!("Expected root Box node on reload"),
    }
}

#[test]
fn test_immediate_bar_reaction_on_setting_change() {
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let root = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR")).parent().unwrap().to_path_buf();
    let config_dir = root.join("config/zenith");
    let engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");
    let script = std::fs::read_to_string(config_dir.join("bar.luau")).expect("read bar.luau");

    // 1. Initial state (split_islands)
    let _ = engine.runtime.mount_tree("bar", &script).expect("mount bar initial");

    // 2. Simulate setting update in Store directly from Settings page
    let switch_to_compact = r#"
        local Store = Zenith.import("core/store")
        local Formats = Zenith.import("bar/formats")
        local p = Formats.get("compact")
        Store.set("bar.format_preset", "compact")
        Store.set("bar.geometry", p.geometry)
        Store.set("bar.styling_scope", p.styling_scope)
        Store.set("bar.geometry.height", p.geometry.height)
    "#;
    engine.runtime.eval_code(switch_to_compact).expect("switch to compact failed");

    // 3. Immediately re-evaluate bar (as done by reload_bar on click)
    let node_compact = engine.runtime.mount_tree("bar", &script).expect("mount bar compact");
    // Raiz = wrapper do tamanho da superfície; a faixa visível é o primeiro filho.
    match node_compact {
        zenith_layout::UiNode::Box { children, .. } => match children.first() {
            Some(zenith_layout::UiNode::Box { style, .. }) => {
                assert_eq!(style.height, Some(zenith_layout::Dimension::length(24.0)), "Bar height must immediately update to 24px");
            }
            other => panic!("Expected bar strip Box, got {:?}", other.map(|_| "non-box")),
        },
        _ => panic!("Expected root Box node for compact bar"),
    }

    // 4. Simulate setting update to island
    let switch_to_island = r#"
        local Store = Zenith.import("core/store")
        local Formats = Zenith.import("bar/formats")
        local p = Formats.get("island")
        Store.set("bar.format_preset", "island")
        Store.set("bar.geometry", p.geometry)
        Store.set("bar.styling_scope", p.styling_scope)
        Store.set("bar.geometry.height", p.geometry.height)
    "#;
    engine.runtime.eval_code(switch_to_island).expect("switch to island failed");

    let node_island = engine.runtime.mount_tree("bar", &script).expect("mount bar island");
    match node_island {
        zenith_layout::UiNode::Box { children, .. } => {
            assert_eq!(children.len(), 1, "Outer wrapper must contain the centered capsule");
        }
        _ => panic!("Expected outer wrapper Box node for island bar"),
    }
}

#[test]
fn test_flush_edge_presets_clip_screen_side_corners() {
    // notch_hugger/caelestia: raio por canto — topo reto colado à tela, base arredondada, dentro da
    // superfície (antes: caixa subia `radius` px para fora e o compositor recortava)
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");
    for (preset, width_ratio) in [("notch_hugger", Some(0.46f32)), ("caelestia", None)] {
        let script = format!(
            r#"
            local Store = Zenith.import("core/store")
            Zenith.import("bar/formats").apply(Store, "{preset}")
            Store.set("bar.position", "top")
            return Zenith.import("bar/init")()
            "#
        );
        let boxes = engine.compute_layout(&script, 1920, 36).expect("layout do preset");
        let flush = boxes
            .iter()
            .find(|b| b.corner_radii.is_some() && b.width > 400.0)
            .unwrap_or_else(|| panic!("{}: nenhuma caixa com raio por canto", preset));
        assert_eq!(flush.corner_radii, Some([0.0, 0.0, 16.0, 16.0]), "{}: topo reto, base 16", preset);
        assert!(flush.y >= 0.0, "{}: nada fora da superfície (y={})", preset, flush.y);
        if let Some(ratio) = width_ratio {
            // Base de 46% da tela limitada a 680px (ultra-wide/4K); cresce além só para envolver o conteúdo
            assert!(flush.width >= (1920.0 * ratio).min(680.0) - 2.0, "{}: largura {}", preset, flush.width);
            assert!(flush.width <= 1920.0, "{}: largura {}", preset, flush.width);
        }
        assert!(flush.y + flush.height > 30.0, "{}: conteúdo visível deve ocupar a altura da barra", preset);
    }
}

#[test]
fn test_notch_capsule_wraps_content_on_narrow_outputs() {
    // Telas < ~1200 px: 46% da largura não cabia o conteúdo e os widgets vazavam da moldura
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");
    let script = r#"
        local Store = Zenith.import("core/store")
        Zenith.import("bar/formats").apply(Store, "notch_hugger")
        Store.set("bar.position", "top")
        -- Título da janela vem do Hyprland vivo (largura varia com a janela focada): fora do teste
        Store.set("bar.window.enabled", false)
        -- Idem mídia: título/artista vêm do MPRIS (ou de mocks de outros testes) e variam de largura
        Store.set("bar.media.enabled", false)
        return Zenith.import("bar/init")()
    "#;
    for width in [1024u32, 1366] {
        let boxes = engine.compute_layout(script, width, 36).expect("layout notch");
        let cap = boxes
            .iter()
            .find(|b| b.corner_radii.is_some())
            .unwrap_or_else(|| panic!("{width}: cápsula do notch"))
            .clone();
        assert!(cap.x >= -0.5 && cap.x + cap.width <= width as f32 + 0.5, "{width}: cápsula fora da saída x={} w={}", cap.x, cap.width);
        for b in boxes.iter().filter(|b| b.text.is_some() && b.width > 0.0) {
            assert!(
                b.x >= cap.x - 0.5 && b.x + b.width <= cap.x + cap.width + 0.5,
                "{width}: texto {:?} fora da cápsula ({}..{}) em x={} w={}",
                b.text.as_ref().map(|t| t.0.clone()), cap.x, cap.x + cap.width, b.x, b.width
            );
        }
    }
}

#[test]
fn test_floating_bar_respects_outer_margins() {
    let _lock = SUITE_MUTEX.lock().unwrap_or_else(|e| e.into_inner());
    use_repo_config();
    let mut engine = HeadlessEngine::new().expect("Failed to initialize HeadlessEngine");
    let script = r#"
        local Store = Zenith.import("core/store")
        Zenith.import("bar/formats").apply(Store, "floating")
        Store.set("bar.position", "top")
        return Zenith.import("bar/init")()
    "#;
    let boxes = engine.compute_layout(script, 1920, 44).expect("layout floating");
    // Faixa visível (36px) dentro do wrapper do tamanho da superfície (44px = 36 + margem 8)
    let bar = boxes
        .iter()
        .find(|b| b.width > 1000.0 && (b.height - 36.0).abs() < 0.5)
        .expect("faixa da barra");
    assert!((bar.width - (1920.0 - 24.0)).abs() < 0.5, "largura deve descontar as margens laterais: {}", bar.width);
    assert!((bar.y - 8.0).abs() < 0.5, "margem superior do preset floating ignorada: y={}", bar.y);
    assert!((bar.x - 12.0).abs() < 0.5, "margem lateral ignorada: x={}", bar.x);
}
