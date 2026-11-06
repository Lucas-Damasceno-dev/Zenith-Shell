--!strict
-- Zenith Desktop Shell — Master Settings Hub (Settings-First Architecture)

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Strings = Zenith.import("core/strings")
local Formats = Zenith.import("bar/formats")
local AppearancePage = Zenith.import("settings/pages/appearance")
local DockPage = Zenith.import("settings/pages/dock")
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
local WIDGET_NAV_HEIGHT = 240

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
            height = 32,
            padding = { horizontal = 10, vertical = 4 },
            background = if is_active then Theme.primary_container else "transparent",
            border_radius = Theme.radius.md,
            hover_background = if is_active then nil else Theme.hover,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.settings.category", cat.id)
            end,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 10,
                    children = {
                        Zenith.Text({ text = cat.icon, font_size = 14, color = if is_active then Theme.primary else Theme.text_muted }),
                        Zenith.Text({ text = cat.label, font_size = 12, font_weight = if is_active then "semibold" else "regular", color = if is_active then Theme.primary else Theme.text }),
                    },
                }),
                Zenith.Box({ width = 6, height = 6, border_radius = 3, background = if enabled then Theme.primary else Theme.border }),
            },
        })
    end

    -- Item primário da sidebar: ícone + rótulo + selo de estado (mesma geometria para todos)
    local function primary_nav(item: { id: string, category: string, icon: string, label: string, badge: string, badge_on: boolean })
        local is_active = active_category == item.category
        return Zenith.Box({
            id = item.id,
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = 36,
            padding = { horizontal = 10, vertical = 4 },
            background = if is_active then Theme.primary_container else "transparent",
            border_radius = Theme.radius.md,
            hover_background = if is_active then nil else Theme.hover,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.settings.category", item.category)
            end,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 10,
                    children = {
                        Zenith.Text({ text = item.icon, font_size = 15, color = if is_active then Theme.primary else Theme.text_muted }),
                        Zenith.Text({ text = item.label, font_size = 13, font_weight = if is_active then "semibold" else "regular", color = if is_active then Theme.primary else Theme.text }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    padding = { horizontal = 6, vertical = 1 },
                    background = if item.badge_on then Theme.primary_container else Theme.surface_variant,
                    border_radius = Theme.radius.full,
                    children = {
                        Zenith.Text({ text = item.badge, font_size = Theme.font.caption, font_weight = "medium", color = if item.badge_on then Theme.primary else Theme.text_muted }),
                    },
                }),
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
        border_radius = Theme.radius.xl,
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
                                                border_radius = Theme.radius.md,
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
                                        text = "Configurações",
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

                            -- Navegação: Aparência, Barra, Hora e Data, Telemetria, widgets (rolável), Launcher
                            Zenith.Box({
                                direction = "column",
                                gap = 4,
                                width = "100%",
                                children = {
                                    primary_nav({ id = "nav_item_appearance", category = "appearance", icon = "󰏘", label = "Aparência", badge = if Theme.is_dark then "Escuro" else "Claro", badge_on = true }),
                                    primary_nav({ id = "nav_item_bar", category = "bar", icon = "󰘵", label = "Barra", badge = Strings.truncate(Formats.get(active_preset).name, 11), badge_on = true }),
                                    primary_nav({ id = "nav_item_clock", category = "clock", icon = "󰅐", label = "Hora e Data", badge = if clock_enabled then "Ativo" else "Oculto", badge_on = clock_enabled }),
                                    primary_nav({ id = "nav_item_telemetry", category = "telemetry", icon = "󰍛", label = "Telemetria", badge = if telemetry_enabled then "Ativo" else "Oculto", badge_on = telemetry_enabled }),
                                    primary_nav({ id = "nav_item_dock", category = "dock", icon = "󱂬", label = "Dock", badge = if Store.get("dock.enabled", false) == true then "Ativo" else "Oculto", badge_on = Store.get("dock.enabled", false) == true }),

                                    -- Widgets da barra com página dedicada (lista rolável)
                                    Zenith.Box({
                                        id = "settings_widget_nav",
                                        direction = "column",
                                        gap = 2,
                                        width = "100%",
                                        height = WIDGET_NAV_HEIGHT,
                                        overflow = "scroll",
                                        children = widget_nav_items,
                                    }),

                                    primary_nav({ id = "nav_item_launcher", category = "launcher", icon = "󰍉", label = "Launcher", badge = "Lista", badge_on = false }),
                                },
                            }),
                        },
                    }),

                    -- Bottom Footer: Architecture & Runtime Telemetry
                    Zenith.Box({
                        direction = "column",
                        gap = 4,
                        width = "100%",
                        padding = { horizontal = 10, vertical = 8 },
                        background = Theme.surface_variant,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                children = {
                                    Zenith.Box({ width = 6, height = 6, background = Theme.success, border_radius = 3 }),
                                    Zenith.Text({
                                        text = "Mudanças aplicadas ao vivo",
                                        font_size = 10,
                                        font_weight = "semibold",
                                        color = Theme.text,
                                    }),
                                },
                            }),
                            Zenith.Text({
                                text = "Clique direito na barra: menu",
                                font_size = Theme.font.caption,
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
                                    Zenith.Text({ text = "›", font_size = 12, color = Theme.outline }),
                                    Zenith.Text({ text = "Configurações", font_size = 12, color = Theme.text_muted }),
                                    Zenith.Text({ text = "›", font_size = 12, color = Theme.outline }),
                                    Zenith.Text({
                                        text = if active_category == "appearance" then "Aparência"
                                            elseif active_category == "dock" then "Dock"
                                            elseif active_category == "launcher" then "Launcher de Aplicativos"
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
                                border_radius = Theme.radius.md,
                                hover_background = Theme.surface_container_high,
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
                    if active_category == "appearance" then AppearancePage()
                    elseif active_category == "dock" then DockPage()
                    elseif active_category == "launcher" then LauncherPage()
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
