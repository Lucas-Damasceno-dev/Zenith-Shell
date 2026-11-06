--!strict
-- Zenith Desktop Shell — Settings: Cafeína (inibidor de ociosidade)

local C = Zenith.import("settings/components")

local function CaffeinePage()
    return C.page("settings_page_caffeine", "Cafeína", "Impede que a tela apague ou bloqueie por inatividade (zwp_idle_inhibit_manager_v1) enquanto ligado.", {
        C.preview("caffeine_showcase_banner", "caffeine"),
        C.enable_card("caffeine", "Habilita ou oculta o botão de cafeína."),
    })
end

return CaffeinePage
