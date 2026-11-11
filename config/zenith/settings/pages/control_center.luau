--!strict
-- Zenith Desktop Shell — Settings: Central de Controle
-- Botão de acesso rápido e opções do widget da barra.

local C = Zenith.import("settings/components")

local function ControlCenterPage()
    return C.page("settings_page_control_center", "Central de Controle", "Painel agregado com alternâncias rápidas e sliders unificados.", {
        C.preview("control_center_showcase_banner", "control_center"),
        C.enable_card("control_center", "Habilita ou oculta o widget da Central de Controle na barra."),
        C.section("Opções do Widget", "Visibilidade e elementos do widget na barra.", {
            C.row({
                C.toggle("toggle_cc_show_label", "bar.control_center.show_label", false, "󰕮", "Exibir Rótulo", "Mostra o texto 'Controles' ao lado do ícone"),
            }),
        }),
    })
end

return ControlCenterPage
