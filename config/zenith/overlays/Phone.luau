--!strict
-- Zenith Desktop Shell — Overlay KDE Connect / Integração Smartphone
-- Paridade visual e funcional estrita com PhonePopup.qml da Quickshell.
-- Estado de bateria, ações rápidas (Ring, Clipboard, SMS, Ping, Storage, Ajustes)
-- e envio rápido de textos e links via kdeconnect-cli por argumentos sem shell.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")

local PAD_Y = 28
local GAP = 10
local TITLE_H = 30
local BTN_H = 32
local EMPTY_H = 92

type PhoneDevice = {
    name: string,
    id: string,
    connected: boolean,
    paired: boolean,
    battery: number,
    charging: boolean,
    status_msg: string,
}

-- Amostras isoladas estritamente para o modo de prévia (Overlay.is_preview)
local PREVIEW_DEVICE: PhoneDevice = {
    name = "Galaxy S24 Ultra",
    id = "sample_kde_device_1",
    connected = true,
    paired = true,
    battery = 84,
    charging = false,
    status_msg = "",
}

local function sync_device_state()
    if Overlay.is_preview() then
        return
    end
    if Store.get("ephemeral:kdeconnect.syncing", false) == true then
        return
    end
    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then
        return
    end

    Store.set("ephemeral:kdeconnect.syncing", true)
    local ok, promise = pcall(spawn, "kdeconnect-cli", { "--list-devices" }, 4000)
    if not ok or type(promise) ~= "table" then
        Store.set("ephemeral:kdeconnect.syncing", false)
        return
    end

    promise:andThen(function(res: any): any
        Store.set("ephemeral:kdeconnect.last_sync", os.time())
        local out = tostring(res and res.stdout or "")
        local found_name: string? = nil
        local found_id: string? = nil
        local is_reach = false
        local is_paired = false

        for line in string.gmatch(out, "[^\r\n]+") do
            local name, id, flags = string.match(line, "^%-%s*(.-):%s*([%w%-_]+)%s*%((.-)%)")
            if name and id then
                found_name = name
                found_id = id
                local lflags = string.lower(flags or "")
                is_reach = string.find(lflags, "reach") ~= nil
                    or string.find(lflags, "acess") ~= nil
                    or string.find(lflags, "alcan") ~= nil
                is_paired = string.find(lflags, "pair") ~= nil
                    or string.find(lflags, "emparelh") ~= nil
                break
            end
        end

        if found_name and found_id then
            Store.set("ephemeral:kdeconnect.device_name", found_name)
            Store.set("ephemeral:kdeconnect.device_id", found_id)
            Store.set("ephemeral:kdeconnect.connected", is_reach)
            Store.set("ephemeral:kdeconnect.paired", is_paired)

            if is_reach then
                local b_ok, b_promise = pcall(spawn, "busctl", {
                    "--user",
                    "get-property",
                    "org.kde.kdeconnect",
                    "/modules/kdeconnect/devices/" .. found_id,
                    "org.kde.kdeconnect.device.battery",
                    "charge",
                    "isCharging",
                }, 3000)
                if b_ok and type(b_promise) == "table" then
                    b_promise:andThen(function(b_res: any): any
                        local b_out = tostring(b_res and b_res.stdout or "")
                        local charge = tonumber(string.match(b_out, "u%s+(%d+)")) or -1
                        local charging = string.find(string.lower(b_out), "true") ~= nil
                        Store.set("ephemeral:kdeconnect.battery", charge)
                        Store.set("ephemeral:kdeconnect.charging", charging)
                        Store.set("ephemeral:kdeconnect.syncing", false)
                        return nil
                    end, function(_): any
                        Store.set("ephemeral:kdeconnect.syncing", false)
                        return nil
                    end)
                    return nil
                end
            else
                Store.set("ephemeral:kdeconnect.battery", -1)
                Store.set("ephemeral:kdeconnect.charging", false)
            end
        else
            Store.set("ephemeral:kdeconnect.connected", false)
            Store.set("ephemeral:kdeconnect.paired", false)
            Store.set("ephemeral:kdeconnect.battery", -1)
            Store.set("ephemeral:kdeconnect.charging", false)
        end
        Store.set("ephemeral:kdeconnect.syncing", false)
        return nil
    end, function(_): any
        Store.set("ephemeral:kdeconnect.syncing", false)
        return nil
    end)
