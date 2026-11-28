--!strict
-- Zenith Desktop Shell — Overlay Seletor de Workspaces (Hyprland)
-- Paridade visual e funcional estrita com overlays/WorkspaceSwitcherPopup.qml e WorkspaceSwitcherUtils.js.
-- Exibe grade/carrossel de workspaces com miniatura de desktop, ícones de janelas ativas e troca instantânea.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

export type WorkspaceData = {
    id: number,
    name: string,
    active: boolean,
    urgent: boolean,
    windows: number,
}

export type ClientData = {
    address: string,
    title: string,
    class: string,
    workspace: number,
    focused: boolean,
    x: number?,
    y: number?,
    width: number?,
    height: number?,
    floating: boolean?,
    fullscreen: boolean?,
}

-- Constantes de layout para proporções responsivas
local MAX_PER_ROW = 6
local PAD_Y = 28
local GAP = 12
local HEADER_H = 32
local CARD_W = 156
local CARD_H = 216
local HINTS_H = 28
local _DEFAULT_WIDTH = 860
local _DEFAULT_HEIGHT = 336

local SELECTED_KEY = "ephemeral:workspaceswitcher.selected_index"

-- Mapeamento fiel de ícones de aplicações de WorkspaceSwitcherUtils.js (getIconGlyph)
local APP_ICONS: { [string]: string } = {
    firefox = "󰈹",
    brave = "󰈹",
    ["brave-browser"] = "󰈹",
    chromium = "󰊯",
    ["google-chrome"] = "󰊯",
    kitty = "󰞷",
    alacritty = "󰞷",
    ghostty = "󰞷",
    foot = "󰞷",
    wezterm = "󰞷",
    code = "󰨞",
    vscodium = "󰨞",
    neovim = "󰕷",
    nvim = "󰕷",
    discord = "󰙯",
    vesktop = "󰙯",
    spotify = "󰓇",
    thunar = "󰉋",
    nautilus = "󰉋",
    dolphin = "󰉋",
    thunderbird = "󰇮",
    steam = "󰓓",
    obsidian = "󱓷",
    telegram = "󰍡",
    telegramdesktop = "󰍡",
    vlc = "󰕼",
    mpv = "󰕼",
    gimp = "󱓧",
    inkscape = "󱓧",
    pavucontrol = "󰕾",
}

local function get_icon_glyph(cls: string?): string
    if not cls or cls == "" then
        return "󰖲"
    end
    local lower = string.lower(cls)
    return APP_ICONS[lower] or "󰖲"
end

-- Mapeamento dinâmico de cores por categoria de workspace (getCategoryColor)
local function get_category_color(ws_id: number): string
    local cycle = ((ws_id - 1) % 6) + 1
    if cycle == 1 then
        return Theme.primary
    elseif cycle == 2 then
        return Theme.secondary
    elseif cycle == 3 then
        return Theme.tertiary
    elseif cycle == 4 then
        return Theme.success
    elseif cycle == 5 then
        return Theme.warning
    else
        return Theme.primary
    end
end

-- Dados de amostra para renderização determinística em prévia (Overlay.is_preview)
local SAMPLE_WORKSPACES: { WorkspaceData } = {
    { id = 1, name = "1", active = true, urgent = false, windows = 2 },
    { id = 2, name = "2", active = false, urgent = false, windows = 1 },
    { id = 3, name = "3", active = false, urgent = false, windows = 3 },
    { id = 4, name = "4", active = false, urgent = false, windows = 0 },
    { id = 5, name = "5", active = false, urgent = false, windows = 1 },
}

