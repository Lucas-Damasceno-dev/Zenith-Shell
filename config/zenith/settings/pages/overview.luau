--!strict
-- Zenith Desktop Shell — Settings: Visão Geral
-- Botão dedicado para acionar a visão geral de workspaces e exposé de janelas (paridade Quickshell BarOverviewButton).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function OverviewPage()
    return C.page("settings_page_overview", "Visão Geral", "Botão de acesso rápido à visão geral e alternador de janelas.", {
        C.preview("overview_showcase_banner", "overview"),
        C.section("Menu ao clicar", "Prévia do alternador Exposé aberto pelo clique.", {
            C.overlay_preview("preview_expose_overview", "Expose"),
        }),
        C.enable_card("overview", "Habilita ou oculta o botão de visão geral na barra."),
        C.section("Exibição", "Rótulo e elementos do widget na barra.", {
            C.row({
                C.toggle("toggle_overview_show_label", "bar.overview.show_label", false, "󰕰", "Exibir Rótulo", "Mostra o texto 'Visão Geral' ao lado do ícone"),
            }),
        }),
        C.section("Ações e Atalhos", "Navegação rápida entre workspaces e visualização de janelas.", {
            C.grid({
                C.button("btn_overview_open_expose", "󱂬", "Alternar Exposé de Janelas", function()
                    Zenith.action("popup:toggle:Expose")
                end),
                C.button("btn_overview_open_launcher", "󰍉", "Abrir Lançador", function()
                    Zenith.action("popup:toggle:Launcher")
                end),
                C.button("btn_overview_open_switcher", "󰖲", "Alternador de Workspaces", function()
                    Zenith.action("popup:toggle:WorkspaceSwitcher")
                end),
                C.button("btn_overview_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.overview")
                end),
            }, 2),
        }),
    })
end

return OverviewPage
