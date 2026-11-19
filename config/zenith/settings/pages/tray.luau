--!strict
-- Zenith Desktop Shell — Settings: Bandeja do Sistema
-- Tamanho dos ícones e limite de itens (StatusNotifierItem).

local C = Zenith.import("settings/components")

local function TrayPage()
    return C.page("settings_page_tray", "Bandeja", "Ícones de aplicativos em segundo plano na barra de status.", {
        C.preview("tray_showcase_banner", "tray"),
        C.enable_card("tray", "Habilita ou oculta a bandeja. Sem itens registrados ela some sozinha."),
        C.section("Tamanho dos Ícones", "Altura dos ícones em pixels lógicos.", {
            C.chips("chip_tray_size_", "bar.tray.icon_size", 16, {
                { value = 14, label = "14 px", hint = "compacto" },
                { value = 16, label = "16 px", hint = "padrão" },
                { value = 20, label = "20 px", hint = "grande" },
            }),
        }),
        C.section("Limite de Itens", "Itens além do limite não são exibidos.", {
            C.chips("chip_tray_max_", "bar.tray.max_items", 8, {
                { value = 4, label = "4 itens", hint = "mínimo" },
                { value = 8, label = "8 itens", hint = "padrão" },
                { value = 16, label = "16 itens", hint = "todos" },
            }),
        }),
    })
end

return TrayPage
