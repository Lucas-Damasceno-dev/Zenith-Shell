--!strict
-- Zenith Desktop Shell — Configurações: Central de Controle
-- Opções de exibição do botão da Central de Controle na barra.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function ControlCenterPage()
    return C.page("settings_page_control_center", "Central de Controle", "", {
        C.preview("control_center_showcase_banner", "control_center"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_control_center", "ControlCenter"),
        }),
        C.enable_card("control_center", ""),
        C.section("Opções do Widget", "", {
            C.row({
                C.toggle("toggle_cc_show_label", "bar.control_center.show_label", false, "󰕮", "Exibir Rótulo", nil),
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_control_center_open", "󰕮", "Abrir Central de Controle", function()
                    Zenith.action("popup:toggle:ControlCenter")
                end, true),
                C.confirm_button("btn_control_center_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.control_center")
                end),
            }, 2),
        }),
    })
end

return ControlCenterPage
