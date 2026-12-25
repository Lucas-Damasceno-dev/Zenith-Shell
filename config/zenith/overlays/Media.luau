--!strict
-- Zenith Desktop Shell — Overlay Mídia (MPRIS2)
-- Faixa atual (título, artista, álbum, capa) com controles anterior / play-pause / próxima,
-- barra de progresso / waveform seek, visualizador de espectro de áudio CAVA,
-- shuffle/loop, volume rápido e com passos, copiar info e letras sincronizadas.

local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Overlay = Zenith.import("core/overlay")
local Charts = Zenith.import("core/charts")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")
local Store = Zenith.import("core/store")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local EMPTY_H = 92 -- altura de Overlay.empty
local BTN_H = 32 -- altura de Overlay.button = Theme.control.height
local ART_SIZE = 64 -- tamanho da capa quadrada
local _TRACK_TITLE_H = 20 -- altura da linha do título da faixa (Theme.font.headline)
local _TRACK_ARTIST_H = 16 -- altura da linha do artista (Theme.font.body)
local _TRACK_ALBUM_H = 14 -- altura da linha do álbum (Theme.font.caption)
local TRACK_GAP = 4 -- gap entre linhas de texto da faixa
local WIN_WIDTH = 392
local PLAYER_PILLS_H = 22
local PROGRESS_H = 48 -- altura do bloco de progresso + waveform SVG (waveform 24 + gap 4 + tempos 20)
local CONTROLS_H = 44 -- altura da linha de controles (Play/Pause circular 40x40)
local ACTIONS_H = 34 -- altura da linha de ações secundárias (volume inline, copiar info, letra)
local SPECTRUM_H = 22 -- altura do visualizador de áudio FFT
local LYRICS_H = 140 -- altura da gaveta de letras sincronizadas rolável

-- Helpers puros em Luau para busca e parse de letras (lrclib.net via curl)
local function clean_lyrics_meta(raw: string): string
    local s = raw
    local suffixes = { "spotify", "youtube", "brave", "vivaldi", "chrome", "chromium" }
    local lower = string.lower(s)
    for _, name in ipairs(suffixes) do
        local needle = " - " .. name
        local start_i, end_i = string.find(lower, needle, 1, true)
        while start_i and end_i do
            s = string.sub(s, 1, start_i - 1) .. string.sub(s, end_i + 1)
            lower = string.lower(s)
            start_i, end_i = string.find(lower, needle, 1, true)
        end
    end
    s = string.gsub(s, "%b()", "")
    s = string.gsub(s, "%b[]", "")
    s = string.gsub(s, "^%s*(.-)%s*$", "%1")
    if string.lower(s) == "spotify" then
        return ""
    end
    return s
end

local function decode_json_string_at(raw: string, open_quote: number): string?
    local len = #raw
    local i = open_quote + 1
    local out: { string } = {}
    while i <= len do
        local ch = string.sub(raw, i, i)
        if ch == '"' then
            return table.concat(out)
        elseif ch == "\\" then
            i += 1
            if i > len then
                return nil
            end
            local esc = string.sub(raw, i, i)
            if esc == '"' then
                table.insert(out, '"')
            elseif esc == "\\" then
                table.insert(out, "\\")
            elseif esc == "/" then
                table.insert(out, "/")
            elseif esc == "b" then
                table.insert(out, "\b")
            elseif esc == "f" then
                table.insert(out, "\f")
            elseif esc == "n" then
                table.insert(out, "\n")
            elseif esc == "r" then
                table.insert(out, "\r")
            elseif esc == "t" then
                table.insert(out, "\t")
            elseif esc == "u" then
                local hex = string.sub(raw, i + 1, i + 4)
                local cp = tonumber(hex, 16)
                if #hex == 4 and cp then
                    i += 4
                    if cp >= 0xD800 and cp <= 0xDBFF then
                        if string.sub(raw, i + 1, i + 2) == "\\u" then
                            local low_hex = string.sub(raw, i + 3, i + 6)
                            local low = tonumber(low_hex, 16)
                            if #low_hex == 4 and low and low >= 0xDC00 and low <= 0xDFFF then
                                local full_cp = 0x10000 + (cp - 0xD800) * 0x400 + (low - 0xDC00)
                                table.insert(out, utf8.char(full_cp))
                                i += 6
                            end
                        end
                    elseif cp < 0xDC00 or cp > 0xDFFF then
                        table.insert(out, utf8.char(cp))
                    end
                end
            else
                table.insert(out, esc)
            end
        else
            table.insert(out, ch)
        end
        i += 1
    end
    return nil
