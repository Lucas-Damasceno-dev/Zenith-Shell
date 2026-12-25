--!strict
-- Zenith Desktop Shell — Overlay Rede
-- Estado da conexão (Ethernet/Wi-Fi), rádio Wi-Fi, busca/filtro de redes e lista de redes próximas.
-- Rede protegida abre o campo de senha na própria linha (Enter conecta; vazio reaproveita o perfil salvo).
-- A conexão roda no engine via NetworkManager (sem shell) e o resultado chega como notificação.
-- Paridade Quickshell: conexão a redes ocultas, ações de rede ativa (desconectar, esquecer com confirmação, QR code).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Charts = Zenith.import("core/charts")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")

local MAX_NETWORKS = 6
local ROW_H = 36
local WIFI_ICONS = { "wifi_low", "wifi_low", "wifi", "wifi", "wifi" }

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local LIST_GAP = 8 -- gap interno entre itens de Overlay.list
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local BTN_ROW_H = 32 -- altura da linha de botões de controle (Overlay.button) = Theme.control.height
local LABEL_H = 16 -- altura de Overlay.label
local PASSWORD_BOX_H = 34 -- altura do campo inline de senha
local EMPTY_H = 92 -- altura de Overlay.empty
local RESCAN_BTN_H = 34 -- altura do botão de rescan
local SEARCH_H = 32 -- altura do campo de filtro de busca
local ACTIVE_HERO_H = 68 -- altura do cartão de rede ativa
local TRAFFIC_H = 52 -- altura do card compacto de tráfego RX/TX + sparkline
local HIDDEN_FORM_H = 108 -- altura do formulário de rede oculta

local function format_speed(kbps: number): string
    local kb = math.max(0, kbps)
    if kb >= 1024 then
        return string.format("%.1f MB/s", kb / 1024)
    elseif kb < 10 then
        return string.format("%.1f KB/s", kb)
    end
    return string.format("%.0f KB/s", kb)
end

local function signal_icon(signal: number): string
    return WIFI_ICONS[math.max(1, math.min(5, math.floor(signal / 25) + 1))]
end

-- O scan lista um AP por BSSID: uma linha por SSID (a de melhor sinal), conectada primeiro
local function dedupe(raw: { any }): { any }
    local best: { [string]: any } = {}
    for _, n in ipairs(raw) do
        local ssid = if type(n.ssid) == "string" then n.ssid else ""
        if ssid ~= "" then
            local cur = best[ssid]
            local signal = tonumber(n.signal) or 0
            if not cur or n.in_use == true or (cur.in_use ~= true and signal > cur.signal) then
                best[ssid] = {
                    ssid = ssid,
                    signal = signal,
                    security = if type(n.security) == "string" and n.security ~= "" and n.security ~= "--" then n.security else "",
                    secure = type(n.security) == "string" and n.security ~= "" and n.security ~= "--",
                    in_use = n.in_use == true or (cur ~= nil and cur.in_use == true),
                }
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
    if Overlay.is_preview() then
        return
    end
    Common.service("ConnectWifi", ssid, password)
    Store.set("ui.network.password_for", "")
end

local function disconnect_wifi(ssid: string)
    if Overlay.is_preview() then
        return
    end
    Common.service("WifiDisconnect", ssid)
end

local function forget_wifi(ssid: string)
    if Overlay.is_preview() then
        return
    end
    Common.service("WifiForget", ssid)
    Store.set("ephemeral:network.forget." .. ssid, nil)
end

local function qr_escape(val: string): string
    return (string.gsub(val, "([\\;,:])", "\\%1"))
end

