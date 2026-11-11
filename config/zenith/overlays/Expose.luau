--!strict
-- Zenith Desktop Shell — Overlay Exposé / Window Switcher
-- Visão geral das janelas abertas no Hyprland, filtro por workspace, busca rápida e foco.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local PAD_Y = 28          -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10            -- gap entre filhos diretos do cartão de Overlay.window
local LIST_GAP = 8        -- gap interno entre itens de Overlay.list
local TITLE_H = 30        -- altura do cabeçalho Overlay.title
local SEARCH_H = 34       -- altura do campo Overlay.search
local FILTER_H = 26       -- altura da barra de chips de workspace
local ITEM_H = 48         -- altura de cada item de janela (Overlay.item com título e classe)
local EMPTY_H = 46        -- altura de Overlay.empty

local MAX_VISIBLE_ITEMS = 6
local DEFAULT_WIDTH = 480
local QUERY_KEY = "ephemeral:expose.query"
local WS_FILTER_KEY = "ephemeral:expose.workspace"

Keys.on("expose", function(key: string, mods: any): any
    if (key == "f" or key == "F") and mods and mods.ctrl then
        return "focus:expose_search_input"
    end
    if key == "Escape" or key == "Esc" then
        local q = tostring(Store.get(QUERY_KEY, "") or "")
        if #q > 0 then
            Store.set(QUERY_KEY, "")
            return true
        end
        return "close"
    end
    return nil
end)

local SAMPLE_WINDOWS = {
    {
        address = "0x1a2b3c4d",
        title = "Alacritty — zsh",
        class = "Alacritty",
        workspace_id = 1,
        workspace = 1,
        focused = false,
    },
    {
        address = "0x2b3c4d5e",
        title = "Zenith Shell — Mozilla Firefox",
        class = "firefox",
        workspace_id = 2,
        workspace = 2,
        focused = true,
    },
    {
        address = "0x3c4d5e6f",
        title = "Expose.luau — Neovim",
        class = "nvim",
        workspace_id = 3,
        workspace = 3,
        focused = false,
    },
}

local function get_window_icon(class_raw: string, title_raw: string): string
    local c = string.lower(class_raw)
    local t = string.lower(title_raw)
    if string.find(c, "firefox", 1, true) or string.find(c, "chrome", 1, true) or string.find(c, "browser", 1, true) then
        return "󰈹"
    elseif string.find(c, "term", 1, true) or string.find(c, "alacritty", 1, true) or string.find(c, "kitty", 1, true) or string.find(c, "foot", 1, true) then
        return "󰞷"
    elseif string.find(c, "code", 1, true) or string.find(c, "nvim", 1, true) or string.find(c, "vim", 1, true) or string.find(t, "neovim", 1, true) then
        return "󰅩"
    elseif string.find(c, "discord", 1, true) or string.find(c, "telegram", 1, true) or string.find(c, "slack", 1, true) then
        return "󰭹"
    elseif string.find(c, "spotify", 1, true) or string.find(c, "music", 1, true) then
        return "󰝚"
    elseif string.find(c, "files", 1, true) or string.find(c, "nautilus", 1, true) or string.find(c, "thunar", 1, true) then
        return "󰉋"
    end
    return "󰖲"
end

