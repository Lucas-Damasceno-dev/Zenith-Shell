--!strict
-- Zenith Desktop Shell — Configurações Hyprland: Aba Entrada (Teclado, Mouse, Touchpad e Gestos)

local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local HyprApply = Zenith.import("core/hypr_apply")
local Shared = Zenith.import("settings/pages/hyprland/shared")

local hypr_chips = Shared.chips
local hypr_stepper = Shared.stepper
local hypr_toggle = Shared.toggle

local function render(): { any }
    return {
        C.section("Teclado", "", {
            C.row({
                C.text_field("field_hypr_kb_layout", "hyprland.input.kb_layout", "br", "󰌌", "Layout", "br", function(text)
                    HyprApply.set_and_apply("hyprland.input.kb_layout", text)
                end),
                C.text_field("field_hypr_kb_variant", "hyprland.input.kb_variant", "", "󰌌", "Variante", "abnt2", function(text)
                    HyprApply.set_and_apply("hyprland.input.kb_variant", text)
                end),
            }),
            C.row({
                hypr_stepper("stepper_hypr_repeat_rate", "hyprland.input.repeat_rate", "Repetição", "󰌌", 35, 10, 80, 5, { 25, 35, 50 }),
                hypr_stepper("stepper_hypr_repeat_delay", "hyprland.input.repeat_delay", "Atraso (ms)", "󰌌", 300, 150, 800, 50, { 250, 300, 400, 600 }),
            }),
            C.row({
                hypr_toggle("toggle_hypr_numlock_default", "hyprland.input.numlock_by_default", false, "󰎦", "NumLock ao iniciar", nil),
            }),
        }),
        C.section("Mouse & Foco", "", {
            Zenith.Text({ text = "Foco ao mover o cursor", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            hypr_chips("chip_hypr_follow_mouse_", "hyprland.input.follow_mouse", 1, {
                { value = 0, label = "Clique" },
                { value = 1, label = "Cursor" },
                { value = 2, label = "Solto" },
                { value = 3, label = "Estrito" },
            }),
            C.row({
                hypr_stepper("stepper_hypr_sensitivity", "hyprland.input.sensitivity", "Sensibilidade", "󰍽", 0.0, -1.0, 1.0, 0.1, { -0.5, 0.0, 0.5 }, function(v) return string.format("%.1f", v) end),
            }),
            Zenith.Text({ text = "Aceleração", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            hypr_chips("chip_hypr_accel_profile_", "hyprland.input.accel_profile", "flat", {
                { value = "flat", label = "Linear (flat)", hint = "Sem aceleração" },
                { value = "adaptive", label = "Adaptativo", hint = "Aceleração dinâmica" },
            }),
        }),
        C.section("Touchpad", "", {
            C.row({
                hypr_toggle("toggle_hypr_natural_scroll", "hyprland.input.touchpad.natural_scroll", true, "󰛴", "Rolagem natural", nil),
                hypr_toggle("toggle_hypr_tap_to_click", "hyprland.input.touchpad.tap_to_click", true, "󰟀", "Toque para clicar", nil),
            }),
            C.row({
                hypr_toggle("toggle_hypr_disable_typing", "hyprland.input.touchpad.disable_while_typing", true, "󰌌", "Desativar ao digitar", nil),
                hypr_stepper("stepper_hypr_scroll_factor", "hyprland.input.touchpad.scroll_factor", "Fator de rolagem", "󰛴", 1.0, 0.2, 3.0, 0.1, { 0.5, 1.0, 1.5, 2.0 }, function(v) return string.format("%.1f", v) end),
            }),
        }),
        C.section("Gestos & Cursor", "", {
            C.row({
                hypr_toggle("toggle_hypr_workspace_swipe", "hyprland.gestures.workspace_swipe", true, "󰟀", "Swipe de workspace", nil),
                hypr_stepper("stepper_hypr_swipe_fingers", "hyprland.gestures.workspace_swipe_fingers", "Dedos", "󰟀", 3, 3, 5, 1, { 3, 4 }),
            }),
            C.row({
                hypr_stepper("stepper_hypr_swipe_distance", "hyprland.gestures.workspace_swipe_distance", "Distância (px)", "󰛴", 300, 100, 800, 50, { 200, 300, 400 }),
                hypr_stepper("stepper_hypr_cursor_inactive", "hyprland.cursor.inactive_timeout", "Ocultar cursor (s)", "󰍽", 5, 0, 60, 5, { 0, 5, 10, 15 }),
            }),
            C.row({
                hypr_toggle("toggle_hypr_no_hardware_cursors", "hyprland.cursor.no_hardware_cursors", false, "󰍽", "Cursor por software", "Fallback para glitches"),
            }),
        }),
    }
end

return render
