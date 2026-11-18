--!strict
-- Zenith Desktop Shell — Hub de Utilidades & IA (Utility Hub / AGY Status)
-- Pílula de atalhos e ferramentas ativas do sistema (paridade Quickshell UtilityHubStatus / BarAgyHub).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function Utility(props: any?)
    if Store.get("bar.utility.enabled", true) == false then
        return Common.hidden("zenith_utility_widget")
    end

    local compact = Common.style(props)
    local is_recording = Common.service("IsRecording") == true

    local children: { any } = {
        Zenith.Text({
            id = "utility_widget_icon",
            text = if is_recording then "󰑋" else "󰚩",
            font_size = Common.icon_size(compact),
            color = if is_recording then Theme.error else Common.icon_color(),
        }),
    }

    if is_recording then
        table.insert(children, Zenith.Text({
            id = "utility_widget_text",
            text = "REC",
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = Theme.error,
            truncate = true,
        }))
    end

    return Common.frame("zenith_utility_widget", props, {
        children = children,
        tooltip = "Hub de Utilidades\n• Clique: Menu de Utilidades\n• Botão Direito: Configurações",
        on_click = "popup:toggle:Utility",
        on_right_click = "popup:toggle:Settings",
    })
end

return Utility
