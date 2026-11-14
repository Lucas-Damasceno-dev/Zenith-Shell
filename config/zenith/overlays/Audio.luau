--!strict
-- Zenith Desktop Shell — Overlay Áudio (mixer & dispositivos)
-- Controle de volume mestre (saída), microfone (entrada), troca de dispositivos (PipeWire/WirePlumber)
-- e mixer de aplicativos via pactl por argumentos (sem shell).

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
local TAB_H = 30 -- altura da barra de abas
local SLIDER_ROW_H = 34 -- altura da linha do slider (botão mudo Overlay.button)
local LABEL_H = 16 -- altura de Overlay.label
local SINK_ITEM_H = 34 -- altura de cada item de saída (Overlay.button)
local EMPTY_H = 46 -- altura de Overlay.empty

type AudioTab = "all" | "sink" | "source" | "mixer"

local TABS: { { id: AudioTab, label: string, icon: string } } = {
    { id = "all", label = "Tudo", icon = "󰓃" },
    { id = "sink", label = "Saída", icon = "󰕾" },
    { id = "source", label = "Entrada", icon = "󰍬" },
    { id = "mixer", label = "Mixer", icon = "󰓄" },
}

-- Amostras isoladas estritamente para o modo de prévia (Overlay.is_preview)
local SAMPLE_APPS = {
    { id = 42, name = "Firefox", volume = 85, muted = false },
    { id = 55, name = "Spotify", volume = 70, muted = false },
    { id = 68, name = "Discord", volume = 90, muted = false },
}

type StreamItem = {
    id: number,
    name: string,
    volume: number,
    muted: boolean,
}

local function parse_sink_inputs(text: string): { StreamItem }
    local result: { StreamItem } = {}
    if type(text) ~= "string" or text == "" then
        return result
    end

    local pos = 1
    while true do
        local idx_start, idx_end = string.find(text, '"index":', pos, true)
        if not idx_start or not idx_end then
            break
        end
        local next_start = string.find(text, '"index":', idx_end + 1, true)
        local chunk_end = #text
        if next_start then
            chunk_end = next_start - 1
            pos = next_start
        else
            pos = #text + 1
        end
        local chunk = string.sub(text, idx_end + 1, chunk_end)

        local id_str = string.match(chunk, "^%s*(%d+)")
        if id_str then
            local id = tonumber(id_str) or 0
            local mute_str = string.match(chunk, '"mute":%s*(%a+)')
            local muted = mute_str == "true"
            local app_name = string.match(chunk, '"application%.name":%s*"([^"]+)"')
                or string.match(chunk, '"media%.name":%s*"([^"]+)"')
                or ("Stream " .. tostring(id))
            local vol_str = string.match(chunk, '"value_percent":%s*"?(%d+)%%?')
            local vol = tonumber(vol_str) or 100
            table.insert(result, { id = id, name = app_name, volume = vol, muted = muted })
        end
    end
    return result
end

local function refresh_sink_inputs()
    if Overlay.is_preview() then
        return
    end
    local now = os.time()
    local last_ts = tonumber(Store.get("ephemeral:audio.inputs_ts", 0)) or 0
    if now - last_ts < 2 then
        return
    end
    Store.set("ephemeral:audio.inputs_ts", now)
    local p = Zenith.spawn("pactl", { "-f", "json", "list", "sink-inputs" }, 2000)
    p:andThen(function(res: any): any
        local stdout = if type(res) == "table" and type(res.stdout) == "string" then res.stdout else ""
        if stdout ~= "" then
            local parsed = parse_sink_inputs(stdout)
            Store.set("ephemeral:audio.sink_inputs", parsed)
        end
        return nil
    end)
end

-- Lê o volume no momento do evento (rolagens consecutivas somam)
local function step_volume(delta: number, max_volume: number)
    local current = tonumber((Common.service("Audio") or {}).volume) or 0
    Common.service("SetVolume", math.floor(math.max(0, math.min(max_volume, current + delta))))
end

local function cycle_tab(delta: number)
    local cur = tostring(Store.get("ui.audio.tab", "all"))
    local cur_idx = 1
    for i, t in ipairs(TABS) do
        if t.id == cur then
            cur_idx = i
            break
        end
    end
    local next_idx = ((cur_idx - 1 + delta) % #TABS + #TABS) % #TABS + 1
    Store.set("ui.audio.tab", TABS[next_idx].id)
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
    elseif key == "Tab" or key == "tab" then
        cycle_tab(if mods and mods.shift then -1 else 1)
        return true
    end
    return nil
end)

