--!strict
-- Zenith Desktop Shell — Overlay Seletor de Wallpaper
-- Galeria de wallpapers com miniaturas assíncronas, filtragem instantânea por busca e categoria,
-- controle de paleta Matugen M3, ajuste de contraste, modo claro/escuro e aplicação via random-wallpaper.sh.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")

-- Constantes de layout
local OVERLAY_WIDTH = 960
local OVERLAY_HEIGHT = 700
local HERO_H = 76
local TOOLBAR_H = 32
local CARD_HEIGHT = 148
local COLS = 4
local CARD_GAP = 8

-- Chaves de armazenamento
local QUERY_KEY = "ephemeral:wallpaper.query"
local CATEGORY_KEY = "ephemeral:wallpaper.category"
local SCHEME_KEY = "wallpaper.scheme_type"
local CONTRAST_KEY = "wallpaper.contrast"
local MODE_KEY = "wallpaper.mode"
local FETCHING_KEY = "ephemeral:wallpaper.fetching"
local LIST_KEY = "ephemeral:wallpaper.list"
local CURRENT_KEY = "ephemeral:wallpaper.current"
local TOTAL_KEY = "ephemeral:wallpaper.total_count"
local FAV_COUNT_KEY = "ephemeral:wallpaper.fav_count"
local BING_COUNT_KEY = "ephemeral:wallpaper.bing_count"
local ANIME_COUNT_KEY = "ephemeral:wallpaper.anime_count"
local LIVE_COUNT_KEY = "ephemeral:wallpaper.live_count"

export type WallpaperItem = {
    path: string,
    thumb: string,
    title: string,
    name: string,
    favorite: boolean,
    category: string,
    isCurrent: boolean,
    isVideo: boolean,
    size: number?,
}

-- Amostras para prévia inertes nas Configurações
local SAMPLE_WALLPAPERS: { WallpaperItem } = {
    {
        path = "/home/lucas/.local/share/wallpapers/wh_wallhaven-jx3dr5.jpg",
        thumb = "/home/lucas/.local/share/wallpapers/wh_wallhaven-jx3dr5.jpg",
        title = "Cyberpunk Neo Tokyo Rain",
        name = "wh_wallhaven-jx3dr5.jpg",
        favorite = true,
        category = "anime",
        isCurrent = true,
        isVideo = false,
        size = 4483383,
    },
    {
        path = "/home/lucas/.local/share/wallpapers/bing_mountains.jpg",
        thumb = "/home/lucas/.local/share/wallpapers/bing_mountains.jpg",
        title = "Alpine Sunset Peaks",
        name = "bing_mountains.jpg",
        favorite = true,
        category = "bing",
        isCurrent = false,
        isVideo = false,
        size = 3145728,
    },
    {
        path = "/home/lucas/.local/share/wallpapers/wh_digital_scenery.png",
        thumb = "/home/lucas/.local/share/wallpapers/wh_digital_scenery.png",
        title = "Minimalist Forest Lake",
        name = "wh_digital_scenery.png",
        favorite = false,
        category = "other",
        isCurrent = false,
        isVideo = false,
        size = 5242880,
    },
    {
        path = "/home/lucas/.local/share/wallpapers/live_matrix_grid.mp4",
        thumb = "/home/lucas/.local/share/wallpapers/live_matrix_grid.mp4",
        title = "Matrix Digital Rain Flow",
        name = "live_matrix_grid.mp4",
        favorite = false,
        category = "live",
        isCurrent = false,
        isVideo = true,
        size = 12582912,
    },
    {
        path = "/home/lucas/.local/share/wallpapers/wh_anime_skies.jpg",
        thumb = "/home/lucas/.local/share/wallpapers/wh_anime_skies.jpg",
        title = "Makoto Shinkai Clouds",
        name = "wh_anime_skies.jpg",
        favorite = true,
        category = "anime",
        isCurrent = false,
        isVideo = false,
        size = 3880000,
    },
    {
        path = "/home/lucas/.local/share/wallpapers/bing_patagonia.jpg",
        thumb = "/home/lucas/.local/share/wallpapers/bing_patagonia.jpg",
        title = "Patagonia Glacial Dawn",
        name = "bing_patagonia.jpg",
        favorite = false,
        category = "bing",
        isCurrent = false,
        isVideo = false,
        size = 2900000,
    },
}

