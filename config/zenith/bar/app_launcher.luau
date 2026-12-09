--!strict
-- Zenith Desktop Shell — Widget de Atalho para o Launcher
-- Botão dedicado no canto superior esquerdo da barra para abrir o Launcher de aplicativos.

local Store = Zenith.import("core/store")
local Common = Zenith.import("bar/common")

local DEFAULT_ICON = "󰍉"

local function AppLauncher(props: any?)
    if Store.get("bar.app_launcher.enabled", true) == false then
        return Common.hidden("zenith_app_launcher_widget")
    end

    local compact = Common.style(props)
    local custom_icon = tostring(Store.get("bar.app_launcher.icon", "") or "")
    local icon_text = if custom_icon ~= "" then custom_icon else DEFAULT_ICON

    return Common.frame("zenith_app_launcher_widget", props, {
        children = {
            Zenith.Text({
                id = "app_launcher_widget_icon",
                text = icon_text,
                font_size = Common.icon_size(compact),
                color = Common.icon_color(),
            }),
        },
        tooltip = "Launcher de Aplicativos\nClique: abrir pesquisa",
        on_click = "popup:toggle:Launcher",
    })
end

return AppLauncher
