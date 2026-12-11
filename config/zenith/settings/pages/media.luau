--!strict
-- Zenith Desktop Shell — Settings: Mídia
-- Player MPRIS ativo: texto exibido, ação do clique e ocultação sem reprodução.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function MediaPage()
    return C.page("settings_page_media", "Mídia", "", {
        C.preview("media_showcase_banner", "media"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_media", "Media"),
        }),
        C.enable_card("media", ""),
        C.section("Rótulo", "", {
            C.row({
                C.toggle("toggle_media_show_artist", "bar.media.show_artist", true, "󰠃", "Artista", nil),
                C.toggle("toggle_media_hide_idle", "bar.media.hide_when_idle", true, "󰝛", "Ocultar parado", nil),
            }),
            C.chips("chip_media_chars_", "bar.media.max_chars", 32, {
                { value = 20, label = "Máx. 20" },
                { value = 32, label = "Máx. 32" },
                { value = 48, label = "Máx. 48" },
            }),
        }),
        C.section("Player", "", {
            C.row({
                C.text_field("field_media_player_command", "overlays.media.player_command", "spotify", "󰝚", "Player", "spotify"),
            }),
            C.chips("chip_media_player_", "overlays.media.player_command", "spotify", {
                { value = "spotify", label = "Spotify" },
                { value = "mpv", label = "MPV" },
                { value = "vlc", label = "VLC" },
                { value = "rhythmbox", label = "Rhythmbox" },
            }),
        }),
        C.section("Clique", "", {
            C.chips("chip_media_click_", "bar.media.click_action", "toggle", {
                { value = "toggle", label = "Tocar/Pausar" },
                { value = "popup", label = "Abrir Controles" },
            }),
        }),
        C.section("Rolagem e Botão Direito", "", {
            C.chips("chip_media_scroll_", "bar.media.scroll_action", "track", {
                { value = "track", label = "Trocar Faixa" },
                { value = "volume", label = "Volume" },
            }),
            C.chips("chip_media_right_click_", "bar.media.right_click_action", "popup", {
                { value = "popup", label = "Abrir Painel" },
                { value = "focus", label = "Focar Player" },
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_media_play_pause", "󰐎", "Play / Pausar", function()
                    Zenith.action("media:play_pause")
                end),
                C.confirm_button("btn_media_reset", "󰦛", "Redefinir", function()
                    Store.batch("Redefinir Mídia", function()
                        Store.reset("bar.media")
                        Store.reset("overlays.media")
                    end)
                end),
            }, 2),
        }),
    })
end

return MediaPage
