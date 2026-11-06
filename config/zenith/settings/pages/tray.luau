--!strict
-- Zenith Desktop Shell — Settings: Bandeja do Sistema
-- Tamanho dos ícones e limite de itens (StatusNotifierItem).

local C = Zenith.import("settings/components")

local function TrayPage()
    return C.page("settings_page_tray", "Bandeja", "Ícones de apps em segundo plano (Discord, Steam, nm-applet). Clique ativa, clique direito abre o menu do app.", {
        C.preview("tray_showcase_banner", "tray"),
        C.enable_card("tray", "Habilita ou oculta a bandeja. Sem itens registrados ela some sozinha."),
        C.section("Tamanho dos Ícones", "Altura dos ícones em pixels lógicos.", {
            C.chips("chip_tray_size_", "bar.tray.icon_size", 16, {
                { value = 14, label = "14px", hint = "compacto" },
                { value = 16, label = "16px", hint = "padrão" },
                { value = 20, label = "20px", hint = "grande" },
            }),
        }),
        C.section("Limite de Itens", "Itens além do limite não são exibidos.", {
            C.chips("chip_tray_max_", "bar.tray.max_items", 8, {
                { value = 4, label = "4", hint = "mínimo" },
                { value = 8, label = "8", hint = "padrão" },
                { value = 16, label = "16", hint = "todos" },
            }),
        }),
    })
end

return TrayPage
