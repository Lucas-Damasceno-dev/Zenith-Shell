--!strict
-- Zenith Desktop Shell — Componentes compartilhados das páginas de configuração de widgets
-- Mesmo visual das páginas Hora e Data / Telemetria, sem repetir centenas de linhas por página.
-- Tokens tipográficos para ícones: mapeamento pelo token ≥ tamanho original (11->label, 12->body, 13/14->title, 15->headline)

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Widgets = Zenith.import("bar/widgets")
local Actions = Zenith.import("core/actions")
local Geometry = Zenith.import("settings/geometry")

export type ChipOption = { value: any, label: string, hint: string?, id: string? }

local C = {}

-- Copia filhos em ordem de índice pulando buracos (`if c then X else nil` no meio da lista),
-- como o parser do engine faz; ipairs pararia no 1º nil e descartaria o resto da página
local function append_present(dst: { any }, src: { any })
    local keys: { number } = {}
    for k in pairs(src) do
        if type(k) == "number" then
            table.insert(keys, k)
        end
    end
    table.sort(keys)
    for _, k in ipairs(keys) do
        table.insert(dst, src[k])
    end
end

-- Largura útil da área de conteúdo calculada de forma responsiva conforme o monitor
local function content_width(): number
    local ok, geom = pcall(Geometry.current)
    if ok and type(geom) == "table" and type(geom.content_width) == "number" then
        return geom.content_width
    end
    return Geometry.calculate().content_width
end

function C.content_width(): number
    return content_width()
end

local SECTION_NAMES = { left = "Esquerda", center = "Centro", right = "Direita" }

-- Widget da página em renderização (settings/init define pela categoria do registro): C.page acrescenta
-- o cartão comum de estilo e ações desse widget ao final, sem cada página precisar declará-lo
local context_widget: string? = nil

function C.set_widget_context(widget_id: string?)
    context_widget = widget_id
end

-- Raiz rolável com cabeçalho editorial Atelier Pure (orgânico e compacto)
function C.page(id: string, title: string, subtitle: string?, children: { any })
    local title_font = (Theme :: any).display_font or Theme.font_ui or "Inter Display"
    local header_children: { any } = {
        Zenith.Text({ text = title, font_family = title_font, font_size = Theme.font.display, font_weight = "regular", color = Theme.text }),
    }
    if type(subtitle) == "string" and subtitle ~= "" then
        table.insert(header_children, Zenith.Text({ text = subtitle, font_size = Theme.font.label, color = Theme.text_muted, wrap = true }))
    end
    local content: { any } = {
        Zenith.Box({
            direction = "column",
            gap = 3,
            width = "100%",
            max_width = content_width(),
            padding = { bottom = 4 },
            children = header_children,
        }),
    }
    append_present(content, children)
    if context_widget then
        table.insert(content, C.widget_options(context_widget))
    end
    local root = Zenith.Box({
        id = id,
        direction = "column",
        width = "100%",
        flex_grow = 1,
        flex_basis = 0,
        overflow = "scroll",
        scroll_id = id,
        transition = { key = id, kind = "slide" },
        gap = 10,
        padding = { horizontal = 0, top = 0, bottom = 24 },
        children = content,
    })
    if Theme.reduced_motion then
        (root :: any).transition = nil
    end
    return root
end

-- Banner de amostra: renderiza o próprio componente da barra (zero duplicação de lógica visual)
function C.preview(id: string, widget_id: string, subtitle: string?)
    local def = Widgets.get(widget_id)
    local node: any = nil
    if def then
        local ok, mod = pcall(Zenith.import, def.module)
        if ok and type(mod) == "function" then
            local ok2, rendered = pcall(mod, { widget_bg = true }, widget_id)
            if ok2 then
                node = rendered
            end
        end
    end
    local enabled = Store.get("bar." .. widget_id .. ".enabled", true) ~= false
    local title_text = if type(subtitle) == "string" and subtitle ~= ""
        then "Prévia • " .. subtitle
        else "Prévia"
    return Zenith.Box({
        id = id,
        direction = "column",
        align_items = "center",
        justify_content = "center",
        width = "100%",
        max_width = content_width(),
        height = 76,
        overflow = "hidden",
        gap = 6,
        padding = { horizontal = 14, vertical = 8 },
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.lg,
        children = {
            Zenith.Text({ id = id .. "_title", text = title_text, font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            if enabled and node then node else Zenith.Text({
                text = "Widget oculto ou indisponível",
                font_size = Theme.font.label,
                color = Theme.text_muted,
            }),
        },
    })
end

-- Seção editorial Atelier (compacta: fio de cabelo 1px + fundo transparente)
function C.section(title: string, desc: string?, children: { any })
    local header_children: { any } = {
        Zenith.Text({ text = title, font_size = Theme.font.body, font_weight = "semibold", color = Theme.text }),
    }
    if type(desc) == "string" and desc ~= "" then
        table.insert(header_children, Zenith.Text({ text = desc, font_size = Theme.font.caption, color = Theme.text_muted, wrap = true }))
    end
    local content: { any } = {
        Zenith.Box({ width = "100%", height = 1, background = Theme.hairline }),
        Zenith.Box({
            direction = "column",
            gap = 1,
            width = "100%",
            padding = { top = 5, bottom = 0 },
            children = header_children,
        }),
    }
    append_present(content, children)
    return Zenith.Box({
        direction = "column",
        gap = 6,
        width = "100%",
        max_width = content_width(),
        padding = { horizontal = 0, top = 0, bottom = 2 },
        background = "transparent",
        border_width = 0,
        children = content,
    })
end

function C.row(children: { any })
    return Zenith.Box({ direction = "row", gap = 8, width = "100%", children = children })
end

-- Cabeçalho "Exibição" + botão Na barra/Oculto + alocação atual
function C.enable_card(widget_id: string, desc: string?)
    local key = "bar." .. widget_id .. ".enabled"
    local def = Widgets.get(widget_id)
    local default_on = if def then def.default_enabled ~= false else true
    local enabled = Store.get(key, default_on) ~= false
    local placement_text = ""
    if def then
        local _, pos, slot = Widgets.placement(def)
        placement_text = string.format("%s • Vaga %d", SECTION_NAMES[pos] or pos, slot)
    end

    return C.section("Exibição", desc, {
        C.row({
            Zenith.Box({
                id = "toggle_" .. widget_id .. "_enabled",
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = 160,
                height = Theme.control.height,
                background = if enabled then Theme.primary_container else Theme.surface,
                border_width = 1,
                border_color = if enabled then Theme.alpha(Theme.primary, 0.6) else Theme.hairline,
                border_radius = Theme.radius.md,
                hover_border_color = if enabled then nil else Theme.outline,
                cursor = "pointer",
                on_click = function()
                    Store.set(key, not enabled)
                end,
                children = {
                    Zenith.Text({
                        text = if enabled then "󰄲 Na barra" else "󰄱 Oculto",
                        font_size = Theme.font.label,
                        font_weight = "bold",
                        color = if enabled then Theme.primary else Theme.text_muted,
                    }),
                },
            }),
            Zenith.Box({
                id = "btn_" .. widget_id .. "_goto_placement",
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                flex_grow = 1,
                height = Theme.control.height,
                padding = { horizontal = 10, vertical = 4 },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                hover_border_color = Theme.outline,
                cursor = "pointer",
                on_click = function()
                    Store.set("ui.settings.bar_tab", "clusters")
                    Store.set("ui.settings.category", "bar")
                end,
                children = {
                    Zenith.Text({ text = placement_text, font_size = Theme.font.caption, color = Theme.text }),
                    Zenith.Text({ text = "Barra › Clusters 󰅂", font_size = Theme.font.caption, font_weight = "bold", color = Theme.primary }),
                },
            }),
        }),
    })
end

-- Toggle booleano estilo Atelier (célula compacta + switch orgânico)
function C.toggle(id: string, key: string, default_val: boolean, icon: string, label: string, hint: string?, on_change: ((boolean) -> ())?)
    hint = if type(hint) == "string" and hint ~= "" then hint else nil
    local value = Store.get(key, default_val)
    local on = if default_val then value ~= false else value == true
    local text: { any } = {
        Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = "medium", color = Theme.text, truncate = true }),
    }
    if hint then
        table.insert(text, Zenith.Text({ text = hint, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }))
    end
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        gap = 8,
        flex_grow = 1,
        flex_basis = 0,
        min_width = 0,
        height = if hint then 38 else 30,
        padding = { horizontal = 8, vertical = 3 },
        background = "transparent",
        border_width = 0,
        border_radius = Theme.radius.md,
        hover_background = Theme.surface_container_low,
        cursor = "pointer",
        tooltip = if hint then (label .. "\n" .. hint) else nil,
        on_click = function()
            if on_change then
                on_change(not on)
            else
                Store.set(key, not on)
            end
        end,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                children = {
                    Zenith.Text({ text = icon, font_size = Theme.font.body, color = if on then Theme.primary else Theme.text_muted }),
                    Zenith.Box({ direction = "column", align_items = "flex_start", gap = 1, flex_grow = 1, flex_basis = 0, min_width = 0, children = text }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = if on then "flex_end" else "flex_start",
                width = 34,
                height = 18,
                padding = { horizontal = 2, vertical = 2 },
                background = if on then Theme.primary else Theme.surface_container_high,
                border_width = 1,
                border_color = if on then Theme.primary else Theme.hairline,
                border_radius = Theme.radius.full,
                transition = if Theme.reduced_motion then nil else { key = tostring(on), kind = "fade" },
                children = {
                    Zenith.Box({
                        width = 12,
                        height = 12,
                        background = if on then Theme.on_primary else Theme.text_muted,
                        border_radius = Theme.radius.full,
                    }),
                },
            }),
        },
    })
