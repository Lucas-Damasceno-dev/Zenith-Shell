--!strict
-- Zenith Desktop Shell — Settings: Gravação de Tela
-- Indicador do wf-recorder; atalho SUPER+R alterna a gravação.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function RecorderPage()
    return C.page("settings_page_recorder", "Gravação", "Indicador de gravação de tela. Clique no widget para interromper.", {
        C.preview("recorder_showcase_banner", "recorder"),
        C.section("Menu ao clicar", "Prévia da barra flutuante de controle de gravação.", {
            C.overlay_preview("preview_recording_hud", "RecordingHud"),
        }),
        C.enable_card("recorder", "Habilita ou oculta o indicador de gravação."),
        C.section("Exibição", "Quando o indicador aparece e o que é mostrado.", {
            C.row({
                C.toggle("toggle_recorder_hide_idle", "bar.recorder.hide_when_idle", true, "󰑋", "Ocultar Parado", "Oculta o widget quando não houver gravação ativa"),
                C.toggle("toggle_recorder_show_label", "bar.recorder.show_label", false, "󰑊", "Rótulo REC", "Exibe REC durante a gravação"),
            }),
        }),
        C.section("Opções de Captura", "Modo de área, taxa de quadros, inclusão de áudio e diretório de destino.", {
            C.row({
                C.toggle("toggle_recorder_audio", "bar.recorder.audio", false, "󰍬", "Gravar Áudio", "Captura áudio do microfone na gravação"),
            }),
            C.chips("chip_recorder_mode_", "bar.recorder.mode", "fullscreen", {
                { value = "fullscreen", label = "Tela Inteira", hint = "Monitor completo" },
                { value = "region", label = "Região", hint = "Seleção interativa de área" },
            }),
            C.chips("chip_recorder_fps_", "bar.recorder.fps", 0, {
                { value = 0, label = "FPS Padrão", hint = "Automático do sistema" },
                { value = 30, label = "30 FPS", hint = "Econômico e mais leve" },
                { value = 60, label = "60 FPS", hint = "Fluidez máxima" },
            }),
            C.row({
                C.text_field("input_recorder_dir", "bar.recorder.dir", "/tmp", "󰉋", "Diretório de Gravação", "ex.: /tmp ou ~/Videos"),
            }),
        }),
        C.section("Ações rápidas", "Controle imediato da captura e redefinição das preferências.", {
            C.grid({
                C.button("btn_recorder_toggle", "󰑋", "Alternar Gravação", function()
                    Zenith.action("record:toggle")
                end),
                C.button("btn_recorder_open_hud", "󰹑", "Abrir Pílula HUD", function()
                    Zenith.action("popup:toggle:RecordingHud")
                end),
                C.button("btn_recorder_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.recorder")
                end),
            }, 2),
        }),
    })
end

return RecorderPage
