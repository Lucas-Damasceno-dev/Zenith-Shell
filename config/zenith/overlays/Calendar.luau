--!strict
-- Zenith Desktop Shell — Overlay Calendário
-- Mês corrente com destaque do dia de hoje; setas navegam entre meses (ui.calendar.offset).
-- overlays.calendar.week_start (sunday|monday) e overlays.calendar.dim_weekends (Configurações › Overlays).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")

local MONTHS = { "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro" }
local WEEKDAYS = { "D", "S", "T", "Q", "Q", "S", "S" }

local function today(): (number, number, number)
    local d = os.date("*t") :: any
    return d.year, d.month, d.day
end

local function days_in_month(year: number, month: number): number
    return (os.date("*t", os.time({ year = year, month = month + 1, day = 0 }) :: any) :: any).day
end

-- 1 = domingo
local function first_weekday(year: number, month: number): number
    return (os.date("*t", os.time({ year = year, month = month, day = 1 }) :: any) :: any).wday
end

local function Calendar()
    local ty, tm, td = today()
    local offset = tonumber(Store.get("ui.calendar.offset", 0)) or 0
    local month0 = (tm - 1) + offset
    local year = ty + math.floor(month0 / 12)
    local month = (month0 % 12) + 1

    local cell = 38
    -- Semana a partir de segunda: colunas deslocadas em 1 (coluna 1 = segunda, 7 = domingo)
    local monday = Store.get("overlays.calendar.week_start", "sunday") == "monday"
    local dim_weekends = Store.get("overlays.calendar.dim_weekends", true) ~= false
    local shift = if monday then 1 else 0
    local function is_weekend(col: number): boolean
        local wday = ((col - 1 + shift) % 7) + 1 -- 1 = domingo, 7 = sábado
        return dim_weekends and (wday == 1 or wday == 7)
    end
    local header: { any } = {}
    for i = 1, 7 do
        local w = WEEKDAYS[((i - 1 + shift) % 7) + 1]
        local weekend = is_weekend(i)
        table.insert(header, Zenith.Box({ width = cell, height = 20, align_items = "center", justify_content = "center", children = {
            Zenith.Text({ text = w, font_size = Theme.font.caption, font_weight = "bold", color = if weekend then Theme.outline else Theme.text_muted }),
        } }))
    end

    local rows: { any } = { Zenith.Box({ direction = "row", children = header }) }
    local first = first_weekday(year, month)
    local total = days_in_month(year, month)
    local day = 1 - ((first - 1 - shift) % 7)
    for _ = 1, 6 do
        if day > total then
            break
        end
        local cells: { any } = {}
        for col = 1, 7 do
            local valid = day >= 1 and day <= total
            local is_today = valid and year == ty and month == tm and day == td
            local weekend = is_weekend(col)
            table.insert(cells, Zenith.Box({
                id = if valid then "calendar_day_" .. tostring(day) else nil,
                width = cell,
                height = 30,
                align_items = "center",
                justify_content = "center",
                background = if is_today then Theme.primary else "transparent",
                border_radius = Theme.radius.md,
                children = if valid then {
                    Zenith.Text({
                        text = tostring(day),
                        font_size = Theme.font.body,
                        font_weight = if is_today then "bold" else "medium",
                        color = if is_today then Theme.on_primary elseif weekend then Theme.text_muted else Theme.text,
                    }),
                } else {},
            }))
            day += 1
        end
        table.insert(rows, Zenith.Box({ direction = "row", children = cells }))
    end

    return Overlay.window({ width = 300, height = 330 }, {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Overlay.button("calendar_prev", "󰅁", "", function() Store.set("ui.calendar.offset", offset - 1) end),
                Zenith.Box({ direction = "column", align_items = "center", children = {
                    Zenith.Text({ id = "calendar_title", text = MONTHS[month] .. " " .. tostring(year), font_size = Theme.font.title, font_weight = "bold", color = Theme.text }),
                    Zenith.Text({ text = if offset == 0 then "Hoje: " .. tostring(td) else "Clique em Hoje para voltar", font_size = Theme.font.caption, color = Theme.text_muted }),
                } }),
                Overlay.button("calendar_next", "󰅂", "", function() Store.set("ui.calendar.offset", offset + 1) end),
            },
        }),
        Zenith.Box({ direction = "column", gap = 2, width = "100%", align_items = "center", children = rows }),
        Overlay.button("calendar_today", "󰃭", "Hoje", function() Store.set("ui.calendar.offset", 0) end, { accent = offset ~= 0 }),
    })
end

Overlay.register("Calendar", Calendar)
return Calendar()
