--!strict
-- Zenith Desktop Shell — Settings: Bateria
-- Porcentagem, limiar de bateria baixa, tempo restante e ocultação automática.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function BatteryPage()
    return C.page("settings_page_battery", "Bateria", "", {
        C.preview("battery_showcase_banner", "battery"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_battery", "Battery"),
        }),
        C.enable_card("battery", ""),
        C.section("Opções na barra", "", {
            C.row({
                C.toggle("toggle_battery_show_percent", "bar.battery.show_percent", true, "󰏰", "Porcentagem", nil),
                C.toggle("toggle_battery_show_time", "bar.battery.show_time", false, "󱑂", "Tempo restante", nil),
            }),
            C.row({
                C.toggle("toggle_battery_hide_absent", "bar.battery.hide_when_absent", true, "󱉝", "Ocultar sem bateria", nil),
                C.toggle("toggle_battery_hide_full", "bar.battery.hide_when_full", false, "󰁹", "Ocultar se cheia", "Oculta em 100%"),
            }),
        }),
        C.section("Alerta de carga baixa", "", {
            C.chips("chip_battery_low_", "bar.battery.low_threshold", 20, {
                { value = 10, label = "10%" },
                { value = 15, label = "15%" },
                { value = 20, label = "20%" },
                { value = 30, label = "30%" },
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_battery_open_overlay", "󰁹", "Detalhes", function()
                    Zenith.action("popup:toggle:Battery")
                end, true),
                C.confirm_button("btn_battery_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.battery")
                end),
            }, 2),
        }),
    })
end

return BatteryPage
