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
    focus: string?, -- id do TextInput focado ao abrir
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
        focus = opts.focus,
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
                border_radius = Theme.radius.xl,
                children = children,
            }),
        },
    } :: any)
end

-- Ícone em selo tonal (mesma identidade do cabeçalho das Configurações)
function Overlay.badge(icon: string, size: number?)
    local s = size or 30
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = s,
        height = s,
        flex_shrink = 0,
        background = Theme.primary_container,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Text({ text = icon, font_size = math.floor(s * 0.5 + 0.5), color = Theme.primary }),
        },
    })
end

function Overlay.title(icon: string, text: string, subtitle: string?)
    local lines: { any } = {
        Zenith.Text({ text = text, font_size = Theme.font.title, font_weight = "bold", color = Theme.text }),
    }
    if subtitle then
        table.insert(lines, Zenith.Text({ text = subtitle, font_size = Theme.font.caption, color = Theme.text_muted }))
    end
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        children = {
            Overlay.badge(icon),
            Zenith.Box({ direction = "column", gap = 1, flex_grow = 1, children = lines }),
        },
    })
end

-- Rótulo de grupo dentro do overlay ("Dispositivo de saída", "Perfil de energia")
function Overlay.label(text: string)
    return Zenith.Text({ text = text, font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted })
end

-- Item de lista em cartão (notificações, clipboard); `highlight` pinta a borda (urgência)
export type ItemOpts = { on_click: any?, highlight: string?, height: number? }

function Overlay.item(id: string, children: { any }, opts: ItemOpts?)
    local o: ItemOpts = opts or ({} :: any)
    return Zenith.Box({
        id = id,
        direction = "column",
        justify_content = "center",
        gap = 2,
        width = "100%",
        height = o.height,
        padding = { horizontal = 12, vertical = 6 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = o.highlight or Theme.border,
        border_radius = Theme.radius.md,
        hover_background = if o.on_click then Theme.surface_container_high else nil,
        cursor = if o.on_click then "pointer" else nil,
        on_click = o.on_click,
        children = children,
    })
end

-- Estado vazio: ícone grande esmaecido + uma linha de explicação
function Overlay.empty(icon: string, text: string)
    return Zenith.Box({
        direction = "column",
        align_items = "center",
        justify_content = "center",
        gap = 4,
        width = "100%",
        flex_grow = 1,
        children = {
            Zenith.Text({ text = icon, font_size = 22, color = Theme.border }),
            Zenith.Text({ text = text, font_size = Theme.font.label, color = Theme.text_muted }),
        },
    })
end

-- Botão de ação (string do engine ou callback Luau)
-- accent: selecionado/ativo (tonal) • danger: destrutivo (só o ícone em vermelho, para não gritar)
-- • danger + accent: armado para confirmar (preenchido em vermelho)
export type ButtonOpts = { accent: boolean?, danger: boolean?, grow: boolean? }

function Overlay.button(id: string, icon: string, label: string, on_click: any, opts: ButtonOpts?)
    local o: ButtonOpts = opts or ({} :: any)
    local armed = o.danger == true and o.accent == true
    local fg = if armed then Theme.background elseif o.accent then Theme.primary else Theme.text
    local icon_fg = if armed then fg elseif o.danger then Theme.error elseif o.accent then Theme.primary else Theme.text_muted
    local bg = if armed then Theme.error elseif o.accent then Theme.primary_container else Theme.surface_variant
    local border = if armed then Theme.error elseif o.accent then Theme.primary else Theme.border
    local content: { any } = { Zenith.Text({ text = icon, font_size = 14, color = icon_fg }) }
    if label ~= "" then
        table.insert(content, Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = "bold", color = fg }))
    end
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = 6,
        flex_grow = if o.grow then 1 else nil,
        height = 34,
        padding = { horizontal = 10, vertical = 4 },
        background = bg,
        border_width = 1,
        border_color = border,
        border_radius = Theme.radius.md,
        hover_background = if armed or o.accent then nil else Theme.surface_container_high,
        hover_border_color = if armed then nil elseif o.accent then Theme.primary else Theme.outline,
        cursor = "pointer",
        on_click = on_click,
        children = content,
    })
end

-- Barra de progresso horizontal (volume/brilho no OSD e no mixer)
function Overlay.meter(percent: number, width: number, color: string?)
    local p = math.max(0, math.min(100, percent))
    return Zenith.Box({
        direction = "row",
        width = width,
        height = 8,
        background = Theme.surface_container_high,
        border_radius = Theme.radius.xs,
        children = {
            Zenith.Box({ width = math.max(0, math.floor(width * p / 100)), height = 8, background = color or Theme.primary, border_radius = Theme.radius.xs }),
        },
    })
end

return Overlay
