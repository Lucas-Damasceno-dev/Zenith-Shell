--!strict
-- Zenith Desktop Shell — Widget de Notificações
-- Sino com contagem do histórico e estado "Não perturbe"; clique abre a central (overlay
-- Notifications), clique direito alterna o DND e clique do meio limpa o histórico.
-- Requer notifications.daemon = true.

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

    local has_critical = false
    local critical_count = 0
    if type(history) == "table" then
        for _, n in ipairs(history) do
            if (tonumber(n.urgency) or 0) >= 2 then
                has_critical = true
                critical_count += 1
            end
        end
    end

    if hide_when_empty and count == 0 then
        return Common.hidden("zenith_notifications_widget")
    end

    local icon_color = if dnd then Theme.warning
        elseif has_critical and count > 0 then Theme.error
        elseif count > 0 then Theme.primary
        else Theme.text

    local children: { any } = {
        Zenith.Text({
            id = "notifications_widget_icon",
            text = if dnd then "󰂛" elseif count > 0 then "󰂚" else "󰂜",
            font_size = Common.icon_size(compact),
            color = icon_color,
        }),
    }
    if show_count and count > 0 then
        table.insert(children, Zenith.Text({
            id = "notifications_widget_text",
            text = if count > 99 then "99+" else tostring(count),
            width_template = "00+",
            font_family = Theme.mono,
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = if has_critical then Theme.error else Theme.text,
        }))
    end

    return Common.frame("zenith_notifications_widget", props, {
        tooltip = if not daemon then "Daemon de notificações desativado (notifications.daemon)"
            else string.format(
                "%d notificação(ões)%s%s\nClique: central • Direito: não perturbe • Meio: limpar",
                count,
                if dnd then " • Não perturbe ativado" else "",
                if has_critical then string.format(" • %d alerta(s) crítico(s)!", critical_count) else ""
            ),
        on_click = "popup:toggle:Notifications",
        on_right_click = "notification:toggle_dnd",
        on_middle_click = "notification:clear_history",
        children = children,
    })
end

return Notifications
