--!strict
-- Zenith Desktop Shell — Application Launcher (Cápsula Flutuante em Lista)
-- Busca rápida, navegação por categorias, ícones nativos e execução de aplicativos desktop

local Store = Zenith.import("core/store")
local Overlay = Zenith.import("core/overlay")
local Theme = Zenith.import("core/theme")

type Category = { id: string, label: string, icon: string, pattern: string? }

local CATEGORIES: { Category } = {
    { id = "all", label = "Todos", icon = "󰀻", pattern = nil },
    { id = "dev", label = "Dev", icon = "󰅩", pattern = "develop|ide|editor|programming" },
    { id = "web", label = "Web", icon = "󰖟", pattern = "network|web|browser|internet" },
    { id = "media", label = "Mídia", icon = "󰝚", pattern = "audio|video|media|music|player" },
    { id = "system", label = "Sistema", icon = "󰒓", pattern = "system|utility|settings|terminal" },
    { id = "games", label = "Jogos", icon = "󰊖", pattern = "game|steam|emulator" },
}

local function get_category_icon(categories: { string }?, name: string?, exec: string?): string
    local str = string.lower((name or "") .. " " .. (exec or ""))
    if string.find(str, "terminal") or string.find(str, "kitty") or string.find(str, "alacritty") or string.find(str, "ghostty") or string.find(str, "foot") then
        return "󰞷"
    elseif string.find(str, "code") or string.find(str, "nvim") or string.find(str, "neovim") or string.find(str, "editor") or string.find(str, "sublime") then
        return "󰅩"
    elseif string.find(str, "brave") or string.find(str, "firefox") or string.find(str, "chrome") or string.find(str, "chromium") or string.find(str, "browser") then
        return "󰖟"
    elseif string.find(str, "file") or string.find(str, "nautilus") or string.find(str, "thunar") or string.find(str, "dolphin") or string.find(str, "pcmanfm") then
        return "󰉋"
    elseif string.find(str, "spotify") or string.find(str, "music") or string.find(str, "audio") or string.find(str, "mpv") or string.find(str, "vlc") then
        return "󰝚"
    elseif string.find(str, "discord") or string.find(str, "slack") or string.find(str, "telegram") or string.find(str, "chat") then
        return "󰭹"
    end

    if categories then
        for _, c in ipairs(categories) do
            local lc = string.lower(c)
            if string.find(lc, "develop") or string.find(lc, "ide") then
                return "󰅩"
            elseif string.find(lc, "network") or string.find(lc, "web") or string.find(lc, "browser") then
                return "󰖟"
            elseif string.find(lc, "audio") or string.find(lc, "music") then
                return "󰝚"
            elseif string.find(lc, "video") then
                return "󰕼"
            elseif string.find(lc, "game") then
                return "󰊖"
            elseif string.find(lc, "graphic") or string.find(lc, "photography") then
                return "󰹑"
            elseif string.find(lc, "system") or string.find(lc, "utility") or string.find(lc, "settings") then
                return "󰒓"
            end
        end
    end
    return "󰀻"
end

local function matches_category(app: any, cat_id: string): boolean
    if cat_id == "all" then
        return true
    end
    local selected_cat = nil
    for _, c in ipairs(CATEGORIES) do
        if c.id == cat_id then
            selected_cat = c
            break
        end
    end
    if not selected_cat or not selected_cat.pattern then
        return true
    end

    local haystack = string.lower((app.name or "") .. " " .. (app.comment or "") .. " " .. (app.exec or ""))
    if app.categories then
        for _, c in ipairs(app.categories) do
            haystack = haystack .. " " .. string.lower(c)
        end
    end

    for p in string.gmatch(selected_cat.pattern, "[^|]+") do
        if string.find(haystack, p) then
            return true
        end
    end
    return false
end

