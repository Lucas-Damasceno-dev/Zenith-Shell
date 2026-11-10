--!strict
-- Zenith Desktop Shell — Overlay DockMenu (Menu de Contexto do Dock)
-- Aberto via clique direito num ícone do dock ou no fundo (popup:toggle:DockMenu).
-- Ações: focar janelas, nova janela, fixar/desafixar e fechar todas as janelas.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")
local DockPins = Zenith.import("core/dock_pins")

-- Layout e geometria
local PAD_Y = 28
local GAP = 10
local TITLE_H = 30
local BTN_H = 34
local LABEL_H = 16
local ITEM_H = 32
local EMPTY_H = 46
local LIST_GAP = 6
local WIDTH = 280

Keys.on("dockmenu", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

type AppInfo = {
    class: string,
    name: string?,
    exec: string?,
    icon: string?,
    is_pinned: boolean?,
}

type ClientInfo = {
    address: string,
    title: string?,
    class: string?,
    focused: boolean?,
}

local SAMPLE_APP: AppInfo = {
    class = "firefox",
    name = "Firefox",
    exec = "firefox",
    icon = "firefox",
    is_pinned = true,
}

local SAMPLE_CLIENTS: { ClientInfo } = {
    { address = "sample:1", title = "GitHub — Pull Requests", class = "firefox", focused = true },
    { address = "sample:2", title = "Zenith Shell Documentation", class = "firefox", focused = false },
}

local function DockMenuOverlay(): any
    local is_prev = Overlay.is_preview()
    local raw_app = Store.get("ephemeral:dock.menu", nil)
    local app: AppInfo? = if is_prev then SAMPLE_APP elseif type(raw_app) == "table" then raw_app else nil

    local app_clients: { ClientInfo } = {}
    if is_prev then
        app_clients = SAMPLE_CLIENTS
    elseif app and app.class and app.class ~= "" then
        local ok, live_clients = pcall(function()
            local fn = if Zenith.Services and type(Zenith.Services.Clients) == "function" then Zenith.Services.Clients else nil
            if fn then
                return fn()
            end
            return {}
        end)
        if ok and type(live_clients) == "table" then
            local target_class = string.lower(app.class)
            for _, c in ipairs(live_clients) do
                if type(c) == "table" and type(c.class) == "string" and string.lower(c.class) == target_class then
                    table.insert(app_clients, {
                        address = tostring(c.address or ""),
                        title = if type(c.title) == "string" and c.title ~= "" then c.title else nil,
                        class = c.class,
                        focused = c.focused == true,
                    })
                end
            end
        end
    end

    if not app then
        local body: { any } = {
            Overlay.title("󱂬", "Dock", "Barra de tarefas"),
            Overlay.empty("󱂬", "Nenhum aplicativo selecionado"),
            Overlay.button("dock_menu_settings", "󰒓", "Configurações do dock", if is_prev then nil else function()
                Store.set("ui.settings.category", "dock")
                Zenith.action("popup:toggle:Settings")
            end, { grow = true }),
        }
        local win_height = PAD_Y + TITLE_H + EMPTY_H + BTN_H + (2 * GAP)
        local card = Zenith.Box({
            direction = "column",
            gap = GAP,
            width = WIDTH,
            height = win_height,
            padding = 14,
            background = Theme.background,
            border_width = 1,
            border_color = Theme.alpha(Theme.outline, 0.35),
            border_radius = Theme.radius.xl,
            children = body,
        })
        if is_prev then
            return card
        end
        local dock_h = tonumber(Store.get("dock.height", 58)) or 58
        return Zenith.Window({
            anchor = "bottom",
            margins = { bottom = dock_h + 8 },
            width = WIDTH,
            height = win_height,
            layer = "overlay",
            keyboard = "on_demand",
            ui_scale = Overlay.ui_scale(),
            children = { card },
        })
    end

    local app_name = tostring(app.name or app.class or "Aplicativo")
    local app_icon = tostring(app.icon or app.class or "󱂬")
    local body: { any } = {
        Overlay.title(app_icon, app_name, app.class),
    }

    local sections_count = 1
    local content_height = TITLE_H

    if #app_clients > 0 then
        table.insert(body, Overlay.label("Janelas"))
        sections_count += 1
        content_height += LABEL_H

        local win_items: { any } = {}
        for i, client in ipairs(app_clients) do
            local win_title = client.title or app_name
            local win_addr = client.address
            local on_click_action: any = if is_prev then nil else ("focus:" .. win_addr)
            table.insert(win_items, Overlay.item("dock_menu_win_" .. tostring(i), {
                Zenith.Text({
                    text = win_title,
                    font_size = Theme.font.label,
                    color = Theme.text,
                    truncate = true,
                }),
            }, {
                height = ITEM_H,
                selected = client.focused,
                on_click = on_click_action,
            }))
        end

        local list_h = #app_clients * ITEM_H + (#app_clients - 1) * LIST_GAP
        table.insert(body, Zenith.Box({
            direction = "column",
            gap = LIST_GAP,
            width = "100%",
            children = win_items,
        }))
        sections_count += 1
        content_height += list_h
    end

    if app.exec and app.exec ~= "" then
        local on_launch: any = if is_prev then nil else ("launch:" .. app.exec)
        table.insert(body, Overlay.button("dock_menu_new_window", "󰐕", "Nova janela", on_launch, { grow = true }))
        sections_count += 1
        content_height += BTN_H
    end

    local is_pinned = if app.is_pinned ~= nil then app.is_pinned else (type(DockPins.is_pinned) == "function" and DockPins.is_pinned(app.class))
    local pin_label = if is_pinned then "Desafixar do dock" else "Fixar no dock"
    local on_pin: any = if is_prev then nil else function()
        if type(DockPins.toggle_pin) == "function" then
            DockPins.toggle_pin(app.class, app.name, app.exec, app.icon)
        end
        Zenith.close()
    end
    table.insert(body, Overlay.button("dock_menu_toggle_pin", "󰐃", pin_label, on_pin, { grow = true }))
    sections_count += 1
    content_height += BTN_H

    if #app_clients > 0 then
        local on_close_all: any = if is_prev then nil else function()
            for _, client in ipairs(app_clients) do
                if client.address and client.address ~= "" then
                    Zenith.dispatch("closewindow", "address:" .. client.address)
                end
            end
            Zenith.close()
        end
        -- Fallback dispatch:closewindow:address: para 1 janela ou teste estático
        if not is_prev and #app_clients == 1 and app_clients[1].address ~= "" then
            on_close_all = "dispatch:closewindow:address:" .. app_clients[1].address
        end
        table.insert(body, Overlay.button("dock_menu_close_all", "󰅖", "Fechar todas as janelas", on_close_all, { danger = true, grow = true }))
        sections_count += 1
        content_height += BTN_H
    end

    local win_height = PAD_Y + content_height + ((sections_count - 1) * GAP)
    local card = Zenith.Box({
        direction = "column",
        gap = GAP,
        width = WIDTH,
        height = win_height,
        padding = 14,
        background = Theme.background,
        border_width = 1,
        border_color = Theme.alpha(Theme.outline, 0.35),
        border_radius = Theme.radius.xl,
        children = body,
    })

    if is_prev then
        return card
    end

    local dock_h = tonumber(Store.get("dock.height", 58)) or 58
    return Zenith.Window({
        anchor = "bottom",
        margins = { bottom = dock_h + 8 },
        width = WIDTH,
        height = win_height,
        layer = "overlay",
        keyboard = "on_demand",
        ui_scale = Overlay.ui_scale(),
        children = { card },
    })
end

Overlay.register("DockMenu", DockMenuOverlay)
return DockMenuOverlay()
