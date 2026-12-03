--!strict
-- Zenith Desktop Shell — Overlay Menu de Utilidades (Utility Hub / Quick Tools)
-- Hub central de produtividade e captura para Wayland / Hyprland (paridade Quickshell UtilityMenu).
-- Ferramentas integradas: Captura de Tela (área/janela/tela/anotar), Gravação de Vídeo (wf-recorder),
-- OCR de texto (tesseract), Seletor de Cores (hyprpicker), Busca Visual (lens) e Gestão de Monitores.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

Keys.on("utility", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    elseif key == "1" then
        Store.set("ephemeral:utility.group", "camera")
        return true
    elseif key == "2" then
        Store.set("ephemeral:utility.group", "video")
        return true
    elseif key == "3" then
        Store.set("ephemeral:utility.group", "tools")
        return true
    elseif key == "4" then
        Store.set("ephemeral:utility.group", "display")
        return true
    end
    return nil
end)

export type CaptureEntry = {
    id: string,
    filename: string,
    path: string,
    time_label: string,
    size_label: string,
}

-- Lista capturas reais do diretório de screenshots ordenadas por data desc (N=8)
local function refresh_recent_captures()
    if Overlay.is_preview() then
        return
    end
    local now = os.time()
    local last_ts = tonumber(Store.get("ephemeral:utility.captures_ts", 0)) or 0
    if now - last_ts < 2 then
        return
    end
    Store.set("ephemeral:utility.captures_ts", now)

    local dir = tostring(Store.get("overlays.utility.screenshots_dir", "$HOME/Pictures/Screenshots"))
    local p = Zenith.spawn("bash", {
        "-c",
        'd="${1/#\\$HOME/$HOME}"; d="${d/#\\~/$HOME}"; [ -d "$d" ] || exit 0; find "$d" -maxdepth 1 -type f -printf "%T@ %s %p\\n" 2>/dev/null | sort -rn | head -n 8',
        "_",
        dir,
    }, 2000)

    p:andThen(function(res: any): any
        local stdout = if type(res) == "table" and type(res.stdout) == "string" then res.stdout else ""
        local entries: { CaptureEntry } = {}
        for line in string.gmatch(stdout, "[^\r\n]+") do
            local ts_str, size_str, path = string.match(line, "^(%S+)%s+(%S+)%s+(.+)$")
            if path and path ~= "" then
                local filename = string.match(path, "([^/]+)$") or path
                local sz = tonumber(size_str) or 0
                local sz_lbl = if sz >= 1048576 then string.format("%.1f MB", sz / 1048576)
                    elseif sz >= 1024 then string.format("%.0f KB", sz / 1024)
                    else tostring(sz) .. " B"
                local ts = tonumber(ts_str) or 0
                local diff = math.max(0, math.floor(now - ts))
                local time_lbl = if diff < 60 then "Agora"
                    elseif diff < 3600 then string.format("Há %d min", math.floor(diff / 60))
                    elseif diff < 86400 then string.format("Há %d h", math.floor(diff / 3600))
                    else "Recentemente"
                table.insert(entries, {
                    id = filename,
                    filename = filename,
                    path = path,
                    time_label = time_lbl,
                    size_label = sz_lbl,
                })
            end
        end
        Store.set("ephemeral:utility.recent_captures", entries)
        return nil
    end)
end

-- Busca visual externa com upload seguro e anonymização (paridade QS utility_lens_search.sh)
local function run_lens_search(provider: string, anonymize: boolean)
    if Overlay.is_preview() then
        return
    end
    Zenith.spawn("bash", {
        "-c",
        [[
            prov="${1:-google}"
            anon="${2:-false}"
            geom="$(slurp 2>/dev/null)" || exit 0
            [ -n "$geom" ] || exit 0
            tmp="$(mktemp /tmp/zenith-lens-XXXXXX.png)"
            trap 'rm -f "$tmp"' EXIT
            if ! grim -g "$geom" "$tmp" 2>/dev/null; then
                notify-send -a "Utility Hub" "Visual Lens" "Falha ao capturar região" 2>/dev/null || true
                exit 1
            fi
            if [ "$anon" = "true" ] && command -v convert >/dev/null 2>&1; then
                convert "$tmp" -blur 0x9 "$tmp" 2>/dev/null || true
            fi
            uploaded_url="$(curl -fsS --retry 2 --connect-timeout 10 --max-time 30 -F "file=@${tmp};type=image/png" https://0x0.st 2>/dev/null || true)"
            uploaded_url="$(printf '%s' "$uploaded_url" | tr -d '\r\n')"
            if [ -z "$uploaded_url" ]; then
                notify-send -a "Utility Hub" "Visual Lens" "Falha no upload temporário" 2>/dev/null || true
                exit 1
            fi
            if command -v jq >/dev/null 2>&1; then
                encoded_url="$(jq -rn --arg u "$uploaded_url" '$u|@uri')"
            else
                encoded_url="${uploaded_url//:/%3A}"
                encoded_url="${encoded_url//\//%2F}"
            fi
            target_url="https://lens.google.com/uploadbyurl?url=${encoded_url}"
            if [ "$prov" = "yandex" ]; then
                target_url="https://yandex.com/images/search?rpt=imageview&url=${encoded_url}"
            elif [ "$prov" = "bing" ]; then
                target_url="https://www.bing.com/images/search?q=imgurl:${encoded_url}&view=detailv2&iss=sbi"
            fi
            xdg-open "$target_url" >/dev/null 2>&1 &
            notify-send -a "Utility Hub" "Visual Lens" "Pesquisa visual aberta no navegador ($prov)" 2>/dev/null || true
        ]],
        "_",
        provider,
        if anonymize then "true" else "false",
    })
    Zenith.action("popup:close")
