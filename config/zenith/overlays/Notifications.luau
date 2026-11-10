--!strict
-- Zenith Desktop Shell — Overlay Central de Notificações
-- Histórico (mais recentes primeiro, rolável, dispensar por item), "não perturbe" e limpeza.
-- Requer notifications.daemon = true.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local LIST_GAP = 8 -- gap interno entre itens de Overlay.list
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local BTN_ROW_H = 34 -- altura da linha de botões de controle (Overlay.button)
local ITEM_H = 62 -- altura de cada item de notificação (Overlay.item)
local EMPTY_H = 46 -- altura de Overlay.empty

Keys.on("notifications", function(key: string): any
    if key == "Escape" or key == "Esc" then
        if Store.get("ui.notifications.confirm_clear", false) == true then
            Store.set("ui.notifications.confirm_clear", false)
            return true
        end
        return "close"
    end
    return nil
end)

local MAX_VISIBLE = 5 -- itens que cabem na janela; o restante do histórico (até 50) rola

-- Prévia nas Configurações: notificações de amostra (o histórico real pode estar vazio)
local SAMPLE_ITEMS = {
    { id = 1, app_name = "Zenith", summary = "Atualização pronta", body = "Nova versão compilada com sucesso.", urgency = 1, time = "Agora" },
    { id = 2, app_name = "Terminal", summary = "Build concluído", body = "cargo test passou com 0 erros.", urgency = 0, time = "14:32" },
    { id = 3, app_name = "Alerta", summary = "Bateria fraca", body = "Conecte o carregador ao notebook.", urgency = 2, time = "12:15" },
}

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

    local body: { any } = {
        Overlay.title("󰂚", "Notificações", if not daemon then "Desligada • ative em Configurações › Notificações"
            else string.format("%d no histórico%s", #items, if dnd then " • Não perturbe" else "")),
        Zenith.Box({ direction = "row", gap = 8, width = "100%", children = {
            Overlay.button("notifications_dnd", if dnd then "󰂛" else "󰂚", if dnd then "Não perturbe: ligado" else "Não perturbe", if is_preview then nil else "notification:toggle_dnd", { accent = dnd, grow = true }),
            Overlay.button("notifications_clear", "󰎟", if confirm_clear then "Confirmar" else "Limpar", on_clear, { danger = true, accent = confirm_clear, grow = true }),
        } }),
    }

    -- Histórico vem do mais recente para o mais antigo
    local rows: { any } = {}
    for i, n in ipairs(items) do
        local urgent = (tonumber(n.urgency) or 1) >= 2
        local id = tonumber(n.id)
        local header: { any } = {
            Zenith.Text({ text = tostring(n.app_name or "App"), font_size = Theme.font.caption, font_weight = "bold", color = if urgent then Theme.error else Theme.primary, truncate = true }),
            Zenith.Box({ flex_grow = 1 }),
            Zenith.Text({ text = when(n), font_size = Theme.font.caption, color = Theme.text_muted }),
        }
        if id then
            table.insert(header, Overlay.icon_button("notification_forget_" .. tostring(i), "󰅖", if is_preview then nil else "notification:forget:" .. tostring(id), "Dispensar"))
        end
        local lines: { any } = {
            Zenith.Box({ direction = "row", align_items = "center", gap = 6, width = "100%", children = header }),
            Zenith.Text({ text = tostring(n.summary or ""), font_size = Theme.font.body, font_weight = "bold", color = Theme.text, truncate = true }),
        }
        local text = string.gsub(tostring(n.body or ""), "%s+", " ")
        if text ~= "" then
            table.insert(lines, Zenith.Text({ text = text, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }))
        end
        table.insert(rows, Overlay.item("notification_item_" .. tostring(i), lines, {
            height = 62,
            highlight = if urgent then Theme.error else nil,
            on_click = if is_preview or not id then nil else "notification:invoke:" .. tostring(id),
        }))
    end
    local base_h = PAD_Y + TITLE_H + BTN_ROW_H + 2 * GAP
    local win_height = 0
    if #rows == 0 then
        table.insert(body, Overlay.empty("󰂜", if daemon then "Nada por aqui." else "Central desativada"))
        win_height = base_h + EMPTY_H
    else
        table.insert(body, Overlay.list("notifications_list", rows))
        local visible = math.min(#rows, MAX_VISIBLE)
        local list_h = visible * ITEM_H + (visible - 1) * LIST_GAP
        win_height = base_h + list_h
    end

    return Overlay.window({ side = "right", width = 380, height = win_height }, body)
end

Overlay.register("Notifications", NotificationsOverlay)
return NotificationsOverlay()
