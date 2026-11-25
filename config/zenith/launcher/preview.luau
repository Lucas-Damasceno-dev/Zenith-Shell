--!strict
-- Zenith Launcher — Painel de Prévia Lateral (PreviewPanel)
-- Paridade com PreviewPanel.qml da Quickshell: metadados ricos, janelas ativas e ações rápidas

local Theme = Zenith.import("core/theme")
local Apps = Zenith.import("launcher/apps")
local Modes = Zenith.import("launcher/modes")
local Strings = Zenith.import("core/strings")

local Preview = {}

export type PreviewContext = {
    type: string, -- "app" | "window" | "calc" | "cmd" | "emoji" | "snippet" | "unicode" | "clipboard" | "file" | "web" | "volume" | "brightness" | "system"
    data: any,
    is_preview: boolean,
    matching_windows: { any }?, -- janelas abertas do app se houver
}

local function action_btn(id: string, icon: string, label: string, action: any, is_primary: boolean, is_prev: boolean): any
    local bg = if is_primary then Theme.primary else Theme.surface
    local fg = if is_primary then Theme.on_primary else Theme.text
    local border_color = if is_primary then Theme.primary else Theme.hairline
    local gradient = if is_primary then Theme.gradient("accent") else Theme.gradient("control")
    local shadow = if is_primary then Theme.glow(nil, 0.28) else nil

    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = 6,
        padding = { horizontal = 12, vertical = 6 },
        background = bg,
        gradient = gradient,
        shadow = shadow,
        border_width = 1,
        border_color = border_color,
        border_radius = Theme.radius.md,
        hover_background = if is_prev then nil else if is_primary then Theme.primary_container else Theme.surface_container_high,
        hover_border_color = if is_prev then nil else Theme.alpha(Theme.outline, 0.42),
        cursor = if is_prev then "default" else "pointer",
        on_click = if is_prev then nil else action,
        children = {
            Zenith.Text({
                text = icon,
                font_size = Theme.font.label,
                color = fg,
            }),
            Zenith.Text({
                text = label,
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = fg,
            }),
        },
    })
end

local function section_header(title: string): any
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        width = "100%",
        padding = { horizontal = 2, vertical = 2 },
        margin = { top = 4 },
        children = {
            Zenith.Text({
                text = title,
                font_size = Theme.font.caption,
                font_weight = "bold",
                letter_spacing = 0.06,
                color = Theme.text_muted,
            }),
        },
    })
end

