--!strict
-- Zenith Desktop Shell — Settings: Mídia
-- Player MPRIS ativo: texto exibido, ação do clique e ocultação sem reprodução.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function MediaPage()
    return C.page("settings_page_media", "Mídia", "Controles do reprodutor ativo. Rolar sobre o widget troca de faixa.", {
        C.preview("media_showcase_banner", "media"),
        C.section("Menu ao clicar", "Prévia dos controles de mídia abertos ao clicar no widget.", {
            C.overlay_preview("preview_media", "Media"),
        }),
        C.enable_card("media", "Habilita ou oculta o widget de mídia sem perder suas preferências."),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({
                C.toggle("toggle_media_show_artist", "bar.media.show_artist", true, "󰠃", "Mostrar Artista", "Exibe o nome do artista junto ao título"),
                C.toggle("toggle_media_hide_idle", "bar.media.hide_when_idle", true, "󰝛", "Ocultar sem Reprodutor", "Oculta o widget quando nada estiver tocando"),
            }),
            C.chips("chip_media_chars_", "bar.media.max_chars", 32, {
                { value = 20, label = "20 caracteres", hint = "curto" },
                { value = 32, label = "32 caracteres", hint = "padrão" },
                { value = 48, label = "48 caracteres", hint = "longo" },
            }),
        }),
        C.section("Ação do Clique", "Comportamento do clique principal sobre o widget.", {
            C.chips("chip_media_click_", "bar.media.click_action", "toggle", {
                { value = "toggle", label = "Tocar/Pausar", hint = "padrão" },
                { value = "popup", label = "Abrir Controles", hint = "janela de mídia" },
            }),
        }),
        C.section("Rolagem e Botão Direito", "Comportamento da roda do mouse e do botão secundário.", {
            C.chips("chip_media_scroll_", "bar.media.scroll_action", "track", {
                { value = "track", label = "Trocar Faixa", hint = "anterior / próxima" },
                { value = "volume", label = "Ajustar Volume", hint = "volume +/-" },
            }),
            C.chips("chip_media_right_click_", "bar.media.right_click_action", "popup", {
                { value = "popup", label = "Abrir Painel", hint = "janela de mídia" },
                { value = "focus", label = "Focar Janela", hint = "foca player ativo" },
            }),
        }),
        C.section("Ações Rápidas", "Controle de mídia em tempo real e redefinição de preferências.", {
            C.grid({
                C.button("btn_media_open_popup", "󰝚", "Abrir Painel de Mídia", function()
                    Zenith.action("popup:toggle:Media")
                end, true),
                C.button("btn_media_play_pause", "󰐎", "Alternar Play/Pausa", function()
                    Zenith.action("media:play_pause")
                end),
                C.confirm_button("btn_media_reset", "󰦛", "Redefinir Opções", function()
                    Store.reset("bar.media")
                end),
            }, 2),
        }),
    })
end

return MediaPage
