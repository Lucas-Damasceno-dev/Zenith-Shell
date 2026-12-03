--!strict
-- Zenith Desktop Shell — Settings: Bluetooth
-- Formato do rótulo, bateria de periféricos e ocultação com o rádio desligado.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function BluetoothPage()
    return C.page("settings_page_bluetooth", "Bluetooth", "", {
        C.preview("bluetooth_showcase_banner", "bluetooth"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_bluetooth", "Bluetooth"),
        }),
        C.enable_card("bluetooth", ""),
        C.section("Exibição na barra", "", {
            C.chips("chip_bluetooth_format_", "bar.bluetooth.format", "name", {
                { value = "icon", label = "Só ícone" },
                { value = "name", label = "Nome" },
                { value = "name_battery", label = "Nome e bateria", hint = "ex.: Fone (80%)" },
            }),
            C.row({
                C.toggle("toggle_bluetooth_show_device", "bar.bluetooth.show_device", true, "󰂱", "Nome do dispositivo", nil),
                C.toggle("toggle_bluetooth_hide_off", "bar.bluetooth.hide_when_off", false, "󰂲", "Ocultar desligado", nil),
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_bluetooth_open_overlay", "󰂯", "Dispositivos", function()
                    Zenith.action("popup:toggle:Bluetooth")
                end, true),
                C.button("btn_bluetooth_toggle", "󰂲", "Alternar", function()
                    Zenith.action("bluetooth:toggle")
                end),
                C.confirm_button("btn_bluetooth_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.bluetooth")
                end),
            }, 2),
        }),
    })
end

return BluetoothPage