end

-- Botão de ação Atelier (`accent` = destaque sólido principal)
function C.button(id: string, icon: string, label: string, on_click: any, accent: boolean?)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = 6,
        min_width = 0,
        overflow = "hidden",
        height = Theme.control.height_sm,
        padding = { horizontal = 8, vertical = 2 },
        background = if accent then Theme.primary else Theme.surface_container_low,
        border_width = 1,
        border_color = if accent then Theme.primary else Theme.hairline,
        border_radius = Theme.radius.md,
        hover_background = if accent then nil else Theme.surface,
        hover_border_color = if accent then nil else Theme.outline,
        cursor = "pointer",
        on_click = on_click,
        children = {
            Zenith.Text({ text = icon, font_size = Theme.font.body, color = if accent then Theme.on_primary else Theme.primary }),
            Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = "semibold", color = if accent then Theme.on_primary else Theme.text, truncate = true }),
        },
    })
end

-- Botão compacto somente ícone para ações rápidas
function C.icon_button(id: string, icon: string, tooltip: string?, on_click: any, accent: boolean?)
    local tip: string? = if type(tooltip) == "string" and tooltip ~= "" then tooltip else nil
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = Theme.control.height_sm,
        height = Theme.control.height_sm,
        border_radius = Theme.radius.md,
        tooltip = tip,
        background = if accent then Theme.primary else Theme.surface_container_low,
        border_width = 1,
        border_color = if accent then Theme.primary else Theme.hairline,
        hover_background = if accent then nil else Theme.surface,
        hover_border_color = if accent then nil else Theme.outline,
        cursor = "pointer",
        on_click = on_click,
        children = {
            Zenith.Text({
                text = icon,
                font_size = Theme.font.body,
                color = if accent then Theme.on_primary else Theme.text,
            }),
        },
    })
end

-- Linha horizontal compacta (rótulo + hint opcional à esquerda, controle à direita)
function C.inline_row(label: string, hint: string?, control: any)
    local text_children: { any } = {
        Zenith.Text({
            text = label,
            font_size = Theme.font.label,
            font_weight = "medium",
            color = Theme.text,
            truncate = true,
        }),
    }
    if type(hint) == "string" and hint ~= "" then
        table.insert(text_children, Zenith.Text({
            text = hint,
            font_size = Theme.font.caption,
            color = Theme.text_muted,
            wrap = true,
        }))
    end

    return Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        gap = 12,
        width = "100%",
        padding = { vertical = 3, horizontal = 4 },
        children = {
            Zenith.Box({
                direction = "column",
                gap = 1,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 140,
                children = text_children,
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                flex_shrink = 0,
                children = { control },
            }),
        },
    })
end

-- Sanfona retrátil estilo Atelier para agrupar controles secundários
function C.accordion(id: string, title: string, summary: string?, default_open: boolean?, children: { any })
    local is_open = Store.get("ephemeral:settings.acc." .. id, default_open == true) == true
    local left_items: { any } = {
        Zenith.Text({
            text = title,
            font_size = Theme.font.body,
            font_weight = "semibold",
            color = Theme.text,
            truncate = true,
        }),
    }
    if not is_open and type(summary) == "string" and summary ~= "" then
        table.insert(left_items, Zenith.Text({
            text = summary,
            font_size = Theme.font.caption,
            color = Theme.text_muted,
            truncate = true,
        }))
    end

    local acc_children: { any } = {
        Zenith.Box({ width = "100%", height = 1, background = Theme.hairline }),
        Zenith.Box({
            id = "acc_header_" .. id,
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = 30,
            padding = { horizontal = 6, vertical = 2 },
            border_radius = Theme.radius.md,
            hover_background = Theme.surface_container_low,
            cursor = "pointer",
            on_click = function()
                Store.set("ephemeral:settings.acc." .. id, not is_open)
            end,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    flex_grow = 1,
                    min_width = 0,
                    children = left_items,
                }),
                Zenith.Text({
                    text = if is_open then "▾" else "▸",
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                }),
            },
        }),
    }

    if is_open then
        local body: { any } = {}
        append_present(body, children)
        table.insert(acc_children, Zenith.Box({
            id = "acc_body_" .. id,
            direction = "column",
            gap = 8,
            width = "100%",
            padding = { top = 6, left = 6 },
            children = body,
        }))
    end

    return Zenith.Box({
        id = id,
        direction = "column",
        gap = 2,
        width = "100%",
        children = acc_children,
    })
