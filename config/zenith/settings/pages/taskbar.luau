--!strict
-- Zenith Desktop Shell — Settings: Barra de Tarefas
-- Lista compacta de janelas abertas / ativas com ícones e foco direto (paridade Quickshell BarTaskbar).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function TaskbarPage()
    return C.page("settings_page_taskbar", "Barra de Tarefas", "", {
        C.preview("taskbar_showcase_banner", "taskbar"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_expose_taskbar", "Expose"),
        }),
        C.enable_card("taskbar", ""),
        C.section("Janelas visíveis", "", {
            C.chips("chip_taskbar_max_items_", "bar.taskbar.max_items", 6, {
                { value = 3, label = "3" },
                { value = 5, label = "5" },
                { value = 6, label = "6" },
                { value = 8, label = "8" },
                { value = 10, label = "10" },
                { value = 12, label = "12" },
            }),
            C.row({
                C.button("btn_taskbar_open_expose", "󱂬", "Abrir Exposé", function()
                    Zenith.action("popup:toggle:Expose")
                end),
            }),
        }),
        C.section("Ações rápidas", "", {
            C.grid({
                C.button("btn_taskbar_open_launcher", "󰍉", "Launcher", function()
                    Zenith.action("popup:toggle:Launcher")
                end),
                C.button("btn_taskbar_open_switcher", "󰖲", "Workspaces", function()
                    Zenith.action("popup:toggle:WorkspaceSwitcher")
                end),
                C.confirm_button("btn_taskbar_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.taskbar")
                end),
            }, 2),
        }),
    })
end

return TaskbarPage
