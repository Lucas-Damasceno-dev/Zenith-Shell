--!strict
-- Zenith Desktop Shell — Configurações Hyprland: Aba Regras & Binds (XWayland, Atalhos e Janelas)

local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local Shared = Zenith.import("settings/pages/hyprland/shared")

local hypr_toggle = Shared.toggle

local function build_client_row(index: number, c: any)
    local cls_name = if type(c.class) == "string" and c.class ~= "" then c.class else "Sem classe"
    local win_title = if type(c.title) == "string" and c.title ~= "" then c.title else cls_name
    local ws_num = if type(c.workspace) == "number" then tostring(c.workspace) else "?"
    local is_floating = (c :: any).floating == true

    return Zenith.Box({
        id = "hypr_client_row_" .. tostring(index),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        gap = Theme.space.sm,
        width = "100%",
        padding = { horizontal = Theme.space.md, vertical = Theme.space.xs },
        background = Theme.surface,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = Theme.space.sm,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                children = {
                    Zenith.Text({ text = "󱂬", font_size = Theme.font.body, color = Theme.primary }),
                    Zenith.Box({
                        direction = "column",
                        gap = 2,
                        flex_grow = 1,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = cls_name,
                                font_family = Theme.mono,
                                font_size = Theme.font.label,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            Zenith.Text({
                                text = win_title,
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                                truncate = true,
                            }),
                        },
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = Theme.space.xs,
                children = {
                    Zenith.Box({
                        padding = { horizontal = 6, vertical = 2 },
                        background = Theme.primary_container,
                        border_radius = Theme.radius.sm,
                        children = {
                            Zenith.Text({
                                text = "WS " .. ws_num,
                                font_family = Theme.mono,
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                color = Theme.primary,
                            }),
                        },
                    }),
                    Zenith.Box({
                        padding = { horizontal = 6, vertical = 2 },
                        background = if is_floating then Theme.surface_variant else Theme.surface_container_low,
                        border_radius = Theme.radius.sm,
                        children = {
                            Zenith.Text({
                                text = if is_floating then "Flutuante" else "Tiled",
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

local function render(): { any }
    local clients = Shared.clients()
    local client_rows: { any } = {}
    if #clients == 0 then
        table.insert(client_rows, Shared.empty_notice("󰖲", "Nenhuma janela ativa."))
    else
        for i, c in ipairs(clients) do
            table.insert(client_rows, build_client_row(i, c))
        end
    end

    return {
        C.accordion("hypr_acc_xwayland_debug", "XWayland & Debug", "Escala zero e logs de depuração", false, {
            C.row({
                hypr_toggle("toggle_hypr_xwayland_zero_scaling", "hyprland.xwayland.force_zero_scaling", true, "󰖲", "Escala zero XWayland", "Evita borrões em apps X11"),
                hypr_toggle("toggle_hypr_debug_disable_logs", "hyprland.debug.disable_logs", true, "󰋼", "Desativar logs de debug", nil),
            }),
        }),
        C.section("Atalhos", "", {
            C.row({
                C.button("btn_open_cheatsheet", "󰌌", "Abrir CheatSheet", function()
                    Zenith.action("popup:toggle:CheatSheet")
                end, true),
            }),
        }),
        C.section("Janelas Abertas", "", client_rows),
    }
end

return render
