--!strict
-- Zenith Desktop Shell — Overlay WindowLayout
-- Paridade estrita com Quickshell: WindowLayoutMenu.qml + WindowSnapOverlay.qml + WindowSnapUtils.js + WindowSnapService.qml
-- Grade completa de posições magnéticas e FancyZones (metades, terços, quartos, PIP, maximizar)
-- e ações de janela ativa (tela cheia, flutuante, fixar/pin, mover para outro monitor).

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28           -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10             -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30         -- altura do cabeçalho Overlay.title
local TAB_H = 32           -- altura do seletor de abas
local SECTION_LABEL_H = 16 -- altura de rótulo de seção
local BTN_H = 34           -- altura padrão de botão/card de zona
local ROW_GAP = 6          -- gap interno entre linhas de uma grade
local FOOTER_H = 16        -- altura do rodapé de dicas
local EMPTY_H = 46         -- altura de Overlay.empty
local WIDTH = 440          -- largura do overlay WindowLayout

local TAB_KEY = "ephemeral:windowlayout.tab"

export type ZoneCategory = "half" | "corner" | "third" | "pip" | "maximize"

export type ZoneDef = {
    id: string,
    name: string,
    icon: string,
    category: ZoneCategory,
    shortcut: string,
}

export type Rect = {
    x: number,
    y: number,
    width: number,
    height: number,
}

export type WindowActionDef = {
    id: string,
    name: string,
    icon: string,
    shortcut: string,
}

export type ActiveWindowInfo = {
    title: string,
    class: string,
    address: string,
}

-- Catálogo oficial das 16 zonas do WindowSnapUtils.js
local ZONES: { ZoneDef } = {
    { id = "left-half", name = "Metade Esquerda", icon = "󰖲", category = "half", shortcut = "1" },
    { id = "right-half", name = "Metade Direita", icon = "󰖲", category = "half", shortcut = "2" },
    { id = "top-half", name = "Metade Superior", icon = "󰖲", category = "half", shortcut = "3" },
    { id = "bottom-half", name = "Metade Inferior", icon = "󰖲", category = "half", shortcut = "4" },
    { id = "top-left", name = "Canto Sup. Esquerdo", icon = "󰕰", category = "corner", shortcut = "Q" },
    { id = "top-right", name = "Canto Sup. Direito", icon = "󰕰", category = "corner", shortcut = "W" },
    { id = "bottom-left", name = "Canto Inf. Esquerdo", icon = "󰕰", category = "corner", shortcut = "A" },
    { id = "bottom-right", name = "Canto Inf. Direito", icon = "󰕰", category = "corner", shortcut = "S" },
    { id = "left-third", name = "Terço Esquerdo", icon = "󰘸", category = "third", shortcut = "5" },
    { id = "center-third", name = "Terço Central", icon = "󰘸", category = "third", shortcut = "6" },
    { id = "right-third", name = "Terço Direito", icon = "󰘸", category = "third", shortcut = "7" },
    { id = "left-two-thirds", name = "Dois Terços Esquerda", icon = "󰘸", category = "third", shortcut = "8" },
    { id = "right-two-thirds", name = "Dois Terços Direita", icon = "󰘸", category = "third", shortcut = "9" },
    { id = "center-pip", name = "Centro PIP Focado", icon = "󰍹", category = "pip", shortcut = "C" },
    { id = "corner-pip", name = "PIP Flutuante Canto", icon = "󰖯", category = "pip", shortcut = "P" },
    { id = "maximize", name = "Maximizar com Margens", icon = "󰊓", category = "maximize", shortcut = "M" },
}

-- Ações complementares de controle da janela ativa
local WINDOW_ACTIONS: { WindowActionDef } = {
    { id = "maximize", name = "Maximizar", icon = "󰊓", shortcut = "M" },
    { id = "fullscreen", name = "Tela Cheia", icon = "󰊓", shortcut = "F" },
    { id = "togglefloating", name = "Alternar Flutuante", icon = "󰉈", shortcut = "T" },
    { id = "pin", name = "Fixar Janela", icon = "󰤱", shortcut = "K" },
    { id = "move_monitor", name = "Mover Monitor", icon = "󰍹", shortcut = "O" },
}

