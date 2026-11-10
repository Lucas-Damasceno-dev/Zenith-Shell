--!strict
-- Zenith Desktop Shell — Application Launcher (Cápsula Flutuante em Lista)
-- Busca rápida, navegação por categorias, ícones nativos e execução de aplicativos desktop

local Store = Zenith.import("core/store")
local Overlay = Zenith.import("core/overlay")
local Theme = Zenith.import("core/theme")
local Keys = Zenith.import("core/keys")

type Category = { id: string, label: string, icon: string, pattern: string? }

local CATEGORIES: { Category } = {
    { id = "all", label = "Todos", icon = "󰀻", pattern = nil },
    { id = "dev", label = "Dev", icon = "󰅩", pattern = "develop|ide|editor|programming" },
    { id = "web", label = "Web", icon = "󰖟", pattern = "network|web|browser|internet" },
    { id = "media", label = "Mídia", icon = "󰝚", pattern = "audio|video|media|music|player" },
    { id = "system", label = "Sistema", icon = "󰒓", pattern = "system|utility|settings|terminal" },
    { id = "games", label = "Jogos", icon = "󰊖", pattern = "game|steam|emulator" },
}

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

-- Categorias principais do freedesktop.org exibidas em português no selo da linha
local XDG_LABELS: { [string]: string } = {
    AudioVideo = "Mídia", Audio = "Áudio", Video = "Vídeo", Development = "Dev", Education = "Educação",
    Game = "Jogos", Graphics = "Gráficos", Network = "Rede", Office = "Escritório", Science = "Ciência",
    Settings = "Ajustes", System = "Sistema", Utility = "Utilitário",
}

local function category_label(app: any): string
    local first = app.categories and app.categories[1]
    if type(first) ~= "string" or first == "" then
        return "App"
    end
    return XDG_LABELS[first] or first
end

-- Chave da contagem de uso (o engine incrementa ui.launcher.counts.<chave> a cada launch:<exec>;
-- mesma regra de launch_count_key no Rust)
local function count_key(exec: string): string
    return (string.gsub(string.sub(exec, 1, 64), "[^%w_%-]", "_"))
end

-- Recência de uso: 1 se < 7 dias, 0.6 se < 30 dias, 0.3 caso contrário (sem last: 0.5; sem os.time: 1)
local function calculate_recency(last_ts: number?, now: number?): number
    if not now then
        return 1
    end
    if not last_ts then
        return 0.5
    end
    local diff = now - last_ts
    if diff < 7 * 86400 then
        return 1
    elseif diff < 30 * 86400 then
        return 0.6
    else
        return 0.3
    end
end

local function category_pattern(cat_id: string): string?
    for _, c in ipairs(CATEGORIES) do
        if c.id == cat_id then
            return c.pattern
        end
    end
    return nil
end

local function matches_category(app: any, pattern: string?): boolean
    if not pattern then
        return true
    end

    local haystack = string.lower((app.name or "") .. " " .. (app.comment or "") .. " " .. (app.exec or ""))
    if app.categories then
        for _, c in ipairs(app.categories) do
            haystack = haystack .. " " .. string.lower(c)
        end
    end

    for p in string.gmatch(pattern, "[^|]+") do
        if string.find(haystack, p) then
            return true
        end
    end
    return false
end

-- Sanitização de valor para cópia segura via wl-copy (só dígitos, ponto e sinais)
local function sanitize_copy_val(str: string): string
    return (string.gsub(str, "[^%d%.%-%+]", ""))
end

-- Codificação percent-encoding para URLs (RFC 3986)
local function url_encode(str: string): string
    return (string.gsub(str, "([^%w%-_.~])", function(c: string)
        return string.format("%%%02X", string.byte(c))
    end))
end

