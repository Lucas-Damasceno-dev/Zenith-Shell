--!strict
-- Zenith Desktop Shell — Modular Time & Date Status Bar Widget
-- High-performance reactive clock & calendar component with customizable formatting

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")

export type ClockWidgetProps = {
    compact: boolean?,
    widget_bg: boolean?,
    height: (number | string)?,
}

-- Fallback calendar lookup tables (Portuguese / Universal)
local WEEKDAYS_SHORT = { "Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb" }
local WEEKDAYS_LONG = { "Domingo", "Segunda-feira", "Terça-feira", "Quarta-feira", "Quinta-feira", "Sexta-feira", "Sábado" }
local MONTHS_SHORT = { "Jan", "Fev", "Mar", "Abr", "Mai", "Jun", "Jul", "Ago", "Set", "Out", "Nov", "Dez" }
local MONTHS_LONG = { "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro" }

local function resolve_system_date(): (number, number, number, number)
    local ok, comp = pcall(function()
        if (Zenith :: any).Services and type((Zenith :: any).Services.date) == "function" then
            local d = (Zenith :: any).Services.date()
            if type(d) == "table" and d.year and d.month and d.day then
                return d.year, d.month, d.day, (d.weekday or 0)
            end
        end
        return nil, nil, nil, nil
    end)
    if ok and comp then
        return comp, select(2, pcall(function() return (Zenith :: any).Services.date().month end)), 1, 0
    end
    -- Fallback default date: 2026-11-03 (Tue)
    return 2026, 11, 3, 2
end

local function format_time_str(raw_time: string, format_24h: boolean, show_seconds: boolean): string
    if #raw_time < 5 then
        return raw_time
    end
    local h_str = string.sub(raw_time, 1, 2)
    local m_str = string.sub(raw_time, 4, 5)
    local s_str = if #raw_time >= 8 then string.sub(raw_time, 7, 8) else "00"

    local hour = tonumber(h_str) or 0

    if format_24h then
        if show_seconds and #raw_time >= 8 then
            return string.format("%02d:%s:%s", hour, m_str, s_str)
        else
            return string.format("%02d:%s", hour, m_str)
        end
    else
        local suffix = if hour >= 12 then "PM" else "AM"
        local hour_12 = if hour == 0 then 12 elseif hour > 12 then hour - 12 else hour
        if show_seconds and #raw_time >= 8 then
            return string.format("%d:%s:%s %s", hour_12, m_str, s_str, suffix)
        else
            return string.format("%d:%s %s", hour_12, m_str, suffix)
        end
    end
end

local function format_date_str(date_format: string): string
    local year, month, day, weekday = 2026, 11, 3, 2
    pcall(function()
        if (Zenith :: any).Services and type((Zenith :: any).Services.date) == "function" then
            local d = (Zenith :: any).Services.date()
            if type(d) == "table" and d.year then
                year = d.year
                month = d.month
                day = d.day
                weekday = d.weekday
            end
        end
    end)

    -- Weekday in 1..7 range (0 is Sun)
    local w_idx = (weekday % 7) + 1
    local m_idx = math.max(1, math.min(12, month))

    local w_short = WEEKDAYS_SHORT[w_idx] or "Ter"
    local w_long = WEEKDAYS_LONG[w_idx] or "Terça-feira"
    local m_short = MONTHS_SHORT[m_idx] or "Nov"

    if date_format == "compact" then
        return string.format("%02d/%02d", day, month)
    elseif date_format == "iso" then
        return string.format("%04d-%02d-%02d", year, month, day)
    elseif date_format == "extended" then
        return string.format("%s, %02d %s", w_long, day, m_short)
    else
        -- "standard"
        return string.format("%s, %02d %s", w_short, day, m_short)
    end
end

