--!strict
-- Zenith Desktop Shell — Overlay de Clima (Paridade Quickshell BarWeatherPopup.qml)
-- Condição atual, detalhes meteorológicos, sensações térmicas, previsão horária e diária (amostras em prévia),
-- alternância de abas (Dashboard vs Configurações/Cidades), seleção de unidades e diagnóstico.
-- Aberto via popup:toggle:Weather ou clique no widget de clima da barra.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Overlay = Zenith.import("core/overlay")
local Charts = Zenith.import("core/charts")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

-- Atalhos de teclado no overlay de clima
Keys.on("weather", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    elseif key == "r" or key == "R" then
        Zenith.action("weather:refresh")
        return true
    elseif key == "1" then
        Store.set("ephemeral:weather.tab", 0)
        return true
    elseif key == "2" then
        Store.set("ephemeral:weather.tab", 1)
        return true
    end
    return nil
end)

-- Constantes de layout derivadas de core/overlay.luau (_PAD_Y = 28, _GAP = 10) e otimizadas para 1366x768
local _PAD_Y = 28
local _GAP = 10
local TOP_BAR_H = 32
local WIN_WIDTH = 628
local WIN_HEIGHT = 400
local LEFT_COL_W = 326
local DAILY_COL_W = 264
local HERO_H = 108
local HOURLY_H = 152
local DAILY_H = 268
local METRICS_ROW_H = 48

-- Amostras isoladas estritamente para o modo de prévia (Overlay.is_preview)
local SAMPLE_HOURLY = {
    { hour = "14:00", icon = "weather_sun", temp = "25°", temp_val = 25, rain = "0%", rain_val = 0 },
    { hour = "15:00", icon = "weather_partly", temp = "26°", temp_val = 26, rain = "10%", rain_val = 10 },
    { hour = "16:00", icon = "weather_cloud", temp = "24°", temp_val = 24, rain = "40%", rain_val = 40 },
    { hour = "17:00", icon = "weather_rain", temp = "22°", temp_val = 22, rain = "70%", rain_val = 70 },
    { hour = "18:00", icon = "weather_partly", temp = "21°", temp_val = 21, rain = "20%", rain_val = 20 },
    { hour = "19:00", icon = "weather_partly", temp = "20°", temp_val = 20, rain = "10%", rain_val = 10 },
    { hour = "20:00", icon = "weather_cloud", temp = "19°", temp_val = 19, rain = "15%", rain_val = 15 },
}

local SAMPLE_DAILY = {
    { day = "Hoje", icon = "weather_partly", low = "19°", high = "26°", rain_val = 40, precip_prob = 40, low_val = 19, high_val = 26 },
    { day = "Seg", icon = "weather_sun", low = "18°", high = "27°", rain_val = 10, precip_prob = 10, low_val = 18, high_val = 27 },
    { day = "Ter", icon = "weather_cloud", low = "19°", high = "25°", rain_val = 60, precip_prob = 60, low_val = 19, high_val = 25 },
    { day = "Qua", icon = "weather_rain", low = "17°", high = "22°", rain_val = 85, precip_prob = 85, low_val = 17, high_val = 22 },
    { day = "Qui", icon = "weather_partly", low = "16°", high = "23°", rain_val = 30, precip_prob = 30, low_val = 16, high_val = 23 },
    { day = "Sex", icon = "weather_sun", low = "17°", high = "25°", rain_val = 0, precip_prob = 0, low_val = 17, high_val = 25 },
    { day = "Sáb", icon = "weather_sun", low = "18°", high = "28°", rain_val = 0, precip_prob = 0, low_val = 18, high_val = 28 },
}

local PRESET_CITIES = {
    "Recife",
    "São Paulo",
    "Rio de Janeiro",
    "Brasília",
    "Tokyo",
    "Londres",
    "Nova York",
    "Paris",
}

