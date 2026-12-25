--!strict
-- Zenith Desktop Shell — Overlay Bateria
-- Detalhes de saúde, capacidade projetada, ciclos, tecnologia, fabricante e perfis de energia.
-- Aberto ao clicar no widget de bateria da barra (popup:toggle:Battery).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Charts = Zenith.import("core/charts")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")

-- Atalho Escape / Esc para fechar o overlay
Keys.on("battery", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local HERO_H = 42 -- altura do cabeçalho com anel Charts.ring_gauge
local METER_H = 8 -- altura de Overlay.meter
local LABEL_H = 16 -- altura de Overlay.label
local ROW_H = 24 -- altura de cada linha em detail_row
local PROFILES_H = 32 -- altura da linha de perfis de energia (Overlay.button) = Theme.control.height
local EMPTY_H = 92 -- altura de Overlay.empty
local DETAILS_CARD_H = 16 + 2 + 6 * ROW_H + 5 * 4 -- padding vertical (16) + borda (2) + 6 linhas (144) + 5 gaps (20) = 182

local LEVEL_ICONS = { "battery_low", "battery_low", "battery_low", "battery_mid", "battery_mid", "battery_mid", "battery_mid", "battery", "battery", "battery" }

local PROFILES = {
    { id = "power-saver", icon = "leaf", label = "Economia" },
    { id = "balanced", icon = "sliders", label = "Equilíbrio" },
    { id = "performance", icon = "zap", label = "Desempenho" },
}

local function battery_icon(percent: number, charging: boolean): string
    if charging then
        return "battery_charging"
    end
    local idx = math.max(1, math.min(10, math.ceil(percent / 10)))
    return LEVEL_ICONS[idx]
end

-- Parser puro do uevent do sysfs (/sys/class/power_supply/BAT*/uevent)
local function parse_uevent(text: string): { [string]: string }
    local map: { [string]: string } = {}
    if type(text) ~= "string" or text == "" then
        return map
    end
    for line in string.gmatch(text, "[^\r\n]+") do
        local eq = string.find(line, "=")
        if eq and eq > 1 then
            local key = string.sub(line, 1, eq - 1)
            local val = string.sub(line, eq + 1)
            key = string.match(key, "^%s*(.-)%s*$") or key
            val = string.match(val, "^%s*(.-)%s*$") or val
            if key ~= "" then
                map[key] = val
                if string.sub(key, 1, 13) == "POWER_SUPPLY_" then
                    local stripped = string.sub(key, 14)
                    if stripped ~= "" then
                        map[stripped] = val
                    end
                end
            end
        end
    end
    return map
end

local function refresh_health()
    if Overlay.is_preview() then
        return
    end
    local now = os.time()
    local last_ts = tonumber(Store.get("ephemeral:battery.health_ts", 0)) or 0
    if now - last_ts < 30 then
        return
    end
    Store.set("ephemeral:battery.health_ts", now)
    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then
        return
    end
    local ok, promise = pcall(spawn, "sh", { "-c", "cat /sys/class/power_supply/BAT*/uevent" }, 2000)
    if ok and promise and type(promise.andThen) == "function" then
        promise:andThen(function(res: any)
            local stdout = if type(res) == "table" and type(res.stdout) == "string" then res.stdout else ""
            if stdout ~= "" then
                local parsed = parse_uevent(stdout)
                Store.set("ephemeral:battery.health", parsed)
            end
        end)
    end
end

local function profile_button(id: string, icon: string, label: string, on_click: any, active: boolean)
    local fg = if active then Theme.primary else Theme.text
    local icon_fg = if active then Theme.primary else Theme.text_muted
    local bg = if active then Theme.primary_container else Theme.surface_variant
    local border = if active then Theme.alpha(Theme.primary, 0.6) else Theme.hairline
    local is_velvet = Theme.surface_style == "matte_velvet"
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = 3,
        flex_grow = 1,
        flex_basis = 0,
        min_width = 0,
        height = Theme.control.height,
        padding = { horizontal = 6, vertical = Theme.space.xs },
        background = bg,
        gradient = if is_velvet then nil elseif active then Theme.gradient("soft") else Theme.gradient("control"),
        inner_highlight = if is_velvet then nil else Theme.alpha(Theme.text, if Theme.is_dark then 0.06 else 0.35),
        border_width = 1,
        border_color = border,
        border_radius = Theme.control.radius,
        hover_background = if active then nil else Theme.surface_container_high,
        pressed_background = if active then Theme.alpha(Theme.primary, if Theme.is_dark then 0.28 else 0.24) else Theme.alpha(Theme.text, if Theme.is_dark then 0.14 else 0.12),
        hover_border_color = if active then Theme.primary else Theme.alpha(Theme.outline, 0.4),
        cursor = "pointer",
        on_click = on_click,
        children = {
            Icons.resolve(icon, 13, icon_fg),
            Zenith.Text({
                text = label,
                font_size = Theme.font.caption,
                font_weight = if active then "semibold" else "medium",
                color = fg,
                truncate = true,
            }),
        },
    })
