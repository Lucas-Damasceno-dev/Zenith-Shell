--!strict
-- Zenith Launcher — Componentes visuais e cartões de ação
-- Construtores de cards para modo comando, calculadora, busca web e itens de aplicativos

local Theme = Zenith.import("core/theme")
local Apps = Zenith.import("launcher/apps")
local Calc = Zenith.import("launcher/calc")

local View = {}

-- Filhos opcionais sem buracos: `{ nil, x }` em Luau vira array com buraco e o ipairs do engine
-- para no nil (o selo de categoria sumia quando o item não tinha janelas abertas)
local function present(...: any): { any }
    local out: { any } = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v ~= nil then
            table.insert(out, v)
        end
    end
    return out
end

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
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else Theme.hairline,
        border_radius = Theme.radius.md,
        hover_border_color = if is_selected then nil else Theme.alpha(Theme.outline, 0.42),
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
                            Zenith.Text({ text = "󰞷", font_size = Theme.font.headline, color = Theme.on_primary }),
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
                                font_size = Theme.font.body,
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
                gradient = Theme.gradient("accent"),
                border_radius = Theme.radius.xs,
                children = {
                    Zenith.Text({ text = "↵ EXECUTAR", font_size = Theme.font.caption, font_weight = "bold", font_family = Theme.mono, color = Theme.on_primary }),
                },
            }),
        },
    })
end