-- Python parser compacto para extrair catálogo com altíssima velocidade e emitir TSV
local PYTHON_CATALOG_FETCHER = [[
import os, sys, json

home = os.path.expanduser('~')
wp_dir = os.path.expanduser(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1].strip() else os.path.join(home, '.local/share/wallpapers')
cache_dir = os.path.join(home, '.cache/wallpaper')
cat_file = os.path.join(cache_dir, 'catalog.json')
fav_file = os.path.join(cache_dir, 'favorites.log')
curr_link = os.path.join(cache_dir, 'current-media')

current = ''
if os.path.islink(curr_link):
    try: current = os.path.realpath(curr_link)
    except Exception: pass

favs = set()
if os.path.exists(fav_file):
    try:
        with open(fav_file) as f:
            favs = set(l.strip() for l in f if l.strip())
    except Exception: pass

wallpapers = []
if os.path.exists(cat_file):
    try:
        with open(cat_file) as f:
            data = json.load(f)
            wallpapers = data.get('wallpapers', [])
            if not current:
                current = data.get('current', '')
    except Exception: pass

if not wallpapers and os.path.isdir(wp_dir):
    valid = ('.jpg', '.jpeg', '.png', '.webp', '.gif', '.mp4', '.webm')
    for root, _, files in os.walk(wp_dir):
        for fn in files:
            if fn.lower().endswith(valid):
                fp = os.path.join(root, fn)
                is_fav = (fp in favs or '/favorites/' in fp)
                cat = 'other'
                l = fn.lower()
                if l.endswith(('.mp4', '.webm', '.gif')): cat = 'live'
                elif 'bing' in l: cat = 'bing'
                elif any(k in l for k in ('konachan', 'anime', 'danbooru', 'yande', 'wh_')): cat = 'anime'
                wallpapers.append({
                    'path': fp,
                    'thumb': fp,
                    'name': fn,
                    'title': fn.replace('_', ' ').replace('%20', ' '),
                    'favorite': is_fav,
                    'category': cat,
                    'isVideo': cat == 'live',
                    'size': os.path.getsize(fp) if os.path.exists(fp) else 0
                })

# Header line: current path
print('CURRENT\t' + (current or ''))

# Entries lines
for it in wallpapers:
    p = it.get('path', '')
    t = it.get('thumb', '') or p
    nm = it.get('name', '')
    ti = it.get('title', nm) or nm
    ti = ti.replace('\t', ' ').replace('\n', ' ')
    nm = nm.replace('\t', ' ').replace('\n', ' ')
    fav = '1' if (it.get('favorite') or p in favs or '/favorites/' in p) else '0'
    cat = it.get('category', 'other')
    is_curr = '1' if (current and (p == current or os.path.basename(p) == os.path.basename(current))) else '0'
    is_vid = '1' if (it.get('isVideo') or cat == 'live') else '0'
    sz = str(it.get('size', 0))
    print(f'{p}\t{t}\t{ti}\t{nm}\t{fav}\t{cat}\t{is_curr}\t{is_vid}\t{sz}')
]]

local function expand_home(path: string): string
    local home = (if type(Zenith.env) == "function" then Zenith.env("HOME") else nil)
        or ("/home/" .. tostring(if type(Zenith.user) == "function" then Zenith.user() else "user"))
    if path == "~" then
        return home
    end
    if string.sub(path, 1, 2) == "~/" then
        return home .. string.sub(path, 2)
    end
    return path
end

-- Localiza o script principal de wallpaper (priorizando ~/.config/hypr/scripts/random-wallpaper.sh)
local function resolve_script_path(): string
    local custom = tostring(Store.get("wallpaper.script_path", "") or "")
    if #custom > 0 then
        return expand_home(custom)
    end
    local home = (if type(Zenith.env) == "function" then Zenith.env("HOME") else nil)
        or ("/home/" .. tostring(if type(Zenith.user) == "function" then Zenith.user() else "user"))
    local primary = home .. "/.config/hypr/scripts/random-wallpaper.sh"
    local candidates = {
        primary,
        home .. "/.local/bin/random-wallpaper.sh",
        "/etc/nixos/home/" .. tostring((if type(Zenith.env) == "function" then Zenith.env("USER") else nil) or "") .. "/modules/desktop/scripts/random-wallpaper.sh",
    }
    if type(Zenith.file_exists) == "function" then
        for _, c in ipairs(candidates) do
            if Zenith.file_exists(c) then
                return c
            end
        end
    end
    return primary
end

-- Busca e parser da biblioteca
local function fetch_wallpapers()
    if Overlay.is_preview() then
        return
    end

    local is_fetching = Store.get(FETCHING_KEY, false) == true
    if is_fetching then
        return
    end

    Store.set(FETCHING_KEY, true)
    local wp_dir = tostring(Store.get("wallpaper.directory", "") or "")
    local native_scan = (Zenith.Services :: any).ScanWallpapers
    if type(native_scan) == "function" then
        native_scan(wp_dir, 0):andThen(function(cat: any): any
            Store.set(FETCHING_KEY, false)
            if type(cat) ~= "table" or type(cat.items) ~= "table" then
                return nil
            end
            local items: { WallpaperItem } = {}
            local current_path = tostring(cat.current or "")
            local total_c = 0
            local fav_c = 0
            local bing_c = 0
            local anime_c = 0
            local live_c = 0
            for _, raw in ipairs(cat.items) do
                local p_fav = raw.favorite == true
                local p_cat = tostring(raw.category or "general")
                local p_vid = raw.is_video == true
                local p_curr = raw.current == true
                total_c += 1
                if p_fav then fav_c += 1 end
                if p_cat == "bing" then bing_c += 1
                elseif p_cat == "anime" then anime_c += 1
                elseif p_cat == "live" or p_vid then live_c += 1 end
                table.insert(items, {
                    path = tostring(raw.path or ""),
                    thumb = tostring(raw.thumb or raw.path or ""),
                    title = tostring(raw.title or ""),
                    name = tostring(raw.name or ""),
                    favorite = p_fav,
                    category = p_cat,
                    isCurrent = p_curr,
                    isVideo = p_vid,
                    size = tonumber(raw.size) or 0,
                })
            end
            Store.set(LIST_KEY, items)
            if current_path ~= "" then
                Store.set(CURRENT_KEY, current_path)
            end
            Store.set(TOTAL_KEY, total_c)
            Store.set(FAV_COUNT_KEY, fav_c)
            Store.set(BING_COUNT_KEY, bing_c)
            Store.set(ANIME_COUNT_KEY, anime_c)
            Store.set(LIVE_COUNT_KEY, live_c)
            return nil
        end):catch(function(_err: any): any
            Store.set(FETCHING_KEY, false)
            return nil
        end)
        return
    end
    local p = Zenith.spawn("python3", { "-c", PYTHON_CATALOG_FETCHER, wp_dir }, 5000)
    p:andThen(function(res: any): any
        Store.set(FETCHING_KEY, false)
        if not res or type(res.stdout) ~= "string" then
            return nil
        end

        local items: { WallpaperItem } = {}
        local current_path = ""
        local total_c = 0
        local fav_c = 0
        local bing_c = 0
        local anime_c = 0
        local live_c = 0

        for line in string.gmatch(res.stdout, "[^\r\n]+") do
            if string.sub(line, 1, 8) == "CURRENT\t" then
                current_path = string.sub(line, 9)
            else
                local parts = string.split(line, "\t")
                if #parts >= 9 then
                    local p_path = parts[1]
                    local p_thumb = parts[2]
                    local p_title = parts[3]
                    local p_name = parts[4]
                    local p_fav = parts[5] == "1"
                    local p_cat = parts[6]
                    local p_curr = parts[7] == "1"
                    local p_vid = parts[8] == "1"
                    local p_sz = tonumber(parts[9]) or 0

                    if p_curr and current_path == "" then
                        current_path = p_path
                    end

                    total_c += 1
                    if p_fav then fav_c += 1 end
                    if p_cat == "bing" then bing_c += 1
                    elseif p_cat == "anime" then anime_c += 1
                    elseif p_cat == "live" or p_vid then live_c += 1 end

                    table.insert(items, {
                        path = p_path,
                        thumb = p_thumb,
                        title = p_title,
                        name = p_name,
                        favorite = p_fav,
                        category = p_cat,
                        isCurrent = p_curr,
                        isVideo = p_vid,
                        size = p_sz,
                    })
                end
            end
        end

        Store.set(LIST_KEY, items)
        if current_path ~= "" then
            Store.set(CURRENT_KEY, current_path)
        end
        Store.set(TOTAL_KEY, total_c)
        Store.set(FAV_COUNT_KEY, fav_c)
        Store.set(BING_COUNT_KEY, bing_c)
        Store.set(ANIME_COUNT_KEY, anime_c)
        Store.set(LIVE_COUNT_KEY, live_c)
        return nil
    end):catch(function(_err: any): any
        Store.set(FETCHING_KEY, false)
        return nil
    end)
