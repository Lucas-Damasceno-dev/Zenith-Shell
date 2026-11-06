--!strict
-- Zenith Desktop Shell — Widget de Notificações
-- Sino com contagem do histórico e estado "Não perturbe"; clique abre a central (overlay
-- Notifications), clique do meio alterna o DND. Requer notifications.daemon = true.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function Notifications(props: any?)
    if Store.get("bar.notifications.enabled", true) == false then
        return Common.hidden("zenith_notifications_widget")
    end

    local compact = Common.style(props)
    local show_count = Store.get("bar.notifications.show_count", true) ~= false
    local hide_when_empty = Store.get("bar.notifications.hide_when_empty", false) == true
    local daemon = Store.get("notifications.daemon", false) == true

    local history = Common.service("NotificationHistory")
    local count = if type(history) == "table" then #history else 0
    local dnd = Common.service("IsDND") == true
    if hide_when_empty and count == 0 then
        return Common.hidden("zenith_notifications_widget")
    end

    local children: { any } = {
        Zenith.Text({
            id = "notifications_widget_icon",
            text = if dnd then "󰂛" elseif count > 0 then "󰂚" else "󰂜",
            font_size = Common.icon_size(compact),
            color = if dnd then Theme.text_muted elseif count > 0 then Theme.primary else Theme.text,
        }),
    }
    if show_count and count > 0 then
        table.insert(children, Zenith.Text({
            id = "notifications_widget_text",
            text = if count > 99 then "99+" else tostring(count),
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = Theme.text,
        }))
    end

    return Common.frame("zenith_notifications_widget", props, {
        tooltip = if not daemon then "Daemon de notificações desativado (notifications.daemon)"
            else string.format("%d notificação(ões)%s\nClique: central • Meio: não perturbe", count, if dnd then " • Não perturbe" else ""),
        on_click = "popup:toggle:Notifications",
        on_middle_click = "notification:toggle_dnd",
        children = children,
    })
end

return Notifications
