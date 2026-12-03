--!strict
-- Zenith Desktop Shell — Widget de Volume (PipeWire / WirePlumber)
-- Ícone por nível, porcentagem opcional, rolagem para ajustar e clique para mutar.
-- O daemon re-renderiza a barra quando volume/mute mudam (fingerprint de status no tick).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function volume_icon(volume: number, muted: boolean): string
    if muted or volume <= 0 then
        return "󰝟"
    elseif volume < 34 then
        return "󰕿"
    elseif volume < 67 then
        return "󰖀"
    end
    return "󰕾"
end

-- Lê o volume no momento do evento (não o capturado no render) para rolagens consecutivas somarem
local function step_volume(delta: number, max_volume: number)
    local snap = Common.service("Audio") or {}
    local current = tonumber(snap.volume) or 0
    local target = math.max(0, math.min(max_volume, current + delta))
    Common.service("SetVolume", math.floor(target))
end

local function Volume(props: any?)
    if Store.get("bar.volume.enabled", true) == false then
        return Common.hidden("zenith_volume_widget")
    end

    local compact = Common.style(props)
    local show_percent = Store.get("bar.volume.show_percent", true) ~= false
    local step = math.max(1, math.min(20, tonumber(Store.get("bar.volume.scroll_step", 5)) or 5))
    local max_volume = if Store.get("bar.volume.max_volume", 100) == 150 then 150 else 100
    local click_action = Store.get("bar.volume.click_action", "popup:toggle:Audio")

    local snap = Common.service("Audio") or {}
    local volume = math.floor(tonumber(snap.volume) or 0)
    local muted = snap.muted == true or snap.is_muted == true

    local children: { any } = {
        Zenith.Text({
            id = "volume_widget_icon",
            text = volume_icon(volume, muted),
            font_size = Common.icon_size(compact),
            color = if muted then Theme.text_muted elseif volume > 100 then Theme.warning else Common.icon_color(),
        }),
    }
    if show_percent then
        table.insert(children, Zenith.Text({
            id = "volume_widget_text",
            width_template = if max_volume > 100 then "150%" else "100%",
            font_family = Theme.mono, -- dígitos de largura igual
            text = if muted then "Mudo" else string.format("%d%%", volume),
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = if muted then Theme.text_muted else Theme.text,
        }))
    end

    return Common.frame("zenith_volume_widget", props, {
        children = children,
        tooltip = string.format("Volume: %d%%%s\n• Clique: %s\n• Botão Direito: Mudo (saída)\n• Clique do meio: Mudo (microfone)\n• Rolar: ±%d%%", volume, if muted then " (mudo)" else "", if click_action == "mute" then "Mudo" else "Mixer", step),
        on_click = if click_action == "mute" then function() Common.service("ToggleMute") end else click_action,
        -- Quickshell (BarAudioStatus): direito = mudo da saída, meio = mudo do microfone
        on_right_click = function() Common.service("ToggleMute") end,
        on_middle_click = function() Common.service("ToggleSourceMute") end,
        on_scroll_up = function() step_volume(step, max_volume) end,
        on_scroll_down = function() step_volume(-step, max_volume) end,
    })
end

return Volume
