--!strict
-- Zenith Desktop Shell — Widget de Mídia (MPRIS2)
-- Estado de reprodução + "título — artista"; clique alterna play/pause (ou abre o overlay Media),
-- rolagem troca de faixa. Re-renderizado por eventos MPRIS do engine (sem polling no Luau).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local function Media(props: any?)
    if Store.get("bar.media.enabled", true) == false then
        return Common.hidden("zenith_media_widget")
    end

    local compact = Common.style(props)
    local show_artist = Store.get("bar.media.show_artist", true) ~= false
    local max_chars = math.max(8, math.min(80, tonumber(Store.get("bar.media.max_chars", 32)) or 32))
    local hide_when_idle = Store.get("bar.media.hide_when_idle", true) ~= false
    local click_action = Store.get("bar.media.click_action", "toggle")

    local snap = Common.service("Media") or {}
    local available = snap.is_available == true and type(snap.title) == "string" and snap.title ~= ""
    if not available then
        if hide_when_idle then
            return Common.hidden("zenith_media_widget")
        end
        return Common.frame("zenith_media_widget", props, {
            tooltip = "Nenhum player MPRIS ativo",
            children = {
                Zenith.Text({ id = "media_widget_icon", text = "󰝛", font_size = Common.icon_size(compact), color = Theme.text_muted }),
            },
        })
    end

    local playing = snap.status == "Playing"
    local artist = if type(snap.artist) == "string" then snap.artist else ""
    local label = if show_artist and artist ~= "" then snap.title .. " — " .. artist else snap.title

    return Common.frame("zenith_media_widget", props, {
        tooltip = string.format("%s\n%s%s\nClique: %s • Rolar: faixa anterior/próxima",
            tostring(snap.player_name or "Player"), snap.title, if artist ~= "" then " — " .. artist else "",
            if click_action == "popup" then "abrir controles" else "play/pause"),
        on_click = if click_action == "popup" then "popup:toggle:Media" else "media:play_pause",
        on_middle_click = "popup:toggle:Media",
        on_scroll_up = "media:previous",
        on_scroll_down = "media:next",
        children = {
            Zenith.Text({
                id = "media_widget_icon",
                text = if playing then "󰏤" else "󰐊",
                font_size = Common.icon_size(compact),
                color = if playing then Theme.primary else Theme.text_muted,
            }),
            Zenith.Text({
                id = "media_widget_text",
                text = Strings.truncate(label, max_chars),
                font_size = Common.text_size(compact),
                font_weight = "medium",
                color = if playing then Theme.text else Theme.text_muted,
                truncate = true,
            }),
        },
    })
end

return Media
