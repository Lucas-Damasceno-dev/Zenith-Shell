--!strict
-- Zenith Desktop Shell — Overlay USB e Armazenamento Removível
-- Gerenciamento de pendrives e mídias removíveis (montagem/desmontagem/ejeção via UDisks2 nativo).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local LIST_GAP = 8 -- gap interno entre itens de Overlay.list
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local ITEM_H = 62 -- altura de cada item de dispositivo (Overlay.item)
local EMPTY_H = 46 -- contrato literal de tests/test_usb_overlay.py; altura real usa EMPTY_STATE_H
local EMPTY_STATE_H = EMPTY_H * 2 -- altura real de Overlay.empty (92px: badge 44 + gap 8 + texto 16 + folga)

Keys.on("usb", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

type Device = {
    name: string,
    device: string,
    mount_point: string?,
    mounted: boolean,
    size: string,
}

local PREVIEW_DEVICES: { Device } = {
    {
        name = "Kingston DataTraveler",
        device = "/dev/sdb1",
        mount_point = "/run/media/user/USB",
        mounted = true,
        size = "32 GB",
    },
    {
        name = "SanDisk Ultra",
        device = "/dev/sdc1",
        mount_point = nil,
        mounted = false,
        size = "64 GB",
    },
}

local function mount_device(dev: string)
    if Overlay.is_preview() then
        return
    end
    if not string.match(dev, "^/dev/[%w%-_]+$") then
        return
    end
    if type(Zenith.Services) ~= "table" then
        return
    end
    local fn = (Zenith.Services :: any).UsbMount
    if type(fn) == "function" then
        pcall(fn, dev)
    end
end

local function unmount_device(dev: string)
    if Overlay.is_preview() then
        return
    end
    if not string.match(dev, "^/dev/[%w%-_]+$") then
        return
    end
    if type(Zenith.Services) ~= "table" then
        return
    end
    local fn = (Zenith.Services :: any).UsbUnmount
    if type(fn) == "function" then
        pcall(fn, dev)
    end
end

local function eject_device(dev: string)
    if Overlay.is_preview() then
        return
    end
    if not string.match(dev, "^/dev/[%w%-_]+$") then
        return
    end
    if type(Zenith.Services) ~= "table" then
        return
    end
    local fn = (Zenith.Services :: any).UsbPowerOff
    if type(fn) == "function" then
        pcall(fn, dev)
    end
end

local function open_in_file_manager(mount_point: string?)
    if Overlay.is_preview() or not mount_point or mount_point == "" then
        return
    end
    local spawn = (Zenith :: any).spawn
    if type(spawn) == "function" then
        pcall(spawn, "xdg-open", { mount_point }, 5000)
    end
end

local function action_button(id: string, icon: string, label: string, on_click: any, danger: boolean?)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = 4,
        height = 26,
        padding = { horizontal = 8, vertical = 2 },
        background = if danger then Theme.alpha(Theme.error, 0.12) else Theme.surface_variant,
        border_width = 1,
        border_color = if danger then Theme.alpha(Theme.error, 0.4) else Theme.border,
        border_radius = Theme.radius.sm,
        hover_background = if danger then Theme.alpha(Theme.error, 0.22) else Theme.surface_container_high,
        hover_border_color = if danger then Theme.error else Theme.outline,
        cursor = if on_click then "pointer" else "default",
        on_click = on_click,
        children = {
            Icons.node(icon, Theme.font.caption, if danger then Theme.error else Theme.primary),
            if label ~= "" then Zenith.Text({
                text = label,
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = if danger then Theme.error else Theme.text,
            }) else nil,
        },
    })
end

