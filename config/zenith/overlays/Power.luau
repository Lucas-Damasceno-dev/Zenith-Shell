--!strict
-- Zenith Desktop Shell — Overlay Energia
-- Modal centralizado com relógio hero, 6 anéis semânticos com keycaps, confirmação em dois cliques e perfis de energia.
-- overlays.power.{confirm,lock_command,show_profiles} vêm de Configurações › Energia.
-- overlays.power.{show_lock,show_suspend,show_logout,show_reboot,show_poweroff,confirm_timeout_s} vêm de Configurações › Energia.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Charts = Zenith.import("core/charts")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local HERO_H = 82 -- relógio hero + linha de contexto (data/energia/perfil ou aviso de confirmação)
local RING_CARD_H = 126 -- altura de cada cartão de ação (anel 58 + rótulo + keycap + padding)
local LABEL_H = 16 -- altura de Overlay.label
local PROFILES_H = 32 -- altura da linha de perfis de energia (Overlay.button) = Theme.control.height
local FOOTER_H = 22 -- altura do rodapé de atalhos com Charts.keycap
local EMPTY_H = 72 -- altura de Overlay.empty

local ACTIONS = {
    { id = "lock", icon = "lock", label = "Bloquear", hotkey = "l", action = "lock", confirm = false },
    { id = "suspend", icon = "suspend", label = "Suspender", hotkey = "u", action = "power:suspend", confirm = true },
    { id = "hibernate", icon = "moon", label = "Hibernar", hotkey = "h", action = "cmd:systemctl hibernate", confirm = true },
    { id = "logout", icon = "logout", label = "Sair", hotkey = "e", action = "dispatch:exit:", confirm = true },
    { id = "reboot", icon = "reboot", label = "Reiniciar", hotkey = "r", action = "power:reboot", confirm = true },
    { id = "poweroff", icon = "power", label = "Desligar", hotkey = "s", action = "power:poweroff", confirm = true },
}

local function action_color(action_id: string): string
    if action_id == "lock" then
        return Theme.success
    elseif action_id == "suspend" then
        return Theme.primary
    elseif action_id == "hibernate" then
        return Theme.secondary
    elseif action_id == "logout" then
        return Theme.warning
    elseif action_id == "reboot" then
        return Theme.secondary
    elseif action_id == "poweroff" then
        return Theme.error
    end
    return Theme.primary
end

local function read_time_and_date(): (string, string)
    local raw_time, raw_date = "12:00", ""
    pcall(function()
        if (Zenith :: any).Services and type((Zenith :: any).Services.time) == "function" then
            local t, d = (Zenith :: any).Services.time()
            if type(t) == "string" and t ~= "" then
                raw_time = if #t >= 5 then string.sub(t, 1, 5) else t
            end
            if type(d) == "string" and d ~= "" then
                raw_date = d
            end
        end
    end)
    return raw_time, raw_date
end

local function profile_label(profile_id: any): string?
    if profile_id == "power-saver" then
        return "Economia"
    elseif profile_id == "balanced" then
        return "Equilíbrio"
    elseif profile_id == "performance" then
        return "Desempenho"
    end
    return nil
end

local function resolve_lock_action(): string
    -- lock_mode "zenith": ext-session-lock com overlays/LockScreen.luau (PAM no engine)
    if Store.get("overlays.power.lock_mode", "command") == "zenith" then
        return "lock"
    end
    local lock_cmd = tostring(Store.get("overlays.power.lock_command", "loginctl lock-session"))
    if lock_cmd == "" then
        lock_cmd = "loginctl lock-session"
    end
    return "cmd:" .. lock_cmd
end

local function confirm_timeout_s(): number
    local timeout_s = tonumber(Store.get('overlays.power.confirm_timeout_s', 5)) or 5
    if timeout_s < 3 then
        return 3
    elseif timeout_s > 15 then
        return 15
    end
    return timeout_s
end

local function trigger_action(action_id: string)
    if Overlay.is_preview() then
        return
    end
    local target = nil
    for _, a in ipairs(ACTIONS) do
        if a.id == action_id then
            target = a
            break
        end
    end
    if not target then
        return
    end
    local resolved_action = if target.id == "lock" then resolve_lock_action() else target.action
    local require_confirm = Store.get("overlays.power.confirm", true) ~= false
    if not target.confirm or not require_confirm then
        Zenith.action(resolved_action)
        return
    end

    local pending = Store.get("ui.power.confirm", "")
    local armed_at = tonumber(Store.get("ui.power.confirm_at", 0)) or 0
    local timeout_s = confirm_timeout_s()
    if pending == action_id and (os.time() - armed_at <= timeout_s) then
        Store.set("ui.power.confirm", "")
        Zenith.action(resolved_action)
    else
        Store.set("ui.power.confirm", action_id)
        Store.set("ui.power.confirm_at", os.time())
    end
