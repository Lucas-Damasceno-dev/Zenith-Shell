--!strict
-- Zenith Desktop Shell — Dynamic Status Bar Orchestrator
-- High-cohesion adaptive bar orchestrator for the 10 layout presets (continuous, floating, split_islands, etc.)

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Formats = Zenith.import("bar/formats")
local ClockWidget = Zenith.import("bar/clock")
local TelemetryWidget = Zenith.import("bar/telemetry")

local function Bar(props: { preset_id: string? }?)
    local preset_id = if props and props.preset_id then props.preset_id else Store.get("bar.format_preset", "split_islands")
    local format_def = Formats.get(preset_id)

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

    -- Vertical margins adapted for position anchor
    local resolved_margin_t = if is_bottom then 0 else margin_t
    local resolved_margin_b = if is_bottom then margin_t else margin_b

    -- For notch_hugger, the rounded curve (radius_b = 16) is oriented toward screen center
    local resolved_radius = if preset_id == "notch_hugger" or preset_id == "caelestia" or preset_id == "split_notches" then (if is_bottom then radius_t else radius_b) else (if is_bottom then radius_b else radius_t)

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

    -- Opacity & Border Color styling
    local opacity = math.max(0.0, math.min(1.0, Store.get("bar.opacity", 1.0)))
    local border_color_choice = Store.get("bar.border_color_type", "subtle")
    local custom_border_color = if border_color_choice == "accent" then Theme.primary
        elseif border_color_choice == "none" then "transparent"
        else Theme.border

    -- Strict hierarchy: if section_background or widget_background is true, root_bg is disabled to prevent double bars
    local effective_root_bg = if section_bg or widget_bg or (preset_id == "split_islands") or (preset_id == "segmented") or (preset_id == "split_notches") then false else root_bg
    local effective_root_border = if effective_root_bg then border_w else 0

    local is_notch_preset = (preset_id == "split_notches")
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
    local function make_cluster_container(id: string, has_bg: boolean, is_center: boolean, align: string)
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

        -- Check if this cluster hosts the clock widget
        local clock_enabled = Store.get("bar.clock.enabled", true)
        local clock_pos = Store.get("bar.clock.position", "center")
        local clock_slot = math.max(1, math.min(3, Store.get("bar.clock.slot", 1)))
        local is_clock_cluster = clock_enabled and (
            (clock_pos == "center" and is_center) or
            (clock_pos == "left" and id == "bar_cluster_left") or
            (clock_pos == "right" and id == "bar_cluster_right")
        )

        -- Check if this cluster hosts the telemetry widget
        local telemetry_enabled = Store.get("bar.telemetry.enabled", true)
        local telemetry_pos = Store.get("bar.telemetry.position", "right")
        local telemetry_slot = math.max(1, math.min(3, Store.get("bar.telemetry.slot", 1)))
        local is_telem_cluster = telemetry_enabled and (
            (telemetry_pos == "center" and is_center) or
            (telemetry_pos == "left" and id == "bar_cluster_left") or
            (telemetry_pos == "right" and id == "bar_cluster_right")
        )

        local slot_items = {}
        for s = 1, cluster_slots do
            local widget_for_slot = nil
            if is_clock_cluster and s == clock_slot then
                widget_for_slot = ClockWidget({
                    compact = is_compact,
                    widget_bg = widget_bg,
                    height = height,
                })
            elseif is_telem_cluster and s == telemetry_slot then
                widget_for_slot = TelemetryWidget({
                    compact = is_compact,
                    widget_bg = widget_bg,
                    height = height,
                })
            end

            if widget_for_slot then
                table.insert(slot_items, widget_for_slot)
            else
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

        -- Collision / fallback handling: if both clock and telemetry share the same cluster and slot
        if is_clock_cluster and is_telem_cluster and clock_slot == telemetry_slot then
            table.insert(slot_items, clock_slot + 1, TelemetryWidget({
                compact = is_compact,
                widget_bg = widget_bg,
                height = height,
            }))
        end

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

        if is_notch_preset and has_bg then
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

    -- Root styling
    local root_base_color = if effective_root_bg then Theme.surface else "transparent"
    local root_background_color = if effective_root_bg and opacity < 1.0 then Theme.alpha(root_base_color, opacity) else root_base_color
    local root_border_color = if effective_root_bg and effective_root_border > 0 then custom_border_color else "transparent"
    local root_border_width = effective_root_border
    local root_radius = if effective_root_bg then resolved_radius else 0

    -- Outer viewport wrapper: occupies 100% of LayerSurface without Taffy margin-overflow
    local total_layer_h = height + resolved_margin_t + resolved_margin_b

    if auto_width_center then
        -- Centralized capsule / island layout (island, notch_hugger)
        local capsule_width = if preset_id == "notch_hugger" then "46%" else nil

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
                    height = height,
                    background = root_background_color,
                    border_width = root_border_width,
                    border_color = root_border_color,
                    border_radius = root_radius,
                    padding = {
                        horizontal = if pad_h > 0 then pad_h else 12,
                        vertical = if pad_v > 0 then pad_v else 2,
                    },
                    children = {
                        left_cluster,
                        center_cluster,
                        right_cluster,
                    },
                }),
            },
        })
    end

    local is_bezel_concave = (preset_id == "bezel_concave" or preset_id == "bezel_rails")
    local is_bezel_rails = (preset_id == "bezel_rails")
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
                        left_cluster,
                        center_cluster,
                        right_cluster,
                    },
                }),
                make_bezel_corner(false),
                make_side_rail(false),
            },
        })
    end

    -- Full-span or edge-to-edge layout (continuous, floating, split_islands, segmented, compact, etc.)
    return Zenith.Box({
        id = "zenith_status_bar",
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = height,
        background = root_background_color,
        border_width = root_border_width,
        border_color = root_border_color,
        border_radius = root_radius,
        margin = {
            top = resolved_margin_t,
            bottom = resolved_margin_b,
            left = margin_h,
            right = margin_h,
        },
        padding = {
            horizontal = pad_h,
            vertical = pad_v,
        },
        on_right_click = "popup:toggle:Settings",
        children = {
            left_cluster,
            center_cluster,
            right_cluster,
        },
    })
end

return Bar
