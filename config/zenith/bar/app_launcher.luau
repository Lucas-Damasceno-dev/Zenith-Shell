--!strict
-- Zenith Desktop Shell — Widget de Atalho para o Launcher
-- Botão dedicado no canto superior esquerdo da barra para abrir o Launcher de aplicativos.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")

local function AppLauncher(props: any?)
    if Store.get("bar.app_launcher.enabled", true) == false then
        return Common.hidden("zenith_app_launcher_widget")
    end

    local compact = Common.style(props)
    local custom_icon = tostring(Store.get("bar.app_launcher.icon", "") or "")
    local icon_node: any = if custom_icon ~= ""
        then Zenith.Text({
            id = "app_launcher_widget_icon",
            text = custom_icon,
            font_size = Common.icon_size(compact),
            color = Common.icon_color(),
        })
        else Icons.emblem(Common.svg_icon_size(compact) + 1, Theme.text, Theme.primary, Theme.surface, "app_launcher_widget_icon")

    return Common.frame("zenith_app_launcher_widget", props, {
        children = { icon_node },
        tooltip = "Launcher de Aplicativos\nClique: abrir pesquisa",
        on_click = "popup:toggle:Launcher",
    })
end

return AppLauncher
