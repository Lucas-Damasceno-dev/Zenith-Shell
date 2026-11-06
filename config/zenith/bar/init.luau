--!strict
-- Zenith Desktop Shell — Dynamic Status Bar Orchestrator
-- High-cohesion adaptive bar orchestrator for the 10 layout presets (continuous, floating, split_islands, etc.)

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Formats = Zenith.import("bar/formats")
local Widgets = Zenith.import("bar/widgets")

local function Bar(props: { preset_id: string? }?)
    local preset_id = if props and props.preset_id then props.preset_id else Store.get("bar.format_preset", "split_islands")
    local format_def = Formats.get(preset_id)
    local shape = format_def.shape or "bar"

    -- Bar Position (top vs bottom)
    local position = Store.get("bar.position", "top")
    local is_bottom = (position == "bottom")

    -- Resolve geometry: preset defaults with reactive overrides from Store
    local geom = format_def.geometry
    local height = Store.get("bar.geometry.height", geom.height)
    local margin_t = Store.get("bar.geometry.margin_top", geom.margin_top)
    local margin_b = Store.get("bar.geometry.margin_bottom", geom.margin_bottom)
    local margin_h = Store.get("bar.geometry.margin_horizontal", geom.margin_horizontal)
    local module_gap = Store.get("bar.geometry.module_gap", geom.module_gap)
    local radius_t = Store.get("bar.geometry.radius_top", geom.radius_top)
    local radius_b = Store.get("bar.geometry.radius_bottom", geom.radius_bottom)
    local border_w = Store.get("bar.geometry.border_width", geom.border_width)
    local pad_h = Store.get("bar.geometry.padding_horizontal", geom.padding_horizontal)
    local pad_v = Store.get("bar.geometry.padding_vertical", geom.padding_vertical)

    -- Margens espelhadas no rodapé: margin_top é sempre a borda externa (lado da tela).
    -- Total = height + margin_top + margin_bottom em ambas as posições (igual ao get_bar_height do engine).
    local resolved_margin_t = if is_bottom then margin_b else margin_t
    local resolved_margin_b = if is_bottom then margin_t else margin_b

    -- Formas coladas à borda (notch/flush/split_notches): a curva (radius_bottom) aponta para o centro da tela
    local flush_edge = shape == "notch" or shape == "flush" or shape == "split_notches"
    local resolved_radius = if flush_edge then (if is_bottom then radius_t else radius_b) else (if is_bottom then radius_b else radius_t)

    -- Resolve styling scope
    local scope = format_def.styling_scope
    local root_bg = Store.get("bar.styling_scope.root_background", scope.root_background)
    local section_bg = Store.get("bar.styling_scope.section_background", scope.section_background)
    local widget_bg = Store.get("bar.styling_scope.widget_background", scope.widget_background or false)
    local is_compact = Store.get("bar.styling_scope.compact_mode", scope.compact_mode)
    local auto_width_center = Store.get("bar.styling_scope.auto_width_center", scope.auto_width_center)
    local hide_center = Store.get("bar.styling_scope.hide_center", scope.hide_center or false)
    local asymmetric_left_bg = Store.get("bar.styling_scope.asymmetric_left_bg", scope.asymmetric_left_bg or false)

    -- Cluster visibility overrides
    local show_left = Store.get("bar.cluster_left_visible", true)
    local show_right = Store.get("bar.cluster_right_visible", true)
    local cluster_slots = math.max(1, math.min(6, Store.get("bar.cluster_slots", 3)))

    -- Guias de vaga (•—•) só na barra sem nenhum widget habilitado (clean slate): numa barra
    -- configurada, vaga vazia não desenha nada (os guias viravam ruído visual entre os widgets)
    local show_slot_guides = true
    for _, def in ipairs(Widgets.list) do
        if (Widgets.placement(def)) then
            show_slot_guides = false
            break
        end
    end

    -- Opacity & Border Color styling
    local opacity = math.max(0.0, math.min(1.0, Store.get("bar.opacity", 1.0)))
    local border_color_choice = Store.get("bar.border_color_type", "subtle")
    local custom_border_color = if border_color_choice == "accent" then Theme.primary
        elseif border_color_choice == "none" then "transparent"
        else Theme.border

    -- Strict hierarchy: if section_background or widget_background is true, root_bg is disabled to prevent double bars
    local effective_root_bg = if section_bg or widget_bg then false else root_bg
    local effective_root_border = if effective_root_bg then border_w else 0

    -- Borda reta colada à tela sem raio por canto no engine: a caixa cresce `radius` px para fora da
    -- superfície (margem negativa) e o compositor recorta os dois cantos arredondados do lado da tela.
    local function flush_extension(radius: number): (number, any, any)
        local r = math.max(0, radius)
        if is_bottom then
            return r, { bottom = -r }, { bottom = r }
        end
        return r, { top = -r }, { top = r }
    end

    local is_notch_preset = (shape == "split_notches")
    local ear_size = 14

    local function make_concave_ear(is_left: boolean)
        -- Tangential organic concave ear: SVG fillet tangent to roof and notch wall
        local fill_color = Theme.surface
        local stroke_color = custom_border_color
        local sw = if border_w > 0 then border_w else 1.0

        local path_fill = if is_left
            then string.format("M 0,0 A %d,%d 0 0,0 %d,%d L %d,0 Z", ear_size, ear_size, ear_size, ear_size, ear_size)
            else string.format("M 0,%d A %d,%d 0 0,0 %d,0 L 0,0 Z", ear_size, ear_size, ear_size, ear_size)
        local path_stroke = if is_left
            then string.format("M 0,0 A %d,%d 0 0,0 %d,%d", ear_size, ear_size, ear_size, ear_size)
            else string.format("M 0,%d A %d,%d 0 0,0 %d,0", ear_size, ear_size, ear_size, ear_size)

        local stroke_elem = if stroke_color and stroke_color ~= "transparent" and sw > 0
            then string.format('<path d="%s" fill="none" stroke="%s" stroke-width="%.1f" />', path_stroke, stroke_color, sw)
            else ""

        local svg = string.format(
            "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'><path d='%s' fill='%s' />%s</svg>",
            ear_size, ear_size, ear_size, ear_size, path_fill, fill_color, stroke_elem
        )

        return Zenith.Image({
            width = ear_size,
            height = ear_size,
            src = svg,
        })
    end

    -- Cluster builder respecting styling_scope (section_background / widget_background)
    local function make_cluster_container(id: string, has_bg: boolean, is_center: boolean, align: any)
        local base_bg = if has_bg then Theme.surface else "transparent"
        local bg_color = if has_bg and opacity < 1.0 then Theme.alpha(base_bg, opacity) else base_bg
        local b_width = if has_bg then (if border_w > 0 then border_w else 1) else 0
        local b_color = if has_bg then custom_border_color else "transparent"
        local c_radius = resolved_radius
        local c_pad_h = if has_bg then (if is_compact then 10 else 14) else 4
        local c_pad_v = if has_bg then (if is_compact then 2 else 4) else 2

        -- Elegant structural slot placeholders (renders 1 to 6 clean-slate slot guides)
        local slot_bg = if widget_bg then (if opacity < 1.0 then Theme.alpha(Theme.surface, opacity) else Theme.surface) else "transparent"
        local slot_bw = if widget_bg then 1 else 0
        local slot_bc = if widget_bg then custom_border_color else "transparent"

        -- Widgets do registro (bar/widgets) alocados em cada vaga desta seção; vários widgets na mesma vaga
        -- são montados em sequência na ordem do registro. Vaga vazia exibe o guia estrutural.
        local section_id = if is_center then "center" elseif id == "bar_cluster_left" then "left" else "right"
        local widget_props = { compact = is_compact, widget_bg = widget_bg, height = height }

        local slot_items = {}
        local visible = 0
        for s = 1, cluster_slots do
            local mounted = Widgets.render_at(section_id, s, widget_props)
            if #mounted > 0 then
                for _, node in ipairs(mounted) do
                    table.insert(slot_items, node)
                    -- Common.hidden (0×0) não conta: widget ocioso (mídia parada, sem bateria...)
                    if not (type(node) == "table" and node.width == 0 and node.height == 0) then
                        visible += 1
                    end
                end
            elseif show_slot_guides then
                visible += 1
                table.insert(slot_items, Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    gap = 3,
                    padding = { horizontal = if widget_bg then 6 else 3, vertical = if widget_bg then 3 else 1 },
                    background = slot_bg,
                    border_width = slot_bw,
                    border_color = slot_bc,
                    border_radius = if widget_bg then 6 else 0,
                    children = {
                        Zenith.Box({ width = 4, height = 4, background = Theme.border, border_radius = 2, opacity = 0.5 }),
                        Zenith.Box({ width = 12, height = 3, background = Theme.border, border_radius = 2, opacity = 0.35 }),
                        Zenith.Box({ width = 4, height = 4, background = Theme.border, border_radius = 2, opacity = 0.5 }),
                    },
                }))
            end
        end

        -- Seção sem nada visível não desenha ilha/fundo vazio
        if visible == 0 then
            return Zenith.Box({
                id = id .. "_container",
                direction = "row",
                width = 0,
                height = 0,
                children = { Zenith.Box({ id = id, direction = "row", width = 0, height = 0, children = slot_items }) },
            })
        end

        if is_notch_preset and has_bg then
            local core_box = Zenith.Box({
                id = id .. "_core",
                direction = "row",
                align_items = "center",
                justify_content = align,
                height = if has_bg then height else "100%",
                background = bg_color,
                border_width = b_width,
                border_color = b_color,
                border_radius = c_radius,
                padding = { horizontal = c_pad_h, vertical = c_pad_v },
                children = {
                    Zenith.Box({
                        id = id,
                        direction = "row",
                        align_items = "center",
                        gap = module_gap,
                        children = slot_items,
                    }),
                },
            })

            return Zenith.Box({
                id = id .. "_container",
                direction = "row",
                align_items = if is_bottom then "flex_end" else "flex_start",
                height = height,
                children = {
                    make_concave_ear(true),
                    core_box,
                    make_concave_ear(false),
                },
            })
        end

        return Zenith.Box({
            id = id .. "_container",
            direction = "row",
            align_items = "center",
            justify_content = align,
            height = if has_bg then height else "100%",
            background = bg_color,
            border_width = b_width,
            border_color = b_color,
            border_radius = c_radius,
            padding = { horizontal = c_pad_h, vertical = c_pad_v },
            on_right_click = "popup:toggle:Settings",
            children = {
                Zenith.Box({
                    id = id,
                    direction = "row",
                    align_items = "center",
                    gap = module_gap,
                    children = slot_items,
                }),
            },
        })
    end

    local left_cluster = if show_left then
        make_cluster_container("bar_cluster_left", section_bg or asymmetric_left_bg or widget_bg, false, "flex_start")
    else
        Zenith.Box({ id = "bar_cluster_left", direction = "row", width = 0, height = 0, children = {} })

    local center_cluster = if hide_center then
        Zenith.Box({ id = "bar_cluster_center", direction = "row", width = 0, height = 0, children = {} })
    else
        make_cluster_container("bar_cluster_center", section_bg or widget_bg, true, "center")

    local right_cluster = if show_right then
        make_cluster_container("bar_cluster_right", section_bg or widget_bg, false, "flex_end")
    else
        Zenith.Box({ id = "bar_cluster_right", direction = "row", width = 0, height = 0, children = {} })

    -- Laterais com o mesmo crescimento (flex_basis 0): o centro fica no centro da tela, e não no meio
    -- do espaço que sobra entre esquerda e direita (space_between deslocava o relógio). Sem `width = 0`:
    -- o mínimo continua sendo o conteúdo, então lateral larga empurra em vez de sobrepor.
    local function side(node: any, align: any)
        return Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = align,
            flex_grow = 1,
            flex_basis = 0,
            height = "100%",
            children = { node },
        })
    end
    local left_side = side(left_cluster, "flex_start")
    local right_side = side(right_cluster, "flex_end")

    -- Root styling
    local root_base_color = if effective_root_bg then Theme.surface else "transparent"
    local root_background_color = if effective_root_bg and opacity < 1.0 then Theme.alpha(root_base_color, opacity) else root_base_color
    local root_border_color = if effective_root_bg and effective_root_border > 0 then custom_border_color else "transparent"
    local root_border_width = effective_root_border
    local root_radius = if effective_root_bg then resolved_radius else 0

    -- Outer viewport wrapper: occupies 100% of LayerSurface without Taffy margin-overflow
    local total_layer_h = height + resolved_margin_t + resolved_margin_b

    if auto_width_center then
        -- Cápsula central (island, autohide_dock) ou notch colado à borda (notch_hugger)
        local is_notch = shape == "notch"
        local capsule_width = if is_notch then "46%" else nil
        local ext_h, ext_margin: any, ext_pad: any = 0, {}, {}
        if is_notch then
            ext_h, ext_margin, ext_pad = flush_extension(root_radius)
        end
        local capsule_pad_h = if pad_h > 0 then pad_h else 12
        local capsule_pad_v = if pad_v > 0 then pad_v else 2

        return Zenith.Box({
            id = "zenith_status_bar",
            direction = "row",
            align_items = "center",
            justify_content = "center",
            width = "100%",
            height = total_layer_h,
            background = "transparent",
            padding = {
                top = resolved_margin_t,
                bottom = resolved_margin_b,
                left = margin_h,
                right = margin_h,
            },
            on_right_click = "popup:toggle:Settings",
            children = {
                Zenith.Box({
                    id = "zenith_bar_inner_capsule",
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    gap = module_gap,
                    width = capsule_width,
                    height = height + ext_h,
                    margin = ext_margin,
                    background = root_background_color,
                    border_width = root_border_width,
                    border_color = root_border_color,
                    border_radius = root_radius,
                    padding = {
                        left = capsule_pad_h,
                        right = capsule_pad_h,
                        top = capsule_pad_v + (ext_pad.top or 0),
                        bottom = capsule_pad_v + (ext_pad.bottom or 0),
                    },
                    children = {
                        left_side,
                        center_cluster,
                        right_side,
                    },
                }),
            },
        })
    end

    local is_bezel_concave = (shape == "bezel_concave" or shape == "bezel_rails")
    local is_bezel_rails = (shape == "bezel_rails")
    local corner_scoop_size = 18

    local function make_bezel_corner(is_left: boolean)
        -- Tangential organic concave corner fillet extending bottom edge of continuous bar into vertical screen rail
        local fill_color = Theme.surface
        local stroke_color = custom_border_color
        local sw = if border_w > 0 then border_w else 1.0

        local path_fill, path_stroke
        if is_left then
            path_fill = string.format("M 0,0 L %d,0 A %d,%d 0 0,0 0,%d Z", corner_scoop_size, corner_scoop_size, corner_scoop_size, corner_scoop_size)
            path_stroke = string.format("M 0,%d A %d,%d 0 0,1 %d,0", corner_scoop_size, corner_scoop_size, corner_scoop_size, corner_scoop_size)
        else
            path_fill = string.format("M %d,0 L 0,0 A %d,%d 0 0,0 %d,%d Z", corner_scoop_size, corner_scoop_size, corner_scoop_size, corner_scoop_size, corner_scoop_size)
            path_stroke = string.format("M 0,0 A %d,%d 0 0,0 %d,%d", corner_scoop_size, corner_scoop_size, corner_scoop_size, corner_scoop_size)
        end

        local stroke_elem = if stroke_color and stroke_color ~= "transparent" and sw > 0
            then string.format('<path d="%s" fill="none" stroke="%s" stroke-width="%.1f" />', path_stroke, stroke_color, sw)
            else ""

        local svg = string.format(
            "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'><path d='%s' fill='%s' />%s</svg>",
            corner_scoop_size, corner_scoop_size, corner_scoop_size, corner_scoop_size, path_fill, fill_color, stroke_elem
        )

        return Zenith.Box({
            width = corner_scoop_size,
            height = height,
            direction = "column",
            justify_content = if is_bottom then "flex_start" else "flex_end",
            children = {
                Zenith.Image({
                    width = corner_scoop_size,
                    height = corner_scoop_size,
                    src = svg,
                }),
            },
        })
    end

    local function make_side_rail(is_left: boolean)
        if not is_bezel_rails then
            return Zenith.Box({ width = 0, height = 0, children = {} })
        end
        return Zenith.Box({
            width = 3,
            height = "100%",
            background = custom_border_color,
            opacity = 0.85,
        })
    end

    if is_bezel_concave or is_bezel_rails then
        return Zenith.Box({
            id = "zenith_status_bar",
            direction = "row",
            align_items = "center",
            justify_content = "center",
            width = "100%",
            height = total_layer_h,
            background = "transparent",
            padding = {
                top = resolved_margin_t,
                bottom = resolved_margin_b,
                left = margin_h,
                right = margin_h,
            },
            on_right_click = "popup:toggle:Settings",
            children = {
                make_side_rail(true),
                make_bezel_corner(true),
                Zenith.Box({
                    id = "zenith_bar_inner_span",
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    flex_grow = 1,
                    height = height,
                    background = root_background_color,
                    border_width = root_border_width,
                    border_color = root_border_color,
                    border_radius = root_radius,
                    padding = {
                        horizontal = pad_h,
                        vertical = pad_v,
                    },
                    children = {
                        left_side,
                        center_cluster,
                        right_side,
                    },
                }),
                make_bezel_corner(false),
                make_side_rail(false),
            },
        })
    end

    -- Faixa/ilhas (continuous, floating, split_islands, segmented, compact...) e flush (caelestia)
    local ext_h, ext_margin: any, ext_pad: any = 0, {}, {}
    if shape == "flush" and effective_root_bg then
        ext_h, ext_margin, ext_pad = flush_extension(root_radius)
    end
    -- Margens externas viram padding de um wrapper do tamanho da superfície: margem no nó raiz
    -- é ignorada pelo layout (a barra "floating" ficava colada em y=0).
    return Zenith.Box({
        id = "zenith_status_bar",
        direction = "column",
        width = "100%",
        height = total_layer_h,
        background = "transparent",
        padding = {
            top = math.max(0, resolved_margin_t),
            bottom = math.max(0, resolved_margin_b),
            left = margin_h,
            right = margin_h,
        },
        on_right_click = "popup:toggle:Settings",
        children = {
            Zenith.Box({
                id = "zenith_bar_strip",
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                height = height + ext_h,
                background = root_background_color,
                border_width = root_border_width,
                border_color = root_border_color,
                border_radius = root_radius,
                margin = ext_margin,
                padding = {
                    left = pad_h,
                    right = pad_h,
                    top = pad_v + (ext_pad.top or 0),
                    bottom = pad_v + (ext_pad.bottom or 0),
                },
                children = {
                    left_side,
                    center_cluster,
                    right_side,
                },
            }),
        },
    })
end

return Bar
