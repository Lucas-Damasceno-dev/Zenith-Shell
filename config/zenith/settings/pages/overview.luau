--!strict
-- Zenith Desktop Shell — Settings: Visão Geral
-- Botão dedicado para acionar a visão geral de workspaces e exposé de janelas (paridade Quickshell BarOverviewButton).

local C = Zenith.import("settings/components")

local function OverviewPage()
    return C.page("settings_page_overview", "Visão Geral", "Botão dedicado na barra para acionar a visão geral de workspaces e exposé de janelas.", {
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
            C.row({
                C.button("btn_overview_open_expose", "󱂬", "Alternar Exposé de Janelas", function()
                    Zenith.action("popup:toggle:Expose")
                end),
                C.button("btn_overview_open_launcher", "󰍉", "Abrir Lançador", function()
                    Zenith.action("popup:toggle:Launcher")
                end),
            }),
        }),
    })
end

return OverviewPage
