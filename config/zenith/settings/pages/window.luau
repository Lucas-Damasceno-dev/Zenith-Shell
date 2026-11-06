--!strict
-- Zenith Desktop Shell — Settings: Janela Ativa
-- Truncamento do título, classe do aplicativo e texto exibido sem janela focada.

local C = Zenith.import("settings/components")

local function WindowPage()
    return C.page("settings_page_window", "Janela Ativa", "Título da janela focada no Hyprland, atualizado a cada troca de foco.", {
        C.preview("window_showcase_banner", "window"),
        C.enable_card("window", "Habilita ou oculta o título da janela ativa sem perder suas preferências."),
        C.section("Comprimento Máximo do Título", "Títulos maiores são truncados com reticências (seguro para UTF-8).", {
            C.chips("chip_window_chars_", "bar.window.max_chars", 40, {
                { value = 20, label = "20", hint = "curto" },
                { value = 40, label = "40", hint = "padrão" },
                { value = 60, label = "60", hint = "longo" },
                { value = 80, label = "80", hint = "máximo" },
            }),
        }),
        C.section("Elementos Exibidos", "Ícone e classe do aplicativo antes do título.", {
            C.row({
                C.toggle("toggle_window_show_icon", "bar.window.show_icon", true, "󰖯", "Ícone"),
                C.toggle("toggle_window_show_class", "bar.window.show_class", false, "󰣆", "Classe do App"),
            }),
        }),
        C.section("Sem Janela Focada", "O que mostrar quando nenhuma janela está ativa no workspace.", {
            C.chips("chip_window_empty_", "bar.window.empty_text", "Área de trabalho", {
                { value = "Área de trabalho", label = "Área de trabalho" },
                { value = "Zenith", label = "Zenith" },
                { value = "", label = "Ocultar Widget" },
            }),
        }),
    })
end

return WindowPage