local function Launcher()
    local query = if type((Zenith :: any).get_search_query) == "function"
        then (Zenith :: any).get_search_query()
        else Store.get("search_query", "")
    local selected_idx = if type((Zenith :: any).get_selected_index) == "function"
        then (Zenith :: any).get_selected_index()
        else Store.get("selected_index", 1)
    local max_apps = Store.get("launcher.max_results", 30)
    local active_cat = Store.get("ui.launcher.category", "all")
    local launcher_w = Store.get("launcher.width", 640)
    local launcher_h = Store.get("launcher.height", 580)
    local item_h = Store.get("launcher.item_height", 52)
    local view_mode = Store.get("launcher.view_mode", "list")
    local sort_mode = Store.get("launcher.sort_mode", "frequent")
    local show_categories = Store.get("launcher.show_categories", true)
    local enable_cmd_mode = Store.get("launcher.enable_cmd_mode", true)

    -- Detect command mode (: or > or !)
    local is_cmd_mode = enable_cmd_mode and (string.sub(query, 1, 1) == ":" or string.sub(query, 1, 1) == ">" or string.sub(query, 1, 1) == "!")
    local raw_cmd = if is_cmd_mode then string.sub(query, 2) else ""
    local cmd_trimmed = string.gsub(raw_cmd, "^%s+", "")

    -- Obter lista de aplicativos filtrados via serviço nativo do Zenith
    local apps = {}
    local search_term = if is_cmd_mode then "" else query
    local ok, res = pcall(function()
        local get_apps = (Zenith :: any).Services.Launcher
        if type(get_apps) == "function" then
            return get_apps(search_term, max_apps)
        end
        return {}
    end)
    if ok and type(res) == "table" then
        apps = res
    end

    -- Frequência de uso
    local launch_counts = Store.get("launcher.launch_counts", {})
    if type(launch_counts) ~= "table" then
        launch_counts = {}
    end

    -- Filtrar por categoria
    local filtered_apps = {}
    for _, app in ipairs(apps) do
        if matches_category(app, active_cat) then
            table.insert(filtered_apps, app)
        end
    end

    -- Ordenação da lista
    if #query == 0 and active_cat == "all" then
        if sort_mode == "frequent" then
            table.sort(filtered_apps, function(a: any, b: any)
                local count_a = (a.id and launch_counts[a.id]) or 0
                local count_b = (b.id and launch_counts[b.id]) or 0
                if count_a ~= count_b then
                    return count_a > count_b
                end
                return (a.name or "") < (b.name or "")
            end)
        else
            table.sort(filtered_apps, function(a: any, b: any)
                return (a.name or "") < (b.name or "")
            end)
        end
    end

    -- Construtor de Linhas
    local app_items = {}

    -- Se estiver em modo de comando, adicionar card de execução rápida no topo
    if is_cmd_mode and #cmd_trimmed > 0 then
        local is_selected = (selected_idx == 1)
        table.insert(app_items, Zenith.Box({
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
            border_radius = 10,
            hover_border_color = if is_selected then nil else Theme.outline,
            cursor = "pointer",
            on_click = "cmd:" .. cmd_trimmed,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 12,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            justify_content = "center",
                            width = 36,
                            height = 36,
                            background = Theme.primary,
                            border_radius = 8,
                            children = {
                                Zenith.Text({ text = "󰞷", font_size = 18, color = Theme.on_primary }),
                            },
                        }),
                        Zenith.Box({
                            direction = "column",
                            gap = 2,
                            children = {
                                Zenith.Text({
                                    text = "Executar: " .. cmd_trimmed,
                                    font_size = 13,
                                    font_weight = "bold",
                                    color = Theme.text,
                                }),
                                Zenith.Text({
                                    text = "Executa comando diretamente no terminal",
                                    font_size = 10,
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
                    background = Theme.primary,
                    border_radius = 4,
                    children = {
                        Zenith.Text({ text = "↵ EXECUTAR", font_size = Theme.font.caption, font_weight = "bold", color = Theme.on_primary }),
                    },
                }),
            },
        }))
    end

    -- Construtor de Linhas de Aplicativos
    local base_idx_offset = if (is_cmd_mode and #cmd_trimmed > 0) then 1 else 0
    local is_compact = (view_mode == "compact")
    local effective_item_h = if is_compact then math.min(item_h, 44) else item_h
    local icon_box_size = if is_compact then 28 else 36
    local icon_img_size = if is_compact then 18 else 24

    for idx, app in ipairs(filtered_apps) do
        local display_idx = idx + base_idx_offset
        local is_selected = (display_idx == selected_idx)
        local bg_color = if is_selected then Theme.primary_container else "transparent"
        local border_color = if is_selected then Theme.primary else "transparent"

        table.insert(app_items, Zenith.Box({
            id = "launcher_item_" .. tostring(display_idx),
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = effective_item_h,
            padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
            background = bg_color,
            border_width = 1,
            border_color = border_color,
            border_radius = 10,
            hover_background = if is_selected then nil else Theme.hover,
            cursor = "pointer",
            on_click = "launch:" .. (app.exec or ""),
            children = {
                -- Ícone + Nome + Descrição
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = if is_compact then 10 else 12,
                    max_width = launcher_w - 120,
                    children = {
                        -- Container de Ícone Nativo / SVG / Fallback
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            justify_content = "center",
                            width = icon_box_size,
                            height = icon_box_size,
                            background = if is_selected then Theme.surface else Theme.surface_variant,
                            border_width = 1,
                            border_color = Theme.border,
                            border_radius = 8,
                            children = {
                                if app.icon and #app.icon > 0 then
                                    Zenith.Image({
                                        src = app.icon,
                                        width = icon_img_size,
                                        height = icon_img_size,
                                    })
                                else
                                    Zenith.Text({
                                        text = get_category_icon(app.categories, app.name, app.exec),
                                        font_size = if is_compact then 14 else 18,
                                        color = if is_selected then Theme.primary else Theme.text_muted,
                                    }),
                            },
                        }),
                        -- Textos do App
                        Zenith.Box({
                            direction = "column",
                            gap = 1,
                            max_width = launcher_w - 180,
                            overflow = "hidden",
                            children = {
                                Zenith.Text({
                                    text = app.name or "App",
                                    font_size = if is_compact then 12 else 13,
                                    font_weight = if is_selected then "bold" else "semibold",
                                    color = Theme.text,
                                }),
                                if not is_compact then
                                    Zenith.Text({
                                        text = if app.comment and #app.comment > 0 then app.comment else (app.exec or ""),
                                        font_size = 10,
                                        color = Theme.text_muted,
                                        max_width = launcher_w - 200,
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
                    children = {
                        if is_selected then
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                padding = { horizontal = 6, vertical = 2 },
                                background = Theme.primary,
                                border_radius = 4,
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
                                border_radius = 4,
                                border_width = 1,
                                border_color = Theme.border,
                                children = {
                                    Zenith.Text({
                                        text = (app.categories and app.categories[1]) or "App",
                                        font_size = Theme.font.caption,
                                        color = Theme.text_muted,
                                    }),
                                },
                            }),
                    },
                }),
            },
        }))
    end

    -- Pílulas de Categoria
    local category_pills = {}
    for _, cat in ipairs(CATEGORIES) do
        local is_active = (cat.id == active_cat)
        table.insert(category_pills, Zenith.Box({
            id = "cat_pill_" .. cat.id,
            direction = "row",
            align_items = "center",
            gap = 6,
            padding = { horizontal = 10, vertical = 4 },
            background = if is_active then Theme.primary else Theme.surface_variant,
            border_width = 1,
            border_color = if is_active then Theme.primary else Theme.border,
            border_radius = 14,
            hover_border_color = if is_active then nil else Theme.outline,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.launcher.category", cat.id)
                Store.set("selected_index", 1)
                if type((Zenith :: any).set_selected_index) == "function" then
                    (Zenith :: any).set_selected_index(1)
                end
            end,
            children = {
                Zenith.Text({
                    text = cat.icon,
                    font_size = 12,
                    color = if is_active then Theme.on_primary else Theme.text_muted,
                }),
                Zenith.Text({
                    text = cat.label,
                    font_size = 10,
                    font_weight = if is_active then "bold" else "medium",
                    color = if is_active then Theme.on_primary else Theme.text,
                }),
            },
        }))
    end

    local overhead_h = 46 + (if show_categories then 38 else 0) + 24 + 48
    local scroll_h = math.max(200, launcher_h - overhead_h)

    return Zenith.Box({
        id = "zenith_launcher_window",
        direction = "column",
        width = launcher_w,
        height = launcher_h,
        background = Theme.background,
        border_width = 1,
        border_color = Theme.border,
        border_radius = 18,
        padding = { horizontal = 16, top = 16, bottom = 12 },
        gap = 10,
        children = {
            -- Top Search Bar Header
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                height = 46,
                padding = { horizontal = 14, vertical = 6 },
                background = Theme.surface_variant,
                border_width = 1,
                border_color = Theme.primary,
                border_radius = 12,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 10,
                        flex_grow = 1,
                        children = {
                            Zenith.Text({
                                text = if is_cmd_mode then "󰞷" else "󰍉",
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
                                active = true,
                                on_change = function(new_text: string)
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
                            border_radius = 6,
                            border_width = 1,
                            border_color = Theme.border,
                            hover_background = Theme.surface_container_high,
                            cursor = "pointer",
                            on_click = "search:clear",
                            children = {
                                Zenith.Text({ text = "󰅖", font_size = 11, color = Theme.text_muted }),
                            },
                        })
                    else
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.surface,
                            border_radius = 4,
                            border_width = 1,
                            border_color = Theme.border,
                            hover_background = Theme.surface_container_high,
                            cursor = "pointer",
                            on_click = "popup:close",
                            children = {
                                Zenith.Text({ text = "ESC", font_size = 9, font_weight = "bold", color = Theme.text_muted }),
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
                    children = category_pills,
                })
            else nil,

            -- Lista de Aplicativos (Scroll Bounded)
            Zenith.Box({
                id = "launcher_apps_scroll",
                direction = "column",
                width = "100%",
                height = scroll_h,
                overflow = "scroll",
                gap = 6,
                padding = { horizontal = 0, top = 2, bottom = 12 },
                children = if #app_items > 0 then app_items else {
                    Zenith.Box({
                        direction = "column",
                        align_items = "center",
                        justify_content = "center",
                        width = "100%",
                        height = 300,
                        gap = 8,
                        children = {
                            Zenith.Text({ text = "󰅙", font_size = 32, color = Theme.text_muted }),
                            Zenith.Text({ text = "Nenhum aplicativo encontrado para \"" .. query .. "\"", font_size = 12, color = Theme.text_muted }),
                        },
                    }),
                },
            }),

            -- Footer de Navegação e Atalhos
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                height = 24,
                border_width = 0,
                padding = { horizontal = 4 },
                children = {
                    Zenith.Text({
                        text = string.format("%d apps%s", #filtered_apps, if enable_cmd_mode then " • : para comando" else ""),
                        font_size = 10,
                        color = Theme.text_muted,
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 12,
                        children = {
                            Zenith.Text({ text = "↑↓ navegar", font_size = 10, color = Theme.text_muted }),
                            Zenith.Text({ text = "↵ abrir", font_size = 10, color = Theme.text_muted }),
                            Zenith.Text({ text = "esc fechar", font_size = 10, color = Theme.text_muted }),
                        },
                    }),
                },
            }),
        },
    })
end

-- Janela layer-shell: teclado exclusivo e foco no campo de busca ao abrir
local anchor, margin = Overlay.placement(nil, 6)
return Zenith.Window({
    anchor = anchor,
    margins = margin,
    width = Store.get("launcher.width", 640),
    height = Store.get("launcher.height", 580),
    layer = "overlay",
    keyboard = "exclusive",
    focus = "launcher_search_input",
    children = { Launcher() },
} :: any)