end

-- Ações de controle com random-wallpaper.sh
local function get_theming_args(): (string, string, string)
    local scheme = tostring(Store.get(SCHEME_KEY, "scheme-vibrant") or "scheme-vibrant")
    local contrast = tostring(Store.get(CONTRAST_KEY, 0.0) or 0.0)
    local mode = tostring(Store.get(MODE_KEY, "auto") or "auto")
    return scheme, contrast, mode
end

local function spawn_wallpaper_script(args: { string }, timeout_ms: number, scheme: string?): any
    local script = resolve_script_path()
    local env_prefix = 'export PATH="$HOME/.nix-profile/bin:/etc/profiles/per-user/${USER:-$(id -un)}/bin:/run/current-system/sw/bin:$HOME/.local/bin:$PATH"; '
    local cmd_args: { string }
    if scheme and #scheme > 0 then
        local wrapper = env_prefix .. 'export MATUGEN_SCHEME_TYPE="$1"; shift; exec bash "$@"'
        cmd_args = { "-c", wrapper, "_", scheme, script }
    else
        local wrapper = env_prefix .. 'exec bash "$@"'
        cmd_args = { "-c", wrapper, "_", script }
    end
    for _, a in ipairs(args) do
        table.insert(cmd_args, a)
    end
    return Zenith.spawn("bash", cmd_args, timeout_ms)
end

local function apply_wallpaper(path: string)
    if Overlay.is_preview() then return end
    Store.set(CURRENT_KEY, path)
    local scheme, contrast, mode = get_theming_args()
    spawn_wallpaper_script({ "--file", path, "--type", scheme, "--mode", mode, "--contrast", contrast }, 15000, scheme)
    fetch_wallpapers()
end

local function next_wallpaper()
    if Overlay.is_preview() then return end
    local scheme, contrast, mode = get_theming_args()
    local p = spawn_wallpaper_script({ "--next", "--type", scheme, "--mode", mode, "--contrast", contrast }, 15000, scheme)
    p:andThen(function(_res: any): any
        fetch_wallpapers()
        return nil
    end)
end

local function prev_wallpaper()
    if Overlay.is_preview() then return end
    local scheme, contrast, mode = get_theming_args()
    local p = spawn_wallpaper_script({ "--prev", "--type", scheme, "--mode", mode, "--contrast", contrast }, 15000, scheme)
    p:andThen(function(_res: any): any
        fetch_wallpapers()
        return nil
    end)
end

local function random_fav_wallpaper()
    if Overlay.is_preview() then return end
    local scheme, contrast, mode = get_theming_args()
    local p = spawn_wallpaper_script({ "--fav", "--type", scheme, "--mode", mode, "--contrast", contrast }, 15000, scheme)
    p:andThen(function(_res: any): any
        fetch_wallpapers()
        return nil
    end)
end

local function toggle_favorite(target_path: string?)
    if Overlay.is_preview() then return end
    local args = { "--toggle-fav" }
    if target_path and #target_path > 0 then
        table.insert(args, target_path)
    end
    local p = spawn_wallpaper_script(args, 5000, nil)
    p:andThen(function(_res: any): any
        fetch_wallpapers()
        return nil
    end)
end

local function retheme()
    if Overlay.is_preview() then return end
    local scheme, contrast, mode = get_theming_args()
    local active_wp = tostring(Store.get(CURRENT_KEY, "") or "")
    if active_wp ~= "" then
        spawn_wallpaper_script({ "--file", active_wp, "--type", scheme, "--mode", mode, "--contrast", contrast }, 15000, scheme)
    else
        spawn_wallpaper_script({ "--restore", "--type", scheme, "--mode", mode, "--contrast", contrast }, 15000, scheme)
    end
end

local function generate_thumbnails()
    if Overlay.is_preview() then return end
    spawn_wallpaper_script({ "--gen-thumbs" }, 60000, nil)
end

