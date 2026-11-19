--!strict
-- Zenith Desktop Shell — Settings: Smartphone & KDE Connect
-- Integração mobile, status de bateria, compartilhamento e controle remoto (paridade Quickshell BarKdeConnect).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function KdeConnectPage()
    return C.page("settings_page_kdeconnect", "Smartphone & KDE Connect", "Integração com celular: bateria, arquivos e notificações.", {
        C.preview("kdeconnect_showcase_banner", "kdeconnect"),
        C.section("Menu ao clicar", "Prévia do painel de controle do smartphone.", {
            C.overlay_preview("preview_phone", "Phone"),
        }),
        C.enable_card("kdeconnect", "Habilita ou oculta o indicador do smartphone na barra de status."),
        C.section("Comportamento na Barra", "Visibilidade do ícone na barra de status.", {
            C.row({
                C.toggle("toggle_kdeconnect_hide_disc", "bar.kdeconnect.hide_when_disconnected", true, "󰄡", "Ocultar quando Desconectado", "Oculta se não houver celular conectado"),
            }),
        }),
        C.section("Ações Remotas", "Controle rápido do smartphone conectado.", {
            C.grid({
                C.button("btn_kdeconnect_open_phone", "󰄡", "Abrir Controles do Telefone", function()
                    Zenith.action("popup:toggle:Phone")
                end, true),
                C.button("btn_kdeconnect_ring", "󰂚", "Localizar Celular (Tocar)", function()
                    Zenith.spawn("kdeconnect-cli", { "--ring" })
                end),
                C.button("btn_kdeconnect_ping", "󰇮", "Enviar Ping de Teste", function()
                    Zenith.spawn("kdeconnect-cli", { "--ping" })
                end),
                C.button("btn_kdeconnect_refresh", "󰑐", "Sincronizar Dispositivos", function()
                    Zenith.spawn("kdeconnect-cli", { "--refresh" })
                end),
                C.confirm_button("btn_kdeconnect_reset", "󰦛", "Redefinir Opções", function()
                    Store.reset("bar.kdeconnect")
                end),
            }, 2),
        }),
    })
end

return KdeConnectPage