end

-- Ajuste numérico: − valor + e atalhos rápidos (chips com os valores mais usados)
function C.stepper(id: string, label: string, icon: string, value: number, min_v: number, max_v: number, step: number, quick: { number }?, on_change: (number) -> (), fmt: ((number) -> string)?)
    local v = math.max(min_v, math.min(max_v, tonumber(value) or min_v))
    local val_str = if fmt then fmt(v) else tostring(v)
    local function step_btn(suffix: string, glyph: string, target: number)
        local enabled = target ~= v
        return Zenith.Box({
            id = id .. suffix,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            width = 32,
            height = 32,
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.full,
            hover_border_color = if enabled then Theme.outline else nil,
            cursor = if enabled then "pointer" else nil,
            on_click = if enabled then function() on_change(target) end else nil,
            children = { Zenith.Text({ text = glyph, font_size = Theme.font.title, color = if enabled then Theme.text else Theme.border }) },
        })
    end
    local chips: { any } = {}
    for _, q in ipairs(quick or {}) do
        local selected = q == v
        table.insert(chips, Zenith.Box({
            id = id .. "_quick_" .. tostring(q),
            direction = "row",
            align_items = "center",
            justify_content = "center",
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = 24,
            background = if selected then Theme.primary else "transparent",
            border_width = 1,
            border_color = if selected then Theme.primary else Theme.hairline,
            border_radius = Theme.radius.full,
            hover_border_color = if selected then nil else Theme.outline,
            cursor = "pointer",
            on_click = function() on_change(q) end,
            children = {
                Zenith.Text({ text = if fmt then fmt(q) elseif q >= 999 then "∞" else tostring(q), font_size = Theme.font.caption, font_family = Theme.mono, font_weight = if selected then "bold" else "medium", color = if selected then Theme.on_primary else Theme.text_muted }),
            },
        }))
    end
    local rows: { any } = {
        Zenith.Box({ direction = "row", align_items = "center", justify_content = "space_between", width = "100%", min_height = 32, children = {
            Zenith.Box({ direction = "row", align_items = "center", gap = 8, flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                Zenith.Text({ text = icon, font_size = Theme.font.title, color = Theme.primary }),
                Zenith.Text({ text = label, font_size = Theme.font.body, font_weight = "medium", color = Theme.text, truncate = true }),
            } }),
            Zenith.Box({ direction = "row", align_items = "center", gap = 6, height = 32, children = {
                step_btn("_dec", "−", math.floor(math.max(min_v, v - step) * 1000 + 0.5) / 1000),
                Zenith.Box({ width = 46, height = 32, align_items = "center", justify_content = "center", children = {
                    Zenith.Text({ text = val_str, font_size = Theme.font.body, font_family = Theme.mono, font_weight = "bold", color = Theme.text }),
                } }),
                step_btn("_inc", "+", math.floor(math.min(max_v, v + step) * 1000 + 0.5) / 1000),
            } }),
        } }),
    }
    if #chips > 0 then
        table.insert(rows, Zenith.Box({ direction = "row", gap = 4, width = "100%", children = chips }))
    end
    return Zenith.Box({
        id = id,
        direction = "column",
        gap = 8,
        flex_grow = 1,
        flex_basis = 0,
        min_width = 0,
        padding = { horizontal = 12, vertical = 10 },
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.lg,
        children = rows,
    })
end

-- Grade de N colunas iguais (linhas de `per_row` itens)
function C.grid(items: { any }, per_row: number)
    local rows: { any } = {}
    local row: { any } = {}
    for _, item in ipairs(items) do
        table.insert(row, item)
        if #row == per_row then
            table.insert(rows, C.row(row))
            row = {}
        end
    end
    if #row > 0 then
        while #row < per_row do
            table.insert(row, Zenith.Box({ flex_grow = 1, flex_basis = 0, min_width = 0, height = 0 }))
        end
        table.insert(rows, C.row(row))
    end
    return Zenith.Box({ direction = "column", gap = 10, width = "100%", children = rows })
end

-- Grupo de chips de escolha única (mesmo visual de chip_mem_format_*)
-- `options` é { ChipOption }; anotado como { any } porque literais mistos (com/sem hint) não unificam
function C.chips(id_prefix: string, key: string, default_val: any, options: { any })
    local current = Store.get(key, default_val)
    local has_hints = false
    for _, opt in ipairs(options) do
        if type(opt.hint) == "string" and opt.hint ~= "" then
            has_hints = true
            break
        end
    end
    local items: { any } = {}
    for _, opt in ipairs(options) do
        local selected = current == opt.value
        local value = opt.value
        local opt_hint: string? = if type(opt.hint) == "string" and opt.hint ~= "" then opt.hint else nil
        local labels: { any } = {
            Zenith.Text({
                text = opt.label,
                font_size = Theme.font.caption,
                font_weight = if selected then "bold" else "medium",
                color = if selected then (if opt_hint then Theme.primary else Theme.on_primary) else Theme.text,
                truncate = true,
            }),
        }
        if opt_hint then
            table.insert(labels, Zenith.Text({
                text = opt_hint,
                font_size = Theme.font.caption,
                color = if selected then Theme.primary else Theme.text_muted,
                truncate = true,
            }))
        end
        local content_box = Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 2,
            width = "100%",
            min_width = 0,
            children = labels,
        })
        table.insert(items, Zenith.Box({
            id = opt.id or (id_prefix .. tostring(opt.value)),
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 2,
            flex_grow = if opt_hint then 1 else 0,
            flex_basis = if opt_hint then 0 else nil,
            min_width = if opt_hint then 0 else nil,
            overflow = "hidden",
            height = if opt_hint then 34 else 24,
            padding = { horizontal = if opt_hint then 8 else 10, vertical = 2 },
            background = if selected then (if opt_hint then Theme.primary_container else Theme.primary) else "transparent",
            border_width = 1,
            border_color = if selected then (if opt_hint then Theme.alpha(Theme.primary, 0.55) else Theme.primary) else Theme.hairline,
            border_radius = if opt_hint then Theme.radius.lg else Theme.radius.full,
            hover_background = if selected then nil else Theme.surface,
            hover_border_color = if selected then nil else Theme.outline,
            cursor = "pointer",
            on_click = function()
                Store.set(key, value)
            end,
            children = { content_box },
        }))
    end
    if has_hints and #options > 3 then
        return C.grid(items, 2)
    elseif not has_hints then
        return Zenith.Box({
            direction = "row",
            flex_wrap = "wrap",
            gap = 6,
            width = "100%",
            children = items,
        })
    elseif #options > 4 then
        return Zenith.Box({
            direction = "row",
            flex_wrap = "wrap",
            gap = 8,
            width = "100%",
            children = items,
        })
    else
        return C.row(items)
    end
