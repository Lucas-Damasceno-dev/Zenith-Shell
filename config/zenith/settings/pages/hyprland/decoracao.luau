--!strict
-- Zenith Desktop Shell — Configurações Hyprland: Aba Decoração (Cantos, Blur e Sombras)

local C = Zenith.import("settings/components")
local Shared = Zenith.import("settings/pages/hyprland/shared")

local hypr_stepper = Shared.stepper
local hypr_toggle = Shared.toggle

local function render(): { any }
    return {
        C.section("Cantos & Opacidade", "", {
            C.row({
                hypr_stepper("stepper_hypr_rounding", "hyprland.decoration.rounding", "Raio dos cantos", "󰝤", 10, 0, 24, 1, { 0, 6, 10, 14, 18 }),
                hypr_stepper("stepper_hypr_active_opacity", "hyprland.decoration.active_opacity", "Opacidade ativa", "󰂵", 1.0, 0.5, 1.0, 0.05, { 0.85, 0.90, 0.95, 1.0 }, function(v) return string.format("%.2f", v) end),
            }),
            C.row({
                hypr_stepper("stepper_hypr_inactive_opacity", "hyprland.decoration.inactive_opacity", "Opacidade inativa", "󰂵", 0.95, 0.5, 1.0, 0.05, { 0.80, 0.85, 0.90, 0.95 }, function(v) return string.format("%.2f", v) end),
                hypr_stepper("stepper_hypr_dim_strength", "hyprland.decoration.dim_strength", "Escurecimento", "󰃟", 0.15, 0.0, 0.6, 0.05, { 0.10, 0.15, 0.20, 0.30 }, function(v) return string.format("%.2f", v) end),
            }),
            C.row({
                hypr_toggle("toggle_hypr_dim_inactive", "hyprland.decoration.dim_inactive", false, "󰃟", "Escurecer inativas", nil),
            }),
        }),
        C.section("Desfoque (Blur)", "", {
            C.row({
                hypr_toggle("toggle_hypr_blur_enabled", "hyprland.decoration.blur.enabled", true, "󰂵", "Blur", nil),
                hypr_stepper("stepper_hypr_blur_size", "hyprland.decoration.blur.size", "Tamanho", "󰂵", 6, 1, 16, 1, { 3, 6, 8, 12 }),
            }),
            C.row({
                hypr_stepper("stepper_hypr_blur_passes", "hyprland.decoration.blur.passes", "Passes", "󰂵", 2, 1, 6, 1, { 1, 2, 3, 4 }),
                hypr_stepper("stepper_hypr_blur_vibrancy", "hyprland.decoration.blur.vibrancy", "Vivacidade", "󰏘", 0.15, 0.0, 1.0, 0.05, { 0.0, 0.15, 0.30, 0.50 }, function(v) return string.format("%.2f", v) end),
            }),
            C.accordion("hypr_acc_blur_advanced", "Opções avançadas de Blur", "Modo Raio-X e otimizações de shader", false, {
                C.row({
                    hypr_toggle("toggle_hypr_blur_xray", "hyprland.decoration.blur.xray", false, "󰈈", "Modo Raio-X", "Vê wallpaper em flutuantes"),
                    hypr_toggle("toggle_hypr_blur_new_opt", "hyprland.decoration.blur.new_optimizations", true, "󰓅", "Otimizações de shader", nil),
                }),
            }),
        }),
        C.section("Sombras", "", {
            C.row({
                hypr_toggle("toggle_hypr_shadow_enabled", "hyprland.decoration.shadow.enabled", true, "󰡊", "Sombras", nil),
                hypr_stepper("stepper_hypr_shadow_range", "hyprland.decoration.shadow.range", "Alcance", "󰡊", 12, 0, 40, 2, { 0, 8, 12, 16, 24 }),
            }),
            C.row({
                hypr_stepper("stepper_hypr_shadow_power", "hyprland.decoration.shadow.render_power", "Potência", "󰡊", 3, 1, 4, 1, { 1, 2, 3, 4 }),
            }),
        }),
    }
end

return render
