--!strict
-- Zenith Desktop Shell — Overlay Calendário
-- Mês corrente com destaque do dia de hoje; setas navegam entre meses (ui.calendar.offset).
-- overlays.calendar.week_start (sunday|monday) e overlays.calendar.dim_weekends (Configurações › Overlays).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local NAV_H = 34 -- altura da barra de navegação de mês (Overlay.button)
local HEADER_H = 20 -- altura do cabeçalho de dias da semana
local DAY_H = 30 -- altura da célula de cada dia
local ROW_GAP = 2 -- gap entre linhas de semanas
local SELECTED_LABEL_H = 16 -- altura da linha de data selecionada
local TODAY_BTN_H = 34 -- altura do botão "Hoje" (Overlay.button)

Keys.on("calendar", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    if key == "Left" or key == "PageUp" then
        local offset = tonumber(Store.get("ui.calendar.offset", 0)) or 0
        Store.set("ui.calendar.offset", offset - 1)
        return true
    elseif key == "Right" or key == "PageDown" then
        local offset = tonumber(Store.get("ui.calendar.offset", 0)) or 0
        Store.set("ui.calendar.offset", offset + 1)
        return true
    end
    if mods and mods.input then
        return nil
    end
    if key == "t" then
        Store.set("ui.calendar.offset", 0)
        return true
    end
    return nil
end)

local MONTHS = { "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro" }
local WEEKDAYS = { "D", "S", "T", "Q", "Q", "S", "S" }
local WEEKDAYS_FULL = { "Domingo", "Segunda", "Terça", "Quarta", "Quinta", "Sexta", "Sábado" }

local function format_selected(iso: string): string
    local sy_s, sm_s, sd_s = string.match(iso, "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not sy_s or not sm_s or not sd_s then
        return ""
    end
    local sy, sm, sd = tonumber(sy_s), tonumber(sm_s), tonumber(sd_s)
    if not sy or not sm or not sd or sm < 1 or sm > 12 or sd < 1 or sd > 31 then
        return ""
    end
    local t = os.time({ year = sy, month = sm, day = sd, hour = 12 })
    local d = (os.date("*t", t) :: any) :: any
    local wname = WEEKDAYS_FULL[d.wday] or ""
    local mname = string.lower(MONTHS[sm] or "")
    return string.format("%s, %d de %s", wname, sd, mname)
end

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
    local selected = tostring(Store.get("ui.calendar.selected", "") or "")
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
            local iso_date = if valid then string.format("%04d-%02d-%02d", year, month, day) else ""
            local is_selected = valid and selected == iso_date
            local weekend = is_weekend(col)
            local cell_day = day
            local on_click = if valid then function()
                local target = string.format("%04d-%02d-%02d", year, month, cell_day)
                local cur = tostring(Store.get("ui.calendar.selected", "") or "")
                if cur == target then
                    Store.set("ui.calendar.selected", "")
                else
                    Store.set("ui.calendar.selected", target)
                end
            end else nil

            table.insert(cells, Zenith.Box({
                id = if valid then "calendar_day_" .. tostring(day) else nil,
                width = cell,
                height = 30,
                align_items = "center",
                justify_content = "center",
                background = if is_today then Theme.primary elseif is_selected then Theme.primary_container else "transparent",
                border_radius = Theme.radius.md,
                hover_background = if valid and not is_today and not is_selected then Theme.hover else nil,
                cursor = if valid then "pointer" else nil,
                on_click = on_click,
                children = if valid then {
                    Zenith.Text({
                        text = tostring(day),
                        font_size = Theme.font.body,
                        font_weight = if is_today or is_selected then "bold" else "medium",
                        color = if is_today then Theme.on_primary elseif is_selected then Theme.text elseif weekend then Theme.text_muted else Theme.text,
                    }),
                } else {},
            }))
            day += 1
        end
        table.insert(rows, Zenith.Box({ direction = "row", children = cells }))
    end

    local selected_label = if selected ~= "" then format_selected(selected) else ""
    local win_children: { any } = {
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
    }
    if selected_label ~= "" then
        table.insert(win_children, Zenith.Text({
            id = "calendar_selected_label",
            text = selected_label,
            font_size = Theme.font.caption,
            color = Theme.text_muted,
        }))
    end
    table.insert(win_children, Overlay.button("calendar_today", "󰃭", "Hoje", function() Store.set("ui.calendar.offset", 0) end, { accent = offset ~= 0 }))

    local num_weeks = #rows - 1
    local grid_h = HEADER_H + num_weeks * DAY_H + num_weeks * ROW_GAP
    local has_selected = selected_label ~= ""
    local num_children = 3 + (if has_selected then 1 else 0)
    local gaps_h = (num_children - 1) * GAP
    local selected_h = if has_selected then SELECTED_LABEL_H else 0
    local win_height = PAD_Y + NAV_H + grid_h + selected_h + TODAY_BTN_H + gaps_h + 4
    return Overlay.window({ width = 300, height = win_height }, win_children)
end

Overlay.register("Calendar", Calendar)
return Calendar()