-- Avaliador seguro de expressões aritméticas com parser próprio
-- Suporta +, -, *, /, %, ^, parênteses e vírgula decimal
local function evaluate_calc(raw_query: string): (number?, string?)
    local trimmed = string.match(raw_query, "^%s*(.-)%s*$") or ""
    if #trimmed == 0 then
        return nil, nil
    end

    local expr = trimmed
    if string.sub(trimmed, 1, 1) == "=" then
        expr = string.match(string.sub(trimmed, 2), "^%s*(.-)%s*$") or ""
        if #expr == 0 then
            return nil, nil
        end
    else
        -- Modo implícito (sem '='): exige pelo menos um operador e um dígito
        if not string.find(expr, "[%+%-*%%/%^]") or not string.find(expr, "%d") then
            return nil, nil
        end
    end

    -- Substitui vírgula decimal por ponto
    local normalized = string.gsub(expr, ",", ".")

    -- Validação estrita de caracteres permitidos (%% escapa % no padrão Luau)
    if string.find(normalized, "[^%d%s%+%-*%%/%^%(%)%.]") then
        return nil, nil
    end

    -- Tokenizer
    local tokens: { string } = {}
    local i = 1
    local len = #normalized
    local has_digit = false

    while i <= len do
        local c = string.sub(normalized, i, i)
        if string.find(c, "%s") then
            i += 1
        elseif string.find(c, "[%+%-*%%/%^%(%)]") then
            table.insert(tokens, c)
            i += 1
        elseif string.find(c, "[%d%.]") then
            local num_str = string.match(normalized, "^%d*%.?%d+", i)
            if not num_str then
                num_str = string.match(normalized, "^%d+%.?", i)
            end
            if not num_str or #num_str == 0 then
                return nil, nil
            end
            if string.find(num_str, "%d") then
                has_digit = true
            end
            table.insert(tokens, num_str)
            i += #num_str
        else
            return nil, nil
        end
    end

    if #tokens == 0 or not has_digit then
        return nil, nil
    end

    -- Parser recursivo descendente
    local pos = 1
    local function peek(): string?
        return tokens[pos]
    end
    local function get(): string?
        local t = tokens[pos]
        pos += 1
        return t
    end

    local parse_expr: () -> number?
    local parse_term: () -> number?
    local parse_power: () -> number?
    local parse_unary: () -> number?
    local parse_factor: () -> number?

    parse_expr = function(): number?
        local left = parse_term()
        if left == nil then return nil end
        while peek() == "+" or peek() == "-" do
            local op = get()
            local right = parse_term()
            if right == nil then return nil end
            if op == "+" then
                left = left + right
            else
                left = left - right
            end
        end
        return left
    end

    parse_term = function(): number?
        local left = parse_power()
        if left == nil then return nil end
        while peek() == "*" or peek() == "/" or peek() == "%" do
            local op = get()
            local right = parse_power()
            if right == nil then return nil end
            if op == "*" then
                left = left * right
            elseif op == "/" then
                if right == 0 then return nil end
                left = left / right
            elseif op == "%" then
                if right == 0 then return nil end
                left = left % right
            end
        end
        return left
    end

    parse_power = function(): number?
        local left = parse_unary()
        if left == nil then return nil end
        if peek() == "^" then
            get()
            local right = parse_power()
            if right == nil then return nil end
            left = left ^ right
        end
        return left
    end

    parse_unary = function(): number?
        if peek() == "+" then
            get()
            return parse_unary()
        elseif peek() == "-" then
            get()
            local sub = parse_unary()
            return if sub ~= nil then -sub else nil
        end
        return parse_factor()
    end

    parse_factor = function(): number?
        local t = get()
        if t == nil then return nil end
        if t == "(" then
            local inside = parse_expr()
            if inside == nil then return nil end
            if get() ~= ")" then return nil end
            return inside
        end
        local n = tonumber(t)
        return n
    end

    local res = parse_expr()
    if res == nil or pos <= #tokens then
        return nil, nil
    end

    if res ~= res or res == math.huge or res == -math.huge then
        return nil, nil
    end

    local formatted: string
    if math.floor(res) == res and math.abs(res) < 1e14 then
        formatted = string.format("%.0f", res)
    else
        formatted = string.format("%.10g", res)
    end

    return res, formatted
