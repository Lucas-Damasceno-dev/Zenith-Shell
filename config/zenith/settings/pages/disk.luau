--!strict
-- Zenith Desktop Shell — Settings: Disco
-- Ponto de montagem, formato de exibição e limiar de alerta de uso.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function DiskPage()
    return C.page("settings_page_disk", "Disco", "Uso de armazenamento no ponto de montagem escolhido.", {
        C.preview("disk_showcase_banner", "disk"),
        C.enable_card("disk", "Habilita ou oculta o widget de disco."),
        C.section("Exibição e montagem", "Formato do texto na barra e sistema de arquivos monitorado.", {
            C.chips("chip_disk_display_", "bar.disk.display", "percent", {
                { value = "percent", label = "Porcentagem", hint = "ex: 65%" },
                { value = "free", label = "Espaço Livre", hint = "ex: 120 G livres" },
                { value = "used", label = "Espaço Usado", hint = "ex: 240 G" },
            }),
            C.chips("chip_disk_mount_", "bar.disk.mount", "/", {
                { value = "/", label = "/", hint = "raiz" },
                { value = "/home", label = "/home", hint = "usuário" },
                { value = "/nix", label = "/nix", hint = "store" },
            }),
            C.row({
                C.text_field("input_disk_mount", "bar.disk.mount", "/", "󰋊", "Ponto de Montagem Personalizado", "ex.: /mnt/dados"),
            }),
        }),
        C.section("Alerta", "O widget fica no tom de aviso acima deste uso.", {
            C.chips("chip_disk_alert_", "bar.disk.alert_threshold", 90, {
                { value = 80, label = "80%", hint = "antecipado" },
                { value = 90, label = "90%", hint = "padrão" },
                { value = 95, label = "95%", hint = "crítico" },
            }),
        }),
        C.section("Ações Rápidas", "Atalhos de sistema e restauração de preferências de disco.", {
            C.grid({
                C.button("btn_disk_open_files", "󰉋", "Abrir Arquivos (~)", function()
                    Zenith.action("cmd:xdg-open ~")
                end, true),
                C.button("btn_disk_open_sysmon", "󰍛", "Abrir Monitor do Sistema", function()
                    Zenith.action("popup:toggle:SystemMonitor")
                end),
                C.confirm_button("btn_disk_reset", "󰦛", "Redefinir Opções", function()
                    Store.reset("bar.disk")
                end),
            }, 2),
        }),
    })
end

return DiskPage
