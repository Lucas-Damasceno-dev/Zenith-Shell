--!strict
-- Zenith Desktop Shell — Configurações: Painéis Laterais
-- Geometria dos popups, Central de Controle, Assistente de IA, Tradutor, Monitor, Telefone e Logs.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function PanelsPage()
    local gap = tonumber(Store.get("overlays.geometry.gap", 6)) or 6
    local margin_side = tonumber(Store.get("overlays.geometry.margin_side", 12)) or 12

    return C.page("settings_page_panels", "Painéis Laterais", "Posicionamento, Central de Controle e painéis.", {
        C.section("Geometria", "", {
            C.grid({
                C.stepper("stepper_overlays_gap", "Distância da barra (px)", "󰕰", gap, 0, 24, 1, { 0, 4, 6, 8, 12, 16 }, function(v: number)
                    Store.set("overlays.geometry.gap", v)
                end),
                C.stepper("stepper_overlays_margin_side", "Margem lateral (px)", "󰖰", margin_side, 4, 32, 2, { 8, 12, 16, 20, 24 }, function(v: number)
                    Store.set("overlays.geometry.margin_side", v)
                end),
            }, 2),
            C.chips("chip_overlays_position_mode_", "overlays.position_mode", "fixed", {
                { value = "fixed", label = "Fixo", hint = "Posição padrão" },
                { value = "auto", label = "Seguir o widget", hint = "Alinhar ao widget" },
            }),
        }),
        C.section("Central de Controle", "", {
            C.overlay_preview("preview_overlay_control_center", "ControlCenter"),
            C.row({
                C.button("btn_open_control_center", "󱗼", "Abrir Central de Controle", function()
                    Zenith.action("popup:toggle:ControlCenter")
                end),
            }),
            C.row({
                C.toggle("toggle_cc_wifi", "overlays.control_center.show_wifi", true, "󰤨", "Wi-Fi", nil),
                C.toggle("toggle_cc_bluetooth", "overlays.control_center.show_bluetooth", true, "󰂯", "Bluetooth", nil),
            }),
            C.row({
                C.toggle("toggle_cc_dark_mode", "overlays.control_center.show_dark_mode", true, "󰔎", "Modo Escuro", nil),
                C.toggle("toggle_cc_dnd", "overlays.control_center.show_dnd", true, "󰂛", "Não Perturbe", nil),
            }),
            C.row({
                C.toggle("toggle_cc_night_light", "overlays.control_center.show_night_light", true, "󱩌", "Luz Noturna", nil),
                C.toggle("toggle_cc_game_mode", "overlays.control_center.show_game_mode", true, "󰊴", "Modo Jogo", nil),
            }),
            C.row({
                C.toggle("toggle_cc_volume", "overlays.control_center.show_volume", true, "󰕾", "Volume", nil),
                C.toggle("toggle_cc_brightness", "overlays.control_center.show_brightness", true, "󰃠", "Brilho", nil),
            }),
        }),
        C.section("Assistente de IA", "", {
            C.overlay_preview("preview_overlay_aichat", "AiChat"),
            C.row({
                C.button("btn_open_aichat", "󰚩", "Abrir IA", function()
                    Zenith.action("popup:toggle:AiChat")
                end),
            }),
            C.chips("chip_aichat_model_", "overlays.aichat.model", "gemini", {
                { value = "gemini", label = "Gemini" },
                { value = "claude", label = "Claude" },
                { value = "ollama", label = "Ollama", hint = "Offline" },
                { value = "gpt4o", label = "GPT-4o" },
            }),
            C.grid({
                C.stepper("stepper_aichat_width", "Largura (px)", "󰹑", tonumber(Store.get("overlays.aichat.width", 420)) or 420, 360, 600, 20, { 380, 420, 480, 540 }, function(v: number)
                    Store.set("overlays.aichat.width", v)
                end),
                C.stepper("stepper_aichat_height", "Altura (px)", "󰹑", tonumber(Store.get("overlays.aichat.height", 640)) or 640, 480, 1000, 40, { 560, 640, 720, 800 }, function(v: number)
                    Store.set("overlays.aichat.height", v)
                end),
            }, 2),
        }),
        C.section("Tradutor", "", {
            C.overlay_preview("preview_overlay_translator", "Translator"),
            C.row({
                C.button("btn_open_translator", "󰗊", "Abrir Tradutor", function()
                    Zenith.action("popup:toggle:Translator")
                end),
            }),
            C.chips("chip_translator_target_", "overlays.translator.target_lang", "pt", {
                { value = "pt", label = "PT" },
                { value = "en", label = "EN" },
                { value = "es", label = "ES" },
                { value = "de", label = "DE" },
                { value = "fr", label = "FR" },
                { value = "ja", label = "JA" },
            }),
        }),
        C.section("Monitor do Sistema", "", {
            C.overlay_preview("preview_overlay_system_monitor", "SystemMonitor"),
            C.row({
                C.button("btn_open_system_monitor", "󰍛", "Abrir Monitor do Sistema", function()
                    Zenith.action("popup:toggle:SystemMonitor")
                end),
            }),
            C.row({
                C.text_field("field_sysmon_cmd", "overlays.system_monitor.terminal_command", "foot -e htop", "󰄛", "Comando do terminal", "foot -e htop"),
            }),
            C.row({
                C.slider("slider_sysmon_warn", "overlays.system_monitor.cpu_warning_pct", 75, 50, 95, 5, "󰀦", "Alerta (%)", function(v) return string.format("%d%%", v) end),
                C.slider("slider_sysmon_danger", "overlays.system_monitor.cpu_danger_pct", 90, 80, 100, 5, "󰅚", "Crítico (%)", function(v) return string.format("%d%%", v) end),
            }),
        }),
        C.section("Smartphone (KDE Connect)", "", {
            C.overlay_preview("preview_overlay_phone", "Phone"),
            C.row({
                C.button("btn_open_phone_overlay", "󰄡", "Abrir Painel do Telefone", function()
                    Zenith.action("popup:toggle:Phone")
                end),
            }),
        }),
        C.section("Log de Erros", "", {
            C.overlay_preview("preview_overlay_error_log", "ErrorLog"),
            C.row({
                C.button("btn_open_errorlog_overlay", "󰀦", "Abrir Log de Erros", function()
                    Zenith.action("popup:toggle:ErrorLog")
                end),
            }),
        }),
    })
end

return PanelsPage
