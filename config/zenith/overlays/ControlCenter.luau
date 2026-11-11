--!strict
-- Zenith Desktop Shell — Overlay Central de Controle
-- Painel unificado de toggles rápidos (Wi-Fi, Bluetooth, Modo Escuro, Não Perturbe)
-- e sliders de controle de hardware (Volume e Brilho).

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
local BTN_H = 34 -- altura de cada linha de botão em grade (Overlay.button)
local SLIDER_ROW_H = 34 -- altura de cada linha de slider (Zenith.Slider + ícone + texto)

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

    local audio_snap = if is_preview then { volume = 65, muted = false } else (Common.service("Audio") or {})
    local volume = math.floor(tonumber(audio_snap.volume) or 0)
    local muted = audio_snap.muted == true or audio_snap.is_muted == true
    local max_volume = if Store.get("bar.volume.max_volume", 100) == 150 then 150 else 100

    local bright_snap = if is_preview then { percent = 75 } else (Common.service("Brightness") or {})
    local brightness = math.floor(tonumber(bright_snap.percent) or 100)

    -- Toggles Rápidos (grade 2x2 com Overlay.button)
    local row_toggles_1 = Zenith.Box({
        direction = "row",
        gap = 8,
        width = "100%",
        children = {
            Overlay.button("cc_wifi", if wifi_enabled then "󰤨" else "󰤭", "Wi-Fi", "network:toggle_wifi", { accent = wifi_enabled, grow = true }),
            Overlay.button("cc_bt", if bt_enabled then "󰂯" else "󰂲", "Bluetooth", "bluetooth:toggle", { accent = bt_enabled, grow = true }),
        },
    })

    local row_toggles_2 = Zenith.Box({
        direction = "row",
        gap = 8,
        width = "100%",
        children = {
            Overlay.button("cc_dark", if is_dark then "󰖔" else "󰖨", "Tema Escuro", function()
                if not is_preview then
                    Store.set("appearance.darkMode", not is_dark)
                end
            end, { accent = is_dark, grow = true }),
            Overlay.button("cc_dnd", if is_dnd then "󰂛" else "󰂚", "Não Perturbe", function()
                if not is_preview then
                    Store.set("notifications.dnd", not is_dnd)
                end
            end, { accent = is_dnd, grow = true }),
        },
    })

    -- Linha de Slider de Volume
    local volume_row = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        height = SLIDER_ROW_H,
        children = {
            Zenith.Text({
                id = "cc_volume_icon",
                text = if muted or volume <= 0 then "󰝟" else "󰕾",
                font_size = Theme.font.title,
                color = if muted then Theme.text_muted else Theme.primary,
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
                thumb_color = Theme.text,
                on_change = function(v: any)
                    local val = math.floor(tonumber(v) or volume)
                    Common.service("SetVolume", val)
                end,
            }),
            Zenith.Text({
                id = "cc_volume_value",
                text = string.format("%d%%", volume),
                font_size = Theme.font.body,
                font_weight = "bold",
                color = if muted then Theme.text_muted elseif volume > 100 then Theme.warning else Theme.text,
            }),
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
                thumb_color = Theme.text,
                on_change = function(v: any)
                    local val = math.floor(tonumber(v) or brightness)
                    Common.service("SetBrightness", val)
                end,
            }),
            Zenith.Text({
                id = "cc_brightness_value",
                text = string.format("%d%%", brightness),
                font_size = Theme.font.body,
                font_weight = "bold",
                color = Theme.text,
            }),
        },
    })

    local body: { any } = {
        Overlay.title("󰕮", "Central de Controle", "Ajustes rápidos"),
        Overlay.label("Atalhos rápidos"),
        row_toggles_1,
        row_toggles_2,
        Overlay.label("Controles"),
        volume_row,
        brightness_row,
    }

    local base_h = PAD_Y + TITLE_H + 2 * LABEL_H
    local sections_h = 2 * BTN_H + 2 * SLIDER_ROW_H
    local win_height = base_h + sections_h + 6 * GAP

    return Overlay.window({ side = "right", width = 360, height = win_height }, body)
end

Overlay.register("ControlCenter", ControlCenterOverlay)
return ControlCenterOverlay()
