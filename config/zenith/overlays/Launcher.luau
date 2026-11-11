--!strict
-- Zenith Desktop Shell — Application Launcher (Cápsula Flutuante em Lista)
-- Busca rápida, navegação por categorias, ícones nativos e execução de aplicativos desktop

local Store = Zenith.import("core/store")
local Overlay = Zenith.import("core/overlay")
local Theme = Zenith.import("core/theme")
local Keys = Zenith.import("core/keys")
local Calc = Zenith.import("launcher/calc")
local Apps = Zenith.import("launcher/apps")
local Windows = Zenith.import("launcher/windows")
local View = Zenith.import("launcher/view")

type Category = { id: string, label: string, icon: string, pattern: string? }

local CATEGORIES: { Category } = Apps.CATEGORIES
local evaluate_calc = Calc.evaluate_calc
local _sanitize_copy_val = Calc.sanitize_copy_val
local url_encode = Calc.url_encode
local filter_and_sort_windows = Windows.filter_and_sort_windows
local build_window_item = Windows.build_window_item

local function set_active_category(cat_id: string)
    Store.set("ui.launcher.category", cat_id)
    Store.set("selected_index", 1)
    if type((Zenith :: any).set_selected_index) == "function" then
        (Zenith :: any).set_selected_index(1)
    end
end

local function current_category_index(): number
    local cur = Store.get("ui.launcher.category", "all")
    for i, cat in ipairs(CATEGORIES) do
        if cat.id == cur then
            return i
        end
    end
    return 1
end

local function cycle_category(delta: number)
    local cur_idx = current_category_index()
    local n = #CATEGORIES
    local next_idx = ((cur_idx - 1 + delta) % n + n) % n + 1
    local cat = CATEGORIES[next_idx]
    if cat then
        set_active_category(cat.id)
    end
end

local last_actionable_count = 0

Keys.on("launcher", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        local query = if type((Zenith :: any).get_search_query) == "function"
            then (Zenith :: any).get_search_query()
            else Store.get("search_query", "")
        local query_str = tostring(query or "")
        if #query_str > 0 then
            Store.set("search_query", "")
            Store.set("selected_index", 1)
            if type((Zenith :: any).set_search_query) == "function" then
                (Zenith :: any).set_search_query("")
            end
            if type((Zenith :: any).set_selected_index) == "function" then
                (Zenith :: any).set_selected_index(1)
            end
            return true
        end
        return "close"
    end

    -- Alt+1..Alt+N: vai direto à N-ésima categoria
    if mods and mods.alt and not mods.ctrl then
        local num = tonumber(key)
        if num and num >= 1 and num <= #CATEGORIES then
            local cat = CATEGORIES[num]
            if cat then
                set_active_category(cat.id)
                return true
            end
        end
    end

    -- Tab / Shift+Tab (ou Ctrl+Tab / Ctrl+Shift+Tab): navegação circular entre categorias
    if (key == "Tab" or key == "tab" or key == "ISO_Left_Tab") and not (mods and mods.alt) then
        local is_ctrl = mods and mods.ctrl == true
        local tab_behavior = Store.get("launcher.tab_behavior", "categories")
        if is_ctrl or tab_behavior == "categories" then
            local delta = if mods and mods.shift then -1 else 1
            cycle_category(delta)
            return true
        end
        return nil
    end

    -- Atalhos Readline / Vim: Ctrl+N / Ctrl+J (baixo), Ctrl+P / Ctrl+K (cima)
    if mods and mods.ctrl and not mods.alt then
        local lkey = string.lower(key)
        if lkey == "n" or lkey == "j" then
            local max_count = if last_actionable_count > 0 then last_actionable_count else 30
            local cur = if type((Zenith :: any).get_selected_index) == "function"
                then (Zenith :: any).get_selected_index()
                else Store.get("selected_index", 1)
            local next_idx = math.min(cur + 1, max_count)
            if next_idx ~= cur then
                Store.set("selected_index", next_idx)
                if type((Zenith :: any).set_selected_index) == "function" then
                    (Zenith :: any).set_selected_index(next_idx)
                end
            end
            return true
        elseif lkey == "p" or lkey == "k" then
            local cur = if type((Zenith :: any).get_selected_index) == "function"
                then (Zenith :: any).get_selected_index()
                else Store.get("selected_index", 1)
            local next_idx = math.max(cur - 1, 1)
            if next_idx ~= cur then
                Store.set("selected_index", next_idx)
                if type((Zenith :: any).set_selected_index) == "function" then
                    (Zenith :: any).set_selected_index(next_idx)
                end
            end
            return true
        end
    end

    return nil
end)

