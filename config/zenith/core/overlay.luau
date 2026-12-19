--!strict
-- Zenith Desktop Shell — Primitivas dos overlays (dropdowns, OSD, menus)
-- Janela layer-shell ancorada do lado da barra (bar.position) logo abaixo/acima dela, com cartão padrão.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Widgets = Zenith.import("bar/widgets")
local Formats = Zenith.import("bar/formats")

local Overlay = {}

-- Mapeamento de overlays de dropdown para seus widgets correspondentes na barra
local OVERLAY_TO_WIDGET: { [string]: string } = {
    audio = "volume",
    network = "network",
    bluetooth = "bluetooth",
    media = "media",
    calendar = "clock",
    battery = "battery",
    power = "power",
    notifications = "notifications",
    clipboard = "clipboard",
}
Overlay.OVERLAY_TO_WIDGET = OVERLAY_TO_WIDGET

export type WindowOpts = {
    side: string?, -- nil (centro) | "left" | "right"
    width: number,
    height: number,
    layer: string?,
    keyboard: string?,
    auto_close_ms: number?,
    gap: number?,
    focus: string?, -- id do TextInput focado ao abrir
    overlay_name: string?, -- nome do overlay para alinhamento automático
    border_radius: number?,
    gradient: any?,
}

-- Distância da borda da tela: altura + margens da barra (mesma conta do engine) + respiro
local function bar_offset(gap: number): number
    local preset_id = Store.get("bar.format_preset", "split_islands")
    local geom = Formats.get(preset_id).geometry
    local h = tonumber(Store.get("bar.geometry.height", geom.height or 36)) or (geom.height or 36)
    local mt = tonumber(Store.get("bar.geometry.margin_top", geom.margin_top or 0)) or (geom.margin_top or 0)
    local mb = tonumber(Store.get("bar.geometry.margin_bottom", geom.margin_bottom or 0)) or (geom.margin_bottom or 0)
    return h + mt + mb + gap
end

local current_overlay: string? = nil

-- Resolve a seção de alinhamento quando overlays.position_mode = "auto"
local function resolve_side(side: string?, overlay_name: string?): string?
    local mode = tostring(Store.get("overlays.position_mode", "fixed") or "fixed")
    if mode ~= "auto" then
        return if side == "center" then nil else side
    end

    local target = overlay_name or current_overlay
    if not target then
        return if side == "center" then nil else side
    end

    local key = string.lower(target)
    local widget_id = OVERLAY_TO_WIDGET[key] or key
    local def = Widgets.get(widget_id)
    if not def then
        return if side == "center" then nil else side
    end

    local _, pos, _ = Widgets.placement(def)
    if pos == "left" or pos == "right" then
        return pos
    elseif pos == "center" then
        return nil
    end

    return if side == "center" then nil else side
end

-- Âncora + margens do lado da barra (rodapé quando bar.position = "bottom")
-- Em overlays.position_mode = "auto", alinha à seção do widget de origem se houver
function Overlay.placement(side: string?, gap: number?, overlay_name: string?): (string, { [string]: number })
    local target_name = overlay_name
    local requested_side = side
    if target_name == nil and requested_side ~= nil and requested_side ~= "left" and requested_side ~= "center" and requested_side ~= "right" then
        target_name = requested_side
        requested_side = nil
    end

    local effective_side = resolve_side(requested_side, target_name)
    local is_bottom = Store.get("bar.position", "top") == "bottom"
    local edge = if is_bottom then "bottom" else "top"
    local margin: { [string]: number } = {}
    local default_gap = math.max(0, math.min(24, tonumber(Store.get("overlays.geometry.gap", 6)) or 6))
    margin[edge] = bar_offset(if gap ~= nil then gap else default_gap)
    if effective_side then
        local side_margin = math.max(4, math.min(32, tonumber(Store.get("overlays.geometry.margin_side", 12)) or 12))
        margin[effective_side] = side_margin
    end
    return if effective_side then edge .. " " .. effective_side else edge, margin
end

-- Escala de toda a interface dos overlays (appearance.uiScale, 0,75–1,5): o engine amplia a
-- superfície e as caixas depois do layout (o Luau continua em px lógicos)
function Overlay.ui_scale(): number
    local s = tonumber(Store.get("appearance.uiScale", 1.0)) or 1.0
    return math.max(0.75, math.min(1.5, s))
