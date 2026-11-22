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
    if real_count == nil and not is_preview and Store.get("ephemeral:wallpaper.settings_counting", false) ~= true then
        Store.set("ephemeral:wallpaper.settings_counting", true)
        pcall(function()
            local count_py = [[
import os, sys
d = os.path.expanduser(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1] else os.path.expanduser('~/.local/share/wallpapers')
exts = ('.jpg', '.jpeg', '.png', '.webp', '.gif', '.mp4', '.webm')
n = 0
if os.path.isdir(d):
    for _, _, files in os.walk(d):
        for f in files:
            if f.lower().endswith(exts):
                n += 1
print(n)
]]
            local p = Zenith.spawn("python3", { "-c", count_py, wp_dir_display }, 3000)
            if p and type(p.andThen) == "function" then
                p:andThen(function(res: any): any
                    Store.set("ephemeral:wallpaper.settings_counting", false)
                    local out = if type(res) == "table" and type(res.stdout) == "string" then tonumber(string.match(res.stdout, "%d+")) else nil
                    Store.set("ephemeral:wallpaper.settings_count", out or 0)
                    return nil
                end):catch(function(_err: any): any
                    Store.set("ephemeral:wallpaper.settings_counting", false)
                    return nil
                end)
            else
                Store.set("ephemeral:wallpaper.settings_counting", false)
            end
        end)
    end

    local library_summary = if type(real_count) == "number"
        then string.format("%d arquivos encontrados em %s — a prévia abaixo mostra apenas 6 amostras ilustrativas.", real_count, wp_dir_display)
        else string.format("Diretório: %s — a prévia abaixo mostra 6 amostras; clique em Abrir Galeria para ver todos os arquivos.", wp_dir_display)

    return C.page("settings_page_wallpaper", "Papel de Parede", "Galeria de wallpapers, troca dinâmica, geração de paleta Matugen e integração com o sistema.", {
        C.section("Galeria de Wallpapers", "Abre a grade completa com miniaturas, busca, favoritos e controles de tema.", {
            Zenith.Box({
                id = "wallpaper_library_status",
                direction = "row",
                align_items = "center",
                gap = Theme.space.sm,
                width = "100%",
                padding = { horizontal = 10, vertical = 8 },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Text({ text = "󰉋", font_size = Theme.font.title, color = Theme.primary }),
                    Zenith.Text({
                        text = library_summary,
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                        flex_grow = 1,
                        wrap = true,
                    } :: any),
                },
            }),
            C.overlay_preview("preview_wallpaper_overlay", "Wallpaper"),
            C.grid({
                Zenith.Box({
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        C.button("btn_open_wallpaper_gallery", "󰸉", "Abrir Galeria de Wallpapers", function()
                            Zenith.action("popup:toggle:Wallpaper")
                        end, true),
                    },
                }),
                Zenith.Box({
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        C.button("btn_open_wallpaper_folder", "󰉋", "Abrir Pasta no Gerenciador", open_folder),
                    },
                }),
            }, 2),
        }),
        C.section("Ações Rápidas", "Comandos rápidos para controle do papel de parede e sincronização.", {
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
