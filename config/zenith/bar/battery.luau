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
    local show_time = Store.get("bar.battery.show_time", false) == true
    local low_threshold = math.max(5, math.min(50, tonumber(Store.get("bar.battery.low_threshold", 20)) or 20))
    local hide_when_absent = Store.get("bar.battery.hide_when_absent", true) ~= false
    local hide_when_full = Store.get("bar.battery.hide_when_full", false) == true

    local snap = Common.service("Battery")
    if type(snap) ~= "table" then
        if hide_when_absent then
            return Common.hidden("zenith_battery_widget")
        end
        return Common.frame("zenith_battery_widget", props, {
            tooltip = "Nenhuma bateria detectada\nClique: Detalhes da bateria",
            on_click = "popup:toggle:Battery",
            children = {
                Zenith.Text({ id = "battery_widget_icon", text = "󱉝", font_size = Common.icon_size(compact), color = Theme.text_muted }),
            },
        })
    end

    local percent = math.floor(tonumber(snap.percent or snap.percentage) or 0)
    local charging = snap.charging == true or snap.is_charging == true
    local status = if type(snap.status) == "string" then snap.status else ""
    local time_remaining = if type(snap.time_remaining) == "string" and snap.time_remaining ~= "" then snap.time_remaining else nil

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
            color = if is_low then Theme.error elseif charging then Theme.success else Common.icon_color(),
        }),
    }
    local text_parts: { string } = {}
    if show_percent then
        table.insert(text_parts, string.format("%d%%", percent))
    end
    if show_time and time_remaining then
        table.insert(text_parts, if show_percent then "(" .. time_remaining .. ")" else time_remaining)
    end
    if #text_parts > 0 then
        table.insert(children, Zenith.Text({
            id = "battery_widget_text",
            text = table.concat(text_parts, " "),
            width_template = "00%",
            font_family = Theme.mono, -- dígitos de largura igual
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = accent,
        }))
    end

    local time_info = if time_remaining then "\nTempo restante: " .. time_remaining else ""
    return Common.frame("zenith_battery_widget", props, {
        children = children,
        tooltip = string.format("Bateria: %d%% (%s)%s\n• Clique: Detalhes da bateria\n• Rolagem: Ajustar brilho (±5%%)", percent, if status ~= "" then status else "—", time_info),
        on_click = "popup:toggle:Battery",
        on_right_click = "popup:toggle:Battery",
        on_scroll_up = function()
            Common.service("StepBrightness", 5)
        end,
        on_scroll_down = function()
            Common.service("StepBrightness", -5)
        end,
    })
end

return Battery