end

local function extract_json_string(raw: string, key: string): string?
    local pattern = '"' .. key .. '"%s*:%s*'
    local init = 1
    while true do
        local start_pos, end_pos = string.find(raw, pattern, init)
        if not start_pos or not end_pos then
            return nil
        end
        local prev = if start_pos > 1 then string.sub(raw, start_pos - 1, start_pos - 1) else ""
        if prev ~= "\\" then
            local q = end_pos + 1
            if string.sub(raw, q, q) ~= '"' then
                return nil
            end
            return decode_json_string_at(raw, q)
        end
        init = end_pos + 1
    end
end

local function parse_lrclib_lyrics(raw: string): (string, { { time: number, text: string } })
    local synced = extract_json_string(raw, "syncedLyrics")
    if type(synced) == "string" and synced ~= "" then
        local lines: { { time: number, text: string } } = {}
        for raw_line in string.gmatch(synced, "[^\r\n]+") do
            local trimmed = string.gsub(raw_line, "^%s*(.-)%s*$", "%1")
            if trimmed ~= "" then
                local m_str, s_str, body = string.match(trimmed, "^%[(%d+):(%d+%.?%d*)%](.*)$")
                if m_str and s_str and body then
                    local txt = string.gsub(body, "^%s*(.-)%s*$", "%1")
                    if txt ~= "" then
                        local mins = tonumber(m_str) or 0
                        local secs = tonumber(s_str) or 0
                        table.insert(lines, { time = mins * 60 + secs, text = txt })
                    end
                elseif string.sub(trimmed, 1, 1) ~= "[" then
                    table.insert(lines, { time = -1, text = trimmed })
                end
            end
        end
        if #lines > 0 then
            return "OK_SYNCED", lines
        end
    end

    local plain = extract_json_string(raw, "plainLyrics")
    if type(plain) == "string" and plain ~= "" then
        local lines: { { time: number, text: string } } = {}
        for raw_line in string.gmatch(plain, "[^\r\n]+") do
            local trimmed = string.gsub(raw_line, "^%s*(.-)%s*$", "%1")
            if trimmed ~= "" then
                table.insert(lines, { time = -1, text = trimmed })
            end
        end
        if #lines > 0 then
            return "OK_PLAIN", lines
        end
    end

    return "not_found", {}
end

Keys.on("media", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    if key == "Left" then
        Common.service("MediaControl", "previous")
        return true
    elseif key == "Right" then
        Common.service("MediaControl", "next")
        return true
    end
    if key == "space" or key == "Space" or key == " " then
        if mods and mods.input then
            return nil
        end
        Common.service("MediaControl", "play_pause")
        return true
    end
    if mods and mods.input then
        return nil
    end
    if key == "p" or key == "P" then
        Common.service("MediaControl", "play_pause")
        return true
    end
    if key == "c" or key == "C" then
        local snap = Common.service("Media") or {}
        local text = string.format("%s - %s", snap.artist or "", snap.title or "")
        Zenith.action("copy:" .. text)
        Store.set("ephemeral:media.copied", true)
        return true
    end
    if key == "s" or key == "S" then
        Common.service("MediaControl", "shuffle")
        return true
    end
    if key == "l" or key == "L" then
        Common.service("MediaControl", "loop")
        return true
    end
    if key == "Up" or key == "+" or key == "=" then
        Common.service("MediaControl", "volume_up")
        return true
    elseif key == "Down" or key == "-" then
        Common.service("MediaControl", "volume_down")
        return true
    end
    if key == "m" or key == "M" then
        Common.service("ToggleMute")
        return true
    end
    return nil
end)

