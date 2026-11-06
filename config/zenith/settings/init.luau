--!strict
-- Zenith Desktop Shell — Master Settings Hub (Settings-First Architecture)

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local BarPage = Zenith.import("settings/pages/bar")
local ClockPage = Zenith.import("settings/pages/clock")
local TelemetryPage = Zenith.import("settings/pages/telemetry")
local LauncherPage = Zenith.import("settings/pages/launcher")
local WorkspacesPage = Zenith.import("settings/pages/workspaces")
local WindowPage = Zenith.import("settings/pages/window")
local VolumePage = Zenith.import("settings/pages/volume")
local NetworkPage = Zenith.import("settings/pages/network")
local BatteryPage = Zenith.import("settings/pages/battery")
local MediaPage = Zenith.import("settings/pages/media")
local TrayPage = Zenith.import("settings/pages/tray")
local BluetoothPage = Zenith.import("settings/pages/bluetooth")
local BrightnessPage = Zenith.import("settings/pages/brightness")
local KeyboardPage = Zenith.import("settings/pages/keyboard")
local NotificationsPage = Zenith.import("settings/pages/notifications")
local PowerPage = Zenith.import("settings/pages/power")
local WeatherPage = Zenith.import("settings/pages/weather")
local ClipboardPage = Zenith.import("settings/pages/clipboard")
local RecorderPage = Zenith.import("settings/pages/recorder")
local CaffeinePage = Zenith.import("settings/pages/caffeine")
local DiskPage = Zenith.import("settings/pages/disk")

-- Categorias dos widgets da barra com página dedicada (id = ui.settings.category)
local WIDGET_CATEGORIES = {
    { id = "workspaces", icon = "󰕰", label = "Workspaces", breadcrumb = "Workspaces", page = WorkspacesPage },
    { id = "window", icon = "󰖯", label = "Janela Ativa", breadcrumb = "Janela Ativa", page = WindowPage },
    { id = "volume", icon = "󰕾", label = "Volume", breadcrumb = "Volume", page = VolumePage },
    { id = "network", icon = "󰤨", label = "Rede", breadcrumb = "Rede", page = NetworkPage },
    { id = "battery", icon = "󰁹", label = "Bateria", breadcrumb = "Bateria", page = BatteryPage },
    { id = "media", icon = "󰝚", label = "Mídia", breadcrumb = "Mídia", page = MediaPage },
    { id = "tray", icon = "󱊔", label = "Bandeja", breadcrumb = "Bandeja", page = TrayPage },
    { id = "bluetooth", icon = "󰂯", label = "Bluetooth", breadcrumb = "Bluetooth", page = BluetoothPage },
    { id = "brightness", icon = "󰃠", label = "Brilho", breadcrumb = "Brilho", page = BrightnessPage },
    { id = "keyboard", icon = "󰌌", label = "Teclado", breadcrumb = "Teclado", page = KeyboardPage },
    { id = "notifications", icon = "󰂚", label = "Notificações", breadcrumb = "Notificações", page = NotificationsPage },
    { id = "power", icon = "󰐥", label = "Energia", breadcrumb = "Energia", page = PowerPage },
    { id = "weather", icon = "󰖐", label = "Clima", breadcrumb = "Clima", page = WeatherPage },
    { id = "clipboard", icon = "󰅌", label = "Clipboard", breadcrumb = "Clipboard", page = ClipboardPage },
    { id = "recorder", icon = "󰑊", label = "Gravação", breadcrumb = "Gravação", page = RecorderPage },
    { id = "caffeine", icon = "󰅶", label = "Cafeína", breadcrumb = "Cafeína", page = CaffeinePage },
    { id = "disk", icon = "󰋊", label = "Disco", breadcrumb = "Disco", page = DiskPage },
}

-- Altura da lista rolável de widgets na barra lateral (17 categorias não cabem em 660px)
local WIDGET_NAV_HEIGHT = 300

local function Settings()
    local active_category = Store.get("ui.settings.category", "bar")
    local active_preset = Store.get("bar.format_preset", "split_islands")
    local clock_enabled = Store.get("bar.clock.enabled", true)
    local telemetry_enabled = Store.get("bar.telemetry.enabled", true)

    local active_widget_category = nil
    for _, cat in ipairs(WIDGET_CATEGORIES) do
        if cat.id == active_category then
            active_widget_category = cat
        end
    end

    local function widget_nav_item(cat: any)
        local is_active = active_category == cat.id
        local enabled = Store.get("bar." .. cat.id .. ".enabled", true) ~= false
        return Zenith.Box({
            id = "nav_item_" .. cat.id,
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = 34,
            padding = { horizontal = 12, vertical = 4 },
            background = if is_active then Theme.primary_container else "transparent",
            border_width = 1,
            border_color = if is_active then Theme.primary else "transparent",
            border_radius = 8,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.settings.category", cat.id)
            end,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    children = {
                        Zenith.Text({ text = cat.icon, font_size = 15, color = if is_active then Theme.primary else Theme.text_muted }),
                        Zenith.Text({ text = cat.label, font_size = 13, font_weight = if is_active then "semibold" else "regular", color = Theme.text }),
                    },
                }),
                Zenith.Box({ width = 6, height = 6, border_radius = 3, background = if enabled then Theme.primary else Theme.border }),
            },
        })
    end

    local widget_nav_items: { any } = {}
    for _, cat in ipairs(WIDGET_CATEGORIES) do
        table.insert(widget_nav_items, widget_nav_item(cat))
    end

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
                                            Store.set("ui.settings.category", "bar")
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
                                            Store.set("ui.settings.category", "clock")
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
                                            Store.set("ui.settings.category", "telemetry")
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

                                    -- Widgets da barra com página dedicada (lista rolável)
                                    Zenith.Box({
                                        id = "settings_widget_nav",
                                        direction = "column",
                                        gap = 4,
                                        width = "100%",
                                        height = WIDGET_NAV_HEIGHT,
                                        overflow = "scroll",
                                        children = widget_nav_items,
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
                                            Store.set("ui.settings.category", "launcher")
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
                                            elseif active_widget_category then active_widget_category.breadcrumb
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
                    elseif active_widget_category then active_widget_category.page()
                    else BarPage(),
                },
            }),
        },
    })
end

return Settings
