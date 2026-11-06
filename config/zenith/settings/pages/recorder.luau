--!strict
-- Zenith Desktop Shell — Settings: Gravação de Tela
-- Indicador do wf-recorder; atalho SUPER+R alterna a gravação.

local C = Zenith.import("settings/components")

local function RecorderPage()
    return C.page("settings_page_recorder", "Gravação", "Indicador de gravação (wf-recorder). Por padrão só aparece enquanto grava; clique para parar.", {
        C.preview("recorder_showcase_banner", "recorder"),
        C.enable_card("recorder", "Habilita ou oculta o indicador de gravação."),
        C.section("Exibição", "Quando o indicador aparece.", {
            C.row({ C.toggle("toggle_recorder_hide_idle", "bar.recorder.hide_when_idle", true, "󰑋", "Ocultar Parado") }),
        }),
    })
end

return RecorderPage