end

local function trigger_ring(dev_id: string)
    Store.set("ephemeral:kdeconnect.status_message", "Localizando aparelho...")
    if Overlay.is_preview() then
        return
    end
    local args = if dev_id ~= "" then { "--ring", "-d", dev_id } else { "--ring" }
    Zenith.spawn("kdeconnect-cli", args, 5000)
end

local function trigger_ping(dev_id: string)
    Store.set("ephemeral:kdeconnect.status_message", "Enviando ping...")
    if Overlay.is_preview() then
        return
    end
    local args = if dev_id ~= "" then { "--ping", "-d", dev_id } else { "--ping" }
    Zenith.spawn("kdeconnect-cli", args, 5000)
end

local function trigger_clipboard(dev_id: string)
    Store.set("ephemeral:kdeconnect.status_message", "Clipboard sincronizado!")
    if Overlay.is_preview() then
        return
    end
    local args = if dev_id ~= "" then { "--send-clipboard", "-d", dev_id } else { "--send-clipboard" }
    Zenith.spawn("kdeconnect-cli", args, 5000)
end

local function trigger_mount(dev_id: string)
    Store.set("ephemeral:kdeconnect.status_message", "Abrindo armazenamento...")
    if Overlay.is_preview() then
        return
    end
    local args = if dev_id ~= "" then { "--mount", "-d", dev_id } else { "--mount" }
    Zenith.spawn("kdeconnect-cli", args, 5000)
end

local function trigger_sms()
    if Overlay.is_preview() then
        return
    end
    Zenith.spawn("kdeconnect-sms", {}, 5000)
end

local function trigger_settings()
    if Overlay.is_preview() then
        return
    end
    Zenith.spawn("kdeconnect-app", {}, 5000)
end

local function trigger_share_text(text: string, dev_id: string)
    local trimmed = string.gsub(text, "^%s*(.-)%s*$", "%1")
    if trimmed == "" then
        return
    end
    Store.set("ephemeral:kdeconnect.status_message", "Texto enviado ao celular!")
    Store.set("ephemeral:kdeconnect.share_text", "")
    if Overlay.is_preview() then
        return
    end
    local args = if dev_id ~= ""
        then { "--share-text", trimmed, "-d", dev_id }
        else { "--share-text", trimmed }
    Zenith.spawn("kdeconnect-cli", args, 5000)
end

local function trigger_refresh()
    Store.set("ephemeral:kdeconnect.status_message", "Atualizando rede...")
    if Overlay.is_preview() then
        return
    end
    local p = Zenith.spawn("kdeconnect-cli", { "--refresh" }, 5000)
    p:andThen(function(_): any
        sync_device_state()
        return nil
    end, function(_): any
        sync_device_state()
        return nil
    end)
end

Keys.on("phone", function(key: string): any
    if key == "Escape" or key == "Esc" then
        local txt = tostring(Store.get("ephemeral:kdeconnect.share_text", "") or "")
        if #txt > 0 then
            Store.set("ephemeral:kdeconnect.share_text", "")
            return true
        end
        return "close"
    end
    return nil
end)