end

-- Linha de alocação (seção × vaga) da aba Clusters: um widget por linha, segmentos compactos.
-- Ids estáveis: card_clusters_<id>_widget, btn_<id>_pos_<seção>, btn_<id>_slot_<n>, btn_goto_<id>_settings
function C.placement_card(widget_id: string)
    local def = Widgets.get(widget_id)
    if not def then
        return Zenith.Box({ width = 0, height = 0, children = {} })
    end
    local enabled, position, slot = Widgets.placement(def)
    local prefix = "bar." .. widget_id
    local is_compact = content_width() < 620

    local function segment(id: string, selected: boolean, label: string, on_pick: () -> ())
        return Zenith.Box({
            id = id,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = 26,
            background = if selected then Theme.primary_container else "transparent",
            border_radius = Theme.radius.sm,
            hover_background = if selected then nil else Theme.hover,
            cursor = "pointer",
            on_click = on_pick,
            children = {
                Zenith.Text({ text = label, font_size = Theme.font.caption, font_weight = if selected then "bold" else "medium", color = if selected then Theme.primary else Theme.text_muted, truncate = true }),
            },
        })
    end
    local function group(width: number, children: { any })
        return Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 2,
            width = if is_compact then nil else width,
            flex_grow = if is_compact then width else nil,
            flex_basis = if is_compact then 0 else nil,
            min_width = if is_compact then 0 else nil,
            padding = 2,
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = children,
        })
    end

    local sections: { any } = {}
    for _, sec in ipairs({ { "left", "Esquerda" }, { "center", "Centro" }, { "right", "Direita" } }) do
        local sec_id = sec[1]
        table.insert(sections, segment("btn_" .. widget_id .. "_pos_" .. sec_id, position == sec_id, sec[2], function()
            Store.set(prefix .. ".position", sec_id)
        end))
    end
    local slots: { any } = {}
    for s = 1, 3 do
        table.insert(slots, segment("btn_" .. widget_id .. "_slot_" .. tostring(s), slot == s, tostring(s), function()
            Store.set(prefix .. ".slot", s)
        end))
    end

    -- Ordem dentro da vaga (só com mais de um widget dividindo a vaga)
    local members = Widgets.slot_members(position, slot)
    local index = 0
    for i, m in ipairs(members) do
        if m.id == widget_id then
            index = i
        end
    end
    local function order_btn(suffix: string, glyph: string, delta: number, can: boolean)
        return Zenith.Box({
            id = "btn_" .. widget_id .. "_order_" .. suffix,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = 26,
            border_radius = Theme.radius.sm,
            hover_background = if can then Theme.hover else nil,
            cursor = if can then "pointer" else nil,
            tooltip = if can then (if delta < 0 then "Antes" else "Depois") else nil,
            on_click = if can then function() Widgets.move(widget_id, delta) end else nil,
            children = { Zenith.Text({ text = glyph, font_size = Theme.font.body, color = if can then Theme.text else Theme.border }) },
        })
    end

    local order_controls: { any } = {}
    local order_width = 60
    if #members > 1 then
        order_width = 145
        table.insert(order_controls, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            flex_shrink = 1,
            min_width = 0,
            padding = { horizontal = 6 },
            children = {
                Zenith.Text({
                    text = "Posição " .. tostring(index) .. " de " .. tostring(#members),
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                    truncate = true,
                }),
            },
        }))
    end
    table.insert(order_controls, order_btn("up", "󰁍", -1, index > 1))
    table.insert(order_controls, order_btn("down", "󰁔", 1, index > 0 and index < #members))

    local visible_btn = Zenith.Box({
        id = "btn_" .. widget_id .. "_visible",
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = 22,
        height = 22,
        border_radius = Theme.radius.sm,
        hover_background = Theme.hover,
        cursor = "pointer",
        tooltip = if enabled then "Ocultar" else "Mostrar",
        on_click = function()
            Store.set(prefix .. ".enabled", not enabled)
        end,
        children = { Zenith.Box({ width = 8, height = 8, border_radius = Theme.radius.full, background = if enabled then Theme.success else Theme.border }) },
    })
    local icon_txt = Zenith.Text({ text = def.icon, font_size = Theme.font.title, color = if enabled then Theme.primary else Theme.text_muted })
    local label_box = Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = {
        Zenith.Text({ text = def.label, font_size = Theme.font.label, font_weight = "medium", color = if enabled then Theme.text else Theme.text_muted, truncate = true }),
    } })
    local goto_btn = Zenith.Box({
        id = "btn_goto_" .. widget_id .. "_settings",
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = 30,
        height = 30,
        border_radius = Theme.radius.md,
        hover_background = Theme.hover,
        cursor = "pointer",
        tooltip = "Opções",
        on_click = function()
            Store.set("ui.settings.category", widget_id)
        end,
        children = { Zenith.Text({ text = "󰒓", font_size = Theme.font.title, color = Theme.text_muted }) },
    })
    local sec_group = group(246, sections)
    local slot_group = group(96, slots)
    local order_group = group(order_width, order_controls)

    if is_compact then
        return Zenith.Box({
            id = "card_clusters_" .. widget_id .. "_widget",
            direction = "column",
            align_items = "stretch",
            gap = 6,
            width = "100%",
            max_width = content_width(),
            padding = { horizontal = 10, vertical = 6 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 10,
                    width = "100%",
                    children = { visible_btn, icon_txt, label_box, goto_btn },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    width = "100%",
                    children = { sec_group, slot_group, order_group },
                }),
            },
        })
    end

    return Zenith.Box({
        id = "card_clusters_" .. widget_id .. "_widget",
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        max_width = content_width(),
        height = 40,
        padding = { horizontal = 10, vertical = 4 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            visible_btn,
            icon_txt,
            label_box,
            sec_group,
            slot_group,
            order_group,
            goto_btn,
        },
    })
end

-- Campo de texto que executa `on_submit(texto)` no Enter (sem chave no Store): nomes de perfil etc.
function C.action_field(id: string, icon: string, label: string, placeholder: string, on_submit: (string) -> ())
    return C.text_field(id, "", "", icon, label, placeholder, on_submit)
end

