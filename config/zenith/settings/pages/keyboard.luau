--!strict
-- Zenith Desktop Shell — Settings: Layout de Teclado
-- Sigla ISO ou nome completo do layout ativo.

local C = Zenith.import("settings/components")

local function KeyboardPage()
    return C.page("settings_page_keyboard", "Teclado", "Layout ativo do Hyprland (input:kb_layout). Clique no widget alterna para o próximo layout.", {
        C.preview("keyboard_showcase_banner", "keyboard"),
        C.enable_card("keyboard", "Habilita ou oculta o widget de layout de teclado."),
        C.section("Exibição", "Texto e ícone mostrados na barra.", {
            C.row({
                C.toggle("toggle_keyboard_show_icon", "bar.keyboard.show_icon", true, "󰌌", "Exibir Ícone"),
                C.toggle("toggle_keyboard_uppercase", "bar.keyboard.uppercase", true, "󰬚", "Sigla em Maiúsculas"),
            }),
            C.row({
                C.toggle("toggle_keyboard_show_name", "bar.keyboard.show_name", false, "󰌌", "Nome Completo"),
            }),
        }),
    })
end

return KeyboardPage