end

-- Prévia: as Configurações renderizam o cartão do overlay dentro da página (sem Zenith.Window).
-- Cada overlay registra o construtor; Overlay.preview(nome) importa o arquivo se preciso e o chama
-- com Overlay.is_preview() = true (overlays podem usar dados de amostra).
local builders: { [string]: () -> any } = {}
local preview_depth = 0

function Overlay.register(name: string, builder: () -> any)
    current_overlay = name
    local wrapped = function()
        local prev = current_overlay
        current_overlay = name
        local ok, res = pcall(builder)
        current_overlay = prev
        if ok then
            return res
        else
            error(res)
        end
    end
    builders[string.lower(name)] = wrapped
end

function Overlay.is_preview(): boolean
    return preview_depth > 0
end

function Overlay.preview(name: string): any
    local key = string.lower(name)
    if not builders[key] then
        pcall(Zenith.import, "overlays/" .. name)
    end
    local builder = builders[key]
    if not builder then
        return nil
    end
    preview_depth += 1
    local prev = current_overlay
    current_overlay = name
    local ok, node = pcall(builder)
    current_overlay = prev
    preview_depth -= 1
    return if ok then node else nil
end

function Overlay.window(opts: WindowOpts, children: { any })
    local is_preview = preview_depth > 0
    local low_power = Store.get("appearance.low_power", false) == true
    local glass_opacity = if low_power
        then 1.0
        else math.max(0.2, math.min(1.0, tonumber(Store.get("appearance.glass_opacity", 0.78)) or 0.78))
    local border_opacity = math.max(0.0, math.min(1.0, tonumber(Store.get("appearance.border_opacity", 0.35)) or 0.35))
    local card = Zenith.Box({
        direction = "column",
        gap = 10,
        width = opts.width,
        height = opts.height,
        max_width = if is_preview then "100%" else nil,
        overflow = if is_preview then "hidden" else nil,
        padding = 14,
        -- Vidro configurável por appearance.glass_opacity (sólido quando appearance.low_power == true)
        background = Theme.alpha(Theme.surface_container_high, glass_opacity),
        -- Vidro iluminado de cima (o blur vem do Hyprland); borda configurável por appearance.border_opacity
        gradient = Theme.gradient("glass"),
        inner_highlight = Theme.specular,
        border_width = 1,
        border_color = Theme.alpha(Theme.primary, border_opacity),
        border_radius = Theme.radius.popup,
        children = children,
    })
    if Theme.surface_style == "matte_velvet" then
        card.background = Theme.alpha(Theme.background, if low_power then 1.0 else 0.96)
        card.gradient = nil
        card.inner_highlight = nil
        card.border_color = Theme.alpha(Theme.border, 0.62)
    end
    if opts.border_radius ~= nil then
        card.border_radius = opts.border_radius
    end
    if opts.gradient ~= nil then
        card.gradient = opts.gradient
    end
    if preview_depth > 0 then
        return card
    end
    local target_overlay = opts.overlay_name or current_overlay
    current_overlay = nil
    local anchor, margin = Overlay.placement(opts.side, opts.gap, target_overlay)
    return Zenith.Window({
        anchor = anchor,
        margins = margin,
        width = opts.width,
        height = opts.height,
        layer = (opts.layer or "overlay") :: any,
        keyboard = (opts.keyboard or "on_demand") :: any,
        auto_close_ms = opts.auto_close_ms,
        focus = opts.focus,
        ui_scale = Overlay.ui_scale(),
        children = { card },
    } :: any)
end

-- Ícone em selo tonal (mesma identidade do cabeçalho das Configurações)
function Overlay.badge(icon: string, size: number?)
    local s = size or 30
    if Theme.surface_style == "matte_velvet" then
        return Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            width = s,
            height = s,
            flex_shrink = 0,
            background = Theme.primary_container,
            border_width = 1,
            border_color = Theme.alpha(Theme.primary, 0.55),
            border_radius = Theme.radius.lg,
            children = {
                Icons.resolve(icon, math.floor(s * 0.54 + 0.5), Theme.primary),
            },
        })
    end
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = s,
        height = s,
        flex_shrink = 0,
        -- Assinatura da shell: bloco de ícone em aurora cheio, ícone em contraste, brilho suave
        background = Theme.primary,
        gradient = Theme.gradient("accent"),
        shadow = Theme.glow(nil, 0.35),
        border_radius = Theme.radius.md,
        children = {
            Icons.resolve(icon, math.floor(s * 0.54 + 0.5), Theme.on_primary),
        },
    })
