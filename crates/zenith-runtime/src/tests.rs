use super::*;

    #[test]
    fn test_workspaces_and_active_window_luau() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            local ws = Zenith.Services.Workspaces()
            local win = Zenith.Services.ActiveWindow()
            assert(ws.active ~= nil, "ws.active should not be nil")
            assert(#ws.workspaces >= 1, "ws.workspaces should have items")
            assert(win.class ~= nil, "win.class should not be nil")

            Zenith.dispatch("workspace", 2)
            local ws2 = Zenith.Services.Workspaces()
            assert(ws2.active ~= nil, "active workspace should be present after dispatch")

            return Zenith.Box({
                children = {
                    Zenith.Text({ text = win.title })
                }
            })
        "#;
        let node = runtime.eval_ui(script).expect("eval_ui failed");
        match node {
            UiNode::Box { children, .. } => {
                assert_eq!(children.len(), 1);
            }
            _ => panic!("Expected Box node"),
        }
    }

    #[test]
    fn test_bar_config_evaluation() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let path = std::path::Path::new("config/zenith/bar.luau");
        let parent_path = std::path::Path::new("../../config/zenith/bar.luau");
        let code = std::fs::read_to_string(path)
            .or_else(|_| std::fs::read_to_string(parent_path))
            .expect("Could not read config/zenith/bar.luau");
        let node = runtime.eval_ui(&code).expect("Evaluating bar.luau failed");
        match node {
            UiNode::Box { children, .. } => {
                assert!(!children.is_empty(), "bar.luau should produce non-empty children");
            }
            _ => panic!("bar.luau root must be a Box node"),
        }
    }

    #[test]
    fn test_settings_overlay_evaluation() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let path = "config/zenith/overlays/Settings.luau";
        let parent_path = "../../config/zenith/overlays/Settings.luau";
        let code = std::fs::read_to_string(path)
            .or_else(|_| std::fs::read_to_string(parent_path))
            .expect("Could not read Settings.luau");
        let res = runtime.eval_ui(&code);
        assert!(res.is_ok(), "Evaluating Settings.luau failed: {:?}", res.err());
    }

    #[test]
    fn test_all_ten_bar_presets_evaluation() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            local Formats = Zenith.import("bar/formats")
            local Bar = Zenith.import("bar/init")
            assert(#Formats.list >= 10, "Expected at least 10 presets in Formats.list")
            for _, f in ipairs(Formats.list) do
                local node = Bar({ preset_id = f.id })
                assert(node ~= nil, "Bar returned nil for preset: " .. f.id)
            end
            return Zenith.Box({ id = "all_presets_ok" })
        "#;
        let res = runtime.eval_ui(script);
        assert!(res.is_ok(), "Failed evaluating all 10 presets: {:?}", res.err());
    }

    #[test]
    fn test_bar_settings_page_evaluation() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            local BarPage = Zenith.import("settings/pages/bar")
            local page = BarPage()
            assert(page ~= nil, "BarPage returned nil")
            return page
        "#;
        let res = runtime.eval_ui(script);
        assert!(res.is_ok(), "Failed evaluating BarPage: {:?}", res.err());
    }

    #[test]
    fn test_shadow_parsing() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            return Zenith.Box {
                width = 200,
                height = 100,
                shadow = {
                    color = Zenith.rgba(0, 0, 0, 100),
                    blur = 12,
                    offset_x = 2,
                    offset_y = 6,
                },
                children = {}
            }
        "#;
        let node = runtime.eval_ui(script).expect("eval_ui failed");
        match node {
            UiNode::Box { style, .. } => {
                let s = style.shadow.expect("Shadow should be parsed");
                assert_eq!(s.blur, 12.0);
                assert_eq!(s.offset_x, 2.0);
                assert_eq!(s.offset_y, 6.0);
                assert_eq!(s.color.a, 100);
            }
            _ => panic!("Expected Box node"),
        }
    }

    #[test]
    fn test_launcher_service_luau() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            local apps = Zenith.Services.Launcher("", 5)
            assert(type(apps) == "table", "Launcher must return a table")
            return Zenith.Box {
                children = {}
            }
        "#;
        let node = runtime.eval_ui(script);
        assert!(node.is_ok(), "Launcher Luau evaluation should succeed: {:?}", node.err());
    }

    #[test]
    fn test_media_service_luau() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            local media = Zenith.Services.Media()
            assert(type(media) == "table", "Media must return a table")
            assert(type(media.status) == "string", "Media status must be a string")
            return Zenith.Box {
                children = {}
            }
        "#;
        let node = runtime.eval_ui(script);
        assert!(node.is_ok(), "Media Luau evaluation should succeed: {:?}", node.err());
    }

    #[test]
    fn test_notifications_service_luau() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            local id = Zenith.notify("Test Notification", "Hello from Luau test", "ZenithTest")
            assert(type(id) == "number", "Zenith.notify must return an id")

            local list = Zenith.Services.Notifications()
            assert(type(list) == "table", "Notifications must return a table")
            assert(#list >= 1, "List must contain at least 1 notification")
            assert(list[1].summary == "Test Notification", "Summary mismatch")

            Zenith.Services.NotificationClose(id)
            return Zenith.Box {
                children = {}
            }
        "#;
        let node = runtime.eval_ui(script);
        assert!(node.is_ok(), "Notifications Luau evaluation should succeed: {:?}", node.err());
    }

    #[test]
    fn test_clients_service_luau() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            local clients = Zenith.Services.Clients()
            assert(type(clients) == "table", "Clients must return a table")
            if #clients >= 1 then
                assert(type(clients[1].address) == "string", "Client address must be string")
                assert(type(clients[1].class) == "string", "Client class must be string")
                Zenith.focus_window(clients[1].address)
            end
            return Zenith.Box {
                children = {}
            }
        "#;
        let node = runtime.eval_ui(script);
        assert!(node.is_ok(), "Clients Luau evaluation should succeed: {:?}", node.err());
    }

    #[test]
    fn test_tray_and_spectrum_service_luau() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            local tray = Zenith.Services.Tray()
            assert(type(tray) == "table", "Tray must return a table")

            local spec = Zenith.Services.Spectrum(8)
            assert(type(spec) == "table", "Spectrum must return a table")
            assert(#spec == 8, "Spectrum must have 8 bars")

            local gaps = Zenith.Services.HyprlandGaps()
            assert(type(gaps.gaps_out) == "number", "gaps_out must be number")

            return Zenith.Box {
                children = {}
            }
        "#;
        let node = runtime.eval_ui(script);
        assert!(node.is_ok(), "Tray/Spectrum evaluation should succeed: {:?}", node.err());
    }

    #[test]
    fn test_search_query_state() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        runtime.set_search_query("firefox");
        runtime.set_selected_index(2);
        assert_eq!(runtime.get_search_query(), "firefox");
        assert_eq!(runtime.get_selected_index(), 2);
        assert_eq!(runtime.get_input_text("launcher_search_input"), "firefox");
        assert_eq!(runtime.storage.get("search_query").and_then(|v| v.as_str().map(|s| s.to_string())), Some("firefox".to_string()));
        assert_eq!(runtime.storage.get("selected_index").and_then(|v| v.as_u64()), Some(2));

        let script = r#"
            local q = Zenith.get_search_query()
            local idx = Zenith.get_selected_index()
            assert(q == "firefox", "query mismatch")
            assert(idx == 2, "idx mismatch")
            Zenith.set_search_query("kitty")
            Zenith.set_selected_index(4)
            return Zenith.Box { children = {} }
        "#;
        let node = runtime.eval_ui(script);
        assert!(node.is_ok());
        assert_eq!(runtime.get_search_query(), "kitty");
        assert_eq!(runtime.get_selected_index(), 4);
        assert_eq!(runtime.storage.get("search_query").and_then(|v| v.as_str().map(|s| s.to_string())), Some("kitty".to_string()));
        assert_eq!(runtime.storage.get("selected_index").and_then(|v| v.as_u64()), Some(4));
    }

    #[test]
    fn test_network_and_bluetooth_and_dnd_luau() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            local net = Zenith.Services.Network()
            assert(type(net.connected) == "boolean", "Network.connected must be boolean")

            local wifis = Zenith.Services.WifiScan()
            assert(type(wifis) == "table", "WifiScan must return table")

            local bt = Zenith.Services.Bluetooth()
            assert(type(bt.powered) == "boolean", "Bluetooth.powered must be boolean")
            assert(type(bt.devices) == "table", "Bluetooth.devices must be table")

            local dnd = Zenith.Services.IsDND()
            assert(type(dnd) == "boolean", "IsDND must return boolean")

            local hist = Zenith.Services.NotificationHistory()
            assert(type(hist) == "table", "NotificationHistory must return table")

            return Zenith.Box { children = {} }
        "#;
        let node = runtime.eval_ui(script);
        assert!(node.is_ok(), "Network/Bluetooth/DND Luau evaluation failed: {:?}", node.err());
    }

    #[test]
    fn test_signals_and_reactive_text() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            local sig = Zenith.Signal("Initial Signal Text")
            assert(sig:get() == "Initial Signal Text", "Signal get should work")
            assert(sig() == "Initial Signal Text", "Signal callable syntax should work")
            sig:set("Updated Signal Text")
            assert(sig:get() == "Updated Signal Text", "Signal set should update value")

            local t_fn = Zenith.Signals.Time
            assert(type(t_fn()) == "string", "Signals.Time should return string")

            return Zenith.Box({
                children = {
                    Zenith.Text({ text = sig }),
                    Zenith.Text({ text = Zenith.Signals.Time })
                }
            })
        "#;
        let node = runtime.eval_ui(script).expect("eval_ui failed with signals");
        match node {
            UiNode::Box { children, .. } => {
                assert_eq!(children.len(), 2);
                match &children[0] {
                    UiNode::Text { text, .. } => assert_eq!(&**text, "Updated Signal Text"),
                    _ => panic!("Expected text node"),
                }
                match &children[1] {
                    UiNode::Text { text, .. } => assert!(!text.is_empty()),
                    _ => panic!("Expected text node"),
                }
            }
            _ => panic!("Expected box root"),
        }
    }

    #[test]
    fn test_eval_ui_bytecode_cache() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let script = r#"
            return Zenith.Box({
                children = {
                    Zenith.Text({ text = "Cached Box" })
                }
            })
        "#;
        assert_eq!(runtime.script_cache.read().unwrap().len(), 0);

        // First eval populates cache
        let node1 = runtime.eval_ui(script).expect("eval 1 failed");
        assert_eq!(runtime.script_cache.read().unwrap().len(), 1);

        // Second eval hits cache
        let node2 = runtime.eval_ui(script).expect("eval 2 failed");
        assert_eq!(runtime.script_cache.read().unwrap().len(), 1);
        assert_eq!(node1, node2);

        // Clearing cache empties it
        runtime.clear_module_cache();
        assert_eq!(runtime.script_cache.read().unwrap().len(), 0);
    }

    #[test]
    fn test_text_input_image_window_and_new_services() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let script = r#"
            local bright = Zenith.Services.Brightness()
            assert(type(bright.percent) == "number", "Brightness.percent must be number")

            local disk = Zenith.Services.Disk()
            assert(type(disk.total_gb) == "number", "Disk.total_gb must be number")
            assert(type(disk.percent) == "number", "Disk.percent must be number")

            local power = Zenith.Services.PowerProfile()
            assert(type(power) == "string", "PowerProfile must be string")

            Zenith.set_focused_input("main_input")
            assert(Zenith.get_focused_input() == "main_input", "Focus getter/setter mismatch")

            Zenith.set_input_text("main_input", "typed text")
            assert(Zenith.get_input_text("main_input") == "typed text", "Input buffer mismatch")

            return Zenith.Window({
                anchor = "top-right",
                margins = { top = 8, right = 14 },
                layer = "top",
                exclusive_zone = 0,
                keyboard = "on_demand",
                children = {
                    Zenith.Box({
                        overflow = "scroll",
                        scroll_offset_y = 20,
                        children = {
                            Zenith.TextInput({
                                id = "main_input",
                                text = "Search...",
                                placeholder = "Type here",
                                font_size = 13,
                                active = true,
                                on_change = function(t) end,
                                on_submit = function(t) end,
                            }),
                            Zenith.Image({
                                src = "<svg xmlns='http://www.w3.org/2000/svg' width='16' height='16'></svg>",
                                width = 16,
                                height = 16,
                            }),
                        }
                    })
                }
            })
        "#;
        let root = runtime.eval_ui(script).expect("Failed to evaluate test script");
        match root {
            UiNode::Window { meta, children, .. } => {
                assert!(meta.anchor_top);
                assert!(meta.anchor_right);
                assert_eq!(meta.margin_top, 8);
                assert_eq!(meta.margin_right, 14);
                assert_eq!(meta.layer.as_deref(), Some("top"));
                assert_eq!(children.len(), 1);

                match &children[0] {
                    UiNode::Box { style, children: inner, .. } => {
                        assert_eq!(style.overflow, zenith_layout::Overflow::Scroll);
                        assert_eq!(style.scroll_offset_y, 20.0);
                        assert_eq!(inner.len(), 2);

                        match &inner[0] {
                            UiNode::TextInput { id, text, active, .. } => {
                                assert_eq!(id.as_deref(), Some("main_input"));
                                assert_eq!(text, "Search...");
                                assert!(active);
                            }
                            _ => panic!("Expected TextInput node"),
                        }

                        match &inner[1] {
                            UiNode::Image { src, .. } => {
                                assert!(src.starts_with("<svg"));
                            }
                            _ => panic!("Expected Image node"),
                        }
                    }
                    _ => panic!("Expected Box node"),
                }
            }
            _ => panic!("Expected Window root node"),
        }
    }

    #[test]
    fn test_reactive_signals_effects_and_mount_tree() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let script = r#"
            local count, setCount = Zenith.signal(10)
            assert(count() == 10, "Signal getter initial value")
            
            local effect_runs = 0
            Zenith.effect(function()
                local val = count()
                effect_runs = effect_runs + 1
            end)
            assert(effect_runs == 1, "Effect should run immediately upon creation")

            setCount(25)
            assert(count() == 25, "Signal setter should update value")
            assert(effect_runs == 2, "Effect should re-run after signal update")

            return Zenith.Box({
                children = {
                    Zenith.Text({ text = count }),
                }
            })
        "#;

        let node = runtime.mount_tree("test_bar", script).expect("mount_tree failed");
        match &node {
            UiNode::Box { children, .. } => {
                assert_eq!(children.len(), 1);
                match &children[0] {
                    UiNode::Text { text, .. } => assert_eq!(&**text, "25"),
                    _ => panic!("Expected text node"),
                }
            }
            _ => panic!("Expected box root"),
        }
        assert!(runtime.is_tree_dirty("test_bar"));
        runtime.mark_tree_clean("test_bar");
        assert!(!runtime.is_tree_dirty("test_bar"));
    }

    #[test]
    fn test_custom_shader_node_parsing() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let script = r#"
            return Zenith.Box({
                shader = "void main() { frag_color = vec4(1.0, 0.0, 0.0, 1.0); }",
                uniforms = {
                    speed = 2.5,
                    intensity = 0.8
                },
                children = {
                    Zenith.Shader({
                        fragment = "void main() { frag_color = vec4(0.0, 1.0, 0.0, 1.0); }",
                        uniforms = {
                            freq = 440.0
                        }
                    })
                }
            })
        "#;

        let node = runtime.eval_ui(script).expect("Failed to eval shader UI");
        match node {
            UiNode::Box { style, children, .. } => {
                let shader = style.custom_shader.expect("Expected Box custom_shader");
                assert!(shader.fragment.contains("frag_color = vec4(1.0"));
                assert!(shader.uniforms.iter().any(|(k, v)| k == "speed" && (*v - 2.5).abs() < 1e-4));
                assert_eq!(children.len(), 1);

                match &children[0] {
                    UiNode::Shader { fragment, uniforms, .. } => {
                        assert!(fragment.contains("frag_color = vec4(0.0, 1.0"));
                        assert!(uniforms.iter().any(|(k, v)| k == "freq" && (*v - 440.0).abs() < 1e-4));
                    }
                    _ => panic!("Expected Shader child node"),
                }
            }
            _ => panic!("Expected Box root node"),
        }
    }

    #[test]
    fn test_repl_eval_code() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let expr_res = runtime.eval_code("10 + 32").expect("eval expression failed");
        assert!(expr_res.contains("42"));

        let storage_res = runtime.eval_code("Zenith.Storage.set('repl_test', 99)").expect("eval statement failed");
        assert!(storage_res.contains("nil"));

        let get_res = runtime.eval_code("Zenith.Storage.get('repl_test', 0)").expect("eval get failed");
        assert!(get_res.contains("99"));
    }

    #[test]
    fn test_editor_engine_runtime_integration() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let id = "test_input";
        runtime.set_input_text(id, "zenith shell");

        // Select all and copy
        runtime.editor_select_all(id);
        let copied = runtime.editor_copy(id);
        assert_eq!(copied.as_deref(), Some("zenith shell"));

        // Insert text replacing selection
        runtime.editor_insert(id, "replaced");
        assert_eq!(runtime.get_input_text(id), "replaced");

        // Undo & Redo
        assert!(runtime.editor_undo(id));
        assert_eq!(runtime.get_input_text(id), "zenith shell");
        assert!(runtime.editor_redo(id));
        assert_eq!(runtime.get_input_text(id), "replaced");

        // Cursor movement
        runtime.editor_move_cursor(id, zenith_layout::CursorDirection::Home, false);
        let (cursor, sel) = runtime.get_editor_state(id);
        assert_eq!(cursor, 0);
        assert_eq!(sel, None);
    }

    #[test]
    fn test_slider_switch_virtual_list_runtime() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let script = r#"
            local slider = Zenith.Slider({
                id = "vol_slider",
                min = 0,
                max = 100,
                value = 75,
                track_height = 8,
                thumb_radius = 12,
            })

            local switch = Zenith.Switch({
                id = "wifi_toggle",
                checked = true,
            })

            local list = Zenith.VirtualList({
                items = { "Item 1", "Item 2", "Item 3", "Item 4" },
                item_height = 40,
                visible_height = 80,
                scroll_offset = 0,
                render_item = function(item, index)
                    return Zenith.Text({ text = item })
                end,
            })

            return Zenith.Box({
                children = { slider, switch, list }
            })
        "#;

        let node = runtime.eval_ui(script).expect("failed to eval ui tree with widgets");
        match node {
            UiNode::Box { children, .. } => {
                assert_eq!(children.len(), 3);
                match &children[0] {
                    UiNode::Slider { id, value, .. } => {
                        assert_eq!(id.as_deref(), Some("vol_slider"));
                        assert_eq!(*value, 75.0);
                    }
                    _ => panic!("Expected Slider node"),
                }
                match &children[1] {
                    UiNode::Switch { id, checked, .. } => {
                        assert_eq!(id.as_deref(), Some("wifi_toggle"));
                        assert!(*checked);
                    }
                    _ => panic!("Expected Switch node"),
                }
                match &children[2] {
                    UiNode::Box { children: list_children, style, .. } => {
                        assert_eq!(style.overflow, zenith_layout::Overflow::Scroll);
                        assert!(!list_children.is_empty());
                    }
                    _ => panic!("Expected Box node for VirtualList"),
                }
            }
            _ => panic!("Expected root Box node"),
        }
    }


    #[test]
    fn test_trigger_click_sanitized_spawner() {
        let runtime = LuauRuntime::new().unwrap();
        assert!(runtime.trigger_click("cmd:true").is_ok());
        assert!(runtime.trigger_click("true").is_ok());
    }

    #[test]
    fn test_expose_filter_special() {
        let runtime = LuauRuntime::new().unwrap();
        assert!(runtime.trigger_click("expose:filter:special").is_ok());
        let val: String = runtime.lua.globals().get("__expose_filter").unwrap();
        assert_eq!(val, "special");
    }

    #[test]
    fn test_storage_mutation_notifies_luau_hook() {
        let runtime = LuauRuntime::new().unwrap();
        let received = Arc::new(std::sync::Mutex::new(None));
        let recv_clone = received.clone();
        let hook = runtime.lua.create_function(move |_, (k, v): (String, i64)| {
            *recv_clone.lock().unwrap() = Some((k, v));
            Ok(())
        }).unwrap();
        runtime.lua.globals().set("__zenith_on_storage_change", hook).unwrap();

        assert!(runtime.trigger_click("storage:set:testKey:42").is_ok());
        let got = received.lock().unwrap().clone();
        assert_eq!(got, Some(("testKey".to_string(), 42)));
    }

    #[test]
    fn test_strings_truncate_utf8_multibyte() {
        let runtime = LuauRuntime::new().unwrap();
        let script = r#"
            local Strings = Zenith.import("core/strings")
            -- Multi-byte accented characters
            local s1 = "Configurações"
            local t1 = Strings.truncate(s1, 10, "…")
            assert(t1 == "Configuraç…", "Should truncate cleanly at unicode char boundary")

            -- Multi-byte emojis
            local s2 = "Música 🎵🎶 e Som"
            local t2 = Strings.truncate(s2, 8, "…")
            assert(t2 == "Música 🎵…", "Should truncate cleanly across emojis")
            return true
        "#;
        let res: bool = runtime.lua.load(script).eval().unwrap();
        assert!(res);
    }

    #[test]
    fn test_wave33_luau_bindings_and_services() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        let script = r#"
            -- Test Backlight / Brightness service & methods
            local bright = Zenith.Services.Brightness()
            assert(type(bright) == "table", "Brightness must return table")
            assert(type(bright.percent) == "number", "Brightness.percent must be number")
            assert(type(bright.current) == "number", "Brightness.current must be number")
            assert(type(bright.max) == "number", "Brightness.max must be number")
            assert(type(bright.device) == "string", "Brightness.device must be string")

            Zenith.Services.SetBrightness(75)
            Zenith.Services.InvalidateBrightnessCache()
            Zenith.Services.RefreshBrightness()
            local stepped = Zenith.Services.StepBrightness(5)
            assert(type(stepped) == "number", "StepBrightness must return number")

            -- Test Tray service & methods
            local tray = Zenith.Services.Tray()
            assert(type(tray) == "table", "Tray must return table")
            Zenith.Services.TrayActivate("org.kde.StatusNotifierItem-1-1")
            Zenith.Services.TrayContextMenu("org.kde.StatusNotifierItem-1-1")
            Zenith.Services.TraySecondaryActivate("org.kde.StatusNotifierItem-1-1")
            Zenith.Services.TrayScroll("org.kde.StatusNotifierItem-1-1", 1, "vertical")

            -- Test Idle state service & signals
            local idle_state = Zenith.Services.Idle()
            assert(type(idle_state) == "table", "Idle must return table")
            assert(type(idle_state.is_idle) == "boolean", "Idle.is_idle must be boolean")
            assert(Zenith.Services.IsIdle() == false, "Initial IsIdle must be false")

            Zenith.Services.SetIdle(true)
            assert(Zenith.Services.IsIdle() == true, "IsIdle should be true after SetIdle(true)")
            assert(Zenith.Signals.is_idle() == true, "Signals.is_idle should be true")

            Zenith.Services.SetIdle(false)
            assert(Zenith.Services.IsIdle() == false, "IsIdle should be false after SetIdle(false)")
            assert(Zenith.Signals.is_idle() == false, "Signals.is_idle should be false")

            return Zenith.Box({ children = {} })
        "#;
        let node = runtime.eval_ui(script);
        assert!(node.is_ok(), "Wave 3.3 bindings test failed: {:?}", node.err());

        // Test trigger_click for tray, brightness, idle
        assert!(runtime.trigger_click("tray:activate:test").is_ok());
        assert!(runtime.trigger_click("tray:context:test").is_ok());
        assert!(runtime.trigger_click("tray:secondary:test").is_ok());
        assert!(runtime.trigger_click("tray:scroll:test:2").is_ok());
        assert!(runtime.trigger_click("brightness:set:80").is_ok());
        assert!(runtime.trigger_click("brightness:step:5").is_ok());
        assert!(runtime.trigger_click("idle:set:true").is_ok());
        assert!(runtime.trigger_click("idle:toggle").is_ok());
        assert!(!runtime.is_idle());
    }

    #[test]
    fn test_secure_password_and_lockout() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");

        // Verify initial state
        assert_eq!(runtime.lock_password_len(), 0);
        assert!(!runtime.is_locked_out());
        assert_eq!(runtime.remaining_lockout_secs(), 0);

        // Test pushing password characters
        runtime.push_lock_password("s");
        runtime.push_lock_password("e");
        runtime.push_lock_password("c");
        runtime.push_lock_password("ret");
        assert_eq!(runtime.lock_password_len(), 6);

        // Test pop
        runtime.pop_lock_password();
        assert_eq!(runtime.lock_password_len(), 5);

        // Test take_password scrubs buffer immediately
        let pwd = runtime.take_lock_password();
        assert_eq!(pwd, "secre");
        assert_eq!(runtime.lock_password_len(), 0);

        // Test lockout exponential progression
        assert_eq!(runtime.record_lock_failure(), 0); // 1st failure
        assert!(!runtime.is_locked_out());
        assert_eq!(runtime.record_lock_failure(), 0); // 2nd failure
        assert!(!runtime.is_locked_out());

        let delay1 = runtime.record_lock_failure(); // 3rd failure triggers lockout
        assert!(delay1 > 0);
        assert!(runtime.is_locked_out());
        assert!(runtime.remaining_lockout_secs() > 0);

        // Verify push_lock_password is fully blocked during lockout
        runtime.push_lock_password("cannot_enter");
        assert_eq!(runtime.lock_password_len(), 0);

        // Test success resets lockout
        runtime.record_lock_success();
        assert!(!runtime.is_locked_out());
        assert_eq!(runtime.remaining_lockout_secs(), 0);
    }

    #[test]
    fn test_clear_tree_preserves_reactive_bindings() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let script = r#"
            local count, setCount = Zenith.signal(100)
            _G.set_bar_count = setCount
            return Zenith.Box({
                children = {
                    Zenith.Text({ text = count }),
                }
            })
        "#;

        let node = runtime.mount_tree("bar", script).expect("mount_tree failed");
        match &node {
            UiNode::Box { children, .. } => {
                assert_eq!(children.len(), 1);
                match &children[0] {
                    UiNode::Text { text, .. } => assert_eq!(&**text, "100"),
                    _ => panic!("Expected text node"),
                }
            }
            _ => panic!("Expected box root"),
        }

        // Clean tree initially
        runtime.mark_tree_clean("bar");
        assert!(!runtime.is_tree_dirty("bar"));

        // Trigger setter from Lua
        let set_fn: LuaFunction = runtime.lua.globals().get("set_bar_count").expect("setter not found");
        set_fn.call::<()>(200).expect("failed to call setter");

        // Reactive graph must mark tree dirty
        assert!(runtime.is_tree_dirty("bar"), "Tree must be dirty after signal mutation");
        let updated = runtime.get_tree("bar").expect("tree missing");
        match &updated {
            UiNode::Box { children, .. } => match &children[0] {
                UiNode::Text { text, .. } => assert_eq!(&**text, "200"),
                _ => panic!("Expected text node"),
            },
            _ => panic!("Expected box root"),
        }

        // Test mark_tree_dirty explicitly
        runtime.mark_tree_clean("bar");
        assert!(!runtime.is_tree_dirty("bar"));
        runtime.mark_tree_dirty("bar");
        assert!(runtime.is_tree_dirty("bar"));
    }

    #[test]
    fn test_clear_module_cache_clears_cached_theme() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let tbl = runtime.lua.create_table().unwrap();
        tbl.set("primary", "#123456").unwrap();
        runtime.lua.globals().set("__zenith_cached_theme", tbl).unwrap();

        let before: LuaValue = runtime.lua.globals().get("__zenith_cached_theme").unwrap();
        assert!(matches!(before, LuaValue::Table(_)));

        runtime.clear_module_cache();

        let after: LuaValue = runtime.lua.globals().get("__zenith_cached_theme").unwrap();
        assert!(matches!(after, LuaValue::Nil));
    }

    #[test]
    fn test_trigger_click_middle_click() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let clicked = Arc::new(AtomicBool::new(false));
        let clicked_clone = clicked.clone();

        let callbacks = runtime.lua.create_table().unwrap();
        let cb = runtime.lua.create_function_mut(move |_, ()| {
            clicked_clone.store(true, Ordering::SeqCst);
            Ok(())
        }).unwrap();
        callbacks.set("middle_click_btn", cb).unwrap();
        runtime.lua.globals().set("__zenith_callbacks", callbacks).unwrap();

        assert!(runtime.trigger_click("middle_click_btn").is_ok());
        assert!(clicked.load(Ordering::SeqCst), "Middle click callback must be executed");
    }

    #[test]
    fn test_keyboard_layout_short_code() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let zenith: LuaTable = runtime.lua.globals().get("Zenith").expect("Zenith global missing");
        let signals: LuaTable = zenith.get("Signals").expect("Signals missing");
        let kb_fn: LuaFunction = signals.get("KeyboardLayout").expect("KeyboardLayout missing");
        let layout: String = kb_fn.call(()).expect("KeyboardLayout call failed");
        assert_eq!(layout.len(), 2);
        assert!(layout.chars().all(|c| c.is_ascii_uppercase()));
    }

    #[test]
    fn test_system_signals_inplace_update() {
        let runtime = LuauRuntime::new().expect("Failed to create runtime");
        let script = r#"
            return Zenith.Box({
                children = {
                    Zenith.Text({
                        text = Zenith.Signals.Time
                    })
                }
            })
        "#;
        runtime.mount_tree("bar_test", script).expect("Failed to mount tree");
        let initial_text = runtime.reactive.with_tree("bar_test", |node| {
            if let zenith_layout::UiNode::Box { children, .. } = node {
                if let Some(zenith_layout::UiNode::Text { text, .. }) = children.first() {
                    return Some(text.to_string());
                }
            }
            None
        }).flatten().expect("Must have initial text");
        assert!(!initial_text.is_empty());

        // Mark tree clean as if a frame had just been drawn
        runtime.reactive.mark_tree_clean("bar_test");
        assert!(!runtime.reactive.is_tree_dirty("bar_test"));

        // Update signals in-place
        runtime.update_system_signals();

        let updated_text = runtime.reactive.with_tree("bar_test", |node| {
            if let zenith_layout::UiNode::Box { children, .. } = node {
                if let Some(zenith_layout::UiNode::Text { text, .. }) = children.first() {
                    return Some(text.to_string());
                }
            }
            None
        }).flatten().expect("Must have updated text");
        assert!(!updated_text.is_empty());
        // Verify tree was marked dirty for renderer without re-evaluating Luau scripts
        assert!(runtime.reactive.is_tree_dirty("bar_test"));
    }

    #[test]
    fn test_signals_persisted_across_clear_tree_reloads() {
        let runtime = LuauRuntime::new().expect("Failed to initialize runtime");
        let script = r#"
            return Zenith.Box({
                children = {
                    Zenith.Text({ text = Zenith.Signals.Date }),
                    Zenith.Text({ text = Zenith.Signals.Keyboard }),
                    Zenith.Text({ text = Zenith.Signals.Cpu }),
                    Zenith.Text({ text = Zenith.Signals.Memory }),
                }
            })
        "#;

        // 1. First mount
        let node1 = runtime.mount_tree("bar_reload_test", script).expect("mount 1");
        if let zenith_layout::UiNode::Box { children, .. } = node1 {
            assert_eq!(children.len(), 4);
            for (i, child) in children.iter().enumerate() {
                if let zenith_layout::UiNode::Text { text, .. } = child {
                    assert!(!text.is_empty(), "Signal child {} must not be empty on first mount", i);
                } else {
                    panic!("Expected Text node at {}", i);
                }
            }
        }

        // 2. Clear tree (as done during hot-reload / StateChanged)
        runtime.reactive.clear_tree("bar_reload_test");

        // 3. Remount without calling update_system_signals
        let node2 = runtime.mount_tree("bar_reload_test", script).expect("mount 2");
        if let zenith_layout::UiNode::Box { children, .. } = node2 {
            assert_eq!(children.len(), 4);
            for (i, child) in children.iter().enumerate() {
                if let zenith_layout::UiNode::Text { text, .. } = child {
                    assert!(!text.is_empty(), "Signal child {} must NOT be erased or empty on remount", i);
                } else {
                    panic!("Expected Text node at {}", i);
                }
            }
        }
    }

    #[test]
    fn test_update_system_signals_second_precision_truncation() {
        let runtime = LuauRuntime::new().expect("Failed to initialize runtime");
        let script = r#"
            return Zenith.Box({
                children = {
                    Zenith.Text({
                        text = Zenith.Signals.Time
                    })
                }
            })
        "#;
        runtime.mount_tree("time_tree", script).expect("Failed to mount tree");

        // By default secondPrecision is false -> truncated to HH:MM (5 chars)
        let _ = runtime.storage.set("secondPrecision", serde_json::Value::Bool(false));
        runtime.update_system_signals();
        let time_str = runtime.reactive.with_tree("time_tree", |node| {
            if let zenith_layout::UiNode::Box { children, .. } = node {
                if let Some(zenith_layout::UiNode::Text { text, .. }) = children.first() {
                    return Some(text.to_string());
                }
            }
            None
        }).flatten().expect("Must have time text");
        assert_eq!(time_str.len(), 5, "Time should be HH:MM (5 chars) when secondPrecision is false");
        assert!(time_str.contains(':'));

        // When secondPrecision is true -> full HH:MM:SS (8 chars)
        let _ = runtime.storage.set("secondPrecision", serde_json::Value::Bool(true));
        runtime.update_system_signals();
        let time_str_full = runtime.reactive.with_tree("time_tree", |node| {
            if let zenith_layout::UiNode::Box { children, .. } = node {
                if let Some(zenith_layout::UiNode::Text { text, .. }) = children.first() {
                    return Some(text.to_string());
                }
            }
            None
        }).flatten().expect("Must have time text");
        assert_eq!(time_str_full.len(), 8, "Time should be HH:MM:SS (8 chars) when secondPrecision is true");
    }

    #[test]
    fn test_settings_reset_defaults_reloads_config() {
        let runtime = LuauRuntime::new().expect("Failed to initialize runtime");
        let _ = runtime.storage.set("customTestKey", serde_json::Value::String("customVal".to_string()));
        assert_eq!(runtime.storage.get("customTestKey"), Some(serde_json::Value::String("customVal".to_string())));

        let _ = runtime.trigger_click("settings:reset_defaults");
        assert_eq!(runtime.storage.get("customTestKey"), None);
    }





