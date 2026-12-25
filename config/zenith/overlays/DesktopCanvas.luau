--!strict
-- Zenith Desktop Shell — Overlay Desktop Canvas
-- Canvas ambiental de área de trabalho com relógio tipográfico de grandes dimensões,
-- data formatada por extenso, telemetria de hardware (CPU/RAM/Disco), espectro de áudio (CAVA),
-- resumo meteorológico e notas rápidas (DesktopNotes).
-- Alinhado com modules/canvas/* da Quickshell.

local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Charts = Zenith.import("core/charts")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap padrão entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local CLOCK_BOX_H = 76 -- altura do bloco central de relógio, saudação e data
local METRICS_H = 78 -- altura do bloco de anéis circulares de telemetria (ring 46 + gap 4 + label 14 + padding 12 + border 2)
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

    -- 2. Telemetria de Sistema: anéis circulares CPU, RAM, Disco e Temperatura (DesktopMetricsWidget da QS)
    local cpu_pct = 24
    local mem_pct = 42
    local disk_pct = 55
    local temp_c: number? = if is_preview then 48 else nil
    if not is_preview then
        local ok_cpu, c = pcall(function()
            local s = (Zenith :: any).Services
            return if s and type(s.Cpu) == "function" then s.Cpu() else nil
        end)
        if ok_cpu and type(c) == "table" then
            if c.usage_percent ~= nil then
                cpu_pct = math.floor((tonumber(c.usage_percent) or 0) + 0.5)
            end
            local raw_temp = tonumber(c.temp or c.temperature)
            if raw_temp ~= nil then
                temp_c = raw_temp
            end
        end
        if temp_c == nil then
            temp_c = tonumber(Store.get("ephemeral:sysmon.temp_c", nil))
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

    local gpu_pct: number? = nil
    if not is_preview then
        local gpu = Common.service("Gpu")
        if type(gpu) == "table" and gpu.available == true then
            local raw_gpu_pct = tonumber(gpu.percent or gpu.usage_percent or gpu.utilization)
            if raw_gpu_pct ~= nil then
                gpu_pct = math.max(0, math.min(100, math.floor(raw_gpu_pct + 0.5)))
            end
        end
    end

    local function metric_ring(ring_id: string, pct: number, label: string, value_text: string, color: string, icon_name: string)
        return Zenith.Box({
            id = ring_id,
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 4,
            children = {
                Charts.ring_gauge(46, pct, {
                    color = color,
                    stroke_w = 3.8,
                    icon = icon_name,
                    icon_size = 18,
                }),
                Zenith.Text({
                    text = label .. " " .. value_text,
                    font_family = Theme.mono,
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = Theme.text,
                }),
            },
        })
    end

    local ring_children: { any } = {
        metric_ring("desktop_canvas_ring_cpu", cpu_pct, "CPU", string.format("%d%%", cpu_pct), Theme.primary, "cpu"),
        metric_ring("desktop_canvas_ring_ram", mem_pct, "RAM", string.format("%d%%", mem_pct), Theme.warning, "memory"),
        metric_ring("desktop_canvas_ring_disk", disk_pct, "DISCO", string.format("%d%%", disk_pct), Theme.success, "disk"),
    }
    if gpu_pct ~= nil then
        table.insert(ring_children, metric_ring(
            "desktop_canvas_ring_gpu",
            gpu_pct,
            "GPU",
            string.format("%d%%", gpu_pct),
            Theme.secondary,
            "gpu"
        ))
    elseif temp_c ~= nil then
        local t_val = math.floor(temp_c + 0.5)
        local t_color = if t_val >= 80 then Theme.error elseif t_val >= 65 then Theme.warning else Theme.success
        table.insert(ring_children, metric_ring(
            "desktop_canvas_ring_temp",
            math.max(0, math.min(100, t_val)),
            "TEMP",
            string.format("%d°C", t_val),
            t_color,
            "thermometer"
        ))
    end

    local metrics_card = Overlay.item("desktop_canvas_metrics", {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_around",
            width = "100%",
            children = ring_children,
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
        icon = "weather_cloud",
        city = "São Paulo",
    } else (Common.service("Weather") or {})

    local w_temp = tonumber(weather_snap.temp)
    local w_cond = tostring(weather_snap.condition or "")
    local w_icon = tostring(weather_snap.icon or "weather_cloud")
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
                Icons.resolve(w_icon, Theme.font.display, Theme.primary, "desktop_canvas_weather_icon"),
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
    local raw_note = if is_preview then default_note else Store.get("ui.desktop_canvas.notes", default_note)
    local note_str = if raw_note == nil then "" else tostring(raw_note)
    local note_content = if string.match(note_str, "^%s*$") ~= nil then default_note else note_str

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
                            background = Theme.primary,
                        }),
                        Zenith.Text({
                            text = "Notas Rápidas",
                            font_size = Theme.font.caption,
                            font_weight = "bold",
                            color = Theme.text_muted,
                        }),
                    },
                }),
                Icons.node("check_square", Theme.font.label, Theme.primary),
            },
        }),
        Zenith.Text({
            id = "desktop_canvas_note_content",
            text = note_content,
            font_size = Theme.font.body,
            color = Theme.text,
            wrap = true,
        }),
    }, {
        height = NOTES_H,
        highlight = Theme.alpha(Theme.primary, 0.28),
    })

    local show_clock = Store.get("overlays.desktop_canvas.show_clock", true) ~= false
    local show_weather = Store.get("overlays.desktop_canvas.show_weather", true) ~= false
    local show_notes = Store.get("overlays.desktop_canvas.show_notes", true) ~= false
    local layout_mode = tostring(Store.get("overlays.desktop_canvas.layout", "compact") or "compact")
    local is_persistent = Store.get("overlays.desktop_canvas.persistent", true) ~= false

    if layout_mode == "corners" and not is_preview then
        local low_power = Store.get("appearance.low_power", false) == true
        local corner_bg = Theme.alpha(Theme.background, if low_power then 1.0 else 0.88)
        local corner_border = Theme.alpha(Theme.border, 0.56)

        local top_left_children: { any } = {}
        if show_clock then
            table.insert(top_left_children, clock_box)
        end
        if show_weather then
            table.insert(top_left_children, weather_card)
        end

        local top_left = if #top_left_children > 0
            then Zenith.Box({
                id = "desktop_canvas_corner_top_left",
                direction = "column",
                gap = 8,
                width = 340,
                padding = 14,
                background = corner_bg,
                border_width = 1,
                border_color = corner_border,
                border_radius = Theme.radius.popup,
                children = top_left_children,
            })
            else Zenith.Box({ width = 0, height = 0 })

        local top_right = Zenith.Box({
            id = "desktop_canvas_corner_top_right",
            direction = "column",
            width = 320,
            children = { metrics_card },
        })

        local bottom_left = Zenith.Box({
            id = "desktop_canvas_corner_bottom_left",
            direction = "column",
            width = 220,
            children = { spectrum_widget },
        })

        local bottom_right = if show_notes
            then Zenith.Box({
                id = "desktop_canvas_corner_bottom_right",
                direction = "column",
                width = 280,
                children = { notes_card },
            })
            else Zenith.Box({ width = 0, height = 0 })

        return Zenith.Window({
            anchor = "all",
            layer = if is_persistent then "bottom" else "top",
            keyboard = "none",
            exclusive_zone = 0,
            children = {
                Zenith.Box({
                    id = "desktop_canvas_corners",
                    direction = "column",
                    justify_content = "space_between",
                    width = "100%",
                    height = "100%",
                    padding = 24,
                    background = "transparent",
                    children = {
                        Zenith.Box({
                            id = "desktop_canvas_top_row",
                            direction = "row",
                            justify_content = "space_between",
                            align_items = "flex_start",
                            width = "100%",
                            children = { top_left, top_right },
                        }),
                        Zenith.Box({
                            id = "desktop_canvas_bottom_row",
                            direction = "row",
                            justify_content = "space_between",
                            align_items = "flex_end",
                            width = "100%",
                            children = { bottom_left, bottom_right },
                        }),
                    },
                }),
            },
        })
    end

    local body: { any } = {
        Overlay.title("monitor", "Área de Trabalho", "Canvas ambiental"),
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