function View.build_calc_card(calc_str: string, is_selected: boolean): any
    local sanitized_calc = Calc.sanitize_copy_val(calc_str)
    -- copy: = wl-copy por argv (sem shell; "--" já protege resultados negativos)
    local copy_cmd = "copy:" .. sanitized_calc

    return Zenith.Box({
        id = "launcher_calc_result",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = 52,
        padding = { horizontal = 14, vertical = 6 },
        background = if is_selected then Theme.primary_container else Theme.surface_variant,
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else Theme.hairline,
        border_radius = Theme.radius.md,
        hover_border_color = if is_selected then nil else Theme.alpha(Theme.outline, 0.42),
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
                            Zenith.Text({ text = "󰃬", font_size = Theme.font.headline, color = Theme.on_primary }),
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
                                font_size = Theme.font.body,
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
                gradient = Theme.gradient("accent"),
                border_radius = Theme.radius.xs,
                children = {
                    Zenith.Text({ text = "↵ COPIAR", font_size = Theme.font.caption, font_weight = "bold", font_family = Theme.mono, color = Theme.on_primary }),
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
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else "transparent",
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
    icon_img_size: number,
    running_count: number?
): any
    local bg_color = if is_selected then Theme.primary_container else "transparent"
    local border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else "transparent"
    local has_icon = app.icon and #app.icon > 0
    local cat_icon = ""
    if not has_icon then
        cat_icon = Apps.get_category_icon(app.categories, app.name, app.exec)
        if cat_icon == "󰀻" then
            cat_icon = "󰖲"
        end
    end

    return Zenith.Box({
        id = (if is_prev then "launcher_preview_item_" else "launcher_item_") .. tostring(actionable_count),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = bg_color,
        gradient = if is_selected then Theme.gradient("soft") else nil,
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
                        border_color = if is_selected then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            if has_icon then
                                Zenith.Image({
                                    src = app.icon,
                                    width = icon_img_size,
                                    height = icon_img_size,
                                    border_radius = Theme.radius.xs,
                                    object_fit = "cover",
                                })
                            else
                                Zenith.Text({
                                    text = cat_icon,
                                    font_size = if is_compact then Theme.font.title else Theme.font.headline,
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
                                font_size = Theme.font.body,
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

            -- Categoria / Janelas Abertas / Atalho Enter
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                flex_shrink = 0,
                children = present(
                    if running_count and running_count > 0 then
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.surface_container_low,
                            border_radius = Theme.radius.xs,
                            border_width = 1,
                            border_color = Theme.primary,
                            children = {
                                Zenith.Box({
                                    width = 6,
                                    height = 6,
                                    border_radius = Theme.radius.full,
                                    background = Theme.primary,
                                }),
                                Zenith.Text({
                                    text = string.format("%d aberta%s", running_count, if running_count > 1 then "s" else ""),
                                    font_size = Theme.font.caption,
                                    color = Theme.primary,
                                }),
                            },
                        })
                    else nil,
                    if is_selected then
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.primary,
                            gradient = Theme.gradient("accent"),
                            border_radius = Theme.radius.xs,
                            children = {
                                Zenith.Text({
                                    text = "↵ ENTER",
                                    font_size = Theme.font.caption,
                                    font_weight = "bold",
                                    font_family = Theme.mono,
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
                            border_color = Theme.hairline,
                            children = {
                                Zenith.Text({
                                    text = Apps.category_label(app),
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                }),
                            },
                        })
                ),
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
        then Theme.alpha(Theme.primary, 0.65)
        elseif is_lone_result then Theme.hairline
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
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = border_color,
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected then nil else Theme.hover,
        cursor = "pointer",
        on_click = "open:" .. search_url,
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
                        border_color = if is_selected then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = "󰖟",
                                font_size = if is_compact then Theme.font.title else Theme.font.headline,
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
                                font_size = Theme.font.body,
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
                        gradient = if is_selected then Theme.gradient("accent") else nil,
                        border_radius = Theme.radius.xs,
                        border_width = if is_selected then 0 else 1,
                        border_color = if is_selected then nil else Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = "↵ PESQUISAR",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                font_family = Theme.mono,
                                color = if is_selected then Theme.on_primary else Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

function View.build_emoji_item(
    emoji: any,
    index: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number
): any
    local copy_action = if is_prev then nil else "copy:" .. tostring(emoji.char or "")

    return Zenith.Box({
        id = "launcher_emoji_" .. tostring(index),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = if is_selected then Theme.primary_container else "transparent",
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else "transparent",
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = copy_action,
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
                        border_color = if is_selected then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = emoji.char or "",
                                font_size = if is_compact then Theme.font.headline else Theme.font.display,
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
                                text = emoji.name or "",
                                font_size = Theme.font.body,
                                font_weight = if is_selected then "bold" else "medium",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = emoji.keywords or "",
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
                        gradient = if is_selected then Theme.gradient("accent") else nil,
                        border_radius = Theme.radius.xs,
                        border_width = if is_selected then 0 else 1,
                        border_color = if is_selected then nil else Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = "↵ COPIAR",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                font_family = Theme.mono,
                                color = if is_selected then Theme.on_primary else Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

function View.build_snippet_item(
    snippet: any,
    index: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number
): any
    local exec_action = if is_prev then nil else "cmd:" .. tostring(snippet.cmd or "")

    return Zenith.Box({
        id = "launcher_snippet_" .. tostring(index),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = if is_selected then Theme.primary_container else "transparent",
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else "transparent",
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = exec_action,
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
                        border_color = if is_selected then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = snippet.icon or "󰈮",
                                font_size = if is_compact then Theme.font.title else Theme.font.headline,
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
                                text = snippet.name or "",
                                font_size = Theme.font.body,
                                font_weight = if is_selected then "bold" else "medium",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = snippet.cmd or "",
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
                        padding = { horizontal = 6, vertical = 2 },
                        background = Theme.surface_container_low,
                        border_radius = Theme.radius.xs,
                        border_width = 1,
                        border_color = Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = "SNIPPET",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                color = Theme.text_muted,
                            }),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        padding = { horizontal = 6, vertical = 2 },
                        background = if is_selected then Theme.primary else Theme.surface,
                        gradient = if is_selected then Theme.gradient("accent") else nil,
                        border_radius = Theme.radius.xs,
                        border_width = if is_selected then 0 else 1,
                        border_color = if is_selected then nil else Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = "↵ RODAR",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                font_family = Theme.mono,
                                color = if is_selected then Theme.on_primary else Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

function View.build_unicode_item(
    uni: any,
    index: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number
): any
    local copy_action = if is_prev then nil else "copy:" .. tostring(uni.char or "")

    return Zenith.Box({
        id = "launcher_unicode_" .. tostring(index),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = if is_selected then Theme.primary_container else "transparent",
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else "transparent",
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = copy_action,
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
                        border_color = if is_selected then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = uni.char or "",
                                font_size = if is_compact then Theme.font.headline else Theme.font.display,
                                color = if is_selected then Theme.primary else Theme.text,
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
                                text = uni.name or "",
                                font_size = Theme.font.body,
                                font_weight = if is_selected then "bold" else "medium",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = string.format("%s • %s", tostring(uni.codepoint or ""), tostring(uni.category or "")),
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
                        gradient = if is_selected then Theme.gradient("accent") else nil,
                        border_radius = Theme.radius.xs,
                        border_width = if is_selected then 0 else 1,
                        border_color = if is_selected then nil else Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = "↵ COPIAR",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                font_family = Theme.mono,
                                color = if is_selected then Theme.on_primary else Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

function View.build_clipboard_item(
    item_or_text: any,
    index: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number
): any
    local item_id = if type(item_or_text) == "table" then tostring(item_or_text.id or index) else tostring(index)
    local item_text = if type(item_or_text) == "table"
        then (if item_or_text.is_image then "[imagem]" else string.gsub(tostring(item_or_text.text or ""), "%s+", " "))
        else tostring(item_or_text)
    local is_image = type(item_or_text) == "table" and item_or_text.is_image == true
    local copy_action: any = if is_prev then nil else "clipboard:copy:" .. item_id

    return Zenith.Box({
        id = "launcher_clip_" .. tostring(index),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = if is_selected then Theme.primary_container else "transparent",
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else "transparent",
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = copy_action,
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
                        border_color = if is_selected then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = if is_image then "󰋩" else "󰅌",
                                font_size = if is_compact then Theme.font.title else Theme.font.headline,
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
                                text = item_text,
                                font_size = Theme.font.body,
                                font_weight = if is_selected then "bold" else "medium",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = if is_image then "Imagem na área de transferência" else string.format("%d caracteres", #item_text),
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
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
                        gradient = if is_selected then Theme.gradient("accent") else nil,
                        border_radius = Theme.radius.xs,
                        border_width = if is_selected then 0 else 1,
                        border_color = if is_selected then nil else Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = "↵ COPIAR",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                font_family = Theme.mono,
                                color = if is_selected then Theme.on_primary else Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

function View.build_file_item(
    file_path: string,
    index: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number
): any
    local open_action: any = if is_prev then nil else function()
        pcall(Zenith.spawn, "xdg-open", { file_path }, 3000)
        pcall(Zenith.action, "popup:close")
    end
    local filename = string.match(file_path, "([^/]+)$") or file_path

    return Zenith.Box({
        id = "launcher_file_" .. tostring(index),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = if is_selected then Theme.primary_container else "transparent",
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else "transparent",
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = open_action,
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
                        border_color = if is_selected then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = "󰉋",
                                font_size = if is_compact then Theme.font.title else Theme.font.headline,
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
                                text = filename,
                                font_size = Theme.font.body,
                                font_weight = if is_selected then "bold" else "medium",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = file_path,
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
                        gradient = if is_selected then Theme.gradient("accent") else nil,
                        border_radius = Theme.radius.xs,
                        border_width = if is_selected then 0 else 1,
                        border_color = if is_selected then nil else Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = "↵ ABRIR",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                font_family = Theme.mono,
                                color = if is_selected then Theme.on_primary else Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

function View.build_system_item(
    entry: any,
    actionable_count: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number
): any
    local bg_color = if is_selected then Theme.primary_container else "transparent"
    local border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else "transparent"

    return Zenith.Box({
        id = (if is_prev then "launcher_preview_sys_" else "launcher_sys_") .. tostring(actionable_count),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = bg_color,
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = border_color,
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = if is_prev then nil else entry.action,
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
                        border_color = if is_selected then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = entry.icon or "󰒓",
                                font_size = if is_compact then Theme.font.title else Theme.font.headline,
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
                                text = entry.name or "Sistema",
                                font_size = Theme.font.body,
                                font_weight = if is_selected then "bold" else "semibold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = entry.description or "",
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
                        gradient = if is_selected then Theme.gradient("accent") else nil,
                        border_radius = Theme.radius.xs,
                        border_width = if is_selected then 0 else 1,
                        border_color = if is_selected then nil else Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = if is_selected then "↵ ABRIR" else "SISTEMA",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                font_family = Theme.mono,
                                color = if is_selected then Theme.on_primary else Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

function View.build_volume_item(
    item: any,
    actionable_count: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number
): any
    local bg_color = if is_selected then Theme.primary_container else "transparent"
    local border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else "transparent"

    return Zenith.Box({
        id = (if is_prev then "launcher_preview_vol_" else "launcher_vol_") .. tostring(actionable_count),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = bg_color,
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = border_color,
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = if is_prev then nil else item.action,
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
                        border_color = if is_selected then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = if item.is_mute then "󰝟" else "󰕾",
                                font_size = if is_compact then Theme.font.title else Theme.font.headline,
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
                                text = item.label or "Volume",
                                font_size = Theme.font.body,
                                font_weight = if is_selected then "bold" else "semibold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = item.desc or "Ajustar volume de áudio",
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
                        gradient = if is_selected then Theme.gradient("accent") else nil,
                        border_radius = Theme.radius.xs,
                        border_width = if is_selected then 0 else 1,
                        border_color = if is_selected then nil else Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = if is_selected then "↵ APLICAR" else "ÁUDIO",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                font_family = Theme.mono,
                                color = if is_selected then Theme.on_primary else Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

function View.build_brightness_item(
    item: any,
    actionable_count: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number
): any
    local bg_color = if is_selected then Theme.primary_container else "transparent"
    local border_color = if is_selected then Theme.alpha(Theme.primary, 0.65) else "transparent"

    return Zenith.Box({
        id = (if is_prev then "launcher_preview_bri_" else "launcher_bri_") .. tostring(actionable_count),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = bg_color,
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = border_color,
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = if is_prev then nil else item.action,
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
                        border_color = if is_selected then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = "󰃠",
                                font_size = if is_compact then Theme.font.title else Theme.font.headline,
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
                                text = item.label or "Brilho",
                                font_size = Theme.font.body,
                                font_weight = if is_selected then "bold" else "semibold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = item.desc or "Ajustar brilho da tela",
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
                        gradient = if is_selected then Theme.gradient("accent") else nil,
                        border_radius = Theme.radius.xs,
                        border_width = if is_selected then 0 else 1,
                        border_color = if is_selected then nil else Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = if is_selected then "↵ APLICAR" else "BRILHO",
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                font_family = Theme.mono,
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
