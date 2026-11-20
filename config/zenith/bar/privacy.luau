--!strict
-- Zenith Desktop Shell — Indicador de Privacidade (Mic / Câmera / Gravação)
-- Indicador multi-dispositivo de privacidade inspirado nos padrões Quickshell/Caelestia/macOS.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function Privacy(props: any?)
    if Store.get("bar.privacy.enabled", true) == false then
        return Common.hidden("zenith_privacy_widget")
    end

    local compact = Common.style(props)
    local always_show = Store.get("bar.privacy.always_show", false) == true

    local is_recording = Common.service("IsRecording") == true
    local snap_audio = Common.service("Audio") or {}
    local mic_active = snap_audio.mic_active == true or snap_audio.source_active == true
    local cam_active = snap_audio.cam_active == true

    local any_active = is_recording or mic_active or cam_active
    if not any_active and not always_show then
        return Common.hidden("zenith_privacy_widget")
    end

    local children: { any } = {}

    if is_recording then
        table.insert(children, Zenith.Text({
            id = "privacy_widget_rec",
            text = "󰑋",
            font_size = Common.icon_size(compact),
            color = Theme.error,
        }))
    end

    if cam_active then
        table.insert(children, Zenith.Text({
            id = "privacy_widget_cam",
            text = "󰄀",
            font_size = Common.icon_size(compact),
            color = Theme.success,
        }))
    end

    if mic_active or (always_show and not any_active) then
        table.insert(children, Zenith.Text({
            id = "privacy_widget_mic",
            text = if mic_active then "󰍬" else "󰍭",
            font_size = Common.icon_size(compact),
            color = if mic_active then Theme.warning else Theme.text_muted,
        }))
    end

    local status_desc = if is_recording then "Gravação de tela ativa"
        elseif cam_active then "Câmera em uso"
        elseif mic_active then "Microfone em uso"
        else "Dispositivos inativos"

    return Common.frame("zenith_privacy_widget", props, {
        children = children,
        tooltip = string.format("Privacidade: %s\n• Clique: Painel de Áudio/Entradas\n• Botão Direito: Alternar mudo do microfone", status_desc),
        on_click = "popup:toggle:Audio",
        on_right_click = function()
            Common.service("ToggleSourceMute")
        end,
    })
end

return Privacy