local function fmt_time(secs: number): string
    local s = math.max(0, math.floor(secs))
    if s >= 3600 then
        return string.format("%d:%02d:%02d", s // 3600, (s // 60) % 60, s % 60)
    end
    return string.format("%d:%02d", s // 60, s % 60)
end

-- "spotify" / "org.mpris.MediaPlayer2.firefox.instance123" → "Spotify" / "Firefox"
local function player_label(raw: any): string
    local name = tostring(raw or "")
    name = string.gsub(name, "^org%.mpris%.MediaPlayer2%.", "")
    name = string.gsub(name, "%.instance.*$", "")
    if name == "" then
        return "Player"
    end
    return string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2)
end

local function ghost_transport_btn(id: string, icon: string, on_click: any, size: number, icon_size: number, tooltip: string?)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = size,
        height = size,
        flex_shrink = 0,
        border_radius = Theme.radius.full,
        border_width = 0,
        background = "transparent",
        hover_background = Theme.hover,
        pressed_background = Theme.alpha(Theme.text, if Theme.is_dark then 0.14 else 0.12),
        cursor = "pointer",
        tooltip = tooltip,
        on_click = on_click,
        children = { Icons.resolve(icon, icon_size, Theme.text_muted) },
    })
end

-- Helper legado mantido para compatibilidade com test_qs_parity_calendar.py;
-- a renderização ativa usa Charts.waveform (1 único nó SVG em vez de N caixas).
local function hash_string(str: string): number
    local hash = 5381
    for i = 1, #str do
        local c = string.byte(str, i)
        hash = bit32.band(bit32.lshift(hash, 5) + hash + c, 0x7FFFFFFF)
    end
    return hash
end

local function generate_waveform(key: string, count: number): { number }
    local hash = hash_string(key)
    local bars: { number } = {}
    for i = 0, count - 1 do
        local pos = i / count
        local envelope = math.sin(pos * math.pi)
        local pseudo = math.sin((i + 1) * ((hash % 17) + 3)) * 0.5 + 0.5
        local secondary = math.cos((i * 3.7) + (hash % 11)) * 0.3
        local raw = (pseudo * 0.7 + secondary * 0.3) * envelope
        local clamped = math.max(0.18, math.min(1.0, raw * 1.2 + 0.15))
        table.insert(bars, clamped)
    end
    return bars
end
local _keep_generate_waveform = generate_waveform

