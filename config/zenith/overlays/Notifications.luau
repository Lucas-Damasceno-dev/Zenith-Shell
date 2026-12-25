--!strict
-- Zenith Desktop Shell — Overlay Central de Notificações
-- Histórico agrupado por aplicativo, filtros (todas / críticas), busca instantânea,
-- "não perturbe" e limpeza com confirmação.
-- Requer notifications.daemon = true.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local LIST_GAP = 8 -- gap interno entre itens de Overlay.list
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local SEARCH_H = 34 -- altura do campo de busca Overlay.search
local FILTER_H = 28 -- altura dos chips de filtro
local BTN_ROW_H = 32 -- altura da linha de botões de controle (Overlay.button) = Theme.control.height
local ITEM_H = 74 -- altura estimada de cada item de notificação com corpo rolável (Overlay.item)
local GROUP_HEADER_H = 26 -- altura do cabeçalho de grupo por app
local EMPTY_H = 92 -- altura de Overlay.empty

local SEARCH_KEY = "ephemeral:notifications.search"
local FILTER_KEY = "ephemeral:notifications.filter"

Keys.on("notifications", function(key: string, mods: any): any
    if (key == "f" or key == "F") and mods and mods.ctrl then
        return "focus:notifications_search"
    end
    if key == "Escape" or key == "Esc" then
        if Store.get("ui.notifications.confirm_clear", false) == true then
            Store.set("ui.notifications.confirm_clear", false)
            return true
        end
        local q = tostring(Store.get(SEARCH_KEY, "") or "")
        if #q > 0 then
            Store.set(SEARCH_KEY, "")
            return true
        end
        return "close"
    end
    return nil
end)

local MAX_VISIBLE = 5 -- itens que cabem na janela; o restante do histórico rola

-- Prévia nas Configurações: notificações de amostra (o histórico real pode estar vazio)
local SAMPLE_ITEMS = {
    { id = 1, app_name = "Zenith", summary = "Atualização pronta", body = "Nova versão compilada com sucesso.", urgency = 1, time = "Agora" },
    { id = 2, app_name = "Terminal", summary = "Build concluído", body = "cargo test passou com 0 erros.", urgency = 0, time = "14:32" },
    { id = 3, app_name = "Alerta", summary = "Bateria fraca", body = "Conecte o carregador ao notebook.", urgency = 2, time = "12:15" },
}

local ACCENTS: { [string]: string } = {
    ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["é"] = "e", ["ê"] = "e", ["í"] = "i",
    ["ó"] = "o", ["ô"] = "o", ["õ"] = "o", ["ú"] = "u", ["ç"] = "c",
}

local function fold(s: string): string
    local out = string.lower(s)
    for from, to in pairs(ACCENTS) do
        out = string.gsub(out, from, to)
    end
    return out
end

-- Hora da notificação: HH:MM hoje, dd/mm HH:MM antes (o serviço entrega `timestamp` em segundos)
local function when(n: any): string
    if type(n.time) == "string" and n.time ~= "" then
        return n.time
    end
    local ts = tonumber(n.timestamp)
    if not ts or ts <= 0 then
        return ""
    end
    if os.date("%Y%m%d", ts) == os.date("%Y%m%d") then
        return os.date("%H:%M", ts)
    end
    return os.date("%d/%m %H:%M", ts)
end

