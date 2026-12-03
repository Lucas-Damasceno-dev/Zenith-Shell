--!strict
-- Zenith Desktop Shell — Settings: Notificações
-- Daemon org.freedesktop.Notifications (opt-in), contagem e ocultação do sino.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function NotificationsPage()
    return C.page("settings_page_notifications", "Notificações", "", {
        C.preview("notifications_showcase_banner", "notifications"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_overlay_notifications", "Notifications"),
        }),
        C.enable_card("notifications", ""),
        C.section("Serviço", "", {
            C.row({
                C.toggle("toggle_notifications_daemon", "notifications.daemon", false, "󰂚", "Servidor Zenith", "Substitui daemon externo"),
                C.toggle("toggle_notifications_toasts", "notifications.toasts", true, "󰍡", "Toasts", nil),
            }),
        }),
        C.section("Contador", "", {
            C.row({
                C.toggle("toggle_notifications_show_count", "bar.notifications.show_count", true, "󰎤", "Contagem", nil),
                C.toggle("toggle_notifications_hide_empty", "bar.notifications.hide_when_empty", false, "󰂜", "Ocultar vazio", nil),
            }),
        }),
        C.section("Ações rápidas", "", {
            C.grid({
                C.button("btn_notif_open", "󰂚", "Abrir Central", function()
                    Zenith.action("popup:toggle:Notifications")
                end),
                C.button("btn_notif_toggle_dnd", "󰂛", "Não Perturbe", function()
                    Zenith.action("notification:toggle_dnd")
                end),
                C.button("btn_notif_clear", "󰎟", "Limpar Histórico", function()
                    Zenith.action("notification:clear_history")
                end),
                C.button("btn_notif_reset", "󰦨", "Redefinir", function()
                    Store.reset("bar.notifications")
                    Store.reset("notifications.daemon")
                    Store.reset("notifications.toasts")
                end),
            }, 2),
        }),
    })
end

return NotificationsPage
