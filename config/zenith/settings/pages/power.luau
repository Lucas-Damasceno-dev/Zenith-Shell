--!strict
-- Zenith Desktop Shell — Settings: Menu de Energia
-- Botões visíveis (bloqueio, suspensão, logout, reboot, desligamento) e tempo de confirmação.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function PowerPage()
    local timeout_s = math.max(3, math.min(15, tonumber(Store.get("overlays.power.confirm_timeout_s", 5)) or 5))

    return C.page("settings_page_power", "Menu de energia", "Ações do sistema no menu de energia e exibição do perfil ativo na barra.", {
        C.preview("power_showcase_banner", "power"),
        C.section("Menu ao clicar", "Prévia do menu de energia aberto ao clicar no widget.", {
            C.overlay_preview("preview_power", "Power"),
        }),
        C.enable_card("power", "Habilita ou oculta o botão de energia na barra."),
        C.section("Exibição na barra", "Informações visíveis diretamente na barra de status.", {
            C.row({
                C.toggle("toggle_power_show_profile", "bar.power.show_profile", false, "󰓅", "Perfil de energia", "Exibe o perfil ativo (performance, balanced, quiet)"),
            }),
        }),
        C.section("Ações do menu", "Ações disponíveis no menu de energia e contagem regressiva de confirmação.", {
            C.row({
                C.toggle("toggle_power_show_lock", "overlays.power.show_lock", true, "󰌾", "Bloquear tela", "Exibe o botão de bloqueio"),
                C.toggle("toggle_power_show_suspend", "overlays.power.show_suspend", true, "󰒲", "Suspender", "Exibe o botão de suspensão"),
            }),
            C.row({
                C.toggle("toggle_power_show_logout", "overlays.power.show_logout", true, "󰗽", "Encerrar sessão", "Exibe o botão de logout"),
                C.toggle("toggle_power_show_reboot", "overlays.power.show_reboot", true, "󰜉", "Reiniciar", "Exibe o botão de reinicialização"),
            }),
            C.row({
                C.toggle("toggle_power_show_poweroff", "overlays.power.show_poweroff", true, "󰐥", "Desligar", "Exibe o botão de desligamento"),
            }),
            C.stepper("stepper_power_confirm_timeout", "Tempo de confirmação", "󱑂", timeout_s, 3, 15, 1, { 3, 5, 10 }, function(v)
                Store.set("overlays.power.confirm_timeout_s", v)
            end, function(v)
                return string.format("%d s", v)
            end),
        }),
        C.section("Ações rápidas", "Acesso direto ao menu e restauração das configurações padrão.", {
            C.grid({
                C.button("btn_power_open_menu", "󰐥", "Abrir menu de energia", function()
                    Zenith.action("popup:toggle:Power")
                end),
                C.button("btn_power_reset_options", "󰦨", "Redefinir opções", function()
                    Store.reset("bar.power")
                    Store.reset("overlays.power")
                end),
            }, 2),
        }),
    })
end

return PowerPage
