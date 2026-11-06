--!strict
-- Zenith Desktop Shell — Overlay Central de Notificações
-- Histórico (mais recentes primeiro), "não perturbe" e limpeza. Requer notifications.daemon = true.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local MAX_ITEMS = 6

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

    local shown = 0
    for i = #items, 1, -1 do
        if shown >= MAX_ITEMS then
            break
        end
        local n = items[i]
        shown += 1
        local urgent = (tonumber(n.urgency) or 1) >= 2
        table.insert(body, Overlay.item("notification_item_" .. tostring(shown), {
            Zenith.Box({ direction = "row", justify_content = "space_between", width = "100%", children = {
                Zenith.Text({ text = Strings.truncate(tostring(n.app_name or "App"), 32), font_size = Theme.font.caption, font_weight = "bold", color = if urgent then Theme.error else Theme.primary }),
                Zenith.Text({ text = tostring(n.time or ""), font_size = Theme.font.caption, color = Theme.text_muted }),
            } }),
            Zenith.Text({ text = Strings.truncate(tostring(n.summary or ""), 44), font_size = Theme.font.body, font_weight = "bold", color = Theme.text }),
            Zenith.Text({ text = Strings.truncate(tostring(n.body or ""), 58), font_size = Theme.font.caption, color = Theme.text_muted }),
        }, { height = 62, highlight = if urgent then Theme.error else nil }))
    end
    if shown == 0 then
        table.insert(body, Overlay.empty("󰂜", if daemon then "Nada por aqui." else "Central desativada"))
    end

    return Overlay.window({ side = "right", width = 380, height = 104 + math.max(1, shown) * 72 }, body)
end

return NotificationsOverlay()
