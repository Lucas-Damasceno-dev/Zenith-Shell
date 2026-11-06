--!strict
-- Zenith Desktop Shell — Overlay Mídia (MPRIS2)
-- Faixa atual (título, artista, álbum) com controles anterior / play-pause / próxima.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local function MediaOverlay()
    local snap = Common.service("Media") or {}
    local available = snap.is_available == true and type(snap.title) == "string" and snap.title ~= ""
    local playing = snap.status == "Playing"

    local body: { any } = {
        Overlay.title("󰝚", "Mídia", if available then tostring(snap.player_name or "Player") else "Nenhum player MPRIS ativo"),
    }
    if available then
        table.insert(body, Zenith.Box({ direction = "column", gap = 4, width = "100%", children = {
            Zenith.Text({ id = "media_overlay_title", text = Strings.truncate(snap.title, 40), font_size = 15, font_weight = "bold", color = Theme.text }),
            Zenith.Text({ text = Strings.truncate(tostring(snap.artist or ""), 44), font_size = 12, color = Theme.primary }),
            Zenith.Text({ text = Strings.truncate(tostring(snap.album or ""), 48), font_size = Theme.font.caption, color = Theme.text_muted }),
        } }))
        table.insert(body, Zenith.Box({ direction = "row", gap = 8, width = "100%", children = {
            Overlay.button("media_prev", "󰒮", "Anterior", "media:previous", { grow = true }),
            Overlay.button("media_toggle", if playing then "󰏤" else "󰐊", if playing then "Pausar" else "Tocar", "media:play_pause", { accent = true, grow = true }),
            Overlay.button("media_next", "󰒭", "Próxima", "media:next", { grow = true }),
        } }))
    end
    return Overlay.window({ width = 360, height = if available then 168 else 76 }, body)
end

return MediaOverlay()
