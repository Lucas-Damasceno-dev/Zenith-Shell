--!strict
-- Zenith Desktop Shell — Settings: Indicador de Privacidade
-- Indicador em tempo real de microfone, câmera e gravação de tela ativos no Wayland (paridade Quickshell BarPrivacy).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function PrivacyPage()
    return C.page("settings_page_privacy", "Privacidade", "Indicador em tempo real de microfone, câmera e captura de tela.", {
        C.preview("privacy_showcase_banner", "privacy"),
        C.section("Menu ao clicar", "Prévia do mixer e entradas de áudio abertas ao clicar no widget.", {
            C.overlay_preview("preview_audio_privacy", "Audio"),
        }),
        C.enable_card("privacy", "Habilita ou oculta o indicador de privacidade na barra."),
        C.section("Exibição e dispositivos", "Visibilidade do indicador na barra e atalho para mixer de entradas.", {
            C.row({
                C.toggle("toggle_privacy_always_show", "bar.privacy.always_show", false, "󰍬", "Exibir Sempre", "Mantém o ícone visível mesmo sem gravações ativas"),
            }),
            C.row({
                C.button("btn_privacy_audio", "󰍬", "Abrir Mixer de Áudio e Entradas", function()
                    Zenith.action("popup:toggle:Audio")
                end),
            }),
        }),
        C.section("Ações rápidas", "Acesso aos menus de controle e redefinição.", {
            C.grid({
                C.button("btn_privacy_recording_hud", "󰑋", "HUD de Gravação", function()
                    Zenith.action("popup:toggle:RecordingHud")
                end),
                C.button("btn_privacy_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.privacy")
                end),
            }, 2),
        }),
    })
end

return PrivacyPage
