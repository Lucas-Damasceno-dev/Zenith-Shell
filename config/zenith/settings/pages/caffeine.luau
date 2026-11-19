--!strict
-- Zenith Desktop Shell — Settings: Cafeína
-- Inibidor de ociosidade: temporizador de desligamento automático, notificações e estilo do ícone.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function CaffeinePage()
    return C.page("settings_page_caffeine", "Cafeína", "Impede o desligamento da tela e o bloqueio automático por ociosidade.", {
        C.preview("caffeine_showcase_banner", "caffeine"),
        C.enable_card("caffeine", "Habilita ou oculta o atalho de inibição de ociosidade sem perder suas preferências."),
        C.section("Aparência e Notificação", "Estilo visual do ícone e avisos de expiração do tempo.", {
            C.row({
                C.toggle("toggle_caffeine_show_label", "bar.caffeine.show_label", false, "󰅶", "Rótulo de Texto", "Exibe a palavra Cafeína ao lado do ícone"),
                C.toggle("toggle_caffeine_notify", "bar.caffeine.notify", false, "󰂚", "Notificar ao Expirar", "Envia uma notificação quando o tempo acabar"),
            }),
            C.chips("chip_caffeine_icon_", "bar.caffeine.icon_style", "cup", {
                { value = "cup", label = "Xícara", hint = "󰅶 / 󰾪" },
                { value = "eye", label = "Olho", hint = "󰈈 / 󰈉" },
                { value = "moon", label = "Sol/Lua", hint = "󰖨 / 󰖔" },
            }),
        }),
        C.section("Duração da Inibição", "Tempo até a inibição ser desligada automaticamente (0 = infinito).", {
            C.chips("chip_caffeine_duration_", "bar.caffeine.duration_min", 0, {
                { value = 0, label = "Infinito", hint = "até desligar" },
                { value = 15, label = "15 min", hint = "rápido" },
                { value = 30, label = "30 min", hint = "médio" },
                { value = 60, label = "1 hora", hint = "longo" },
                { value = 120, label = "2 horas", hint = "estendido" },
            }),
        }),
        C.section("Ações Rápidas", "Controle manual da inibição de ociosidade e restauração de ajustes.", {
            C.grid({
                C.button("btn_caffeine_toggle", "󰅶", "Alternar Inibição", function()
                    Zenith.action("idle:toggle_inhibit:caffeine")
                end, true),
                C.confirm_button("btn_caffeine_reset", "󰦛", "Redefinir Opções", function()
                    Store.reset("bar.caffeine")
                end),
            }, 2),
        }),
    })
end

return CaffeinePage
