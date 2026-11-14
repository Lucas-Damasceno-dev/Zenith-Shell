--!strict
-- Zenith Desktop Shell — Settings: Estado do Sistema & Alertas
-- Alerta visual na barra quando houver serviços com falha ou avisos no log (paridade Quickshell BarDegradedStatus).

local C = Zenith.import("settings/components")

local function DegradedPage()
    return C.page("settings_page_degraded", "Estado do Sistema & Alertas", "Monitoramento de integridade: alerta visual na barra em caso de unidades com falha no systemd ou erros críticos.", {
        C.preview("degraded_showcase_banner", "degraded"),
        C.section("Menu ao clicar", "Prévia do log de erros do sistema aberto ao clicar no widget.", {
            C.overlay_preview("preview_errorlog", "ErrorLog"),
        }),
        C.enable_card("degraded", "Habilita ou oculta o alerta visual de falhas na barra de status."),
        C.section("Visibilidade e Simulação", "Configuração de exibição e testes do alerta.", {
            C.row({
                C.toggle("toggle_degraded_always_show", "bar.degraded.always_show", false, "󰀦", "Exibir Sempre", "Mantém o ícone visível na barra mesmo quando o sistema estiver 100% íntegro"),
                C.toggle("toggle_degraded_force", "system.degraded", false, "󰅚", "Forçar Estado Degradado", "Simula o estado de alerta na barra para testes visuais"),
            }),
        }),
        C.section("Diagnóstico e Logs", "Acesso aos logs do journalctl e telemetria de hardware.", {
            C.row({
                C.button("btn_degraded_open_errorlog", "󰀦", "Abrir Log de Erros (journalctl)", function()
                    Zenith.action("popup:toggle:ErrorLog")
                end),
                C.button("btn_degraded_open_sysmon", "󰍛", "Abrir Monitor do Sistema", function()
                    Zenith.action("popup:toggle:SystemMonitor")
                end),
            }),
        }),
    })
end

return DegradedPage