end

-- Controle real de Modo Apresentação (paridade QS presentation_mode.sh)
local function set_presentation_mode(next_state: boolean)
    Store.set("ephemeral:utility.presentation_mode", next_state)
    Zenith.spawn("bash", {
        "-c",
        [[
            state_file="${XDG_RUNTIME_DIR:-/tmp}/zenith_presentation.state"
            pid_file="${XDG_RUNTIME_DIR:-/tmp}/zenith_presentation.pid"
            if [ "$1" = "true" ]; then
                touch "$state_file"
                command -v dunstctl >/dev/null 2>&1 && dunstctl set-paused true || true
                command -v makoctl >/dev/null 2>&1 && makoctl mode -a do-not-disturb || true
                systemd-inhibit --what=idle --who=zenith --why="Presentation Mode" --mode=block sleep infinity &
                sub_pid=$!
                disown "$sub_pid" 2>/dev/null || true
                echo "$sub_pid" > "$pid_file"
                notify-send -u critical -t 3000 "Modo Apresentação" "ATIVADO: Notificações pausadas, suspensão bloqueada." 2>/dev/null || true
            else
                rm -f "$state_file"
                command -v dunstctl >/dev/null 2>&1 && dunstctl set-paused false || true
                command -v makoctl >/dev/null 2>&1 && makoctl mode -r do-not-disturb || true
                if [ -f "$pid_file" ]; then
                    kill "$(cat "$pid_file" 2>/dev/null)" 2>/dev/null || true
                    rm -f "$pid_file"
                fi
                notify-send -u normal -t 3000 "Modo Apresentação" "DESATIVADO: Operação normal restaurada." 2>/dev/null || true
            fi
        ]],
        "_",
        if next_state then "true" else "false",
    })
end

-- Execução segura de OCR via Tesseract
local function run_ocr_snip(lang: string)
    if Overlay.is_preview() then
        return
    end
    Zenith.spawn("bash", {
        "-c",
        [[
            target_lang="${1:-eng+por}"
            geom="$(slurp 2>/dev/null)" || exit 0
            [ -n "$geom" ] || exit 0
            tmp="$(mktemp /tmp/zenith-ocr-XXXXXX.png)"
            trap 'rm -f "$tmp"' EXIT
            grim -g "$geom" "$tmp" 2>/dev/null && tesseract "$tmp" stdout -l "$target_lang" 2>/dev/null | wl-copy
        ]],
        "_",
        lang,
    })
    Zenith.action("popup:close")
end

-- Seletor de cores Hyprpicker com cópia para clipboard no formato configurado
local function run_color_picker(color_format: string?)
    if Overlay.is_preview() then
        return
    end
    local fmt = if color_format == "rgb" or color_format == "hsl" then color_format else "hex"
    Zenith.spawn("bash", {
        "-c",
        'c="$(hyprpicker -a -f "$1" 2>/dev/null)" && [ -n "$c" ] && printf "%s" "$c" | wl-copy',
        "_",
        fmt,
    })
    Zenith.action("popup:close")
end

