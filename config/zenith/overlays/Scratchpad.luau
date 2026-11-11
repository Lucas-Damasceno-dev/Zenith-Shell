--!strict
-- Zenith Desktop Shell — Overlay Gaveta do Scratchpad (Hyprland special workspace)
-- Exibe e gerencia janelas no workspace especial, permitindo alternar visibilidade,
-- focar janelas e restaurá-las para o workspace ativo.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local PAD_Y = 28       -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10         -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30     -- altura do cabeçalho Overlay.title
local BTN_H = 34       -- altura de cada linha de botão de ação (Overlay.button)
local ITEM_H = 44      -- altura de cada item de janela (Overlay.item)
local LIST_GAP = 8     -- gap interno entre itens de Overlay.list
local EMPTY_H = 46     -- altura de Overlay.empty
local MAX_VISIBLE = 6

Keys.on("scratchpad", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

local SAMPLE_CLIENTS = {
    {
        address = "0x12345678",
        title = "Terminal Scratchpad",
        class = "scratchpad-system",
        workspace_id = -99,
        workspace_name = "special:sys",
        focused = false,
    },
    {
        address = "0x23456789",
        title = "Notas",
        class = "scratchpad-note",
        workspace_id = -98,
        workspace_name = "special:notes",
        focused = false,
    },
    {
        address = "0x3456789a",
        title = "Mensageiro",
        class = "scratchpad-chat",
        workspace_id = -97,
        workspace_name = "special:chat",
        focused = true,
    },
}

local function is_scratchpad_client(c: any): boolean
    if type(c) ~= "table" then
        return false
    end
    if c.special == true then
        return true
    end
    local wid = tonumber(c.workspace_id or c.workspace)
    if wid and wid < 0 then
        return true
    end
    local wname = tostring(c.workspace_name or "")
    if wname ~= "" and string.find(string.lower(wname), "special", 1, true) then
        return true
    end
    return false
end

local function ScratchpadOverlay(): any
    local is_prev = Overlay.is_preview()
    local raw_clients = if is_prev then SAMPLE_CLIENTS else Common.service("Clients")
    if not is_prev and type(raw_clients) ~= "table" and (Zenith :: any).Services and type((Zenith :: any).Services.Clients) == "function" then
        raw_clients = (Zenith :: any).Services.Clients()
    end
    local all_clients = if type(raw_clients) == "table" then raw_clients else {}

    local scratch_clients: { any } = {}
    for _, c in ipairs(all_clients) do
        if is_scratchpad_client(c) then
            table.insert(scratch_clients, c)
        end
    end

    local toggle_action = if is_prev then nil else "cmd:hyprctl dispatch togglespecialworkspace"

    local body: { any } = {
        Overlay.title("", "Área Especial (Scratchpad)", "Janelas minimizadas em segundo plano"),
        Overlay.button("scratch_toggle", "", "Alternar Visibilidade", toggle_action, { grow = true }),
    }

    local max_visible = math.max(3, math.min(15, tonumber(Store.get("overlays.scratchpad.max_items", MAX_VISIBLE)) or MAX_VISIBLE))
    local rows: { any } = {}
    for i, c in ipairs(scratch_clients) do
        local title_str = tostring(c.title or c.class or "Janela")
        if #title_str == 0 then
            title_str = "Janela"
        end
        local class_str = tostring(c.class or "")
        local ws_name = tostring(c.workspace_name or "")
        local subtitle = if #ws_name > 0 and #class_str > 0 then class_str .. " • " .. ws_name elseif #class_str > 0 then class_str else ws_name

        local item_children: { any } = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 10,
                width = "100%",
                children = {
                    Zenith.Text({
                        text = "",
                        font_size = Theme.font.body,
                        color = Theme.text_muted,
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = 1,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = title_str,
                                font_size = Theme.font.label,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            if #subtitle > 0 then
                                Zenith.Text({
                                    text = subtitle,
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                    truncate = true,
                                })
                            else nil,
                        },
                    }),
                    Overlay.icon_button(
                        "scratch_restore_" .. tostring(i),
                        "󰁌",
                        if is_prev then nil else "cmd:hyprctl dispatch movetoworkspace e+0,address:" .. c.address,
                        "Mover para workspace ativo"
                    ),
                },
            }),
        }

        table.insert(rows, Overlay.item("scratchpad_item_" .. tostring(i), item_children, {
            height = ITEM_H,
            on_click = if is_prev then nil else "focus:" .. c.address,
        }))
    end

    local base_h = PAD_Y + TITLE_H + BTN_H + 2 * GAP
    local win_height = 0
    if #rows == 0 then
        table.insert(body, Overlay.empty("", "Nenhuma janela no scratchpad"))
        win_height = base_h + EMPTY_H
    else
        table.insert(body, Overlay.list("scratchpad_list", rows))
        local visible = math.max(1, math.min(#rows, max_visible))
        local list_h = visible * ITEM_H + (visible - 1) * LIST_GAP
        win_height = base_h + list_h
    end

    return Overlay.window({
        side = "right",
        width = 400,
        height = win_height,
    }, body)
end

Overlay.register("Scratchpad", ScratchpadOverlay)
return ScratchpadOverlay()
