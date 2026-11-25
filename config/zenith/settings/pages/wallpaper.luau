--!strict
-- Zenith Desktop Shell — Página de Configurações: Papel de Parede
-- Configuração da biblioteca de wallpapers, backend de renderização (swww/hyprpaper),
-- integração com Matugen M3, transições dinâmicas e manutenção de cache de miniaturas.

local C = Zenith.import("settings/components")
local Store = Zenith.import("core/store")
local Overlay = Zenith.import("core/overlay")
local Theme = Zenith.import("core/theme")

local BACKENDS = {
    { value = "auto", label = "Auto", hint = "swww ou hyprpaper se ativo" },
    { value = "swww", label = "SWWW", hint = "transições suaves e animações" },
    { value = "hyprpaper", label = "Hyprpaper", hint = "leve e nativo Hyprland" },
    { value = "mpvpaper", label = "MPVPaper", hint = "vídeos e papéis dinâmicos" },
}

local TRANSITIONS = {
    { value = "fade", label = "Fade" },
    { value = "wipe", label = "Wipe" },
    { value = "wave", label = "Wave" },
    { value = "grow", label = "Grow" },
    { value = "center", label = "Center" },
    { value = "random", label = "Aleatório" },
}

local SCHEMES = {
    { value = "scheme-vibrant", label = "Vibrante" },
    { value = "scheme-expressive", label = "Expressivo" },
    { value = "scheme-fruit-salad", label = "Fruit Salad" },
    { value = "scheme-fidelity", label = "Fidelidade" },
    { value = "scheme-neutral", label = "Neutro" },
    { value = "scheme-monochrome", label = "Monocromático" },
}

local MODES = {
    { value = "auto", label = "󰔚  Auto", hint = "detecta luminosidade da imagem" },
    { value = "dark", label = "󰖔  Escuro", hint = "força variantes escuras" },
    { value = "light", label = "󰖨  Claro", hint = "força variantes claras" },
}