-- Campo de texto ligado a uma chave (Enter grava; vazio grava ""). Teclado sob demanda da janela.
-- `on_submit` (opcional) substitui o Store.set (key = "" para campos sem chave)
function C.text_field(id: string, key: string, default_val: string, icon: string, label: string, placeholder: string, on_submit: ((string) -> ())?)
    local value = if key ~= "" then tostring(Store.get(key, default_val) or "") else ""
    local draft_key = "ephemeral:settings.tf_draft." .. id
    local draft = Store.get(draft_key, nil)
    local dirty = type(draft) == "string" and draft ~= value
    local display_text = if type(draft) == "string" then draft else value
    local submit = on_submit or function(text: string)
        Store.set(key, text)
    end
    local field_children: { any } = {}
    if type(label) == "string" and label ~= "" then
        table.insert(field_children, Zenith.Box({ direction = "row", align_items = "center", gap = 5, children = {
            Zenith.Text({ text = icon, font_size = Theme.font.body, color = Theme.primary }),
            Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = "medium", color = Theme.text, truncate = true }),
        } }))
    end
    local input_children: { any } = {
        Zenith.TextInput({
            id = id,
            placeholder = placeholder,
            text = display_text,
            font_size = Theme.font.label,
            color = Theme.text,
            placeholder_color = Theme.text_muted,
            accent_color = Theme.alpha(Theme.primary, 0),
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = 22,
            on_change = function(text: string)
                if text == value then
                    Store.set(draft_key, nil)
                else
                    Store.set(draft_key, text)
                end
            end,
            on_submit = function(text: string)
                Store.set(draft_key, nil)
                submit(text)
            end,
        } :: any),
    }
    if dirty then
        table.insert(input_children, Zenith.Box({
            id = id .. "_apply",
            direction = "row",
            align_items = "center",
            justify_content = "center",
            flex_shrink = 0,
            height = 20,
            padding = { horizontal = 6, vertical = 1 },
            background = Theme.primary_container,
            border_width = 1,
            border_color = Theme.alpha(Theme.primary, 0.55),
            border_radius = Theme.radius.sm,
            hover_border_color = Theme.primary,
            cursor = "pointer",
            tooltip = "Aplicar (Enter)",
            on_click = function()
                local pending = if type(draft) == "string" then draft else value
                Store.set(draft_key, nil)
                submit(pending)
            end,
            children = {
                Zenith.Text({
                    text = "↵",
                    font_size = Theme.font.caption,
                    font_family = Theme.mono,
                    font_weight = "bold",
                    color = Theme.primary,
                }),
            },
        }))
    end
    table.insert(field_children, Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 6,
        width = "100%",
        height = 28,
        padding = { horizontal = 8, vertical = 2 },
        background = Theme.surface,
        border_width = 1,
        border_color = if dirty then Theme.alpha(Theme.primary, 0.7) else Theme.hairline,
        border_radius = Theme.radius.md,
        hover_border_color = if dirty then Theme.primary else Theme.outline,
        children = input_children,
    }))
    return Zenith.Box({
        direction = "column",
        gap = 2,
        flex_grow = 1,
        flex_basis = 0,
        min_width = 0,
        children = field_children,
    })
end

-- Botão destrutivo com confirmação em dois cliques (o 1º arma por 5s; estado só em memória)
function C.confirm_button(id: string, icon: string, label: string, on_confirm: () -> ())
    local pending = Store.get("ephemeral:settings.confirm", "")
    local armed_at = tonumber(Store.get("ephemeral:settings.confirm_at", 0)) or 0
    local armed = pending == id and os.time() - armed_at <= 5
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = 6,
        height = Theme.control.height_sm,
        padding = { horizontal = 10, vertical = 2 },
        background = if armed then Theme.error else Theme.surface,
        border_width = 1,
        border_color = if armed then Theme.error else Theme.hairline,
        border_radius = Theme.radius.md,
        hover_border_color = if armed then nil else Theme.error,
        cursor = "pointer",
        on_click = function()
            local still_armed = Store.get("ephemeral:settings.confirm", "") == id
                and os.time() - (tonumber(Store.get("ephemeral:settings.confirm_at", 0)) or 0) <= 5
            if still_armed then
                Store.set("ephemeral:settings.confirm", "")
                on_confirm()
            else
                Store.set("ephemeral:settings.confirm", id)
                Store.set("ephemeral:settings.confirm_at", os.time())
            end
        end,
        children = {
            Zenith.Text({ text = icon, font_size = Theme.font.title, color = if armed then Theme.background else Theme.error }),
            Zenith.Text({ text = if armed then "Confirmar?" else label, font_size = Theme.font.label, font_weight = "bold", color = if armed then Theme.background else Theme.text }),
        },
    })
end

-- Cartão comum a TODO widget da barra: fundo próprio, dica ao passar o mouse e ações dos cliques
-- (bar.<id>.style.* / bar.<id>.actions.*, aplicados por bar/common Common.frame)
function C.widget_options(widget_id: string)
    local prefix = "bar." .. widget_id
    local trigger = Store.get("ui.settings.action_trigger", "click")
    local trigger_def = Actions.TRIGGERS[1]
    local trigger_tabs: { any } = {}
    for _, t in ipairs(Actions.TRIGGERS) do
        if t.id == trigger then
            trigger_def = t
        end
        local selected = t.id == trigger
        local current = Store.get(prefix .. ".actions." .. t.id, "default")
        local cur_def = Actions.get(tostring(current))
        table.insert(trigger_tabs, Zenith.Box({
            id = "tab_" .. widget_id .. "_trigger_" .. t.id,
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 1,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = 40,
            background = if selected then Theme.primary_container else Theme.surface,
            border_width = 1,
            border_color = if selected then Theme.alpha(Theme.primary, 0.6) else Theme.hairline,
            border_radius = Theme.radius.md,
            hover_border_color = if selected then nil else Theme.outline,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.settings.action_trigger", t.id)
            end,
            children = {
                Zenith.Text({ text = t.icon .. "  " .. t.label, font_size = Theme.font.label, font_weight = "bold", color = if selected then Theme.primary else Theme.text }),
                Zenith.Text({ text = if cur_def then cur_def.label else tostring(current), font_size = Theme.font.caption, color = if selected then Theme.primary else Theme.text_muted, truncate = true }),
            },
        }))
    end

    local action_key = prefix .. ".actions." .. trigger_def.id
    local current = Store.get(action_key, "default")
    local chips: { any } = {}
    for _, a in ipairs(Actions.list) do
        local selected = current == a.value
        local value = a.value
        table.insert(chips, Zenith.Box({
            id = "chip_" .. widget_id .. "_action_" .. (string.gsub(a.value, "[^%w]", "_")),
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 4,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = 30,
            padding = { horizontal = 6, vertical = 2 },
            background = if selected then Theme.primary_container else Theme.surface,
            border_width = 1,
            border_color = if selected then Theme.alpha(Theme.primary, 0.6) else Theme.hairline,
            border_radius = Theme.radius.sm,
            hover_border_color = if selected then nil else Theme.outline,
            cursor = "pointer",
            on_click = function()
                Store.set(action_key, value)
            end,
            children = {
                Zenith.Text({ text = a.icon, font_size = Theme.font.body, color = if selected then Theme.primary else Theme.text_muted }),
                Zenith.Text({ text = a.label, font_size = Theme.font.caption, font_weight = if selected then "bold" else "medium", color = if selected then Theme.primary else Theme.text, truncate = true }),
            },
        }))
    end

    local cols = if content_width() < 600 then 3 else 6
    local action_rows: { any } = {
        C.row(trigger_tabs),
        C.grid(chips, cols),
    }
    if current == "custom" then
        table.insert(action_rows, C.text_field("input_" .. widget_id .. "_" .. trigger_def.id .. "_command", action_key .. "_command", "",
            "󰆍", "Comando (" .. trigger_def.label .. ")", "ex.: foot -e htop"))
    end

    return Zenith.Box({
        id = "card_" .. widget_id .. "_widget_options",
        direction = "column",
        gap = 14,
        children = {
            C.section("Estilo", "", {
                C.chips("chip_" .. widget_id .. "_bg_", prefix .. ".style.background", "auto", {
                    { value = "auto", label = "Formato" },
                    { value = "on", label = "Cartão" },
                    { value = "off", label = "Sem fundo" },
                }),
                C.row({
                    C.toggle("toggle_" .. widget_id .. "_tooltip", prefix .. ".style.tooltip", true, "󰋽", "Dica ao passar o mouse", nil),
                }),
            }),
            C.section("Ações do mouse", "", action_rows),
        },
    })
