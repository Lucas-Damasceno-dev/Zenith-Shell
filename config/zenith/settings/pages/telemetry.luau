--!strict
-- Zenith Desktop Shell — Configurações: Telemetria
-- CPU/RAM no widget bar/telemetry: o que mostrar, formato da memória, limiar de alerta e clique.

local C = Zenith.import("settings/components")

local function TelemetryPage()
    return C.page("page_telemetry_settings", "Telemetria", "Uso de CPU e memória do computador em tempo real.", {
        C.preview("telemetry_showcase_banner", "telemetry"),
        C.enable_card("telemetry", "Habilita ou oculta a telemetria sem perder as preferências."),
        C.section("Métricas", "O que aparece no widget.", {
            C.row({
                C.toggle("toggle_telemetry_cpu", "bar.telemetry.show_cpu", true, "󰍛", "CPU", "Exibe a porcentagem de uso do processador"),
                C.toggle("toggle_telemetry_memory", "bar.telemetry.show_memory", true, "󰘚", "Memória", "Exibe o uso de memória RAM"),
                C.toggle("toggle_telemetry_icons", "bar.telemetry.show_icons", true, "󰀻", "Ícones", "Exibe os símbolos gráficos ao lado dos valores"),
            }),
        }),
        C.section("Memória", "Porcentagem do total ou gigabytes em uso.", {
            C.chips("chip_mem_format_", "bar.telemetry.memory_format", "percent", {
                { value = "percent", label = "Porcentagem", hint = "42%" },
                { value = "gigabytes", label = "Gigabytes", hint = "6.7 GB" },
            }),
        }),
        C.section("Alerta", "Acima deste uso o ícone fica na cor de erro.", {
            C.chips("chip_threshold_", "bar.telemetry.alert_threshold", 90, {
                { value = 70, label = "70%", hint = "Sensível" },
                { value = 80, label = "80%", hint = "Moderado" },
                { value = 85, label = "85%", hint = "Padrão" },
                { value = 90, label = "90%", hint = "Crítico" },
            }),
        }),
        C.section("Clique", "Ação executada ao clicar no widget.", {
            C.chips("chip_telemetry_action_", "bar.telemetry.click_action", "popup:toggle:Settings", {
                { value = "app:system-monitor", label = "󰍛  Monitor do sistema", id = "btn_telemetry_action_monitor" },
                { value = "popup:toggle:Settings", label = "󰒓  Configurações", id = "btn_telemetry_action_settings" },
            }),
        }),
    })
end

return TelemetryPage
