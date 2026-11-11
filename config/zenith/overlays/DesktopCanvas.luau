--!strict
-- Zenith Desktop Shell — Overlay Desktop Canvas
-- Canvas ambiental de área de trabalho com relógio de grandes dimensões,
-- data formatada por extenso, resumo meteorológico e notas rápidas.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap padrão entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local CLOCK_BOX_H = 64 -- altura do bloco central de relógio e data
local WEATHER_H = 48 -- altura do cartão de clima (Overlay.item)
local NOTES_H = 56 -- altura do cartão de notas rápidas (Overlay.item)
local CANVAS_WIDTH = 420 -- largura normativa do canvas ambiental

local WEEKDAYS = { "Domingo", "Segunda-feira", "Terça-feira", "Quarta-feira", "Quinta-feira", "Sexta-feira", "Sábado" }
local MONTHS = {
    "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho",
    "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro",
}

local function format_extended_date(): string
    local now = os.date("*t")
    if type(now) == "table" and now.day and now.month and now.wday then
        local w_name = WEEKDAYS[now.wday] or "Segunda-feira"
        local m_name = MONTHS[now.month] or "Novembro"
        return string.format("%s, %d de %s", w_name, now.day, m_name)
    end
    return tostring(os.date("%A, %d de %B") or "Hoje")
end

Keys.on("desktopcanvas", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

local function DesktopCanvasOverlay()
    local is_preview = Overlay.is_preview()

    -- 1. Relógio e Data por extenso
    local time_str = if is_preview then "12:00" else tostring(os.date("%H:%M") or "12:00")
    local date_str = if is_preview then "Terça-feira, 11 de Novembro" else format_extended_date()

    -- 2. Clima resumido (serviço Weather ou dados simulados em preview)
    local weather_snap = if is_preview then {
        temp = 22,
        condition = "Ensolarado",
        icon = "󰖐",
        city = "São Paulo",
    } else (Common.service("Weather") or {})

    local w_temp = tonumber(weather_snap.temp)
    local w_cond = tostring(weather_snap.condition or "")
    local w_icon = tostring(weather_snap.icon or "󰖐")
    local units = Store.get("services.weatherUnits", "metric")
    local unit = if units == "imperial" then "°F" else "°C"

    local weather_temp_text = if w_temp ~= nil
        then string.format("%d%s", math.floor(w_temp + 0.5), unit)
        else "--°"
    local weather_desc_text = if w_cond ~= ""
        then w_cond
        else (if w_temp ~= nil then "Tempo estável" else "Clima indisponível")

    -- 3. Bloco de notas rápidas / status ambiental
    local default_note = "Foco no momento presente e execução com excelência."
    local note_content = if is_preview then default_note
        else tostring(Store.get("ui.desktop_canvas.notes", default_note) or default_note)

    -- Montagem dos blocos de layout
    local clock_box = Zenith.Box({
        direction = "column",
        align_items = "center",
        justify_content = "center",
        gap = 4,
        width = "100%",
        height = CLOCK_BOX_H,
        children = {
            Zenith.Text({
                id = "desktop_canvas_clock_time",
                text = time_str,
                font_size = Theme.font.display,
                font_weight = "bold",
                color = Theme.text,
            }),
            Zenith.Text({
                id = "desktop_canvas_clock_date",
                text = date_str,
                font_size = Theme.font.title,
                font_weight = "medium",
                color = Theme.text_muted,
                truncate = true,
            }),
        },
    })

    local weather_card = Overlay.item("desktop_canvas_weather", {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 10,
            width = "100%",
            children = {
                Zenith.Text({
                    id = "desktop_canvas_weather_icon",
                    text = w_icon,
                    font_size = Theme.font.display,
                    color = Theme.primary,
                }),
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    flex_grow = 1,
                    children = {
                        Zenith.Text({
                            id = "desktop_canvas_weather_temp",
                            text = weather_temp_text,
                            font_size = Theme.font.title,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                        Zenith.Text({
                            id = "desktop_canvas_weather_desc",
                            text = weather_desc_text,
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                            truncate = true,
                        }),
                    },
                }),
            },
        }),
    }, { height = WEATHER_H, on_click = "weather:refresh" })

    local notes_card = Overlay.item("desktop_canvas_notes", {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 6,
            children = {
                Zenith.Text({
                    text = "󰎞",
                    font_size = Theme.font.body,
                    color = Theme.primary,
                }),
                Zenith.Text({
                    text = "Notas Rápidas",
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = Theme.text_muted,
                }),
            },
        }),
        Zenith.Text({
            id = "desktop_canvas_note_content",
            text = note_content,
            font_size = Theme.font.body,
            color = Theme.text,
            wrap = true,
        }),
    }, { height = NOTES_H })

    local body: { any } = {
        Overlay.title("󰧨", "Área de Trabalho", "Canvas ambiental"),
        clock_box,
        weather_card,
        notes_card,
    }

    local items_count = 4
    local win_height = PAD_Y + TITLE_H + CLOCK_BOX_H + WEATHER_H + NOTES_H + ((items_count - 1) * GAP)

    return Overlay.window({
        side = "center",
        width = CANVAS_WIDTH,
        height = win_height,
    }, body)
end

Overlay.register("DesktopCanvas", DesktopCanvasOverlay)
return DesktopCanvasOverlay()
