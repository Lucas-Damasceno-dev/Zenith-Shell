--!strict
-- Zenith Desktop Shell — Settings: Brilho
-- Porcentagem e passo da rolagem do backlight.

local C = Zenith.import("settings/components")

local function BrightnessPage()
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
    })
end

return BrightnessPage
