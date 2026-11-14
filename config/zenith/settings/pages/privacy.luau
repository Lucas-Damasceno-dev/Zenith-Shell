--!strict
-- Zenith Desktop Shell — Settings: Indicador de Privacidade
-- Indicador em tempo real de microfone, câmera e gravação de tela ativos no Wayland (paridade Quickshell BarPrivacy).

local C = Zenith.import("settings/components")

local function PrivacyPage()
    return C.page("settings_page_privacy", "Privacidade", "Indicador em tempo real de microfone, câmera e gravação de tela ativos no Wayland.", {
        C.preview("privacy_showcase_banner", "privacy"),
        C.section("Menu ao clicar", "Prévia do mixer e entradas de áudio abertas ao clicar no widget.", {
            C.overlay_preview("preview_audio_privacy", "Audio"),
        }),
        C.enable_card("privacy", "Habilita ou oculta o indicador de privacidade na barra."),
        C.section("Exibição na Barra", "Visibilidade do indicador durante a sessão.", {
            C.row({
                C.toggle("toggle_privacy_always_show", "bar.privacy.always_show", false, "󰍬", "Exibir Sempre", "Mantém o ícone visível na barra mesmo com microfone e câmera inativos"),
            }),
        }),
        C.section("Dispositivos e Entradas", "Acesso rápido ao mixer de áudio e dispositivos de entrada.", {
            C.row({
                C.button("btn_privacy_audio", "󰍬", "Abrir Mixer de Áudio e Entradas", function()
                    Zenith.action("popup:toggle:Audio")
                end),
            }),
        }),
    })
end

return PrivacyPage
