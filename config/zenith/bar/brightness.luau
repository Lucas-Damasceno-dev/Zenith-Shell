--!strict
-- Zenith Desktop Shell — Widget de Brilho (backlight sysfs / logind)
-- Rolagem ajusta o brilho; oculto automaticamente sem dispositivo de backlight (desktop).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function Brightness(props: any?)
    if Store.get("bar.brightness.enabled", true) == false then
        return Common.hidden("zenith_brightness_widget")
    end

    local compact = Common.style(props)
    local show_percent = Store.get("bar.brightness.show_percent", true) ~= false
    local step = math.max(1, math.min(25, tonumber(Store.get("bar.brightness.scroll_step", 5)) or 5))
    local min_brightness = math.max(0, math.min(30, tonumber(Store.get("bar.brightness.min_brightness", 5)) or 5))

    local snap = Common.service("Brightness") or {}
    local max = tonumber(snap.max) or 0
    if max <= 0 then
        return Common.hidden("zenith_brightness_widget")
    end
    local percent = math.floor(tonumber(snap.percent) or 0)

    local children: { any } = {
        Zenith.Text({
            id = "brightness_widget_icon",
            text = if percent < 34 then "󰃞" elseif percent < 67 then "󰃟" else "󰃠",
            font_size = Common.icon_size(compact),
            color = Common.icon_color(),
        }),
    }
    if show_percent then
        table.insert(children, Zenith.Text({
            id = "brightness_widget_text",
            width_template = "100%",
            font_family = Theme.mono, -- dígitos de largura igual
            text = string.format("%d%%", percent),
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = Theme.text,
        }))
    end

    local down_step = math.max(0, math.min(step, percent - min_brightness))
    local on_scroll_down: string? = if down_step > 0 then "brightness:step:-" .. tostring(down_step) else nil

    return Common.frame("zenith_brightness_widget", props, {
        tooltip = string.format("Brilho: %d%%%s\n• Clique: Central de Controle\n• Rolar: ±%d%%", percent, if type(snap.device) == "string" then " (" .. snap.device .. ")" else "", step),
        on_click = "popup:toggle:ControlCenter",
        on_scroll_up = "brightness:step:" .. tostring(step),
        on_scroll_down = on_scroll_down,
        children = children,
    })
end

return Brightness