local SAMPLE_CLIENTS: { ClientData } = {
    { address = "0x1", title = "Alacritty — zsh", class = "alacritty", workspace = 1, focused = true, x = 0, y = 0, width = 960, height = 1080 },
    { address = "0x2", title = "Neovim — editor", class = "neovim", workspace = 1, focused = false, x = 960, y = 0, width = 960, height = 1080 },
    { address = "0x3", title = "Mozilla Firefox", class = "firefox", workspace = 2, focused = false, x = 0, y = 0, width = 1920, height = 1080 },
    { address = "0x4", title = "Discord", class = "discord", workspace = 3, focused = false, x = 0, y = 0, width = 960, height = 1080 },
    { address = "0x5", title = "Spotify", class = "spotify", workspace = 3, focused = false, x = 960, y = 0, width = 960, height = 540 },
    { address = "0x6", title = "Visual Studio Code", class = "code", workspace = 3, focused = false, x = 960, y = 540, width = 960, height = 540 },
    { address = "0x7", title = "Thunar File Manager", class = "thunar", workspace = 5, focused = false, x = 200, y = 150, width = 1200, height = 800 },
}

-- Resolução unificada de workspaces (compartilhada entre render e Keys.on):
-- filtra especiais (id <= 0), ordena por id e garante fallback em produção ou prévia.
local function resolve_workspaces(is_preview: boolean): ({ WorkspaceData }, number)
    local ws_snap = Common.service("Workspaces") or {}
    local active_ws_id = tonumber(ws_snap.active) or 1
    local raw_workspaces: { any } = if type(ws_snap.workspaces) == "table" and #ws_snap.workspaces > 0
        then ws_snap.workspaces
        else (if is_preview then SAMPLE_WORKSPACES else {})

    local workspaces: { WorkspaceData } = {}
    for _, w in ipairs(raw_workspaces) do
        local wid = tonumber(w.id)
        if wid and wid > 0 then
            table.insert(workspaces, {
                id = wid,
                name = tostring(w.name or wid),
                active = (wid == active_ws_id) or (w.active == true),
                urgent = w.urgent == true,
                windows = tonumber(w.windows) or 0,
            })
        end
    end

    table.sort(workspaces, function(a: WorkspaceData, b: WorkspaceData): boolean
        return a.id < b.id
    end)

    if #workspaces == 0 then
        if is_preview then
            workspaces = table.clone(SAMPLE_WORKSPACES)
        else
            workspaces = {
                { id = active_ws_id, name = tostring(active_ws_id), active = true, urgent = false, windows = 0 },
            }
        end
    end

    return workspaces, active_ws_id
end

