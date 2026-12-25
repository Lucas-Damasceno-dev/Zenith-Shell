--!strict
-- Zenith Desktop Shell — Primitivas compartilhadas pelos widgets da barra
-- Moldura (fundo/borda/padding conforme styling_scope), estado oculto e leitura segura de serviços.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Actions = Zenith.import("core/actions")

export type BarWidgetProps = {
    compact: boolean?,
    widget_bg: boolean?,
    height: (number | string)?,
}

export type FrameOpts = {
    children: { any },
    tooltip: string?,
    on_click: any?,
    on_right_click: any?,
    on_middle_click: any?,
    on_scroll_up: any?,
    on_scroll_down: any?,
    gap: number?,
    active: boolean?,
}

local Common = {}

-- Escala de render da barra inteira (miniatura da prévia); 1 na barra de verdade
local render_scale = 1.0

function Common.set_scale(s: number)
    render_scale = math.max(0.3, math.min(1, tonumber(s) or 1))
end

-- Px escalado (paddings, gaps e tamanhos fixos dos widgets)
function Common.px(v: number): number
    return if render_scale == 1 then v else math.max(1, math.floor(v * render_scale + 0.5))
end

-- Widget desativado/indisponível: ocupa zero pixels sem quebrar o layout do cluster
function Common.hidden(id: string)
    return Zenith.Box({ id = id, direction = "row", width = 0, height = 0, children = {} })
end

-- Resolve compact/widget_bg: props do orquestrador têm prioridade sobre o Store
function Common.style(props: BarWidgetProps?): (boolean, boolean)
    local compact = if props and props.compact ~= nil then props.compact else Store.get("bar.styling_scope.compact_mode", false)
    local widget_bg = if props and props.widget_bg ~= nil then props.widget_bg else Store.get("bar.styling_scope.widget_background", false)
    return compact, widget_bg
end

-- appearance.fontSizeScale (0.75–1.5) escala texto e ícones de todos os widgets da barra
local function font_scale(): number
    local scale = tonumber(Store.get("appearance.fontSizeScale", 1.0)) or 1.0
    return math.max(0.75, math.min(1.5, scale))
end

function Common.icon_size(compact: boolean): number
    return math.floor((if compact then 11 else 13) * font_scale() * render_scale + 0.5)
end

-- Tamanho calibrado para ícones vetoriais SVG Rounded 2.0px (nítidos em 1366x768@1x)
function Common.svg_icon_size(compact: boolean): number
    return math.floor((if compact then 13 else 15) * font_scale() * render_scale + 0.5)
end

-- Cor do ícone de identidade de um widget (relógio, volume, rede...): neutra por padrão, para que
-- o destaque fique só para ESTADO (workspace ativo, mídia tocando, alerta). `bar.icon_tint = "accent"`
-- volta ao visual com todos os ícones no destaque.
function Common.icon_color(): string
    return if Store.get("bar.icon_tint", "muted") == "accent" then Theme.primary else Theme.text_muted
end

function Common.text_size(compact: boolean): number
    return math.floor((if compact then 10 else 11) * font_scale() * render_scale + 0.5)
end

-- Cache efêmero por passe de render da barra (`begin_frame`/`end_frame`): evita chamar o mesmo
-- serviço FFI e alocar tabelas Lua 2–6× no mesmo frame entre `Registry.signature` e os 28 widgets.
local frame_cache: { [string]: any }? = nil
local NIL_SENTINEL = {}

function Common.begin_frame()
    frame_cache = {}
end

function Common.end_frame()
    frame_cache = nil
end

-- Chama um serviço do engine sem nunca propagar erro para a árvore da barra
function Common.service(name: string, ...: any): any
    local cache = frame_cache
    local no_args = select("#", ...) == 0
    if cache and no_args then
        local hit = cache[name]
        if hit ~= nil then
            return if hit == NIL_SENTINEL then nil else hit
        end
    end
    local services = (Zenith :: any).Services
    if not services or type(services[name]) ~= "function" then
        return nil
    end
    local ok, res = pcall(services[name], ...)
    if ok then
        if cache and no_args and name ~= "time" then
            cache[name] = if res == nil then NIL_SENTINEL else res
        end
        return res
    end
    return nil
end

-- Divisória vertical entre grupos de um widget (hora | data, CPU | RAM)
function Common.separator(id: string, compact: boolean)
    return Zenith.Box({
        id = id,
        width = 1,
        height = Common.px(if compact then 8 else 10),
        background = Theme.alpha(Theme.outline, 0.35), -- divisória discreta (era a borda cheia)
        children = {},
    })
end