local function ExposeOverlay()
    local is_preview = Overlay.is_preview()
    local raw_clients = Common.service("Clients")
    if not raw_clients and (Zenith :: any).Services and type((Zenith :: any).Services.Clients) == "function" then
        raw_clients = (Zenith :: any).Services.Clients()
    end

    local clients: { any } = {}
    if is_preview then
        clients = SAMPLE_WINDOWS
    elseif type(raw_clients) == "table" and #raw_clients > 0 then
        clients = raw_clients
    elseif type(raw_clients) == "table" and #raw_clients == 0 then
        clients = {}
    elseif raw_clients == nil then
        clients = SAMPLE_WINDOWS
    end

    local query = string.lower(tostring(Store.get(QUERY_KEY, "") or ""))
    local selected_ws = tonumber(Store.get(WS_FILTER_KEY, 0)) or 0

    local workspaces_present: { number } = {}
    local ws_seen: { [number]: boolean } = {}
    for _, c in ipairs(clients) do
        local ws_num = tonumber(c.workspace_id or c.workspace) or 1
        if not ws_seen[ws_num] then
            ws_seen[ws_num] = true
            table.insert(workspaces_present, ws_num)
        end
    end
    table.sort(workspaces_present)

    local rows: { any } = {}
    local first_address: string? = nil

    for i, c in ipairs(clients) do
        local addr = tostring(c.address or ("0x" .. tostring(i)))
        local title_raw = tostring(c.title or "")
        local class_raw = tostring(c.class or "")
        local ws_num = tonumber(c.workspace_id or c.workspace) or 1
        local is_focused = (c.focused == true)

        local class_lower = string.lower(class_raw)
        if not string.find(class_lower, "zenith", 1, true) then
            local ws_match = (selected_ws == 0 or ws_num == selected_ws)
            local query_match = (query == ""
                or string.find(string.lower(title_raw), query, 1, true)
                or string.find(class_lower, query, 1, true))

            if ws_match and query_match then
                if not first_address then
                    first_address = addr
                end

                local icon = get_window_icon(class_raw, title_raw)
                local display_title = if #title_raw > 0 then title_raw else (if #class_raw > 0 then class_raw else "Janela")
                local display_class = if #class_raw > 0 then class_raw else "Aplicação"

                local item_content = Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    gap = 8,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 10,
                            flex_grow = 1,
                            flex_basis = 0,
                            min_width = 0,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 30,
                                    height = 30,
                                    flex_shrink = 0,
                                    background = if is_focused then Theme.alpha(Theme.primary, 0.16) else Theme.surface_variant,
                                    border_radius = Theme.radius.md,
                                    children = {
                                        Zenith.Text({
                                            text = icon,
                                            font_size = Theme.font.title,
                                            color = if is_focused then Theme.primary else Theme.text_muted,
                                        }),
                                    },
                                }),
                                Zenith.Box({
                                    direction = "column",
                                    gap = 2,
                                    flex_grow = 1,
                                    flex_basis = 0,
                                    min_width = 0,
                                    children = {
                                        Zenith.Text({
                                            text = display_title,
                                            font_size = Theme.font.label,
                                            font_weight = if is_focused then "bold" else "normal",
                                            color = Theme.text,
                                            truncate = true,
                                        }),
                                        Zenith.Text({
                                            text = display_class,
                                            font_size = Theme.font.caption,
                                            color = Theme.text_muted,
                                            truncate = true,
                                        }),
                                    },
                                }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 8,
                            flex_shrink = 0,
                            children = {
                                Overlay.badge("WS " .. tostring(c.workspace_id or c.workspace or 1)),
                                Overlay.icon_button(
                                    "expose_close_" .. tostring(i),
                                    "󰅖",
                                    if is_preview then nil else "cmd:hyprctl dispatch closewindow address:" .. addr,
                                    "Fechar janela"
                                ),
                            },
                        }),
                    },
                })

                local item_node = Overlay.item("expose_item_" .. tostring(i), { item_content }, {
                    height = ITEM_H,
                    selected = is_focused,
                    on_click = if is_preview then nil else "focus:" .. addr,
                })

                table.insert(rows, item_node)
            end
        end
    end

    local body: { any } = {
        Overlay.title("󰕰", "Janelas Abertas", "Visão geral do desktop"),
    }

    if #clients > 0 then
        table.insert(body, Overlay.search("expose_search_input", QUERY_KEY, "Pesquisar janelas...", function()
            if first_address and not is_preview then
                (Zenith :: any).exec("focus:" .. first_address)
                Zenith.close()
            end
        end))

        if #workspaces_present > 1 then
            local ws_chips: { any } = {
                Zenith.Box({
                    id = "expose_ws_all",
                    direction = "row",
                    align_items = "center",
                    padding = { horizontal = 8, vertical = 2 },
                    background = if selected_ws == 0 then Theme.primary else Theme.surface,
                    border_width = 1,
                    border_color = if selected_ws == 0 then Theme.primary else Theme.border,
                    border_radius = Theme.radius.sm,
                    cursor = "pointer",
                    hover_background = if selected_ws == 0 then nil else Theme.hover,
                    on_click = function()
                        Store.set(WS_FILTER_KEY, 0)
                    end,
                    children = {
                        Zenith.Text({
                            text = "Todos",
                            font_size = Theme.font.caption,
                            font_weight = if selected_ws == 0 then "bold" else "normal",
                            color = if selected_ws == 0 then Theme.on_primary else Theme.text_muted,
                        }),
                    },
                }),
            }

            for _, ws in ipairs(workspaces_present) do
                local is_active = (selected_ws == ws)
                table.insert(ws_chips, Zenith.Box({
                    id = "expose_ws_" .. tostring(ws),
                    direction = "row",
                    align_items = "center",
                    padding = { horizontal = 8, vertical = 2 },
                    background = if is_active then Theme.primary else Theme.surface,
                    border_width = 1,
                    border_color = if is_active then Theme.primary else Theme.border,
                    border_radius = Theme.radius.sm,
                    cursor = "pointer",
                    hover_background = if is_active then nil else Theme.hover,
                    on_click = function()
                        Store.set(WS_FILTER_KEY, if is_active then 0 else ws)
                    end,
                    children = {
                        Zenith.Text({
                            text = "WS " .. tostring(ws),
                            font_size = Theme.font.caption,
                            font_weight = if is_active then "bold" else "normal",
                            color = if is_active then Theme.on_primary else Theme.text_muted,
                        }),
                    },
                }))
            end

            table.insert(body, Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                width = "100%",
                height = FILTER_H,
                children = ws_chips,
            }))
        end
    end

    if #clients == 0 then
        table.insert(body, Overlay.empty("󰖲", "Nenhuma janela aberta"))
    elseif #rows == 0 then
        table.insert(body, Overlay.empty("󰍉", "Nenhuma janela corresponde ao filtro"))
    else
        table.insert(body, Overlay.list("expose_list", rows))
    end

    local win_height = 0
    if #clients == 0 then
        win_height = PAD_Y + TITLE_H + EMPTY_H + GAP
    else
        local has_ws_filter = #workspaces_present > 1
        local filter_extra_h = if has_ws_filter then FILTER_H + GAP else 0
        local base_with_search = PAD_Y + TITLE_H + SEARCH_H + 2 * GAP + filter_extra_h

        if #rows == 0 then
            win_height = base_with_search + EMPTY_H
        else
            local visible = math.max(1, math.min(#rows, MAX_VISIBLE_ITEMS))
            local list_h = visible * ITEM_H + (visible - 1) * LIST_GAP
            win_height = base_with_search + list_h
        end
    end

    return Overlay.window({
        side = "center",
        width = DEFAULT_WIDTH,
        height = win_height,
        focus = if #clients > 0 then "expose_search_input" else nil,
    }, body)
end

Overlay.register("Expose", ExposeOverlay)
return ExposeOverlay()
