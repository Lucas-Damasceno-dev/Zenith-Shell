--!strict
-- Zenith Desktop Shell — Widget de Dispositivos USB
-- Acesso imediato e status de pendrives e mídias removíveis conectadas.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local ICON_MOUNTED = "󰚞" -- U+F069E
local ICON_UNMOUNTED = "󰌹" -- U+F0339

local function USB(props: any?)
    if Store.get("bar.usb.enabled", true) == false then
        return Common.hidden("zenith_usb_widget")
    end

    local raw_devices = Zenith.Storage.get("usb_devices", nil)
    if raw_devices == nil then
        raw_devices = Common.service("Usb")
    end
    local devices: { any } = if type(raw_devices) == "table" then raw_devices else {}

    local hide_when_empty = Store.get("bar.usb.hide_when_empty", true) == true
    local show_count = Store.get("bar.usb.show_count", false) == true

    local count = #devices
    if hide_when_empty and count == 0 then
        return Common.hidden("zenith_usb_widget")
    end

    local has_mounted = false
    for _, dev in ipairs(devices) do
        if type(dev) == "table" then
            local mp = if dev.mount_point then dev.mount_point
                elseif dev.mountpoint then dev.mountpoint
                elseif dev.mount then dev.mount
                else nil
            if dev.mounted == true or (mp ~= nil and mp ~= "") then
                has_mounted = true
                break
            end
        end
    end

    local compact = Common.style(props)
    local icon = if has_mounted then ICON_MOUNTED else ICON_UNMOUNTED
    local icon_color = if has_mounted then Theme.primary else Theme.text_muted

    local children: { any } = {
        Zenith.Text({
            id = "usb_widget_icon",
            text = icon,
            font_size = Common.icon_size(compact),
            color = icon_color,
        }),
    }

    if show_count and count > 0 then
        table.insert(children, Zenith.Text({
            id = "usb_widget_text",
            text = tostring(count),
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = Theme.text,
        }))
    end

    local tooltip_text: string
    if count == 0 then
        tooltip_text = "Dispositivos USB • Nenhum dispositivo conectado\nClique: Gerenciar"
    elseif has_mounted then
        tooltip_text = string.format("Dispositivos USB: %d dispositivo(s) conectado(s) (montado)\nClique: Gerenciar", count)
    else
        tooltip_text = string.format("Dispositivos USB: %d dispositivo(s) conectado(s) (não montado)\nClique: Gerenciar", count)
    end

    return Common.frame("zenith_usb_widget", props, {
        tooltip = tooltip_text,
        on_click = "popup:toggle:USB",
        children = children,
    })
end

return USB
