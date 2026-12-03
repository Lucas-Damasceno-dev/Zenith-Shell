--!strict
-- Zenith Desktop Shell — Settings: Disco
-- Ponto de montagem, formato de exibição e limiar de alerta de uso.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function DiskPage()
    return C.page("settings_page_disk", "Disco", "", {
        C.preview("disk_showcase_banner", "disk"),
        C.enable_card("disk", ""),
        C.section("Montagem e formato", "", {
            C.chips("chip_disk_display_", "bar.disk.display", "percent", {
                { value = "percent", label = "Porcentagem", hint = "ex: 65%" },
                { value = "free", label = "Livre", hint = "ex: 120 G" },
                { value = "used", label = "Usado", hint = "ex: 240 G" },
            }),
            C.chips("chip_disk_mount_", "bar.disk.mount", "/", {
                { value = "/", label = "/", hint = "raiz" },
                { value = "/home", label = "/home", hint = "usuário" },
                { value = "/nix", label = "/nix", hint = "store" },
            }),
            C.row({
                C.text_field("input_disk_mount", "bar.disk.mount", "/", "󰋊", "Outro ponto", "/mnt/dados"),
            }),
        }),
        C.section("Alerta", "", {
            C.chips("chip_disk_alert_", "bar.disk.alert_threshold", 90, {
                { value = 80, label = "80%" },
                { value = 90, label = "90%" },
                { value = 95, label = "95%" },
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_disk_open_files", "󰉋", "Arquivos (~)", function()
                    Zenith.action("cmd:xdg-open ~")
                end, true),
                C.button("btn_disk_open_sysmon", "󰍛", "Abrir Monitor do Sistema", function()
                    Zenith.action("popup:toggle:SystemMonitor")
                end),
                C.confirm_button("btn_disk_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.disk")
                end),
            }, 2),
        }),
    })
end

return DiskPage
