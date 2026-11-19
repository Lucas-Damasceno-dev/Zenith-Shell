--!strict
-- Zenith Desktop Shell — Overlay ScreenDraw (Anotações na Tela)
-- Barra de ferramentas de anotação e marcação livre na tela sobre Wayland via gromit-mpx e grim.
-- Alinhado com ScreenDrawOverlay.qml, ScreenDrawUtils.js, ScreenDrawService.qml e screen_draw_action.sh da Quickshell.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28   -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10     -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local BTN_H = 32   -- altura da linha de botões da barra de ferramentas (Overlay.button) = Theme.control.height
local TOOLS_H = 32 -- altura da barra de ferramentas/modos de desenho
local PROPS_H = 28 -- altura da linha de propriedades (espessura e paleta)
local HINT_H = 28  -- altura do rodapé informativo com atalhos

-- Estado persistente / efêmero de ferramentas do ScreenDraw
local function get_active_tool(): string
    return tostring(Store.get("ephemeral:screen_draw.tool", "pen") or "pen")
end

local function get_active_width(): string
    return tostring(Store.get("ephemeral:screen_draw.width", "medium") or "medium")
end

local function get_active_color(): string
    return tostring(Store.get("ephemeral:screen_draw.color", "primary") or "primary")
end

local function get_stamp_step(): number
    return tonumber(Store.get("ephemeral:screen_draw.step", 1)) or 1
end

Keys.on("screendraw", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    -- Atalhos de ferramentas (equivalentes ao ScreenDrawOverlay da QS)
    if key == "p" or key == "P" then
        Store.set("ephemeral:screen_draw.tool", "pen")
        return true
    elseif key == "h" or key == "H" then
        Store.set("ephemeral:screen_draw.tool", "highlighter")
        return true
    elseif key == "a" or key == "A" then
        Store.set("ephemeral:screen_draw.tool", "arrow")
        return true
    elseif key == "b" or key == "B" or key == "r" or key == "R" then
        Store.set("ephemeral:screen_draw.tool", "rectangle")
        return true
    elseif key == "s" or key == "S" then
        Store.set("ephemeral:screen_draw.tool", "stamp")
        return true
    elseif key == "1" then
        Store.set("ephemeral:screen_draw.width", "fine")
        return true
    elseif key == "2" then
        Store.set("ephemeral:screen_draw.width", "medium")
        return true
    elseif key == "3" then
        Store.set("ephemeral:screen_draw.width", "thick")
        return true
    elseif key == "u" or key == "U" then
        local cmd = tostring(Store.get("overlays.screen_draw.command", "gromit-mpx"))
        Zenith.spawn("sh", { "-c", cmd .. " --undo" })
        return true
    elseif key == "c" or key == "C" or key == "Delete" then
        local cmd = tostring(Store.get("overlays.screen_draw.command", "gromit-mpx"))
        Zenith.spawn("sh", { "-c", cmd .. " --clear" })
        return true
    end
    return nil
end)