-- Amostras isoladas estritamente para o modo de prévia (Overlay.is_preview)
local SAMPLE_ACTIVE_WINDOW: ActiveWindowInfo = {
    title = "Alacritty — zsh",
    class = "Alacritty",
    address = "0x1a2b3c4d",
}

-- Cálculo geométrico exato das zonas de ancoragem (espelhado de WindowSnapUtils.js)
local function calculate_zone_geometry(
    zone_id: string,
    screen_w: number?,
    screen_h: number?,
    bar_clearance: number?,
    dock_clearance: number?,
    gaps: number?
): Rect
    local sw = math.max(640, screen_w or 1920)
    local sh = math.max(480, screen_h or 1080)
    local bar_h = math.max(0, bar_clearance or 50)
    local dock_h = math.max(0, dock_clearance or 0)
    local gap = math.max(0, gaps or 8)

    local usable_x = gap
    local usable_y = bar_h + gap
    local usable_w = math.max(200, sw - (2 * gap))
    local usable_h = math.max(200, sh - bar_h - dock_h - (2 * gap))

    local half_w = math.floor((usable_w - gap) / 2)
    local half_h = math.floor((usable_h - gap) / 2)

    local third_w = math.floor((usable_w - (2 * gap)) / 3)
    local two_thirds_w = math.floor(usable_w - third_w - gap)

    if zone_id == "left-half" then
        return { x = usable_x, y = usable_y, width = half_w, height = usable_h }
    elseif zone_id == "right-half" then
        return { x = usable_x + half_w + gap, y = usable_y, width = usable_w - half_w - gap, height = usable_h }
    elseif zone_id == "top-half" then
        return { x = usable_x, y = usable_y, width = usable_w, height = half_h }
    elseif zone_id == "bottom-half" then
        return { x = usable_x, y = usable_y + half_h + gap, width = usable_w, height = usable_h - half_h - gap }
    elseif zone_id == "top-left" then
        return { x = usable_x, y = usable_y, width = half_w, height = half_h }
    elseif zone_id == "top-right" then
        return { x = usable_x + half_w + gap, y = usable_y, width = usable_w - half_w - gap, height = half_h }
    elseif zone_id == "bottom-left" then
        return { x = usable_x, y = usable_y + half_h + gap, width = half_w, height = half_h }
    elseif zone_id == "bottom-right" then
        return { x = usable_x + half_w + gap, y = usable_y + half_h + gap, width = usable_w - half_w - gap, height = half_h }
    elseif zone_id == "left-third" then
        return { x = usable_x, y = usable_y, width = third_w, height = usable_h }
    elseif zone_id == "center-third" then
        return { x = usable_x + third_w + gap, y = usable_y, width = third_w, height = usable_h }
    elseif zone_id == "right-third" then
        return { x = usable_x + (2 * (third_w + gap)), y = usable_y, width = usable_w - (2 * (third_w + gap)), height = usable_h }
    elseif zone_id == "left-two-thirds" then
        return { x = usable_x, y = usable_y, width = two_thirds_w, height = usable_h }
    elseif zone_id == "right-two-thirds" then
        return { x = usable_x + third_w + gap, y = usable_y, width = two_thirds_w, height = usable_h }
    elseif zone_id == "center-pip" then
        local pip_w = math.round(usable_w * 0.62)
        local pip_h = math.round(usable_h * 0.72)
        local pip_x = usable_x + math.round((usable_w - pip_w) / 2)
        local pip_y = usable_y + math.round((usable_h - pip_h) / 2)
        return { x = pip_x, y = pip_y, width = pip_w, height = pip_h }
    elseif zone_id == "corner-pip" then
        local c_pip_w = math.round(usable_w * 0.32)
        local c_pip_h = math.round(usable_h * 0.32)
        local c_pip_x = usable_x + usable_w - c_pip_w
        local c_pip_y = usable_y + usable_h - c_pip_h
        return { x = c_pip_x, y = c_pip_y, width = c_pip_w, height = c_pip_h }
    else -- "maximize" ou default
        return { x = usable_x, y = usable_y, width = usable_w, height = usable_h }
    end
end

