--!strict
-- Zenith Desktop Shell — Settings: Rede
-- Rótulo exibido ao lado do ícone (nome da rede, IP ou só ícone) e limite de caracteres.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function NetworkPage()
    return C.page("settings_page_network", "Rede", "", {
        C.preview("network_showcase_banner", "network"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_network", "Network"),
        }),
        C.enable_card("network", ""),
        C.section("Exibição na barra", "", {
            C.chips("chip_network_label_", "bar.network.label_mode", "none", {
                { value = "name", label = "Nome da Rede", hint = "SSID / Cabeada" },
                { value = "ip", label = "IP", hint = "192.168.1.10" },
                { value = "none", label = "Só Ícone" },
            } :: { any }),
            C.row({
                C.toggle("toggle_network_show_signal", "bar.network.show_signal", false, "󰤨", "Sinal Wi-Fi (%)", nil),
            }),
            C.chips("chip_network_chars_", "bar.network.max_chars", 16, {
                { value = 10, label = "Máx. 10" },
                { value = 16, label = "Máx. 16" },
                { value = 24, label = "Máx. 24" },
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_network_open_overlay", "󰤨", "Redes & Wi-Fi", function()
                    Zenith.action("popup:toggle:Network")
                end, true),
                C.button("btn_network_toggle_wifi", "󰤮", "Alternar Wi-Fi", function()
                    Zenith.action("wifi:toggle")
                end),
                C.confirm_button("btn_network_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.network")
                end),
            }, 2),
        }),
    })
end

return NetworkPage
