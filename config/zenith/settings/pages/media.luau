--!strict
-- Zenith Desktop Shell — Settings: Mídia
-- Player MPRIS ativo: texto exibido, ação do clique e ocultação sem reprodução.

local C = Zenith.import("settings/components")

local function MediaPage()
    return C.page("settings_page_media", "Mídia", "Faixa do player MPRIS2 ativo (Spotify, navegador, mpv...). Rolar sobre o widget troca de faixa.", {
        C.preview("media_showcase_banner", "media"),
        C.section("Menu ao clicar", "Prévia dos controles de mídia abertos ao clicar no widget.", {
            C.overlay_preview("preview_media", "Media"),
        }),
        C.enable_card("media", "Habilita ou oculta o widget de mídia sem perder suas preferências."),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({
                C.toggle("toggle_media_show_artist", "bar.media.show_artist", true, "󰠃", "Mostrar Artista"),
                C.toggle("toggle_media_hide_idle", "bar.media.hide_when_idle", true, "󰝛", "Ocultar sem Player"),
            }),
            C.chips("chip_media_chars_", "bar.media.max_chars", 32, {
                { value = 20, label = "20", hint = "curto" },
                { value = 32, label = "32", hint = "padrão" },
                { value = 48, label = "48", hint = "longo" },
            }),
        }),
        C.section("Ação do Clique", "O clique do meio sempre abre os controles completos.", {
            C.chips("chip_media_click_", "bar.media.click_action", "toggle", {
                { value = "toggle", label = "Play/Pause", hint = "padrão" },
                { value = "popup", label = "Abrir Controles", hint = "overlay Media" },
            }),
        }),
    })
end

return MediaPage