end

-- Slider contínuo ligado a uma chave: arrastar grava ao vivo (o histórico funde o arraste num passo).
-- `fmt(valor)` formata o número exibido; `step` arredonda o valor gravado.
function C.slider(id: string, key: string, default_val: number, min_v: number, max_v: number, step: number, icon: string, label: string, fmt: ((number) -> string)?)
    local raw = tonumber(Store.get(key, default_val)) or default_val
    local v = math.max(min_v, math.min(max_v, raw))
    local shown = if fmt then fmt(v) else tostring(v)
    local min_str = if fmt then fmt(min_v) else tostring(min_v)
    local max_str = if fmt then fmt(max_v) else tostring(max_v)
    return Zenith.Box({
        id = id,
        direction = "column",
        gap = 6,
        flex_grow = 1,
        flex_basis = 0,
        min_width = 0,
        padding = { horizontal = 10, vertical = 8 },
        background = Theme.surface,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Box({ direction = "row", align_items = "center", justify_content = "space_between", gap = 8, width = "100%", children = {
                Zenith.Box({ direction = "row", align_items = "center", gap = 6, flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                    Zenith.Text({ text = icon, font_size = Theme.font.title, color = Theme.primary }),
                    Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = "medium", color = Theme.text, truncate = true }),
                } }),
                Zenith.Text({ id = id .. "_value", text = shown, font_size = Theme.font.body, font_family = Theme.mono, font_weight = "bold", color = Theme.primary }),
            } }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                width = "100%",
                children = {
                    Zenith.Box({
                        id = id .. "_dec",
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        width = 24,
                        height = 24,
                        background = Theme.surface,
                        border_width = 1,
                        border_color = Theme.hairline,
                        border_radius = Theme.radius.sm,
                        hover_border_color = if v > min_v then Theme.outline else nil,
                        cursor = if v > min_v then "pointer" else nil,
                        on_click = if v > min_v then function()
                            Store.set(key, math.floor(math.max(min_v, v - step) * 1000 + 0.5) / 1000)
                        end else nil,
                        children = { Zenith.Text({ text = "−", font_size = Theme.font.title, color = if v > min_v then Theme.text else Theme.border }) },
                    }),
                    Zenith.Slider({
                        id = id .. "_slider",
                        min = min_v,
                        max = max_v,
                        value = v,
                        flex_grow = 1,
                        height = 20,
                        track_height = 6,
                        thumb_radius = 8,
                        track_color = Theme.surface_container_high,
                        active_track_color = Theme.primary,
                        gradient = Theme.gradient_for(Theme.primary),
                        thumb_color = Theme.primary,
                        on_change = function(new_value: any)
                            local n = tonumber(new_value) or v
                            local snapped = math.floor((n - min_v) / step + 0.5) * step + min_v
                            snapped = math.max(min_v, math.min(max_v, snapped))
                            -- Evita lixo binário (0.30000000000000004) em valores fracionários
                            snapped = math.floor(snapped * 1000 + 0.5) / 1000
                            if snapped ~= tonumber(Store.get(key, default_val)) then
                                Store.set(key, snapped)
                            end
                        end,
                    } :: any),
                    Zenith.Box({
                        id = id .. "_inc",
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        width = 24,
                        height = 24,
                        background = Theme.surface,
                        border_width = 1,
                        border_color = Theme.hairline,
                        border_radius = Theme.radius.sm,
                        hover_border_color = if v < max_v then Theme.outline else nil,
                        cursor = if v < max_v then "pointer" else nil,
                        on_click = if v < max_v then function()
                            Store.set(key, math.floor(math.min(max_v, v + step) * 1000 + 0.5) / 1000)
                        end else nil,
                        children = { Zenith.Text({ text = "+", font_size = Theme.font.title, color = if v < max_v then Theme.text else Theme.border }) },
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                children = {
                    Zenith.Text({ id = id .. "_min", text = min_str, font_size = Theme.font.caption, font_family = Theme.mono, color = Theme.text_muted }),
                    Zenith.Text({ id = id .. "_max", text = max_str, font_size = Theme.font.caption, font_family = Theme.mono, color = Theme.text_muted }),
                },
            }),
        },
    })
end

local function is_hex(s: any): boolean
    return type(s) == "string" and (string.match(s, "^#%x%x%x%x%x%x$") ~= nil or string.match(s, "^#%x%x%x%x%x%x%x%x$") ~= nil)
end