local function open_wallpaper_folder()
    if Overlay.is_preview() then return end
    local home = (if type(Zenith.env) == "function" then Zenith.env("HOME") else nil)
        or ("/home/" .. tostring(if type(Zenith.user) == "function" then Zenith.user() else "user"))
    local wp_dir = tostring(Store.get("wallpaper.directory", "") or "")
    if wp_dir == "" then
        wp_dir = home .. "/.local/share/wallpapers"
    end
    local term = (if type(Zenith.env) == "function" then Zenith.env("TERMINAL") else nil) or "foot"
    if term == "foot" then
        pcall(Zenith.spawn, "foot", { "--app-id", "floating-yazi", "-e", "yazi", wp_dir }, 3000)
    else
        pcall(Zenith.spawn, term, { "-e", "yazi", wp_dir }, 3000)
    end
end

local function copy_current_path(path: string)
    if Overlay.is_preview() then return end
    pcall(Zenith.spawn, "wl-copy", { path }, 3000)
end

-- Atalhos de teclado no overlay
Keys.on("wallpaper", function(key: string, mods: any): any
    if (key == "f" or key == "F") and mods and mods.ctrl then
        return "focus:wallpaper_search_input"
    end
    if (key == "l" or key == "L") and mods and mods.ctrl then
        Store.set(QUERY_KEY, "")
        return true
    end
    if key == "Escape" or key == "Esc" then
        local q = tostring(Store.get(QUERY_KEY, "") or "")
        if #q > 0 then
            Store.set(QUERY_KEY, "")
            return true
        end
        return "close"
    end
    if key == "r" or key == "R" then
        fetch_wallpapers()
        return true
    end
    if key == "n" or key == "N" or key == "l" or key == "Right" then
        next_wallpaper()
        return true
    end
    if key == "p" or key == "P" or key == "h" or key == "Left" then
        prev_wallpaper()
        return true
    end
    if key == "f" or key == "F" then
        random_fav_wallpaper()
        return true
    end
    if key == "s" or key == "S" then
        toggle_favorite(nil)
        return true
    end
    return nil
end)

