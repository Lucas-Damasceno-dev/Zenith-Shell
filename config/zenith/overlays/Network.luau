--!strict
-- Zenith Desktop Shell — Overlay Rede
-- Estado da conexão, rádio Wi-Fi e redes próximas. Rede protegida abre o campo de senha na própria
-- linha (Enter conecta; vazio reaproveita o perfil salvo). A conexão roda no engine via nmcli por
-- argumentos (sem shell) e o resultado chega como notificação.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")

local MAX_NETWORKS = 6
local ROW_H = 36
local WIFI_ICONS = { "󰤯", "󰤟", "󰤢", "󰤥", "󰤨" }

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local LIST_GAP = 8 -- gap interno entre itens de Overlay.list
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local BTN_ROW_H = 34 -- altura da linha de botões de controle (Overlay.button)
local LABEL_H = 16 -- altura de Overlay.label
local PASSWORD_BOX_H = 34 -- altura do campo inline de senha
local EMPTY_H = 46 -- altura de Overlay.empty
local RESCAN_BTN_H = 34 -- altura do botão de rescan

local function signal_icon(signal: number): string
    return WIFI_ICONS[math.max(1, math.min(5, math.floor(signal / 25) + 1))]
end

-- nmcli lista um AP por BSSID: uma linha por SSID (a de melhor sinal), conectada primeiro
local function dedupe(raw: { any }): { any }
    local best: { [string]: any } = {}
    for _, n in ipairs(raw) do
        local ssid = if type(n.ssid) == "string" then n.ssid else ""
        if ssid ~= "" then
            local cur = best[ssid]
            local signal = tonumber(n.signal) or 0
            if not cur or n.in_use == true or (cur.in_use ~= true and signal > cur.signal) then
                best[ssid] = { ssid = ssid, signal = signal, secure = type(n.security) == "string" and n.security ~= "" and n.security ~= "--", in_use = n.in_use == true or (cur ~= nil and cur.in_use) }
            end
        end
    end
    local list = {}
    for _, n in pairs(best) do
        table.insert(list, n)
    end
    table.sort(list, function(a, b)
        if a.in_use ~= b.in_use then
            return a.in_use
        end
        return a.signal > b.signal
    end)
    return list
end

local function connect(ssid: string, password: string?)
    Common.service("ConnectWifi", ssid, password)
    Store.set("ui.network.password_for", "")
end

local function rescan_wifi()
    if Store.get("ephemeral:network.rescanning", false) == true then
        return
    end
    Store.set("ephemeral:network.rescanning", true)
    local done = false
    local function finish()
        if not done then
            done = true
            Store.set("ephemeral:network.rescanning", false)
        end
    end
    local p = Zenith.spawn("nmcli", { "device", "wifi", "rescan" }, 5000)
    p:finally(finish)
    local d = Zenith.delay(5000)
    d:finally(finish)
end

Keys.on("network", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        if Store.get("ui.network.password_for", "") ~= "" then
            Store.set("ui.network.password_for", "")
            return true
        end
        return "close"
    end
    if mods and mods.input then
        return nil
    end
    if key == "r" then
        rescan_wifi()
        return true
    end
    return nil
end)

