--!strict
-- Zenith Desktop Shell — Modular System Telemetry Status Bar Widget
-- High-performance reactive CPU & Memory component with zero-overhead engine signal bindings

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

export type TelemetryWidgetProps = {
    compact: boolean?,
    widget_bg: boolean?,
    height: (number | string)?,
}

local function Telemetry(props: TelemetryWidgetProps?)
    local enabled = Store.get("bar.telemetry.enabled", true)
    if not enabled then
        return Zenith.Box({
            id = "zenith_telemetry_widget",
            direction = "row",
            width = 0,
            height = 0,
            children = {},
        })
    end

    local is_compact = if props and props.compact ~= nil then props.compact else Store.get("bar.styling_scope.compact_mode", false)
    local has_widget_bg = if props and props.widget_bg ~= nil then props.widget_bg else Store.get("bar.styling_scope.widget_background", false)

    local show_cpu = Store.get("bar.telemetry.show_cpu", true)
    local show_memory = Store.get("bar.telemetry.show_memory", true)
    local show_icons = Store.get("bar.telemetry.show_icons", true)
    local memory_format = Store.get("bar.telemetry.memory_format", "percent")
    local alert_threshold = math.max(50, math.min(99, Store.get("bar.telemetry.alert_threshold", 85)))
    local click_action = Store.get("bar.telemetry.click_action", "popup:toggle:Settings")

    -- Fallback static queries
    local raw_cpu_pct = 15
    local raw_mem_pct = 42
    local raw_mem_used_mb = 3400
    local raw_mem_total_mb = 16000

    pcall(function()
        if (Zenith :: any).Services and type((Zenith :: any).Services.cpu) == "function" then
            local c = (Zenith :: any).Services.cpu()
            if type(c) == "table" and c.percent then
                raw_cpu_pct = c.percent
            end
        end
        if (Zenith :: any).Services and type((Zenith :: any).Services.memory) == "function" then
            local m = (Zenith :: any).Services.memory()
            if type(m) == "table" then
                if m.percent then raw_mem_pct = m.percent end
                if m.used_mb then raw_mem_used_mb = m.used_mb end
                if m.total_mb then raw_mem_total_mb = m.total_mb end
            end
        end
    end)

    -- Reactive bindings or static formatted text
    local has_signals = (Zenith :: any).Signals ~= nil
    local cpu_text: any = nil
    if has_signals and (Zenith :: any).Signals.Cpu ~= nil then
        -- Direct zero-cost reactive binding with engine
        cpu_text = (Zenith :: any).Signals.Cpu
    else
        cpu_text = string.format("%d%%", raw_cpu_pct)
    end

    local mem_text: any = nil
    if memory_format == "gigabytes" then
        local used_gb = raw_mem_used_mb / 1024.0
        mem_text = string.format("%.1f GB", used_gb)
    elseif has_signals and (Zenith :: any).Signals.Memory ~= nil then
        mem_text = (Zenith :: any).Signals.Memory
    else
        mem_text = string.format("%d%%", raw_mem_pct)
    end

    -- Dynamic icon alerts based on threshold
    local cpu_icon_color = if raw_cpu_pct >= alert_threshold then Theme.error else Theme.primary
    local mem_icon_color = if raw_mem_pct >= alert_threshold then Theme.error else Theme.primary

    -- Container styling
    local bg_color = if has_widget_bg then Theme.alpha(Theme.surface, 0.85) else "transparent"
    local b_width = if has_widget_bg then 1 else 0
    local b_color = if has_widget_bg then Theme.border else "transparent"
    local b_radius = if has_widget_bg then 8 else 6
    local pad_h = if has_widget_bg then (if is_compact then 8 else 10) else (if is_compact then 4 else 6)
    local pad_v = if is_compact then 2 else 4

    local children: { any } = {}

    -- 1. CPU Metric Item
    if show_cpu then
        local cpu_row_children: { any } = {}
        if show_icons then
            table.insert(cpu_row_children, Zenith.Text({
                id = "telemetry_cpu_icon",
                text = "󰍛",
                font_size = Common.icon_size(is_compact),
                color = cpu_icon_color,
            }))
        end
        table.insert(cpu_row_children, Zenith.Text({
            id = "telemetry_cpu_text",
            text = cpu_text,
            font_size = Common.text_size(is_compact),
            font_weight = "bold",
            color = Theme.text,
        }))

        table.insert(children, Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 4,
            children = cpu_row_children,
        }))
    end

    -- 2. Visual Separator
    if show_cpu and show_memory then
        table.insert(children, Zenith.Box({
            id = "telemetry_separator",
            width = 1,
            height = if is_compact then 10 else 12,
            background = Theme.border,
            children = {},
        }))
    end

    -- 3. Memory Metric Item
    if show_memory then
        local mem_row_children: { any } = {}
        if show_icons then
            table.insert(mem_row_children, Zenith.Text({
                id = "telemetry_memory_icon",
                text = "󰘚",
                font_size = Common.icon_size(is_compact),
                color = mem_icon_color,
            }))
        end
        table.insert(mem_row_children, Zenith.Text({
            id = "telemetry_memory_text",
            text = mem_text,
            font_size = Common.text_size(is_compact),
            font_weight = "bold",
            color = Theme.text,
        }))

        table.insert(children, Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = 4,
            children = mem_row_children,
        }))
    end

    local tooltip_str = string.format(
        "Telemetria do Sistema:\n• CPU: %s\n• RAM: %s (%d MB / %d MB)\n• Limiar de Alerta: %d%%\n• Clique: Monitor do Sistema\n• Clique Direito: Configurações",
        tostring(raw_cpu_pct) .. "%",
        tostring(raw_mem_pct) .. "%",
        raw_mem_used_mb,
        raw_mem_total_mb,
        alert_threshold
    )

    return Zenith.Box({
        id = "zenith_telemetry_widget",
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = if is_compact then 6 else 8,
        padding = { horizontal = pad_h, vertical = pad_v },
        background = bg_color,
        border_width = b_width,
        border_color = b_color,
        border_radius = b_radius,
        cursor = "pointer",
        tooltip = tooltip_str,
        -- "app:system-monitor" abre o monitor configurado (services.systemMonitor); demais são actions do engine
        on_click = if click_action == "app:system-monitor"
            then "cmd:" .. tostring(Store.get("services.systemMonitor", "foot -e btop"))
            else click_action,
        on_right_click = "popup:toggle:Settings",
        children = children,
    })
end

return Telemetry
