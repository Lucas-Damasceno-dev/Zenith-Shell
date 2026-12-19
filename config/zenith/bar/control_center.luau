--!strict
-- Zenith Desktop Shell — Widget da Barra: Central de Controle
-- Botão de acesso rápido para alternar o overlay da Central de Controle.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")

local function ControlCenter(props: any?)
    if Store.get("bar.control_center.enabled", true) == false then
        return Common.hidden("zenith_control_center_widget")
    end
    local compact = Common.style(props)
    local show_label = Store.get("bar.control_center.show_label", false) == true

    local children: { any } = {
        Icons.node("sliders", Common.svg_icon_size(compact), Common.icon_color(), "control_center_widget_icon"),
    }

    if show_label then
        table.insert(children, Zenith.Text({
            id = "control_center_widget_text",
            text = "Controles",
            font_size = Common.text_size(compact),
            color = Theme.text,
        }))
    end

    return Common.frame("zenith_control_center_widget", props, {
        tooltip = "Central de Controle & Ajustes\n• Clique: Central de Controle\n• Botão Direito: Configurações",
        on_click = "popup:toggle:ControlCenter",
        on_right_click = "popup:toggle:Settings",
        children = children,
    })
end

return ControlCenter
