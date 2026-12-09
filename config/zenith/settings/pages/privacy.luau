--!strict
-- Zenith Desktop Shell — Settings: Indicador de Privacidade
-- Indicador em tempo real de microfone, câmera e gravação de tela ativos no Wayland (paridade Quickshell BarPrivacy).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function PrivacyPage()
    return C.page("settings_page_privacy", "Privacidade", "Monitora microfone, câmera e captura.", {
        C.preview("privacy_showcase_banner", "privacy"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_audio_privacy", "Audio"),
        }),
        C.enable_card("privacy", ""),
        C.section("Visibilidade", "", {
            C.row({
                C.toggle("toggle_privacy_always_show", "bar.privacy.always_show", false, "󰍬", "Exibir sempre", "Mostra mesmo sem capturas"),
            }),
            C.row({
                C.button("btn_privacy_audio", "󰍬", "Mixer de Áudio", function()
                    Zenith.action("popup:toggle:Audio")
                end),
            }),
        }),
        C.section("Ações rápidas", "", {
            C.grid({
                C.button("btn_privacy_recording_hud", "󰑋", "HUD de Gravação", function()
                    Zenith.action("popup:toggle:RecordingHud")
                end),
                C.confirm_button("btn_privacy_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.privacy")
                end),
            }, 2),
        }),
    })
end

return PrivacyPage