#[test]
fn test_all_concave_bar_presets_eval() {
    let runtime = LuauRuntime::new().expect("Failed to create runtime");
    let manifest_dir = std::env::var("CARGO_MANIFEST_DIR").unwrap_or_else(|_| ".".to_string());
    let repo_root = std::path::Path::new(&manifest_dir).parent().unwrap().parent().unwrap();
    let bar_path = repo_root.join("config/zenith/bar.luau");
    let script_bar = std::fs::read_to_string(&bar_path).expect("Read bar.luau");
    
    // 1. split_notches
    runtime.storage.set("bar.format_preset", serde_json::json!("split_notches")).unwrap();
    let ui_notches = runtime.eval_ui(&script_bar).expect("Eval split_notches");
    match ui_notches {
        UiNode::Box { children, .. } => assert!(!children.is_empty()),
        _ => panic!("Expected Box"),
    }

    // 2. bezel_concave
    runtime.storage.set("bar.format_preset", serde_json::json!("bezel_concave")).unwrap();
    let ui_bezel = runtime.eval_ui(&script_bar).expect("Eval bezel_concave");
    match ui_bezel {
        UiNode::Box { children, .. } => assert!(!children.is_empty()),
        _ => panic!("Expected Box"),
    }

    // 3. bezel_rails
    runtime.storage.set("bar.format_preset", serde_json::json!("bezel_rails")).unwrap();
    let ui_rails = runtime.eval_ui(&script_bar).expect("Eval bezel_rails");
    match ui_rails {
        UiNode::Box { children, .. } => assert!(!children.is_empty()),
        _ => panic!("Expected Box"),
    }

    // 4. ScreenFrame overlay
    let frame_path = repo_root.join("config/zenith/overlays/ScreenFrame.luau");
    let frame_content = std::fs::read_to_string(&frame_path).expect("Read ScreenFrame");
    let script_frame = format!("local fn = (function()\n{}\nend)(); return fn()", frame_content);
    let ui_frame = runtime.eval_ui(&script_frame).expect("Eval ScreenFrame");
    assert!(ui_frame.window_meta().is_some());
}

    #[test]
    fn test_launcher_overlay_and_settings_page_eval() {
        let runtime = LuauRuntime::new().expect("Failed to create LuauRuntime");
        
        // 1. Evaluate Launcher overlay
        let launcher_code = std::fs::read_to_string("config/zenith/overlays/Launcher.luau")
            .or_else(|_| std::fs::read_to_string("../../config/zenith/overlays/Launcher.luau"))
            .expect("Could not read Launcher.luau");
        let res_launcher = runtime.eval_ui(&launcher_code);
        assert!(res_launcher.is_ok(), "Evaluating Launcher.luau failed: {:?}", res_launcher.err());

        // 2. Evaluate Settings Launcher page
        let script = r#"
            local LauncherPage = Zenith.import("settings/pages/launcher")
            local page = LauncherPage()
            assert(page ~= nil, "LauncherPage returned nil")
            return page
        "#;
        let res_page = runtime.eval_ui(script);
        assert!(res_page.is_ok(), "Evaluating launcher settings page failed: {:?}", res_page.err());

        // 3. Evaluate Settings with launcher category active
        let _ = runtime.storage.set("settings.active_category", serde_json::json!("launcher"));
        let settings_code = std::fs::read_to_string("config/zenith/overlays/Settings.luau")
            .or_else(|_| std::fs::read_to_string("../../config/zenith/overlays/Settings.luau"))
            .expect("Could not read Settings.luau");
        let res_settings = runtime.eval_ui(&settings_code);
        assert!(res_settings.is_ok(), "Evaluating Settings with launcher active failed: {:?}", res_settings.err());
    }

