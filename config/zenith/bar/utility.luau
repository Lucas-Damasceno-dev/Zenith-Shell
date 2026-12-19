--!strict
-- Zenith Desktop Shell — Hub de Utilidades & IA (Utility Hub / AGY Status)
-- Pílula de atalhos e ferramentas ativas do sistema (paridade Quickshell UtilityHubStatus / BarAgyHub).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")

local function Utility(props: any?)
    if Store.get("bar.utility.enabled", true) == false then
        return Common.hidden("zenith_utility_widget")
    end

    local compact = Common.style(props)
    local is_recording = Common.service("IsRecording") == true

    local children: { any } = {
        Icons.node(if is_recording then "video" else "wrench", Common.svg_icon_size(compact), if is_recording then Theme.error else Common.icon_color(), "utility_widget_icon"),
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
