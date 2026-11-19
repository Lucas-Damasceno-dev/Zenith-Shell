--!strict
-- Zenith Desktop Shell — Settings: Dispositivos USB
-- Gerenciamento de pendrives e mídias removíveis na barra.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function USBPage()
    return C.page("settings_page_usb", "Dispositivos USB", "Gerenciamento de pendrives e mídias removíveis na barra.", {
        C.preview("usb_showcase_banner", "usb"),
        C.section("Menu ao clicar", "Prévia do painel de dispositivos USB aberto pelo widget.", {
            C.overlay_preview("preview_usb", "USB"),
        }),
        C.enable_card("usb", "Habilita ou oculta o widget de dispositivos USB na barra."),
        C.section("Comportamento na Barra", "Visibilidade e elementos do widget na barra.", {
            C.row({
                C.toggle("toggle_usb_hide_empty", "bar.usb.hide_when_empty", true, "󱊞", "Ocultar quando Vazio", "Oculta se não houver pendrive conectado"),
                C.toggle("toggle_usb_show_count", "bar.usb.show_count", false, "󰎤", "Exibir Quantidade", "Exibe a quantidade de dispositivos conectados"),
            }),
        }),
        C.section("Painel de armazenamento", "Opções do overlay de dispositivos removíveis.", {
            C.row({
                C.toggle("toggle_usb_show_size", "overlays.usb.show_size", true, "󰋊", "Exibir Tamanho", "Exibe capacidade total e espaço disponível de cada partição"),
            }),
        }),
        C.section("Ações rápidas", "Acesso direto ao gerenciador e restauração de padrões.", {
            C.grid({
                C.button("btn_usb_open", "󱊞", "Abrir Gerenciador USB", function()
                    Zenith.action("popup:toggle:USB")
                end),
                C.button("btn_usb_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.usb")
                    Store.reset("overlays.usb")
                end),
            }, 2),
        }),
    })
end

return USBPage