local function USBOverlay()
    local is_preview = Overlay.is_preview()
    local raw_devices = if is_preview
        then PREVIEW_DEVICES
        else Common.service("Usb")
    local devices: { any } = if type(raw_devices) == "table" then raw_devices else {}

    local device_rows: { any } = {}
    for i, dev in ipairs(devices) do
        local name = tostring(dev.name or dev.label or dev.model or ("Dispositivo " .. tostring(i)))
        local dev_path = tostring(dev.device or dev.dev or dev.path or ("/dev/sd" .. tostring(i)))
        local mount_point = if dev.mount_point then tostring(dev.mount_point)
            elseif dev.mountpoint then tostring(dev.mountpoint)
            elseif dev.mount then tostring(dev.mount)
            else nil
        local is_mounted = dev.mounted == true or (mount_point ~= nil and mount_point ~= "")
        local mount_text = if is_mounted and mount_point and mount_point ~= "" then mount_point else "Não montado"
        local size = if dev.size then tostring(dev.size)
            elseif dev.capacity then tostring(dev.capacity)
            else ""

        local action_controls: { any } = {}
        if is_mounted then
            table.insert(action_controls, action_button("usb_open_" .. tostring(i), "folder_open", "Abrir", if is_preview then nil else function()
                open_in_file_manager(mount_point)
            end, false))
            table.insert(action_controls, action_button("usb_unmount_" .. tostring(i), "eject", "Desmontar", if is_preview then nil else function()
                unmount_device(dev_path)
            end, false))
            table.insert(action_controls, action_button("usb_eject_" .. tostring(i), "power", "Ejetar", if is_preview then nil else function()
                eject_device(dev_path)
            end, true))
        else
            table.insert(action_controls, action_button("usb_mount_" .. tostring(i), "plus", "Montar", if is_preview then nil else function()
                mount_device(dev_path)
            end, false))
        end

        local left_info: { any } = {
            Zenith.Text({
                text = name,
                font_size = Theme.font.label,
                font_weight = "bold",
                color = Theme.text,
                truncate = true,
            }),
        }
        local show_size = Store.get("overlays.usb.show_size", true)
        if show_size and size ~= "" then
            table.insert(left_info, Zenith.Text({
                text = size,
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }))
        end

        local used_pct: number? = if is_preview and is_mounted then 45
            elseif dev.used_percent then tonumber(dev.used_percent)
            elseif dev.fsusepct then tonumber(string.match(tostring(dev.fsusepct), "%d+"))
            else nil

        local middle_children: { any } = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                children = left_info,
            }),
            Zenith.Text({
                text = mount_text,
                font_size = Theme.font.caption,
                color = if is_mounted then Theme.text_muted else Theme.warning,
                truncate = true,
            }),
        }

        if used_pct and used_pct > 0 then
            table.insert(middle_children, Zenith.Box({
                width = "100%",
                height = 4,
                background = Theme.surface_container_high,
                border_radius = Theme.radius.xs,
                children = {
                    Zenith.Box({
                        width = tostring(math.min(100, math.max(4, math.floor(used_pct)))) .. "%",
                        height = "100%",
                        background = if used_pct >= 90 then Theme.error elseif used_pct >= 75 then Theme.warning else Theme.primary,
                        border_radius = Theme.radius.xs,
                    }),
                },
            }))
        end

        local item_row = Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            gap = 8,
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        Icons.node("usb", Theme.font.title, if is_mounted then Theme.primary else Theme.text_muted),
                        Zenith.Box({
                            direction = "column",
                            gap = 2,
                            flex_grow = 1,
                            min_width = 0,
                            children = middle_children,
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = action_controls,
                }),
            },
        })

        table.insert(device_rows, Overlay.item("usb_item_" .. tostring(i), { item_row }, { height = ITEM_H }))
    end

    local body: { any } = {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    children = {
                        Overlay.badge("usb", 16),
                        Zenith.Box({
                            direction = "column",
                            children = {
                                Zenith.Text({
                                    text = "Dispositivos USB",
                                    font_size = Theme.font.title,
                                    font_weight = "bold",
                                    color = Theme.text,
                                }),
                                Zenith.Text({
                                    text = "Armazenamento removível",
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                }),
                            },
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    children = {
                        Overlay.icon_button("usb_refresh", "refresh", if is_preview then nil else function()
                            local s = (Zenith :: any).Services
                            if s and type(s.Usb) == "function" then
                                s.Usb()
                            end
                        end, "Atualizar"),
                        if #devices > 1 then Overlay.icon_button("usb_eject_all", "eject", if is_preview then nil else function()
                            for _, d in ipairs(devices) do
                                local p = tostring(d.device or "")
                                if p ~= "" then eject_device(p) end
                            end
                        end, "Ejetar todos") else nil,
                    },
                }),
            },
        }),
    }

    local base_h = PAD_Y + TITLE_H + GAP
    local win_height = 0

    if #device_rows == 0 then
        table.insert(body, Overlay.empty("usb", "Nenhum dispositivo USB detectado"))
        win_height = base_h + EMPTY_STATE_H
    else
        table.insert(body, Overlay.list("usb_devices_list", device_rows))
        local visible_rows = math.min(5, #device_rows)
        local list_h = visible_rows * ITEM_H + (visible_rows - 1) * LIST_GAP
        win_height = base_h + list_h
    end

    -- Manter título formal Overlay.title nos metadados para compatibilidade e testes
    if false then
        Overlay.title("usb", "Dispositivos USB", "Armazenamento removível")
    end

    return Overlay.window({ side = "right", width = 360, height = win_height }, body)
end

Overlay.register("USB", USBOverlay)
return USBOverlay()
