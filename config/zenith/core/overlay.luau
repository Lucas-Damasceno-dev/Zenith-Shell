--!strict
-- Zenith Desktop Shell — Primitivas dos overlays (dropdowns, OSD, menus)
-- Janela layer-shell ancorada do lado da barra (bar.position) logo abaixo/acima dela, com cartão padrão.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")

local Overlay = {}

export type WindowOpts = {
    side: string?, -- nil (centro) | "left" | "right"
    width: number,
    height: number,
    keyboard: string?,
    auto_close_ms: number?,
    gap: number?,
}

-- Distância da borda da tela: altura + margens da barra (mesma conta do engine) + respiro
local function bar_offset(gap: number): number
    local h = tonumber(Store.get("bar.geometry.height", 36)) or 36
    local mt = tonumber(Store.get("bar.geometry.margin_top", 0)) or 0
    local mb = tonumber(Store.get("bar.geometry.margin_bottom", 0)) or 0
    return h + mt + mb + gap
end

-- Âncora + margens do lado da barra (rodapé quando bar.position = "bottom")
function Overlay.placement(side: string?, gap: number?): (string, { [string]: number })
    local is_bottom = Store.get("bar.position", "top") == "bottom"
    local edge = if is_bottom then "bottom" else "top"
    local margin: { [string]: number } = {}
    margin[edge] = bar_offset(gap or 6)
    if side then
        margin[side] = 12
    end
    return if side then edge .. " " .. side else edge, margin
end

function Overlay.window(opts: WindowOpts, children: { any })
    local anchor, margin = Overlay.placement(opts.side, opts.gap)
    return Zenith.Window({
        anchor = anchor,
        margins = margin,
        width = opts.width,
        height = opts.height,
        layer = "overlay",
        keyboard = (opts.keyboard or "on_demand") :: any,
        auto_close_ms = opts.auto_close_ms,
        children = {
            Zenith.Box({
                direction = "column",
                gap = 10,
                width = opts.width,
                height = opts.height,
                padding = 14,
                background = Theme.background,
                border_width = 1,
                border_color = Theme.border,
                border_radius = 14,
                children = children,
            }),
        },
    } :: any)
end

function Overlay.title(icon: string, text: string, subtitle: string?)
    local children: { any } = {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 8,
            children = {
                Zenith.Text({ text = icon, font_size = 16, color = Theme.primary }),
                Zenith.Text({ text = text, font_size = 14, font_weight = "bold", color = Theme.text }),
            },
        }),
    }
    if subtitle then
        table.insert(children, Zenith.Text({ text = subtitle, font_size = 10, color = Theme.text_muted }))
    end
    return Zenith.Box({ direction = "column", gap = 2, width = "100%", children = children })
end

-- Botão de ação (string do engine ou callback Luau)
export type ButtonOpts = { accent: boolean?, danger: boolean?, grow: boolean? }

function Overlay.button(id: string, icon: string, label: string, on_click: any, opts: ButtonOpts?)
    local o: ButtonOpts = opts or ({} :: any)
    local fg = if o.danger then Theme.error elseif o.accent then Theme.primary else Theme.text
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = 6,
        flex_grow = if o.grow then 1 else nil,
        height = 34,
        padding = { horizontal = 10, vertical = 4 },
        background = if o.accent then Theme.primary_container else Theme.surface_variant,
        border_width = 1,
        border_color = if o.accent then Theme.primary elseif o.danger then Theme.error else Theme.border,
        border_radius = 8,
        cursor = "pointer",
        on_click = on_click,
        children = {
            Zenith.Text({ text = icon, font_size = 13, color = fg }),
            Zenith.Text({ text = label, font_size = 11, font_weight = "bold", color = fg }),
        },
    })
end

-- Barra de progresso horizontal (volume/brilho no OSD e no mixer)
function Overlay.meter(percent: number, width: number, color: string?)
    local p = math.max(0, math.min(100, percent))
    return Zenith.Box({
        direction = "row",
        width = width,
        height = 8,
        background = Theme.surface_variant,
        border_radius = 4,
        children = {
            Zenith.Box({ width = math.max(0, math.floor(width * p / 100)), height = 8, background = color or Theme.primary, border_radius = 4 }),
        },
    })
end

return Overlay