end

-- Selo de TEXTO em pílula ("WS 2", "1280×720", contadores). `Overlay.badge` é bloco de ÍCONE
-- (30 px): com texto ele virava um bloco grande destoando do resto.
function Overlay.chip(text: string, accent: boolean?)
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        flex_shrink = 0,
        height = 20,
        padding = { horizontal = Theme.space.sm },
        background = if accent then Theme.primary_container else Theme.surface_container_high,
        gradient = if accent then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = if accent then Theme.alpha(Theme.primary, 0.45) else Theme.hairline,
        border_radius = Theme.radius.full,
        children = {
            Zenith.Text({ text = text, font_size = Theme.font.caption, font_weight = "semibold", color = if accent then Theme.primary else Theme.text_muted }),
        },
    })
end

function Overlay.title(icon: string, text: string, subtitle: string?, show_close: boolean?)
    local has_sub = subtitle ~= nil and subtitle ~= ""
    local lines: { any } = {
        Zenith.Text({ text = text, font_family = "Inter Display", font_size = Theme.font.title, font_weight = "bold", letter_spacing = -0.015, color = Theme.text }),
    }
    if has_sub then
        table.insert(lines, Zenith.Text({ text = subtitle :: string, font_size = Theme.font.caption, color = Theme.text_muted }))
    end
    local title_children: { any } = {
        Overlay.badge(icon),
        Zenith.Box({ direction = "column", gap = if has_sub then 1 else 0, flex_grow = 1, children = lines }),
    }
    if show_close then
        table.insert(title_children, Overlay.icon_button("btn_overlay_close", "󰅖", "popup:close", "Fechar"))
    end
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        children = title_children,
    })
end

-- Rótulo de grupo dentro do overlay ("Dispositivo de saída", "Perfil de energia")
-- string.upper só cobre ASCII: acentos do português mapeados à parte (UTF-8)
local UPPER_PT: { [string]: string } = {
    ["á"] = "Á", ["à"] = "À", ["â"] = "Â", ["ã"] = "Ã", ["é"] = "É", ["ê"] = "Ê",
    ["í"] = "Í", ["ó"] = "Ó", ["ô"] = "Ô", ["õ"] = "Õ", ["ú"] = "Ú", ["ç"] = "Ç",
}

function Overlay.label(text: string)
    text = (string.gsub(string.upper(text), "\195[\128-\191]", function(c: string): string
        return UPPER_PT[c] or c
    end))
    local node = Zenith.Text({ text = text, font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted })
    node.letter_spacing = 0.06
    return node
end

-- Item de lista em cartão (notificações, clipboard); `highlight` pinta a borda (urgência)
export type ItemOpts = { on_click: any?, highlight: string?, height: number?, selected: boolean?, subtitle: string? }

local function is_empty_text(node: any): boolean
    if type(node) ~= "table" or (node :: any).__type ~= "Text" then
        return false
    end
    local txt = (node :: any).text
    return txt == nil or (type(txt) == "string" and txt == "")
end

function Overlay.item(id: string, children: { any }, opts: ItemOpts?)
    local o: ItemOpts = opts or ({} :: any)
    local is_selected = o.selected == true
    local elev = Theme.elevation(2)
    local items: { any } = {}
    for i = 1, #children do
        local child = children[i]
        if child ~= nil and not is_empty_text(child) then
            table.insert(items, child)
        end
    end
    if o.subtitle ~= nil and o.subtitle ~= "" then
        table.insert(items, Zenith.Text({ text = o.subtitle, font_size = Theme.font.caption, color = Theme.text_muted }))
    end
    return Zenith.Box({
        id = id,
        direction = "column",
        justify_content = "center",
        gap = if #items > 1 then 2 else 0,
        width = "100%",
        height = o.height,
        flex_shrink = 0,
        padding = { horizontal = 12, vertical = 6 },
        background = if is_selected then Theme.primary_container else elev.background,
        gradient = if is_selected then Theme.gradient("soft") else nil,
        border_width = 1,
        border_color = o.highlight or (if is_selected then Theme.primary else elev.border_color),
        hover_border_color = if is_selected or o.highlight then nil elseif o.on_click then Theme.alpha(Theme.outline, 0.42) else nil,
        border_radius = Theme.radius.md,
        hover_background = if is_selected then nil elseif o.on_click then Theme.hover else nil,
        cursor = if o.on_click then "pointer" else nil,
        on_click = o.on_click,
        children = items,
    })
