--!strict
-- Zenith Desktop Shell — Settings: Energia
-- Botão do menu de energia, ações visíveis, timeout de confirmação e perfil de energia.

local C = Zenith.import("settings/components")
local Store = Zenith.import("core/store")

local function PowerPage()
    local timeout = tonumber(Store.get("overlays.power.confirm_timeout_s", 5)) or 5
    return C.page("settings_page_power", "Energia", "Botão do menu de energia (bloquear, suspender, encerrar sessão, reiniciar, desligar com confirmação) e perfil de energia.", {
        C.preview("power_showcase_banner", "power"),
        C.section("Menu ao clicar", "Prévia do menu de energia aberto ao clicar no botão.", {
            C.overlay_preview("preview_power", "Power"),
        }),
        C.enable_card("power", "Habilita ou oculta o botão de energia."),
        C.section("Exibição na barra", "Conteúdo mostrado no widget da barra.", {
            C.row({
                C.toggle("toggle_power_show_profile", "bar.power.show_profile", false, "󰾅", "Perfil de energia", "Mostra o perfil ativo do power-profiles-daemon na barra"),
            }),
        }),
        C.section("Ações do menu", "Ações visíveis no menu aberto ao clicar no botão de energia.", {
            C.row({
                C.toggle("toggle_power_show_lock", "overlays.power.show_lock", true, "󰌾", "Bloquear", "Botão para bloquear a sessão"),
                C.toggle("toggle_power_show_suspend", "overlays.power.show_suspend", true, "󰤄", "Suspender", "Suspender o sistema para RAM"),
            }),
            C.row({
                C.toggle("toggle_power_show_logout", "overlays.power.show_logout", true, "󰍃", "Encerrar sessão", "Logout do Hyprland via hyprctl dispatch 'hl.dsp.exit()'"),
                C.toggle("toggle_power_show_reboot", "overlays.power.show_reboot", true, "󰜉", "Reiniciar", "Reinicialização do sistema"),
            }),
            C.row({
                C.toggle("toggle_power_show_poweroff", "overlays.power.show_poweroff", true, "󰐥", "Desligar", "Desligamento do sistema"),
            }),
        }),
        C.section("Confirmação e segurança", "Opções gerais como comando de bloqueio e perfis de energia são configuradas em Overlays & Notificações.", {
            C.stepper("stepper_power_confirm_timeout", "Tempo de confirmação (s)", "󱎫", timeout, 3, 15, 1, { 3, 5, 10, 15 }, function(v: number)
                Store.set("overlays.power.confirm_timeout_s", v)
            end),
        }),
    })
end

return PowerPage
