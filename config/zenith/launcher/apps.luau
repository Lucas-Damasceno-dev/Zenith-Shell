--!strict
-- Zenith Launcher — Metadados de aplicativos, categorias e frecência
-- Definição de categorias, filtros por pattern e ordenação por uso e recência

local Apps = {}

-- Cache persistente entre reavaliações de overlays/Launcher.luau (módulo fica em __zenith_modules)
Apps._runtime_cache = {} :: { [string]: any }

export type Category = { id: string, label: string, icon: string, pattern: string? }

-- Mesma ordem da CategoryBar da Quickshell (Todos, Internet, Dev, Jogos, Media, Gráficos, Office, Utilit., Sistema)
local CATEGORIES: { Category } = {
    { id = "all", label = "Todos", icon = "󰀻", pattern = nil },
    { id = "web", label = "Internet", icon = "󰖟", pattern = "network|web|browser|internet" },
    { id = "dev", label = "Dev", icon = "󰅩", pattern = "develop|ide|editor|programming|code" },
    { id = "games", label = "Jogos", icon = "󰊖", pattern = "game|steam|emulator" },
    { id = "media", label = "Mídia", icon = "󰝚", pattern = "audio|video|media|music|player" },
    { id = "graphics", label = "Gráficos", icon = "󰏤", pattern = "graphic|draw|paint|photo|image|gimp|inkscape|blender" },
    { id = "office", label = "Office", icon = "󰏫", pattern = "office|document|pdf|calc|writer|libreoffice" },
    { id = "utility", label = "Utilit.", icon = "󰆍", pattern = "utility|tool|calc|archive|compress" },
    { id = "system", label = "Sistema", icon = "󰒓", pattern = "system|settings|terminal|config|monitor" },
}

Apps.CATEGORIES = CATEGORIES

local CATEGORY_TOKENS: { [string]: { string } } = {}
for _, c in ipairs(CATEGORIES) do
    if c.pattern then
        local tokens = {}
        for token in string.gmatch(c.pattern, "[^|]+") do
            table.insert(tokens, token)
        end
        CATEGORY_TOKENS[c.pattern] = tokens
    end
end

local function get_category_tokens(pattern: string): { string }
    local cached = CATEGORY_TOKENS[pattern]
    if cached then
        return cached
    end
    local tokens = {}
    for token in string.gmatch(pattern, "[^|]+") do
        table.insert(tokens, token)
    end
    CATEGORY_TOKENS[pattern] = tokens
    return tokens
end

function Apps.get_category_icon(categories: { string }?, name: string?, exec: string?): string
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
Apps.XDG_LABELS = XDG_LABELS

function Apps.category_label(app: any): string
    local first = app.categories and app.categories[1]
    if type(first) ~= "string" or first == "" then
        return "App"
    end
    return XDG_LABELS[first] or first
end

-- Chave da contagem de uso (o engine incrementa ui.launcher.counts.<chave> a cada launch:<exec>;
-- mesma regra de launch_count_key no Rust)
local COUNT_KEY_CACHE_MAX = 512
local count_key_cache: { [string]: string } = {}
local count_key_count = 0

function Apps.count_key(exec: string): string
    local cached = count_key_cache[exec]
    if cached then
        return cached
    end
    local key = (string.gsub(string.sub(exec, 1, 64), "[^%w_%-]", "_"))
    if count_key_count >= COUNT_KEY_CACHE_MAX then
        table.clear(count_key_cache)
        count_key_count = 0
    end
    count_key_cache[exec] = key
    count_key_count += 1
    return key
end

-- Recência de uso: 1 se < 7 dias, 0.6 se < 30 dias, 0.3 caso contrário (sem last: 0.5; sem os.time: 1)
function Apps.calculate_recency(last_ts: number?, now: number?): number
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

function Apps.category_pattern(cat_id: string): string?
    for _, c in ipairs(CATEGORIES) do
        if c.id == cat_id then
            return c.pattern
        end
    end
    return nil
end

function Apps.matches_category(app: any, pattern: string?): boolean
    if not pattern then
        return true
    end

    local parts: { string } = {
        string.lower(app.name or ""),
        string.lower(app.comment or ""),
        string.lower(app.exec or ""),
    }
    if app.categories then
        for _, c in ipairs(app.categories) do
            table.insert(parts, string.lower(c))
        end
    end
    local haystack = table.concat(parts, " ")

    local tokens = get_category_tokens(pattern)
    for _, token in ipairs(tokens) do
        if string.find(haystack, token, 1, true) then
            return true
        end
    end
    return false
end

function Apps.filter_and_sort_apps(
    apps: { any },
    active_cat: string,
    search_term: string,
    sort_mode: string,
    score_frequency_boost: boolean,
    max_apps: number,
    counts_tbl: { [string]: any },
    lasts_tbl: { [string]: any },
    now: number?
): { any }
    local filtered_apps = {}
    local pattern = if active_cat == "all" then nil else Apps.category_pattern(active_cat)

    for _, app in ipairs(apps) do
        if Apps.matches_category(app, pattern) then
            table.insert(filtered_apps, app)
        end
    end

    if #search_term == 0 then
        local lower_name: { [any]: string } = {}
        for _, app in ipairs(filtered_apps) do
            lower_name[app] = string.lower(app.name or "")
        end

        if sort_mode == "frequent" then
            local score: { [any]: number } = {}
            for _, app in ipairs(filtered_apps) do
                local key = Apps.count_key(tostring(app.exec or ""))
                local uses = math.max(0, tonumber(counts_tbl[key]) or 0)
                local last_ts = tonumber(lasts_tbl[key])
                local rec = Apps.calculate_recency(last_ts, now)
                score[app] = uses * rec
            end
            table.sort(filtered_apps, function(a: any, b: any)
                local sa = score[a] or 0
                local sb = score[b] or 0
                if sa ~= sb then
                    return sa > sb
                end
                return (lower_name[a] or "") < (lower_name[b] or "")
            end)
        else
            table.sort(filtered_apps, function(a: any, b: any)
                return (lower_name[a] or "") < (lower_name[b] or "")
            end)
        end
    elseif score_frequency_boost then
        local score: { [any]: number } = {}
        local orig_idx: { [any]: number } = {}
        local peso = 3
        for i, app in ipairs(filtered_apps) do
            local key = Apps.count_key(tostring(app.exec or ""))
            local uses = math.max(0, tonumber(counts_tbl[key]) or 0)
            local last_ts = tonumber(lasts_tbl[key])
            local rec = Apps.calculate_recency(last_ts, now)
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

    return filtered_apps
end

return Apps
