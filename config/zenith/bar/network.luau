--!strict
-- Zenith Desktop Shell — Widget de Rede (NetworkManager D-Bus / sysfs)
-- Ícone por tipo de conexão e intensidade do sinal, rótulo opcional (SSID/IP); clique abre o overlay Rede.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local WIFI_ICONS = { "󰤯", "󰤟", "󰤢", "󰤥", "󰤨" }

local function network_icon(connected: boolean, kind: string, signal: number): string
    if not connected then
        return "󰤮"
    elseif kind == "ethernet" then
        return "󰈀"
    elseif kind == "wifi" then
        local idx = math.max(1, math.min(5, math.floor(signal / 25) + 1))
        return WIFI_ICONS[idx]
    end
    return "󰛳"
end

local function Network(props: any?)
    if Store.get("bar.network.enabled", true) == false then
        return Common.hidden("zenith_network_widget")
    end

    local compact = Common.style(props)
    local label_mode = Store.get("bar.network.label_mode", "none")
    local show_signal = Store.get("bar.network.show_signal", false) == true
    local max_chars = math.max(6, math.min(40, tonumber(Store.get("bar.network.max_chars", 16)) or 16))

    local snap = Common.service("Network") or {}
    local connected = snap.connected == true
    local kind = if type(snap.type) == "string" then snap.type else "none"
    local ssid = if type(snap.ssid) == "string" then snap.ssid else ""
    local ip = if type(snap.ip) == "string" then snap.ip else ""
    local signal = tonumber(snap.signal) or 0

    local name = if not connected then "Desconectado"
        elseif ssid ~= "" then ssid
        elseif kind == "ethernet" then "Cabeada"
        else "Conectado"

    local label = if label_mode == "name" then name
        elseif label_mode == "ip" then (if connected and ip ~= "" then ip else name)
        else nil

    if show_signal and connected and kind == "wifi" then
        local sig_str = string.format("%d%%", signal)
        label = if label then label .. " " .. sig_str else sig_str
    end

    local children: { any } = {
        Zenith.Text({
            id = "network_widget_icon",
            text = network_icon(connected, kind, signal),
            font_size = Common.icon_size(compact),
            color = if connected then Common.icon_color() else Theme.error,
        }),
    }
    if label then
        local has_signal_text = show_signal and connected and kind == "wifi"
        local is_numeric_label = has_signal_text or (label_mode == "ip" and connected and ip ~= "")
        local width_tpl: string? = if not has_signal_text then nil
            elseif label_mode == "none" then "100%"
            elseif label_mode == "ip" then Strings.truncate((if connected and ip ~= "" then ip else name) .. " 100%", max_chars)
            else Strings.truncate(name .. " 100%", max_chars)
        table.insert(children, Zenith.Text({
            id = "network_widget_text",
            text = Strings.truncate(label, max_chars),
            width_template = width_tpl,
            font_family = if is_numeric_label then Theme.mono else nil,
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = if connected then Theme.text else Theme.text_muted,
            truncate = true,
        }))
    end

    local tooltip = if connected
        then string.format("Rede: %s\nTipo: %s\nIP: %s%s", name, kind, if ip ~= "" then ip else "—",
            if kind == "wifi" or signal > 0 then string.format("\nSinal: %d%%", signal) else "")
        else "Sem conexão de rede"

    return Common.frame("zenith_network_widget", props, {
        children = children,
        tooltip = tooltip .. "\nClique: redes • Meio: liga/desliga Wi-Fi",
        on_click = "popup:toggle:Network",
        on_middle_click = "wifi:toggle",
    })
end

return Network
