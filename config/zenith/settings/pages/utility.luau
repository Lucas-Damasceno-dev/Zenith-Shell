--!strict
-- Zenith Desktop Shell — Settings: Hub de Utilidades
-- Capturas de tela (grim/slurp/swappy), gravação de vídeo (wf-recorder), OCR, seletor de cor e busca Lens.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function UtilityPage()
    return C.page("settings_page_utility", "Hub de Utilidades", "", {
        C.preview("utility_showcase_banner", "utility"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_utility", "Utility"),
        }),
        C.enable_card("utility", ""),
        C.section("Capturas", "", {
            C.row({
                C.text_field("field_util_screenshots_dir", "overlays.utility.screenshots_dir", "$HOME/Pictures/Screenshots", "󰄀", "Diretório", "$HOME/Pictures/Screenshots"),
            }),
            C.chips("chip_util_format_", "overlays.utility.format", "png", {
                { value = "png", label = "PNG" },
                { value = "jpg", label = "JPEG" },
                { value = "webp", label = "WebP" },
            }),
            C.chips("chip_util_delay_", "overlays.utility.delay_s", 0, {
                { value = 0, label = "0 s" },
                { value = 2, label = "2 s" },
                { value = 5, label = "5 s" },
                { value = 10, label = "10 s" },
            }),
            C.row({
                C.toggle("toggle_util_copy_only", "overlays.utility.copy_only", false, "󰆏", "Só copiar", "Não salva no disco"),
            }),
        }),
        C.section("Gravação", "", {
            C.row({
                C.text_field("field_util_records_dir", "overlays.utility.records_dir", "$HOME/Videos/ScreenRecords", "󰑋", "Diretório", "$HOME/Videos/ScreenRecords"),
            }),
            C.chips("chip_util_video_container_", "overlays.utility.video_container", "mp4", {
                { value = "mp4", label = "MP4" },
                { value = "mkv", label = "MKV" },
                { value = "webm", label = "WebM" },
            }),
            C.chips("chip_util_recorder_fps_", "bar.recorder.fps", 0, {
                { value = 0, label = "Auto" },
                { value = 30, label = "30 FPS" },
                { value = 60, label = "60 FPS" },
            }),
        }),
        C.section("Cores & OCR", "", {
            C.chips("chip_util_color_format_", "overlays.utility.color_format", "hex", {
                { value = "hex", label = "HEX" },
                { value = "rgb", label = "RGB" },
                { value = "hsl", label = "HSL" },
            }),
            C.chips("chip_util_ocr_lang_", "overlays.utility.ocr_lang", "eng+por", {
                { value = "eng+por", label = "PT + EN" },
                { value = "por", label = "PT" },
                { value = "eng", label = "EN" },
                { value = "spa", label = "ES" },
            }),
            C.chips("chip_util_lens_provider_", "overlays.utility.lens_provider", "google", {
                { value = "google", label = "Google Lens" },
                { value = "bing", label = "Bing" },
                { value = "yandex", label = "Yandex" },
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_open_utility_overlay", "󰚩", "Abrir Utilidades", function()
                    Zenith.action("popup:toggle:Utility")
                end),
                C.button("btn_open_recording_hud", "󰑋", "HUD de Gravação", function()
                    Zenith.action("popup:toggle:RecordingHud")
                end),
                C.button("btn_util_screenshot", "󰹑", "Capturar Área", function()
                    Zenith.action("screenshot:area")
                end),
                C.confirm_button("btn_util_reset", "󰦛", "Redefinir", function()
                    Store.batch("Redefinir Utilidades", function()
                        Store.reset("overlays.utility")
                        Store.reset("bar.utility")
                        Store.reset("bar.recorder.fps")
                    end)
                end),
            }, 2),
        }),
    })
end

return UtilityPage
