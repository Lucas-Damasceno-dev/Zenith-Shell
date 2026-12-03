--!strict
-- Zenith Desktop Shell — Settings: Layout de Teclado
-- Sigla ISO, nome completo, bandeira ou apelidos do layout ativo.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function KeyboardPage()
    local show_name = Store.get("bar.keyboard.show_name", false) == true
    local default_format = if show_name then "name" else "short"

    return C.page("settings_page_keyboard", "Teclado", "", {
        C.preview("keyboard_showcase_banner", "keyboard"),
        C.enable_card("keyboard", ""),
        C.section("Formato", "", {
            C.chips("chip_keyboard_format_", "bar.keyboard.format", default_format, {
                { value = "short", label = "Sigla", hint = "BR, US" },
                { value = "name", label = "Nome", hint = "Português" },
                { value = "flag", label = "Bandeira", hint = "🇧🇷, 🇺🇸" },
            }),
            C.row({
                C.text_field("input_keyboard_aliases", "bar.keyboard.aliases", "", "󰌌", "Apelidos", "us=EN, br=PT"),
            }),
        }),
        C.section("Rótulo", "", {
            C.row({
                C.toggle("toggle_keyboard_show_icon", "bar.keyboard.show_icon", true, "󰌌", "Ícone", nil),
                C.toggle("toggle_keyboard_uppercase", "bar.keyboard.uppercase", true, "󰬚", "Maiúsculas", nil),
            }),
            C.row({
                C.toggle("toggle_keyboard_show_name", "bar.keyboard.show_name", false, "󰌌", "Nome completo", nil),
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_keyboard_switch", "󰌌", "Próximo Layout", function()
                    Zenith.action("cmd:hyprctl switchxkblayout all next")
                end, true),
                C.button("btn_keyboard_cheatsheet", "󰌌", "Atalhos", function()
                    Zenith.action("popup:toggle:CheatSheet")
                end),
                C.confirm_button("btn_keyboard_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.keyboard")
                end),
            }, 2),
        }),
    })
end

return KeyboardPage
