--!strict
-- Zenith Desktop Shell — Widget de Workspaces (Hyprland IPC)
-- Indicadores clicáveis por workspace com estado ativo/ocupado/urgente e troca por rolagem.
-- Re-renderizado pelo daemon a cada evento de workspace do Hyprland (sem polling no Luau).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

export type WorkspaceItem = { id: number, name: string, windows: number, urgent: boolean, visible: boolean }

local STYLES = { dots = true, pills = true, numbers = true }

-- Lista exibida: modo "fixed" mostra 1..N (ocupados ou não); "dynamic" mostra só os existentes.
-- `monitor` (barra por monitor): só os workspaces desta saída; no fixo, ids de outra saída somem.
local function resolve_items(mode: string, fixed_count: number, raw: { any }, monitor: string?, global_active: number): { WorkspaceItem }
    local by_id: { [number]: any } = {}
    local elsewhere: { [number]: boolean } = {}
    local existing: { WorkspaceItem } = {}
    for _, ws in ipairs(raw) do
        local wid = tonumber(ws.id)
        -- Workspaces especiais (scratchpad) têm id negativo e ficam fora da barra
        if wid and wid > 0 then
            local ws_mon = if type(ws.monitor) == "string" then ws.monitor else ""
            if monitor and ws_mon ~= "" and ws_mon ~= monitor then
                elsewhere[wid] = true
            else
                local visible = if ws.visible ~= nil then ws.visible == true else wid == global_active
                local item = { id = wid, name = tostring(ws.name or wid), windows = tonumber(ws.windows) or 0, urgent = ws.urgent == true, visible = visible }
                by_id[wid] = item
                table.insert(existing, item)
            end
        end
    end

    if mode == "dynamic" then
        table.sort(existing, function(a, b) return a.id < b.id end)
        return existing
    end

    local items: { WorkspaceItem } = {}
    for i = 1, fixed_count do
        if not elsewhere[i] then
            table.insert(items, by_id[i] or { id = i, name = tostring(i), windows = 0, urgent = false, visible = false })
        end
    end
    return items
end

local function Workspaces(props: any?)
    if Store.get("bar.workspaces.enabled", true) == false then
        return Common.hidden("zenith_workspaces_widget")
    end

    local compact = Common.style(props)
    local style = Store.get("bar.workspaces.style", "pills")
    if not STYLES[style] then
        style = "pills"
    end
    local mode = Store.get("bar.workspaces.count_mode", "fixed")
    local fixed_count = math.max(1, math.min(10, tonumber(Store.get("bar.workspaces.fixed_count", 5)) or 5))
    local show_occupied = Store.get("bar.workspaces.show_occupied", true) ~= false
    local scroll_switch = Store.get("bar.workspaces.scroll_switch", true) ~= false

    local snap = Common.service("Workspaces") or {}
    local active = tonumber(snap.active) or 1
    -- Barra por monitor: Zenith.current_output() é a saída desta árvore ("default" fora do daemon)
    local output = if type((Zenith :: any).current_output) == "function" then (Zenith :: any).current_output() else nil
    local per_monitor = Store.get("bar.workspaces.per_monitor", true) ~= false
    local monitor = if per_monitor and type(output) == "string" and output ~= "" and output ~= "default" then output else nil
    local items = resolve_items(mode, fixed_count, if type(snap.workspaces) == "table" then snap.workspaces else {}, monitor, active)

    local dot = Common.px(if compact then 6 else 8)
    local children: { any } = {}
    for _, ws in ipairs(items) do
        -- Destaque = visível nesta saída (com uma saída só, é o mesmo que o focado)
        local is_active = if monitor then ws.visible else ws.id == active
        local occupied = show_occupied and ws.windows > 0
        local color = if ws.urgent then Theme.error
            elseif is_active then Theme.primary
            elseif occupied then Theme.text
            else Theme.border

        local indicator
        if style == "numbers" then
            local is_num = tonumber(ws.name) ~= nil
            indicator = Zenith.Text({
                text = ws.name,
                width_template = if is_num then "0" else nil,
                font_family = if is_num then Theme.mono else nil,
                font_size = Common.text_size(compact),
                font_weight = if is_active then "bold" else "medium",
                color = if is_active or ws.urgent then color elseif occupied then Theme.text else Theme.text_muted,
            })
        else
            local width = if style == "pills" and is_active then dot * 2.5 else dot
            -- animate: a pílula ativa estica com mola e as vizinhas deslizam (engine, sem reavaliar Luau)
            -- Ativo = ponto focal da barra: aurora (destaque → irmã) com brilho suave
            local focal = is_active and not ws.urgent
            indicator = Zenith.Box({
                id = "workspace_dot_" .. tostring(ws.id),
                animate = true,
                width = width,
                height = dot,
                background = color,
                gradient = if focal then Theme.gradient("accent") else nil,
                shadow = if focal then Theme.glow(nil, 0.40) else nil,
                border_radius = dot / 2,
            })
        end

        local target = ws.id
        table.insert(children, Zenith.Box({
            id = "workspace_btn_" .. tostring(ws.id),
            animate = true,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            padding = { horizontal = if style == "numbers" then 4 else 2, vertical = 2 },
            border_radius = Theme.radius.sm,
            hover_background = Theme.hover,
            cursor = "pointer",
            tooltip = string.format("Workspace %s • %d janela(s)", ws.name, ws.windows),
            on_click = function()
                Zenith.dispatch("workspace", target)
            end,
            children = { indicator },
        }))
    end

    return Common.frame("zenith_workspaces_widget", props, {
        gap = if style == "numbers" then 2 else 4,
        children = children,
        on_right_click = "popup:toggle:Expose",
        on_scroll_up = if scroll_switch then function() Zenith.dispatch("workspace", "e-1") end else nil,
        on_scroll_down = if scroll_switch then function() Zenith.dispatch("workspace", "e+1") end else nil,
    })
end

return Workspaces
