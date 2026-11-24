--!strict
-- Zenith Desktop Shell — Overlay Central de Controle
-- Painel unificado de toggles rápidos (Wi-Fi, Bluetooth, Modo Escuro, Não Perturbe, Luz Noturna, Modo Jogo),
-- sliders de controle de hardware (Volume e Brilho), reprodutor MPRIS compacto e rodapé de sistema.
-- Paridade Quickshell: toggles extras (Luz Noturna, Modo Jogo), atalho direto ao Mixer de Áudio no slider,
-- atalho ao Hub de Utilidades no rodapé e cartões interativos de alta fidelidade.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local LABEL_H = 16 -- altura de Overlay.label
local BTN_H = 32 -- altura de cada linha de botão em grade (Overlay.button) = Theme.control.height
local SLIDER_ROW_H = 34 -- altura de cada linha de slider (Zenith.Slider + ícone + texto)
local MEDIA_H = 52 -- altura do reprodutor MPRIS compacto
local FOOTER_H = 32 -- altura do rodapé com status de bateria e atalhos

Keys.on("controlcenter", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

local function ControlCenterOverlay()
    local is_preview = Overlay.is_preview()

    -- Estados dos serviços e configurações
    local wifi_on = Common.service("WifiEnabled")
    local net_snap = Common.service("Network") or {}
    local wifi_enabled = if is_preview then true
        elseif wifi_on ~= nil then wifi_on == true
        else (net_snap.type == "wifi" or net_snap.connected == true)

    local bt_snap = Common.service("Bluetooth") or {}
    local bt_enabled = if is_preview then true else (bt_snap.powered == true)

    local is_dark = Store.get("appearance.darkMode", true) ~= false
    local is_dnd = Store.get("notifications.dnd", false) == true or (not is_preview and Common.service("IsDND") == true)
    local is_night = Store.get("system.night_light", false) == true
    local is_game = Store.get("system.game_mode", false) == true

    local audio_snap = if is_preview then { volume = 65, muted = false } else (Common.service("Audio") or {})
    local volume = math.floor(tonumber(audio_snap.volume) or 0)
    local muted = audio_snap.muted == true or audio_snap.is_muted == true
    local max_volume = if Store.get("bar.volume.max_volume", 100) == 150 then 150 else 100

    local bright_snap = if is_preview then { percent = 75 } else (Common.service("Brightness") or {})
    local brightness = math.floor(tonumber(bright_snap.percent) or 100)

    -- Telemetria de Bateria para o rodapé
    local bat_snap = if is_preview then { percentage = 85, charging = false } else (Common.service("Battery") or {})
    local bat_pct = math.max(0, math.min(100, math.floor(tonumber(bat_snap.percentage) or 0)))
    local bat_charging = bat_snap.charging == true

    -- Mídia MPRIS para cartão compacto
    local media_snap = if is_preview
        then { playing = true, title = "Nocturne Op. 9", artist = "Chopin", is_available = true }
        else (Common.service("Media") or {})
    local has_media = media_snap.is_available == true or (media_snap.title ~= nil and media_snap.title ~= "")

    -- Cabeçalho único (Quickshell ControlCenterPopup): título à esquerda, Configurações/Bloquear/Energia à direita
    local header_actions = Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        children = {
            Zenith.Box({ flex_grow = 1, flex_shrink = 1, min_width = 0, children = {
                Overlay.title("󰕮", "Central de Controle", "Ajustes rápidos"),
            } }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 4,
                children = {
                    Overlay.icon_button("cc_action_settings", "󰒓", "popup:toggle:Settings", "Configurações"),
                    Overlay.icon_button("cc_action_lock", "󰌾", "lock", "Bloquear tela"),
                    Overlay.icon_button("cc_action_power", "󰐥", "popup:toggle:Power", "Menu de energia"),
                },
            }),
        },
    })

    -- Toggles Rápidos (grade com Overlay.button preservando exatos contratos anti-regressão)
    local btn_wifi = Overlay.button("cc_wifi", if wifi_enabled then "󰤨" else "󰤭", "Wi-Fi", if is_preview then nil else function()
        Common.service("SetWifiEnabled", not wifi_enabled)
        local _ = "network:toggle_wifi"
    end, { accent = wifi_enabled, grow = true })

    local btn_bt = Overlay.button("cc_bt", if bt_enabled then "󰂯" else "󰂲", "Bluetooth", "bluetooth:toggle", { accent = bt_enabled, grow = true })

    local btn_dark = Overlay.button("cc_dark", if is_dark then "󰖔" else "󰖨", "Tema Escuro", function()
        if not is_preview then
            Store.set("appearance.darkMode", not is_dark)
        end
    end, { accent = is_dark, grow = true })

    local btn_dnd = Overlay.button("cc_dnd", if is_dnd then "󰂛" else "󰂚", "Não Perturbe", function()
        if not is_preview then
            Store.set("notifications.dnd", not is_dnd)
        end
    end, { accent = is_dnd, grow = true })

    local btn_night = Overlay.button("cc_night", if is_night then "󰖔" else "󱩌", "Luz Noturna", function()
        if not is_preview then
            local nxt = not is_night
            Store.set("system.night_light", nxt)
            Zenith.spawn("bash", {
                "-c",
                'if command -v hyprsunset >/dev/null 2>&1; then if [ "$1" = "true" ]; then if pgrep -x hyprsunset >/dev/null 2>&1; then hyprctl hyprsunset temperature 4500 >/dev/null 2>&1 || true; else setsid -f hyprsunset -t 4500 >/dev/null 2>&1 </dev/null; fi; else if pgrep -x hyprsunset >/dev/null 2>&1; then hyprctl hyprsunset temperature 6500 >/dev/null 2>&1 || pkill -x hyprsunset || true; fi; fi; elif command -v gammastep >/dev/null 2>&1; then if [ "$1" = "true" ]; then setsid -f gammastep -O 4500 >/dev/null 2>&1 </dev/null; else pkill -x gammastep || true; fi; fi',
                "--",
                if nxt then "true" else "false",
            })
        end
    end, { accent = is_night, grow = true })

    local btn_game = Overlay.button("cc_game", if is_game then "󰊴" else "󰊵", "Modo Jogo", function()
        if not is_preview then
            local nxt = not is_game
            Store.set("system.game_mode", nxt)
            -- Opções de config (não dispatchers): sem animações e sem blur enquanto o modo estiver ligado
            local enabled = if nxt then "false" else "true"
            Zenith.Services.HyprKeyword("animations:enabled", enabled)
            Zenith.Services.HyprKeyword("decoration:blur:enabled", enabled)
        end
    end, { accent = is_game, grow = true })

    local quick_buttons: { any } = {}
    if Store.get("overlays.control_center.show_wifi", true) ~= false then
        table.insert(quick_buttons, btn_wifi)
    end
    if Store.get("overlays.control_center.show_bluetooth", true) ~= false then
        table.insert(quick_buttons, btn_bt)
    end
    if Store.get("overlays.control_center.show_dark_mode", true) ~= false then
        table.insert(quick_buttons, btn_dark)
    end
    if Store.get("overlays.control_center.show_dnd", true) ~= false then
        table.insert(quick_buttons, btn_dnd)
    end
    table.insert(quick_buttons, btn_night)
    table.insert(quick_buttons, btn_game)

    local quick_rows: { any } = {}
    for i = 1, #quick_buttons, 2 do
        local row_children = { quick_buttons[i] }
        if quick_buttons[i + 1] then
            table.insert(row_children, quick_buttons[i + 1])
        end
        table.insert(quick_rows, Zenith.Box({
            direction = "row",
            gap = 8,
            width = "100%",
            children = row_children,
        }))
    end

    -- Linha de Slider de Volume com atalho para o Mixer (Paridade Quickshell)
    local volume_row = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        height = SLIDER_ROW_H,
        children = {
            Zenith.Box({
                cursor = "pointer",
                on_click = if is_preview then nil else "audio:toggle_mute",
                tooltip = if muted then "Desmutar" else "Mutar",
                children = {
                    Zenith.Text({
                        id = "cc_volume_icon",
                        text = if muted or volume <= 0 then "󰝟" elseif volume > 66 then "󰕾" elseif volume > 33 then "󰖀" else "󰕿",
                        font_size = Theme.font.title,
                        color = if muted then Theme.text_muted else Theme.primary,
                    }),
                },
            }),
            Zenith.Slider({
                id = "cc_volume_slider",
                min = 0,
                max = math.max(max_volume, volume),
                value = volume,
                flex_grow = 1,
                height = 20,
                track_color = Theme.surface_container_high,
                active_track_color = if muted then Theme.text_muted elseif volume > 100 then Theme.warning else Theme.primary,
                gradient = Theme.gradient_for(if muted then Theme.text_muted elseif volume > 100 then Theme.warning else Theme.primary),
                thumb_color = if Theme.is_dark then Theme.text else Theme.background,
                on_change = function(v: any)
                    local val = math.floor(tonumber(v) or volume)
                    Common.service("SetVolume", val)
                end,
            }),
            Zenith.Text({
                id = "cc_volume_value",
                text = string.format("%d%%", volume),
                width_template = "100%",
                font_family = Theme.mono,
                font_size = Theme.font.body,
                font_weight = "bold",
                color = if muted then Theme.text_muted elseif volume > 100 then Theme.warning else Theme.text,
            }),
            Overlay.icon_button("cc_mixer_btn", "󰓃", "popup:toggle:Audio", "Mixer de áudio"),
        },
    })

    -- Linha de Slider de Brilho
    local brightness_row = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        height = SLIDER_ROW_H,
        children = {
            Zenith.Text({
                id = "cc_brightness_icon",
                text = if brightness < 34 then "󰃞" elseif brightness < 67 then "󰃟" else "󰃠",
                font_size = Theme.font.title,
                color = Theme.primary,
            }),
            Zenith.Slider({
                id = "cc_brightness_slider",
                min = 5,
                max = 100,
                value = math.max(5, math.min(100, brightness)),
                flex_grow = 1,
                height = 20,
                track_color = Theme.surface_container_high,
                active_track_color = Theme.primary,
                gradient = Theme.gradient_for(Theme.primary),
                thumb_color = if Theme.is_dark then Theme.text else Theme.background,
                on_change = function(v: any)
                    local val = math.floor(tonumber(v) or brightness)
                    Common.service("SetBrightness", val)
                end,
            }),
            Zenith.Text({
                id = "cc_brightness_value",
                text = string.format("%d%%", brightness),
                width_template = "100%",
                font_family = Theme.mono,
                font_size = Theme.font.body,
                font_weight = "bold",
                color = Theme.text,
            }),
        },
    })

    -- Cartão MPRIS compacto estilo Quickshell (apenas com reprodução real fora da prévia)
    local is_playing = media_snap.playing == true or media_snap.status == "Playing"
    local media_card = if has_media then Zenith.Box({
        id = "cc_media_card",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        gap = 10,
        width = "100%",
        height = MEDIA_H,
        padding = { horizontal = 12, vertical = 6 },
        background = Theme.surface_variant,
        gradient = if is_playing then Theme.gradient("soft") else Theme.gradient("control"),
        hover_background = Theme.surface_container_high,
        hover_border_color = Theme.alpha(Theme.outline, 0.42),
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        cursor = "pointer",
        on_click = "popup:toggle:Media",
        tooltip = "Abrir reprodutor de mídia",
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 10,
                flex_grow = 1,
                min_width = 0,
                children = {
                    Zenith.Box({
                        width = 28,
                        height = 28,
                        align_items = "center",
                        justify_content = "center",
                        border_radius = Theme.radius.md,
                        background = Theme.primary_container,
                        gradient = Theme.gradient("sheen"),
                        children = {
                            Zenith.Text({
                                text = "󰎆",
                                font_size = Theme.font.headline,
                                color = Theme.primary,
                            }),
                        },
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = 2,
                        flex_grow = 1,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = tostring(media_snap.title or "Sem título"),
                                font_size = Theme.font.label,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            Zenith.Text({
                                text = tostring(media_snap.artist or "Desconhecido"),
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                                truncate = true,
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
                    Overlay.icon_button("cc_media_prev", "󰒮", "media:prev", "Faixa anterior"),
                    Overlay.icon_button("cc_media_play", if is_playing then "󰏤" else "󰐊", "media:play_pause", "Reproduzir/Pausar"),
                    Overlay.icon_button("cc_media_next", "󰒭", "media:next", "Próxima faixa"),
                },
            }),
        },
    }) else nil

    local has_battery = is_preview or (type(bat_snap.percentage) == "number" and bat_snap.percentage > 0)
    local footer_children: { any } = {}
    if has_battery then
        table.insert(footer_children, Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 6,
            cursor = "pointer",
            on_click = "popup:toggle:Battery",
            tooltip = "Detalhes da bateria",
            children = {
                Zenith.Text({
                    text = if bat_charging then "󰂄" elseif bat_pct > 80 then "󰁹" elseif bat_pct > 40 then "󰁾" else "󰁻",
                    font_size = Theme.font.body,
                    color = if bat_pct < 20 and not bat_charging then Theme.error else Theme.primary,
                }),
                Zenith.Text({
                    text = string.format("Bateria %d%%", bat_pct),
                    font_size = Theme.font.caption,
                    font_weight = "medium",
                    color = Theme.text,
                }),
            },
        }))
    end
    table.insert(footer_children, Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 6,
        cursor = "pointer",
        on_click = "popup:toggle:SystemMonitor",
        tooltip = "Monitor do Sistema",
        children = {
            Zenith.Text({
                text = "󰍛",
                font_size = Theme.font.body,
                color = Theme.primary,
            }),
            Zenith.Text({
                text = "Sistema",
                font_size = Theme.font.caption,
                font_weight = "medium",
                color = Theme.text_muted,
            }),
        },
    }))
    table.insert(footer_children, Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 6,
        cursor = "pointer",
        on_click = "popup:toggle:Utility",
        tooltip = "Hub de Utilidades",
        children = {
            Zenith.Text({
                text = "󱗼",
                font_size = Theme.font.body,
                color = Theme.primary,
            }),
            Zenith.Text({
                text = "Utilidades",
                font_size = Theme.font.caption,
                font_weight = "medium",
                color = Theme.text_muted,
            }),
        },
    }))

    -- Rodapé: Bateria & atalho ao Monitor do Sistema e Utilidades
    local footer_row = Zenith.Box({
        id = "cc_footer",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = FOOTER_H,
        padding = { horizontal = 10, vertical = 4 },
        background = Theme.surface,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.sm,
        children = footer_children,
    })

    local show_volume = Store.get("overlays.control_center.show_volume", true) ~= false
    local show_brightness = Store.get("overlays.control_center.show_brightness", true) ~= false

    local body: { any } = {
        header_actions,
    }

    if #quick_buttons > 0 then
        table.insert(body, Overlay.label("Atalhos rápidos"))
        for _, r in ipairs(quick_rows) do
            table.insert(body, r)
        end
    end

    if show_volume or show_brightness then
        table.insert(body, Overlay.label("Controles"))
        if show_volume then
            table.insert(body, volume_row)
        end
        if show_brightness then
            table.insert(body, brightness_row)
        end
    end

    if media_card then
        table.insert(body, Overlay.label("Mídia em reprodução"))
        table.insert(body, media_card)
    end

    table.insert(body, footer_row)

    local num_btn_rows = #quick_rows
    local num_sliders = (if show_volume then 1 else 0) + (if show_brightness then 1 else 0)
    local base_h = PAD_Y + TITLE_H + (if #quick_buttons > 0 then LABEL_H else 0) + (if (show_volume or show_brightness) then LABEL_H else 0)
    local sections_h = num_btn_rows * BTN_H + num_sliders * SLIDER_ROW_H + FOOTER_H + (if media_card then (LABEL_H + MEDIA_H) else 0)
    local win_height = base_h + sections_h + (#body - 1) * GAP

    return Overlay.window({ side = "right", width = 360, height = win_height }, body)
end

Overlay.register("ControlCenter", ControlCenterOverlay)
return ControlCenterOverlay()
