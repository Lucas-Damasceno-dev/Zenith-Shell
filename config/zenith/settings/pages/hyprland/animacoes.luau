--!strict
-- Zenith Desktop Shell — Configurações Hyprland: Aba Animações (Perfis, Curvas Bézier, VRR e DPMS)

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local HyprApply = Zenith.import("core/hypr_apply")
local Shared = Zenith.import("settings/pages/hyprland/shared")

local hypr_chips = Shared.chips
local hypr_stepper = Shared.stepper
local hypr_toggle = Shared.toggle

-- Chips compactos para seleção de Curva Bézier HyprMod
local function bezier_chips()
    local current = Store.get("hyprland.animations.bezier_preset", "smooth")
    local items: { any } = {}
    for _, opt in ipairs(HyprApply.BEZIER_PRESETS) do
        local selected = current == opt.id
        local id_val = opt.id
        table.insert(items, Shared.chip_box(
            "chip_hypr_bezier_" .. id_val,
            selected,
            48,
            80,
            function()
                HyprApply.apply_bezier(id_val)
            end,
            {
                Zenith.Text({
                    text = opt.name,
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = if selected then Theme.primary else Theme.text,
                    truncate = true,
                }),
                Zenith.Text({
                    text = opt.curve,
                    font_size = Theme.font.caption,
                    color = if selected then Theme.primary else Theme.text_muted,
                    truncate = true,
                }),
            }
        ))
    end
    return Zenith.Box({
        direction = "row",
        flex_wrap = "wrap",
        gap = 10,
        width = "100%",
        children = items,
    })
end

local function render(): { any }
    local preset_cards: { any } = {}
    for _, p in ipairs(HyprApply.PRESETS) do
        table.insert(preset_cards, Zenith.Box({
            id = "hypr_preset_" .. p.id,
            direction = "column",
            gap = 4,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            padding = { horizontal = 12, vertical = 10 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            hover_border_color = Theme.outline,
            cursor = "pointer",
            on_click = function()
                HyprApply.apply_preset(p.id)
            end,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    children = {
                        Zenith.Text({ text = p.icon, font_size = Theme.font.title, color = Theme.primary }),
                        Zenith.Text({ text = p.name, font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                    },
                }),
                Zenith.Text({ text = p.desc, font_size = Theme.font.caption, color = Theme.text_muted, wrap = true }),
            },
        }))
    end

    return {
        C.section("Perfis Rápidos", "", {
            C.grid(preset_cards, 2),
        }),
        C.section("Animações & Vídeo", "", {
            C.row({
                hypr_toggle("toggle_hypr_animations_enabled", "hyprland.animations.enabled", true, "󰑮", "Animações", nil),
                hypr_toggle("toggle_hypr_misc_vfr", "hyprland.misc.vfr", true, "󱎫", "Taxa Variável (VFR)", "Economiza bateria/CPU"),
            }),
            C.row({
                hypr_stepper("stepper_hypr_anim_speed", "hyprland.animations.speed", "Velocidade da animação", "󰑮", 1.0, 0.2, 3.0, 0.1, { 0.5, 1.0, 1.5, 2.0 }, function(v) return string.format("%.1fx", v) end),
            }),
            Zenith.Text({ text = "Curvas Bézier", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            bezier_chips(),
            Zenith.Text({ text = "VRR (Adaptive Sync)", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            hypr_chips("chip_hypr_vrr_", "hyprland.misc.vrr", 0, {
                { value = 0, label = "Desligado" },
                { value = 1, label = "Sempre" },
                { value = 2, label = "Tela cheia" },
            }),
        }),
        C.accordion("hypr_acc_misc_dpms", "Sistema & DPMS", "Logo, splash, despertar da tela e foco", false, {
            C.row({
                hypr_toggle("toggle_hypr_disable_logo", "hyprland.misc.disable_hyprland_logo", true, "󰊠", "Ocultar logo", nil),
                hypr_toggle("toggle_hypr_disable_splash", "hyprland.misc.disable_splash_rendering", true, "󰏘", "Ocultar splash", nil),
            }),
            C.row({
                hypr_toggle("toggle_hypr_mouse_dpms", "hyprland.misc.mouse_move_enables_dpms", true, "󰍽", "Mouse acorda tela", nil),
                hypr_toggle("toggle_hypr_key_dpms", "hyprland.misc.key_press_enables_dpms", true, "󰌌", "Teclado acorda tela", nil),
            }),
            C.row({
                hypr_toggle("toggle_hypr_focus_activate", "hyprland.misc.focus_on_activate", false, "󰖲", "Focar ao ativar", "Atende pedidos de foco"),
            }),
        }),
    }
end

return render
