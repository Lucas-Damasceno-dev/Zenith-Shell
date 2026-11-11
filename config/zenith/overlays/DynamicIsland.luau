--!strict
-- Zenith Desktop Shell — Overlay Dynamic Island
-- Ilha dinâmica flutuante no topo central da tela, expansível para alertas,
-- notificações, estado de mídia MPRIS e estado idle/fallback.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap padrão entre linhas de conteúdo
local ISLAND_WIDTH = 380 -- largura padrão da pílula central (~380-420 px)

-- Alturas estimadas dos estados dinâmicos (dentro do intervalo ~60-120 px)
local IDLE_CONTENT_H = 32   -- altura do conteúdo no estado idle
local ALERT_CONTENT_H = 36  -- altura do conteúdo no estado de alerta/OSD/notificação
local MEDIA_TOP_H = 32      -- altura da linha de título/artista
local MEDIA_BTN_H = 34      -- altura da linha de transporte (Overlay.button)

Keys.on("dynamicisland", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

local function icon_badge(icon: string, bg_color: string, fg_color: string)
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = 32,
        height = 32,
        flex_shrink = 0,
        background = Theme.alpha(bg_color, 0.14),
        border_radius = Theme.radius.md,
        children = {
            Zenith.Text({ text = icon, font_size = Theme.font.title, color = fg_color }),
        },
    })
end

