--!strict
-- Zenith Desktop Shell — Settings: Energia
-- Botão do menu de energia e indicador do perfil (power-profiles-daemon).

local C = Zenith.import("settings/components")

local function PowerPage()
    return C.page("settings_page_power", "Energia", "Botão do menu de energia (bloquear, suspender, reiniciar, desligar com confirmação) e perfil de energia.", {
        C.preview("power_showcase_banner", "power"),
        C.enable_card("power", "Habilita ou oculta o botão de energia."),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({
                C.toggle("toggle_power_show_profile", "bar.power.show_profile", false, "󰾅", "Perfil de Energia"),
            }),
        }),
    })
end

return PowerPage