-- Construtor de pílula de métrica (faixa inferior de telemetria)
local function metric_pill(id: string, icon: string, label: string, value: string, icon_color: string, tooltip_text: string)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        -- Base 0 + min_width 0: as 6 pílulas dividem a largura igualmente (textos truncam com "…")
        flex_grow = 1,
        flex_basis = 0,
        flex_shrink = 1,
        min_width = 0,
        height = METRICS_ROW_H,
        padding = { horizontal = 4, vertical = 4 },
        background = Theme.surface_variant,
        hover_background = Theme.surface_container_high,
        hover_border_color = Theme.alpha(Theme.outline, 0.42),
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        tooltip = tooltip_text,
        gap = 4,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = 24,
                height = 24,
                flex_shrink = 0,
                border_radius = Theme.radius.sm,
                background = Theme.alpha(icon_color, 0.16),
                children = {
                    Icons.node(icon, Theme.font.body, icon_color),
                },
            }),
            Zenith.Box({
                direction = "column",
                gap = 1,
                flex_grow = 1,
                flex_shrink = 1,
                min_width = 0,
                children = {
                    Zenith.Text({
                        text = label,
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        letter_spacing = 0.06,
                        color = Theme.text_muted,
                        truncate = true,
                    }),
                    Zenith.Text({
                        text = value,
                        font_family = Theme.mono,
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.text,
                        truncate = true,
                    }),
                },
            }),
        },
    })
end

