--!strict
-- Zenith Desktop Shell — Overlay Dynamic Island
-- Ilha dinâmica flutuante no topo central da tela, expansível para alertas,
-- gravação de tela, bateria crítica, notificações, estado de mídia MPRIS e estado idle/fallback.

local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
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
local ALERT_CONTENT_H = 36  -- altura do conteúdo no estado de alerta/OSD/notificação/gravação
local MEDIA_TOP_H = 32      -- altura da linha de título/artista
local MEDIA_BTN_H = 32      -- altura da linha de transporte (Overlay.button) = Theme.control.height

Keys.on("dynamicisland", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    if mods and mods.input then
        return nil
    end
    if key == "space" or key == "Space" or key == " " then
        local snap = Common.service("Media") or {}
        if snap.is_available == true then
            Common.service("MediaControl", "play_pause")
            return true
        end
    elseif key == "Left" then
        local snap = Common.service("Media") or {}
        if snap.is_available == true then
            Common.service("MediaControl", "previous")
            return true
        end
    elseif key == "Right" then
        local snap = Common.service("Media") or {}
        if snap.is_available == true then
            Common.service("MediaControl", "next")
            return true
        end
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
        -- Destaque = assinatura aurora cheia com brilho; cor semântica (gravação, bateria) = véu
        -- luminoso da própria cor, preservando o significado
        background = if bg_color == Theme.primary then Theme.primary else Theme.alpha(bg_color, 0.14),
        gradient = if bg_color == Theme.primary then Theme.gradient("accent")
            else { from = Theme.alpha(bg_color, 0.34), to = Theme.alpha(bg_color, 0.10), angle = 135 },
        shadow = Theme.glow(bg_color, 0.38),
        border_radius = Theme.radius.md,
        children = {
            Icons.resolve(icon, Theme.font.title, if bg_color == Theme.primary then Theme.on_primary else fg_color),
        },
    })
end