end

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

local SAMPLE_WINDOWS = {
    {
        address = "0x12345678",
        title = "Editor de Código — main.rs",
        class = "code",
        workspace = 1,
        focused = false,
    },
    {
        address = "0x87654321",
        title = "Documentação — Firefox",
        class = "firefox",
        workspace = 2,
        focused = true,
    },
}

local function filter_and_sort_windows(clients: { any }, term: string): { any }
    local filtered: { any } = {}
    local term_lower = string.lower(term)

    for _, win in ipairs(clients) do
        local addr = win.address
        if type(addr) == "string" and #addr > 0 then
            local class_raw = tostring(win.class or "")
            local class_lower = string.lower(class_raw)
            -- Ignorar a própria janela do zenith (class contendo "zenith")
            if not string.find(class_lower, "zenith", 1, true) then
                local title_raw = tostring(win.title or "")
                local title_lower = string.lower(title_raw)
                local matches = false
                if #term_lower == 0 then
                    matches = true
                else
                    if string.find(title_lower, term_lower, 1, true) or string.find(class_lower, term_lower, 1, true) then
                        matches = true
                    end
                end

                if matches then
                    table.insert(filtered, {
                        address = addr,
                        title = if #title_raw > 0 then title_raw else class_raw,
                        class = class_raw,
                        workspace = tonumber(win.workspace) or 1,
                        focused = (win.focused == true),
                    })
                end
            end
        end
    end

    table.sort(filtered, function(a: any, b: any)
        -- Ordem: focada por último; demais por workspace e título
        local a_focused = (a.focused == true)
        local b_focused = (b.focused == true)
        if a_focused ~= b_focused then
            return not a_focused
        end

        local ws_a = tonumber(a.workspace) or 0
        local ws_b = tonumber(b.workspace) or 0
        if ws_a ~= ws_b then
            return ws_a < ws_b
        end

        local title_a = string.lower(tostring(a.title or a.class or ""))
        local title_b = string.lower(tostring(b.title or b.class or ""))
        if title_a ~= title_b then
            return title_a < title_b
        end

        return string.lower(tostring(a.class or "")) < string.lower(tostring(b.class or ""))
    end)

    return filtered
end

local function build_window_item(
    win: any,
    idx: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number
): any
    local bg_color = if is_selected then Theme.primary_container else "transparent"
    local border_color = if is_selected then Theme.primary else "transparent"
    local win_icon = get_category_icon(nil, win.title, win.class)
    if win_icon == "󰀻" then
        win_icon = "󰖲"
    end
    local ws_num = tonumber(win.workspace) or 1

    return Zenith.Box({
        id = "launcher_window_" .. tostring(idx),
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
        on_click = if is_prev then nil else "focus:" .. (win.address or ""),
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
                                text = win_icon,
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
                                text = win.title or "Janela",
                                font_size = if is_compact then 12 else 13,
                                font_weight = if is_selected then "bold" else "semibold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = win.class or "",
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
                        background = Theme.surface,
                        border_radius = Theme.radius.xs,
                        border_width = 1,
                        border_color = Theme.border,
                        children = {
                            Zenith.Text({
                                text = string.format("WS %d", ws_num),
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                            }),
                        },
                    }),
                    if is_selected then
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.primary,
                            border_radius = Theme.radius.xs,
                            children = {
                                Zenith.Text({
                                    text = "↵ FOCAR",
                                    font_size = Theme.font.caption,
                                    font_weight = "bold",
                                    color = Theme.on_primary,
                                }),
                            },
                        })
                    else nil,
                },
            }),
        },
    })
