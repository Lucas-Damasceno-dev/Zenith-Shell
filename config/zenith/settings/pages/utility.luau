--!strict
-- Zenith Desktop Shell — Settings: Hub de Utilidades
-- Capturas de tela (grim/slurp/swappy), gravação de vídeo (wf-recorder), OCR, seletor de cor e busca Lens.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function UtilityPage()
    return C.page("settings_page_utility", "Hub de Utilidades", "Capturas de tela, gravação de vídeo, cores e reconhecimento de texto.", {
        C.preview("utility_showcase_banner", "utility"),
        C.section("Menu ao clicar", "Prévia do Hub de Utilidades aberto ao clicar no widget.", {
            C.overlay_preview("preview_utility", "Utility"),
        }),
        C.enable_card("utility", "Habilita ou oculta o botão do Hub de Utilidades na barra de status."),
        C.section("Captura de Tela (Screenshots)", "Diretório de destino, formato da imagem, contagem regressiva e modo de cópia.", {
            C.row({
                C.text_field("field_util_screenshots_dir", "overlays.utility.screenshots_dir", "$HOME/Pictures/Screenshots", "󰄀", "Diretório de Capturas", "$HOME/Pictures/Screenshots"),
            }),
            C.chips("chip_util_format_", "overlays.utility.format", "png", {
                { value = "png", label = "PNG", hint = "Sem perdas" },
                { value = "jpg", label = "JPEG", hint = "Compacto" },
                { value = "webp", label = "WebP", hint = "Moderno" },
            }),
            C.chips("chip_util_delay_", "overlays.utility.delay_s", 0, {
                { value = 0, label = "Instantâneo", hint = "0 s" },
                { value = 2, label = "2 segundos", hint = "2 s" },
                { value = 5, label = "5 segundos", hint = "5 s" },
                { value = 10, label = "10 segundos", hint = "10 s" },
            }),
            C.row({
                C.toggle("toggle_util_copy_only", "overlays.utility.copy_only", false, "󰆏", "Copiar para Área de Transferência", "Copia direto para a área de transferência"),
            }),
        }),
        C.section("Gravação de Vídeo", "Diretório, formato do vídeo e taxa de quadros.", {
            C.row({
                C.text_field("field_util_records_dir", "overlays.utility.records_dir", "$HOME/Videos/ScreenRecords", "󰑋", "Diretório de Gravações", "$HOME/Videos/ScreenRecords"),
            }),
            C.chips("chip_util_video_container_", "overlays.utility.video_container", "mp4", {
                { value = "mp4", label = "MP4", hint = "H.264 Universal" },
                { value = "mkv", label = "MKV", hint = "Matroska" },
                { value = "webm", label = "WebM", hint = "VP8/VP9" },
            }),
            C.chips("chip_util_recorder_fps_", "bar.recorder.fps", 0, {
                { value = 0, label = "FPS Padrão", hint = "Automático do sistema" },
                { value = 30, label = "30 FPS", hint = "Econômico" },
                { value = 60, label = "60 FPS", hint = "Fluido" },
            }),
        }),
        C.section("Ferramentas, Cores & OCR", "Formato do conta-gotas, idiomas de OCR e busca visual.", {
            C.chips("chip_util_color_format_", "overlays.utility.color_format", "hex", {
                { value = "hex", label = "HEX (#RRGGBB)" },
                { value = "rgb", label = "RGB (r, g, b)" },
                { value = "hsl", label = "HSL (h, s, l)" },
            }),
            C.chips("chip_util_ocr_lang_", "overlays.utility.ocr_lang", "eng+por", {
                { value = "eng+por", label = "Português + Inglês", hint = "Recomendado" },
                { value = "por", label = "Português", hint = "Só PT" },
                { value = "eng", label = "Inglês", hint = "Só EN" },
                { value = "spa", label = "Espanhol", hint = "Só ES" },
            }),
            C.chips("chip_util_lens_provider_", "overlays.utility.lens_provider", "google", {
                { value = "google", label = "Google Lens" },
                { value = "bing", label = "Bing Visual" },
                { value = "yandex", label = "Yandex Images" },
            }),
        }),
        C.section("Ações Rápidas", "Abre as interfaces integradas do hub de utilidades.", {
            C.grid({
                C.button("btn_open_utility_overlay", "󰚩", "Abrir Hub de Utilidades", function()
                    Zenith.action("popup:toggle:Utility")
                end),
                C.button("btn_open_recording_hud", "󰑋", "Abrir HUD de Gravação", function()
                    Zenith.action("popup:toggle:RecordingHud")
                end),
                C.button("btn_util_screenshot", "󰹑", "Capturar Área", function()
                    Zenith.action("screenshot:area")
                end),
                C.button("btn_util_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("overlays.utility")
                    Store.reset("bar.utility")
                end),
            }, 2),
        }),
    })
end

return UtilityPage