end

local function detail_row(id: string, icon: string, label: string, value: string)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = 24,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                children = {
                    Icons.node(icon, Theme.font.label, Theme.text_muted),
                    Zenith.Text({ text = label, font_size = Theme.font.label, color = Theme.text_muted }),
                },
            }),
            Zenith.Text({
                text = value,
                font_family = Theme.mono,
                font_size = Theme.font.label,
                font_weight = "bold",
                color = Theme.text,
                truncate = true,
            }),
        },
    })
end

local function BatteryOverlay()
    local is_preview = Overlay.is_preview()
    if not is_preview then
        refresh_health()
    end

    local snap = Common.service("Battery")
    local health_data: { [string]: string } = if is_preview then {
        ENERGY_FULL_DESIGN = "54000000",
        ENERGY_FULL = "51400000",
        CHARGE_FULL_DESIGN = "4500000",
        CHARGE_FULL = "4280000",
        CYCLE_COUNT = "142",
        POWER_NOW = "14200000",
        VOLTAGE_NOW = "11650000",
        TECHNOLOGY = "Li-poly",
        MANUFACTURER = "Celxpert",
        MODEL_NAME = "L19M3PF3",
        STATUS = "Charging",
    } else ((Store.get("ephemeral:battery.health", nil) :: any) or {})

    local has_snap = type(snap) == "table"
    local has_health = next(health_data) ~= nil

    if not is_preview and not has_snap and not has_health then
        local empty_win_height = PAD_Y + TITLE_H + EMPTY_H + GAP
        return Overlay.window({ side = "right", width = 360, height = empty_win_height }, {
            Overlay.title("battery_low", "Bateria"),
            Overlay.empty("battery_low", "Nenhuma bateria detectada"),
        })
    end

    local percent: number = 0
    local charging: boolean = false
    local status_raw: string = ""
    local time_remaining: string? = nil

    if is_preview then
        percent = 85
        charging = true
        status_raw = "Charging"
        time_remaining = "1h20 restantes"
    elseif has_snap then
        percent = math.floor(tonumber(snap.percentage or snap.percent) or 0)
        charging = snap.charging == true or snap.is_charging == true
        status_raw = if type(snap.status) == "string" then snap.status else ""
        if type(snap.uptime_str) == "string" and snap.uptime_str ~= "" then
            time_remaining = snap.uptime_str
        end
    end

    if not is_preview then
        if percent == 0 and health_data["CAPACITY"] then
            percent = math.floor(tonumber(health_data["CAPACITY"]) or 0)
        end
        if status_raw == "" and health_data["STATUS"] then
            local st = health_data["STATUS"]
            status_raw = st
            if st == "Charging" then
                charging = true
            end
        end
    end

    local status_desc = if charging then "Carregando"
        elseif status_raw == "Full" or percent >= 99 then "Carregada"
        elseif status_raw == "Discharging" then "Descarregando"
        elseif status_raw ~= "" then status_raw
        else "Bateria"

    local subtitle = if time_remaining and time_remaining ~= ""
        then status_desc .. " • " .. time_remaining
        else status_desc

    local is_low = not charging and percent <= 20
    local accent = if is_low then Theme.error elseif charging then Theme.success else Theme.primary

    -- Métricas de saúde a partir do sysfs ou snap
    local full = tonumber(health_data["ENERGY_FULL"] or health_data["CHARGE_FULL"] or health_data["POWER_SUPPLY_ENERGY_FULL"] or health_data["POWER_SUPPLY_CHARGE_FULL"])
    local full_design = tonumber(health_data["ENERGY_FULL_DESIGN"] or health_data["CHARGE_FULL_DESIGN"] or health_data["POWER_SUPPLY_ENERGY_FULL_DESIGN"] or health_data["POWER_SUPPLY_CHARGE_FULL_DESIGN"])
    local cycle_count_val = health_data["CYCLE_COUNT"] or health_data["POWER_SUPPLY_CYCLE_COUNT"]

    local health_str = "—"
    if full and full_design and full_design > 0 then
        local pct = (full / full_design) * 100
        local is_energy = health_data["ENERGY_FULL"] ~= nil or health_data["ENERGY_FULL_DESIGN"] ~= nil
        if is_energy then
            health_str = string.format("%.1f%% (%.1f / %.1f Wh)", pct, full / 1000000, full_design / 1000000)
        else
            health_str = string.format("%.1f%%", pct)
        end
    else
        local hp = if has_snap then tonumber(snap.health_pct) else nil
        if hp and hp > 0 then
            health_str = string.format("%.1f%%", hp)
        end
    end

    local cycles_str = "—"
    if cycle_count_val and cycle_count_val ~= "" then
        cycles_str = tostring(cycle_count_val)
    else
        local cc = if has_snap then tonumber(snap.cycle_count) else nil
        if cc and cc > 0 then
            cycles_str = tostring(cc)
        end
    end

    local power_now = tonumber(health_data["POWER_NOW"] or health_data["POWER_SUPPLY_POWER_NOW"])
    local voltage_now = tonumber(health_data["VOLTAGE_NOW"] or health_data["POWER_SUPPLY_VOLTAGE_NOW"])
    local current_now = tonumber(health_data["CURRENT_NOW"] or health_data["POWER_SUPPLY_CURRENT_NOW"])

    local power_str = "—"
    if power_now and power_now > 0 then
        power_str = string.format("%.1f W", power_now / 1000000)
    elseif voltage_now and current_now and voltage_now > 0 and current_now > 0 then
        local w = (voltage_now / 1000000) * (current_now / 1000000)
        power_str = string.format("%.1f W", w)
    end

    local volt_str = "—"
    if voltage_now and voltage_now > 0 then
        volt_str = string.format("%.2f V", voltage_now / 1000000)
    end

    local tech_str = health_data["TECHNOLOGY"] or health_data["POWER_SUPPLY_TECHNOLOGY"] or "—"
    if tech_str == "" then
        tech_str = "—"
    end

    local mfg = health_data["MANUFACTURER"] or health_data["POWER_SUPPLY_MANUFACTURER"]
    local model = health_data["MODEL_NAME"] or health_data["POWER_SUPPLY_MODEL_NAME"] or (if has_snap then snap.model_name else nil)
    local mfg_model_str = "—"
    if mfg and model and mfg ~= "" and model ~= "" then
        mfg_model_str = mfg .. " " .. model
    elseif mfg and mfg ~= "" then
        mfg_model_str = mfg
    elseif model and model ~= "" then
        mfg_model_str = model
    end

    -- Perfis de energia (power-profiles-daemon via engine)
    local current_profile = Common.service("PowerProfile")
    if is_preview and (current_profile == nil or current_profile == "") then
        current_profile = "balanced"
    end

    local profiles: { any } = {}
    for _, p in ipairs(PROFILES) do
        table.insert(profiles, profile_button(
            "battery_profile_" .. p.id,
            p.icon,
            p.label,
            if is_preview then nil else "power:profile:" .. p.id,
            current_profile == p.id
        ))
    end

    local hero = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 12,
        width = "100%",
        height = HERO_H,
        children = {
            Charts.ring_gauge(HERO_H, percent, {
                color = accent,
                stroke_w = 3.6,
                icon = battery_icon(percent, charging),
                icon_size = 18,
            }),
            Zenith.Box({
                direction = "column",
                gap = 1,
                flex_grow = 1,
                children = {
                    Zenith.Text({
                        text = string.format("Bateria %d%%", percent),
                        font_family = "Inter Display",
                        font_size = Theme.font.title,
                        font_weight = "bold",
                        letter_spacing = -0.015,
                        color = Theme.text,
                    }),
                    Zenith.Text({
                        text = subtitle,
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }),
                },
            }),
        },
    })

    local body: { any } = {
        hero,
        Overlay.meter(percent, nil, accent), -- fluido (era 312 fixo)
        Overlay.label("Detalhes"),
        Zenith.Box({
            direction = "column",
            gap = 4,
            width = "100%",
            padding = { horizontal = 12, vertical = 8 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                detail_row("battery_detail_health", "heart", "Saúde", health_str),
                detail_row("battery_detail_cycles", "refresh", "Ciclos", cycles_str),
                detail_row("battery_detail_power", "plug", "Consumo", power_str),
                detail_row("battery_detail_voltage", "bolt", "Tensão", volt_str),
                detail_row("battery_detail_tech", "memory", "Tecnologia", tech_str),
                detail_row("battery_detail_model", "battery", "Modelo", mfg_model_str),
            },
        }),
        Overlay.label("Perfil"),
        Zenith.Box({ direction = "row", gap = 6, width = "100%", children = profiles }),
    }

    local win_height = PAD_Y + HERO_H + METER_H + LABEL_H + DETAILS_CARD_H + LABEL_H + PROFILES_H + 5 * GAP
    -- 360: mesma largura da Rede e cabe "Desempenho" nos 3 perfis
    return Overlay.window({ side = "right", width = 360, height = win_height }, body)
end

Overlay.register("Battery", BatteryOverlay)
return BatteryOverlay()
