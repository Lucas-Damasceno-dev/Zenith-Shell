--!strict
-- Zenith Desktop Shell — Overlay Mídia (MPRIS2)
-- Faixa atual (título, artista, álbum) com controles anterior / play-pause / próxima.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")
local Store = Zenith.import("core/store")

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

local function duration(secs: number): string
    local s = math.floor(secs)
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
    local snap = Common.service("Media") or {}
    local available = snap.is_available == true and type(snap.title) == "string" and snap.title ~= ""
    local playing = snap.status == "Playing"

    local body: { any } = {
        Overlay.title("󰝚", "Mídia", if available then player_label(snap.player_name) .. (if playing then " • tocando" else " • pausado") else nil),
    }
    local player_cmd = ""
    if available then
        local length = tonumber(snap.length) or 0
        local parts: { string } = {}
        if type(snap.album) == "string" and snap.album ~= "" then
            table.insert(parts, snap.album)
        end
        if length > 0 then
            table.insert(parts, duration(length))
        end
        local album_line = table.concat(parts, " • ")
        table.insert(body, Zenith.Box({ direction = "column", gap = 4, width = "100%", children = {
            Zenith.Text({ id = "media_overlay_title", text = snap.title, font_size = Theme.font.headline, font_weight = "bold", color = Theme.text, truncate = true }),
            Zenith.Text({ text = tostring(snap.artist or ""), font_size = Theme.font.body, color = Theme.primary, truncate = true }),
            Zenith.Text({ text = album_line, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
        } }))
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
            local action = if Overlay.is_preview() then nil else "cmd:" .. player_cmd
            table.insert(body, Overlay.button("media_open_player", "󰐊", "Abrir player", action, { grow = true }))
        end
    end
    local height = if available then 168 else (if player_cmd ~= "" then 170 else 130)
    return Overlay.window({ width = 360, height = height }, body)
end

Overlay.register("Media", MediaOverlay)
return MediaOverlay()