local function show_qr_code(ssid: string)
    if Overlay.is_preview() then
        return
    end
    local spawn_fn = (Zenith :: any).spawn
    if type(spawn_fn) ~= "function" then
        return
    end
    local pw_promise = Common.service("WifiGetPassword", ssid)
    if type(pw_promise) ~= "table" or type(pw_promise.andThen) ~= "function" then
        return
    end
    local chained = pw_promise:andThen(function(raw_pass: any): any
        local pass = if type(raw_pass) == "string" then raw_pass else ""
        local ok, p = pcall(function()
            return Zenith.spawn("bash", {
                "-c",
                -- Mesmo fluxo de scripts/system/wifi_qrcode.sh da Quickshell: QR (qrencode) aberto no imv/xdg-open.
                -- A senha nunca vai para notificação (ficaria no histórico).
                'auth=WPA; [ -n "$2" ] || auth=nopass; '
                    .. 'out="${XDG_RUNTIME_DIR:-/tmp}/zenith-wifi-qr.png"; '
                    .. 'if command -v qrencode >/dev/null 2>&1; then umask 077 && qrencode -s 8 -m 2 -o "$out" "WIFI:S:$1;T:$auth;P:$2;;" && '
                    .. '{ command -v imv >/dev/null 2>&1 && imv "$out" || xdg-open "$out"; } >/dev/null 2>&1 & '
                    .. 'else notify-send -a Zenith "Wi-Fi" "Instale qrencode para compartilhar por QR" 2>/dev/null; fi',
                "--",
                qr_escape(ssid),
                qr_escape(pass),
            }, 5000)
        end)
        if ok and type(p) == "table" and type(p.catch) == "function" then
            p:catch(function(_err: any): any
                return nil
            end)
        end
        return nil
    end)
    if type(chained) == "table" and type(chained.catch) == "function" then
        chained:catch(function(_err: any): any
            return nil
        end)
    end
end

local function connect_hidden(ssid: string, password: string?)
    if Overlay.is_preview() then
        return
    end
    if ssid == "" then
        return
    end
    Common.service("ConnectHiddenWifi", ssid, if password and password ~= "" then password else nil)
    Store.set("ephemeral:network.show_hidden", false)
    Store.set("ephemeral:network.hidden_ssid", "")
    Store.set("ephemeral:network.hidden_pass", "")
end

local function attach_finally(promise: any, on_done: () -> ()): boolean
    if type(promise) ~= "table" or type(promise.finally) ~= "function" then
        return false
    end
    local fp = promise:finally(on_done)
    if type(fp) == "table" and type(fp.catch) == "function" then
        fp:catch(function(_err: any): any
            return nil
        end)
    end
    return true
end

local function rescan_wifi()
    if Overlay.is_preview() then
        return
    end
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
    local p = Common.service("WifiRescan")
    if not attach_finally(p, finish) then
        finish()
        return
    end
    local delay_fn = (Zenith :: any).delay
    if type(delay_fn) == "function" then
        attach_finally(Zenith.delay(5000), finish)
    end
end

