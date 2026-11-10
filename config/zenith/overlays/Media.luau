--!strict
-- Zenith Desktop Shell — Overlay Mídia (MPRIS2)
-- Faixa atual (título, artista, álbum) com controles anterior / play-pause / próxima.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")
local Store = Zenith.import("core/store")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local EMPTY_H = 46 -- altura de Overlay.empty
local BTN_H = 34 -- altura de Overlay.button
local TRACK_TITLE_H = 20 -- altura da linha do título da faixa (Theme.font.headline)
local TRACK_ARTIST_H = 16 -- altura da linha do artista (Theme.font.body)
local TRACK_ALBUM_H = 14 -- altura da linha do álbum (Theme.font.caption)
local TRACK_GAP = 4 -- gap entre linhas de texto da faixa
local PROGRESS_H = 26 -- altura do bloco de progresso (meter 8 + gap 4 + texto 14)
local CONTROLS_H = 34 -- altura da linha de controles anterior/play/próxima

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
    if key == "p" then
        Common.service("MediaControl", "play_pause")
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
    } else (Common.service("Media") or {})
    local available = snap.is_available == true and type(snap.title) == "string" and snap.title ~= ""
    local playing = snap.status == "Playing"

    local body: { any } = {
        Overlay.title("󰝚", "Mídia", if available then player_label(snap.player_name) .. (if playing then " • tocando" else " • pausado") else nil),
    }
    local player_cmd = ""
    local has_progress = false
    local info_h = 0
    if available then
        local length = tonumber(snap.length) or 0
        local raw_pos = if is_prev then 83 else tonumber(Common.service("MediaPosition"))
        has_progress = length > 0 and raw_pos ~= nil
        local parts: { string } = {}
        if type(snap.album) == "string" and snap.album ~= "" then
            table.insert(parts, snap.album)
        end
        if length > 0 and not has_progress then
            table.insert(parts, fmt_time(length))
        end
        local album_line = table.concat(parts, " • ")
        info_h = TRACK_TITLE_H + TRACK_ARTIST_H + (if album_line ~= "" then (TRACK_ALBUM_H + TRACK_GAP) else 0) + TRACK_GAP
        table.insert(body, Zenith.Box({ direction = "column", gap = 4, width = "100%", children = {
            Zenith.Text({ id = "media_overlay_title", text = snap.title, font_size = Theme.font.headline, font_weight = "bold", color = Theme.text, truncate = true }),
            Zenith.Text({ text = tostring(snap.artist or ""), font_size = Theme.font.body, color = Theme.primary, truncate = true }),
            if album_line ~= "" then Zenith.Text({ text = album_line, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }) else nil,
        } }))
        if has_progress then
            local pos = math.max(0, math.min(length, raw_pos or 0))
            local progress = if length > 0 then math.max(0, math.min(1, pos / length)) else 0
            local time_text = string.format("%s / %s", fmt_time(pos), fmt_time(length))
            table.insert(body, Zenith.Box({ direction = "column", gap = 4, width = "100%", children = {
                Overlay.meter(progress * 100, 332),
                Zenith.Box({
                    direction = "row",
                    justify_content = "flex_end",
                    width = "100%",
                    children = {
                        Zenith.Text({ text = time_text, font_size = Theme.font.caption, color = Theme.text_muted }),
                    },
                }),
            } }))
        end
        table.insert(body, Zenith.Box({ direction = "row", gap = 8, width = "100%", children = {
            Overlay.button("media_prev", "󰒮", "Anterior", "media:previous", { grow = true }),
            Overlay.button("media_toggle", if playing then "󰏤" else "󰐊", if playing then "Pausar" else "Tocar", "media:play_pause", { accent = true, grow = true }),
            Overlay.button("media_next", "󰒭", "Próxima", "media:next", { grow = true }),
        } }))
    else
        table.insert(body, Overlay.empty("󰝚", "Nenhum player MPRIS ativo"))
        player_cmd = tostring(Store.get("overlays.media.player_command", "spotify") or "")
        player_cmd = string.gsub(player_cmd, "^%s+", "")
        player_cmd = string.gsub(player_cmd, "%s+$", "")
        if player_cmd ~= "" then
            local action = if is_prev then nil else "cmd:" .. player_cmd
            table.insert(body, Overlay.button("media_open_player", "󰐊", "Abrir player", action, { grow = true }))
        end
    end
    local win_height = 0
    if available then
        local num_children = 2 + (if has_progress then 1 else 0) + 1
        local children_h = TITLE_H + info_h + (if has_progress then PROGRESS_H else 0) + CONTROLS_H
        local gaps_h = (num_children - 1) * GAP
        win_height = PAD_Y + children_h + gaps_h
    else
        local has_cmd = player_cmd ~= ""
        local num_children = 2 + (if has_cmd then 1 else 0)
        local children_h = TITLE_H + EMPTY_H + (if has_cmd then BTN_H else 0)
        local gaps_h = (num_children - 1) * GAP
        win_height = PAD_Y + children_h + gaps_h
    end
    return Overlay.window({ width = 360, height = win_height }, body)
end

Overlay.register("Media", MediaOverlay)
return MediaOverlay()
