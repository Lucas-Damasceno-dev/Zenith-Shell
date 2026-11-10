--!strict
-- Zenith Desktop Shell — Settings: Notificações
-- Daemon org.freedesktop.Notifications (opt-in), contagem e ocultação do sino.

local C = Zenith.import("settings/components")

local function NotificationsPage()
    return C.page("settings_page_notifications", "Notificações", "Central de notificações do Zenith. O daemon só é registrado no D-Bus quando habilitado aqui (requer reiniciar a shell) — sem ele mako/swaync continuam funcionando.", {
        C.preview("notifications_showcase_banner", "notifications"),
        C.section("Menu ao clicar", "Prévia da central de notificações aberta ao clicar no widget.", {
            C.overlay_preview("preview_overlay_notifications", "Notifications"),
        }),
        C.enable_card("notifications", "Habilita ou oculta o sino de notificações."),
        C.section("Daemon", "Registrar org.freedesktop.Notifications no Zenith (desative outros daemons antes).", {
            C.row({
                C.toggle("toggle_notifications_daemon", "notifications.daemon", false, "󰂚", "Daemon do Zenith"),
                C.toggle("toggle_notifications_toasts", "notifications.toasts", true, "󰍡", "Pop-up ao chegar"),
            }),
        }),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({
                C.toggle("toggle_notifications_show_count", "bar.notifications.show_count", true, "󰎤", "Contagem"),
                C.toggle("toggle_notifications_hide_empty", "bar.notifications.hide_when_empty", false, "󰂜", "Ocultar Vazio"),
            }),
        }),
    })
end

return NotificationsPage
