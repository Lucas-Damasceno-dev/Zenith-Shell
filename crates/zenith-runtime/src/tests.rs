use super::*;

    #[test]
    fn test_strings_shell_quote_is_posix_safe() {
        let runtime = LuauRuntime::new_isolated().expect("runtime");
        let q: String = runtime
            .lua
            .load(r#"return Zenith.import("core/strings").shell_quote("echo 'a b'; rm -rf ~")"#)
            .eval()
            .expect("shell_quote");
        assert_eq!(q, r#"'echo '\''a b'\''; rm -rf ~'"#);
        // O próprio sh devolve o texto original intacto
        let out = std::process::Command::new("sh").arg("-c").arg(format!("printf %s {}", q)).output().expect("sh");
        assert_eq!(String::from_utf8_lossy(&out.stdout), "echo 'a b'; rm -rf ~");
    }

    #[test]
    fn test_data_actions_inert_when_isolated() {
        let runtime = LuauRuntime::new_isolated().expect("runtime");
        assert!(!runtime.spawn_enabled);
        // Não lança wl-copy/xdg-open no desktop de quem roda a suíte, e não falha
        assert!(runtime.trigger_click("copy:x;touch /tmp/zenith-pwned").is_ok());
        assert!(runtime.trigger_click("open:https://example.org").is_ok());
        assert!(!std::path::Path::new("/tmp/zenith-pwned").exists());
    }

    #[test]
    fn test_native_service_actions_registered_and_inert_when_isolated() {
        let runtime = LuauRuntime::new_isolated().expect("runtime");
        // Toda ação nativa existe (PascalCase + snake_case) e, isolada, devolve Promise sem tocar BlueZ/NM/PipeWire
        let script = r#"
            local S = Zenith.Services
            for _, n in ipairs({ "AudioSource", "audio_source", "AudioStreams", "audio_streams",
                                 "SetSourceVolume", "toggle_source_mute", "SetStreamVolume", "ToggleStreamMute",
                                 "BluetoothScan", "bluetooth_pair", "BluetoothRemove", "WifiDisconnect",
                                 "wifi_forget", "WifiRescan", "ConnectHiddenWifi", "MediaSeek" }) do
                assert(type(S[n]) == "function", "faltando: " .. n)
            end
            for _, n in ipairs({ "BluetoothScan", "BluetoothPair", "BluetoothRemove", "WifiDisconnect",
                                 "WifiForget", "WifiRescan" }) do
                local p = S[n]("AA:BB:CC:DD:EE:FF")
                assert(type(p) == "table" and type(p.andThen) == "function", n .. " deve devolver Promise")
            end
            local src = S.AudioSource()
            assert(type(src.volume) == "number" and type(src.muted) == "boolean")
            assert(type(S.AudioStreams()) == "table")
            return true
        "#;
        let ok: bool = runtime.lua.load(script).eval().expect("ações nativas");
        assert!(ok);
    }

    #[test]
    fn test_workspaces_and_active_window_luau() {
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
        let script = r#"
            local ws = Zenith.Services.Workspaces()
            local win = Zenith.Services.ActiveWindow()
            assert(ws.active ~= nil, "ws.active should not be nil")
            assert(type(ws.workspaces) == "table", "ws.workspaces should be a table")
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
        runtime.set_execution_budget(std::time::Duration::from_secs(5));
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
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
                                accent_color = "\x23c4c0ff00", -- \x23 = '#' (raw string Rust)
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
                            UiNode::TextInput { id, text, active, accent_color, .. } => {
                                assert_eq!(id.as_deref(), Some("main_input"));
                                assert_eq!(text, "Search...");
                                assert!(active);
                                // Destaque do tema com alfa 0: anel oculto, seleção no tom #c4c0ff
                                let accent = accent_color.expect("accent_color lido do Luau");
                                assert_eq!((accent.r, accent.g, accent.b, accent.a), (0xc4, 0xc0, 0xff, 0));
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
        let expr_res = runtime.eval_code("10 + 32").expect("eval expression failed");
        assert!(expr_res.contains("42"));

        let storage_res = runtime.eval_code("Zenith.Storage.set('repl_test', 99)").expect("eval statement failed");
        assert!(storage_res.contains("nil"));

        let get_res = runtime.eval_code("Zenith.Storage.get('repl_test', 0)").expect("eval get failed");
        assert!(get_res.contains("99"));
    }

    #[test]
    fn test_editor_engine_runtime_integration() {
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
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
    fn test_infinite_loop_is_interrupted_by_execution_budget() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        runtime.set_execution_budget(std::time::Duration::from_millis(50));
        let start = std::time::Instant::now();
        let err = runtime.eval_ui("while true do end").unwrap_err();
        assert!(err.to_string().contains("orçamento"), "{}", err);
        // pcall dentro do script não consegue engolir a interrupção e seguir em loop
        let err = runtime
            .eval_ui("for _ = 1, 3 do pcall(function() while true do end end) end while true do end")
            .unwrap_err();
        assert!(err.to_string().contains("orçamento"), "{}", err);
        assert!(start.elapsed() < std::time::Duration::from_secs(5));
        // A VM continua utilizável depois da interrupção
        assert!(runtime.eval_ui("return Zenith.Box({})").is_ok());
        assert!(runtime.trigger_click("cmd:true").is_ok());
    }

    #[test]
    fn test_memory_limit_contains_runaway_allocation() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        runtime.set_execution_budget(std::time::Duration::from_secs(30));
        let start = std::time::Instant::now();
        let res = runtime.eval_code(
            "local t = {} for i = 1, 100000 do t[i] = string.rep('x', 1024 * 1024) .. i end return #t",
        );
        let err = res.expect_err("alocação descontrolada deveria falhar");
        assert!(err.to_string().contains("memory"), "esperado erro de memória: {}", err);
        assert!(start.elapsed() < std::time::Duration::from_secs(10), "limite de memória não atuou");
        assert_eq!(runtime.eval_code("return 1 + 1").unwrap(), "2");
    }

    #[test]
    fn test_trigger_click_sanitized_spawner() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        assert!(runtime.trigger_click("cmd:true").is_ok());
        assert!(runtime.trigger_click("true").is_ok());
    }

    #[test]
    fn test_storage_mutation_notifies_luau_hook() {
        let runtime = LuauRuntime::new_isolated().unwrap();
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
        let runtime = LuauRuntime::new_isolated().unwrap();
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");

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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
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
    fn test_theme_variant_cache_is_per_variant() {
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
        let same: bool = runtime
            .lua
            .load(r#"local a = Zenith.Theme("dark") local b = Zenith.Theme("dark") return rawequal(a, b) and type(a.background) == "string""#)
            .eval()
            .unwrap();
        assert!(same, "mesma variante reaproveita a tabela em cache");
        let _: LuaValue = runtime.lua.load(r#"return Zenith.Theme("light")"#).eval().unwrap();
        let dark: LuaValue = runtime.lua.globals().get("__zenith_cached_theme_dark").unwrap();
        let light: LuaValue = runtime.lua.globals().get("__zenith_cached_theme_light").unwrap();
        assert!(matches!(dark, LuaValue::Table(_)) && matches!(light, LuaValue::Table(_)));
        // Variante inválida = sem argumento (cache histórico)
        let _: LuaValue = runtime.lua.load(r#"return Zenith.Theme("sepia")"#).eval().unwrap();
        let historic: LuaValue = runtime.lua.globals().get("__zenith_cached_theme").unwrap();
        assert!(matches!(historic, LuaValue::Table(_)));

        runtime.clear_module_cache();
        for key in ["__zenith_cached_theme", "__zenith_cached_theme_dark", "__zenith_cached_theme_light"] {
            let v: LuaValue = runtime.lua.globals().get(key).unwrap();
            assert!(matches!(v, LuaValue::Nil), "{} deve ser limpo no hot-reload", key);
        }
    }

    #[test]
    fn test_trigger_click_middle_click() {
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
        let zenith: LuaTable = runtime.lua.globals().get("Zenith").expect("Zenith global missing");
        let signals: LuaTable = zenith.get("Signals").expect("Signals missing");
        let kb_fn: LuaFunction = signals.get("KeyboardLayout").expect("KeyboardLayout missing");
        let layout: String = kb_fn.call(()).expect("KeyboardLayout call failed");
        assert_eq!(layout.len(), 2);
        assert!(layout.chars().all(|c| c.is_ascii_uppercase()));
    }

    #[test]
    fn test_system_signals_inplace_update() {
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to initialize runtime");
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
    fn test_clear_tree_zero_leak_preserving_global_signals() {
        let runtime = LuauRuntime::new_isolated().expect("Failed to initialize runtime");
        let popup_script = r#"
            local local_sig, set_local = Zenith.signal(1)
            set_local(2)
            Zenith.effect(function()
                local _ = local_sig()
                local _t = Zenith.Signals.Time()
            end)
            return Zenith.Box({
                on_click = function() set_local(3) end,
                children = {
                    Zenith.Text({ text = local_sig }),
                    Zenith.Text({ text = Zenith.Signals.Time }),
                }
            })
        "#;

        let baseline = runtime.reactive.stats();
        for _ in 0..100 {
            let _ = runtime.mount_tree("popup_ephemeral", popup_script).expect("mount popup");
            runtime.unmount_tree("popup_ephemeral");
        }
        let after = runtime.reactive.stats();

        assert_eq!(after.0, baseline.0, "node_bindings leaked empty/stale entries across clear_tree");
        assert_eq!(after.1, baseline.1, "subscribers leaked empty/stale entries across clear_tree");
        assert_eq!(after.2, baseline.2, "effects leaked across clear_tree");
        assert_eq!(after.3, baseline.3, "mounted_trees leaked across clear_tree");
        assert_eq!(after.4, baseline.4, "tree-local signal_values leaked across clear_tree");

        let global_time = runtime.eval_code("return Zenith.Signals.Time()").expect("global signal alive");
        assert!(!global_time.is_empty(), "Global Zenith.Signals.Time must remain intact after clear_tree");
    }

    #[test]
    fn test_update_system_signals_second_precision_truncation() {
        let runtime = LuauRuntime::new_isolated().expect("Failed to initialize runtime");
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to initialize runtime");
        let _ = runtime.storage.set("customTestKey", serde_json::Value::String("customVal".to_string()));
        assert_eq!(runtime.storage.get("customTestKey"), Some(serde_json::Value::String("customVal".to_string())));

        let _ = runtime.trigger_click("settings:reset_defaults");
        assert_eq!(runtime.storage.get("customTestKey"), None);
    }





#[test]
fn test_all_concave_bar_presets_eval() {
    let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
    let repo_root = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).parent().unwrap().parent().unwrap();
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
        let runtime = LuauRuntime::new_isolated().expect("Failed to create LuauRuntime");
        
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
        let _ = runtime.storage.set("ui.settings.category", serde_json::json!("launcher"));
        let settings_code = std::fs::read_to_string("config/zenith/overlays/Settings.luau")
            .or_else(|_| std::fs::read_to_string("../../config/zenith/overlays/Settings.luau"))
            .expect("Could not read Settings.luau");
        let res_settings = runtime.eval_ui(&settings_code);
        assert!(res_settings.is_ok(), "Evaluating Settings with launcher active failed: {:?}", res_settings.err());
    }


    #[test]
    fn test_luau_store_syncs_all_cached_ancestors() {
        let runtime = LuauRuntime::new_isolated().expect("Failed to create runtime");
        let ok: bool = runtime
            .lua
            .load(
                r#"
                local Store = Zenith.import("core/store")
                Store.get("bar.geometry", {})
                Store.get("bar", {})
                Store.set("bar.geometry.height", 77)
                return Store.get("bar.geometry", {}).height == 77
                    and Store.get("bar", {}).geometry.height == 77
            "#,
            )
            .eval()
            .expect("store script failed");
        assert!(ok, "cache intermediário 'bar.geometry' ficou stale");
    }

    // ── Widgets da barra (registro bar/widgets) ─────────────────────────────────────────────
    // Serviços do engine são substituídos por mocks no Luau: testes determinísticos em qualquer máquina.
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

    fn collect_texts(node: &UiNode, out: &mut Vec<String>) {
        match node {
            UiNode::Text { text, .. } => out.push(text.to_string()),
            UiNode::Box { children, .. } | UiNode::Window { children, .. } => children.iter().for_each(|c| collect_texts(c, out)),
            _ => {}
        }
    }

    fn eval_widget(runtime: &LuauRuntime, setup: &str, module: &str) -> UiNode {
        let script = format!("{}\n{}\nreturn Zenith.import(\"{}\")({{}})", WIDGET_MOCKS, setup, module);
        runtime.eval_ui(&script).unwrap_or_else(|e| panic!("{} falhou: {:?}", module, e))
    }

    fn texts_of(node: &UiNode) -> Vec<String> {
        let mut out = Vec::new();
        collect_texts(node, &mut out);
        out
    }

    fn collect_svgs(node: &UiNode, out: &mut Vec<String>) {
        match node {
            UiNode::Image { src, .. } if src.trim_start().starts_with("<svg") => {
                out.push(src.to_string());
            }
            UiNode::Box { children, .. } => {
                for c in children {
                    collect_svgs(c, out);
                }
            }
            _ => {}
        }
    }

    fn svgs_of(node: &UiNode) -> Vec<String> {
        let mut out = Vec::new();
        collect_svgs(node, &mut out);
        out
    }

    fn box_children_len(node: &UiNode) -> usize {
        match node {
            UiNode::Box { children, .. } => children.len(),
            _ => panic!("esperado Box"),
        }
    }

    #[test]
    fn test_widget_workspaces_fixed_dynamic_and_scroll() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let fixed = eval_widget(&runtime, r#"Store.set("bar.workspaces.enabled", true) Store.set("bar.workspaces.count_mode", "fixed") Store.set("bar.workspaces.fixed_count", 5) Store.set("bar.workspaces.style", "numbers")"#, "bar/workspaces");
        assert_eq!(texts_of(&fixed), vec!["1", "2", "3", "4", "5"]);
        match &fixed {
            UiNode::Box { on_scroll_up, on_scroll_down, .. } => assert!(on_scroll_up.is_some() && on_scroll_down.is_some()),
            _ => panic!("esperado Box"),
        }

        // Dinâmico: só existentes, sem workspace especial (id negativo)
        let dynamic = eval_widget(&runtime, r#"Store.set("bar.workspaces.count_mode", "dynamic")"#, "bar/workspaces");
        assert_eq!(texts_of(&dynamic), vec!["1", "2", "4"]);

        let off = eval_widget(&runtime, r#"Store.set("bar.workspaces.scroll_switch", false)"#, "bar/workspaces");
        match &off {
            UiNode::Box { on_scroll_up, .. } => assert!(on_scroll_up.is_none()),
            _ => panic!("esperado Box"),
        }

        // Em modo pills/dots: apenas workspace_dot_* tem animate = true (nunca workspace_btn_*)
        let anim_check: String = runtime.lua.load(format!(r#"{}{}
            Store.set("bar.workspaces.enabled", true)
            Store.set("bar.workspaces.style", "pills")
            Store.set("bar.workspaces.count_mode", "dynamic")
            local w = Zenith.import("bar/workspaces")({{}})
            local btn = find_id(w, "workspace_btn_1")
            local dot = find_id(w, "workspace_dot_1")
            return tostring(btn ~= nil and btn.animate == nil) .. "," .. tostring(dot ~= nil and dot.animate == true)
        "#, WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        assert_eq!(anim_check, "true,true");

        // Settings/Workspaces: C.preview com overflow="hidden", ações diretas popup:toggle:*, e core/actions com WorkspaceSwitcher
        let settings_ws: String = runtime.lua.load(format!(r#"{}{}
            local page = Zenith.import("settings/pages/workspaces")()
            local preview = find_id(page, "workspaces_showcase_banner")
            local open_live = find_id(page, "preview_workspace_switcher_open_live")
            local open_sw = find_id(page, "btn_ws_open_switcher")
            local open_ex = find_id(page, "btn_ws_open_expose")
            local Actions = Zenith.import("core/actions")
            local has_sw = Actions.get("popup:toggle:WorkspaceSwitcher") ~= nil
            return table.concat({{
                tostring(preview ~= nil and preview.overflow == "hidden"),
                tostring(open_live and open_live.on_click),
                tostring(open_sw and open_sw.on_click),
                tostring(open_ex and open_ex.on_click),
                tostring(has_sw),
            }}, "|")
        "#, WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        assert_eq!(settings_ws, "true|popup:toggle:WorkspaceSwitcher|popup:toggle:WorkspaceSwitcher|popup:toggle:Expose|true");
    }

    #[test]
    fn test_widget_workspaces_polish_and_switcher() {
        let runtime = LuauRuntime::new_isolated().unwrap();

        // 1. Estilos roman e icons (+ override bar.workspaces.icons e fallback >10)
        let roman = eval_widget(
            &runtime,
            r#"Store.set("bar.workspaces.enabled", true)
               Store.set("bar.workspaces.count_mode", "dynamic")
               Store.set("bar.workspaces.style", "roman")
               Zenith.Services.Workspaces = function() return { active = 2, workspaces = {
                   { id = 1, name = "1", windows = 2, urgent = false },
                   { id = 2, name = "2", windows = 1, urgent = false },
                   { id = 4, name = "4", windows = 0, urgent = false },
                   { id = 11, name = "11", windows = 1, urgent = false },
                   { id = -98, name = "special:scratch", windows = 1, urgent = false },
               } } end"#,
            "bar/workspaces",
        );
        assert_eq!(texts_of(&roman), vec!["I", "II", "IV", "11"]);

        let icons_default = eval_widget(
            &runtime,
            r#"Store.set("bar.workspaces.enabled", true)
               Store.set("bar.workspaces.count_mode", "dynamic")
               Store.set("bar.workspaces.style", "icons")"#,
            "bar/workspaces",
        );
        let default_icon_texts = texts_of(&icons_default);
        assert_eq!(default_icon_texts.len(), 3);
        assert!(default_icon_texts.iter().all(|t| !t.is_empty()), "icons padrão não podem ser vazios");

        let icons_custom = eval_widget(
            &runtime,
            r#"Store.set("bar.workspaces.enabled", true)
               Store.set("bar.workspaces.count_mode", "dynamic")
               Store.set("bar.workspaces.style", "icons")
               Store.set("bar.workspaces.icons", { ["1"] = "TERM", ["2"] = "WEB" })"#,
            "bar/workspaces",
        );
        let custom_texts = texts_of(&icons_custom);
        assert_eq!(custom_texts[0], "TERM");
        assert_eq!(custom_texts[1], "WEB");

        // 2. hide_empty no modo dynamic: oculta vazios inativos, mantém ativo mesmo com 0 janelas
        let hide_empty = eval_widget(
            &runtime,
            r#"Store.set("bar.workspaces.enabled", true)
               Store.set("bar.workspaces.count_mode", "dynamic")
               Store.set("bar.workspaces.style", "numbers")
               Store.set("bar.workspaces.hide_empty", true)"#,
            "bar/workspaces",
        );
        assert_eq!(texts_of(&hide_empty), vec!["1", "2"]);

        let hide_empty_active = eval_widget(
            &runtime,
            r#"Store.set("bar.workspaces.enabled", true)
               Store.set("bar.workspaces.count_mode", "dynamic")
               Store.set("bar.workspaces.style", "numbers")
               Store.set("bar.workspaces.hide_empty", true)
               Zenith.Services.Workspaces = function() return { active = 4, workspaces = {
                   { id = 1, name = "1", windows = 2, urgent = false },
                   { id = 4, name = "4", windows = 0, urgent = false },
               } } end"#,
            "bar/workspaces",
        );
        assert_eq!(texts_of(&hide_empty_active), vec!["1", "4"]);

        // 3. show_window_count = true renderiza contagem apenas em workspaces ocupados
        let with_counts = eval_widget(
            &runtime,
            r#"Store.set("bar.workspaces.enabled", true)
               Store.set("bar.workspaces.count_mode", "dynamic")
               Store.set("bar.workspaces.style", "roman")
               Store.set("bar.workspaces.hide_empty", false)
               Store.set("bar.workspaces.show_window_count", true)"#,
            "bar/workspaces",
        );
        assert_eq!(texts_of(&with_counts), vec!["I", "2", "II", "1", "IV"]);

        // 4. Clique do meio padrão e scroll inteligente (fixed/scroll_empty -> r-1/r+1; dynamic -> e-1/e+1)
        match &with_counts {
            UiNode::Box { on_middle_click, .. } => {
                assert_eq!(on_middle_click.as_deref(), Some("popup:toggle:WorkspaceSwitcher"));
            }
            _ => panic!("esperado Box"),
        }
        let scroll_targets: String = runtime
            .lua
            .load(format!(
                r#"{}
                local dispatches = {{}}
                Zenith.dispatch = function(cmd, arg) table.insert(dispatches, cmd .. ":" .. tostring(arg)) end
                Store.set("bar.workspaces.enabled", true)
                Store.set("bar.workspaces.scroll_switch", true)
                Store.set("bar.workspaces.count_mode", "dynamic")
                Store.set("bar.workspaces.scroll_empty", false)
                local w_dyn = Zenith.import("bar/workspaces")({{}})
                w_dyn.on_scroll_up()
                w_dyn.on_scroll_down()
                Store.set("bar.workspaces.scroll_empty", true)
                local w_dyn_empty = Zenith.import("bar/workspaces")({{}})
                w_dyn_empty.on_scroll_up()
                w_dyn_empty.on_scroll_down()
                Store.set("bar.workspaces.count_mode", "fixed")
                Store.set("bar.workspaces.scroll_empty", false)
                local w_fix = Zenith.import("bar/workspaces")({{}})
                w_fix.on_scroll_up()
                w_fix.on_scroll_down()
                return table.concat(dispatches, "|")
            "#,
                WIDGET_MOCKS
            ))
            .eval()
            .unwrap();
        assert_eq!(
            scroll_targets,
            "workspace:e-1|workspace:e+1|workspace:r-1|workspace:r+1|workspace:r-1|workspace:r+1"
        );

        // 5. C.preview(id, widget_id, subtitle?) e página settings/pages/workspaces
        let settings_check: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                local C = Zenith.import("settings/components")
                local p_custom = C.preview("p_sub", "workspaces", "Custom")
                local p_plain = C.preview("p_plain", "workspaces")
                Store.set("bar.workspaces.count_mode", "dynamic")
                local dyn_page = Zenith.import("settings/pages/workspaces")()
                local dyn_title = find_id(dyn_page, "workspaces_showcase_banner_title")
                local has_hide = find_id(dyn_page, "toggle_ws_hide_empty") ~= nil
                local has_count = find_id(dyn_page, "toggle_ws_show_window_count") ~= nil
                local has_scroll = find_id(dyn_page, "toggle_ws_scroll_empty") ~= nil
                local has_roman = find_id(dyn_page, "chip_ws_style_roman") ~= nil
                local has_icons = find_id(dyn_page, "chip_ws_style_icons") ~= nil
                Store.set("bar.workspaces.count_mode", "fixed")
                Store.set("bar.workspaces.fixed_count", 7)
                local fix_page = Zenith.import("settings/pages/workspaces")()
                local fix_title = find_id(fix_page, "workspaces_showcase_banner_title")
                return table.concat({{
                    p_custom.children[1].text,
                    p_plain.children[1].text,
                    dyn_title.text,
                    fix_title.text,
                    tostring(has_hide),
                    tostring(has_count),
                    tostring(has_scroll),
                    tostring(has_roman),
                    tostring(has_icons),
                }}, "|")
            "#,
                WIDGET_MOCKS, TREE_PROBE
            ))
            .eval()
            .unwrap();
        assert_eq!(
            settings_check,
            "Prévia • Custom|Prévia|Prévia • Dinâmico • 3 ativos|Prévia • Fixo • 7 vagas|true|true|true|true|true"
        );

        // 6. WorkspaceSwitcher: filtra id < 0, ordena por id e aumenta altura com > 6 workspaces
        let switcher_src = std::fs::read_to_string(format!(
            "{}/../../config/zenith/overlays/WorkspaceSwitcher.luau",
            env!("CARGO_MANIFEST_DIR")
        ))
        .unwrap();
        let sw_small = runtime
            .eval_ui(&format!(
                r#"{}
                Zenith.Services.Workspaces = function() return {{ active = 2, workspaces = {{
                    {{ id = 4, name = "4", windows = 0, urgent = false }},
                    {{ id = -98, name = "special:magic", windows = 1, urgent = false }},
                    {{ id = 1, name = "1", windows = 2, urgent = false }},
                    {{ id = 2, name = "2", windows = 1, urgent = false }},
                }} }} end
                {}"#,
                WIDGET_MOCKS, switcher_src
            ))
            .unwrap();
        let small_h = sw_small.window_meta().unwrap().height.unwrap();

        let sw_order: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                Zenith.Services.Workspaces = function() return {{ active = 2, workspaces = {{
                    {{ id = 4, name = "4", windows = 0, urgent = false }},
                    {{ id = -98, name = "special:magic", windows = 1, urgent = false }},
                    {{ id = 1, name = "1", windows = 2, urgent = false }},
                    {{ id = 2, name = "2", windows = 1, urgent = false }},
                }} }} end
                local win = (function() {} end)()
                local card_ids = {{}}
                for _, id in ipairs(ids(win)) do
                    if string.sub(id, 1, 15) == "workspace_card_" then
                        table.insert(card_ids, id)
                    end
                end
                return table.concat(card_ids, ",")
            "#,
                WIDGET_MOCKS, TREE_PROBE, switcher_src
            ))
            .eval()
            .unwrap();
        assert_eq!(sw_order, "workspace_card_1,workspace_card_2,workspace_card_4");

        let sw_many = runtime
            .eval_ui(&format!(
                r#"{}
                Zenith.Services.Workspaces = function() return {{ active = 1, workspaces = {{
                    {{ id = 1, name = "1", windows = 1 }}, {{ id = 2, name = "2", windows = 1 }},
                    {{ id = 3, name = "3", windows = 1 }}, {{ id = 4, name = "4", windows = 1 }},
                    {{ id = 5, name = "5", windows = 1 }}, {{ id = 6, name = "6", windows = 1 }},
                    {{ id = 7, name = "7", windows = 1 }}, {{ id = 8, name = "8", windows = 1 }},
                }} }} end
                {}"#,
                WIDGET_MOCKS, switcher_src
            ))
            .unwrap();
        let many_meta = sw_many.window_meta().unwrap();
        assert!(many_meta.width.unwrap() <= 1060, "largura não deve exceder 1060px");
        assert!(
            many_meta.height.unwrap() > small_h,
            "altura com > 6 workspaces ({}) deve ser maior que <= 6 ({})",
            many_meta.height.unwrap(),
            small_h
        );
    }

    #[test]
    fn test_dock_groups_running_apps_and_toggles_pins() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let src = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/Dock.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        let out: String = runtime.lua.load(format!(r#"{}{}
            Zenith.Services.Clients = function() return {{
                {{ address = "0xa", title = "Terminal", class = "foot", workspace = 1, focused = true }},
                {{ address = "0xb", title = "Doc", class = "org.gnome.Papers", workspace = 1, focused = false }},
                {{ address = "0xc", title = "Doc 2", class = "org.gnome.Papers", workspace = 2, focused = false }},
            }} end
            Store.set("dock.pinned", nil) -- sem override: fixados do config.json
            Store.set("dock.enable_context_menu", false) -- menu desligado: clique direito fixa/desafixa direto
            local dock = (function() {} end)()
            local foot = find_id(dock, "dock_pinned_1")
            local papers = find_id(dock, "dock_running_org.gnome.papers")
            local summary = table.concat({{ foot.on_click, foot.background == "transparent" and "idle" or "focused", papers.tooltip }}, "|")
            -- Clique direito fixa o app aberto; de novo desafixa
            papers.on_right_click()
            local pinned_after = #Store.get("dock.pinned", {{}})
            -- Lista vazia salva pelo usuário = zero fixados (não volta aos padrões)
            Store.set("dock.pinned", {{}})
            local empty = (function() {} end)()
            local none = find_id(empty, "dock_pinned_1") == nil
            -- Menu ligado: clique direito guarda o app alvo e pede ao engine para abrir o DockMenu
            Store.set("dock.enable_context_menu", true)
            local with_menu = (function() {} end)()
            find_id(with_menu, "dock_running_org.gnome.papers").on_right_click()
            local target = Store.get("ephemeral:dock.menu", {{}})
            local pinned_unchanged = #Store.get("dock.pinned", {{}}) == 0
            return summary .. "|" .. tostring(pinned_after) .. "|" .. tostring(none) .. "|" .. tostring(target.class) .. "|" .. tostring(pinned_unchanged)"#, WIDGET_MOCKS, TREE_PROBE, src, src, src)).eval().unwrap();
        assert_eq!(out, "window:toggle_minimize:0xa|focused|Doc • 2 janelas|3|true|org.gnome.Papers|true");
        assert_eq!(runtime.take_requested_actions(), vec!["popup:toggle:DockMenu"]);
    }

    #[test]
    fn test_widgets_rerender_only_when_their_inputs_change() {
        // Reatividade fina: mesmo nó enquanto serviço/Store/saída não mudam; volume novo = nó novo
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}
            local Registry = Zenith.import("bar/widgets")
            for _, def in ipairs(Registry.list) do Store.set("bar." .. def.id .. ".enabled", false) end
            Store.set("bar.volume.enabled", true) Store.set("bar.volume.position", "right") Store.set("bar.volume.slot", 2)
            Store.set("bar.disk.enabled", true) Store.set("bar.disk.position", "right") Store.set("bar.disk.slot", 1)
            local a = Registry.render_at("right", 2, {{}})[1]
            local b = Registry.render_at("right", 2, {{}})[1]
            Zenith.Services.Audio = function() return {{ volume = 70, muted = false }} end
            local c = Registry.render_at("right", 2, {{}})[1]
            Store.set("bar.volume.show_percent", false)
            local d = Registry.render_at("right", 2, {{}})[1]
            local disk1 = Registry.render_at("right", 1, {{}})[1]
            local disk2 = Registry.render_at("right", 1, {{}})[1]
            Zenith.Services.Disk = function() return {{ percent = 99, free_gb = 1, total_gb = 100 }} end
            local disk3 = Registry.render_at("right", 1, {{}})[1]
            return table.concat({{ tostring(rawequal(a, b)), tostring(rawequal(b, c)), tostring(rawequal(c, d)), tostring(rawequal(disk1, disk2)), tostring(rawequal(disk2, disk3)) }}, ",")"#,
            WIDGET_MOCKS)).eval().unwrap();
        // igual reaproveita; serviço mudou, Store mudou: novo; disk com deps: reaproveita quando igual, novo quando serviço muda
        assert_eq!(out, "true,false,false,true,false");
    }

    #[test]
    fn test_widget_workspaces_per_monitor() {
        // Duas saídas: cada barra mostra os seus e destaca o visível nela (não o focado global)
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}
            Zenith.Services.Workspaces = function() return {{ active = 5, workspaces = {{
                {{ id = 1, name = "1", monitor = "DP-1", windows = 1, urgent = false, visible = true }},
                {{ id = 2, name = "2", monitor = "DP-1", windows = 1, urgent = false, visible = false }},
                {{ id = 5, name = "5", monitor = "HDMI-A-1", windows = 1, urgent = false, visible = true }},
            }} }} end
            Store.set("bar.workspaces.enabled", true) Store.set("bar.workspaces.style", "numbers")
            Store.set("bar.workspaces.count_mode", "dynamic")
            local function render(output)
                Zenith.set_current_output(output)
                local w = Zenith.import("bar/workspaces")({{}})
                local names, bold = {{}}, ""
                for _, btn in ipairs(w.children) do
                    local t = btn.children[1]
                    table.insert(names, t.text)
                    if t.font_weight == "bold" then bold = t.text end
                end
                return table.concat(names, "") .. ":" .. bold
            end
            local dp = render("DP-1")
            local hdmi = render("HDMI-A-1")
            Store.set("bar.workspaces.per_monitor", false)
            local all = render("DP-1")
            return dp .. "|" .. hdmi .. "|" .. all"#, WIDGET_MOCKS)).eval().unwrap();
        assert_eq!(out, "12:1|5:5|125:5");
    }

    #[test]
    fn test_widget_window_truncates_and_hides_when_empty() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let node = eval_widget(&runtime, r#"Store.set("bar.window.enabled", true) Store.set("bar.window.max_chars", 20) Store.set("bar.window.show_class", true)"#, "bar/window");
        let texts = texts_of(&node);
        assert!(texts.contains(&"kitty".to_string()), "classe ausente: {:?}", texts);
        let title = texts.last().unwrap();
        assert_eq!(title.chars().count(), 21, "título truncado em 20 chars + reticências: {}", title);
        assert!(title.starts_with("ação"));

        let empty = eval_widget(
            &runtime,
            r#"Store.set("bar.window.empty_text", "") Zenith.Services.ActiveWindow = function() return { title = "", class = "" } end"#,
            "bar/window",
        );
        assert_eq!(box_children_len(&empty), 0, "sem janela + empty_text vazio deve ocultar");
    }

    #[test]
    fn test_widget_volume_levels_mute_and_handlers() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let node = eval_widget(&runtime, r#"Store.set("bar.volume.enabled", true) Store.set("bar.volume.show_percent", true)"#, "bar/volume");
        assert_eq!(texts_of(&node), vec!["55%"]);
        assert_eq!(svgs_of(&node).len(), 1, "volume deve renderizar ícone SVG Rounded 2.0px");
        match &node {
            UiNode::Box { on_click, on_middle_click, on_scroll_up, on_scroll_down, .. } => {
                assert!(on_click.is_some() && on_middle_click.is_some() && on_scroll_up.is_some() && on_scroll_down.is_some());
            }
            _ => panic!("esperado Box"),
        }

        let muted = eval_widget(&runtime, r#"Zenith.Services.Audio = function() return { volume = 55, muted = true } end"#, "bar/volume");
        assert_eq!(texts_of(&muted), vec!["Mudo"]);
        assert_ne!(svgs_of(&node)[0], svgs_of(&muted)[0], "ícone mudo deve diferir do ícone ativo");

        // Rolagem lê o volume no evento e respeita o teto configurado
        let (up, down): (i64, i64) = runtime.lua.load(format!(r#"{}
            local last = -1
            Zenith.Services.Audio = function() return {{ volume = 98, muted = false }} end
            Zenith.Services.SetVolume = function(v) last = v end
            Store.set("bar.volume.max_volume", 100)
            Store.set("bar.volume.scroll_step", 5)
            local w = Zenith.import("bar/volume")({{}})
            assert(type(w) == "table" and type(w.on_scroll_up) == "function", "handler de rolagem ausente")
            w.on_scroll_up()
            local up = last
            w.on_scroll_down()
            return up, last"#, WIDGET_MOCKS)).eval().unwrap();
        assert_eq!((up, down), (100, 93), "rolagem deve respeitar o teto e ler o volume no evento");
    }

    #[test]
    fn test_widget_network_label_modes() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let name = eval_widget(&runtime, r#"Store.set("bar.network.enabled", true) Store.set("bar.network.label_mode", "name")"#, "bar/network");
        assert_eq!(texts_of(&name), vec!["MinhaRede"]);
        assert_eq!(svgs_of(&name).len(), 1);
        let ip = eval_widget(&runtime, r#"Store.set("bar.network.label_mode", "ip")"#, "bar/network");
        assert_eq!(texts_of(&ip), vec!["10.0.0.7"]);
        let none = eval_widget(&runtime, r#"Store.set("bar.network.label_mode", "none")"#, "bar/network");
        assert_eq!(texts_of(&none).len(), 0);
        assert_eq!(svgs_of(&none).len(), 1);
        let down = eval_widget(
            &runtime,
            r#"Store.set("bar.network.label_mode", "name") Zenith.Services.Network = function() return { connected = false, type = "none", ssid = "", ip = "", signal = 0 } end"#,
            "bar/network",
        );
        assert_eq!(texts_of(&down), vec!["Desconectado"]);
        assert_ne!(svgs_of(&name)[0], svgs_of(&down)[0], "ícone desconectado deve diferir do conectado");
    }

    #[test]
    fn test_widget_battery_low_absent_and_full() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let low = eval_widget(&runtime, r#"Store.set("bar.tooltips", true) Store.set("bar.battery.enabled", true) Store.set("bar.battery.low_threshold", 20)"#, "bar/battery");
        assert_eq!(texts_of(&low), vec!["15%"]);
        assert_eq!(svgs_of(&low).len(), 1);
        match &low {
            UiNode::Box { on_click, tooltip, .. } => {
                assert_eq!(on_click.as_deref(), Some("popup:toggle:Battery"));
                assert!(tooltip.as_deref().unwrap_or("").contains("Clique: Detalhes da bateria"));
            }
            _ => panic!("esperado Box"),
        }

        let absent = eval_widget(&runtime, r#"Store.set("bar.battery.hide_when_absent", true) Zenith.Services.Battery = function() return nil end"#, "bar/battery");
        assert_eq!(box_children_len(&absent), 0, "desktop sem bateria deve ocultar");

        let full = eval_widget(
            &runtime,
            r#"Store.set("bar.battery.hide_when_full", true) Zenith.Services.Battery = function() return { percent = 100, charging = false, status = "Full" } end"#,
            "bar/battery",
        );
        assert_eq!(box_children_len(&full), 0, "bateria cheia deve ocultar com hide_when_full");
    }

    #[test]
    fn test_widget_registry_shared_slot_and_disabled() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let counts: (i64, i64, i64) = runtime.lua.load(format!(r#"{}
            local Registry = Zenith.import("bar/widgets")
            for _, def in ipairs(Registry.list) do Store.set("bar." .. def.id .. ".enabled", false) end
            Store.set("bar.network.enabled", true) Store.set("bar.network.position", "right") Store.set("bar.network.slot", 3)
            Store.set("bar.battery.enabled", true) Store.set("bar.battery.position", "right") Store.set("bar.battery.slot", 3)
            Store.set("bar.battery.hide_when_absent", false)
            local shared = #Registry.render_at("right", 3, {{}})
            Store.set("bar.battery.enabled", false)
            local after_disable = #Registry.render_at("right", 3, {{}})
            Store.set("bar.network.slot", 99)
            local _, _, clamped = Registry.placement(Registry.get("network"))
            return shared, after_disable, clamped"#, WIDGET_MOCKS)).eval().unwrap();
        assert_eq!(counts, (2, 1, 3));
    }

    #[test]
    fn test_widget_telemetry_default_action_and_tooltip_coherence() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let telem = eval_widget(&runtime, r#"Store.set("bar.tooltips", true) Store.set("bar.telemetry.enabled", true)"#, "bar/telemetry");
        match &telem {
            UiNode::Box { on_click, tooltip, .. } => {
                assert_eq!(on_click.as_deref(), Some("popup:toggle:SystemMonitor"));
                assert!(tooltip.as_deref().unwrap_or("").contains("• Clique: Painel do sistema"));
                assert!(!tooltip.as_deref().unwrap_or("").contains("• Clique: Configurações"));
            }
            _ => panic!("esperado Box"),
        }

        let telem_custom = eval_widget(&runtime, r#"Store.set("bar.tooltips", true) Store.set("bar.telemetry.enabled", true) Store.set("bar.telemetry.actions.click", "default") Store.set("bar.telemetry.click_action", "app:system-monitor")"#, "bar/telemetry");
        match &telem_custom {
            UiNode::Box { on_click, tooltip, .. } => {
                assert!(on_click.as_deref().unwrap_or("").starts_with("cmd:"));
                assert!(tooltip.as_deref().unwrap_or("").contains("• Clique: Monitor no terminal"));
            }
            _ => panic!("esperado Box"),
        }
    }

    #[test]
    fn test_widget_media_tray_bluetooth_brightness_keyboard_notifications_power() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let enable = |id: &str| format!(r#"Store.set("bar.{id}.enabled", true)"#);

        let media = eval_widget(&runtime, &format!(r#"{} Store.set("bar.media.max_chars", 12)"#, enable("media")), "bar/media");
        let texts = texts_of(&media);
        assert!(!svgs_of(&media).is_empty(), "ícone SVG de pausa quando tocando");
        assert!(texts.iter().any(|t| t.chars().count() <= 13 && t.ends_with('…')), "título truncado: {:?}", texts);
        match &media {
            UiNode::Box { on_click, on_scroll_down, .. } => {
                assert_eq!(on_click.as_deref(), Some("media:play_pause"));
                assert_eq!(on_scroll_down.as_deref(), Some("media:next"));
            }
            _ => panic!("esperado Box"),
        }

        let tray = eval_widget(&runtime, &enable("tray"), "bar/tray");
        assert_eq!(box_children_len(&tray), 2, "um item por entrada SNI");
        assert!(texts_of(&tray).contains(&"D".to_string()), "fallback com inicial sem icon_path");

        let bt = eval_widget(&runtime, &enable("bluetooth"), "bar/bluetooth");
        assert!(texts_of(&bt).contains(&"Fone XM4".to_string()));

        let br = eval_widget(&runtime, &enable("brightness"), "bar/brightness");
        assert!(texts_of(&br).contains(&"60%".to_string()));
        // Sem backlight (desktop): oculto
        let br_none = eval_widget(&runtime, &format!(r#"{} Zenith.Services.Brightness = function() return {{ percent = 0, max = 0 }} end"#, enable("brightness")), "bar/brightness");
        assert_eq!(box_children_len(&br_none), 0);

        let kb = eval_widget(&runtime, &enable("keyboard"), "bar/keyboard");
        assert!(texts_of(&kb).contains(&"BR".to_string()));

        let notif = eval_widget(&runtime, &enable("notifications"), "bar/notifications");
        assert!(texts_of(&notif).contains(&"2".to_string()), "contagem do histórico");

        let power = eval_widget(&runtime, &format!(r#"{} Store.set("bar.power.show_profile", true)"#, enable("power")), "bar/power");
        assert_eq!(texts_of(&power).len(), 1, "perfil de energia");
        assert_eq!(svgs_of(&power).len(), 1, "botão de energia SVG");
        if let UiNode::Box { children, .. } = &power {
            let icon_node = children.iter().find(|c| matches!(c, UiNode::Image { src, .. } if src.trim_start().starts_with("<svg")));
            match icon_node {
                Some(UiNode::Image { src, .. }) => {
                    assert!(
                        !src.contains("#f38ba8"),
                        "ícone de energia em repouso não deve usar Theme.error: {}",
                        src
                    );
                }
                _ => panic!("power_widget_icon SVG não encontrado"),
            }
        }
    }

    #[test]
    fn test_widget_weather_clipboard_recorder_caffeine_disk() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let enable = |id: &str| format!(r#"Store.set("bar.{id}.enabled", true)"#);

        let weather = eval_widget(&runtime, &enable("weather"), "bar/weather");
        assert!(texts_of(&weather).contains(&"28°C".to_string()), "{:?}", texts_of(&weather));
        let weather_pending = eval_widget(&runtime, &format!(r#"{} Zenith.Services.Weather = function() return {{ temp = 0, condition = "" }} end"#, enable("weather")), "bar/weather");
        assert_eq!(box_children_len(&weather_pending), 0, "sem dados: oculto em vez de 0°");

        let clip = eval_widget(&runtime, &format!(r#"{} Store.set("bar.clipboard.show_count", true)"#, enable("clipboard")), "bar/clipboard");
        assert!(texts_of(&clip).contains(&"2".to_string()));

        let rec = eval_widget(&runtime, &enable("recorder"), "bar/recorder");
        assert_eq!(box_children_len(&rec), 1, "gravando: indicador visível");
        let rec_idle = eval_widget(&runtime, &format!(r#"{} Zenith.Services.IsRecording = function() return false end"#, enable("recorder")), "bar/recorder");
        assert_eq!(box_children_len(&rec_idle), 0, "parado: oculto por padrão");

        let caf_off = eval_widget(&runtime, &enable("caffeine"), "bar/caffeine");
        assert!(texts_of(&caf_off).contains(&"󰾪".to_string()));
        runtime.storage.set("ephemeral:idle_inhibitors", serde_json::json!(["caffeine"])).unwrap();
        let caf_on = eval_widget(&runtime, &enable("caffeine"), "bar/caffeine");
        assert!(texts_of(&caf_on).contains(&"󰅶".to_string()), "inibição ativa espelhada do engine");

        let disk = eval_widget(&runtime, &format!(r#"Store.set("bar.tooltips", true) {}"#, enable("disk")), "bar/disk");
        assert!(texts_of(&disk).contains(&"93%".to_string()));
        match &disk {
            UiNode::Box { on_click, tooltip, .. } => {
                let click = on_click.as_deref().unwrap_or("");
                assert!(click.starts_with("open:/") || click == "cmd:xdg-open ~", "disco abre a home por argv (open:): {click}");
                assert!(tooltip.as_deref().unwrap_or("").contains("Clique: Abrir gerenciador de arquivos"));
            }
            _ => panic!("esperado Box"),
        }
    }

    #[test]
    fn test_widget_control_center_toggle_label_and_disabled() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let base = r#"Store.set("bar.control_center.enabled", true)"#;

        let cc = eval_widget(&runtime, base, "bar/control_center");
        assert!(texts_of(&cc).is_empty(), "sem rótulo por padrão");
        assert_eq!(svgs_of(&cc).len(), 1, "control_center deve renderizar ícone SVG");
        match &cc {
            UiNode::Box { on_click, .. } => assert_eq!(on_click.as_deref(), Some("popup:toggle:ControlCenter")),
            _ => panic!("esperado Box"),
        }

        let labeled = eval_widget(&runtime, &format!(r#"{base} Store.set("bar.control_center.show_label", true)"#), "bar/control_center");
        assert!(texts_of(&labeled).contains(&"Controles".to_string()));

        let off = eval_widget(&runtime, r#"Store.set("bar.control_center.enabled", false)"#, "bar/control_center");
        assert_eq!(box_children_len(&off), 0, "desabilitado: oculto");
    }

    #[test]
    fn test_widget_usb_service_mounted_count_and_empty() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let base = r#"Store.set("bar.usb.enabled", true)"#;
        let mock = |devs: &str| format!(r#"{base} Zenith.Services.Usb = function() return {devs} end"#);

        let empty = eval_widget(&runtime, &mock("{}"), "bar/usb");
        assert_eq!(box_children_len(&empty), 0, "sem dispositivo: oculto por padrão");

        let two = r#"{ { name = "A", device = "/dev/sdb1", size = "32 GB", mounted = true, mount_point = "/run/media/a" }, { name = "B", device = "/dev/sdc", size = "8 GB", mounted = false } }"#;
        let w = eval_widget(&runtime, &format!(r#"{} Store.set("bar.usb.show_count", true)"#, mock(two)), "bar/usb");
        let texts = texts_of(&w);
        assert_eq!(svgs_of(&w).len(), 1, "montado: ícone SVG de USB esperado");
        assert!(texts.contains(&"2".to_string()), "contagem {:?}", texts);
        match &w {
            UiNode::Box { on_click, .. } => assert_eq!(on_click.as_deref(), Some("popup:toggle:USB")),
            _ => panic!("esperado Box"),
        }

        let broken = eval_widget(&runtime, &format!(r#"{base} Zenith.Services.Usb = function() error("x") end"#), "bar/usb");
        assert_eq!(box_children_len(&broken), 0, "serviço com erro: lista vazia, sem crash");
    }

    #[test]
    fn test_overlays_evaluate_with_window_meta() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        // Todo overlays/*.luau (novo overlay entra sozinho), menos superfícies próprias do engine:
        // Dock (Box na base), LockScreen (ext-session-lock) e ScreenFrame (moldura, retorna construtor)
        let dir = format!("{}/../../config/zenith/overlays", env!("CARGO_MANIFEST_DIR"));
        let mut overlays: Vec<String> = std::fs::read_dir(&dir)
            .unwrap()
            .filter_map(|e| e.ok()?.file_name().to_str()?.strip_suffix(".luau").map(String::from))
            .filter(|n| !["Dock", "LockScreen", "ScreenFrame"].contains(&n.as_str()))
            .collect();
        overlays.sort();
        assert!(overlays.len() >= 30, "overlays encontrados: {:?}", overlays);
        for overlay in &overlays {
            let path = format!("{}/{}.luau", dir, overlay);
            let src = std::fs::read_to_string(&path).unwrap_or_else(|e| panic!("{}: {}", path, e));
            let node = runtime
                .eval_ui(&format!("{}\n{}", WIDGET_MOCKS, src))
                .unwrap_or_else(|e| panic!("overlay {} falhou: {:?}", overlay, e));
            let meta = node.window_meta().unwrap_or_else(|| panic!("{} deve declarar Zenith.Window", overlay));
            assert!(meta.anchor_top || meta.anchor_bottom, "{} sem âncora vertical", overlay);
            assert!(meta.width.unwrap_or(0) > 0 && meta.height.unwrap_or(0) > 0, "{} sem tamanho", overlay);
        }
        // OSD fecha sozinho; Launcher recebe foco exclusivo no campo de busca
        let osd = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/OSD.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        let node = runtime.eval_ui(&format!("{}\n{}", WIDGET_MOCKS, osd)).unwrap();
        assert_eq!(node.window_meta().unwrap().auto_close_ms, Some(1500));
        // Toast: transitório, sem teclado; crítica fica mais tempo
        let toast = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/Toast.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        let normal = runtime.eval_ui(&format!("{}\nZenith.Services.Notifications = function() return {{ {{ id = 1, app_name = \"App\", summary = \"Oi\", body = \"\", urgency = 1 }} }} end\n{}", WIDGET_MOCKS, toast)).unwrap();
        let meta = normal.window_meta().unwrap();
        assert_eq!((meta.auto_close_ms, meta.keyboard_mode.as_deref()), (Some(6000), Some("none")));
        let critical = runtime.eval_ui(&format!("{}\nZenith.Services.Notifications = function() return {{ {{ id = 2, app_name = \"App\", summary = \"!\", body = \"\", urgency = 2 }} }} end\n{}", WIDGET_MOCKS, toast)).unwrap();
        assert_eq!(critical.window_meta().unwrap().auto_close_ms, Some(10000));
        let launcher = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/Launcher.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        let node = runtime.eval_ui(&launcher).unwrap();
        let meta = node.window_meta().unwrap();
        assert_eq!(meta.keyboard_mode.as_deref(), Some("exclusive"));
        assert_eq!(meta.focus.as_deref(), Some("launcher_search_input"));
    }

    #[test]
    fn test_lockscreen_shows_auth_state_and_never_the_password() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let src = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/LockScreen.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        let eval = |setup: &str| {
            let node = runtime.eval_ui(&format!("{}\n{}\n{}", WIDGET_MOCKS, setup, src)).expect("LockScreen avalia");
            let meta = node.window_meta().expect("LockScreen declara Zenith.Window").clone();
            assert!(meta.anchor_top && meta.anchor_bottom && meta.anchor_left && meta.anchor_right, "tela cheia");
            assert_eq!(meta.keyboard_mode.as_deref(), Some("exclusive"));
            texts_of(&node)
        };
        let idle = eval("");
        assert!(idle.iter().any(|t| t == "Digite a senha"), "{:?}", idle);
        runtime.push_lock_password("segredo");
        let typing = eval("");
        assert!(!typing.iter().any(|t| t.contains("segredo")), "senha nunca vira texto: {:?}", typing);
        runtime.clear_lock_password();
        let busy = eval("Zenith.Storage.set('ephemeral:lock.authenticating', true)");
        assert!(busy.iter().any(|t| t == "Verificando…"), "{:?}", busy);
        let failed = eval("Zenith.Storage.set('ephemeral:lock.authenticating', false); Zenith.Storage.set('ephemeral:lock.failures', 2)");
        assert!(failed.iter().any(|t| t.contains("Senha incorreta (2")), "{:?}", failed);
    }

    #[test]
    fn test_overlays_follow_bar_position() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let src = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/Calendar.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        let node = runtime
            .eval_ui(&format!("{}\nStore.set(\"bar.position\", \"bottom\")\n{}", WIDGET_MOCKS, src))
            .unwrap();
        let meta = node.window_meta().unwrap();
        assert!(meta.anchor_bottom && !meta.anchor_top, "barra no rodapé: overlay ancora embaixo");
        assert!(meta.margin_bottom > 0);
    }

    #[test]
    fn test_notifications_and_clipboard_overlays_list_filter_and_dismiss() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let dir = format!("{}/../../config/zenith/overlays", env!("CARGO_MANIFEST_DIR"));
        let notif = std::fs::read_to_string(format!("{}/Notifications.luau", dir)).unwrap();
        // Histórico do serviço: mais recente primeiro, hora a partir de `timestamp` (segundos)
        let summary: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                Store.set("notifications.daemon", true)
                local now = os.time()
                Zenith.Services.NotificationHistory = function() return {{
                    {{ id = 7, app_name = "Nova", summary = "Recente", body = "", urgency = 1, timestamp = now }},
                    {{ id = 3, app_name = "Velha", summary = "Antiga", body = "corpo", urgency = 1, timestamp = now - 60 }} }} end
                local win = (function() {} end)()
                local first = find_id(win, "notification_item_1")
                local texts = {{}}
                walk(first, function(n) if n.text then table.insert(texts, n.text) end end)
                return table.concat({{ texts[1], texts[2], find_id(win, "notification_forget_1").on_click,
                    tostring(find_id(win, "notifications_list") ~= nil), tostring(first.on_click) }}, "|")"#,
                WIDGET_MOCKS, TREE_PROBE, notif
            ))
            .eval()
            .expect("notificações");
        let parts: Vec<&str> = summary.split('|').collect();
        assert_eq!(parts[0], "Nova", "mais recente no topo: {}", summary);
        assert!(parts[1].len() == 5 && parts[1].contains(':'), "HH:MM do timestamp: {}", summary);
        assert_eq!(parts[2], "notification:forget:7");
        assert_eq!(parts[3], "true", "lista rolável");
        assert_eq!(parts[4], "notification:invoke:7", "clique no item deve invocar a notificação");

        let clip = std::fs::read_to_string(format!("{}/Clipboard.luau", dir)).unwrap();
        let filtered: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                Zenith.Services.ClipboardHistory = function() return {{
                    {{ id = "1", text = "cargo test", is_image = false }},
                    {{ id = "2", text = "Configuração", is_image = false }},
                    {{ id = "3", text = "", is_image = true }} }} end
                Store.set("ephemeral:clipboard.query", "CONFIGURACAO")
                local win = (function() {} end)()
                local kept = {{}}
                for i = 1, 3 do
                    local item = find_id(win, "clipboard_item_" .. i)
                    if item then table.insert(kept, item.on_click) end
                end
                return table.concat(kept, ",") .. "|" .. tostring(find_id(win, "clipboard_delete_2").on_click)"#,
                WIDGET_MOCKS, TREE_PROBE, clip
            ))
            .eval()
            .expect("clipboard");
        assert_eq!(filtered, "clipboard:copy:2|clipboard:delete:2", "busca sem acento/caixa filtra e mantém excluir");
    }

    #[test]
    fn test_launcher_orders_by_usage_over_whole_index() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let src = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/Launcher.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        // "Zed" é o último na ordem alfabética: só aparece no topo se o índice inteiro for pedido
        let key = crate::launch_count_key("zed --new %U");
        assert_eq!(key, "zed_--new__U");
        let summary: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                local asked = 0
                Zenith.Services.Launcher = function(q, limit)
                    asked = limit
                    local all = {{
                        {{ name = "Alpha", exec = "alpha", categories = {{ "Utility" }} }},
                        {{ name = "Beta", exec = "beta", categories = {{ "Network" }} }},
                        {{ name = "Zed", exec = "zed --new %U", categories = {{ "Development" }} }},
                    }}
                    local out = {{}}
                    for i = 1, math.min(limit, #all) do out[i] = all[i] end
                    return out
                end
                Store.set("launcher.max_results", 2)
                Store.set("launcher.sort_mode", "frequent")
                Store.set("launcher.show_results_when_empty", true)
                Store.set("ui.launcher.counts.{}", 3)
                local win = (function() {} end)()
                local first = find_id(win, "launcher_item_1")
                local second = find_id(win, "launcher_item_2")
                local tags = {{}}
                walk(second, function(n) if n.text then table.insert(tags, n.text) end end)
                return table.concat({{ first.on_click, second.on_click, tostring(find_id(win, "launcher_item_3") == nil),
                    tostring(asked > 2), tags[#tags] }}, "|")"#,
                WIDGET_MOCKS, TREE_PROBE, key, src
            ))
            .eval()
            .expect("launcher");
        assert_eq!(summary, "launch:zed --new %U|launch:alpha|true|true|Utilitário", "{}", summary);
    }

    #[test]
    fn test_launcher_hides_results_when_query_empty_by_default() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let src = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/Launcher.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        let summary: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                Zenith.Services.Clients = function() return {{}} end
                Zenith.Services.Launcher = function(q, limit)
                    return {{
                        {{ name = "Firefox", exec = "firefox", categories = {{ "Network" }} }},
                    }}
                end
                Store.set("launcher.show_results_when_empty", false)
                Store.set("search_query", "")
                local win_empty = (function() {} end)()
                local empty_state = table.concat({{
                    tostring(win_empty.height),
                    tostring(find_id(win_empty, "launcher_search_input") ~= nil),
                    tostring(find_id(win_empty, "launcher_apps_scroll") == nil),
                    tostring(find_id(win_empty, "launcher_footer") == nil),
                }}, ":")
                Store.set("search_query", "fire")
                local win_query = (function() {} end)()
                local query_state = table.concat({{
                    tostring(win_query.height),
                    tostring(find_id(win_query, "launcher_apps_scroll") ~= nil),
                    tostring(find_id(win_query, "launcher_footer") ~= nil),
                }}, ":")
                return empty_state .. "|" .. query_state"#,
                WIDGET_MOCKS, TREE_PROBE, src, src
            ))
            .eval()
            .expect("launcher empty/query");
        assert_eq!(summary, "78:true:true:true|580:true:true", "{}", summary);
    }

    #[test]
    fn test_widget_app_launcher() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let summary: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                local AppLauncher = Zenith.import("bar/app_launcher")
                local node = AppLauncher({{}})
                local icon = find_id(node, "app_launcher_widget_icon")
                local enabled_info = table.concat({{ node.id, tostring(node.on_click), tostring(icon ~= nil and icon.text ~= "") }}, ":")
                Store.set("bar.app_launcher.enabled", false)
                local hidden = AppLauncher({{}})
                return enabled_info .. "|" .. tostring(hidden.width)"#,
                WIDGET_MOCKS, TREE_PROBE
            ))
            .eval()
            .expect("app_launcher widget");
        assert_eq!(summary, "zenith_app_launcher_widget:popup:toggle:Launcher:true|0", "{}", summary);
    }

    #[test]
    fn test_launcher_lists_desktop_actions_of_top_result() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let src = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/Launcher.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        let summary: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                Zenith.Services.Clients = function() return {{}} end
                Zenith.Services.Launcher = function(q, limit)
                    return {{
                        {{ name = "Firefox", exec = "firefox", categories = {{ "Network" }}, actions = {{
                            {{ id = "new-private-window", name = "Nova janela anônima", exec = "firefox --private-window", icon = "firefox" }},
                        }} }},
                        {{ name = "Fire Tool", exec = "firetool", categories = {{ "Utility" }}, actions = {{
                            {{ id = "x", name = "Não aparece", exec = "firetool --x", icon = "" }},
                        }} }},
                    }}
                end
                Zenith.set_search_query("fire")
                local win = (function() {} end)()
                local texts = {{}}
                walk(win, function(n) if n.text then table.insert(texts, n.text) end end)
                local act = find_id(win, "launcher_action_2")
                local joined = table.concat(texts, ";")
                return table.concat({{ act and act.on_click or "nil", tostring(string.find(joined, "Não aparece", 1, true) == nil),
                    find_id(win, "launcher_item_3") and find_id(win, "launcher_item_3").on_click or "nil" }}, "|")"#,
                WIDGET_MOCKS, TREE_PROBE, src
            ))
            .eval()
            .expect("launcher");
        // Ação do 1º resultado ocupa a 2ª posição selecionável; o 2º app vem depois, sem as próprias ações
        assert_eq!(summary, "launch:firefox --private-window|true|launch:firetool", "{}", summary);
    }

    #[test]
    fn test_zenith_action_queues_engine_actions() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let _: LuaValue = runtime
            .lua
            .load(r#"Zenith.action("popup:toggle:DockMenu"); Zenith.action("popup:toggle:Settings")"#)
            .eval()
            .unwrap();
        assert_eq!(runtime.take_requested_actions(), vec!["popup:toggle:DockMenu", "popup:toggle:Settings"]);
        assert!(runtime.take_requested_actions().is_empty());
    }

    #[test]
    fn test_launcher_usage_frecency_and_aging() {
        let runtime = LuauRuntime::new_isolated().unwrap();

        // 1. Lançamento inicial registra contador e timestamp unix em ui.launcher.last
        assert!(runtime.trigger_click("launch:alpha").is_ok());
        assert_eq!(runtime.storage.get("ui.launcher.counts.alpha"), Some(serde_json::json!(1)));
        let last_alpha = runtime.storage.get("ui.launcher.last.alpha").and_then(|v| v.as_u64());
        assert!(last_alpha.is_some(), "ui.launcher.last.alpha deve ser gravado");
        let now = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_secs();
        let last_val = last_alpha.unwrap();
        assert!(last_val <= now && last_val >= now.saturating_sub(5));

        // 2. Semear storage com soma = 1000
        let runtime_aging = LuauRuntime::new_isolated().unwrap();
        let _ = runtime_aging.storage.set("ui.launcher.counts.app_a", serde_json::json!(999));
        let _ = runtime_aging.storage.set("ui.launcher.counts.app_b", serde_json::json!(1));
        let _ = runtime_aging.storage.set("ui.launcher.last.app_a", serde_json::json!(1700000000u64));
        let _ = runtime_aging.storage.set("ui.launcher.last.app_b", serde_json::json!(1700000000u64));

        // Soma antes do launch: 999 + 1 = 1000.
        // Lança app_a: app_a incrementa para 1000. Soma = 1000 + 1 = 1001 > 1000!
        // Envelhecimento dispara:
        // app_a: floor(1000 * 0.9) = 900
        // app_b: floor(1 * 0.9) = 0 -> removido dos counts e do last
        assert!(runtime_aging.trigger_click("launch:app_a").is_ok());

        assert_eq!(runtime_aging.storage.get("ui.launcher.counts.app_a"), Some(serde_json::json!(900)));
        assert_eq!(runtime_aging.storage.get("ui.launcher.counts.app_b"), None, "contador zerado deve ser removido");
        assert_eq!(runtime_aging.storage.get("ui.launcher.last.app_b"), None, "last de app com contador zerado deve ser removido");

        // app_a manteve last atualizado pelo launch
        let last_a = runtime_aging.storage.get("ui.launcher.last.app_a").and_then(|v| v.as_u64());
        assert!(last_a.is_some());
        let last_a_val = last_a.unwrap();
        assert!(last_a_val <= now && last_a_val >= now.saturating_sub(5));
    }

    #[test]
    fn test_launcher_category_keys() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let launcher_code = std::fs::read_to_string("config/zenith/overlays/Launcher.luau")
            .or_else(|_| std::fs::read_to_string("../../config/zenith/overlays/Launcher.luau"))
            .expect("Could not read Launcher.luau");
        let res = runtime.eval_ui(&launcher_code);
        assert!(res.is_ok(), "Evaluating Launcher.luau failed: {:?}", res.err());

        // 1. Estado inicial de categoria: default "all" (ou não setado)
        assert_eq!(
            runtime.storage.get("ui.launcher.category"),
            None,
            "categoria inicial não deve ter override"
        );

        // 2. Tab avança para próxima categoria ("web", ordem da CategoryBar da Quickshell) e reseta selected_index para 1
        runtime.set_selected_index(4);
        let res = runtime.dispatch_key("launcher", "Tab", false, false, false, true);
        assert_eq!(res.as_deref(), Some("handled"));
        assert_eq!(runtime.storage.get("ui.launcher.category"), Some(serde_json::json!("web")));
        assert_eq!(runtime.get_selected_index(), 1);

        // 3. Tab sucessivos percorrem circularmente até voltar a "all"
        let cycle = ["dev", "games", "media", "graphics", "office", "utility", "system", "all"];
        for expected in cycle {
            runtime.set_selected_index(3);
            let res = runtime.dispatch_key("launcher", "Tab", false, false, false, true);
            assert_eq!(res.as_deref(), Some("handled"));
            assert_eq!(runtime.storage.get("ui.launcher.category"), Some(serde_json::json!(expected)));
            assert_eq!(runtime.get_selected_index(), 1);
        }

        // 4. Shift+Tab volta circularmente (de "all" para "system")
        runtime.set_selected_index(2);
        let res = runtime.dispatch_key("launcher", "Tab", false, true, false, true);
        assert_eq!(res.as_deref(), Some("handled"));
        assert_eq!(runtime.storage.get("ui.launcher.category"), Some(serde_json::json!("system")));
        assert_eq!(runtime.get_selected_index(), 1);

        // 5. Alt+1..9 vai direto à N-ésima categoria
        let direct = [
            ("1", "all"),
            ("2", "web"),
            ("3", "dev"),
            ("4", "games"),
            ("5", "media"),
            ("6", "graphics"),
            ("7", "office"),
            ("8", "utility"),
            ("9", "system"),
        ];
        for (digit, cat_id) in direct {
            runtime.set_selected_index(5);
            let res = runtime.dispatch_key("launcher", digit, false, false, true, true);
            assert_eq!(res.as_deref(), Some("handled"));
            assert_eq!(runtime.storage.get("ui.launcher.category"), Some(serde_json::json!(cat_id)));
            assert_eq!(runtime.get_selected_index(), 1);
        }

        // 6. Tecla fora dos limites de categoria (Alt+0) não é tratada
        let res = runtime.dispatch_key("launcher", "0", false, false, true, true);
        assert_eq!(res, None);

        // 7. Ctrl+Tab / Ctrl+Shift+Tab também navegam circularmente
        runtime.set_selected_index(6);
        let res = runtime.dispatch_key("launcher", "Tab", true, false, false, true);
        assert_eq!(res.as_deref(), Some("handled"));
        assert_eq!(runtime.storage.get("ui.launcher.category"), Some(serde_json::json!("all")));
        assert_eq!(runtime.get_selected_index(), 1);

        let res = runtime.dispatch_key("launcher", "Tab", true, true, false, true);
        assert_eq!(res.as_deref(), Some("handled"));
        assert_eq!(runtime.storage.get("ui.launcher.category"), Some(serde_json::json!("system")));
        assert_eq!(runtime.get_selected_index(), 1);
    }

    #[test]
    fn test_power_overlay_requires_confirmation() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let src = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/Power.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        let first: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                Store.set("ui.power.confirm", "")
                local win = (function() {} end)()
                local reboot = find_id(win, "power_reboot")
                return type(reboot.on_click)"#,
                WIDGET_MOCKS, TREE_PROBE, src
            ))
            .eval()
            .expect("power overlay");
        assert_eq!(first, "function", "1º clique só arma a confirmação");
        let armed: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                Store.set("ui.power.confirm", "reboot")
                Store.set("ui.power.confirm_at", os.time())
                local win = (function() {} end)()
                return find_id(win, "power_reboot").on_click"#,
                WIDGET_MOCKS, TREE_PROBE, src
            ))
            .eval()
            .expect("power overlay armado");
        assert_eq!(armed, "power:reboot");
    }

    // Percorre a árvore Luau crua (ids e props de Box não chegam ao UiNode) e devolve um resumo.
    const TREE_PROBE: &str = r#"
        local function walk(n, visit)
            if type(n) ~= "table" then return end
            visit(n)
            if type(n.children) == "table" then
                -- Igual ao parser (ordered_child_tables): ordem de índice, pulando buracos de `nil`
                local keys = {}
                for k in pairs(n.children) do if type(k) == "number" then table.insert(keys, k) end end
                table.sort(keys)
                for _, k in ipairs(keys) do walk(n.children[k], visit) end
            end
        end
        local function find_id(root, id)
            local found = nil
            walk(root, function(n) if n.id == id then found = n end end)
            return found
        end
        local function ids(root)
            local out = {}
            walk(root, function(n) if n.id then table.insert(out, n.id) end end)
            return out
        end
        local function count_images(root)
            local c = 0
            -- Só formas SVG da barra (orelhas/cantos); ícones de widgets (tray) não contam
            walk(root, function(n) if type(n.src) == "string" and string.find(n.src, "<svg", 1, true) then c += 1 end end)
            return c
        end
    "#;

    #[test]
    fn test_clusters_tab_renders_placement_cards() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let joined: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                Store.set("ui.settings.bar_tab", "clusters")
                local page = Zenith.import("settings/pages/bar")()
                return table.concat(ids(page), ",")"#,
                WIDGET_MOCKS, TREE_PROBE
            ))
            .eval()
            .expect("aba clusters");
        for id in [
            "card_clusters_clock_widget",
            "btn_clock_pos_left",
            "btn_clock_pos_center",
            "btn_clock_slot_3",
            "btn_goto_clock_settings",
            "card_clusters_telemetry_widget",
            "btn_telemetry_pos_right",
            "btn_goto_telemetry_settings",
            "card_clusters_battery_widget",
        ] {
            assert!(joined.split(',').any(|i| i == id), "aba Clusters sem '{}'", id);
        }
    }

    #[test]
    fn test_each_preset_renders_its_shape() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let summary: String = runtime
            .lua
            .load(format!(
                r#"{}{}
                local Formats = Zenith.import("bar/formats")
                local Bar = Zenith.import("bar/init")
                local lines = {{}}
                for _, def in ipairs(Formats.list) do
                    Formats.apply(Store, def.id)
                    Store.set("bar.position", "top")
                    local bar = Bar()
                    local capsule = find_id(bar, "zenith_bar_inner_capsule")
                    local span = find_id(bar, "zenith_bar_inner_span")
                    local center = find_id(bar, "bar_cluster_center")
                    local strip = find_id(bar, "zenith_bar_strip")
                    local holder = capsule or strip
                    local margin_top = if holder and holder.margin then holder.margin.top else 0
                    local r = holder and holder.border_radius
                    local radius = if type(r) == "table" then string.format("%s/%s", tostring(r.top), tostring(r.bottom)) else tostring(r)
                    local concave_imgs = 0
                    walk(bar, function(n)
                        if type(n.src) == "string" and string.find(n.src, "<svg", 1, true) and not string.find(n.src, "viewBox='0 0 24 24'", 1, true) then
                            concave_imgs += 1
                        end
                    end)
                    table.insert(lines, string.format("%s|%s|capsule=%s|span=%s|images=%d|mtop=%s|radius=%s|center_w=%s",
                        def.id, def.shape, tostring(capsule ~= nil), tostring(span ~= nil), concave_imgs,
                        tostring(margin_top or 0), radius, tostring(center and center.width)))
                end
                return table.concat(lines, "\n")"#,
                WIDGET_MOCKS, TREE_PROBE
            ))
            .eval()
            .expect("presets");
        let line = |id: &str| -> String {
            summary
                .lines()
                .find(|l| l.starts_with(&format!("{}|", id)))
                .unwrap_or_else(|| panic!("preset {} ausente:\n{}", id, summary))
                .to_string()
        };
        assert_eq!(summary.lines().count(), 15, "catálogo: 11 normativos (inclui quickshell) + 4 experimentais\n{}", summary);
        // Cápsulas centrais
        assert!(line("island").contains("capsule=true") && line("island").contains("mtop=0"), "{}", line("island"));
        assert!(line("autohide_dock").contains("capsule=true") && line("autohide_dock").contains("radius=0/16"), "{}", line("autohide_dock"));
        // Notch: cápsula colada à tela via raio por canto (topo reto, base 16); sem margem negativa
        assert!(line("notch_hugger").contains("capsule=true") && line("notch_hugger").contains("mtop=0|radius=0/16"), "{}", line("notch_hugger"));
        // Flush (caelestia): faixa inteira colada à tela
        assert!(line("caelestia").contains("mtop=0|radius=0/16"), "{}", line("caelestia"));
        // Split notches: duas orelhas côncavas por cluster (3 clusters)
        assert!(line("split_notches").contains("images=6"), "{}", line("split_notches"));
        // Bezel côncava/rails: faixa central + 2 cantos SVG
        assert!(line("bezel_concave").contains("span=true") && line("bezel_concave").contains("images=2"), "{}", line("bezel_concave"));
        assert!(line("bezel_rails").contains("span=true"), "{}", line("bezel_rails"));
        // HUD de cantos: centro oculto
        assert!(line("corner_hud").contains("center_w=0"), "{}", line("corner_hud"));
        // Faixas comuns não usam cápsula nem extensão negativa
        for id in ["continuous", "floating", "compact", "split_islands", "segmented", "asymmetric"] {
            assert!(line(id).contains("capsule=false") && !line(id).contains("mtop=-"), "{}", line(id));
        }

        let bottom_dock: String = runtime.lua.load(format!(r#"{}{}
            local Formats = Zenith.import("bar/formats")
            local Bar = Zenith.import("bar/init")
            Formats.apply(Store, "autohide_dock")
            Store.set("bar.position", "bottom")
            local bar = Bar()
            local capsule = find_id(bar, "zenith_bar_inner_capsule")
            local r = capsule and capsule.border_radius
            return if type(r) == "table" then string.format("%s/%s", tostring(r.top), tostring(r.bottom)) else tostring(r)
        "#, WIDGET_MOCKS, TREE_PROBE)).eval().expect("dock bottom");
        assert_eq!(bottom_dock, "16/0", "autohide_dock no bottom deve inverter raio por canto (topo 16, base 0)");
    }

    #[test]
    fn test_full_bar_and_widget_settings_pages_eval() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let bar = runtime.eval_ui(&format!("{}\nreturn Zenith.import(\"bar/init\")()", WIDGET_MOCKS)).expect("barra completa");
        let texts = texts_of(&bar);
        for expected in ["55%", "15%"] {
            assert!(texts.iter().any(|t| t == expected), "barra sem '{}': {:?}", expected, texts);
        }
        let bar_with_net = runtime.eval_ui(&format!("{}\nStore.set(\"bar.network.label_mode\", \"name\")\nreturn Zenith.import(\"bar/init\")()", WIDGET_MOCKS)).expect("barra com nome de rede");
        assert!(texts_of(&bar_with_net).iter().any(|t| t == "MinhaRede"), "barra com label_mode=name sem 'MinhaRede'");

        for (category, page) in [
            ("workspaces", "settings/pages/workspaces"),
            ("window", "settings/pages/window"),
            ("volume", "settings/pages/volume"),
            ("network", "settings/pages/network"),
            ("battery", "settings/pages/battery"),
            ("dock", "settings/pages/dock"),
            ("appearance", "settings/pages/appearance"),
            ("clock", "settings/pages/clock"),
            ("telemetry", "settings/pages/telemetry"),
            ("launcher", "settings/pages/launcher"),
        ] {
            runtime
                .eval_ui(&format!("{}\nreturn Zenith.import(\"{}\")()", WIDGET_MOCKS, page))
                .unwrap_or_else(|e| panic!("página {} falhou: {:?}", page, e));
            runtime
                .eval_ui(&format!("{}\nStore.set(\"ui.settings.category\", \"{}\")\nreturn Zenith.import(\"settings/init\")()", WIDGET_MOCKS, category))
                .unwrap_or_else(|e| panic!("settings com categoria {} falhou: {:?}", category, e));
        }
        runtime
            .eval_ui(&format!("{}\nStore.set(\"ui.settings.bar_tab\", \"clusters\")\nreturn Zenith.import(\"settings/pages/bar\")()", WIDGET_MOCKS))
            .expect("aba Clusters com cards de alocação");
    }

    // Paleta Matugen escura nos papéis M3 (o que o engine entrega com Zenith.Theme("dark"))
    const MATUGEN_DARK: &str = r##"
        Zenith.Theme = function(variant)
            if variant == "light" then
                return { background = "#fcf8ffF2", surface = "#fcf8ffCC", on_surface = "#1b1a25", primary = "#4e34ff" }
            end
            return { background = "#13121cF2", surface = "#13121cCC", surface_container_low = "#1b1a25",
                surface_container = "#1f1e29", surface_container_high = "#2a2934", primary = "#c4c0ff",
                on_primary = "#2300a3", on_surface = "#e4e0ef", on_surface_variant = "#c8c4d3",
                outline = "#928f9c", outline_variant = "#474551", error = "#ffb4ab" }
        end
    "##;

    #[test]
    fn test_theme_maps_matugen_roles_and_never_mixes_palettes() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        // Variante escura disponível: papéis M3 → papéis da shell (texto/borda vêm da MESMA paleta do fundo)
        let roles: String = runtime.lua.load(format!(r#"{}
            Zenith.Storage.set("appearance.darkMode", true)
            Zenith.Storage.set("appearance.palette", "matugen")
            local T = Zenith.import("core/theme")
            T.refresh()
            return table.concat({{ T.source, T.text, T.text_muted, T.border, T.surface_variant, T.primary }}, ",")"#, MATUGEN_DARK)).eval().unwrap();
        assert_eq!(roles, "matugen,#e4e0ef,#c8c4d3,#474551,#1f1e29,#c4c0ff");

        // Engine antigo / colors.json de um modo só: fundo claro pedido como escuro → Catppuccin Mocha inteiro
        let fallback: String = runtime.lua.load(r##"
            Zenith.Theme = function() return { background = "#fcf8ffF2", on_surface = "#1b1a25", primary = "#4e34ff" } end
            local T = Zenith.import("core/theme")
            T.refresh()
            return table.concat({ T.source, T.background, T.text, T.primary }, ",")"##).eval().unwrap();
        assert_eq!(fallback, "catppuccin,#181825,#cdd6f4,#cba6f7");
    }

    #[test]
    fn test_theme_refreshes_in_place_and_resolves_named_accents() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}
            local Store = Zenith.import("core/store")
            local T = Zenith.import("core/theme")
            Store.set("appearance.palette", "catppuccin")
            Store.set("appearance.darkMode", true)
            local dark_bg = T.background
            Store.set("appearance.accentColor", "teal")
            local dark_teal = T.primary
            -- Mesmo objeto importado reflete o modo claro sem hot-reload (Store.subscribe em core/theme)
            Store.set("appearance.darkMode", false)
            return table.concat({{ dark_bg, dark_teal, T.background, T.primary, T.primary_container, tostring(T.is_dark) }}, ",")"#, MATUGEN_DARK)).eval().unwrap();
        // Seleção no claro: véu de 18% (0x2e) — legível num relance (era 14%)
        assert_eq!(out, "#181825,#94e2d5,#eff1f5,#179299,#1792992e,false");
    }

    #[test]
    fn test_theme_grayscale_matugen_gets_vivid_accent() {
        // Wallpaper monocromático: Matugen entrega primary = #ffffff e a seleção some. Com
        // accentColor "auto" o destaque vira o tom Catppuccin (malva); o resto segue o wallpaper.
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(r##"
            Zenith.Theme = function() return { background = "#131313F2", on_surface = "#ffffff", primary = "#ffffff",
                surface_container = "#1e1e1e", surface_container_high = "#343434", outline = "#9b9b9b" } end
            local Store = Zenith.import("core/store")
            local T = Zenith.import("core/theme")
            Store.set("appearance.palette", "matugen")
            Store.set("appearance.darkMode", true)
            Store.set("appearance.accentColor", "auto")
            T.refresh()
            local gray = table.concat({ T.source, T.primary, tostring(T.accent_fallback) }, ",")
            -- Destaque explícito continua mandando
            Store.set("appearance.accentColor", "#ffffff")
            T.refresh()
            return gray .. "|" .. T.primary .. "," .. tostring(T.accent_fallback)"##).eval().unwrap();
        assert_eq!(out, "matugen,#cba6f7,true|#ffffff,false");
    }

    #[test]
    fn test_icons_library_rounded_svg_resolve_and_sextant_emblem() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let report: String = runtime.lua.load(r##"
            local Icons = Zenith.import("core/icons")
            local names = Icons.names()
            assert(#names >= 70, "esperado catálogo amplo de ícones, obteve " .. tostring(#names))
            for _, name in ipairs(names) do
                local svg = Icons.svg(name, 14, "#dfe2efCC")
                assert(string.sub(svg, 1, 4) == "<svg", "SVG inválido para " .. name)
                assert(string.find(svg, "viewBox='0 0 24 24'", 1, true), "viewBox ausente em " .. name)
                assert(not string.find(svg, "#%x%x%x%x%x%x%x%x"), "hex 8 dígitos não suportado por resvg em " .. name)
                if name ~= "sextant" then
                    assert(string.find(svg, "stroke-width='2.0'", 1, true), "Rounded 2.0px ausente em " .. name)
                    assert(string.find(svg, "stroke-linecap='round'", 1, true), "round cap ausente em " .. name)
                end
            end
            local emb = Icons.emblem(15, "#e8edf5", "#67d4ff", "#111620", "test_emblem")
            assert(emb.id == "test_emblem" and emb.width == 15 and emb.height == 15)
            assert(string.find(emb.src, "stroke-linecap='round'", 1, true))
            assert(string.find(emb.src, "A11.5 11.5", 1, true), "limbo duplo do Sextante ausente")
            -- Icons.resolve promove tanto nome semântico quanto glifo Nerd Font legado para SVG
            local from_name = Icons.resolve("wifi", 15, "#dfe2ef")
            local from_glyph = Icons.resolve("󰤨", 15, "#dfe2ef")
            local fallback_txt = Icons.resolve("AB", 12, "#dfe2ef")
            assert(from_name.src == from_glyph.src and string.sub(from_glyph.src, 1, 4) == "<svg")
            assert(fallback_txt.text == "AB")
            return tostring(#names) .. "|ok"
        "##).eval().unwrap();
        assert!(report.ends_with("|ok"), "{}", report);
    }

    #[test]
    fn test_theme_zenith_matte_velvet_dynamic_temperature_tone_and_anti_vga() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let summary: String = runtime.lua.load(r##"
            local Store = Zenith.import("core/store")
            local T = Zenith.import("core/theme")

            -- 1. Temperatura contínua: wallpaper quente vs frio (Claro Anti-VGA)
            local warm_l, warm_v = T.derive_zenith("#e8a854", false, "auto")
            local cool_l, cool_v = T.derive_zenith("#67c8ff", false, "auto")
            local wr = tonumber(string.sub(warm_l.surface, 2, 3), 16)
            local wb = tonumber(string.sub(warm_l.surface, 6, 7), 16)
            local cr = tonumber(string.sub(cool_l.surface, 2, 3), 16)
            local cb = tonumber(string.sub(cool_l.surface, 6, 7), 16)
            assert(wr > wb, "papel quente deve ter R > B: " .. warm_l.surface)
            assert(cb > cr, "névoa fria deve ter B > R: " .. cool_l.surface)

            -- 2. Proteção Anti-VGA: nenhum papel claro pode estourar branco (#ffffff)
            for _, k in ipairs({ "background", "surface", "surface_container_low", "surface_variant", "surface_container_high" }) do
                assert(warm_l[k] ~= "#ffffff" and cool_l[k] ~= "#ffffff", "branco puro proibido em " .. k)
                assert(T.luminance(warm_l[k]) < 0.78, "luminância Anti-VGA estourada em warm." .. k .. "=" .. warm_l[k])
                assert(T.luminance(cool_l[k]) < 0.78, "luminância Anti-VGA estourada em cool." .. k .. "=" .. cool_l[k])
            end
            assert(T.contrast(warm_l.text, warm_l.surface) >= 7.0, "contraste texto/superfície claro insuficiente")

            -- 3. Intensidade dinâmica Sóbrio ↔ Vivo pela saturação do wallpaper
            local _, v_sober = T.derive_zenith("#8c837a", true, "auto")
            local _, v_mid = T.derive_zenith("#6f99bd", true, "auto")
            local _, v_vivid = T.derive_zenith("#fcbc00", true, "auto")
            assert(v_sober < 0.15, "wallpaper sóbrio deve gerar baixa vivacidade: " .. tostring(v_sober))
            assert(v_mid > 0.2 and v_mid < 0.85, "wallpaper médio deve interpolar suavemente: " .. tostring(v_mid))
            assert(v_vivid > 0.9, "wallpaper vivo deve gerar alta vivacidade: " .. tostring(v_vivid))
            assert(warm_v > 0.5 and cool_v > 0.5)

            -- 4. Integração via Store + Matte Velvet gradient sem arco-íris aurora
            Zenith.Theme = function() return { background = "#191206F2", on_surface = "#f5efe6", primary = "#fcbc00" } end
            Store.set("appearance.palette", "zenith")
            Store.set("appearance.tone", "auto")
            Store.set("appearance.surface_style", "matte_velvet")
            Store.set("appearance.darkMode", false)
            assert(T.source == "zenith" and T.surface_style == "matte_velvet")
            assert(T.luminance(T.surface) < 0.78, "Zenith Claro ao vivo deve respeitar teto Anti-VGA")
            local g_acc = T.gradient("accent")
            assert(g_acc.from == g_acc.to, "Matte Velvet deve usar preenchimento tonal limpo sem aurora")

            Store.set("appearance.tone", "sober")
            assert(T.tone_vibrancy == 0)
            Store.set("appearance.tone", "vibrant")
            assert(T.tone_vibrancy == 1)

            return string.format("%s|%s|%.2f|%.2f", T.source, T.surface_style, v_sober, v_vivid)
        "##).eval().unwrap();
        assert!(summary.starts_with("zenith|matte_velvet|"), "{}", summary);
    }

    #[test]
    fn test_appearance_page_and_sidebar_entry() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let ids: String = runtime.lua.load(format!(r#"{}{}
            Store.set("ui.settings.category", "appearance")
            Store.set("ephemeral:settings.acc.appearance_palette_source", true)
            Store.set("ephemeral:settings.acc.appearance_palette_swatches", true)
            local root = Zenith.import("settings/init")()
            local found = {{}}
            for _, id in ipairs({{ "nav_item_appearance", "page_appearance_settings", "appearance_swatches", "chip_accent_auto", "chip_accent_teal", "chip_appearance_mode_true", "chip_appearance_palette_catppuccin" }}) do
                if find_id(root, id) then table.insert(found, id) end
            end
            -- Clique no destaque grava o nome (resolvido por modo em core/theme)
            find_id(root, "chip_accent_teal").on_click()
            return table.concat(found, ",") .. "|" .. tostring(Store.get("appearance.accentColor", ""))"#, WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        assert_eq!(
            ids,
            "nav_item_appearance,page_appearance_settings,appearance_swatches,chip_accent_auto,chip_accent_teal,chip_appearance_mode_true,chip_appearance_palette_catppuccin|teal"
        );
    }

    #[test]
    fn test_concave_svgs_split_alpha_and_flush_corners() {
        // resvg não lê "#rrggbbaa": o alfa da superfície vira fill-opacity; formas coladas à tela usam
        // raio por canto (sem margem negativa)
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r##"{}{}
            Zenith.Theme = function() return {{ background = "#13121cF2", surface = "#13121cCC", on_surface = "#e4e0ef", primary = "#c4c0ff" }} end
            Zenith.import("bar/formats").apply(Store, "split_notches")
            local bar = Zenith.import("bar/init")()
            local svgs, bad = 0, 0
            walk(bar, function(n)
                if type(n.src) == "string" and string.find(n.src, "<svg", 1, true) then
                    if string.find(n.src, "#%x%x%x%x%x%x%x%x'") then bad += 1 end
                    if not string.find(n.src, "viewBox='0 0 24 24'", 1, true) then
                        svgs += 1
                        if not string.find(n.src, "fill%-opacity") then bad += 1 end
                    end
                end
            end)
            local negative = 0
            walk(bar, function(n) if type(n.margin) == "table" and ((n.margin.top or 0) < 0 or (n.margin.bottom or 0) < 0) then negative += 1 end end)
            Zenith.import("bar/formats").apply(Store, "notch_hugger")
            local capsule = find_id(Zenith.import("bar/init")(), "zenith_bar_inner_capsule")
            return string.format("%d,%d,%d,%s", svgs, bad, negative, tostring(capsule.border_radius.top))"##,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        let parts: Vec<&str> = out.split(',').collect();
        assert!(parts[0].parse::<i64>().unwrap() > 0, "split_notches desenha orelhas SVG");
        assert_eq!(&parts[1..], &["0", "0", "0"], "SVG sem hex de 8 dígitos; sem margem negativa; topo reto");
    }

    #[test]
    fn test_network_overlay_dedupes_and_asks_password_inline() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let src = std::fs::read_to_string(format!("{}/../../config/zenith/overlays/Network.luau", env!("CARGO_MANIFEST_DIR"))).unwrap();
        let out: String = runtime.lua.load(format!(r#"{}{}
            local connected_to = nil
            Zenith.Services.WifiEnabled = function() return true end
            Zenith.Services.ConnectWifi = function(ssid, pw) connected_to = ssid .. "|" .. tostring(pw) end
            Zenith.Services.WifiScan = function() return {{
                {{ ssid = "Casa", signal = 40, security = "WPA2", in_use = false }},
                {{ ssid = "Casa", signal = 80, security = "WPA2", in_use = true }},
                {{ ssid = "Cafe", signal = 60, security = "", in_use = false }},
                {{ ssid = "Vizinho", signal = 30, security = "WPA2", in_use = false }},
                {{ ssid = "", signal = 90, security = "", in_use = false }},
            }} end
            Store.set("ui.network.password_for", "")
            local win = (function() {} end)()
            local rows = 0
            walk(win, function(n) if type(n.id) == "string" and string.find(n.id, "network_item_", 1, true) then rows += 1 end end)
            -- Rede aberta conecta direto; protegida abre a senha na linha
            find_id(win, "network_item_2").on_click()
            local open_net = connected_to
            find_id(win, "network_item_3").on_click()
            local pending = Store.get("ui.network.password_for", "")
            local win2 = (function() {} end)()
            local input = find_id(win2, "network_password_input")
            input.on_submit("s3nha")
            return table.concat({{ tostring(rows), open_net, pending, tostring(input.secret), connected_to, tostring(win2.focus) }}, ",")"#,
            WIDGET_MOCKS, TREE_PROBE, src, src)).eval().unwrap();
        // 3 SSIDs (duplicado e vazio fora), conectada primeiro; senha mascarada; Enter conecta e foca o campo
        assert_eq!(out, "3,Cafe|nil,Vizinho,true,Vizinho|s3nha,network_password_input");
    }

    #[test]
    fn test_network_and_bluetooth_widgets_open_their_menus() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}
            Store.set("bar.network.enabled", true) Store.set("bar.bluetooth.enabled", true)
            local net = Zenith.import("bar/network")({{}})
            local bt = Zenith.import("bar/bluetooth")({{}})
            return table.concat({{ net.on_click, net.on_middle_click, bt.on_click, bt.on_middle_click }}, ",")"#, WIDGET_MOCKS)).eval().unwrap();
        assert_eq!(out, "popup:toggle:Network,wifi:toggle,popup:toggle:Bluetooth,bluetooth:toggle");
    }

    #[test]
    fn test_bar_hides_slot_guides_and_empty_islands_when_configured() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let (guides_configured, center_children, guides_empty): (i64, i64, i64) = runtime.lua.load(format!(r#"{}{}
            local Registry = Zenith.import("bar/widgets")
            local function count_guides(root)
                -- Guia de vaga: 3 caixinhas sem id (ponto, traço, ponto) com opacidade
                local c = 0
                walk(root, function(n)
                    if type(n.children) == "table" and #n.children == 3 and n.id == nil then
                        local a = n.children[1]
                        if type(a) == "table" and a.width == 4 and a.height == 4 then c += 1 end
                    end
                end)
                return c
            end
            for _, def in ipairs(Registry.list) do Store.set("bar." .. def.id .. ".enabled", false) end
            Store.set("bar.clock.enabled", true) Store.set("bar.clock.position", "left")
            local bar = Zenith.import("bar/init")()
            local configured = count_guides(bar)
            -- Centro sem widget visível: contêiner 0×0 (sem ilha vazia)
            local center = find_id(bar, "bar_cluster_center_container")
            local center_w = if center and center.width == 0 then 0 else 1
            Store.set("bar.clock.enabled", false)
            local empty = count_guides(Zenith.import("bar/init")())
            return configured, center_w, empty"#, WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        assert_eq!(guides_configured, 0, "barra configurada não desenha guias de vaga");
        assert_eq!(center_children, 0, "seção vazia não desenha ilha");
        assert!(guides_empty > 0, "barra sem nenhum widget mostra os guias (clean slate)");
    }

    #[test]
    fn test_settings_registry_navigation_search_and_fallback_pages() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}{}
            local Registry = Zenith.import("settings/registry")
            local Widgets = Zenith.import("bar/widgets")
            local Settings = Zenith.import("settings/init")
            -- Todo item do registro aparece na sidebar quando seu domínio está ativo
            local missing = {{}}
            for _, c in ipairs(Registry.all()) do
                Store.set("ui.settings.category", c.id)
                local root = Settings()
                if not find_id(root, "nav_item_" .. c.id) then table.insert(missing, c.id) end
            end
            Store.set("ui.settings.category", "bar")
            -- Busca sem acento: "bateria" acha Bateria e não Volume; termo inexistente mostra o vazio
            Store.set("ephemeral:settings.search", "BATERIA")
            local found = Settings()
            local search = tostring(find_id(found, "nav_item_battery") ~= nil) .. tostring(find_id(found, "nav_item_volume") ~= nil)
            Store.set("ephemeral:settings.search", "xyzzy")
            local empty = find_id(Settings(), "settings_search_empty") ~= nil
            Store.set("ephemeral:settings.search", "")
            -- Widget novo sem página dedicada: página genérica + cartão comum de estilo/ações
            table.insert(Widgets.list, {{ id = "custom_probe", label = "Sonda", icon = "x", default_position = "right", default_slot = 1, module = "bar/disk" }})
            Store.set("ui.settings.category", "custom_probe")
            local auto = Settings()
            local auto_ok = find_id(auto, "settings_page_custom_probe") ~= nil and find_id(auto, "card_custom_probe_widget_options") ~= nil
            table.remove(Widgets.list)
            -- Página quebrada vira cartão de erro; o menu continua de pé
            table.insert(Registry.general, {{ id = "broken_probe", icon = "x", label = "Quebrada", breadcrumb = "Quebrada", module = "settings/pages/__inexistente__", prefixes = {{}} }})
            Store.set("ui.settings.category", "broken_probe")
            local broken = Settings()
            local broken_ok = find_id(broken, "settings_page_error_broken_probe") ~= nil and find_id(broken, "settings_domain_barra") ~= nil
            table.remove(Registry.general)
            return table.concat(missing, ",") .. "|" .. search .. "|" .. tostring(empty) .. "|" .. tostring(auto_ok) .. "|" .. tostring(broken_ok)"#,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        assert_eq!(out, "|truefalse|true|true|true");
    }

    #[test]
    fn test_widget_style_and_action_overrides_apply_via_frame() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}{}
            Store.set("bar.tooltips", true)
            local Volume = Zenith.import("bar/volume")
            local function root() return find_id(Volume({{ widget_bg = false }}), "zenith_volume_widget") end
            local base = root()
            assert(base.tooltip ~= nil, "tooltip base deve existir com bar.tooltips = true")
            local default_right = type(base.on_right_click)
            Store.set("bar.volume.actions.right_click", "popup:toggle:Audio")
            Store.set("bar.volume.actions.middle_click", "none")
            Store.set("bar.volume.actions.click", "custom")
            Store.set("bar.volume.actions.click_command", "pavucontrol")
            Store.set("bar.volume.style.background", "on")
            Store.set("bar.volume.style.tooltip", false)
            local o = root()
            return table.concat({{ default_right, tostring(o.on_right_click), tostring(o.on_middle_click), tostring(o.on_click),
                tostring(o.background ~= "transparent"), tostring(o.tooltip) }}, ",")"#,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        // Padrão Quickshell: botão direito = mudo da saída (função Luau)
        assert_eq!(out, "function,popup:toggle:Audio,nil,cmd:pavucontrol,true,nil");
    }

    #[test]
    fn test_widget_reorder_within_slot_changes_mount_order() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}{}
            local Widgets = Zenith.import("bar/widgets")
            local function order()
                local ids = {{}}
                for _, d in ipairs(Widgets.slot_members("right", 2)) do table.insert(ids, d.id) end
                return table.concat(ids, " ")
            end
            local before = order()
            Widgets.move("battery", -1)
            local after = order()
            -- Renumerada 1..n: o mesmo movimento repetido no topo não deriva
            Widgets.move("battery", -1)
            local stable = order()
            -- Cartão de alocação mostra as setas (a primeira posição não sobe)
            Store.set("ui.settings.bar_tab", "clusters")
            local page = Zenith.import("settings/pages/bar")()
            local up = find_id(page, "btn_battery_order_up")
            return before .. "|" .. after .. "|" .. stable .. "|" .. tostring(up ~= nil and up.on_click == nil)"#,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        let parts: Vec<&str> = out.split('|').collect();
        let pos = |s: &str, id: &str| s.split(' ').position(|x| x == id).unwrap();
        // Vaga direita 2 (layout Quickshell): network volume battery ...
        assert!(pos(parts[0], "volume") < pos(parts[0], "battery"), "{}", out);
        assert!(pos(parts[1], "battery") < pos(parts[1], "volume"), "{}", out);
        assert_eq!(pos(parts[2], "battery"), 0, "{}", out);
        assert_eq!(parts[3], "true", "primeiro da vaga não tem 'subir'");
    }

    #[test]
    fn test_settings_reset_page_system_page_and_sync() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}{}
            local Settings = Zenith.import("settings/init")
            local base = Store.get("bar.battery.low_threshold", 0)
            Store.set("bar.battery.low_threshold", 30)
            Store.set("ui.settings.category", "battery")
            local root = Settings()
            local marked = find_id(root, "nav_modified_battery") ~= nil
            -- Restaurar página: 1º clique arma, 2º (re-render) executa
            find_id(root, "settings_reset_page_btn").on_click()
            find_id(Settings(), "settings_reset_page_btn").on_click()
            local restored = Store.get("bar.battery.low_threshold", 0) == base
            local gone = find_id(Settings(), "settings_reset_page_btn") == nil
            -- Sistema lista a chave alterada e salvar promove para o config.json (isolado)
            Store.set("overlays.osd.timeout_ms", 4000)
            Store.set("ui.settings.category", "system")
            local sys = Settings()
            local listed = find_id(sys, "system_override_row_1") ~= nil and find_id(sys, "btn_system_sync") ~= nil
            find_id(sys, "btn_system_sync").on_click()
            local o = Store.overrides()
            local synced = next(o) == nil and Store.get("overlays.osd.timeout_ms", 0) == 4000
            return table.concat({{ tostring(marked), tostring(restored), tostring(gone), tostring(listed), tostring(synced) }}, ",")"#,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        assert_eq!(out, "true,true,true,true,true");
    }

    #[test]
    fn test_isolated_runtime_never_spawns_processes() {
        // Marcador em arquivo: se spawn rodasse de verdade, o `touch` criaria o arquivo
        let marker = std::env::temp_dir().join(format!("zenith_isolated_spawn_{}", std::process::id()));
        let _ = std::fs::remove_file(&marker);
        let runtime = LuauRuntime::new_isolated().unwrap();
        let path = marker.to_string_lossy().to_string();
        runtime
            .lua
            .load(format!(r#"Zenith.spawn("touch", {{ "{0}" }}, 1000); Zenith.exec("touch", {{ "{0}" }})"#, path))
            .exec()
            .unwrap();
        std::thread::sleep(std::time::Duration::from_millis(300));
        assert!(!marker.exists(), "LuauRuntime::new_isolated() não pode lançar processos externos");
    }

    #[test]
    fn test_every_settings_control_runs_without_breaking_the_menu() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}{}
            -- Os controles são acionados de verdade; spawn/exec já são inertes em LuauRuntime::new_isolated()
            assert(Zenith.spawn("true"):andThen(function(r) return r end) ~= nil)
            local Registry = Zenith.import("settings/registry")
            local Settings = Zenith.import("settings/init")
            local failures, fired = {{}}, 0
            local function error_page(root)
                local bad = nil
                walk(root, function(n) if type(n.id) == "string" and string.find(n.id, "^settings_page_error_") then bad = n.id end end)
                return bad
            end
            -- Prévias renderizam widgets/overlays reais: ações deles podem rodar comandos de verdade
            local function skip(n)
                local id = tostring(n.id or "")
                return id == "bar_live_preview_container" or string.find(id, "_showcase_banner$") ~= nil or string.find(id, "^preview_overlay_") ~= nil
            end
            local function handlers(root)
                local out = {{}}
                local function visit(n)
                    if type(n) ~= "table" or skip(n) then return end
                    for _, f in ipairs({{ "on_click", "on_right_click", "on_middle_click", "on_change", "on_submit", "on_drop" }}) do
                        if type(n[f]) == "function" then table.insert(out, {{ id = tostring(n.id), f = f, fn = n[f] }}) end
                    end
                    if type(n.children) == "table" then for _, c in ipairs(n.children) do visit(c) end end
                end
                visit(root)
                return out
            end
            local ARG = {{ on_change = "1", on_submit = "teste", on_drop = "volume" }}
            local seen, i = {{}}, 1
            while true do
                local all = Registry.all()
                local cat = all[i]
                if not cat then break end
                i += 1
                if not seen[cat.id] then
                    seen[cat.id] = true
                    for _, tab in ipairs(if cat.id == "bar" then {{ "formats", "geometry", "clusters", "behavior" }} else {{ "" }}) do
                        local function go()
                            Store.set("ephemeral:settings.search", "")
                            Store.set("ui.settings.category", cat.id)
                            if tab ~= "" then Store.set("ui.settings.bar_tab", tab) end
                        end
                        go()
                        local root = Settings()
                        local e = error_page(root)
                        if e then table.insert(failures, cat.id .. ": " .. e) end
                        for _, h in ipairs(handlers(root)) do
                            local ok, err = pcall(h.fn, ARG[h.f])
                            fired += 1
                            if not ok then table.insert(failures, cat.id .. "/" .. h.id .. "." .. h.f .. ": " .. tostring(err)) end
                            local ok2, after = pcall(Settings)
                            if not ok2 then
                                table.insert(failures, "render após " .. cat.id .. "/" .. h.id .. ": " .. tostring(after))
                            elseif error_page(after) then
                                table.insert(failures, "após " .. cat.id .. "/" .. h.id .. ": " .. tostring(error_page(after)))
                            end
                            go()
                        end
                    end
                end
            end
            return tostring(#failures) .. "|" .. tostring(fired) .. "|" .. table.concat(failures, "\n")"#,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        let parts: Vec<&str> = out.splitn(3, '|').collect();
        eprintln!("varredura: {} controles acionados", parts[1]);
        assert_eq!(parts[0], "0", "controles com erro:\n{}", parts[2]);
        assert!(parts[1].parse::<usize>().unwrap() > 300, "varredura acionou poucos controles: {}", parts[1]);
    }

    #[test]
    fn test_settings_fixes_single_undo_steps_and_canonical_keys() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r##"{}{}
            local Settings = Zenith.import("settings/init")
            local C = Zenith.import("settings/components")
            local r = {{}}
            -- Segundos: uma chave, um passo; "Restaurar página" de Hora e Data zera também o sinal do engine
            Store.set("ui.settings.category", "clock")
            find_id(Settings(), "toggle_clock_seconds").on_click()
            table.insert(r, tostring(Store.get("bar.clock.show_seconds") == true and Store.get("secondPrecision") == true))
            Store.undo()
            table.insert(r, tostring(Store.get("bar.clock.show_seconds") == false))
            -- Ampliação do dock vive sob dock.* (conta na página e restaura com ela)
            Store.set("ui.settings.category", "dock")
            Store.set("dock.enabled", true)
            find_id(Settings(), "toggle_dock_magnification").on_click()
            table.insert(r, tostring(Store.get("dock.magnification") == false and Store.overrides()["dock.magnification"] == false))
            -- Arredondamento: topo e base num passo; pílula − passo volta a raio real
            Store.set("ui.settings.category", "bar")
            Store.set("ui.settings.bar_tab", "geometry")
            find_id(Settings(), "stepper_bar_radius_quick_999").on_click()
            find_id(Settings(), "stepper_bar_radius_dec").on_click()
            table.insert(r, tostring(Store.get("bar.geometry.radius_top") == 32 and Store.get("bar.geometry.radius_bottom") == 32))
            Store.undo()
            table.insert(r, tostring(Store.get("bar.geometry.radius_top") == 999 and Store.get("bar.geometry.radius_bottom") == 999))
            -- Cor própria da borda conta como alteração da Barra
            Store.set("bar.border_color_custom", "#ff0000")
            table.insert(r, tostring(Store.modified_count(Zenith.import("settings/registry").get("bar").prefixes) > 0))
            -- Sistema lista TODAS as chaves alteradas (sem teto)
            for n = 1, 20 do Store.set("bar.custom_probe_" .. n, n) end
            Store.set("ui.settings.category", "system")
            local count = 0
            walk(Settings(), function(n) if type(n.id) == "string" and string.find(n.id, "^system_override_row_") then count += 1 end end)
            table.insert(r, tostring(count >= 20))
            -- Confirmação vencida não executa (render antigo armado)
            local ran = false
            Store.set("ephemeral:settings.confirm", "probe_btn")
            Store.set("ephemeral:settings.confirm_at", os.time())
            local armed = C.confirm_button("probe_btn", "x", "Teste", function() ran = true end)
            Store.set("ephemeral:settings.confirm_at", os.time() - 60)
            armed.on_click()
            table.insert(r, tostring(not ran))
            -- Página de widget com módulo inválido mostra erro (não cai calada na página genérica)
            local Widgets = Zenith.import("bar/widgets")
            table.insert(Widgets.list, {{ id = "broken_page_probe", label = "Sonda", icon = "x", default_position = "right", default_slot = 1, module = "bar/disk", page = "core/theme" }})
            Store.set("ui.settings.category", "broken_page_probe")
            table.insert(r, tostring(find_id(Settings(), "settings_page_error_broken_page_probe") ~= nil))
            table.remove(Widgets.list)
            return table.concat(r, ",")"##,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        assert_eq!(out, "true,true,true,true,true,true,true,true,true");
    }

    #[test]
    fn test_overlays_read_settings_options() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let read = |name: &str| std::fs::read_to_string(format!("{}/../../config/zenith/overlays/{}.luau", env!("CARGO_MANIFEST_DIR"), name)).unwrap();
        // OSD: prazo e lado configuráveis
        let osd = runtime
            .eval_ui(&format!("{}\nStore.set(\"overlays.osd.timeout_ms\", 4000)\nStore.set(\"overlays.osd.side\", \"left\")\n{}", WIDGET_MOCKS, read("OSD")))
            .unwrap();
        let meta = osd.window_meta().unwrap();
        assert_eq!(meta.auto_close_ms, Some(4000));
        assert!(meta.anchor_left && !meta.anchor_right, "OSD à esquerda");
        // Toast: prazo normal configurável
        let toast = runtime
            .eval_ui(&format!("{}\nStore.set(\"notifications.toast_timeout_ms\", 15000)\nZenith.Services.Notifications = function() return {{ {{ id = 1, app_name = \"App\", summary = \"Oi\", body = \"\", urgency = 1 }} }} end\n{}", WIDGET_MOCKS, read("Toast")))
            .unwrap();
        assert_eq!(toast.window_meta().unwrap().auto_close_ms, Some(15000));
        // Calendário: semana a partir de segunda (última coluna = domingo)
        let cal: String = runtime.lua.load(format!(r#"{}{}
            local function header(start)
                Store.set("overlays.calendar.week_start", start)
                local win = (function() {} end)()
                local letters = {{}}
                walk(win, function(n) if n.text and #tostring(n.text) == 1 and string.find(tostring(n.text), "^[DSTQ]$") then table.insert(letters, n.text) end end)
                return table.concat(letters, "", 1, 7)
            end
            return header("sunday") .. "|" .. header("monday")"#, WIDGET_MOCKS, TREE_PROBE, read("Calendar"))).eval().unwrap();
        assert_eq!(cal, "DSTQQSS|STQQSSD");
        // Energia: sem confirmação a ação é direta; comando de bloqueio e perfis configuráveis
        let power: String = runtime.lua.load(format!(r#"{}{}
            Store.set("overlays.power.confirm", false)
            Store.set("overlays.power.lock_command", "swaylock -f")
            Store.set("overlays.power.show_profiles", false)
            local win = (function() {} end)()
            return table.concat({{ tostring(find_id(win, "power_reboot").on_click), tostring(find_id(win, "power_lock").on_click),
                tostring(find_id(win, "power_profile_balanced") ~= nil) }}, ",")"#, WIDGET_MOCKS, TREE_PROBE, read("Power"))).eval().unwrap();
        assert_eq!(power, "power:reboot,cmd:swaylock -f,false");
    }

    #[test]
    fn test_new_settings_pages_evaluate() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        for category in ["overlays", "system", "weather", "clock"] {
            runtime
                .eval_ui(&format!("{}\nStore.set(\"ui.settings.category\", \"{}\")\nreturn Zenith.import(\"settings/init\")()", WIDGET_MOCKS, category))
                .unwrap_or_else(|e| panic!("settings com categoria {} falhou: {:?}", category, e));
        }
    }

    #[test]
    fn test_store_undo_redo_coalesces_batches_and_restores_resets() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}
            local Formats = Zenith.import("bar/formats")
            local base_h = Store.get("bar.geometry.height", 0)
            local base_v = Store.get("bar.volume.scroll_step", 0)
            -- Arraste de slider: vários sets da mesma chave em ≤ 1 s = um passo só
            Store.set("bar.volume.scroll_step", 6)
            Store.set("bar.volume.scroll_step", 7)
            Store.set("bar.volume.scroll_step", 8)
            Store.set("ui.settings.category", "volume") -- estado de UI não entra no histórico
            Store.undo()
            local coalesced = Store.get("bar.volume.scroll_step", 0) == base_v
            Store.redo()
            local redone = Store.get("bar.volume.scroll_step", 0) == 8
            local base_preset = Store.get("bar.format_preset", "")
            local target_preset = if base_preset == "compact" then "floating" else "compact"
            -- Aplicar formato é um lote rotulado
            Formats.apply(Store, target_preset)
            local label = Formats.get(target_preset).name
            local label_ok = Store.last_change().label == ("Formato " .. label)
            Store.undo()
            local preset_back = Store.get("bar.geometry.height", 0) == base_h and Store.get("bar.format_preset", "") == base_preset
            -- Restaurar página (reset de prefixo) também é desfazível
            Store.reset("bar.volume")
            local reset_ok = Store.get("bar.volume.scroll_step", 0) == base_v
            Store.undo()
            local reset_undone = Store.get("bar.volume.scroll_step", 0) == 8
            -- Voltar ao valor do config.json não deixa override (página deixa de contar como modificada)
            Store.set("bar.volume.scroll_step", base_v)
            local pruned = Store.overrides()["bar.volume.scroll_step"] == nil
            return table.concat({{ tostring(coalesced), tostring(redone), tostring(label_ok), tostring(preset_back), tostring(reset_ok), tostring(reset_undone), tostring(pruned) }}, ",")"#,
            WIDGET_MOCKS)).eval().unwrap();
        assert_eq!(out, "true,true,true,true,true,true,true");
    }

    #[test]
    fn test_profiles_save_load_and_undo_via_store() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}
            Store.set("bar.geometry.height", 44)
            local saved = Store.save_profile("trabalho")
            Store.set("bar.geometry.height", 28)
            Store.set("appearance.darkMode", false)
            local list = table.concat(Store.profiles(), ",")
            local loaded = Store.load_profile("trabalho")
            local applied = Store.get("bar.geometry.height", 0) == 44 and Store.get("appearance.darkMode", false) == true
            Store.undo() -- aplicar perfil é um passo desfazível
            local undone = Store.get("bar.geometry.height", 0) == 28 and Store.get("appearance.darkMode", true) == false
            local bad = Store.save_profile("../x")
            return table.concat({{ tostring(saved), list, tostring(loaded), tostring(applied), tostring(undone), tostring(bad), tostring(Store.delete_profile("trabalho")) }}, ",")"#,
            WIDGET_MOCKS)).eval().unwrap();
        assert_eq!(out, "true,trabalho,true,true,true,false,true");
    }

    #[test]
    fn test_custom_widget_instances_render_and_appear_in_settings() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}{}
            local Widgets = Zenith.import("bar/widgets")
            local Registry = Zenith.import("settings/registry")
            local id = Widgets.add_custom()
            Store.set("bar." .. id .. ".label", "Uptime")
            Store.set("ephemeral:custom." .. id .. ".output", "up 3 hours")
            Store.set("ephemeral:custom." .. id .. ".next_run", os.time() + 999) -- não dispara o comando no teste
            local node = Zenith.import("bar/custom")({{}}, id)
            local texts = {{}}
            walk(node, function(n) if n.text then table.insert(texts, tostring(n.text)) end end)
            local in_bar = false
            for _, n in ipairs(Widgets.render_at("right", 1, {{}})) do
                if n.id == "zenith_" .. id .. "_widget" then in_bar = true end
            end
            local cat = Registry.get(id)
            Store.set("ui.settings.category", id)
            local page = Zenith.import("settings/init")()
            local page_ok = find_id(page, "settings_page_" .. id) ~= nil and find_id(page, "card_" .. id .. "_widget_options") ~= nil
                and find_id(page, "nav_item_" .. id) ~= nil
            Widgets.remove_custom(id)
            local removed = Widgets.get(id) == nil and Store.get("bar." .. id .. ".command", nil) == nil
            Store.undo()
            local restored = Widgets.get(id) ~= nil and Store.get("bar." .. id .. ".label", "") == "Uptime"
            return table.concat({{ id, table.concat(texts, "|"), tostring(in_bar), tostring(cat and cat.label), tostring(page_ok), tostring(removed), tostring(restored) }}, ",")"#,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        assert_eq!(out, "custom_1,󰘦|up 3 hours,true,Uptime,true,true,true");
    }

    #[test]
    fn test_drag_board_place_and_hide_targets() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r#"{}{}
            local C = Zenith.import("settings/components")
            local Widgets = Zenith.import("bar/widgets")
            local board = C.drag_board()
            local chip = find_id(board, "board_chip_volume")
            local slot = find_id(board, "board_slot_left_3")
            local ok_ids = chip ~= nil and chip.drag_id == "volume" and type(slot.on_drop) == "function"
            -- Soltar o volume na vaga esquerda 3
            slot.on_drop("volume")
            local _, pos, s = Widgets.placement(Widgets.get("volume"))
            -- Soltar sobre a ficha da janela (esquerda 2) insere antes dela
            find_id(C.drag_board(), "board_chip_window").on_drop("battery")
            local order = {{}}
            for _, d in ipairs(Widgets.slot_members("left", 2)) do table.insert(order, d.id) end
            -- Ocultos desliga; arrastar de volta liga
            find_id(C.drag_board(), "board_slot_hidden").on_drop("battery")
            local hidden = Store.get("bar.battery.enabled", true) == false and find_id(C.drag_board(), "board_chip_battery") ~= nil
            find_id(C.drag_board(), "board_slot_center_1").on_drop("battery")
            local back = Store.get("bar.battery.enabled", false) == true
            return table.concat({{ tostring(ok_ids), pos .. s, table.concat(order, " "), tostring(hidden), tostring(back) }}, ",")"#,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        assert_eq!(out, "true,left3,battery window,true,true");
    }

    #[test]
    fn test_settings_keys_slider_color_picker_and_overlay_previews() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r##"{}{}
            local Settings = Zenith.import("settings/init")
            Store.set("ui.settings.category", "appearance")
            local root = Settings()
            -- Slider: valor chega como string do engine e é arredondado ao passo
            find_id(root, "slider_appearance_ui_scale_slider").on_change("1.2371")
            local scaled = Store.get("appearance.uiScale", 0)
            -- Seletor de cor: hex curto normalizado; a cor vira o destaque
            find_id(root, "appearance_accent_picker_hex").on_submit("#0F8")
            local accent = Store.get("appearance.accentColor", "")
            -- Atalhos: Ctrl+Z desfaz o hex; PageDown vai para a próxima categoria; Ctrl+F foca a busca
            local undo = __zenith_on_key("Settings", "z", {{ ctrl = true }})
            local after_undo = Store.get("appearance.accentColor", "")
            __zenith_on_key("Settings", "PageDown", {{}})
            local next_cat = Store.get("ui.settings.category", "")
            local focus = __zenith_on_key("Settings", "f", {{ ctrl = true }})
            local in_input = __zenith_on_key("Settings", "z", {{ ctrl = true, input = true }})
            -- Cabeçalho mostra Desfazer depois de uma mudança
            Store.set("bar.opacity", 0.8)
            local undo_btn = find_id(Settings(), "settings_undo_btn") ~= nil
            -- Prévias: faixa compacta ao vivo em Settings + Overlay.preview("Power") inerte
            Store.set("ui.settings.category", "overlays")
            local page = Settings()
            local osd = find_id(page, "preview_overlay_osd")
            local Overlay = Zenith.import("core/overlay")
            local power_prev = Overlay.preview("Power")
            local power_btn = find_id(power_prev, "power_reboot")
            local window = Zenith.import("overlays/OSD")
            return table.concat({{ tostring(scaled), accent, tostring(undo), tostring(after_undo), next_cat, tostring(focus), tostring(in_input),
                tostring(undo_btn), tostring(osd ~= nil and osd.children[2].__type ~= "Window"), tostring(power_btn ~= nil and power_btn.on_click == nil),
                tostring(window.ui_scale) }}, ",")"##,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        // Último campo: o OSD (overlay real) já segue appearance.uiScale definido pelo slider
        assert_eq!(out, "1.25,#00ff88,true,auto,bar,focus:settings_search_input,nil,true,true,true,1.25");
    }

    #[test]
    fn test_bar_border_custom_color_resolves_named_and_hex() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let out: String = runtime.lua.load(format!(r##"{}{}
            local Theme = Zenith.import("core/theme")
            Store.set("appearance.palette", "catppuccin")
            Store.set("appearance.darkMode", true)
            local named = Theme.resolve("teal", "x")
            local hex = Theme.resolve("#123456", "x")
            local bad = Theme.resolve("nada", "fallback")
            Store.set("bar.border_color_type", "custom")
            Store.set("bar.border_color_custom", "#abcdef")
            Store.set("ui.settings.bar_tab", "clusters")
            local page = Zenith.import("settings/pages/bar")()
            local picker = find_id(page, "bar_border_color_picker") ~= nil and find_id(page, "clusters_drag_board") ~= nil
            local storage = Zenith.Storage.get("ephemeral:theme.focus", "")
            return table.concat({{ named, hex, bad, tostring(picker), tostring(storage == Theme.primary) }}, ",")"##,
            WIDGET_MOCKS, TREE_PROBE)).eval().unwrap();
        assert_eq!(out, "#94e2d5,#123456,fallback,true,true");
    }

    #[test]
    fn test_trigger_click_notification_invoke_and_weather_refresh() {
        let runtime = LuauRuntime::new_isolated().unwrap();

        // 1. notification:invoke:<id> - valid ID
        let id = zenith_services::NotificationService::notify(
            "TestInvokeApp".into(),
            0,
            "".into(),
            "Title".into(),
            "Body".into(),
            vec![],
            1,
            5000,
        );
        assert!(id > 0);
        let active = zenith_services::NotificationService::list_active();
        assert!(active.iter().any(|n| n.id == id));

        assert!(runtime.trigger_click(&format!("notification:invoke:{}", id)).is_ok());

        let active_after = zenith_services::NotificationService::list_active();
        assert!(!active_after.iter().any(|n| n.id == id), "invoked notification must be dismissed/closed");
        assert_eq!(
            zenith_services::NotificationService::last_invoked(),
            Some((id, "default".to_string()))
        );

        // 2. notification:invoke with invalid IDs must not panic and succeed gracefully
        assert!(runtime.trigger_click("notification:invoke:").is_ok());
        assert!(runtime.trigger_click("notification:invoke:notanumber").is_ok());
        assert!(runtime.trigger_click("notification:invoke:-1").is_ok());
        assert!(runtime.trigger_click("notification:invoke:999999").is_ok());

        // 3. weather:refresh - triggers non-blocking cache invalidation
        let _ = zenith_services::WeatherService::snapshot();
        assert!(runtime.trigger_click("weather:refresh").is_ok());
        assert!(
            zenith_services::WeatherService::is_cache_stale(),
            "weather:refresh must mark weather cache as stale"
        );
        // Next poll clears the stale state
        let _ = zenith_services::WeatherService::snapshot();
        assert!(!zenith_services::WeatherService::is_cache_stale());

        // 4. Unknown/malformed weather action must not panic
        assert!(runtime.trigger_click("weather:refresh:xyz").is_ok());
        assert!(runtime.trigger_click("weather:unknown").is_ok());
    }

    #[test]
    fn test_bar_weather_and_toast_actions() {
        let runtime = LuauRuntime::new_isolated().unwrap();

        // 1. Bar weather widget default click and tooltip
        let weather = eval_widget(&runtime, r#"Store.set("bar.tooltips", true) Store.set("bar.weather.enabled", true)"#, "bar/weather");
        match weather {
            UiNode::Box { on_click, on_right_click, tooltip, .. } => {
                // Quickshell (BarWeatherStatus): clique abre o popup de clima; botão direito atualiza
                assert_eq!(on_click.as_deref(), Some("popup:toggle:Weather"), "bar/weather default click must open Weather");
                assert_eq!(on_right_click.as_deref(), Some("weather:refresh"), "bar/weather right click must refresh");
                let tip = tooltip.expect("tooltip must exist");
                assert!(tip.contains("botão direito para atualizar"), "bar/weather tooltip must explain refresh: {}", tip);
            }
            _ => panic!("weather widget must return Box"),
        }

        // 2. Toast overlay invokes notification ID on click
        let dir = format!("{}/../../config/zenith/overlays", env!("CARGO_MANIFEST_DIR"));
        let toast_src = std::fs::read_to_string(format!("{}/Toast.luau", dir)).unwrap();
        let toast_action: String = runtime.lua.load(format!(r##"{}{}
            Zenith.Services.Notifications = function()
                return {{ {{ id = 42, app_name = "Slack", summary = "Nova mensagem", body = "Olá!", urgency = 1 }} }}
            end
            local win = (function() {} end)()
            local card = find_id(win, "toast_card")
            return card and card.on_click or "none"
        "##, WIDGET_MOCKS, TREE_PROBE, toast_src)).eval().unwrap();
        assert_eq!(toast_action, "notification:invoke:42", "Toast must invoke notification 42");

        // 3. Actions catalog contains weather:refresh
        let has_weather_action: bool = runtime.lua.load(r#"
            local Actions = Zenith.import("core/actions")
            local a = Actions.get("weather:refresh")
            return a ~= nil and a.value == "weather:refresh"
        "#).eval().unwrap();
        assert!(has_weather_action, "core/actions must contain weather:refresh");
    }

    #[test]
    fn test_settings_window_fits_small_output() {
        let runtime = LuauRuntime::new_isolated().unwrap();

        // 1. Testa a lógica de geometria pura com diferentes resoluções e escalas
        let script = r#"
            local Geometry = Zenith.import("settings/geometry")

            -- Sem outputs (fallback): 1040x660, sidebar 246 (com rail), content 746
            local fallback = Geometry.calculate({})
            assert(fallback.width == 1040, "Fallback width must be 1040, got " .. tostring(fallback.width))
            assert(fallback.height == 660, "Fallback height must be 660, got " .. tostring(fallback.height))
            assert(fallback.sidebar_width == 246, "Fallback sidebar must be 246, got " .. tostring(fallback.sidebar_width))
            assert(fallback.content_width == 746, "Fallback content width must be 746, got " .. tostring(fallback.content_width))
            assert(fallback.is_compact == false, "Fallback must not be compact")

            -- Monitor compacto 800x600 (scale 1.0):
            -- width = 736, height = 528, sidebar = 206, content = 490
            local small = Geometry.calculate({ { width = 800, height = 600, focused = true } }, 1.0)
            assert(small.width == 736, "Small output width must be 736, got " .. tostring(small.width))
            assert(small.height == 528, "Small output height must be 528, got " .. tostring(small.height))
            assert(small.sidebar_width == 206, "Small output sidebar must be 206, got " .. tostring(small.sidebar_width))
            assert(small.content_width == 490, "Small output content width must be 490, got " .. tostring(small.content_width))
            assert(small.is_compact == true, "Small output must be compact (<900)")

            -- Monitor 1280x720 com scale 1.5:
            -- width = 785, height = 480, sidebar = 206, content = 539
            local scaled = Geometry.calculate({ { width = 1280, height = 720, focused = true } }, 1.5)
            assert(scaled.width == 785, "Scaled width must be 785, got " .. tostring(scaled.width))
            assert(scaled.height == 480, "Scaled height must be 480, got " .. tostring(scaled.height))
            assert(scaled.sidebar_width == 206, "Scaled sidebar must be 206, got " .. tostring(scaled.sidebar_width))
            assert(scaled.content_width == 539, "Scaled content width must be 539, got " .. tostring(scaled.content_width))
            assert(scaled.is_compact == true, "Scaled output must be compact (<900)")

            return true
        "#;
        let res: bool = runtime.lua.load(script).eval().unwrap();
        assert!(res, "Geometry calculation tests must succeed");

        // 2. Avalia Settings.luau simulando output pequeno via Zenith.outputs
        let dir = format!("{}/../../config/zenith/overlays", env!("CARGO_MANIFEST_DIR"));
        let settings_src = std::fs::read_to_string(format!("{}/Settings.luau", dir)).unwrap();
        let eval_script = format!(r##"{}{}
            Zenith.outputs = function()
                return {{ {{ id = 1, name = "eDP-1", width = 800, height = 600, focused = true }} }}
            end
            local win = (function()
                {}
            end)()
            assert(win.__type == "Window", "Settings must return Window")
            assert(win.width == 736, "Window width must adapt to 736, got " .. tostring(win.width))
            assert(win.height == 528, "Window height must adapt to 528, got " .. tostring(win.height))
            local root = win.children and win.children[1]
            assert(root ~= nil, "Window must contain root child")
            assert(root.id == "zenith_settings_window", "Root child must be zenith_settings_window")
            assert(root.width == 736, "zenith_settings_window width must be 736")
            assert(root.height == 528, "zenith_settings_window height must be 528")

            local sidebar = find_id(root, "settings_sidebar")
            assert(sidebar ~= nil, "settings_sidebar must exist")
            assert(sidebar.width == "100%", "Floating sheet settings_sidebar must fill wrapper, got " .. tostring(sidebar.width))
            assert(root.children[1].width == 206, "Compact floating sidebar wrapper must be 206, got " .. tostring(root.children[1].width))
            return "ok"
        "##, WIDGET_MOCKS, TREE_PROBE, settings_src);

        let out: String = runtime.lua.load(&eval_script).eval().unwrap();
        assert_eq!(out, "ok");
    }

    #[test]
    fn test_media_service_position_binding() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let script = r#"
            local pos = Zenith.Services.MediaPosition()
            if pos ~= nil then
                assert(type(pos) == "number", "MediaPosition() must return number when present")
            end
            local m = Zenith.Services.Media()
            assert(type(m) == "table", "Media() must return table")
            assert(type(m.length) == "number", "m.length must be number")
            assert(m.position == nil, "Media().position must be nil (isolated to MediaPosition)")
            return true
        "#;
        let ok: bool = runtime.lua.load(script).eval().unwrap();
        assert!(ok);
    }

    #[test]
    fn test_pomodoro_and_stopwatch_real_epoch_progression_and_notify() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let calendar_src = std::fs::read_to_string(concat!(
            env!("CARGO_MANIFEST_DIR"),
            "/../../config/zenith/overlays/Calendar.luau"
        ))
        .expect("read Calendar.luau");

        let eval_script = format!(
            r##"
            local spawned = {{}}
            Zenith.spawn = function(cmd, args, _timeout)
                table.insert(spawned, {{ cmd = cmd, args = args }})
                return {{ andThen = function() end }}
            end

            local Store = Zenith.import("core/store")
            local Pomo = Zenith.import("core/pomodoro")

            -- 1. Start Pomodoro with 42s remaining -> target_end_at anchored at os.time() + 42
            Pomo.set_mode(false, 42)
            Pomo.toggle()
            assert(Store.get("services.pomodoro.running", false) == true, "Pomodoro must be running")
            local target = tonumber(Store.get("services.pomodoro.target_end_at", 0)) or 0
            assert(target >= os.time() + 40, "target_end_at must be epoch + remaining")

            -- Simulate 12 seconds elapsed by shifting target_end_at back 12s
            Store.set("services.pomodoro.target_end_at", os.time() + 30)
            local st = Pomo.tick(false)
            assert(st.running == true, "Pomodoro still running")
            assert(st.remaining >= 29 and st.remaining <= 30, "remaining must decrement from epoch delta")

            -- Simulate timer reaching zero -> stops running and dispatches notify-send
            Store.set("services.pomodoro.target_end_at", os.time() - 1)
            local done_st = Pomo.tick(false)
            assert(done_st.running == false, "Pomodoro must stop at 0")
            assert(done_st.remaining == 0, "Pomodoro remaining must hit 0")
            assert(#spawned == 1 and spawned[1].cmd == "notify-send", "notify-send must fire on Pomodoro completion")

            -- 2. Stopwatch real epoch progression in Calendar.luau
            Store.set("ui.calendar.tab", 3)
            Store.set("ui.calendar.sw_running", true)
            Store.set("ui.calendar.sw_elapsed", 0)
            Store.set("ui.calendar.sw_started_at", os.time() - 65)

            local cal_fn = assert(loadstring([===[{calendar_src}]===]))
            local _win = cal_fn()
            local sw_elapsed = tonumber(Store.get("ui.calendar.sw_elapsed", 0)) or 0
            assert(sw_elapsed >= 64 and sw_elapsed <= 66, "Stopwatch sw_elapsed must advance via sw_started_at epoch, got " .. tostring(sw_elapsed))
            return "ok"
        "##
        );

        let res: String = runtime.lua.load(&eval_script).eval().expect("pomodoro/stopwatch epoch eval");
        assert_eq!(res, "ok");
    }

    #[test]
    fn test_pomodoro_ticks_never_pollute_undo_or_overrides_and_advance_signature() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let script = r#"
            local Store = Zenith.import("core/store")
            local Pomo = Zenith.import("core/pomodoro")
            local Widgets = Zenith.import("bar/widgets")

            local pomo_def = Widgets.get("pomodoro")
            assert(pomo_def ~= nil, "pomodoro widget must exist")

            -- Idle signature is stable ("idle")
            local sig_idle_1 = Widgets.signature(pomo_def, nil)
            local sig_idle_2 = Widgets.signature(pomo_def, nil)
            assert(sig_idle_1 == sig_idle_2, "idle pomodoro signature must be stable")

            -- Starting and ticking Pomodoro must NOT pollute undo history or Storage.overrides()
            Pomo.set_mode(false, 120)
            Pomo.toggle()
            Store.set("services.pomodoro.target_end_at", os.time() + 90)
            local st = Pomo.tick(false)
            assert(st.running == true and st.remaining >= 89, "pomodoro must tick via epoch")
            assert(Store.last_change() == nil, "pomodoro runtime state must never enter undo_stack")

            local ovr = Store.overrides()
            local ovr_services = type(ovr) == "table" and ovr.services or nil
            local ovr_pomo = type(ovr_services) == "table" and ovr_services.pomodoro or nil
            assert(ovr_pomo == nil, "pomodoro runtime state must stay ephemeral and out of overrides()")

            local sig_running = Widgets.signature(pomo_def, nil)
            assert(sig_running ~= sig_idle_1, "running pomodoro signature must differ from idle")
            return "ok"
        "#;
        let res: String = runtime.lua.load(script).eval().expect("pomodoro undo/override isolation");
        assert_eq!(res, "ok");
    }

    #[test]
    fn test_bar_tooltips_disabled_by_default() {
        fn collect_tooltips(node: &UiNode, out: &mut Vec<String>) {
            match node {
                UiNode::Box { tooltip, children, .. } => {
                    if let Some(tip) = tooltip {
                        out.push(tip.to_string());
                    }
                    children.iter().for_each(|c| collect_tooltips(c, out));
                }
                UiNode::Window { children, .. } => {
                    children.iter().for_each(|c| collect_tooltips(c, out));
                }
                _ => {}
            }
        }

        let runtime = LuauRuntime::new_isolated().unwrap();
        let extra_mocks = r#"
            Zenith.Services.Clients = function()
                return {
                    { address = "0x1", class = "kitty", title = "Terminal", focused = true },
                    { address = "0x2", class = "firefox", title = "Browser", focused = false },
                }
            end
            Zenith.Services.Usb = function()
                return { { name = "Pendrive", device = "/dev/sda1", size = "32 GB", mounted = true, mount_point = "/run/media/a" } }
            end
        "#;

        // 1. Padrão (bar.tooltips = false): Common.frame, workspaces, tray, taskbar e a barra inteira têm tooltip == None
        let frame_node = runtime
            .eval_ui(&format!(
                r#"{}
                local Common = Zenith.import("bar/common")
                return Common.frame("zenith_battery_widget", {{}}, {{ tooltip = "Bateria", children = {{}} }})"#,
                WIDGET_MOCKS
            ))
            .unwrap();
        let mut tips = Vec::new();
        collect_tooltips(&frame_node, &mut tips);
        assert!(tips.is_empty(), "Common.frame deve omitir tooltip por padrão: {:?}", tips);

        for (setup, module) in [
            (r#"Store.set("bar.workspaces.enabled", true)"#, "bar/workspaces"),
            (r#"Store.set("bar.tray.enabled", true)"#, "bar/tray"),
            (r#"Store.set("bar.taskbar.enabled", true)"#, "bar/taskbar"),
        ] {
            let node = runtime
                .eval_ui(&format!(
                    "{}\n{}\n{}\nreturn Zenith.import(\"{}\")({{}})",
                    WIDGET_MOCKS, extra_mocks, setup, module
                ))
                .unwrap_or_else(|e| panic!("{} falhou: {:?}", module, e));
            let mut widget_tips = Vec::new();
            collect_tooltips(&node, &mut widget_tips);
            assert!(
                widget_tips.is_empty(),
                "{} não deve emitir tooltips com bar.tooltips padrão (false): {:?}",
                module,
                widget_tips
            );
        }

        // Barra inteira (inclusive clock/control_center/usb que têm style.tooltip = true no config.json)
        let full_bar = runtime
            .eval_ui(&format!(
                r#"{}{}
                Store.set("bar.workspaces.enabled", true)
                Store.set("bar.tray.enabled", true)
                Store.set("bar.taskbar.enabled", true)
                Store.set("bar.clock.enabled", true)
                Store.set("bar.control_center.enabled", true)
                Store.set("bar.usb.enabled", true)
                return Zenith.import("bar/init")()"#,
                WIDGET_MOCKS, extra_mocks
            ))
            .unwrap();
        let mut bar_tips = Vec::new();
        collect_tooltips(&full_bar, &mut bar_tips);
        assert!(
            bar_tips.is_empty(),
            "barra inteira não deve ter tooltips por padrão: {:?}",
            bar_tips
        );

        // 2. Reativando via Store.set("bar.tooltips", true): Common.frame, workspaces, tray e taskbar voltam a emitir
        //    e o override por widget bar.<id>.style.tooltip = false continua funcionando
        let reenabled: String = runtime
            .lua
            .load(format!(
                r#"{}{}{}
                Store.set("bar.tooltips", true)
                local Common = Zenith.import("bar/common")
                local frame = Common.frame("zenith_battery_widget", {{}}, {{ tooltip = "Bateria", children = {{}} }})
                local ws = Zenith.import("bar/workspaces")({{}})
                local tray = Zenith.import("bar/tray")({{}})
                local task = Zenith.import("bar/taskbar")({{}})
                local ws_btn = find_id(ws, "workspace_btn_1")
                local tray_item = find_id(tray, "tray_item_1")
                local task_item = find_id(task, "taskbar_item_1")
                Store.set("bar.workspaces.style.tooltip", false)
                local ws_suppressed = find_id(Zenith.import("bar/workspaces")({{}}), "workspace_btn_1")
                -- Toggle nas Configurações e registro de prefixo
                Store.set("ui.settings.category", "bar")
                Store.set("ui.settings.bar_tab", "behavior")
                local bar_page = Zenith.import("settings/pages/bar")()
                local toggle = find_id(bar_page, "toggle_bar_tooltips")
                local has_prefix = Zenith.import("settings/registry").matches_key(
                    Zenith.import("settings/registry").get("bar"),
                    "bar.tooltips"
                )
                return table.concat({{
                    tostring(frame.tooltip),
                    tostring(ws_btn ~= nil and type(ws_btn.tooltip) == "string"),
                    tostring(tray_item and tray_item.tooltip),
                    tostring(type(task.tooltip) == "string" and task_item ~= nil and type(task_item.tooltip) == "string"),
                    tostring(ws_suppressed ~= nil and ws_suppressed.tooltip == nil),
                    tostring(toggle ~= nil),
                    tostring(has_prefix),
                }}, "|")"#,
                WIDGET_MOCKS, extra_mocks, TREE_PROBE
            ))
            .eval()
            .unwrap();
        assert_eq!(reenabled, "Bateria|true|Discord|true|true|true|true");
    }

    #[test]
    fn test_settings_hyprland_graceful_on_niri_and_sway() {
        let runtime = LuauRuntime::new_isolated().expect("runtime");
        let cases = [("niri", "Niri"), ("sway", "Sway")];
        for (kind, name) in cases {
            let script = format!(
                r#"{TREE_PROBE}
                local mock_comp = function()
                    return {{ kind = "{kind}", name = "{name}", supports_hypr_config = false }}
                end
                Zenith.Services.Compositor = mock_comp
                Zenith.Services.compositor = mock_comp

                local Store = Zenith.import("core/store")
                Store.set("hyprland.general.gaps_in", 8)

                local HyprlandPage = Zenith.import("settings/pages/hyprland")
                local page = HyprlandPage()
                local banner = find_id(page, "hypr_compositor_readonly_banner")
                assert(banner ~= nil, "hypr_compositor_readonly_banner deve existir para {name}")

                local texts = {{}}
                walk(banner, function(n)
                    if type(n.text) == "string" then
                        table.insert(texts, n.text)
                    end
                end)
                local banner_text = table.concat(texts, " ")
                assert(string.find(banner_text, "{name}", 1, true) ~= nil, "banner deve exibir {name}: " .. banner_text)
                assert(string.find(banner_text, "IPC multi-compositor", 1, true) ~= nil, "banner deve citar IPC multi-compositor: " .. banner_text)

                local Registry = Zenith.import("settings/registry")
                local cat = Registry.get("hyprland")
                assert(cat ~= nil and type(cat.badge) == "function", "categoria hyprland deve ter badge")
                local badge_text, badge_highlight = cat.badge()
                return badge_text .. "|" .. tostring(badge_highlight)"#
            );
            let badge: String = runtime
                .lua
                .load(&script)
                .eval()
                .unwrap_or_else(|e| panic!("falhou para {name}: {e}"));
            assert_eq!(badge, "Somente Hyprland|false", "badge inesperado para {name}");
        }
    }

    #[test]
    fn test_compositor_dispatch_and_trigger_click_isolated() {
        let runtime = LuauRuntime::new_isolated().expect("runtime");
        assert!(runtime.trigger_click("dispatch:killactive:").is_ok());
        runtime
            .lua
            .load(r#"Zenith.dispatch("togglefloating", "")"#)
            .exec()
            .expect("Zenith.dispatch deve executar sem erro/panic em runtime isolado");
    }

    #[test]
    fn test_zero_subprocess_v2_native_bindings() {
        for name in [
            "UsbMount",
            "usb_mount",
            "UsbUnmount",
            "usb_unmount",
            "UsbPowerOff",
            "usb_power_off",
            "EmptyTrash",
            "empty_trash",
        ] {
            assert!(
                native_actions::MUTATING_ACTIONS.contains(&name),
                "{name} deve estar em MUTATING_ACTIONS"
            );
        }
        assert!(!native_actions::MUTATING_ACTIONS.contains(&"CalendarEvents"));
        assert!(!native_actions::MUTATING_ACTIONS.contains(&"calendar_events"));

        let runtime = LuauRuntime::new_isolated().expect("runtime");
        let script = r#"
            local S = Zenith.Services
            for _, n in ipairs({
                "UsbMount", "usb_mount",
                "UsbUnmount", "usb_unmount",
                "UsbPowerOff", "usb_power_off",
                "EmptyTrash", "empty_trash",
                "CalendarEvents", "calendar_events",
            }) do
                assert(type(S[n]) == "function", "faltando binding: " .. n)
            end

            for _, n in ipairs({
                "UsbMount", "usb_mount",
                "UsbUnmount", "usb_unmount",
                "UsbPowerOff", "usb_power_off",
                "EmptyTrash", "empty_trash",
            }) do
                local p = S[n]("/dev/../etc/passwd")
                assert(type(p) == "table" and type(p.andThen) == "function", n .. " deve devolver Promise")
                local resolved = false
                local value = "sentinel"
                p:andThen(function(v)
                    resolved = true
                    value = v
                end)
                assert(resolved and value == nil, n .. " deve ser inerte em runtime isolado")
            end

            for _, n in ipairs({ "CalendarEvents", "calendar_events" }) do
                local p = S[n]()
                assert(type(p) == "table" and type(p.andThen) == "function", n .. " deve devolver Promise")
            end
            return true
        "#;
        let ok: bool = runtime
            .lua
            .load(script)
            .eval()
            .expect("zero-subprocess v2 native bindings");
        assert!(ok);
    }

    #[test]
    fn test_core_charts_svg_primitives() {
        let runtime = LuauRuntime::new_isolated().unwrap();
        let script = r##"
            local Charts = Zenith.import("core/charts")
            local svgs = {
                Charts.ring_gauge_svg(24, 65, { icon = "cpu", icon_size = 12 }),
                Charts.ring_gauge_svg(48, -10),
                Charts.ring_gauge_svg(48, 150),
                Charts.sparkline_svg(280, 42, { 21, 23, 25, 24, 22, 20, 19 }, { dots = true }),
                Charts.sparkline_svg(120, 32, {}),
                Charts.sparkline_svg(120, 32, { 50 }),
                Charts.sparkline_svg(120, 32, { 20, 20, 20 }),
                Charts.range_bar_svg(72, 6, 18, 29, 15, 32),
                Charts.range_bar_svg(72, 6, 20, 20, 20, 20),
                Charts.waveform_svg(340, 24, "Artist::Track", 0.42),
                Charts.waveform_svg(340, 24, "Artist::Track", 0.421),
            }
            for i, s in ipairs(svgs) do
                assert(type(s) == "string" and string.sub(s, 1, 4) == "<svg", "svg " .. i)
                assert(string.find(s, "viewBox='", 1, true) ~= nil, "viewBox " .. i)
                assert(string.match(s, "#%x%x%x%x%x%x%x%x") == nil, "no #rrggbbaa in svg " .. i)
            end
            assert(svgs[10] == svgs[11], "waveform quantization + determinism")
            local kc = Charts.keycap("Esc", { accent = true })
            assert(type(kc) == "table", "keycap returns UiNode table")
            return true
        "##;
        let ok: bool = runtime
            .lua
            .load(script)
            .eval()
            .expect("core/charts.luau primitives evaluate cleanly in mlua");
        assert!(ok);
    }