-- Detecção de zona por coordenadas relativas (espelhado de WindowSnapUtils.js)
local function _detect_zone_from_coordinates(
    mouse_x: number,
    mouse_y: number,
    screen_w: number?,
    screen_h: number?,
    bar_clearance: number?,
    dock_clearance: number?
): string
    local sw = math.max(1, screen_w or 1920)
    local sh = math.max(1, screen_h or 1080)
    local bar_h = bar_clearance or 50
    local dock_h = dock_clearance or 0

    local mx = mouse_x or 0
    local my = mouse_y or 0

    local rel_x = mx / sw
    local rel_y = (my - bar_h) / math.max(1, sh - bar_h - dock_h)

    if rel_x < 0.18 and rel_y < 0.25 then return "top-left" end
    if rel_x > 0.82 and rel_y < 0.25 then return "top-right" end
    if rel_x < 0.18 and rel_y > 0.75 then return "bottom-left" end
    if rel_x > 0.82 and rel_y > 0.75 then return "bottom-right" end

    if rel_x < 0.20 then return "left-half" end
    if rel_x > 0.80 then return "right-half" end
    if rel_y < 0.15 then return "maximize" end
    if rel_y > 0.85 then return "bottom-half" end

    if rel_x >= 0.20 and rel_x < 0.40 then return "left-third" end
    if rel_x >= 0.40 and rel_x <= 0.60 then return "center-pip" end
    if rel_x > 0.60 and rel_x <= 0.80 then return "right-third" end

    return "maximize"
end

-- Gera comandos de dispatch do Hyprland com argumentos idênticos à Quickshell
local function generate_hyprland_dispatch_commands(
    zone_id: string,
    target_address: string?,
    screen_w: number?,
    screen_h: number?,
    bar_clearance: number?,
    dock_clearance: number?,
    gaps: number?
): { { dispatcher: string, arg: string } }
    local geom = calculate_zone_geometry(zone_id, screen_w, screen_h, bar_clearance, dock_clearance, gaps)
    local raw_addr = target_address or ""
    local addr = string.gsub(raw_addr, "^%s*(.-)%s*$", "%1")
    local addr_filter = if addr ~= "" then (",address:" .. addr) else ""
    local addr_arg = if addr ~= "" then ("address:" .. addr) else ""

    return {
        { dispatcher = "setfloating", arg = addr_arg },
        { dispatcher = "resizewindowpixel", arg = string.format("exact %d %d%s", geom.width, geom.height, addr_filter) },
        { dispatcher = "movewindowpixel", arg = string.format("exact %d %d%s", geom.x, geom.y, addr_filter) },
    }
end

