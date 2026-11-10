--!strict
-- Zenith Desktop Shell — Dock
-- Superfície própria do engine (dock.enabled), ancorada na base. Fixados + abertos (agrupados por
-- classe, via Hyprland), ponto de estado e ampliação gaussiana sob o cursor (engine).
-- Clique: foca/minimiza (aberto) ou abre (fixado) • meio: nova instância/fecha janela • direito: fixa/desafixa.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")
local Overlay = Zenith.import("core/overlay")

export type PinnedApp = { name: string, exec: string, class: string, icon: string? }

local DEFAULT_PINNED: { PinnedApp } = {
    { name = "Terminal", exec = "foot", class = "foot", icon = "foot" },
    { name = "Navegador", exec = "brave", class = "brave-browser", icon = "brave-browser" },
}

local SAMPLE_PINNED: { PinnedApp } = {
    { name = "Terminal", exec = "foot", class = "foot", icon = "foot" },
    { name = "Navegador", exec = "brave", class = "brave-browser", icon = "brave-browser" },
    { name = "Editor", exec = "code", class = "code", icon = "code" },
    { name = "Arquivos", exec = "nautilus", class = "org.gnome.Nautilus", icon = "org.gnome.Nautilus" },
}

local SAMPLE_RUNNING_MAP: { [string]: any } = {
    spotify = { class = "spotify", title = "Spotify", address = "sample:1", addresses = { "sample:1" }, focused = false, count = 1 },
}
local SAMPLE_RUNNING_ORDER: { string } = { "spotify" }

local function pinned_list(): { PinnedApp }
    local stored = Store.get("dock.pinned", nil)
    if stored == nil then
        return DEFAULT_PINNED
    end
    if type(stored) == "table" then
        local out: { PinnedApp } = {}
        for _, p in ipairs(stored) do
            if type(p) == "table" and type(p.class) == "string" and p.class ~= "" then
                table.insert(out, { name = tostring(p.name or p.class), exec = tostring(p.exec or p.class), class = p.class, icon = p.icon })
            end
        end
        return out
    end
    return DEFAULT_PINNED
end

local function clean_exec(raw: string): string
    local tokens: { string } = {}
    for part in string.gmatch(raw, "%S+") do
        if not string.match(part, "^%%") then
            table.insert(tokens, part)
        end
    end
    local res = table.concat(tokens, " ")
    return if res ~= "" then res else raw
end

local function get_exec_basename(exec_str: string): string
    local first = string.match(exec_str, "^(%S+)") or exec_str
    local base = string.match(first, "([^/]+)$") or first
    return base
end

local function resolve_desktop_app(class: string, name: string): (string?, string?, string?)
    local get_apps = Zenith.Services.Launcher
    if type(get_apps) ~= "function" then
        return nil, nil, nil
    end

    local ok, apps = pcall(function()
        return get_apps("", 2000)
    end)
    if not ok or type(apps) ~= "table" then
        return nil, nil, nil
    end

    local class_low = string.lower(class)
    local name_low = string.lower(name)

    -- Passada 1: correspondência forte por StartupWMClass / classe / id / exec basename
    for _, app in ipairs(apps) do
        if type(app) == "table" then
            local wm_class = (app :: any).StartupWMClass or (app :: any).startup_wm_class or (app :: any).class
            if type(wm_class) == "string" and string.lower(wm_class) == class_low then
                local exec = if type(app.exec) == "string" and app.exec ~= "" then clean_exec(app.exec) else nil
                local icon = if type(app.icon) == "string" and app.icon ~= "" then app.icon else nil
                local resolved_name = if type(app.name) == "string" and app.name ~= "" then app.name else nil
                return exec, icon, resolved_name
            end

            local app_id = (app :: any).id
            if type(app_id) == "string" and app_id ~= "" then
                local id_low = string.lower(app_id)
                local id_stripped = string.gsub(id_low, "%.desktop$", "")
                if id_low == class_low or id_stripped == class_low then
                    local exec = if type(app.exec) == "string" and app.exec ~= "" then clean_exec(app.exec) else nil
                    local icon = if type(app.icon) == "string" and app.icon ~= "" then app.icon else nil
                    local resolved_name = if type(app.name) == "string" and app.name ~= "" then app.name else nil
                    return exec, icon, resolved_name
                end
            end

            if type(app.exec) == "string" and app.exec ~= "" then
                local base_low = string.lower(get_exec_basename(app.exec))
                if base_low == class_low then
                    local exec = clean_exec(app.exec)
                    local icon = if type(app.icon) == "string" and app.icon ~= "" then app.icon else nil
                    local resolved_name = if type(app.name) == "string" and app.name ~= "" then app.name else nil
                    return exec, icon, resolved_name
                end
            end
        end
    end

    -- Passada 2: correspondência por nome
    for _, app in ipairs(apps) do
        if type(app) == "table" and type(app.name) == "string" and app.name ~= "" then
            local app_name_low = string.lower(app.name)
            if app_name_low == class_low or (name_low ~= "" and app_name_low == name_low) then
                local exec = if type(app.exec) == "string" and app.exec ~= "" then clean_exec(app.exec) else nil
                local icon = if type(app.icon) == "string" and app.icon ~= "" then app.icon else nil
                local resolved_name = app.name
                return exec, icon, resolved_name
            end
        end
    end

    return nil, nil, nil
