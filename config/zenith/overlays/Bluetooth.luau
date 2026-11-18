--!strict
-- Zenith Desktop Shell — Overlay Bluetooth
-- Liga/desliga o adaptador, gerencia pareamento, conexão e remoção de dispositivos via bluetoothctl.
-- Paridade Quickshell: agrupamento inteligente (Conectados, Pareados, Disponíveis), filtro de dispositivos
-- sem nome/beacons BLE, ícones contextuais por tipo de dispositivo e telemetria de bateria com aviso visual.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")

local MAX_DEVICES = 6
local ROW_H = 36

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local LIST_GAP = 8 -- gap interno entre itens de Overlay.list
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local BTN_H = 34 -- altura de Overlay.button (power e scan)
local LABEL_H = 16 -- altura de Overlay.label
local EMPTY_H = 46 -- altura de Overlay.empty

type DiscoveredDevice = { mac: string, name: string }

local function parse_devices(text: string): { DiscoveredDevice }
    local result: { DiscoveredDevice } = {}
    local seen: { [string]: boolean } = {}
    for line in string.gmatch(text, "[^\r\n]+") do
        local mac, name = string.match(line, "^%s*Device%s+(%x%x:%x%x:%x%x:%x%x:%x%x:%x%x)%s*(.*)")
        if mac then
            local upper_mac = string.upper(mac)
            if not seen[upper_mac] then
                seen[upper_mac] = true
                local clean_name = if name and name ~= "" then name else mac
                table.insert(result, { mac = mac, name = clean_name })
            end
        end
    end
    return result
end

local function scan_devices()
    if Overlay.is_preview() then
        return
    end
    local snap = Common.service("Bluetooth") or {}
    if snap.powered ~= true then
        return
    end
    if Store.get("ephemeral:bluetooth.scanning", false) == true then
        return
    end
    Store.set("ephemeral:bluetooth.scanning", true)
    local done = false
    local function finish()
        if not done then
            done = true
            Store.set("ephemeral:bluetooth.scanning", false)
        end
    end
    local scan_proc = Zenith.spawn("bluetoothctl", { "--timeout", "8", "scan", "on" }, 10000)
    local function on_scan_done(_arg: any): any
        local dev_proc = Zenith.spawn("bluetoothctl", { "devices" }, 5000)
        dev_proc:andThen(function(res: any): any
            if res and type(res.stdout) == "string" then
                local found = parse_devices(res.stdout)
                Store.set("ephemeral:bluetooth.discovered", found)
            end
            return nil
        end)
        dev_proc:finally(finish)
        return nil
    end
    scan_proc:andThen(on_scan_done, on_scan_done)
    local d = Zenith.delay(10000)
    d:finally(finish)
end

local function pair_device(mac: string)
    if Overlay.is_preview() then
        return
    end
    local key = "ephemeral:bluetooth.pairing." .. mac
    if Store.get(key, nil) == "pairing" then
        return
    end
    Store.set(key, "pairing")

    local function on_fail(_arg: any): any
        Store.set(key, "failed")
        return nil
    end

    local p1 = Zenith.spawn("bluetoothctl", { "pair", mac }, 15000)
    p1:andThen(function(res1: any): any
        if not res1 or res1.code ~= 0 then
            return on_fail(nil)
        end
        local p2 = Zenith.spawn("bluetoothctl", { "trust", mac }, 10000)
        p2:andThen(function(res2: any): any
            if not res2 or res2.code ~= 0 then
                return on_fail(nil)
            end
            local p3 = Zenith.spawn("bluetoothctl", { "connect", mac }, 15000)
            p3:andThen(function(res3: any): any
                if not res3 or res3.code ~= 0 then
                    return on_fail(nil)
                end
                Store.set(key, nil)
                return nil
            end, on_fail)
            return nil
        end, on_fail)
        return nil
    end, on_fail)
end

local function forget_device(mac: string)
    if Overlay.is_preview() then
        return
    end
    Zenith.spawn("bluetoothctl", { "remove", mac }, 5000)
end

Keys.on("bluetooth", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    if mods and mods.input then
        return nil
    end
    if key == "r" then
        scan_devices()
        return true
    end
    return nil
end)