local function WeatherOverlay(): any
    local is_prev = Overlay.is_preview()
    local snap = if is_prev
        then { temp = 24.5, condition = "Parcialmente nublado", icon = "weather_partly", city = "São Paulo" }
        else (Common.service("Weather") or {})

    local temp = tonumber(snap.temp)
    local condition = tostring(snap.condition or "")
    local icon = tostring(snap.icon or "weather_cloud")
    local city_configured = tostring(Store.get("services.weatherCity", "") or "")
    local city = tostring(snap.city or city_configured)
    local units = tostring(Store.get("services.weatherUnits", "metric") or "metric")
    local unit = if units == "imperial" then "°F" else "°C"
    local temp_str = if temp ~= nil then string.format("%d%s", math.floor(temp + 0.5), unit) else "--"

    local current_tab = tonumber(Store.get("ephemeral:weather.tab", 0)) or 0
    local location_text = if city ~= "" then city else "Auto (IP)"

    -- ── TOP BAR: Localização, Seletor de Abas, Atualização e Fechar ──
    local top_bar = Zenith.Box({
        id = "weather_top_bar",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = TOP_BAR_H,
        children = {
            -- Localização atual (Ícone de pino + Nome da cidade)
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                children = {
                    Icons.node("map_pin", Theme.font.title, Theme.primary),
                    Zenith.Text({
                        id = "weather_location_title",
                        text = location_text,
                        font_size = Theme.font.title,
                        font_weight = "bold",
                        color = Theme.text,
                        truncate = true,
                    }),
                },
            }),
            -- Controles: Abas (Previsão vs Configurações) + Botão de Atualização + Botão Fechar
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                children = {
                    -- Aba 0: Previsão & Métricas
                    Zenith.Box({
                        id = "weather_tab_dashboard",
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        padding = { horizontal = 8, vertical = 4 },
                        background = if current_tab == 0 then Theme.primary_container else Theme.surface_variant,
                        gradient = if current_tab == 0 then Theme.gradient("soft") else nil,
                        hover_background = if current_tab == 0 then nil else Theme.surface_container_high,
                        border_width = 1,
                        border_color = if current_tab == 0 then Theme.primary else Theme.hairline,
                        border_radius = Theme.radius.sm,
                        cursor = "pointer",
                        tooltip = "Previsão",
                        on_click = function()
                            Store.set("ephemeral:weather.tab", 0)
                        end,
                        children = {
                            Icons.node("weather_cloud", Theme.font.label, if current_tab == 0 then Theme.primary else Theme.text_muted),
                            Zenith.Text({
                                text = "Previsão",
                                font_size = Theme.font.label,
                                font_weight = if current_tab == 0 then "bold" else "normal",
                                color = if current_tab == 0 then Theme.primary else Theme.text,
                            }),
                        },
                    }),
                    -- Aba 1: Cidades & Configurações
                    Zenith.Box({
                        id = "weather_tab_settings",
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        padding = { horizontal = 8, vertical = 4 },
                        background = if current_tab == 1 then Theme.primary_container else Theme.surface_variant,
                        gradient = if current_tab == 1 then Theme.gradient("soft") else nil,
                        hover_background = if current_tab == 1 then nil else Theme.surface_container_high,
                        border_width = 1,
                        border_color = if current_tab == 1 then Theme.primary else Theme.hairline,
                        border_radius = Theme.radius.sm,
                        cursor = "pointer",
                        tooltip = "Opções",
                        on_click = function()
                            Store.set("ephemeral:weather.tab", 1)
                        end,
                        children = {
                            Icons.node("settings", Theme.font.label, if current_tab == 1 then Theme.primary else Theme.text_muted),
                            Zenith.Text({
                                text = "Opções",
                                font_size = Theme.font.label,
                                font_weight = if current_tab == 1 then "bold" else "normal",
                                color = if current_tab == 1 then Theme.primary else Theme.text,
                            }),
                        },
                    }),
                    -- Botão de Atualização
                    Overlay.icon_button("weather_btn_refresh", "refresh", if is_prev then nil else "weather:refresh", "Atualizar"),
                    -- Botão de Fechar
                    Overlay.icon_button("weather_btn_close", "close", "popup:close", "Fechar"),
                },
            }),
        },
    })

    local content_children: { any } = { top_bar }

    -- ── ABA 0: DASHBOARD / PREVISÃO & MÉTRICAS ──
    if current_tab == 0 then
        if not is_prev and (temp == nil or condition == "") then
            table.insert(content_children, Overlay.empty("weather_cloud", "Sem dados de clima"))
            table.insert(content_children, Overlay.button("weather_btn_retry", "refresh", "Atualizar", "weather:refresh"))
        else
            local feels_like = if is_prev then 25 else (if snap.feels_like ~= nil then tonumber(snap.feels_like) else nil)
            local humidity = if is_prev then 68 else (if snap.humidity ~= nil then tonumber(snap.humidity) else nil)
            local wind_kmh = if is_prev then 12 else (if snap.wind_kmh ~= nil then tonumber(snap.wind_kmh) else nil)
            local wind_dir = if is_prev then "SW" else (if snap.wind_dir ~= nil then tostring(snap.wind_dir) else nil)
            local uv = if is_prev then 5 else (if snap.uv ~= nil then tonumber(snap.uv) else nil)
            local pressure = if is_prev then 1015 else (if snap.pressure ~= nil then tonumber(snap.pressure) else nil)
            local sunrise = if is_prev then "05:42" else (if snap.sunrise ~= nil then tostring(snap.sunrise) else nil)
            local sunset = if is_prev then "18:25" else (if snap.sunset ~= nil then tostring(snap.sunset) else nil)

            local active_hourly = if is_prev then SAMPLE_HOURLY else snap.hourly
            local active_daily = if is_prev then SAMPLE_DAILY else snap.daily
            local has_hourly = active_hourly ~= nil and #active_hourly > 0
            local has_daily = active_daily ~= nil and #active_daily > 0

            local feels_text = if feels_like ~= nil
                then string.format("Sensação %d%s", math.floor(feels_like + 0.5), unit)
                else ("Local: " .. location_text)

            local amp_text = "Unidade: " .. unit
            if has_daily and active_daily and #active_daily > 0 then
                local d0 = active_daily[1]
                if is_prev then
                    amp_text = "↑ 26°  ↓ 19°"
                elseif d0.max ~= nil and d0.min ~= nil then
                    amp_text = string.format("↑ %d%s  ↓ %d%s", math.floor((tonumber(d0.max) or 0) + 0.5), unit, math.floor((tonumber(d0.min) or 0) + 0.5), unit)
                end
            end

            local rain_text: string? = nil
            if is_prev then
                rain_text = "Chuva: 0%"
            elseif has_hourly and active_hourly and #active_hourly > 0 and active_hourly[1].rain then
                rain_text = "Chuva: " .. string.gsub(tostring(active_hourly[1].rain), "%%$", "") .. "%"
            end

            -- Hero Weather Card (Condição, Grande Ícone, Temperatura e Cidade)
            local hero_card = Zenith.Box({
                id = "weather_hero_card",
                direction = "column",
                justify_content = "space_between",
                flex_grow = if (has_hourly or has_daily) then nil else 1,
                width = if has_daily then LEFT_COL_W else "100%",
                height = if (has_hourly or has_daily) then HERO_H else nil,
                padding = { horizontal = 12, vertical = 8 },
                background = Theme.surface_variant,
                gradient = Theme.gradient("sheen"),
                inner_highlight = Theme.specular,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.lg,
                children = {
                    -- Topo do cartão: Descrição + Selo de Provedor
                    Zenith.Box({
                        direction = "row",
                        justify_content = "space_between",
                        align_items = "center",
                        width = "100%",
                        children = {
                            Zenith.Text({
                                id = "weather_hero_condition",
                                text = condition ~= "" and condition or "Clima",
                                font_size = Theme.font.label,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                padding = { horizontal = 6, vertical = 2 },
                                border_radius = Theme.radius.full,
                                background = Theme.alpha(Theme.success, 0.16),
                                children = {
                                    Zenith.Text({
                                        text = "Online",
                                        font_size = Theme.font.caption,
                                        font_weight = "bold",
                                        color = Theme.success,
                                    }),
                                },
                            }),
                        },
                    }),
                    -- Linha central: Ícone Gigante + Temperatura Gigante + Detalhes
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 12,
                        width = "100%",
                        children = {
                            Icons.resolve(icon, Theme.font.display * 2, Theme.primary, "weather_hero_icon"),
                            Zenith.Text({
                                id = "weather_hero_temp",
                                text = temp_str,
                                font_family = Theme.mono,
                                font_size = Theme.font.display + Theme.font.title,
                                font_weight = "bold",
                                letter_spacing = -0.02,
                                color = Theme.text,
                            }),
                            Zenith.Box({
                                direction = "column",
                                gap = 2,
                                flex_grow = 1,
                                children = {
                                    Zenith.Text({
                                        text = feels_text,
                                        font_family = Theme.mono,
                                        font_size = Theme.font.caption,
                                        color = Theme.text_muted,
                                        truncate = true,
                                    }),
                                    Zenith.Text({
                                        text = amp_text,
                                        font_family = Theme.mono,
                                        font_size = Theme.font.caption,
                                        color = Theme.text_muted,
                                        truncate = true,
                                    }),
                                },
                            }),
                        },
                    }),
                    -- Linha inferior: Chuva e Fonte
                    Zenith.Box({
                        direction = "row",
                        justify_content = "space_between",
                        align_items = "center",
                        width = "100%",
                        children = {
                            Zenith.Text({
                                text = rain_text or "",
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                            }),
                            Zenith.Text({
                                text = "wttr.in • cache 10m",
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                            }),
                        },
                    }),
                },
            })

            local hourly_card: any = nil
            if has_hourly and active_hourly then
                local hourly_items: { any } = {}
                local hourly_temps: { number } = {}
                for idx, h in ipairs(active_hourly) do
                    if idx > 7 then break end
                    local h_time = if is_prev then h.hour else (h.time or "--:--")
                    local h_icon = h.icon or "weather_cloud"
                    local h_temp_num = if is_prev
                        then (tonumber((h :: any).temp_val) or tonumber(string.match(tostring(h.temp or ""), "-?%d+%.?%d*")))
                        else tonumber(h.temp)
                    if h_temp_num ~= nil then
                        table.insert(hourly_temps, h_temp_num)
                    end
                    local h_temp = if is_prev
                        then h.temp
                        else (if h_temp_num ~= nil then string.format("%d°", math.floor(h_temp_num + 0.5)) else "--°")
                    -- Engine entrega chanceofrain cru ("10"); a prévia já traz "10%"
                    local h_rain = if is_prev then h.rain else (if h.rain ~= nil and tostring(h.rain) ~= "" then tostring(h.rain) .. "%" else "")

                    table.insert(hourly_items, Zenith.Box({
                        id = "weather_hourly_" .. tostring(idx),
                        direction = "column",
                        align_items = "center",
                        gap = 2,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = h_time,
                                font_family = Theme.mono,
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                            }),
                            Icons.resolve(h_icon, Theme.font.title, Theme.primary),
                            Zenith.Text({
                                text = h_temp,
                                font_family = Theme.mono,
                                font_size = Theme.font.label,
                                font_weight = "bold",
                                color = Theme.text,
                            }),
                            Zenith.Text({
                                text = h_rain,
                                font_family = Theme.mono,
                                font_size = Theme.font.caption,
                                color = Theme.secondary,
                            }),
                        },
                    }))
                end

                local hourly_children: { any } = {
                    Zenith.Text({
                        text = "HORÁRIA",
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        letter_spacing = 0.06,
                        color = Theme.text_muted,
                    }),
                    Zenith.Box({
                        direction = "row",
                        justify_content = "space_between",
                        width = "100%",
                        children = hourly_items,
                    }),
                }
                if #hourly_temps > 0 then
                    table.insert(hourly_children, Zenith.Box({
                        direction = "row",
                        justify_content = "center",
                        width = "100%",
                        children = {
                            Charts.sparkline(292, 42, hourly_temps, {
                                stroke = Theme.primary,
                                fill_alpha = 0.28,
                                dots = true,
                                highlight_last = true,
                                id = "weather_hourly_sparkline",
                            }),
                        },
                    }))
                end

                hourly_card = Zenith.Box({
                    id = "weather_hourly_card",
                    direction = "column",
                    justify_content = "space_between",
                    gap = 4,
                    width = if has_daily then LEFT_COL_W else "100%",
                    height = HOURLY_H,
                    padding = { horizontal = 10, vertical = 8 },
                    background = Theme.surface_variant,
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.lg,
                    children = hourly_children,
                })
            end

            local daily_card: any = nil
            if has_daily and active_daily then
                local week_min: number? = nil
                local week_max: number? = nil
                for _, d in ipairs(active_daily) do
                    local lo = if is_prev then tonumber((d :: any).low_val) else tonumber(d.min)
                    local hi = if is_prev then tonumber((d :: any).high_val) else tonumber(d.max)
                    if lo ~= nil and (week_min == nil or lo < week_min) then
                        week_min = lo
                    end
                    if hi ~= nil and (week_max == nil or hi > week_max) then
                        week_max = hi
                    end
                end
                local g_min = week_min or 0
                local g_max = week_max or (g_min + 1)

                local daily_items: { any } = {}
                for idx, d in ipairs(active_daily) do
                    local d_day = d.day or "--"
                    local d_icon = d.icon or "weather_cloud"
                    local d_low_num = if is_prev then (tonumber((d :: any).low_val) or g_min) else (tonumber(d.min) or g_min)
                    local d_high_num = if is_prev then (tonumber((d :: any).high_val) or g_max) else (tonumber(d.max) or g_max)
                    local d_low = if is_prev
                        then d.low
                        else (if d.min ~= nil then string.format("%d°", math.floor((tonumber(d.min) or 0) + 0.5)) else "--°")
                    local d_high = if is_prev
                        then d.high
                        else (if d.max ~= nil then string.format("%d°", math.floor((tonumber(d.max) or 0) + 0.5)) else "--°")
                    local d_precip = tonumber(if is_prev then ((d :: any).precip_prob or (d :: any).rain_val) else (d :: any).precip_prob) or 0

                    table.insert(daily_items, Zenith.Box({
                        id = "weather_daily_" .. tostring(idx),
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        width = "100%",
                        flex_grow = 1,
                        gap = 4,
                        children = {
                            Zenith.Text({
                                text = d_day,
                                font_size = Theme.font.caption,
                                font_weight = if d_day == "Hoje" then "bold" else "normal",
                                color = if d_day == "Hoje" then Theme.primary else Theme.text,
                                width = 34,
                                truncate = true,
                            }),
                            Icons.resolve(d_icon, Theme.font.label, Theme.primary),
                            Zenith.Text({
                                text = if d_precip > 0 then string.format("%d%%", math.floor(d_precip + 0.5)) else "",
                                font_family = Theme.mono,
                                font_size = Theme.font.caption,
                                color = Theme.secondary,
                                width = 28,
                            }),
                            Zenith.Text({
                                text = d_low,
                                font_family = Theme.mono,
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                                width = 26,
                            }),
                            Charts.range_bar(66, 6, d_low_num, d_high_num, g_min, g_max, {
                                low_color = Theme.secondary,
                                high_color = Theme.warning,
                            }),
                            Zenith.Text({
                                text = d_high,
                                font_family = Theme.mono,
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                color = Theme.text,
                                width = 26,
                            }),
                        },
                    }))
                end

                daily_card = Zenith.Box({
                    id = "weather_daily_card",
                    direction = "column",
                    justify_content = "flex_start",
                    gap = 8,
                    width = if has_hourly then DAILY_COL_W else "100%",
                    height = DAILY_H,
                    padding = { horizontal = 10, vertical = 8 },
                    background = Theme.surface_variant,
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.lg,
                    children = {
                        Zenith.Text({
                            text = if is_prev then "7 DIAS" else string.format("%d DIAS", #active_daily),
                            font_size = Theme.font.caption,
                            font_weight = "bold",
                            letter_spacing = 0.06,
                            color = Theme.text_muted,
                        }),
                        Zenith.Box({
                            direction = "column",
                            justify_content = "space_between",
                            gap = 4,
                            width = "100%",
                            flex_grow = 1,
                            children = daily_items,
                        }),
                    },
                })
            end

            -- Montagem dos blocos de previsão
            if hourly_card ~= nil and daily_card ~= nil then
                local left_col = Zenith.Box({
                    direction = "column",
                    gap = 8,
                    width = LEFT_COL_W,
                    children = { hero_card, hourly_card },
                })
                table.insert(content_children, Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = { left_col, daily_card },
                }))
            elseif hourly_card ~= nil then
                table.insert(content_children, hero_card)
                table.insert(content_children, hourly_card)
            elseif daily_card ~= nil then
                table.insert(content_children, Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = { hero_card, daily_card },
                }))
            else
                table.insert(content_children, hero_card)
            end

            -- Faixa inferior de telemetria meteorológica
            local pills: { any } = {}

            if feels_like ~= nil then
                local fl_val = string.format("%d%s", math.floor(feels_like + 0.5), unit)
                table.insert(pills, metric_pill("weather_pill_feels", "thermometer", "TÉRMICA", fl_val, Theme.primary, "Sensação térmica: " .. fl_val))
            end

            if wind_kmh ~= nil then
                local w_unit = if units == "imperial" then "mph" else "km/h"
                local w_val = string.format("%d %s", math.floor(wind_kmh + 0.5), w_unit)
                local w_tip = "Vento: " .. w_val .. (if wind_dir then (" (" .. wind_dir .. ")") else "")
                table.insert(pills, metric_pill("weather_pill_wind", "wind", "VENTO", w_val, Theme.secondary, w_tip))
            end

            if humidity ~= nil then
                local h_val = string.format("%d%%", humidity)
                table.insert(pills, metric_pill("weather_pill_humidity", "droplet", "UMIDADE", h_val, Theme.tertiary, "Umidade: " .. h_val))
            end

            if uv ~= nil then
                local uv_val = tostring(uv)
                table.insert(pills, metric_pill("weather_pill_uv", "weather_sun", "UV", uv_val, Theme.warning, "Índice UV: " .. uv_val))
            end

            if pressure ~= nil then
                local p_val = string.format("%dhPa", math.floor(pressure + 0.5))
                table.insert(pills, metric_pill("weather_pill_pressure", "gauge", "PRESSÃO", p_val, Theme.primary, "Pressão: " .. p_val))
            end

            if sunrise ~= nil or sunset ~= nil then
                local s_val = sunrise or sunset or "--:--"
                table.insert(pills, metric_pill("weather_pill_sun", "sunrise", "SOL", s_val, Theme.warning, "Sol: " .. (sunrise or "--:--") .. " – " .. (sunset or "--:--")))
            end

            if #pills > 0 then
                local metrics_strip = Zenith.Box({
                    id = "weather_metrics_strip",
                    direction = "row",
                    gap = 6,
                    width = "100%",
                    height = METRICS_ROW_H,
                    children = pills,
                })
                table.insert(content_children, metrics_strip)
            end
        end
    else
        -- ── ABA 1: CONFIGURAÇÕES, CIDADES E DIAGNÓSTICO ──
        local _current_input = tostring(Store.get("ephemeral:weather.city_input", city_configured) or "")

        -- Seção 1: Busca e Definição de Cidade
        table.insert(content_children, Overlay.label("CIDADE"))
        table.insert(content_children, Overlay.search(
            "weather_city_search_input",
            "ephemeral:weather.city_input",
            "Buscar cidade...",
            function(text: string)
                if not is_prev then
                    Store.set("services.weatherCity", text)
                    Zenith.action("weather:refresh")
                    Store.set("ephemeral:weather.tab", 0)
                end
            end
        ))

        -- Botões de ação para a cidade informada
        table.insert(content_children, Zenith.Box({
            direction = "row",
            gap = 8,
            width = "100%",
            children = {
                Overlay.button("weather_btn_apply_city", "map_pin", "Aplicar", function()
                    if not is_prev then
                        local chosen = tostring(Store.get("ephemeral:weather.city_input", "") or "")
                        Store.set("services.weatherCity", chosen)
                        Zenith.action("weather:refresh")
                        Store.set("ephemeral:weather.tab", 0)
                    end
                end, { grow = true }),
                Overlay.button("weather_btn_auto_ip", "globe", "Auto (IP)", function()
                    if not is_prev then
                        Store.set("services.weatherCity", "")
                        Store.set("ephemeral:weather.city_input", "")
                        Zenith.action("weather:refresh")
                        Store.set("ephemeral:weather.tab", 0)
                    end
                end, { grow = true }),
            },
        }))

        -- Seção 2: Presets Rápidos
        table.insert(content_children, Overlay.label("ATALHOS"))
        local preset_buttons: { any } = {}
        for idx, preset in ipairs(PRESET_CITIES) do
            local is_active = city_configured == preset
            table.insert(preset_buttons, Zenith.Box({
                id = "weather_preset_" .. tostring(idx),
                direction = "row",
                align_items = "center",
                padding = { horizontal = 8, vertical = 4 },
                border_radius = Theme.radius.sm,
                background = if is_active then Theme.primary_container else Theme.surface_variant,
                hover_background = if is_active then nil else Theme.surface_container_high,
                border_width = 1,
                border_color = if is_active then Theme.primary else Theme.hairline,
                cursor = "pointer",
                tooltip = preset,
                on_click = function()
                    if not is_prev then
                        Store.set("services.weatherCity", preset)
                        Store.set("ephemeral:weather.city_input", preset)
                        Zenith.action("weather:refresh")
                        Store.set("ephemeral:weather.tab", 0)
                    end
                end,
                children = {
                    Zenith.Text({
                        text = preset,
                        font_size = Theme.font.caption,
                        font_weight = if is_active then "bold" else "normal",
                        color = if is_active then Theme.primary else Theme.text,
                    }),
                },
            }))
        end

        table.insert(content_children, Zenith.Box({
            direction = "row",
            gap = 6,
            width = "100%",
            wrap = true,
            children = preset_buttons,
        }))

        -- Seção 3: Unidades de Medida
        table.insert(content_children, Overlay.label("UNIDADES"))
        table.insert(content_children, Zenith.Box({
            direction = "row",
            gap = 8,
            width = "100%",
            children = {
                Overlay.button("weather_unit_metric", "thermometer", "°C", function()
                    if not is_prev then
                        Store.set("services.weatherUnits", "metric")
                        Zenith.action("weather:refresh")
                    end
                end, { accent = units == "metric", grow = true }),
                Overlay.button("weather_unit_imperial", "thermometer", "°F", function()
                    if not is_prev then
                        Store.set("services.weatherUnits", "imperial")
                        Zenith.action("weather:refresh")
                    end
                end, { accent = units == "imperial", grow = true }),
            },
        }))

        -- Seção 4: Diagnóstico do Sistema
        table.insert(content_children, Zenith.Box({
            id = "weather_diagnostics_card",
            direction = "column",
            gap = 2,
            width = "100%",
            padding = { horizontal = 10, vertical = 6 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Text({
                    text = "PROVEDOR",
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    letter_spacing = 0.06,
                    color = Theme.text_muted,
                }),
                Zenith.Text({
                    text = "wttr.in • Cache 10m • Cidade vazia usa IP",
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                }),
            },
        }))
    end

    return Overlay.window({
        side = "right",
        width = WIN_WIDTH,
        height = WIN_HEIGHT,
        overlay_name = "weather",
    }, content_children)
end

Overlay.register("Weather", WeatherOverlay)
return WeatherOverlay()
