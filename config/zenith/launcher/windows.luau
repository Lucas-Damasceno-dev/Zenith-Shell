--!strict
-- Zenith Launcher — Alternador de janelas abertas e integração Hyprland
-- Filtragem, ordenação por workspace/foco e renderização de itens de janela aberta

local Theme = Zenith.import("core/theme")
local Apps = Zenith.import("launcher/apps")

local Windows = {}

local SAMPLE_WINDOWS = {
    {
        address = "0x12345678",
        title = "Editor de Código — main.rs",
        class = "code",
        workspace = 1,
        focused = false,
    },
    {
        address = "0x87654321",
        title = "Documentação — Firefox",
        class = "firefox",
        workspace = 2,
        focused = true,
    },
}
Windows.SAMPLE_WINDOWS = SAMPLE_WINDOWS

local function filter_and_sort_windows(clients: { any }, term: string): { any }
    local filtered: { any } = {}
    local term_lower = string.lower(term)

    for _, win in ipairs(clients) do
        local addr = win.address
        if type(addr) == "string" and #addr > 0 then
            local class_raw = tostring(win.class or "")
            local class_lower = string.lower(class_raw)
            -- Ignorar a própria janela do zenith (class contendo "zenith")
            if not string.find(class_lower, "zenith", 1, true) then
                local title_raw = tostring(win.title or "")
                local title_lower = string.lower(title_raw)
                local matches = false
                if #term_lower == 0 then
                    matches = true
                else
                    if string.find(title_lower, term_lower, 1, true) or string.find(class_lower, term_lower, 1, true) then
                        matches = true
                    end
                end

                if matches then
                    table.insert(filtered, {
                        address = addr,
                        title = if #title_raw > 0 then title_raw else class_raw,
                        class = class_raw,
                        workspace = tonumber(win.workspace) or 1,
                        focused = (win.focused == true),
                    })
                end
            end
        end
    end

    table.sort(filtered, function(a: any, b: any)
        -- Ordem: focada por último; demais por workspace e título
        local a_focused = (a.focused == true)
        local b_focused = (b.focused == true)
        if a_focused ~= b_focused then
            return not a_focused
        end

        local ws_a = tonumber(a.workspace) or 0
        local ws_b = tonumber(b.workspace) or 0
        if ws_a ~= ws_b then
            return ws_a < ws_b
        end

        local title_a = string.lower(tostring(a.title or a.class or ""))
        local title_b = string.lower(tostring(b.title or b.class or ""))
        if title_a ~= title_b then
            return title_a < title_b
        end

        return string.lower(tostring(a.class or "")) < string.lower(tostring(b.class or ""))
    end)

    return filtered
end
Windows.filter_and_sort_windows = filter_and_sort_windows

local function build_window_item(
    win: any,
    idx: number,
    is_selected: boolean,
    is_prev: boolean,
    is_compact: boolean,
    effective_item_h: number,
    icon_box_size: number
): any
    local bg_color = if is_selected then Theme.primary_container else "transparent"
    local border_color = if is_selected then Theme.primary else "transparent"
    local win_icon = Apps.get_category_icon(nil, win.title, win.class)
    if win_icon == "󰀻" then
        win_icon = "󰖲"
    end
    local ws_num = tonumber(win.workspace) or 1

    return Zenith.Box({
        id = "launcher_window_" .. tostring(idx),
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = effective_item_h,
        padding = { horizontal = 14, vertical = if is_compact then 4 else 6 },
        background = bg_color,
        border_width = 1,
        border_color = border_color,
        border_radius = Theme.radius.md,
        flex_shrink = 0,
        gap = 8,
        hover_background = if is_selected or is_prev then nil else Theme.hover,
        cursor = if is_prev then "default" else "pointer",
        on_click = if is_prev then nil else "focus:" .. (win.address or ""),
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = if is_compact then 10 else 12,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        width = icon_box_size,
                        height = icon_box_size,
                        flex_shrink = 0,
                        background = if is_selected then Theme.surface else Theme.surface_variant,
                        border_width = 1,
                        border_color = Theme.border,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({
                                text = win_icon,
                                font_size = if is_compact then 14 else 18,
                                color = if is_selected then Theme.primary else Theme.text_muted,
                            }),
                        },
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = 1,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = win.title or "Janela",
                                font_size = if is_compact then 12 else 13,
                                font_weight = if is_selected then "bold" else "semibold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if not is_compact then
                                Zenith.Text({
                                    text = win.class or "",
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                    truncate = true,
                                })
                            else nil,
                        },
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                flex_shrink = 0,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        padding = { horizontal = 6, vertical = 2 },
                        background = Theme.surface,
                        border_radius = Theme.radius.xs,
                        border_width = 1,
                        border_color = Theme.border,
                        children = {
                            Zenith.Text({
                                text = string.format("WS %d", ws_num),
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                            }),
                        },
                    }),
                    if is_selected then
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.primary,
                            border_radius = Theme.radius.xs,
                            children = {
                                Zenith.Text({
                                    text = "↵ FOCAR",
                                    font_size = Theme.font.caption,
                                    font_weight = "bold",
                                    color = Theme.on_primary,
                                }),
                            },
                        })
                    else nil,
                },
            }),
        },
    })
end
Windows.build_window_item = build_window_item

return Windows