Keys.on("network", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        if Store.get("ui.network.password_for", "") ~= "" then
            Store.set("ui.network.password_for", "")
            return true
        end
        if Store.get("ephemeral:network.show_hidden", false) == true then
            Store.set("ephemeral:network.show_hidden", false)
            return true
        end
        local search_q = tostring(Store.get("ui.network.search", ""))
        if search_q ~= "" then
            Store.set("ui.network.search", "")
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
    local is_preview = Overlay.is_preview()

    local snap = if is_preview
        then { connected = true, type = "wifi", ssid = "Fibra_5G_Home", ip = "192.168.1.105", signal = 92 }
        else (Common.service("Network") or {})
    local connected = snap.connected == true
    local kind = if type(snap.type) == "string" then snap.type else "none"
    local ssid_now = if type(snap.ssid) == "string" then snap.ssid else ""
    local ip = if type(snap.ip) == "string" then snap.ip else ""
    local wifi_on = if is_preview then true else Common.service("WifiEnabled") -- nil: sem rádio detectável ou engine antigo
    local pending = tostring(Store.get("ui.network.password_for", ""))
    local search_filter = string.lower(string.match(tostring(Store.get("ui.network.search", "")), "^%s*(.-)%s*$") or "")
    local rescanning = Store.get("ephemeral:network.rescanning", false) == true
    local show_hidden = Store.get("ephemeral:network.show_hidden", false) == true
    local hidden_ssid = tostring(Store.get("ephemeral:network.hidden_ssid", ""))
    local hidden_pass = tostring(Store.get("ephemeral:network.hidden_pass", ""))

    local raw = if is_preview then {
        { ssid = "Fibra_5G_Home", signal = 92, security = "WPA2", in_use = true },
        { ssid = "Starlink_Guest", signal = 78, security = "--", in_use = false },
        { ssid = "CoffeeShop_5G", signal = 64, security = "WPA3", in_use = false },
        { ssid = "Vizinho_2.4G", signal = 45, security = "WPA2", in_use = false },
    } elseif wifi_on ~= false then Common.service("WifiScan") else nil

    local all_networks = dedupe(if type(raw) == "table" then raw else {})
    local networks: { any } = {}
    for _, n in ipairs(all_networks) do
        if search_filter == "" or string.find(string.lower(n.ssid), search_filter, 1, true) ~= nil then
            table.insert(networks, n)
        end
    end

    local status = if not connected then "Desconectado"
        elseif kind == "ethernet" then "Cabeada" .. (if ip ~= "" then " • " .. ip else "")
        else (if ssid_now ~= "" then ssid_now else "Wi-Fi") .. (if ip ~= "" then " • " .. ip else "")

    -- Barra de ferramentas com Wi-Fi toggle, Rede Oculta, Rescan e Avançado
    local control_row = Zenith.Box({
        direction = "row",
        gap = 6,
        width = "100%",
        children = {
            Overlay.button("network_wifi_toggle", if wifi_on == false then "wifi_off" else "wifi",
                -- Estado pelo destaque/ícone; rótulos curtos em 4 colunas iguais (antes "Wi-Fi ligado" virava "…")
                "Wi-Fi", "wifi:toggle", { accent = wifi_on ~= false, grow = true }),
            Overlay.button("network_toggle_hidden", if show_hidden then "close" else "wifi",
                if show_hidden then "Fechar" else "Oculta", function()
                    Store.set("ephemeral:network.show_hidden", not show_hidden)
                end, { accent = show_hidden, grow = true }),
            Overlay.button("network_quick_rescan", "refresh",
                if rescanning then "Buscando" else "Buscar", rescan_wifi, { accent = rescanning, grow = true }),
            Overlay.button("network_advanced", "settings", "Opções",
                "cmd:" .. (function()
                    local raw = tostring(Store.get("services.networkSettings", "foot -e nmtui"))
                    local env_term = if type(Zenith.env) == "function" then Zenith.env("TERMINAL") else nil
                    if env_term and env_term ~= "" and env_term ~= "foot" and raw == "foot -e nmtui" then
                        return env_term .. " -e nmtui"
                    end
                    return raw
                end)(), { grow = true }),
        },
    })

    local body: { any } = {
        Overlay.title(if not connected then "wifi_off" elseif kind == "ethernet" then "ethernet" else "wifi", "Rede", status),
        control_row,
    }

    -- Card de Rede Ativa Wi-Fi com ações rápidas de paridade QS (Desconectar, Esquecer com confirmação, QR Code)
    local active_wifi_hero: any = nil
    if connected and kind == "wifi" and ssid_now ~= "" then
        local is_forgetting = Store.get("ephemeral:network.forget." .. ssid_now, false) == true
        active_wifi_hero = Zenith.Box({
            id = "network_active_wifi_hero",
            direction = "column",
            gap = 6,
            width = "100%",
            height = ACTIVE_HERO_H,
            padding = { horizontal = 12, vertical = 8 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    children = {
                        Zenith.Box({ direction = "row", align_items = "center", gap = 8, flex_grow = 1, min_width = 0, children = {
                            Icons.node(signal_icon(snap.signal or 0), Theme.font.title, Theme.primary),
                            Zenith.Text({ text = ssid_now, font_size = Theme.font.label, font_weight = "bold", color = Theme.text, truncate = true }),
                            Icons.node("lock", Theme.font.caption, Theme.text_muted),
                        } }),
                        Zenith.Box({ direction = "row", align_items = "center", gap = 6, children = {
                            Zenith.Text({ text = string.format("%d%%", snap.signal or 0), font_family = Theme.mono, font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = if ip ~= "" then ip else "Conectado", font_family = if ip ~= "" then Theme.mono else nil, font_size = Theme.font.caption, font_weight = "bold", color = Theme.success }),
                        } }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    width = "100%",
                    children = {
                        Overlay.button("network_act_disconnect", "wifi_off", "Desconectar", function()
                            disconnect_wifi(ssid_now)
                        end, { grow = true, natural = true, danger = true }),
                        Overlay.button("network_act_forget", "trash", if is_forgetting then "Confirmar?" else "Esquecer", function()
                            if is_forgetting then
                                forget_wifi(ssid_now)
                            else
                                Store.set("ephemeral:network.forget." .. ssid_now, true)
                            end
                        end, { grow = true, natural = true, accent = is_forgetting, danger = is_forgetting }),
                        Overlay.button("network_act_qr", "qr", "QR Code", function()
                            show_qr_code(ssid_now)
                        end, { grow = true, natural = true }),
                    },
                }),
            },
        })
        table.insert(body, active_wifi_hero)
    end

    -- Card detalhado de Ethernet se conectado via cabo
    local ethernet_card: any = nil
    if kind == "ethernet" or (connected and ssid_now == "") then
        ethernet_card = Zenith.Box({
            id = "network_ethernet_card",
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = 36,
            padding = { horizontal = 10, vertical = 4 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    children = {
                        Icons.node("ethernet", Theme.font.title, Theme.primary),
                        Zenith.Text({ text = "Rede Cabeada Ethernet", font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                    },
                }),
                Zenith.Text({ text = if ip ~= "" then ip else "Conectado", font_family = if ip ~= "" then Theme.mono else nil, font_size = Theme.font.caption, color = Theme.success }),
            },
        })
        table.insert(body, ethernet_card)
    end

    -- Card compacto de tráfego em tempo real (RX/TX + sparkline de download) quando conectado
    local net_stats: any = if connected
        then (if is_preview
            then {
                rx_kbps = 1420,
                tx_kbps = 280,
                rx_history = { 420, 560, 480, 740, 980, 860, 1120, 1340, 1210, 1420 },
                tx_history = { 90, 110, 140, 180, 210, 190, 240, 260, 250, 280 },
            }
            else Common.service("NetStats"))
        else nil
    local has_traffic = connected and type(net_stats) == "table"
    if has_traffic then
        local rx_kbps = tonumber(net_stats.rx_kbps) or 0
        local tx_kbps = tonumber(net_stats.tx_kbps) or 0
        local rx_hist: { number } = {}
        if type(net_stats.rx_history) == "table" then
            for _, v in ipairs(net_stats.rx_history) do
                local n = tonumber(v)
                if n ~= nil then
                    table.insert(rx_hist, n)
                end
            end
        end
        table.insert(body, Zenith.Box({
            id = "network_traffic_card",
            direction = "column",
            justify_content = "space_between",
            gap = 4,
            width = "100%",
            height = TRAFFIC_H,
            padding = { horizontal = 7, vertical = 6 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    height = 12,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 8,
                            children = {
                                Zenith.Text({
                                    text = "↓ " .. format_speed(rx_kbps),
                                    font_family = Theme.mono,
                                    font_size = Theme.font.caption,
                                    font_weight = "bold",
                                    color = Theme.success,
                                }),
                                Zenith.Text({
                                    text = "↑ " .. format_speed(tx_kbps),
                                    font_family = Theme.mono,
                                    font_size = Theme.font.caption,
                                    font_weight = "bold",
                                    color = Theme.secondary,
                                }),
                            },
                        }),
                        Zenith.Text({
                            text = "Tráfego",
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                        }),
                    },
                }),
                Charts.sparkline(316, 22, rx_hist, {
                    stroke = Theme.success,
                    fill_alpha = 0.24,
                    dots = false,
                    highlight_last = true,
                    id = "network_rx_sparkline",
                }),
            },
        }))
    end

    -- Formulário para conexão a rede Wi-Fi oculta (Paridade Quickshell hiddenWifiCol)
    local hidden_card: any = nil
    if show_hidden then
        hidden_card = Zenith.Box({
            id = "network_hidden_form",
            direction = "column",
            gap = 6,
            width = "100%",
            height = HIDDEN_FORM_H,
            padding = { horizontal = 10, vertical = 8 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.primary,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Icons.node("wifi", Theme.font.body, Theme.primary),
                        Zenith.Text({ text = "Rede oculta", font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                    },
                }),
                Zenith.TextInput({
                    id = "network_hidden_ssid_input",
                    placeholder = "SSID",
                    text = hidden_ssid,
                    font_size = Theme.font.body,
                    color = Theme.text,
                    placeholder_color = Theme.text_muted,
                    accent_color = Theme.primary,
                    width = "100%",
                    height = 28,
                    on_change = function(val: string)
                        Store.set("ephemeral:network.hidden_ssid", val)
                    end,
                }),
                Zenith.TextInput({
                    id = "network_hidden_pass_input",
                    placeholder = "Senha (opcional)",
                    text = hidden_pass,
                    secret = true,
                    font_size = Theme.font.body,
                    color = Theme.text,
                    placeholder_color = Theme.text_muted,
                    accent_color = Theme.primary,
                    width = "100%",
                    height = 28,
                    on_change = function(val: string)
                        Store.set("ephemeral:network.hidden_pass", val)
                    end,
                    on_submit = function(val: string)
                        connect_hidden(hidden_ssid, if val ~= "" then val else nil)
                    end,
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "flex_end",
                    gap = 8,
                    width = "100%",
                    children = {
                        Overlay.button("network_hidden_cancel", "close", "Cancelar", function()
                            Store.set("ephemeral:network.show_hidden", false)
                        end),
                        Overlay.button("network_hidden_submit", "check", "Conectar", function()
                            connect_hidden(hidden_ssid, if hidden_pass ~= "" then hidden_pass else nil)
                        end, { accent = true }),
                    },
                }),
            },
        })
        table.insert(body, hidden_card)
    end

    if wifi_on ~= false and #all_networks > 3 then
        -- Campo de filtro de busca de redes Wi-Fi estilo Quickshell
        table.insert(body, Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 6,
            width = "100%",
            height = SEARCH_H,
            padding = { horizontal = 10, vertical = 2 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            children = {
                Icons.node("search", Theme.font.body, Theme.text_muted),
                Zenith.TextInput({
                    id = "network_search_input",
                    placeholder = "Buscar rede…",
                    text = tostring(Store.get("ui.network.search", "")),
                    font_size = Theme.font.caption,
                    color = Theme.text,
                    placeholder_color = Theme.text_muted,
                    accent_color = Theme.alpha(Theme.primary, 0),
                    flex_grow = 1,
                    height = 24,
                    on_change = function(val: string)
                        Store.set("ui.network.search", val)
                    end,
                }),
            },
        }))
    end

    table.insert(body, Overlay.label(if wifi_on == false then "Wi-Fi desligado" else "Redes Wi-Fi"))

    local rows = 0
    local network_rows: { any } = {}
    if wifi_on ~= false then
        for i, n in ipairs(networks) do
            rows += 1
            local ssid = n.ssid
            local expanded = pending == ssid and not n.in_use
            local on_click: any = nil
            if not is_preview and not n.in_use then
                on_click = if n.secure
                    then function() Store.set("ui.network.password_for", if expanded then "" else ssid) end
                    else function() connect(ssid, nil) end
            end
            table.insert(network_rows, Overlay.item("network_item_" .. tostring(i), {
                Zenith.Box({ direction = "row", align_items = "center", justify_content = "space_between", gap = 8, width = "100%", children = {
                    Zenith.Box({ direction = "row", align_items = "center", gap = 8, flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                        Icons.node(signal_icon(n.signal), Theme.font.title, if n.in_use then Theme.primary else Theme.text_muted),
                        Zenith.Text({ text = ssid, font_size = Theme.font.label, font_weight = if n.in_use then "bold" else "medium", color = Theme.text, truncate = true }),
                        if n.secure then Icons.node("lock", Theme.font.label, Theme.text_muted) else Zenith.Box({ width = 0, height = 0 }),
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
                        Icons.node("key", Theme.font.body, Theme.primary),
                        Zenith.TextInput({
                            id = "network_password_input",
                            placeholder = "Senha (vazio = salva)",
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
            table.insert(body, Overlay.empty("wifi_low", "Sem redes"))
            table.insert(body, Overlay.button("network_rescan", "refresh",
                if rescanning then "Procurando…" else "Procurar redes agora", rescan_wifi, { accent = rescanning }))
        else
            table.insert(body, Overlay.list("network_wifi_list", network_rows))
        end
    end

    local win_height = 0
    local extra_widgets_h = (if ethernet_card then 36 + GAP else 0)
        + (if active_wifi_hero then ACTIVE_HERO_H + GAP else 0)
        + (if has_traffic then TRAFFIC_H + GAP else 0)
        + (if hidden_card then HIDDEN_FORM_H + GAP else 0)
        + (if wifi_on ~= false and #all_networks > 3 then SEARCH_H + GAP else 0)

    if wifi_on == false then
        win_height = PAD_Y + TITLE_H + BTN_ROW_H + LABEL_H + 2 * GAP + extra_widgets_h
    else
        local base_wifi_h = PAD_Y + TITLE_H + BTN_ROW_H + LABEL_H + 3 * GAP + extra_widgets_h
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
