--!strict
-- Zenith Desktop Shell — Componentes compartilhados das páginas de configuração de widgets
-- Mesmo visual das páginas Hora e Data / Telemetria, sem repetir centenas de linhas por página.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Widgets = Zenith.import("bar/widgets")

export type ChipOption = { value: any, label: string, hint: string?, id: string? }

local C = {}

local SECTION_NAMES = { left = "Esquerda", center = "Centro", right = "Direita" }

-- Raiz rolável com cabeçalho (mesma geometria de settings/pages/clock.luau)
function C.page(id: string, title: string, subtitle: string, children: { any })
    local content: { any } = {
        Zenith.Box({
            direction = "column",
            gap = 2,
            children = {
                Zenith.Text({ text = title, font_size = Theme.font.headline, font_weight = "bold", color = Theme.text }),
                Zenith.Text({ text = subtitle, font_size = Theme.font.label, color = Theme.text_muted }),
            },
        }),
    }
    for _, child in ipairs(children) do
        table.insert(content, child)
    end
    return Zenith.Box({
        id = id,
        direction = "column",
        width = "100%",
        height = 584,
        overflow = "scroll",
        gap = 14,
        padding = { horizontal = 0, top = 2, bottom = 36 },
        children = content,
    })
end

-- Banner de amostra: renderiza o próprio componente da barra (zero duplicação de lógica visual)
function C.preview(id: string, widget_id: string)
    local def = Widgets.get(widget_id)
    local node: any = nil
    if def then
        local ok, mod = pcall(Zenith.import, def.module)
        if ok and type(mod) == "function" then
            local ok2, rendered = pcall(mod, { widget_bg = true })
            if ok2 then
                node = rendered
            end
        end
    end
    local enabled = Store.get("bar." .. widget_id .. ".enabled", true) ~= false
    return Zenith.Box({
        id = id,
        direction = "column",
        align_items = "center",
        justify_content = "center",
        width = 740,
        height = 76,
        gap = 6,
        padding = { horizontal = 14, vertical = 8 },
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.border,
        border_radius = Theme.radius.lg,
        children = {
            Zenith.Text({ text = "Amostra ao vivo", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            if enabled and node then node else Zenith.Text({
                text = "Widget desativado ou indisponível neste sistema",
                font_size = 11,
                color = Theme.text_muted,
            }),
        },
    })
end

-- Cartão de seção com título e descrição
function C.section(title: string, desc: string, children: { any })
    local content: { any } = {
        Zenith.Text({ text = title, font_size = Theme.font.body, font_weight = "bold", color = Theme.text }),
        Zenith.Text({ text = desc, font_size = Theme.font.caption, color = Theme.text_muted }),
    }
    for _, child in ipairs(children) do
        table.insert(content, child)
    end
    return Zenith.Box({
        direction = "column",
        gap = 8,
        width = 740,
        padding = { horizontal = 14, vertical = 10 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.border,
        border_radius = Theme.radius.lg,
        children = content,
    })
end

function C.row(children: { any })
    return Zenith.Box({ direction = "row", gap = 10, width = "100%", children = children })
end

-- Cabeçalho "Exibição do Widget na Barra" + botão HABILITADO/DESABILITADO + alocação atual
function C.enable_card(widget_id: string, desc: string)
    local key = "bar." .. widget_id .. ".enabled"
    local enabled = Store.get(key, true) ~= false
    local def = Widgets.get(widget_id)
    local placement_text = ""
    if def then
        local _, pos, slot = Widgets.placement(def)
        placement_text = string.format("Alocado em: Seção %s • Vaga %d", SECTION_NAMES[pos] or pos, slot)
    end

    return C.section("Exibição do Widget na Barra", desc, {
        C.row({
            Zenith.Box({
                id = "toggle_" .. widget_id .. "_enabled",
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = 160,
                height = 34,
                background = if enabled then Theme.primary_container else Theme.surface,
                border_width = 1,
                border_color = if enabled then Theme.primary else Theme.border,
                border_radius = Theme.radius.md,
                hover_border_color = if enabled then nil else Theme.outline,
                cursor = "pointer",
                on_click = function()
                    Store.set(key, not enabled)
                end,
                children = {
                    Zenith.Text({
                        text = if enabled then "󰄲 HABILITADO" else "󰄱 DESABILITADO",
                        font_size = 10,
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
                height = 34,
                padding = { horizontal = 10, vertical = 4 },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.border,
                border_radius = Theme.radius.md,
                hover_border_color = Theme.outline,
                cursor = "pointer",
                on_click = function()
                    Store.set("ui.settings.bar_tab", "clusters")
                    Store.set("ui.settings.category", "bar")
                end,
                children = {
                    Zenith.Text({ text = placement_text, font_size = 10, color = Theme.text }),
                    Zenith.Text({ text = "Alterar em Barra › Clusters 󰅂", font_size = Theme.font.caption, font_weight = "bold", color = Theme.primary }),
                },
            }),
        }),
    })
end

-- Toggle booleano em azulejo. `hint` adiciona uma linha de descrição; `on_change(novo)` substitui o
-- Store.set direto (para toggles que mexem em mais de uma chave)
function C.toggle(id: string, key: string, default_val: boolean, icon: string, label: string, hint: string?, on_change: ((boolean) -> ())?)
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
        height = if hint then 50 else 40,
        padding = { horizontal = 10, vertical = 4 },
        background = if on then Theme.primary_container else Theme.surface,
        border_width = 1,
        border_color = if on then Theme.primary else Theme.border,
        border_radius = Theme.radius.md,
        hover_border_color = if on then nil else Theme.outline,
        cursor = "pointer",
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
                    Zenith.Text({ text = icon, font_size = 13, color = if on then Theme.primary else Theme.text_muted }),
                    Zenith.Box({ direction = "column", align_items = "flex_start", gap = 1, flex_grow = 1, flex_basis = 0, min_width = 0, children = text }),
                },
            }),
            Zenith.Text({ text = if on then "󰄲" else "󰄱", font_size = 13, color = if on then Theme.primary else Theme.text_muted }),
        },
    })
