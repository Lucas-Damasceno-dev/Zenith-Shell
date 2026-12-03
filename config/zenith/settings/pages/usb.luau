--!strict
-- Zenith Desktop Shell — Settings: Dispositivos USB
-- Gerenciamento de pendrives e mídias removíveis na barra.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function USBPage()
    return C.page("settings_page_usb", "Dispositivos USB", "", {
        C.preview("usb_showcase_banner", "usb"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_usb", "USB"),
        }),
        C.enable_card("usb", ""),
        C.section("Comportamento na Barra", "", {
            C.row({
                C.toggle("toggle_usb_hide_empty", "bar.usb.hide_when_empty", true, "󱊞", "Ocultar quando Vazio", nil),
                C.toggle("toggle_usb_show_count", "bar.usb.show_count", false, "󰎤", "Exibir Quantidade", nil),
            }),
        }),
        C.section("Overlay", "", {
            C.row({
                C.toggle("toggle_usb_show_size", "overlays.usb.show_size", true, "󰋊", "Mostrar tamanho", "Capacidade e espaço livre"),
            }),
        }),
        C.section("Ações rápidas", "", {
            C.grid({
                C.button("btn_usb_open", "󱊞", "Abrir USB", function()
                    Zenith.action("popup:toggle:USB")
                end),
                C.button("btn_usb_reset", "󰦨", "Redefinir", function()
                    Store.reset("bar.usb")
                    Store.reset("overlays.usb")
                end),
            }, 2),
        }),
    })
end

return USBPage
