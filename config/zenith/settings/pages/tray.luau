--!strict
-- Zenith Desktop Shell — Settings: Bandeja do Sistema
-- Tamanho dos ícones e limite de itens (StatusNotifierItem).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function TrayPage()
    return C.page("settings_page_tray", "Bandeja", "Ícones de aplicativos em segundo plano na barra de status.", {
        C.preview("tray_showcase_banner", "tray"),
        C.enable_card("tray", "Habilita ou oculta a bandeja. Sem itens registrados ela some sozinha."),
        C.section("Dimensões e limites", "Tamanho dos ícones em pixels e limite máximo de itens visíveis.", {
            C.chips("chip_tray_size_", "bar.tray.icon_size", 16, {
                { value = 14, label = "14 px", hint = "compacto" },
                { value = 16, label = "16 px", hint = "padrão" },
                { value = 20, label = "20 px", hint = "grande" },
            }),
            C.chips("chip_tray_max_", "bar.tray.max_items", 8, {
                { value = 4, label = "4 itens", hint = "mínimo" },
                { value = 8, label = "8 itens", hint = "padrão" },
                { value = 16, label = "16 itens", hint = "todos" },
            }),
        }),
        C.section("Ações rápidas", "Gerenciamento e restauração dos padrões da bandeja.", {
            C.row({
                C.button("btn_tray_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.tray")
                end),
            }),
        }),
    })
end

return TrayPage
