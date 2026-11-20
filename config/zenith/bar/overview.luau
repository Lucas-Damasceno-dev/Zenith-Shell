--!strict
-- Zenith Desktop Shell — Widget de Visão Geral (Overview / Exposé)
-- Botão dedicado para acionar a visão geral de workspaces e exposé de janelas (paridade Quickshell BarOverviewButton).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function Overview(props: any?)
    if Store.get("bar.overview.enabled", true) == false then
        return Common.hidden("zenith_overview_widget")
    end

    local compact = Common.style(props)
    local show_label = Store.get("bar.overview.show_label", false) == true

    local children: { any } = {
        Zenith.Text({
            id = "overview_widget_icon",
            text = "󰕰",
            font_size = Common.icon_size(compact),
            color = Common.icon_color(),
        }),
    }

    if show_label then
        table.insert(children, Zenith.Text({
            id = "overview_widget_text",
            text = "Visão Geral",
            font_size = Common.text_size(compact),
            color = Theme.text,
            truncate = true,
        }))
    end

    return Common.frame("zenith_overview_widget", props, {
        children = children,
        tooltip = "Visão Geral (Overview & Exposé)\n• Clique: Alternar Visão Geral / Exposé\n• Botão Direito: Seletor de Workspaces\n• Botão Meio: Lançador\n• Rolagem: Alternar Workspaces",
        on_click = "popup:toggle:Expose",
        on_right_click = "popup:toggle:WorkspaceSwitcher",
        on_middle_click = "popup:toggle:Launcher",
        on_scroll_up = function()
            local snap = Common.service("Workspaces") or {}
            local active = tonumber(snap.active) or 1
            Zenith.dispatch("workspace", math.max(1, active - 1))
        end,
        on_scroll_down = function()
            local snap = Common.service("Workspaces") or {}
            local active = tonumber(snap.active) or 1
            Zenith.dispatch("workspace", active + 1)
        end,
    })
end

return Overview
