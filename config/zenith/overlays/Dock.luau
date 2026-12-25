--!strict
-- Zenith Desktop Shell — Dock
-- Superfície própria do engine (dock.enabled), ancorada na base. Fixados + abertos (agrupados por
-- classe, via Hyprland), ponto de estado e ampliação gaussiana sob o cursor (engine).
-- Clique: foca/minimiza (aberto) ou abre (fixado) • meio: nova instância/fecha janela • direito: fixa/desafixa.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")
local Overlay = Zenith.import("core/overlay")
local DockPins = Zenith.import("core/dock_pins")

export type PinnedApp = { name: string, exec: string, class: string, icon: string? }

local SAMPLE_PINNED: { PinnedApp } = {
    { name = "Terminal", exec = "foot", class = "foot", icon = "foot" },
    { name = "Navegador", exec = "brave", class = "brave-browser", icon = "brave-browser" },
    { name = "Editor", exec = "code", class = "code", icon = "code" },
    { name = "Arquivos", exec = "foot --app-id floating-yazi -e yazi", class = "floating-yazi", icon = "yazi" },
}

local SAMPLE_RUNNING_MAP: { [string]: any } = {
    spotify = { class = "spotify", title = "Spotify", address = "sample:1", addresses = { "sample:1" }, focused = false, count = 1 },
}
local SAMPLE_RUNNING_ORDER: { string } = { "spotify" }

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

-- Janelas no scratchpad / special workspace
local function count_scratchpad_clients(): number
    local clients = Common.service("Clients")
    if type(clients) ~= "table" then
        return 0
    end
    local count = 0
    for _, c in ipairs(clients) do
        if type(c) == "table" then
            local wid = tonumber(c.workspace_id or c.workspace)
            local wname = tostring(c.workspace_name or "")
            if c.special == true or (wid and wid < 0) or (wname ~= "" and string.find(string.lower(wname), "special", 1, true)) then
                count += 1
            end
        end
    end
    return count
end

-- Atualiza contagem real da lixeira via serviço nativo TrashCount
local function poll_trash_count()
    if Overlay.is_preview() then
        return
    end
    pcall(function()
        local native_tc = (Zenith.Services :: any).TrashCount
        if type(native_tc) == "function" then
            native_tc():andThen(function(count: any)
                if type(count) == "number" then
                    Store.set("ephemeral:dock.trash_count", count)
                end
                return nil
            end)
            return
        end
        if type(Store.get("ephemeral:dock.trash_count", nil)) ~= "number" then
            Store.set("ephemeral:dock.trash_count", 0)
        end
    end)
end

-- Atualiza lista real de arquivos recentes via serviço nativo RecentFiles
local function poll_recent_files()
    if Overlay.is_preview() then
        return
    end
    pcall(function()
        local native_rf = (Zenith.Services :: any).RecentFiles
        if type(native_rf) == "function" then
            native_rf("", 8):andThen(function(files: any)
                if type(files) == "table" then
                    Store.set("ephemeral:dock.recent_files", files)
                end
                return nil
            end)
            return
        end
        if type(Store.get("ephemeral:dock.recent_files", nil)) ~= "table" then
            Store.set("ephemeral:dock.recent_files", {})
        end
    end)
end