local function ScreenDrawOverlay()
    local is_preview = Overlay.is_preview()
    local draw_cmd = tostring(Store.get("overlays.screen_draw.command", "gromit-mpx"))

    local current_tool = get_active_tool()
    local current_width = get_active_width()
    local current_color = get_active_color()
    local step_num = get_stamp_step()

    -- 1. Seletor de Ferramentas (Pen, Highlighter, Arrow, Rectangle, Step Stamp da QS)
    local tool_items = {
        { id = "draw_tool_pen", key = "pen", icon = "󰏫", label = "Caneta" },
        { id = "draw_tool_highlighter", key = "highlighter", icon = "󰳝", label = "Marca-texto" },
        { id = "draw_tool_arrow", key = "arrow", icon = "󰁔", label = "Seta" },
        { id = "draw_tool_rectangle", key = "rectangle", icon = "󰹑", label = "Retângulo" },
        { id = "draw_tool_stamp", key = "stamp", icon = "󰑐", label = "Passo #" .. tostring(step_num) },
    }

    local tool_buttons: { any } = {}
    for _, t in ipairs(tool_items) do
        local is_selected = current_tool == t.key
        local action_str = if is_preview then nil else "ephemeral:screen_draw.tool=" .. t.key
        table.insert(
            tool_buttons,
            Zenith.Box({
                id = t.id,
                direction = "row",
                align_items = "center",
                justify_content = "center",
                gap = 4,
                flex_grow = 1,
                height = TOOLS_H,
                padding = { horizontal = 6, vertical = 2 },
                background = if is_selected then Theme.primary_container else Theme.surface_variant,
                gradient = if is_selected then Theme.gradient("soft") else nil,
                border_width = 1,
                border_color = if is_selected then Theme.primary else Theme.hairline,
                border_radius = Theme.radius.sm,
                hover_background = if is_selected then nil else Theme.surface_container_high,
                hover_border_color = if is_selected then nil else Theme.alpha(Theme.outline, 0.42),
                on_click = action_str,
                children = {
                    Zenith.Text({
                        text = t.icon,
                        font_size = Theme.font.label,
                        color = if is_selected then Theme.primary else Theme.text,
                    }),
                    Zenith.Text({
                        text = t.label,
                        font_size = Theme.font.caption,
                        font_weight = if is_selected then "bold" else "normal",
                        color = if is_selected then Theme.primary else Theme.text_muted,
                    }),
                },
            })
        )
    end

    local tools_bar = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 6,
        width = "100%",
        height = TOOLS_H,
        children = tool_buttons,
    })

    -- 2. Propriedades: Seletor de Espessuras (Fino, Médio, Grosso) e Paleta de Cores Semânticas
    local width_items = {
        { id = "draw_w_fine", key = "fine", label = "Fino (3px)" },
        { id = "draw_w_medium", key = "medium", label = "Médio (6px)" },
        { id = "draw_w_thick", key = "thick", label = "Grosso (12px)" },
    }

    local width_buttons: { any } = {}
    for _, w in ipairs(width_items) do
        local is_w_selected = current_width == w.key
        local action_w = if is_preview then nil else "ephemeral:screen_draw.width=" .. w.key
        table.insert(
            width_buttons,
            Zenith.Box({
                id = w.id,
                direction = "row",
                align_items = "center",
                justify_content = "center",
                padding = { horizontal = 6, vertical = 2 },
                background = if is_w_selected then Theme.primary_container else Theme.surface,
                gradient = if is_w_selected then Theme.gradient("soft") else nil,
                border_width = 1,
                border_color = if is_w_selected then Theme.primary else Theme.hairline,
                hover_border_color = if is_w_selected then nil else Theme.alpha(Theme.outline, 0.42),
                border_radius = Theme.radius.xs,
                on_click = action_w,
                children = {
                    Zenith.Text({
                        text = w.label,
                        font_size = Theme.font.caption,
                        color = if is_w_selected then Theme.primary else Theme.text_muted,
                    }),
                },
            })
        )
    end

    -- Paleta de cores semânticas inspiradas no ScreenDrawUtils da Quickshell
    local color_chips = {
        { key = "primary", color = Theme.primary, name = "Azul / Destaque" },
        { key = "error", color = Theme.error, name = "Vermelho" },
        { key = "warning", color = Theme.warning, name = "Laranja" },
        { key = "success", color = Theme.success, name = "Verde" },
        { key = "text", color = Theme.text, name = "Branco" },
    }

    local color_elements: { any } = {}
    for _, c in ipairs(color_chips) do
        local is_c_selected = current_color == c.key
        local action_c = if is_preview then nil else "ephemeral:screen_draw.color=" .. c.key
        table.insert(
            color_elements,
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = 20,
                height = 20,
                border_radius = Theme.radius.full,
                background = c.color,
                border_width = if is_c_selected then 2 else 1,
                border_color = if is_c_selected then Theme.text else Theme.hairline,
                on_click = action_c,
            })
        )
    end

    local props_row = Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = PROPS_H,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 4,
                children = width_buttons,
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                children = color_elements,
            }),
        },
    })

    -- 3. Ações Canônicas (Pincel, Limpar, Desfazer, Visibilidade conforme test_screen_draw_overlay.py)
    -- E ações extras Quickshell (Capturar/Copiar via grim, Salvar Screenshot)
    local copy_cmd = "grim - | wl-copy --type image/png"
    local save_cmd = "mkdir -p ~/Pictures/Screenshots && grim ~/Pictures/Screenshots/drawing_$(date +%Y%m%d_%H%M%S).png"

    local toolbar = Zenith.Box({
        direction = "row",
        gap = 6,
        width = "100%",
        children = {
            Overlay.button(
                "draw_toggle",
                "󰏫",
                "Pincel",
                if is_preview then nil else "cmd:" .. draw_cmd .. " --toggle",
                { grow = true }
            ),
            Overlay.button(
                "draw_clear",
                "󰃢",
                "Limpar",
                if is_preview then nil else "cmd:" .. draw_cmd .. " --clear",
                { grow = true }
            ),
            Overlay.button(
                "draw_undo",
                "󰕌",
                "Desfazer",
                if is_preview then nil else "cmd:" .. draw_cmd .. " --undo",
                { grow = true }
            ),
            Overlay.button(
                "draw_vis",
                "󰈈",
                "Visibilidade",
                if is_preview then nil else "cmd:" .. draw_cmd .. " --visibility",
                { grow = true }
            ),
            Overlay.button(
                "draw_copy",
                "󰆏",
                "Copiar",
                if is_preview then nil else "cmd:" .. copy_cmd,
                { grow = true }
            ),
            Overlay.button(
                "draw_save",
                "󰆓",
                "Salvar",
                if is_preview then nil else "cmd:" .. save_cmd,
                { grow = true }
            ),
        },
    })

    -- 4. Rodapé Informativo com comando e atalhos rápidos
    local hint_box = Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = HINT_H,
        padding = { horizontal = 12, vertical = 4 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Text({
                text = draw_cmd .. " [P, H, A, R, S, 1-3, Esc]",
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = Theme.text,
                truncate = true,
            }),
            Zenith.Text({
                text = "Esc fecha barra",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
        },
    })

    local body: { any } = {
        Overlay.title("󰏫", "Anotações na Tela", "Ferramentas de desenho"),
        tools_bar,
        props_row,
        toolbar,
        hint_box,
    }

    local items_count = 5
    local win_height = PAD_Y + TITLE_H + TOOLS_H + PROPS_H + BTN_H + HINT_H + ((items_count - 1) * GAP)

    return Overlay.window({
        side = "center",
        width = 440,
        height = win_height,
    }, body)
end

Overlay.register("ScreenDraw", ScreenDrawOverlay)
return ScreenDrawOverlay()
