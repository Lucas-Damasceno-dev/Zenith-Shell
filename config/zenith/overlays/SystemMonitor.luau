--!strict
-- Zenith Desktop Shell — Overlay Monitor do Sistema
-- Telemetria em tempo real (CPU, RAM, Swap, Disco, GPU, Rede, Temperaturas),
-- Top Processos com encerramento em 2 cliques, e Serviços systemd.
-- Aberto via popup:toggle:SystemMonitor.

local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Charts = Zenith.import("core/charts")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local Common = Zenith.import("bar/common")

-- Atalhos de teclado (Escape fecha, Tab/Backtab cicla abas)
Keys.on("systemmonitor", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    elseif key == "Tab" then
        local current = tostring(Store.get("ephemeral:sysmon.tab", "overview"))
        local next_tab = if current == "overview" then "processes"
            elseif current == "processes" then "services"
            else "overview"
        Store.set("ephemeral:sysmon.tab", next_tab)
        return true
    elseif key == "Backtab" then
        local current = tostring(Store.get("ephemeral:sysmon.tab", "overview"))
        local prev_tab = if current == "overview" then "services"
            elseif current == "services" then "processes"
            else "overview"
        Store.set("ephemeral:sysmon.tab", prev_tab)
        return true
    end
    return nil
end)

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local TABS_H = 28 -- altura da barra de abas
local ROW_H = 18 -- altura da linha de rótulo e valor
local METER_GAP = 6 -- respiro entre a linha de texto e o meter
local METER_H = 8 -- altura de Overlay.meter
local METRIC_H = ROW_H + METER_GAP + METER_H -- altura de cada seção métrica (32)
local BTN_H = 32 -- altura do botão de ação Overlay.button = Theme.control.height
local SPARK_H = 66 -- altura do cartão de sparklines (padding 12 + header 14 + gap 4 + svg 34 + border 2)

type ProcessRow = {
    pid: string,
    name: string,
    cpu: string,
    mem: string,
}

type ServiceRow = {
    unit: string,
    active: string,
    sub: string,
    desc: string,
}

local PREVIEW_PROCESSES: { ProcessRow } = {
    { pid = "1240", name = "hyprland", cpu = "14.2", mem = "3.8" },
    { pid = "1892", name = "zenith", cpu = "8.5", mem = "1.6" },
    { pid = "2310", name = "firefox", cpu = "6.1", mem = "12.4" },
    { pid = "1105", name = "pipewire", cpu = "1.8", mem = "0.7" },
    { pid = "1108", name = "wireplumber", cpu = "1.2", mem = "0.5" },
}

local PREVIEW_SERVICES: { ServiceRow } = {
    { unit = "zenith.service", active = "active", sub = "running", desc = "Zenith Desktop Shell" },
    { unit = "pipewire.service", active = "active", sub = "running", desc = "PipeWire Multimedia Server" },
    { unit = "wireplumber.service", active = "active", sub = "running", desc = "Session manager for PipeWire" },
    { unit = "hypridle.service", active = "active", sub = "running", desc = "Hyprland idle daemon" },
}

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

