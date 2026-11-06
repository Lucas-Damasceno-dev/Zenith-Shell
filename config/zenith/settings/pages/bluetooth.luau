--!strict
-- Zenith Desktop Shell — Settings: Bluetooth
-- Nome do dispositivo conectado e ocultação com o rádio desligado.

local C = Zenith.import("settings/components")

local function BluetoothPage()
    return C.page("settings_page_bluetooth", "Bluetooth", "Estado do adaptador BlueZ. Clique no widget liga/desliga o rádio; a dica lista os dispositivos conectados e suas baterias.", {
        C.preview("bluetooth_showcase_banner", "bluetooth"),
        C.enable_card("bluetooth", "Habilita ou oculta o widget de Bluetooth sem perder suas preferências."),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({
                C.toggle("toggle_bluetooth_show_device", "bar.bluetooth.show_device", true, "󰂱", "Nome do Dispositivo"),
                C.toggle("toggle_bluetooth_hide_off", "bar.bluetooth.hide_when_off", false, "󰂲", "Ocultar Desligado"),
            }),
        }),
    })
end

return BluetoothPage