-- Ação efetiva de um gatilho: override do usuário (core/actions) > padrão do widget
local function pick_action(widget_id: string?, trigger: string, fallback: any): any
    if not widget_id then
        return fallback
    end
    local override = Actions.resolve(widget_id, trigger)
    if override == false then
        return nil
    end
    return if override ~= nil then override else fallback
end

-- Tooltip da barra desativada por padrão (`bar.tooltips = false`); pode ser reativada via
-- `bar.tooltips = true` e filtrada por widget via `bar.<id>.style.tooltip`.
function Common.tooltip(widget_id: string?, text: string?): string?
    if Store.get("bar.tooltips", false) ~= true then
        return nil
    end
    if widget_id and Store.get("bar." .. widget_id .. ".style.tooltip", true) == false then
        return nil
    end
    return text
end

-- Moldura única de todo widget da barra: padding, raio e fundo (bento) iguais para todos.
-- Overrides por widget (id raiz "zenith_<id>_widget"): bar.<id>.style.background = auto|on|off,
-- bar.<id>.style.tooltip (bool, quando bar.tooltips = true) e bar.<id>.actions.* (core/actions)
function Common.frame(id: string, props: BarWidgetProps?, opts: FrameOpts)
    local compact, widget_bg = Common.style(props)
    local active = opts.active == true
    local widget_id = string.match(id, "^zenith_(.+)_widget$")
    if widget_id then
        local bg_mode = Store.get("bar." .. widget_id .. ".style.background", "auto")
        if bg_mode == "on" then
            widget_bg = true
        elseif bg_mode == "off" then
            widget_bg = false
        end
    end
    local pad = {
        horizontal = Common.px(if widget_bg or active then (if compact then 8 else 10) else (if compact then 4 else 6)),
        vertical = Common.px(if compact then 2 else 4),
    }
    local gap = Common.px(opts.gap or (if compact then 4 else 6))
    local resolved_tooltip = Common.tooltip(widget_id, opts.tooltip)
    local on_click = pick_action(widget_id, "click", opts.on_click)
    local on_right_click = pick_action(widget_id, "right_click", opts.on_right_click or "popup:toggle:Settings")
    local on_middle_click = pick_action(widget_id, "middle_click", opts.on_middle_click)
    if active then
        return Zenith.Box({
            id = id,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = gap,
            padding = pad,
            background = Theme.alpha(Theme.primary_container, if Theme.is_dark then 0.28 else 0.26),
            inner_highlight = Theme.specular,
            hover_background = Theme.alpha(Theme.primary_container, if Theme.is_dark then 0.40 else 0.38),
            border_width = 1,
            border_color = Theme.alpha(Theme.primary, if Theme.is_dark then 0.36 else 0.42),
            hover_border_color = Theme.alpha(Theme.primary, if Theme.is_dark then 0.50 else 0.56),
            border_radius = Theme.radius.full,
            cursor = "pointer",
            tooltip = resolved_tooltip,
            on_click = on_click,
            on_right_click = on_right_click,
            on_middle_click = on_middle_click,
            on_scroll_up = opts.on_scroll_up,
            on_scroll_down = opts.on_scroll_down,
            children = opts.children,
        })
    end
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = gap,
        padding = pad,
        background = if widget_bg then Theme.alpha(Theme.surface_container_low, 0.42) else "transparent",
        gradient = if widget_bg and Theme.surface_style ~= "matte_velvet" then Theme.gradient("control") else nil,
        inner_highlight = if widget_bg then Theme.specular else nil,
        hover_background = if widget_bg then Theme.surface_container_high else Theme.hover,
        border_width = 0,
        border_color = if widget_bg then Theme.hairline else "transparent",
        hover_border_color = if widget_bg then Theme.alpha(Theme.outline, 0.42) else nil,
        border_radius = if widget_bg then Theme.radius.full else Theme.radius.sm,
        cursor = "pointer",
        tooltip = resolved_tooltip,
        on_click = on_click,
        on_right_click = on_right_click,
        on_middle_click = on_middle_click,
        on_scroll_up = opts.on_scroll_up,
        on_scroll_down = opts.on_scroll_down,
        children = opts.children,
    })
end

-- Selo de contagem / indicador (badge de notificações, clipboard, usb, privacidade - paridade PillWidget QS)
function Common.badge(id: string, text: string, color: string?)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        min_width = Common.px(14),
        height = Common.px(14),
        padding = { horizontal = Common.px(4), vertical = 0 },
        border_radius = Common.px(7),
        background = color or Theme.error,
        gradient = Theme.gradient_for(color or Theme.error),
        children = {
            Zenith.Text({
                text = text,
                font_family = Theme.mono,
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = Theme.on_primary,
            }),
        },
    })
end

return Common