local function DynamicIslandOverlay()
    local is_prev = Overlay.is_preview()

    -- 1. Detecção de Gravação de Tela (Screen Recording)
    local is_recording = not is_prev and (
        Common.service("IsRecording") == true
        or Store.get("ephemeral:recording.active", false) == true
        or Store.get("ephemeral:dynamic_island.recording", false) == true
    )

    -- 2. Detecção de Bateria Crítica (< 20% e descarregando)
    local bat = if not is_prev then (Common.service("Battery") or {}) else {}
    local bat_pct = tonumber(bat.percentage) or 100
    local bat_charging = bat.charging == true
    local is_battery_critical = not is_prev and not bat_charging and bat_pct <= 20

    -- 3. Detecção de KDE Connect / Alerta Telefônico
    local kde_alert = not is_prev and (Store.get("ephemeral:dynamic_island.kde", nil) or Store.get("ephemeral:phone.alert", nil))

    -- 4. Detecção de Alerta / OSD / Notificação ativa
    local alert = Store.get("ephemeral:dynamic_island.alert", nil)
    local osd_data = Store.get("ephemeral:dynamic_island.osd", nil)
    local notifs = Common.service("Notifications")
    local active_notif = if type(notifs) == "table" and #notifs > 0 then notifs[1] else nil

    -- 5. Detecção de Hardware de Privacidade (Microfone / Câmera)
    local audio_priv = if not is_prev then (Common.service("Audio") or {}) else {}
    local privacy_active = not is_prev and (
        audio_priv.mic_active == true
        or audio_priv.source_active == true
        or audio_priv.cam_active == true
        or Store.get("ephemeral:dynamic_island.privacy", nil) ~= nil
    )

    -- 6. Detecção de Sessão Pomodoro / Foco
    local pomodoro_active = not is_prev and (Store.get("services.pomodoro.running", false) == true or Store.get("ephemeral:dynamic_island.pomodoro", nil) ~= nil)

    local show_alerts = Store.get("overlays.dynamic_island.show_alerts", true) ~= false
    local show_media = Store.get("overlays.dynamic_island.show_media", true) ~= false

    local is_alert_state = show_alerts and (is_recording or is_battery_critical or kde_alert ~= nil or active_notif ~= nil or osd_data ~= nil or alert ~= nil or privacy_active or pomodoro_active)

    -- 7. Detecção de Mídia MPRIS
    local explicit_mode = Store.get("ephemeral:dynamic_island.mode", nil)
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

    local media_available = snap.is_available == true and type(snap.title) == "string" and snap.title ~= ""
    local is_playing = snap.status == "Playing"

    -- Rastreamento de troca de faixa para alerta temporário (Paridade Quickshell onMediaTitleChanged)
    if not is_prev and media_available and is_playing then
        local current_track_key = snap.title .. "::" .. (snap.artist or "")
        local last_track_key = Store.get("ephemeral:dynamic_island.last_track", "")
        if last_track_key ~= "" and last_track_key ~= current_track_key then
            Store.set("ephemeral:dynamic_island.last_track", current_track_key)
            Store.set("ephemeral:dynamic_island.media_alert", true)
            Store.set("ephemeral:dynamic_island.media_alert_ts", os.time())
        elseif last_track_key == "" then
            Store.set("ephemeral:dynamic_island.last_track", current_track_key)
        end
    end

    local media_alert_active = false
    if not is_prev and Store.get("ephemeral:dynamic_island.media_alert", false) == true then
        local ts = tonumber(Store.get("ephemeral:dynamic_island.media_alert_ts", 0)) or 0
        if os.time() - ts <= 5 then
            media_alert_active = true
        else
            Store.set("ephemeral:dynamic_island.media_alert", false)
        end
    end

    local is_media_state = show_media and not is_alert_state and ((explicit_mode == "media") or media_alert_active or (media_available and (is_playing or snap.status == "Paused")))

    local body: { any } = {}
    local win_height = 0
    local width: number = 220
    local island_gradient: any = nil

    if is_alert_state then
        -- Estado OSD / Gravação / Bateria / Notificação / Alerta
        local icon = "bell"
        local summary = "Alerta"
        local badge_text = "Alerta"
        local badge_color = Theme.warning
        local right_action_widget: any = nil

        if is_recording then
            width = 268
            local rec_label = tostring(Store.get("ephemeral:recording.duration_label", "") or "")
            local time_tag = if rec_label ~= "" and rec_label ~= "00:00" then (" (" .. rec_label .. ")") else ""
            icon = "video"
            summary = "Gravando tela" .. time_tag
            badge_text = "REC"
            badge_color = Theme.error
            right_action_widget = Overlay.button("island_rec_stop", "media_stop", "Parar", if is_prev then nil else "record:toggle", { danger = true })
        elseif is_battery_critical then
            width = 308
            icon = "battery_low"
            summary = string.format("Bateria Fraca: %d%%", math.floor(bat_pct))
            badge_text = "Energia"
            badge_color = Theme.error
            right_action_widget = Overlay.button("island_bat_open", "battery_charging", "Ver", "popup:toggle:Battery")
        elseif kde_alert ~= nil then
            width = 308
            icon = "smartphone"
            summary = if type(kde_alert) == "table" then tostring(kde_alert.summary or kde_alert.title or "Chamada / SMS") else tostring(kde_alert)
            badge_text = "Telefone"
            badge_color = Theme.warning
            right_action_widget = Overlay.button("island_phone_open", "smartphone", "Ver", "popup:toggle:Phone")
        elseif active_notif ~= nil then
            width = 308
            local urgent_notif = (tonumber(active_notif.urgency) or 1) >= 2
            icon = if urgent_notif then "warning" else "bell"
            summary = tostring(active_notif.summary or active_notif.body or "Notificação")
            badge_text = tostring(active_notif.app_name or "Notificação")
            badge_color = if urgent_notif then Theme.error else Theme.primary
            local notif_id = tonumber(active_notif.id)
            if not is_prev and notif_id then
                right_action_widget = Overlay.button("island_notif_invoke", "external", "Abrir", "notification:invoke:" .. tostring(notif_id), { accent = true })
            end
        elseif osd_data ~= nil and type(osd_data) == "table" then
            width = 308
            local kind = tostring(osd_data.kind or "osd")
            local val = tonumber(osd_data.value) or 0
            if kind == "volume" then
                icon = if val <= 0 then "volume_mute" elseif val < 50 then "volume_low" else "volume"
                summary = string.format("Volume: %d%%", math.floor(val))
                badge_text = "Áudio"
                badge_color = Theme.primary
            elseif kind == "brightness" then
                icon = "sun"
                summary = string.format("Brilho: %d%%", math.floor(val))
                badge_text = "Tela"
                badge_color = Theme.warning
            else
                icon = tostring(osd_data.icon or "bell")
                summary = tostring(osd_data.summary or "Ajuste")
                badge_text = tostring(osd_data.badge or "OSD")
                badge_color = Theme.primary
            end
        elseif privacy_active then
            width = 216
            icon = "mic"
            summary = "Mic / Câmera em uso"
            badge_text = "Privacidade"
            badge_color = Theme.warning
            right_action_widget = Overlay.button("island_privacy_open", "mic", "Ver", "popup:toggle:Audio")
        elseif pomodoro_active then
            width = 244
            icon = "timer"
            summary = "Pomodoro ativo"
            badge_text = "Pomodoro"
            badge_color = Theme.primary
        elseif alert ~= nil then
            width = 308
            if type(alert) == "table" then
                icon = tostring(alert.icon or "bell")
                summary = tostring(alert.summary or alert.title or "Alerta")
                badge_text = tostring(alert.badge or "Alerta")
                badge_color = if alert.urgent == true then Theme.error else Theme.warning
            else
                summary = tostring(alert)
            end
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
                    min_width = 0,
                    children = {
                        Zenith.Text({
                            id = "island_alert_summary",
                            text = summary,
                            font_size = Theme.font.body,
                            font_weight = "bold",
                            letter_spacing = -0.01,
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
                if right_action_widget ~= nil then
                    right_action_widget
                else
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
        width = 376
        -- Estado de Mídia MPRIS com cor ambiente dinâmica da capa
        if not is_prev and type(snap.art_url) == "string" and snap.art_url ~= "" then
            local cached_art = Store.get("ephemeral:media.cached_art_url", nil)
            if cached_art ~= snap.art_url then
                Store.set("ephemeral:media.cached_art_url", snap.art_url)
                local native_dom = (Zenith.Services :: any).DominantColor
                if type(native_dom) == "function" and not string.find(snap.art_url, "^https?://") then
                    native_dom(snap.art_url):andThen(function(hex: any): any
                        if type(hex) == "string" and hex ~= "" then
                            Store.set("ephemeral:media.dynamic_accent", hex)
                        end
                        return nil
                    end)
                end
            end
        end
        local dynamic_accent = if not is_prev then (Store.get("ephemeral:media.dynamic_accent", nil) or Theme.primary) else Theme.primary
        island_gradient = Theme.radial_gradient(dynamic_accent, if is_playing then (if Theme.is_dark then 0.28 else 0.18) else (if Theme.is_dark then 0.16 else 0.10), 0.15, 0.15, 0.95)
        local title_text = tostring(snap.title or "Sem título")
        local artist_text = tostring(snap.artist or "Desconhecido")
        local play_icon = if is_playing then "󰏤" else "󰐊"

        local length = tonumber(snap.length) or 0
        local raw_pos = if is_prev then 83 else tonumber(Common.service("MediaPosition"))
        local has_progress = length > 0 and raw_pos ~= nil
        local progress = if has_progress then math.max(0, math.min(1, (raw_pos or 0) / length)) else 0
        local progress_h = if (has_progress and progress > 0) then (2 + GAP) else 0

        win_height = PAD_Y + MEDIA_TOP_H + progress_h + GAP + MEDIA_BTN_H

        local art_badge: any = nil
        if type(snap.art_url) == "string" and snap.art_url ~= "" then
            art_badge = Zenith.Image({
                id = "island_media_art",
                src = snap.art_url,
                width = 32,
                height = 32,
                border_radius = Theme.radius.sm,
                object_fit = "cover",
            })
        else
            art_badge = icon_badge("music", dynamic_accent, dynamic_accent)
        end

        -- Mini Equalizer Waveform reativo (4 barras, Paridade Quickshell DynamicIsland.qml)
        local eq_bars: { any } = {}
        if is_playing then
            local spec = if is_prev then { 0.4, 0.8, 0.6, 0.3 } else (Common.service("Spectrum", 4) or {})
            for i = 1, 4 do
                local raw = if is_prev then spec[i] else (tonumber(spec[i]) or (0.25 + (i % 3) * 0.2))
                local h = math.max(3, math.min(14, math.floor(raw * 14)))
                table.insert(eq_bars, Zenith.Box({
                    width = 3,
                    height = h,
                    border_radius = Theme.radius.full,
                    background = dynamic_accent,
                }))
            end
        end

        -- Linha superior: badge de mídia, info da faixa e status play/pause com mini equalizer
        table.insert(body, Zenith.Box({
            id = "island_media_top",
            direction = "row",
            align_items = "center",
            gap = 10,
            width = "100%",
            height = MEDIA_TOP_H,
            cursor = "pointer",
            on_click = "popup:toggle:Media",
            children = {
                art_badge,
                Zenith.Box({
                    direction = "column",
                    justify_content = "center",
                    gap = 2,
                    flex_grow = 1,
                    min_width = 0,
                    children = {
                        Zenith.Text({
                            id = "island_media_title",
                            text = title_text,
                            font_size = Theme.font.body,
                            font_weight = "bold",
                            letter_spacing = -0.01,
                            color = Theme.text,
                            truncate = true,
                        }),
                        Zenith.Text({
                            id = "island_media_artist",
                            text = artist_text,
                            font_size = Theme.font.caption,
                            color = dynamic_accent,
                            truncate = true,
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    padding = { horizontal = 8, vertical = 4 },
                    background = Theme.alpha(dynamic_accent, 0.12),
                    border_radius = Theme.radius.sm,
                    children = {
                        if is_playing and #eq_bars > 0 then
                            Zenith.Box({
                                direction = "row",
                                align_items = "flex_end",
                                gap = 2,
                                height = 14,
                                children = eq_bars,
                            })
                        else
                            Zenith.Text({
                                id = "island_media_play_indicator",
                                text = play_icon,
                                font_size = Theme.font.caption,
                                color = dynamic_accent,
                            }),
                        Zenith.Text({
                            text = if is_playing then "Tocando" else "Pausado",
                            font_size = Theme.font.caption,
                            color = dynamic_accent,
                        }),
                    },
                }),
            },
        }))

        -- Mini Linha de Progresso Linear (2px, Paridade Quickshell BarMediaStatus / DynamicIsland)
        if has_progress and progress > 0 then
            table.insert(body, Zenith.Box({
                id = "island_media_progress",
                width = "100%",
                height = 2,
                border_radius = Theme.radius.full,
                background = Theme.alpha(Theme.outline, 0.25),
                children = {
                    Zenith.Box({
                        width = string.format("%d%%", math.max(2, math.floor(progress * 100))),
                        height = 2,
                        border_radius = Theme.radius.full,
                        background = dynamic_accent,
                    }),
                },
            }))
        end

        -- Linha inferior: controles de transporte
        table.insert(body, Zenith.Box({
            id = "island_media_controls",
            direction = "row",
            align_items = "center",
            gap = 8,
            width = "100%",
            height = MEDIA_BTN_H,
            children = {
                Overlay.button("island_media_prev", "󰒮", "Anterior", if is_prev then nil else "media:previous", { grow = true }),
                Overlay.button("island_media_toggle", play_icon, if is_playing then "Pausar" else "Tocar", if is_prev then nil else "media:play_pause", { accent = true, grow = true }),
                Overlay.button("island_media_next", "󰒭", "Próxima", if is_prev then nil else "media:next", { grow = true }),
            },
        }))
    else
        -- Estado Idle / Fallback
        width = 220
        win_height = PAD_Y + IDLE_CONTENT_H
        local clock_str = os.date("%H:%M")

        table.insert(body, Zenith.Box({
            id = "island_idle_row",
            direction = "row",
            align_items = "center",
            gap = 8,
            width = "100%",
            height = IDLE_CONTENT_H,
            children = {
                icon_badge("󱄅", Theme.primary, Theme.primary),
                Zenith.Box({
                    direction = "column",
                    justify_content = "center",
                    gap = 2,
                    flex_grow = 1,
                    min_width = 0,
                    children = {
                        Zenith.Text({
                            id = "island_idle_logo",
                            text = "Zenith Shell",
                            font_size = Theme.font.body,
                            font_weight = "bold",
                            color = Theme.text,
                            truncate = true,
                        }),
                        Zenith.Text({
                            text = "Pronto",
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                            truncate = true,
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    padding = { horizontal = 6, vertical = 4 },
                    background = Theme.surface_variant,
                    gradient = Theme.gradient("control"),
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.sm,
                    children = {
                        Icons.node("clock", Theme.font.body, Theme.primary),
                        Zenith.Text({
                            id = "island_idle_clock",
                            text = clock_str,
                            font_size = Theme.font.body,
                            font_weight = "semibold",
                            font_family = Theme.mono,
                            letter_spacing = -0.02,
                            color = Theme.text,
                        }),
                    },
                }),
            },
        }))
    end

    local configured_w = math.max(300, math.min(480, tonumber(Store.get("overlays.dynamic_island.width", ISLAND_WIDTH)) or ISLAND_WIDTH))
    local scale_w = configured_w / ISLAND_WIDTH
    width = math.floor(width * scale_w + 0.5)
    return Overlay.window({
        width = width,
        height = win_height,
        side = nil,
        overlay_name = "DynamicIsland",
        gradient = island_gradient,
    }, body)
end

Overlay.register("DynamicIsland", DynamicIslandOverlay)
return DynamicIslandOverlay()
