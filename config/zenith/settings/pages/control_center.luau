--!strict
-- Zenith Desktop Shell — Configurações: Central de Controle
-- Opções de exibição do botão da Central de Controle na barra.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function ControlCenterPage()
    return C.page("settings_page_control_center", "Central de Controle", "Botão de acesso rápido aos atalhos e controles de sistema.", {
        C.preview("control_center_showcase_banner", "control_center"),
        C.section("Menu ao clicar", "Prévia da central de controle aberta ao clicar no widget.", {
            C.overlay_preview("preview_control_center", "ControlCenter"),
        }),
        C.enable_card("control_center", "Habilita ou oculta o botão da Central de Controle na barra."),
        C.section("Opções do Widget", "Configurações visuais do botão na barra.", {
            C.row({
                C.toggle("toggle_cc_show_label", "bar.control_center.show_label", false, "󰕮", "Exibir Rótulo", "Mostra o texto 'Controles' ao lado do ícone"),
            }),
        }),
        C.section("Ações Rápidas", "Atalhos diretos e manutenção da Central de Controle.", {
            C.grid({
                C.button("btn_control_center_open", "󰕮", "Abrir Central de Controle", function()
                    Zenith.action("popup:toggle:ControlCenter")
                end, true),
                C.confirm_button("btn_control_center_reset", "󰦛", "Redefinir Opções", function()
                    Store.reset("bar.control_center")
                end),
            }, 2),
        }),
    })
end

return ControlCenterPage
