--!strict
-- Zenith Desktop Shell — Overlay Áudio (mixer)
-- Volume do sink padrão (slider + mudo) e troca de dispositivo de saída (PipeWire/WirePlumber).

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local function AudioOverlay()
    local snap = Common.service("Audio") or {}
    local volume = math.floor(tonumber(snap.volume) or 0)
    local muted = snap.muted == true or snap.is_muted == true
    local sinks = Common.service("AudioSinks")

    local sink_rows: { any } = {}
    if type(sinks) == "table" then
        for i, sink in ipairs(sinks) do
            if i > 6 then
                break
            end
            local is_default = sink.is_default == true
            table.insert(sink_rows, Overlay.button("audio_sink_" .. tostring(i), if is_default then "󰓃" else "󰕾",
                Strings.truncate(tostring(sink.name or ("Saída " .. tostring(i))), 34),
                "audio:set_sink:" .. tostring(sink.id), { accent = is_default }))
        end
    end

    local body: { any } = {
        Overlay.title("󰕾", "Áudio", if muted then "Saída silenciada" else string.format("Volume %d%%", volume)),
        Zenith.Box({ direction = "row", align_items = "center", gap = 10, width = "100%", children = {
            Overlay.button("audio_mute", if muted then "󰝟" else "󰕾", if muted then "Ativar" else "Mudo", "audio:toggle_mute", { accent = muted }),
            Zenith.Slider({
                id = "audio_volume_slider",
                min = 0,
                max = 150,
                value = volume,
                width = 220,
                track_color = Theme.surface_container_high,
                active_track_color = if muted then Theme.text_muted elseif volume > 100 then Theme.warning else Theme.primary,
                thumb_color = Theme.text,
                on_change = function(v: any)
                    Common.service("SetVolume", math.floor(tonumber(v) or volume))
                end,
            }),
        } }),
        Overlay.label("Dispositivo de saída"),
    }
    if #sink_rows == 0 then
        table.insert(body, Overlay.empty("󰓄", "Nenhuma saída detectada (wpctl status)"))
    end
    for _, row in ipairs(sink_rows) do
        table.insert(body, row)
    end
    return Overlay.window({ side = "right", width = 360, height = 118 + math.max(1, #sink_rows) * 44 }, body)
end

return AudioOverlay()