end

-- Lista rolável que ocupa o resto do cartão (notificações, clipboard): rolagem própria por scroll_id
function Overlay.list(id: string, children: { any })
    return Zenith.Box({
        id = id,
        direction = "column",
        gap = 8,
        width = "100%",
        flex_grow = 1,
        flex_basis = 0,
        min_height = 0,
        overflow = "scroll",
        scroll_id = id,
        children = children,
    })
end

-- Botão só de ícone (dispensar, excluir, limpar campo): discreto até o hover
function Overlay.icon_button(id: string, icon: string, on_click: any, tooltip: string?)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = 26,
        height = 26,
        flex_shrink = 0,
        border_radius = Theme.radius.md,
        border_width = 1,
        border_color = "transparent",
        hover_border_color = Theme.hairline,
        hover_background = Theme.hover,
        cursor = "pointer",
        tooltip = tooltip,
        on_click = on_click,
        children = { Icons.resolve(icon, 14, Theme.text_muted) },
    })
end

-- Campo de busca do overlay: filtra pelo valor em `key` (estado ephemeral:, some ao reiniciar)
function Overlay.search(id: string, key: string, placeholder: string, on_submit: ((string) -> ())?)
    local query = tostring(Store.get(key, "") or "")
    local children: { any } = {
        Icons.node("search", 15, if query ~= "" then Theme.primary else Theme.text_muted),
        Zenith.TextInput({
            id = id,
            placeholder = placeholder,
            text = query,
            font_size = Theme.font.body,
            color = Theme.text,
            placeholder_color = Theme.text_muted,
            accent_color = Theme.alpha(Theme.primary, 0),
            flex_grow = 1,
            height = 26,
            on_change = function(text: string)
                Store.set(key, text)
            end,
            on_submit = on_submit,
        } :: any),
    }
    if query ~= "" then
        table.insert(children, Overlay.icon_button(id .. "_clear", "󰅖", function()
            Store.set(key, "")
        end, "Limpar"))
    end
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 8,
        width = "100%",
        height = 34,
        flex_shrink = 0,
        padding = { horizontal = 10, vertical = 4 },
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = if query ~= "" then Theme.alpha(Theme.primary, 0.7) else Theme.hairline,
        border_radius = Theme.radius.md,
        hover_border_color = if query ~= "" then Theme.primary else Theme.alpha(Theme.outline, 0.45),
        children = children,
    })
end

-- Estado vazio: ícone grande esmaecido + linha opcional
function Overlay.empty(icon: string, text: string?, subtitle: string?)
    local children: { any } = {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            width = 44,
            height = 44,
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.full,
            children = {
                Icons.resolve(icon, Theme.font.display, Theme.text_muted),
            },
        }),
    }
    if text ~= nil and text ~= "" then
        table.insert(children, Zenith.Text({ text = text, font_size = Theme.font.label, color = Theme.text_muted }))
    end
    if subtitle ~= nil and subtitle ~= "" then
        table.insert(children, Zenith.Text({ text = subtitle, font_size = Theme.font.caption, color = Theme.text_muted }))
    end
    local box = Zenith.Box({
        direction = "column",
        align_items = "center",
        justify_content = "center",
        gap = Theme.space.sm,
        width = "100%",
        flex_grow = 1,
        children = children,
    })
    if #children <= 1 then
        (box :: any).gap = 0
    end
    return box
end

