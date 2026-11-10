--!strict
-- Zenith Desktop Shell — Settings: Rede
-- Rótulo exibido ao lado do ícone (nome da rede, IP ou só ícone) e limite de caracteres.

local C = Zenith.import("settings/components")

local function NetworkPage()
    return C.page("settings_page_network", "Rede", "Estado da conexão via NetworkManager: tipo, intensidade do sinal e rótulo.", {
        C.preview("network_showcase_banner", "network"),
        C.section("Menu ao clicar", "Prévia da lista de redes aberta ao clicar no widget.", {
            C.overlay_preview("preview_network", "Network"),
        }),
        C.enable_card("network", "Habilita ou oculta o widget de rede sem perder suas preferências."),
        C.section("Rótulo ao Lado do Ícone", "Detalhes completos (tipo, IP, sinal) sempre aparecem no tooltip.", {
            C.chips("chip_network_label_", "bar.network.label_mode", "name", {
                { value = "name", label = "Nome da Rede", hint = "SSID / Cabeada" },
                { value = "ip", label = "Endereço IP", hint = "ex: 192.168.1.10" },
                { value = "none", label = "Só Ícone", hint = "mínimo" },
            }),
        }),
        C.section("Intensidade do Sinal", "Exibe a porcentagem do sinal Wi-Fi junto ao texto na barra.", {
            C.row({
                C.toggle("toggle_network_show_signal", "bar.network.show_signal", false, "󰤨", "Sinal Wi-Fi", "Acrescenta a porcentagem do sinal quando conectado por Wi-Fi"),
            }),
        }),
        C.section("Comprimento Máximo do Rótulo", "Nomes de rede maiores são truncados com reticências.", {
            C.chips("chip_network_chars_", "bar.network.max_chars", 16, {
                { value = 10, label = "10" },
                { value = 16, label = "16", hint = "padrão" },
                { value = 24, label = "24" },
            }),
        }),
    })
end

return NetworkPage
