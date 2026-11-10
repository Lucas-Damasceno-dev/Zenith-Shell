--!strict
-- Zenith Desktop Shell — Configurações: Launcher
-- Tamanho da janela, densidade da lista, ordenação e recursos do overlays/Launcher.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function LauncherPage()
    local function num(key: string, default: number): number
        return tonumber(Store.get(key, default)) or default
    end
    return C.page("settings_page_launcher", "Launcher", "Busca de aplicativos (Super) com categorias e modo de comandos.", {
        C.section("Janela", "Tamanho do overlay ao abrir.", {
            C.overlay_preview("preview_launcher", "Launcher"),
            C.grid({
                C.stepper("stepper_launcher_width", "Largura (px)", "󰹑", num("launcher.width", 640), 500, 840, 20, { 560, 640, 720, 800 }, function(v: number)
                    Store.set("launcher.width", v)
                end),
                C.stepper("stepper_launcher_height", "Altura (px)", "󰹑", num("launcher.height", 580), 440, 760, 20, { 500, 580, 660, 720 }, function(v: number)
                    Store.set("launcher.height", v)
                end),
            }, 2),
        }),
        C.section("Lista", "Quantidade, altura e estilo dos resultados.", {
            C.grid({
                C.stepper("stepper_launcher_max_results", "Limite de resultados", "󰍉", num("launcher.max_results", 30), 10, 80, 5, { 15, 30, 45, 60 }, function(v: number)
                    Store.set("launcher.max_results", v)
                end),
                C.stepper("stepper_launcher_item_height", "Altura dos itens (px)", "󰆤", num("launcher.item_height", 52), 40, 64, 4, { 44, 48, 52, 60 }, function(v: number)
                    Store.set("launcher.item_height", v)
                end),
            }, 2),
            C.chips("chip_launcher_view_", "launcher.view_mode", "list", {
                { value = "list", label = "Detalhado", hint = "nome + descrição" },
                { value = "compact", label = "Compacto", hint = "só o nome" },
            }),
            C.chips("chip_launcher_sort_", "launcher.sort_mode", "frequent", {
                { value = "frequent", label = "Mais usados", hint = "contagem de aberturas" },
                { value = "alphabetical", label = "A-Z", hint = "ordem alfabética" },
            }),
        }),
        C.section("Recursos", "Categorias, comandos com \":\" e a busca ao fechar.", {
            C.row({
                C.toggle("toggle_launcher_show_categories", "launcher.show_categories", true, "󰀻", "Categorias", "Pílulas acima da lista"),
                C.toggle("toggle_launcher_cmd_mode", "launcher.enable_cmd_mode", true, "󰞷", "Modo de comandos", "\":\" roda um comando"),
            }),
            C.row({
                C.toggle("toggle_launcher_clear_close", "launcher.clear_on_close", false, "󰦨", "Limpar busca ao fechar", "Desligado: guarda a última busca"),
            }),
        }),
    })
end

return LauncherPage