local function Dock()
    local is_prev = Overlay.is_preview()
    local id_prefix = if is_prev then "dock_preview_" else "dock_"
    local icon_size = math.max(28, math.min(64, tonumber(Store.get("dock.icon_size", 40)) or 40))
    local dock_h = tonumber(Store.get("dock.height", 58)) or 58
    -- dock.position: bottom (padrão) | left | right — lateral empilha os ícones em coluna
    local position = tostring(Store.get("dock.position", "bottom"))
    local vertical = (position == "left" or position == "right") and not is_prev
    local show_running = Store.get("dock.show_running", true) ~= false
    local enable_context_menu = Store.get("dock.enable_context_menu", true) ~= false
    local multi_window_indicator = tostring(Store.get("dock.multi_window_indicator", "dots"))
    local show_utilities = Store.get("dock.show_utilities", false) == true
    local show_scratchpad = Store.get("dock.show_scratchpad", true) ~= false
    local show_recent_files = Store.get("dock.show_recent_files", true) ~= false
    local show_trash = Store.get("dock.show_trash", true) ~= false
    local show_mpris = Store.get("dock.show_mpris", true) ~= false
    local enable_magnification = Store.get("dock.magnification", true) ~= false
    local mag_scale = tonumber(Store.get("dock.magnification_scale", 1.55)) or 1.55
    local mag_radius = tonumber(Store.get("dock.magnification_radius", 130)) or 130
    local auto_hide_enabled = Store.get("dock.autoHide", true) ~= false
    local autohide_mode = tostring(Store.get("dock.autohide_mode", "intellihide"))
    local autohide_delay = tonumber(Store.get("dock.autohide_delay_ms", 350)) or 350
    local pinned = if is_prev then SAMPLE_PINNED else DockPins.pinned_list()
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
                -- App em foco: traço aurora com brilho (os demais seguem a cor do indicador)
                gradient = if focused then Theme.gradient("accent") else nil,
                shadow = if focused then Theme.glow(nil, 0.45) else nil,
            })
        end
        local middle_click_action = tostring(Store.get("dock.middle_click_action", "new_instance"))
        local middle_click_cmd = if middle_click_action == "close_window"
            then (if run and run.address ~= "" then "dispatch:closewindow:address:" .. run.address else nil)
            elseif middle_click_action == "none" then nil
            else (if exec ~= "" then "launch:" .. exec else nil)

        local on_scroll_up_action = if is_prev then nil else function()
            if run and type(run.addresses) == "table" and #run.addresses > 1 then
                local addrs = run.addresses
                local cycle_key = "ephemeral:dock.cycle." .. string.lower(class)
                local cur_idx = tonumber(Store.get(cycle_key, 0)) or 1
                local next_idx = if cur_idx > 1 then (cur_idx - 1) else #addrs
                Store.set(cycle_key, next_idx)
                local target = addrs[next_idx]
                if target and target ~= "" then
                    local clean_addr = if string.sub(target, 1, 8) == "address:" then string.sub(target, 9) else target
                    if type(Zenith.dispatch) == "function" then
                        Zenith.dispatch("focuswindow", "address:" .. clean_addr)
                    end
                end
            end
        end

        local on_scroll_down_action = if is_prev then nil else function()
            if run and type(run.addresses) == "table" and #run.addresses > 1 then
                local addrs = run.addresses
                local cycle_key = "ephemeral:dock.cycle." .. string.lower(class)
                local cur_idx = tonumber(Store.get(cycle_key, 0)) or 1
                local next_idx = (cur_idx % #addrs) + 1
                Store.set(cycle_key, next_idx)
                local target = addrs[next_idx]
                if target and target ~= "" then
                    local clean_addr = if string.sub(target, 1, 8) == "address:" then string.sub(target, 9) else target
                    if type(Zenith.dispatch) == "function" then
                        Zenith.dispatch("focuswindow", "address:" .. clean_addr)
                    end
                end
            end
        end

        local media_svc: any = if is_prev then nil else (Common.service("Media") or (if (Zenith :: any).Services and type((Zenith :: any).Services.Media) == "function" then (Zenith :: any).Services.Media() else nil))
        local is_audio_active = false
        if media_svc and media_svc.playing == true and type(media_svc.player_name) == "string" and media_svc.player_name ~= "" then
            local p_low = string.lower(media_svc.player_name)
            local c_low = string.lower(class)
            if p_low == c_low or string.find(c_low, p_low, 1, true) or string.find(p_low, c_low, 1, true) then
                is_audio_active = true
            end
        end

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
            gradient = if focused then Theme.gradient("soft") else nil,
            hover_background = if focused or is_prev then nil else Theme.hover,
            cursor = if is_prev then "default" else "pointer",
            tooltip = name .. (if run and run.count > 1 then string.format(" • %d janelas", run.count) elseif run then " • aberto" else "") .. (if is_audio_active then " • Reproduzindo áudio" else ""),
            on_click = on_click,
            on_middle_click = if is_prev then nil else middle_click_cmd,
            on_right_click = if is_prev then nil else function()
                if enable_context_menu then
                    Store.set("ephemeral:dock.kill_confirm", false)
                    Store.set("ephemeral:dock.menu", {
                        class = class,
                        name = name,
                        exec = exec,
                        icon = icon,
                        is_pinned = is_pinned,
                    })
                    Zenith.action("popup:toggle:DockMenu")
                    return
                end
                DockPins.toggle_pin(class, name, exec, icon)
            end,
            on_scroll_up = on_scroll_up_action,
            on_scroll_down = on_scroll_down_action,
            children = {
                -- Nome do ícone XDG = classe com a caixa original (org.gnome.Nautilus), não minúsculas
                Zenith.Image({ src = icon or class, width = icon_size, height = icon_size }),
                indicator_node,
            },
        })
    end

    local function utility_item(id: string, icon: string, tooltip_text: string, action: string)
        return Zenith.Box({
            id = id,
            direction = "column",
            align_items = "center",
            justify_content = "center",
            width = icon_size + 4,
            height = icon_size + 4,
            border_radius = Theme.radius.lg,
            background = "transparent",
            hover_background = if is_prev then nil else Theme.hover,
            cursor = if is_prev then "default" else "pointer",
            tooltip = tooltip_text,
            on_click = if is_prev then nil else action,
            children = {
                Icons.node(icon, Theme.font.headline, Theme.text_muted),
            },
        })
    end

    local scratch_count = if is_prev then 3 else count_scratchpad_clients()
    local function scratchpad_accessory(): any?
        if not show_scratchpad or (scratch_count == 0 and not is_prev) then
            return nil
        end
        return Zenith.Box({
            id = id_prefix .. "accessory_scratchpad",
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 2,
            width = icon_size + 8,
            height = icon_size + 10,
            border_radius = Theme.radius.lg,
            background = "transparent",
            hover_background = if is_prev then nil else Theme.hover,
            cursor = if is_prev then "default" else "pointer",
            tooltip = string.format("Scratchpad • %d janelas", scratch_count),
            on_click = if is_prev then nil else "popup:toggle:Scratchpad",
            on_right_click = if is_prev then nil else "dispatch:togglespecialworkspace",
            children = {
                Icons.node("window", math.floor(icon_size * 0.55), Theme.primary),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    padding = { horizontal = 4 },
                    height = 12,
                    border_radius = Theme.radius.full,
                    background = Theme.primary,
                    children = {
                        Zenith.Text({
                            text = tostring(scratch_count),
                            font_size = Theme.font.caption,
                            font_weight = "bold",
                            color = Theme.on_primary,
                        }),
                    },
                }),
            },
        })
    end

    local function recent_files_accessory(): any?
        if not show_recent_files then
            return nil
        end
        poll_recent_files()
        local raw_recent = Store.get("ephemeral:dock.recent_files", nil)
        local recent_count = if type(raw_recent) == "table" then #raw_recent else (if is_prev then 3 else 0)
        local recent_tooltip = if recent_count > 0 then string.format("Arquivos recentes • %d itens", recent_count) else "Arquivos recentes"
        return Zenith.Box({
            id = id_prefix .. "accessory_recent_files",
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 2,
            width = icon_size + 8,
            height = icon_size + 10,
            border_radius = Theme.radius.lg,
            background = "transparent",
            hover_background = if is_prev then nil else Theme.hover,
            cursor = if is_prev then "default" else "pointer",
            tooltip = recent_tooltip,
            on_click = if is_prev then nil else "launch:xdg-open recent:///",
            on_right_click = if is_prev then nil else function()
                Store.set("ephemeral:dock.menu", {
                    class = "recent_files",
                    name = "Arquivos Recentes",
                    icon = "folder",
                    is_pinned = false,
                })
                Zenith.action("popup:toggle:DockMenu")
            end,
            children = {
                Icons.node("folder", math.floor(icon_size * 0.55), Theme.text),
                Zenith.Box({
                    width = 4,
                    height = 4,
                    border_radius = 2,
                    background = if recent_count > 0 then Theme.primary else "transparent",
                }),
            },
        })
    end

    local function trash_accessory(): any?
        if not show_trash then
            return nil
        end
        poll_trash_count()
        local trash_count = if is_prev then 2 else (tonumber(Store.get("ephemeral:dock.trash_count", 0)) or 0)
        local has_trash = trash_count > 0 or is_prev
        return Zenith.Box({
            id = id_prefix .. "accessory_trash",
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 2,
            width = icon_size + 8,
            height = icon_size + 10,
            border_radius = Theme.radius.lg,
            background = "transparent",
            hover_background = if is_prev then nil else Theme.hover,
            cursor = if is_prev then "default" else "pointer",
            tooltip = if has_trash then string.format("Lixeira • %d itens", trash_count) else "Lixeira • vazia",
            on_click = if is_prev then nil else "launch:xdg-open trash:///",
            on_right_click = if is_prev then nil else function()
                Store.set("ephemeral:dock.menu", {
                    class = "trash",
                    name = "Lixeira",
                    icon = "trash",
                    is_pinned = false,
                })
                Zenith.action("popup:toggle:DockMenu")
            end,
            children = {
                Icons.node(if has_trash then "trash" else "trash_empty", math.floor(icon_size * 0.55), if has_trash then Theme.warning else Theme.text_muted),
                Zenith.Box({
                    width = 4,
                    height = 4,
                    border_radius = 2,
                    background = if has_trash then Theme.warning else "transparent",
                }),
            },
        })
    end

    local function mpris_accessory(): any?
        if not show_mpris then
            return nil
        end
        local media_data: any = if is_prev
            then { playing = true, title = "Quickshell Theme", artist = "Zenith Audio", position = 95, length = 210 }
            else (Common.service("Media") or (if (Zenith :: any).Services and type((Zenith :: any).Services.Media) == "function" then (Zenith :: any).Services.Media() else nil))
        if not media_data or (type(media_data) == "table" and (media_data.title == nil or media_data.title == "") and not media_data.playing) then
            return nil
        end
        local title_str = tostring(media_data.title or "Mídia")
        local artist_str = tostring(media_data.artist or "")
        local is_playing = media_data.playing == true
        local media_tooltip = title_str .. (if #artist_str > 0 then " — " .. artist_str else "")
        local length_s = tonumber(media_data.length) or 0
        local pos_s = tonumber(media_data.position)
        local has_progress = is_playing and length_s > 0 and pos_s ~= nil and pos_s >= 0
        local content_row: { any } = {
            Icons.node("music", Theme.font.label, Theme.primary),
            Zenith.Text({
                text = title_str,
                font_size = Theme.font.caption,
                color = Theme.text,
                truncate = true,
                max_width = 110,
            }),
            Icons.node(if is_playing then "media_pause" else "media_play", Theme.font.label, Theme.primary),
        }
        local pill_children: { any }
        if has_progress then
            local ratio = math.max(0, math.min(1, (pos_s :: number) / length_s))
            local pct = string.format("%.1f%%", ratio * 100)
            pill_children = {
                Zenith.Box({
                    direction = "column",
                    align_items = "stretch",
                    justify_content = "center",
                    gap = 2,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            children = content_row,
                        }),
                        Zenith.Box({
                            id = id_prefix .. "accessory_mpris_progress",
                            width = "100%",
                            height = 2,
                            border_radius = Theme.radius.full,
                            background = Theme.alpha(Theme.outline, 0.25),
                            overflow = "hidden",
                            children = {
                                Zenith.Box({
                                    id = id_prefix .. "accessory_mpris_progress_fill",
                                    width = pct,
                                    height = 2,
                                    border_radius = Theme.radius.full,
                                    background = Theme.primary,
                                    children = {},
                                }),
                            },
                        }),
                    },
                }),
            }
        else
            pill_children = content_row
        end
        return Zenith.Box({
            id = id_prefix .. "accessory_mpris",
            direction = "row",
            align_items = "center",
            gap = 6,
            height = icon_size + 4,
            padding = { horizontal = 8, vertical = 2 },
            border_radius = Theme.radius.lg,
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            hover_background = if is_prev then nil else Theme.hover,
            cursor = if is_prev then "default" else "pointer",
            tooltip = media_tooltip,
            on_click = if is_prev then nil else "media:play_pause",
            on_right_click = if is_prev then nil else "popup:toggle:Media",
            on_scroll_up = if is_prev then nil else "media:previous",
            on_scroll_down = if is_prev then nil else "media:next",
            children = pill_children,
        })
    end

    local items: { any } = {}
    local pinned_keys: { [string]: boolean } = {}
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
                local res_exec: string?, res_icon: string?, res_name: string? = nil, nil, nil
                if type(DockPins.resolve_desktop_app) == "function" then
                    res_exec, res_icon, res_name = DockPins.resolve_desktop_app(run.class, run.title or run.class)
                end
                local final_name = res_name or run.title or run.class
                local final_icon = res_icon or nil
                local final_exec = res_exec or run.class
                table.insert(extra, app_icon(id_prefix .. "running_" .. key, final_name, run.class, final_icon, final_exec, run, false))
            end
        end
        if #extra > 0 then
            local sep = math.floor(icon_size * 0.7)
            table.insert(items, Zenith.Box({ width = if vertical then sep else 1, height = if vertical then 1 else sep, background = Theme.border }))
            for _, node in ipairs(extra) do
                table.insert(items, node)
            end
        end
    end

    local accessories: { any } = {}
    local sp_node = scratchpad_accessory()
    if sp_node then
        table.insert(accessories, sp_node)
    end
    local rf_node = recent_files_accessory()
    if rf_node then
        table.insert(accessories, rf_node)
    end
    local tr_node = trash_accessory()
    if tr_node then
        table.insert(accessories, tr_node)
    end
    local mp_node = mpris_accessory()
    if mp_node then
        table.insert(accessories, mp_node)
    end

    if #accessories > 0 and #items > 0 then
        local sep = math.floor(icon_size * 0.7)
        table.insert(items, Zenith.Box({ width = if vertical then sep else 1, height = if vertical then 1 else sep, background = Theme.border }))
        for _, acc in ipairs(accessories) do
            table.insert(items, acc)
        end
    end

    if show_utilities then
        local utils: { any } = {
            utility_item(id_prefix .. "util_colorpicker", "eyedropper", "Seletor de cor", "cmd:hyprpicker -a -f hex"),
            utility_item(id_prefix .. "util_snip", "camera", "Captura de tela", "cmd:hyprshot -m region --clipboard-only"),
            utility_item(id_prefix .. "util_kill", "close", "Fechar janela", "dispatch:killactive"),
            utility_item(id_prefix .. "util_term", "terminal", "Terminal rápido", "dispatch:togglespecialworkspace:quick-term"),
        }
        local sep = math.floor(icon_size * 0.7)
        local util_sep = Zenith.Box({ width = if vertical then sep else 1, height = if vertical then 1 else sep, background = Theme.border })
        local new_items: { any } = {}
        for _, u in ipairs(utils) do
            table.insert(new_items, u)
        end
        table.insert(new_items, util_sep)
        for _, it in ipairs(items) do
            table.insert(new_items, it)
        end
        items = new_items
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
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.xl,
                    children = items,
                }),
            },
        })
    end

    return Zenith.Box({
        id = "zenith_dock",
        direction = if vertical then "column" else "row",
        align_items = if position == "left" then "flex_start" else "flex_end",
        justify_content = "center",
        width = if vertical then dock_h else "100%",
        height = if vertical then "100%" else dock_h,
        padding = if position == "left" then { left = 4 } elseif position == "right" then { right = 4 } else { bottom = 4 },
        auto_hide = if auto_hide_enabled and not is_prev then {
            mode = (if autohide_mode == "always" then "always" else "overlap") :: "always" | "overlap",
            hide_delay_ms = autohide_delay,
            reveal_delay_ms = 50,
        } else nil,
        on_right_click = if enable_context_menu then function()
            Store.set("ephemeral:dock.kill_confirm", false)
            Store.set("ephemeral:dock.menu", nil)
            Zenith.action("popup:toggle:DockMenu")
        end else "popup:toggle:Settings",
        children = {
            Zenith.Box({
                id = "zenith_dock_capsule",
                direction = if vertical then "column" else "row",
                align_items = "center",
                gap = 4,
                padding = if vertical then { vertical = 8, horizontal = 1 } else { horizontal = 8, vertical = 1 },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.xl,
                magnification = if enable_magnification and not is_prev then {
                    scale_max = mag_scale,
                    radius = mag_radius,
                } else nil,
                children = items,
            }),
        },
    })
end

Overlay.register("Dock", Dock)
return Dock()
