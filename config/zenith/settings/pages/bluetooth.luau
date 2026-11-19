--!strict
-- Zenith Desktop Shell — Settings: Bluetooth
-- Formato do rótulo, bateria de periféricos e ocultação com o rádio desligado.

local C = Zenith.import("settings/components")

local function BluetoothPage()
    return C.page("settings_page_bluetooth", "Bluetooth", "Status do adaptador e dispositivos Bluetooth conectados.", {
        C.preview("bluetooth_showcase_banner", "bluetooth"),
        C.section("Menu ao clicar", "Prévia dos dispositivos Bluetooth aberta ao clicar no widget.", {
            C.overlay_preview("preview_bluetooth", "Bluetooth"),
        }),
        C.enable_card("bluetooth", "Habilita ou oculta o widget de Bluetooth sem perder suas preferências."),
        C.section("Formato do Rótulo", "Informações exibidas ao lado do ícone na barra.", {
            C.chips("chip_bluetooth_format_", "bar.bluetooth.format", "name", {
                { value = "icon", label = "Só Ícone", hint = "mínimo" },
                { value = "name", label = "Nome", hint = "padrão" },
                { value = "name_battery", label = "Nome e Bateria", hint = "ex.: Fone (80%)" },
            }),
        }),
        C.section("Exibição & Ocultação", "Comportamento quando desligado ou sem conexões.", {
            C.row({
                C.toggle("toggle_bluetooth_show_device", "bar.bluetooth.show_device", true, "󰂱", "Nome do Dispositivo", "Exibe o nome do aparelho conectado"),
                C.toggle("toggle_bluetooth_hide_off", "bar.bluetooth.hide_when_off", false, "󰂲", "Ocultar Desligado", "Oculta o widget quando o rádio estiver desligado"),
            }),
        }),
    })
end

return BluetoothPage