local SAMPLE_APPS = {
    {
        name = "Terminal",
        comment = "Emulador de terminal",
        exec = "foot",
        icon = "foot",
        categories = { "System", "Utility" },
    },
    {
        name = "Navegador Web",
        comment = "Navegador de internet veloz e seguro",
        exec = "brave",
        icon = "brave-browser",
        categories = { "Network", "WebBrowser" },
    },
    {
        name = "Editor de Código",
        comment = "Ambiente de desenvolvimento",
        exec = "code",
        icon = "code",
        categories = { "Development", "IDE" },
    },
    {
        name = "Gerenciador de Arquivos",
        comment = "Acesse e organize seus arquivos",
        exec = "nautilus",
        icon = "org.gnome.Nautilus",
        categories = { "System", "FileManager" },
    },
    {
        name = "Reprodutor de Música",
        comment = "Ouça suas músicas e podcasts",
        exec = "spotify",
        icon = "spotify",
        categories = { "AudioVideo", "Audio", "Player" },
    },
}

local function Launcher()
    local is_prev = Overlay.is_preview()
    local query = if is_prev
        then ""
        elseif type((Zenith :: any).get_search_query) == "function"
        then (Zenith :: any).get_search_query()
        else Store.get("search_query", "")
    local selected_idx = if is_prev
        then 1
        elseif type((Zenith :: any).get_selected_index) == "function"
        then (Zenith :: any).get_selected_index()
        else Store.get("selected_index", 1)
    local max_apps = math.max(1, tonumber(Store.get("launcher.max_results", 30)) or 30)
    local active_cat = if is_prev then "all" else Store.get("ui.launcher.category", "all")
    local launcher_w = Store.get("launcher.width", 640)
    local item_h = Store.get("launcher.item_height", 52)
    local view_mode = Store.get("launcher.view_mode", "list")
    local sort_mode = Store.get("launcher.sort_mode", "frequent")
    local show_categories = Store.get("launcher.show_categories", true)
    local enable_cmd_mode = Store.get("launcher.enable_cmd_mode", true)
    local enable_calc_mode = Store.get("launcher.enable_calc_mode", true)
    local tab_behavior = Store.get("launcher.tab_behavior", "categories")
    local score_frequency_boost = Store.get("launcher.score_frequency_boost", true) ~= false
    local enable_windows_search = Store.get("launcher.enable_windows_search", true)

    -- Detect @ windows mode
    local is_at_mode = not is_prev and enable_windows_search and string.sub(query, 1, 1) == "@"
    local at_term = if is_at_mode then (string.match(string.sub(query, 2), "^%s*(.-)%s*$") or "") else ""

    -- Detect command mode (: or > or !)
    local is_cmd_mode = not is_prev and enable_cmd_mode and not is_at_mode and (string.sub(query, 1, 1) == ":" or string.sub(query, 1, 1) == ">" or string.sub(query, 1, 1) == "!")
    local raw_cmd = if is_cmd_mode then string.sub(query, 2) else ""
    local cmd_trimmed = string.gsub(raw_cmd, "^%s+", "")

    local _calc_num: number?, calc_str: string? = nil
    if not is_prev and enable_calc_mode and not is_cmd_mode and not is_at_mode and #query > 0 then
        _calc_num, calc_str = evaluate_calc(query)
    end

    -- Obter lista de aplicativos via serviço nativo do Zenith. Sem busca (ordem por uso) ou com
    -- categoria, pede o índice inteiro e só corta em max_apps depois de filtrar/ordenar — senão os
    -- apps frequentes ou da categoria além dos primeiros N (alfabéticos) nunca apareciam.
    local filtered_apps = {}
    if is_prev then
        for _, app in ipairs(SAMPLE_APPS) do
            table.insert(filtered_apps, app)
        end
    else
        local apps = {}
        local search_term = if is_cmd_mode then "" else query
        local pattern = if active_cat == "all" then nil else Apps.category_pattern(active_cat)
        local whole_index = search_term == "" or pattern ~= nil
        local ok, res = pcall(function()
            local get_apps = (Zenith :: any).Services.Launcher
            if not is_at_mode and type(get_apps) == "function" then
                return get_apps(search_term, if whole_index then 2000 else max_apps)
            end
            return {}
        end)
        if ok and type(res) == "table" then
            apps = res
        end

        local counts = Store.get("ui.launcher.counts", {})
        local lasts = Store.get("ui.launcher.last", {})
        local counts_tbl = if type(counts) == "table" then counts else {}
        local lasts_tbl = if type(lasts) == "table" then lasts else {}
        local now: number? = nil
        if type(os) == "table" and type(os.time) == "function" then
            local ok_time, cur_time = pcall(os.time)
            if ok_time and type(cur_time) == "number" then
                now = cur_time
            end
        end

        filtered_apps = Apps.filter_and_sort_apps(
            apps,
            active_cat,
            search_term,
            sort_mode,
            score_frequency_boost,
            max_apps,
            counts_tbl,
            lasts_tbl,
            now
        )
    end

    -- Obter lista de janelas abertas via serviço nativo do Zenith (Hyprland / Clients)
    local raw_clients = {}
    if enable_windows_search then
        if is_prev then
            raw_clients = Windows.SAMPLE_WINDOWS
        else
            local ok_c, res_c = pcall(function()
                local get_clients = (Zenith :: any).Services.Clients
                if type(get_clients) == "function" then
                    return get_clients()
                end
                return {}
            end)
            if ok_c and type(res_c) == "table" then
                raw_clients = res_c
            end
        end
    end

    local matching_windows = {}
    if enable_windows_search then
        if is_at_mode then
            matching_windows = filter_and_sort_windows(raw_clients, at_term)
            while #matching_windows > max_apps do
                table.remove(matching_windows)
            end
        elseif is_prev or #query > 0 then
            matching_windows = filter_and_sort_windows(raw_clients, query)
        end
    end
    local normal_window_count = if is_at_mode then 0 else math.min(#matching_windows, 3)

    -- Construtor de Linhas
    local app_items = {}
    local actionable_count = 0

    -- Se estiver em modo de comando, adicionar card de execução rápida no topo
    if is_cmd_mode and #cmd_trimmed > 0 then
        actionable_count += 1
        local is_selected = (actionable_count == selected_idx)
        table.insert(app_items, View.build_cmd_card(cmd_trimmed, is_selected))
    end

    -- Se houver resultado aritmético válido, adicionar card de calculadora no topo
    if not is_prev and calc_str ~= nil then
        actionable_count += 1
        local is_selected = (actionable_count == selected_idx)
        table.insert(app_items, View.build_calc_card(calc_str, is_selected))
    end

    local is_compact = (view_mode == "compact")
    local effective_item_h = if is_compact then math.min(item_h, 44) else item_h
    local icon_box_size = if is_compact then 28 else 36
    local icon_img_size = if is_compact then 18 else 24

    -- Resultados de Janelas Abertas (Modo @ ou até 3 janelas com rótulo "JANELAS" em busca normal)
    if is_at_mode then
        for i, win in ipairs(matching_windows) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            table.insert(app_items, build_window_item(win, i, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
        end
    elseif enable_windows_search and normal_window_count > 0 then
        table.insert(app_items, Zenith.Box({
            id = "launcher_section_windows",
            direction = "row",
            align_items = "center",
            width = "100%",
            padding = { horizontal = 4, vertical = 2 },
            margin = { top = 2 },
            children = {
                Zenith.Text({
                    text = "JANELAS",
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = Theme.text_muted,
                }),
            },
        }))
        for i = 1, normal_window_count do
            local win = matching_windows[i]
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            table.insert(app_items, build_window_item(win, i, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
        end
    end

    local show_actions = #query > 0 and Store.get("launcher.show_actions", true) ~= false
    for i, app in ipairs(filtered_apps) do
        actionable_count += 1
        local is_selected = (actionable_count == selected_idx)
        table.insert(app_items, View.build_app_item(app, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size, icon_img_size))
        -- Desktop Actions só do 1º resultado (até 4), para a lista não dobrar de tamanho
        local actions = (app :: any).actions
        if i == 1 and show_actions and type(actions) == "table" then
            for a_idx, action in ipairs(actions) do
                if a_idx > 4 then
                    break
                end
                actionable_count += 1
                table.insert(app_items, View.build_action_item(action, actionable_count, actionable_count == selected_idx, is_prev, math.floor(effective_item_h * 0.7)))
            end
        end
    end

    -- Fallback de busca na web (sem resultados ou como último item da lista)
    local enable_web_search = Store.get("launcher.web_search_fallback", true)
    local engine_setting = tostring(Store.get("launcher.web_search_engine", "https://duckduckgo.com/?q=") or "")
    if not is_prev and not is_cmd_mode and not is_at_mode and enable_web_search and #query > 0 and engine_setting ~= "none" then
        local engine_url = "https://duckduckgo.com/?q="
        local engine_name = "DuckDuckGo"
        if engine_setting == "google" then
            engine_url = "https://www.google.com/search?q="
            engine_name = "Google"
        elseif engine_setting == "duckduckgo" then
            engine_url = "https://duckduckgo.com/?q="
            engine_name = "DuckDuckGo"
        elseif string.find(engine_setting, "^https?://") then
            engine_url = engine_setting
            if string.find(engine_setting, "google") then
                engine_name = "Google"
            elseif string.find(engine_setting, "duckduckgo") then
                engine_name = "DuckDuckGo"
            else
                engine_name = "Web"
            end
        end

        local search_url = string.gsub(engine_url, "'", "") .. url_encode(query)
        actionable_count += 1
        local is_selected = (actionable_count == selected_idx)
        local is_lone_result = (#filtered_apps == 0 and normal_window_count == 0)

        table.insert(app_items, View.build_web_search_card(
            query,
            search_url,
            engine_name,
            is_selected,
            is_compact,
            effective_item_h,
            icon_box_size,
            is_lone_result
        ))
    end

    last_actionable_count = actionable_count

    -- Pílulas de Categoria
    local category_pills = {}
    for idx, cat in ipairs(CATEGORIES) do
        local is_active = (cat.id == active_cat)
        table.insert(category_pills, Zenith.Box({
            id = (if is_prev then "cat_pill_preview_" else "cat_pill_") .. cat.id,
            direction = "row",
            align_items = "center",
            gap = 6,
            padding = { horizontal = 10, vertical = 4 },
            background = if is_active then Theme.primary else Theme.surface_variant,
            border_width = 1,
            border_color = if is_active then Theme.primary else Theme.border,
            border_radius = Theme.radius.full,
            hover_border_color = if is_active or is_prev then nil else Theme.outline,
            cursor = if is_prev then "default" else "pointer",
            tooltip = string.format("%s (Alt+%d • Tab)", cat.label, idx),
            on_click = if is_prev then nil else function()
                set_active_category(cat.id)
            end,
            children = {
                Zenith.Text({
                    text = cat.icon,
                    font_size = 12,
                    color = if is_active then Theme.on_primary else Theme.text_muted,
                }),
                Zenith.Text({
                    text = cat.label,
                    font_size = Theme.font.caption,
                    font_weight = if is_active then "bold" else "medium",
                    color = if is_active then Theme.on_primary else Theme.text,
                }),
                Zenith.Text({
                    text = tostring(idx),
                    font_size = Theme.font.caption,
                    color = if is_active then Theme.on_primary else Theme.text_muted,
                }),
            },
        }))
    end

    return Zenith.Box({
        id = if is_prev then "zenith_launcher_preview" else "zenith_launcher_window",
        direction = "column",
        width = if is_prev then math.min(tonumber(launcher_w) or 640, 520) else launcher_w,
        height = if is_prev then 380 else "100%",
        background = Theme.background,
        border_width = 1,
        border_color = Theme.border,
        border_radius = Theme.radius.xl,
        padding = { horizontal = 16, top = 16, bottom = 16 },
        gap = 10,
        children = {
            -- Top Search Bar Header
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                height = 46,
                flex_shrink = 0,
                padding = { horizontal = 14, vertical = 6 },
                background = Theme.surface_variant,
                border_width = 1,
                border_color = Theme.primary,
                border_radius = Theme.radius.lg,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 10,
                        flex_grow = 1,
                        children = {
                            Zenith.Text({
                                text = if is_at_mode then "󰖲" elseif is_cmd_mode then "󰞷" else "󰍉",
                                font_size = 18,
                                color = Theme.primary,
                            }),
                            Zenith.TextInput({
                                id = "launcher_search_input",
                                placeholder = if enable_cmd_mode then "Pesquise aplicativos ou :comando..." else "Pesquise aplicativos...",
                                text = query,
                                font_size = 13,
                                color = Theme.text,
                                placeholder_color = Theme.text_muted,
                                -- A moldura do campo já fica no destaque: sem anel duplo, seleção no tom do tema
                                accent_color = Theme.alpha(Theme.primary, 0),
                                flex_grow = 1,
                                height = 32,
                                active = not is_prev,
                                on_change = if is_prev then nil else function(new_text: string)
                                    Store.set("search_query", new_text)
                                    Store.set("selected_index", 1)
                                    if type((Zenith :: any).set_search_query) == "function" then
                                        (Zenith :: any).set_search_query(new_text)
                                    end
                                    if type((Zenith :: any).set_selected_index) == "function" then
                                        (Zenith :: any).set_selected_index(1)
                                    end
                                end,
                            }),
                        },
                    }),
                    if #query > 0 then
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            justify_content = "center",
                            width = 24,
                            height = 24,
                            background = Theme.surface,
                            border_radius = Theme.radius.sm,
                            border_width = 1,
                            border_color = Theme.border,
                            hover_background = if is_prev then nil else Theme.surface_container_high,
                            cursor = if is_prev then "default" else "pointer",
                            on_click = if is_prev then nil else "search:clear",
                            children = {
                                Zenith.Text({ text = "󰅖", font_size = Theme.font.label, color = Theme.text_muted }),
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
                            hover_background = if is_prev then nil else Theme.surface_container_high,
                            cursor = if is_prev then "default" else "pointer",
                            on_click = if is_prev then nil else "popup:close",
                            children = {
                                Zenith.Text({ text = "ESC", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
                            },
                        }),
                },
            }),

            -- Categorias (Filtros Rápidos, se ativadas)
            if show_categories then
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    width = "100%",
                    height = 28,
                    flex_shrink = 0,
                    children = category_pills,
                })
            else nil,

            -- Lista de Aplicativos (Scroll Bounded)
            -- Ocupa o espaço que sobra (launcher.height manda); o engine rola até a linha selecionada
            if #app_items > 0 then
                Zenith.Box({
                    id = "launcher_apps_scroll",
                    direction = "column",
                    width = "100%",
                    flex_grow = 1,
                    flex_basis = 0,
                    min_height = 0,
                    overflow = "scroll",
                    scroll_id = "launcher_apps_scroll",
                    gap = 6,
                    padding = { horizontal = 0, top = 2, bottom = 2 },
                    children = app_items,
                })
            else
                Overlay.empty("󰅙", if is_at_mode then "Nenhuma janela aberta corresponde" elseif #query > 0 then "Nenhum aplicativo para \"" .. query .. "\"" else "Nenhum aplicativo nesta categoria"),

            -- Footer de Navegação e Atalhos
            Zenith.Box({
                id = "launcher_footer",
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                height = 24,
                flex_shrink = 0,
                border_width = 0,
                background = Theme.background,
                margin = { top = 6 },
                padding = { horizontal = 4 },
                children = {
                    Zenith.Text({
                        text = if is_at_mode
                            then string.format("%d janelas", #matching_windows)
                            else string.format("%d apps%s", #filtered_apps, if enable_cmd_mode then " • : para comando" else ""),
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 10,
                        children = {
                            if tab_behavior == "items" then
                                Zenith.Text({ text = "tab itens", font_size = Theme.font.caption, color = Theme.text_muted })
                            else
                                Zenith.Text({ text = "tab categoria", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = "ctrl+n/p", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = "↑↓ navegar", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = "↵ abrir", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = "esc fechar", font_size = Theme.font.caption, color = Theme.text_muted }),
                        },
                    }),
                },
            }),
        },
    })
end

-- Janela layer-shell: teclado exclusivo e foco no campo de busca ao abrir
local function LauncherOverlay()
    local card = Launcher()
    if Overlay.is_preview() then
        return card
    end
    local anchor, margin = Overlay.placement(nil)
    return Zenith.Window({
        anchor = anchor,
        margins = margin,
        width = Store.get("launcher.width", 640),
        height = Store.get("launcher.height", 580),
        layer = "overlay",
        keyboard = "exclusive",
        focus = "launcher_search_input",
        ui_scale = Overlay.ui_scale(),
        children = { card },
    } :: any)
end

Overlay.register("Launcher", LauncherOverlay)
return LauncherOverlay()