function Preview.build_panel(ctx: PreviewContext): any
    local is_prev = ctx.is_preview
    local p_type = ctx.type
    local data = ctx.data

    local header_icon = "󰀻"
    local header_title = "Detalhes"
    local header_subtitle = "Selecione um item para ver detalhes"
    local badge_text = string.upper(p_type)
    local badge_color = Theme.primary

    local body_children: { any } = {}
    local footer_buttons: { any } = {}

    if p_type == "app" and data then
        header_icon = Apps.get_category_icon(data.categories, data.name, data.exec)
        header_title = data.name or "Aplicativo"
        header_subtitle = data.comment or data.description or "Aplicativo Desktop"
        badge_text = "APLICATIVO"
        badge_color = Theme.primary

        -- Exec block
        local exec_str = tostring(data.exec or "")
        table.insert(body_children, section_header("EXECUTÁVEL"))
        table.insert(body_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            padding = { horizontal = 10, vertical = 6 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            children = {
                Zenith.Text({
                    text = exec_str,
                    font_size = Theme.font.caption,
                    font_family = Theme.mono,
                    color = Theme.text_muted,
                    truncate = true,
                    flex_grow = 1,
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    padding = { horizontal = 6, vertical = 2 },
                    background = Theme.surface_variant,
                    border_radius = Theme.radius.xs,
                    hover_border_color = if is_prev then nil else Theme.alpha(Theme.outline, 0.42),
                    cursor = if is_prev then "default" else "pointer",
                    on_click = if is_prev then nil else "copy:" .. exec_str,
                    tooltip = "Copiar comando",
                    children = {
                        Zenith.Text({ text = "󰆏", font_size = Theme.font.caption, color = Theme.text }),
                    },
                }),
            },
        }))

        -- Categorias
        if data.categories and #data.categories > 0 then
            table.insert(body_children, section_header("CATEGORIAS"))
            local cat_chips: { any } = {}
            for _, c in ipairs(data.categories) do
                table.insert(cat_chips, Zenith.Box({
                    padding = { horizontal = 8, vertical = 2 },
                    background = Theme.surface_container_low,
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.full,
                    children = {
                        Zenith.Text({
                            text = tostring(c),
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                        }),
                    },
                }))
            end
            table.insert(body_children, Zenith.Box({
                direction = "row",
                wrap = "wrap",
                gap = 4,
                width = "100%",
                children = cat_chips,
            }))
        end

        -- Janelas Abertas do App
        if ctx.matching_windows and #ctx.matching_windows > 0 then
            table.insert(body_children, section_header(string.format("JANELAS ABERTAS (%d)", #ctx.matching_windows)))
            for _, win in ipairs(ctx.matching_windows) do
                table.insert(body_children, Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    padding = { horizontal = 8, vertical = 6 },
                    background = Theme.surface,
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.sm,
                    children = {
                        Zenith.Box({
                            direction = "column",
                            flex_grow = 1,
                            children = {
                                Zenith.Text({
                                    text = win.title or "Janela",
                                    font_size = Theme.font.caption,
                                    font_weight = "medium",
                                    color = Theme.text,
                                    truncate = true,
                                }),
                                Zenith.Text({
                                    text = string.format("WS %s • %s", tostring(win.workspace or 1), tostring(win.class or "")),
                                    font_size = Theme.font.caption,
                                    font_family = Theme.mono,
                                    color = Theme.text_muted,
                                }),
                            },
                        }),
                        Zenith.Box({
                            padding = { horizontal = 8, vertical = 4 },
                            background = Theme.primary_container,
                            border_radius = Theme.radius.xs,
                            cursor = if is_prev then "default" else "pointer",
                            on_click = if is_prev then nil else "focus:" .. tostring(win.address or ""),
                            children = {
                                Zenith.Text({
                                    text = "Focar",
                                    font_size = Theme.font.caption,
                                    font_weight = "bold",
                                    color = Theme.primary,
                                }),
                            },
                        }),
                    },
                }))
            end
        end

        -- Ações do aplicativo
        if data.actions and #data.actions > 0 then
            table.insert(body_children, section_header("AÇÕES DESKTOP"))
            for a_idx, act in ipairs(data.actions) do
                table.insert(body_children, Zenith.Box({
                    id = "preview_action_" .. tostring(a_idx),
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    width = "100%",
                    padding = { horizontal = 8, vertical = 6 },
                    background = Theme.surface,
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.sm,
                    hover_border_color = if is_prev then nil else Theme.alpha(Theme.outline, 0.42),
                    cursor = if is_prev then "default" else "pointer",
                    on_click = if is_prev then nil else "launch:" .. tostring(act.exec or ""),
                    children = {
                        Zenith.Text({ text = "󰘍", font_size = Theme.font.label, color = Theme.primary }),
                        Zenith.Text({
                            text = act.name or "Ação",
                            font_size = Theme.font.caption,
                            color = Theme.text,
                            truncate = true,
                            flex_grow = 1,
                        }),
                    },
                }))
            end
        end

        -- Footer buttons
        table.insert(footer_buttons, action_btn("btn_preview_launch", "󰐊", "Abrir", "launch:" .. exec_str, true, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_terminal", "󰞷", "Terminal", "cmd:foot -- " .. exec_str, false, is_prev))

    elseif p_type == "window" and data then
        header_icon = "󰖲"
        header_title = data.title or "Janela Hyprland"
        header_subtitle = string.format("Classe: %s • Endereço: %s", tostring(data.class or ""), tostring(data.address or ""))
        badge_text = "JANELA"
        badge_color = Theme.primary

        table.insert(body_children, section_header("DETALHES"))
        table.insert(body_children, Zenith.Box({
            direction = "column",
            gap = 6,
            width = "100%",
            padding = { horizontal = 10, vertical = 8 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            children = {
                Zenith.Text({ text = "Workspace: " .. tostring(data.workspace or 1), font_size = Theme.font.caption, font_family = Theme.mono, color = Theme.text }),
                Zenith.Text({ text = "Classe: " .. tostring(data.class or ""), font_size = Theme.font.caption, font_family = Theme.mono, color = Theme.text }),
                Zenith.Text({ text = "Status: " .. (if data.focused then "Focada no momento" else "Em segundo plano"), font_size = Theme.font.caption, color = Theme.text_muted }),
            },
        }))

        table.insert(footer_buttons, action_btn("btn_preview_focus", "󰖲", "Focar Janela", "focus:" .. tostring(data.address or ""), true, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_win_close", "󰅖", "Fechar Janela", "dispatch:closewindow:address:" .. tostring(data.address or ""), false, is_prev))

    elseif p_type == "calc" and data then
        header_icon = "󰪚"
        header_title = "Resultado do Cálculo"
        header_subtitle = "Calculadora e conversões"
        badge_text = "CÁLCULO"
        badge_color = Theme.warning

        local calc_val = tostring(data.str or data.value or "")
        table.insert(body_children, Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            width = "100%",
            padding = { horizontal = 12, vertical = 20 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Text({
                    text = calc_val,
                    font_size = 24,
                    font_weight = "bold",
                    font_family = Theme.mono,
                    letter_spacing = -0.02,
                    color = Theme.primary,
                }),
                Zenith.Text({
                    text = "Valor avaliado",
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                }),
            },
        }))

        table.insert(footer_buttons, action_btn("btn_preview_calc_copy", "󰆏", "Copiar Resultado", "copy:" .. calc_val, true, is_prev))

    elseif p_type == "cmd" and data then
        header_icon = "󰞷"
        header_title = "Comando Shell"
        header_subtitle = "Executar via terminal ou em background"
        badge_text = "COMANDO"
        badge_color = Theme.error

        local cmd_str = tostring(data.cmd or data.str or "")
        local is_dang = Modes.is_dangerous_command(cmd_str)

        if is_dang then
            table.insert(body_children, Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                width = "100%",
                padding = { horizontal = 10, vertical = 8 },
                background = Theme.alpha(Theme.error, 0.15),
                border_width = 1,
                border_color = Theme.error,
                border_radius = Theme.radius.sm,
                children = {
                    Zenith.Text({ text = "󰀪", font_size = 18, color = Theme.error }),
                    Zenith.Text({
                        text = "Atenção: comando com padrão de risco! Verifique com cuidado.",
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.error,
                        flex_grow = 1,
                    }),
                },
            }))
        end

        table.insert(body_children, section_header("LINHA DE COMANDO"))
        table.insert(body_children, Zenith.Box({
            width = "100%",
            padding = { horizontal = 10, vertical = 8 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            children = {
                Zenith.Text({
                    text = cmd_str,
                    font_size = Theme.font.caption,
                    font_family = Theme.mono,
                    color = Theme.text,
                    truncate = true,
                }),
            },
        }))

        table.insert(footer_buttons, action_btn("btn_preview_cmd_run", "󰐊", "Executar", "cmd:" .. cmd_str, not is_dang, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_cmd_term", "󰞷", "Terminal", "cmd:foot -- bash -lc " .. Strings.shell_quote(cmd_str), is_dang, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_cmd_copy", "󰆏", "Copiar", "copy:" .. cmd_str, false, is_prev))

    elseif p_type == "emoji" and data then
        header_icon = "󰞅"
        header_title = data.name or "Emoji"
        header_subtitle = data.keywords or "Emoji"
        badge_text = "EMOJI"
        badge_color = Theme.warning

        table.insert(body_children, Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            width = "100%",
            padding = { horizontal = 12, vertical = 24 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Text({
                    text = data.char or "😀",
                    font_size = 48,
                }),
                Zenith.Text({
                    text = data.name or "",
                    font_size = Theme.font.body,
                    font_weight = "bold",
                    color = Theme.text,
                }),
            },
        }))

        table.insert(footer_buttons, action_btn("btn_preview_emoji_copy", "󰆏", "Copiar Emoji", "copy:" .. (data.char or ""), true, is_prev))

    elseif p_type == "snippet" and data then
        header_icon = data.icon or "󰈮"
        header_title = data.name or "Snippet"
        header_subtitle = data.tags or "Comando rápido do sistema"
        badge_text = "SNIPPET"
        badge_color = Theme.primary

        table.insert(body_children, section_header("COMANDO DO SISTEMA"))
        table.insert(body_children, Zenith.Box({
            width = "100%",
            padding = { horizontal = 10, vertical = 8 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            children = {
                Zenith.Text({
                    text = data.cmd or "",
                    font_size = Theme.font.caption,
                    font_family = Theme.mono,
                    color = Theme.text,
                    truncate = true,
                }),
            },
        }))

        table.insert(footer_buttons, action_btn("btn_preview_snip_exec", "󰐊", "Executar", "cmd:" .. (data.cmd or ""), true, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_snip_term", "󰞷", "Terminal", "cmd:foot -- bash -lc " .. Strings.shell_quote(data.cmd or ""), false, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_snip_copy", "󰆏", "Copiar", "copy:" .. (data.cmd or ""), false, is_prev))

    elseif p_type == "unicode" and data then
        header_icon = "󰬚"
        header_title = data.name or "Símbolo Unicode"
        header_subtitle = string.format("%s • %s", tostring(data.codepoint or ""), tostring(data.category or ""))
        badge_text = "UNICODE"
        badge_color = Theme.primary

        table.insert(body_children, Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            width = "100%",
            padding = { horizontal = 12, vertical = 24 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Text({
                    text = data.char or "",
                    font_size = 48,
                    color = Theme.primary,
                }),
                Zenith.Text({
                    text = data.codepoint or "",
                    font_size = Theme.font.body,
                    font_weight = "bold",
                    font_family = Theme.mono,
                    color = Theme.text,
                }),
            },
        }))

        table.insert(footer_buttons, action_btn("btn_preview_uni_copy", "󰆏", "Copiar Símbolo", "copy:" .. (data.char or ""), true, is_prev))

    elseif p_type == "web" and data then
        header_icon = "󰖟"
        header_title = "Busca Web"
        header_subtitle = data.engine or "Navegador"
        badge_text = "WEB"
        badge_color = Theme.success

        table.insert(body_children, section_header("CONSULTA"))
        table.insert(body_children, Zenith.Box({
            width = "100%",
            padding = { horizontal = 10, vertical = 8 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            children = {
                Zenith.Text({
                    text = data.query or "",
                    font_size = Theme.font.caption,
                    color = Theme.text,
                    truncate = true,
                }),
            },
        }))

        table.insert(footer_buttons, action_btn("btn_preview_web_search", "󰖟", "Pesquisar", "open:" .. (data.url or ""), true, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_web_copy", "󰆏", "Copiar URL", function() Zenith.spawn("wl-copy", { tostring(data.url or "") }, 2000) end, false, is_prev))

    elseif p_type == "clipboard" and data then
        header_icon = if type(data) == "table" and data.is_image then "󰋩" else "󰅌"
        header_title = "Área de Transferência"
        local clip_text = if type(data) == "table"
            then (if data.is_image then "[imagem]" else string.gsub(tostring(data.text or ""), "%s+", " "))
            else tostring(data)
        local item_id = if type(data) == "table" then tostring(data.id or "") else ""
        header_subtitle = if type(data) == "table" and data.is_image then "Imagem copiada" else string.format("%d caracteres", #clip_text)
        badge_text = "CLIPBOARD"
        badge_color = Theme.primary

        table.insert(body_children, section_header("CONTEÚDO"))
        table.insert(body_children, Zenith.Box({
            width = "100%",
            padding = { horizontal = 10, vertical = 8 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            children = {
                Zenith.Text({
                    text = clip_text,
                    font_size = Theme.font.caption,
                    color = Theme.text,
                    truncate = true,
                }),
            },
        }))

        local copy_action: any = if #item_id > 0 then ("clipboard:copy:" .. item_id) else function()
            pcall(Zenith.spawn, "wl-copy", { clip_text }, 3000)
        end
        table.insert(footer_buttons, action_btn("btn_preview_clip_copy", "󰅍", "Copiar", copy_action, true, is_prev))

    elseif (p_type == "file" or p_type == "recentFiles" or p_type == "recentProjects") and data then
        local file_path = tostring(data.path or data)
        local filename = string.match(file_path, "([^/]+)$") or file_path
        header_icon = if p_type == "recentProjects" then "󰗊" else "󰉋"
        header_title = filename
        header_subtitle = file_path
        badge_text = if p_type == "recentProjects" then "PROJETO" else "ARQUIVO"
        badge_color = Theme.primary

        table.insert(body_children, section_header("CAMINHO COMPLETO"))
        table.insert(body_children, Zenith.Box({
            width = "100%",
            padding = { horizontal = 10, vertical = 8 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            children = {
                Zenith.Text({
                    text = file_path,
                    font_size = Theme.font.caption,
                    font_family = Theme.mono,
                    color = Theme.text,
                    truncate = true,
                }),
            },
        }))

        local open_safe: any = function()
            pcall(Zenith.spawn, "xdg-open", { file_path }, 3000)
            pcall(Zenith.action, "popup:close")
        end
        local copy_safe: any = function()
            pcall(Zenith.spawn, "wl-copy", { file_path }, 3000)
        end
        local term_safe: any = function()
            pcall(Zenith.spawn, "foot", { "-D", file_path }, 3000)
            pcall(Zenith.action, "popup:close")
        end

        table.insert(footer_buttons, action_btn("btn_preview_file_open", "󰐊", "Abrir", open_safe, true, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_file_term", "󰞷", "Terminal", term_safe, false, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_file_copy", "󰆏", "Copiar Caminho", copy_safe, false, is_prev))

    elseif p_type == "volume" and data then
        header_icon = if data.is_mute then "󰝟" else "󰕾"
        header_title = data.label or "Controle de Volume"
        header_subtitle = data.desc or "Saída de áudio padrão do sistema"
        badge_text = "ÁUDIO"
        badge_color = Theme.primary

        table.insert(body_children, section_header("NÍVEIS DE VOLUME"))
        local vol_levels = {
            { label = "25%", action = "audio:set_volume:25" },
            { label = "50%", action = "audio:set_volume:50" },
            { label = "75%", action = "audio:set_volume:75" },
            { label = "100%", action = "audio:set_volume:100" },
        }
        local level_boxes: { any } = {}
        for _, lvl in ipairs(vol_levels) do
            table.insert(level_boxes, action_btn("btn_preview_vol_" .. lvl.label, "󰕾", lvl.label, lvl.action, false, is_prev))
        end
        table.insert(body_children, Zenith.Box({
            direction = "row",
            wrap = "wrap",
            gap = 6,
            width = "100%",
            children = level_boxes,
        }))

        table.insert(footer_buttons, action_btn("btn_preview_vol_apply", "󰕾", "Aplicar", data.action, true, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_vol_mute", "󰝟", "Mute", "audio:toggle_mute", false, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_vol_panel", "󰓃", "Mixer", "popup:toggle:Audio", false, is_prev))

    elseif p_type == "brightness" and data then
        header_icon = "󰃠"
        header_title = data.label or "Brilho da Tela"
        header_subtitle = data.desc or "Painel e iluminação da tela"
        badge_text = "BRILHO"
        badge_color = Theme.warning

        table.insert(body_children, section_header("NÍVEIS DE BRILHO"))
        local bri_levels = {
            { label = "25%", action = "brightness:set:25" },
            { label = "50%", action = "brightness:set:50" },
            { label = "75%", action = "brightness:set:75" },
            { label = "100%", action = "brightness:set:100" },
        }
        local bri_boxes: { any } = {}
        for _, lvl in ipairs(bri_levels) do
            table.insert(bri_boxes, action_btn("btn_preview_bri_" .. lvl.label, "󰃠", lvl.label, lvl.action, false, is_prev))
        end
        table.insert(body_children, Zenith.Box({
            direction = "row",
            wrap = "wrap",
            gap = 6,
            width = "100%",
            children = bri_boxes,
        }))

        table.insert(footer_buttons, action_btn("btn_preview_bri_apply", "󰃠", "Aplicar", data.action, true, is_prev))
        table.insert(footer_buttons, action_btn("btn_preview_bri_panel", "󰒓", "Central", "popup:toggle:ControlCenter", false, is_prev))

    elseif p_type == "system" and data then
        header_icon = data.icon or "󰒓"
        header_title = data.name or "Atalho do Sistema"
        header_subtitle = data.description or "Configuração e controle"
        badge_text = "SISTEMA"
        badge_color = Theme.primary

        table.insert(body_children, section_header("DESCRIÇÃO"))
        table.insert(body_children, Zenith.Box({
            padding = { horizontal = 10, vertical = 8 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            width = "100%",
            children = {
                Zenith.Text({
                    text = data.description or "",
                    font_size = Theme.font.body,
                    color = Theme.text,
                }),
            },
        }))

        table.insert(footer_buttons, action_btn("btn_preview_sys_open", data.icon or "󰐊", "Abrir Painel", data.action, true, is_prev))

    else
        table.insert(body_children, Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            width = "100%",
            padding = { horizontal = 12, vertical = 32 },
            children = {
                Zenith.Text({ text = "󰀻", font_size = 36, color = Theme.text_muted }),
                Zenith.Text({ text = "Selecione um item", font_size = Theme.font.body, color = Theme.text_muted }),
            },
        }))
    end

    return Zenith.Box({
        id = "launcher_preview_panel",
        direction = "column",
        width = 340,
        height = "100%",
        background = Theme.alpha(Theme.surface_container_high, if Theme.is_dark then 0.72 else 0.88),
        gradient = Theme.gradient("glass"),
        inner_highlight = Theme.specular,
        border_width = 1,
        border_color = Theme.alpha(Theme.primary, if Theme.is_dark then 0.22 else 0.30),
        border_radius = Theme.radius.xl,
        padding = { horizontal = 14, top = 14, bottom = 14 },
        gap = 10,
        children = {
            -- Header
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 12,
                width = "100%",
                padding = { horizontal = 8, vertical = 6 },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.lg,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        width = 44,
                        height = 44,
                        flex_shrink = 0,
                        background = Theme.primary_container,
                        gradient = Theme.gradient("sheen"),
                        border_width = 1,
                        border_color = Theme.alpha(Theme.primary, 0.30),
                        border_radius = Theme.radius.md,
                        children = {
                            if p_type == "app" and data and type(data.icon) == "string" and #data.icon > 0 then
                                Zenith.Image({
                                    src = data.icon,
                                    width = 28,
                                    height = 28,
                                    border_radius = Theme.radius.sm,
                                    object_fit = "cover",
                                })
                            else
                                Zenith.Text({
                                    text = header_icon,
                                    font_size = Theme.font.display,
                                    color = Theme.primary,
                                }),
                        },
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = 2,
                        flex_grow = 1,
                        -- min_width = 0: deixa o título encolher (com "…") em vez de empurrar o selo para fora
                        flex_shrink = 1,
                        min_width = 0,
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                width = "100%",
                                gap = 6,
                                children = {
                                    Zenith.Text({
                                        text = header_title,
                                        font_family = "Inter Display",
                                        font_size = Theme.font.title,
                                        font_weight = "bold",
                                        letter_spacing = -0.015,
                                        color = Theme.text,
                                        truncate = true,
                                        flex_grow = 1,
                                    }),
                                    Zenith.Box({
                                        flex_shrink = 0,
                                        padding = { horizontal = 6, vertical = 2 },
                                        background = Theme.alpha(badge_color, 0.15),
                                        border_radius = Theme.radius.xs,
                                        children = {
                                            Zenith.Text({
                                                text = badge_text,
                                                font_size = Theme.font.caption,
                                                font_weight = "bold",
                                                color = badge_color,
                                            }),
                                        },
                                    }),
                                },
                            }),
                            Zenith.Text({
                                text = header_subtitle,
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                                truncate = true,
                            }),
                        },
                    }),
                },
            }),

            -- Scrollable Body
            Zenith.Box({
                id = "launcher_preview_body_scroll",
                direction = "column",
                width = "100%",
                flex_grow = 1,
                flex_basis = 0,
                min_height = 0,
                overflow = "scroll",
                scroll_id = "launcher_preview_body_scroll",
                gap = 8,
                children = body_children,
            }),

            -- Footer Actions
            if #footer_buttons > 0 then
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "flex_end",
                    wrap = "wrap",
                    gap = 8,
                    width = "100%",
                    padding = { top = 6 },
                    border_width = 0,
                    children = footer_buttons,
                })
            else nil,
        },
    })
end

return Preview