local function device_icon(name: string, connected: boolean): string
    local lower = string.lower(name)
    if string.find(lower, "fone", 1, true) or string.find(lower, "head", 1, true) or string.find(lower, "buds", 1, true) or string.find(lower, "airpod", 1, true) or string.find(lower, "wh-", 1, true) then
        return "󰋋"
    elseif string.find(lower, "teclado", 1, true) or string.find(lower, "keyboard", 1, true) or string.find(lower, "keychron", 1, true) then
        return "󰌌"
    elseif string.find(lower, "mouse", 1, true) or string.find(lower, "trackpad", 1, true) then
        return "󰍽"
    elseif string.find(lower, "phone", 1, true) or string.find(lower, "galaxy", 1, true) or string.find(lower, "iphone", 1, true) or string.find(lower, "pixel", 1, true) then
        return "󰄡"
    elseif string.find(lower, "caixa", 1, true) or string.find(lower, "speaker", 1, true) or string.find(lower, "jbl", 1, true) or string.find(lower, "soundbar", 1, true) then
        return "󰕾"
    elseif string.find(lower, "watch", 1, true) or string.find(lower, "band", 1, true) then
        return "󰓥"
    elseif string.find(lower, "control", 1, true) or string.find(lower, "gamepad", 1, true) or string.find(lower, "dualsense", 1, true) or string.find(lower, "xbox", 1, true) then
        return "󰊴"
    end
    return if connected then "󰂱" else "󰂯"
end

