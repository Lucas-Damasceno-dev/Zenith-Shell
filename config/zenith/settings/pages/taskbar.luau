--!strict
-- Zenith Desktop Shell — Settings: Barra de Tarefas
-- Lista compacta de janelas abertas / ativas com ícones e foco direto (paridade Quickshell BarTaskbar).

local C = Zenith.import("settings/components")

local function TaskbarPage()
    return C.page("settings_page_taskbar", "Barra de Tarefas", "Lista de aplicativos e janelas abertas no Hyprland diretamente na barra de status.", {
        C.preview("taskbar_showcase_banner", "taskbar"),
        C.section("Menu ao clicar", "Prévia do alternador Exposé aberto pelo clique direito.", {
            C.overlay_preview("preview_expose_taskbar", "Expose"),
        }),
        C.enable_card("taskbar", "Habilita ou oculta a barra de tarefas integrada."),
        C.section("Capacidade da Lista", "Quantidade máxima de janelas abertas exibidas na barra.", {
            C.chips("chip_taskbar_max_items_", "bar.taskbar.max_items", 6, {
                { value = 3, label = "3 janelas", hint = "Mínimo" },
                { value = 5, label = "5 janelas", hint = "5 apps" },
                { value = 6, label = "6 janelas", hint = "Padrão" },
                { value = 8, label = "8 janelas", hint = "8 apps" },
                { value = 10, label = "10 janelas", hint = "10 apps" },
                { value = 12, label = "12 janelas", hint = "Máximo" },
            }),
        }),
        C.section("Alternador de Janelas", "Visão geral gráfica de todas as janelas do compositor.", {
            C.row({
                C.button("btn_taskbar_open_expose", "󱂬", "Abrir Exposé de Janelas", function()
                    Zenith.action("popup:toggle:Expose")
                end),
            }),
        }),
    })
end

return TaskbarPage