local function WallpaperOverlay()
    local is_preview = Overlay.is_preview()

    -- Dispara fetch inicial se necessário
    local cached_list = Store.get(LIST_KEY, nil)
    if cached_list == nil and not is_preview then
        fetch_wallpapers()
    end

    local raw_items: { WallpaperItem } = if is_preview then SAMPLE_WALLPAPERS
        elseif type(cached_list) == "table" then cached_list :: any
        else {}

    local query = string.lower(tostring(Store.get(QUERY_KEY, "") or ""))
    local active_cat = tostring(Store.get(CATEGORY_KEY, "all") or "all")
    local current_path = tostring(Store.get(CURRENT_KEY, "") or "")
    local active_scheme = tostring(Store.get(SCHEME_KEY, "scheme-vibrant") or "scheme-vibrant")
    local active_contrast = tonumber(Store.get(CONTRAST_KEY, 0.0)) or 0.0
    local active_mode = tostring(Store.get(MODE_KEY, "auto") or "auto")
    local is_loading = Store.get(FETCHING_KEY, false) == true and #raw_items == 0

    -- Contadores
    local total_count = if is_preview then #SAMPLE_WALLPAPERS else (tonumber(Store.get(TOTAL_KEY, #raw_items)) or #raw_items)
    local fav_count = if is_preview then 3 else (tonumber(Store.get(FAV_COUNT_KEY, 0)) or 0)
    local bing_count = if is_preview then 2 else (tonumber(Store.get(BING_COUNT_KEY, 0)) or 0)
    local anime_count = if is_preview then 2 else (tonumber(Store.get(ANIME_COUNT_KEY, 0)) or 0)
    local live_count = if is_preview then 1 else (tonumber(Store.get(LIVE_COUNT_KEY, 0)) or 0)

    -- Item em uso ativo
    local current_item: WallpaperItem? = nil
    for _, item in ipairs(raw_items) do
        if (current_path ~= "" and item.path == current_path) or item.isCurrent then
            current_item = item
            break
        end
    end
    if not current_item and #raw_items > 0 then
        current_item = raw_items[1]
    end

    -- Filtro por categoria e busca
    local filtered: { WallpaperItem } = {}
    for _, item in ipairs(raw_items) do
        local cat_match = true
        if active_cat == "favorite" then
            cat_match = item.favorite
        elseif active_cat == "bing" then
            cat_match = item.category == "bing"
        elseif active_cat == "anime" then
            cat_match = item.category == "anime"
        elseif active_cat == "live" then
            cat_match = item.isVideo or item.category == "live"
        end

        local search_match = true
        if #query > 0 then
            local t = string.lower(item.title)
            local n = string.lower(item.name)
            search_match = string.find(t, query, 1, true) ~= nil or string.find(n, query, 1, true) ~= nil
        end

        if cat_match and search_match then
            table.insert(filtered, item)
        end
    end

    local children: { any } = {}

    -- ─── 1. Header ──────────────────────────────────────────
    local header_sub = if #filtered ~= total_count
        then string.format("%d de %d wallpapers • %d favoritos", #filtered, total_count, fav_count)
        else string.format("%d wallpapers • %d favoritos", total_count, fav_count)

    local header_row = Zenith.Box({
        id = "wallpaper_header",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = 36,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 10,
                children = {
                    Zenith.Box({
                        width = 34,
                        height = 34,
                        align_items = "center",
                        justify_content = "center",
                        background = Theme.primary_container,
                        border_width = 1,
                        border_color = Theme.primary,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({ text = "󰸉", font_size = Theme.font.title, color = Theme.primary }),
                        },
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = 1,
                        children = {
                            Zenith.Text({ text = "Galeria de Wallpapers", font_family = "Inter Display", font_size = Theme.font.headline, font_weight = "bold", letter_spacing = -0.015, color = Theme.text }),
                            Zenith.Text({ text = header_sub, font_size = Theme.font.caption, font_family = Theme.mono, color = Theme.text_muted }),
                        },
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                children = {
                    Zenith.Box({
                        width = 280,
                        children = {
                            Overlay.search("wallpaper_search_input", QUERY_KEY, "Buscar wallpapers por nome ou tema..."),
                        },
                    }),
                    Overlay.icon_button("wallpaper_close_btn", "󰅖", function()
                        Zenith.action("popup:toggle:Wallpaper")
                    end, "Fechar"),
                },
            }),
        },
    })
    table.insert(children, header_row)

    -- ─── 2. Hero Card (Wallpaper Atual) ─────────────────────
    local curr_fav = if current_item then current_item.favorite else false
    local curr_title = if current_item then current_item.title else "Nenhum wallpaper selecionado"
    local curr_thumb = if current_item and #current_item.thumb > 0 then current_item.thumb
        elseif current_item and #current_item.path > 0 then current_item.path
        else ""

    local hero_card = Zenith.Box({
        id = "wallpaper_hero_card",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = HERO_H,
        padding = { horizontal = 12, vertical = 8 },
        background = Theme.surface_variant,
        gradient = Theme.gradient("soft"),
        inner_highlight = Theme.specular,
        border_width = 1,
        border_color = Theme.alpha(Theme.primary, 0.35),
        border_radius = Theme.radius.md,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 12,
                flex_grow = 1,
                children = {
                    -- Miniatura
                    Zenith.Box({
                        width = 100,
                        height = 56,
                        border_width = 1,
                        border_color = Theme.primary,
                        border_radius = Theme.radius.sm,
                        overflow = "hidden",
                        background = Theme.surface_container_high,
                        children = {
                            if #curr_thumb > 0 then
                                Zenith.Image({
                                    id = "wallpaper_hero_thumb",
                                    src = curr_thumb,
                                    width = 100,
                                    height = 56,
                                    border_radius = Theme.radius.sm,
                                    object_fit = "cover",
                                })
                            else
                                Zenith.Box({
                                    width = 100,
                                    height = 56,
                                    align_items = "center",
                                    justify_content = "center",
                                    children = {
                                        Zenith.Text({ text = "󰋩", font_size = Theme.font.title, color = Theme.text_muted }),
                                    },
                                }),
                        },
                    }),
                    -- Metadados
                    Zenith.Box({
                        direction = "column",
                        gap = 4,
                        flex_grow = 1,
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 8,
                                children = {
                                    Zenith.Box({
                                        padding = { horizontal = 6, vertical = 2 },
                                        background = Theme.primary_container,
                                        border_width = 1,
                                        border_color = Theme.primary,
                                        border_radius = Theme.radius.xs,
                                        children = {
                                            Zenith.Text({
                                                text = "EM USO • " .. string.upper((string.gsub(active_scheme, "^scheme%-", ""))),
                                                font_size = Theme.font.caption,
                                                font_weight = "bold",
                                                color = Theme.primary,
                                            }),
                                        },
                                    }),
                                    Zenith.Text({
                                        text = curr_title,
                                        font_size = Theme.font.body,
                                        font_weight = "bold",
                                        color = Theme.text,
                                        max_width = 340,
                                        truncate = true,
                                    }),
                                },
                            }),
                            -- Swatches da paleta Matugen
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                children = {
                                    Zenith.Text({ text = "Paleta:", font_size = Theme.font.caption, color = Theme.text_muted }),
                                    Zenith.Box({ width = 12, height = 12, border_radius = Theme.radius.full, background = Theme.primary }),
                                    Zenith.Box({ width = 12, height = 12, border_radius = Theme.radius.full, background = Theme.primary_container }),
                                    Zenith.Box({ width = 12, height = 12, border_radius = Theme.radius.full, background = Theme.surface_container_high }),
                                    Zenith.Box({ width = 12, height = 12, border_radius = Theme.radius.full, background = Theme.text }),
                                    Zenith.Box({ width = 12, height = 12, border_radius = Theme.radius.full, background = Theme.warning }),
                                },
                            }),
                        },
                    }),
                },
            }),
            -- Ações Hero
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                children = {
                    Zenith.Box({
                        id = "hero_fav_btn",
                        direction = "row",
                        align_items = "center",
                        gap = 5,
                        height = 30,
                        padding = { horizontal = 10 },
                        background = if curr_fav then Theme.surface_container_high else Theme.surface,
                        border_width = 1,
                        border_color = if curr_fav then Theme.warning else Theme.hairline,
                        border_radius = Theme.radius.md,
                        hover_border_color = Theme.warning,
                        cursor = "pointer",
                        on_click = function()
                            toggle_favorite(if current_item then current_item.path else nil)
                        end,
                        children = {
                            Zenith.Text({ text = "󰓎", font_size = Theme.font.label, color = if curr_fav then Theme.warning else Theme.text_muted }),
                            Zenith.Text({ text = if curr_fav then "Favoritado" else "Favoritar", font_size = Theme.font.label, font_weight = "bold", color = if curr_fav then Theme.warning else Theme.text }),
                        },
                    }),
                    Zenith.Box({
                        id = "hero_prev_btn",
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        height = 30,
                        padding = { horizontal = 8 },
                        background = Theme.surface,
                        border_width = 1,
                        border_color = Theme.hairline,
                        border_radius = Theme.radius.md,
                        hover_border_color = Theme.primary,
                        cursor = "pointer",
                        on_click = prev_wallpaper,
                        children = {
                            Zenith.Text({ text = "󰒮", font_size = Theme.font.label, color = Theme.text_muted }),
                            Zenith.Text({ text = "Anterior", font_size = Theme.font.label, color = Theme.text }),
                        },
                    }),
                    Zenith.Box({
                        id = "hero_next_btn",
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        height = 30,
                        padding = { horizontal = 8 },
                        background = Theme.surface,
                        border_width = 1,
                        border_color = Theme.hairline,
                        border_radius = Theme.radius.md,
                        hover_border_color = Theme.primary,
                        cursor = "pointer",
                        on_click = next_wallpaper,
                        children = {
                            Zenith.Text({ text = "󰒭", font_size = Theme.font.label, color = Theme.primary }),
                            Zenith.Text({ text = "Próximo", font_size = Theme.font.label, font_weight = "bold", color = Theme.primary }),
                        },
                    }),
                    Overlay.icon_button("hero_fav_random_btn", "󰄬", random_fav_wallpaper, "Aleatório Favorito"),
                    Overlay.icon_button("hero_folder_btn", "󰉋", open_wallpaper_folder, "Abrir Pasta"),
                    if current_item and #current_item.path > 0 then
                        Overlay.icon_button("hero_copy_btn", "󰆏", function()
                            copy_current_path(current_item.path)
                        end, "Copiar Caminho")
                    else nil,
                },
            }),
        },
    })
    table.insert(children, hero_card)

    -- ─── 3. Toolbar 1: Categorias e Ações de Cache ───────────
    local categories = {
        { id = "all", label = "Todos", icon = "󰋩", count = total_count },
        { id = "favorite", label = "Favoritos", icon = "󰓎", count = fav_count },
        { id = "bing", label = "Bing / Natureza", icon = "󰅂", count = bing_count },
        { id = "anime", label = "Anime & Geek", icon = "󰅴", count = anime_count },
        { id = "live", label = "Live / Vídeos", icon = "󰐊", count = live_count },
    }

    local cat_chips: { any } = {}
    for _, c in ipairs(categories) do
        local is_sel = active_cat == c.id
        table.insert(cat_chips, Zenith.Box({
            id = "cat_tab_" .. c.id,
            direction = "row",
            align_items = "center",
            gap = 6,
            height = 28,
            padding = { horizontal = 10 },
            background = if is_sel then Theme.primary else Theme.surface,
            gradient = if is_sel then Theme.gradient("accent") else nil,
            border_width = 1,
            border_color = if is_sel then Theme.primary else Theme.hairline,
            border_radius = Theme.radius.full,
            hover_border_color = if is_sel then nil else Theme.alpha(Theme.outline, 0.42),
            cursor = "pointer",
            on_click = function()
                Store.set(CATEGORY_KEY, c.id)
            end,
            children = {
                Zenith.Text({ text = c.icon, font_size = Theme.font.caption, color = if is_sel then Theme.on_primary else Theme.text_muted }),
                Zenith.Text({ text = c.label, font_size = Theme.font.caption, font_weight = if is_sel then "bold" else "medium", color = if is_sel then Theme.on_primary else Theme.text }),
                Zenith.Box({
                    padding = { horizontal = 5, vertical = 1 },
                    border_radius = Theme.radius.full,
                    background = if is_sel then Theme.alpha(Theme.background, 0.25) else Theme.surface_container_high,
                    children = {
                        Zenith.Text({ text = tostring(c.count), font_size = Theme.font.caption, font_weight = "bold", font_family = Theme.mono, color = if is_sel then Theme.on_primary else Theme.text_muted }),
                    },
                }),
            },
        }))
    end

    local toolbar_1 = Zenith.Box({
        id = "wallpaper_toolbar_categories",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = TOOLBAR_H,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                children = cat_chips,
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                children = {
                    Zenith.Box({
                        id = "btn_optimize_cache",
                        direction = "row",
                        align_items = "center",
                        gap = 5,
                        height = 28,
                        padding = { horizontal = 8 },
                        background = Theme.surface,
                        border_width = 1,
                        border_color = Theme.hairline,
                        border_radius = Theme.radius.md,
                        hover_border_color = Theme.primary,
                        cursor = "pointer",
                        on_click = generate_thumbnails,
                        children = {
                            Zenith.Text({ text = "󰄀", font_size = Theme.font.caption, color = Theme.primary }),
                            Zenith.Text({ text = "Gerar Miniaturas", font_size = Theme.font.caption, color = Theme.text }),
                        },
                    }),
                    Overlay.icon_button("btn_refresh_wallpapers", "󰑐", fetch_wallpapers, "Atualizar Galeria"),
                },
            }),
        },
    })
    table.insert(children, toolbar_1)

    -- ─── 4. Toolbar 2: Theming M3, Contraste e Modo ─────────
    local schemes = {
        { id = "scheme-vibrant", label = "Vibrant" },
        { id = "scheme-expressive", label = "Expressive" },
        { id = "scheme-fruit-salad", label = "Fruit Salad" },
        { id = "scheme-fidelity", label = "Fidelity" },
        { id = "scheme-neutral", label = "Neutral" },
        { id = "scheme-monochrome", label = "Mono" },
    }
    local scheme_chips: { any } = {}
    for _, s in ipairs(schemes) do
        local is_sel = active_scheme == s.id
        table.insert(scheme_chips, Zenith.Box({
            id = "scheme_chip_" .. s.id,
            direction = "row",
            align_items = "center",
            gap = 4,
            height = 24,
            padding = { horizontal = 8 },
            background = if is_sel then Theme.primary_container else Theme.surface,
            gradient = if is_sel then Theme.gradient("soft") else nil,
            border_width = 1,
            border_color = if is_sel then Theme.primary else Theme.hairline,
            border_radius = Theme.radius.sm,
            cursor = "pointer",
            hover_border_color = if is_sel then nil else Theme.alpha(Theme.outline, 0.42),
            on_click = function()
                Store.set(SCHEME_KEY, s.id)
                retheme()
            end,
            children = {
                Zenith.Box({
                    width = 6,
                    height = 6,
                    border_radius = Theme.radius.full,
                    background = if is_sel then Theme.primary else Theme.text_muted,
                }),
                Zenith.Text({ text = s.label, font_size = Theme.font.caption, font_weight = if is_sel then "bold" else "normal", color = if is_sel then Theme.primary else Theme.text }),
            },
        }))
    end

    local contrast_options = {
        { val = 0.0, label = "Padrão" },
        { val = 0.3, label = "+Contraste" },
        { val = 0.6, label = "Vívido++" },
    }
    local contrast_chips: { any } = {}
    for _, c in ipairs(contrast_options) do
        local is_sel = math.abs(active_contrast - c.val) < 0.05
        table.insert(contrast_chips, Zenith.Box({
            id = "contrast_chip_" .. tostring(c.val),
            height = 24,
            padding = { horizontal = 8 },
            align_items = "center",
            justify_content = "center",
            background = if is_sel then Theme.primary_container else Theme.surface,
            gradient = if is_sel then Theme.gradient("soft") else nil,
            border_width = 1,
            border_color = if is_sel then Theme.primary else Theme.hairline,
            border_radius = Theme.radius.sm,
            cursor = "pointer",
            hover_border_color = if is_sel then nil else Theme.alpha(Theme.outline, 0.42),
            on_click = function()
                Store.set(CONTRAST_KEY, c.val)
                retheme()
            end,
            children = {
                Zenith.Text({ text = c.label, font_size = Theme.font.caption, font_weight = if is_sel then "bold" else "normal", color = if is_sel then Theme.primary else Theme.text_muted }),
            },
        }))
    end

    local mode_options = {
        { id = "auto", label = "Auto", icon = "󰔚" },
        { id = "dark", label = "Dark", icon = "󰖔" },
        { id = "light", label = "Light", icon = "󰖨" },
    }
    local mode_chips: { any } = {}
    for _, m in ipairs(mode_options) do
        local is_sel = active_mode == m.id
        table.insert(mode_chips, Zenith.Box({
            id = "mode_chip_" .. m.id,
            direction = "row",
            align_items = "center",
            gap = 4,
            height = 24,
            padding = { horizontal = 8 },
            background = if is_sel then Theme.primary_container else Theme.surface,
            gradient = if is_sel then Theme.gradient("soft") else nil,
            border_width = 1,
            border_color = if is_sel then Theme.primary else Theme.hairline,
            border_radius = Theme.radius.sm,
            cursor = "pointer",
            hover_border_color = if is_sel then nil else Theme.alpha(Theme.outline, 0.42),
            on_click = function()
                Store.set(MODE_KEY, m.id)
                retheme()
            end,
            children = {
                Zenith.Text({ text = m.icon, font_size = Theme.font.caption, color = if is_sel then Theme.primary else Theme.text_muted }),
                Zenith.Text({ text = m.label, font_size = Theme.font.caption, font_weight = if is_sel then "bold" else "normal", color = if is_sel then Theme.primary else Theme.text }),
            },
        }))
    end

    -- Duas linhas: paleta M3 | contraste + modo + Reaplicar (numa linha só o "Reaplicar" saía da janela)
    local toolbar_2 = Zenith.Box({
        id = "wallpaper_toolbar_theming",
        direction = "column",
        gap = 4,
        width = "100%",
        padding = { horizontal = 8, vertical = 4 },
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                height = TOOLBAR_H - 8,
                children = {
                    Zenith.Text({ text = "Paleta M3:", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
                    Zenith.Box({ direction = "row", align_items = "center", gap = 4, children = scheme_chips }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                gap = 8,
                width = "100%",
                height = TOOLBAR_H - 8,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        children = {
                            Zenith.Text({ text = "Contraste:", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Box({ direction = "row", align_items = "center", gap = 4, children = contrast_chips }),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 8,
                        children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        children = mode_chips,
                    }),
                    Zenith.Box({
                        id = "btn_reapply_theme",
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        height = 24,
                        padding = { horizontal = 8 },
                        background = Theme.primary,
                        gradient = Theme.gradient("accent"),
                        border_radius = Theme.radius.sm,
                        cursor = "pointer",
                        on_click = retheme,
                        children = {
                            Zenith.Text({ text = "󰏘", font_size = Theme.font.caption, color = Theme.on_primary }),
                            Zenith.Text({ text = "Reaplicar", font_size = Theme.font.caption, font_weight = "bold", color = Theme.on_primary }),
                        },
                    }),
                        },
                    }),
                },
            }),
        },
    })
    table.insert(children, toolbar_2)

    -- ─── 5. Wallpaper Grid ───────────────────────────────────
    if is_loading then
        table.insert(children, Overlay.empty("󰑐", "Carregando biblioteca de wallpapers..."))
    elseif #filtered == 0 then
        local empty_view = Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 10,
            width = "100%",
            flex_grow = 1,
            children = {
                Zenith.Text({ text = "󰍉", font_size = Theme.font.display, color = Theme.text_muted }),
                Zenith.Text({ text = "Nenhum wallpaper encontrado", font_size = Theme.font.title, font_weight = "bold", color = Theme.text }),
                Zenith.Text({ text = "Tente outro termo de busca ou selecione outra categoria.", font_size = Theme.font.caption, color = Theme.text_muted }),
                Zenith.Box({
                    id = "btn_clear_filters",
                    height = 28,
                    padding = { horizontal = 14 },
                    align_items = "center",
                    justify_content = "center",
                    background = Theme.primary_container,
                    border_width = 1,
                    border_color = Theme.primary,
                    border_radius = Theme.radius.md,
                    cursor = "pointer",
                    on_click = function()
                        Store.set(QUERY_KEY, "")
                        Store.set(CATEGORY_KEY, "all")
                    end,
                    children = {
                        Zenith.Text({ text = "Limpar Filtros", font_size = Theme.font.caption, font_weight = "bold", color = Theme.primary }),
                    },
                }),
            },
        })
        table.insert(children, empty_view)
    else
        -- Agrupamento da grade em linhas de COLS colunas
        local grid_rows: { any } = {}
        local current_row: { any } = {}
        local card_width = math.floor((OVERLAY_WIDTH - 28 - (COLS - 1) * CARD_GAP) / COLS)

        for i, item in ipairs(filtered) do
            local is_curr = (current_path ~= "" and item.path == current_path) or item.isCurrent
            local thumb_src = if #item.thumb > 0 then item.thumb else item.path

            local card = Zenith.Box({
                id = "wallpaper_card_" .. tostring(i),
                direction = "column",
                width = card_width,
                height = CARD_HEIGHT,
                background = Theme.surface,
                border_width = if is_curr then 2 else 1,
                border_color = if is_curr then Theme.primary else Theme.hairline,
                border_radius = Theme.radius.md,
                hover_background = Theme.surface_container_high,
                hover_border_color = Theme.primary,
                overflow = "hidden",
                cursor = "pointer",
                on_click = function()
                    apply_wallpaper(item.path)
                end,
                children = {
                    -- Imagem Miniatura
                    Zenith.Box({
                        width = card_width,
                        height = 100,
                        background = Theme.surface_container_low,
                        overflow = "hidden",
                        children = {
                            Zenith.Image({
                                id = "thumb_img_" .. tostring(i),
                                src = thumb_src,
                                width = card_width,
                                height = 100,
                                border_radius = Theme.radius.sm,
                                object_fit = "cover",
                            }),
                        },
                    }),
                    -- Barra de Informações do Card
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        width = "100%",
                        height = 46,
                        padding = { horizontal = 8, vertical = 4 },
                        children = {
                            Zenith.Box({
                                direction = "column",
                                gap = 2,
                                flex_grow = 1,
                                children = {
                                    Zenith.Text({
                                        text = item.title,
                                        font_size = Theme.font.caption,
                                        font_weight = "bold",
                                        color = if is_curr then Theme.primary else Theme.text,
                                        max_width = card_width - 44,
                                        truncate = true,
                                    }),
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 4,
                                        children = {
                                            if is_curr then
                                                Zenith.Box({
                                                    padding = { horizontal = 4, vertical = 1 },
                                                    border_radius = Theme.radius.xs,
                                                    background = Theme.primary,
                                                    children = {
                                                        Zenith.Text({ text = "ATIVO", font_size = Theme.font.caption, font_weight = "bold", color = Theme.on_primary }),
                                                    },
                                                })
                                            else nil,
                                            if item.isVideo or item.category == "live" then
                                                Zenith.Box({
                                                    padding = { horizontal = 4, vertical = 1 },
                                                    border_radius = Theme.radius.xs,
                                                    background = Theme.surface_container_high,
                                                    children = {
                                                        Zenith.Text({ text = "󰐊 LIVE", font_size = Theme.font.caption, font_weight = "bold", color = Theme.warning }),
                                                    },
                                                })
                                            elseif item.category ~= "other" then
                                                Zenith.Box({
                                                    padding = { horizontal = 4, vertical = 1 },
                                                    border_radius = Theme.radius.xs,
                                                    background = Theme.surface_container_high,
                                                    children = {
                                                        Zenith.Text({ text = string.upper(item.category), font_size = Theme.font.caption, color = Theme.text_muted }),
                                                    },
                                                })
                                            else nil,
                                            if item.size and item.size > 0 then
                                                Zenith.Text({
                                                    text = string.format("%.1f MB", item.size / 1048576),
                                                    font_size = Theme.font.caption,
                                                    color = Theme.text_muted,
                                                })
                                            else nil,
                                        },
                                    }),
                                },
                            }),
                            -- Toggle de Favorito do Card
                            Zenith.Box({
                                id = "card_fav_" .. tostring(i),
                                width = 26,
                                height = 26,
                                align_items = "center",
                                justify_content = "center",
                                border_radius = Theme.radius.full,
                                background = if item.favorite then Theme.surface_container_high else Theme.surface,
                                border_width = 1,
                                border_color = if item.favorite then Theme.warning else Theme.hairline,
                                hover_border_color = Theme.warning,
                                cursor = "pointer",
                                on_click = function()
                                    toggle_favorite(item.path)
                                end,
                                children = {
                                    Zenith.Text({
                                        text = "󰓎",
                                        font_size = Theme.font.label,
                                        color = if item.favorite then Theme.warning else Theme.text_muted,
                                    }),
                                },
                            }),
                        },
                    }),
                },
            })

            table.insert(current_row, card)
            if #current_row == COLS or i == #filtered then
                table.insert(grid_rows, Zenith.Box({
                    direction = "row",
                    gap = CARD_GAP,
                    width = "100%",
                    children = current_row,
                }))
                current_row = {}
            end
        end

        local grid_scroll = Zenith.Box({
            id = "wallpaper_grid_scroll",
            direction = "column",
            width = "100%",
            flex_grow = 1,
            flex_basis = 0,
            min_height = 0,
            overflow = "scroll",
            scroll_id = "wallpaper_grid_scroll",
            gap = CARD_GAP,
            children = grid_rows,
        })
        table.insert(children, grid_scroll)
    end

    return Overlay.window({
        side = "center",
        width = OVERLAY_WIDTH,
        height = OVERLAY_HEIGHT,
        focus = "wallpaper_search_input",
        overlay_name = "Wallpaper",
    }, children)
end

Overlay.register("Wallpaper", WallpaperOverlay)
return WallpaperOverlay()