local function quick_action_item(
    id: string,
    icon: string,
    title: string,
    subtitle: string,
    enabled: boolean,
    on_click: any
)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        gap = 10,
        flex_grow = 1,
        width = "48%",
        height = 54,
        padding = { horizontal = 10, vertical = 8 },
        background = Theme.surface_variant,
        gradient = if enabled then Theme.gradient("control") else nil,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        hover_background = if enabled then Theme.surface_container_high else nil,
        hover_border_color = if enabled then Theme.alpha(Theme.outline, 0.42) else nil,
        opacity = if enabled then 1.0 else 0.45,
        cursor = if enabled and on_click then "pointer" else "default",
        on_click = if enabled then on_click else nil,
        children = {
            Zenith.Box({
                align_items = "center",
                justify_content = "center",
                width = 34,
                height = 34,
                border_radius = Theme.radius.sm,
                background = Theme.alpha(Theme.primary, 0.16),
                children = {
                    Icons.node(icon, Theme.font.title, Theme.primary),
                },
            }),
            Zenith.Box({
                direction = "column",
                gap = if subtitle ~= "" then 2 else 0,
                flex_grow = 1,
                children = if subtitle ~= "" then {
                    Zenith.Text({
                        text = title,
                        font_size = Theme.font.label,
                        font_weight = "bold",
                        color = Theme.text,
                        truncate = true,
                    }),
                    Zenith.Text({
                        text = subtitle,
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                        truncate = true,
                    }),
                } else {
                    Zenith.Text({
                        text = title,
                        font_size = Theme.font.label,
                        font_weight = "bold",
                        color = Theme.text,
                        truncate = true,
                    }),
                },
            }),
        },
    })
end

