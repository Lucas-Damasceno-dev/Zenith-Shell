--!strict
-- Zenith Desktop Shell — Settings: Volume
-- Exibição da porcentagem, passo da rolagem, limite de amplificação e ação do clique.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function VolumePage()
    return C.page("settings_page_volume", "Volume", "", {
        C.preview("volume_showcase_banner", "volume"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_audio", "Audio"),
        }),
        C.enable_card("volume", ""),
        C.section("Rótulo", "", {
            C.row({
                C.toggle("toggle_volume_show_percent", "bar.volume.show_percent", true, "󰏰", "Porcentagem", nil),
            }),
        }),
        C.section("Rolagem e limite", "", {
            C.chips("chip_volume_step_", "bar.volume.scroll_step", 5, {
                { value = 1, label = "1%" },
                { value = 2, label = "2%" },
                { value = 5, label = "5%" },
                { value = 10, label = "10%" },
            }),
            C.chips("chip_volume_max_", "bar.volume.max_volume", 100, {
                { value = 100, label = "100%" },
                { value = 150, label = "150%", hint = "amplificado" },
            }),
        }),
        C.section("Clique", "", {
            C.chips("chip_volume_click_", "bar.volume.click_action", "popup:toggle:Audio", {
                { value = "mute", label = "Mudo" },
                { value = "popup:toggle:Audio", label = "Abrir Mixer" },
                { value = "popup:toggle:Settings", label = "Configurações" },
            }),
        }),
        C.section("Ações rápidas", "", {
            C.grid({
                C.button("btn_volume_open_mixer", "󰕾", "Abrir Mixer", function()
                    Zenith.action("popup:toggle:Audio")
                end),
                C.button("btn_volume_toggle_mute", "󰝟", "Alternar Mudo", function()
                    Zenith.action("audio:toggle_mute")
                end),
                C.button("btn_volume_reset", "󰦨", "Redefinir", function()
                    Store.reset("bar.volume")
                end),
            }, 2),
        }),
    })
end

return VolumePage
