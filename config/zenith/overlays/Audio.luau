--!strict
-- Zenith Desktop Shell — Overlay Áudio (mixer)
-- Volume do sink padrão (slider + mudo + rolagem) e troca de dispositivo de saída (PipeWire/WirePlumber).
-- Teto do slider e passo da rolagem seguem a página Volume (bar.volume.max_volume / scroll_step).

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local LIST_GAP = 8 -- gap interno entre itens de Overlay.list
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local SLIDER_ROW_H = 34 -- altura da linha do slider (botão mudo Overlay.button)
local LABEL_H = 16 -- altura de Overlay.label
local SINK_ITEM_H = 34 -- altura de cada item de saída (Overlay.button)
local EMPTY_H = 46 -- altura de Overlay.empty

-- Lê o volume no momento do evento (rolagens consecutivas somam)
local function step_volume(delta: number, max_volume: number)
    local current = tonumber((Common.service("Audio") or {}).volume) or 0
    Common.service("SetVolume", math.floor(math.max(0, math.min(max_volume, current + delta))))
end

Keys.on("audio", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    if mods and mods.input then
        return nil
    end
    if key == "m" then
        Common.service("ToggleMute")
        return true
    elseif key == "+" or key == "=" then
        local max_volume = if Store.get("bar.volume.max_volume", 100) == 150 then 150 else 100
        step_volume(5, max_volume)
        return true
    elseif key == "-" then
        local max_volume = if Store.get("bar.volume.max_volume", 100) == 150 then 150 else 100
        step_volume(-5, max_volume)
        return true
    end
    return nil
end)

local function AudioOverlay()
    local snap = Common.service("Audio") or {}
    local volume = math.floor(tonumber(snap.volume) or 0)
    local muted = snap.muted == true or snap.is_muted == true
    local sinks = Common.service("AudioSinks")
    local max_volume = if Store.get("bar.volume.max_volume", 100) == 150 then 150 else 100
    local step = math.max(1, math.min(20, tonumber(Store.get("bar.volume.scroll_step", 5)) or 5))

    local sink_rows: { any } = {}
    if type(sinks) == "table" then
        for i, sink in ipairs(sinks) do
            local is_default = sink.is_default == true
            table.insert(sink_rows, Overlay.button("audio_sink_" .. tostring(i), if is_default then "󰓃" else "󰕾",
                Strings.truncate(tostring(sink.name or ("Saída " .. tostring(i))), 34),
                "audio:set_sink:" .. tostring(sink.id), { accent = is_default }))
        end
    end

    local body: { any } = {
        Overlay.title("󰕾", "Áudio", if muted then "Saída silenciada" else string.format("Volume %d%%", volume)),
        Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 10,
            width = "100%",
            on_scroll_up = function() step_volume(step, max_volume) end,
            on_scroll_down = function() step_volume(-step, max_volume) end,
            children = {
            Overlay.button("audio_mute", if muted then "󰝟" else "󰕾", "", "audio:toggle_mute", { accent = muted }),
            Zenith.Slider({
                id = "audio_volume_slider",
                min = 0,
                max = math.max(max_volume, volume),
                value = volume,
                flex_grow = 1,
                height = 20,
                track_color = Theme.surface_container_high,
                active_track_color = if muted then Theme.text_muted elseif volume > 100 then Theme.warning else Theme.primary,
                thumb_color = Theme.text,
                on_change = function(v: any)
                    Common.service("SetVolume", math.floor(tonumber(v) or volume))
                end,
            }),
            Zenith.Text({
                id = "audio_volume_value",
                text = if muted then "Mudo" else string.format("%d%%", volume),
                width = 40,
                font_size = Theme.font.body,
                font_weight = "bold",
                color = if muted then Theme.text_muted elseif volume > 100 then Theme.warning else Theme.text,
            }),
        } }),
        Overlay.label("Dispositivo de saída"),
    }
    local base_h = PAD_Y + TITLE_H + SLIDER_ROW_H + LABEL_H + 3 * GAP
    local win_height = 0
    if #sink_rows == 0 then
        table.insert(body, Overlay.empty("󰓄", "Nenhuma saída detectada (wpctl status)"))
        win_height = base_h + EMPTY_H
    else
        table.insert(body, Overlay.list("audio_sinks_list", sink_rows))
        local visible_rows = math.min(6, #sink_rows)
        local list_h = visible_rows * SINK_ITEM_H + (visible_rows - 1) * LIST_GAP
        win_height = base_h + list_h
    end
    return Overlay.window({ side = "right", width = 360, height = win_height }, body)
end

Overlay.register("Audio", AudioOverlay)
return AudioOverlay()
