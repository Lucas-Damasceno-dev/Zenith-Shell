--!strict
-- Zenith Desktop Shell — Settings: Bandeja do Sistema
-- Tamanho dos ícones e limite de itens (StatusNotifierItem).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function TrayPage()
    return C.page("settings_page_tray", "Bandeja", "", {
        C.preview("tray_showcase_banner", "tray"),
        C.enable_card("tray", "Oculta quando vazia."),
        C.section("Tamanho e limite", "", {
            C.chips("chip_tray_size_", "bar.tray.icon_size", 16, {
                { value = 14, label = "14 px" },
                { value = 16, label = "16 px" },
                { value = 20, label = "20 px" },
            }),
            C.chips("chip_tray_max_", "bar.tray.max_items", 8, {
                { value = 4, label = "4 itens" },
                { value = 8, label = "8 itens" },
                { value = 16, label = "16 itens" },
            }),
        }),
        C.section("Ações rápidas", "", {
            C.row({
                C.confirm_button("btn_tray_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.tray")
                end),
            }),
        }),
    })
end

return TrayPage
