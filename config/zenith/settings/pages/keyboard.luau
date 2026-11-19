--!strict
-- Zenith Desktop Shell — Settings: Layout de Teclado
-- Sigla ISO, nome completo, bandeira ou apelidos do layout ativo.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function KeyboardPage()
    local show_name = Store.get("bar.keyboard.show_name", false) == true
    local default_format = if show_name then "name" else "short"

    return C.page("settings_page_keyboard", "Teclado", "Layout ativo do teclado. Clique no widget para alternar.", {
        C.preview("keyboard_showcase_banner", "keyboard"),
        C.enable_card("keyboard", "Habilita ou oculta o widget de layout de teclado."),
        C.section("Formato e apelidos do rótulo", "Estilo de exibição do layout na barra e substituições customizadas.", {
            C.chips("chip_keyboard_format_", "bar.keyboard.format", default_format, {
                { value = "short", label = "Sigla", hint = "ex.: BR, US" },
                { value = "name", label = "Nome Completo", hint = "ex.: Português" },
                { value = "flag", label = "Bandeira", hint = "ex.: 🇧🇷, 🇺🇸" },
            }),
            C.row({
                C.text_field("input_keyboard_aliases", "bar.keyboard.aliases", "", "󰌌", "Apelidos", "us=EN, br=PT"),
            }),
        }),
        C.section("Exibição", "Texto e ícone mostrados na barra.", {
            C.row({
                C.toggle("toggle_keyboard_show_icon", "bar.keyboard.show_icon", true, "󰌌", "Exibir Ícone", "Exibe o símbolo de teclado antes do texto"),
                C.toggle("toggle_keyboard_uppercase", "bar.keyboard.uppercase", true, "󰬚", "Sigla em Maiúsculas", "Mostra as siglas em letras maiúsculas"),
            }),
            C.row({
                C.toggle("toggle_keyboard_show_name", "bar.keyboard.show_name", false, "󰌌", "Nome Completo", "Exibe o nome por extenso em vez da sigla"),
            }),
        }),
        C.section("Ações Rápidas", "Alternância manual de layout e consulta de atalhos.", {
            C.grid({
                C.button("btn_keyboard_switch", "󰌌", "Próximo Layout", function()
                    Zenith.action("cmd:hyprctl switchxkblayout all next")
                end, true),
                C.button("btn_keyboard_cheatsheet", "󰌌", "Ver Atalhos do Teclado", function()
                    Zenith.action("popup:toggle:CheatSheet")
                end),
                C.confirm_button("btn_keyboard_reset", "󰦛", "Redefinir Opções", function()
                    Store.reset("bar.keyboard")
                end),
            }, 2),
        }),
    })
end

return KeyboardPage