end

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
        local pattern = if active_cat == "all" then nil else category_pattern(active_cat)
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

        -- Filtrar por categoria
        for _, app in ipairs(apps) do
            if matches_category(app, pattern) then
                table.insert(filtered_apps, app)
            end
        end

        -- Ordenação da lista (com busca, frequência e recência ajustam ranking do serviço)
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

        if #search_term == 0 then
            if sort_mode == "frequent" then
                local score: { [any]: number } = {}
                for _, app in ipairs(filtered_apps) do
                    local key = count_key(tostring(app.exec or ""))
                    local uses = math.max(0, tonumber(counts_tbl[key]) or 0)
                    local last_ts = tonumber(lasts_tbl[key])
                    local rec = calculate_recency(last_ts, now)
                    score[app] = uses * rec
                end
                table.sort(filtered_apps, function(a: any, b: any)
                    local sa = score[a] or 0
                    local sb = score[b] or 0
                    if sa ~= sb then
                        return sa > sb
                    end
                    return string.lower(a.name or "") < string.lower(b.name or "")
                end)
            else
                table.sort(filtered_apps, function(a: any, b: any)
                    return string.lower(a.name or "") < string.lower(b.name or "")
                end)
            end
        elseif score_frequency_boost then
            local score: { [any]: number } = {}
            local orig_idx: { [any]: number } = {}
            local peso = 3
            for i, app in ipairs(filtered_apps) do
                local key = count_key(tostring(app.exec or ""))
                local uses = math.max(0, tonumber(counts_tbl[key]) or 0)
                local last_ts = tonumber(lasts_tbl[key])
                local rec = calculate_recency(last_ts, now)
                local rank_pos = i
                score[app] = rank_pos - peso * math.log(1 + uses) * rec
                orig_idx[app] = i
            end
            table.sort(filtered_apps, function(a: any, b: any)
                local sa = score[a] or 0
                local sb = score[b] or 0
                local diff = sa - sb
                if math.abs(diff) > 1e-9 then
                    return diff < 0
                end
                local ia = orig_idx[a] or 0
                local ib = orig_idx[b] or 0
                return ia < ib
            end)
        end
        while #filtered_apps > max_apps do
            table.remove(filtered_apps)
        end
    end

    -- Obter lista de janelas abertas via serviço nativo do Zenith (Hyprland / Clients)
    local raw_clients = {}
    if enable_windows_search then
        if is_prev then
            raw_clients = SAMPLE_WINDOWS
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
        }))
    end

    -- Se houver resultado aritmético válido, adicionar card de calculadora no topo
    if not is_prev and calc_str ~= nil then
        actionable_count += 1
        local is_selected = (actionable_count == selected_idx)
        local sanitized_calc = sanitize_copy_val(calc_str)
        local copy_cmd = if string.sub(sanitized_calc, 1, 1) == "-"
            then "cmd:wl-copy -- " .. sanitized_calc
            else "cmd:wl-copy " .. sanitized_calc

        table.insert(app_items, Zenith.Box({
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
        }))
    end

    -- Construtor de Linhas de Aplicativos
    local _has_top_card = (is_cmd_mode and #cmd_trimmed > 0) or (not is_prev and calc_str ~= nil)
    local _base_idx_offset = if _has_top_card then 1 else 0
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

    for idx, app in ipairs(filtered_apps) do
        actionable_count += 1
        local is_selected = (actionable_count == selected_idx)
        local bg_color = if is_selected then Theme.primary_container else "transparent"
        local border_color = if is_selected then Theme.primary else "transparent"

        table.insert(app_items, Zenith.Box({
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
                                        text = category_label(app),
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
        local bg_color = if is_selected
            then Theme.primary_container
            elseif #filtered_apps == 0 and normal_window_count == 0 then Theme.surface_variant
            else "transparent"
        local border_color = if is_selected
            then Theme.primary
            elseif #filtered_apps == 0 and normal_window_count == 0 then Theme.border
            else "transparent"

        table.insert(app_items, Zenith.Box({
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
        }))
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