local function AudioOverlay()
    local is_preview = Overlay.is_preview()
    local snap = if is_preview then { volume = 68, muted = false, default_sink = "Fones de Ouvido" } else (Common.service("Audio") or {})
    local volume = math.floor(tonumber(snap.volume) or 0)
    local muted = snap.muted == true or snap.is_muted == true
    local sinks = if is_preview
        then {
            { id = 1, name = "Alto-falantes Integrados", is_default = false },
            { id = 2, name = "Fones de Ouvido (Jack 3.5mm)", is_default = true },
            { id = 3, name = "Saída Digital HDMI/DisplayPort", is_default = false },
        }
        else Common.service("AudioSinks")
    local max_volume = if Store.get("bar.volume.max_volume", 100) == 150 then 150 else 100
    local step = math.max(1, math.min(20, tonumber(Store.get("bar.volume.scroll_step", 5)) or 5))

    -- Aba ativa: "all" | "sink" | "source" | "mixer"
    local active_tab: AudioTab = if is_preview then "all" else (Store.get("ui.audio.tab", "all") :: any)
    if active_tab ~= "all" and active_tab ~= "sink" and active_tab ~= "source" and active_tab ~= "mixer" then
        active_tab = "all"
    end

    -- Microfone (Entrada)
    local mic_volume = math.floor(tonumber(Store.get("audio.source.volume", 75)) or 75)
    local mic_muted = Store.get("audio.source.muted", false) == true

    -- Lista de dispositivos de saída (Sinks)
    local sink_rows: { any } = {}
    if type(sinks) == "table" then
        for i, sink in ipairs(sinks) do
            local is_default = sink.is_default == true
            table.insert(sink_rows, Overlay.button("audio_sink_" .. tostring(i), if is_default then "󰓃" else "󰕾",
                Strings.truncate(tostring(sink.name or ("Saída " .. tostring(i))), 34),
                if is_preview then nil else "audio:set_sink:" .. tostring(sink.id), { accent = is_default }))
        end
    end

    -- Barra de abas horizontais
    local tab_chips: { any } = {}
    for _, tab in ipairs(TABS) do
        local is_sel = active_tab == tab.id
        table.insert(tab_chips, Zenith.Box({
            id = "audio_tab_" .. tab.id,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 4,
            flex_grow = 1,
            flex_basis = 0,
            height = TAB_H,
            background = if is_sel then Theme.primary_container else Theme.surface_variant,
            border_width = 1,
            border_color = if is_sel then Theme.primary else Theme.border,
            border_radius = Theme.radius.sm,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.audio.tab", tab.id)
            end,
            children = {
                Zenith.Text({
                    text = tab.icon,
                    font_size = Theme.font.caption,
                    color = if is_sel then Theme.primary else Theme.text_muted,
                }),
                Zenith.Text({
                    text = tab.label,
                    font_size = Theme.font.caption,
                    font_weight = if is_sel then "bold" else "normal",
                    color = if is_sel then Theme.primary else Theme.text,
                }),
            },
        }))
    end

    local tab_bar = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 6,
        width = "100%",
        children = tab_chips,
    })

    -- Seção de Volume de Saída
    local sink_slider_box = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        on_scroll_up = function() step_volume(step, max_volume) end,
        on_scroll_down = function() step_volume(-step, max_volume) end,
        children = {
            Overlay.button("audio_mute", if muted then "󰝟" else "󰕾", "", if is_preview then nil else "audio:toggle_mute", { accent = muted }),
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
        },
    })

    -- Seção de Microfone (Entrada)
    local source_slider_box = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        children = {
            Overlay.button("audio_source_mute", if mic_muted then "󰍭" else "󰍬", "", function()
                local new_muted = not mic_muted
                Store.set("audio.source.muted", new_muted)
                if not is_preview then
                    Zenith.spawn("wpctl", { "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle" }, 3000)
                end
            end, { accent = mic_muted }),
            Zenith.Slider({
                id = "audio_source_slider",
                min = 0,
                max = 100,
                value = mic_volume,
                flex_grow = 1,
                height = 20,
                track_color = Theme.surface_container_high,
                active_track_color = if mic_muted then Theme.text_muted else Theme.primary,
                thumb_color = Theme.text,
                on_change = function(v: any)
                    local val = math.floor(tonumber(v) or mic_volume)
                    Store.set("audio.source.volume", val)
                    if not is_preview then
                        Zenith.spawn("wpctl", { "set-volume", "@DEFAULT_AUDIO_SOURCE@", string.format("%.2f", val / 100) }, 3000)
                    end
                end,
            }),
            Zenith.Text({
                id = "audio_source_value",
                text = if mic_muted then "Mudo" else string.format("%d%%", mic_volume),
                width = 40,
                font_size = Theme.font.body,
                font_weight = "bold",
                color = if mic_muted then Theme.text_muted else Theme.text,
            }),
        },
    })

    local show_sink = active_tab == "all" or active_tab == "sink"
    local show_source = active_tab == "all" or active_tab == "source"
    local show_mixer = active_tab == "all" or active_tab == "mixer"

    -- Seção Mixer de Aplicativos reais via pactl
    local mixer_rows: { any } = {}
    if show_mixer then
        refresh_sink_inputs()
    end
    local raw_streams: { any } = if is_preview
        then SAMPLE_APPS
        else (Store.get("ephemeral:audio.sink_inputs", {}) :: any)
    local streams: { StreamItem } = if type(raw_streams) == "table" then raw_streams else {}

    for _, app in ipairs(streams) do
        local app_id = tostring(app.id)
        table.insert(mixer_rows, Zenith.Box({
            id = "audio_app_" .. app_id,
            direction = "row",
            align_items = "center",
            gap = 8,
            width = "100%",
            height = 32,
            padding = { horizontal = 8, vertical = 2 },
            background = Theme.surface_variant,
            border_radius = Theme.radius.sm,
            children = {
                Overlay.button("audio_app_mute_" .. app_id, if app.muted then "󰝟" else "󰕾", "", function()
                    if not is_preview then
                        Zenith.spawn("pactl", { "set-sink-input-mute", app_id, "toggle" }, 2000)
                    end
                end, { accent = app.muted }),
                Zenith.Text({ text = app.name, width = 85, font_size = Theme.font.caption, font_weight = "medium", color = Theme.text, truncate = true }),
                Zenith.Slider({
                    id = "audio_app_slider_" .. app_id,
                    min = 0,
                    max = 100,
                    value = app.volume,
                    flex_grow = 1,
                    height = 16,
                    track_color = Theme.surface_container_high,
                    active_track_color = if app.muted then Theme.text_muted else Theme.primary,
                    thumb_color = Theme.text,
                    on_change = function(v: any)
                        local val = math.floor(tonumber(v) or app.volume)
                        if not is_preview then
                            Zenith.spawn("pactl", { "set-sink-input-volume", app_id, tostring(val) .. "%" }, 2000)
                        end
                    end,
                }),
                Zenith.Text({ text = string.format("%d%%", app.volume), font_size = Theme.font.caption, color = Theme.text_muted }),
            },
        }))
    end

    local body: { any } = {
        Overlay.title("󰕾", "Áudio", if muted then "Saída silenciada" else string.format("Volume %d%%", volume)),
        tab_bar,
    }

    local dynamic_content_h = 0

    if show_sink then
        table.insert(body, Overlay.label("Dispositivo de saída (Alto-falante / Fones)"))
        table.insert(body, sink_slider_box)
        dynamic_content_h += LABEL_H + SLIDER_ROW_H + 2 * GAP
        if #sink_rows == 0 then
            table.insert(body, Overlay.empty("󰓄", "Nenhuma saída detectada (wpctl status)"))
            dynamic_content_h += EMPTY_H + GAP
        else
            table.insert(body, Overlay.list("audio_sinks_list", sink_rows))
            local visible_rows = math.min(if active_tab == "all" then 3 else 6, #sink_rows)
            local list_h = visible_rows * SINK_ITEM_H + (visible_rows - 1) * LIST_GAP
            dynamic_content_h += list_h + GAP
        end
    end

    if show_source then
        table.insert(body, Overlay.label("Dispositivo de entrada (Microfone)"))
        table.insert(body, source_slider_box)
        dynamic_content_h += LABEL_H + SLIDER_ROW_H + 2 * GAP
    end

    if show_mixer then
        table.insert(body, Overlay.label("Mixer por aplicativo"))
        if #mixer_rows == 0 then
            -- Altura fixa: Overlay.empty cresce (flex) e espremeria a lista rolável de saídas acima
            table.insert(body, Zenith.Box({ width = "100%", height = EMPTY_H, flex_shrink = 0, children = {
                Overlay.empty("󰓄", "Nenhum aplicativo reproduzindo áudio"),
            } }))
            dynamic_content_h += LABEL_H + EMPTY_H + 2 * GAP
        else
            table.insert(body, Zenith.Box({ direction = "column", gap = 6, width = "100%", children = mixer_rows }))
            dynamic_content_h += LABEL_H + #mixer_rows * 38 + 2 * GAP
        end
    end

    local base_h = PAD_Y + TITLE_H + TAB_H + 2 * GAP
    local win_height = base_h + dynamic_content_h

    return Overlay.window({ side = "right", width = 360, height = win_height }, body)
end

Overlay.register("Audio", AudioOverlay)
return AudioOverlay()


