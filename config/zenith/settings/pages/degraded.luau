--!strict
-- Zenith Desktop Shell — Settings: Estado do Sistema & Alertas
-- Alerta visual na barra quando houver serviços com falha ou avisos no log (paridade Quickshell BarDegradedStatus).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function DegradedPage()
    return C.page("settings_page_degraded", "Estado do Sistema", "Alerta de serviços com falha.", {
        C.preview("degraded_showcase_banner", "degraded"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_errorlog", "ErrorLog"),
        }),
        C.enable_card("degraded", ""),
        C.section("Visibilidade", "", {
            C.row({
                C.toggle("toggle_degraded_always_show", "bar.degraded.always_show", false, "󰀦", "Exibir sempre", "Mostra mesmo sem falhas"),
                C.toggle("toggle_degraded_force", "system.degraded", false, "󰅚", "Simular falha", nil),
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_degraded_open_errorlog", "󰀦", "Log de Erros", function()
                    Zenith.action("popup:toggle:ErrorLog")
                end, true),
                C.button("btn_degraded_open_sysmon", "󰍛", "Abrir Monitor do Sistema", function()
                    Zenith.action("popup:toggle:SystemMonitor")
                end),
                C.button("btn_degraded_check_failed", "󰑐", "Verificar Falhas", function()
                    Store.set("ephemeral:system.last_failed_check", 0)
                end),
                C.confirm_button("btn_degraded_reset", "󰦛", "Redefinir", function()
                    Store.batch("Redefinir Estado do Sistema", function()
                        Store.reset("bar.degraded")
                        Store.reset("system.degraded")
                    end)
                end),
            }, 2),
        }),
    })
end

return DegradedPage
