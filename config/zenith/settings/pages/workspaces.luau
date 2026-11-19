--!strict
-- Zenith Desktop Shell — Settings: Workspaces
-- Estilo dos indicadores, quantidade exibida e interação por rolagem.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function WorkspacesPage()
    local mode = Store.get("bar.workspaces.count_mode", "fixed")

    local count_children: { any } = {
        C.chips("chip_ws_mode_", "bar.workspaces.count_mode", "fixed", {
            { value = "fixed", label = "Quantidade Fixa", hint = "sempre 1..N" },
            { value = "dynamic", label = "Dinâmica", hint = "só os existentes" },
        }),
    }
    if mode == "fixed" then
        table.insert(count_children, C.chips("chip_ws_count_", "bar.workspaces.fixed_count", 5, {
            { value = 3, label = "3 workspaces" },
            { value = 5, label = "5 workspaces" },
            { value = 7, label = "7 workspaces" },
            { value = 10, label = "10 workspaces" },
        }))
    end

    return C.page("settings_page_workspaces", "Workspaces", "Indicadores dos workspaces do Hyprland: clique para trocar, role para navegar.", {
        C.preview("workspaces_showcase_banner", "workspaces"),
        C.section("Menu ao clicar", "Prévia do alternador visual de workspaces do sistema.", {
            C.overlay_preview("preview_workspace_switcher", "WorkspaceSwitcher"),
        }),
        C.enable_card("workspaces", "Habilita ou oculta os indicadores de workspace sem perder suas preferências."),
        C.section("Estilo dos Indicadores", "Aparência de cada workspace na barra.", {
            C.chips("chip_ws_style_", "bar.workspaces.style", "pills", {
                { value = "pills", label = "Pílulas", hint = "ativo alongado" },
                { value = "dots", label = "Pontos", hint = "todos iguais" },
                { value = "numbers", label = "Números", hint = "1 2 3 4 5" },
            }),
        }),
        C.section("Quantidade Exibida", "Fixa mantém posições estáveis; dinâmica mostra apenas workspaces criados.", count_children),
        C.section("Comportamento", "Destaques e interação com o mouse.", {
            C.row({
                C.toggle("toggle_ws_show_occupied", "bar.workspaces.show_occupied", true, "󰖲", "Destacar Ocupados", "Diferencia visualmente áreas que contêm janelas"),
                C.toggle("toggle_ws_scroll_switch", "bar.workspaces.scroll_switch", true, "󰍽", "Rolar para Trocar", "Permite navegar entre áreas usando a roda do mouse"),
            }),
            C.row({
                C.toggle("toggle_ws_per_monitor", "bar.workspaces.per_monitor", true, "󰍹", "Por monitor", "Cada barra mostra os workspaces da própria tela"),
            }),
        }),
        C.section("Ações rápidas", "Alternador visual de áreas de trabalho e restauração.", {
            C.grid({
                C.button("btn_ws_open_switcher", "󰖲", "Alternador de Workspaces", function()
                    Zenith.action("popup:toggle:WorkspaceSwitcher")
                end),
                C.button("btn_ws_open_expose", "󱂬", "Alternar Exposé", function()
                    Zenith.action("popup:toggle:Expose")
                end),
                C.button("btn_ws_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.workspaces")
                end),
            }, 2),
        }),
    })
end

return WorkspacesPage
