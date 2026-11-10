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
        C.section("Estilo do Ícone", "Visual do botão na barra de status.", {
            C.chips("chip_caffeine_icon_", "bar.caffeine.icon_style", "cup", {
                { value = "cup", label = "Xícara 󰅶", hint = "Padrão" },
                { value = "eye", label = "Olho 󰈈", hint = "Vigilante" },
                { value = "moon", label = "Lua 󰖨", hint = "Noturno" },
            }),
        }),
        C.section("Temporizador Automático", "Tempo até a inibição de ociosidade desligar automaticamente.", {
            C.chips("chip_caffeine_duration_", "bar.caffeine.duration_min", 0, {
                { value = 0, label = "Infinito", hint = "Sem limite" },
                { value = 15, label = "15 min", hint = "Rápido" },
                { value = 30, label = "30 min", hint = "Padrão" },
                { value = 60, label = "1 hora", hint = "Longo" },
                { value = 120, label = "2 horas", hint = "Extenso" },
            }),
        }),
        C.section("Notificações", "Avisos e alertas ao atingir o limite.", {
            C.row({
                C.toggle("toggle_caffeine_notify", "bar.caffeine.notify", false, "󰂚", "Notificar ao Expirar", "Envia notificação na tela quando o temporizador desligar a cafeína"),
            }),
        }),
    })
end

return CaffeinePage
