--!strict
-- Zenith Desktop Shell — Modular System Telemetry Status Bar Widget
-- High-performance reactive CPU & Memory component with zero-overhead engine signal bindings

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Charts = Zenith.import("core/charts")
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

    local is_compact = Common.style(props)

    local show_cpu = Store.get("bar.telemetry.show_cpu", true)
    local show_memory = Store.get("bar.telemetry.show_memory", true)
    local show_icons = Store.get("bar.telemetry.show_icons", true)
    local display_style = tostring(Store.get("bar.telemetry.style.mode", "gauges") or "gauges")
    local use_gauges = display_style == "gauges"
    local memory_format = Store.get("bar.telemetry.memory_format", "percent")
    local alert_threshold = math.max(50, math.min(99, Store.get("bar.telemetry.alert_threshold", 90)))
    local click_action = Store.get("bar.telemetry.click_action", "popup:toggle:SystemMonitor")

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

    -- Dynamic icon / ring alerts based on threshold (warning >= 70%, error >= alert_threshold)
    local cpu_icon_color = if raw_cpu_pct >= alert_threshold then Theme.error else Common.icon_color()
    local mem_icon_color = if raw_mem_pct >= alert_threshold then Theme.error else Common.icon_color()
    local cpu_ring_color = if raw_cpu_pct >= 70 then Theme.warning else Theme.primary
    local mem_ring_color = if raw_mem_pct >= 70 then Theme.warning else Theme.secondary
    local gauge_size = Common.px(if is_compact then 18 else 20)
    local gauge_icon_size = Common.px(if is_compact then 9 else 10)

    local children: { any } = {}

    -- 1. CPU Metric Item
    if show_cpu then
        local cpu_row_children: { any } = {}
        if show_icons then
            if use_gauges then
                table.insert(cpu_row_children, Charts.ring_gauge(gauge_size, raw_cpu_pct, {
                    color = cpu_ring_color,
                    alert_at = alert_threshold,
                    alert_color = Theme.error,
                    stroke_w = 2.6,
                    icon = "cpu",
                    icon_size = gauge_icon_size,
                    icon_color = cpu_icon_color,
                    id = "telemetry_cpu_icon",
                }))
            else
                table.insert(cpu_row_children, Icons.node("cpu", Common.svg_icon_size(is_compact), cpu_icon_color, "telemetry_cpu_icon"))
            end
        end
        table.insert(cpu_row_children, Zenith.Text({
            id = "telemetry_cpu_text",
            text = cpu_text,
            width_template = "100%", -- sinal Cpu muda o texto a cada tick: largura fixa,
            font_family = Theme.mono, -- dígitos de largura igual sem empurrar a barra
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
        table.insert(children, Common.separator("telemetry_separator", is_compact))
    end

    -- 3. Memory Metric Item
    if show_memory then
        local mem_row_children: { any } = {}
        if show_icons then
            if use_gauges then
                table.insert(mem_row_children, Charts.ring_gauge(gauge_size, raw_mem_pct, {
                    color = mem_ring_color,
                    alert_at = alert_threshold,
                    alert_color = Theme.error,
                    stroke_w = 2.6,
                    icon = "memory",
                    icon_size = gauge_icon_size,
                    icon_color = mem_icon_color,
                    id = "telemetry_memory_icon",
                }))
            else
                table.insert(mem_row_children, Icons.node("memory", Common.svg_icon_size(is_compact), mem_icon_color, "telemetry_memory_icon"))
            end
        end
        table.insert(mem_row_children, Zenith.Text({
            id = "telemetry_memory_text",
            width_template = if memory_format == "gigabytes" then "00.0 GB" else "100%",
            font_family = Theme.mono, -- dígitos de largura igual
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

    local click_desc = if click_action == "app:system-monitor" then "Monitor no terminal" elseif click_action == "popup:toggle:SystemMonitor" then "Painel do sistema" else "Configurações"
    local tooltip_str = string.format(
        "Telemetria do Sistema:\n• CPU: %s\n• RAM: %s (%d MB / %d MB)\n• Limiar de Alerta: %d%%\n• Clique: %s\n• Clique Direito: Configurações",
        tostring(raw_cpu_pct) .. "%",
        tostring(raw_mem_pct) .. "%",
        raw_mem_used_mb,
        raw_mem_total_mb,
        alert_threshold,
        click_desc
    )

    return Common.frame("zenith_telemetry_widget", props, {
        gap = if is_compact then 6 else 8,
        tooltip = tooltip_str,
        -- "app:system-monitor" abre o monitor configurado (services.systemMonitor); demais são actions do engine
        on_click = if click_action == "app:system-monitor"
            then "cmd:" .. tostring(Store.get("services.systemMonitor", "foot -e btop"))
            else click_action,
        children = children,
    })
end

return Telemetry
