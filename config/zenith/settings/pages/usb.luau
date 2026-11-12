--!strict
-- Zenith Desktop Shell — Settings: Dispositivos USB
-- Gerenciamento de pendrives e mídias removíveis na barra.

local C = Zenith.import("settings/components")

local function USBPage()
    return C.page("settings_page_usb", "Dispositivos USB", "Gerenciamento de pendrives e mídias removíveis na barra.", {
        C.preview("usb_showcase_banner", "usb"),
        C.enable_card("usb", "Habilita ou oculta o widget de dispositivos USB na barra."),
        C.section("Comportamento na Barra", "Visibilidade e elementos do widget na barra.", {
            C.row({
                C.toggle("toggle_usb_hide_empty", "bar.usb.hide_when_empty", true, "󱊞", "Ocultar quando Vazio", "Oculta o widget na barra se nenhum pendrive estiver conectado"),
                C.toggle("toggle_usb_show_count", "bar.usb.show_count", false, "󰎤", "Exibir Quantidade", "Mostra o número de dispositivos conectados ao lado do ícone"),
            }),
        }),
    })
end

return USBPage
