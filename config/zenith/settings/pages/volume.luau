--!strict
-- Zenith Desktop Shell — Settings: Volume
-- Exibição da porcentagem, passo da rolagem, limite de amplificação e ação do clique.

local C = Zenith.import("settings/components")

local function VolumePage()
    return C.page("settings_page_volume", "Volume", "Volume da saída padrão (PipeWire): role para ajustar, clique do meio para mudo.", {
        C.preview("volume_showcase_banner", "volume"),
        C.section("Menu ao clicar", "Prévia do mixer de áudio aberto ao clicar no widget.", {
            C.overlay_preview("preview_audio", "Audio"),
        }),
        C.enable_card("volume", "Habilita ou oculta o widget de volume sem perder suas preferências."),
        C.section("Exibição", "Porcentagem ao lado do ícone de nível.", {
            C.row({
                C.toggle("toggle_volume_show_percent", "bar.volume.show_percent", true, "󰏰", "Mostrar Porcentagem", "Exibe o valor numérico do volume"),
            }),
        }),
        C.section("Passo da Rolagem", "Quanto o volume muda a cada passo da roda do mouse sobre o widget.", {
            C.chips("chip_volume_step_", "bar.volume.scroll_step", 5, {
                { value = 1, label = "1%", hint = "preciso" },
                { value = 2, label = "2%", hint = "suave" },
                { value = 5, label = "5%", hint = "padrão" },
                { value = 10, label = "10%", hint = "rápido" },
            }),
        }),
        C.section("Volume Máximo pela Rolagem", "Acima de 100% o PipeWire amplifica o sinal (pode distorcer).", {
            C.chips("chip_volume_max_", "bar.volume.max_volume", 100, {
                { value = 100, label = "100%", hint = "seguro" },
                { value = 150, label = "150%", hint = "amplificado" },
            }),
        }),
        C.section("Ação do Clique", "Comportamento do botão esquerdo sobre o widget.", {
            C.chips("chip_volume_click_", "bar.volume.click_action", "mute", {
                { value = "mute", label = "Alternar Mudo", hint = "padrão" },
                { value = "popup:toggle:Audio", label = "Abrir Mixer", hint = "painel de áudio" },
                { value = "popup:toggle:Settings", label = "Abrir Configurações", hint = "menu" },
            }),
        }),
    })
end

return VolumePage
