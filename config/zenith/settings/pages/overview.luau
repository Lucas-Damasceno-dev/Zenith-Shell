--!strict
-- Zenith Desktop Shell — Settings: Visão Geral
-- Botão dedicado para acionar a visão geral de workspaces e exposé de janelas (paridade Quickshell BarOverviewButton).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function OverviewPage()
    return C.page("settings_page_overview", "Visão Geral", "", {
        C.preview("overview_showcase_banner", "overview"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_expose_overview", "Expose"),
        }),
        C.enable_card("overview", ""),
        C.section("Rótulo", "", {
            C.row({
                C.toggle("toggle_overview_show_label", "bar.overview.show_label", false, "󰕰", "Exibir Rótulo", nil),
            }),
        }),
        C.section("Ações", "", {
            C.grid({
                C.button("btn_overview_open_expose", "󱂬", "Exposé", function()
                    Zenith.action("popup:toggle:Expose")
                end),
                C.button("btn_overview_open_launcher", "󰍉", "Launcher", function()
                    Zenith.action("popup:toggle:Launcher")
                end),
                C.button("btn_overview_open_switcher", "󰖲", "Workspaces", function()
                    Zenith.action("popup:toggle:WorkspaceSwitcher")
                end),
                C.confirm_button("btn_overview_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.overview")
                end),
            }, 2),
        }),
    })
end

return OverviewPage
