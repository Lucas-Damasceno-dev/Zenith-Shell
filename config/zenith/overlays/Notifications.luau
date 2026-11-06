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
        Overlay.title("󰂚", "Notificações", if not daemon then "Daemon desativado: habilite em Configurações › Notificações"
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
        table.insert(body, Zenith.Box({
            id = "notification_item_" .. tostring(shown),
            direction = "column",
            gap = 2,
            width = "100%",
            padding = { horizontal = 10, vertical = 6 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = if (tonumber(n.urgency) or 1) >= 2 then Theme.error else Theme.border,
            border_radius = 8,
            children = {
                Zenith.Text({ text = Strings.truncate(tostring(n.app_name or "App"), 40), font_size = 9, font_weight = "bold", color = Theme.text_muted }),
                Zenith.Text({ text = Strings.truncate(tostring(n.summary or ""), 44), font_size = 12, font_weight = "bold", color = Theme.text }),
                Zenith.Text({ text = Strings.truncate(tostring(n.body or ""), 60), font_size = 10, color = Theme.text_muted }),
            },
        }))
    end
    if shown == 0 then
        table.insert(body, Zenith.Text({ text = "Nada por aqui.", font_size = 11, color = Theme.text_muted }))
    end

    return Overlay.window({ side = "right", width = 380, height = 130 + math.max(1, shown) * 70 }, body)
end

return NotificationsOverlay()