-- Aplica a zona magnética na janela alvo via Hyprland IPC
local function snap_window(zone_id: string, addr: string?)
    if Overlay.is_preview() then
        return
    end
    if addr == nil or addr == "" then
        return
    end

    local sw = 1920
    local sh = 1080
    local scr = Common.service("Screen")
    if scr and type(scr.width) == "number" and type(scr.height) == "number" then
        sw = scr.width
        sh = scr.height
    else
        local outs = Common.service("Outputs")
        if type(outs) == "table" and #outs > 0 then
            for _, o in ipairs(outs) do
                if o.focused then
                    sw = o.width or sw
                    sh = o.height or sh
                    break
                end
            end
        end
    end

    local bar_h = tonumber(Store.get("bar.geometry.height", 36)) or 36
    local mt = tonumber(Store.get("bar.geometry.margin_top", 0)) or 0
    local mb = tonumber(Store.get("bar.geometry.margin_bottom", 0)) or 0
    local bar_clearance = bar_h + mt + mb + 8

    local dock_enabled = Store.get("dock.enabled", false) == true
    local dock_autohide = Store.get("dock.autoHide", true) == true
    local dock_h = tonumber(Store.get("dock.height", 58)) or 58
    local dock_clearance = if dock_enabled and not dock_autohide then (dock_h + 8) else 0

    local gaps = 8
    local hg = Common.service("HyprlandGaps")
    if hg and type(hg.outer) == "number" then
        gaps = hg.outer
    end

    -- Coordenadas do Hyprland são globais: soma a origem do monitor focado ("at XxY" em `hyprctl monitors`).
    -- Zenith.dispatch traduz para a API Lua do Hyprland 0.57 (hl.dsp.window.float/resize/move).
    local function apply(origin_x: number, origin_y: number)
        local cmds = generate_hyprland_dispatch_commands(zone_id, addr, sw, sh, bar_clearance, dock_clearance, gaps)
        for _, c in ipairs(cmds) do
            if c.dispatcher == "movewindowpixel" then
                local x, y, rest = string.match(c.arg, "^exact (%-?%d+) (%-?%d+)(.*)$")
                if x and y then
                    c.arg = string.format("exact %d %d%s", (tonumber(x) or 0) + origin_x, (tonumber(y) or 0) + origin_y, rest or "")
                end
            end
            pcall(Zenith.dispatch, c.dispatcher, c.arg)
        end
    end

    local outputs = Common.service("Outputs")
    local resolved_sync = false
    if type(outputs) == "table" then
        for _, mon in ipairs(outputs) do
            if type(mon) == "table" and mon.focused == true and type(mon.x) == "number" and type(mon.y) == "number" then
                apply(mon.x, mon.y)
                resolved_sync = true
                break
            end
        end
    end

    if not resolved_sync then
        Zenith.spawn("hyprctl", { "monitors" }, 2000):andThen(function(res: any): any
            local out = tostring(res and res.stdout or "")
            local ox, oy = 0, 0
            for block in string.gmatch(out .. "\nMonitor ", "(.-)\nMonitor ") do
                if string.find(block, "focused: yes", 1, true) then
                    local bx, by = string.match(block, " at (%-?%d+)x(%-?%d+)")
                    ox, oy = tonumber(bx) or 0, tonumber(by) or 0
                    break
                end
            end
            apply(ox, oy)
            return nil
        end, function(_err: any): any
            apply(0, 0)
            return nil
        end)
    end

    Zenith.close()
end

-- Aplica ação complementar na janela ativa (fullscreen, float, pin, monitor)
local function apply_window_action(act: string, addr: string?)
    if Overlay.is_preview() then
        return
    end
    if addr == nil or addr == "" then
        return
    end

    local raw_addr = addr or ""
    local addr_clean = string.gsub(raw_addr, "^%s*(.-)%s*$", "%1")
    local addr_arg = if addr_clean ~= "" then ("address:" .. addr_clean) else ""

    if act == "maximize" then
        snap_window("maximize", addr)
        return
    elseif act == "fullscreen" then
        pcall(Zenith.dispatch, "fullscreen", "0")
    elseif act == "togglefloating" then
        pcall(Zenith.dispatch, "togglefloating", addr_arg)
    elseif act == "pin" then
        pcall(Zenith.dispatch, "pin", addr_arg)
    elseif act == "move_monitor" then
        pcall(Zenith.dispatch, "movewindow", "mon:+1")
    end

    Zenith.close()
end

-- Manipulador de teclado registrado para o overlay WindowLayout
Keys.on("windowlayout", function(key: string, _mods: any): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end

    -- Na prévia, os atalhos são inertes e não executam dispatches
    if Overlay.is_preview() then
        return nil
    end

    local active = Common.service("ActiveWindow")
    local addr = if active and active.address then active.address else ""
    if addr == "" then
        return nil
    end

    local upper = string.upper(key)
    if upper == "1" then
        snap_window("left-half", addr)
        return true
    elseif upper == "2" then
        snap_window("right-half", addr)
        return true
    elseif upper == "3" then
        snap_window("top-half", addr)
        return true
    elseif upper == "4" then
        snap_window("bottom-half", addr)
        return true
    elseif upper == "5" then
        snap_window("left-third", addr)
        return true
    elseif upper == "6" then
        snap_window("center-third", addr)
        return true
    elseif upper == "7" then
        snap_window("right-third", addr)
        return true
    elseif upper == "8" then
        snap_window("left-two-thirds", addr)
        return true
    elseif upper == "9" then
        snap_window("right-two-thirds", addr)
        return true
    elseif upper == "Q" then
        snap_window("top-left", addr)
        return true
    elseif upper == "W" then
        snap_window("top-right", addr)
        return true
    elseif upper == "A" then
        snap_window("bottom-left", addr)
        return true
    elseif upper == "S" then
        snap_window("bottom-right", addr)
        return true
    elseif upper == "C" then
        snap_window("center-pip", addr)
        return true
    elseif upper == "P" then
        snap_window("corner-pip", addr)
        return true
    elseif upper == "M" then
        snap_window("maximize", addr)
        return true
    elseif upper == "F" then
        apply_window_action("fullscreen", addr)
        return true
    elseif upper == "T" then
        apply_window_action("togglefloating", addr)
        return true
    elseif upper == "K" or upper == "I" then
        apply_window_action("pin", addr)
        return true
    elseif upper == "O" then
        apply_window_action("move_monitor", addr)
        return true
    elseif key == "Tab" then
        local cur = Store.get(TAB_KEY, "quick")
        Store.set(TAB_KEY, if cur == "quick" then "fancyzones" else "quick")
        return true
    end

    return nil
end)

