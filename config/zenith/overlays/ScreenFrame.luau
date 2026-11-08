--!strict
-- Zenith Desktop Shell — Bezel Full Screen Rails & Bezel Frame Overlay
-- Provides continuous cockpit-style side rails and perimeter screen framing with analytical concave fillets

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Formats = Zenith.import("bar/formats")

local function ScreenFrame()
    local preset = Formats.get(Store.get("bar.format_preset", "split_islands"))
    local is_bezel_rails = (preset.shape == "bezel_rails")

    if not is_bezel_rails then
        -- Inactive when not in bezel_rails preset
        return Zenith.Window({
            anchor = "all",
            layer = "top",
            keyboard = "none",
            exclusive_zone = 0,
            children = {},
        })
    end

    local bar_h = Store.get("bar.geometry.height", 36)
    local rail_w = 3
    local r = 18
    local custom_border_color = Theme.resolve(Store.get("bar.border_color_custom", nil), Theme.primary)
    local fill_color = Theme.surface

    -- Smooth analytical concave corner fillets
    local function make_corner(is_top: boolean, is_left: boolean)
        local path_fill, path_stroke
        if is_top and is_left then
            path_fill = string.format("M 0,0 L %d,0 A %d,%d 0 0,0 0,%d Z", r, r, r, r)
            path_stroke = string.format("M 0,%d A %d,%d 0 0,1 %d,0", r, r, r, r)
        elseif is_top and not is_left then
            path_fill = string.format("M %d,0 L 0,0 A %d,%d 0 0,0 %d,%d Z", r, r, r, r, r)
            path_stroke = string.format("M 0,0 A %d,%d 0 0,0 %d,%d", r, r, r, r)
        elseif not is_top and is_left then
            path_fill = string.format("M 0,%d L %d,%d A %d,%d 0 0,1 0,0 Z", r, r, r, r, r)
            path_stroke = string.format("M 0,0 A %d,%d 0 0,1 %d,%d", r, r, r, r)
        else
            path_fill = string.format("M %d,%d L 0,%d A %d,%d 0 0,1 %d,0 Z", r, r, r, r, r, r)
            path_stroke = string.format("M 0,%d A %d,%d 0 0,0 %d,0", r, r, r, r)
        end

        local stroke_elem = if custom_border_color and custom_border_color ~= "transparent"
            then string.format('<path d="%s" fill="none" stroke="%s" stroke-width="1.0" />', path_stroke, custom_border_color)
            else ""

        local svg = string.format(
            "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'><path d='%s' fill='%s' />%s</svg>",
            r, r, r, r, path_fill, fill_color, stroke_elem
        )

        return Zenith.Image({
            width = r,
            height = r,
            src = svg,
        })
    end

    -- Full perimeter frame with left rail, right rail, bottom rail, and 4 concave corners
    return Zenith.Window({
        anchor = "all",
        layer = "top",
        keyboard = "none",
        exclusive_zone = 0,
        children = {
            Zenith.Box({
                width = "100%",
                height = "100%",
                direction = "column",
                justify_content = "space_between",
                children = {
                    -- Top Corners Row (sits right beneath top status bar)
                    Zenith.Box({
                        width = "100%",
                        height = r,
                        margin = { top = bar_h },
                        direction = "row",
                        justify_content = "space_between",
                        children = {
                            make_corner(true, true),
                            make_corner(true, false),
                        },
                    }),

                    -- Perimeter Side Rails
                    Zenith.Box({
                        width = "100%",
                        flex_grow = 1,
                        direction = "row",
                        justify_content = "space_between",
                        children = {
                            -- Left Screen Rail
                            Zenith.Box({
                                width = rail_w,
                                height = "100%",
                                background = custom_border_color,
                                opacity = 0.85,
                            }),
                            -- Right Screen Rail
                            Zenith.Box({
                                width = rail_w,
                                height = "100%",
                                background = custom_border_color,
                                opacity = 0.85,
                            }),
                        },
                    }),

                    -- Bottom Corners & Bottom Rail
                    Zenith.Box({
                        width = "100%",
                        direction = "column",
                        children = {
                            Zenith.Box({
                                width = "100%",
                                height = r,
                                direction = "row",
                                justify_content = "space_between",
                                children = {
                                    make_corner(false, true),
                                    make_corner(false, false),
                                },
                            }),
                            -- Bottom Screen Perimeter Rail
                            Zenith.Box({
                                width = "100%",
                                height = rail_w,
                                background = custom_border_color,
                                opacity = 0.85,
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

return ScreenFrame
