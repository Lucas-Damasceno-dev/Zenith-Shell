--!strict
-- Zenith Desktop Shell — Settings: Smartphone & KDE Connect
-- Integração mobile, status de bateria, compartilhamento e controle remoto (paridade Quickshell BarKdeConnect).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function KdeConnectPage()
    return C.page("settings_page_kdeconnect", "KDE Connect", "", {
        C.preview("kdeconnect_showcase_banner", "kdeconnect"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_phone", "Phone"),
        }),
        C.enable_card("kdeconnect", ""),
        C.section("Comportamento na Barra", "", {
            C.row({
                C.toggle("toggle_kdeconnect_hide_disc", "bar.kdeconnect.hide_when_disconnected", true, "󰄡", "Ocultar desconectado", nil),
            }),
        }),
        C.section("Ações", "", {
            C.grid({
                C.button("btn_kdeconnect_open_phone", "󰄡", "Abrir Telefone", function()
                    Zenith.action("popup:toggle:Phone")
                end, true),
                C.button("btn_kdeconnect_ring", "󰂚", "Tocar Celular", function()
                    Zenith.spawn("kdeconnect-cli", { "--ring" })
                end),
                C.button("btn_kdeconnect_ping", "󰇮", "Ping", function()
                    Zenith.spawn("kdeconnect-cli", { "--ping" })
                end),
                C.button("btn_kdeconnect_refresh", "󰑐", "Sincronizar", function()
                    Zenith.spawn("kdeconnect-cli", { "--refresh" })
                end),
                C.confirm_button("btn_kdeconnect_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.kdeconnect")
                end),
            }, 2),
        }),
    })
end

return KdeConnectPage
