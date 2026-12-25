--!strict
-- Zenith Desktop Shell — Overlay Calendário & Produtividade
-- Mês corrente com destaque do dia de hoje; navegação entre meses (ui.calendar.offset),
-- saudação baseada no horário, seleção de data e indicação de agenda/tarefas.
-- Abas com paridade estrita com Quickshell CalendarPopup.qml:
-- 0: Calendário (Mês & Agenda de Eventos), 1: Tarefas (To-Do), 2: Pomodoro (Foco & Pausa), 3: Cronômetro.
-- overlays.calendar.week_start (sunday|monday) e overlays.calendar.dim_weekends (Configurações › Overlays).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")
local PomoEngine = Zenith.import("core/pomodoro")

local function toggle_stopwatch()
    local now = os.time()
    local sw_run = Store.get("ui.calendar.sw_running", false) == true
    if sw_run then
        local started_at = tonumber(Store.get("ui.calendar.sw_started_at", 0)) or 0
        local elapsed = if started_at > 0
            then math.max(0, now - started_at)
            else (tonumber(Store.get("ui.calendar.sw_elapsed", 0)) or 0)
        Store.set("ui.calendar.sw_running", false)
        Store.set("ui.calendar.sw_started_at", 0)
        Store.set("ui.calendar.sw_elapsed", elapsed)
    else
        local elapsed = tonumber(Store.get("ui.calendar.sw_elapsed", 0)) or 0
        Store.set("ui.calendar.sw_started_at", now - elapsed)
        Store.set("ui.calendar.sw_running", true)
    end
end

local function sync_stopwatch(is_prev: boolean): (boolean, number)
    local sw_running = Store.get("ui.calendar.sw_running", false) == true
    local sw_elapsed = tonumber(Store.get("ui.calendar.sw_elapsed", 0)) or 0
    if is_prev then
        return sw_running, sw_elapsed
    end
    local now = os.time()
    local started_at = tonumber(Store.get("ui.calendar.sw_started_at", 0)) or 0
    if sw_running then
        if started_at <= 0 then
            started_at = now - sw_elapsed
            Store.set("ui.calendar.sw_started_at", started_at)
        end
        local new_elapsed = math.max(0, now - started_at)
        if new_elapsed ~= sw_elapsed then
            sw_elapsed = new_elapsed
            Store.set("ui.calendar.sw_elapsed", sw_elapsed)
        end
    elseif started_at > 0 then
        Store.set("ui.calendar.sw_started_at", 0)
    end
    return sw_running, sw_elapsed
end

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local HERO_H = 66 -- altura do hero editorial compacto (relógio + badges + 4 chips de contagem)
local NAV_H = 32 -- altura da barra de navegação de mês (Overlay.button) = Theme.control.height
local HEADER_H = 20 -- altura do cabeçalho de dias da semana
local DAY_H = 30 -- altura da célula de cada dia
local WEEK_STRIP_H = 54 -- altura da faixa semanal (7 colunas)
local ROW_GAP = 2 -- gap entre linhas de semanas
local SELECTED_LABEL_H = 16 -- altura da linha de data selecionada
local TODAY_BTN_H = 32 -- altura do botão "Hoje" (Overlay.button) = Theme.control.height
local TABS_H = 30 -- altura da barra de abas

export type CalendarEvent = {
    title: string,
    date: string,
    hour: string?,
}

export type TodoItem = {
    id: string,
    title: string,
    completed: boolean,
    priority: boolean?,
    date: string?,
}

export type TabDef = {
    idx: number,
    label: string,
    icon: string,
    badge: string?,
}

local MONTHS = { "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho", "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro" }
local WEEKDAYS = { "D", "S", "T", "Q", "Q", "S", "S" }
local WEEKDAYS_SHORT = { "Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb" }
local WEEKDAYS_FULL = { "Domingo", "Segunda", "Terça", "Quarta", "Quinta", "Sexta", "Sábado" }

local function greeting(): string
    local h = tonumber(os.date("%H")) or 12
    if h >= 5 and h < 12 then
        return "Bom dia"
    elseif h >= 12 and h < 18 then
        return "Boa tarde"
    end
    return "Boa noite"
end

local function read_hero_time(is_prev: boolean): string
    if is_prev then
        return "12:00"
    end
    local raw_time = "12:00"
    pcall(function()
        local services = (Zenith :: any).Services
        if type(services) == "table" and type(services.time) == "function" then
            local t = services.time()
            if type(t) == "string" and t ~= "" then
                raw_time = if #t >= 5 then string.sub(t, 1, 5) else t
            end
        end
    end)
    return raw_time
end

local function get_notes(is_prev: boolean): { string }
    if is_prev then
        return {
            "Revisar paleta Light Mode",
            "Finalizar Wave 3A",
            "Testar snapshots 1366×768",
        }
    end
    local raw = Store.get("ui.desktop_canvas.notes", "")
    local out: { string } = {}
    if type(raw) == "string" then
        for line in string.gmatch(raw .. "\n", "([^\r\n]*)\r?\n") do
            local clean = string.gsub(line, "^%s+", "")
            clean = string.gsub(clean, "%s+$", "")
            if clean ~= "" and clean ~= "Sem notas" then
                table.insert(out, clean)
            end
        end
    elseif type(raw) == "table" then
        for _, entry in ipairs(raw :: { any }) do
            local clean = string.gsub(tostring(entry or ""), "^%s+", "")
            clean = string.gsub(clean, "%s+$", "")
            if clean ~= "" and clean ~= "Sem notas" then
                table.insert(out, clean)
            end
        end
    end
    return out
end

local function save_notes(list: { string })
    if Overlay.is_preview() then return end
    Store.set("ui.desktop_canvas.notes", table.concat(list, "\n"))
end

local function add_note(text: string)
    if Overlay.is_preview() then return end
    local clean = string.gsub(text, "^%s+", "")
    clean = string.gsub(clean, "%s+$", "")
    if clean == "" then return end
    local cur = get_notes(false)
    local updated: { string } = { clean }
    for _, line in ipairs(cur) do
        table.insert(updated, line)
    end
    save_notes(updated)
    Store.set("ephemeral:calendar.note_new", "")
