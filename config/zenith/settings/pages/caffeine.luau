--!strict
-- Zenith Desktop Shell — Settings: Cafeína (inibidor de ociosidade)

local C = Zenith.import("settings/components")

local function CaffeinePage()
    return C.page("settings_page_caffeine", "Cafeína", "Impede que a tela apague ou bloqueie por inatividade (zwp_idle_inhibit_manager_v1) enquanto ligado.", {
        C.preview("caffeine_showcase_banner", "caffeine"),
        C.enable_card("caffeine", "Habilita ou oculta o botão de cafeína."),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({
                C.toggle("toggle_caffeine_show_label", "bar.caffeine.show_label", false, "󰅶", "Rótulo de Estado", "Exibe Ativo ou Off ao lado do ícone"),
            }),
        }),
    })
end

return CaffeinePage
