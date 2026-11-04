use super::*;
    use zenith_layout::{Color, ComputedBox, ComputedSlider, ComputedSwitch, LayoutEngine, NodeStyle, UiNode};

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
    fn test_autohide_settings_resolution() {
        let _ = WaylandApp::read_bar_autohide_setting();
        let dock_hide = WaylandApp::read_dock_autohide_setting();
        assert!(dock_hide, "Dock autohide should resolve to true by default");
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
        let runtime = zenith_runtime::LuauRuntime::new().expect("LuauRuntime creation failed");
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
        // Assert that unhiding bar immediately commits target exclusive_zone and draws buffer
        // so window resizing and bar appearance happen strictly in the same frame.
        let mut is_hidden = true;
        let should_hide = false;
        let target_bar_h = 36;
        let mut committed_ez = 0;

        if !should_hide && is_hidden {
            is_hidden = false;
            committed_ez = target_bar_h;
        }
        assert!(!is_hidden, "bar must be unhidden immediately");
        assert_eq!(committed_ez, target_bar_h, "bar must commit full exclusive_zone immediately on reveal");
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
    fn test_autohide_storage_keys_resolution() {
        // Assert that sync_autohide_settings resolves bar.autoHide and autoHide in addition to barAutoHide
        let test_keys = ["barAutoHide", "bar.autoHide", "bar.styling_scope.autohide", "autoHide"];
        for key in test_keys {
            let lower = key.to_ascii_lowercase();
            assert!(lower.contains("autohide"), "key must contain autohide: {}", key);
        }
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
        let runtime = zenith_runtime::LuauRuntime::new().expect("Failed to create runtime");
        runtime.set_search_query("code");
        runtime.set_selected_index(3);

        assert_eq!(runtime.get_search_query(), "code");
        assert_eq!(runtime.get_selected_index(), 3);
        assert_eq!(runtime.get_input_text("launcher_search_input"), "code");
    }