local function BluetoothOverlay()
    local is_preview = Overlay.is_preview()
    local snap = if is_preview then { powered = true } else (Common.service("Bluetooth") or {})
    local powered = snap.powered == true
    local filter_unnamed = Store.get("ephemeral:bluetooth.filter_unnamed", true) == true

    local raw_devices = if is_preview then
        {
            { mac = "00:11:22:33:44:55", name = "Headphones HD", connected = true, battery = 85 },
            { mac = "AA:BB:CC:DD:EE:01", name = "Teclado Sem Fio", connected = false, battery = 90 },
        }
    else
        (if type(snap.devices) == "table" then snap.devices else {})

    local connected_list: { any } = {}
    local paired_list: { any } = {}
    local paired_macs: { [string]: boolean } = {}

    for _, d in ipairs(raw_devices) do
        if type(d.mac) == "string" and d.mac ~= "" then
            paired_macs[string.upper(d.mac)] = true
            if d.connected == true then
                table.insert(connected_list, d)
            else
                table.insert(paired_list, d)
            end
        end
    end

    local function sort_by_name(a: any, b: any): boolean
        return tostring(a.name) < tostring(b.name)
    end
    table.sort(connected_list, sort_by_name)
    table.sort(paired_list, sort_by_name)

    -- Dispositivos descobertos (não pareados)
    local available_list: { DiscoveredDevice } = {}
    if is_preview then
        available_list = {
            { mac = "AA:BB:CC:DD:EE:02", name = "Mouse Bluetooth" },
            { mac = "AA:BB:CC:DD:EE:03", name = "Caixa de Som" },
        }
    elseif powered then
        local raw_disc = Store.get("ephemeral:bluetooth.discovered", {})
        local seen_avail: { [string]: boolean } = {}
        if type(raw_disc) == "table" then
            for _, d in ipairs(raw_disc) do
                if type(d) == "table" and type(d.mac) == "string" and d.mac ~= "" then
                    local upper_mac = string.upper(d.mac)
                    local clean_name = tostring(d.name or d.mac)
                    local is_mac_only = clean_name == d.mac or string.match(clean_name, "^%x%x:%x%x:%x%x:%x%x:%x%x:%x%x$") ~= nil
                    if not paired_macs[upper_mac] and not seen_avail[upper_mac] then
                        if not filter_unnamed or not is_mac_only then
                            seen_avail[upper_mac] = true
                            table.insert(available_list, { mac = d.mac, name = clean_name })
                        end
                    end
                end
            end
        end
        table.sort(available_list, function(a, b)
            return string.lower(a.name) < string.lower(b.name)
        end)
    end

    local scanning = not is_preview and Store.get("ephemeral:bluetooth.scanning", false) == true

    local status_desc = if not powered then "Desligado"
        elseif #connected_list > 0 then string.format("%d conectado(s)", #connected_list)
        else "Ligado • nada conectado"

    -- Barra de ferramentas de controle rápido no topo
    local control_row = Zenith.Box({
        direction = "row",
        gap = 6,
        width = "100%",
        children = {
            Overlay.button("bluetooth_power", if powered then "󰂯" else "󰂲", if powered then "Ligado" else "Desligado", if is_preview then nil else "bluetooth:toggle", { accent = powered, grow = true }),
            Overlay.button("bluetooth_scan", if scanning then "󰑮" else "󰑐", if scanning then "Procurando…" else "Buscar", if is_preview then nil else scan_devices, { accent = scanning, grow = true }),
            Overlay.button("bluetooth_filter", if filter_unnamed then "󰈲" else "󰈳", if filter_unnamed then "Filtrado" else "Todos", function()
                Store.set("ephemeral:bluetooth.filter_unnamed", not filter_unnamed)
            end, { accent = filter_unnamed }),
            Overlay.button("bluetooth_advanced", "󰒓", "Avançado", if is_preview then nil else ("cmd:" .. (function()
                local raw = tostring(Store.get("services.bluetoothSettings", "foot -e bluetoothctl"))
                local env_term = if type(Zenith.env) == "function" then Zenith.env("TERMINAL") else nil
                if env_term and env_term ~= "" and env_term ~= "foot" and raw == "foot -e bluetoothctl" then
                    return env_term .. " -e bluetoothctl"
                end
                return raw
            end)())),
        },
    })

    local body: { any } = {
        Overlay.title(
            if not powered then "󰂲" elseif #connected_list > 0 then "󰂱" else "󰂯",
            "Bluetooth",
            status_desc
        ),
        control_row,
    }

    local list_children: { any } = {}
    if powered then
        -- Helper de renderização de linha de dispositivo pareado/conectado
        local function render_device_row(i: number, d: any, on: boolean)
            local mac = d.mac
            local raw_battery = tonumber(d.battery)
            local battery = if raw_battery and raw_battery > 0 then raw_battery else 0
            local is_low_battery = battery > 0 and battery <= 20

            local is_forget_armed = not is_preview
                and Store.get("ephemeral:bluetooth.forget", "") == mac
                and os.time() - (tonumber(Store.get("ephemeral:bluetooth.forget_at", 0)) or 0) <= 5

            local function handle_forget()
                if is_preview then
                    return
                end
                local still_armed = Store.get("ephemeral:bluetooth.forget", "") == mac
                    and os.time() - (tonumber(Store.get("ephemeral:bluetooth.forget_at", 0)) or 0) <= 5
                if still_armed then
                    Store.set("ephemeral:bluetooth.forget", "")
                    forget_device(mac)
                else
                    Store.set("ephemeral:bluetooth.forget", mac)
                    Store.set("ephemeral:bluetooth.forget_at", os.time())
                end
            end

            local forget_btn: any = if is_forget_armed then
                Zenith.Box({
                    id = "bluetooth_forget_" .. tostring(i),
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    padding = { horizontal = 8, vertical = 2 },
                    height = 24,
                    background = Theme.error,
                    border_radius = Theme.radius.sm,
                    cursor = "pointer",
                    tooltip = "Confirmar esquecer dispositivo",
                    on_click = handle_forget,
                    children = {
                        Zenith.Text({ text = "Confirmar", font_size = Theme.font.caption, font_weight = "bold", color = Theme.background }),
                    },
                })
            else
                Overlay.icon_button("bluetooth_forget_" .. tostring(i), "󰅖", if is_preview then nil else handle_forget, "Esquecer")

            local battery_box: any = nil
            if battery > 0 then
                battery_box = Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 2,
                    children = {
                        Zenith.Text({
                            text = if is_low_battery then "󰁺" elseif battery > 80 then "󰁹" elseif battery > 40 then "󰁾" else "󰁻",
                            font_size = Theme.font.caption,
                            color = if is_low_battery then Theme.warning else Theme.text_muted,
                        }),
                        Zenith.Text({
                            text = string.format("%d%%", battery),
                            font_size = Theme.font.caption,
                            color = if is_low_battery then Theme.warning else Theme.text_muted,
                        }),
                    },
                })
            end

            local conn_text = if on then "Desconectar" else "Conectar"
            local conn_color = if on then Theme.success else Theme.primary

            table.insert(list_children, Overlay.item("bluetooth_item_" .. tostring(i), {
                Zenith.Box({ direction = "row", align_items = "center", justify_content = "space_between", gap = 8, width = "100%", children = {
                    Zenith.Box({ direction = "row", align_items = "center", gap = 8, flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                        Zenith.Text({ text = device_icon(tostring(d.name or mac), on), font_size = Theme.font.title, color = if on then Theme.primary else Theme.text_muted }),
                        Zenith.Text({ text = tostring(d.name or mac), font_size = Theme.font.label, font_weight = if on then "bold" else "medium", color = Theme.text, truncate = true }),
                    } }),
                    Zenith.Box({ direction = "row", align_items = "center", gap = 8, children = {
                        if battery_box then battery_box else Zenith.Box({ width = 0, height = 0 }),
                        Zenith.Text({
                            text = conn_text,
                            font_size = Theme.font.caption,
                            font_weight = "bold",
                            color = conn_color,
                        }),
                        forget_btn,
                    } }),
                } }),
            }, {
                height = ROW_H,
                on_click = if is_preview then nil else ((if on then "bluetooth:disconnect:" else "bluetooth:connect:") .. mac),
            }))
        end

        -- Seção de Conectados
        if #connected_list > 0 then
            table.insert(list_children, Overlay.label(string.format("Conectados (%d)", #connected_list)))
            for i, d in ipairs(connected_list) do
                render_device_row(i, d, true)
            end
        end

        -- Seção de Pareados
        if #paired_list > 0 then
            table.insert(list_children, Overlay.label(string.format("Pareados (%d)", #paired_list)))
            for i, d in ipairs(paired_list) do
                render_device_row(#connected_list + i, d, false)
            end
        elseif #connected_list == 0 then
            table.insert(list_children, Overlay.label("Dispositivos pareados"))
            table.insert(list_children, Overlay.empty("󰂲", "Nenhum dispositivo pareado"))
        end

        -- Seção de Disponíveis
        if #available_list > 0 or scanning then
            table.insert(list_children, Overlay.label(string.format("Disponíveis (%d)", #available_list)))
            if #available_list == 0 and scanning then
                table.insert(list_children, Overlay.empty("󰑮", "Procurando dispositivos…"))
            else
                for i, d in ipairs(available_list) do
                    local mac = d.mac
                    local pairing_state = if is_preview then nil else Store.get("ephemeral:bluetooth.pairing." .. mac, nil)
                    local status_text = "Parear"
                    local status_color = Theme.primary

                    if pairing_state == "pairing" then
                        status_text = "Pareando…"
                        status_color = Theme.primary
                    elseif pairing_state == "failed" then
                        status_text = "Falhou — tentar de novo"
                        status_color = Theme.error
                    end

                    table.insert(list_children, Overlay.item("bluetooth_avail_" .. tostring(i), {
                        Zenith.Box({ direction = "row", align_items = "center", justify_content = "space_between", gap = 8, width = "100%", children = {
                            Zenith.Box({ direction = "row", align_items = "center", gap = 8, flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                                Zenith.Text({ text = device_icon(tostring(d.name or mac), false), font_size = Theme.font.title, color = Theme.text_muted }),
                                Zenith.Text({ text = tostring(d.name or mac), font_size = Theme.font.label, font_weight = "medium", color = Theme.text, truncate = true }),
                            } }),
                            Zenith.Text({
                                text = status_text,
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                color = status_color,
                            }),
                        } }),
                    }, {
                        height = ROW_H,
                        on_click = if is_preview then nil else function() pair_device(mac) end,
                    }))
                end
            end
        end

        table.insert(body, Overlay.list("bluetooth_devices_list", list_children))
    else
        table.insert(body, Overlay.label("Ligue o Bluetooth para conectar"))
    end

    local win_height = 0
    if not powered then
        win_height = PAD_Y + TITLE_H + BTN_H + LABEL_H + 2 * GAP
    else
        local base_h = PAD_Y + TITLE_H + BTN_H + 2 * GAP
        local num_list_items = 0
        local list_items_h = 0

        -- Cálculo proporcional da lista para altura da janela
        local total_paired = #connected_list + #paired_list
        if total_paired == 0 then
            num_list_items += 2
            list_items_h += LABEL_H + EMPTY_H
        else
            if #connected_list > 0 then
                num_list_items += 1 + #connected_list
                list_items_h += LABEL_H + #connected_list * ROW_H
            end
            if #paired_list > 0 then
                num_list_items += 1 + #paired_list
                list_items_h += LABEL_H + #paired_list * ROW_H
            end
        end

        if #available_list > 0 or scanning then
            num_list_items += 1
            list_items_h += LABEL_H
            if #available_list == 0 and scanning then
                num_list_items += 1
                list_items_h += EMPTY_H
            else
                local visible_avail = math.min(#available_list, MAX_DEVICES)
                num_list_items += visible_avail
                list_items_h += visible_avail * ROW_H
            end
        end

        local list_gaps = if num_list_items > 1 then (num_list_items - 1) * LIST_GAP else 0
        win_height = base_h + list_items_h + list_gaps
    end

    return Overlay.window({
        side = "right",
        width = 360,
        height = win_height,
    }, body)
end

Overlay.register("Bluetooth", BluetoothOverlay)
return BluetoothOverlay()