local function Clock(props: ClockWidgetProps?)
    local enabled = Store.get("bar.clock.enabled", true)
    if not enabled then
        return Zenith.Box({
            id = "zenith_clock_widget",
            direction = "row",
            width = 0,
            height = 0,
            children = {},
        })
    end

    local is_compact = if props and props.compact ~= nil then props.compact else Store.get("bar.styling_scope.compact_mode", false)
    local has_widget_bg = if props and props.widget_bg ~= nil then props.widget_bg else Store.get("bar.styling_scope.widget_background", false)

    local format_24h = Store.get("bar.clock.format_24h", true)
    local show_seconds = Store.get("bar.clock.show_seconds", Store.get("secondPrecision", false))
    local show_date = Store.get("bar.clock.show_date", true)
    local date_format = Store.get("bar.clock.date_format", "standard")
    local show_icon = Store.get("bar.clock.show_icon", true)
    local click_action = Store.get("bar.clock.click_action", "popup:toggle:Settings")

    -- Query raw time & date
    local raw_time, raw_date = "12:00:00", "Ter, 03 Nov"
    pcall(function()
        if (Zenith :: any).Services and type((Zenith :: any).Services.time) == "function" then
            local t, d = (Zenith :: any).Services.time()
            if t then raw_time = t end
            if d then raw_date = d end
        end
    end)

    -- Dynamic Reactive Text Bindings
    local time_text: any = nil
    local has_signals = (Zenith :: any).Signals ~= nil and (Zenith :: any).Signals.Time ~= nil
    if has_signals and format_24h and not show_seconds then
        -- Direct zero-cost reactive binding with C++ / Rust engine
        time_text = (Zenith :: any).Signals.Time
    else
        time_text = format_time_str(raw_time, format_24h, show_seconds)
    end

    local date_text: any = nil
    if has_signals and (Zenith :: any).Signals.Date ~= nil and date_format == "standard" then
        date_text = (Zenith :: any).Signals.Date
    else
        date_text = format_date_str(date_format)
    end

    -- Container Styling
    local bg_color = if has_widget_bg then Theme.alpha(Theme.surface, 0.85) else "transparent"
    local b_width = if has_widget_bg then 1 else 0
    local b_color = if has_widget_bg then Theme.border else "transparent"
    local b_radius = if has_widget_bg then 8 else 6
    local pad_h = if has_widget_bg then (if is_compact then 8 else 12) else (if is_compact then 4 else 6)
    local pad_v = if is_compact then 2 else 4

    local children: { any } = {}

    -- 1. Clock Glyph Icon
    if show_icon then
        table.insert(children, Zenith.Text({
            id = "clock_icon",
            text = "󰅐",
            font_size = if is_compact then 11 else 13,
            color = Theme.primary,
        }))
    end

    -- 2. Time Text
    table.insert(children, Zenith.Text({
        id = "zenith_clock_time",
        text = time_text,
        font_size = if is_compact then 11 else 12,
        font_weight = "bold",
        color = Theme.text,
    }))

    -- 3. Visual Separator & Date Text
    if show_date then
        table.insert(children, Zenith.Box({
            id = "clock_date_separator",
            width = 1,
            height = if is_compact then 10 else 12,
            background = Theme.border,
            children = {},
        }))

        table.insert(children, Zenith.Text({
            id = "zenith_clock_date",
            text = date_text,
            font_size = if is_compact then 10 else 11,
            font_weight = "medium",
            color = Theme.text_muted,
        }))
    end

    local tooltip_str = string.format(
        "Data e Hora: %s • %s\n• Clique: %s\n• Clique Direito: Configurações",
        tostring(raw_date),
        tostring(raw_time),
        if click_action == "popup:toggle:Calendar" then "Abrir Calendário" else "Abrir Configurações"
    )

    return Zenith.Box({
        id = "zenith_clock_widget",
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = if is_compact then 4 else 6,
        padding = { horizontal = pad_h, vertical = pad_v },
        background = bg_color,
        border_width = b_width,
        border_color = b_color,
        border_radius = b_radius,
        cursor = "pointer",
        tooltip = tooltip_str,
        on_click = click_action,
        on_right_click = "popup:toggle:Settings",
        children = children,
    })
end

return Clock
