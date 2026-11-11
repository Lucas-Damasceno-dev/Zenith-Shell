--!strict
-- Zenith Desktop Shell — Overlay Monitor do Sistema
-- Telemetria em tempo real (CPU, RAM, Disco) com barras Overlay.meter e atalho para htop.
-- Aberto via popup:toggle:SystemMonitor.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

-- Atalho Escape / Esc para fechar o overlay
Keys.on("systemmonitor", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local ROW_H = 18 -- altura da linha de rótulo e valor
local METER_GAP = 6 -- respiro entre a linha de texto e o meter
local METER_H = 8 -- altura de Overlay.meter
local METRIC_H = ROW_H + METER_GAP + METER_H -- altura de cada seção métrica (32)
local BTN_H = 34 -- altura do botão de ação Overlay.button

-- Cor semântica baseada na porcentagem de uso
local function usage_color(pct: number): string
    local warn_pct = tonumber(Store.get("overlays.system_monitor.cpu_warning_pct", 75)) or 75
    local danger_pct = tonumber(Store.get("overlays.system_monitor.cpu_danger_pct", 90)) or 90
    if pct >= danger_pct then
        return Theme.error
    elseif pct >= warn_pct then
        return Theme.warning
    else
        return Theme.primary
    end
end

local function SystemMonitorOverlay()
    local is_prev = Overlay.is_preview()

    -- Telemetria de CPU
    local cpu_pct = 28
    if not is_prev then
        local sysmon_cpu = (Common.service("SystemMonitor") or {}).cpu_usage
        if sysmon_cpu ~= nil then
            cpu_pct = tonumber(sysmon_cpu) or 0
        else
            local cpu_srv = Common.service("Cpu") or {}
            if cpu_srv.percent ~= nil then
                cpu_pct = tonumber(cpu_srv.percent) or 0
            elseif (Zenith :: any).Signals and (Zenith :: any).Signals.Cpu ~= nil then
                local sig = (Zenith :: any).Signals.Cpu
                cpu_pct = tonumber(if type(sig) == "function" then sig() else sig) or 0
            end
        end
    end
    cpu_pct = math.max(0, math.min(100, math.floor(cpu_pct + 0.5)))
    local cpu_color = usage_color(cpu_pct)

    -- Telemetria de Memória (RAM)
    local ram_used_gb = 4.8
    local ram_total_gb = 16.0
    local ram_pct = 30
    if not is_prev then
        local sysmon_ram = Common.service("SystemMonitor") or {}
        if sysmon_ram.ram_used_gb ~= nil and sysmon_ram.ram_total_gb ~= nil then
            ram_used_gb = tonumber(sysmon_ram.ram_used_gb) or 0
            ram_total_gb = tonumber(sysmon_ram.ram_total_gb) or 0
            ram_pct = if sysmon_ram.ram_pct ~= nil
                then (tonumber(sysmon_ram.ram_pct) or 0)
                else (if ram_total_gb > 0 then math.floor(ram_used_gb / ram_total_gb * 100 + 0.5) else 0)
        else
            local mem_srv = Common.service("Memory") or {}
            if mem_srv.total_mb and mem_srv.used_mb then
                local total_mb = tonumber(mem_srv.total_mb) or 0
                local used_mb = tonumber(mem_srv.used_mb) or 0
                ram_used_gb = used_mb / 1024
                ram_total_gb = total_mb / 1024
                ram_pct = tonumber(mem_srv.percent) or (if total_mb > 0 then math.floor(used_mb / total_mb * 100 + 0.5) else 0)
            end
        end
    end
    ram_pct = math.max(0, math.min(100, math.floor(ram_pct + 0.5)))
    local ram_color = usage_color(ram_pct)
    local ram_text = string.format("%.1f GB / %.1f GB - %d%%", ram_used_gb, ram_total_gb, ram_pct)

    -- Telemetria de Disco
    local disk_used_gb = 45.0
    local disk_total_gb = 120.0
    local disk_pct = 38
    if not is_prev then
        local disk_srv = Common.service("Disk", "/") or {}
        if disk_srv.total_gb ~= nil and disk_srv.used_gb ~= nil then
            disk_used_gb = tonumber(disk_srv.used_gb) or 0
            disk_total_gb = tonumber(disk_srv.total_gb) or 0
            disk_pct = tonumber(disk_srv.percent) or (if disk_total_gb > 0 then math.floor(disk_used_gb / disk_total_gb * 100 + 0.5) else 0)
        end
    end
    disk_pct = math.max(0, math.min(100, math.floor(disk_pct + 0.5)))
    local disk_color = usage_color(disk_pct)
    local disk_text = string.format("%.0f GB / %.0f GB - %d%%", disk_used_gb, disk_total_gb, disk_pct)
    local term_cmd = tostring(Store.get("overlays.system_monitor.terminal_command", "foot -e htop"))

    local body: { any } = {
        Overlay.title("", "Monitor do Sistema", "Telemetria de hardware"),
        Zenith.Box({
            id = "sysmon_cpu_section",
            direction = "column",
            gap = METER_GAP,
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    justify_content = "space_between",
                    align_items = "center",
                    width = "100%",
                    height = ROW_H,
                    children = {
                        Zenith.Text({
                            text = "Processador (CPU)",
                            font_size = Theme.font.label,
                            color = Theme.text,
                        }),
                        Zenith.Text({
                            text = string.format("%d%%", cpu_pct),
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                    },
                }),
                Overlay.meter(cpu_pct, 320, cpu_color),
            },
        }),
        Zenith.Box({
            id = "sysmon_ram_section",
            direction = "column",
            gap = METER_GAP,
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    justify_content = "space_between",
                    align_items = "center",
                    width = "100%",
                    height = ROW_H,
                    children = {
                        Zenith.Text({
                            text = "Memória RAM",
                            font_size = Theme.font.label,
                            color = Theme.text,
                        }),
                        Zenith.Text({
                            text = ram_text,
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                    },
                }),
                Overlay.meter(ram_pct, 320, ram_color),
            },
        }),
        Zenith.Box({
            id = "sysmon_disk_section",
            direction = "column",
            gap = METER_GAP,
            width = "100%",
            children = {
                Zenith.Box({
                    direction = "row",
                    justify_content = "space_between",
                    align_items = "center",
                    width = "100%",
                    height = ROW_H,
                    children = {
                        Zenith.Text({
                            text = "Armazenamento (/)",
                            font_size = Theme.font.label,
                            color = Theme.text,
                        }),
                        Zenith.Text({
                            text = disk_text,
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                    },
                }),
                Overlay.meter(disk_pct, 320, disk_color),
            },
        }),
        Overlay.button("sysmon_htop", "", "Abrir Monitor Completo (htop)", "cmd:" .. term_cmd),
    }

    -- Cálculo de altura exata: padding vertical + cabeçalho + botão + 3 seções métricas + 4 gaps
    local base_h = PAD_Y + TITLE_H + BTN_H + 4 * GAP
    local win_height = base_h + 3 * METRIC_H

    return Overlay.window({ side = "right", width = 360, height = win_height }, body)
end

Overlay.register("SystemMonitor", SystemMonitorOverlay)
return SystemMonitorOverlay()