-- Seletor de cor: amostra atual, tons da paleta (Catppuccin por modo) e hex livre (#rrggbb).
-- opts.extra = opções nomeadas antes das cores (ex.: { value = "auto", label = "Auto" });
-- opts.swatches = false esconde os tons da paleta (só amostra + hex).
function C.color_picker(id: string, key: string, default_val: string, opts: { extra: { any }?, swatches: boolean? }?)
    local err_key = "ephemeral:settings.color_error." .. id
    local has_error = Store.get(err_key, false) == true
    local extra = if opts then opts.extra else nil
    local show_swatches = not (opts and opts.swatches == false)
    local current = Store.get(key, default_val)
    local resolved: string = if is_hex(current) then current else Theme.primary
    for _, a in ipairs(Theme.accents) do
        if a.name == current then
            resolved = if Theme.is_dark then a.dark else a.light
        end
    end
    local options: { any } = {}
    for _, e in ipairs(extra or {}) do
        local selected = current == e.value
        local value = e.value
        table.insert(options, Zenith.Box({
            id = id .. "_opt_" .. tostring(e.value),
            direction = "row",
            align_items = "center",
            justify_content = "center",
            height = Theme.control.height_sm,
            padding = { horizontal = 10, vertical = 2 },
            background = if selected then Theme.primary_container else Theme.surface,
            border_width = 1,
            border_color = if selected then Theme.alpha(Theme.primary, 0.6) else Theme.hairline,
            border_radius = Theme.radius.full,
            hover_border_color = if selected then nil else Theme.outline,
            cursor = "pointer",
            on_click = function()
                Store.set(key, value)
                Store.set("ephemeral:color_picker." .. id, nil)
                Store.set(err_key, nil)
            end,
            children = { Zenith.Text({ text = e.label, font_size = Theme.font.caption, font_weight = "bold", color = if selected then Theme.primary else Theme.text }) },
        }))
    end
    for _, a in ipairs(if show_swatches then Theme.accents else {}) do
        local hex = if Theme.is_dark then a.dark else a.light
        local selected = current == a.name or current == hex
        local name = a.name
        table.insert(options, Zenith.Box({
            id = id .. "_swatch_" .. a.name,
            width = 26,
            height = 26,
            background = hex,
            border_width = if selected then 2 else 1,
            border_color = if selected then Theme.text else Theme.outline,
            border_radius = Theme.radius.full,
            hover_border_color = Theme.text,
            cursor = "pointer",
            tooltip = a.label,
            on_click = function()
                Store.set(key, name)
                Store.set("ephemeral:color_picker." .. id, nil)
                Store.set(err_key, nil)
            end,
            children = {},
        }))
    end
    local draft = Store.get("ephemeral:color_picker." .. id, nil)
    local hex_text = if is_hex(current) then tostring(current) else ""
    local engine_text = if type((Zenith :: any).get_input_text) == "function"
        then (Zenith :: any).get_input_text(id .. "_hex")
        else nil
    local typed: string? = if type(draft) == "string" then draft
        elseif type(engine_text) == "string" and #engine_text > 0 then engine_text
        else nil

    local clean_typed = if type(typed) == "string" then (string.gsub(typed, "[%s#]", "")) else ""
    local is_complete_hex = string.match(clean_typed, "^%x%x%x%x%x%x$") ~= nil
        or string.match(clean_typed, "^%x%x%x%x%x%x%x%x$") ~= nil
    local is_short_hex = string.match(clean_typed, "^%x%x%x$") ~= nil
    local is_valid_typed = is_complete_hex or is_short_hex
    local has_non_hex = type(typed) == "string" and #clean_typed > 0 and string.match(clean_typed, "[^%x]") ~= nil
    local is_invalid = has_non_hex or #clean_typed > 8
    local is_bad = has_error or is_invalid
    local is_valid_complete = is_complete_hex or (draft == nil and is_hex(current))

    local preview_color = resolved
    if is_complete_hex then
        preview_color = "#" .. string.lower(clean_typed)
    elseif is_short_hex then
        local c = string.lower(clean_typed)
        local r, g, b = string.sub(c, 1, 1), string.sub(c, 2, 2), string.sub(c, 3, 3)
        preview_color = "#" .. r .. r .. g .. g .. b .. b
    end

    local function apply_hex(raw_text: any)
        local text = if type(raw_text) == "string" then raw_text else ""
        local clean = string.lower((string.gsub(text, "[%s#]", "")))
        if string.match(clean, "^%x%x%x%x%x%x$") or string.match(clean, "^%x%x%x%x%x%x%x%x$") then
            Store.set(key, "#" .. clean)
            Store.set("ephemeral:color_picker." .. id, nil)
            Store.set(err_key, nil)
        elseif string.match(clean, "^%x%x%x$") then
            local r, g, b = string.sub(clean, 1, 1), string.sub(clean, 2, 2), string.sub(clean, 3, 3)
            Store.set(key, "#" .. r .. r .. g .. g .. b .. b)
            Store.set("ephemeral:color_picker." .. id, nil)
            Store.set(err_key, nil)
        else
            Store.set(err_key, true)
        end
    end

    local display_text = if type(draft) == "string" then draft else string.gsub(hex_text, "^#", "")
    local apply_active = is_valid_typed and not is_bad
    local input_border = if is_bad then Theme.error elseif is_valid_complete then Theme.primary else Theme.hairline
    local rows: { any } = {}
    if #options > 0 then
        table.insert(rows, Zenith.Box({ direction = "row", flex_wrap = "wrap", align_items = "center", gap = 6, width = "100%", children = options }))
    end
    table.insert(rows, Zenith.Box({ direction = "row", align_items = "center", gap = 8, width = "100%", children = {
        Zenith.Box({
            id = id .. "_preview",
            width = Theme.control.height,
            height = Theme.control.height,
            background = preview_color,
            border_width = 1,
            border_color = if is_valid_complete then Theme.primary else Theme.outline,
            border_radius = Theme.radius.md,
            children = {},
        }),
        Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 6,
            flex_grow = 1,
            min_width = 0,
            height = Theme.control.height,
            padding = { horizontal = 10, vertical = 3 },
            background = Theme.surface,
            border_width = 1,
            border_color = input_border,
            border_radius = Theme.radius.md,
            hover_border_color = if is_bad then Theme.error elseif is_valid_complete then Theme.primary else Theme.outline,
            children = {
                Zenith.Text({ text = "#", font_size = Theme.font.body, font_family = Theme.mono, color = if is_bad then Theme.error elseif is_valid_complete then Theme.primary else Theme.text_muted }),
                Zenith.TextInput({
                    id = id .. "_hex",
                    placeholder = "rrggbb",
                    text = display_text,
                    font_size = Theme.font.body,
                    color = Theme.text,
                    placeholder_color = Theme.text_muted,
                    accent_color = Theme.alpha(Theme.primary, 0),
                    flex_grow = 1,
                    height = 24,
                    on_change = function(new_text: string)
                        Store.set("ephemeral:color_picker." .. id, new_text)
                        if has_error then
                            Store.set(err_key, nil)
                        end
                    end,
                    on_submit = function(text: string)
                        apply_hex(text)
                    end,
                } :: any),
            },
        }),
        Zenith.Box({
            id = id .. "_apply",
            direction = "row",
            align_items = "center",
            justify_content = "center",
            height = Theme.control.height,
            padding = { horizontal = Theme.space.md, vertical = Theme.space.xs },
            background = if apply_active then Theme.primary else Theme.surface_container_low,
            gradient = if apply_active then Theme.gradient("accent") else nil,
            border_width = 1,
            border_color = if apply_active then Theme.primary else Theme.hairline,
            border_radius = Theme.radius.md,
            hover_background = if apply_active then nil else Theme.surface,
            hover_border_color = if apply_active then nil else Theme.outline,
            cursor = "pointer",
            on_click = function()
                local raw = Store.get("ephemeral:color_picker." .. id, nil)
                if raw == nil and type((Zenith :: any).get_input_text) == "function" then
                    raw = (Zenith :: any).get_input_text(id .. "_hex")
                end
                if raw == nil and is_hex(current) then
                    raw = current
                end
                apply_hex(raw)
            end,
            children = {
                Zenith.Text({
                    text = "Aplicar",
                    font_size = Theme.font.label,
                    font_weight = "semibold",
                    color = if apply_active then Theme.on_primary else Theme.text,
                }),
            },
        }),
    } }))
    if has_error then
        table.insert(rows, Zenith.Text({
            text = "Hex inválido (#rgb ou #rrggbb)",
            font_size = Theme.font.caption,
            color = Theme.error,
        }))
    end
    return Zenith.Box({
        id = id,
        direction = "column",
        gap = 8,
        width = "100%",
        children = rows,
    })