-- Botão de ação (string do engine ou callback Luau)
-- accent: selecionado/ativo (tonal) • danger: destrutivo (só o ícone em vermelho, para não gritar)
-- • danger + accent: armado para confirmar (preenchido em vermelho)
-- grow: colunas iguais na linha; natural (com grow): cresce a partir da largura do rótulo (linhas
-- com rótulos de tamanhos bem diferentes que, somados, cabem — "Desconectar | Esquecer | QR Code")
export type ButtonOpts = { accent: boolean?, danger: boolean?, grow: boolean?, natural: boolean? }

function Overlay.button(id: string, icon: string, label: string, on_click: any, opts: ButtonOpts?)
    local o: ButtonOpts = opts or ({} :: any)
    local armed = o.danger == true and o.accent == true
    local fg = if armed then Theme.background elseif o.accent then Theme.primary else Theme.text
    local icon_fg = if armed then fg elseif o.danger then Theme.error elseif o.accent then Theme.primary else Theme.text_muted
    -- Inativo = superfície com contorno sutil; ativo = véu do destaque + contorno e texto no destaque
    -- (um único "ligado" legível num relance em toda a shell)
    local bg = if armed then Theme.error elseif o.accent then Theme.primary_container else Theme.surface_variant
    local border = if armed then Theme.error
        elseif o.accent then Theme.alpha(Theme.primary, 0.6)
        elseif o.danger then Theme.alpha(Theme.error, 0.5)
        else Theme.hairline
    local content: { any } = { Icons.resolve(icon, 15, icon_fg) }
    if label ~= "" then
        -- truncate: linha de botões nunca transborda a janela (rótulo vira "…" antes)
        table.insert(content, Zenith.Text({ text = label, font_size = Theme.font.body, font_weight = if o.accent then "semibold" else "medium", color = fg, truncate = true }))
    end
    local is_velvet = Theme.surface_style == "matte_velvet"
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = Theme.space.xs,
        flex_grow = if o.grow then 1 else nil,
        flex_basis = if o.grow and not o.natural then 0 else nil, -- colunas iguais numa linha (grade uniforme)
        min_width = if o.grow then 0 else nil, -- pode encolher abaixo do rótulo (que trunca)
        height = Theme.control.height,
        padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
        background = bg,
        gradient = if armed or is_velvet then nil elseif o.accent then Theme.gradient("soft") elseif o.danger then nil else Theme.gradient("control"),
        inner_highlight = if armed or o.danger or is_velvet then nil else Theme.alpha(Theme.text, if Theme.is_dark then 0.06 else 0.35),
        border_width = 1,
        border_color = border,
        border_radius = Theme.control.radius,
        hover_background = if armed or o.accent then nil elseif o.danger then Theme.alpha(Theme.error, 0.12) else Theme.surface_container_high,
        pressed_background = if armed then nil elseif o.danger then Theme.alpha(Theme.error, 0.20) elseif o.accent then Theme.alpha(Theme.primary, if Theme.is_dark then 0.28 else 0.24) else Theme.alpha(Theme.text, if Theme.is_dark then 0.14 else 0.12),
        hover_border_color = if armed then nil elseif o.accent then Theme.primary elseif o.danger then Theme.error else Theme.alpha(Theme.outline, 0.4),
        cursor = "pointer",
        on_click = on_click,
        children = content,
    })
end

-- Barra de progresso horizontal (volume/brilho no OSD e no mixer): trilho em pílula de 6 px.
-- `width` nil = fluida (ocupa o pai; o preenchimento é porcentagem), para o trilho crescer até o valor.
function Overlay.meter(percent: number, width: number?, color: string?)
    local p = math.max(0, math.min(100, percent))
    local fill: any = if width then math.max(0, math.floor(width * p / 100)) else string.format("%d%%", math.floor(p + 0.5))
    return Zenith.Box({
        direction = "row",
        width = width or "100%",
        height = 6,
        background = Theme.surface_container_high,
        border_radius = Theme.radius.full,
        children = {
            Zenith.Box({
                width = fill,
                height = 6,
                background = color or Theme.primary,
                -- Destaque padrão vira aurora; cores semânticas (aviso/erro/brilho) ficam chapadas
                gradient = if color == nil or color == Theme.primary then Theme.gradient("accent") else nil,
                border_radius = Theme.radius.full,
            }),
        },
    })
end

return Overlay