local function NotificationsOverlay()
    local is_preview = Overlay.is_preview()
    local daemon = is_preview or Store.get("notifications.daemon", false) == true
    local items = if is_preview then SAMPLE_ITEMS else (if type(Common.service("NotificationHistory")) == "table" then Common.service("NotificationHistory") else {})
    local dnd = not is_preview and Common.service("IsDND") == true

    local confirm_clear = false
    if not is_preview then
        confirm_clear = Store.get("ui.notifications.confirm_clear", false) == true
        local confirm_at = tonumber(Store.get("ui.notifications.confirm_at", 0)) or 0
        if confirm_clear and os.time() - confirm_at > 5 then
            confirm_clear = false
            Store.set("ui.notifications.confirm_clear", false)
        end
        if confirm_clear and #items == 0 then
            confirm_clear = false
            Store.set("ui.notifications.confirm_clear", false)
        end
    end

    local on_clear: any = nil
    if not is_preview then
        if confirm_clear then
            on_clear = "notification:clear_history"
        else
            on_clear = function()
                Store.set("ui.notifications.confirm_clear", true)
                Store.set("ui.notifications.confirm_at", os.time())
            end
        end
    end

    local filter_mode = tostring(Store.get(FILTER_KEY, "all") or "all")
    local query = fold(tostring(Store.get(SEARCH_KEY, "") or ""))

    -- Contagem de críticas
    local critical_count = 0
    for _, n in ipairs(items) do
        if (tonumber(n.urgency) or 1) >= 2 then
            critical_count += 1
        end
    end

    local title_icon = if dnd then "bell_off" elseif critical_count > 0 then "warning" else "bell"
    local title_sub = if not daemon then "Desativada"
        else string.format(
            "%d %s%s%s",
            #items,
            if #items == 1 then "item" else "itens",
            if dnd then " • DND" else "",
            if critical_count > 0 then string.format(" • %d crít.", critical_count) else ""
        )
    local body: { any } = {
        Overlay.title(title_icon, "Notificações", title_sub, true),
        Zenith.Box({ direction = "row", gap = 8, width = "100%", children = {
            Overlay.button("notifications_dnd", if dnd then "bell_off" else "bell", if dnd then "DND ativo" else "Não perturbe", if is_preview then nil else "notification:toggle_dnd", { accent = dnd, grow = true }),
            Overlay.button("notifications_clear", "trash_empty", if confirm_clear then "Confirmar" else "Limpar", on_clear, { danger = true, accent = confirm_clear, grow = true }),
        } }),
    }

    if #items > 0 then
        -- Campo de Busca Instantânea
        table.insert(body, Overlay.search("notifications_search", SEARCH_KEY, "Buscar...", nil))

        -- Chips de Filtro (Todas / Críticas)
        table.insert(body, Zenith.Box({
            id = "notifications_filter_row",
            direction = "row",
            align_items = "center",
            gap = 6,
            width = "100%",
            height = FILTER_H,
            children = {
                Zenith.Box({
                    id = "notif_filter_all",
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    padding = { horizontal = 10, vertical = 4 },
                    background = if filter_mode == "all" then Theme.primary_container else Theme.surface_variant,
                    gradient = if filter_mode == "all" then Theme.gradient("soft") else nil,
                    border_width = 1,
                    border_color = if filter_mode == "all" then Theme.primary else Theme.hairline,
                    hover_border_color = Theme.alpha(Theme.outline, 0.42),
                    border_radius = Theme.radius.full,
                    cursor = "pointer",
                    on_click = function() Store.set(FILTER_KEY, "all") end,
                    children = {
                        Zenith.Text({ text = "Todas", font_size = Theme.font.caption, font_weight = "bold", color = if filter_mode == "all" then Theme.primary else Theme.text }),
                        Zenith.Text({ text = tostring(#items), font_family = Theme.mono, font_size = Theme.font.caption, color = Theme.text_muted }),
                    },
                }),
                Zenith.Box({
                    id = "notif_filter_critical",
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    padding = { horizontal = 10, vertical = 4 },
                    background = if filter_mode == "critical" then Theme.alpha(Theme.error, 0.18) else Theme.surface_variant,
                    border_width = 1,
                    border_color = if filter_mode == "critical" then Theme.error else Theme.hairline,
                    hover_border_color = Theme.alpha(Theme.outline, 0.42),
                    border_radius = Theme.radius.full,
                    cursor = "pointer",
                    on_click = function() Store.set(FILTER_KEY, "critical") end,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Icons.node("warning", Theme.font.caption, if filter_mode == "critical" then Theme.error else Theme.text),
                                Zenith.Text({ text = "Críticas", font_size = Theme.font.caption, font_weight = "bold", color = if filter_mode == "critical" then Theme.error else Theme.text }),
                            },
                        }),
                        Zenith.Text({ text = tostring(critical_count), font_family = Theme.mono, font_size = Theme.font.caption, color = if critical_count > 0 then Theme.error else Theme.text_muted }),
                    },
                }),
            },
        }))
    end

    -- Filtragem de itens
    local filtered: { any } = {}
    for _, n in ipairs(items) do
        local urgent = (tonumber(n.urgency) or 1) >= 2
        local matches_filter = (filter_mode == "all") or (filter_mode == "critical" and urgent)
        if matches_filter then
            local app_str = fold(tostring(n.app_name or ""))
            local sum_str = fold(tostring(n.summary or ""))
            local body_str = fold(tostring(n.body or ""))
            if query == "" or string.find(app_str, query, 1, true) or string.find(sum_str, query, 1, true) or string.find(body_str, query, 1, true) then
                table.insert(filtered, n)
            end
        end
    end

    -- Agrupamento por Aplicativo
    local groups: { [string]: { any } } = {}
    local app_order: { string } = {}
    for _, n in ipairs(filtered) do
        local app = tostring(n.app_name or "Sistema")
        if not groups[app] then
            groups[app] = {}
            table.insert(app_order, app)
        end
        table.insert(groups[app], n)
    end

    local rows: { any } = {}
    -- Índices separados: notification_item_N numera só notificações (cabeçalhos de grupo não contam)
    local row_idx = 0
    local group_idx = 0
    for _, app in ipairs(app_order) do
        local app_items = groups[app]
        -- Cabeçalho do Grupo por App
        group_idx += 1
        table.insert(rows, Zenith.Box({
            id = "notif_group_" .. tostring(group_idx),
            direction = "row",
            align_items = "center",
            gap = 6,
            width = "100%",
            height = GROUP_HEADER_H,
            padding = { horizontal = 8, vertical = 2 },
            children = {
                Icons.node("layers", Theme.font.caption, Theme.primary),
                Zenith.Text({ text = app, font_size = Theme.font.caption, font_weight = "bold", color = Theme.text, truncate = true }),
                Zenith.Box({
                    padding = { horizontal = 6, vertical = 2 },
                    background = Theme.alpha(Theme.primary, 0.14),
                    border_radius = Theme.radius.xs,
                    children = {
                        Zenith.Text({ text = tostring(#app_items), font_family = Theme.mono, font_size = Theme.font.caption, font_weight = "bold", color = Theme.primary }),
                    },
                }),
                Zenith.Box({ flex_grow = 1 }),
                Zenith.Box({
                    id = "notif_group_clear_" .. tostring(group_idx),
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    padding = { horizontal = 6, vertical = 2 },
                    border_radius = Theme.radius.xs,
                    hover_background = Theme.alpha(Theme.error, 0.14),
                    cursor = "pointer",
                    on_click = if is_preview then nil else function()
                        for _, it in ipairs(app_items) do
                            local it_id = tonumber(it.id)
                            if it_id then
                                Zenith.action("notification:forget:" .. tostring(it_id))
                            end
                        end
                    end,
                    children = {
                        Icons.node("close", Theme.font.caption, Theme.text_muted),
                        Zenith.Text({ text = "Dispensar", font_size = Theme.font.caption, color = Theme.text_muted }),
                    },
                }),
            },
        }))

        -- Itens do grupo
        for _, n in ipairs(app_items) do
            row_idx += 1
            local urgent = (tonumber(n.urgency) or 1) >= 2
            local id = tonumber(n.id)
            local header: { any } = {
                Zenith.Text({ text = tostring(n.app_name or "App"), font_size = Theme.font.caption, font_weight = "bold", color = if urgent then Theme.error else Theme.primary, truncate = true }),
            }
            if urgent then
                table.insert(header, Zenith.Box({
                    padding = { horizontal = 6, vertical = 1 },
                    background = Theme.alpha(Theme.error, 0.18),
                    border_radius = Theme.radius.xs,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Icons.node("warning", Theme.font.caption, Theme.error),
                                Zenith.Text({ text = "Crítica", font_size = Theme.font.caption, font_weight = "bold", color = Theme.error }),
                            },
                        }),
                    },
                }))
            end
            table.insert(header, Zenith.Box({ flex_grow = 1 }))
            table.insert(header, Zenith.Text({ text = when(n), font_family = Theme.mono, font_size = Theme.font.caption, color = Theme.text_muted }))
            if id then
                table.insert(header, Overlay.icon_button("notification_forget_" .. tostring(row_idx), "close", if is_preview then nil else "notification:forget:" .. tostring(id), "Dispensar"))
            end
            local lines: { any } = {
                Zenith.Box({ direction = "row", align_items = "center", gap = 6, width = "100%", children = header }),
                Zenith.Text({ text = tostring(n.summary or ""), font_size = Theme.font.body, font_weight = "bold", color = Theme.text, truncate = true }),
            }
            local text = string.gsub(tostring(n.body or ""), "%s+", " ")
            if text ~= "" then
                table.insert(lines, Zenith.Text({ text = text, font_size = Theme.font.caption, line_height = 1.35, wrap = true, color = Theme.text_muted }))
            end
            table.insert(rows, Overlay.item("notification_item_" .. tostring(row_idx), lines, {
                highlight = if urgent then Theme.error else nil,
                on_click = if is_preview or not id then nil else "notification:invoke:" .. tostring(id),
            }))
        end
    end

    local base_h = PAD_Y + TITLE_H + BTN_ROW_H + 2 * GAP + (if #items > 0 then (SEARCH_H + FILTER_H + 2 * GAP) else 0)
    local win_height = 0
    if #rows == 0 then
        local empty_icon = if not daemon then "bell" elseif filter_mode == "critical" then "warning" else "bell"
        local empty_msg = if not daemon then "Central desativada"
            elseif query ~= "" then "Sem resultados"
            elseif filter_mode == "critical" then "Sem alertas críticos"
            else "Sem notificações"
        table.insert(body, Overlay.empty(empty_icon, empty_msg))
        win_height = base_h + EMPTY_H
    else
        table.insert(body, Overlay.list("notifications_list", rows))
        local visible = math.min(#filtered, MAX_VISIBLE)
        local list_h = visible * ITEM_H + (visible - 1) * LIST_GAP + #app_order * GROUP_HEADER_H
        win_height = base_h + list_h
    end

    return Overlay.window({ side = "right", width = 380, height = win_height }, body)
end

Overlay.register("Notifications", NotificationsOverlay)
return NotificationsOverlay()
