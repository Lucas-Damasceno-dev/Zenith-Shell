--!strict
-- Zenith Desktop Shell — Settings: Janela Ativa
-- Truncamento do título, classe do aplicativo e texto exibido sem janela focada.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function WindowPage()
    return C.page("settings_page_window", "Janela Ativa", "", {
        C.preview("window_showcase_banner", "window"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_window_layout", "WindowLayout"),
        }),
        C.enable_card("window", ""),
        C.section("Título", "", {
            C.chips("chip_window_chars_", "bar.window.max_chars", 40, {
                { value = 20, label = "Máx. 20" },
                { value = 40, label = "Máx. 40" },
                { value = 60, label = "Máx. 60" },
                { value = 80, label = "Máx. 80" },
            }),
            C.row({
                C.toggle("toggle_window_show_icon", "bar.window.show_icon", true, "󰖯", "Ícone", nil),
                C.toggle("toggle_window_show_class", "bar.window.show_class", false, "󰣆", "Classe do app", nil),
            }),
            C.chips("chip_window_empty_", "bar.window.empty_text", "Área de trabalho", {
                { value = "Área de trabalho", label = "Área de trabalho" },
                { value = "Zenith", label = "Zenith" },
                { value = "", label = "Ocultar" },
            }),
        }),
        C.section("Layout de Janelas", "", {
            C.row({
                C.button("btn_window_open_layout", "󰖯", "Abrir Layouts", function()
                    Zenith.action("popup:toggle:WindowLayout")
                end),
            }),
        }),
        C.section("Ações rápidas", "", {
            C.grid({
                C.button("btn_window_open_expose", "󱂬", "Exposé", function()
                    Zenith.action("popup:toggle:Expose")
                end),
                C.confirm_button("btn_window_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.window")
                end),
            }, 2),
        }),
    })
end

return WindowPage
