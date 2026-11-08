--!strict
-- Zenith Desktop Shell — Widget de Bluetooth (BlueZ via D-Bus)
-- Estado do adaptador e dispositivo conectado; clique abre o overlay Bluetooth, meio liga/desliga.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local function Bluetooth(props: any?)
    if Store.get("bar.bluetooth.enabled", true) == false then
        return Common.hidden("zenith_bluetooth_widget")
    end

    local compact = Common.style(props)
    local show_device = Store.get("bar.bluetooth.show_device", true) ~= false
    local hide_when_off = Store.get("bar.bluetooth.hide_when_off", false) == true

    local snap = Common.service("Bluetooth") or {}
    local powered = snap.powered == true
    local connected = snap.connected == true
    if not powered and hide_when_off then
        return Common.hidden("zenith_bluetooth_widget")
    end

    local lines = {}
    if type(snap.devices) == "table" then
        for _, d in ipairs(snap.devices) do
            if d.connected then
                local battery = tonumber(d.battery) or 0
                table.insert(lines, string.format("• %s%s", tostring(d.name), if battery > 0 then string.format(" (%d%%)", battery) else ""))
            end
        end
    end

    local children: { any } = {
        Zenith.Text({
            id = "bluetooth_widget_icon",
            text = if not powered then "󰂲" elseif connected then "󰂱" else "󰂯",
            font_size = Common.icon_size(compact),
            color = if connected then Theme.primary elseif powered then Theme.text else Theme.text_muted,
        }),
    }
    if show_device and connected and type(snap.device_name) == "string" then
        table.insert(children, Zenith.Text({
            id = "bluetooth_widget_text",
            text = Strings.truncate(snap.device_name, 16),
            font_size = Common.text_size(compact),
            font_weight = "medium",
            color = Theme.text,
            truncate = true,
        }))
    end

    return Common.frame("zenith_bluetooth_widget", props, {
        tooltip = string.format("Bluetooth: %s%s\nClique: dispositivos • Meio: %s",
            if powered then "ligado" else "desligado",
            if #lines > 0 then "\n" .. table.concat(lines, "\n") else "",
            if powered then "desligar" else "ligar"),
        on_click = "popup:toggle:Bluetooth",
        on_middle_click = "bluetooth:toggle",
        children = children,
    })
end

return Bluetooth