local function NetworkOverlay()
    local snap = Common.service("Network") or {}
    local connected = snap.connected == true
    local kind = if type(snap.type) == "string" then snap.type else "none"
    local ssid_now = if type(snap.ssid) == "string" then snap.ssid else ""
    local ip = if type(snap.ip) == "string" then snap.ip else ""
    local wifi_on = Common.service("WifiEnabled") -- nil: sem rádio detectável ou engine antigo
    local pending = tostring(Store.get("ui.network.password_for", ""))

    local raw = if wifi_on ~= false then Common.service("WifiScan") else nil
    local networks = dedupe(if type(raw) == "table" then raw else {})

    local status = if not connected then "Desconectado"
        elseif kind == "ethernet" then "Cabeada" .. (if ip ~= "" then " • " .. ip else "")
        else (if ssid_now ~= "" then ssid_now else "Wi-Fi") .. (if ip ~= "" then " • " .. ip else "")

    local body: { any } = {
        Overlay.title(if not connected then "󰤮" elseif kind == "ethernet" then "󰈀" else "󰤨", "Rede", status),
        Zenith.Box({ direction = "row", gap = 8, width = "100%", children = {
            Overlay.button("network_wifi_toggle", if wifi_on == false then "󰤭" else "󰤨",
                if wifi_on == false then "Wi-Fi desligado" else "Wi-Fi ligado", "wifi:toggle", { accent = wifi_on ~= false, grow = true }),
            Overlay.button("network_advanced", "󰒓", "Avançado",
                "cmd:" .. tostring(Store.get("services.networkSettings", "foot -e nmtui")), { grow = true }),
        } }),
        Overlay.label(if wifi_on == false then "Ligue o Wi-Fi para ver as redes" else "Redes Wi-Fi"),
    }

    local rows = 0
    local network_rows: { any } = {}
    if wifi_on ~= false then
        for i, n in ipairs(networks) do
            rows += 1
            local ssid = n.ssid
            local expanded = pending == ssid and not n.in_use
            local on_click: any = nil
            if not n.in_use then
                on_click = if n.secure
                    then function() Store.set("ui.network.password_for", if expanded then "" else ssid) end
                    else function() connect(ssid, nil) end
            end
            table.insert(network_rows, Overlay.item("network_item_" .. tostring(i), {
                Zenith.Box({ direction = "row", align_items = "center", justify_content = "space_between", gap = 8, width = "100%", children = {
                    Zenith.Box({ direction = "row", align_items = "center", gap = 8, flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                        Zenith.Text({ text = signal_icon(n.signal), font_size = Theme.font.title, color = if n.in_use then Theme.primary else Theme.text_muted }),
                        Zenith.Text({ text = ssid, font_size = Theme.font.label, font_weight = if n.in_use then "bold" else "medium", color = Theme.text, truncate = true }),
                        if n.secure then Zenith.Text({ text = "󰌾", font_size = Theme.font.label, color = Theme.text_muted }) else Zenith.Box({ width = 0, height = 0 }),
                    } }),
                    Zenith.Text({
                        text = if n.in_use then "Conectado" elseif expanded then "Enter conecta" else string.format("%d%%", n.signal),
                        font_size = Theme.font.caption,
                        font_weight = if n.in_use then "bold" else "regular",
                        color = if n.in_use then Theme.success else Theme.text_muted,
                    }),
                } }),
            }, { height = ROW_H, on_click = on_click, highlight = if expanded then Theme.primary else nil }))

            if expanded then
                table.insert(network_rows, Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    width = "100%",
                    height = 34,
                    padding = { horizontal = 12, vertical = 4 },
                    background = Theme.surface,
                    border_width = 1,
                    border_color = Theme.primary,
                    border_radius = Theme.radius.md,
                    children = {
                        Zenith.Text({ text = "󰌋", font_size = Theme.font.body, color = Theme.primary }),
                        Zenith.TextInput({
                            id = "network_password_input",
                            placeholder = "Senha (vazio = perfil salvo)",
                            text = "",
                            secret = true,
                            font_size = Theme.font.body,
                            color = Theme.text,
                            placeholder_color = Theme.text_muted,
                            accent_color = Theme.alpha(Theme.primary, 0),
                            flex_grow = 1,
                            height = 26,
                            on_submit = function(password: string)
                                connect(ssid, if password ~= "" then password else nil)
                            end,
                        }),
                    },
                }))
            end
        end
        if rows == 0 then
            local rescanning = Store.get("ephemeral:network.rescanning", false) == true
            table.insert(body, Overlay.empty("󰤯", "Nenhuma rede encontrada"))
            table.insert(body, Overlay.button("network_rescan", if rescanning then "󰑮" else "󰑐",
                if rescanning then "Procurando…" else "Procurar redes agora", rescan_wifi, { accent = rescanning }))
        else
            table.insert(body, Overlay.list("network_wifi_list", network_rows))
        end
    end

    local win_height = 0
    if wifi_on == false then
        win_height = PAD_Y + TITLE_H + BTN_ROW_H + LABEL_H + 2 * GAP
    else
        local base_wifi_h = PAD_Y + TITLE_H + BTN_ROW_H + LABEL_H + 3 * GAP
        if rows == 0 then
            win_height = base_wifi_h + EMPTY_H + GAP + RESCAN_BTN_H
        else
            local visible_rows = math.min(MAX_NETWORKS, rows)
            local num_list_items = visible_rows + (if pending ~= "" then 1 else 0)
            local items_h = visible_rows * ROW_H + (if pending ~= "" then PASSWORD_BOX_H else 0)
            local list_gaps = if num_list_items > 1 then (num_list_items - 1) * LIST_GAP else 0
            local list_h = items_h + list_gaps
            win_height = base_wifi_h + list_h
        end
    end

    return Overlay.window({
        side = "right",
        width = 360,
        height = win_height,
        focus = if pending ~= "" then "network_password_input" else nil,
    }, body)
end

Overlay.register("Network", NetworkOverlay)
return NetworkOverlay()
