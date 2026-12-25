--!strict
-- Zenith Desktop Shell — Widget de Mídia (MPRIS2)
-- Estado de reprodução + "título — artista"; clique alterna play/pause (ou abre o overlay Media),
-- rolagem troca de faixa. Re-renderizado por eventos MPRIS do engine (sem polling no Luau).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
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
    local playing = snap.status == "Playing"

    -- Retenção graciosa após pausa (30s, Paridade Quickshell BarMediaStatus.qml retainOnPause)
    local paused_at = tonumber(Store.get("ephemeral:media.paused_at", 0)) or 0
    local now = os.time()
    if available and playing then
        if paused_at > 0 then
            Store.set("ephemeral:media.paused_at", 0)
        end
    elseif available and not playing then
        if paused_at == 0 then
            Store.set("ephemeral:media.paused_at", now)
            paused_at = now
        end
    elseif not available then
        if paused_at > 0 then
            Store.set("ephemeral:media.paused_at", 0)
        end
    end

    local retain_on_pause = paused_at > 0 and (now - paused_at) <= 30
    if not available or (not playing and hide_when_idle and not retain_on_pause) then
        if hide_when_idle then
            return Common.hidden("zenith_media_widget")
        end
        return Common.frame("zenith_media_widget", props, {
            tooltip = "Nenhum player MPRIS ativo",
            children = {
                Icons.node("music", Common.svg_icon_size(compact), Theme.text_muted, "media_widget_icon"),
            },
        })
    end

    local artist = if type(snap.artist) == "string" then snap.artist else ""
    local label = if show_artist and artist ~= "" then snap.title .. " — " .. artist else snap.title

    local scroll_action = Store.get("bar.media.scroll_action", "track")
    local on_scroll_up = if scroll_action == "volume" then "media:volume_up" else "media:previous"
    local on_scroll_down = if scroll_action == "volume" then "media:volume_down" else "media:next"

    local right_click_action = Store.get("bar.media.right_click_action", "popup")
    local on_right = if right_click_action == "focus" and snap.player_name then ("dispatch:focuswindow:class:" .. tostring(snap.player_name)) else "popup:toggle:Media"

    local art_url = snap.art_url
    local icon_or_art: any = nil
    if type(art_url) == "string" and art_url ~= "" then
        icon_or_art = Zenith.Image({
            id = "media_widget_art",
            src = art_url,
            width = 16,
            height = 16,
            border_radius = Theme.radius.full,
            object_fit = "cover",
        })
    else
        icon_or_art = Icons.node(
            if playing then "media_pause" else "media_play",
            Common.svg_icon_size(compact),
            if playing then (if Theme.is_dark then Theme.primary else Theme.text) else Theme.text_muted,
            "media_widget_icon"
        )
    end

    local content_row = {
        icon_or_art,
        Zenith.Text({
            id = "media_widget_text",
            text = Strings.truncate(label, max_chars),
            font_size = Common.text_size(compact),
            font_weight = "medium",
            color = if playing then Theme.text else Theme.text_muted,
            truncate = true,
        }),
    }

    local length_s = tonumber(snap.length) or 0
    local pos_s = tonumber(snap.position)
    local has_progress = playing and length_s > 0 and pos_s ~= nil and pos_s >= 0
    local frame_children: { any }
    if has_progress then
        local ratio = math.max(0, math.min(1, (pos_s :: number) / length_s))
        local pct = string.format("%.1f%%", ratio * 100)
        frame_children = {
            Zenith.Box({
                direction = "column",
                align_items = "stretch",
                justify_content = "center",
                gap = Common.px(2),
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = Common.px(if compact then 4 else 6),
                        children = content_row,
                    }),
                    Zenith.Box({
                        id = "media_widget_progress",
                        width = "100%",
                        height = 2,
                        border_radius = Theme.radius.full,
                        background = Theme.alpha(Theme.outline, 0.25),
                        overflow = "hidden",
                        children = {
                            Zenith.Box({
                                id = "media_widget_progress_fill",
                                width = pct,
                                height = 2,
                                border_radius = Theme.radius.full,
                                background = Theme.primary,
                                children = {},
                            }),
                        },
                    }),
                },
            }),
        }
    else
        frame_children = content_row
    end

    return Common.frame("zenith_media_widget", props, {
        active = playing,
        tooltip = string.format("%s\n%s%s\nClique: %s • Rolar: %s",
            tostring(snap.player_name or "Player"), snap.title, if artist ~= "" then " — " .. artist else "",
            if click_action == "popup" then "abrir controles" else "play/pause",
            if scroll_action == "volume" then "volume +/-" else "faixa anterior/próxima"),
        on_click = if click_action == "popup" then "popup:toggle:Media" else "media:play_pause",
        on_right_click = on_right,
        on_middle_click = "popup:toggle:Media",
        on_scroll_up = on_scroll_up,
        on_scroll_down = on_scroll_down,
        children = frame_children,
    })
end

return Media