-- Amostragem e atualização de histórico (sparkline)
local function append_sample(src: any, val: number): { number }
    local out: { number } = {}
    if type(src) == "table" then
        for i = math.max(1, #src - 14), #src do
            local n = tonumber(src[i])
            if n ~= nil then
                table.insert(out, n)
            end
        end
    end
    table.insert(out, val)
    return out
end

local function update_history(cpu_pct: number, ram_pct: number, gpu_pct: number?, temp_c: number?)
    local now = os.time()
    local last_ts = tonumber(Store.get("ephemeral:sysmon.hist_ts", 0)) or 0
    if now - last_ts < 1 then
        return
    end
    Store.set("ephemeral:sysmon.hist_ts", now)

    local cpu_hist = Store.get("ephemeral:sysmon.cpu_hist", nil)
    local ram_hist = Store.get("ephemeral:sysmon.ram_hist", nil)
    Store.set("ephemeral:sysmon.cpu_hist", append_sample(cpu_hist, cpu_pct))
    Store.set("ephemeral:sysmon.ram_hist", append_sample(ram_hist, ram_pct))

    if gpu_pct ~= nil then
        local gpu_hist = Store.get("ephemeral:sysmon.gpu_hist", nil)
        Store.set("ephemeral:sysmon.gpu_hist", append_sample(gpu_hist, gpu_pct))
    end
    if temp_c ~= nil then
        local temp_hist = Store.get("ephemeral:sysmon.temp_hist", nil)
        Store.set("ephemeral:sysmon.temp_hist", append_sample(temp_hist, temp_c))
    end
end

-- Atualização assíncrona da lista de processos via ps
local function refresh_processes(sort_mode: string)
    if Overlay.is_preview() then return end
    local now = os.time()
    local last_ts = tonumber(Store.get("ephemeral:sysmon.proc_ts", 0)) or 0
    if now - last_ts < 2 then return end
    Store.set("ephemeral:sysmon.proc_ts", now)

    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then return end

    local sort_arg = if sort_mode == "mem" then "-%mem" else "-%cpu"
    local ok, promise = pcall(spawn, "ps", { "-eo", "pid=,comm=,%cpu=,%mem=", "--sort=" .. sort_arg }, 2000)
    if ok and promise and type(promise.andThen) == "function" then
        promise:andThen(function(res: any)
            local stdout = if type(res) == "table" and type(res.stdout) == "string" then res.stdout else ""
            if stdout ~= "" then
                local list: { ProcessRow } = {}
                local count = 0
                for line in string.gmatch(stdout, "[^\r\n]+") do
                    local pid, comm, cpu, mem = string.match(line, "^%s*(%d+)%s+(%S+)%s+([%d%.]+)%s+([%d%.]+)")
                    if pid and comm and cpu and mem then
                        table.insert(list, { pid = pid, name = comm, cpu = cpu, mem = mem })
                        count = count + 1
                        if count >= 12 then break end
                    end
                end
                Store.set("ephemeral:sysmon.proc_list", list)
            end
        end)
    end
end

-- Atualização assíncrona de serviços systemd do usuário
local function refresh_services()
    if Overlay.is_preview() then return end
    local now = os.time()
    local last_ts = tonumber(Store.get("ephemeral:sysmon.srv_ts", 0)) or 0
    if now - last_ts < 4 then return end
    Store.set("ephemeral:sysmon.srv_ts", now)

    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then return end

    local ok, promise = pcall(spawn, "systemctl", { "--user", "list-units", "--type=service", "--no-legend", "--no-pager" }, 2500)
    if ok and promise and type(promise.andThen) == "function" then
        promise:andThen(function(res: any)
            local stdout = if type(res) == "table" and type(res.stdout) == "string" then res.stdout else ""
            if stdout ~= "" then
                local list: { ServiceRow } = {}
                local count = 0
                for line in string.gmatch(stdout, "[^\r\n]+") do
                    local unit, _loaded, active, sub, desc = string.match(line, "^%s*(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s*(.*)$")
                    if unit and active and sub then
                        table.insert(list, {
                            unit = unit,
                            active = active,
                            sub = sub,
                            desc = if desc and desc ~= "" then desc else unit,
                        })
                        count = count + 1
                        if count >= 15 then break end
                    end
                end
                Store.set("ephemeral:sysmon.srv_list", list)
            end
        end)
    end
end

-- Ação segura de matar processo
local function kill_proc(pid: string, sig: string)
    if Overlay.is_preview() or not string.match(pid, "^%d+$") then return end
    local spawn = (Zenith :: any).spawn
    if type(spawn) == "function" then
        pcall(spawn, "kill", { sig, pid }, 1000)
    end
    Store.set("ephemeral:sysmon.kill_confirm_pid", "")
    Store.set("ephemeral:sysmon.proc_ts", 0)
end

-- Ação de serviço systemd
local function service_control(action: string, unit: string)
    if Overlay.is_preview() or not string.match(unit, "^[%w%-%._@]+$") then return end
    local spawn = (Zenith :: any).spawn
    if type(spawn) == "function" then
        pcall(spawn, "systemctl", { "--user", action, unit }, 3000)
    end
    Store.set("ephemeral:sysmon.srv_ts", 0)
end

-- Componente declarativo de sparkline suave com área gradiente (Charts.sparkline)
local function sparkline_bars(history: { number }?, w: number?, h: number?, color: string?)
    local hist: { number } = if type(history) == "table" then history else {}
    local spark_w = math.max(32, math.floor((tonumber(w) or 140) + 0.5))
    local spark_h = math.max(16, math.floor((tonumber(h) or 34) + 0.5))
    local stroke_col = color or Theme.primary
    return Charts.sparkline(spark_w, spark_h, hist, {
        stroke = stroke_col,
        fill_alpha = 0.28,
        dots = false,
        highlight_last = true,
        min_v = 0,
        max_v = 100,
    })
end

local function SystemMonitorOverlay()
    local is_prev = Overlay.is_preview()

    -- Aba ativa (overview | processes | services)
    local active_tab = tostring(Store.get("ephemeral:sysmon.tab", "overview"))
    if active_tab ~= "overview" and active_tab ~= "processes" and active_tab ~= "services" then
        active_tab = "overview"
    end

    -- Telemetria de CPU
    local cpu_pct = 28
    local cpu_cores = 8
    local _cpu_model = "CPU"
    if not is_prev then
        local sysmon_cpu = (Common.service("SystemMonitor") or {}).cpu_usage
        if sysmon_cpu ~= nil then
            cpu_pct = tonumber(sysmon_cpu) or 0
        else
            local cpu_srv = Common.service("Cpu") or {}
            if cpu_srv.usage_percent ~= nil then
                cpu_pct = tonumber(cpu_srv.usage_percent) or 0
            elseif cpu_srv.percent ~= nil then
                cpu_pct = tonumber(cpu_srv.percent) or 0
            elseif (Zenith :: any).Signals and (Zenith :: any).Signals.Cpu ~= nil then
                local sig = (Zenith :: any).Signals.Cpu
                cpu_pct = tonumber(if type(sig) == "function" then sig() else sig) or 0
            end
            if cpu_srv.cores ~= nil then
                cpu_cores = tonumber(cpu_srv.cores) or cpu_cores
            end
            if cpu_srv.model ~= nil and cpu_srv.model ~= "" then
                _cpu_model = tostring(cpu_srv.model)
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

    -- Telemetria de Swap
    local swap_used_gb = 0.5
    local swap_total_gb = 8.0
    local swap_pct = 6
    if not is_prev then
        local mem_srv = Common.service("Memory") or {}
        if mem_srv.swap_total_mb and mem_srv.swap_used_mb then
            local sw_tot = tonumber(mem_srv.swap_total_mb) or 0
            local sw_use = tonumber(mem_srv.swap_used_mb) or 0
            swap_used_gb = sw_use / 1024
            swap_total_gb = sw_tot / 1024
            swap_pct = if sw_tot > 0 then math.floor(sw_use / sw_tot * 100 + 0.5) else 0
        end
    end
    swap_pct = math.max(0, math.min(100, math.floor(swap_pct + 0.5)))
    local swap_color = usage_color(swap_pct)
    local swap_text = string.format("%.1f GB / %.1f GB - %d%%", swap_used_gb, swap_total_gb, swap_pct)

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

    -- Telemetria de GPU (serviço nativo DRM sysfs com fallback SystemMonitor.gpu_usage)
    local gpu_pct = if is_prev then 15 else 0
    local gpu_name = if is_prev then "AMDGPU" else "GPU"
    local vram_used_mb = if is_prev then 1536 else 0
    local vram_total_mb = if is_prev then 8192 else 0
    local gpu_temp: number? = if is_prev then 52 else nil
    local has_gpu = is_prev
    if not is_prev then
        local gpu_srv = Common.service("Gpu")
        if type(gpu_srv) == "table" and gpu_srv.available == true then
            has_gpu = true
            gpu_pct = tonumber(gpu_srv.percent) or 0
            gpu_name = if type(gpu_srv.name) == "string" and gpu_srv.name ~= "" then gpu_srv.name else "GPU"
            vram_used_mb = math.max(0, tonumber(gpu_srv.vram_used_mb) or 0)
            vram_total_mb = math.max(0, tonumber(gpu_srv.vram_total_mb) or 0)
            gpu_temp = tonumber(gpu_srv.temp)
        else
            local sysmon_gpu = (Common.service("SystemMonitor") or {}).gpu_usage
            if sysmon_gpu ~= nil then
                gpu_pct = tonumber(sysmon_gpu) or 0
                has_gpu = true
            end
        end
    end
    gpu_pct = math.max(0, math.min(100, math.floor(gpu_pct + 0.5)))
    local gpu_color = usage_color(gpu_pct)
    local gpu_text = string.format("%d%%", gpu_pct)
    if vram_total_mb > 0 then
        if vram_total_mb >= 1024 then
            gpu_text = string.format("%d%% • %.1f/%.1f GB", gpu_pct, vram_used_mb / 1024, vram_total_mb / 1024)
        else
            gpu_text = string.format(
                "%d%% • %d/%d MB",
                gpu_pct,
                math.floor(vram_used_mb + 0.5),
                math.floor(vram_total_mb + 0.5)
            )
        end
    end
    if gpu_temp ~= nil then
        gpu_text = gpu_text .. string.format(" • %d°C", math.floor(gpu_temp + 0.5))
    end

    -- Temperatura e Alerta Térmico
    local cpu_snap = if is_prev then nil else Common.service("Cpu")
    local sysmon_snap = if is_prev then nil else Common.service("SystemMonitor")
    local raw_temp: number? = if is_prev
        then 48
        else (
            tonumber(Store.get("ephemeral:sysmon.temp_c", nil))
            or tonumber(if type(cpu_snap) == "table" then (cpu_snap.temp or cpu_snap.temperature) else nil)
            or tonumber(if type(sysmon_snap) == "table" then sysmon_snap.temp_c else nil)
        )
    local has_temp = is_prev or raw_temp ~= nil
    local temp_c = raw_temp or 0
    local is_thermal_alert = has_temp and temp_c >= 80

    -- Atualiza histórico para sparklines (apenas leituras reais fora do preview)
    if not is_prev then
        update_history(cpu_pct, ram_pct, if has_gpu then gpu_pct else nil, if has_temp then temp_c else nil)
    end
    local cpu_hist: { number } = if is_prev
        then { 18, 22, 20, 26, 24, 30, 27, 32, 29, 28 }
        else ((Store.get("ephemeral:sysmon.cpu_hist", nil) :: any) or {})
    local ram_hist: { number } = if is_prev
        then { 26, 27, 28, 28, 29, 30, 29, 30, 31, 30 }
        else ((Store.get("ephemeral:sysmon.ram_hist", nil) :: any) or {})
    local gpu_hist: { number } = if is_prev
        then { 8, 12, 10, 18, 14, 20, 16, 14, 17, 15 }
        else ((Store.get("ephemeral:sysmon.gpu_hist", nil) :: any) or {})
    local temp_hist: { number } = if is_prev
        then { 44, 45, 46, 47, 46, 48, 49, 48, 47, 48 }
        else ((Store.get("ephemeral:sysmon.temp_hist", nil) :: any) or {})

    local term_cmd = tostring(Store.get("overlays.system_monitor.terminal_command", "foot -e htop"))
    local env_term = if type(Zenith.env) == "function" then Zenith.env("TERMINAL") else nil
    if env_term and env_term ~= "" and env_term ~= "foot" and term_cmd == "foot -e htop" then
        term_cmd = env_term .. " -e htop"
    end

    -- ── Barra de Abas (Hardware / Processos / Serviços) ──
    local tab_buttons: { any } = {}
    local tabs_def = {
        { id = "overview", label = "Hardware", icon = "cpu" },
        { id = "processes", label = "Processos", icon = "list" },
        { id = "services", label = "Serviços", icon = "layers" },
    }
    for _, t in ipairs(tabs_def) do
        local is_sel = active_tab == t.id
        table.insert(tab_buttons, Overlay.button(
            "sysmon_tab_" .. t.id,
            t.icon,
            t.label,
            function()
                Store.set("ephemeral:sysmon.tab", t.id)
            end,
            { accent = is_sel, grow = true }
        ))
    end

    local body: { any } = {
        Overlay.title("cpu", "Monitor do Sistema", "Telemetria de hardware"),
        Zenith.Box({
            direction = "row",
            gap = 6,
            width = "100%",
            children = tab_buttons,
        }),
    }

    local content_h = 0

    if active_tab == "overview" then
        -- ── Alerta Térmico Crítico (se houver) ──
        if is_thermal_alert then
            table.insert(body, Zenith.Box({
                id = "sysmon_thermal_alert",
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                height = 34,
                padding = { horizontal = 10, vertical = 4 },
                background = Theme.alpha(Theme.error, 0.16),
                border_width = 1,
                border_color = Theme.error,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 8,
                        children = {
                            Icons.node("warning", Theme.font.label, Theme.error),
                            Zenith.Text({
                                text = string.format("ALERTA TÉRMICO CRÍTICO (%d°C)!", temp_c),
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                color = Theme.error,
                            }),
                        },
                    }),
                    Overlay.button("sysmon_emergency_cool", "leaf", "Economia", if is_prev then nil else "power:profile:power-saver", { compact = true }),
                },
            }))
            content_h = content_h + 34 + GAP
        end

        -- ── Sparklines suaves (até 4 tiles em 1 linha: CPU, RAM, GPU, TEMP) ──
        local temp_tile_color = if temp_c >= 80 then Theme.error elseif temp_c >= 65 then Theme.warning else Theme.success
        local spark_defs: { { label: string, value: string, color: string, hist: { number } } } = {
            { label = "CPU", value = string.format("%d%%", cpu_pct), color = cpu_color, hist = cpu_hist },
            { label = "RAM", value = string.format("%d%%", ram_pct), color = ram_color, hist = ram_hist },
        }
        if has_gpu then
            table.insert(spark_defs, {
                label = "GPU",
                value = string.format("%d%%", gpu_pct),
                color = gpu_color,
                hist = gpu_hist,
            })
        end
        if has_temp then
            table.insert(spark_defs, {
                label = "TEMP",
                value = string.format("%d°C", math.floor(temp_c + 0.5)),
                color = temp_tile_color,
                hist = temp_hist,
            })
        end

        local spark_gap = 6
        local tile_pad_h = 5
        local tile_w = math.max(48, math.floor((330 - (#spark_defs - 1) * spark_gap) / #spark_defs) - (tile_pad_h * 2 + 2))
        local is_velvet = Theme.surface_style == "matte_velvet"
        local spark_tiles: { any } = {}
        for _, sd in ipairs(spark_defs) do
            table.insert(spark_tiles, Zenith.Box({
                direction = "column",
                justify_content = "space_between",
                gap = 4,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                height = SPARK_H,
                padding = { horizontal = tile_pad_h, vertical = 6 },
                background = Theme.surface_variant,
                gradient = if is_velvet then nil else Theme.gradient("control"),
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.sm,
                children = {
                    Zenith.Box({
                        direction = "row",
                        justify_content = "space_between",
                        align_items = "center",
                        width = "100%",
                        children = {
                            Zenith.Text({ text = sd.label, font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = sd.value, font_family = Theme.mono, font_size = Theme.font.caption, font_weight = "bold", color = sd.color }),
                        },
                    }),
                    sparkline_bars(sd.hist, tile_w, 34, sd.color),
                },
            }))
        end

        table.insert(body, Zenith.Box({
            id = "sysmon_sparklines_card",
            direction = "row",
            gap = spark_gap,
            width = "100%",
            height = SPARK_H,
            children = spark_tiles,
        }))
        content_h = content_h + SPARK_H + GAP

        -- ── Seção CPU ──
        table.insert(body, Zenith.Box({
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
                            text = string.format("%d%% • %d núcleos", cpu_pct, cpu_cores),
                            font_family = Theme.mono,
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                    },
                }),
                Overlay.meter(cpu_pct, 320, cpu_color),
            },
        }))
        content_h = content_h + METRIC_H + GAP

        -- ── Seção RAM ──
        table.insert(body, Zenith.Box({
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
                            font_family = Theme.mono,
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                    },
                }),
                Overlay.meter(ram_pct, 320, ram_color),
            },
        }))
        content_h = content_h + METRIC_H + GAP

        -- ── Seção Swap ──
        table.insert(body, Zenith.Box({
            id = "sysmon_swap_section",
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
                            text = "Memória Swap",
                            font_size = Theme.font.label,
                            color = Theme.text,
                        }),
                        Zenith.Text({
                            text = swap_text,
                            font_family = Theme.mono,
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                    },
                }),
                Overlay.meter(swap_pct, 320, swap_color),
            },
        }))
        content_h = content_h + METRIC_H + GAP

        -- ── Seção Armazenamento ──
        table.insert(body, Zenith.Box({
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
                            font_family = Theme.mono,
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = Theme.text,
                        }),
                    },
                }),
                Overlay.meter(disk_pct, 320, disk_color),
            },
        }))
        content_h = content_h + METRIC_H + GAP

        -- ── Seção GPU (se detectada ou preview) ──
        if has_gpu then
            table.insert(body, Zenith.Box({
                id = "sysmon_gpu_section",
                direction = "column",
                gap = METER_GAP,
                width = "100%",
                children = {
                    Zenith.Box({
                        direction = "row",
                        justify_content = "space_between",
                        align_items = "center",
                        gap = 8,
                        width = "100%",
                        height = ROW_H,
                        children = {
                            Zenith.Box({
                                direction = "row",
                                flex_grow = 1,
                                min_width = 0,
                                children = {
                                    Zenith.Text({
                                        text = "Processador Gráfico (" .. gpu_name .. ")",
                                        font_size = Theme.font.label,
                                        color = Theme.text,
                                        truncate = true,
                                    }),
                                },
                            }),
                            Zenith.Text({
                                text = gpu_text,
                                font_family = Theme.mono,
                                font_size = Theme.font.label,
                                font_weight = "bold",
                                color = Theme.text,
                            }),
                        },
                    }),
                    Overlay.meter(gpu_pct, 320, gpu_color),
                },
            }))
            content_h = content_h + METRIC_H + GAP
        end

        -- ── Linha de Temperatura e Status ──
        local temp_color = if not has_temp then Theme.text_muted elseif temp_c >= 80 then Theme.error elseif temp_c >= 65 then Theme.warning else Theme.success
        local temp_label = if has_temp then string.format("Temp: %d°C", math.floor(temp_c + 0.5)) else "Temp: --"
        table.insert(body, Zenith.Box({
            direction = "row",
            justify_content = "space_between",
            align_items = "center",
            width = "100%",
            height = 20,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Icons.node("thermometer", Theme.font.caption, temp_color),
                        Zenith.Text({ text = temp_label, font_family = Theme.mono, font_size = Theme.font.caption, color = temp_color }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    children = {
                        Icons.node("zap", Theme.font.caption, Theme.primary),
                        Zenith.Text({ text = if is_prev then "balanced" else tostring(Common.service("PowerProfile") or "balanced"), font_size = Theme.font.caption, color = Theme.text_muted }),
                    },
                }),
            },
        }))
        content_h = content_h + 20 + GAP

    elseif active_tab == "processes" then
        -- ── Aba Processos ──
        local sort_mode = tostring(Store.get("ephemeral:sysmon.proc_sort", "cpu"))
        refresh_processes(sort_mode)

        local raw_procs = if is_prev then PREVIEW_PROCESSES else (Store.get("ephemeral:sysmon.proc_list", nil) :: any)
        local proc_list: { ProcessRow } = if type(raw_procs) == "table" then raw_procs else {}
        local pending_kill_pid = tostring(Store.get("ephemeral:sysmon.kill_confirm_pid", ""))

        -- Controles de ordenação
        table.insert(body, Zenith.Box({
            direction = "row",
            justify_content = "space_between",
            align_items = "center",
            width = "100%",
            height = 26,
            children = {
                Zenith.Text({
                    text = string.format("%d processos", #proc_list),
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = Theme.text_muted,
                }),
                Overlay.button(
                    "sysmon_sort_btn",
                    "list",
                    if sort_mode == "mem" then "Ordenar: Memória" else "Ordenar: CPU",
                    function()
                        local next_sort = if sort_mode == "mem" then "cpu" else "mem"
                        Store.set("ephemeral:sysmon.proc_sort", next_sort)
                        Store.set("ephemeral:sysmon.proc_ts", 0)
                    end,
                    { compact = true }
                ),
            },
        }))
        content_h = content_h + 26 + GAP

        local proc_rows: { any } = {}
        local max_visible = math.min(6, #proc_list)
        for i = 1, max_visible do
            local p = proc_list[i]
            local is_armed = pending_kill_pid == p.pid

            local item_box = Zenith.Box({
                direction = "column",
                gap = 4,
                width = "100%",
                padding = { horizontal = 8, vertical = 6 },
                background = if is_armed then Theme.alpha(Theme.error, 0.12) else Theme.surface_variant,
                border_width = 1,
                border_color = if is_armed then Theme.error else Theme.hairline,
                border_radius = Theme.radius.sm,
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
                                gap = 6,
                                flex_grow = 1,
                                min_width = 0,
                                children = {
                                    Zenith.Text({
                                        text = p.pid,
                                        font_family = Theme.mono,
                                        font_size = Theme.font.caption,
                                        color = Theme.text_muted,
                                    }),
                                    Zenith.Text({
                                        text = p.name,
                                        font_size = Theme.font.label,
                                        font_weight = "bold",
                                        color = Theme.text,
                                        truncate = true,
                                    }),
                                },
                            }),
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 8,
                                children = {
                                    Zenith.Text({
                                        text = p.cpu .. "%",
                                        font_family = Theme.mono,
                                        font_size = Theme.font.caption,
                                        font_weight = "bold",
                                        color = Theme.primary,
                                    }),
                                    Zenith.Text({
                                        text = p.mem .. "%",
                                        font_family = Theme.mono,
                                        font_size = Theme.font.caption,
                                        color = Theme.text_muted,
                                    }),
                                    Overlay.icon_button(
                                        "sysmon_kill_arm_" .. p.pid,
                                        "close",
                                        if is_prev then nil else function()
                                            if pending_kill_pid == p.pid then
                                                Store.set("ephemeral:sysmon.kill_confirm_pid", "")
                                            else
                                                Store.set("ephemeral:sysmon.kill_confirm_pid", p.pid)
                                            end
                                        end,
                                        "Encerrar"
                                    ),
                                },
                            }),
                        },
                    }),
                    if is_armed then Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        width = "100%",
                        padding = { vertical = 2 },
                        children = {
                            Zenith.Text({
                                text = "Confirmar:",
                                font_size = Theme.font.caption,
                                color = Theme.error,
                            }),
                            Zenith.Box({
                                direction = "row",
                                gap = 4,
                                children = {
                                    Overlay.button("kill_sigterm_" .. p.pid, "", "SIGTERM", function() kill_proc(p.pid, "-15") end, { compact = true }),
                                    Overlay.button("kill_sigkill_" .. p.pid, "", "SIGKILL", function() kill_proc(p.pid, "-9") end, { compact = true, accent = true }),
                                    Overlay.button("kill_cancel_" .. p.pid, "", "Cancelar", function() Store.set("ephemeral:sysmon.kill_confirm_pid", "") end, { compact = true }),
                                },
                            }),
                        },
                    }) else nil,
                },
            })

            local item_h = if is_armed then 58 else 32
            table.insert(proc_rows, item_box)
            content_h = content_h + item_h + 4
        end

        if #proc_rows == 0 then
            local empty_msg = if not is_prev and raw_procs == nil then "Carregando processos..." else "Sem processos"
            table.insert(body, Overlay.empty("list", empty_msg))
            content_h = content_h + 46
        else
            for _, r in ipairs(proc_rows) do
                table.insert(body, r)
            end
        end

    elseif active_tab == "services" then
        -- ── Aba Serviços ──
        refresh_services()
        local raw_srvs = if is_prev then PREVIEW_SERVICES else (Store.get("ephemeral:sysmon.srv_list", nil) :: any)
        local srv_list: { ServiceRow } = if type(raw_srvs) == "table" then raw_srvs else {}

        table.insert(body, Zenith.Box({
            direction = "row",
            justify_content = "space_between",
            align_items = "center",
            width = "100%",
            height = 20,
            children = {
                Zenith.Text({
                    text = string.format("Serviços systemd (%d)", #srv_list),
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = Theme.text_muted,
                }),
                Zenith.Text({
                    text = "Sessão",
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                }),
            },
        }))
        content_h = content_h + 20 + GAP

        local srv_rows: { any } = {}
        local max_visible = math.min(5, #srv_list)
        for i = 1, max_visible do
            local s = srv_list[i]
            local is_failed = s.active == "failed" or s.sub == "failed"
            local status_color = if is_failed then Theme.error else Theme.success

            local srv_card = Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                height = 38,
                padding = { horizontal = 8, vertical = 4 },
                background = Theme.surface_variant,
                border_width = 1,
                border_color = if is_failed then Theme.error else Theme.hairline,
                border_radius = Theme.radius.sm,
                children = {
                    Zenith.Box({
                        direction = "column",
                        gap = 2,
                        flex_grow = 1,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = s.unit,
                                font_size = Theme.font.label,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            Zenith.Text({
                                text = s.active .. " / " .. s.sub .. " • " .. s.desc,
                                font_size = Theme.font.caption,
                                color = status_color,
                                truncate = true,
                            }),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        children = {
                            Overlay.icon_button(
                                "srv_restart_" .. tostring(i),
                                "refresh",
                                if is_prev then nil else function() service_control("restart", s.unit) end,
                                "Reiniciar"
                            ),
                            Overlay.icon_button(
                                "srv_stop_" .. tostring(i),
                                "media_stop",
                                if is_prev then nil else function() service_control("stop", s.unit) end,
                                "Parar"
                            ),
                        },
                    }),
                },
            })

            table.insert(srv_rows, srv_card)
            content_h = content_h + 38 + 4
        end

        if #srv_rows == 0 then
            local empty_msg = if not is_prev and raw_srvs == nil then "Carregando serviços..." else "Sem serviços"
            table.insert(body, Overlay.empty("layers", empty_msg))
            content_h = content_h + 46
        else
            for _, r in ipairs(srv_rows) do
                table.insert(body, r)
            end
        end
    end

    table.insert(body, Overlay.button("sysmon_htop", "terminal", "Abrir Monitor Completo (htop)", if is_prev then nil else ("cmd:" .. term_cmd)))

    local win_height = PAD_Y + TITLE_H + TABS_H + BTN_H + 3 * GAP + content_h
    return Overlay.window({ side = "right", width = 360, height = win_height }, body)
end

Overlay.register("SystemMonitor", SystemMonitorOverlay)
return SystemMonitorOverlay()
