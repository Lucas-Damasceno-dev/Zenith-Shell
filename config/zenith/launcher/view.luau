--!strict
-- Zenith Launcher — Componentes visuais e cartões de ação
-- Construtores de cards para modo comando, calculadora, busca web e itens de aplicativos

local Theme = Zenith.import("core/theme")
local Apps = Zenith.import("launcher/apps")
local Calc = Zenith.import("launcher/calc")

local View = {}

function View.build_cmd_card(cmd_trimmed: string, is_selected: boolean): any
    return Zenith.Box({
        id = "launcher_cmd_run",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = 52,
        padding = { horizontal = 14, vertical = 6 },
        background = if is_selected then Theme.primary_container else Theme.surface_variant,
        border_width = 1,
        border_color = if is_selected then Theme.primary else Theme.border,
        border_radius = Theme.radius.md,
        hover_border_color = if is_selected then nil else Theme.outline,
        cursor = "pointer",
        on_click = "cmd:" .. cmd_trimmed,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 12,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        width = 36,
                        height = 36,
                        flex_shrink = 0,
                        background = Theme.primary,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({ text = "󰞷", font_size = 18, color = Theme.on_primary }),
                        },
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = 2,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = "Executar: " .. cmd_trimmed,
                                font_size = 13,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            Zenith.Text({
                                text = "Roda o comando em segundo plano (sh -c)",
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                padding = { horizontal = 6, vertical = 2 },
                flex_shrink = 0,
                background = Theme.primary,
                border_radius = Theme.radius.xs,
                children = {
                    Zenith.Text({ text = "↵ EXECUTAR", font_size = Theme.font.caption, font_weight = "bold", color = Theme.on_primary }),
                },
            }),
        },
    })
end

function View.build_calc_card(calc_str: string, is_selected: boolean): any
    local sanitized_calc = Calc.sanitize_copy_val(calc_str)
    local copy_cmd = if string.sub(sanitized_calc, 1, 1) == "-"
        then "cmd:wl-copy -- " .. sanitized_calc
        else "cmd:wl-copy " .. sanitized_calc

    return Zenith.Box({
        id = "launcher_calc_result",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = 52,
        padding = { horizontal = 14, vertical = 6 },
        background = if is_selected then Theme.primary_container else Theme.surface_variant,
        border_width = 1,
        border_color = if is_selected then Theme.primary else Theme.border,
        border_radius = Theme.radius.md,
        hover_border_color = if is_selected then nil else Theme.outline,
        cursor = "pointer",
        on_click = copy_cmd,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 12,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        width = 36,
                        height = 36,
                        flex_shrink = 0,
                        background = Theme.primary,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({ text = "󰃬", font_size = 18, color = Theme.on_primary }),
                        },
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = 2,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = "Resultado: " .. calc_str,
                                font_size = 13,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            Zenith.Text({
                                text = "Copiar resultado ao clipboard (wl-copy)",
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                padding = { horizontal = 6, vertical = 2 },
                flex_shrink = 0,
                background = Theme.primary,
                border_radius = Theme.radius.xs,
                children = {
                    Zenith.Text({ text = "↵ COPIAR", font_size = Theme.font.caption, font_weight = "bold", color = Theme.on_primary }),
                },
            }),
        },
    })
end

-- Desktop Action XDG do app no topo da busca ("Nova janela anônima"): sub-item recuado, `launch:` próprio
-- (conta na seleção do engine como qualquer item launch:)
function View.build_action_item(action: any, actionable_count: number, is_selected: boolean, is_prev: boolean, item_h: number): any
    return Zenith.Box({
        id = (if is_prev then "launcher_preview_action_" else "launcher_action_") .. tostring(actionable_count),
        direction = "row",
        align_items = "center",
        gap = 8,
        width = "100%",
        height = item_h,
        flex_shrink = 0,
        padding = { left = 40, right = 14 },
        background = if is_selected then Theme.primary_container else "transparent",
        border_width = 1,
        border_color = if is_selected then Theme.primary else "transparent",
        border_radius = Theme.radius.md,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = if is_prev then nil else "launch:" .. (action.exec or ""),
        children = {
            Zenith.Text({ text = "↳", font_size = Theme.font.body, color = Theme.text_muted }),
            Zenith.Text({ text = tostring(action.name or ""), font_size = Theme.font.body, color = Theme.text, truncate = true }),
        },
    })
