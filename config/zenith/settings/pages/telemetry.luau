--!strict
-- Zenith Desktop Shell — Configurações: Telemetria
-- CPU/RAM no widget bar/telemetry: o que mostrar, formato da memória, limiar de alerta e clique.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function TelemetryPage()
    return C.page("page_telemetry_settings", "Telemetria", "", {
        C.preview("telemetry_showcase_banner", "telemetry"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_system_monitor", "SystemMonitor"),
        }),
        C.enable_card("telemetry", ""),
        C.section("Métricas", "", {
            C.chips("chip_telemetry_style_", "bar.telemetry.style.mode", "gauges", {
                { value = "gauges", label = "Anéis", hint = "Circular SVG" },
                { value = "text", label = "Texto", hint = "Ícone + %" },
            }),
            C.row({
                C.toggle("toggle_telemetry_cpu", "bar.telemetry.show_cpu", true, "󰍛", "CPU", nil),
                C.toggle("toggle_telemetry_memory", "bar.telemetry.show_memory", true, "󰘚", "Memória", nil),
                C.toggle("toggle_telemetry_icons", "bar.telemetry.show_icons", true, "󰀻", "Ícones", nil),
            }),
        }),
        C.section("Memória e alerta", "", {
            C.chips("chip_mem_format_", "bar.telemetry.memory_format", "percent", {
                { value = "percent", label = "Porcentagem", hint = "42%" },
                { value = "gigabytes", label = "Gigabytes", hint = "6.7 GB" },
            }),
            C.chips("chip_threshold_", "bar.telemetry.alert_threshold", 90, {
                { value = 70, label = "70%" },
                { value = 80, label = "80%" },
                { value = 85, label = "85%" },
                { value = 90, label = "90%" },
            }),
        }),
        C.section("Clique", "", {
            C.chips("chip_telemetry_action_", "bar.telemetry.click_action", "popup:toggle:SystemMonitor", {
                { value = "popup:toggle:SystemMonitor", label = "󰍛  Painel do sistema", id = "btn_telemetry_action_panel" },
                { value = "app:system-monitor", label = "  Monitor no terminal", id = "btn_telemetry_action_monitor" },
                { value = "popup:toggle:Settings", label = "󰒓  Configurações", id = "btn_telemetry_action_settings" },
            }),
        }),
        C.section("Terminal & Ações", "", {
            C.row({
                C.text_field("input_telemetry_system_monitor", "services.systemMonitor", "foot -e btop", "󰍛", "Comando do monitor", "foot -e btop"),
            }),
            C.row({
                C.confirm_button("btn_telemetry_reset", "󰦛", "Redefinir", function()
                    Store.batch("Redefinir Telemetria", function()
                        Store.reset("bar.telemetry")
                        Store.reset("services.systemMonitor")
                    end)
                end),
            }),
        }),
    })
end

return TelemetryPage
