--!strict
-- Zenith Desktop Shell — Overlay Bluetooth
-- Liga/desliga o adaptador e conecta/desconecta dispositivos pareados (BlueZ via engine).
-- Parear dispositivo novo fica no "Avançado" (services.bluetoothSettings).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")

Keys.on("bluetooth", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    if mods and mods.input then
        return nil
    end
    if key == "r" then
        local cmd = tostring(Store.get("services.bluetoothSettings", "foot -e bluetoothctl"))
        if type((Zenith :: any).exec) == "function" then
            (Zenith :: any).exec(cmd)
        end
        return true
    end
    return nil
end)

local MAX_DEVICES = 6
local ROW_H = 36

local function BluetoothOverlay()
    local snap = Common.service("Bluetooth") or {}
    local powered = snap.powered == true
    local devices = if type(snap.devices) == "table" then snap.devices else {}

    -- Conectados primeiro, depois por nome
    local list = {}
    for _, d in ipairs(devices) do
        if type(d.mac) == "string" and d.mac ~= "" then
            table.insert(list, d)
        end
    end
    table.sort(list, function(a, b)
        if (a.connected == true) ~= (b.connected == true) then
            return a.connected == true
        end
        return tostring(a.name) < tostring(b.name)
    end)

    local connected_n = 0
    for _, d in ipairs(list) do
        if d.connected == true then
            connected_n += 1
        end
    end

    local body: { any } = {
        Overlay.title(if not powered then "󰂲" elseif connected_n > 0 then "󰂱" else "󰂯", "Bluetooth",
            if not powered then "Desligado" elseif connected_n > 0 then string.format("%d conectado(s)", connected_n) else "Ligado • nada conectado"),
        Zenith.Box({ direction = "row", gap = 8, width = "100%", children = {
            Overlay.button("bluetooth_power", if powered then "󰂯" else "󰂲", if powered then "Ligado" else "Desligado", "bluetooth:toggle", { accent = powered, grow = true }),
            Overlay.button("bluetooth_advanced", "󰒓", "Parear…", "cmd:" .. tostring(Store.get("services.bluetoothSettings", "foot -e bluetoothctl")), { grow = true }),
        } }),
        Overlay.label(if powered then "Dispositivos pareados" else "Ligue o Bluetooth para conectar"),
    }

    local rows = 0
    local device_rows: { any } = {}
    if powered then
        for i, d in ipairs(list) do
            rows += 1
            local on = d.connected == true
            local battery = tonumber(d.battery) or 0
            table.insert(device_rows, Overlay.item("bluetooth_item_" .. tostring(i), {
                Zenith.Box({ direction = "row", align_items = "center", justify_content = "space_between", gap = 8, width = "100%", children = {
                    Zenith.Box({ direction = "row", align_items = "center", gap = 8, flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                        Zenith.Text({ text = if on then "󰂱" else "󰂯", font_size = Theme.font.title, color = if on then Theme.primary else Theme.text_muted }),
                        Zenith.Text({ text = tostring(d.name or d.mac), font_size = Theme.font.label, font_weight = if on then "bold" else "medium", color = Theme.text, truncate = true }),
                    } }),
                    Zenith.Text({
                        text = if on then (if battery > 0 then string.format("󰥉 %d%% • Desconectar", battery) else "Desconectar") else "Conectar",
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = if on then Theme.success else Theme.primary,
                    }),
                } }),
            }, {
                height = ROW_H,
                on_click = (if on then "bluetooth:disconnect:" else "bluetooth:connect:") .. d.mac,
            }))
        end
        if rows == 0 then
            table.insert(body, Overlay.empty("󰂲", "Nenhum dispositivo pareado"))
        else
            table.insert(body, Overlay.list("bluetooth_devices_list", device_rows))
        end
    end

    local empty_h = if powered and rows == 0 then 46 else 0
    local visible_rows = math.min(MAX_DEVICES, rows)
    return Overlay.window({
        side = "right",
        width = 360,
        height = 28 + 30 + 10 + 34 + 10 + 13 + visible_rows * (ROW_H + 10) + empty_h + 6,
    }, body)
end

Overlay.register("Bluetooth", BluetoothOverlay)
return BluetoothOverlay()
