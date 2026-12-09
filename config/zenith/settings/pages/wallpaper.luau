--!strict
-- Zenith Desktop Shell — Página de Configurações: Papel de Parede
-- Galeria rápida de wallpapers, ações via random-wallpaper.sh, integração Matugen M3 e manutenção de cache.

local C = Zenith.import("settings/components")
local Store = Zenith.import("core/store")
local Overlay = Zenith.import("core/overlay")
local Theme = Zenith.import("core/theme")

local SCHEMES = {
    { value = "scheme-vibrant", label = "Vibrante" },
    { value = "scheme-expressive", label = "Expressivo" },
    { value = "scheme-fruit-salad", label = "Fruit Salad" },
    { value = "scheme-fidelity", label = "Fidelidade" },
    { value = "scheme-neutral", label = "Neutro" },
    { value = "scheme-monochrome", label = "Monocromático" },
}

local MODES = {
    { value = "auto", label = "󰔚  Auto" },
    { value = "dark", label = "󰖔  Escuro" },
    { value = "light", label = "󰖨  Claro" },
}

local function WallpaperPage()
    local is_preview = Overlay.is_preview()
    local tab = tostring(Store.get("ephemeral:settings.wallpaper_tab", "all") or "all")
    local show_gallery = tab == "all" or tab == "gallery"
    local show_matugen = tab == "all" or tab == "matugen"
    local show_paths = tab == "all" or tab == "paths"
    if not show_gallery and not show_matugen and not show_paths then
        show_gallery = true
        show_matugen = true
        show_paths = true
    end

    local home = (if type(Zenith.env) == "function" then Zenith.env("HOME") else nil)
        or ("/home/" .. tostring(if type(Zenith.user) == "function" then Zenith.user() else "user"))
    local default_script = home .. "/.config/hypr/scripts/random-wallpaper.sh"

    local function expand_home(path: string): string
        if path == "~" then
            return home
        end
        if string.sub(path, 1, 2) == "~/" then
            return home .. string.sub(path, 2)
        end
        return path
    end

    local function resolve_script_path(): string
        local custom = tostring(Store.get("wallpaper.script_path", "") or "")
        if custom ~= "" then
            return expand_home(custom)
        end
        local candidates = {
            default_script,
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
        return default_script
    end

    local function get_theming_args(): (string, string, string)
        local scheme = tostring(Store.get("wallpaper.scheme_type", "scheme-vibrant") or "scheme-vibrant")
        local contrast = tostring(Store.get("wallpaper.contrast", 0.0) or 0.0)
        local mode = tostring(Store.get("wallpaper.mode", "auto") or "auto")
        return scheme, contrast, mode
    end

    local function run_script_cmd(args: { string }, timeout: number?, with_theming: boolean?, refresh_after: boolean?)
        if is_preview then return end
        local script = resolve_script_path()
        -- O daemon NixOS roda com PATH mínimo (sem .nix-profile/bin nem /run/current-system/sw/bin),
        -- onde ficam awww/swww/matugen/flock. Enriquecemos o PATH antes de executar o script.
        local env_prefix = 'export PATH="$HOME/.nix-profile/bin:/etc/profiles/per-user/${USER:-$(id -un)}/bin:/run/current-system/sw/bin:$HOME/.local/bin:$PATH"; '
        if with_theming then
            env_prefix = env_prefix .. 'export MATUGEN_SCHEME_TYPE="$1"; shift; '
        end
        local wrapper = env_prefix .. 'exec bash "$@"'
        local cmd_args: { string } = { "-c", wrapper, "_" }
        if with_theming then
            local scheme = get_theming_args()
            table.insert(cmd_args, scheme)
        end
        table.insert(cmd_args, script)
        for _, a in ipairs(args) do
            table.insert(cmd_args, a)
        end
        if with_theming then
            local scheme, contrast, mode = get_theming_args()
            table.insert(cmd_args, "--type")
            table.insert(cmd_args, scheme)
            table.insert(cmd_args, "--mode")
            table.insert(cmd_args, mode)
            table.insert(cmd_args, "--contrast")
            table.insert(cmd_args, contrast)
        end
        local p = Zenith.spawn("bash", cmd_args, timeout or 15000)
        if refresh_after and p and type((p :: any).andThen) == "function" then
            (p :: any):andThen(function(_res: any): any
                Store.set("ephemeral:wallpaper.settings_scanned_dir", nil)
                Store.set("ephemeral:wallpaper.settings_thumbs", nil)
                Store.set("ephemeral:wallpaper.settings_count", nil)
                return nil
            end)
        end
    end

    local function open_folder()
        if is_preview then return end
        local wp_dir = expand_home(tostring(Store.get("wallpaper.directory", "") or ""))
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

    local wp_dir_display = tostring(Store.get("wallpaper.directory", "") or "")
    if wp_dir_display == "" then
        wp_dir_display = home .. "/.local/share/wallpapers"
    end

    local scanned_dir = Store.get("ephemeral:wallpaper.settings_scanned_dir", nil)
    local dir_changed = scanned_dir ~= wp_dir_display
    local real_count = Store.get("ephemeral:wallpaper.settings_count", nil)
    local thumbs = Store.get("ephemeral:wallpaper.settings_thumbs", nil)
    if dir_changed and not is_preview then
        Store.set("ephemeral:wallpaper.settings_scanned_dir", wp_dir_display)
        Store.set("ephemeral:wallpaper.settings_thumbs", nil)
        Store.set("ephemeral:wallpaper.settings_count", nil)
        Store.set("ephemeral:wallpaper.settings_counting", false)
        real_count = nil
        thumbs = nil
    end

    if (dir_changed or real_count == nil or thumbs == nil) and not is_preview and Store.get("ephemeral:wallpaper.settings_counting", false) ~= true then
        Store.set("ephemeral:wallpaper.settings_scanned_dir", wp_dir_display)
        Store.set("ephemeral:wallpaper.settings_counting", true)
        pcall(function()
            local native_scan = (Zenith.Services :: any).ScanWallpapers
            if type(native_scan) == "function" then
                native_scan(wp_dir_display, 12):andThen(function(cat: any): any
                    Store.set("ephemeral:wallpaper.settings_counting", false)
                    local parsed_thumbs: { { path: string, name: string, current: boolean } } = {}
                    local count_val = if type(cat) == "table" then (tonumber(cat.count) or 0) else 0
                    if type(cat) == "table" and type(cat.current) == "string" and cat.current ~= "" then
                        Store.set("ephemeral:wallpaper.current", cat.current)
                    end
                    if type(cat) == "table" and type(cat.items) == "table" then
                        for _, item in ipairs(cat.items) do
                            if item.is_video ~= true and type(item.path) == "string" then
                                table.insert(parsed_thumbs, {
                                    path = item.path,
                                    name = tostring(item.name or ""),
                                    current = item.current == true,
                                })
                            end
                        end
                    end
                    Store.set("ephemeral:wallpaper.settings_count", count_val)
                    Store.set("ephemeral:wallpaper.settings_thumbs", parsed_thumbs)
                    return nil
                end):catch(function(_err: any): any
                    Store.set("ephemeral:wallpaper.settings_counting", false)
                    return nil
                end)
                return
            end
            local scan_py = [[
import os, sys
d = os.path.expanduser(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1] else os.path.expanduser('~/.local/share/wallpapers')
curr_link = os.path.expanduser('~/.cache/wallpaper/current-media')
curr = ''
if os.path.islink(curr_link):
    try: curr = os.path.realpath(curr_link)
    except OSError: pass
img_exts = ('.jpg', '.jpeg', '.png', '.webp')
vid_exts = ('.gif', '.mp4', '.webm')
imgs = []
n = 0
if os.path.isdir(d):
    for root, _, files in os.walk(d):
        for f in files:
            fl = f.lower()
            if fl.endswith(img_exts) or fl.endswith(vid_exts):
                n += 1
                if fl.endswith(img_exts) and not f.startswith('.'):
                    p = os.path.join(root, f)
                    try:
                        imgs.append((os.path.getmtime(p), p, f))
                    except OSError:
                        pass
imgs.sort(key=lambda x: x[0], reverse=True)
print(f"{n}\t{curr}")
for _, p, f in imgs[:12]:
    print(f"{p}\t{f}")
]]
            local p = Zenith.spawn("python3", { "-c", scan_py, wp_dir_display }, 3000)
            if p and type(p.andThen) == "function" then
                p:andThen(function(res: any): any
                    Store.set("ephemeral:wallpaper.settings_counting", false)
                    local raw = if type(res) == "table" and type(res.stdout) == "string" then res.stdout else ""
                    local parsed_thumbs: { { path: string, name: string, current: boolean } } = {}
                    local count_val = 0
                    local current_path = ""
                    local first = true
                    for line in string.gmatch(raw, "[^\r\n]+") do
                        if first then
                            local cnt_s, curr_s = string.match(line, "^(%d+)\t?(.*)$")
                            count_val = tonumber(cnt_s or line) or 0
                            current_path = curr_s or ""
                            first = false
                        else
                            local img_p, img_n = string.match(line, "^([^\t]+)\t(.+)$")
                            if img_p and img_n then
                                table.insert(parsed_thumbs, {
                                    path = img_p,
                                    name = img_n,
                                    current = current_path ~= "" and img_p == current_path,
                                })
                            end
                        end
                    end
                    if current_path ~= "" then
                        Store.set("ephemeral:wallpaper.current", current_path)
                    end
                    Store.set("ephemeral:wallpaper.settings_count", count_val)
                    Store.set("ephemeral:wallpaper.settings_thumbs", parsed_thumbs)
                    return nil
                end)
                if type(p.catch) == "function" then
                    p:catch(function(_err: any): any
                        Store.set("ephemeral:wallpaper.settings_counting", false)
                        return nil
                    end)
                end
            else
                Store.set("ephemeral:wallpaper.settings_counting", false)
            end
        end)
    end

    local library_summary = if type(real_count) == "number"
        then string.format("%d imagens • %s", real_count, wp_dir_display)
        else wp_dir_display

    local current_wp = tostring(Store.get("ephemeral:wallpaper.current", "") or "")
    local thumb_w = math.max(80, math.floor((C.content_width() - 36) / 4) - 8)
    local thumb_cards: { any } = {}
    if type(thumbs) == "table" then
        for i, item in ipairs(thumbs) do
            if type(item) == "table" and type(item.path) == "string" then
                local img_path = item.path
                local img_name = tostring(item.name or ("Wallpaper " .. tostring(i)))
                local is_current = (current_wp ~= "" and current_wp == img_path) or (current_wp == "" and item.current == true)
                table.insert(thumb_cards, Zenith.Box({
                    id = "wp_thumb_" .. tostring(i),
                    direction = "column",
                    gap = Theme.space.xs,
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    overflow = "hidden",
                    padding = Theme.space.xs,
                    background = if is_current then Theme.primary_container else Theme.surface_container_low,
                    border_width = if is_current then 2 else 1,
                    border_color = if is_current then Theme.primary else Theme.hairline,
                    border_radius = Theme.radius.md,
                    inner_highlight = Theme.specular,
                    hover_border_color = Theme.primary,
                    cursor = "pointer",
                    tooltip = (if is_current then "Em uso: " else "Aplicar: ") .. img_name,
                    on_click = function()
                        Store.set("ephemeral:wallpaper.current", img_path)
                        run_script_cmd({ "--file", img_path }, 15000, true, false)
                    end,
                    children = {
                        Zenith.Image({
                            src = img_path,
                            width = thumb_w,
                            height = 84,
                            border_radius = Theme.radius.sm,
                            object_fit = "cover",
                        }),
                        Zenith.Text({
                            text = img_name,
                            font_size = Theme.font.caption,
                            font_weight = if is_current then "bold" else "regular",
                            color = if is_current then Theme.primary else Theme.text_muted,
                            truncate = true,
                        }),
                    },
                }))
            end
        end
    end

    local gallery_children: { any } = {
        Zenith.Box({
            id = "wallpaper_library_status",
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            gap = Theme.space.sm,
            width = "100%",
            padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            inner_highlight = Theme.specular,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = Theme.space.sm,
                    flex_grow = 1,
                    min_width = 0,
                    children = {
                        Zenith.Text({ text = "󰉋", font_size = Theme.font.body, color = Theme.primary }),
                        Zenith.Text({
                            text = library_summary,
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                            truncate = true,
                            flex_grow = 1,
                        } :: any),
                    },
                }),
                C.icon_button("btn_refresh_wallpaper_thumbs", "󰑐", "Atualizar miniaturas", function()
                    Store.set("ephemeral:wallpaper.settings_scanned_dir", nil)
                    Store.set("ephemeral:wallpaper.settings_thumbs", nil)
                    Store.set("ephemeral:wallpaper.settings_count", nil)
                    Store.set("ephemeral:wallpaper.settings_counting", false)
                end),
            },
        }),
    }
    if #thumb_cards > 0 then
        table.insert(gallery_children, Zenith.Box({
            id = "preview_wallpaper_overlay",
            direction = "column",
            width = "100%",
            overflow = "hidden",
            children = { C.grid(thumb_cards, 4) },
        }))
    else
        table.insert(gallery_children, Zenith.Box({
            id = "preview_wallpaper_overlay",
            direction = "row",
            width = "100%",
            children = {
                Zenith.Text({
                    text = "Nenhuma imagem encontrada.",
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                }),
            },
        }))
    end
    table.insert(gallery_children, C.grid({
        Zenith.Box({
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            children = {
                C.button("btn_open_wallpaper_gallery", "󰸉", "Galeria", function()
                    Zenith.action("popup:toggle:Wallpaper")
                end, true),
            },
        }),
        Zenith.Box({
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            children = {
                C.button("btn_open_wallpaper_folder", "󰉋", "Abrir Pasta", open_folder),
            },
        }),
    }, 2))

    local detected_script = resolve_script_path()
    local script_placeholder = "Auto: " .. detected_script
    if #script_placeholder > 76 then
        local tail = string.match(detected_script, "([^/]+/[^/]+)$") or string.match(detected_script, "([^/]+)$") or "random-wallpaper.sh"
        script_placeholder = "Auto: …/" .. tail
    end

    local function make_tab_button(tab_id: string, label: string, icon: string)
        local is_current = tab == tab_id
        return Zenith.Box({
            id = "tab_btn_wallpaper_" .. tab_id,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = Theme.space.xs,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = Theme.control.height,
            padding = { horizontal = Theme.space.xs, vertical = Theme.space.xxs },
            background = if is_current then Theme.primary_container else "transparent",
            gradient = if is_current then Theme.gradient("soft") else nil,
            border_width = 1,
            border_color = if is_current then Theme.alpha(Theme.primary, 0.48) else "transparent",
            border_radius = Theme.radius.md,
            inner_highlight = if is_current then Theme.specular else nil,
            hover_background = if is_current then nil else Theme.hover,
            cursor = "pointer",
            on_click = function()
                Store.set("ephemeral:settings.wallpaper_tab", tab_id)
            end,
            children = {
                Zenith.Text({ text = icon, font_size = Theme.font.body, color = if is_current then Theme.primary else Theme.text_muted }),
                Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = if is_current then "bold" else "medium", color = if is_current then Theme.primary else Theme.text, truncate = true }),
            },
        })
    end

    local sections: { any } = {
        Zenith.Box({
            id = "wallpaper_tab_bar",
            direction = "row",
            gap = Theme.space.xs,
            width = "100%",
            max_width = C.content_width(),
            children = {
                make_tab_button("all", "Tudo", "󰕮"),
                make_tab_button("gallery", "Galeria", "󰸉"),
                make_tab_button("matugen", "Matugen M3", "󰏘"),
                make_tab_button("paths", "Caminhos & Cache", "󰉋"),
            },
        }),
    }

    if show_gallery then
        table.insert(sections, C.section("Wallpapers", "", gallery_children))
        table.insert(sections, C.section("Ações Rápidas", "", {
            C.grid({
                Zenith.Box({
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        C.button("btn_random_wallpaper", "󰑐", "Aleatório", function()
                            run_script_cmd({ "--next" }, 15000, true, true)
                        end, true),
                    },
                }),
                Zenith.Box({
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        C.button("btn_random_fav_wallpaper", "󰓎", "Favorito aleatório", function()
                            run_script_cmd({ "--fav" }, 15000, true, true)
                        end),
                    },
                }),
            }, 2),
        }))
    end

    if show_matugen then
        table.insert(sections, C.section("Matugen M3", "", {
            C.chips("chip_wallpaper_scheme_", "wallpaper.scheme_type", "scheme-vibrant", SCHEMES),
            C.chips("chip_wallpaper_mode_", "wallpaper.mode", "auto", MODES),
            C.row({
                C.slider("slider_wallpaper_contrast", "wallpaper.contrast", 0.0, -0.5, 1.0, 0.1, "󰹑", "Contraste", function(v: number)
                    return string.format("%+.1f", v)
                end),
            }),
            C.row({
                C.button("btn_reapply_matugen", "󰏘", "Reaplicar Matugen", function()
                    local active_wp = tostring(Store.get("ephemeral:wallpaper.current", "") or "")
                    if active_wp ~= "" then
                        run_script_cmd({ "--file", active_wp }, 15000, true, false)
                    else
                        run_script_cmd({ "--restore" }, 15000, true, false)
                    end
                end),
            }),
        }))
    end

    if show_paths then
        table.insert(sections, C.section("Caminhos", "", {
            C.row({
                C.text_field("input_wallpaper_dir", "wallpaper.directory", home .. "/.local/share/wallpapers", "󰉋", "Diretório", "~/.local/share/wallpapers"),
            }),
            C.row({
                C.text_field("input_wallpaper_script", "wallpaper.script_path", "", "󰘳", "Script", script_placeholder),
            }),
        }))
        table.insert(sections, C.section("Cache & Miniaturas", "", {
            C.grid({
                Zenith.Box({
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        C.button("btn_gen_thumbs_settings", "󰄀", "Gerar Miniaturas", function()
                            run_script_cmd({ "--gen-thumbs" }, 60000, false, false)
                        end, true),
                    },
                }),
                Zenith.Box({
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        C.confirm_button("btn_clean_cache_thumbs", "󰃢", "Limpar Cache (2 GB)", function()
                            run_script_cmd({ "--clean-cache", "2048" }, 15000, false, false)
                        end),
                    },
                }),
            }, 2),
        }))
    end

    return C.page("settings_page_wallpaper", "Papel de Parede", "Galeria e paleta Matugen.", sections)
end

return WallpaperPage