end

function View.build_app_item(
    app: any,
    actionable_count: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number,
    icon_img_size: number
): any
    local bg_color = if is_selected then Theme.primary_container else "transparent"
    local border_color = if is_selected then Theme.primary else "transparent"

    return Zenith.Box({
        id = (if is_prev then "launcher_preview_item_" else "launcher_item_") .. tostring(actionable_count),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = bg_color,
        border_width = 1,
        border_color = border_color,
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = if is_prev then nil else "launch:" .. (app.exec or ""),
        children = {
            -- Ícone + Nome + Descrição
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = if is_compact then 10 else 12,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                children = {
                    -- Container de Ícone Nativo / SVG / Fallback
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        width = icon_box_size,
                        height = icon_box_size,
                        flex_shrink = 0,
                        background = if is_selected then Theme.surface else Theme.surface_variant,
                        border_width = 1,
                        border_color = Theme.border,
                        border_radius = Theme.radius.md,
                        children = {
                            if app.icon and #app.icon > 0 then
                                Zenith.Image({
                                    src = app.icon,
                                    width = icon_img_size,
                                    height = icon_img_size,
                                })
                            else
                                Zenith.Text({
                                    text = Apps.get_category_icon(app.categories, app.name, app.exec),
                                    font_size = if is_compact then 14 else 18,
                                    color = if is_selected then Theme.primary else Theme.text_muted,
                                }),
                        },
                    }),
                    -- Textos do App
                    Zenith.Box({
                        direction = "column",
                        gap = 1,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = app.name or "App",
                                font_size = if is_compact then 12 else 13,
                                font_weight = if is_selected then "bold" else "semibold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = if app.comment and #app.comment > 0 then app.comment else (app.exec or ""),
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                    truncate = true,
                                })
                            else nil,
                        },
                    }),
                },
            }),

            -- Categoria / Atalho Enter
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                flex_shrink = 0,
                children = {
                    if is_selected then
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.primary,
                            border_radius = Theme.radius.xs,
                            children = {
                                Zenith.Text({
                                    text = "↵ ENTER",
                                    font_size = Theme.font.caption,
                                    font_weight = "bold",
                                    color = Theme.on_primary,
                                }),
                            },
                        })
                    else
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.surface,
                            border_radius = Theme.radius.xs,
                            border_width = 1,
                            border_color = Theme.border,
                            children = {
                                Zenith.Text({
                                    text = Apps.category_label(app),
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

function View.build_web_search_card(
    query: string,
    search_url: string,
    engine_name: string,
    is_selected: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number,
    is_lone_result: boolean
): any
    local bg_color = if is_selected
        then Theme.primary_container
        elseif is_lone_result then Theme.surface_variant
        else "transparent"
    local border_color = if is_selected
        then Theme.primary
        elseif is_lone_result then Theme.border
        else "transparent"

    return Zenith.Box({
        id = "launcher_web_search",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = bg_color,
        border_width = 1,
        border_color = border_color,
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected then nil else Theme.hover,
        cursor = "pointer",
        on_click = "cmd:xdg-open '" .. search_url .. "'",
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = if is_compact then 10 else 12,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        width = icon_box_size,
                        height = icon_box_size,
                        flex_shrink = 0,
                        background = if is_selected then Theme.surface else Theme.surface_variant,
                        border_width = 1,
                        border_color = Theme.border,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = "󰖟",
                                font_size = if is_compact then 14 else 18,
                                color = if is_selected then Theme.primary else Theme.text_muted,
                            }),
                        },
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = 1,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = "Pesquisar na web: " .. query,
                                font_size = if is_compact then 12 else 13,
                                font_weight = if is_selected then "bold" else "semibold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = "Abrir busca no navegador padrão (" .. engine_name .. ")",
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                    truncate = true,
                                })
                            else nil,
                        },
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                flex_shrink = 0,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        padding = { horizontal = 6, vertical = 2 },
                        background = if is_selected then Theme.primary else Theme.surface,
                        border_radius = Theme.radius.xs,
                        border_width = if is_selected then 0 else 1,
                        border_color = if is_selected then nil else Theme.border,
                        children = {
                            Zenith.Text({
                                text = "↵ PESQUISAR",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                color = if is_selected then Theme.on_primary else Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

return View
