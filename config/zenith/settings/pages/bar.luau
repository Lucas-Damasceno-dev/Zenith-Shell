--!strict
-- Zenith Desktop Shell — Settings: Bar Customization Page
-- Interactive catalog, live wireframe preview, and 4-tab modular view switcher

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Formats = Zenith.import("bar/formats")

local function clamp(val: number, min_v: number, max_v: number): number
    return math.max(min_v, math.min(max_v, val))
end

local function BarPage()
    local active_preset_id = Store.get("bar.format_preset", "split_islands")
    local active_def = Formats.get(active_preset_id)
    local geom = active_def.geometry
    local scope = active_def.styling_scope

    -- Active sub-tab (formats | geometry | clusters | behavior)
    local active_tab = Store.get("bar.active_settings_tab", "formats")

    -- Resolved active position & layer
    local position = Store.get("bar.position", "top")
    local layer = Store.get("bar.layer", "top")
    local monitor_mode = Store.get("bar.monitor_mode", "all")

    -- Resolved active geometry
    local height = Store.get("bar.geometry.height", geom.height)
    local margin_t = Store.get("bar.geometry.margin_top", geom.margin_top)
    local margin_h = Store.get("bar.geometry.margin_horizontal", geom.margin_horizontal)
    local radius_t = Store.get("bar.geometry.radius_top", geom.radius_top)
    local module_gap = Store.get("bar.geometry.module_gap", geom.module_gap)
    local pad_h = Store.get("bar.geometry.padding_horizontal", geom.padding_horizontal)
    local border_w = Store.get("bar.geometry.border_width", geom.border_width)

    -- Resolved styling scope
    local is_compact = Store.get("bar.styling_scope.compact_mode", scope.compact_mode)
    local auto_width = Store.get("bar.styling_scope.auto_width_center", scope.auto_width_center)
    local root_bg = Store.get("bar.styling_scope.root_background", scope.root_background)
    local section_bg = Store.get("bar.styling_scope.section_background", scope.section_background)
    local widget_bg = Store.get("bar.styling_scope.widget_background", scope.widget_background or false)
    local hide_center = Store.get("bar.styling_scope.hide_center", scope.hide_center or false)
    local asymmetric_left_bg = Store.get("bar.styling_scope.asymmetric_left_bg", scope.asymmetric_left_bg or false)

    -- Cluster overrides
    local show_left = Store.get("bar.cluster_left_visible", true)
    local show_right = Store.get("bar.cluster_right_visible", true)
    local cluster_slots = math.max(1, math.min(6, Store.get("bar.cluster_slots", 3)))

    -- Opacity styling
    local opacity = math.max(0.1, math.min(1.0, Store.get("bar.opacity", 1.0)))

    -- Window & Auto-hide behavior
    local autohide = Store.get("barAutoHide", Store.get("bar.styling_scope.autohide", false))
    local exclusive_zone = Store.get("bar.exclusive_zone", true)
    local autohide_delay = Store.get("barAutoHideDelayMs", 450)
    local autohide_mode = Store.get("bar.autohide_mode", "smart")
    local trigger_h = Store.get("bar.trigger_height", 3)
    local block_fullscreen = Store.get("bar.autohide_block_fullscreen", false)

    -- Widget Placement in Bar Clusters (Section & Slot)
    local clock_enabled = Store.get("bar.clock.enabled", true)
    local clock_position = Store.get("bar.clock.position", "center")
    local clock_slot = math.max(1, math.min(3, Store.get("bar.clock.slot", 1)))
    local telemetry_enabled = Store.get("bar.telemetry.enabled", true)
    local telemetry_position = Store.get("bar.telemetry.position", "right")
    local telemetry_slot = math.max(1, math.min(3, Store.get("bar.telemetry.slot", 1)))

    -- Handler to activate a new layout preset cleanly without state leaks
    local function apply_preset(p: any)
        Store.set("bar.format_preset", p.id)
        Store.set("bar.geometry", p.geometry)
        Store.set("bar.styling_scope", p.styling_scope)
        Store.set("bar.height", p.geometry.height)
        Store.set("bar.border_radius", p.geometry.radius_top)
        Store.set("bar.geometry.height", p.geometry.height)
        Store.set("bar.geometry.margin_top", p.geometry.margin_top)
        Store.set("bar.geometry.margin_bottom", p.geometry.margin_bottom)
        Store.set("bar.geometry.margin_horizontal", p.geometry.margin_horizontal)
        Store.set("bar.geometry.module_gap", p.geometry.module_gap)
        Store.set("bar.geometry.radius_top", p.geometry.radius_top)
        Store.set("bar.geometry.radius_bottom", p.geometry.radius_bottom)
        Store.set("bar.geometry.border_width", p.geometry.border_width)
        Store.set("bar.geometry.padding_horizontal", p.geometry.padding_horizontal)
        Store.set("bar.geometry.padding_vertical", p.geometry.padding_vertical)

        Store.set("bar.styling_scope.root_background", p.styling_scope.root_background or false)
        Store.set("bar.styling_scope.section_background", p.styling_scope.section_background or false)
        Store.set("bar.styling_scope.widget_background", p.styling_scope.widget_background or false)
        Store.set("bar.styling_scope.compact_mode", p.styling_scope.compact_mode or false)
        Store.set("bar.styling_scope.auto_width_center", p.styling_scope.auto_width_center or false)
        Store.set("bar.styling_scope.hide_center", p.styling_scope.hide_center == true)
        Store.set("bar.styling_scope.asymmetric_left_bg", p.styling_scope.asymmetric_left_bg or false)
        Store.set("bar.styling_scope.autohide", p.styling_scope.autohide or false)
        Store.set("barAutoHide", p.styling_scope.autohide or false)
    end

    -- Mini wireframe graphic builder for preset cards
    local function make_preset_mini_wireframe(pid: string, is_active: boolean)
        local accent = if is_active then Theme.primary else Theme.border
        local fill_color = if is_active then Theme.primary_container else Theme.surface
        local glow_color = if is_active then Theme.primary else Theme.text_muted

        local function wrap_display(inner: any, align_y: string?)
            return Zenith.Box({
                direction = "column",
                justify_content = align_y or "center",
                width = "100%",
                height = 24,
                background = "#0c0d16",
                border_width = 1,
                border_color = if is_active then Theme.primary else Theme.border,
                border_radius = 4,
                padding = { horizontal = 6, vertical = 3 },
                children = { inner },
            })
        end

        if pid == "continuous" then
            return wrap_display(Zenith.Box({
                direction = "row",
                width = "100%",
                height = 7,
                background = fill_color,
                border_width = 1,
                border_color = accent,
                border_radius = 1,
            }), "flex_start")
        elseif pid == "floating" then
            return wrap_display(Zenith.Box({
                direction = "row",
                justify_content = "center",
                width = "100%",
                padding = { horizontal = 4 },
                children = {
                    Zenith.Box({
                        direction = "row",
                        width = "100%",
                        height = 7,
                        background = fill_color,
                        border_width = 1,
                        border_color = accent,
                        border_radius = 3,
                    }),
                },
            }))
        elseif pid == "island" then
            return wrap_display(Zenith.Box({
                direction = "row",
                justify_content = "center",
                width = "100%",
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        width = 76,
                        height = 8,
                        background = fill_color,
                        border_width = 1,
                        border_color = accent,
                        border_radius = 4,
                        children = {
                            Zenith.Box({ width = 4, height = 4, background = glow_color, border_radius = 2 }),
                        },
                    }),
                },
            }))
        elseif pid == "split_islands" then
            return wrap_display(Zenith.Box({
                direction = "row",
                justify_content = "space_between",
                align_items = "center",
                width = "100%",
                children = {
                    Zenith.Box({ width = 36, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                    Zenith.Box({ width = 46, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                    Zenith.Box({ width = 36, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                },
            }))
        elseif pid == "segmented" then
            return wrap_display(Zenith.Box({
                direction = "row",
                justify_content = "center",
                align_items = "center",
                gap = 3,
                width = "100%",
                children = {
                    Zenith.Box({ width = 18, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 2 }),
                    Zenith.Box({ width = 18, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 2 }),
                    Zenith.Box({ width = 30, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 2 }),
                    Zenith.Box({ width = 18, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 2 }),
                    Zenith.Box({ width = 18, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 2 }),
                },
            }))
        elseif pid == "corner_hud" then
            return wrap_display(Zenith.Box({
                direction = "row",
                justify_content = "space_between",
                align_items = "center",
                width = "100%",
                children = {
                    Zenith.Box({ width = 46, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                    Zenith.Box({ width = 46, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                },
            }))
        elseif pid == "notch_hugger" then
            return wrap_display(Zenith.Box({
                direction = "row",
                justify_content = "center",
                width = "100%",
                children = {
                    Zenith.Box({
                        direction = "row",
                        width = 86,
                        height = 8,
                        background = fill_color,
                        border_width = 1,
                        border_color = accent,
                        border_radius = 3,
                    }),
                },
            }), "flex_start")
        elseif pid == "asymmetric" then
            return wrap_display(Zenith.Box({
                direction = "row",
                justify_content = "space_between",
                align_items = "center",
                width = "100%",
                children = {
                    Zenith.Box({ width = 72, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                    Zenith.Box({ width = 32, height = 7, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                },
            }))
        elseif pid == "caelestia" then
            return wrap_display(Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                height = 8,
                background = fill_color,
                border_width = 1,
                border_color = accent,
                border_radius = 4,
                padding = { horizontal = 4 },
                children = {
                    Zenith.Box({ width = 16, height = 4, background = glow_color, border_radius = 2 }),
                    Zenith.Box({ width = 24, height = 4, background = accent, border_radius = 2 }),
                    Zenith.Box({ width = 16, height = 4, background = glow_color, border_radius = 2 }),
                },
            }), "flex_start")
        elseif pid == "split_notches" then
            return wrap_display(Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                children = {
                    -- Trapezoid notch with outward ears
                    Zenith.Box({
                        direction = "row",
                        align_items = "flex_start",
                        children = {
                            Zenith.Box({ width = 3, height = 3, background = fill_color, border_radius = 2 }),
                            Zenith.Box({ width = 26, height = 9, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                            Zenith.Box({ width = 3, height = 3, background = fill_color, border_radius = 2 }),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "flex_start",
                        children = {
                            Zenith.Box({ width = 3, height = 3, background = fill_color, border_radius = 2 }),
                            Zenith.Box({ width = 38, height = 9, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                            Zenith.Box({ width = 3, height = 3, background = fill_color, border_radius = 2 }),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "flex_start",
                        children = {
                            Zenith.Box({ width = 3, height = 3, background = fill_color, border_radius = 2 }),
                            Zenith.Box({ width = 26, height = 9, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                            Zenith.Box({ width = 3, height = 3, background = fill_color, border_radius = 2 }),
                        },
                    }),
                },
            }), "flex_start")
        elseif pid == "bezel_concave" then
            return wrap_display(Zenith.Box({
                direction = "row",
                align_items = "flex_start",
                width = "100%",
                children = {
                    Zenith.Box({ width = 5, height = 5, background = fill_color, border_radius = 3 }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        flex_grow = 1,
                        height = 8,
                        background = fill_color,
                        border_width = 1,
                        border_color = accent,
                        border_radius = 3,
                        padding = { horizontal = 4 },
                        children = {
                            Zenith.Box({ width = 14, height = 3, background = glow_color, border_radius = 1 }),
                            Zenith.Box({ width = 22, height = 3, background = accent, border_radius = 1 }),
                            Zenith.Box({ width = 14, height = 3, background = glow_color, border_radius = 1 }),
                        },
                    }),
                    Zenith.Box({ width = 5, height = 5, background = fill_color, border_radius = 3 }),
                },
            }), "flex_start")
        elseif pid == "bezel_rails" then
            return wrap_display(Zenith.Box({
                direction = "column",
                justify_content = "space_between",
                width = "100%",
                height = 28,
                border_width = 1,
                border_color = accent,
                border_radius = 2,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        width = "100%",
                        height = 8,
                        background = fill_color,
                        border_radius = 2,
                        padding = { horizontal = 4 },
                        children = {
                            Zenith.Box({ width = 14, height = 3, background = glow_color, border_radius = 1 }),
                            Zenith.Box({ width = 22, height = 3, background = accent, border_radius = 1 }),
                            Zenith.Box({ width = 14, height = 3, background = glow_color, border_radius = 1 }),
                        },
                    }),
                    Zenith.Box({
                        width = "100%",
                        height = 1,
                        background = accent,
                    }),
                },
            }), "flex_start")
        else
            return wrap_display(Zenith.Box({
                direction = "row",
                justify_content = "center",
                width = "100%",
                children = {
                    Zenith.Box({ width = 96, height = 6, background = fill_color, border_width = 1, border_color = accent, border_radius = 3 }),
                },
            }))
        end
    end

    -- Preset Card Builder (width = 365, height = 146 -> clean 740px grid)
    local function make_preset_card(p: any)
        local is_active = (p.id == active_preset_id)
        local card_bg = if is_active then Theme.primary_container else Theme.surface_variant
        local card_border = if is_active then Theme.primary else Theme.border
        local card_bw = if is_active then 2 else 1

        return Zenith.Box({
            id = "preset_card_" .. p.id,
            direction = "column",
            justify_content = "space_between",
            width = 365,
            height = 146,
            padding = { horizontal = 10, vertical = 8 },
            background = card_bg,
            border_width = card_bw,
            border_color = card_border,
            border_radius = 8,
            cursor = "pointer",
            on_click = function()
                apply_preset(p)
            end,
            children = {
                -- Top Row: Icon + Name + Subtitle + Badge
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            max_width = 250,
                            children = {
                                Zenith.Text({
                                    text = p.icon,
                                    font_size = 16,
                                    color = if is_active then Theme.primary else Theme.text,
                                }),
                                Zenith.Text({
                                    text = p.name,
                                    font_size = 12,
                                    font_weight = "bold",
                                    color = Theme.text,
                                }),
                                Zenith.Text({
                                    text = "(" .. p.subtitle .. ")",
                                    font_size = 10,
                                    color = Theme.text_muted,
                                }),
                            },
                        }),
                        if is_active then
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 3,
                                padding = { horizontal = 6, vertical = 2 },
                                background = Theme.primary,
                                border_radius = 4,
                                children = {
                                    Zenith.Text({
                                        text = "󰄬 ATIVO",
                                        font_size = 9,
                                        font_weight = "bold",
                                        color = "#ffffff",
                                    }),
                                },
                            })
                        elseif p.status == "construction" then
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 3,
                                padding = { horizontal = 6, vertical = 2 },
                                background = "#e6a23c",
                                border_radius = 4,
                                children = {
                                    Zenith.Text({
                                        text = "󰦨 EM OBRAS",
                                        font_size = 9,
                                        font_weight = "bold",
                                        color = "#181825",
                                    }),
                                },
                            })
                        else
                            Zenith.Box({ direction = "row", width = 0, height = 0, children = {} }),
                    },
                }),

                -- Middle Graphic: Mini Wireframe preview
                Zenith.Box({
                    direction = "column",
                    justify_content = "center",
                    width = "100%",
                    height = 18,
                    padding = { horizontal = 4, vertical = 2 },
                    background = Theme.background,
                    border_width = 1,
                    border_color = Theme.border,
                    border_radius = 4,
                    children = {
                        make_preset_mini_wireframe(p.id, is_active),
                    },
                }),

                -- Middle: Short Description
                Zenith.Box({
                    direction = "row",
                    width = "100%",
                    max_width = 345,
                    overflow = "hidden",
                    children = {
                        Zenith.Text({
                            text = p.description,
                            font_size = 10,
                            line_height = 13,
                            color = Theme.text_muted,
                            max_width = 345,
                        }),
                    },
                }),

                -- Bottom Tags: Quick specs summary
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Zenith.Text({
                            text = "H: " .. tostring(p.geometry.height) .. "px",
                            font_size = 9,
                            color = Theme.text_muted,
                        }),
                        Zenith.Text({
                            text = "•",
                            font_size = 9,
                            color = Theme.border,
                        }),
                        Zenith.Text({
                            text = "R: " .. tostring(p.geometry.radius_top) .. "px",
                            font_size = 9,
                            color = Theme.text_muted,
                        }),
                        Zenith.Text({
                            text = "•",
                            font_size = 9,
                            color = Theme.border,
                        }),
                        Zenith.Text({
                            text = if p.styling_scope.root_background then "Raiz"
                                elseif p.styling_scope.section_background then "3 Ilhas"
                                elseif p.styling_scope.widget_background then "Bento"
                                else "Híbrido",
                            font_size = 9,
                            font_weight = "medium",
                            color = Theme.primary,
                        }),
                    },
                }),
            },
        })
    end

    -- Build 2-column preset rows split into Standard vs Under Construction
    local standard_presets = {}
    local construction_presets = {}
    for _, p in ipairs(Formats.list) do
        if p.status == "construction" then
            table.insert(construction_presets, p)
        else
            table.insert(standard_presets, p)
        end
    end

    local preset_rows: { any } = {}
    for i = 1, #standard_presets, 2 do
        local c1 = make_preset_card(standard_presets[i])
        local c2 = if i + 1 <= #standard_presets then make_preset_card(standard_presets[i + 1]) else nil
        table.insert(preset_rows, Zenith.Box({
            direction = "row",
            width = 740,
            gap = 10,
            children = if c2 then { c1, c2 } else { c1 },
        }))
    end

    local construction_rows: { any } = {}
    for i = 1, #construction_presets, 2 do
        local c1 = make_preset_card(construction_presets[i])
        local c2 = if i + 1 <= #construction_presets then make_preset_card(construction_presets[i + 1]) else nil
        table.insert(construction_rows, Zenith.Box({
            direction = "row",
            width = 740,
            gap = 10,
            children = if c2 then { c1, c2 } else { c1 },
        }))
    end

    -- Stepper Control Builder with Quick Chips for fine-tuning (width = 365)
    local function make_stepper(id: string, label: string, icon: string, current_val: number, min_v: number, max_v: number, step: number, quick_presets: { number }?, on_change: (number) -> ())
        local chips: { any } = {}
        if quick_presets then
            for _, qv in ipairs(quick_presets) do
                local is_selected = (qv == current_val)
                table.insert(chips, Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    padding = { horizontal = 6, vertical = 2 },
                    background = if is_selected then Theme.primary else Theme.surface,
                    border_width = 1,
                    border_color = if is_selected then Theme.primary else Theme.border,
                    border_radius = 5,
                    cursor = "pointer",
                    on_click = function()
                        on_change(qv)
                    end,
                    children = {
                        Zenith.Text({
                            text = tostring(qv),
                            font_size = 9,
                            font_weight = if is_selected then "bold" else "medium",
                            color = if is_selected then "#ffffff" else Theme.text_muted,
                        }),
                    },
                }))
            end
        end

        return Zenith.Box({
            id = id,
            direction = "column",
            justify_content = "space_between",
            width = 365,
            height = 70,
            padding = { horizontal = 12, vertical = 7 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.border,
            border_radius = 8,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 8,
                            max_width = 210,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 24,
                                    height = 24,
                                    background = Theme.surface,
                                    border_radius = 6,
                                    border_width = 1,
                                    border_color = Theme.border,
                                    children = {
                                        Zenith.Text({
                                            text = icon,
                                            font_size = 13,
                                            color = Theme.primary,
                                        }),
                                    },
                                }),
                                Zenith.Box({
                                    direction = "column",
                                    gap = 1,
                                    max_width = 175,
                                    children = {
                                        Zenith.Text({
                                            text = label,
                                            font_size = 11,
                                            font_weight = "semibold",
                                            color = Theme.text,
                                        }),
                                        Zenith.Text({
                                            text = string.format("%d px", current_val),
                                            font_size = 10,
                                            font_weight = "medium",
                                            color = Theme.text_muted,
                                        }),
                                    },
                                }),
                            },
                        }),
                        -- Controls (Minus, Badge, Plus)
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            justify_content = "flex_end",
                            children = {
                                -- Minus button
                                Zenith.Box({
                                    id = id .. "_btn_dec",
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 26,
                                    height = 26,
                                    background = Theme.surface,
                                    border_width = 1,
                                    border_color = Theme.border,
                                    border_radius = 6,
                                    cursor = "pointer",
                                    on_click = function()
                                        on_change(clamp(current_val - step, min_v, max_v))
                                    end,
                                    children = {
                                        Zenith.Text({ text = "−", font_size = 14, font_weight = "bold", color = Theme.text }),
                                    },
                                }),
                                -- Value display badge
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 42,
                                    height = 26,
                                    background = Theme.surface_container_low,
                                    border_width = 1,
                                    border_color = Theme.border,
                                    border_radius = 6,
                                    children = {
                                        Zenith.Text({
                                            text = tostring(current_val),
                                            font_size = 11,
                                            font_weight = "bold",
                                            color = Theme.primary,
                                        }),
                                    },
                                }),
                                -- Plus button
                                Zenith.Box({
                                    id = id .. "_btn_inc",
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 26,
                                    height = 26,
                                    background = Theme.surface,
                                    border_width = 1,
                                    border_color = Theme.border,
                                    border_radius = 6,
                                    cursor = "pointer",
                                    on_click = function()
                                        on_change(clamp(current_val + step, min_v, max_v))
                                    end,
                                    children = {
                                        Zenith.Text({ text = "+", font_size = 14, font_weight = "bold", color = Theme.text }),
                                    },
                                }),
                            },
                        }),
                    },
                }),

                -- Quick chips row
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 5,
                    max_width = 345,
                    children = chips,
                }),
            },
        })
    end

    -- Interactive Live Bar Wireframe Preview (width = 740 aligned)
    local function make_live_bar_preview()
        local bar_color = if root_bg then Theme.surface else "transparent"
        local bar_bw = if root_bg then (if border_w > 0 then border_w else 1) else 0
        local bar_bc = if root_bg then custom_border_color else "transparent"
        local island_color = if section_bg or widget_bg then Theme.surface else Theme.surface_variant
        local island_bc = if section_bg or widget_bg then custom_border_color else Theme.border

        local wireframe_clusters = if auto_width then
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = "100%",
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        width = if active_preset_id == "notch_hugger" then 240 else 180,
                        height = 20,
                        padding = { horizontal = 8 },
                        background = island_color,
                        border_width = 1,
                        border_color = island_bc,
                        border_radius = math.min(10, radius_t),
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 3,
                                children = {
                                    Zenith.Box({ width = 5, height = 5, background = Theme.primary, border_radius = 2 }),
                                    Zenith.Box({ width = 3, height = 3, background = Theme.border, border_radius = 1 }),
                                },
                            }),
                            Zenith.Text({ text = "󰥔 14:30", font_size = 8, font_weight = "bold", color = Theme.text }),
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 3,
                                children = {
                                    Zenith.Text({ text = "󰕾", font_size = 8, color = Theme.text_muted }),
                                    Zenith.Text({ text = "󰁹", font_size = 8, color = Theme.primary }),
                                },
                            }),
                        },
                    }),
                },
            })
        else
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                padding = { horizontal = 4 },
                children = {
                    -- Left cluster preview (Workspaces + App)
                    if show_left then
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            padding = { horizontal = 6, vertical = 2 },
                            background = if section_bg or active_def.styling_scope.asymmetric_left_bg or widget_bg then island_color else "transparent",
                            border_width = if section_bg or active_def.styling_scope.asymmetric_left_bg or widget_bg then 1 else 0,
                            border_color = island_bc,
                            border_radius = math.min(6, radius_t),
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 2,
                                    children = {
                                        Zenith.Box({ width = 8, height = 8, background = Theme.primary, border_radius = 4, direction = "row", align_items = "center", justify_content = "center", children = { Zenith.Text({ text = "1", font_size = 5, color = "#ffffff" }) } }),
                                        Zenith.Box({ width = 8, height = 8, background = Theme.surface_variant, border_radius = 4, direction = "row", align_items = "center", justify_content = "center", children = { Zenith.Text({ text = "2", font_size = 5, color = Theme.text_muted }) } }),
                                        Zenith.Box({ width = 8, height = 8, background = Theme.surface_variant, border_radius = 4, direction = "row", align_items = "center", justify_content = "center", children = { Zenith.Text({ text = "3", font_size = 5, color = Theme.text_muted }) } }),
                                    },
                                }),
                                Zenith.Text({ text = "󰈹", font_size = 8, color = Theme.text_muted }),
                            },
                        })
                    else
                        Zenith.Box({ direction = "row", width = 0, height = 0, children = {} }),

                    -- Center cluster preview (Clock / Date)
                    if hide_center or (clock_position == "center" and not clock_enabled) then
                        Zenith.Box({ direction = "row", width = 0, height = 0, children = {} })
                    else
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 3,
                            padding = { horizontal = 8, vertical = 2 },
                            background = if section_bg or widget_bg then island_color else "transparent",
                            border_width = if section_bg or widget_bg then 1 else 0,
                            border_color = island_bc,
                            border_radius = math.min(6, radius_t),
                            children = {
                                if clock_show_icon then Zenith.Text({ text = "󰅐", font_size = 8, color = Theme.primary }) else Zenith.Box({ width = 4, height = 4, background = Theme.primary, border_radius = 2 }),
                                Zenith.Text({
                                    text = if clock_format_24h then (if clock_show_seconds then "20:49:02" else "20:49") else (if clock_show_seconds then "8:49:02 PM" else "8:49 PM"),
                                    font_size = 8,
                                    font_weight = "bold",
                                    color = Theme.text,
                                }),
                                if clock_show_date then Zenith.Text({
                                    text = if clock_date_format == "compact" then "03/11" elseif clock_date_format == "iso" then "2026-11-03" elseif clock_date_format == "extended" then "Terça, 03 Nov" else "Ter, 03 Nov",
                                    font_size = 7,
                                    color = Theme.text_muted,
                                }) else nil,
                            },
                        }),

                    -- Right cluster preview (Status & Telemetry)
                    if show_right then
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            padding = { horizontal = 6, vertical = 2 },
                            background = if section_bg or widget_bg then island_color else "transparent",
                            border_width = if section_bg or widget_bg then 1 else 0,
                            border_color = island_bc,
                            border_radius = math.min(6, radius_t),
                            children = {
                                Zenith.Text({ text = "󰕾 60%", font_size = 7, color = Theme.text_muted }),
                                Zenith.Text({ text = "󰤨", font_size = 8, color = Theme.primary }),
                                Zenith.Text({ text = "󰁹 98%", font_size = 7, font_weight = "medium", color = Theme.text }),
                            },
                        })
                    else
                        Zenith.Box({ direction = "row", width = 0, height = 0, children = {} }),
                },
            })

        return Zenith.Box({
            id = "bar_live_preview_container",
            direction = "column",
            gap = 8,
            width = 740,
            padding = 12,
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.border,
            border_radius = 12,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 8,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 22,
                                    height = 22,
                                    background = Theme.primary_container,
                                    border_radius = 6,
                                    border_width = 1,
                                    border_color = Theme.primary,
                                    children = {
                                        Zenith.Text({ text = "󰍹", font_size = 12, color = Theme.primary }),
                                    },
                                }),
                                Zenith.Text({ text = "Simulador Visual da Barra (Live Preview)", font_size = 12, font_weight = "bold", color = Theme.text }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    padding = { horizontal = 8, vertical = 2 },
                                    background = Theme.surface,
                                    border_width = 1,
                                    border_color = Theme.border,
                                    border_radius = 4,
                                    children = {
                                        Zenith.Text({
                                            text = string.upper(active_preset_id) .. " • " .. (if position == "bottom" then "BASE" else "TOPO"),
                                            font_size = 9,
                                            font_weight = "bold",
                                            color = Theme.primary,
                                        }),
                                    },
                                }),
                            },
                        }),
                    },
                }),

                -- Monitor viewport frame (realistic dark display screen)
                Zenith.Box({
                    id = "preview_monitor_viewport",
                    direction = "column",
                    justify_content = if position == "bottom" then "flex_end" else "flex_start",
                    width = "100%",
                    height = 54,
                    background = "#0a0b12",
                    border_width = 1,
                    border_color = Theme.border,
                    border_radius = 8,
                    padding = {
                        horizontal = math.min(36, margin_h or 0),
                        top = if position == "bottom" then 4 else math.min(10, (margin_t or 0) + 2),
                        bottom = if position == "bottom" then math.min(10, (margin_t or 0) + 2) else 4,
                    },
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            width = "100%",
                            height = 24,
                            background = bar_color,
                            border_width = bar_bw,
                            border_color = bar_bc,
                            border_radius = math.min(10, radius_t),
                            children = {
                                wireframe_clusters,
                            },
                        }),
                    },
                }),

                -- Clean structured telemetry chips
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Zenith.Box({
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.surface,
                            border_width = 1,
                            border_color = Theme.border,
                            border_radius = 4,
                            children = { Zenith.Text({ text = "󰘵 Altura: " .. tostring(height) .. "px", font_size = 9, font_weight = "medium", color = Theme.text_muted }) },
                        }),
                        Zenith.Box({
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.surface,
                            border_width = 1,
                            border_color = Theme.border,
                            border_radius = 4,
                            children = { Zenith.Text({ text = "󰖰 Margem H: " .. tostring(margin_h) .. "px", font_size = 9, font_weight = "medium", color = Theme.text_muted }) },
                        }),
                        Zenith.Box({
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.surface,
                            border_width = 1,
                            border_color = Theme.border,
                            border_radius = 4,
                            children = { Zenith.Text({ text = "󰹑 Margem T: " .. tostring(margin_t) .. "px", font_size = 9, font_weight = "medium", color = Theme.text_muted }) },
                        }),
                        Zenith.Box({
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.surface,
                            border_width = 1,
                            border_color = Theme.border,
                            border_radius = 4,
                            children = { Zenith.Text({ text = "󰺕 Raio: " .. tostring(radius_t) .. "px", font_size = 9, font_weight = "medium", color = Theme.text_muted }) },
                        }),
                        Zenith.Box({
                            padding = { horizontal = 6, vertical = 2 },
                            background = Theme.primary_container,
                            border_width = 1,
                            border_color = Theme.primary,
                            border_radius = 4,
                            children = { Zenith.Text({ text = if autohide then "󱂬 AUTO-HIDE ON" else "󱂬 FIXA", font_size = 9, font_weight = "bold", color = Theme.primary }) },
                        }),
                    },
                }),
            },
        })
    end

    -- Sub-tab navigation switcher builder
    local function make_tab_button(tab_id: string, label: string, icon: string)
        local is_current = (active_tab == tab_id)
        return Zenith.Box({
            id = "tab_btn_" .. tab_id,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 6,
            flex_grow = 1,
            height = 36,
            background = if is_current then Theme.primary_container else Theme.surface_variant,
            border_width = 1,
            border_color = if is_current then Theme.primary else Theme.border,
            border_radius = 8,
            cursor = "pointer",
            on_click = function()
                Store.set("bar.active_settings_tab", tab_id)
            end,
            children = {
                Zenith.Text({ text = icon, font_size = 13, color = if is_current then Theme.primary else Theme.text_muted }),
                Zenith.Text({ text = label, font_size = 11, font_weight = if is_current then "bold" else "medium", color = if is_current then Theme.text else Theme.text_muted }),
            },
        })
    end

    -- Tab 1 Content: Formats Catalog
    local function render_tab_formats()
        return Zenith.Box({
            direction = "column",
            gap = 10,
            width = 740,
            children = {
                -- Active Preset Showcase Banner
                Zenith.Box({
                    id = "bar_active_showcase",
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = 740,
                    padding = 10,
                    background = Theme.surface_variant,
                    border_width = 1,
                    border_color = Theme.primary,
                    border_radius = 10,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 10,
                            max_width = 560,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 40,
                                    height = 40,
                                    background = Theme.primary_container,
                                    border_radius = 8,
                                    border_width = 1,
                                    border_color = Theme.primary,
                                    children = {
                                        Zenith.Text({ text = active_def.icon, font_size = 20, color = Theme.primary }),
                                    },
                                }),
                                Zenith.Box({
                                    direction = "column",
                                    gap = 2,
                                    children = {
                                        Zenith.Box({
                                            direction = "row",
                                            align_items = "center",
                                            gap = 6,
                                            children = {
                                                Zenith.Text({ text = active_def.name, font_size = 14, font_weight = "bold", color = Theme.text }),
                                                Zenith.Text({ text = "(" .. active_def.subtitle .. ")", font_size = 10, color = Theme.primary }),
                                            },
                                        }),
                                        Zenith.Text({ text = active_def.description, font_size = 10, color = Theme.text_muted }),
                                    },
                                }),
                            },
                        }),
                        Zenith.Box({
                            direction = "column",
                            align_items = "flex_end",
                            gap = 3,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 4,
                                    padding = { horizontal = 6, vertical = 2 },
                                    background = Theme.primary,
                                    border_radius = 4,
                                    children = {
                                        Zenith.Text({ text = "󰄬 PRESET ATIVO", font_size = 9, font_weight = "bold", color = "#ffffff" }),
                                    },
                                }),
                                Zenith.Text({ text = "id: " .. active_preset_id, font_size = 10, color = Theme.text_muted }),
                            },
                        }),
                    },
                }),

                -- Section Header
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    children = {
                        Zenith.Text({ text = "Catálogo de Formatos da Barra (10 Presets)", font_size = 13, font_weight = "bold", color = Theme.text }),
                        Zenith.Text({ text = "Selecione um preset abaixo para redefinir instantaneamente a geometria e o modo de layout.", font_size = 10, color = Theme.text_muted }),
                    },
                }),

                -- Presets Grid (Standard)
                Zenith.Box({
                    direction = "column",
                    gap = 8,
                    width = "100%",
                    children = preset_rows,
                }),

                -- Section Separator & Header for Under Construction Presets
                Zenith.Box({
                    direction = "column",
                    gap = 4,
                    width = 740,
                    margin_top = 14,
                    padding = { top = 10 },
                    border_width = 1,
                    border_color = Theme.border,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            children = {
                                Zenith.Text({ text = "󰦨", font_size = 14, color = "#e6a23c" }),
                                Zenith.Text({ text = "Em Construção (Notchs Independentes & Molduras de Bezel)", font_size = 13, font_weight = "bold", color = Theme.text }),
                                Zenith.Box({
                                    direction = "row",
                                    padding = { horizontal = 6, vertical = 2 },
                                    background = "#e6a23c",
                                    border_radius = 4,
                                    children = {
                                        Zenith.Text({ text = "EXPERIMENTAL", font_size = 8, font_weight = "bold", color = "#181825" }),
                                    },
                                }),
                            },
                        }),
                        Zenith.Text({ text = "Formatos de notch desacoplados e extensões de bezel com cantos orgânicos em fase de validação e refinamento de renderização.", font_size = 10, color = Theme.text_muted }),
                    },
                }),

                -- Under Construction Presets Grid
                Zenith.Box({
                    direction = "column",
                    gap = 8,
                    width = "100%",
                    children = construction_rows,
                }),
            },
        })
    end

    -- Tab 2 Content: Geometry & Fine-Tuning
    local function render_tab_geometry()
        return Zenith.Box({
            direction = "column",
            gap = 10,
            width = 740,
            children = {
                -- Position Selector Bar (Anchoring)
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = 740,
                    padding = { horizontal = 12, vertical = 8 },
                    background = Theme.surface_variant,
                    border_width = 1,
                    border_color = Theme.border,
                    border_radius = 8,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 8,
                            max_width = 520,
                            children = {
                                Zenith.Text({ text = "󰉉", font_size = 15, color = Theme.primary }),
                                Zenith.Box({
                                    direction = "column",
                                    gap = 1,
                                    children = {
                                        Zenith.Text({ text = "Posição de Ancoragem da Barra", font_size = 12, font_weight = "medium", color = Theme.text }),
                                        Zenith.Text({ text = "Ancorar no topo ou na base da tela (recarrega na hora)", font_size = 10, color = Theme.text_muted }),
                                    },
                                }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            gap = 6,
                            children = {
                                Zenith.Box({
                                    id = "btn_pos_top",
                                    direction = "row",
                                    align_items = "center",
                                    gap = 4,
                                    padding = { horizontal = 10, vertical = 5 },
                                    background = if position == "top" then Theme.primary else Theme.surface,
                                    border_width = 1,
                                    border_color = if position == "top" then Theme.primary else Theme.border,
                                    border_radius = 6,
                                    cursor = "pointer",
                                    on_click = function()
                                        Store.set("bar.position", "top")
                                    end,
                                    children = {
                                        Zenith.Text({ text = "󰁞", font_size = 13, color = if position == "top" then "#ffffff" else Theme.text_muted }),
                                        Zenith.Text({ text = "Topo", font_size = 11, font_weight = "bold", color = if position == "top" then "#ffffff" else Theme.text }),
                                    },
                                }),
                                Zenith.Box({
                                    id = "btn_pos_bottom",
                                    direction = "row",
                                    align_items = "center",
                                    gap = 4,
                                    padding = { horizontal = 10, vertical = 5 },
                                    background = if position == "bottom" then Theme.primary else Theme.surface,
                                    border_width = 1,
                                    border_color = if position == "bottom" then Theme.primary else Theme.border,
                                    border_radius = 6,
                                    cursor = "pointer",
                                    on_click = function()
                                        Store.set("bar.position", "bottom")
                                    end,
                                    children = {
                                        Zenith.Text({ text = "󰁆", font_size = 13, color = if position == "bottom" then "#ffffff" else Theme.text_muted }),
                                        Zenith.Text({ text = "Base", font_size = 11, font_weight = "bold", color = if position == "bottom" then "#ffffff" else Theme.text }),
                                    },
                                }),
                            },
                        }),
                    },
                }),

                -- Section Header
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    children = {
                        Zenith.Text({ text = "Ajustes Finos de Geometria", font_size = 13, font_weight = "bold", color = Theme.text }),
                        Zenith.Text({ text = "Personalize dimensões, margens e arredondamento do formato ativo com ajuste milimétrico.", font_size = 10, color = Theme.text_muted }),
                    },
                }),

                -- Row 1: Height and Horizontal Margin
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        make_stepper("stepper_bar_height", "Altura da Barra", "󰘵", height, 20, 64, 2, { 24, 32, 36, 40, 48 }, function(new_h)
                            Store.set("bar.geometry.height", new_h)
                            Store.set("bar.height", new_h)
                        end),
                        make_stepper("stepper_bar_margin_h", "Margem Lateral", "󰖰", margin_h, 0, 48, 2, { 0, 8, 12, 16, 24 }, function(new_mh)
                            Store.set("bar.geometry.margin_horizontal", new_mh)
                        end),
                    },
                }),

                -- Row 2: Top Margin and Corner Radius
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        make_stepper("stepper_bar_margin_t", "Margem Superior", "󰹑", margin_t, 0, 32, 1, { 0, 4, 8, 12, 16 }, function(new_mt)
                            Store.set("bar.geometry.margin_top", new_mt)
                        end),
                        make_stepper("stepper_bar_radius", "Arredondamento", "󰺕", radius_t, 0, 999, 2, { 0, 8, 12, 16, 999 }, function(new_r)
                            Store.set("bar.geometry.radius_top", new_r)
                            Store.set("bar.geometry.radius_bottom", new_r)
                            Store.set("bar.border_radius", new_r)
                        end),
                    },
                }),

                -- Row 3: Module Gap and Border Width
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        make_stepper("stepper_bar_gap", "Espaço entre Módulos", "󰕰", module_gap, 0, 24, 1, { 4, 6, 8, 12 }, function(new_g)
                            Store.set("bar.geometry.module_gap", new_g)
                        end),
                        make_stepper("stepper_bar_border_w", "Espessura da Borda", "󰹑", border_w, 0, 4, 1, { 0, 1, 2 }, function(new_bw)
                            Store.set("bar.geometry.border_width", new_bw)
                        end),
                    },
                }),

                -- Row 4: Padding Horizontal and Reset Button
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        make_stepper("stepper_bar_pad_h", "Preenchimento Lateral", "󰖰", pad_h, 0, 32, 2, { 0, 8, 12, 16 }, function(new_ph)
                            Store.set("bar.geometry.padding_horizontal", new_ph)
                        end),
                        Zenith.Box({
                            id = "btn_reset_preset_geometry",
                            direction = "row",
                            align_items = "center",
                            justify_content = "center",
                            gap = 8,
                            width = 365,
                            height = 68,
                            background = Theme.surface_variant,
                            border_width = 1,
                            border_color = Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                apply_preset(active_def)
                            end,
                            children = {
                                Zenith.Text({ text = "󰦛", font_size = 15, color = Theme.primary }),
                                Zenith.Box({
                                    direction = "column",
                                    gap = 1,
                                    max_width = 240,
                                    children = {
                                        Zenith.Text({ text = "Restaurar Geometria Padrão", font_size = 11, font_weight = "bold", color = Theme.text }),
                                        Zenith.Text({ text = "Reverte valores para o padrão do preset.", font_size = 9, color = Theme.text_muted }),
                                    },
                                }),
                            },
                        }),
                    },
                }),
            },
        })
    end

    -- Tab 3 Content: Clusters & Surface Styling
    local function render_tab_clusters()
        return Zenith.Box({
            direction = "column",
            gap = 10,
            width = 740,
            children = {
                -- Section Header: Styling Scope
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    children = {
                        Zenith.Text({ text = "Escopo de Estilo (Styling Scope)", font_size = 13, font_weight = "bold", color = Theme.text }),
                        Zenith.Text({ text = "Escolha onde o fundo visual da barra é desenhado.", font_size = 10, color = Theme.text_muted }),
                    },
                }),

                -- Toggles Row 1: Root & Section
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        -- Root Background
                        Zenith.Box({
                            id = "toggle_root_background",
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = 365,
                            height = 50,
                            padding = { horizontal = 10, vertical = 6 },
                            background = if root_bg then Theme.primary_container else Theme.surface_variant,
                            border_width = 1,
                            border_color = if root_bg then Theme.primary else Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                Store.set("bar.styling_scope.root_background", not root_bg)
                            end,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    max_width = 230,
                                    children = {
                                        Zenith.Text({ text = "󰘵", font_size = 14, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Fundo Contínuo da Raiz", font_size = 11, font_weight = "medium", color = Theme.text }),
                                                Zenith.Text({ text = "Superfície cobrindo a barra inteira", font_size = 9, color = Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Text({ text = if root_bg then "ATIVADO" else "DESATIVADO", font_size = 9, font_weight = "bold", color = if root_bg then Theme.primary else Theme.text_muted }),
                            },
                        }),
                        -- Section Background (3 Islands)
                        Zenith.Box({
                            id = "toggle_section_background",
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = 365,
                            height = 50,
                            padding = { horizontal = 10, vertical = 6 },
                            background = if section_bg then Theme.primary_container else Theme.surface_variant,
                            border_width = 1,
                            border_color = if section_bg then Theme.primary else Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                Store.set("bar.styling_scope.section_background", not section_bg)
                            end,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    max_width = 230,
                                    children = {
                                        Zenith.Text({ text = "󰟀", font_size = 14, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Fundo por Ilha / Seção", font_size = 11, font_weight = "medium", color = Theme.text }),
                                                Zenith.Text({ text = "Cada cluster ganha seu card flutuante", font_size = 9, color = Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Text({ text = if section_bg then "ATIVADO" else "DESATIVADO", font_size = 9, font_weight = "bold", color = if section_bg then Theme.primary else Theme.text_muted }),
                            },
                        }),
                    },
                }),

                -- Toggles Row 2: Bento & Compact
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        -- Widget Background (Bento)
                        Zenith.Box({
                            id = "toggle_widget_background",
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = 365,
                            height = 50,
                            padding = { horizontal = 10, vertical = 6 },
                            background = if widget_bg then Theme.primary_container else Theme.surface_variant,
                            border_width = 1,
                            border_color = if widget_bg then Theme.primary else Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                Store.set("bar.styling_scope.widget_background", not widget_bg)
                            end,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    max_width = 230,
                                    children = {
                                        Zenith.Text({ text = "󰕰", font_size = 14, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Fundo por Módulo (Bento)", font_size = 11, font_weight = "medium", color = Theme.text }),
                                                Zenith.Text({ text = "Cada slot ganha card independente", font_size = 9, color = Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Text({ text = if widget_bg then "ATIVADO" else "DESATIVADO", font_size = 9, font_weight = "bold", color = if widget_bg then Theme.primary else Theme.text_muted }),
                            },
                        }),
                        -- Compact Mode
                        Zenith.Box({
                            id = "toggle_compact_mode",
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = 365,
                            height = 50,
                            padding = { horizontal = 10, vertical = 6 },
                            background = if is_compact then Theme.primary_container else Theme.surface_variant,
                            border_width = 1,
                            border_color = if is_compact then Theme.primary else Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                Store.set("bar.styling_scope.compact_mode", not is_compact)
                            end,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    max_width = 230,
                                    children = {
                                        Zenith.Text({ text = "󰍹", font_size = 14, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Modo Compacto", font_size = 11, font_weight = "medium", color = Theme.text }),
                                                Zenith.Text({ text = "Densidade alta e padding reduzido", font_size = 9, color = Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Text({ text = if is_compact then "ATIVADO" else "DESATIVADO", font_size = 9, font_weight = "bold", color = if is_compact then Theme.primary else Theme.text_muted }),
                            },
                        }),
                    },
                }),

                -- Toggles Row 3: Center Capsule & Hide Center
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        -- Center Capsule
                        Zenith.Box({
                            id = "toggle_auto_width_center",
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = 365,
                            height = 50,
                            padding = { horizontal = 10, vertical = 6 },
                            background = if auto_width then Theme.primary_container else Theme.surface_variant,
                            border_width = 1,
                            border_color = if auto_width then Theme.primary else Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                Store.set("bar.styling_scope.auto_width_center", not auto_width)
                            end,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    max_width = 230,
                                    children = {
                                        Zenith.Text({ text = "󰺕", font_size = 14, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Cápsula Centralizada", font_size = 11, font_weight = "medium", color = Theme.text }),
                                                Zenith.Text({ text = "Largura auto centralizada na tela", font_size = 9, color = Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Text({ text = if auto_width then "ATIVADA" else "DESATIVADA", font_size = 9, font_weight = "bold", color = if auto_width then Theme.primary else Theme.text_muted }),
                            },
                        }),
                        -- Hide Center
                        Zenith.Box({
                            id = "toggle_hide_center",
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = 365,
                            height = 50,
                            padding = { horizontal = 10, vertical = 6 },
                            background = if hide_center then Theme.primary_container else Theme.surface_variant,
                            border_width = 1,
                            border_color = if hide_center then Theme.primary else Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                Store.set("bar.styling_scope.hide_center", not hide_center)
                            end,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    max_width = 230,
                                    children = {
                                        Zenith.Text({ text = "󰓡", font_size = 14, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Ocultar Cluster Central", font_size = 11, font_weight = "medium", color = Theme.text }),
                                                Zenith.Text({ text = "Deixa o centro livre (layout HUD)", font_size = 9, color = Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Text({ text = if hide_center then "ATIVADO" else "DESATIVADO", font_size = 9, font_weight = "bold", color = if hide_center then Theme.primary else Theme.text_muted }),
                            },
                        }),
                    },
                }),

                -- Section Header: Clusters Control
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    margin = { top = 4 },
                    children = {
                        Zenith.Text({ text = "Controle dos 3 Clusters & Slots", font_size = 13, font_weight = "bold", color = Theme.text }),
                        Zenith.Text({ text = "Defina a visibilidade e a quantidade de slots guias em cada cluster estrutural.", font_size = 10, color = Theme.text_muted }),
                    },
                }),

                -- Clusters Visibility & Slots
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        -- Toggle Left Cluster
                        Zenith.Box({
                            id = "toggle_cluster_left",
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = 365,
                            height = 50,
                            padding = { horizontal = 10, vertical = 6 },
                            background = if show_left then Theme.primary_container else Theme.surface_variant,
                            border_width = 1,
                            border_color = if show_left then Theme.primary else Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                Store.set("bar.cluster_left_visible", not show_left)
                            end,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    max_width = 230,
                                    children = {
                                        Zenith.Text({ text = "󰘵", font_size = 14, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Cluster Esquerda", font_size = 11, font_weight = "medium", color = Theme.text }),
                                                Zenith.Text({ text = "Ativar slot estrutural da esquerda", font_size = 9, color = Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Text({ text = if show_left then "VISÍVEL" else "OCULTO", font_size = 9, font_weight = "bold", color = if show_left then Theme.primary else Theme.text_muted }),
                            },
                        }),
                        -- Toggle Right Cluster
                        Zenith.Box({
                            id = "toggle_cluster_right",
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = 365,
                            height = 50,
                            padding = { horizontal = 10, vertical = 6 },
                            background = if show_right then Theme.primary_container else Theme.surface_variant,
                            border_width = 1,
                            border_color = if show_right then Theme.primary else Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                Store.set("bar.cluster_right_visible", not show_right)
                            end,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    max_width = 230,
                                    children = {
                                        Zenith.Text({ text = "󰘵", font_size = 14, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Cluster Direita", font_size = 11, font_weight = "medium", color = Theme.text }),
                                                Zenith.Text({ text = "Ativar slot estrutural da direita", font_size = 9, color = Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Text({ text = if show_right then "VISÍVEL" else "OCULTO", font_size = 9, font_weight = "bold", color = if show_right then Theme.primary else Theme.text_muted }),
                            },
                        }),
                    },
                }),

                -- Slots Count Stepper & Opacity
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        make_stepper("stepper_cluster_slots", "Slots por Cluster", "󰕰", cluster_slots, 1, 6, 1, { 1, 2, 3, 4, 6 }, function(new_s)
                            Store.set("bar.cluster_slots", new_s)
                        end),
                        make_stepper("stepper_bar_opacity", "Opacidade Superfície", "󰺕", math.floor(opacity * 100), 10, 100, 10, { 50, 75, 90, 100 }, function(new_op)
                            Store.set("bar.opacity", new_op / 100.0)
                        end),
                    },
                }),

                -- Section Header: Widget Placement in Bar Clusters
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    margin = { top = 6 },
                    children = {
                        Zenith.Text({ text = "Alocação de Widgets nos 3 Clusters da Barra", font_size = 13, font_weight = "bold", color = Theme.text }),
                        Zenith.Text({ text = "Configure em qual seção da barra (Esquerda, Centro, Direita) e em qual vaga (1, 2 ou 3) o relógio é posicionado.", font_size = 10, color = Theme.text_muted }),
                    },
                }),

                -- Clock Widget Position & Slot Card
                Zenith.Box({
                    id = "card_clusters_clock_widget",
                    direction = "column",
                    gap = 10,
                    width = "100%",
                    padding = { horizontal = 14, vertical = 10 },
                    background = Theme.surface_variant,
                    border_width = 1,
                    border_color = if clock_enabled then Theme.primary else Theme.border,
                    border_radius = 10,
                    children = {
                        -- Card Header
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = "100%",
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 8,
                                    children = {
                                        Zenith.Text({ text = "󰅐", font_size = 16, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Posicionamento do Widget de Data e Hora", font_size = 12, font_weight = "bold", color = Theme.text }),
                                                Zenith.Text({
                                                    text = "Alocado em: Seção " .. (if clock_position == "center" then "Centro" elseif clock_position == "left" then "Esquerda" else "Direita") .. " • Vaga " .. tostring(clock_slot) .. " • " .. (if clock_enabled then "Ativo" else "Desativado"),
                                                    font_size = 9,
                                                    color = Theme.text_muted,
                                                }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Box({
                                    id = "btn_goto_clock_settings",
                                    direction = "row",
                                    align_items = "center",
                                    padding = { horizontal = 8, vertical = 4 },
                                    background = Theme.surface,
                                    border_width = 1,
                                    border_color = Theme.border,
                                    border_radius = 6,
                                    cursor = "pointer",
                                    on_click = function()
                                        Store.set("settings.active_category", "clock")
                                    end,
                                    children = {
                                        Zenith.Text({ text = "Configurar no Menu Hora e Data 󰅂", font_size = 9, font_weight = "bold", color = Theme.primary }),
                                    },
                                }),
                            },
                        }),

                        -- Section Selector: Esquerda, Centro, Direita
                        Zenith.Box({
                            direction = "column",
                            gap = 4,
                            width = "100%",
                            children = {
                                Zenith.Text({ text = "Seção da Barra (Cluster):", font_size = 10, font_weight = "bold", color = Theme.text }),
                                Zenith.Box({
                                    direction = "row",
                                    gap = 8,
                                    width = "100%",
                                    children = {
                                        Zenith.Box({
                                            id = "btn_clock_pos_left",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if clock_position == "left" then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if clock_position == "left" then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.clock.position", "left")
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰘵", font_size = 11, color = if clock_position == "left" then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Esquerda", font_size = 10, font_weight = if clock_position == "left" then "bold" else "medium", color = if clock_position == "left" then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                        Zenith.Box({
                                            id = "btn_clock_pos_center",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if clock_position == "center" then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if clock_position == "center" then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.clock.position", "center")
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰺕", font_size = 11, color = if clock_position == "center" then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Centro", font_size = 10, font_weight = if clock_position == "center" then "bold" else "medium", color = if clock_position == "center" then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                        Zenith.Box({
                                            id = "btn_clock_pos_right",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if clock_position == "right" then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if clock_position == "right" then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.clock.position", "right")
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰘵", font_size = 11, color = if clock_position == "right" then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Direita", font_size = 10, font_weight = if clock_position == "right" then "bold" else "medium", color = if clock_position == "right" then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                            },
                        }),

                        -- Vaga Selector (1, 2, 3)
                        Zenith.Box({
                            direction = "column",
                            gap = 4,
                            width = "100%",
                            children = {
                                Zenith.Text({ text = "Vaga na Seção Selecionada (1 a 3):", font_size = 10, font_weight = "bold", color = Theme.text }),
                                Zenith.Box({
                                    direction = "row",
                                    gap = 8,
                                    width = "100%",
                                    children = {
                                        Zenith.Box({
                                            id = "btn_clock_slot_1",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if clock_slot == 1 then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if clock_slot == 1 then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.clock.slot", 1)
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰎤", font_size = 11, color = if clock_slot == 1 then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Vaga 1", font_size = 10, font_weight = if clock_slot == 1 then "bold" else "medium", color = if clock_slot == 1 then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                        Zenith.Box({
                                            id = "btn_clock_slot_2",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if clock_slot == 2 then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if clock_slot == 2 then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.clock.slot", 2)
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰎧", font_size = 11, color = if clock_slot == 2 then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Vaga 2", font_size = 10, font_weight = if clock_slot == 2 then "bold" else "medium", color = if clock_slot == 2 then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                        Zenith.Box({
                                            id = "btn_clock_slot_3",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if clock_slot == 3 then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if clock_slot == 3 then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.clock.slot", 3)
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰎪", font_size = 11, color = if clock_slot == 3 then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Vaga 3", font_size = 10, font_weight = if clock_slot == 3 then "bold" else "medium", color = if clock_slot == 3 then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                            },
                        }),
                    },
                }),

                -- Telemetry Widget Position & Slot Card
                Zenith.Box({
                    id = "card_clusters_telemetry_widget",
                    direction = "column",
                    gap = 10,
                    width = "100%",
                    padding = { horizontal = 14, vertical = 10 },
                    background = Theme.surface_variant,
                    border_width = 1,
                    border_color = if telemetry_enabled then Theme.primary else Theme.border,
                    border_radius = 10,
                    children = {
                        -- Card Header
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = "100%",
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 8,
                                    children = {
                                        Zenith.Text({ text = "󰍛", font_size = 16, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Posicionamento do Widget de Telemetria (CPU & RAM)", font_size = 12, font_weight = "bold", color = Theme.text }),
                                                Zenith.Text({
                                                    text = "Alocado em: Seção " .. (if telemetry_position == "center" then "Centro" elseif telemetry_position == "left" then "Esquerda" else "Direita") .. " • Vaga " .. tostring(telemetry_slot) .. " • " .. (if telemetry_enabled then "Ativo" else "Desativado"),
                                                    font_size = 9,
                                                    color = Theme.text_muted,
                                                }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Box({
                                    id = "btn_goto_telemetry_settings",
                                    direction = "row",
                                    align_items = "center",
                                    padding = { horizontal = 8, vertical = 4 },
                                    background = Theme.surface,
                                    border_width = 1,
                                    border_color = Theme.border,
                                    border_radius = 6,
                                    cursor = "pointer",
                                    on_click = function()
                                        Store.set("settings.active_category", "telemetry")
                                    end,
                                    children = {
                                        Zenith.Text({ text = "Configurar no Menu Telemetria 󰅂", font_size = 9, font_weight = "bold", color = Theme.primary }),
                                    },
                                }),
                            },
                        }),

                        -- Section Selector: Esquerda, Centro, Direita
                        Zenith.Box({
                            direction = "column",
                            gap = 4,
                            width = "100%",
                            children = {
                                Zenith.Text({ text = "Seção da Barra (Cluster):", font_size = 10, font_weight = "bold", color = Theme.text }),
                                Zenith.Box({
                                    direction = "row",
                                    gap = 8,
                                    width = "100%",
                                    children = {
                                        Zenith.Box({
                                            id = "btn_telem_pos_left",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if telemetry_position == "left" then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if telemetry_position == "left" then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.telemetry.position", "left")
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰘵", font_size = 11, color = if telemetry_position == "left" then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Esquerda", font_size = 10, font_weight = if telemetry_position == "left" then "bold" else "medium", color = if telemetry_position == "left" then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                        Zenith.Box({
                                            id = "btn_telem_pos_center",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if telemetry_position == "center" then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if telemetry_position == "center" then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.telemetry.position", "center")
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰺕", font_size = 11, color = if telemetry_position == "center" then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Centro", font_size = 10, font_weight = if telemetry_position == "center" then "bold" else "medium", color = if telemetry_position == "center" then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                        Zenith.Box({
                                            id = "btn_telem_pos_right",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if telemetry_position == "right" then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if telemetry_position == "right" then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.telemetry.position", "right")
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰘵", font_size = 11, color = if telemetry_position == "right" then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Direita", font_size = 10, font_weight = if telemetry_position == "right" then "bold" else "medium", color = if telemetry_position == "right" then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                            },
                        }),

                        -- Vaga Selector (1, 2, 3)
                        Zenith.Box({
                            direction = "column",
                            gap = 4,
                            width = "100%",
                            children = {
                                Zenith.Text({ text = "Vaga na Seção Selecionada (1 a 3):", font_size = 10, font_weight = "bold", color = Theme.text }),
                                Zenith.Box({
                                    direction = "row",
                                    gap = 8,
                                    width = "100%",
                                    children = {
                                        Zenith.Box({
                                            id = "btn_telem_slot_1",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if telemetry_slot == 1 then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if telemetry_slot == 1 then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.telemetry.slot", 1)
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰎤", font_size = 11, color = if telemetry_slot == 1 then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Vaga 1", font_size = 10, font_weight = if telemetry_slot == 1 then "bold" else "medium", color = if telemetry_slot == 1 then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                        Zenith.Box({
                                            id = "btn_telem_slot_2",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if telemetry_slot == 2 then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if telemetry_slot == 2 then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.telemetry.slot", 2)
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰎧", font_size = 11, color = if telemetry_slot == 2 then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Vaga 2", font_size = 10, font_weight = if telemetry_slot == 2 then "bold" else "medium", color = if telemetry_slot == 2 then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                        Zenith.Box({
                                            id = "btn_telem_slot_3",
                                            direction = "row",
                                            align_items = "center",
                                            justify_content = "center",
                                            gap = 6,
                                            flex_grow = 1,
                                            height = 34,
                                            background = if telemetry_slot == 3 then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if telemetry_slot == 3 then Theme.primary else Theme.border,
                                            border_radius = 6,
                                            cursor = "pointer",
                                            on_click = function()
                                                Store.set("bar.telemetry.slot", 3)
                                            end,
                                            children = {
                                                Zenith.Text({ text = "󰎪", font_size = 11, color = if telemetry_slot == 3 then Theme.primary else Theme.text_muted }),
                                                Zenith.Text({ text = "Vaga 3", font_size = 10, font_weight = if telemetry_slot == 3 then "bold" else "medium", color = if telemetry_slot == 3 then Theme.text else Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                            },
                        }),
                    },
                }),
            },
        })
    end

    -- Tab 4 Content: Behavior & Wayland
    local function render_tab_behavior()
        return Zenith.Box({
            direction = "column",
            gap = 10,
            width = 740,
            children = {
                -- Section Header
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    children = {
                        Zenith.Text({ text = "Comportamento da Barra & Janelas", font_size = 13, font_weight = "bold", color = Theme.text }),
                        Zenith.Text({ text = "Gerencie o Auto-Hide Inteligente, a Exclusive Zone e a camada Wayland.", font_size = 10, color = Theme.text_muted }),
                    },
                }),

                -- Auto-hide & Exclusive Zone Row
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        -- Auto-Hide Toggle
                        Zenith.Box({
                            id = "toggle_bar_autohide",
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = 365,
                            height = 50,
                            padding = { horizontal = 10, vertical = 6 },
                            background = if autohide then Theme.primary_container else Theme.surface_variant,
                            border_width = 1,
                            border_color = if autohide then Theme.primary else Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                local next_ah = not autohide
                                Store.set("barAutoHide", next_ah)
                                Store.set("bar.autoHide", next_ah)
                                Store.set("bar.styling_scope.autohide", next_ah)
                            end,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    max_width = 230,
                                    children = {
                                        Zenith.Text({ text = "󱂬", font_size = 14, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Auto-Hide Inteligente", font_size = 11, font_weight = "medium", color = Theme.text }),
                                                Zenith.Text({ text = "Oculta sob colisão com janelas", font_size = 9, color = Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Text({ text = if autohide then "ATIVADO" else "DESATIVADO", font_size = 9, font_weight = "bold", color = if autohide then Theme.primary else Theme.text_muted }),
                            },
                        }),
                        -- Exclusive Zone Toggle
                        Zenith.Box({
                            id = "toggle_exclusive_zone",
                            direction = "row",
                            align_items = "center",
                            justify_content = "space_between",
                            width = 365,
                            height = 50,
                            padding = { horizontal = 10, vertical = 6 },
                            background = if exclusive_zone then Theme.primary_container else Theme.surface_variant,
                            border_width = 1,
                            border_color = if exclusive_zone then Theme.primary else Theme.border,
                            border_radius = 8,
                            cursor = "pointer",
                            on_click = function()
                                Store.set("bar.exclusive_zone", not exclusive_zone)
                            end,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    max_width = 230,
                                    children = {
                                        Zenith.Text({ text = "󰍹", font_size = 14, color = Theme.primary }),
                                        Zenith.Box({
                                            direction = "column",
                                            gap = 1,
                                            children = {
                                                Zenith.Text({ text = "Reserva de Espaço", font_size = 11, font_weight = "medium", color = Theme.text }),
                                                Zenith.Text({ text = "Janelas não cobrem a barra visível", font_size = 9, color = Theme.text_muted }),
                                            },
                                        }),
                                    },
                                }),
                                Zenith.Text({ text = if exclusive_zone then "ATIVADA" else "DESATIVADA", font_size = 9, font_weight = "bold", color = if exclusive_zone then Theme.primary else Theme.text_muted }),
                            },
                        }),
                    },
                }),

                -- Auto-Hide Mode & Trigger Strip Row
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        -- Mode Selector (Smart vs Always)
                        Zenith.Box({
                            direction = "column",
                            justify_content = "space_between",
                            width = 365,
                            height = 68,
                            padding = { horizontal = 10, vertical = 6 },
                            background = Theme.surface_variant,
                            border_width = 1,
                            border_color = Theme.border,
                            border_radius = 8,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "space_between",
                                    width = "100%",
                                    children = {
                                        Zenith.Text({ text = "Modo de Ocultação", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        Zenith.Text({ text = if autohide_mode == "always" then "ESTRITO" else "COLISÃO", font_size = 10, font_weight = "bold", color = Theme.primary }),
                                    },
                                }),
                                Zenith.Box({
                                    direction = "row",
                                    gap = 4,
                                    children = {
                                        Zenith.Box({
                                            id = "btn_mode_smart",
                                            padding = { horizontal = 8, vertical = 4 },
                                            background = if autohide_mode ~= "always" then Theme.primary else Theme.surface,
                                            border_width = 1,
                                            border_color = if autohide_mode ~= "always" then Theme.primary else Theme.border,
                                            border_radius = 4,
                                            cursor = "pointer",
                                            on_click = function() Store.set("bar.autohide_mode", "smart") end,
                                            children = { Zenith.Text({ text = "Inteligente (Colisão)", font_size = 9, font_weight = "bold", color = if autohide_mode ~= "always" then "#ffffff" else Theme.text }) },
                                        }),
                                        Zenith.Box({
                                            id = "btn_mode_always",
                                            padding = { horizontal = 8, vertical = 4 },
                                            background = if autohide_mode == "always" then Theme.primary else Theme.surface,
                                            border_width = 1,
                                            border_color = if autohide_mode == "always" then Theme.primary else Theme.border,
                                            border_radius = 4,
                                            cursor = "pointer",
                                            on_click = function() Store.set("bar.autohide_mode", "always") end,
                                            children = { Zenith.Text({ text = "Estrito (Sempre)", font_size = 9, font_weight = "bold", color = if autohide_mode == "always" then "#ffffff" else Theme.text }) },
                                        }),
                                    },
                                }),
                            },
                        }),
                        -- Trigger Strip & Fullscreen Guard
                        Zenith.Box({
                            direction = "column",
                            justify_content = "space_between",
                            width = 365,
                            height = 68,
                            padding = { horizontal = 10, vertical = 6 },
                            background = Theme.surface_variant,
                            border_width = 1,
                            border_color = Theme.border,
                            border_radius = 8,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "space_between",
                                    width = "100%",
                                    children = {
                                        Zenith.Text({ text = "Zona de Gatilho / Tela Cheia", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        Zenith.Text({ text = string.format("%dpx", trigger_h), font_size = 10, font_weight = "bold", color = Theme.primary }),
                                    },
                                }),
                                Zenith.Box({
                                    direction = "row",
                                    gap = 4,
                                    children = {
                                        Zenith.Box({
                                            id = "btn_trigger_3",
                                            padding = { horizontal = 8, vertical = 4 },
                                            background = if trigger_h == 3 then Theme.primary else Theme.surface,
                                            border_width = 1,
                                            border_color = if trigger_h == 3 then Theme.primary else Theme.border,
                                            border_radius = 4,
                                            cursor = "pointer",
                                            on_click = function() Store.set("bar.trigger_height", 3) end,
                                            children = { Zenith.Text({ text = "3px", font_size = 9, font_weight = "bold", color = if trigger_h == 3 then "#ffffff" else Theme.text }) },
                                        }),
                                        Zenith.Box({
                                            id = "btn_trigger_6",
                                            padding = { horizontal = 8, vertical = 4 },
                                            background = if trigger_h == 6 then Theme.primary else Theme.surface,
                                            border_width = 1,
                                            border_color = if trigger_h == 6 then Theme.primary else Theme.border,
                                            border_radius = 4,
                                            cursor = "pointer",
                                            on_click = function() Store.set("bar.trigger_height", 6) end,
                                            children = { Zenith.Text({ text = "6px", font_size = 9, font_weight = "bold", color = if trigger_h == 6 then "#ffffff" else Theme.text }) },
                                        }),
                                        Zenith.Box({
                                            id = "btn_trigger_10",
                                            padding = { horizontal = 8, vertical = 4 },
                                            background = if trigger_h == 10 then Theme.primary else Theme.surface,
                                            border_width = 1,
                                            border_color = if trigger_h == 10 then Theme.primary else Theme.border,
                                            border_radius = 4,
                                            cursor = "pointer",
                                            on_click = function() Store.set("bar.trigger_height", 10) end,
                                            children = { Zenith.Text({ text = "10px", font_size = 9, font_weight = "bold", color = if trigger_h == 10 then "#ffffff" else Theme.text }) },
                                        }),
                                        Zenith.Box({
                                            id = "btn_toggle_fs_guard",
                                            padding = { horizontal = 6, vertical = 4 },
                                            background = if block_fullscreen then Theme.primary_container else Theme.surface,
                                            border_width = 1,
                                            border_color = if block_fullscreen then Theme.primary else Theme.border,
                                            border_radius = 4,
                                            cursor = "pointer",
                                            on_click = function() Store.set("bar.autohide_block_fullscreen", not block_fullscreen) end,
                                            children = { Zenith.Text({ text = if block_fullscreen then "󰍹 Fullscreen OFF" else "󰍹 FS Livre", font_size = 8, font_weight = "bold", color = if block_fullscreen then Theme.primary else Theme.text_muted }) },
                                        }),
                                    },
                                }),
                            },
                        }),
                    },
                }),

                -- Delay Stepper & Layer Selector
                Zenith.Box({
                    direction = "row",
                    gap = 10,
                    width = "100%",
                    children = {
                        make_stepper("stepper_bar_autohide_delay", "Atraso Ocultação", "󰔚", autohide_delay, 150, 1000, 50, { 250, 450, 600, 800 }, function(new_d)
                            Store.set("barAutoHideDelayMs", new_d)
                        end),
                        -- Layer Selector Box
                        Zenith.Box({
                            direction = "column",
                            justify_content = "space_between",
                            width = 365,
                            height = 68,
                            padding = { horizontal = 10, vertical = 6 },
                            background = Theme.surface_variant,
                            border_width = 1,
                            border_color = Theme.border,
                            border_radius = 8,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "space_between",
                                    width = "100%",
                                    children = {
                                        Zenith.Text({ text = "Camada Wayland Layer-Shell", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        Zenith.Text({ text = string.upper(layer), font_size = 10, font_weight = "bold", color = Theme.primary }),
                                    },
                                }),
                                Zenith.Box({
                                    direction = "row",
                                    gap = 4,
                                    children = {
                                        Zenith.Box({
                                            id = "btn_layer_top",
                                            padding = { horizontal = 10, vertical = 4 },
                                            background = if layer == "top" then Theme.primary else Theme.surface,
                                            border_width = 1,
                                            border_color = if layer == "top" then Theme.primary else Theme.border,
                                            border_radius = 4,
                                            cursor = "pointer",
                                            on_click = function() Store.set("bar.layer", "top") end,
                                            children = { Zenith.Text({ text = "Top", font_size = 9, font_weight = "bold", color = if layer == "top" then "#ffffff" else Theme.text }) },
                                        }),
                                        Zenith.Box({
                                            id = "btn_layer_bottom",
                                            padding = { horizontal = 10, vertical = 4 },
                                            background = if layer == "bottom" then Theme.primary else Theme.surface,
                                            border_width = 1,
                                            border_color = if layer == "bottom" then Theme.primary else Theme.border,
                                            border_radius = 4,
                                            cursor = "pointer",
                                            on_click = function() Store.set("bar.layer", "bottom") end,
                                            children = { Zenith.Text({ text = "Bottom", font_size = 9, font_weight = "bold", color = if layer == "bottom" then "#ffffff" else Theme.text }) },
                                        }),
                                        Zenith.Box({
                                            id = "btn_layer_overlay",
                                            padding = { horizontal = 10, vertical = 4 },
                                            background = if layer == "overlay" then Theme.primary else Theme.surface,
                                            border_width = 1,
                                            border_color = if layer == "overlay" then Theme.primary else Theme.border,
                                            border_radius = 4,
                                            cursor = "pointer",
                                            on_click = function() Store.set("bar.layer", "overlay") end,
                                            children = { Zenith.Text({ text = "Overlay", font_size = 9, font_weight = "bold", color = if layer == "overlay" then "#ffffff" else Theme.text }) },
                                        }),
                                    },
                                }),
                            },
                        }),
                    },
                }),

                -- Monitor Mode Selector
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = 740,
                    padding = { horizontal = 10, vertical = 8 },
                    background = Theme.surface_variant,
                    border_width = 1,
                    border_color = Theme.border,
                    border_radius = 8,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            max_width = 460,
                            children = {
                                Zenith.Text({ text = "󰍹", font_size = 14, color = Theme.primary }),
                                Zenith.Box({
                                    direction = "column",
                                    gap = 1,
                                    children = {
                                        Zenith.Text({ text = "Destino de Monitores", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        Zenith.Text({ text = "Renderizar barra em todas as telas ou apenas na principal", font_size = 9, color = Theme.text_muted }),
                                    },
                                }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            gap = 6,
                            children = {
                                Zenith.Box({
                                    id = "btn_mon_all",
                                    padding = { horizontal = 10, vertical = 5 },
                                    background = if monitor_mode == "all" then Theme.primary else Theme.surface,
                                    border_width = 1,
                                    border_color = if monitor_mode == "all" then Theme.primary else Theme.border,
                                    border_radius = 5,
                                    cursor = "pointer",
                                    on_click = function() Store.set("bar.monitor_mode", "all") end,
                                    children = { Zenith.Text({ text = "Todos Monitores", font_size = 10, font_weight = "bold", color = if monitor_mode == "all" then "#ffffff" else Theme.text }) },
                                }),
                                Zenith.Box({
                                    id = "btn_mon_primary",
                                    padding = { horizontal = 10, vertical = 5 },
                                    background = if monitor_mode == "primary" then Theme.primary else Theme.surface,
                                    border_width = 1,
                                    border_color = if monitor_mode == "primary" then Theme.primary else Theme.border,
                                    border_radius = 5,
                                    cursor = "pointer",
                                    on_click = function() Store.set("bar.monitor_mode", "primary") end,
                                    children = { Zenith.Text({ text = "Principal Apenas", font_size = 10, font_weight = "bold", color = if monitor_mode == "primary" then "#ffffff" else Theme.text }) },
                                }),
                            },
                        }),
                    },
                }),
            },
        })
    end

    -- Active tab view resolver
    local active_tab_content = if active_tab == "geometry" then render_tab_geometry()
        elseif active_tab == "clusters" then render_tab_clusters()
        elseif active_tab == "behavior" then render_tab_behavior()
        else render_tab_formats()

    return Zenith.Box({
        id = "settings_page_bar",
        direction = "column",
        width = "100%",
        height = 584,
        overflow = "scroll",
        gap = 12,
        padding = { horizontal = 0, top = 2, bottom = 36 },
        children = {
            -- Page Header
            Zenith.Box({
                direction = "column",
                gap = 2,
                width = 740,
                children = {
                    Zenith.Text({
                        text = "Configurações da Barra",
                        font_size = 17,
                        font_weight = "bold",
                        color = Theme.text,
                    }),
                    Zenith.Text({
                        text = "Catálogo de Formatos e Customização Estrutural da Barra de Status.",
                        font_size = 11,
                        color = Theme.text_muted,
                    }),
                },
            }),

            -- Interactive Live Preview (Always visible at top)
            make_live_bar_preview(),

            -- 4-Tab Navigation View Switcher (740px width)
            Zenith.Box({
                direction = "row",
                gap = 8,
                width = 740,
                children = {
                    make_tab_button("formats", "Formatos", "󰘵"),
                    make_tab_button("geometry", "Geometria", "󰆤"),
                    make_tab_button("clusters", "Clusters & Superfície", "󰟀"),
                    make_tab_button("behavior", "Comportamento", "󱂬"),
                },
            }),

            -- Active Sub-Tab View (Dynamically rendered, clean & fast)
            active_tab_content,
        },
    })
end

return BarPage
