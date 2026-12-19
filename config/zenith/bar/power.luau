--!strict
-- Zenith Desktop Shell — Widget de Energia
-- Botão do menu de energia (overlay Power) com perfil de energia opcional (power-profiles-daemon).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")

local PROFILE_ICONS = { ["power-saver"] = "󰾆", balanced = "󰾅", performance = "󰓅" }

local function Power(props: any?)
    if Store.get("bar.power.enabled", true) == false then
        return Common.hidden("zenith_power_widget")
    end

    local compact = Common.style(props)
    local show_profile = Store.get("bar.power.show_profile", false) == true
    local profile = Common.service("PowerProfile")

    local children: { any } = {}
    if show_profile and type(profile) == "string" and PROFILE_ICONS[profile] then
        table.insert(children, Zenith.Text({ id = "power_widget_profile", text = PROFILE_ICONS[profile], font_size = Common.icon_size(compact), color = Theme.text_muted }))
    end
    -- Mantém id = "power_widget_icon" e color = Theme.text (em repouso não usa Theme.error)
    local icon_node = Icons.node("power", Common.svg_icon_size(compact), Theme.text, "power_widget_icon")
    table.insert(children, icon_node)

    return Common.frame("zenith_power_widget", props, {
        tooltip = string.format("Menu de Sessão%s\n• Clique: Abrir Menu\n• Botão Direito: Bloquear Tela (hyprlock)", if type(profile) == "string" then " • perfil " .. profile else ""),
        on_click = "popup:toggle:Power",
        on_right_click = "cmd:hyprlock",
        children = children,
    })
end

return Power
