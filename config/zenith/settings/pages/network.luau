--!strict
-- Zenith Desktop Shell — Settings: Rede
-- Rótulo exibido ao lado do ícone (nome da rede, IP ou só ícone) e limite de caracteres.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function NetworkPage()
    return C.page("settings_page_network", "Rede", "Estado da conexão via NetworkManager: tipo, intensidade do sinal e rótulo.", {
        C.preview("network_showcase_banner", "network"),
        C.section("Menu ao clicar", "Prévia da lista de redes aberta ao clicar no widget.", {
            C.overlay_preview("preview_network", "Network"),
        }),
        C.enable_card("network", "Habilita ou oculta o widget de rede sem perder suas preferências."),
        C.section("Exibição na barra", "Formato do rótulo, intensidade do sinal Wi-Fi e truncamento do nome.", {
            C.chips("chip_network_label_", "bar.network.label_mode", "name", {
                { value = "name", label = "Nome da Rede", hint = "SSID / Cabeada" },
                { value = "ip", label = "Endereço IP", hint = "ex: 192.168.1.10" },
                { value = "none", label = "Só Ícone", hint = "mínimo" },
            }),
            C.row({
                C.toggle("toggle_network_show_signal", "bar.network.show_signal", false, "󰤨", "Sinal Wi-Fi", "Exibe a porcentagem do sinal em redes Wi-Fi"),
            }),
            C.chips("chip_network_chars_", "bar.network.max_chars", 16, {
                { value = 10, label = "10 caracteres" },
                { value = 16, label = "16 caracteres", hint = "padrão" },
                { value = 24, label = "24 caracteres" },
            }),
        }),
        C.section("Ações Rápidas", "Gerenciamento de conexões e manutenção de rede.", {
            C.grid({
                C.button("btn_network_open_overlay", "󰤨", "Gerenciar Redes & Wi-Fi", function()
                    Zenith.action("popup:toggle:Network")
                end, true),
                C.button("btn_network_toggle_wifi", "󰤮", "Alternar Rádio Wi-Fi", function()
                    Zenith.action("wifi:toggle")
                end),
                C.confirm_button("btn_network_reset", "󰦛", "Redefinir Opções", function()
                    Store.reset("bar.network")
                end),
            }, 2),
        }),
    })
end

return NetworkPage
