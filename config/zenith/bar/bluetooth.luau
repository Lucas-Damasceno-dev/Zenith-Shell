--!strict
-- Zenith Desktop Shell — Widget de Bluetooth (BlueZ via D-Bus)
-- Estado do adaptador, formato do rótulo e bateria de periféricos conectados; clique abre o overlay Bluetooth, meio liga/desliga.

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
    local format = tostring(Store.get("bar.bluetooth.format", if show_device then "name" else "icon"))
    if not show_device and format == "name" then
        format = "icon"
    end

    local snap = Common.service("Bluetooth") or {}
    local powered = snap.powered == true
    local connected = snap.connected == true
    if not powered and hide_when_off then
        return Common.hidden("zenith_bluetooth_widget")
    end

    local active_battery: number? = nil
    local low_battery = false
    local lines: { string } = {}

    if type(snap.devices) == "table" then
        for _, d in ipairs(snap.devices) do
            if d.connected then
                local b = tonumber(d.battery) or 0
                if b > 0 then
                    table.insert(lines, string.format("• %s (%d%%)", tostring(d.name), b))
                    if b <= 20 then
                        low_battery = true
                    end
                else
                    table.insert(lines, string.format("• %s", tostring(d.name)))
                end
                if active_battery == nil and (snap.device_name == nil or d.name == snap.device_name) and b > 0 then
                    active_battery = b
                end
            end
        end
        if active_battery == nil then
            for _, d in ipairs(snap.devices) do
                if d.connected then
                    local b = tonumber(d.battery) or 0
                    if b > 0 then
                        active_battery = b
                        break
                    end
                end
            end
        end
    end

    local icon_color = if not powered then Theme.text_muted elseif low_battery then Theme.warning elseif connected then Theme.primary else Theme.text

    local children: { any } = {
        Zenith.Text({
            id = "bluetooth_widget_icon",
            text = if not powered then "󰂲" elseif connected then "󰂱" else "󰂯",
            font_size = Common.icon_size(compact),
            color = icon_color,
        }),
    }

    if format ~= "icon" and connected and type(snap.device_name) == "string" then
        local has_battery_text = format == "name_battery" and active_battery ~= nil and active_battery > 0
        local label_text: string
        local width_tpl: string? = nil
        if has_battery_text and active_battery ~= nil then
            local truncated_name = Strings.truncate(snap.device_name, 12)
            label_text = string.format("%s (%d%%)", truncated_name, active_battery)
            width_tpl = string.format("%s (100%%)", truncated_name)
        else
            label_text = Strings.truncate(snap.device_name, 16)
        end

        table.insert(children, Zenith.Text({
            id = "bluetooth_widget_text",
            text = label_text,
            width_template = width_tpl,
            font_family = if has_battery_text then Theme.mono else nil,
            font_size = Common.text_size(compact),
            font_weight = "medium",
            color = if low_battery then Theme.warning else Theme.text,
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
