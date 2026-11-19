--!strict
-- Zenith Desktop Shell — Settings: Brilho
-- Porcentagem, passo da rolagem do backlight, piso de segurança e indicador na tela.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function BrightnessPage()
    local min_brightness = tonumber(Store.get("bar.brightness.min_brightness", 5)) or 5
    return C.page("settings_page_brightness", "Brilho", "Controle de brilho da tela com piso de segurança.", {
        C.preview("brightness_showcase_banner", "brightness"),
        C.enable_card("brightness", "Habilita ou oculta o widget de brilho sem perder suas preferências."),
        C.section("Exibição e rolagem", "Porcentagem numérica na barra e passo de ajuste da roda do mouse.", {
            C.row({
                C.toggle("toggle_brightness_show_percent", "bar.brightness.show_percent", true, "󰏰", "Porcentagem", "Exibe o valor numérico do brilho"),
            }),
            C.chips("chip_brightness_step_", "bar.brightness.scroll_step", 5, {
                { value = 1, label = "1%", hint = "preciso" },
                { value = 2, label = "2%", hint = "suave" },
                { value = 5, label = "5%", hint = "padrão" },
                { value = 10, label = "10%", hint = "rápido" },
            }),
        }),
        C.section("Piso de segurança", "Evita que a tela fique totalmente escura ao rolar o mouse para baixo.", {
            C.stepper("stepper_brightness_min", "Brilho mínimo permitido", "󰃞", min_brightness, 0, 30, 1, { 0, 5, 10, 15 }, function(v: number)
                Store.set("bar.brightness.min_brightness", v)
            end, function(v: number)
                return tostring(v) .. "%"
            end),
        }),
        C.section("Indicador na tela", "Prévia do aviso visual (OSD) exibido ao alterar o brilho.", {
            C.overlay_preview("preview_overlay_osd", "OSD"),
        }),
        C.section("Ações Rápidas", "Atalhos rápidos e restauração de parâmetros do widget.", {
            C.grid({
                C.button("btn_brightness_test_osd", "󰃠", "Testar Indicador OSD", function()
                    Zenith.action("popup:toggle:OSD")
                end, true),
                C.confirm_button("btn_brightness_reset", "󰦛", "Redefinir Opções", function()
                    Store.reset("bar.brightness")
                end),
            }, 2),
        }),
    })
end

return BrightnessPage
