--!strict
-- Zenith Desktop Shell — Overlay Desktop Canvas
-- Canvas ambiental de área de trabalho com relógio tipográfico de grandes dimensões,
-- data formatada por extenso, telemetria de hardware (CPU/RAM/Disco), espectro de áudio (CAVA),
-- resumo meteorológico e notas rápidas (DesktopNotes).
-- Alinhado com modules/canvas/* da Quickshell.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap padrão entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local CLOCK_BOX_H = 76 -- altura do bloco central de relógio, saudação e data
local METRICS_H = 48 -- altura do bloco de telemetria de sistema (CPU, RAM, Disco)
local SPECTRUM_H = 36 -- altura do visualizador reativo de espectro sonoro (CAVA)
local WEATHER_H = 48 -- altura do cartão de clima (Overlay.item)
local NOTES_H = 64 -- altura do cartão de notas rápidas (Overlay.item)
local CANVAS_WIDTH = 420 -- largura normativa do canvas ambiental

local WEEKDAYS = { "Domingo", "Segunda-feira", "Terça-feira", "Quarta-feira", "Quinta-feira", "Sexta-feira", "Sábado" }
local MONTHS = {
    "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho",
    "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro",
}

local function resolve_user_name(): string
    local custom = Store.get("user.name", nil)
    if type(custom) == "string" and custom ~= "" then
        return custom
    end
    local user_fn = (Zenith :: any).user
    if type(user_fn) == "function" then
        local ok, raw = pcall(user_fn)
        if ok and type(raw) == "string" and raw ~= "" and raw ~= "Zenith User" then
            return string.upper(string.sub(raw, 1, 1)) .. string.sub(raw, 2)
        end
    end
    return ""
end

local function get_greeting(hour: number, user_name: string?): string
    local base: string
    if hour >= 5 and hour < 12 then
        base = "Bom dia"
    elseif hour >= 12 and hour < 18 then
        base = "Boa tarde"
    elseif hour >= 18 and hour < 24 then
        base = "Boa noite"
    else
        base = "Boa madrugada"
    end
    if type(user_name) == "string" and user_name ~= "" then
        return base .. ", " .. user_name
    end
    return base
end

local function format_extended_date(is_preview: boolean): string
    if is_preview then
        return "TERÇA-FEIRA • 11 DE NOVEMBRO"
    end
    local now = os.date("*t")
    if type(now) == "table" and now.day and now.month and now.wday then
        local w_name = WEEKDAYS[now.wday] or "Segunda-feira"
        local m_name = MONTHS[now.month] or "Novembro"
        local str = string.format("%s • %d de %s", w_name, now.day, m_name)
        return string.upper(str)
    end
    return string.upper(tostring(os.date("%A • %d de %B") or "HOJE"))
end

Keys.on("desktopcanvas", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

local function DesktopCanvasOverlay()
    local is_preview = Overlay.is_preview()

    -- 1. Relógio, Saudação e Data por extenso (DesktopClockWidget)
    local now_tab = if is_preview then { hour = 14 } else (os.date("*t") or { hour = 14 })
    local curr_hour = (type(now_tab) == "table" and tonumber(now_tab.hour)) or 14
    local greeting_str = if is_preview then "Boa tarde" else get_greeting(curr_hour, resolve_user_name())

    local time_str = if is_preview then "12:00" else tostring(os.date("%H:%M") or "12:00")
    local date_str = format_extended_date(is_preview)

    local clock_box = Zenith.Box({
        direction = "column",
        align_items = "center",
        justify_content = "center",
        gap = 2,
        width = "100%",
        height = CLOCK_BOX_H,
        children = {
            Zenith.Text({
                id = "desktop_canvas_greeting",
                text = greeting_str,
                font_size = Theme.font.label,
                font_weight = "bold",
                color = Theme.primary,
            }),
            Zenith.Text({
                id = "desktop_canvas_clock_time",
                text = time_str,
                font_size = Theme.font.display,
                font_weight = "bold",
                color = Theme.text,
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                children = {
                    Zenith.Box({
                        width = 4,
                        height = 10,
                        border_radius = Theme.radius.xs,
                        background = Theme.primary,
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
            }),
        },
    })

    -- 2. Telemetria de Sistema: CPU, RAM, Disco (DesktopMetricsWidget da QS)
    local cpu_pct = 24
    local mem_pct = 42
    local disk_pct = 55
    if not is_preview then
        local ok_cpu, c = pcall(function()
            local s = (Zenith :: any).Services
            return if s and type(s.Cpu) == "function" then s.Cpu() else nil
        end)
        if ok_cpu and type(c) == "table" and c.usage_percent ~= nil then
            cpu_pct = math.floor((tonumber(c.usage_percent) or 0) + 0.5)
        end

        local ok_mem, m = pcall(function()
            local s = (Zenith :: any).Services
            return if s and type(s.Memory) == "function" then s.Memory() else nil
        end)
        if ok_mem and type(m) == "table" and m.percent ~= nil then
            mem_pct = math.floor((tonumber(m.percent) or 0) + 0.5)
        end

        local ok_disk, d = pcall(function()
            local s = (Zenith :: any).Services
            return if s and type(s.Disk) == "function" then s.Disk() else nil
        end)
        if ok_disk and type(d) == "table" and d.percent ~= nil then
            disk_pct = math.floor((tonumber(d.percent) or 0) + 0.5)
        end
    end

    local metrics_card = Overlay.item("desktop_canvas_metrics", {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_around",
            width = "100%",
            children = {
                -- CPU Metric
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Zenith.Text({
                            text = "󰻠",
                            font_size = Theme.font.headline,
                            color = Theme.primary,
                        }),
                        Zenith.Box({
                            direction = "column",
                            gap = 2,
                            children = {
                                Zenith.Text({
                                    text = "CPU",
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                }),
                                Zenith.Text({
                                    text = string.format("%d%%", cpu_pct),
                                    font_size = Theme.font.label,
                                    font_weight = "bold",
                                    color = Theme.text,
                                }),
                            },
                        }),
                    },
                }),
                -- RAM Metric
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Zenith.Text({
                            text = "󰍛",
                            font_size = Theme.font.headline,
                            color = Theme.warning,
                        }),
                        Zenith.Box({
                            direction = "column",
                            gap = 2,
                            children = {
                                Zenith.Text({
                                    text = "RAM",
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                }),
                                Zenith.Text({
                                    text = string.format("%d%%", mem_pct),
                                    font_size = Theme.font.label,
                                    font_weight = "bold",
                                    color = Theme.text,
                                }),
                            },
                        }),
                    },
                }),
                -- DISK Metric
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Zenith.Text({
                            text = "󰋊",
                            font_size = Theme.font.headline,
                            color = Theme.success,
                        }),
                        Zenith.Box({
                            direction = "column",
                            gap = 2,
                            children = {
                                Zenith.Text({
                                    text = "DISCO",
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                }),
                                Zenith.Text({
                                    text = string.format("%d%%", disk_pct),
                                    font_size = Theme.font.label,
                                    font_weight = "bold",
                                    color = Theme.text,
                                }),
                            },
                        }),
                    },
                }),
            },
        }),
    }, {
        height = METRICS_H,
        on_click = if is_preview then nil else "popup:toggle:SystemMonitor",
    })

    -- 3. Visualizador de Espectro Sonoro (DesktopSpectrumWidget via CAVA)
    local sample_spectrum = { 0.2, 0.4, 0.6, 0.8, 0.9, 0.7, 0.5, 0.8, 1.0, 0.7, 0.6, 0.8, 0.5, 0.4, 0.3, 0.2 }
    -- Fora da prévia, sem dados do CAVA as barras ficam planas (nunca valores fictícios)
    local spectrum_values: { number } = if is_preview then sample_spectrum else {}
    if not is_preview then
        local ok_spec, spec = pcall(function()
            local s = (Zenith :: any).Services
            if s and type(s.Spectrum) == "function" then
                return s.Spectrum(16)
            end
            return nil
        end)
        if ok_spec and type(spec) == "table" and #spec > 0 then
            spectrum_values = spec
        end
    end

    local spectrum_bars: { any } = {}
    for i = 1, 16 do
        local raw_v = tonumber(spectrum_values[i]) or 0.1
        local bar_v = math.max(0.1, math.min(1.0, raw_v))
        local bar_h = math.max(4, math.floor(bar_v * 24))
        table.insert(
            spectrum_bars,
            Zenith.Box({
                width = 6,
                height = bar_h,
                border_radius = Theme.radius.xs,
                background = if i % 2 == 0 then Theme.primary else Theme.primary_container,
            })
        )
    end

    local spectrum_widget = Zenith.Box({
        id = "desktop_canvas_spectrum",
        direction = "row",
        align_items = "flex_end",
        justify_content = "center",
        gap = 4,
        width = "100%",
        height = SPECTRUM_H,
        padding = { horizontal = 8, vertical = 4 },
        background = Theme.surface_variant,
        border_radius = Theme.radius.md,
        children = spectrum_bars,
    })

    -- 4. Clima resumido (serviço Weather ou dados simulados em preview)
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
        else (if w_temp ~= nil then "Tempo estável" else "Indisponível")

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
    }, { height = WEATHER_H, on_click = if Overlay.is_preview() then nil else "weather:refresh" })

    -- 5. Bloco de notas rápidas (DesktopNotesWidget da QS com status e persistência)
    local default_note = "Sem notas"
    local note_content = if is_preview then default_note
        else tostring(Store.get("ui.desktop_canvas.notes", default_note) or default_note)

    local notes_card = Overlay.item("desktop_canvas_notes", {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Zenith.Box({
                            width = 8,
                            height = 8,
                            border_radius = Theme.radius.full,
                            background = Theme.success,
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
                    text = "󰄲",
                    font_size = Theme.font.label,
                    color = Theme.success,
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

    local show_clock = Store.get("overlays.desktop_canvas.show_clock", true) ~= false
    local show_weather = Store.get("overlays.desktop_canvas.show_weather", true) ~= false
    local show_notes = Store.get("overlays.desktop_canvas.show_notes", true) ~= false

    local body: { any } = {
        Overlay.title("󰧨", "Área de Trabalho", "Canvas ambiental"),
    }

    local items_h = 0
    if show_clock then
        table.insert(body, clock_box)
        items_h = items_h + CLOCK_BOX_H
    end
    table.insert(body, metrics_card)
    items_h = items_h + METRICS_H
    table.insert(body, spectrum_widget)
    items_h = items_h + SPECTRUM_H
    if show_weather then
        table.insert(body, weather_card)
        items_h = items_h + WEATHER_H
    end
    if show_notes then
        table.insert(body, notes_card)
        items_h = items_h + NOTES_H
    end

    local is_persistent = Store.get("overlays.desktop_canvas.persistent", true) ~= false
    local win_height = PAD_Y + TITLE_H + items_h + ((#body - 1) * GAP)

    return Overlay.window({
        side = "center",
        width = CANVAS_WIDTH,
        height = win_height,
        layer = if is_persistent then "bottom" else "overlay",
        keyboard = if is_persistent then "none" else "on_demand",
    }, body)
end

Overlay.register("DesktopCanvas", DesktopCanvasOverlay)
return DesktopCanvasOverlay()
