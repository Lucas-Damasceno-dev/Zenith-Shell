--!strict
-- Zenith Desktop Shell — Configurações: Telemetria
-- CPU/RAM no widget bar/telemetry: o que mostrar, formato da memória, limiar de alerta e clique.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function TelemetryPage()
    return C.page("page_telemetry_settings", "Telemetria", "Uso de CPU e memória do computador em tempo real.", {
        C.preview("telemetry_showcase_banner", "telemetry"),
        C.section("Menu ao clicar", "Prévia do monitor do sistema aberto ao clicar no widget.", {
            C.overlay_preview("preview_system_monitor", "SystemMonitor"),
        }),
        C.enable_card("telemetry", "Habilita ou oculta a telemetria sem perder as preferências."),
        C.section("Métricas", "O que aparece no widget.", {
            C.row({
                C.toggle("toggle_telemetry_cpu", "bar.telemetry.show_cpu", true, "󰍛", "CPU", "Exibe a porcentagem de uso do processador"),
                C.toggle("toggle_telemetry_memory", "bar.telemetry.show_memory", true, "󰘚", "Memória", "Exibe o uso de memória RAM"),
                C.toggle("toggle_telemetry_icons", "bar.telemetry.show_icons", true, "󰀻", "Ícones", "Exibe os símbolos gráficos ao lado dos valores"),
            }),
        }),
        C.section("Formato e alerta", "Formato de memória (porcentagem ou GB) e limiar de aviso visual.", {
            C.chips("chip_mem_format_", "bar.telemetry.memory_format", "percent", {
                { value = "percent", label = "Porcentagem", hint = "42%" },
                { value = "gigabytes", label = "Gigabytes", hint = "6.7 GB" },
            }),
            C.chips("chip_threshold_", "bar.telemetry.alert_threshold", 90, {
                { value = 70, label = "70%", hint = "Sensível" },
                { value = 80, label = "80%", hint = "Moderado" },
                { value = 85, label = "85%", hint = "Padrão" },
                { value = 90, label = "90%", hint = "Crítico" },
            }),
        }),
        C.section("Clique", "Ação executada ao clicar no widget.", {
            C.chips("chip_telemetry_action_", "bar.telemetry.click_action", "popup:toggle:SystemMonitor", {
                { value = "popup:toggle:SystemMonitor", label = "󰍛  Painel do sistema", id = "btn_telemetry_action_panel" },
                { value = "app:system-monitor", label = "  Monitor no terminal", id = "btn_telemetry_action_monitor" },
                { value = "popup:toggle:Settings", label = "󰒓  Configurações", id = "btn_telemetry_action_settings" },
            }),
        }),
        C.section("Comando externo e ações rápidas", "Comando de terminal para o monitor de processos e restauração.", {
            C.row({
                C.text_field("input_telemetry_system_monitor", "services.systemMonitor", "foot -e btop", "󰍛", "Comando do Monitor", "ex.: foot -e btop"),
            }),
            C.grid({
                C.button("btn_telemetry_open_monitor", "󰍛", "Abrir Monitor do Sistema", function()
                    Zenith.action("popup:toggle:SystemMonitor")
                end),
                C.button("btn_telemetry_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.telemetry")
                    Store.reset("services.systemMonitor")
                end),
            }, 2),
        }),
    })
end

return TelemetryPage