local function UtilityOverlay()
    local is_preview = Overlay.is_preview()
    if not is_preview then
        refresh_recent_captures()
    end
    local active_group = tostring(Store.get("ephemeral:utility.group", "camera"))
    local is_recording = is_preview or Common.service("IsRecording") == true or Store.get("ephemeral:recording.active", false) == true

    -- Configurações e estados de Captura
    local shot_format = tostring(Store.get("overlays.utility.format", "png"))
    local shot_delay = tonumber(Store.get("overlays.utility.delay_s", 0)) or 0
    local copy_only = Store.get("overlays.utility.copy_only", false) == true

    -- Configurações e estados de Gravação
    local is_paused = not is_preview and (Store.get("ephemeral:recording.paused", false) == true)
    local rec_mic = if is_preview then true else (Store.get("ephemeral:recording.mic", false) == true)
    local rec_fps = tonumber(Store.get("bar.recorder.fps", 0)) or 0
    local rec_container = tostring(Store.get("overlays.utility.video_container", "mp4"))
    local rec_duration = if is_preview then "01:24" else tostring(Store.get("ephemeral:recording.duration_label", "00:00"))

    -- Configurações de Ferramentas & Cores
    local last_color = tostring(Store.get("ephemeral:utility.last_color", ""))
    local color_format = tostring(Store.get("overlays.utility.color_format", "hex"))
    local ocr_lang = tostring(Store.get("overlays.utility.ocr_lang", "eng+por"))
    local lens_provider = tostring(Store.get("overlays.utility.lens_provider", "google"))
    local presentation_mode = Store.get("ephemeral:utility.presentation_mode", false) == true
    local anonymize_mode = Store.get("ephemeral:utility.anonymize", false) == true

    -- 1. Cabeçalho Principal (Overlay.title com status de gravação)
    local subtitle_text = if is_recording then "Gravação ativa • " .. rec_duration else "Captura, gravação, OCR e ferramentas"
    local header_box = Overlay.title("󰚩", "Menu de Utilidades", subtitle_text, true)

    -- 2. Barra de Navegação por Categorias (Main Groups)
    local groups = {
        { key = "camera", id = "utility_tab_camera", icon = "󰄀", label = "Capturas" },
        { key = "video", id = "utility_tab_video", icon = "󰕧", label = "Gravação" },
        { key = "tools", id = "utility_tab_tools", icon = "󰚩", label = "Ferramentas" },
        { key = "display", id = "utility_tab_display", icon = "󰍹", label = "Monitores" },
    }

    local nav_buttons: { any } = {}
    for _, g in ipairs(groups) do
        local is_active = (active_group == g.key)
        table.insert(nav_buttons, Zenith.Box({
            id = g.id,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 6,
            flex_grow = 1,
            height = 32,
            padding = { horizontal = 10, vertical = 4 },
            background = if is_active then Theme.primary_container else Theme.surface_variant,
            gradient = if is_active then Theme.gradient("soft") else nil,
            border_width = 1,
            border_color = if is_active then Theme.primary else Theme.hairline,
            border_radius = Theme.radius.md,
            hover_background = if is_active then nil else Theme.hover,
            hover_border_color = if is_active then nil else Theme.alpha(Theme.outline, 0.42),
            cursor = "pointer",
            on_click = function()
                Store.set("ephemeral:utility.group", g.key)
            end,
            children = {
                Zenith.Text({
                    text = g.icon,
                    font_size = Theme.font.label,
                    color = if is_active then Theme.primary else Theme.text_muted,
                }),
                Zenith.Text({
                    text = g.label,
                    font_size = Theme.font.label,
                    font_weight = if is_active then "bold" else "medium",
                    color = if is_active then Theme.primary else Theme.text,
                }),
            },
        }))
    end

    local nav_bar = Zenith.Box({
        id = "utility_nav_bar",
        direction = "row",
        align_items = "center",
        gap = 8,
        width = "100%",
        children = nav_buttons,
    })

    -- 3. Ações Rápidas por Submenu (Paridade submenuFor)
    local quick_actions: { any } = {}

    if active_group == "camera" then
        -- Ações rápidas de captura com argumentos posicionais
        local shot_cmd = function(mode: string, annotate: boolean)
            if is_preview then return end
            local dest_dir = tostring(Store.get("overlays.utility.screenshots_dir", "$HOME/Pictures/Screenshots"))
            local delay = shot_delay
            local copy = copy_only

            Zenith.spawn("bash", {
                "-c",
                [[
                    d="${1/#\$HOME/$HOME}"; d="${d/#\~/$HOME}"
                    mkdir -p "$d" || exit 1
                    delay="${5:-0}"
                    (( delay > 0 )) && sleep "$delay"
                    f="$d/screenshot-$(date +%Y%m%d_%H%M%S).$2"
                    if [ "$4" = "true" ]; then
                        geom="$(slurp 2>/dev/null)" || exit 0
                        [ -n "$geom" ] || exit 0
                        grim -g "$geom" - | swappy -f - -o "$f"
                    elif [ "$3" = "region" ]; then
                        geom="$(slurp 2>/dev/null)" || exit 0
                        [ -n "$geom" ] || exit 0
                        if [ "$6" = "true" ]; then
                            grim -g "$geom" - | wl-copy --type image/png
                        else
                            grim -g "$geom" "$f" && wl-copy < "$f"
                        fi
                    elif [ "$3" = "window" ]; then
                        geom="$(hyprctl activewindow -j 2>/dev/null | jq -r '"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' 2>/dev/null)" || exit 0
                        [ -n "$geom" ] && [ "$geom" != "null" ] || exit 0
                        if [ "$6" = "true" ]; then
                            grim -g "$geom" - | wl-copy --type image/png
                        else
                            grim -g "$geom" "$f" && wl-copy < "$f"
                        fi
                    else
                        if [ "$6" = "true" ]; then
                            grim - | wl-copy --type image/png
                        else
                            grim "$f" && wl-copy < "$f"
                        fi
                    fi
                ]],
                "_",
                dest_dir,
                shot_format,
                mode,
                if annotate then "true" else "false",
                tostring(delay),
                if copy then "true" else "false",
            })
            Zenith.action("popup:close")
        end

        table.insert(quick_actions, Overlay.button("quick_shot_region", "󰒅", "Região", function() shot_cmd("region", false) end, { grow = true }))
        table.insert(quick_actions, Overlay.button("quick_shot_screen", "󰍹", "Tela", function() shot_cmd("screen", false) end, { grow = true }))
        table.insert(quick_actions, Overlay.button("quick_shot_window", "󰖲", "Janela", function() shot_cmd("window", false) end, { grow = true }))
        table.insert(quick_actions, Overlay.button("quick_shot_annotate", "󰏤", "Anotar", function() shot_cmd("region", true) end, { grow = true }))

    elseif active_group == "video" then
        if is_recording then
            table.insert(quick_actions, Overlay.button("quick_rec_stop", "󰓛", "Finalizar Gravação", if is_preview then nil else "record:toggle", { danger = true, accent = true, grow = true }))
            table.insert(quick_actions, Overlay.button("quick_rec_pause", if is_paused then "󰐊" else "󰏤", if is_paused then "Retomar" else "Pausar", if is_preview then nil else function()
                local cur_p = Store.get("ephemeral:recording.paused", false) == true
                Store.set("ephemeral:recording.paused", not cur_p)
                Zenith.spawn("pkill", { if cur_p then "-CONT" else "-STOP", "wf-recorder" })
            end, { grow = true }))
        else
            table.insert(quick_actions, Overlay.button("quick_rec_full", "󰕧", "Gravar Tela", if is_preview then nil else "record:toggle", { grow = true }))
            table.insert(quick_actions, Overlay.button("quick_rec_region", "󰒅", "Gravar Região", if is_preview then nil else function()
                local dest_dir = tostring(Store.get("overlays.utility.records_dir", "$HOME/Videos/ScreenRecords"))
                Zenith.spawn("bash", {
                    "-c",
                    [[
                        d="${1/#\$HOME/$HOME}"; d="${d/#\~/$HOME}"
                        mkdir -p "$d" || exit 1
                        geom="$(slurp 2>/dev/null)" || exit 0
                        [ -n "$geom" ] || exit 0
                        f="$d/record-$(date +%s).$2"
                        fps="${3:-0}"
                        mic="${4:-false}"
                        args=(-g "$geom" -f "$f")
                        if [ "$fps" -gt 0 ] 2>/dev/null; then
                            args+=(-r "$fps")
                        fi
                        if [ "$mic" = "true" ]; then
                            args+=(-a)
                        fi
                        wf-recorder "${args[@]}"
                    ]],
                    "_",
                    dest_dir,
                    rec_container,
                    tostring(rec_fps),
                    if rec_mic then "true" else "false",
                })
                Store.set("ephemeral:recording.active", true)
                Zenith.action("popup:close")
            end, { grow = true }))
            table.insert(quick_actions, Overlay.button("quick_rec_gif", "󰕲", "Gravar GIF", if is_preview then nil else function()
                local dest_dir = tostring(Store.get("overlays.utility.records_dir", "$HOME/Videos/ScreenRecords"))
                Zenith.spawn("bash", {
                    "-c",
                    [[
                        d="${1/#\$HOME/$HOME}"; d="${d/#\~/$HOME}"
                        mkdir -p "$d" || exit 1
                        geom="$(slurp 2>/dev/null)" || exit 0
                        [ -n "$geom" ] || exit 0
                        f="$d/record-$(date +%s).gif"
                        wf-recorder -g "$geom" -c gif -f "$f"
                    ]],
                    "_",
                    dest_dir,
                })
                Store.set("ephemeral:recording.active", true)
                Zenith.action("popup:close")
            end, { grow = true }))
        end

    elseif active_group == "tools" then
        table.insert(quick_actions, Overlay.button("quick_tool_color", "󰈊", "Seletor de Cor", if is_preview then nil else function()
            run_color_picker(color_format)
        end, { grow = true }))

        table.insert(quick_actions, Overlay.button("quick_tool_ocr", "󰽉", "Snip OCR", if is_preview then nil else function()
            run_ocr_snip(ocr_lang)
        end, { grow = true }))

        table.insert(quick_actions, Overlay.button("quick_tool_lens", "󰄀", "Visual Lens", if is_preview then nil else function()
            run_lens_search(lens_provider, anonymize_mode)
        end, { grow = true }))

        table.insert(quick_actions, Overlay.button("quick_tool_draw", "󰏤", "Anotar Tela", "popup:toggle:ScreenDraw", { grow = true }))

    elseif active_group == "display" then
        table.insert(quick_actions, Overlay.button("quick_display_move", "󰁔", "Mover Janela", if is_preview then nil else function()
            -- Zenith.dispatch traduz para hl.dsp.window.move({ monitor = "+1" }) (Hyprland 0.57)
            pcall(Zenith.dispatch, "movewindow", "mon:+1")
        end, { grow = true }))
    end

    local quick_actions_bar = Zenith.Box({
        id = "utility_quick_actions_bar",
        direction = "row",
        align_items = "center",
        gap = 8,
        width = "100%",
        children = quick_actions,
    })

    -- 4. Cartões de Conteúdo Detalhado por Categoria
    local card_content: any = nil

    if active_group == "camera" then
        -- Cartão de Galeria de Capturas (UtilityGalleryCard)
        local sample_captures: { CaptureEntry } = if is_preview then {
            { id = "c1", filename = "screenshot_20261113_152010.png", path = "/tmp/shot1.png", time_label = "Há 5 min", size_label = "1.2 MB" },
            { id = "c2", filename = "screenshot_20261113_141005.png", path = "/tmp/shot2.png", time_label = "Há 1 hora", size_label = "850 KB" },
            { id = "c3", filename = "screenshot_20261113_120000.png", path = "/tmp/shot3.png", time_label = "Hoje 12:00", size_label = "2.1 MB" },
        } else (Store.get("ephemeral:utility.recent_captures", {}) or {})

        local options_row = Zenith.Box({
            id = "utility_camera_options_row",
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Zenith.Text({ text = "Formato:", font_size = Theme.font.caption, color = Theme.text_muted }),
                        Zenith.Box({
                            direction = "row",
                            gap = 4,
                            children = {
                                Zenith.Box({
                                    id = "utility_fmt_png",
                                    padding = { horizontal = 6, vertical = 2 },
                                    background = if shot_format == "png" then Theme.primary_container else Theme.surface_variant,
                                    gradient = if shot_format == "png" then Theme.gradient("soft") else nil,
                                    border_width = 1,
                                    border_color = if shot_format == "png" then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                                    hover_border_color = if shot_format == "png" then nil else Theme.alpha(Theme.outline, 0.42),
                                    border_radius = Theme.radius.xs,
                                    cursor = "pointer",
                                    on_click = function() Store.set("overlays.utility.format", "png") end,
                                    children = { Zenith.Text({ text = "PNG", font_size = Theme.font.caption, color = if shot_format == "png" then Theme.primary else Theme.text_muted }) },
                                }),
                                Zenith.Box({
                                    id = "utility_fmt_jpg",
                                    padding = { horizontal = 6, vertical = 2 },
                                    background = if shot_format == "jpg" then Theme.primary_container else Theme.surface_variant,
                                    gradient = if shot_format == "jpg" then Theme.gradient("soft") else nil,
                                    border_width = 1,
                                    border_color = if shot_format == "jpg" then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                                    hover_border_color = if shot_format == "jpg" then nil else Theme.alpha(Theme.outline, 0.42),
                                    border_radius = Theme.radius.xs,
                                    cursor = "pointer",
                                    on_click = function() Store.set("overlays.utility.format", "jpg") end,
                                    children = { Zenith.Text({ text = "JPG", font_size = Theme.font.caption, color = if shot_format == "jpg" then Theme.primary else Theme.text_muted }) },
                                }),
                                Zenith.Box({
                                    id = "utility_fmt_webp",
                                    padding = { horizontal = 6, vertical = 2 },
                                    background = if shot_format == "webp" then Theme.primary_container else Theme.surface_variant,
                                    gradient = if shot_format == "webp" then Theme.gradient("soft") else nil,
                                    border_width = 1,
                                    border_color = if shot_format == "webp" then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                                    hover_border_color = if shot_format == "webp" then nil else Theme.alpha(Theme.outline, 0.42),
                                    border_radius = Theme.radius.xs,
                                    cursor = "pointer",
                                    on_click = function() Store.set("overlays.utility.format", "webp") end,
                                    children = { Zenith.Text({ text = "WEBP", font_size = Theme.font.caption, color = if shot_format == "webp" then Theme.primary else Theme.text_muted }) },
                                }),
                            },
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Zenith.Text({ text = "Delay:", font_size = Theme.font.caption, color = Theme.text_muted }),
                        Zenith.Box({
                            id = "utility_delay_btn",
                            padding = { horizontal = 6, vertical = 2 },
                            background = if shot_delay > 0 then Theme.primary_container else Theme.surface_variant,
                            gradient = if shot_delay > 0 then Theme.gradient("soft") else nil,
                            border_width = 1,
                            border_color = if shot_delay > 0 then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                            hover_border_color = Theme.alpha(Theme.outline, 0.42),
                            border_radius = Theme.radius.xs,
                            cursor = "pointer",
                            on_click = function()
                                local next_d = if shot_delay == 0 then 3 elseif shot_delay == 3 then 5 else 0
                                Store.set("overlays.utility.delay_s", next_d)
                            end,
                            children = {
                                Zenith.Text({
                                    text = if shot_delay > 0 then tostring(shot_delay) .. "s" else "0s (Instantâneo)",
                                    font_size = Theme.font.caption,
                                    color = if shot_delay > 0 then Theme.warning else Theme.text,
                                }),
                            },
                        }),
                    },
                }),
                Zenith.Box({
                    id = "utility_copy_only_btn",
                    padding = { horizontal = 6, vertical = 2 },
                    background = if copy_only then Theme.primary_container else Theme.surface_variant,
                    gradient = if copy_only then Theme.gradient("soft") else nil,
                    border_width = 1,
                    border_color = if copy_only then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
                    hover_border_color = Theme.alpha(Theme.outline, 0.42),
                    border_radius = Theme.radius.xs,
                    cursor = "pointer",
                    on_click = function()
                        Store.set("overlays.utility.copy_only", not copy_only)
                    end,
                    children = {
                        Zenith.Text({
                            text = if copy_only then "Apenas Copiar" else "Salvar + Copiar",
                            font_size = Theme.font.caption,
                            color = if copy_only then Theme.primary else Theme.text_muted,
                        }),
                    },
                }),
            },
        })

        local pending_del = tostring(Store.get("ephemeral:utility.del_confirm", ""))
        local armed_del_at = tonumber(Store.get("ephemeral:utility.del_confirm_at", 0)) or 0
        local del_timeout_s = 5

        local capture_items: { any } = {}
        for _, item in ipairs(sample_captures) do
            local item_id = "capture_" .. item.id
            local is_del_armed = (pending_del == item.id) and (os.time() - armed_del_at <= del_timeout_s)

            table.insert(capture_items, Overlay.item(item_id, {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 8,
                            flex_grow = 1,
                            children = {
                                Zenith.Text({ text = "󰄀", font_size = Theme.font.title, color = Theme.primary }),
                                Zenith.Box({
                                    direction = "column",
                                    gap = 2,
                                    flex_grow = 1,
                                    children = {
                                        Zenith.Text({ text = item.filename, font_size = Theme.font.label, font_weight = "bold", color = Theme.text, truncate = true }),
                                        Zenith.Text({ text = item.time_label .. " • " .. item.size_label, font_size = Theme.font.caption, color = Theme.text_muted }),
                                    },
                                }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Overlay.icon_button(item_id .. "_copy", "󰅌", function()
                                    if not is_preview then
                                        Zenith.spawn("bash", { "-c", 'wl-copy < "$1"', "_", item.path })
                                    end
                                end, "Copiar"),
                                Overlay.icon_button(item_id .. "_edit", "󰏤", function()
                                    if not is_preview then
                                        Zenith.spawn("swappy", { "-f", item.path })
                                    end
                                end, "Anotar"),
                                Overlay.icon_button(item_id .. "_open", "󰉋", function()
                                    if not is_preview then
                                        Zenith.spawn("xdg-open", { item.path })
                                    end
                                end, "Abrir"),
                                Overlay.icon_button(item_id .. "_del", if is_del_armed then "󰀦" else "󰆴", function()
                                    if is_del_armed then
                                        if not is_preview then
                                            Zenith.spawn("rm", { "-f", item.path })
                                            Store.set("ephemeral:utility.del_confirm", "")
                                            Store.set("ephemeral:utility.captures_ts", 0)
                                            refresh_recent_captures()
                                        end
                                    else
                                        Store.set("ephemeral:utility.del_confirm", item.id)
                                        Store.set("ephemeral:utility.del_confirm_at", os.time())
                                    end
                                end, if is_del_armed then "Confirmar exclusão (clique novamente)" else "Excluir"),
                            },
                        }),
                    },
                }),
            }))
        end

        local gallery_body = if #capture_items > 0
            then Overlay.list("utility_gallery_scroll", capture_items)
            else Overlay.empty("󰄀", "Nenhuma captura recente encontrada")

        card_content = Zenith.Box({
            id = "utility_gallery_card",
            direction = "column",
            gap = 8,
            width = "100%",
            height = 240,
            padding = { horizontal = 12, vertical = 8 },
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.lg,
            children = {
                options_row,
                gallery_body,
            },
        })

    elseif active_group == "video" then
        -- Cartão de Gravação de Vídeo (UtilityVideoCard)
        local status_banner = Zenith.Box({
            id = "utility_video_status_banner",
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = 36,
            padding = { horizontal = 12, vertical = 6 },
            background = if is_recording then Theme.alpha(Theme.error, 0.15) else Theme.surface_variant,
            border_width = 1,
            border_color = if is_recording then Theme.error else Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    children = {
                        Zenith.Text({
                            text = if is_recording then "󰑊" else "󰕧",
                            font_size = Theme.font.title,
                            color = if is_recording then Theme.error else Theme.primary,
                        }),
                        Zenith.Text({
                            text = if is_recording then "GRAVAÇÃO ATIVA • " .. rec_duration else "Pronto para gravar vídeo",
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = if is_recording then Theme.error else Theme.text,
                        }),
                    },
                }),
                Zenith.Text({
                    text = "wf-recorder",
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = Theme.text_muted,
                }),
            },
        })

        local video_settings = Zenith.Box({
            id = "utility_video_settings_row",
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Zenith.Box({
                    id = "utility_video_mic_toggle",
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    padding = { horizontal = 8, vertical = 4 },
                    background = if rec_mic then Theme.primary_container else Theme.surface_variant,
                    border_width = 1,
                    border_color = if rec_mic then Theme.primary else Theme.hairline,
                    hover_border_color = if rec_mic then nil else Theme.alpha(Theme.outline, 0.42),
                    border_radius = Theme.radius.md,
                    cursor = "pointer",
                    on_click = function()
                        Store.set("ephemeral:recording.mic", not rec_mic)
                    end,
                    children = {
                        Zenith.Text({ text = if rec_mic then "󰍬" else "󰍭", font_size = Theme.font.label, color = if rec_mic then Theme.primary else Theme.text_muted }),
                        Zenith.Text({ text = if rec_mic then "Microfone Ativo" else "Microfone Mudo", font_size = Theme.font.caption, color = if rec_mic then Theme.primary else Theme.text }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    children = {
                        Zenith.Text({ text = "FPS:", font_size = Theme.font.caption, color = Theme.text_muted }),
                        Zenith.Box({
                            id = "utility_video_fps_btn",
                            padding = { horizontal = 8, vertical = 4 },
                            background = Theme.surface_variant,
                            border_radius = Theme.radius.xs,
                            cursor = "pointer",
                            on_click = function()
                                local next_fps = if rec_fps == 0 then 30 elseif rec_fps == 30 then 60 else 0
                                Store.set("bar.recorder.fps", next_fps)
                            end,
                            children = { Zenith.Text({ text = if rec_fps <= 0 then "Padrão" else (tostring(rec_fps) .. " FPS"), font_size = Theme.font.caption, color = Theme.text }) },
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    children = {
                        Zenith.Text({ text = "Formato:", font_size = Theme.font.caption, color = Theme.text_muted }),
                        Zenith.Box({
                            id = "utility_video_fmt_btn",
                            padding = { horizontal = 8, vertical = 4 },
                            background = Theme.surface_variant,
                            border_radius = Theme.radius.xs,
                            cursor = "pointer",
                            on_click = function()
                                local next_c = if rec_container == "mp4" then "mkv" elseif rec_container == "mkv" then "webm" else "mp4"
                                Store.set("overlays.utility.video_container", next_c)
                            end,
                            children = { Zenith.Text({ text = string.upper(rec_container), font_size = Theme.font.caption, color = Theme.text }) },
                        }),
                    },
                }),
            },
        })

        local records_dir = tostring(Store.get("overlays.utility.records_dir", "$HOME/Videos/ScreenRecords"))
        local dest_info = Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 6,
            width = "100%",
            children = {
                Zenith.Text({ text = "󰉋", font_size = Theme.font.caption, color = Theme.text_muted }),
                Zenith.Text({ text = "Destino: " .. records_dir, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
            },
        })

        card_content = Zenith.Box({
            id = "utility_video_card",
            direction = "column",
            gap = 12,
            width = "100%",
            height = 240,
            padding = { horizontal = 12, vertical = 10 },
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.lg,
            children = {
                status_banner,
                video_settings,
                dest_info,
            },
        })

    elseif active_group == "tools" then
        -- Cartão de Ferramentas & Cores (UtilityToolsCard)
        local color_section = Zenith.Box({
            id = "utility_tools_color_section",
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    children = {
                        Zenith.Box({
                            id = "utility_color_swatch_box",
                            width = 24,
                            height = 24,
                            background = if last_color ~= "" then Theme.primary else Theme.surface_variant,
                            border_width = 1,
                            border_color = Theme.hairline,
                            border_radius = Theme.radius.full,
                        }),
                        Zenith.Text({
                            id = "utility_color_hex_label",
                            text = if last_color ~= "" then last_color else "Nenhuma cor capturada",
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    children = {
                        Zenith.Box({
                            id = "utility_color_fmt_btn",
                            padding = { horizontal = 8, vertical = 4 },
                            background = Theme.surface_variant,
                            border_radius = Theme.radius.xs,
                            cursor = "pointer",
                            on_click = function()
                                local next_f = if color_format == "hex" then "rgb" elseif color_format == "rgb" then "hsl" else "hex"
                                Store.set("overlays.utility.color_format", next_f)
                            end,
                            children = { Zenith.Text({ text = string.upper(color_format), font_size = Theme.font.caption, color = Theme.text }) },
                        }),
                        Overlay.button("btn_pick_color", "󰈊", "Capturar Cor", if is_preview then nil else function()
                            run_color_picker(color_format)
                        end),
                    },
                }),
            },
        })

        local productivity_section = Zenith.Box({
            id = "utility_tools_productivity_section",
            direction = "column",
            gap = 8,
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            children = {
                                Zenith.Text({ text = "󰽉", font_size = Theme.font.title, color = Theme.primary }),
                                Zenith.Text({ text = "OCR Snip (Tesseract)", font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Zenith.Box({
                                    id = "utility_ocr_lang_btn",
                                    padding = { horizontal = 8, vertical = 4 },
                                    background = Theme.surface_variant,
                                    border_radius = Theme.radius.xs,
                                    cursor = "pointer",
                                    on_click = function()
                                        local next_l = if ocr_lang == "eng+por" then "por" elseif ocr_lang == "por" then "eng" elseif ocr_lang == "eng" then "spa" else "eng+por"
                                        Store.set("overlays.utility.ocr_lang", next_l)
                                    end,
                                    children = { Zenith.Text({ text = string.upper(ocr_lang), font_size = Theme.font.caption, color = Theme.text }) },
                                }),
                                Overlay.button("btn_run_ocr", "󰒅", "Executar", if is_preview then nil else function()
                                    run_ocr_snip(ocr_lang)
                                end),
                            },
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            children = {
                                Zenith.Text({ text = "󰄀", font_size = Theme.font.title, color = Theme.primary }),
                                Zenith.Text({ text = "Busca Visual (Lens)", font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Zenith.Box({
                                    id = "utility_lens_prov_btn",
                                    padding = { horizontal = 8, vertical = 4 },
                                    background = Theme.surface_variant,
                                    border_radius = Theme.radius.xs,
                                    cursor = "pointer",
                                    on_click = function()
                                        local next_p = if lens_provider == "google" then "bing" elseif lens_provider == "bing" then "yandex" else "google"
                                        Store.set("overlays.utility.lens_provider", next_p)
                                    end,
                                    children = { Zenith.Text({ text = string.upper(lens_provider), font_size = Theme.font.caption, color = Theme.text }) },
                                }),
                                Overlay.button("btn_run_lens", "󰒅", "Buscar", if is_preview then nil else function()
                                    run_lens_search(lens_provider, anonymize_mode)
                                end),
                            },
                        }),
                    },
                }),
            },
        })

        local toggles_row = Zenith.Box({
            id = "utility_tools_toggles_row",
            direction = "row",
            align_items = "center",
            gap = 8,
            width = "100%",
            children = {
                Zenith.Box({
                    id = "utility_presentation_toggle",
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    flex_grow = 1,
                    padding = { horizontal = 8, vertical = 4 },
                    background = if presentation_mode then Theme.primary_container else Theme.surface_variant,
                    border_width = 1,
                    border_color = if presentation_mode then Theme.primary else Theme.hairline,
                    hover_border_color = if presentation_mode then nil else Theme.alpha(Theme.outline, 0.42),
                    border_radius = Theme.radius.md,
                    cursor = "pointer",
                    on_click = function()
                        set_presentation_mode(not presentation_mode)
                    end,
                    children = {
                        Zenith.Text({ text = "󰐎", font_size = Theme.font.label, color = if presentation_mode then Theme.primary else Theme.text_muted }),
                        Zenith.Text({ text = "Modo Apresentação", font_size = Theme.font.caption, color = if presentation_mode then Theme.primary else Theme.text }),
                    },
                }),
                Zenith.Box({
                    id = "utility_anonymize_toggle",
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    flex_grow = 1,
                    padding = { horizontal = 8, vertical = 4 },
                    background = if anonymize_mode then Theme.primary_container else Theme.surface_variant,
                    border_width = 1,
                    border_color = if anonymize_mode then Theme.primary else Theme.hairline,
                    hover_border_color = if anonymize_mode then nil else Theme.alpha(Theme.outline, 0.42),
                    border_radius = Theme.radius.md,
                    cursor = "pointer",
                    on_click = function()
                        Store.set("ephemeral:utility.anonymize", not anonymize_mode)
                    end,
                    children = {
                        Zenith.Text({ text = "󰒅", font_size = Theme.font.label, color = if anonymize_mode then Theme.primary else Theme.text_muted }),
                        Zenith.Text({ text = "Anonimizar Captura", font_size = Theme.font.caption, color = if anonymize_mode then Theme.primary else Theme.text }),
                    },
                }),
            },
        })

        card_content = Zenith.Box({
            id = "utility_tools_card",
            direction = "column",
            gap = 12,
            width = "100%",
            height = 240,
            padding = { horizontal = 12, vertical = 10 },
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.lg,
            children = {
                color_section,
                productivity_section,
                toggles_row,
            },
        })

    elseif active_group == "display" then
        -- Cartão de Monitores & Projeção (UtilityDisplayCard)
        local outputs = if is_preview then {
            { name = "eDP-1", width = 1920, height = 1080, refresh_rate = 60, focused = true },
            { name = "HDMI-A-1", width = 1920, height = 1080, refresh_rate = 60, focused = false },
        } else (Common.service("Outputs") or {})

        local monitor_boxes: { any } = {}
        for _, mon in ipairs(outputs) do
            local is_internal = string.find(string.lower(mon.name), "edp") ~= nil or string.find(string.lower(mon.name), "lvds") ~= nil
            local icon = if is_internal then "󰌢" else "󰍹"

            table.insert(monitor_boxes, Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                padding = { horizontal = 10, vertical = 6 },
                background = if mon.focused then Theme.primary_container else Theme.surface_variant,
                border_width = 1,
                border_color = if mon.focused then Theme.primary else Theme.hairline,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 8,
                        children = {
                            Zenith.Text({ text = icon, font_size = Theme.font.title, color = if mon.focused then Theme.primary else Theme.text_muted }),
                            Zenith.Box({
                                direction = "column",
                                gap = 2,
                                children = {
                                    Zenith.Text({ text = mon.name, font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                                    Zenith.Text({
                                        text = string.format("%dx%d @ %dHz", mon.width, mon.height, mon.refresh_rate),
                                        font_size = Theme.font.caption,
                                        color = Theme.text_muted,
                                    }),
                                },
                            }),
                        },
                    }),
                    if mon.focused then Zenith.Box({
                        padding = { horizontal = 6, vertical = 2 },
                        background = Theme.primary,
                        border_radius = Theme.radius.xs,
                        children = { Zenith.Text({ text = "FOCADO", font_size = Theme.font.caption, font_weight = "bold", color = Theme.on_primary }) },
                    }) else nil,
                },
            }))
        end

        local display_list = if #monitor_boxes > 0
            then Zenith.Box({ direction = "column", gap = 6, width = "100%", children = monitor_boxes })
            else Overlay.empty("󰍹", "Nenhum monitor detectado")

        card_content = Zenith.Box({
            id = "utility_display_card",
            direction = "column",
            gap = 10,
            width = "100%",
            height = 240,
            padding = { horizontal = 12, vertical = 10 },
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.lg,
            children = {
                Zenith.Text({ text = "Monitores Conectados:", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
                display_list,
            },
        })
    end

    -- 5. Rodapé Informativo com Dicas de Atalho
    local footer_box = Zenith.Box({
        id = "utility_footer_box",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        padding = { horizontal = 4, vertical = 2 },
        children = {
            Zenith.Text({
                text = "Esc fecha • 1-4 troca aba",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
            Zenith.Text({
                text = "Super+Print: Captura rápida",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
        },
    })

    local body: { any } = {
        header_box,
        nav_bar,
        quick_actions_bar,
        card_content,
        footer_box,
    }

    return Overlay.window({
        side = "center",
        width = 500,
        height = 420,
        keyboard = "on_demand",
        overlay_name = "Utility",
    }, body)
end

Overlay.register("Utility", UtilityOverlay)
return UtilityOverlay()
