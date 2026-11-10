--!strict
-- Zenith Desktop Shell — Settings: Bateria
-- Porcentagem, limiar de bateria baixa e ocultação automática (desktop / carga completa).

local C = Zenith.import("settings/components")

local function BatteryPage()
    return C.page("settings_page_battery", "Bateria", "Nível e carregamento via /sys/class/power_supply. Em desktops sem bateria o widget pode se ocultar sozinho.", {
        C.preview("battery_showcase_banner", "battery"),
        C.section("Menu ao clicar", "Prévia dos detalhes da bateria aberta ao clicar no widget.", {
            C.overlay_preview("preview_battery", "Battery"),
        }),
        C.enable_card("battery", "Habilita ou oculta o widget de bateria sem perder suas preferências."),
        C.section("Exibição & Ocultação", "Controle quando o widget aparece na barra.", {
            C.row({
                C.toggle("toggle_battery_show_percent", "bar.battery.show_percent", true, "󰏰", "Porcentagem"),
                C.toggle("toggle_battery_show_time", "bar.battery.show_time", false, "󱑂", "Tempo Restante", "Estimativa de carga/descarga"),
            }),
            C.row({
                C.toggle("toggle_battery_hide_absent", "bar.battery.hide_when_absent", true, "󱉝", "Ocultar sem Bateria"),
                C.toggle("toggle_battery_hide_full", "bar.battery.hide_when_full", false, "󰁹", "Ocultar se Cheia"),
            }),
        }),
        C.section("Alerta de Bateria Baixa", "Ícone e porcentagem ficam no tom de aviso abaixo deste nível (fora da tomada).", {
            C.chips("chip_battery_low_", "bar.battery.low_threshold", 20, {
                { value = 10, label = "10%", hint = "crítico" },
                { value = 15, label = "15%", hint = "baixo" },
                { value = 20, label = "20%", hint = "padrão" },
                { value = 30, label = "30%", hint = "antecipado" },
            }),
        }),
    })
end

return BatteryPage