end

-- Atalho compacto ao vivo (substitui a prévia duplicada com dados de amostra)
function C.overlay_preview(id: string, name: string)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        gap = 10,
        width = "100%",
        max_width = content_width(),
        height = 36,
        overflow = "hidden",
        padding = { horizontal = 10, vertical = 4 },
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.lg,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                children = {
                    Zenith.Box({ width = 6, height = 6, background = Theme.primary, border_radius = Theme.radius.full }),
                    Zenith.Text({
                        text = name .. " ao vivo",
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                        truncate = true,
                    }),
                },
            }),
            C.button(id .. "_open_live", "󰏌", "Abrir", "popup:toggle:" .. name),
        },
    })
end

-- Quadro de alocação por arrastar: 3 seções × 3 vagas como alvos de soltura; widgets são fichas
-- arrastáveis (clique abre as opções). Soltar numa ficha insere antes dela; em "Ocultos", desabilita.
function C.drag_board()
    local function chip(def: any, enabled: boolean)
        local id = def.id
        return Zenith.Box({
            id = "board_chip_" .. id,
            direction = "row",
            align_items = "center",
            gap = 4,
            height = 24,
            max_width = 150,
            padding = { horizontal = 8, vertical = 2 },
            background = if enabled then Theme.surface_container_high else Theme.surface,
            border_width = 1,
            border_color = if enabled then Theme.outline else Theme.hairline,
            border_radius = Theme.radius.full,
            hover_border_color = Theme.primary,
            hover_background = Theme.primary_container,
            cursor = "grab",
            tooltip = def.label .. " · arraste ou clique",
            drag_id = id,
            on_click = function()
                Store.set("ui.settings.category", id)
            end,
            on_drop = function(dragged: string)
                if dragged ~= id then
                    if enabled then
                        local _, pos, slot = Widgets.placement(def)
                        Widgets.place(dragged, pos, slot, id)
                    else
                        Store.set("bar." .. dragged .. ".enabled", false)
                    end
                end
            end,
            children = {
                Zenith.Text({ text = def.icon, font_size = Theme.font.label, color = if enabled then Theme.primary else Theme.text_muted }),
                Zenith.Text({ text = def.label, font_size = Theme.font.caption, font_weight = "medium", color = if enabled then Theme.text else Theme.text_muted, truncate = true }),
            },
        } :: any)
    end

    local sections = { { "left", "Esquerda" }, { "center", "Centro" }, { "right", "Direita" } }
    local header_items: { any } = {}
    for _, sec in ipairs(sections) do
        table.insert(header_items, Zenith.Box({
            direction = "row",
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            children = {
                Zenith.Text({ text = string.upper(sec[2]), font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            },
        }))
    end

    local grid_rows: { any } = {
        Zenith.Box({
            direction = "row",
            gap = 10,
            width = "100%",
            children = header_items,
        }),
    }

    for slot = 1, 3 do
        local slot_boxes: { any } = {}
        for _, sec in ipairs(sections) do
            local sec_id = sec[1]
            local chips: { any } = {}
            for _, def in ipairs(Widgets.slot_members(sec_id, slot)) do
                local enabled = Widgets.placement(def)
                if enabled then
                    table.insert(chips, chip(def, true))
                end
            end
            if #chips == 0 then
                table.insert(chips, Zenith.Text({ text = "vazio", font_size = Theme.font.caption, color = Theme.border }))
            end
            table.insert(slot_boxes, Zenith.Box({
                id = "board_slot_" .. sec_id .. "_" .. tostring(slot),
                direction = "row",
                flex_wrap = "wrap",
                align_items = "center",
                gap = 4,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                min_height = 34,
                padding = { horizontal = 6, vertical = 5 },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                hover_border_color = Theme.primary,
                hover_background = Theme.primary_container,
                on_drop = function(dragged: string)
                    Widgets.place(dragged, sec_id, slot, nil)
                end,
                children = {
                    Zenith.Text({ text = tostring(slot), font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
                    table.unpack(chips),
                },
            } :: any))
        end
        table.insert(grid_rows, Zenith.Box({
            direction = "row",
            align_items = "stretch",
            gap = 10,
            width = "100%",
            children = slot_boxes,
        }))
    end

    local hidden: { any } = {}
    for _, def in ipairs(Widgets.all()) do
        if not Widgets.placement(def) then
            table.insert(hidden, chip(def, false))
        end
    end
    if #hidden == 0 then
        table.insert(hidden, Zenith.Text({ text = "solte para ocultar", font_size = Theme.font.caption, color = Theme.border }))
    end

    return Zenith.Box({
        id = "clusters_drag_board",
        direction = "column",
        gap = 10,
        width = "100%",
        max_width = content_width(),
        children = {
            Zenith.Box({
                direction = "column",
                gap = 6,
                width = "100%",
                children = grid_rows,
            }),
            Zenith.Box({
                id = "board_slot_hidden",
                direction = "row",
                flex_wrap = "wrap",
                align_items = "center",
                gap = 4,
                width = "100%",
                padding = { horizontal = 8, vertical = 6 },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                hover_border_color = Theme.error,
                on_drop = function(dragged: string)
                    Store.set("bar." .. dragged .. ".enabled", false)
                end,
                children = {
                    Zenith.Text({ text = "OCULTOS", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
                    table.unpack(hidden),
                },
            } :: any),
        },
    })
end

-- Página genérica para widget sem página dedicada: amostra, habilitação (o cartão comum vem do contexto)
function C.auto_page(widget_id: string)
    local def = Widgets.get(widget_id)
    local label = if def then def.label else widget_id
    return C.page("settings_page_" .. widget_id, label, "", {
        C.preview(widget_id .. "_showcase_banner", widget_id),
        C.enable_card(widget_id, ""),
    })
end

-- Página que falhou ao carregar: mensagem no lugar (as Configurações continuam navegáveis)
function C.error_page(id: string, title: string, err: string)
    return C.page("settings_page_error_" .. id, title, "Falha ao carregar.", {
        C.section("Erro", "", {
            Zenith.Text({ text = string.sub(err, 1, 300), font_size = Theme.font.caption, color = Theme.error }),
        }),
    })
end

return C