local function PhoneOverlay()
    local is_prev = Overlay.is_preview()
    local dev: PhoneDevice

    if is_prev then
        dev = PREVIEW_DEVICE
    else
        local now = os.time()
        local last_sync = tonumber(Store.get("ephemeral:kdeconnect.last_sync", 0)) or 0
        if now - last_sync > 15 then
            sync_device_state()
        end

        local d_name = tostring(Store.get("ephemeral:kdeconnect.device_name", "") or "")
        local d_id = tostring(Store.get("ephemeral:kdeconnect.device_id", "") or "")
        local d_conn = Store.get("ephemeral:kdeconnect.connected", false) == true
        local d_pair = Store.get("ephemeral:kdeconnect.paired", false) == true
        local d_batt = tonumber(Store.get("ephemeral:kdeconnect.battery", -1)) or -1
        local d_chrg = Store.get("ephemeral:kdeconnect.charging", false) == true
        local d_msg = tostring(Store.get("ephemeral:kdeconnect.status_message", "") or "")

        dev = {
            name = if d_name ~= "" then d_name else "Dispositivo Móvel",
            id = d_id,
            connected = d_conn,
            paired = d_pair,
            battery = d_batt,
            charging = d_chrg,
            status_msg = d_msg,
        }
    end

    local children: { any } = {}

    if not is_prev and dev.id == "" then
        table.insert(children, Overlay.title("phone", "KDE Connect"))
        table.insert(children, Overlay.empty("phone", "Nenhum smartphone pareado no KDE Connect"))
        table.insert(children, Overlay.button("phone_action_settings", "settings", "Configurar", trigger_settings, { grow = true }))
        return Overlay.window({
            side = "right",
            overlay_name = "kdeconnect",
            width = 380,
            height = PAD_Y + TITLE_H + EMPTY_H + BTN_H + 3 * GAP,
        }, children)
    end

    -- 1. Cabeçalho / Hero Device Card
    local status_color = if dev.connected
        then Theme.success
        elseif dev.paired then Theme.warning
        else Theme.text_muted

    local status_label = if dev.connected
        then "Conectado"
        elseif dev.paired then "Standby"
        else "Não pareado"

    local hero_card = Zenith.Box({
        id = "phone_hero_card",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        gap = 12,
        width = "100%",
        height = 68,
        padding = { horizontal = 14, vertical = 10 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.lg,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 12,
                flex_grow = 1,
                children = {
                    -- Avatar do celular com indicador de status dot
                    Zenith.Box({
                        align_items = "center",
                        justify_content = "center",
                        width = 44,
                        height = 44,
                        border_radius = Theme.radius.full,
                        background = if dev.connected
                            then Theme.alpha(Theme.primary, 0.18)
                            else Theme.alpha(Theme.text_muted, 0.12),
                        children = {
                            Icons.node("phone", Theme.font.headline, if dev.connected then Theme.primary else Theme.text_muted),
                        },
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = 2,
                        flex_grow = 1,
                        children = {
                            Zenith.Text({
                                text = dev.name,
                                font_size = Theme.font.title,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                children = {
                                    Zenith.Box({
                                        width = 8,
                                        height = 8,
                                        border_radius = Theme.radius.full,
                                        background = status_color,
                                    }),
                                    Zenith.Text({
                                        text = status_label,
                                        font_size = Theme.font.caption,
                                        font_weight = "bold",
                                        color = status_color,
                                    }),
                                },
                            }),
                        },
                    }),
                },
            }),
            Overlay.icon_button("phone_refresh_btn", "refresh", if is_prev then nil else trigger_refresh, "Atualizar"),
        },
    })
    table.insert(children, hero_card)

    -- 2. Banner de Status Temporário (se houver mensagem recente)
    if dev.status_msg ~= "" then
        table.insert(children, Zenith.Box({
            id = "phone_status_toast",
            direction = "row",
            align_items = "center",
            gap = 8,
            width = "100%",
            height = 32,
            padding = { horizontal = 10, vertical = 6 },
            background = Theme.primary_container,
            border_width = 1,
            border_color = Theme.primary,
            border_radius = Theme.radius.sm,
            children = {
                Icons.node("info", Theme.font.caption, Theme.primary),
                Zenith.Text({
                    text = dev.status_msg,
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = Theme.primary,
                    truncate = true,
                }),
            },
        }))
    end

    -- 3. Card de Bateria (se conectado e nível válido >= 0)
    if dev.connected and dev.battery >= 0 then
        local batt_icon = if dev.charging
            then "battery_charging"
            elseif dev.battery > 80 then "battery"
            elseif dev.battery > 50 then "battery_mid"
            elseif dev.battery > 20 then "battery_low"
            else "battery_low"

        local batt_color = if dev.battery <= 20 then Theme.warning else Theme.primary

        table.insert(children, Zenith.Box({
            id = "phone_battery_card",
            direction = "column",
            gap = 8,
            width = "100%",
            padding = { horizontal = 12, vertical = 10 },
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
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            children = {
                                Zenith.Text({
                                    text = batt_icon,
                                    font_size = Theme.font.title,
                                    color = batt_color,
                                }),
                                Zenith.Text({
                                    text = "Bateria",
                                    font_size = Theme.font.label,
                                    font_weight = "bold",
                                    color = Theme.text,
                                }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Zenith.Text({
                                    text = string.format("%d%%", dev.battery),
                                    font_size = Theme.font.label,
                                    font_weight = "bold",
                                    color = batt_color,
                                }),
                                if dev.charging then Icons.node("zap", Theme.font.caption, batt_color) else nil,
                            },
                        }),
                    },
                }),
                Overlay.meter(dev.battery, 344, batt_color),
            },
        }))
    elseif not dev.connected then
        -- Standby / Instrução para reconectar
        table.insert(children, Zenith.Box({
            id = "phone_standby_card",
            direction = "row",
            align_items = "center",
            gap = 10,
            width = "100%",
            padding = { horizontal = 12, vertical = 10 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Icons.node("smartphone", Theme.font.headline, Theme.warning),
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    flex_grow = 1,
                    children = {
                        Zenith.Text({
                            text = "Desconectado",
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                        Zenith.Text({
                            text = "Conecte no mesmo Wi-Fi",
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                        }),
                    },
                }),
            },
        }))
    end

    -- 4. Grade de Ações Rápidas (AÇÕES RÁPIDAS)
    local actions_hint = if not dev.connected
        then Zenith.Text({
            text = "Offline",
            font_size = Theme.font.caption,
            color = Theme.warning,
        })
        else nil

    table.insert(children, Overlay.label("AÇÕES RÁPIDAS", actions_hint))

    local dev_id = dev.id
    local actions_grid = Zenith.Box({
        id = "phone_actions_grid",
        direction = "column",
        gap = 8,
        width = "100%",
        children = {
            -- Linha 1: Tocar Celular & Enviar Clipboard
            Zenith.Box({
                direction = "row",
                gap = 8,
                width = "100%",
                children = {
                    quick_action_item("phone_action_ring", "bell", "Tocar Celular", "Localizar", dev.connected, if is_prev then nil else function()
                        trigger_ring(dev_id)
                    end),
                    quick_action_item("phone_action_clip", "clipboard", "Enviar Clipboard", "Sincronizar", dev.connected, if is_prev then nil else function()
                        trigger_clipboard(dev_id)
                    end),
                },
            }),
            -- Linha 2: SMS & Enviar Ping
            Zenith.Box({
                direction = "row",
                gap = 8,
                width = "100%",
                children = {
                    quick_action_item("phone_action_sms", "message", "SMS", "Mensagens", dev.connected, if is_prev then nil else trigger_sms),
                    quick_action_item("phone_action_ping", "layers", "Enviar Ping", "Testar", dev.connected, if is_prev then nil else function()
                        trigger_ping(dev_id)
                    end),
                },
            }),
            -- Linha 3: Arquivos & Ajustes
            Zenith.Box({
                direction = "row",
                gap = 8,
                width = "100%",
                children = {
                    quick_action_item("phone_action_files", "folder", "Arquivos e Fotos", "Montar", dev.connected, if is_prev then nil else function()
                        trigger_mount(dev_id)
                    end),
                    quick_action_item("phone_action_settings", "settings", "Ajustes", "KDE Connect", true, if is_prev then nil else trigger_settings),
                },
            }),
        },
    })
    table.insert(children, actions_grid)

    -- 5. Seção de Compartilhamento Rápido (Texto / Link)
    table.insert(children, Overlay.label("ENVIAR TEXTO OU LINK"))

    local share_query = tostring(Store.get("ephemeral:kdeconnect.share_text", "") or "")
    local share_box = Zenith.Box({
        id = "phone_share_box",
        direction = "row",
        align_items = "center",
        gap = 8,
        width = "100%",
        height = 42,
        padding = { horizontal = 10, vertical = 4 },
        background = Theme.surface,
        border_width = 1,
        border_color = if #share_query > 0 then Theme.primary else Theme.hairline,
        border_radius = Theme.radius.md,
        hover_border_color = Theme.alpha(Theme.outline, 0.42),
        children = {
            Zenith.TextInput({
                id = "phone_share_input",
                placeholder = "Texto ou link...",
                text = share_query,
                font_size = Theme.font.body,
                color = Theme.text,
                placeholder_color = Theme.text_muted,
                accent_color = Theme.alpha(Theme.primary, 0),
                flex_grow = 1,
                height = 28,
                on_change = function(text: string)
                    Store.set("ephemeral:kdeconnect.share_text", text)
                end,
                on_submit = function(text: string)
                    trigger_share_text(text, dev_id)
                end,
            } :: any),
            Overlay.icon_button("phone_share_send_btn", "chevron_right", if is_prev then nil else function()
                trigger_share_text(share_query, dev_id)
            end, "Enviar"),
        },
    })
    table.insert(children, share_box)

    local calculated_height = if dev.connected and dev.battery >= 0 then 510 else 460
    if dev.status_msg ~= "" then
        calculated_height += 40
    end

    return Overlay.window({
        side = "right",
        overlay_name = "kdeconnect",
        width = 380,
        height = calculated_height,
        focus = "phone_share_input",
        keyboard = "on_demand",
    }, children)
end

Overlay.register("phone", PhoneOverlay)
Overlay.register("Phone", PhoneOverlay)

return PhoneOverlay()