-- Componente de badge para atalho de teclado (estilo keycap Quickshell)
local function render_keycap(shortcut: string): any
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = 22,
        height = 20,
        border_radius = Theme.radius.xs,
        background = Theme.surface_container_high,
        border_width = 1,
        border_color = Theme.hairline,
        children = {
            Zenith.Text({
                text = shortcut,
                font_size = Theme.font.caption,
                font_weight = "bold",
                font_family = Theme.mono,
                color = Theme.primary,
            }),
        },
    })
end

-- Componente de botão de zona com ícone, nome e atalho
local function render_zone_button(zone: ZoneDef, target_addr: string?, is_preview: boolean): any
    local on_click: any = if is_preview then nil else function()
        snap_window(zone.id, target_addr)
    end

    return Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        gap = 6,
        -- Preenche a coluna e encolhe com ela (rótulo trunca)
        flex_grow = 1,
        min_width = 0,
        height = BTN_H,
        padding = { horizontal = 8, vertical = 4 },
        background = Theme.surface_variant,
        gradient = Theme.gradient("control"),
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        hover_background = Theme.surface_container_high,
        hover_border_color = Theme.alpha(Theme.primary, 0.5),
        on_click = on_click,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                flex_shrink = 1,
                min_width = 0,
                children = {
                    Zenith.Text({
                        text = zone.icon,
                        font_size = Theme.font.label,
                        color = Theme.primary,
                    }),
                    Zenith.Text({
                        text = Strings.truncate(zone.name, 19),
                        font_size = Theme.font.caption,
                        color = Theme.text,
                        font_weight = "medium",
                        truncate = true,
                    }),
                },
            }),
            render_keycap(zone.shortcut),
        },
    })
end

-- Componente de botão de ação de janela
local function render_action_button(act: WindowActionDef, target_addr: string?, is_preview: boolean): any
    local on_click: any = if is_preview then nil else function()
        apply_window_action(act.id, target_addr)
    end

    return Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        gap = 6,
        -- Preenche a coluna e encolhe com ela (rótulo trunca)
        flex_grow = 1,
        min_width = 0,
        height = BTN_H,
        padding = { horizontal = 8, vertical = 4 },
        background = Theme.surface_variant,
        gradient = Theme.gradient("control"),
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        hover_background = Theme.surface_container_high,
        hover_border_color = Theme.alpha(Theme.primary, 0.5),
        on_click = on_click,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                flex_shrink = 1,
                min_width = 0,
                children = {
                    Zenith.Text({
                        text = act.icon,
                        font_size = Theme.font.label,
                        color = Theme.primary,
                    }),
                    Zenith.Text({
                        text = Strings.truncate(act.name, 19),
                        font_size = Theme.font.caption,
                        color = Theme.text,
                        font_weight = "medium",
                        truncate = true,
                    }),
                },
            }),
            render_keycap(act.shortcut),
        },
    })
end