end

local function delete_note(idx: number)
    if Overlay.is_preview() then return end
    local cur = get_notes(false)
    local updated: { string } = {}
    for i, line in ipairs(cur) do
        if i ~= idx then
            table.insert(updated, line)
        end
    end
    save_notes(updated)
end

local function parse_iso_date(iso: string): (number?, number?, number?)
    local sy_s, sm_s, sd_s = string.match(iso, "^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not sy_s or not sm_s or not sd_s then
        return nil, nil, nil
    end
    local sy, sm, sd = tonumber(sy_s), tonumber(sm_s), tonumber(sd_s)
    if not sy or not sm or not sd or sm < 1 or sm > 12 or sd < 1 or sd > 31 then
        return nil, nil, nil
    end
    return sy, sm, sd
end

local function format_selected(iso: string): string
    local sy, sm, sd = parse_iso_date(iso)
    if not sy or not sm or not sd then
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

local function format_timer(secs: number): string
    local s = math.max(0, math.floor(secs))
    local m = math.floor(s / 60)
    local rem_s = s % 60
    return string.format("%02d:%02d", m, rem_s)
end

local function format_stopwatch(secs: number): string
    local s = math.max(0, math.floor(secs))
    local h = math.floor(s / 3600)
    local m = math.floor((s % 3600) / 60)
    local rem_s = s % 60
    if h > 0 then
        return string.format("%d:%02d:%02d", h, m, rem_s)
    end
    return string.format("%02d:%02d", m, rem_s)
end

-- Carregamento de eventos reais via serviço nativo CalendarEvents (~/.local/state/{zenith,quickshell}/calendar-events.json)
local function refresh_events(is_prev: boolean)
    if is_prev then return end
    local now = os.time()
    local last_ts = tonumber(Store.get("ephemeral:calendar.events_ts", 0)) or 0
    if now - last_ts < 5 then return end
    Store.set("ephemeral:calendar.events_ts", now)

    local services = (Zenith :: any).Services
    local fn = if type(services) == "table" then services.CalendarEvents else nil
    if type(fn) ~= "function" then
        return
    end
    local ok, p = pcall(fn)
    if not ok or type(p) ~= "table" or type(p.andThen) ~= "function" then
        return
    end
    p:andThen(function(res: any): any
        if type(res) ~= "table" then
            return nil
        end
        local list: { CalendarEvent } = {}
        for _, ev in ipairs(res) do
            if type(ev) == "table" then
                local title = if type(ev.title) == "string" then ev.title else ""
                local date = if type(ev.date) == "string" then ev.date else ""
                local hour = if type(ev.hour) == "string" and ev.hour ~= "" then ev.hour else nil
                if title ~= "" and date ~= "" then
                    table.insert(list, {
                        title = title,
                        date = date,
                        hour = hour,
                    })
                end
            end
        end
        if #list > 0 then
            Store.set("ephemeral:calendar.events", list)
        end
        return nil
    end)
end

local function get_all_events(is_prev: boolean, ty: number, tm: number, td: number): { CalendarEvent }
    if is_prev then
        return {
            { title = "Sprint Review & Demo", date = string.format("%04d-%02d-%02d", ty, tm, td), hour = "10:00" },
            { title = "Arquitetura Wayland v3", date = string.format("%04d-%02d-%02d", ty, tm, td), hour = "14:30" },
            { title = "Reunião Core Team", date = string.format("%04d-%02d-%02d", ty, tm, td), hour = "17:00" },
        }
    end
    refresh_events(false)
    local raw = Store.get("ephemeral:calendar.events", nil)
    if type(raw) == "table" then
        return raw :: any
    end
    return {}
end

local function get_todos(is_prev: boolean): { TodoItem }
    if is_prev then
        return {
            { id = "t1", title = "Refatorar módulo de áudio Wayland", completed = false, priority = true, date = "Hoje" },
            { id = "t2", title = "Revisar suíte de testes anti-regressão", completed = false, priority = false, date = "Amanhã" },
            { id = "t3", title = "Medir benchmarks de RSS da shell", completed = true, priority = false, date = "Concluído" },
        }
    end
    local raw = Store.get("ui.calendar.todos", nil)
    if type(raw) == "table" then
        return raw :: any
    end
    return {}
end

local function add_todo(title: string)
    if Overlay.is_preview() then return end
    local clean = string.gsub(title, "^%s+", "")
    clean = string.gsub(clean, "%s+$", "")
    if clean == "" then return end
    local cur: { TodoItem } = get_todos(false)
    local new_item: TodoItem = {
        id = "t_" .. tostring(os.time()) .. "_" .. tostring(math.random(100, 999)),
        title = clean,
        completed = false,
        priority = false,
        date = "Pendente",
    }
    local updated = { new_item }
    for _, item in ipairs(cur) do
        table.insert(updated, item)
    end
    Store.set("ui.calendar.todos", updated)
    Store.set("ephemeral:calendar.todo_new", "")
end

local function toggle_todo(id: string)
    if Overlay.is_preview() then return end
    local cur: { TodoItem } = get_todos(false)
    local updated: { TodoItem } = {}
    for _, item in ipairs(cur) do
        if item.id == id then
            table.insert(updated, {
                id = item.id,
                title = item.title,
                completed = not item.completed,
                priority = item.priority,
                date = item.date,
            })
        else
            table.insert(updated, item)
        end
    end
    Store.set("ui.calendar.todos", updated)
end

local function delete_todo(id: string)
    if Overlay.is_preview() then return end
    local cur: { TodoItem } = get_todos(false)
    local updated: { TodoItem } = {}
    for _, item in ipairs(cur) do
        if item.id ~= id then
            table.insert(updated, item)
        end
    end
    Store.set("ui.calendar.todos", updated)
end

local function toggle_priority(id: string)
    if Overlay.is_preview() then return end
    local cur: { TodoItem } = get_todos(false)
    local updated: { TodoItem } = {}
    for _, item in ipairs(cur) do
        if item.id == id then
            table.insert(updated, {
                id = item.id,
                title = item.title,
                completed = item.completed,
                priority = not (item.priority == true),
                date = item.date,
            })
        else
            table.insert(updated, item)
        end
    end
    Store.set("ui.calendar.todos", updated)
end

Keys.on("calendar", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    if key == "1" then
        Store.set("ui.calendar.tab", 0)
        return true
    elseif key == "2" then
        Store.set("ui.calendar.tab", 1)
        return true
    elseif key == "3" then
        Store.set("ui.calendar.tab", 2)
        return true
    elseif key == "4" then
        Store.set("ui.calendar.tab", 3)
        return true
    elseif key == "5" then
        Store.set("ui.calendar.tab", 4)
        return true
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
        local ty, tm, td = today()
        Store.set("ui.calendar.selected", string.format("%04d-%02d-%02d", ty, tm, td))
        Store.set("ui.calendar.tab", 0)
        return true
    elseif key == "w" or key == "W" then
        local cur_mode = tostring(Store.get("ui.calendar.view_mode", "month") or "month")
        Store.set("ui.calendar.view_mode", if cur_mode == "week" then "month" else "week")
        return true
    end
    if key == "space" or key == "Space" or key == " " then
        local tab = tonumber(Store.get("ui.calendar.tab", 0)) or 0
        if tab == 2 then
            PomoEngine.toggle()
            return true
        elseif tab == 3 then
            toggle_stopwatch()
            return true
        end
    end
    return nil
end)

local function Calendar()
    local is_prev = Overlay.is_preview()
    local ty, tm, td = today()
    local offset = tonumber(Store.get("ui.calendar.offset", 0)) or 0
    local selected = tostring(Store.get("ui.calendar.selected", "") or "")
    local active_tab = tonumber(Store.get("ui.calendar.tab", 0)) or 0
    local raw_view_mode = tostring(Store.get("ui.calendar.view_mode", "month") or "month")
    local view_mode = if raw_view_mode == "week" then "week" else "month"
    local month0 = (tm - 1) + offset
    local year = ty + math.floor(month0 / 12)
    local month = (month0 % 12) + 1

    local all_events = get_all_events(is_prev, ty, tm, td)
    local all_todos = get_todos(is_prev)
    local all_notes = get_notes(is_prev)
    local pending_todos_count = 0
    for _, t in ipairs(all_todos) do
        if not t.completed then
            pending_todos_count += 1
        end
    end

    local pomo_state = PomoEngine.tick(is_prev)
    local pom_running = pomo_state.running
    local pom_is_break = pomo_state.is_break
    local pom_remaining = pomo_state.remaining
    local pom_session = pomo_state.session
    local pom_duration = pomo_state.duration

    local sw_running, sw_elapsed = sync_stopwatch(is_prev)
    local sw_laps_raw = Store.get("ui.calendar.sw_laps", nil)
    local sw_laps: { string } = if type(sw_laps_raw) == "table" then (sw_laps_raw :: any) else {}

    -- Hero Editorial Compacto (relógio + saudação/data + badges Sem/Dia + 4 chips clicáveis)
    local hero_time = read_hero_time(is_prev)
    local week_num = tonumber(os.date("%W")) or 0
    local day_of_year = tonumber(os.date("%j")) or td
    local hero_chip_defs = {
        { tab = 1, text = string.format("%d %s", pending_todos_count, if pending_todos_count == 1 then "tarefa" else "tarefas") },
        { tab = 0, text = string.format("%d %s", #all_events, if #all_events == 1 then "evento" else "eventos") },
        { tab = 2, text = string.format("%d %s", math.max(0, math.floor(pom_session)), if math.floor(pom_session) == 1 then "pomo" else "pomos") },
        { tab = 4, text = string.format("%d %s", #all_notes, if #all_notes == 1 then "nota" else "notas") },
    }
    local hero_chips: { any } = {}
    for _, chip in ipairs(hero_chip_defs) do
        local is_chip_active = active_tab == chip.tab
        table.insert(hero_chips, Zenith.Box({
            id = "calendar_hero_chip_" .. tostring(chip.tab),
            direction = "row",
            align_items = "center",
            justify_content = "center",
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            padding = { horizontal = 6, vertical = 2 },
            background = if is_chip_active then Theme.primary_container else Theme.surface_container_high,
            border_width = 1,
            border_color = if is_chip_active then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
            border_radius = Theme.radius.full,
            hover_background = if not is_chip_active then Theme.hover else nil,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.calendar.tab", chip.tab)
            end,
            children = {
                Zenith.Text({
                    text = chip.text,
                    font_family = Theme.mono,
                    font_size = Theme.font.caption,
                    font_weight = if is_chip_active then "semibold" else "medium",
                    color = if is_chip_active then (if Theme.is_dark then Theme.primary else Theme.text) else Theme.text_muted,
                    truncate = true,
                }),
            },
        }))
    end
    local hero_card = Zenith.Box({
        id = "calendar_hero",
        direction = "column",
        justify_content = "space_between",
        gap = 6,
        width = "100%",
        height = HERO_H,
        flex_shrink = 0,
        padding = { horizontal = 12, vertical = 8 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.lg,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                gap = 8,
                width = "100%",
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 10,
                        flex_grow = 1,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                id = "calendar_hero_clock",
                                text = hero_time,
                                font_family = Theme.mono,
                                font_size = Theme.font.display,
                                font_weight = "bold",
                                letter_spacing = -0.02,
                                width_template = "00:00",
                                color = Theme.text,
                            }),
                            Zenith.Box({
                                direction = "column",
                                gap = 0,
                                flex_grow = 1,
                                min_width = 0,
                                children = {
                                    Zenith.Text({ text = greeting(), font_size = Theme.font.label, font_weight = "semibold", color = Theme.text, truncate = true }),
                                    Zenith.Text({ text = string.format("%d de %s", td, MONTHS[tm]), font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                                },
                            }),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        flex_shrink = 0,
                        children = {
                            Zenith.Box({
                                padding = { horizontal = 6, vertical = 2 },
                                background = Theme.surface_container_high,
                                border_radius = Theme.radius.full,
                                children = {
                                    Zenith.Text({ text = "Sem " .. tostring(week_num), font_family = Theme.mono, font_size = Theme.font.caption, color = Theme.text_muted }),
                                },
                            }),
                            Zenith.Box({
                                padding = { horizontal = 6, vertical = 2 },
                                background = Theme.surface_container_high,
                                border_radius = Theme.radius.full,
                                children = {
                                    Zenith.Text({ text = "Dia " .. tostring(day_of_year), font_family = Theme.mono, font_size = Theme.font.caption, color = Theme.text_muted }),
                                },
                            }),
                        },
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                width = "100%",
                children = hero_chips,
            }),
        },
    })

    -- Barra de abas (Mês, Tarefas, Pomodoro, Cronômetro, Notas)
    local tab_defs: { TabDef } = {
        { idx = 0, label = "Mês", icon = "calendar", badge = nil },
        { idx = 1, label = "Tarefas", icon = "check", badge = if pending_todos_count > 0 then tostring(pending_todos_count) else nil },
        { idx = 2, label = "Foco", icon = if pom_running then "timer" else "stopwatch", badge = if pom_running then "●" else nil },
        { idx = 3, label = "Crono", icon = "clock", badge = if sw_running then "●" else nil },
        { idx = 4, label = "Notas", icon = "edit", badge = if #all_notes > 0 then tostring(#all_notes) else nil },
    }
    local tab_pills: { any } = {}
    for _, t in ipairs(tab_defs) do
        local is_active = active_tab == t.idx
        local pill_children: { any } = {
            Icons.node(t.icon, Theme.font.caption, if is_active then Theme.primary else Theme.text_muted),
            Zenith.Text({
                text = t.label,
                font_size = Theme.font.caption,
                font_weight = if is_active then "semibold" else "medium",
                color = if is_active then Theme.primary else Theme.text_muted,
                truncate = true, -- 5 abas em 384 px: nunca vaza da janela
            }),
        }
        if t.badge then
            table.insert(pill_children, Zenith.Box({
                padding = { horizontal = 4, vertical = 1 },
                background = if t.idx == 2 then Theme.error else Theme.primary,
                border_radius = Theme.radius.full,
                children = {
                    Zenith.Text({
                        text = t.badge,
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.on_primary,
                    }),
                },
            }))
        end
        table.insert(tab_pills, Zenith.Box({
            id = "calendar_tab_" .. tostring(t.idx),
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 3,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = TABS_H,
            background = if is_active then Theme.primary_container else Theme.surface_variant,
            border_width = 1,
            border_color = if is_active then Theme.alpha(Theme.primary, 0.6) else Theme.hairline,
            border_radius = Theme.control.radius,
            hover_background = if not is_active then Theme.hover else nil,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.calendar.tab", t.idx)
            end,
            children = pill_children,
        }))
    end
    local tab_bar = Zenith.Box({
        id = "calendar_tab_bar",
        direction = "row",
        gap = 4,
        width = "100%",
        children = tab_pills,
    })

    -- Layout do Mês / Calendário
    local cell = 48
    local monday = Store.get("overlays.calendar.week_start", "sunday") == "monday"
    local dim_weekends = Store.get("overlays.calendar.dim_weekends", true) ~= false
    local shift = if monday then 1 else 0
    local function is_weekend(col: number): boolean
        local wday = ((col - 1 + shift) % 7) + 1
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
    local prev_month = if month == 1 then 12 else month - 1
    local prev_year = if month == 1 then year - 1 else year
    local prev_total = days_in_month(prev_year, prev_month)
    local day = 1 - ((first - 1 - shift) % 7)
    for _ = 1, 6 do
        if day > total then
            break
        end
        local cells: { any } = {}
        for col = 1, 7 do
            local valid = day >= 1 and day <= total
            local adj_day = if day < 1 then (prev_total + day) elseif day > total then (day - total) else day
            local is_today = valid and year == ty and month == tm and day == td
            local iso_date = if valid then string.format("%04d-%02d-%02d", year, month, day) else ""
            local is_selected = valid and selected == iso_date
            local weekend = is_weekend(col)
            local cell_day = day

            local has_events = false
            if valid then
                for _, ev in ipairs(all_events) do
                    if ev.date == iso_date then
                        has_events = true
                        break
                    end
                end
            end

            local on_click = if valid then function()
                local target = string.format("%04d-%02d-%02d", year, month, cell_day)
                local cur = tostring(Store.get("ui.calendar.selected", "") or "")
                if cur == target then
                    Store.set("ui.calendar.selected", "")
                else
                    Store.set("ui.calendar.selected", target)
                end
            end else nil

            local cell_children: { any } = {}
            if valid then
                table.insert(cell_children, Zenith.Text({
                    text = tostring(day),
                    font_size = Theme.font.body,
                    font_weight = if is_today or is_selected then "bold" else "medium",
                    color = if is_today then Theme.on_primary elseif is_selected then Theme.text elseif weekend then Theme.text_muted else Theme.text,
                }))
                if has_events and not is_today then
                    table.insert(cell_children, Zenith.Box({
                        width = 4,
                        height = 4,
                        border_radius = Theme.radius.full,
                        background = Theme.primary,
                    }))
                end
            else
                table.insert(cell_children, Zenith.Text({
                    text = tostring(adj_day),
                    font_size = Theme.font.body,
                    font_weight = "normal",
                    color = Theme.alpha(Theme.text_muted, 0.35),
                }))
            end

            table.insert(cells, Zenith.Box({
                width = cell,
                height = DAY_H,
                align_items = "center",
                justify_content = "center",
                children = {
                    Zenith.Box({
                        id = if valid then "calendar_day_" .. tostring(day) else nil,
                        direction = "column",
                        width = if is_today then DAY_H else 34,
                        height = DAY_H,
                        align_items = "center",
                        justify_content = "center",
                        background = if is_today then Theme.primary elseif is_selected then Theme.primary_container else "transparent",
                        gradient = if is_today then Theme.gradient("accent") elseif is_selected then Theme.gradient("soft") else nil,
                        border_radius = if is_today then Theme.radius.full else Theme.radius.md,
                        hover_background = if valid and not is_today and not is_selected then Theme.hover else nil,
                        cursor = if valid then "pointer" else nil,
                        on_click = on_click,
                        children = cell_children,
                    }),
                },
            }))
            day += 1
        end
        table.insert(rows, Zenith.Box({ direction = "row", children = cells }))
    end

    local selected_label = if selected ~= "" then format_selected(selected) else ""
    local selected_events_count = 0
    local week_events: { { ev: CalendarEvent, day_tag: string } } = {}

    -- Filhos da Janela baseados na aba ativa
    local win_children: { any } = { hero_card, tab_bar }

    if active_tab == 0 then
        -- ABA 0: MÊS / SEMANA COM AGENDA
        local ay, am, ad = parse_iso_date(selected)
        local anchor_y = ay or ty
        local anchor_m = am or tm
        local anchor_d = ad or td
        local anchor_iso = string.format("%04d-%02d-%02d", anchor_y, anchor_m, anchor_d)
        local anchor_t = os.time({ year = anchor_y, month = anchor_m, day = anchor_d, hour = 12 })

        local function shift_week(delta_days: number)
            local next_d = os.date("*t", anchor_t + delta_days * 86400) :: any
            Store.set("ui.calendar.selected", string.format("%04d-%02d-%02d", next_d.year, next_d.month, next_d.day))
            Store.set("ui.calendar.offset", (next_d.year - ty) * 12 + (next_d.month - tm))
        end

        local function view_pill(id: string, label: string, mode: string)
            local is_active = view_mode == mode
            return Zenith.Box({
                id = id,
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = 24,
                height = 24,
                background = if is_active then Theme.primary_container else "transparent",
                border_width = 1,
                border_color = if is_active then Theme.alpha(Theme.primary, 0.55) else Theme.hairline,
                border_radius = Theme.radius.full,
                hover_background = if not is_active then Theme.hover else nil,
                cursor = "pointer",
                on_click = function()
                    Store.set("ui.calendar.view_mode", mode)
                end,
                children = {
                    Zenith.Text({
                        text = label,
                        font_family = Theme.mono,
                        font_size = Theme.font.caption,
                        font_weight = if is_active then "bold" else "medium",
                        color = if is_active then Theme.primary else Theme.text_muted,
                    }),
                },
            })
        end

        local view_switcher = Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 2,
            flex_shrink = 0,
            padding = { horizontal = 2, vertical = 2 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.full,
            children = {
                view_pill("calendar_view_month", "M", "month"),
                view_pill("calendar_view_week", "W", "week"),
            },
        })

        local nav_title = if view_mode == "week"
            then (MONTHS[anchor_m] .. " " .. tostring(anchor_y))
            else (MONTHS[month] .. " " .. tostring(year))

        table.insert(win_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            gap = 6,
            width = "100%",
            children = {
                Overlay.button("calendar_prev", "chevron_left", "", function()
                    if view_mode == "week" then
                        shift_week(-7)
                    else
                        Store.set("ui.calendar.offset", offset - 1)
                    end
                end),
                Zenith.Box({ direction = "column", align_items = "center", flex_grow = 1, min_width = 0, children = {
                    Zenith.Text({ id = "calendar_title", text = nav_title, font_size = Theme.font.title, font_weight = "bold", color = Theme.text, truncate = true }),
                    Zenith.Text({ text = greeting() .. (if offset == 0 then " • Dia " .. tostring(td) else ""), font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                } }),
                view_switcher,
                Overlay.button("calendar_next", "chevron_right", "", function()
                    if view_mode == "week" then
                        shift_week(7)
                    else
                        Store.set("ui.calendar.offset", offset + 1)
                    end
                end),
            },
        }))

        if view_mode == "week" then
            local anchor_wday = (os.date("*t", anchor_t) :: any).wday
            local back_days = (anchor_wday - 1 - shift) % 7
            local week_start_t = anchor_t - back_days * 86400
            local week_cells: { any } = {}
            local week_date_tags: { [string]: string } = {}
            local week_order: { [string]: number } = {}

            for i = 0, 6 do
                local dt = os.date("*t", week_start_t + i * 86400) :: any
                local iso = string.format("%04d-%02d-%02d", dt.year, dt.month, dt.day)
                local w_short = WEEKDAYS_SHORT[dt.wday] or ""
                week_date_tags[iso] = string.format("%s %d", w_short, dt.day)
                week_order[iso] = i

                local is_today = dt.year == ty and dt.month == tm and dt.day == td
                local is_selected = iso == anchor_iso
                local w_has_events = false
                for _, ev in ipairs(all_events) do
                    if ev.date == iso then
                        w_has_events = true
                        break
                    end
                end

                local target_iso = iso
                local target_y = dt.year
                local target_m = dt.month

                table.insert(week_cells, Zenith.Box({
                    id = "calendar_week_day_" .. tostring(i + 1),
                    direction = "column",
                    align_items = "center",
                    justify_content = "center",
                    gap = 3,
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    height = WEEK_STRIP_H,
                    background = if is_selected and not is_today then Theme.primary_container else Theme.surface_variant,
                    border_width = 1,
                    border_color = if is_today then Theme.primary elseif is_selected then Theme.alpha(Theme.primary, 0.55) else Theme.hairline,
                    border_radius = Theme.radius.md,
                    hover_background = if not is_selected and not is_today then Theme.hover else nil,
                    cursor = "pointer",
                    on_click = function()
                        Store.set("ui.calendar.selected", target_iso)
                        Store.set("ui.calendar.offset", (target_y - ty) * 12 + (target_m - tm))
                    end,
                    children = {
                        Zenith.Text({
                            text = w_short,
                            font_size = Theme.font.caption,
                            font_weight = if is_today or is_selected then "bold" else "medium",
                            color = if is_today then Theme.primary else Theme.text_muted,
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            justify_content = "center",
                            width = 24,
                            height = 24,
                            border_radius = Theme.radius.full,
                            background = if is_today then Theme.primary else "transparent",
                            children = {
                                Zenith.Text({
                                    text = tostring(dt.day),
                                    font_family = Theme.mono,
                                    font_size = Theme.font.body,
                                    font_weight = if is_today or is_selected then "bold" else "medium",
                                    color = if is_today then Theme.on_primary else Theme.text,
                                }),
                            },
                        }),
                        if w_has_events then Zenith.Box({
                            width = 4,
                            height = 4,
                            border_radius = Theme.radius.full,
                            background = Theme.primary,
                        }) else Zenith.Box({ width = 4, height = 4 }),
                    },
                }))
            end

            for _, ev in ipairs(all_events) do
                local tag = week_date_tags[ev.date]
                if tag then
                    table.insert(week_events, { ev = ev, day_tag = tag })
                end
            end
            table.sort(week_events, function(a, b)
                local oa = week_order[a.ev.date] or 0
                local ob = week_order[b.ev.date] or 0
                if oa ~= ob then
                    return oa < ob
                end
                return tostring(a.ev.hour or "") < tostring(b.ev.hour or "")
            end)

            table.insert(win_children, Zenith.Box({
                id = "calendar_week_strip",
                direction = "row",
                gap = 4,
                width = "100%",
                children = week_cells,
            }))

            local agenda_children: { any } = {
                Zenith.Text({
                    id = "calendar_selected_label",
                    text = if selected_label ~= "" then selected_label else "Eventos da semana",
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = Theme.text_muted,
                }),
            }
            if #week_events > 0 then
                for idx, entry in ipairs(week_events) do
                    if idx > 5 then
                        break
                    end
                    local ev = entry.ev
                    local is_ev_selected = ev.date == anchor_iso
                    table.insert(agenda_children, Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 8,
                        width = "100%",
                        height = 28,
                        padding = { horizontal = 8, vertical = 4 },
                        background = if is_ev_selected then Theme.alpha(Theme.primary, 0.12) else Theme.surface_variant,
                        border_radius = Theme.radius.sm,
                        border_width = 1,
                        border_color = if is_ev_selected then Theme.alpha(Theme.primary, 0.35) else Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = entry.day_tag,
                                font_family = Theme.mono,
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                color = if is_ev_selected then Theme.primary else Theme.text_muted,
                            }),
                            Zenith.Text({
                                text = ev.title,
                                font_size = Theme.font.caption,
                                font_weight = "medium",
                                color = Theme.text,
                                truncate = true,
                                flex_grow = 1,
                            }),
                            if ev.hour then Zenith.Text({
                                text = ev.hour,
                                font_family = Theme.mono,
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                            }) else nil,
                        },
                    }))
                end
            else
                table.insert(agenda_children, Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    gap = 6,
                    width = "100%",
                    height = 38,
                    background = Theme.surface_variant,
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.sm,
                    children = {
                        Icons.node("calendar", Theme.font.label, Theme.text_muted),
                        Zenith.Text({
                            text = "Nenhum evento nesta semana",
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                        }),
                    },
                }))
            end

            table.insert(win_children, Zenith.Box({
                id = "calendar_week_agenda",
                direction = "column",
                align_items = "center",
                gap = 4,
                width = "100%",
                children = agenda_children,
            }))
        else
            table.insert(win_children, Zenith.Box({ direction = "column", gap = 2, width = "100%", align_items = "center", children = rows }))

            if selected_label ~= "" then
                local target_date = selected
                local day_events: { CalendarEvent } = {}
                for _, ev in ipairs(all_events) do
                    if ev.date == target_date then
                        table.insert(day_events, ev)
                    end
                end
                selected_events_count = #day_events

                local event_cards: { any } = {
                    Zenith.Text({
                        id = "calendar_selected_label",
                        text = selected_label,
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.text_muted,
                    }),
                }

                if #day_events > 0 then
                    for _, ev in ipairs(day_events) do
                        table.insert(event_cards, Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 8,
                            width = "100%",
                            padding = { horizontal = 8, vertical = 4 },
                            background = Theme.alpha(Theme.primary, 0.10),
                            border_radius = Theme.radius.sm,
                            border_width = 1,
                            border_color = Theme.alpha(Theme.primary, 0.30),
                            children = {
                                Icons.node("calendar", Theme.font.label, Theme.primary),
                                Zenith.Text({ text = ev.title, font_size = Theme.font.caption, font_weight = "medium", color = Theme.text, truncate = true, flex_grow = 1 }),
                                if ev.hour then Zenith.Text({ text = ev.hour, font_size = Theme.font.caption, color = Theme.text_muted }) else nil,
                            },
                        }))
                    end
                else
                    table.insert(event_cards, Zenith.Text({
                        text = "Sem eventos nesta data",
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }))
                end

                table.insert(win_children, Zenith.Box({
                    id = "calendar_selected_container",
                    direction = "column",
                    align_items = "center",
                    gap = 4,
                    width = "100%",
                    children = event_cards,
                }))
            end
        end

        table.insert(win_children, Overlay.button("calendar_today", "calendar", "Hoje", function()
            Store.set("ui.calendar.offset", 0)
            Store.set("ui.calendar.selected", string.format("%04d-%02d-%02d", ty, tm, td))
        end, { accent = offset ~= 0 }))

    elseif active_tab == 1 then
        -- ABA 1: TAREFAS (TO-DO)
        table.insert(win_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Zenith.Text({ text = "Lista de Tarefas", font_size = Theme.font.title, font_weight = "bold", color = Theme.text }),
                Zenith.Text({ text = string.format("%d pendentes", pending_todos_count), font_size = Theme.font.caption, color = Theme.text_muted }),
            },
        }))

        table.insert(win_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 6,
            width = "100%",
            children = {
                Zenith.Box({
                    flex_grow = 1,
                    children = {
                        Overlay.search("calendar_todo_input", "ephemeral:calendar.todo_new", "Nova tarefa...", function(text)
                            add_todo(text)
                        end),
                    },
                }),
                Overlay.button("calendar_add_todo_btn", "plus", "Adicionar", function()
                    local t = tostring(Store.get("ephemeral:calendar.todo_new", "") or "")
                    add_todo(t)
                end, { accent = true, grow = false }),
            },
        }))

        local todo_rows: { any } = {}
        for _, item in ipairs(all_todos) do
            table.insert(todo_rows, Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                width = "100%",
                padding = { horizontal = 8, vertical = 6 },
                background = if item.completed then Theme.alpha(Theme.surface, 0.3) else Theme.surface_variant,
                border_radius = Theme.radius.sm,
                border_width = 1,
                border_color = if item.priority == true then Theme.warning else Theme.border,
                children = {
                    Overlay.icon_button("todo_chk_" .. item.id, if item.completed then "check_square" else "square", function()
                        toggle_todo(item.id)
                    end, "Concluir"),
                    Zenith.Text({
                        text = item.title,
                        font_size = Theme.font.body,
                        font_weight = if item.completed then "normal" else "medium",
                        color = if item.completed then Theme.text_muted else Theme.text,
                        truncate = true,
                        flex_grow = 1,
                    }),
                    Overlay.icon_button("todo_star_" .. item.id, "star", function()
                        toggle_priority(item.id)
                    end, "Prioridade"),
                    Overlay.icon_button("todo_del_" .. item.id, "trash", function()
                        delete_todo(item.id)
                    end, "Excluir"),
                },
            }))
        end

        if #todo_rows == 0 then
            table.insert(win_children, Overlay.empty("check", "Nenhuma tarefa pendente"))
        else
            table.insert(win_children, Zenith.Box({
                id = "calendar_todo_list_container",
                direction = "column",
                gap = 6,
                width = "100%",
                children = todo_rows,
            }))
        end

    elseif active_tab == 2 then
        -- ABA 2: POMODORO & FOCO
        table.insert(win_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    padding = { horizontal = 8, vertical = 3 },
                    background = if pom_is_break then Theme.alpha(Theme.success, 0.16) else Theme.alpha(Theme.primary, 0.16),
                    border_radius = Theme.radius.sm,
                    children = {
                        Icons.node(if pom_is_break then "stopwatch" else "timer", Theme.font.label, if pom_is_break then Theme.success else Theme.primary),
                        Zenith.Text({ text = if pom_is_break then "Intervalo" else "Foco", font_size = Theme.font.caption, font_weight = "bold", color = if pom_is_break then Theme.success else Theme.primary }),
                    },
                }),
                Zenith.Text({ text = string.format("Sessão %d/4", pom_session), font_size = Theme.font.caption, color = Theme.text_muted }),
            },
        }))

        -- Timer centralizado
        table.insert(win_children, Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            width = "100%",
            padding = { vertical = 10 },
            children = {
                Zenith.Text({
                    id = "pomodoro_timer_display",
                    text = format_timer(pom_remaining),
                    font_size = Theme.font.display,
                    font_weight = "bold",
                    color = if pom_is_break then Theme.success elseif pom_running then Theme.primary else Theme.text,
                }),
            },
        }))

        -- Barra de progresso do Pomodoro
        local pomo_progress = if pom_duration > 0 then math.max(0, math.min(100, (pom_remaining / pom_duration) * 100)) else 0
        table.insert(win_children, Overlay.meter(pomo_progress, 290))

        -- Presets de duração
        table.insert(win_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 8,
            width = "100%",
            children = {
                Overlay.button("pomo_mode_work", "timer", "Foco 25m", if is_prev then nil else function()
                    Store.set("services.pomodoro.is_break", false)
                    Store.set("services.pomodoro.remaining", 1500)
                    PomoEngine.set_mode(false, 1500)
                end, { accent = not pom_is_break }),
                Overlay.button("pomo_mode_break", "stopwatch", "Pausa 5m", if is_prev then nil else function()
                    Store.set("services.pomodoro.is_break", true)
                    Store.set("services.pomodoro.remaining", 300)
                    PomoEngine.set_mode(true, 300)
                end, { accent = pom_is_break }),
                Overlay.button("pomo_mode_long", "moon", "Longa 15m", if is_prev then nil else function()
                    Store.set("services.pomodoro.is_break", true)
                    Store.set("services.pomodoro.remaining", 900)
                    PomoEngine.set_mode(true, 900)
                end),
            },
        }))

        -- Controles do Pomodoro
        table.insert(win_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 10,
            width = "100%",
            children = {
                Overlay.button("pomo_reset", "repeat", "Reset", if is_prev then nil else function()
                    Store.set("services.pomodoro.running", false)
                    PomoEngine.reset(true)
                end, { grow = false }),
                Overlay.button("pomo_toggle", if pom_running then "media_pause" else "media_play", if pom_running then "Pausar" else "Iniciar", if is_prev then nil else function()
                    PomoEngine.toggle()
                end, { accent = true, grow = true }),
            },
        }))

    elseif active_tab == 3 then
        -- ABA 3: CRONÔMETRO (STOPWATCH)
        table.insert(win_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Zenith.Text({ text = "Cronômetro", font_size = Theme.font.title, font_weight = "bold", color = Theme.text }),
                Zenith.Text({ text = if sw_running then "Rodando" else "Pausado", font_size = Theme.font.caption, color = if sw_running then Theme.primary else Theme.text_muted }),
            },
        }))

        table.insert(win_children, Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            width = "100%",
            padding = { vertical = 10 },
            children = {
                Zenith.Text({
                    id = "stopwatch_timer_display",
                    text = format_stopwatch(sw_elapsed),
                    font_size = Theme.font.display,
                    font_weight = "bold",
                    color = if sw_running then Theme.primary else Theme.text,
                }),
            },
        }))

        table.insert(win_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 8,
            width = "100%",
            children = {
                Overlay.button("sw_reset", "repeat", "Reset", if is_prev then nil else function()
                    Store.set("ui.calendar.sw_running", false)
                    Store.set("ui.calendar.sw_started_at", 0)
                    Store.set("ui.calendar.sw_elapsed", 0)
                    Store.set("ui.calendar.sw_laps", {})
                end, { grow = false }),
                Overlay.button("sw_lap", "refresh", "Volta", if is_prev then nil else function()
                    local _, live_elapsed = sync_stopwatch(false)
                    local cur_laps: { string } = if type(sw_laps_raw) == "table" then (sw_laps_raw :: any) else {}
                    local updated: { string } = { format_stopwatch(live_elapsed) }
                    for _, l in ipairs(cur_laps) do
                        table.insert(updated, l)
                    end
                    Store.set("ui.calendar.sw_laps", updated)
                end, { grow = false }),
                Overlay.button("sw_toggle", if sw_running then "media_pause" else "media_play", if sw_running then "Parar" else "Iniciar", if is_prev then nil else function()
                    toggle_stopwatch()
                end, { accent = true, grow = true }),
            },
        }))

        if #sw_laps > 0 then
            local lap_boxes: { any } = {}
            for i, lap_time in ipairs(sw_laps) do
                table.insert(lap_boxes, Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    padding = { horizontal = 8, vertical = 2 },
                    children = {
                        Zenith.Text({ text = string.format("Volta %d", #sw_laps - i + 1), font_size = Theme.font.caption, color = Theme.text_muted }),
                        Zenith.Text({ text = lap_time, font_size = Theme.font.caption, font_weight = "bold", color = Theme.text }),
                    },
                }))
            end
            table.insert(win_children, Zenith.Box({
                direction = "column",
                gap = 2,
                width = "100%",
                children = lap_boxes,
            }))
        end

    elseif active_tab == 4 then
        -- ABA 4: NOTAS RÁPIDAS (sincronizada com ui.desktop_canvas.notes)
        table.insert(win_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Zenith.Text({ text = "Notas Rápidas", font_size = Theme.font.title, font_weight = "bold", color = Theme.text }),
                Zenith.Text({ text = string.format("%d %s", #all_notes, if #all_notes == 1 then "nota" else "notas"), font_size = Theme.font.caption, color = Theme.text_muted }),
            },
        }))

        table.insert(win_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 6,
            width = "100%",
            children = {
                Zenith.Box({
                    flex_grow = 1,
                    children = {
                        Overlay.search("calendar_note_input", "ephemeral:calendar.note_new", "Nova nota...", function(text)
                            add_note(text)
                        end),
                    },
                }),
                Overlay.button("calendar_add_note_btn", "plus", "Adicionar", if is_prev then nil else function()
                    local t = tostring(Store.get("ephemeral:calendar.note_new", "") or "")
                    add_note(t)
                end, { accent = true, grow = false }),
            },
        }))

        local note_rows: { any } = {}
        for idx, line in ipairs(all_notes) do
            table.insert(note_rows, Zenith.Box({
                id = "calendar_note_item_" .. tostring(idx),
                direction = "row",
                align_items = "center",
                gap = 8,
                width = "100%",
                padding = { horizontal = 10, vertical = 6 },
                background = Theme.surface_variant,
                border_radius = Theme.radius.sm,
                border_width = 1,
                border_color = Theme.hairline,
                children = {
                    Zenith.Box({
                        width = 6,
                        height = 6,
                        flex_shrink = 0,
                        border_radius = Theme.radius.full,
                        background = Theme.success,
                    }),
                    Zenith.Text({
                        text = line,
                        font_size = Theme.font.body,
                        color = Theme.text,
                        wrap = true,
                        flex_grow = 1,
                    }),
                    Overlay.icon_button("note_del_" .. tostring(idx), "trash", if is_prev then nil else function()
                        delete_note(idx)
                    end, "Excluir"),
                },
            }))
        end

        if #note_rows == 0 then
            table.insert(win_children, Overlay.empty("edit", "Nenhuma nota salva"))
        else
            table.insert(win_children, Zenith.Box({
                id = "calendar_notes_list_container",
                direction = "column",
                gap = 6,
                width = "100%",
                children = note_rows,
            }))
        end
    end

    local num_weeks = #rows - 1
    local grid_h = HEADER_H + num_weeks * DAY_H + num_weeks * ROW_GAP
    local has_selected = selected_label ~= ""
    local num_children = 3 + (if has_selected then 1 else 0)
    local gaps_h = (num_children - 1) * GAP
    local selected_h = if has_selected then SELECTED_LABEL_H else 0
    local event_rows_h = if active_tab == 0 and has_selected
        then (if selected_events_count > 0 then selected_events_count * 26 + 4 else 18)
        else 0

    local TODO_TAB_H = 300
    local POMO_TAB_H = 260
    local SW_TAB_H = 230
    local NOTES_TAB_H = 300

    -- TABS_H + GAP: a barra de abas entrou depois desta conta e o botão "Hoje" saía da janela
    local win_height = PAD_Y + TABS_H + GAP + NAV_H + grid_h + (if active_tab == 0 then (selected_h + TODAY_BTN_H + gaps_h + 4) elseif active_tab == 1 then (TODO_TAB_H - grid_h + gaps_h) elseif active_tab == 2 then (POMO_TAB_H - grid_h + gaps_h) elseif active_tab == 3 then (SW_TAB_H - grid_h + gaps_h) else (NOTES_TAB_H - grid_h + gaps_h))
    if active_tab == 0 and view_mode == "week" then
        local week_rows_h = if #week_events > 0 then math.min(5, #week_events) * 32 + 24 else 56
        win_height = PAD_Y + TABS_H + GAP + NAV_H + WEEK_STRIP_H + week_rows_h + TODAY_BTN_H + gaps_h + 12
    end
    win_height = math.min(580, win_height + HERO_H + GAP + (if view_mode == "month" then event_rows_h else 0))
    return Overlay.window({ width = 384, height = win_height }, win_children)
end

Overlay.register("Calendar", Calendar)
return Calendar()
