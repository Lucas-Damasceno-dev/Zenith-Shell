--!strict
-- Zenith Desktop Shell — Settings: Bateria
-- Porcentagem, limiar de bateria baixa, tempo restante e ocultação automática.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function BatteryPage()
    return C.page("settings_page_battery", "Bateria", "Nível de carga e status da bateria em tempo real.", {
        C.preview("battery_showcase_banner", "battery"),
        C.section("Menu ao clicar", "Prévia dos detalhes da bateria aberta ao clicar no widget.", {
            C.overlay_preview("preview_battery", "Battery"),
        }),
        C.enable_card("battery", "Habilita ou oculta o widget de bateria sem perder suas preferências."),
        C.section("Exibição & Ocultação", "Controle quando o widget aparece na barra.", {
            C.row({
                C.toggle("toggle_battery_show_percent", "bar.battery.show_percent", true, "󰏰", "Porcentagem", "Exibe o valor numérico da carga"),
                C.toggle("toggle_battery_show_time", "bar.battery.show_time", false, "󱑂", "Tempo Restante", "Estimativa de carga/descarga"),
            }),
            C.row({
                C.toggle("toggle_battery_hide_absent", "bar.battery.hide_when_absent", true, "󱉝", "Ocultar sem Bateria", "Oculta o widget em computadores sem bateria"),
                C.toggle("toggle_battery_hide_full", "bar.battery.hide_when_full", false, "󰁹", "Ocultar se Cheia", "Oculta o widget quando a carga estiver em 100%"),
            }),
        }),
        C.section("Alerta de Bateria Baixa", "Aviso visual quando a carga estiver abaixo deste limite.", {
            C.chips("chip_battery_low_", "bar.battery.low_threshold", 20, {
                { value = 10, label = "10%", hint = "crítico" },
                { value = 15, label = "15%", hint = "baixo" },
                { value = 20, label = "20%", hint = "padrão" },
                { value = 30, label = "30%", hint = "antecipado" },
            }),
        }),
        C.section("Ações Rápidas", "Atalhos diretos e manutenção das preferências deste widget.", {
            C.grid({
                C.button("btn_battery_open_overlay", "󰁹", "Abrir Detalhes da Bateria", function()
                    Zenith.action("popup:toggle:Battery")
                end, true),
                C.confirm_button("btn_battery_reset", "󰦛", "Redefinir Opções", function()
                    Store.reset("bar.battery")
                end),
            }, 2),
        }),
    })
end

return BatteryPage