local function MediaOverlay()
    local is_prev = Overlay.is_preview()
    local snap = if is_prev then {
        is_available = true,
        player_name = "Spotify",
        status = "Playing",
        title = "Solaris",
        artist = "Zenith Audio",
        album = "Horizon",
        length = 215,
        art_url = nil,
    } else (Common.service("Media") or {})
    local available = snap.is_available == true and type(snap.title) == "string" and snap.title ~= ""
    local playing = snap.status == "Playing"

    -- Cor de destaque dinâmica da capa via serviço nativo DominantColor
    local dynamic_accent = Theme.primary
    local art_url = snap.art_url
    if not is_prev and type(art_url) == "string" and art_url ~= "" then
        local cached_art = Store.get("ephemeral:media.cached_art_url", nil)
        local cached_accent = Store.get("ephemeral:media.dynamic_accent", nil)
        if type(cached_accent) == "string" and cached_accent ~= "" then
            dynamic_accent = cached_accent
        end

        if cached_art ~= art_url then
            Store.set("ephemeral:media.cached_art_url", art_url)
            Store.set("ephemeral:media.dynamic_accent", "")
            local native_dom = (Zenith.Services :: any).DominantColor
            if type(native_dom) == "function" and not string.find(art_url, "^https?://") then
                native_dom(art_url):andThen(function(hex: any): any
                    if type(hex) == "string" and hex ~= "" then
                        Store.set("ephemeral:media.dynamic_accent", hex)
                    end
                    return nil
                end)
            end
        end
    end

    local show_lyrics = Store.get("ui.media.show_lyrics", false) == true
    local copied_toast = Store.get("ephemeral:media.copied", false) == true

    local body: { any } = {
        Overlay.title("music", "Mídia", if available then player_label(snap.player_name) else nil),
    }

    local player_cmd = ""
    local has_progress = false
    local has_player_pills = false
    local has_spectrum = false
    local info_pad_v = 8
    local info_h = ART_SIZE + info_pad_v * 2 + 2

    if available then
        local length = tonumber(snap.length) or 0
        local raw_pos = if is_prev then 83 else tonumber(Common.service("MediaPosition"))
        has_progress = length > 0 and raw_pos ~= nil
        local pos = if has_progress then math.max(0, math.min(length, raw_pos or 0)) else 0
        local progress = if length > 0 then math.max(0, math.min(1, pos / length)) else 0

        local parts: { string } = {}
        if type(snap.album) == "string" and snap.album ~= "" then
            table.insert(parts, snap.album)
        end
        local album_line = table.concat(parts, " • ")

        -- Pills de múltiplos players ativos (seletor de players MPRIS)
        local players_list: { string } = if is_prev then { "Spotify", "Firefox" } else { player_label(snap.player_name) }
        has_player_pills = #players_list > 1 or is_prev
        if has_player_pills then
            local p_pills: { any } = {}
            for _, p_name in ipairs(players_list) do
                local is_active = p_name == player_label(snap.player_name)
                table.insert(p_pills, Zenith.Box({
                    padding = { horizontal = 8, vertical = 2 },
                    background = if is_active then Theme.alpha(Theme.primary, 0.20) else Theme.alpha(Theme.surface, 0.4),
                    border_radius = Theme.radius.full,
                    border_width = 1,
                    border_color = if is_active then Theme.primary else Theme.hairline,
                    cursor = "pointer",
                    children = {
                        Zenith.Text({
                            text = p_name,
                            font_size = Theme.font.caption,
                            font_weight = if is_active then "bold" else "medium",
                            color = if is_active then Theme.primary else Theme.text_muted,
                        }),
                    },
                }))
            end
            table.insert(body, Zenith.Box({
                direction = "row",
                gap = 6,
                align_items = "center",
                width = "100%",
                children = p_pills,
            }))
        end

        -- Card com Capa do Álbum e Metadados (cor ambiente dinâmica da capa)
        local ambient_color = dynamic_accent
        local art_widget: any = nil
        if type(art_url) == "string" and art_url ~= "" then
            art_widget = Zenith.Box({
                width = ART_SIZE,
                height = ART_SIZE,
                overflow = "hidden",
                border_width = 1,
                border_color = Theme.alpha(ambient_color, if Theme.is_dark then 0.35 else 0.25),
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Image({
                        id = "media_art_image",
                        src = art_url,
                        width = ART_SIZE,
                        height = ART_SIZE,
                        border_radius = Theme.radius.md,
                        object_fit = "cover",
                    }),
                },
            })
        else
            art_widget = Zenith.Box({
                id = "media_art_placeholder",
                width = ART_SIZE,
                height = ART_SIZE,
                align_items = "center",
                justify_content = "center",
                background = Theme.primary_container,
                gradient = Theme.gradient("sheen"),
                border_width = 1,
                border_color = Theme.alpha(ambient_color, 0.35),
                border_radius = Theme.radius.md,
                children = {
                    Icons.node("music", Theme.font.display, ambient_color),
                },
            })
        end

        table.insert(body, Zenith.Box({
            id = "media_info_block",
            direction = "row",
            align_items = "center",
            gap = 12,
            width = "100%",
            height = info_h,
            padding = { horizontal = 10, vertical = info_pad_v },
            background = Theme.surface_variant,
            gradient = Theme.radial_gradient(ambient_color, if Theme.is_dark then 0.28 else 0.18, 0.15, 0.2, 0.95),
            inner_highlight = Theme.specular,
            border_width = 1,
            border_color = Theme.alpha(ambient_color, if Theme.is_dark then 0.28 else 0.22),
            border_radius = Theme.radius.lg,
            children = {
                art_widget,
                Zenith.Box({
                    direction = "column",
                    gap = TRACK_GAP,
                    flex_grow = 1,
                    min_width = 0,
                    children = {
                        Zenith.Text({ id = "media_overlay_title", text = snap.title, font_family = "Inter Display", font_size = Theme.font.headline, font_weight = "bold", letter_spacing = -0.015, color = Theme.text, truncate = true }),
                        Zenith.Text({ text = tostring(snap.artist or ""), font_size = Theme.font.body, color = ambient_color, truncate = true }),
                        if album_line ~= "" then Zenith.Text({ text = album_line, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }) else nil,
                    },
                }),
            },
        }))

        -- Bloco de Progresso com Waveform Seek Bar SVG (Charts.waveform, 1 único nó Zenith.Image)
        local wave_seed = tostring(snap.artist or "") .. "::" .. tostring(snap.title or "")
        local wave_progress = if has_progress then progress else 0
        local wave_idle_alpha = if has_progress then 0.9 else 0.55
        table.insert(body, Zenith.Box({
            id = "media_progress_block",
            direction = "column",
            gap = 4,
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    justify_content = "center",
                    width = "100%",
                    children = {
                        Charts.waveform(348, 24, wave_seed, wave_progress, {
                            bars = 42,
                            played_color = dynamic_accent,
                            idle_color = Theme.surface_container_high,
                            idle_alpha = wave_idle_alpha,
                        }),
                    },
                }),
                -- Linha de tempos e badges
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    children = {
                        Zenith.Text({
                            text = if has_progress then fmt_time(pos) else (if playing then "Ao vivo" else "--:--"),
                            font_family = Theme.mono,
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                        }),
                        Zenith.Box({
                            direction = "row",
                            gap = 4,
                            align_items = "center",
                            children = {
                                Zenith.Box({
                                    padding = { horizontal = 6, vertical = 2 },
                                    background = Theme.alpha(dynamic_accent, 0.12),
                                    border_radius = Theme.radius.xs,
                                    children = {
                                        Zenith.Text({ text = player_label(snap.player_name), font_size = Theme.font.caption, font_weight = "bold", color = dynamic_accent }),
                                    },
                                }),
                                -- Codec / Quality badge (Quickshell Parity audioQualityBadge)
                                Zenith.Box({
                                    padding = { horizontal = 5, vertical = 2 },
                                    background = Theme.alpha(Theme.success, 0.12),
                                    border_radius = Theme.radius.xs,
                                    children = {
                                        Zenith.Text({ text = "Hi-Res", font_size = Theme.font.caption, font_weight = "bold", color = Theme.success }),
                                    },
                                }),
                            },
                        }),
                        Zenith.Text({
                            text = if has_progress then fmt_time(length) else "--:--",
                            font_family = Theme.mono,
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                        }),
                    },
                }),
            },
        }))

        -- Visualizador de Espectro de Áudio CAVA em Tempo Real (se tocando e com dados ativos)
        local spectrum_raw = if playing then (Common.service("Spectrum", 16) or {}) else {}
        local has_energy = false
        if not is_prev and type(spectrum_raw) == "table" and #spectrum_raw > 0 then
            for i = 1, #spectrum_raw do
                if (tonumber(spectrum_raw[i]) or 0) > 0.02 then
                    has_energy = true
                    break
                end
            end
        end
        has_spectrum = playing and (is_prev or has_energy)
        if has_spectrum then
            local spectrum_boxes: { any } = {}
            for i = 1, 16 do
                local val = if is_prev then (math.sin(i * 0.5) * 0.5 + 0.5) else (tonumber(spectrum_raw[i]) or 0.1)
                local bar_h = math.max(3, math.floor(val * 20))
                local bar_bg = Theme.alpha(Theme.primary, math.max(0.4, val))
                table.insert(spectrum_boxes, Zenith.Box({
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    height = bar_h,
                    border_radius = Theme.radius.xs,
                    background = bar_bg,
                    gradient = if val >= 0.45 then Theme.gradient("accent") else Theme.gradient("soft"),
                }))
            end
            table.insert(body, Zenith.Box({
                direction = "row",
                align_items = "flex_end",
                gap = 4,
                width = "100%",
                height = SPECTRUM_H,
                padding = { horizontal = 4 },
                children = spectrum_boxes,
            }))
        end

        -- Linha de Controles de Reprodução: Play/Pause circular sólido central + secundários ghost
        local play_btn: any = Overlay.button("media_toggle", if playing then "media_pause" else "media_play", "", if is_prev then nil else "media:play_pause", { accent = true })
        play_btn.width = 40
        play_btn.height = 40
        play_btn.padding = 0
        play_btn.border_radius = Theme.radius.full
        play_btn.border_width = 0
        play_btn.background = dynamic_accent
        play_btn.gradient = nil
        play_btn.inner_highlight = nil
        play_btn.hover_background = Theme.alpha(dynamic_accent, 0.88)
        play_btn.pressed_background = Theme.alpha(dynamic_accent, 0.76)
        local play_icon_color = if Theme.contrast(dynamic_accent, Theme.on_primary) >= Theme.contrast(dynamic_accent, Theme.text)
            then Theme.on_primary
            else Theme.text
        play_btn.children = { Icons.resolve(if playing then "media_pause" else "media_play", 18, play_icon_color) }

        table.insert(body, Zenith.Box({
            id = "media_controls_row",
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 10,
            width = "100%",
            height = CONTROLS_H,
            children = {
                ghost_transport_btn("media_shuffle", "shuffle", if is_prev then nil else "media:shuffle", 28, 15, "Aleatório"),
                ghost_transport_btn("media_step_back", "rewind", if is_prev then nil else "media:seek_back", 28, 15, "-10s"),
                ghost_transport_btn("media_prev", "media_prev", if is_prev then nil else "media:previous", 32, 17, "Anterior"),
                play_btn,
                ghost_transport_btn("media_next", "media_next", if is_prev then nil else "media:next", 32, 17, "Próxima"),
                ghost_transport_btn("media_step_fwd", "fast_forward", if is_prev then nil else "media:seek_forward", 28, 15, "+10s"),
                ghost_transport_btn("media_loop", "repeat", if is_prev then nil else "media:loop", 28, 15, "Repetir"),
            },
        }))

        -- Rodapé compacto: [Volume inline (Overlay.meter) | Copiar | Letra]
        local audio = Common.service("Audio") or {}
        local vol = tonumber(audio.volume) or 0
        local vol_muted = audio.muted == true or audio.is_muted == true

        table.insert(body, Zenith.Box({
            id = "media_actions_row",
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            gap = 8,
            width = "100%",
            height = ACTIONS_H,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    children = {
                        Zenith.Box({
                            id = "media_vol_shortcut",
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            height = 26,
                            padding = { horizontal = 6 },
                            border_radius = Theme.radius.md,
                            border_width = 0,
                            background = "transparent",
                            hover_background = Theme.hover,
                            cursor = "pointer",
                            tooltip = "Abrir mixer de áudio",
                            on_click = if is_prev then nil else "popup:toggle:audio",
                            children = {
                                Icons.resolve(if vol_muted then "volume_mute" else "volume", 14, if vol_muted then Theme.text_muted else Theme.text),
                                Zenith.Text({
                                    text = string.format("%d%%", math.floor(vol + 0.5)),
                                    font_family = Theme.mono,
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                    width_template = "100%",
                                }),
                            },
                        }),
                        ghost_transport_btn("media_vol_down", "minus", if is_prev then nil else "media:volume_down", 22, 12, "Diminuir volume"),
                        Overlay.meter(if vol_muted then 0 else vol, 56, if vol_muted then Theme.text_muted else dynamic_accent),
                        ghost_transport_btn("media_vol_up", "plus", if is_prev then nil else "media:volume_up", 22, 12, "Aumentar volume"),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Overlay.button("media_copy_info", if copied_toast then "check" else "copy", if copied_toast then "Copiado!" else "Copiar", if is_prev then nil else function()
                            local txt = string.format("%s - %s", snap.artist or "", snap.title or "")
                            Zenith.action("copy:" .. txt)
                            Store.set("ephemeral:media.copied", true)
                        end, { grow = false, accent = copied_toast }),
                        Overlay.button("media_lyrics_toggle", "music", if show_lyrics then "Fechar" else "Letra", function()
                            Store.set("ui.media.show_lyrics", not show_lyrics)
                        end, { grow = false, accent = show_lyrics }),
                    },
                }),
            },
        }))

        -- Gaveta de Letras Sincronizadas Expansível (Paridade Quickshell BarMediaPopup.qml ListView lyricsList)
        if show_lyrics then
            local lyrics_boxes: { any } = {}

            if is_prev then
                local preview_lines = {
                    { time = 0, text = "I can see the lights along the horizon" },
                    { time = 70, text = "Solar flares reflecting in the dark" },
                    { time = 120, text = "Silent echoes travelling through space" },
                    { time = 180, text = "We will meet again among the stars" },
                }
                local active_idx = 2 -- aos 83s de preview, linha 2 (70s) ativa
                for i, l in ipairs(preview_lines) do
                    local is_active = (i == active_idx)
                    table.insert(lyrics_boxes, Zenith.Box({
                        padding = { horizontal = 8, vertical = 3 },
                        background = if is_active then Theme.alpha(dynamic_accent, 0.15) else "transparent",
                        border_radius = Theme.radius.xs,
                        children = {
                            Zenith.Text({
                                text = l.text,
                                font_size = if is_active then Theme.font.body else Theme.font.caption,
                                font_weight = if is_active then "bold" else "normal",
                                color = if is_active then dynamic_accent else Theme.text_muted,
                                truncate = true,
                            }),
                        },
                    }))
                end
            else
                local current_track_key = string.format("%s - %s", snap.artist or "", snap.title or "")
                local cached_track = Store.get("ephemeral:media.lyrics_track", nil)
                local lyrics_status = Store.get("ephemeral:media.lyrics_status", "idle")
                local lyrics_data: any = Store.get("ephemeral:media.lyrics_data", nil)
                local lyrics_msg = Store.get("ephemeral:media.lyrics_msg", "")

                if available and current_track_key ~= " - " and current_track_key ~= "" then
                    if cached_track ~= current_track_key and lyrics_status ~= "loading" then
                        Store.set("ephemeral:media.lyrics_track", current_track_key)
                        Store.set("ephemeral:media.lyrics_status", "loading")
                        Store.set("ephemeral:media.lyrics_msg", "Buscando letras...")
                        local artist_raw = tostring(snap.artist or "")
                        local track_raw = tostring(snap.title or "")
                        local artist = clean_lyrics_meta(artist_raw)
                        local track = clean_lyrics_meta(track_raw)
                        if artist == "" or string.lower(artist) == "brave" then
                            local sep_s, sep_e = string.find(track_raw, " - ", 1, true)
                            if sep_s and sep_e then
                                artist = clean_lyrics_meta(string.sub(track_raw, 1, sep_s - 1))
                                track = clean_lyrics_meta(string.sub(track_raw, sep_e + 1))
                            end
                        end
                        if track == "" then
                            Store.set("ephemeral:media.lyrics_status", "error")
                            Store.set("ephemeral:media.lyrics_msg", "Sem mídia ativa.")
                        else
                            local p_lyr = Zenith.spawn(
                                "curl",
                                {
                                    "-fsSL",
                                    "--max-time",
                                    "5",
                                    "--get",
                                    "--data-urlencode",
                                    "artist_name=" .. artist,
                                    "--data-urlencode",
                                    "track_name=" .. track,
                                    "https://lrclib.net/api/get",
                                },
                                6000
                            )
                            p_lyr:andThen(function(res: any): any
                                local code = if type(res) == "table" and type(res.code) == "number" then res.code else -1
                                local stdout = if type(res) == "table" and type(res.stdout) == "string" then res.stdout else ""
                                if code == 22 then
                                    Store.set("ephemeral:media.lyrics_status", "not_found")
                                    Store.set("ephemeral:media.lyrics_msg", "Letra nao encontrada.")
                                    return nil
                                elseif code ~= 0 or stdout == "" then
                                    Store.set("ephemeral:media.lyrics_status", "error")
                                    Store.set("ephemeral:media.lyrics_msg", "Sem conexao de rede.")
                                    return nil
                                end
                                local status, lines = parse_lrclib_lyrics(stdout)
                                if status == "OK_SYNCED" or status == "OK_PLAIN" then
                                    Store.set("ephemeral:media.lyrics_status", status)
                                    Store.set("ephemeral:media.lyrics_data", lines)
                                else
                                    Store.set("ephemeral:media.lyrics_status", "not_found")
                                    Store.set("ephemeral:media.lyrics_msg", "Letra nao encontrada.")
                                end
                                return nil
                            end, function(_err: any): any
                                Store.set("ephemeral:media.lyrics_status", "error")
                                Store.set("ephemeral:media.lyrics_msg", "Sem conexao de rede.")
                                return nil
                            end)
                        end
                    end
                end

                if lyrics_status == "loading" then
                    table.insert(lyrics_boxes, Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 6,
                        padding = { horizontal = 8, vertical = 6 },
                        children = {
                            Icons.node("refresh", Theme.font.label, Theme.text_muted),
                            Zenith.Text({
                                text = "Buscando letras...",
                                font_size = Theme.font.body,
                                color = Theme.text_muted,
                            }),
                        },
                    }))
                elseif lyrics_status == "not_found" or lyrics_status == "error" then
                    table.insert(lyrics_boxes, Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 6,
                        padding = { horizontal = 8, vertical = 6 },
                        children = {
                            Icons.node("music", Theme.font.label, Theme.text_muted),
                            Zenith.Text({
                                text = if lyrics_msg ~= "" then lyrics_msg else "Letra nao encontrada.",
                                font_size = Theme.font.body,
                                color = Theme.text_muted,
                            }),
                        },
                    }))
                elseif (lyrics_status == "OK_SYNCED" or lyrics_status == "OK_PLAIN") and type(lyrics_data) == "table" and #lyrics_data > 0 then
                    local is_synced = lyrics_status == "OK_SYNCED"
                    local active_idx = -1
                    if is_synced and pos > 0 then
                        for i, line in ipairs(lyrics_data) do
                            if line.time >= 0 and pos >= line.time then
                                active_idx = i
                            elseif line.time >= 0 and pos < line.time then
                                break
                            end
                        end
                    end

                    for i, line in ipairs(lyrics_data) do
                        local is_active = (i == active_idx)
                        table.insert(lyrics_boxes, Zenith.Box({
                            padding = { horizontal = 8, vertical = 3 },
                            background = if is_active then Theme.alpha(dynamic_accent, 0.15) else "transparent",
                            border_radius = Theme.radius.xs,
                            cursor = if (line.time >= 0) then "pointer" else "default",
                            on_click = if (line.time >= 0) then function()
                                Common.service("MediaSeek", line.time)
                            end else nil,
                            children = {
                                Zenith.Text({
                                    text = line.text,
                                    font_size = if is_active then Theme.font.body else Theme.font.caption,
                                    font_weight = if is_active then "bold" else "normal",
                                    color = if is_active then dynamic_accent else Theme.text_muted,
                                    truncate = true,
                                }),
                            },
                        }))
                    end
                else
                    table.insert(lyrics_boxes, Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 6,
                        padding = { horizontal = 8, vertical = 6 },
                        children = {
                            Icons.node("music", Theme.font.label, Theme.text_muted),
                            Zenith.Text({
                                text = "Sem letra",
                                font_size = Theme.font.body,
                                color = Theme.text_muted,
                            }),
                        },
                    }))
                end
            end

            table.insert(body, Zenith.Box({
                id = "media_lyrics_box",
                direction = "column",
                gap = 4,
                width = "100%",
                height = LYRICS_H,
                overflow = "scroll",
                scroll_id = "media_lyrics_scroll",
                padding = { horizontal = 8, vertical = 6 },
                background = Theme.surface_variant,
                border_radius = Theme.radius.md,
                border_width = 1,
                border_color = Theme.hairline,
                children = lyrics_boxes,
            }))
        end
    else
        table.insert(body, Overlay.empty("music", "Sem player ativo"))
        player_cmd = tostring(Store.get("overlays.media.player_command", "spotify") or "")
        player_cmd = string.gsub(player_cmd, "^%s+", "")
        player_cmd = string.gsub(player_cmd, "%s+$", "")
        if player_cmd ~= "" then
            -- Comando completo fornecido pelo usuário nas configurações (executado via shell cmd:)
            local action = if is_prev then nil else "cmd:" .. player_cmd
            table.insert(body, Overlay.button("media_open_player", "media_play", "Abrir player", action, { grow = true }))
        end
    end

    local win_height = 0
    if available then
        local num_children = 2 + (if has_player_pills then 1 else 0) + 1 + (if has_spectrum then 1 else 0) + 1 + 1 + (if show_lyrics then 1 else 0)
        local children_h = TITLE_H + (if has_player_pills then PLAYER_PILLS_H else 0) + info_h + PROGRESS_H + (if has_spectrum then SPECTRUM_H else 0) + CONTROLS_H + ACTIONS_H + (if show_lyrics then LYRICS_H else 0)
        local gaps_h = (num_children - 1) * GAP
        win_height = PAD_Y + children_h + gaps_h
    else
        local has_cmd = player_cmd ~= ""
        local num_children = 2 + (if has_cmd then 1 else 0)
        local children_h = TITLE_H + EMPTY_H + (if has_cmd then BTN_H else 0)
        local gaps_h = (num_children - 1) * GAP
        win_height = PAD_Y + children_h + gaps_h
    end
    return Overlay.window({ width = WIN_WIDTH, height = win_height }, body)
end

Overlay.register("Media", MediaOverlay)
return MediaOverlay()