local function WallpaperPage()
    local is_preview = Overlay.is_preview()

    local home = (if type(Zenith.env) == "function" then Zenith.env("HOME") else nil)
        or ("/home/" .. tostring(if type(Zenith.user) == "function" then Zenith.user() else "user"))
    local default_script = home .. "/.config/hypr/scripts/random-wallpaper.sh"

    local function resolve_script_path(): string
        local custom = tostring(Store.get("wallpaper.script_path", "") or "")
        if custom ~= "" then
            return custom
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

    local function run_script_cmd(args: { string }, timeout: number?)
        if is_preview then return end
        local script = resolve_script_path()
        local cmd_args = { script }
        for _, a in ipairs(args) do
            table.insert(cmd_args, a)
        end
        Zenith.spawn("bash", cmd_args, timeout or 15000)
    end

    local function open_folder()
        if is_preview then return end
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

    local wp_dir_display = tostring(Store.get("wallpaper.directory", "") or "")
    if wp_dir_display == "" then
        wp_dir_display = home .. "/.local/share/wallpapers"
    end

    local real_count = Store.get("ephemeral:wallpaper.settings_count", nil)
    local thumbs = Store.get("ephemeral:wallpaper.settings_thumbs", nil)
    if (real_count == nil or thumbs == nil) and not is_preview and Store.get("ephemeral:wallpaper.settings_counting", false) ~= true then
        Store.set("ephemeral:wallpaper.settings_counting", true)
        pcall(function()
            local native_scan = (Zenith.Services :: any).ScanWallpapers
            if type(native_scan) == "function" then
                native_scan(wp_dir_display, 12):andThen(function(cat: any): any
                    Store.set("ephemeral:wallpaper.settings_counting", false)
                    local parsed_thumbs: { { path: string, name: string } } = {}
                    local count_val = if type(cat) == "table" then (tonumber(cat.count) or 0) else 0
                    if type(cat) == "table" and type(cat.items) == "table" then
                        for _, item in ipairs(cat.items) do
                            if item.is_video ~= true and type(item.path) == "string" then
                                table.insert(parsed_thumbs, { path = item.path, name = tostring(item.name or "") })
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
import os, sys, json
d = os.path.expanduser(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1] else os.path.expanduser('~/.local/share/wallpapers')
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
print(n)
for _, p, f in imgs[:12]:
    print(f"{p}\t{f}")
]]
            local p = Zenith.spawn("python3", { "-c", scan_py, wp_dir_display }, 3000)
            if p and type(p.andThen) == "function" then
                p:andThen(function(res: any): any
                    Store.set("ephemeral:wallpaper.settings_counting", false)
                    local raw = if type(res) == "table" and type(res.stdout) == "string" then res.stdout else ""
                    local parsed_thumbs: { { path: string, name: string } } = {}
                    local count_val = 0
                    local first = true
                    for line in string.gmatch(raw, "[^\r\n]+") do
                        if first then
                            count_val = tonumber(line) or 0
                            first = false
                        else
                            local img_p, img_n = string.match(line, "^([^\t]+)\t(.+)$")
                            if img_p and img_n then
                                table.insert(parsed_thumbs, { path = img_p, name = img_n })
                            end
                        end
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
        then string.format("%d papéis de parede em %s", real_count, wp_dir_display)
        else wp_dir_display

    local thumb_w = math.max(80, math.floor((C.content_width() - 24) / 4) - 10)
    local thumb_cards: { any } = {}
    if type(thumbs) == "table" then
        for i, item in ipairs(thumbs) do
            if type(item) == "table" and type(item.path) == "string" then
                local img_path = item.path
                local img_name = tostring(item.name or ("Wallpaper " .. tostring(i)))
                table.insert(thumb_cards, Zenith.Box({
                    id = "wp_thumb_" .. tostring(i),
                    direction = "column",
                    gap = 4,
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    padding = 4,
                    background = Theme.surface_container_low,
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.md,
                    hover_border_color = Theme.primary,
                    cursor = "pointer",
                    tooltip = "Aplicar: " .. img_name,
                    on_click = function()
                        run_script_cmd({ "--set", img_path })
                    end,
                    children = {
                        Zenith.Image({
                            src = img_path,
                            width = thumb_w,
                            height = 72,
                            border_radius = Theme.radius.sm,
                            object_fit = "cover",
                        }),
                        Zenith.Text({
                            text = img_name,
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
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
            padding = { horizontal = 10, vertical = 6 },
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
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
                    Store.set("ephemeral:wallpaper.settings_thumbs", nil)
                    Store.set("ephemeral:wallpaper.settings_count", nil)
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
                    text = "Nenhuma imagem encontrada no diretório configurado.",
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
                C.button("btn_open_wallpaper_gallery", "󰸉", "Abrir Galeria Completa", function()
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

    return C.page("settings_page_wallpaper", "Papel de Parede", "Escolha uma imagem ou ajuste backend e paleta Matugen.", {
        C.section("Wallpapers", "Clique em uma imagem para aplicar imediatamente.", gallery_children),
        C.section("Ações Rápidas", "Troca aleatória e sincronização de paleta.", {
            C.grid({
                Zenith.Box({
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        C.button("btn_random_wallpaper", "󰑐", "Trocar Wallpaper Aleatório", function()
                            run_script_cmd({ "--random" })
                        end, true),
                    },
                }),
                Zenith.Box({
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        C.button("btn_random_fav_wallpaper", "󰓎", "Favorito Aleatório", function()
                            run_script_cmd({ "--fav" })
                        end),
                    },
                }),
            }, 2),
            C.row({
                C.toggle("toggle_wallpaper_auto_matugen", "wallpaper.auto_matugen", true, "󰏘", "Aplicar Matugen Automaticamente", "Gera e sincroniza a paleta de cores do sistema ao trocar o papel de parede"),
            }),
        }),
        C.section("Diretórios e Fontes", "Caminhos no sistema de arquivos onde suas imagens e scripts de wallpaper residem.", {
            C.row({
                C.text_field("input_wallpaper_dir", "wallpaper.directory", home .. "/.local/share/wallpapers", "󰉋", "Diretório de Imagens", "Caminho da pasta de wallpapers"),
            }),
            C.row({
                C.text_field("input_wallpaper_fav_dir", "wallpaper.favorites_directory", home .. "/.local/share/wallpapers/favorites", "󰓎", "Pasta de Favoritos", "Subpasta para links de favoritos"),
            }),
            C.row({
                C.text_field("input_wallpaper_script", "wallpaper.script_path", "~/.config/hypr/scripts/random-wallpaper.sh", "󰘳", "Script random-wallpaper.sh", "Caminho absoluto do script"),
            }),
        }),
        C.section("Backend e Transições", "Mecanismo gráfico do Wayland para renderizar o papel de parede e efeitos de troca.", {
            C.chips("chip_wallpaper_backend_", "wallpaper.backend", "auto", BACKENDS),
            C.chips("chip_wallpaper_transition_", "wallpaper.transition_type", "fade", TRANSITIONS),
            C.row({
                C.slider("slider_wallpaper_trans_dur", "wallpaper.transition_duration", 1.5, 0.5, 5.0, 0.25, "󱎫", "Duração da Transição", function(v: number)
                    return string.format("%.1f s", v)
                end),
            }),
            C.row({
                C.toggle("toggle_wallpaper_video", "wallpaper.enable_video", false, "󰐊", "Suporte a Vídeos / Animações", "Habilita reprodução de vídeos (.mp4, .webm) via mpvpaper"),
            }),
        }),
        C.section("Theming Matugen M3 Padrão", "Cores e contraste derivados da imagem para os temas das aplicações e da interface.", {
            C.chips("chip_wallpaper_scheme_", "wallpaper.scheme_type", "scheme-vibrant", SCHEMES),
            C.chips("chip_wallpaper_mode_", "wallpaper.mode", "auto", MODES),
            C.row({
                C.slider("slider_wallpaper_contrast", "wallpaper.contrast", 0.0, -0.5, 1.0, 0.1, "󰹑", "Ajuste de Contraste", function(v: number)
                    return string.format("%+.1f", v)
                end),
            }),
            C.row({
                C.button("btn_reapply_matugen", "󰏘", "Reaplicar Cores Matugen Agora", function()
                    run_script_cmd({ "--retheme" })
                end),
            }),
        }),
        C.section("Manutenção de Cache e Miniaturas", "Pré-carregamento e otimização para que a galeria abra instantaneamente.", {
            C.row({
                C.button("btn_gen_thumbs_settings", "󰄀", "Gerar Miniaturas de Alta Velocidade", function()
                    run_script_cmd({ "--gen-thumbs" }, 60000)
                end, true),
            }),
            C.row({
                C.confirm_button("btn_clean_cache_thumbs", "󰃢", "Limpar Cache de Wallpapers (2 GB)", function()
                    run_script_cmd({ "--clean-cache", "2048" }, 15000)
                end),
            }),
        }),
    })
end

return WallpaperPage
