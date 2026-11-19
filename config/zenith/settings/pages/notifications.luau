--!strict
-- Zenith Desktop Shell — Settings: Notificações
-- Daemon org.freedesktop.Notifications (opt-in), contagem e ocultação do sino.

local Store = Zenith.import("core/store")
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
        C.section("Ações rápidas", "Acesso direto à central, modo não perturbe e restauração.", {
            C.grid({
                C.button("btn_notif_open", "󰂚", "Abrir Central", function()
                    Zenith.action("popup:toggle:Notifications")
                end),
                C.button("btn_notif_toggle_dnd", "󰂛", "Modo Não Perturbe", function()
                    Zenith.action("notification:toggle_dnd")
                end),
                C.button("btn_notif_clear", "󰎟", "Limpar Histórico", function()
                    Zenith.action("notification:clear_all")
                end),
                C.button("btn_notif_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.notifications")
                    Store.reset("notifications.daemon")
                    Store.reset("notifications.toasts")
                end),
            }, 2),
        }),
    })
end

return NotificationsPage
