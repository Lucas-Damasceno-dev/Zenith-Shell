use super::*;
    use zenith_layout::{Color, ComputedBox, ComputedSlider, ComputedSwitch, LayoutEngine, NodeStyle, UiNode};

    #[test]
    fn test_actionable_indices_follow_launcher_selection_order() {
        let mk = |a: Option<&str>| ComputedBox { on_click: a.map(Into::into), ..Default::default() };
        let boxes = vec![mk(None), mk(Some("cmd:ls")), mk(Some("popup:close")), mk(Some("launch:foot")), mk(None), mk(Some("launch:zed"))];
        // selected_index 1..=3 → caixas 1, 3, 5 (cabeçalho e "fechar" não contam)
        assert_eq!(WaylandApp::actionable_indices(&boxes), vec![1, 3, 5]);
        // Janelas abertas (focus:) contam na seleção, antes dos apps
        let boxes = vec![mk(Some("focus:0xabc")), mk(Some("launch:foot"))];
        assert_eq!(WaylandApp::actionable_indices(&boxes), vec![0, 1]);
        // Calculadora/emoji (copy:) e busca web (open:) são linhas selecionáveis como antes (cmd:wl-copy/xdg-open)
        let boxes = vec![mk(Some("copy:42")), mk(Some("launch:foot")), mk(Some("open:https://duckduckgo.com/?q=x"))];
        assert_eq!(WaylandApp::actionable_indices(&boxes), vec![0, 1, 2]);
    }

    #[test]
    fn test_launcher_keeps_last_query_only_when_clear_on_close_is_off() {
        assert_eq!(reopen_search_query("Launcher", Some(false), "fire"), "fire");
        assert_eq!(reopen_search_query("launcher", Some(true), "fire"), "");
        assert_eq!(reopen_search_query("launcher", None, "fire"), "", "sem chave: limpa (padrão)");
        assert_eq!(reopen_search_query("Clipboard", Some(false), "fire"), "", "só o Launcher retoma a busca");
    }

    #[test]
    fn test_switch_toggle_interaction() {
        let sw = ComputedSwitch {
            id: Some("toggle_wifi".to_string()),
            checked: false,
            active_color: Color::rgb(124, 77, 255),
            inactive_color: Color::rgba(255, 255, 255, 50),
            thumb_color: Color::rgb(255, 255, 255),
            on_toggle: Some("wifi_changed".into()),
        };

        let mut b = ComputedBox {
            x: 10.0,
            y: 20.0,
            width: 50.0,
            height: 26.0,
            background_color: Color::transparent(),
            border_radius: 13.0,
            switch: Some(sw),
            on_click: Some("wifi_changed".into()),
            ..Default::default()
        };

        // Click inside switch bounds (25.0, 30.0)
        let px = 25.0;
        let py = 30.0;
        assert!(px >= b.x as f64 && px <= (b.x + b.width) as f64);
        assert!(py >= b.y as f64 && py <= (b.y + b.height) as f64);

        if let Some(ref mut s) = b.switch {
            s.checked = !s.checked;
            assert!(s.checked);
        }

        // Second click toggles back to false
        if let Some(ref mut s) = b.switch {
            s.checked = !s.checked;
            assert!(!s.checked);
        }
    }

    #[test]
    fn test_slider_click_and_drag_math() {
        let sl = ComputedSlider {
            id: Some("volume_slider".to_string()),
            min: 0.0,
            max: 100.0,
            value: 20.0,
            track_height: 6.0,
            thumb_radius: 10.0,
            track_color: Color::rgba(255, 255, 255, 50),
            active_track_color: Color::rgb(124, 77, 255),
            thumb_color: Color::rgb(255, 255, 255),
            on_change: Some("on_volume".into()),
        };

        let b = ComputedBox {
            x: 100.0,
            y: 50.0,
            width: 200.0,
            height: 30.0,
            background_color: Color::transparent(),
            slider: Some(sl),
            ..Default::default()
        };

        let sl_ref = b.slider.as_ref().unwrap();

        // Click at middle (px = 200.0 -> rel_x = 100.0)
        let px = 200.0;
        let rel_x = (px - b.x as f64).clamp(0.0, b.width as f64) as f32;
        let fraction = rel_x / b.width;
        let new_val = fraction * (sl_ref.max - sl_ref.min) + sl_ref.min;
        assert_eq!(new_val, 50.0);

        // Drag to 75% (px = 250.0 -> rel_x = 150.0)
        let px_drag = 250.0;
        let rel_x_drag = (px_drag - b.x as f64).clamp(0.0, b.width as f64) as f32;
        let fraction_drag = rel_x_drag / b.width;
        let val_drag = fraction_drag * (sl_ref.max - sl_ref.min) + sl_ref.min;
        assert_eq!(val_drag, 75.0);

        // Clamp below left edge (px = 50.0 < 100.0)
        let px_under = 50.0;
        let rel_x_under = (px_under - b.x as f64).clamp(0.0, b.width as f64) as f32;
        assert_eq!(rel_x_under, 0.0);

        // Clamp beyond right edge (px = 350.0 > 300.0)
        let px_over = 350.0;
        let rel_x_over = (px_over - b.x as f64).clamp(0.0, b.width as f64) as f32;
        assert_eq!(rel_x_over, 200.0);
    }

    #[test]
    fn test_layout_maps_switch_on_toggle_to_on_click() {
        let mut engine = LayoutEngine::new();
        let node = UiNode::Switch {
            id: Some("sw1".to_string()),
            checked: true,
            active_color: Color::rgb(10, 20, 30),
            inactive_color: Color::rgb(40, 50, 60),
            thumb_color: Color::rgb(255, 255, 255),
            style: NodeStyle {
                width: Some(zenith_layout::length(60.0)),
                height: Some(zenith_layout::length(30.0)),
                ..Default::default()
            },
            on_toggle: Some("my_toggle_action".into()),
        };

        let boxes = engine.compute(&node, 800.0, 600.0);
        assert_eq!(boxes.len(), 1);
        let b = &boxes[0];
        assert_eq!(b.on_click.as_deref(), Some("my_toggle_action"));
        assert!(b.switch.is_some());
        assert!(b.switch.as_ref().unwrap().checked);
    }

    #[test]
    fn test_idle_manager_state_and_animation_pausing() {
        let mut idle_mgr = crate::idle::IdleManager::new();
        assert!(!idle_mgr.is_idle());
        assert!(!idle_mgr.is_inhibited());
        assert!(!idle_mgr.should_pause_animations());

        // Compositor fires idled event
        idle_mgr.on_idled(42);
        assert!(idle_mgr.is_idle());
        assert!(idle_mgr.should_pause_animations());

        // Inhibit idle (e.g., media playback started)
        idle_mgr.active_inhibitors.insert("media_playback".to_string());
        assert!(idle_mgr.is_inhibited());
        // Animations should not pause while inhibited
        assert!(!idle_mgr.should_pause_animations());

        // Uninhibit
        assert!(idle_mgr.uninhibit_idle("media_playback"));
        assert!(!idle_mgr.is_inhibited());
        assert!(idle_mgr.should_pause_animations());

        // User moves mouse -> resumed event
        idle_mgr.on_resumed(42);
        assert!(!idle_mgr.is_idle());
        assert!(!idle_mgr.should_pause_animations());
    }

    #[test]
    fn test_runtime_idle_signals_and_storage_sync() {
        let runtime = zenith_runtime::LuauRuntime::new_isolated().expect("LuauRuntime creation failed");
        assert!(!runtime.is_idle());

        // Set idle to true
        runtime.set_idle(true);
        assert!(runtime.is_idle());
        let storage_val = runtime.storage.get("system_idle").expect("system_idle not in storage");
        assert_eq!(storage_val, serde_json::Value::Bool(true));

        let activity_val = runtime.storage.get("system_activity").expect("system_activity not in storage");
        assert_eq!(activity_val, serde_json::Value::Bool(false));

        // Evaluate Luau signal
        let is_idle_luau = runtime.eval_code("return Zenith.Signals.is_idle()").expect("eval is_idle");
        assert_eq!(is_idle_luau.trim(), "true");

        // Resume activity
        runtime.set_idle(false);
        assert!(!runtime.is_idle());
        let is_idle_luau2 = runtime.eval_code("return Zenith.Signals.is_idle()").expect("eval is_idle");
        assert_eq!(is_idle_luau2.trim(), "false");
    }

    #[test]
    fn test_independent_surface_layout_engines() {
        let mut bar_engine = zenith_layout::LayoutEngine::new();
        let mut dock_engine = zenith_layout::LayoutEngine::new();

        let bar_node = UiNode::Box {
            style: zenith_layout::NodeStyle {
                width: Some(zenith_layout::length(1920.0)),
                height: Some(zenith_layout::length(36.0)),
                ..Default::default()
            },
            children: vec![],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let dock_node = UiNode::Box {
            style: zenith_layout::NodeStyle {
                width: Some(zenith_layout::length(600.0)),
                height: Some(zenith_layout::length(64.0)),
                ..Default::default()
            },
            children: vec![],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let mut bar_boxes = Vec::new();
        bar_engine.compute_into(&bar_node, 1920.0, 36.0, &mut bar_boxes, None);
        let bar_root = bar_engine.root_node_id();

        let mut dock_boxes = Vec::new();
        dock_engine.compute_into(&dock_node, 600.0, 64.0, &mut dock_boxes, None);
        let dock_root = dock_engine.root_node_id();

        // Independent engines must preserve their own root NodeIds across subsequent computations
        let mut bar_boxes2 = Vec::new();
        bar_engine.compute_into(&bar_node, 1920.0, 36.0, &mut bar_boxes2, None);
        assert_eq!(bar_engine.root_node_id(), bar_root);

        let mut dock_boxes2 = Vec::new();
        dock_engine.compute_into(&dock_node, 600.0, 64.0, &mut dock_boxes2, None);
        assert_eq!(dock_engine.root_node_id(), dock_root);
    }

    #[test]
    fn test_middle_click_box_routing() {
        let node = UiNode::Box {
            style: zenith_layout::NodeStyle::default(),
            children: vec![],
            on_click: Some("click_act".into()),
            on_right_click: Some("right_act".into()),
            on_middle_click: Some("middle_act".into()),
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let mut engine = zenith_layout::LayoutEngine::new();
        let mut boxes = Vec::new();
        engine.compute_into(&node, 100.0, 100.0, &mut boxes, None);
        assert_eq!(boxes.len(), 1);
        assert_eq!(boxes[0].on_middle_click.as_deref(), Some("middle_act"));
    }

    #[test]
    fn test_auto_hide_hover_reset_behavior() {
        let mut bar_hovered = true;
        let mut dock_hovered = true;
        let mut bar_last_leave = None;
        let mut dock_last_leave = None;

        WaylandApp::reset_hover_tracker(
            &mut bar_hovered,
            &mut dock_hovered,
            &mut bar_last_leave,
            &mut dock_last_leave,
        );

        assert!(!bar_hovered, "bar_hovered must reset to false on focus shift");
        assert!(!dock_hovered, "dock_hovered must reset to false on focus shift");
        assert!(bar_last_leave.is_some(), "bar_last_leave must be armed on unhover");
        assert!(dock_last_leave.is_some(), "dock_last_leave must be armed on unhover");
    }

    #[test]
    fn test_autohide_reveal_configured_synchronization() {
        // Quando oculto, libera exclusive_zone (0); quando visível (inclusive ao revelar via mouse
        // em auto-hide), reserva a altura nominal para redimensionar as janelas dinamicamente.
        assert_eq!(WaylandApp::eval_effective_exclusive_zone(true, true, true, 36), 0);
        assert_eq!(WaylandApp::eval_effective_exclusive_zone(true, false, true, 36), 36);
        assert_eq!(WaylandApp::eval_effective_exclusive_zone(false, false, true, 36), 36);
        assert_eq!(WaylandApp::eval_effective_exclusive_zone(false, false, false, 36), 0);
    }

    #[test]
    fn test_autohide_collision_threshold_invariance() {
        let bar_height = 42;
        let gaps = 10;
        let bar_bottom_calc = |bar_h: i32, g: i32| bar_h + g + 16;
        assert_eq!(bar_bottom_calc(bar_height, gaps), 68);

        let mon_h = 1080;
        let dock_h = 56;
        let dock_top_calc = |mh: i32, dh: i32, g: i32| mh.saturating_sub(dh + g + 16);
        assert_eq!(dock_top_calc(mon_h, dock_h, gaps), 1080 - (56 + 10 + 16));
    }

    #[test]
    fn test_launcher_computed_boxes_actionable_filter() {
        let node = UiNode::Box {
            style: zenith_layout::NodeStyle::default(),
            children: vec![
                UiNode::Box {
                    style: zenith_layout::NodeStyle::default(),
                    children: vec![],
                    on_click: Some("launch:firefox.desktop".into()),
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
                UiNode::Box {
                    style: zenith_layout::NodeStyle::default(),
                    children: vec![],
                    on_click: Some("category:Internet".into()),
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
                UiNode::Box {
                    style: zenith_layout::NodeStyle::default(),
                    children: vec![],
                    on_click: Some("launch:alacritty.desktop".into()),
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let mut engine = zenith_layout::LayoutEngine::new();
        let mut boxes = Vec::new();
        engine.compute_into(&node, 400.0, 400.0, &mut boxes, None);

        let actionables: Vec<_> = boxes
            .iter()
            .filter_map(|b| b.on_click.as_ref())
            .filter(|act| act.starts_with("launch:"))
            .collect();

        assert_eq!(actionables.len(), 2);
        assert_eq!(actionables[0].as_ref(), "launch:firefox.desktop");
        assert_eq!(actionables[1].as_ref(), "launch:alacritty.desktop");
    }
    #[test]
    fn test_autohide_modes_and_trigger_strip() {
        let mode_smart = "smart";
        let mode_always = "always";
        let has_collision = false;

        let should_hide_smart = if mode_smart == "always" { true } else { has_collision };
        assert!(!should_hide_smart, "smart mode must not hide when no collision exists");

        let should_hide_always = if mode_always == "always" { true } else { has_collision };
        assert!(should_hide_always, "always mode must hide regardless of window collisions");

        let trigger_h = (10u64).clamp(2, 12) as i32;
        assert_eq!(trigger_h, 10);
    }
    #[test]
    fn test_autohide_legacy_and_canonical_keys_share_one_value() {
        let storage = zenith_runtime::storage::StorageEngine::new_isolated();
        storage.set("barAutoHide", serde_json::Value::Bool(true)).unwrap();
        assert_eq!(storage.get("bar.autoHide"), Some(serde_json::Value::Bool(true)));
        storage.set("bar.autoHide", serde_json::Value::Bool(false)).unwrap();
        assert_eq!(storage.get("barAutoHide"), Some(serde_json::Value::Bool(false)));
    }

    #[test]
    fn test_launcher_scroll_auto_bounds_calculation() {
        // Container height = 440, item height = 52, item gap = 6 -> item stride = 58
        let container_h = 440.0f32;
        let mut scroll_y = 0.0f32;

        // Selection at item 1 (1-based index) -> item_top = 0, item_bottom = 52
        let sel_1 = 1usize;
        let item_top_1 = (sel_1.saturating_sub(1) as f32) * 58.0;
        let item_bottom_1 = item_top_1 + 52.0;
        if item_top_1 < scroll_y {
            scroll_y = item_top_1;
        } else if item_bottom_1 > scroll_y + container_h {
            scroll_y = item_bottom_1 - container_h;
        }
        assert_eq!(scroll_y, 0.0, "item 1 must fit within initial scroll 0");

        // Navigate down to item 10 -> item_top = 9 * 58 = 522, item_bottom = 574
        let sel_10 = 10usize;
        let item_top_10 = (sel_10.saturating_sub(1) as f32) * 58.0;
        let item_bottom_10 = item_top_10 + 52.0;
        if item_top_10 < scroll_y {
            scroll_y = item_top_10;
        } else if item_bottom_10 > scroll_y + container_h {
            scroll_y = item_bottom_10 - container_h;
        }
        assert_eq!(scroll_y, 574.0 - 440.0, "scroll must advance so item 10 bottom is fully visible");

        // Navigate back up to item 2 -> item_top = 1 * 58 = 58
        let sel_2 = 2usize;
        let item_top_2 = (sel_2.saturating_sub(1) as f32) * 58.0;
        let item_bottom_2 = item_top_2 + 52.0;
        if item_top_2 < scroll_y {
            scroll_y = item_top_2;
        } else if item_bottom_2 > scroll_y + container_h {
            scroll_y = item_bottom_2 - container_h;
        }
        assert_eq!(scroll_y, 58.0, "scroll must retract so item 2 top is visible");
    }

    #[test]
    fn test_launcher_keyboard_state_sync() {
        let runtime = zenith_runtime::LuauRuntime::new_isolated().expect("Failed to create runtime");
        runtime.set_search_query("code");
        runtime.set_selected_index(3);

        assert_eq!(runtime.get_search_query(), "code");
        assert_eq!(runtime.get_selected_index(), 3);
        assert_eq!(runtime.get_input_text("launcher_search_input"), "code");
    }


    #[test]
    fn test_luau_drag_drop_wrap_and_transition_props_reach_computed_boxes() {
        let mut engine = crate::headless::HeadlessEngine::new().unwrap();
        let boxes = engine
            .compute_layout(
                r#"
                return Zenith.Box({ direction = "column", width = 200, height = 300, children = {
                    Zenith.Box({ id = "alvo", width = 100, height = 40,
                        on_drop = function(id) Zenith.Storage.set("dropped", id) end,
                        transition = { key = "pagina_a", kind = "slide" },
                        children = { Zenith.Box({ drag_id = "volume", on_click = "noop", width = 40, height = 20 }) } }),
                    Zenith.Text({ text = string.rep("quebra ", 30), font_size = 10, wrap = true }),
                    Zenith.Box({ overflow = "scroll", scroll_id = "lista", flex_grow = 1, flex_basis = 0, min_height = 0, children = {} }),
                } })"#,
                200,
                300,
            )
            .unwrap();
        let target = boxes.iter().find(|b| b.on_drop.is_some()).expect("alvo de soltura");
        let source = boxes.iter().find(|b| b.drag_id.is_some()).expect("caixa arrastável");
        assert_eq!(source.drag_id.as_deref(), Some("volume"));
        let (ord, key, kind) = target.transition.expect("transição no alvo");
        assert_eq!(kind, zenith_layout::TransitionKind::Slide);
        assert_eq!(source.transition, Some((ord, key, kind)), "filhos herdam a transição do container");
        let wrapped = boxes.iter().find(|b| b.wrap).expect("texto com quebra");
        assert!(wrapped.height > 13.0 * 2.0, "várias linhas: {}", wrapped.height);
        let scroll = boxes.iter().find(|b| b.overflow == zenith_layout::Overflow::Scroll).unwrap();
        assert_eq!(scroll.scroll_id.as_deref(), Some("lista"));

        // Soltura = callback Luau recebendo o drag_id (mesmo caminho do engine no release)
        engine.runtime.trigger_callback_with_arg(target.on_drop.as_ref().unwrap(), "volume").unwrap();
        assert_eq!(engine.runtime.storage.get("dropped"), Some(serde_json::Value::from("volume")));
    }

    #[test]
    fn test_per_box_opacity_and_ui_scale_meta() {
        let mut engine = crate::headless::HeadlessEngine::new().unwrap();
        let opaque = engine.render_to_buffer(r##"return Zenith.Box({ width = 20, height = 20, background = "#ff0000" })"##, 20, 20).unwrap();
        let hidden = engine.render_to_buffer(r##"return Zenith.Box({ width = 20, height = 20, background = "#ff0000", opacity = 0 })"##, 20, 20).unwrap();
        let half = engine.render_to_buffer(r##"return Zenith.Box({ width = 20, height = 20, opacity = 0.5, children = {
            Zenith.Box({ width = 20, height = 20, background = "#ff0000" }) } })"##, 20, 20).unwrap();
        let alpha = |buf: &[u8]| crate::headless::HeadlessEngine::pixel_at(buf, 20, 10, 10).unwrap().3;
        assert_eq!(alpha(&opaque), 255);
        assert_eq!(alpha(&hidden), 0, "opacity = 0 não desenha");
        assert!((100..=155).contains(&alpha(&half)), "opacidade herdada pelo filho: {}", alpha(&half));

        let node = engine.runtime.eval_ui("return Zenith.Window({ width = 300, height = 200, ui_scale = 1.25, children = {} })").unwrap();
        assert_eq!(node.window_meta().unwrap().ui_scale, Some(1.25));
        let mut boxes = engine.compute_layout("return Zenith.Box({ width = 100, height = 40, border_radius = 8 })", 100, 40).unwrap();
        zenith_layout::scale_boxes(&mut boxes, 1.5);
        assert_eq!((boxes[0].width, boxes[0].height, boxes[0].border_radius), (150.0, 60.0, 12.0));
    }

    #[test]
    fn test_key_hook_reaches_luau_handlers() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        assert_eq!(runtime.dispatch_key("Settings", "z", true, false, false, false), None, "sem handler: comportamento padrão");
        runtime
            .eval_code(r#"
                local Keys = Zenith.import("core/keys")
                Keys.on("settings", function(key, mods)
                    if mods.ctrl and key == "f" then return "focus:busca" end
                    if mods.input then return nil end
                    if key == "PageDown" then Zenith.Storage.set("paginou", true) return true end
                    return nil
                end)"#)
            .unwrap();
        assert_eq!(runtime.dispatch_key("Settings", "f", true, false, false, false).as_deref(), Some("focus:busca"));
        assert_eq!(runtime.dispatch_key("SETTINGS", "PageDown", false, false, false, false).as_deref(), Some("handled"));
        assert_eq!(runtime.storage.get("paginou"), Some(serde_json::Value::Bool(true)));
        assert_eq!(runtime.dispatch_key("Settings", "PageDown", false, false, false, true), None, "campo em edição: padrão");
        assert_eq!(runtime.dispatch_key("Launcher", "PageDown", false, false, false, false), None, "overlay sem handler");
    }

    #[test]
    fn test_transient_popup_deadline_holds_while_hovered() {
        let now = std::time::Instant::now();
        let soon = Some(now + std::time::Duration::from_millis(100));
        let held = held_popup_deadline(soon, true, Some(4000), now).expect("hover reinicia o prazo");
        assert_eq!(held, now + std::time::Duration::from_millis(4000));
        assert_eq!(held_popup_deadline(soon, false, Some(4000), now), None, "sem ponteiro: prazo intacto");
        assert_eq!(held_popup_deadline(None, true, Some(4000), now), None, "popup não transitório");
        assert_eq!(held_popup_deadline(soon, true, None, now), None, "sem auto_close_ms");
    }

    #[test]
    fn test_dock_indicator_color_parse_and_fallback() {
        let fallback = Color::rgba(130, 170, 255, 120);

        // Valid 6-char hex
        let parsed6 = WaylandApp::parse_color_with_alpha("#ff8800", 120);
        assert_eq!(parsed6, Some(Color::rgba(255, 136, 0, 120)));

        // Valid 8-char hex (alpha in string ignored, target alpha applied)
        let parsed8 = WaylandApp::parse_color_with_alpha("#112233aa", 120);
        assert_eq!(parsed8, Some(Color::rgba(17, 34, 51, 120)));

        // Malformed inputs produce None
        assert_eq!(WaylandApp::parse_color_with_alpha("invalid", 120), None);
        assert_eq!(WaylandApp::parse_color_with_alpha("#12345", 120), None);
        assert_eq!(WaylandApp::parse_color_with_alpha("#zzzzzz", 120), None);
        assert_eq!(WaylandApp::parse_color_with_alpha("#112233zz", 120), None);
        assert_eq!(WaylandApp::parse_color_with_alpha("", 120), None);

        // Isolated storage integration check
        let storage = zenith_runtime::storage::StorageEngine::new_isolated();
        let resolve_color = |st: &zenith_runtime::storage::StorageEngine| {
            st.get("ephemeral:theme.primary")
                .or_else(|| st.get("ephemeral:theme.focus"))
                .and_then(|v| match v {
                    serde_json::Value::String(ref s) => WaylandApp::parse_color_with_alpha(s, 120),
                    _ => None,
                })
                .unwrap_or(fallback)
        };

        // Empty storage -> fallback
        assert_eq!(resolve_color(&storage), fallback);

        // With ephemeral:theme.primary
        storage.set("ephemeral:theme.primary", serde_json::Value::String("#f38ba8".to_string())).unwrap();
        assert_eq!(resolve_color(&storage), Color::rgba(243, 139, 168, 120));

        // Malformed ephemeral:theme.primary -> fallback
        storage.set("ephemeral:theme.primary", serde_json::Value::String("not_a_color".to_string())).unwrap();
        assert_eq!(resolve_color(&storage), fallback);

        // Fallback to focus if primary is missing
        let storage_focus = zenith_runtime::storage::StorageEngine::new_isolated();
        storage_focus.set("ephemeral:theme.focus", serde_json::Value::String("#89b4fa".to_string())).unwrap();
        assert_eq!(resolve_color(&storage_focus), Color::rgba(137, 180, 250, 120));
    }

    #[test]
    fn test_dock_magnification_clamp_and_defaults() {
        let mut config = zenith_core::MagnificationConfig::default();
        assert_eq!(config.max_scale, 1.55);
        assert_eq!(config.influence_radius, 130.0);

        // Clamp below lower bound (min scale: 1.0, min radius: 40.0)
        config.update_clamped(0.5, 10.0);
        assert_eq!(config.max_scale, 1.0);
        assert_eq!(config.influence_radius, 40.0);

        // Clamp above upper bound (max scale: 2.0, max radius: 400.0)
        config.update_clamped(3.5, 800.0);
        assert_eq!(config.max_scale, 2.0);
        assert_eq!(config.influence_radius, 400.0);

        // Within boundaries
        config.update_clamped(1.75, 220.0);
        assert_eq!(config.max_scale, 1.75);
        assert_eq!(config.influence_radius, 220.0);
    }

    #[test]
    fn test_should_dock_hide_respects_mode_always_and_delay() {
        let now = std::time::Instant::now();
        let leave = Some(now - std::time::Duration::from_millis(400));
        let delay = std::time::Duration::from_millis(350);

        // Dock autohide disabled -> never hide
        assert!(!WaylandApp::eval_should_dock_hide(false, false, leave, delay, now, "always", false));
        assert!(!WaylandApp::eval_should_dock_hide(false, false, leave, delay, now, "intellihide", true));

        // Dock hovered -> never hide
        assert!(!WaylandApp::eval_should_dock_hide(true, true, leave, delay, now, "always", false));
        assert!(!WaylandApp::eval_should_dock_hide(true, true, leave, delay, now, "intellihide", true));

        // Delay not elapsed (elapsed 200ms < delay 350ms) -> never hide
        let leave_recent = Some(now - std::time::Duration::from_millis(200));
        assert!(!WaylandApp::eval_should_dock_hide(true, false, leave_recent, delay, now, "always", false));
        assert!(!WaylandApp::eval_should_dock_hide(true, false, leave_recent, delay, now, "intellihide", true));

        // Delay elapsed (elapsed 400ms >= delay 350ms):
        // Mode "always" without collision -> must hide!
        assert!(WaylandApp::eval_should_dock_hide(true, false, leave, delay, now, "always", false));
        // Mode "always" with collision -> must hide!
        assert!(WaylandApp::eval_should_dock_hide(true, false, leave, delay, now, "always", true));

        // Mode "intellihide" without collision -> does NOT hide!
        assert!(!WaylandApp::eval_should_dock_hide(true, false, leave, delay, now, "intellihide", false));
        // Mode "intellihide" with collision -> must hide!
        assert!(WaylandApp::eval_should_dock_hide(true, false, leave, delay, now, "intellihide", true));

        // Unknown mode defaults to intellihide behavior (hide only with collision)
        assert!(!WaylandApp::eval_should_dock_hide(true, false, leave, delay, now, "unknown_mode", false));
        assert!(WaylandApp::eval_should_dock_hide(true, false, leave, delay, now, "unknown_mode", true));

        // Custom delay clamp check
        let clamp_delay = |v: u64| v.clamp(0, 3000);
        assert_eq!(clamp_delay(350), 350);
        assert_eq!(clamp_delay(0), 0);
        assert_eq!(clamp_delay(5000), 3000);
    }

    fn mk_test_client(
        workspace_id: i32,
        workspace_name: &str,
        floating: bool,
        fullscreen: bool,
        hidden: bool,
        at: (i32, i32),
        size: (i32, i32),
    ) -> zenith_services::ClientItem {
        zenith_services::ClientItem {
            address: "0x1".into(),
            title: "win".into(),
            class: "foot".into(),
            initial_class: "foot".into(),
            workspace_id,
            workspace_name: workspace_name.into(),
            floating,
            fullscreen,
            hidden,
            monitor: 0,
            pid: 1000,
            at,
            size,
        }
    }

    #[test]
    fn test_unified_autohide_empty_workspace_keeps_bar_and_dock_visible() {
        use crate::autohide::{eval_edge_window_collision, AutoHideEdge};

        let mon = (0, 0, 1920, 1080);
        let clients: Vec<zenith_services::ClientItem> = vec![];

        assert!(!eval_edge_window_collision(&clients, 1, mon, AutoHideEdge::Top, 36, 8));
        assert!(!eval_edge_window_collision(&clients, 1, mon, AutoHideEdge::Bottom, 58, 8));
        assert!(!eval_edge_window_collision(&clients, 1, mon, AutoHideEdge::from(DockEdge::Left), 58, 8));
        assert!(!eval_edge_window_collision(&clients, 1, mon, AutoHideEdge::from(DockEdge::Right), 58, 8));

        let now = std::time::Instant::now();
        let delay = std::time::Duration::from_millis(350);
        for mode in ["smart", "intellihide", "dodge", ""] {
            assert!(!WaylandApp::eval_should_autohide(true, false, None, delay, now, mode, false));
        }
    }

    #[test]
    fn test_unified_autohide_tiled_window_hides_both_and_hover_reveals() {
        use crate::autohide::{eval_edge_window_collision, AutoHideEdge};

        let mon = (0, 0, 1920, 1080);
        let tiled = vec![mk_test_client(1, "1", false, false, false, (12, 50), (1896, 1018))];

        let bar_hit = eval_edge_window_collision(&tiled, 1, mon, AutoHideEdge::Top, 36, 8);
        let dock_hit = eval_edge_window_collision(&tiled, 1, mon, AutoHideEdge::from(DockEdge::Bottom), 58, 8);
        assert!(bar_hit, "janela tiled deve ocultar a barra");
        assert!(dock_hit, "janela tiled deve ocultar a dock");

        let now = std::time::Instant::now();
        let delay = std::time::Duration::from_millis(350);
        // Sem hover: barra e dock escondem em qualquer modo inteligente
        for mode in ["smart", "intellihide", "dodge"] {
            assert!(WaylandApp::eval_should_autohide(true, false, None, delay, now, mode, bar_hit));
            assert!(WaylandApp::eval_should_autohide(true, false, None, delay, now, mode, dock_hit));
            // Com hover na borda: barra e dock aparecem
            assert!(!WaylandApp::eval_should_autohide(true, true, None, delay, now, mode, bar_hit));
            assert!(!WaylandApp::eval_should_autohide(true, true, None, delay, now, mode, dock_hit));
        }
    }

    #[test]
    fn test_unified_autohide_center_floating_keeps_both_visible() {
        use crate::autohide::{eval_edge_window_collision, AutoHideEdge};

        let mon = (0, 0, 1920, 1080);
        // Centro da tela: y=[260..760], x=[460..1460], longe de barra (reach=60) e dock (reach=82)
        let center = vec![mk_test_client(1, "1", true, false, false, (460, 260), (1000, 500))];

        assert!(!eval_edge_window_collision(&center, 1, mon, AutoHideEdge::Top, 36, 8));
        assert!(!eval_edge_window_collision(&center, 1, mon, AutoHideEdge::from(DockEdge::Bottom), 58, 8));
        assert!(!eval_edge_window_collision(&center, 1, mon, AutoHideEdge::from(DockEdge::Left), 58, 8));
        assert!(!eval_edge_window_collision(&center, 1, mon, AutoHideEdge::from(DockEdge::Right), 58, 8));
    }

    #[test]
    fn test_unified_autohide_top_floating_hides_only_top_bar() {
        use crate::autohide::{eval_edge_window_collision, AutoHideEdge};

        let mon = (0, 0, 1920, 1080);
        let top_win = vec![mk_test_client(1, "1", true, false, false, (300, 10), (500, 200))];

        assert!(eval_edge_window_collision(&top_win, 1, mon, AutoHideEdge::Top, 36, 8));
        assert!(!eval_edge_window_collision(&top_win, 1, mon, AutoHideEdge::from(DockEdge::Bottom), 58, 8));
    }

    #[test]
    fn test_unified_autohide_bottom_floating_hides_only_bottom_dock() {
        use crate::autohide::{eval_edge_window_collision, AutoHideEdge};

        let mon = (0, 0, 1920, 1080);
        let bottom_win = vec![mk_test_client(1, "1", true, false, false, (300, 880), (500, 180))];

        assert!(!eval_edge_window_collision(&bottom_win, 1, mon, AutoHideEdge::Top, 36, 8));
        assert!(eval_edge_window_collision(&bottom_win, 1, mon, AutoHideEdge::from(DockEdge::Bottom), 58, 8));
    }

    #[test]
    fn test_unified_autohide_ignores_other_workspace_hidden_and_special() {
        use crate::autohide::{eval_edge_window_collision, AutoHideEdge};

        let mon = (0, 0, 1920, 1080);
        let ignored = vec![
            mk_test_client(2, "2", false, true, false, (0, 0), (1920, 1080)),
            mk_test_client(1, "1", false, false, true, (0, 0), (1920, 1080)),
            mk_test_client(1, "special:magic", false, false, false, (0, 0), (1920, 1080)),
            mk_test_client(-99, "1", false, false, false, (0, 0), (1920, 1080)),
        ];

        assert!(!eval_edge_window_collision(&ignored, 1, mon, AutoHideEdge::Top, 36, 8));
        assert!(!eval_edge_window_collision(&ignored, 1, mon, AutoHideEdge::Bottom, 58, 8));
    }

    #[test]
    fn test_unified_autohide_fullscreen_edges_boundaries_and_multimonitor() {
        use crate::autohide::{eval_edge_window_collision, resolve_active_ws, AutoHideEdge};

        let mon1 = (0, 0, 1920, 1080);
        let mon2 = (1920, 0, 1920, 1080);

        // Fullscreen no workspace ativo oculta barra e dock em qualquer borda
        let fs = vec![mk_test_client(1, "1", true, true, false, (0, 0), (1920, 1080))];
        assert!(eval_edge_window_collision(&fs, 1, mon1, AutoHideEdge::Top, 36, 8));
        assert!(eval_edge_window_collision(&fs, 1, mon1, AutoHideEdge::Bottom, 58, 8));

        // Borda exata (reach = 36 + 8 + 16 = 60 no topo; 1080 - (58 + 8 + 16) = 998 no rodapé)
        let boundary_outside = vec![mk_test_client(1, "1", true, false, false, (200, 60), (400, 938))];
        assert!(!eval_edge_window_collision(&boundary_outside, 1, mon1, AutoHideEdge::Top, 36, 8));
        assert!(!eval_edge_window_collision(&boundary_outside, 1, mon1, AutoHideEdge::Bottom, 58, 8));

        // Laterais Left / Right e mapeamento de Anchor da barra
        assert_eq!(AutoHideEdge::from_bar_anchor(Anchor::TOP | Anchor::LEFT | Anchor::RIGHT), AutoHideEdge::Top);
        assert_eq!(AutoHideEdge::from_bar_anchor(Anchor::BOTTOM | Anchor::LEFT | Anchor::RIGHT), AutoHideEdge::Bottom);
        let left_win = vec![mk_test_client(1, "1", true, false, false, (10, 200), (200, 300))];
        assert!(eval_edge_window_collision(&left_win, 1, mon1, AutoHideEdge::from(DockEdge::Left), 58, 8));
        assert!(!eval_edge_window_collision(&left_win, 1, mon1, AutoHideEdge::from(DockEdge::Right), 58, 8));
        let right_win = vec![mk_test_client(1, "1", true, false, false, (1700, 200), (200, 300))];
        assert!(eval_edge_window_collision(&right_win, 1, mon1, AutoHideEdge::from(DockEdge::Right), 58, 8));
        assert!(!eval_edge_window_collision(&right_win, 1, mon1, AutoHideEdge::from(DockEdge::Left), 58, 8));

        // Multi-monitor: janela no monitor 2 não colide com monitor 1, mas colide com monitor 2
        let mon2_tiled = vec![mk_test_client(1, "1", false, false, false, (1930, 50), (1900, 1000))];
        assert!(!eval_edge_window_collision(&mon2_tiled, 1, mon1, AutoHideEdge::Top, 36, 8));
        assert!(eval_edge_window_collision(&mon2_tiled, 1, mon2, AutoHideEdge::Top, 36, 8));

        // resolve_active_ws prioriza visible_by_monitor sobre ws.active global
        let mut visible = std::collections::HashMap::new();
        visible.insert("DP-1".into(), 2);
        visible.insert("HDMI-A-1".into(), 6);
        let snap = zenith_services::WorkspacesSnapshot {
            active: 6,
            workspaces: vec![
                zenith_services::WorkspaceItem { id: 2, name: "2".into(), monitor: "DP-1".into(), active: false, urgent: false, windows: 1 },
                zenith_services::WorkspaceItem { id: 6, name: "6".into(), monitor: "HDMI-A-1".into(), active: true, urgent: false, windows: 0 },
            ],
            visible_by_monitor: visible,
        };
        assert_eq!(resolve_active_ws(&snap, "DP-1"), 2);
        assert_eq!(resolve_active_ws(&snap, "HDMI-A-1"), 6);
    }

    #[test]
    fn test_dock_edge_geometry_follows_position() {
        assert_eq!(DockEdge::parse(None), DockEdge::Bottom);
        assert_eq!(DockEdge::parse(Some("LEFT")), DockEdge::Left);
        assert_eq!(DockEdge::parse(Some("right")), DockEdge::Right);
        assert_eq!(DockEdge::parse(Some("top")), DockEdge::Bottom, "borda desconhecida cai no rodapé");
        // Espessura no eixo perpendicular à borda; o outro eixo estica (0)
        assert_eq!(DockEdge::Bottom.size(58), (0, 58));
        assert_eq!(DockEdge::Left.size(58), (58, 0));
        assert!(DockEdge::Right.anchor().contains(Anchor::RIGHT | Anchor::TOP | Anchor::BOTTOM));
        assert!(!DockEdge::Left.anchor().contains(Anchor::RIGHT));
        // Faixa de revelar: 3 px colados à borda da tela
        assert_eq!(DockEdge::Bottom.reveal_strip(1920), (0, 13, 1920, 3));
        assert_eq!(DockEdge::Left.reveal_strip(1080), (0, 0, 3, 1080));
        assert_eq!(DockEdge::Right.reveal_strip(1080), (13, 0, 3, 1080));
    }

    #[test]
    fn test_side_dock_magnifies_along_vertical_axis() {
        // Três ícones empilhados num dock à esquerda; ponteiro na altura do do meio
        let icon = |y: f32| ComputedBox { x: 4.0, y, width: 40.0, height: 40.0, ..Default::default() };
        let mut boxes = vec![
            ComputedBox { x: 0.0, y: 0.0, width: 58.0, height: 300.0, ..Default::default() },
            icon(50.0),
            icon(130.0),
            icon(210.0),
        ];
        let model = zenith_core::MagnificationModel::new(zenith_core::MagnificationConfig::default());
        dock_row_space(&mut boxes, DockEdge::Left, 58.0, true);
        zenith_layout::apply_dock_magnification(&mut boxes, &model, Some(150.0), true);
        dock_row_space(&mut boxes, DockEdge::Left, 58.0, false);
        let mid = &boxes[2];
        assert!(mid.height > 40.0 && mid.width > 40.0, "ícone sob o ponteiro amplia: {}x{}", mid.width, mid.height);
        assert!(mid.height >= boxes[1].height && mid.height >= boxes[3].height, "o do meio é o maior");
        // Cresce para longe da borda esquerda: x mantém-se colado ao lado da tela
        assert!((mid.x - 4.0).abs() < 0.5, "x={} (ancorado à esquerda)", mid.x);
        // Ida e volta sem ampliação é identidade (Right: só troca de eixos)
        let mut rt = vec![icon(50.0)];
        dock_row_space(&mut rt, DockEdge::Right, 58.0, true);
        dock_row_space(&mut rt, DockEdge::Right, 58.0, false);
        assert_eq!((rt[0].x, rt[0].y, rt[0].width, rt[0].height), (4.0, 50.0, 40.0, 40.0));
    }

    #[test]
    fn test_osd_and_toast_preserve_open_popup_and_focus() {
        let mut engine = crate::headless::HeadlessEngine::new().expect("HeadlessEngine init");
        engine.runtime.set_current_output_geometry("eDP-1", 1920, 1080);

        // 1. Open Launcher popup and simulate active user search + input focus
        engine.open_popup("Launcher").expect("open Launcher");
        engine.runtime.set_search_query("firefox");
        engine.runtime.set_focused_input(Some("launcher_search_input".to_string()));
        assert_eq!(engine.popup.as_ref().map(|p| p.id.as_str()), Some("Launcher"));
        assert!(engine.osd.is_none());

        // 2. Volume/Brightness hotkey triggers OSD -> goes to `osd` slot without closing Launcher
        engine.open_popup("OSD").expect("open OSD");
        assert_eq!(engine.popup.as_ref().map(|p| p.id.as_str()), Some("Launcher"));
        assert_eq!(engine.runtime.get_search_query(), "firefox");
        assert_eq!(engine.runtime.get_focused_input().as_deref(), Some("launcher_search_input"));
        let osd_slot = engine.osd.as_ref().expect("OSD slot must be populated");
        assert_eq!(osd_slot.id, "OSD");
        assert_eq!(osd_slot.tree_id, "osd");
        assert_eq!(osd_slot.namespace, "zenith-osd");
        assert_eq!(osd_slot.layer, Layer::Overlay);
        assert_eq!(osd_slot.keyboard_interactivity, KeyboardInteractivity::None);
        assert!(osd_slot.deadline.is_some());

        // 3. Notification arrives -> Toast replaces OSD in `osd` slot while Settings stays open in `popup`
        engine.open_popup("Settings").expect("open Settings");
        engine.open_popup("Toast").expect("open Toast");
        assert_eq!(engine.popup.as_ref().map(|p| p.id.as_str()), Some("Settings"));
        assert_eq!(engine.osd.as_ref().map(|o| o.id.as_str()), Some("Toast"));

        // 4. Expiring OSD deadline closes only Toast, leaving Settings untouched
        let future = std::time::Instant::now() + std::time::Duration::from_secs(30);
        assert!(engine.check_popup_auto_close(future));
        assert!(engine.osd.is_none(), "expired Toast must close");
        assert_eq!(engine.popup.as_ref().map(|p| p.id.as_str()), Some("Settings"), "Settings popup must remain open");
    }

    #[test]
    fn test_friendly_overlay_popup_aliases_resolve() {
        let mut engine = crate::headless::HeadlessEngine::new().expect("HeadlessEngine init");
        engine.runtime.set_current_output_geometry("eDP-1", 1920, 1080);

        let aliases = [
            ("AudioPopup", "Audio"),
            ("NetworkPopup", "Network"),
            ("BluetoothPopup", "Bluetooth"),
            ("BatteryPopup", "Battery"),
            ("CalendarPopup", "Calendar"),
            ("WallpaperPopup", "Wallpaper"),
            ("ClipboardPopup", "Clipboard"),
            ("SystemMonitorPopup", "SystemMonitor"),
            ("PowerMenu", "Power"),
        ];
        for (alias, expected) in aliases {
            assert_eq!(zenith_core::paths::resolve_overlay_canonical_id(alias), expected);
            assert!(zenith_core::paths::find_overlay_script(alias).is_some(), "alias {} must resolve", alias);
        }
        // Direct overlay with Menu suffix (`DockMenu.luau`) must NOT strip to `Dock`
        assert_eq!(zenith_core::paths::resolve_overlay_canonical_id("DockMenu"), "DockMenu");

        engine.open_popup("AudioPopup").expect("open AudioPopup alias");
        assert_eq!(engine.popup.as_ref().map(|p| p.id.as_str()), Some("Audio"));
    }

    #[test]
    fn test_luau_callbacks_never_auto_dismiss_popups() {
        // Callbacks internos Luau (abas do Calendário/Foco, categorias do Launcher, toggles, etc.)
        // jamais podem fechar o popup automaticamente; só fecham via Zenith.close()/popup:close.
        for cb in [
            "click_42",
            "right_click_7",
            "middle_click_3",
            "scroll_up_1",
            "scroll_down_2",
            "change_5",
            "submit_9",
            "switch_toggle_11",
            "slider_change_12",
        ] {
            assert!(!WaylandApp::should_dismiss_popup_on_action("Calendar", cb), "Calendar + {cb} must stay open");
            assert!(!WaylandApp::should_dismiss_popup_on_action("Launcher", cb), "Launcher + {cb} must stay open");
            assert!(!WaylandApp::should_dismiss_popup_on_action("Wallpaper", cb), "Wallpaper + {cb} must stay open");
        }
        // Ações externas diretas continuam fechando popups normais
        assert!(WaylandApp::should_dismiss_popup_on_action("Launcher", "launch:foot"));
        assert!(WaylandApp::should_dismiss_popup_on_action("Calendar", "cmd:foot"));
        assert!(WaylandApp::should_dismiss_popup_on_action("Launcher", "open:https://example.com"));
        // Settings/Lock/Dock nunca fecham por ações externas
        assert!(!WaylandApp::should_dismiss_popup_on_action("Settings", "cmd:foot"));
        assert!(!WaylandApp::should_dismiss_popup_on_action("LockScreen", "cmd:foot"));
    }

    #[test]
    fn test_resolve_use_gpu_default_and_overrides() {
        // Sessão desktop real sem env: GPU GLES 3.0 é o padrão ("auto")
        assert!(WaylandApp::resolve_use_gpu(None, None, None));
        assert!(WaylandApp::resolve_use_gpu(Some("auto"), None, None));
        assert!(WaylandApp::resolve_use_gpu(Some(""), None, None));

        // Compositores headless/pixman (smoke, measure-rss, CI): cai em SHM
        assert!(!WaylandApp::resolve_use_gpu(None, Some("headless"), None));
        assert!(!WaylandApp::resolve_use_gpu(None, Some("drm,headless"), None));
        assert!(!WaylandApp::resolve_use_gpu(None, None, Some("pixman")));

        // Overrides explícitos prevalecem
        assert!(!WaylandApp::resolve_use_gpu(Some("shm"), None, None));
        assert!(!WaylandApp::resolve_use_gpu(Some("CPU"), None, None));
        assert!(WaylandApp::resolve_use_gpu(Some("gpu"), Some("headless"), Some("pixman")));
        assert!(WaylandApp::resolve_use_gpu(Some("GLES"), Some("headless"), None));
    }

    #[test]
    fn test_workspace_switcher_is_modal_center_and_action_guards() {
        assert!(WaylandApp::is_modal_center_id("workspaceswitcher"));
        assert!(WaylandApp::is_modal_center_id("WorkspaceSwitcher"));
        assert!(WaylandApp::is_modal_center_id("Launcher"));
        assert!(WaylandApp::is_modal_center_id("Settings"));
        assert!(!WaylandApp::is_modal_center_id("Audio"));
        assert!(!WaylandApp::is_modal_center_id("Calendar"));

        // Settings não fecha ao disparar ações externas ou internas; popups normais fecham só em externas
        assert!(!WaylandApp::should_dismiss_popup_on_action("Settings", "popup:toggle:WorkspaceSwitcher"));
        assert!(!WaylandApp::should_dismiss_popup_on_action("Settings", "click_1"));
        assert!(!WaylandApp::should_dismiss_popup_on_action("WorkspaceSwitcher", "click_1"));
        assert!(!WaylandApp::should_dismiss_popup_on_action("WorkspaceSwitcher", "expose:filter:all"));
        assert!(WaylandApp::should_dismiss_popup_on_action("WorkspaceSwitcher", "focus:0x123"));
        assert!(WaylandApp::should_dismiss_popup_on_action("WorkspaceSwitcher", "dispatch:workspace:2"));

        // Popup recém-aberto por Zenith.action (ainda não configurado ou trocado) não é recarregado no mesmo execute_action
        assert!(!WaylandApp::should_reload_popup_after_action(Some("Settings"), "WorkspaceSwitcher", false));
        assert!(!WaylandApp::should_reload_popup_after_action(Some("Settings"), "WorkspaceSwitcher", true));
        assert!(!WaylandApp::should_reload_popup_after_action(None, "DockMenu", false));
        assert!(!WaylandApp::should_reload_popup_after_action(Some("Settings"), "Settings", false));
        assert!(WaylandApp::should_reload_popup_after_action(Some("Settings"), "Settings", true));
        assert!(WaylandApp::should_reload_popup_after_action(Some("settings"), "Settings", true));
    }

    #[test]
    fn test_popup_redraw_vs_reload_separation() {
        use crate::draw::PopupDrawAction;

        // 1. Visual-only redraw (`request_redraw_popup_only`) when no frame is pending draws without reload
        let (mut pending, mut needs_redraw, mut needs_reload) = (false, false, false);
        let act = WaylandApp::plan_popup_redraw(true, false, &mut pending, &mut needs_redraw, &mut needs_reload, false);
        assert_eq!(act, PopupDrawAction::DrawOnly);
        assert!(pending);
        assert!(!needs_redraw);
        assert!(!needs_reload);

        // 2. Visual-only redraw while frame callback is pending marks needs_redraw_popup WITHOUT popup_needs_reload
        let act = WaylandApp::plan_popup_redraw(true, false, &mut pending, &mut needs_redraw, &mut needs_reload, false);
        assert_eq!(act, PopupDrawAction::None);
        assert!(needs_redraw);
        assert!(!needs_reload);

        // Frame callback resolves -> DrawOnly (no Luau reload!)
        let frame_act = WaylandApp::plan_popup_frame_callback(needs_redraw, false, &mut needs_redraw, &mut needs_reload);
        assert_eq!(frame_act, PopupDrawAction::DrawOnly);
        assert!(!needs_redraw);
        assert!(!needs_reload);

        // 3. Full redraw (`request_redraw`) while frame callback is pending sets BOTH flags,
        //    and a subsequent visual-only request must NOT clear popup_needs_reload
        let act = WaylandApp::plan_popup_redraw(true, false, &mut pending, &mut needs_redraw, &mut needs_reload, true);
        assert_eq!(act, PopupDrawAction::None);
        assert!(needs_redraw);
        assert!(needs_reload);

        let act2 = WaylandApp::plan_popup_redraw(true, false, &mut pending, &mut needs_redraw, &mut needs_reload, false);
        assert_eq!(act2, PopupDrawAction::None);
        assert!(needs_redraw);
        assert!(needs_reload, "visual-only redraw must preserve pending Luau reload");

        // Frame callback resolves -> ReloadAndDraw
        let frame_act = WaylandApp::plan_popup_frame_callback(needs_redraw, false, &mut needs_redraw, &mut needs_reload);
        assert_eq!(frame_act, PopupDrawAction::ReloadAndDraw);
        assert!(!needs_redraw);
        assert!(!needs_reload);

        // 4. Closing popup never triggers Luau reload even if popup_needs_reload was set
        pending = false;
        needs_reload = true;
        let act_closing = WaylandApp::plan_popup_redraw(true, true, &mut pending, &mut needs_redraw, &mut needs_reload, true);
        assert_eq!(act_closing, PopupDrawAction::DrawOnly);
        assert!(!needs_reload);
    }

    #[test]
    fn test_popup_surface_size_grows_when_launcher_search_expands() {
        let mut engine = crate::headless::HeadlessEngine::new().unwrap();
        let _ = engine.runtime.storage.set("launcher.show_results_when_empty", serde_json::Value::Bool(false));
        let _ = engine.runtime.storage.set("launcher.show_preview", serde_json::Value::Bool(false));
        engine.runtime.set_search_query("");

        engine.open_popup("Launcher").unwrap();
        let initial_ui = &engine.popup.as_ref().unwrap().root_ui;
        let (init_w, init_h, init_scale) = WaylandApp::compute_popup_surface_size(initial_ui);
        assert_eq!((init_w, init_h, init_scale), (664, 108, 1.0));

        // Digitar no campo de busca expande o Launcher mesmo com ui_scale inalterado
        let launcher_path = zenith_core::paths::find_overlay_script("Launcher").unwrap();
        let launcher_script = std::fs::read_to_string(&launcher_path).unwrap();
        engine.runtime.set_search_query("foot");
        let expanded_ui = engine.runtime.eval_ui_for_tree("popup_Launcher", &launcher_script).unwrap();
        let (exp_w, exp_h, exp_scale) = WaylandApp::compute_popup_surface_size(&expanded_ui);
        assert_eq!(exp_scale, init_scale);
        assert_eq!((exp_w, exp_h), (664, 610));
        assert!(exp_h > init_h, "altura da superfície deve acompanhar expansão do Launcher");

        // Com prévia lateral ativa, largura também cresce
        engine.runtime.eval_code(r#"Zenith.import("core/store").set("launcher.show_preview", true)"#).unwrap();
        let preview_ui = engine.runtime.eval_ui_for_tree("popup_Launcher", &launcher_script).unwrap();
        let (prev_w, prev_h, _) = WaylandApp::compute_popup_surface_size(&preview_ui);
        assert_eq!((prev_w, prev_h), (1016, 610));

        // Limpar busca encolhe de volta para a barra compacta
        engine.runtime.set_search_query("");
        let collapsed_ui = engine.runtime.eval_ui_for_tree("popup_Launcher", &launcher_script).unwrap();
        assert_eq!(WaylandApp::compute_popup_surface_size(&collapsed_ui), (664, 108, 1.0));
    }

    #[test]
    fn test_is_desktop_overlay_variations_and_negatives() {
        for valid in [
            "DesktopCanvas",
            "desktopcanvas",
            "DESKTOPCANVAS",
            "desktop_canvas",
            "Desktop_Canvas",
            "DESKTOP_CANVAS",
        ] {
            assert!(WaylandApp::is_desktop_overlay(valid), "{valid} deve rotear para self.desktop");
        }
        for invalid in ["Launcher", "Settings", "Audio", "OSD", "Toast", "Dock", "desktop", ""] {
            assert!(!WaylandApp::is_desktop_overlay(invalid), "{invalid} não deve rotear para self.desktop");
        }
    }

    #[test]
    fn test_desktop_layer_and_keyboard_defaults_and_overrides() {
        assert_eq!(WaylandApp::resolve_desktop_layer(None), Layer::Bottom);
        assert_eq!(WaylandApp::resolve_desktop_layer(Some("bottom")), Layer::Bottom);
        assert_eq!(WaylandApp::resolve_desktop_layer(Some("BACKGROUND")), Layer::Background);
        assert_eq!(WaylandApp::resolve_desktop_layer(Some("top")), Layer::Top);
        assert_eq!(WaylandApp::resolve_desktop_layer(Some("overlay")), Layer::Overlay);

        assert_eq!(WaylandApp::resolve_desktop_keyboard(None), KeyboardInteractivity::None);
        assert_eq!(WaylandApp::resolve_desktop_keyboard(Some("none")), KeyboardInteractivity::None);
        assert_eq!(WaylandApp::resolve_desktop_keyboard(Some("on_demand")), KeyboardInteractivity::OnDemand);
        assert_eq!(WaylandApp::resolve_desktop_keyboard(Some("EXCLUSIVE")), KeyboardInteractivity::Exclusive);
    }

    #[test]
    fn test_desktop_persists_independently_from_popup_and_toggles() {
        let mut engine = crate::headless::HeadlessEngine::new().expect("HeadlessEngine init");
        engine.runtime.set_current_output_geometry("eDP-1", 1920, 1080);

        engine.open_popup("DesktopCanvas").expect("open DesktopCanvas");
        assert_eq!(engine.desktop.as_ref().map(|d| d.id.as_str()), Some("DesktopCanvas"));
        assert!(engine.popup.is_none(), "DesktopCanvas não deve ocupar self.popup");

        // Abrir Launcher e Settings em popup não fecha nem substitui self.desktop
        engine.open_popup("Launcher").expect("open Launcher");
        assert_eq!(engine.popup.as_ref().map(|p| p.id.as_str()), Some("Launcher"));
        assert_eq!(engine.desktop.as_ref().map(|d| d.id.as_str()), Some("DesktopCanvas"));

        engine.open_popup("Settings").expect("open Settings");
        assert_eq!(engine.popup.as_ref().map(|p| p.id.as_str()), Some("Settings"));
        assert_eq!(engine.desktop.as_ref().map(|d| d.id.as_str()), Some("DesktopCanvas"));

        // close_popup() fecha apenas self.popup
        engine.close_popup();
        assert!(engine.popup.is_none());
        assert_eq!(engine.desktop.as_ref().map(|d| d.id.as_str()), Some("DesktopCanvas"));

        // toggle_popup("DesktopCanvas") alterna apenas self.desktop mantendo Launcher aberto
        engine.open_popup("Launcher").expect("reopen Launcher");
        engine.toggle_popup("DesktopCanvas");
        assert!(engine.desktop.is_none(), "toggle_popup deve fechar desktop aberto");
        assert_eq!(engine.popup.as_ref().map(|p| p.id.as_str()), Some("Launcher"));

        engine.toggle_popup("desktop_canvas");
        assert_eq!(engine.desktop.as_ref().map(|d| d.id.as_str()), Some("DesktopCanvas"));
        assert_eq!(engine.popup.as_ref().map(|p| p.id.as_str()), Some("Launcher"));
    }

    #[test]
    fn test_reduced_motion_and_low_power_flags_and_instant_spring() {
        let runtime = zenith_runtime::LuauRuntime::new_isolated().expect("LuauRuntime init");
        let storage = &runtime.storage;

        // Ambos ausentes / false -> movimento normal (spring inicia em 0.0 sem assentar)
        let _ = storage.set("appearance.reduced_motion", serde_json::Value::Bool(false));
        let _ = storage.set("appearance.low_power", serde_json::Value::Bool(false));
        assert!(!WaylandApp::is_reduced_motion_in_storage(storage));
        let normal = WaylandApp::build_entry_spring(WaylandApp::is_reduced_motion_in_storage(storage));
        assert_eq!(normal.current, 0.0);
        assert_eq!(normal.target, 1.0);
        assert!(!normal.is_settled());

        // reduced_motion = true -> spring nasce estabilizada em 1.0
        let _ = storage.set("appearance.reduced_motion", serde_json::Value::Bool(true));
        let _ = storage.set("appearance.low_power", serde_json::Value::Bool(false));
        assert!(WaylandApp::is_reduced_motion_in_storage(storage));
        let instant_rm = WaylandApp::build_entry_spring(WaylandApp::is_reduced_motion_in_storage(storage));
        assert_eq!(instant_rm.current, 1.0);
        assert_eq!(instant_rm.target, 1.0);
        assert_eq!(instant_rm.velocity, 0.0);
        assert!(instant_rm.is_settled());

        // low_power = true -> spring nasce estabilizada em 1.0 mesmo com reduced_motion = false
        let _ = storage.set("appearance.reduced_motion", serde_json::Value::Bool(false));
        let _ = storage.set("appearance.low_power", serde_json::Value::Bool(true));
        assert!(WaylandApp::is_reduced_motion_in_storage(storage));
        let instant_lp = WaylandApp::build_entry_spring(WaylandApp::is_reduced_motion_in_storage(storage));
        assert_eq!(instant_lp.current, 1.0);
        assert_eq!(instant_lp.target, 1.0);
        assert!(instant_lp.is_settled());
    }
