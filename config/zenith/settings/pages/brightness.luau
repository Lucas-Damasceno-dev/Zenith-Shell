--!strict
-- Zenith Desktop Shell — Settings: Brilho
-- Porcentagem, passo da rolagem do backlight, piso de segurança e indicador na tela.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function BrightnessPage()
    local min_brightness = tonumber(Store.get("bar.brightness.min_brightness", 5)) or 5
    return C.page("settings_page_brightness", "Brilho", "Backlight da tela (sysfs). Em desktops sem backlight o widget se oculta sozinho.", {
        C.preview("brightness_showcase_banner", "brightness"),
        C.enable_card("brightness", "Habilita ou oculta o widget de brilho sem perder suas preferências."),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({
                C.toggle("toggle_brightness_show_percent", "bar.brightness.show_percent", true, "󰏰", "Porcentagem"),
            }),
        }),
        C.section("Passo da Rolagem", "Quanto o brilho muda a cada passo da roda do mouse.", {
            C.chips("chip_brightness_step_", "bar.brightness.scroll_step", 5, {
                { value = 1, label = "1%", hint = "preciso" },
                { value = 5, label = "5%", hint = "padrão" },
                { value = 10, label = "10%", hint = "rápido" },
            }),
        }),
        C.section("Indicador na tela", "Pop-up de OSD exibido ao ajustar o brilho e piso de segurança.", {
            C.overlay_preview("preview_overlay_osd", "OSD"),
            C.stepper("stepper_brightness_min", "Brilho mínimo (%)", "󰃞", min_brightness, 0, 30, 1, { 0, 5, 10, 15, 20 }, function(v: number)
                Store.set("bar.brightness.min_brightness", v)
            end),
        }),
    })
end

return BrightnessPage
