--!strict
-- Zenith Desktop Shell — Configurações Hyprland: Aba Geral (Espaçamento, Bordas e Layout)

local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local Shared = Zenith.import("settings/pages/hyprland/shared")

local hypr_chips = Shared.chips
local hypr_stepper = Shared.stepper
local hypr_toggle = Shared.toggle

local function render(): { any }
    return {
        C.section("Espaçamento & Bordas", "", {
            C.row({
                hypr_stepper("stepper_hypr_gaps_in", "hyprland.general.gaps_in", "Gaps internos", "󰹑", 4, 0, 32, 1, { 0, 4, 8, 12 }),
                hypr_stepper("stepper_hypr_gaps_out", "hyprland.general.gaps_out", "Gaps externos", "󰹑", 8, 0, 48, 1, { 0, 8, 16, 24 }),
            }),
            C.row({
                hypr_stepper("stepper_hypr_border_size", "hyprland.general.border_size", "Borda (px)", "󰒃", 2, 0, 8, 1, { 0, 1, 2, 4 }),
                hypr_toggle("toggle_hypr_resize_on_border", "hyprland.general.resize_on_border", true, "󰩨", "Redimensionar na borda", nil),
            }),
            C.accordion("hypr_acc_geral_advanced", "Opções avançadas", "Tearing e latência reduzida", false, {
                C.row({
                    hypr_toggle("toggle_hypr_allow_tearing", "hyprland.general.allow_tearing", false, "󰹑", "Permitir tearing", "Menor latência (requer GPU)"),
                }),
            }),
        }),
        C.section("Layout", "", {
            hypr_chips("chip_hypr_layout_", "hyprland.general.layout", "dwindle", {
                { value = "dwindle", label = "Dwindle", hint = "Divisões dinâmicas" },
                { value = "master", label = "Master", hint = "Principal + pilha" },
            }),
            C.row({
                hypr_toggle("toggle_hypr_dwindle_pseudotile", "hyprland.dwindle.pseudotile", true, "󱂬", "Pseudotile (Dwindle)", "Mantém proporção"),
                hypr_toggle("toggle_hypr_dwindle_preserve_split", "hyprland.dwindle.preserve_split", true, "󰤉", "Preservar divisões", nil),
            }),
            Zenith.Text({ text = "Master", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            hypr_chips("chip_hypr_master_orient_", "hyprland.master.orientation", "left", {
                { value = "left", label = "Esquerda" },
                { value = "right", label = "Direita" },
                { value = "top", label = "Cima" },
                { value = "bottom", label = "Baixo" },
                { value = "center", label = "Centro" },
            }),
            C.row({
                hypr_stepper("stepper_hypr_master_mfact", "hyprland.master.mfact", "Proporção master", "󰙅", 0.55, 0.25, 0.85, 0.05, { 0.50, 0.55, 0.60, 0.65 }, function(v) return string.format("%.2f", v) end),
            }),
        }),
    }
end

return render
