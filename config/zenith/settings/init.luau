--!strict
-- Zenith Desktop Shell — Master Settings Hub (Settings-First Architecture)

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local BarPage = Zenith.import("settings/pages/bar")
local ClockPage = Zenith.import("settings/pages/clock")
local TelemetryPage = Zenith.import("settings/pages/telemetry")
local LauncherPage = Zenith.import("settings/pages/launcher")

local function Settings()
    local active_category = Store.get("settings.active_category", "bar")
    local active_preset = Store.get("bar.format_preset", "split_islands")
    local clock_enabled = Store.get("bar.clock.enabled", true)
    local telemetry_enabled = Store.get("bar.telemetry.enabled", true)

    return Zenith.Box({
        id = "zenith_settings_window",
        direction = "row",
        width = 1040,
        height = 660,
        background = Theme.background,
        border_width = 1,
        border_color = Theme.border,
        border_radius = 16,
        padding = 0,
        children = {
            -- Left Column: Navigation Sidebar (Strict single category: Barra)
            Zenith.Box({
                id = "settings_sidebar",
                direction = "column",
                justify_content = "space_between",
                width = 220,
                height = "100%",
                background = Theme.surface_container_low,
                border_width = 0,
                padding = 14,
                children = {
                    -- Top Group: Brand Header & Navigation Items
                    Zenith.Box({
                        direction = "column",
                        gap = 12,
                        width = "100%",
                        children = {
                            -- App branding
                            Zenith.Box({
                                direction = "column",
                                gap = 4,
                                padding = { horizontal = 6, vertical = 4 },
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
                                                width = 26,
                                                height = 26,
                                                background = Theme.primary_container,
                                                border_radius = 8,
                                                border_width = 1,
                                                border_color = Theme.primary,
                                                children = {
                                                    Zenith.Text({
                                                        text = "󰘵",
                                                        font_size = 15,
                                                        color = Theme.primary,
                                                    }),
                                                },
                                            }),
                                            Zenith.Text({
                                                text = "ZENITH SHELL",
                                                font_size = 14,
                                                font_weight = "bold",
                                                color = Theme.primary,
                                            }),
                                        },
                                    }),
                                    Zenith.Text({
                                        text = "Configurações Globais • Clean Slate",
                                        font_size = 10,
                                        color = Theme.text_muted,
                                    }),
                                },
                            }),

                            -- Divider
                            Zenith.Box({
                                width = "100%",
                                height = 1,
                                background = Theme.border,
                            }),

                            -- Navigation List: only "Barra"
                            Zenith.Box({
                                direction = "column",
                                gap = 6,
                                width = "100%",
                                children = {
                                    -- "Barra" Tab
                                    Zenith.Box({
                                        id = "nav_item_bar",
                                        direction = "row",
                                        align_items = "center",
                                        justify_content = "space_between",
                                        width = "100%",
                                        height = 40,
                                        padding = { horizontal = 12, vertical = 6 },
                                        background = if active_category == "bar" then Theme.primary_container else "transparent",
                                        border_width = 1,
                                        border_color = if active_category == "bar" then Theme.primary else "transparent",
                                        border_radius = 8,
                                        cursor = "pointer",
                                        on_click = function()
                                            Store.set("settings.active_category", "bar")
                                        end,
                                        children = {
                                            Zenith.Box({
                                                direction = "row",
                                                align_items = "center",
                                                gap = 8,
                                                children = {
                                                    Zenith.Text({
                                                        text = "󰘵",
                                                        font_size = 15,
                                                        color = if active_category == "bar" then Theme.primary else Theme.text_muted,
                                                    }),
                                                    Zenith.Text({
                                                        text = "Barra",
                                                        font_size = 13,
                                                        font_weight = if active_category == "bar" then "semibold" else "regular",
                                                        color = Theme.text,
                                                    }),
                                                },
                                            }),
                                            -- Preset pill indicator
                                            Zenith.Box({
                                                direction = "row",
                                                align_items = "center",
                                                padding = { horizontal = 6, vertical = 2 },
                                                background = Theme.surface,
                                                border_width = 1,
                                                border_color = Theme.border,
                                                border_radius = 4,
                                                children = {
                                                    Zenith.Text({
                                                        text = active_preset,
                                                        font_size = 9,
                                                        font_weight = "medium",
                                                        color = Theme.text_muted,
                                                    }),
                                                },
                                            }),
                                        },
                                    }),

                                    -- "Hora e Data" Tab (Dedicated Primary Category)
                                    Zenith.Box({
                                        id = "nav_item_clock",
                                        direction = "row",
                                        align_items = "center",
                                        justify_content = "space_between",
                                        width = "100%",
                                        height = 40,
                                        padding = { horizontal = 12, vertical = 6 },
                                        background = if active_category == "clock" then Theme.primary_container else "transparent",
                                        border_width = 1,
                                        border_color = if active_category == "clock" then Theme.primary else "transparent",
                                        border_radius = 8,
                                        cursor = "pointer",
                                        on_click = function()
                                            Store.set("settings.active_category", "clock")
                                        end,
                                        children = {
                                            Zenith.Box({
                                                direction = "row",
                                                align_items = "center",
                                                gap = 8,
                                                children = {
                                                    Zenith.Text({
                                                        text = "󰅐",
                                                        font_size = 15,
                                                        color = if active_category == "clock" then Theme.primary else Theme.text_muted,
                                                    }),
                                                    Zenith.Text({
                                                        text = "Hora e Data",
                                                        font_size = 13,
                                                        font_weight = if active_category == "clock" then "semibold" else "regular",
                                                        color = Theme.text,
                                                    }),
                                                },
                                            }),
                                            Zenith.Box({
                                                direction = "row",
                                                align_items = "center",
                                                padding = { horizontal = 6, vertical = 2 },
                                                background = Theme.surface,
                                                border_width = 1,
                                                border_color = Theme.border,
                                                border_radius = 4,
                                                children = {
                                                    Zenith.Text({
                                                        text = if clock_enabled then "Ativo" else "Oculto",
                                                        font_size = 9,
                                                        font_weight = "medium",
                                                        color = if clock_enabled then Theme.primary else Theme.text_muted,
                                                    }),
                                                },
                                            }),
                                        },
                                    }),

                                    -- "Telemetria" Tab (Dedicated Primary Category)
                                    Zenith.Box({
                                        id = "nav_item_telemetry",
                                        direction = "row",
                                        align_items = "center",
                                        justify_content = "space_between",
                                        width = "100%",
                                        height = 40,
                                        padding = { horizontal = 12, vertical = 6 },
                                        background = if active_category == "telemetry" then Theme.primary_container else "transparent",
                                        border_width = 1,
                                        border_color = if active_category == "telemetry" then Theme.primary else "transparent",
                                        border_radius = 8,
                                        cursor = "pointer",
                                        on_click = function()
                                            Store.set("settings.active_category", "telemetry")
                                        end,
                                        children = {
                                            Zenith.Box({
                                                direction = "row",
                                                align_items = "center",
                                                gap = 8,
                                                children = {
                                                    Zenith.Text({
                                                        text = "󰍛",
                                                        font_size = 15,
                                                        color = if active_category == "telemetry" then Theme.primary else Theme.text_muted,
                                                    }),
                                                    Zenith.Text({
                                                        text = "Telemetria",
                                                        font_size = 13,
                                                        font_weight = if active_category == "telemetry" then "semibold" else "regular",
                                                        color = Theme.text,
                                                    }),
                                                },
                                            }),
                                            Zenith.Box({
                                                direction = "row",
                                                align_items = "center",
                                                padding = { horizontal = 6, vertical = 2 },
                                                background = Theme.surface,
                                                border_width = 1,
                                                border_color = Theme.border,
                                                border_radius = 4,
                                                children = {
                                                    Zenith.Text({
                                                        text = if telemetry_enabled then "Ativo" else "Oculto",
                                                        font_size = 9,
                                                        font_weight = "medium",
                                                        color = if telemetry_enabled then Theme.primary else Theme.text_muted,
                                                    }),
                                                },
                                            }),
                                        },
                                    }),

                                    -- "Launcher" Tab (Below Barra in the column)
                                    Zenith.Box({
                                        id = "nav_item_launcher",
                                        direction = "row",
                                        align_items = "center",
                                        justify_content = "space_between",
                                        width = "100%",
                                        height = 40,
                                        padding = { horizontal = 12, vertical = 6 },
                                        background = if active_category == "launcher" then Theme.primary_container else "transparent",
                                        border_width = 1,
                                        border_color = if active_category == "launcher" then Theme.primary else "transparent",
                                        border_radius = 8,
                                        cursor = "pointer",
                                        on_click = function()
                                            Store.set("settings.active_category", "launcher")
                                        end,
                                        children = {
                                            Zenith.Box({
                                                direction = "row",
                                                align_items = "center",
                                                gap = 8,
                                                children = {
                                                    Zenith.Text({
                                                        text = "󰍉",
                                                        font_size = 15,
                                                        color = if active_category == "launcher" then Theme.primary else Theme.text_muted,
                                                    }),
                                                    Zenith.Text({
                                                        text = "Launcher",
                                                        font_size = 13,
                                                        font_weight = if active_category == "launcher" then "semibold" else "regular",
                                                        color = Theme.text,
                                                    }),
                                                },
                                            }),
                                            Zenith.Box({
                                                direction = "row",
                                                align_items = "center",
                                                padding = { horizontal = 6, vertical = 2 },
                                                background = Theme.surface,
                                                border_width = 1,
                                                border_color = Theme.border,
                                                border_radius = 4,
                                                children = {
                                                    Zenith.Text({
                                                        text = "Lista",
                                                        font_size = 9,
                                                        font_weight = "medium",
                                                        color = Theme.text_muted,
                                                    }),
                                                },
                                            }),
                                        },
                                    }),
                                },
                            }),
                        },
                    }),

                    -- Bottom Footer: Architecture & Runtime Telemetry
                    Zenith.Box({
                        direction = "column",
                        gap = 4,
                        padding = { horizontal = 8, vertical = 6 },
                        background = Theme.surface_variant,
                        border_width = 1,
                        border_color = Theme.border,
                        border_radius = 8,
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                children = {
                                    Zenith.Box({ width = 6, height = 6, background = "#50fa7b", border_radius = 3 }),
                                    Zenith.Text({
                                        text = "Live Zero-Delay Ativo",
                                        font_size = 10,
                                        font_weight = "semibold",
                                        color = Theme.text,
                                    }),
                                },
                            }),
                            Zenith.Text({
                                text = "Clique direito na barra para abrir.",
                                font_size = 9,
                                color = Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),

            -- Vertical Divider
            Zenith.Box({
                width = 1,
                height = "100%",
                background = Theme.border,
            }),

            -- Right Column: Main Content Area (clean 790px width area)
            Zenith.Box({
                id = "settings_content_area",
                direction = "column",
                flex_grow = 1,
                height = "100%",
                padding = { top = 14, bottom = 12, left = 16, right = 16 },
                children = {
                    -- Top bar with Breadcrumbs and Close button
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        width = "100%",
                        height = 32,
                        margin = { bottom = 8 },
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                children = {
                                    Zenith.Text({ text = "Zenith", font_size = 12, color = Theme.text_muted }),
                                    Zenith.Text({ text = "›", font_size = 12, color = Theme.border }),
                                    Zenith.Text({ text = "Configurações", font_size = 12, color = Theme.text_muted }),
                                    Zenith.Text({ text = "›", font_size = 12, color = Theme.border }),
                                    Zenith.Text({
                                        text = if active_category == "launcher" then "Launcher de Aplicativos"
                                            elseif active_category == "clock" then "Hora e Data"
                                            elseif active_category == "telemetry" then "Telemetria & Recursos"
                                            else "Barra de Status",
                                        font_size = 12,
                                        font_weight = "bold",
                                        color = Theme.primary,
                                    }),
                                },
                            }),
                            Zenith.Box({
                                id = "settings_close_btn",
                                direction = "row",
                                align_items = "center",
                                justify_content = "center",
                                width = 30,
                                height = 30,
                                background = Theme.surface_variant,
                                border_width = 1,
                                border_color = Theme.border,
                                border_radius = 8,
                                cursor = "pointer",
                                on_click = "popup:close",
                                children = {
                                    Zenith.Text({
                                        text = "󰅖",
                                        font_size = 13,
                                        color = Theme.text_muted,
                                    }),
                                },
                            }),
                        },
                    }),

                    -- Active Page View: Dynamic selection
                    if active_category == "launcher" then LauncherPage()
                    elseif active_category == "clock" then ClockPage()
                    elseif active_category == "telemetry" then TelemetryPage()
                    else BarPage(),
                },
            }),
        },
    })
end

return Settings