end

-- Botão de ação (redefinir, abrir página...). `accent` = destaque tonal
function C.button(id: string, icon: string, label: string, on_click: any, accent: boolean?)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = 6,
        height = 34,
        padding = { horizontal = 12, vertical = 4 },
        background = if accent then Theme.primary_container else Theme.surface,
        border_width = 1,
        border_color = if accent then Theme.primary else Theme.border,
        border_radius = Theme.radius.md,
        hover_border_color = Theme.outline,
        cursor = "pointer",
        on_click = on_click,
        children = {
            Zenith.Text({ text = icon, font_size = 13, color = Theme.primary }),
            Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
        },
    })
end

-- Ajuste numérico: − valor + e atalhos rápidos (chips com os valores mais usados)
function C.stepper(id: string, label: string, icon: string, value: number, min_v: number, max_v: number, step: number, quick: { number }?, on_change: (number) -> ())
    local v = math.max(min_v, math.min(max_v, value))
    local function step_btn(suffix: string, glyph: string, target: number)
        local enabled = target ~= v
        return Zenith.Box({
            id = id .. suffix,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            width = 28,
            height = 28,
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.border,
            border_radius = Theme.radius.sm,
            hover_border_color = if enabled then Theme.outline else nil,
            cursor = if enabled then "pointer" else nil,
            on_click = if enabled then function() on_change(target) end else nil,
            children = { Zenith.Text({ text = glyph, font_size = 13, color = if enabled then Theme.text else Theme.border }) },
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
            height = 22,
            background = if selected then Theme.primary_container else Theme.surface,
            border_width = 1,
            border_color = if selected then Theme.primary else Theme.border,
            border_radius = Theme.radius.sm,
            hover_border_color = if selected then nil else Theme.outline,
            cursor = "pointer",
            on_click = function() on_change(q) end,
            children = {
                Zenith.Text({ text = if q >= 999 then "∞" else tostring(q), font_size = Theme.font.caption, font_weight = if selected then "bold" else "medium", color = if selected then Theme.primary else Theme.text_muted }),
            },
        }))
    end
    local rows: { any } = {
        Zenith.Box({ direction = "row", align_items = "center", justify_content = "space_between", width = "100%", children = {
            Zenith.Box({ direction = "row", align_items = "center", gap = 6, flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                Zenith.Text({ text = icon, font_size = 13, color = Theme.primary }),
                Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = "medium", color = Theme.text, truncate = true }),
            } }),
            Zenith.Box({ direction = "row", align_items = "center", gap = 6, children = {
                step_btn("_dec", "−", math.max(min_v, v - step)),
                Zenith.Box({ width = 46, align_items = "center", justify_content = "center", children = {
                    Zenith.Text({ text = if v >= 999 then "pílula" else tostring(v), font_size = Theme.font.body, font_weight = "bold", color = Theme.text }),
                } }),
                step_btn("_inc", "+", math.min(max_v, v + step)),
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
        padding = { horizontal = 10, vertical = 8 },
        background = Theme.surface,
        border_width = 1,
        border_color = Theme.border,
        border_radius = Theme.radius.md,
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
    local items: { any } = {}
    for _, opt in ipairs(options) do
        local selected = current == opt.value
        local value = opt.value
        local labels: { any } = {
            Zenith.Text({ text = opt.label, font_size = 10, font_weight = "bold", color = if selected then Theme.primary else Theme.text }),
        }
        if opt.hint then
            table.insert(labels, Zenith.Text({ text = opt.hint, font_size = Theme.font.caption, color = if selected then Theme.primary else Theme.text_muted }))
        end
        table.insert(items, Zenith.Box({
            id = opt.id or (id_prefix .. tostring(opt.value)),
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 2,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = if opt.hint then 48 else 36,
            padding = { horizontal = 8, vertical = 4 },
            background = if selected then Theme.primary_container else Theme.surface,
            border_width = 1,
            border_color = if selected then Theme.primary else Theme.border,
            border_radius = Theme.radius.md,
            hover_border_color = if selected then nil else Theme.outline,
            cursor = "pointer",
            on_click = function()
                Store.set(key, value)
            end,
            children = labels,
        }))
    end
    return C.row(items)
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
                Zenith.Text({ text = label, font_size = Theme.font.caption, font_weight = if selected then "bold" else "medium", color = if selected then Theme.primary else Theme.text_muted }),
            },
        })
    end
    local function group(width: number, children: { any })
        return Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 2,
            width = width,
            padding = 2,
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.border,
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

    return Zenith.Box({
        id = "card_clusters_" .. widget_id .. "_widget",
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        height = 40,
        padding = { horizontal = 10, vertical = 4 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.border,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Box({ width = 6, height = 6, border_radius = 3, background = if enabled then Theme.success else Theme.border }),
            Zenith.Text({ text = def.icon, font_size = 14, color = if enabled then Theme.primary else Theme.text_muted }),
            Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                Zenith.Text({ text = def.label, font_size = Theme.font.label, font_weight = "medium", color = if enabled then Theme.text else Theme.text_muted, truncate = true }),
            } }),
            group(246, sections),
            group(96, slots),
            Zenith.Box({
                id = "btn_goto_" .. widget_id .. "_settings",
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = 30,
                height = 30,
                border_radius = Theme.radius.md,
                hover_background = Theme.hover,
                cursor = "pointer",
                tooltip = "Opções de " .. def.label,
                on_click = function()
                    Store.set("ui.settings.category", widget_id)
                end,
                children = { Zenith.Text({ text = "󰒓", font_size = 14, color = Theme.text_muted }) },
            }),
        },
    })
end

return C
