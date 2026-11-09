--!strict
-- Zenith Desktop Shell — Settings: Disco
-- Ponto de montagem e limiar de alerta de uso.

local C = Zenith.import("settings/components")

local function DiskPage()
    return C.page("settings_page_disk", "Disco", "Uso do sistema de arquivos (statvfs) no ponto de montagem escolhido.", {
        C.preview("disk_showcase_banner", "disk"),
        C.enable_card("disk", "Habilita ou oculta o widget de disco."),
        C.section("Modo de Exibição", "Formato do texto mostrado na barra.", {
            C.chips("chip_disk_display_", "bar.disk.display", "percent", {
                { value = "percent", label = "Porcentagem", hint = "ex: 65%" },
                { value = "free", label = "Espaço Livre", hint = "ex: 120 G livres" },
                { value = "used", label = "Espaço Usado", hint = "ex: 240 G" },
            }),
        }),
        C.section("Ponto de Montagem", "Sistema de arquivos monitorado.", {
            C.chips("chip_disk_mount_", "bar.disk.mount", "/", {
                { value = "/", label = "/", hint = "raiz" },
                { value = "/home", label = "/home", hint = "usuário" },
                { value = "/nix", label = "/nix", hint = "store" },
            }),
        }),
        C.section("Alerta", "O widget fica no tom de aviso acima deste uso.", {
            C.chips("chip_disk_alert_", "bar.disk.alert_threshold", 90, {
                { value = 80, label = "80%", hint = "antecipado" },
                { value = 90, label = "90%", hint = "padrão" },
                { value = 95, label = "95%", hint = "crítico" },
            }),
        }),
    })
end

return DiskPage
