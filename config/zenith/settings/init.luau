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
local GENERAL_ITEM_H = 32
local SEARCH_KEY = "ephemeral:settings.search"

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

-- Teclado (além de Tab/setas/Enter do engine): Ctrl+Z/Ctrl+Shift+Z desfaz/refaz, Ctrl+F busca,
-- Ctrl+↑/↓ (ou PageUp/PageDown) troca de página. Com campo de texto em edição, Ctrl+Z é do campo.
Keys.on("settings", function(key: string, mods: any): any
    if mods.ctrl and key == "f" then
        return "focus:settings_search_input"
    end
    if mods.input then
        return nil
    end
    if mods.ctrl and (key == "z" or key == "y") then
        if (key == "z" and mods.shift) or key == "y" then
            return Store.redo()
        end
        return Store.undo()
    end
    if (mods.ctrl and key == "Up") or key == "PageUp" then
        step_category(-1)
        return true
    end
    if (mods.ctrl and key == "Down") or key == "PageDown" then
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

local function Settings()
    local active_category = Store.get("ui.settings.category", "bar")
    local query = tostring(Store.get(SEARCH_KEY, "") or "")
    local active = Registry.get(active_category) or Registry.get("bar")
    local overrides = Store.overrides()
    local geom = Geometry.current()

    local function modified(cat: any): number
        return Registry.modified_count(cat, overrides)
    end

    -- Item da sidebar: ícone + rótulo (+ • se a página difere do config.json) + selo/estado à direita
    local function nav_item(cat: any, compact: boolean)
        local is_active = active ~= nil and active.id == cat.id
        local badge_text, badge_on = "", false
        if cat.badge then
            badge_text, badge_on = cat.badge()
        end
        local right: any
        if compact then
            right = Zenith.Box({ width = 6, height = 6, border_radius = Theme.radius.full, background = if badge_on then Theme.primary else Theme.border })
        elseif badge_text ~= "" then
            right = Zenith.Box({
                direction = "row",
                align_items = "center",
                flex_shrink = 0,
                padding = { horizontal = 6, vertical = 1 },
                background = if badge_on then Theme.primary_container else Theme.surface_variant,
                border_radius = Theme.radius.full,
                children = {
                    Zenith.Text({ text = badge_text, font_size = Theme.font.caption, font_weight = "medium", color = if badge_on then Theme.primary else Theme.text_muted }),
                },
            })
        else
            right = Zenith.Box({ width = 0, height = 0 })
        end
        local label: { any } = {
            Zenith.Text({ text = cat.icon, font_size = if compact then Theme.font.title else Theme.font.headline, color = if is_active then Theme.primary else Theme.text_muted }),
            Zenith.Text({ text = cat.label, font_size = if compact then Theme.font.body else Theme.font.title, font_weight = if is_active then "semibold" else "regular", color = if is_active then Theme.primary else Theme.text, truncate = true }),
        }
        if modified(cat) > 0 then
            table.insert(label, Zenith.Box({ id = "nav_modified_" .. cat.id, width = 5, height = 5, border_radius = Theme.radius.full, background = Theme.warning }))
        end
        return Zenith.Box({
            id = "nav_item_" .. cat.id,
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = GENERAL_ITEM_H,
            flex_shrink = 0,
            padding = { horizontal = 10, vertical = 4 },
            background = if is_active then Theme.primary_container else "transparent",
            gradient = if is_active then Theme.gradient("soft") else nil,
            border_width = 1,
            border_color = if is_active then Theme.alpha(Theme.primary, 0.45) else "transparent",
            border_radius = Theme.radius.md,
            hover_background = if is_active then nil else Theme.hover,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.settings.category", cat.id)
            end,
            children = {
                -- Rótulo encolhe e trunca; o selo à direita nunca sai da sidebar
                Zenith.Box({ direction = "row", align_items = "center", gap = 10, flex_grow = 1, flex_basis = 0, min_width = 0, children = label }),
                right,
            },
        })
    end

    local function group_label(text: string)
        return Zenith.Text({ text = text, font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted })
    end

    -- Navegação: busca ativa = lista única de resultados; senão gerais + widgets (rolável)
    local nav: { any } = {}
    if query ~= "" then
        local results: { any } = {}
        local found = Registry.search(query)
        for _, cat in ipairs(found) do
            table.insert(results, nav_item(cat, geom.is_compact or (cat.widget ~= nil and cat.id ~= "clock" and cat.id ~= "telemetry")))
        end
        if #results == 0 then
            table.insert(results, Zenith.Text({ id = "settings_search_empty", text = "Nada encontrado para \"" .. query .. "\"", font_size = Theme.font.label, color = Theme.text_muted }))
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
        local general: { any } = {}
        for _, cat in ipairs(Registry.general) do
            table.insert(general, nav_item(cat, geom.is_compact))
        end
        local widgets: { any } = {}
        for _, cat in ipairs(Registry.widgets()) do
            table.insert(widgets, nav_item(cat, true))
        end
        table.insert(nav, Zenith.Box({ direction = "column", gap = 2, width = "100%", children = general }))
        table.insert(nav, group_label("WIDGETS DA BARRA"))
        table.insert(nav, Zenith.Box({
            id = "settings_widget_nav",
            direction = "column",
            gap = 2,
            width = "100%",
            flex_grow = 1,
            flex_basis = 0,
            min_height = 0,
            overflow = "scroll",
            scroll_id = "settings_widget_nav",
            children = widgets,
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
        table.insert(header_actions, C.confirm_button("settings_reset_page_btn", "󰑓", string.format("Restaurar página (%d)", page_modified), function()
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
        on_click = "popup:close",
        children = {
            Zenith.Text({ text = "󰅖", font_size = Theme.font.title, color = Theme.text_muted }),
        },
    }))

    return Zenith.Box({
        id = "zenith_settings_window",
        direction = "row",
        width = geom.width,
        height = geom.height,
        background = Theme.background,
        border_width = 1,
        border_color = Theme.alpha(Theme.primary, if Theme.is_dark then 0.22 else 0.30),
        border_radius = Theme.radius.xl,
        padding = 0,
        children = {
            -- Sidebar
            Zenith.Box({
                id = "settings_sidebar",
                direction = "column",
                justify_content = "space_between",
                gap = 10,
                width = geom.sidebar_width,
                height = "100%",
                background = Theme.surface_container_low,
                border_width = 0,
                padding = if geom.is_compact then 10 else 14,
                children = {
                    Zenith.Box({
                        direction = "column",
                        gap = 10,
                        width = "100%",
                        flex_grow = 1,
                        flex_basis = 0,
                        min_height = 0,
                        children = {
                            -- Marca
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 8,
                                padding = { horizontal = 6, vertical = 4 },
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        justify_content = "center",
                                        width = 26,
                                        height = 26,
                                        background = Theme.primary,
                                        gradient = Theme.gradient("accent"),
                                        shadow = Theme.glow(nil, 0.30),
                                        border_radius = Theme.radius.md,
                                        children = { Zenith.Text({ text = "󰘵", font_size = Theme.font.headline, color = Theme.on_primary }) },
                                    }),
                                    Zenith.Box({ direction = "column", children = {
                                        Zenith.Text({ text = "ZENITH SHELL", font_size = if geom.is_compact then Theme.font.body else Theme.font.title, font_weight = "bold", color = Theme.primary }),
                                        Zenith.Text({ text = "Configurações", font_size = Theme.font.caption, color = Theme.text_muted }),
                                    } }),
                                },
                            }),

                            -- Busca (rótulo, id e palavras-chave; sem acento/caixa)
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                width = "100%",
                                height = 30,
                                padding = { horizontal = 10, vertical = 2 },
                                background = Theme.surface,
                                border_width = 1,
                                border_color = if query ~= "" then Theme.alpha(Theme.primary, 0.7) else Theme.hairline,
                                border_radius = Theme.radius.md,
                                hover_border_color = Theme.alpha(Theme.outline, 0.45),
                                children = {
                                    Zenith.Text({ text = "󰍉", font_size = Theme.font.body, color = if query ~= "" then Theme.primary else Theme.text_muted }),
                                    Zenith.TextInput({
                                        id = "settings_search_input",
                                        placeholder = "Buscar configuração…",
                                        text = query,
                                        font_size = Theme.font.label,
                                        color = Theme.text,
                                        placeholder_color = Theme.text_muted,
                                        accent_color = Theme.alpha(Theme.primary, 0),
                                        flex_grow = 1,
                                        height = 24,
                                        on_change = function(text: string)
                                            Store.set(SEARCH_KEY, text)
                                        end,
                                        on_submit = function(text: string)
                                            -- Enter abre o primeiro resultado e limpa a busca
                                            local q = if text ~= "" then text else tostring(Store.get(SEARCH_KEY, "") or "")
                                            local first = Registry.search(q)[1]
                                            if first then
                                                Store.set("ui.settings.category", first.id)
                                                Store.set(SEARCH_KEY, "")
                                            end
                                        end,
                                    } :: any),
                                    if query ~= "" then Zenith.Box({
                                        id = "settings_search_clear",
                                        cursor = "pointer",
                                        on_click = function()
                                            Store.set(SEARCH_KEY, "")
                                        end,
                                        children = { Zenith.Text({ text = "󰅖", font_size = Theme.font.label, color = Theme.text_muted }) },
                                    }) else Zenith.Box({ width = 0, height = 0 }),
                                },
                            }),

                            Zenith.Box({ direction = "column", gap = 6, width = "100%", flex_grow = 1, flex_basis = 0, min_height = 0, children = nav }),
                        },
                    }),

                    -- Rodapé: alterações em runtime ainda fora do config.json (abre Sistema)
                    Zenith.Box({
                        id = "settings_footer_status",
                        direction = "column",
                        gap = 2,
                        width = "100%",
                        padding = { horizontal = 10, vertical = 6 },
                        background = Theme.surface_variant,
                        border_width = 1,
                        border_color = Theme.hairline,
                        border_radius = Theme.radius.md,
                        hover_background = Theme.surface_container_high,
                        cursor = "pointer",
                        on_click = function()
                            Store.set("ui.settings.category", "system")
                        end,
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                children = {
                                    Zenith.Box({ width = 6, height = 6, background = if total_modified > 0 then Theme.warning else Theme.success, border_radius = Theme.radius.full }),
                                    Zenith.Text({
                                        text = if total_modified > 0 then string.format("%d alterações pendentes", total_modified) else "Igual ao config.json",
                                        font_size = Theme.font.caption,
                                        font_weight = "semibold",
                                        color = Theme.text,
                                    }),
                                },
                            }),
                            Zenith.Text({
                                text = if total_modified > 0 then "Sistema › salvar no config.json" else "Mudanças aplicadas ao vivo",
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),

            Zenith.Box({ width = 1, height = "100%", background = Theme.hairline }),

            -- Conteúdo
            Zenith.Box({
                id = "settings_content_area",
                direction = "column",
                flex_grow = 1,
                height = "100%",
                padding = { top = 14, bottom = 12, left = 16, right = 16 },
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        width = "100%",
                        height = 32,
                        margin = { bottom = 8 },
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                children = {
                                    Zenith.Text({ text = "Zenith", font_size = Theme.font.body, color = Theme.text_muted }),
                                    Zenith.Text({ text = "›", font_size = Theme.font.body, color = Theme.outline }),
                                    Zenith.Text({ text = "Configurações", font_size = Theme.font.body, color = Theme.text_muted }),
                                    Zenith.Text({ text = "›", font_size = Theme.font.body, color = Theme.outline }),
                                    Zenith.Text({
                                        id = "settings_breadcrumb",
                                        text = if active then active.breadcrumb else "Barra de Status",
                                        font_size = Theme.font.body,
                                        font_weight = "bold",
                                        color = Theme.primary,
                                    }),
                                },
                            }),
                            Zenith.Box({ direction = "row", align_items = "center", gap = 8, children = header_actions }),
                        },
                    }),

                    if active then render_page(active) else C.error_page("missing", "Configurações", "categoria inexistente"),
                },
            }),
        },
    })
end

return Settings
