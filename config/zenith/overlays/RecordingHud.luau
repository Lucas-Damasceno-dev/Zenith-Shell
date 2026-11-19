--!strict
-- Zenith Desktop Shell — HUD Flutuante de Gravação de Tela (Recording HUD)
-- Barra/pílula flutuante exibida durante a gravação de tela, com cronômetro decorrido,
-- status de gravação (REC/PAUSADO), controles de pausa/retomada, toggle de microfone,
-- botão de finalizar gravação e alternância para modo colapsado (paridade Quickshell RecordingHudOverlay).

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")

Keys.on("recordinghud", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

local function RecordingHudOverlay()
    local is_preview = Overlay.is_preview()

    local collapsed = Store.get("ephemeral:recording_hud.collapsed", false) == true
    local is_paused = not is_preview and (Store.get("ephemeral:recording.paused", false) == true)
    local mic_enabled = if is_preview then true else (Store.get("ephemeral:recording.mic", false) == true)
    local mode = tostring(Store.get("bar.recorder.mode", "fullscreen"))
    local mode_label = if mode == "region" then "REG" elseif mode == "gif" then "GIF" else "FULL"
    local duration_label = if is_preview then "01:24" else tostring(Store.get("ephemeral:recording.duration_label", "00:00"))

    local status_color = if is_paused then Theme.warning else Theme.error
    local status_text = if is_paused then "PAUSADO" else "REC"

    -- Modo Colapsado: Pílula compacta com ponto vermelho, tempo e botão expandir
    if collapsed then
        local collapsed_content = Zenith.Box({
            id = "recording_hud_collapsed_content",
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            gap = 8,
            width = "100%",
            height = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Zenith.Text({
                            id = "recording_hud_dot",
                            text = "󰑊",
                            font_size = Theme.font.label,
                            color = status_color,
                        }),
                        Zenith.Text({
                            id = "recording_hud_collapsed_timer",
                            text = duration_label,
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            font_family = Theme.mono,
                            width_template = "00:00:00",
                            color = Theme.text,
                        }),
                    },
                }),
                Zenith.Box({
                    id = "recording_hud_expand_btn",
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    width = 22,
                    height = 22,
                    background = Theme.surface_variant,
                    border_radius = Theme.radius.full,
                    border_width = 1,
                    border_color = Theme.hairline,
                    hover_border_color = Theme.alpha(Theme.outline, 0.42),
                    hover_background = Theme.hover,
                    cursor = "pointer",
                    on_click = function()
                        Store.set("ephemeral:recording_hud.collapsed", false)
                    end,
                    children = {
                        Zenith.Text({
                            text = "󰅃",
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                        }),
                    },
                }),
            },
        })

        return Overlay.window({
            side = "center",
            width = 150,
            height = 42,
            keyboard = "none",
            overlay_name = "RecordingHud",
        }, { collapsed_content })
    end

    -- Modo Expandido: Barra completa
    -- 1. Seção de Status (Ponto indicador + Badge REC/PAUSADO + Modo)
    local status_section = Zenith.Box({
        id = "recording_hud_status_section",
        direction = "row",
        align_items = "center",
        gap = 6,
        children = {
            Zenith.Text({
                id = "recording_hud_indicator_icon",
                text = "󰑊",
                font_size = Theme.font.title,
                color = status_color,
            }),
            Zenith.Text({
                id = "recording_hud_badge",
                text = status_text,
                font_size = Theme.font.label,
                font_weight = "bold",
                color = status_color,
            }),
            Zenith.Box({
                id = "recording_hud_mode_tag",
                direction = "row",
                align_items = "center",
                padding = { horizontal = 6, vertical = 2 },
                background = Theme.surface_variant,
                border_radius = Theme.radius.xs,
                children = {
                    Zenith.Text({
                        text = mode_label,
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.text_muted,
                    }),
                },
            }),
        },
    })

    -- Divisor vertical
    local function divider(id: string)
        return Zenith.Box({
            id = id,
            width = 1,
            height = 18,
            background = Theme.hairline,
        })
    end

    -- 2. Seção do Cronômetro
    local timer_section = Zenith.Box({
        id = "recording_hud_timer_section",
        direction = "row",
        align_items = "center",
        children = {
            Zenith.Text({
                id = "recording_hud_timer_text",
                text = duration_label,
                font_size = Theme.font.body,
                font_weight = "bold",
                font_family = Theme.mono,
                width_template = "00:00:00",
                color = Theme.text,
            }),
        },
    })

    -- 3. Seção de Controles de Ação
    local pause_action = if is_preview then nil else function()
        local currently_paused = Store.get("ephemeral:recording.paused", false) == true
        Store.set("ephemeral:recording.paused", not currently_paused)
        Zenith.spawn("pkill", { if currently_paused then "-CONT" else "-STOP", "wf-recorder" })
    end

    local mic_action = if is_preview then nil else function()
        local cur_mic = Store.get("ephemeral:recording.mic", false) == true
        Store.set("ephemeral:recording.mic", not cur_mic)
        Zenith.Services.ToggleSourceMute()
    end

    local stop_action = if is_preview then nil else function()
        Zenith.action("record:toggle")
        Zenith.action("popup:close")
    end

    local controls_section = Zenith.Box({
        id = "recording_hud_controls_section",
        direction = "row",
        align_items = "center",
        gap = 6,
        children = {
            -- Botão Pausar / Retomar
            Zenith.Box({
                id = "recording_hud_pause_btn",
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = 28,
                height = 28,
                background = if is_paused then Theme.primary_container else Theme.surface_variant,
                border_radius = Theme.radius.full,
                border_width = 1,
                border_color = if is_paused then Theme.warning else Theme.hairline,
                hover_border_color = if is_paused then nil else Theme.alpha(Theme.outline, 0.42),
                hover_background = Theme.hover,
                cursor = "pointer",
                on_click = pause_action,
                children = {
                    Zenith.Text({
                        text = if is_paused then "󰐊" else "󰏤",
                        font_size = Theme.font.label,
                        color = if is_paused then Theme.warning else Theme.text,
                    }),
                },
            }),
            -- Botão Microfone
            Zenith.Box({
                id = "recording_hud_mic_btn",
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = 28,
                height = 28,
                background = if mic_enabled then Theme.primary_container else Theme.surface_variant,
                border_radius = Theme.radius.full,
                border_width = 1,
                border_color = if mic_enabled then Theme.primary else Theme.hairline,
                hover_border_color = if mic_enabled then nil else Theme.alpha(Theme.outline, 0.42),
                hover_background = Theme.hover,
                cursor = "pointer",
                on_click = mic_action,
                children = {
                    Zenith.Text({
                        text = if mic_enabled then "󰍬" else "󰍭",
                        font_size = Theme.font.label,
                        color = if mic_enabled then Theme.primary else Theme.text_muted,
                    }),
                },
            }),
            -- Botão Finalizar (Stop pill vermelho)
            Zenith.Box({
                id = "recording_hud_stop_btn",
                direction = "row",
                align_items = "center",
                justify_content = "center",
                gap = 5,
                height = 28,
                padding = { horizontal = 10, vertical = 2 },
                background = Theme.error,
                border_radius = Theme.radius.full,
                hover_background = Theme.alpha(Theme.error, 0.85),
                cursor = "pointer",
                on_click = stop_action,
                children = {
                    Zenith.Text({
                        text = "󰓛",
                        font_size = Theme.font.caption,
                        color = Theme.on_primary,
                    }),
                    Zenith.Text({
                        text = "Finalizar",
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.on_primary,
                    }),
                },
            }),
            -- Botão Colapsar
            Zenith.Box({
                id = "recording_hud_collapse_btn",
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = 24,
                height = 24,
                background = Theme.surface_variant,
                border_radius = Theme.radius.full,
                border_width = 1,
                border_color = Theme.hairline,
                hover_border_color = Theme.alpha(Theme.outline, 0.42),
                hover_background = Theme.hover,
                cursor = "pointer",
                on_click = function()
                    Store.set("ephemeral:recording_hud.collapsed", true)
                end,
                children = {
                    Zenith.Text({
                        text = "󰅀",
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }),
                },
            }),
        },
    })

    local expanded_bar = Zenith.Box({
        id = "recording_hud_expanded_content",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        gap = 10,
        width = "100%",
        height = "100%",
        children = {
            status_section,
            divider("recording_hud_div_1"),
            timer_section,
            divider("recording_hud_div_2"),
            controls_section,
        },
    })

    return Overlay.window({
        side = "center",
        width = 410,
        height = 46,
        keyboard = "none",
        overlay_name = "RecordingHud",
    }, { expanded_bar })
end

Overlay.register("RecordingHud", RecordingHudOverlay)
return RecordingHudOverlay()
