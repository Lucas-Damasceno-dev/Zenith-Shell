--!strict
-- Zenith Desktop Shell — Settings: Brilho
-- Porcentagem, passo da rolagem do backlight, piso de segurança e indicador na tela.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function BrightnessPage()
    local min_brightness = tonumber(Store.get("bar.brightness.min_brightness", 5)) or 5
    return C.page("settings_page_brightness", "Brilho", "", {
        C.preview("brightness_showcase_banner", "brightness"),
        C.enable_card("brightness", ""),
        C.section("Rolagem e texto", "", {
            C.row({
                C.toggle("toggle_brightness_show_percent", "bar.brightness.show_percent", true, "󰏰", "Porcentagem", nil),
            }),
            C.chips("chip_brightness_step_", "bar.brightness.scroll_step", 5, {
                { value = 1, label = "1%" },
                { value = 2, label = "2%" },
                { value = 5, label = "5%" },
                { value = 10, label = "10%" },
            }),
        }),
        C.section("Piso de segurança", "Limita a rolagem para não zerar a tela.", {
            C.stepper("stepper_brightness_min", "Brilho mínimo", "󰃞", min_brightness, 0, 30, 1, { 0, 5, 10, 15 }, function(v: number)
                Store.set("bar.brightness.min_brightness", v)
            end, function(v: number)
                return tostring(v) .. "%"
            end),
        }),
        C.section("Indicador na tela", "", {
            C.overlay_preview("preview_overlay_osd", "OSD"),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_brightness_test_osd", "󰃠", "Testar OSD", function()
                    Zenith.action("popup:toggle:OSD")
                end, true),
                C.confirm_button("btn_brightness_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.brightness")
                end),
            }, 2),
        }),
    })
end

return BrightnessPage
