--!strict
-- Zenith Desktop Shell — Settings: Notificações
-- Daemon org.freedesktop.Notifications (opt-in), contagem e ocultação do sino.

local C = Zenith.import("settings/components")

local function NotificationsPage()
    return C.page("settings_page_notifications", "Notificações", "Central e histórico de notificações do sistema.", {
        C.preview("notifications_showcase_banner", "notifications"),
        C.section("Menu ao clicar", "Prévia da central de notificações aberta ao clicar no widget.", {
            C.overlay_preview("preview_overlay_notifications", "Notifications"),
        }),
        C.enable_card("notifications", "Habilita ou oculta o sino de notificações."),
        C.section("Serviço de Notificações", "Gerenciamento de notificações nativo do sistema.", {
            C.row({
                C.toggle("toggle_notifications_daemon", "notifications.daemon", false, "󰂚", "Serviço do Zenith", "Ativa o servidor nativo de notificações"),
                C.toggle("toggle_notifications_toasts", "notifications.toasts", true, "󰍡", "Pop-up ao chegar", "Exibe aviso flutuante ao receber notificação"),
            }),
        }),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({
                C.toggle("toggle_notifications_show_count", "bar.notifications.show_count", true, "󰎤", "Contagem", "Exibe o número de notificações pendentes"),
                C.toggle("toggle_notifications_hide_empty", "bar.notifications.hide_when_empty", false, "󰂜", "Ocultar Vazio", "Oculta o ícone quando não houver notificações"),
            }),
        }),
    })
end

return NotificationsPage
