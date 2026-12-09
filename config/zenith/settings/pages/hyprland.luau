--!strict
-- Zenith Desktop Shell — Configurações: Compositor Hyprland (Orquestrador por abas)
-- Delega o conteúdo de cada aba para settings/pages/hyprland/<aba>.luau.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local HyprApply = Zenith.import("core/hypr_apply")
local Shared = Zenith.import("settings/pages/hyprland/shared")

local TABS: { { id: string, label: string, icon: string } } = {
    { id = "geral", label = "Geral", icon = "󱂬" },
    { id = "decoracao", label = "Decoração", icon = "󰂵" },
    { id = "animacoes", label = "Animações", icon = "󰑮" },
    { id = "entrada", label = "Entrada", icon = "󰌌" },
    { id = "regras", label = "Regras & Binds", icon = "󰄲" },
    { id = "overrides", label = "Overrides", icon = "󰆓" },
}

local TAB_BUILDERS: { [string]: () -> { any } } = {
    geral = Zenith.import("settings/pages/hyprland/geral"),
    decoracao = Zenith.import("settings/pages/hyprland/decoracao"),
    animacoes = Zenith.import("settings/pages/hyprland/animacoes"),
    entrada = Zenith.import("settings/pages/hyprland/entrada"),
    regras = Zenith.import("settings/pages/hyprland/regras"),
    overrides = Zenith.import("settings/pages/hyprland/overrides"),
}

local function make_tab_button(active_tab: string, tab_id: string, label: string, icon: string)
    local is_current = active_tab == tab_id
    return Zenith.Box({
        id = "hypr_tab_btn_" .. tab_id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = 6,
        flex_grow = 1,
        flex_basis = 0,
        min_width = 0,
        height = 32,
        background = if is_current then Theme.primary_container else "transparent",
        gradient = if is_current then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if is_current then Theme.alpha(Theme.primary, 0.48) else "transparent",
        border_radius = Theme.radius.md,
        hover_background = if is_current then nil else Theme.hover,
        cursor = "pointer",
        on_click = function()
            Store.set("ui.settings.hyprland_tab", tab_id)
        end,
        children = {
            Zenith.Text({ text = icon, font_size = Theme.font.title, color = if is_current then Theme.primary else Theme.text_muted }),
            Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = if is_current then "bold" else "medium", color = if is_current then Theme.primary else Theme.text, truncate = true }),
        },
    })
end

local function build_readonly_banner(comp_name: string)
    return Zenith.Box({
        id = "hypr_compositor_readonly_banner",
        direction = "row",
        align_items = "center",
        gap = Theme.space.sm,
        width = "100%",
        max_width = C.content_width(),
        padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Text({ text = "󰌌", font_size = Theme.font.title, color = Theme.warning }),
            Zenith.Text({
                text = comp_name .. " — opções do Hyprland somente leitura",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
                truncate = true,
            }),
        },
    })
end

local function HyprlandPage()
    local active_tab = Store.get("ui.settings.hyprland_tab", "geral")
    local tab_buttons: { any } = {}
    for _, tab in ipairs(TABS) do
        table.insert(tab_buttons, make_tab_button(active_tab, tab.id, tab.label, tab.icon))
    end

    local tab_bar = Zenith.Box({
        id = "hyprland_tab_bar",
        direction = "row",
        gap = 4,
        width = "100%",
        max_width = C.content_width(),
        padding = 2,
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = tab_buttons,
    })

    local children: { any } = { tab_bar }
    local comp = Shared.compositor()
    if not comp.supports_hypr_config then
        table.insert(children, build_readonly_banner(comp.name))
    end
    if not HyprApply.is_wired() then
        table.insert(children, Shared.persistence_banner())
    end

    local build_tab = TAB_BUILDERS[active_tab] or TAB_BUILDERS.geral
    for _, node in ipairs(build_tab()) do
        table.insert(children, node)
    end

    return C.page(
        "settings_page_hyprland",
        "Hyprland",
        "Janelas, estética e entrada do compositor.",
        children
    )
end

return HyprlandPage
