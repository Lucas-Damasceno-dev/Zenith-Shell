--!strict
-- Zenith Desktop Shell — Configurações: Compositor Hyprland (Orquestrador por abas)
-- Delega o conteúdo de cada aba para settings/pages/hyprland/<aba>.luau.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local HyprApply = Zenith.import("core/hypr_apply")
local Shared = Zenith.import("settings/pages/hyprland/shared")

local TAB_BUILDERS: { [string]: () -> { any } } = {
    geral = Zenith.import("settings/pages/hyprland/geral"),
    decoracao = Zenith.import("settings/pages/hyprland/decoracao"),
    animacoes = Zenith.import("settings/pages/hyprland/animacoes"),
    entrada = Zenith.import("settings/pages/hyprland/entrada"),
    regras = Zenith.import("settings/pages/hyprland/regras"),
    overrides = Zenith.import("settings/pages/hyprland/overrides"),
}

local function build_readonly_banner(comp_name: string)
    return Zenith.Box({
        id = "hypr_compositor_readonly_banner",
        direction = "column",
        gap = Theme.space.xxs,
        width = "100%",
        max_width = C.content_width(),
        padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = Theme.space.sm,
                width = "100%",
                children = {
                    Zenith.Text({ text = "󰌌", font_size = Theme.font.title, color = Theme.warning }),
                    Zenith.Text({
                        text = comp_name .. " ativo — opções do Hyprland somente leitura",
                        font_size = Theme.font.label,
                        font_weight = "bold",
                        color = Theme.text,
                        truncate = true,
                    }),
                },
            }),
            Zenith.Text({
                text = "Workspaces, Janelas e Monitores seguem funcionando nativamente via IPC multi-compositor; apenas ajustes específicos do Hyprland ficam em modo somente leitura.",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
                wrap = true,
            }),
        },
    })
end

local function HyprlandPage()
    local active_tab = Store.get("ui.settings.hyprland_tab", "geral")
    local children: { any } = {}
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