-- Construtor principal do Overlay WindowLayout
local function WindowLayoutOverlay(): any
    local is_prev = Overlay.is_preview()
    local active_data = Common.service("ActiveWindow")
    local active: ActiveWindowInfo? = if is_prev then SAMPLE_ACTIVE_WINDOW elseif active_data and type(active_data.title) == "string" and active_data.title ~= "" and active_data.address and active_data.address ~= "" then {
        title = active_data.title,
        class = active_data.class or "",
        address = active_data.address,
    } else nil

    if not is_prev and active == nil then
        local empty_body = {
            Overlay.title("󰖲", "Arranjos de Janela", "Nenhuma janela ativa em foco", true),
            Overlay.empty("󰖲", "Foque uma janela para aplicar arranjos e FancyZones"),
        }
        local empty_h = PAD_Y + TITLE_H + EMPTY_H + GAP
        return Overlay.window({
            side = "center",
            width = WIDTH,
            height = empty_h,
            overlay_name = "WindowLayout",
        }, empty_body)
    end

    local target_addr = if active then active.address else nil
    local active_title = if active and active.title ~= "" then active.title else "Janela Ativa"
    local active_subtitle = if active and active.class ~= "" then string.format("%s (%s)", Strings.truncate(active_title, 26), active.class) else "Selecione um arranjo de tela"

    local current_tab = tostring(Store.get(TAB_KEY, "quick") or "quick")

    local body: { any } = {
        Overlay.title("󰖲", "Arranjos de Janela", active_subtitle, true),
    }

    -- Barra de alternância de abas (Arranjos Rápidos vs Grade FancyZones)
    local tab_items: { any } = {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 6,
            height = TAB_H,
            flex_grow = 1,
            border_radius = Theme.radius.md,
            background = if current_tab == "quick" then Theme.primary_container else Theme.surface_variant,
            border_width = 1,
            border_color = if current_tab == "quick" then Theme.primary else Theme.hairline,
            hover_border_color = if current_tab == "quick" then nil else Theme.alpha(Theme.outline, 0.42),
            on_click = function()
                Store.set(TAB_KEY, "quick")
            end,
            children = {
                Zenith.Text({
                    text = "󰖲",
                    font_size = Theme.font.label,
                    color = if current_tab == "quick" then Theme.primary else Theme.text_muted,
                }),
                Zenith.Text({
                    text = "Arranjos Rápidos",
                    font_size = Theme.font.caption,
                    font_weight = if current_tab == "quick" then "bold" else "normal",
                    color = if current_tab == "quick" then Theme.primary else Theme.text,
                }),
            },
        }),
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 6,
            height = TAB_H,
            flex_grow = 1,
            border_radius = Theme.radius.md,
            background = if current_tab == "fancyzones" then Theme.primary_container else Theme.surface_variant,
            border_width = 1,
            border_color = if current_tab == "fancyzones" then Theme.primary else Theme.hairline,
            hover_border_color = if current_tab == "fancyzones" then nil else Theme.alpha(Theme.outline, 0.42),
            on_click = function()
                Store.set(TAB_KEY, "fancyzones")
            end,
            children = {
                Zenith.Text({
                    text = "󰕰",
                    font_size = Theme.font.label,
                    color = if current_tab == "fancyzones" then Theme.primary else Theme.text_muted,
                }),
                Zenith.Text({
                    text = "Grade FancyZones",
                    font_size = Theme.font.caption,
                    font_weight = if current_tab == "fancyzones" then "bold" else "normal",
                    color = if current_tab == "fancyzones" then Theme.primary else Theme.text,
                }),
            },
        }),
    }

    table.insert(body, Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 6,
        width = "100%",
        height = TAB_H,
        children = tab_items,
    }))

    local dynamic_h = 0

    if current_tab == "quick" then
        -- ── Seção 1: Metades ──
        table.insert(body, Overlay.label("METADES (LADO A LADO)"))
        local halves_rows = {
            Zenith.Box({
                direction = "row",
                gap = 6,
                width = "100%",
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[1], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[2], target_addr, is_prev) } }),
                },
            }),
            Zenith.Box({
                direction = "row",
                gap = 6,
                width = "100%",
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[3], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[4], target_addr, is_prev) } }),
                },
            }),
        }
        table.insert(body, Zenith.Box({
            direction = "column",
            gap = ROW_GAP,
            width = "100%",
            children = halves_rows,
        }))
        dynamic_h += SECTION_LABEL_H + (2 * BTN_H) + ROW_GAP + (2 * GAP)

        -- ── Seção 2: Terços & Proporções ──
        table.insert(body, Overlay.label("TERÇOS & PROPORÇÕES"))
        local thirds_rows = {
            Zenith.Box({
                direction = "row",
                gap = 6,
                width = "100%",
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[9], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[10], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[11], target_addr, is_prev) } }),
                },
            }),
            Zenith.Box({
                direction = "row",
                gap = 6,
                width = "100%",
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[12], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[13], target_addr, is_prev) } }),
                },
            }),
        }
        table.insert(body, Zenith.Box({
            direction = "column",
            gap = ROW_GAP,
            width = "100%",
            children = thirds_rows,
        }))
        dynamic_h += SECTION_LABEL_H + (2 * BTN_H) + ROW_GAP + (2 * GAP)

        -- ── Seção 3: Cantos & PIP ──
        table.insert(body, Overlay.label("CANTOS & PIP"))
        local corners_rows = {
            Zenith.Box({
                direction = "row",
                gap = 6,
                width = "100%",
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[5], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[6], target_addr, is_prev) } }),
                },
            }),
            Zenith.Box({
                direction = "row",
                gap = 6,
                width = "100%",
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[7], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[8], target_addr, is_prev) } }),
                },
            }),
            Zenith.Box({
                direction = "row",
                gap = 6,
                width = "100%",
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[14], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(ZONES[15], target_addr, is_prev) } }),
                },
            }),
        }
        table.insert(body, Zenith.Box({
            direction = "column",
            gap = ROW_GAP,
            width = "100%",
            children = corners_rows,
        }))
        dynamic_h += SECTION_LABEL_H + (3 * BTN_H) + (2 * ROW_GAP) + (2 * GAP)

        -- ── Seção 4: Ações de Janela ──
        table.insert(body, Overlay.label("AÇÕES DE JANELA"))
        local action_rows = {
            Zenith.Box({
                direction = "row",
                gap = 6,
                width = "100%",
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_action_button(WINDOW_ACTIONS[1], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_action_button(WINDOW_ACTIONS[2], target_addr, is_prev) } }),
                },
            }),
            Zenith.Box({
                direction = "row",
                gap = 6,
                width = "100%",
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_action_button(WINDOW_ACTIONS[3], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_action_button(WINDOW_ACTIONS[4], target_addr, is_prev) } }),
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_action_button(WINDOW_ACTIONS[5], target_addr, is_prev) } }),
                },
            }),
        }
        table.insert(body, Zenith.Box({
            direction = "column",
            gap = ROW_GAP,
            width = "100%",
            children = action_rows,
        }))
        dynamic_h += SECTION_LABEL_H + (2 * BTN_H) + ROW_GAP + (2 * GAP)
    else
        -- ── Modo Grade FancyZones Completa (16 zonas em lista 2-colunas) ──
        table.insert(body, Overlay.label("TODAS AS ZONAS FANCYZONES"))
        local fz_rows: { any } = {}
        for i = 1, #ZONES, 2 do
            local z1 = ZONES[i]
            local z2 = ZONES[i + 1]
            local row_children = {
                Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(z1, target_addr, is_prev) } }),
            }
            if z2 then
                table.insert(row_children, Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = { render_zone_button(z2, target_addr, is_prev) } }))
            end
            table.insert(fz_rows, Zenith.Box({
                direction = "row",
                gap = 6,
                width = "100%",
                children = row_children,
            }))
        end

        table.insert(body, Zenith.Box({
            direction = "column",
            gap = ROW_GAP,
            width = "100%",
            children = fz_rows,
        }))
        dynamic_h += SECTION_LABEL_H + (#fz_rows * BTN_H) + ((#fz_rows - 1) * ROW_GAP) + (2 * GAP)
    end

    -- Rodapé com dicas de atalho e navegação
    table.insert(body, Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = FOOTER_H,
        children = {
            Zenith.Text({
                text = "Dica: Teclas 1-9 • Q/W/A/S • C/P • M/F/T/K/O",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
            Zenith.Text({
                text = "Esc fecha",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
        },
    }))
    dynamic_h += FOOTER_H + GAP

    local base_h = PAD_Y + TITLE_H + TAB_H + (2 * GAP)
    local win_height = base_h + dynamic_h

    return Overlay.window({
        side = "center",
        width = WIDTH,
        height = win_height,
        overlay_name = "WindowLayout",
    }, body)
end

Overlay.register("WindowLayout", WindowLayoutOverlay)
return WindowLayoutOverlay()
