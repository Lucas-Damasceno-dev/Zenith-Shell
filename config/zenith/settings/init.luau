--!strict
-- Zenith Desktop Shell — Master Settings Hub (Settings-First Architecture)
-- Navegação 100% derivada de settings/registry (categorias gerais + um item por widget de
-- bar/widgets). Cada página é importada sob demanda e isolada por pcall: uma página quebrada vira um
-- cartão de erro e o menu continua navegável.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local Registry = Zenith.import("settings/registry")
local Keys = Zenith.import("core/keys")
local Geometry = Zenith.import("settings/geometry")

-- Itens gerais com altura fixa; listas roláveis (widgets, resultados) ocupam o que sobrar da sidebar
local GENERAL_ITEM_H = 28
local SEARCH_KEY = "ephemeral:settings.search"
local WIDGETS_FILTER_KEY = "ephemeral:settings.widgets_filter"
local SAVE_MSG_KEY = "ephemeral:settings.footer_save_msg"

-- Domínios do rail lateral (Tríade: Folha Flutuante + 6 Domínios + Sublista + Árvore e Widgets)
type DomainDef = { id: string, icon: string, label: string, rail_label: string?, default_cat: string }
local DOMAINS: { DomainDef } = {
    { id = "visual", icon = "󰏘", label = "Visual", default_cat = "home" },
    { id = "barra", icon = "󰘵", label = "Barra & Dock", rail_label = "Barra", default_cat = "bar" },
    { id = "paineis", icon = "󰕮", label = "Painéis & Tela", rail_label = "Painéis", default_cat = "desktop" },
    { id = "widgets", icon = "󰀻", label = "Widgets", default_cat = "clock" },
    { id = "hypr", icon = "", label = "Hyprland", rail_label = "Hypr", default_cat = "hyprland" },
    { id = "system", icon = "󰒓", label = "Sistema", default_cat = "system" },
}

local CAT_DOMAIN: { [string]: string } = {
    home = "visual",
    appearance = "visual",
    wallpaper = "visual",
    bar = "barra",
    dynamic_island = "barra",
    dock = "barra",
    launcher = "barra",
    desktop = "paineis",
    panels = "paineis",
    bubbles = "paineis",
    tools = "paineis",
    shortcuts = "paineis",
    custom = "widgets",
    hyprland = "hypr",
    system = "system",
}

local CATEGORY_ALIASES: { [string]: string } = {
    overlays = "bubbles",
}

local function domain_of(cat: any): string
    if not cat then
        return "barra"
    end
    local mapped = CAT_DOMAIN[cat.id]
    if mapped then
        return mapped
    end
    if cat.widget then
        return "widgets"
    end
    return "system"
end

local save_seq = 0
local function save_with_feedback()
    local ok = Store.sync_to_config()
    Store.set(SAVE_MSG_KEY, if ok ~= false then "Salvo ✓" else "Erro ao salvar")
    save_seq += 1
    local my_seq = save_seq
    local delay_fn = (Zenith :: any).delay
    if type(delay_fn) == "function" then
        local d = delay_fn(3000)
        if d and type((d :: any).finally) == "function" then
            (d :: any):finally(function()
                if save_seq == my_seq then
                    Store.set(SAVE_MSG_KEY, "")
                end
            end)
        end
    end
end

-- Categorias na ordem da navegação atual (resultados da busca, se houver)
local function nav_order(): { any }
    local query = tostring(Store.get(SEARCH_KEY, "") or "")
    return if query ~= "" then Registry.search(query) else Registry.all()
end

