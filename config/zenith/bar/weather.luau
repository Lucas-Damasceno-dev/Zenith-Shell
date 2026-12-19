--!strict
-- Zenith Desktop Shell — Widget de Clima (Open-Meteo HTTPS, cache no engine)
-- Temperatura e condição da cidade configurada (services.weatherCity; fallback Feira de Santana).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local function weather_icon_name(raw_icon: string, condition: string): string
    local cond = string.lower(condition)
    if string.find(cond, "tempest", 1, true) or string.find(cond, "trov", 1, true) or raw_icon == "󰖓" then
        return "weather_storm"
    elseif string.find(cond, "chuv", 1, true) or string.find(cond, "garo", 1, true) or raw_icon == "󰖗" or raw_icon == "󰖖" then
        return "weather_rain"
    elseif string.find(cond, "nev", 1, true) or raw_icon == "󰖘" then
        return "weather_snow"
    elseif string.find(cond, "nebl", 1, true) or string.find(cond, "névo", 1, true) or raw_icon == "󰖑" then
        return "weather_fog"
    elseif string.find(cond, "parcial", 1, true) or raw_icon == "󰖕" then
        return "weather_partly"
    elseif string.find(cond, "nubl", 1, true) or string.find(cond, "encob", 1, true) or raw_icon == "󰖐" then
        return "weather_cloud"
    elseif raw_icon == "󰖔" then
        return "weather_moon"
    end
    return "weather_sun"
end

local function Weather(props: any?)
    if Store.get("bar.weather.enabled", true) == false then
        return Common.hidden("zenith_weather_widget")
    end

    local compact = Common.style(props)
    local show_condition = Store.get("bar.weather.show_condition", false) == true
    local show_city = Store.get("bar.weather.show_city", false) == true
    local snap = Common.service("Weather") or {}
    local temp = tonumber(snap.temp)
    -- Sem dados ainda (primeira consulta em andamento ou offline): não exibe "0°"
    if temp == nil or tostring(snap.condition or "") == "" then
        return Common.hidden("zenith_weather_widget")
    end
    local units = Store.get("services.weatherUnits", "metric")
    local unit = if units == "imperial" then "°F" else "°C"
    local condition = tostring(snap.condition or "")
    local city = tostring(snap.city or Store.get("services.weatherCity", ""))
    local temp_str = string.format("%d%s", math.floor(temp + 0.5), unit)
    local text = if show_city and city ~= "" then city .. " " .. temp_str else temp_str

    local children: { any } = {
        Icons.node(weather_icon_name(tostring(snap.icon or ""), condition), Common.svg_icon_size(compact), Common.icon_color(), "weather_widget_icon"),
        Zenith.Text({
            id = "weather_widget_text",
            text = text,
            width_template = if show_city and city ~= "" then city .. " -00°C" else "-00°C",
            font_family = Theme.mono,
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = Theme.text,
            truncate = true,
        }),
    }
    if show_condition and condition ~= "" then
        table.insert(children, Zenith.Text({
            text = Strings.truncate(condition, 20),
            font_size = Common.text_size(compact),
            color = Theme.text_muted,
            truncate = true,
        }))
    end
    -- Ação de clique primário abre o popup de clima (paridade QS) ou "none" desabilita; clique direito atualiza.
    local click_action = Store.get("bar.weather.click_action", "popup:toggle:Weather")
    local primary_click: string? = if click_action == "none"
        then nil
        elseif click_action == "refresh" then "weather:refresh"
        else "popup:toggle:Weather"
    local click_hint = if click_action == "none" then "botão direito para atualizar" else "clique para detalhes, botão direito para atualizar"

    return Common.frame("zenith_weather_widget", props, {
        tooltip = string.format("%s: %s, %d%s • %s", tostring(snap.city or Store.get("services.weatherCity", "")), condition, math.floor(temp + 0.5), unit, click_hint),
        on_click = primary_click,
        on_right_click = "weather:refresh",
        children = children,
    })
end

return Weather
