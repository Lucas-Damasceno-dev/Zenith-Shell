--!strict
-- Zenith Desktop Shell — Overlay Central de Notificações
-- Histórico (mais recentes primeiro, rolável, dispensar por item), "não perturbe" e limpeza.
-- Requer notifications.daemon = true.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")

local MAX_VISIBLE = 5 -- itens que cabem na janela; o restante do histórico (até 50) rola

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
    local daemon = Store.get("notifications.daemon", false) == true
    local history = Common.service("NotificationHistory")
    local items = if type(history) == "table" then history else {}
    local dnd = Common.service("IsDND") == true

    local body: { any } = {
        Overlay.title("󰂚", "Notificações", if not daemon then "Desligada • ative em Configurações › Notificações"
            else string.format("%d no histórico%s", #items, if dnd then " • Não perturbe" else "")),
        Zenith.Box({ direction = "row", gap = 8, width = "100%", children = {
            Overlay.button("notifications_dnd", if dnd then "󰂛" else "󰂚", if dnd then "Não perturbe: ligado" else "Não perturbe", "notification:toggle_dnd", { accent = dnd, grow = true }),
            Overlay.button("notifications_clear", "󰎟", "Limpar", "notification:clear_history", { grow = true }),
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
            table.insert(header, Overlay.icon_button("notification_forget_" .. tostring(i), "󰅖", "notification:forget:" .. tostring(id), "Dispensar"))
        end
        local lines: { any } = {
            Zenith.Box({ direction = "row", align_items = "center", gap = 6, width = "100%", children = header }),
            Zenith.Text({ text = tostring(n.summary or ""), font_size = Theme.font.body, font_weight = "bold", color = Theme.text, truncate = true }),
        }
        local text = string.gsub(tostring(n.body or ""), "%s+", " ")
        if text ~= "" then
            table.insert(lines, Zenith.Text({ text = text, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }))
        end
        table.insert(rows, Overlay.item("notification_item_" .. tostring(i), lines, { height = 62, highlight = if urgent then Theme.error else nil }))
    end
    if #rows == 0 then
        table.insert(body, Overlay.empty("󰂜", if daemon then "Nada por aqui." else "Central desativada"))
    else
        table.insert(body, Overlay.list("notifications_list", rows))
    end

    local visible = math.max(1, math.min(#rows, MAX_VISIBLE))
    return Overlay.window({ side = "right", width = 380, height = 104 + visible * 70 }, body)
end

Overlay.register("Notifications", NotificationsOverlay)
return NotificationsOverlay()
