--!strict
-- Zenith Desktop Shell — Settings: Workspaces
-- Estilo dos indicadores, quantidade exibida e interação por rolagem.

local Store = Zenith.import("core/store")
local Common = Zenith.import("bar/common")
local C = Zenith.import("settings/components")

local function preview_subtitle(mode: string, fixed_count: number): string
    if mode == "fixed" then
        return string.format("Fixo • %d %s", fixed_count, if fixed_count == 1 then "vaga" else "vagas")
    end
    local ws_count = 0
    local snap = Common.service("Workspaces")
    if type(snap) == "table" and type(snap.workspaces) == "table" then
        for _, ws in ipairs(snap.workspaces) do
            local wid = tonumber(ws.id)
            if wid and wid > 0 then
                ws_count += 1
            end
        end
    end
    return string.format("Dinâmico • %d %s", ws_count, if ws_count == 1 then "ativo" else "ativos")
end

local function WorkspacesPage()
    local mode = Store.get("bar.workspaces.count_mode", "fixed")
    local fixed_count = math.max(1, math.min(10, tonumber(Store.get("bar.workspaces.fixed_count", 5)) or 5))
    local subtitle = preview_subtitle(mode, fixed_count)
    local preview_banner = C.preview("workspaces_showcase_banner", "workspaces")
    if type(preview_banner) == "table" and type(preview_banner.children) == "table" and preview_banner.children[1] then
        preview_banner.children[1].text = "Amostra ao vivo • " .. subtitle
    end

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
    elseif mode == "dynamic" then
        table.insert(count_children, C.row({
            C.toggle("toggle_ws_hide_empty", "bar.workspaces.hide_empty", false, "󰈉", "Ocultar Vazios", "Esconde workspaces persistentes sem janelas (mantém o ativo)"),
        }))
    end

    return C.page("settings_page_workspaces", "Workspaces", "Indicadores dos workspaces do Hyprland: clique para trocar, role para navegar.", {
        preview_banner,
        C.section("Menu ao clicar", "Prévia do alternador visual de workspaces do sistema.", {
            C.overlay_preview("preview_workspace_switcher", "WorkspaceSwitcher"),
        }),
        C.enable_card("workspaces", "Habilita ou oculta os indicadores de workspace sem perder suas preferências."),
        C.section("Estilo dos Indicadores", "Aparência de cada workspace na barra.", {
            C.chips("chip_ws_style_", "bar.workspaces.style", "pills", {
                { value = "pills", label = "Pílulas", hint = "ativo alongado" },
                { value = "dots", label = "Pontos", hint = "todos iguais" },
                { value = "numbers", label = "Números", hint = "1 2 3 4 5" },
                { value = "roman", label = "Romanos", hint = "I II III" },
                { value = "icons", label = "Ícones", hint = "por app" },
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
                C.toggle("toggle_ws_show_window_count", "bar.workspaces.show_window_count", false, "󰎤", "Contagem de Janelas", "Mostra número de janelas abertas ao lado do indicador"),
            }),
            C.row({
                C.toggle("toggle_ws_scroll_empty", "bar.workspaces.scroll_empty", false, "󰍽", "Rolar por Vazios", "No modo dinâmico, inclui workspaces vazios ao rolar"),
            }),
        }),
        C.section("Ações rápidas", "Alternador visual de áreas de trabalho e restauração.", {
            C.grid({
                C.button("btn_ws_open_switcher", "󰖲", "Alternador de Workspaces", "popup:toggle:WorkspaceSwitcher"),
                C.button("btn_ws_open_expose", "󱂬", "Alternar Exposé", "popup:toggle:Expose"),
                C.button("btn_ws_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.workspaces")
                end),
            }, 2),
        }),
    })
end

return WorkspacesPage