local function DynamicIslandOverlay()
    local is_prev = Overlay.is_preview()

    -- 1. Detecção de Alerta / OSD / Notificação ativa
    local alert = Store.get("ephemeral:dynamic_island.alert", nil)
    local osd_data = Store.get("ephemeral:dynamic_island.osd", nil)
    local notifs = Common.service("Notifications")
    local active_notif = if type(notifs) == "table" and #notifs > 0 then notifs[1] else nil
    local has_alert = alert ~= nil or osd_data ~= nil or (not is_prev and active_notif ~= nil)
    local explicit_mode = Store.get("ephemeral:dynamic_island.mode", if is_prev then "media" else "auto")

    local is_alert_state = (explicit_mode == "alert") or (has_alert and explicit_mode ~= "media" and explicit_mode ~= "idle")

    -- 2. Detecção de Mídia MPRIS
    local snap = if is_prev then {
        is_available = true,
        player_name = "Spotify",
        status = "Playing",
        title = "Solaris",
        artist = "Zenith Audio",
        album = "Horizon",
        length = 215,
    } else (Common.service("Media") or {})

    local media_available = snap.is_available == true and type(snap.title) == "string" and snap.title ~= ""
    local is_playing = snap.status == "Playing"
    local is_media_state = not is_alert_state and ((explicit_mode == "media") or (media_available and (is_playing or snap.status == "Paused")))

    local body: { any } = {}
    local win_height = 0

    if is_alert_state then
        -- Estado OSD / Notificação / Alerta
        local icon = "󰂚"
        local summary = "Alerta do Sistema"
        local badge_text = "Alerta"
        local badge_color = Theme.warning

        if osd_data ~= nil and type(osd_data) == "table" then
            local kind = tostring(osd_data.kind or "osd")
            local val = tonumber(osd_data.value) or 0
            if kind == "volume" then
                icon = if val <= 0 then "󰝟" elseif val < 50 then "󰕿" else "󰕾"
                summary = string.format("Volume: %d%%", math.floor(val))
                badge_text = "Áudio"
                badge_color = Theme.primary
            elseif kind == "brightness" then
                icon = "󰃠"
                summary = string.format("Brilho: %d%%", math.floor(val))
                badge_text = "Tela"
                badge_color = Theme.warning
            else
                icon = tostring(osd_data.icon or "󰂚")
                summary = tostring(osd_data.summary or "Ajuste de Sistema")
                badge_text = tostring(osd_data.badge or "OSD")
                badge_color = Theme.primary
            end
        elseif alert ~= nil then
            if type(alert) == "table" then
                icon = tostring(alert.icon or "󰂚")
                summary = tostring(alert.summary or alert.title or "Alerta do Sistema")
                badge_text = tostring(alert.badge or "Alerta")
                badge_color = if alert.urgent == true then Theme.error else Theme.warning
            else
                summary = tostring(alert)
            end
        elseif active_notif ~= nil then
            icon = "󰂚"
            summary = tostring(active_notif.summary or active_notif.body or "Notificação recebida")
            badge_text = tostring(active_notif.app_name or "Notificação")
            badge_color = if (tonumber(active_notif.urgency) or 1) >= 2 then Theme.error else Theme.primary
        end

        win_height = PAD_Y + ALERT_CONTENT_H
        table.insert(body, Zenith.Box({
            id = "island_alert_row",
            direction = "row",
            align_items = "center",
            gap = 10,
            width = "100%",
            height = ALERT_CONTENT_H,
            children = {
                icon_badge(icon, badge_color, badge_color),
                Zenith.Box({
                    direction = "column",
                    justify_content = "center",
                    gap = 2,
                    flex_grow = 1,
                    children = {
                        Zenith.Text({
                            id = "island_alert_summary",
                            text = summary,
                            font_size = Theme.font.body,
                            font_weight = "bold",
                            color = Theme.text,
                            truncate = true,
                        }),
                        Zenith.Text({
                            text = badge_text,
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                            truncate = true,
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    padding = { horizontal = 8, vertical = 4 },
                    background = Theme.alpha(badge_color, 0.15),
                    border_radius = Theme.radius.sm,
                    children = {
                        Zenith.Text({
                            id = "island_alert_badge",
                            text = badge_text,
                            font_size = Theme.font.caption,
                            font_weight = "bold",
                            color = badge_color,
                        }),
                    },
                }),
            },
        }))
    elseif is_media_state then
        -- Estado de Mídia MPRIS
        win_height = PAD_Y + MEDIA_TOP_H + GAP + MEDIA_BTN_H
        local title_text = tostring(snap.title or "Faixa Desconhecida")
        local artist_text = tostring(snap.artist or "Artista Desconhecido")
        local play_icon = if is_playing then "󰏤" else "󰐊"

        -- Linha superior: badge de mídia, info da faixa e status play/pause
        table.insert(body, Zenith.Box({
            id = "island_media_top",
            direction = "row",
            align_items = "center",
            gap = 10,
            width = "100%",
            height = MEDIA_TOP_H,
            children = {
                icon_badge("󰝚", Theme.primary, Theme.primary),
                Zenith.Box({
                    direction = "column",
                    justify_content = "center",
                    gap = 2,
                    flex_grow = 1,
                    children = {
                        Zenith.Text({
                            id = "island_media_title",
                            text = title_text,
                            font_size = Theme.font.body,
                            font_weight = "bold",
                            color = Theme.text,
                            truncate = true,
                        }),
                        Zenith.Text({
                            id = "island_media_artist",
                            text = artist_text,
                            font_size = Theme.font.caption,
                            color = Theme.primary,
                            truncate = true,
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    padding = { horizontal = 8, vertical = 4 },
                    background = Theme.alpha(Theme.primary, 0.12),
                    border_radius = Theme.radius.sm,
                    children = {
                        Zenith.Text({
                            id = "island_media_play_indicator",
                            text = play_icon,
                            font_size = Theme.font.caption,
                            color = Theme.primary,
                        }),
                        Zenith.Text({
                            text = if is_playing then "Tocando" else "Pausado",
                            font_size = Theme.font.caption,
                            color = Theme.primary,
                        }),
                    },
                }),
            },
        }))

        -- Linha inferior: controles de transporte
        table.insert(body, Zenith.Box({
            id = "island_media_controls",
            direction = "row",
            align_items = "center",
            gap = 8,
            width = "100%",
            height = MEDIA_BTN_H,
            children = {
                Overlay.button("island_media_prev", "󰒮", "Anterior", "media:previous", { grow = true }),
                Overlay.button("island_media_toggle", play_icon, if is_playing then "Pausar" else "Tocar", "media:play_pause", { accent = true, grow = true }),
                Overlay.button("island_media_next", "󰒭", "Próxima", "media:next", { grow = true }),
            },
        }))
    else
        -- Estado Idle / Fallback
        win_height = PAD_Y + IDLE_CONTENT_H
        local clock_str = os.date("%H:%M")

        table.insert(body, Zenith.Box({
            id = "island_idle_row",
            direction = "row",
            align_items = "center",
            gap = 10,
            width = "100%",
            height = IDLE_CONTENT_H,
            children = {
                icon_badge("󱄅", Theme.primary, Theme.primary),
                Zenith.Box({
                    direction = "column",
                    justify_content = "center",
                    gap = 2,
                    flex_grow = 1,
                    children = {
                        Zenith.Text({
                            id = "island_idle_logo",
                            text = "Zenith Shell",
                            font_size = Theme.font.body,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                        Zenith.Text({
                            text = "Sistema Desktop • Pronto",
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    padding = { horizontal = 8, vertical = 4 },
                    background = Theme.surface_variant,
                    border_width = 1,
                    border_color = Theme.border,
                    border_radius = Theme.radius.sm,
                    children = {
                        Zenith.Text({ text = "󱑂", font_size = Theme.font.body, color = Theme.primary }),
                        Zenith.Text({
                            id = "island_idle_clock",
                            text = clock_str,
                            font_size = Theme.font.body,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                    },
                }),
            },
        }))
    end

    local width = math.max(380, math.min(420, tonumber(Store.get("overlays.dynamic_island.width", ISLAND_WIDTH)) or ISLAND_WIDTH))
    return Overlay.window({
        width = width,
        height = win_height,
        side = nil,
        overlay_name = "DynamicIsland",
    }, body)
end

Overlay.register("DynamicIsland", DynamicIslandOverlay)
return DynamicIslandOverlay()