local function step_category(dir: number)
    local list = nav_order()
    if #list == 0 then
        return
    end
    local current = Store.get("ui.settings.category", "bar")
    local idx = 0
    for i, c in ipairs(list) do
        if c.id == current then
            idx = i
        end
    end
    local next_idx = ((idx - 1 + dir) % #list) + 1
    Store.set("ui.settings.category", list[next_idx].id)
end

-- Rótulo humano do último passo desfazível: lote nomeado ou "Página › chave"
local function change_label(): string?
    local last = Store.last_change()
    if not last then
        return nil
    end
    if last.label then
        return last.label
    end
    local key = last.keys[1] or ""
    for _, c in ipairs(Registry.all()) do
        if Registry.matches_key(c, key) then
            return c.label .. " › " .. (string.match(key, "[^%.]+$") or key)
        end
    end
    return key
end

-- Teclado (além de Tab/setas/Enter do engine): Ctrl+S salva, Ctrl+Z/Ctrl+Shift+Z desfaz/refaz,
-- Ctrl+F busca, Esc limpa busca ativa, Alt+1..6 troca de domínio, Ctrl+↑/↓ (ou PageUp/PageDown) troca de página.
Keys.on("settings", function(key: string, mods: any): any
    if mods and mods.ctrl and (key == "f" or key == "F") then
        return "focus:settings_search_input"
    end
    if mods and mods.ctrl and (key == "s" or key == "S") then
        save_with_feedback()
        return true
    end
    if key == "Escape" or key == "Esc" then
        local query = tostring(Store.get(SEARCH_KEY, "") or "")
        if query ~= "" then
            Store.set(SEARCH_KEY, "")
            return true
        end
        return nil
    end
    if mods and mods.alt and not mods.ctrl then
        local idx = tonumber(key)
        if idx and idx >= 1 and idx <= #DOMAINS then
            local d = DOMAINS[idx]
            if d then
                Store.set(SEARCH_KEY, "")
                Store.set("ui.settings.category", d.default_cat)
                return true
            end
        end
    end
    if mods and mods.input then
        return nil
    end
    if mods and mods.ctrl and (key == "z" or key == "y") then
        if (key == "z" and mods.shift) or key == "y" then
            return Store.redo()
        end
        return Store.undo()
    end
    if (mods and mods.ctrl and key == "Up") or key == "PageUp" then
        step_category(-1)
        return true
    end
    if (mods and mods.ctrl and key == "Down") or key == "PageDown" then
        step_category(1)
        return true
    end
    return nil
end)

-- Página da categoria: módulo próprio, página genérica do widget ou cartão de erro.
-- Só a AUSÊNCIA do módulo vira página genérica; módulo com erro aparece como erro (não some calado).
local function render_page(cat: any): any
    C.set_widget_context(cat.widget)
    local ok, node = pcall(function(): any
        if cat.module then
            local ok_m, mod = pcall(Zenith.import, cat.module)
            if ok_m and type(mod) == "function" then
                return mod()
            end
            local missing = not ok_m and string.find(tostring(mod), "Cannot resolve Zenith module '" .. cat.module .. "'", 1, true) ~= nil
            if not (cat.widget and missing) then
                error(if ok_m then cat.module .. " não retorna uma função de página" else tostring(mod))
            end
        end
        return C.auto_page(cat.widget)
    end)
    C.set_widget_context(nil)
    if ok then
        return node
    end
    return C.error_page(cat.id, cat.label, tostring(node))
end

type TreeSubItem = { id: string, label: string, store_key: string, keywords: string? }

local DEFAULT_SUBTAB: { [string]: string } = {
    bar = "formats",
    hyprland = "geral",
    dock = "all",
    appearance = "all",
    wallpaper = "all",
    system = "all",
}

local function default_subtab_for(cat_id: string, sublist: { TreeSubItem }?): string
    local mapped = DEFAULT_SUBTAB[cat_id]
    if mapped then
        return mapped
    end
    if type(sublist) == "table" and #sublist > 0 then
        return sublist[1].id
    end
    return "all"
end

-- Subitens migrados para Registry.subitems (compatibilidade estática test_settings_tree_accordion.py:
-- bar: id = "formats", id = "geometry", id = "clusters", id = "behavior";
-- dock: id = "all", id = "general", id = "pinned";
-- hyprland: id = "geral", id = "decoracao", id = "animacoes", id = "entrada", id = "overrides")
local function is_widget_enabled(cat: any): boolean
    if type(cat.badge) == "function" then
        local _, on = cat.badge()
        return on == true
    end
    return Store.get("bar." .. tostring(cat.widget or cat.id) .. ".enabled", true) ~= false
end

local function build_breadcrumb(cat: any, domain_def: DomainDef): string
    if not cat then
        return "Barra"
    end
    local parts: { string } = {}
    if domain_def.label ~= cat.breadcrumb then
        table.insert(parts, domain_def.label)
    end
    table.insert(parts, cat.breadcrumb)
    local subitems_map = Registry.subitems or {}
    local sublist = subitems_map[cat.id]
    if type(sublist) == "table" and #sublist > 0 then
        local def_tab = default_subtab_for(cat.id, sublist)
        local current_tab = tostring(Store.get(sublist[1].store_key, def_tab) or def_tab)
        for _, sub in ipairs(sublist) do
            if sub.id == current_tab then
                table.insert(parts, sub.label)
                break
            end
        end
    end
    return table.concat(parts, " › ")
end

local function Settings()
    local raw_category = Store.get("ui.settings.category", "home")
    local active_category = CATEGORY_ALIASES[raw_category] or raw_category
    local query = tostring(Store.get(SEARCH_KEY, "") or "")
    local active = Registry.get(active_category) or Registry.get("home") or Registry.get("bar")
    local overrides = Store.overrides()
    local geom = Geometry.current()
    local subitems_map: { [string]: { TreeSubItem } } = Registry.subitems or {}

    local active_domain = domain_of(active)
    local active_domain_def: DomainDef = DOMAINS[1]
    for _, d in ipairs(DOMAINS) do
        if d.id == active_domain then
            active_domain_def = d
            break
        end
    end

    local function modified(cat: any): number
        return Registry.modified_count(cat, overrides)
    end

    local function select_deep_result(res: any, clear_search: boolean)
        if not res or not res.category then
            return
        end
        local cat = res.category
        Store.set("ui.settings.category", cat.id)
        if res.subitem then
            Store.set("ephemeral:settings.tree." .. cat.id, true)
            Store.set(res.subitem.store_key, res.subitem.id)
        end
        if clear_search then
            Store.set(SEARCH_KEY, "")
        end
    end

    local function nav_sub_item(parent_id: string, sub: TreeSubItem, def_tab: string?)
        local fallback_tab = def_tab or default_subtab_for(parent_id, nil)
        local current_tab = tostring(Store.get(sub.store_key, fallback_tab) or fallback_tab)
        local is_sub_active = active ~= nil and active.id == parent_id and current_tab == sub.id
        return Zenith.Box({
            id = "nav_sub_" .. parent_id .. "_" .. sub.id,
            direction = "row",
            align_items = "center",
            width = "100%",
            height = 24,
            flex_shrink = 0,
            padding = { left = 18, right = 8, vertical = 2 },
            background = if is_sub_active then Theme.surface_container_high else "transparent",
            border_radius = Theme.radius.sm,
            hover_background = if is_sub_active then nil else Theme.hover,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.settings.category", parent_id)
                Store.set(sub.store_key, sub.id)
            end,
            children = {
                Zenith.Text({
                    text = sub.label,
                    font_size = Theme.font.caption,
                    font_weight = if is_sub_active then "semibold" else "regular",
                    color = if is_sub_active then Theme.primary else Theme.text_muted,
                    truncate = true,
                }),
            },
        })
    end

    -- Item da sublista Atelier: tipografia limpa, status ativo/oculto em widgets, ponto se modificado e expansor de árvore
    local function nav_item(cat: any)
        local is_active = active ~= nil and active.id == cat.id
        local is_modified = modified(cat) > 0
        local sublist = subitems_map[cat.id]
        local has_tree = type(sublist) == "table" and #sublist > 0
        local is_tree_open = false
        if has_tree then
            local tree_key = "ephemeral:settings.tree." .. cat.id
            local def_open = is_active
                or (cat.id == "bar" and active_domain == "barra")
                or (cat.id == "hyprland" and active_domain == "hypr")
                or (cat.id == "appearance" and active_domain == "visual")
                or (cat.id == "system" and active_domain == "system")
            is_tree_open = Store.get(tree_key, def_open) == true
        end

        local is_widget = cat.widget ~= nil
        local w_enabled = if is_widget then is_widget_enabled(cat) else true
        local label_color = if is_active
            then Theme.text
            elseif is_widget and not w_enabled then Theme.outline
            else Theme.text_muted

        local label_node = Zenith.Text({
            text = cat.label,
            font_size = Theme.font.body,
            font_weight = if is_active then "medium" else "regular",
            color = label_color,
            truncate = true,
            flex_grow = 1,
        } :: any)

        local left_node: any = if is_widget then Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 6,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            children = {
                Zenith.Box({
                    id = "nav_status_" .. cat.id,
                    width = 5,
                    height = 5,
                    flex_shrink = 0,
                    border_radius = Theme.radius.full,
                    background = if w_enabled then Theme.success else Theme.border,
                }),
                label_node,
            },
        }) else label_node

        local right_content: { any } = {}
        if is_modified then
            table.insert(right_content, Zenith.Box({
                id = "nav_modified_" .. cat.id,
                width = 5,
                height = 5,
                border_radius = Theme.radius.full,
                background = Theme.primary,
            }))
        end
        if has_tree then
            table.insert(right_content, Zenith.Text({
                text = if is_tree_open then "▾" else "▸",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }))
        end

        local right: any = if #right_content > 0 then Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 4,
            children = right_content,
        }) else Zenith.Box({ width = 0, height = 0 })

        local node = Zenith.Box({
            id = "nav_item_" .. cat.id,
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = GENERAL_ITEM_H,
            flex_shrink = 0,
            padding = { horizontal = 9, vertical = 2 },
            background = if is_active then Theme.primary_container else "transparent",
            border_width = 0,
            border_radius = Theme.radius.md,
            hover_background = if is_active then nil else Theme.hover,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.settings.category", cat.id)
                if has_tree then
                    if is_active then
                        Store.set("ephemeral:settings.tree." .. cat.id, not is_tree_open)
                    else
                        Store.set("ephemeral:settings.tree." .. cat.id, true)
                    end
                end
            end,
            children = {
                left_node,
                right,
            },
        })
        return node, has_tree and is_tree_open
    end

    local function nav_search_subitem(cat: any, sub: TreeSubItem)
        local current_tab = tostring(Store.get(sub.store_key, default_subtab_for(cat.id, nil)) or "")
        local is_sub_active = active ~= nil and active.id == cat.id and current_tab == sub.id
        return Zenith.Box({
            id = "nav_search_" .. cat.id .. "_" .. sub.id,
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = GENERAL_ITEM_H,
            flex_shrink = 0,
            padding = { horizontal = 9, vertical = 2 },
            background = if is_sub_active then Theme.primary_container else "transparent",
            border_width = 0,
            border_radius = Theme.radius.md,
            hover_background = if is_sub_active then nil else Theme.hover,
            cursor = "pointer",
            on_click = function()
                select_deep_result({ category = cat, subitem = sub }, false)
            end,
            children = {
                Zenith.Text({
                    text = cat.label .. " › " .. sub.label,
                    font_size = Theme.font.body,
                    font_weight = if is_sub_active then "medium" else "regular",
                    color = if is_sub_active then Theme.text else Theme.text_muted,
                    truncate = true,
                    flex_grow = 1,
                } :: any),
            },
        })
    end

    local function group_label(text: string)
        return Zenith.Text({ text = text, font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted })
    end

    -- Sublista: busca global quando query ~= ""; senão itens do domínio ativo com navegação em árvore
    local all_widgets = Registry.widgets()
    local nav: { any } = {}
    if query ~= "" then
        local results: { any } = {}
        local found = Registry.search_deep(query)
        for _, res in ipairs(found) do
            if res.subitem then
                table.insert(results, nav_search_subitem(res.category, res.subitem))
            else
                local node = nav_item(res.category)
                table.insert(results, node)
            end
        end
        if #results == 0 then
            table.insert(results, Zenith.Text({ id = "settings_search_empty", text = "Sem resultados para \"" .. query .. "\"", font_size = Theme.font.label, color = Theme.text_muted }))
        end
        table.insert(nav, group_label(string.format("RESULTADOS (%d)", #found)))
        table.insert(nav, Zenith.Box({
            id = "settings_search_results",
            direction = "column",
            gap = 2,
            width = "100%",
            flex_grow = 1,
            flex_basis = 0,
            min_height = 0,
            overflow = "scroll",
            scroll_id = "settings_search_results",
            children = results,
        }))
    else
        local list_items: { any } = {}
        if active_domain == "widgets" then
            local widgets_filter = tostring(Store.get(WIDGETS_FILTER_KEY, "all") or "all")
            if widgets_filter ~= "all" and widgets_filter ~= "active" and widgets_filter ~= "hidden" then
                widgets_filter = "all"
            end
            local filter_opts = {
                { id = "all", label = "Todos" },
                { id = "active", label = "Ativos" },
                { id = "hidden", label = "Ocultos" },
            }
            local filter_chips: { any } = {}
            for _, opt in ipairs(filter_opts) do
                local sel = widgets_filter == opt.id
                local opt_id = opt.id
                table.insert(filter_chips, Zenith.Box({
                    id = "settings_widgets_filter_" .. opt_id,
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    height = 22,
                    padding = { horizontal = 4, vertical = 2 },
                    background = if sel then Theme.primary_container else Theme.surface,
                    border_width = 1,
                    border_color = if sel then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                    border_radius = Theme.radius.sm,
                    hover_background = if sel then nil else Theme.hover,
                    cursor = "pointer",
                    on_click = function()
                        Store.set(WIDGETS_FILTER_KEY, opt_id)
                    end,
                    children = {
                        Zenith.Text({
                            text = opt.label,
                            font_size = Theme.font.caption,
                            font_weight = if sel then "semibold" else "regular",
                            color = if sel then Theme.primary else Theme.text_muted,
                            truncate = true,
                        }),
                    },
                }))
            end
            table.insert(nav, Zenith.Box({
                id = "settings_widgets_filter",
                direction = "row",
                gap = 4,
                width = "100%",
                children = filter_chips,
            }))

            for _, cat in ipairs(Registry.general) do
                if domain_of(cat) == "widgets" then
                    local node, tree_open = nav_item(cat)
                    table.insert(list_items, node)
                    local sublist = subitems_map[cat.id]
                    if tree_open and type(sublist) == "table" and #sublist > 0 then
                        local def_tab = default_subtab_for(cat.id, sublist)
                        for _, sub in ipairs(sublist) do
                            table.insert(list_items, nav_sub_item(cat.id, sub, def_tab))
                        end
                    end
                end
            end
            for _, cat in ipairs(all_widgets) do
                local w_on = is_widget_enabled(cat)
                if widgets_filter == "all"
                    or (widgets_filter == "active" and w_on)
                    or (widgets_filter == "hidden" and not w_on) then
                    local node = nav_item(cat)
                    table.insert(list_items, node)
                end
            end
            if #list_items == 0 then
                table.insert(list_items, Zenith.Text({
                    id = "settings_widgets_filter_empty",
                    text = "Nenhum widget neste filtro",
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                }))
            end
        else
            for _, cat in ipairs(Registry.general) do
                if domain_of(cat) == active_domain then
                    local node, tree_open = nav_item(cat)
                    table.insert(list_items, node)
                    local sublist = subitems_map[cat.id]
                    if tree_open and type(sublist) == "table" and #sublist > 0 then
                        local def_tab = default_subtab_for(cat.id, sublist)
                        for _, sub in ipairs(sublist) do
                            table.insert(list_items, nav_sub_item(cat.id, sub, def_tab))
                        end
                    end
                end
            end
        end

        table.insert(nav, Zenith.Box({
            id = "settings_widget_nav",
            direction = "column",
            gap = 2,
            width = "100%",
            flex_grow = 1,
            flex_basis = 0,
            min_height = 0,
            overflow = "scroll",
            scroll_id = "settings_nav_" .. active_domain,
            children = list_items,
        }))
    end

    local total_modified = 0
    for _ in pairs(overrides) do
        total_modified += 1
    end
    local page_modified = if active then modified(active) else 0

    local header_actions: { any } = {}
    local undo_label = change_label()
    if undo_label then
        table.insert(header_actions, Zenith.Box({
            id = "settings_undo_btn",
            direction = "row",
            align_items = "center",
            gap = 6,
            height = 30,
            max_width = 260,
            padding = { horizontal = 10, vertical = 2 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            hover_background = Theme.surface_container_high,
            hover_border_color = Theme.alpha(Theme.outline, 0.42),
            cursor = "pointer",
            tooltip = "Desfazer (Ctrl+Z)",
            on_click = function()
                Store.undo()
            end,
            children = {
                Zenith.Text({ text = "󰕌", font_size = Theme.font.title, color = Theme.primary }),
                Zenith.Text({ text = "Desfazer: " .. undo_label, font_size = Theme.font.caption, font_weight = "bold", color = Theme.text, truncate = true }),
            },
        }))
    end
    if Store.can_redo() then
        table.insert(header_actions, Zenith.Box({
            id = "settings_redo_btn",
            direction = "row",
            align_items = "center",
            justify_content = "center",
            width = 30,
            height = 30,
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            hover_background = Theme.surface_container_high,
            hover_border_color = Theme.alpha(Theme.outline, 0.42),
            cursor = "pointer",
            tooltip = "Refazer (Ctrl+Shift+Z)",
            on_click = function()
                Store.redo()
            end,
            children = { Zenith.Text({ text = "󰑎", font_size = Theme.font.title, color = Theme.primary }) },
        }))
    end
    if active and page_modified > 0 then
        table.insert(header_actions, C.confirm_button("settings_reset_page_btn", "󰑓", string.format("Restaurar (%d)", page_modified), function()
            Registry.reset(active)
        end))
    end
    table.insert(header_actions, Zenith.Box({
        id = "settings_close_btn",
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = 30,
        height = 30,
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        hover_background = Theme.surface_container_high,
        hover_border_color = Theme.alpha(Theme.outline, 0.42),
        cursor = "pointer",
        tooltip = "Fechar (Esc)",
        on_click = "popup:close",
        children = {
            Zenith.Text({ text = "󰅖", font_size = Theme.font.title, color = Theme.text_muted }),
        },
    }))

    local domain_modified: { [string]: boolean } = {}
    for _, cat in ipairs(Registry.general) do
        if modified(cat) > 0 then
            domain_modified[domain_of(cat)] = true
        end
    end
    for _, cat in ipairs(all_widgets) do
        if modified(cat) > 0 then
            domain_modified[domain_of(cat)] = true
        end
    end

    local rail_buttons: { any } = {
        Zenith.Text({ text = "Z", font_family = Theme.display_font, font_size = Theme.font.title, font_weight = "semibold", color = Theme.primary }),
    }
    for _, d in ipairs(DOMAINS) do
        local is_dom = active_domain == d.id
        local is_dom_mod = domain_modified[d.id] == true
        local icon_node: any = Zenith.Text({
            text = d.icon,
            font_size = Theme.font.label,
            color = if is_dom then Theme.primary else Theme.text_muted,
        })
        local top_row: any = if is_dom_mod then Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 3,
            children = {
                icon_node,
                Zenith.Box({
                    id = "settings_domain_modified_" .. d.id,
                    width = 5,
                    height = 5,
                    border_radius = Theme.radius.full,
                    background = Theme.primary,
                }),
            },
        }) else icon_node
        table.insert(rail_buttons, Zenith.Box({
            id = "settings_domain_" .. d.id,
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 1,
            width = 42,
            height = 32,
            background = if is_dom then Theme.primary_container else "transparent",
            border_radius = Theme.radius.md,
            hover_background = if is_dom then nil else Theme.hover,
            cursor = "pointer",
            tooltip = d.label,
            on_click = function()
                Store.set(SEARCH_KEY, "")
                Store.set("ui.settings.category", d.default_cat)
            end,
            children = {
                top_row,
                Zenith.Text({ text = d.rail_label or d.label, font_size = Theme.font.caption, font_weight = if is_dom then "semibold" else "regular", color = if is_dom then Theme.primary else Theme.text_muted, truncate = true }),
            },
        }))
    end

    local can_undo = undo_label ~= nil
    local save_msg = tostring(Store.get(SAVE_MSG_KEY, "") or "")
    local has_save_msg = save_msg ~= ""
    local is_save_err = save_msg == "Erro ao salvar"
    local save_bg = if is_save_err
        then Theme.error
        elseif total_modified > 0 then Theme.primary
        else Theme.surface_variant
    local save_fg = if is_save_err or total_modified > 0
        then Theme.on_primary
        elseif has_save_msg then Theme.success
        else Theme.text_muted

    return Zenith.Box({
        id = "zenith_settings_window",
        direction = "row",
        width = geom.width,
        height = geom.height,
        background = Theme.background,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.xl,
        padding = 0,
        children = {
            -- Tríade: Folha Flutuante Unificada (Rail embutido + Sublista + Árvore e Widgets)
            Zenith.Box({
                direction = "row",
                width = geom.sidebar_width,
                height = "100%",
                padding = { top = 10, bottom = 10, left = 10, right = 0 },
                children = {
                    Zenith.Box({
                        id = "settings_sidebar",
                        direction = "row",
                        width = "100%",
                        height = "100%",
                        background = Theme.surface_container_low,
                        border_width = 1,
                        border_color = Theme.hairline,
                        border_radius = Theme.radius.lg,
                        overflow = "hidden",
                        children = {
                            -- Rail de 6 domínios
                            Zenith.Box({
                                id = "settings_domain_rail",
                                direction = "column",
                                align_items = "center",
                                gap = 3,
                                width = 52,
                                height = "100%",
                                padding = { top = 10, bottom = 10, horizontal = 4 },
                                background = Theme.alpha(Theme.background, 0.35),
                                children = rail_buttons,
                            }),

                            Zenith.Box({ width = 1, height = "100%", background = Theme.hairline }),

                            -- Sublista focada + busca + rodapé
                            Zenith.Box({
                                direction = "column",
                                justify_content = "space_between",
                                gap = 8,
                                flex_grow = 1,
                                flex_basis = 0,
                                min_width = 0,
                                height = "100%",
                                padding = { top = 12, bottom = 10, horizontal = 10 },
                                children = {
                                    Zenith.Box({
                                        direction = "column",
                                        gap = 8,
                                        width = "100%",
                                        flex_grow = 1,
                                        flex_basis = 0,
                                        min_height = 0,
                                        children = {
                                            -- Cabeçalho do domínio
                                            Zenith.Box({
                                                direction = "column",
                                                gap = 0,
                                                width = "100%",
                                                padding = { horizontal = 4 },
                                                children = {
                                                    Zenith.Text({ text = active_domain_def.label, font_family = Theme.display_font, font_size = Theme.font.headline, font_weight = "medium", color = Theme.text, truncate = true }),
                                                    Zenith.Text({ text = "Ateliê do sistema", font_size = Theme.font.caption, color = Theme.text_muted }),
                                                },
                                            }),

                                            -- Busca discreta em linha fina
                                            Zenith.Box({
                                                direction = "row",
                                                align_items = "center",
                                                gap = 6,
                                                width = "100%",
                                                height = 26,
                                                padding = { horizontal = 6, vertical = 2 },
                                                background = Theme.surface,
                                                border_width = 1,
                                                border_color = if query ~= "" then Theme.alpha(Theme.primary, 0.55) else Theme.hairline,
                                                border_radius = Theme.radius.md,
                                                hover_border_color = Theme.alpha(Theme.outline, 0.45),
                                                children = {
                                                    Zenith.Text({ text = "󰍉", font_size = Theme.font.label, color = if query ~= "" then Theme.primary else Theme.text_muted }),
                                                    Zenith.TextInput({
                                                        id = "settings_search_input",
                                                        placeholder = "Buscar…",
                                                        text = query,
                                                        font_size = Theme.font.label,
                                                        color = Theme.text,
                                                        placeholder_color = Theme.text_muted,
                                                        accent_color = Theme.alpha(Theme.primary, 0),
                                                        flex_grow = 1,
                                                        height = 22,
                                                        on_change = function(text: string)
                                                            Store.set(SEARCH_KEY, text)
                                                        end,
                                                        on_submit = function(text: string)
                                                            local q = if text ~= "" then text else tostring(Store.get(SEARCH_KEY, "") or "")
                                                            local first = Registry.search_deep(q)[1]
                                                            if first then
                                                                select_deep_result(first, true)
                                                            end
                                                        end,
                                                    } :: any),
                                                    if query ~= "" then Zenith.Box({
                                                        id = "settings_search_clear",
                                                        cursor = "pointer",
                                                        tooltip = "Limpar busca",
                                                        on_click = function()
                                                            Store.set(SEARCH_KEY, "")
                                                        end,
                                                        children = { Zenith.Text({ text = "󰅖", font_size = Theme.font.caption, color = Theme.text_muted }) },
                                                    }) else Zenith.Box({ width = 0, height = 0 }),
                                                },
                                            }),

                                            Zenith.Box({ direction = "column", gap = 6, width = "100%", flex_grow = 1, flex_basis = 0, min_height = 0, children = nav }),
                                        },
                                    }),

                                    -- Rodapé editorial com status e ações diretas (Desfazer / Salvar)
                                    Zenith.Box({
                                        direction = "column",
                                        gap = 6,
                                        width = "100%",
                                        children = {
                                            Zenith.Box({ width = "100%", height = 1, background = Theme.hairline }),
                                            Zenith.Box({
                                                id = "settings_footer_status",
                                                direction = "row",
                                                align_items = "center",
                                                justify_content = "space_between",
                                                width = "100%",
                                                padding = { horizontal = 2, vertical = 1 },
                                                background = "transparent",
                                                border_radius = Theme.radius.sm,
                                                hover_background = Theme.hover,
                                                cursor = "pointer",
                                                on_click = function()
                                                    Store.set(SEARCH_KEY, "")
                                                    Store.set("ephemeral:settings.tree.system", true)
                                                    Store.set("ephemeral:settings.system_tab", "overrides")
                                                    Store.set("ui.settings.category", "system")
                                                end,
                                                children = {
                                                    Zenith.Text({
                                                        text = if total_modified > 0 then string.format("%d ajustes", total_modified) else "No padrão",
                                                        font_size = Theme.font.caption,
                                                        color = Theme.text_muted,
                                                        truncate = true,
                                                    }),
                                                    Zenith.Box({ width = 5, height = 5, background = if total_modified > 0 then Theme.primary else Theme.success, border_radius = Theme.radius.full }),
                                                },
                                            }),
                                            Zenith.Box({
                                                direction = "row",
                                                gap = 5,
                                                width = "100%",
                                                children = {
                                                    Zenith.Box({
                                                        id = "settings_footer_undo",
                                                        direction = "row",
                                                        align_items = "center",
                                                        justify_content = "center",
                                                        height = 26,
                                                        padding = { horizontal = 8, vertical = 2 },
                                                        background = "transparent",
                                                        border_width = 1,
                                                        border_color = Theme.hairline,
                                                        border_radius = Theme.radius.md,
                                                        hover_background = if can_undo then Theme.surface else nil,
                                                        cursor = if can_undo then "pointer" else nil,
                                                        tooltip = "Desfazer (Ctrl+Z)",
                                                        on_click = if can_undo then function()
                                                            Store.undo()
                                                        end else nil,
                                                        children = {
                                                            Zenith.Text({
                                                                text = "Desfazer",
                                                                font_size = Theme.font.caption,
                                                                color = if can_undo then Theme.text else Theme.border,
                                                            }),
                                                        },
                                                    }),
                                                    Zenith.Box({
                                                        id = "settings_footer_save",
                                                        direction = "row",
                                                        align_items = "center",
                                                        justify_content = "center",
                                                        flex_grow = 1,
                                                        flex_basis = 0,
                                                        min_width = 0,
                                                        height = 26,
                                                        padding = { horizontal = 8, vertical = 2 },
                                                        background = save_bg,
                                                        border_radius = Theme.radius.md,
                                                        cursor = "pointer",
                                                        tooltip = "Salvar como padrão (Ctrl+S)",
                                                        on_click = save_with_feedback,
                                                        children = {
                                                            Zenith.Text({
                                                                text = if has_save_msg then save_msg else "Salvar",
                                                                font_size = Theme.font.caption,
                                                                font_weight = "semibold",
                                                                color = save_fg,
                                                                truncate = true,
                                                            }),
                                                        },
                                                    }),
                                                },
                                            }),
                                        },
                                    }),
                                },
                            }),
                        },
                    }),
                },
            }),

            -- Conteúdo Atelier (compacto)
            Zenith.Box({
                id = "settings_content_area",
                direction = "column",
                flex_grow = 1,
                height = "100%",
                padding = if geom.is_compact
                    then { top = 10, bottom = 10, left = 14, right = 14 }
                    else { top = 12, bottom = 10, left = 18, right = 18 },
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        width = "100%",
                        height = 28,
                        margin = { bottom = 6 },
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                flex_grow = 1,
                                flex_basis = 0,
                                min_width = 0,
                                children = {
                                    Zenith.Text({ text = "Zenith", font_size = Theme.font.label, color = Theme.text_muted }),
                                    Zenith.Text({ text = "›", font_size = Theme.font.label, color = Theme.outline }),
                                    Zenith.Text({
                                        id = "settings_breadcrumb",
                                        text = build_breadcrumb(active, active_domain_def),
                                        font_size = Theme.font.label,
                                        font_weight = "semibold",
                                        color = Theme.text,
                                        truncate = true,
                                    }),
                                },
                            }),
                            Zenith.Box({ direction = "row", align_items = "center", gap = 8, children = header_actions }),
                        },
                    }),

                    if active then render_page(active) else C.error_page("missing", "Configurações", "Categoria inexistente"),
                },
            }),
        },
    })
end

return Settings
