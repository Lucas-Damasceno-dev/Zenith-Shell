--!strict
-- Zenith Desktop Shell — Settings: Janela Ativa
-- Truncamento do título, classe do aplicativo e texto exibido sem janela focada.

local C = Zenith.import("settings/components")

local function WindowPage()
    return C.page("settings_page_window", "Janela Ativa", "Título da janela focada no Hyprland, atualizado a cada troca de foco.", {
        C.preview("window_showcase_banner", "window"),
        C.section("Menu ao clicar", "Prévia do painel de layout e snapping de janelas.", {
            C.overlay_preview("preview_window_layout", "WindowLayout"),
        }),
        C.enable_card("window", "Habilita ou oculta o título da janela ativa sem perder suas preferências."),
        C.section("Comprimento Máximo do Título", "Títulos maiores são truncados com reticências (seguro para UTF-8).", {
            C.chips("chip_window_chars_", "bar.window.max_chars", 40, {
                { value = 20, label = "20 caracteres", hint = "curto" },
                { value = 40, label = "40 caracteres", hint = "padrão" },
                { value = 60, label = "60 caracteres", hint = "longo" },
                { value = 80, label = "80 caracteres", hint = "máximo" },
            }),
        }),
        C.section("Elementos Exibidos", "Ícone e classe do aplicativo antes do título.", {
            C.row({
                C.toggle("toggle_window_show_icon", "bar.window.show_icon", true, "󰖯", "Ícone", "Exibe o ícone do aplicativo antes do título"),
                C.toggle("toggle_window_show_class", "bar.window.show_class", false, "󰣆", "Classe do App", "Exibe o identificador do aplicativo"),
            }),
        }),
        C.section("Sem Janela Focada", "O que mostrar quando nenhuma janela está ativa no workspace.", {
            C.chips("chip_window_empty_", "bar.window.empty_text", "Área de trabalho", {
                { value = "Área de trabalho", label = "Área de trabalho" },
                { value = "Zenith", label = "Zenith" },
                { value = "", label = "Ocultar Widget" },
            }),
        }),
        C.section("Zonas e Layout de Janelas (Window Snapping)", "Controles rápidos para dividir a tela em metades, terços e cantos.", {
            C.row({
                C.button("btn_window_open_layout", "󰖯", "Abrir Painel de Layouts", function()
                    Zenith.action("popup:toggle:WindowLayout")
                end),
            }),
        }),
    })
end

return WindowPage
