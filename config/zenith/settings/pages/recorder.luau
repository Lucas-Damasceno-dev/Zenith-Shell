--!strict
-- Zenith Desktop Shell — Settings: Gravação de Tela
-- Indicador do wf-recorder; atalho SUPER+R alterna a gravação.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function RecorderPage()
    return C.page("settings_page_recorder", "Gravação", "", {
        C.preview("recorder_showcase_banner", "recorder"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_recording_hud", "RecordingHud"),
        }),
        C.enable_card("recorder", ""),
        C.section("Rótulo", "", {
            C.row({
                C.toggle("toggle_recorder_hide_idle", "bar.recorder.hide_when_idle", true, "󰑋", "Ocultar parado", nil),
                C.toggle("toggle_recorder_show_label", "bar.recorder.show_label", false, "󰑊", "Mostrar REC", nil),
            }),
        }),
        C.section("Captura", "", {
            C.row({
                C.toggle("toggle_recorder_audio", "bar.recorder.audio", false, "󰍬", "Gravar áudio", nil),
            }),
            C.chips("chip_recorder_mode_", "bar.recorder.mode", "fullscreen", {
                { value = "fullscreen", label = "Tela inteira" },
                { value = "region", label = "Região" },
            }),
            C.chips("chip_recorder_fps_", "bar.recorder.fps", 0, {
                { value = 0, label = "Auto" },
                { value = 30, label = "30 FPS" },
                { value = 60, label = "60 FPS" },
            }),
            C.row({
                C.text_field("input_recorder_dir", "bar.recorder.dir", "/tmp", "󰉋", "Diretório", "/tmp ou ~/Videos"),
            }),
        }),
        C.section("Ações rápidas", "", {
            C.grid({
                C.button("btn_recorder_toggle", "󰑋", "Gravar / Parar", function()
                    Zenith.action("record:toggle")
                end),
                C.button("btn_recorder_open_hud", "󰹑", "Abrir HUD", function()
                    Zenith.action("popup:toggle:RecordingHud")
                end),
                C.button("btn_recorder_reset", "󰦨", "Redefinir", function()
                    Store.reset("bar.recorder")
                end),
            }, 2),
        }),
    })
end

return RecorderPage