end

-- Janelas abertas agrupadas por classe (minúscula): quantidade, foco e endereço mais relevante
local function running_apps(): ({ [string]: any }, { string })
    local clients = Common.service("Clients")
    local map: { [string]: any } = {}
    local order: { string } = {}
    if type(clients) ~= "table" then
        return map, order
    end
    for _, c in ipairs(clients) do
        local class = if type(c.class) == "string" then c.class else ""
        if class ~= "" then
            local key = string.lower(class)
            local entry = map[key]
            if not entry then
                entry = {
                    class = class,
                    title = tostring(c.title or class),
                    address = tostring(c.address or ""),
                    addresses = {},
                    focused = false,
                    count = 0,
                }
                map[key] = entry
                table.insert(order, key)
            end
            entry.count += 1
            local c_addr = tostring(c.address or "")
            if c_addr ~= "" and not table.find(entry.addresses, c_addr) then
                table.insert(entry.addresses, c_addr)
            end
            if c.focused == true then
                entry.focused = true
                entry.address = tostring(c.address or entry.address)
            end
        end
    end
    return map, order
end

local function set_pinned(list: { PinnedApp })
    Store.set("dock.pinned", list)
end

local function Dock()
    local is_prev = Overlay.is_preview()
    local icon_size = math.max(28, math.min(64, tonumber(Store.get("dock.icon_size", 40)) or 40))
    local dock_h = tonumber(Store.get("dock.height", 58)) or 58
    local show_running = Store.get("dock.show_running", true) ~= false
    local multi_window_indicator = tostring(Store.get("dock.multi_window_indicator", "dots"))
    local pinned = if is_prev then SAMPLE_PINNED else pinned_list()
    local running: { [string]: any }
    local order: { string }
    if is_prev then
        running = SAMPLE_RUNNING_MAP
        order = SAMPLE_RUNNING_ORDER
    else
        running, order = running_apps()
    end

    local function app_icon(id: string, name: string, class: string, icon: string?, exec: string, run: any?, is_pinned: boolean)
        local focused = run ~= nil and run.focused
        local on_click: any = if is_prev then nil
            elseif not run then "launch:" .. exec
            elseif run.count > 1 then function()
                local addrs: { string } = if run and type(run.addresses) == "table" and #run.addresses > 0
                    then run.addresses
                    else (if run and run.address ~= "" then { run.address } else {})
                local live_clients = if type(Common.service) == "function" then Common.service("Clients") elseif Zenith.Services and type(Zenith.Services.Clients) == "function" then Zenith.Services.Clients() else nil
                if type(live_clients) == "table" and #live_clients > 0 then
                    local current_addrs: { string } = {}
                    local class_key = string.lower(class)
                    for _, c in ipairs(live_clients) do
                        if type(c) == "table" and type(c.class) == "string" and string.lower(c.class) == class_key then
                            local a = tostring(c.address or "")
                            if a ~= "" and not table.find(current_addrs, a) then
                                table.insert(current_addrs, a)
                            end
                        end
                    end
                    if #current_addrs > 0 then
                        addrs = current_addrs
                    end
                end
                if not addrs or #addrs == 0 then
                    return
                end
                local cycle_key = "ephemeral:dock.cycle." .. string.lower(class)
                local cur_idx = tonumber(Store.get(cycle_key, 0)) or 0
                local next_idx = (cur_idx % #addrs) + 1
                Store.set(cycle_key, next_idx)
                local target_addr = addrs[next_idx]
                if target_addr and target_addr ~= "" then
                    local clean_addr = if string.sub(target_addr, 1, 8) == "address:" then string.sub(target_addr, 9) else target_addr
                    local _action = "dispatch:focuswindow:address:" .. clean_addr
                    if type(Zenith.dispatch) == "function" then
                        Zenith.dispatch("focuswindow", "address:" .. clean_addr)
                    elseif Zenith.Services and type(Zenith.Services.FocusWindow) == "function" then
                        Zenith.Services.FocusWindow(clean_addr)
                    end
                end
            end
            elseif run.address ~= "" then "window:toggle_minimize:" .. run.address
            else "launch:" .. exec
        local dot_w = if focused then 14 elseif run then 5 else 0
        local indicator_color = if focused then Theme.primary elseif run then Theme.text_muted else "transparent"
        local indicator_node: any
        if run and run.count > 1 and multi_window_indicator == "dots" then
            local dot_count = math.min(3, run.count)
            local dot_nodes: { any } = {}
            for _ = 1, dot_count do
                table.insert(dot_nodes, Zenith.Box({
                    width = 4,
                    height = 4,
                    border_radius = 2,
                    background = indicator_color,
                }))
            end
            indicator_node = Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "center",
                gap = 2,
                height = 4,
                children = dot_nodes,
            })
        else
            indicator_node = Zenith.Box({
                width = math.max(dot_w, 1),
                height = 4,
                border_radius = 2,
                background = indicator_color,
            })
        end
        local middle_click_action = tostring(Store.get("dock.middle_click_action", "new_instance"))
        local middle_click_cmd = if middle_click_action == "close_window"
            then (if run and run.address ~= "" then "dispatch:closewindow:address:" .. run.address else nil)
            elseif middle_click_action == "none" then nil
            else (if exec ~= "" then "launch:" .. exec else nil)
        return Zenith.Box({
            id = id,
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 3,
            width = icon_size + 8,
            height = icon_size + 10,
            border_radius = Theme.radius.lg,
            background = if focused then Theme.primary_container else "transparent",
            hover_background = if focused or is_prev then nil else Theme.hover,
            cursor = if is_prev then "default" else "pointer",
            tooltip = name .. (if run and run.count > 1 then string.format(" • %d janelas", run.count) elseif run then " • aberto" else ""),
            on_click = on_click,
            on_middle_click = if is_prev then nil else middle_click_cmd,
            on_right_click = if is_prev then nil else function()
                local list = table.clone(pinned_list())
                if is_pinned then
                    for i = #list, 1, -1 do
                        if string.lower(list[i].class) == string.lower(class) then
                            table.remove(list, i)
                        end
                    end
                else
                    local res_exec, res_icon, res_name = resolve_desktop_app(class, name)
                    table.insert(list, {
                        name = res_name or name,
                        exec = res_exec or exec,
                        class = class,
                        icon = res_icon or icon or class,
                    })
                end
                set_pinned(list)
            end,
            children = {
                -- Nome do ícone XDG = classe com a caixa original (org.gnome.Nautilus), não minúsculas
                Zenith.Image({ src = icon or class, width = icon_size, height = icon_size }),
                indicator_node,
            },
        })
    end

    local items: { any } = {}
    local pinned_keys: { [string]: boolean } = {}
    local id_prefix = if is_prev then "dock_preview_" else "dock_"
    for i, p in ipairs(pinned) do
        local key = string.lower(p.class)
        pinned_keys[key] = true
        table.insert(items, app_icon(id_prefix .. "pinned_" .. tostring(i), p.name, p.class, p.icon, p.exec, running[key], true))
    end

    if show_running then
        local extra: { any } = {}
        for _, key in ipairs(order) do
            if not pinned_keys[key] then
                local run = running[key]
                table.insert(extra, app_icon(id_prefix .. "running_" .. key, run.title, run.class, nil, run.class, run, false))
            end
        end
        if #extra > 0 then
            table.insert(items, Zenith.Box({ width = 1, height = math.floor(icon_size * 0.7), background = Theme.border }))
            for _, node in ipairs(extra) do
                table.insert(items, node)
            end
        end
    end

    if is_prev then
        return Zenith.Box({
            id = "zenith_dock_preview",
            direction = "row",
            align_items = "center",
            justify_content = "center",
            width = "100%",
            height = dock_h,
            children = {
                Zenith.Box({
                    id = "zenith_dock_preview_capsule",
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    padding = { horizontal = 8, vertical = 1 },
                    background = Theme.surface,
                    border_width = 1,
                    border_color = Theme.border,
                    border_radius = Theme.radius.xl,
                    children = items,
                }),
            },
        })
    end

    return Zenith.Box({
        id = "zenith_dock",
        direction = "row",
        align_items = "flex_end",
        justify_content = "center",
        width = "100%",
        height = dock_h,
        padding = { bottom = 4 },
        on_right_click = "popup:toggle:Settings",
        children = {
            Zenith.Box({
                id = "zenith_dock_capsule",
                direction = "row",
                align_items = "center",
                gap = 4,
                padding = { horizontal = 8, vertical = 1 },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.border,
                border_radius = Theme.radius.xl,
                children = items,
            }),
        },
    })
end

Overlay.register("Dock", Dock)
return Dock()
