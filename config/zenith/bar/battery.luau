--!strict
-- Zenith Desktop Shell — Widget de Bateria (sysfs /sys/class/power_supply)
-- Ícone por nível/carregamento, alerta de bateria baixa e ocultação automática em desktops.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local LEVEL_ICONS = { "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹" }

local function battery_icon(percent: number, charging: boolean): string
    if charging then
        return "󰂄"
    end
    local idx = math.max(1, math.min(10, math.ceil(percent / 10)))
    return LEVEL_ICONS[idx]
end

local function Battery(props: any?)
    if Store.get("bar.battery.enabled", true) == false then
        return Common.hidden("zenith_battery_widget")
    end

    local compact = Common.style(props)
    local show_percent = Store.get("bar.battery.show_percent", true) ~= false
    local low_threshold = math.max(5, math.min(50, tonumber(Store.get("bar.battery.low_threshold", 20)) or 20))
    local hide_when_absent = Store.get("bar.battery.hide_when_absent", true) ~= false
    local hide_when_full = Store.get("bar.battery.hide_when_full", false) == true

    local snap = Common.service("Battery")
    if type(snap) ~= "table" then
        if hide_when_absent then
            return Common.hidden("zenith_battery_widget")
        end
        return Common.frame("zenith_battery_widget", props, {
            tooltip = "Nenhuma bateria detectada\nClique: Menu de energia",
            on_click = "popup:toggle:Power",
            children = {
                Zenith.Text({ id = "battery_widget_icon", text = "󱉝", font_size = Common.icon_size(compact), color = Theme.text_muted }),
            },
        })
    end

    local percent = math.floor(tonumber(snap.percent or snap.percentage) or 0)
    local charging = snap.charging == true or snap.is_charging == true
    local status = if type(snap.status) == "string" then snap.status else ""

    if hide_when_full and (status == "Full" or (percent >= 99 and charging)) then
        return Common.hidden("zenith_battery_widget")
    end

    local is_low = not charging and percent <= low_threshold
    local accent = if is_low then Theme.error elseif charging then Theme.success else Theme.text

    local children: { any } = {
        Zenith.Text({
            id = "battery_widget_icon",
            text = battery_icon(percent, charging),
            font_size = Common.icon_size(compact),
            color = if is_low then Theme.error elseif charging then Theme.success else Theme.primary,
        }),
    }
    if show_percent then
        table.insert(children, Zenith.Text({
            id = "battery_widget_text",
            text = string.format("%d%%", percent),
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = accent,
        }))
    end

    return Common.frame("zenith_battery_widget", props, {
        children = children,
        tooltip = string.format("Bateria: %d%% (%s)\nAlerta abaixo de %d%%\nClique: Menu de energia", percent, if status ~= "" then status else "—", low_threshold),
        on_click = "popup:toggle:Power",
    })
end

return Battery