end

Keys.on("power", function(key: string): any
    if key == "Escape" or key == "Esc" then
        if Store.get("ui.power.confirm", "") ~= "" then
            Store.set("ui.power.confirm", "")
            return true
        end
        return "close"
    end
    local lower = string.lower(key)
    if lower == "l" then
        trigger_action("lock")
        return true
    elseif lower == "u" then
        trigger_action("suspend")
        return true
    elseif lower == "e" then
        trigger_action("logout")
        return true
    elseif lower == "r" then
        trigger_action("reboot")
        return true
    elseif lower == "s" then
        trigger_action("poweroff")
        return true
    elseif lower == "h" then
        trigger_action("hibernate")
        return true
    end
    return nil
end)

local PROFILES = {
    { id = "power-saver", icon = "leaf", label = "Economia" },
    { id = "balanced", icon = "sliders", label = "Equilíbrio" },
    { id = "performance", icon = "zap", label = "Desempenho" },
}

local function PowerOverlay()
    -- Ações destrutivas exigem confirmação: o 1º clique arma (expira em timeout_s), o 2º executa a action do engine
    local pending = Store.get("ui.power.confirm", "")
    local armed_at = tonumber(Store.get("ui.power.confirm_at", 0)) or 0
    local timeout_s = confirm_timeout_s()
    if pending ~= "" and os.time() - armed_at > timeout_s then
        pending = ""
    end
    local require_confirm = Store.get("overlays.power.confirm", true) ~= false
    local lock_action = resolve_lock_action()
    local pending_label = ""
    local buttons: { any } = {}
    for _, a in ipairs(ACTIONS) do
        local show_action = Store.get('overlays.power.show_' .. a.id, true) ~= false
        if show_action then
            local armed = pending == a.id
            if armed then
                pending_label = a.label
            end
            local on_click: any = if a.id == "lock" then lock_action else a.action
            if a.confirm and require_confirm and not armed then
                on_click = function()
                    Store.set("ui.power.confirm", a.id)
                    Store.set("ui.power.confirm_at", os.time())
                end
            end
            -- Prévia nas Configurações: botões inertes (nada de suspender/desligar por engano)
            if Overlay.is_preview() then
                on_click = nil
            end
            local sem_color = action_color(a.id)
            local ring_color = if armed then Theme.error else sem_color
            table.insert(buttons, Zenith.Box({
                id = "power_" .. a.id,
                direction = "column",
                align_items = "center",
                justify_content = "center",
                gap = 6,
                width = 90,
                height = RING_CARD_H,
                padding = { vertical = 10, horizontal = 6 },
                background = if armed then Theme.alpha(Theme.error, 0.14) else Theme.surface_variant,
                border_width = 1,
                border_color = if armed then Theme.error else Theme.alpha(Theme.border, 0.48),
                border_radius = Theme.radius.lg,
                hover_background = if armed then Theme.alpha(Theme.error, 0.22) else Theme.hover,
                hover_border_color = if armed then Theme.error else Theme.alpha(sem_color, 0.7),
                cursor = if on_click then "pointer" else nil,
                on_click = on_click,
                children = {
                    Charts.ring_gauge(58, if armed then 100 else 82, {
                        color = ring_color,
                        stroke_w = 3.5,
                        icon = a.icon,
                        icon_size = 24,
                        icon_color = ring_color,
                    }),
                    Zenith.Text({
                        text = if armed then "Confirmar" else a.label,
                        font_size = Theme.font.label,
                        font_weight = "semibold",
                        color = if armed then Theme.error else Theme.text,
                        truncate = true,
                    }),
                    Charts.keycap(string.upper(a.hotkey), { accent = armed }),
                },
            }))
        end
    end

    local raw_time, raw_date = read_time_and_date()
    local current = Common.service("PowerProfile")
    local bat = Common.service("Battery")

    local status_children: { any } = {}
    if pending ~= "" then
        local confirm_target = if pending_label ~= "" then pending_label else pending
        table.insert(status_children, Icons.node("warning", 13, Theme.error))
        table.insert(status_children, Zenith.Text({
            text = "Clique novamente para confirmar " .. confirm_target,
            font_size = Theme.font.label,
            font_weight = "semibold",
            color = Theme.error,
        }))
    else
        if raw_date ~= "" then
            table.insert(status_children, Zenith.Text({
                text = raw_date,
                font_size = Theme.font.label,
                color = Theme.text_muted,
            }))
            table.insert(status_children, Zenith.Text({
                text = "·",
                font_size = Theme.font.label,
                color = Theme.text_muted,
            }))
        end
        if type(bat) == "table" and tonumber(bat.percent or bat.percentage) ~= nil then
            local pct = math.floor(tonumber(bat.percent or bat.percentage) or 0)
            local charging = bat.charging == true or bat.is_charging == true
            local bat_icon = if charging then "battery_charging" elseif pct <= 25 then "battery_low" else "battery"
            local bat_color = if not charging and pct <= 20 then Theme.error elseif charging then Theme.success else Theme.text_muted
            table.insert(status_children, Icons.node(bat_icon, 13, bat_color))
            table.insert(status_children, Zenith.Text({
                text = string.format("%d%%", pct) .. (if charging then " · carregando" else ""),
                font_size = Theme.font.label,
                color = Theme.text_muted,
            }))
        else
            table.insert(status_children, Icons.node("plug", 13, Theme.text_muted))
            table.insert(status_children, Zenith.Text({
                text = "AC",
                font_size = Theme.font.label,
                color = Theme.text_muted,
            }))
        end
        local prof_name = profile_label(current)
        if prof_name then
            table.insert(status_children, Zenith.Text({
                text = "· " .. prof_name,
                font_size = Theme.font.label,
                color = Theme.text_muted,
            }))
        end
    end

    local hero = Zenith.Box({
        direction = "column",
        align_items = "center",
        justify_content = "center",
        gap = 4,
        width = "100%",
        height = HERO_H,
        children = {
            Zenith.Text({
                text = raw_time,
                font_family = "Inter Display",
                font_size = Theme.font.display * 2 + 8,
                font_weight = "light",
                letter_spacing = -0.02,
                color = Theme.text,
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "center",
                gap = 6,
                children = status_children,
            }),
        },
    })

    local profiles: { any } = {}
    for _, p in ipairs(PROFILES) do
        table.insert(profiles, Overlay.button(
            "power_profile_" .. p.id,
            p.icon,
            p.label,
            if Overlay.is_preview() then nil else "power:profile:" .. p.id,
            { accent = current == p.id, grow = true, natural = true }
        ))
    end

    local footer = Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = 8,
        width = "100%",
        height = FOOTER_H,
        children = {
            Charts.keycap("Esc"),
            Zenith.Text({
                text = "fechar",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
            Zenith.Text({
                text = "·",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
            Charts.keycap("L U H E R S"),
            Zenith.Text({
                text = "ação rápida",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
        },
    })

    local show_profiles = Store.get("overlays.power.show_profiles", true) ~= false
    local body: { any } = { hero }
    if #buttons == 0 then
        table.insert(body, Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            width = "100%",
            height = EMPTY_H,
            children = { Overlay.empty("power", "Nenhuma ação ativa") },
        }))
    else
        table.insert(body, Zenith.Box({
            direction = "row",
            justify_content = "center",
            align_items = "center",
            gap = 10,
            width = "100%",
            height = RING_CARD_H,
            children = buttons,
        }))
    end
    if show_profiles then
        table.insert(body, Overlay.label("Perfil de energia"))
        table.insert(body, Zenith.Box({ direction = "row", gap = 6, width = "100%", height = PROFILES_H, children = profiles }))
    end
    table.insert(body, footer)

    local content_h = if #buttons == 0 then EMPTY_H else RING_CARD_H
    local num_children = 3 + (if show_profiles then 2 else 0)
    local children_h = HERO_H + content_h + FOOTER_H + (if show_profiles then (LABEL_H + PROFILES_H) else 0)
    local gaps_h = (num_children - 1) * GAP
    local win_height = PAD_Y + children_h + gaps_h
    return Overlay.window({ side = "center", width = 620, height = win_height }, body)
end

Overlay.register("Power", PowerOverlay)
return PowerOverlay()