local function resolve_selected_idx(workspaces: { WorkspaceData }, active_ws_id: number): number
    local sel_raw = Store.get(SELECTED_KEY, nil)
    if sel_raw == nil then
        for i, ws in ipairs(workspaces) do
            if ws.id == active_ws_id then
                return i
            end
        end
        return 1
    end
    return math.max(1, math.min(#workspaces, tonumber(sel_raw) or 1))
end

-- Navegação de teclado por overlay (Keys.on)
Keys.on("workspaceswitcher", function(key: string, _mods: any): any
    local workspaces, active_ws_id = resolve_workspaces(false)
    if #workspaces == 0 then
        return if key == "Escape" or key == "Esc" then "close" else nil
    end
    local count = math.max(1, #workspaces)
    local cur_idx = resolve_selected_idx(workspaces, active_ws_id)

    if key == "Escape" or key == "Esc" then
        return "close"
    elseif key == "Tab" or key == "Right" or key == "Down" then
        local next_idx = (cur_idx % count) + 1
        Store.set(SELECTED_KEY, next_idx)
        return true
    elseif key == "Backtab" or key == "Left" or key == "Up" then
        local prev_idx = ((cur_idx - 2 + count) % count) + 1
        Store.set(SELECTED_KEY, prev_idx)
        return true
    elseif string.match(key, "^[1-9]$") then
        local target_num = tonumber(key) or 1
        for i, ws in ipairs(workspaces) do
            if ws.id == target_num then
                Store.set(SELECTED_KEY, i)
                break
            end
        end
        return true
    elseif key == "Return" or key == "Enter" then
        local target_ws = workspaces[cur_idx]
        if target_ws then
            Zenith.dispatch("workspace", target_ws.id)
        end
        return "close"
    elseif key == "Delete" or key == "c" or key == "C" then
        local target_ws = workspaces[cur_idx]
        if target_ws then
            local raw_clients = Common.service("Clients")
            if type(raw_clients) == "table" then
                for _, c in ipairs(raw_clients) do
                    local wid = tonumber(c.workspace_id or c.workspace)
                    if wid == target_ws.id and c.address then
                        Zenith.dispatch("closewindow", "address:" .. tostring(c.address))
                        break
                    end
                end
            end
        end
        return true
    elseif key == "m" or key == "M" then
        local target_ws = workspaces[cur_idx]
        if target_ws then
            Zenith.dispatch("movetoworkspace", tostring(target_ws.id))
        end
        return true
    end
    return nil
end)

-- Componente de pílula tátil para atalhos do rodapé (<kbd>)
local function hint_badge(label: string, is_accent: boolean?)
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "center",
        height = 18,
        padding = { horizontal = 6, vertical = 1 },
        border_radius = Theme.radius.sm,
        background = if is_accent then Theme.primary_container else Theme.surface_container_high,
        gradient = if is_accent then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if is_accent then Theme.primary else Theme.hairline,
        children = {
            Zenith.Text({
                text = label,
                font_size = Theme.font.caption,
                font_weight = "bold",
                font_family = Theme.mono,
                color = if is_accent then Theme.primary else Theme.text,
            }),
        },
    })
end

local function WorkspaceSwitcherOverlay(): any
    local is_preview = Overlay.is_preview()

    local workspaces, active_ws_id = resolve_workspaces(is_preview)
    local raw_clients: { any } = if type(Common.service("Clients")) == "table"
        then Common.service("Clients")
        else (if is_preview then SAMPLE_CLIENTS else {})

    -- Agrupa clientes por workspace
    local clients_by_ws: { [number]: { ClientData } } = {}
    for _, c in ipairs(raw_clients) do
        local wid = tonumber(c.workspace_id or c.workspace) or 1
        if not clients_by_ws[wid] then
            clients_by_ws[wid] = {}
        end
        table.insert(clients_by_ws[wid], {
            address = tostring(c.address or ""),
            title = tostring(c.title or ""),
            class = tostring(c.class or ""),
            workspace = wid,
            focused = c.focused == true,
            x = tonumber(c.x) or 0,
            y = tonumber(c.y) or 0,
            width = tonumber(c.width) or 960,
            height = tonumber(c.height) or 540,
            floating = c.floating == true,
            fullscreen = c.fullscreen == true,
        })
    end

    -- Resolução do índice selecionado
    local selected_idx = resolve_selected_idx(workspaces, active_ws_id)

    local active_accent = get_category_color(workspaces[selected_idx].id)

    -- ── 1. Top Header Island (equivalente ao header pill de WorkspaceSwitcherPopup.qml) ──
    local header_island = Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "center",
        height = HEADER_H,
        padding = { horizontal = 14, vertical = 4 },
        border_radius = Theme.radius.full,
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        gap = 8,
        children = {
            Zenith.Text({
                text = "󰀉",
                font_size = Theme.font.body,
                color = active_accent,
            }),
            Zenith.Text({
                text = "Workspaces",
                font_size = Theme.font.body,
                font_weight = "semibold",
                color = Theme.text,
            }),
            Zenith.Box({
                width = 1,
                height = 10,
                background = Theme.alpha(Theme.outline, 0.35),
            }),
            Zenith.Text({
                text = string.format("%d / %d", selected_idx, #workspaces),
                font_size = Theme.font.caption,
                font_weight = "semibold",
                font_family = Theme.mono,
                color = active_accent,
            }),
        },
    })

    -- ── 2. Cards Row (grade/carrossel de workspaces) ──
    local cards: { any } = {}
    for idx, ws in ipairs(workspaces) do
        local is_selected = (idx == selected_idx)
        local is_active_ws = (ws.id == active_ws_id)
        local ws_clients: { ClientData } = clients_by_ws[ws.id] or {}
        local cat_color = get_category_color(ws.id)

        -- Miniatura de desktop (OLED Monitor Miniature com janelas proporcionais)
        local unique_classes: { string } = {}
        local seen_classes: { [string]: boolean } = {}

        for _, client in ipairs(ws_clients) do
            local cls = client.class
            if cls ~= "" and not seen_classes[cls] then
                seen_classes[cls] = true
                table.insert(unique_classes, cls)
            end
        end

        local desktop_center: any
        if #ws_clients == 0 then
            desktop_center = Zenith.Box({
                direction = "column",
                align_items = "center",
                justify_content = "center",
                gap = 2,
                width = "100%",
                height = "100%",
                children = {
                    Zenith.Text({
                        text = "󰀉",
                        font_size = Theme.font.title,
                        color = Theme.text_muted,
                    }),
                    Zenith.Text({
                        text = "Sem janelas",
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }),
                },
            })
        elseif #ws_clients == 1 then
            local c = ws_clients[1]
            local glyph = get_icon_glyph(c.class)
            desktop_center = Zenith.Box({
                direction = "column",
                align_items = "center",
                justify_content = "center",
                width = "100%",
                height = "100%",
                children = {
                    Zenith.Box({
                        direction = "column",
                        align_items = "center",
                        justify_content = "center",
                        gap = 2,
                        width = "100%",
                        height = "100%",
                        border_radius = Theme.radius.xs,
                        background = if c.focused then Theme.primary_container else Theme.surface_container_high,
                        border_width = if c.focused then 2 else 1,
                        border_color = if c.focused then Theme.primary else Theme.hairline,
                        hover_border_color = if c.focused then nil else Theme.alpha(Theme.outline, 0.42),
                        tooltip = (if c.title ~= "" then c.title else c.class) .. " • Clique para focar • Meio fechar",
                        drag_id = "win:" .. c.address,
                        cursor = "pointer",
                        on_click = if is_preview then nil else "focus:" .. c.address,
                        on_middle_click = if is_preview then nil else "dispatch:closewindow:address:" .. c.address,
                        on_right_click = if is_preview then nil else "dispatch:movetoworkspace:special:magic,address:" .. c.address,
                        children = {
                            Zenith.Text({
                                text = glyph,
                                font_size = Theme.font.body,
                                color = if c.focused then Theme.primary else Theme.text,
                            }),
                            Zenith.Text({
                                text = c.class ~= "" and c.class or "app",
                                font_size = Theme.font.caption,
                                color = if c.focused then Theme.primary else Theme.text_muted,
                                truncate = true,
                            }),
                        },
                    }),
                },
            })
        elseif #ws_clients == 2 then
            local c1 = ws_clients[1]
            local c2 = ws_clients[2]
            local is_stacked = (c1.height or 540) <= 600 and (c2.height or 540) <= 600 and (c1.width or 960) >= 1200
            local pair_items: { any } = {}
            for _, c in ipairs({ c1, c2 }) do
                local glyph = get_icon_glyph(c.class)
                table.insert(pair_items, Zenith.Box({
                    direction = "column",
                    align_items = "center",
                    justify_content = "center",
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    min_height = 0,
                    width = if is_stacked then "100%" else "50%",
                    height = if is_stacked then 32 else "100%",
                    border_radius = Theme.radius.xs,
                    background = if c.focused then Theme.primary_container else Theme.surface_container_high,
                    border_width = if c.focused then 2 else 1,
                    border_color = if c.focused then Theme.primary else Theme.hairline,
                    hover_border_color = if c.focused then nil else Theme.alpha(Theme.outline, 0.42),
                    tooltip = (if c.title ~= "" then c.title else c.class) .. " • Clique para focar • Meio fechar",
                    drag_id = "win:" .. c.address,
                    cursor = "pointer",
                    on_click = if is_preview then nil else "focus:" .. c.address,
                    on_middle_click = if is_preview then nil else "dispatch:closewindow:address:" .. c.address,
                    on_right_click = if is_preview then nil else "dispatch:movetoworkspace:special:magic,address:" .. c.address,
                    children = {
                        Zenith.Text({
                            text = glyph,
                            font_size = Theme.font.caption,
                            color = if c.focused then Theme.primary else Theme.text,
                        }),
                    },
                }))
            end
            desktop_center = Zenith.Box({
                direction = if is_stacked then "column" else "row",
                align_items = "center",
                justify_content = "center",
                gap = 4,
                width = "100%",
                height = "100%",
                children = pair_items,
            })
        else
            local mini_windows: { any } = {}
            for _, client in ipairs(ws_clients) do
                local glyph = get_icon_glyph(client.class)
                local is_wide = (client.width or 960) >= 1400
                table.insert(mini_windows, Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    width = if is_wide then 48 else 28,
                    height = 22,
                    flex_grow = 1,
                    min_width = 24,
                    border_radius = Theme.radius.xs,
                    background = if client.focused then Theme.primary_container else Theme.surface_container_high,
                    border_width = if client.focused then 2 else 1,
                    border_color = if client.focused then Theme.primary else Theme.hairline,
                    hover_border_color = if client.focused then nil else Theme.alpha(Theme.outline, 0.42),
                    tooltip = string.format("%s • Clique para focar • Meio fechar", if client.title ~= "" then client.title else client.class),
                    drag_id = "win:" .. client.address,
                    cursor = "pointer",
                    on_click = if is_preview then nil else "focus:" .. client.address,
                    on_middle_click = if is_preview then nil else "dispatch:closewindow:address:" .. client.address,
                    on_right_click = if is_preview then nil else "dispatch:movetoworkspace:special:magic,address:" .. client.address,
                    children = {
                        Zenith.Text({
                            text = glyph,
                            font_size = Theme.font.caption,
                            color = if client.focused then Theme.primary else Theme.text,
                        }),
                    },
                }))
            end
            desktop_center = Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "center",
                gap = 4,
                flex_wrap = "wrap",
                width = "100%",
                height = "100%",
                children = mini_windows,
            })
        end

        local mini_desktop = Zenith.Box({
            width = "100%",
            height = 78,
            border_radius = Theme.radius.sm,
            background = Theme.background,
            border_width = 1,
            border_color = if is_selected then cat_color else Theme.hairline,
            padding = 4,
            children = { desktop_center },
        })

        -- Barra de badges no topo do card (número, badge e status)
        local status_text = "Livre"
        if is_active_ws then
            status_text = "ATIVO"
        elseif #ws_clients > 0 then
            status_text = tostring(#ws_clients) .. (if #ws_clients == 1 then " app" else " apps")
        end

        local header_row = Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    children = {
                        Zenith.Text({
                            text = "WS " .. tostring(ws.id),
                            font_size = Theme.font.body,
                            font_weight = "bold",
                            color = if is_selected then cat_color else Theme.text,
                        }),
                        hint_badge(tostring(ws.id), is_selected),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    padding = { horizontal = 6, vertical = 2 },
                    border_radius = Theme.radius.full,
                    background = if is_active_ws then Theme.primary else Theme.surface_container_high,
                    gradient = if is_active_ws then Theme.gradient("accent") else nil,
                    border_width = 1,
                    border_color = if is_active_ws then Theme.primary else Theme.hairline,
                    children = {
                        Zenith.Text({
                            text = status_text,
                            font_size = Theme.font.caption,
                            font_weight = "bold",
                            color = if is_active_ws then Theme.on_primary else Theme.text_muted,
                        }),
                    },
                }),
            },
        })

        -- Dock inferior de ícones (App Icon Chips Dock)
        local icon_chips: { any } = {}
        for _, cls in ipairs(unique_classes) do
            table.insert(icon_chips, Zenith.Text({
                text = get_icon_glyph(cls),
                font_size = Theme.font.body,
                color = if is_selected then cat_color else Theme.text_muted,
                tooltip = cls,
            }))
        end

        local chips_dock = Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 6,
            height = 24,
            width = "100%",
            padding = { horizontal = 6, vertical = 2 },
            border_radius = Theme.radius.full,
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            children = if #icon_chips > 0 then icon_chips else {
                Zenith.Text({
                    text = "•",
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                }),
            },
        })

        -- Indicador de seleção inferior com cor da categoria
        local bottom_bar = Zenith.Box({
            width = if is_selected then "100%" else 0,
            height = 2,
            border_radius = Theme.radius.xs,
            background = cat_color,
        })

        local card_box = Zenith.Box({
            id = "workspace_card_" .. tostring(ws.id),
            direction = "column",
            align_items = "center",
            justify_content = "space_between",
            width = CARD_W,
            height = CARD_H,
            padding = 10,
            border_radius = Theme.radius.lg,
            background = if is_selected then Theme.primary_container else Theme.surface_variant,
            gradient = if is_selected or is_active_ws then Theme.gradient("soft") else nil,
            border_width = if is_selected then 2 else 1,
            border_color = if is_selected then cat_color else Theme.hairline,
            hover_background = Theme.surface_container_high,
            hover_border_color = if is_selected then nil else Theme.alpha(Theme.outline, 0.42),
            cursor = "pointer",
            drag_id = "ws:" .. tostring(ws.id),
            tooltip = string.format("Workspace %d • %d %s • Clique para ativar", ws.id, #ws_clients, if #ws_clients == 1 then "janela" else "janelas"),
            on_drop = function(dragged: string)
                local addr = string.match(dragged, "win:(0x[%x]+)") or string.match(dragged, "(0x[%x]+)")
                if addr and not is_preview then
                    Zenith.dispatch("movetoworkspace", tostring(ws.id) .. ",address:" .. addr)
                    Zenith.close()
                end
            end,
            on_click = function()
                Store.set(SELECTED_KEY, idx)
                if not is_preview then
                    Zenith.dispatch("workspace", ws.id)
                    Zenith.close()
                end
            end,
            on_middle_click = if is_preview or #ws_clients == 0 then nil else "dispatch:closewindow:address:" .. ws_clients[1].address,
            children = {
                header_row,
                mini_desktop,
                chips_dock,
                bottom_bar,
            },
        })

        table.insert(cards, card_box)
    end

    local cols = math.min(#workspaces, MAX_PER_ROW)
    local rows = math.max(1, math.ceil(#workspaces / MAX_PER_ROW))
    local cards_h = rows * CARD_H + math.max(0, rows - 1) * GAP
    local raw_height = PAD_Y + HEADER_H + GAP + cards_h + GAP + HINTS_H
    local win_width = math.max(640, math.min(1060, cols * CARD_W + math.max(0, cols - 1) * GAP + 48))
    local win_height = math.min(640, raw_height)

    local cards_container = Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = GAP,
        width = "100%",
        children = cards,
    })
    if #workspaces > MAX_PER_ROW then
        cards_container.flex_wrap = "wrap"
    end
    if raw_height > 640 then
        cards_container.overflow = "scroll"
        cards_container.scroll_id = "workspaceswitcher_cards"
        cards_container.flex_grow = 1
        cards_container.flex_basis = 0
        cards_container.min_height = 0
    end

    -- ── 3. Bottom Keyboard Hints Bar (atalhos de navegação) ──
    local hints_bar = Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "center",
        height = HINTS_H,
        padding = { horizontal = 14, vertical = 4 },
        border_radius = Theme.radius.full,
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        gap = 12,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 4,
                children = {
                    hint_badge("Tab"),
                    hint_badge("← →"),
                    Zenith.Text({ text = "Navegar", font_size = Theme.font.caption, color = Theme.text_muted }),
                },
            }),
            Zenith.Box({ width = 1, height = 10, background = Theme.hairline }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 4,
                children = {
                    hint_badge("1-9"),
                    Zenith.Text({ text = "Direto", font_size = Theme.font.caption, color = Theme.text_muted }),
                },
            }),
            Zenith.Box({ width = 1, height = 10, background = Theme.hairline }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 4,
                children = {
                    hint_badge("Enter", true),
                    Zenith.Text({ text = "Confirmar", font_size = Theme.font.caption, color = Theme.text_muted }),
                },
            }),
            Zenith.Box({ width = 1, height = 10, background = Theme.hairline }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 4,
                children = {
                    hint_badge("Esc"),
                    Zenith.Text({ text = "Cancelar", font_size = Theme.font.caption, color = Theme.text_muted }),
                },
            }),
        },
    })

    return Overlay.window({
        side = "center",
        width = win_width,
        height = win_height,
    }, {
        header_island,
        cards_container,
        hints_bar,
    })
end

Overlay.register("WorkspaceSwitcher", WorkspaceSwitcherOverlay)
return WorkspaceSwitcherOverlay()
