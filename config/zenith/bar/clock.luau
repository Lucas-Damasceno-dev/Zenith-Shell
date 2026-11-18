--!strict
-- Zenith Desktop Shell — Modular Time & Date Status Bar Widget
-- High-performance reactive clock & calendar component with customizable formatting

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

export type ClockWidgetProps = {
    compact: boolean?,
    widget_bg: boolean?,
    height: (number | string)?,
}

-- Fallback calendar lookup tables (Portuguese / Universal)
local WEEKDAYS_SHORT = { "Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb" }
local WEEKDAYS_LONG = { "Domingo", "Segunda-feira", "Terça-feira", "Quarta-feira", "Quinta-feira", "Sexta-feira", "Sábado" }
local MONTHS_SHORT = { "Jan", "Fev", "Mar", "Abr", "Mai", "Jun", "Jul", "Ago", "Set", "Out", "Nov", "Dez" }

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

    local is_compact = Common.style(props)

    local format_24h = Store.get("bar.clock.format_24h", true)
    local show_seconds = Store.get("bar.clock.show_seconds", false)
    local show_date = Store.get("bar.clock.show_date", true)
    local date_format = Store.get("bar.clock.date_format", "standard")
    local show_icon = Store.get("bar.clock.show_icon", true)
    local click_action = Store.get("bar.clock.click_action", "popup:toggle:Calendar")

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

    local children: { any } = {}

    -- 1. Clock Glyph Icon
    if show_icon then
        table.insert(children, Zenith.Text({
            id = "clock_icon",
            text = "󰅐",
            font_size = Common.icon_size(is_compact),
            color = Common.icon_color(),
        }))
    end

    -- 2. Time Text
    table.insert(children, Zenith.Text({
        id = "zenith_clock_time",
        text = time_text,
        -- Dígitos proporcionais (ex.: Inter) mudam a largura a cada minuto/segundo: reserva a do modelo
        width_template = (string.gsub(format_time_str("00:00:00", format_24h, show_seconds), "%d", "0")),
        font_family = Theme.mono, -- dígitos de largura igual
        font_size = Common.text_size(is_compact) + 1,
        font_weight = "semibold",
        color = Theme.text,
    }))

    -- 3. Visual Separator & Date Text
    if show_date then
        table.insert(children, Common.separator("clock_date_separator", is_compact))

        table.insert(children, Zenith.Text({
            id = "zenith_clock_date",
            text = date_text,
            font_size = Common.text_size(is_compact),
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

    return Common.frame("zenith_clock_widget", props, {
        tooltip = tooltip_str,
        on_click = click_action,
        children = children,
    })
end

return Clock
