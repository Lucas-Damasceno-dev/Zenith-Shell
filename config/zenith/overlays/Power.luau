--!strict
-- Zenith Desktop Shell — Overlay Energia
-- Bloquear / suspender / encerrar sessão / reiniciar / desligar com confirmação em dois cliques e perfil de energia.
-- overlays.power.{confirm,lock_command,show_profiles} vêm de Configurações › Overlays.
-- overlays.power.{show_lock,show_suspend,show_logout,show_reboot,show_poweroff,confirm_timeout_s} vêm de Configurações › Energia.

local Store = Zenith.import("core/store")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local BTN_H = 32 -- altura de cada linha de botão de ação (Overlay.button) = Theme.control.height
local LABEL_H = 16 -- altura de Overlay.label
local PROFILES_H = 32 -- altura da linha de perfis de energia (Overlay.button) = Theme.control.height
local EMPTY_H = 46 -- altura de Overlay.empty

local ACTIONS = {
    { id = "lock", icon = "󰌾", label = "Bloquear", hotkey = "l", action = "lock", confirm = false },
    { id = "suspend", icon = "󰤄", label = "Suspender", hotkey = "u", action = "power:suspend", confirm = true },
    { id = "logout", icon = "󰍃", label = "Encerrar sessão", hotkey = "e", action = "dispatch:exit:", confirm = true },
    { id = "reboot", icon = "󰜉", label = "Reiniciar", hotkey = "r", action = "power:reboot", confirm = true },
    { id = "poweroff", icon = "󰐥", label = "Desligar", hotkey = "s", action = "power:poweroff", confirm = true },
    { id = "hibernate", icon = "󰒲", label = "Hibernar", hotkey = "h", action = "cmd:systemctl hibernate", confirm = true },
}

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
    { id = "power-saver", icon = "󰾆", label = "Economia" },
    { id = "balanced", icon = "󰾅", label = "Equilíbrio" },
    { id = "performance", icon = "󰓅", label = "Desempenho" },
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
    local buttons: { any } = {}
    for _, a in ipairs(ACTIONS) do
        local show_action = Store.get('overlays.power.show_' .. a.id, true) ~= false
        if show_action then
            local armed = pending == a.id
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
            table.insert(buttons, Overlay.button("power_" .. a.id, a.icon, if armed then "Confirmar " .. a.label else a.label, on_click,
                { danger = a.confirm, accent = armed, grow = true }))
        end
    end

    local current = Common.service("PowerProfile")
    local profiles: { any } = {}
    for _, p in ipairs(PROFILES) do
        table.insert(profiles, Overlay.button("power_profile_" .. p.id, p.icon, p.label, if Overlay.is_preview() then nil else "power:profile:" .. p.id, { accent = current == p.id, grow = true, natural = true }))
    end

    local show_profiles = Store.get("overlays.power.show_profiles", true) ~= false
    local body: { any } = {
        Overlay.title("󰐥", "Energia", if pending ~= "" then "Clique novamente para confirmar" else "Sessão e perfil de energia"),
    }
    if #buttons == 0 then
        table.insert(body, Overlay.empty("󰐥", "Nenhuma ação habilitada nas configurações"))
    else
        for i = 1, #buttons, 2 do
            local row_children = { buttons[i] }
            if buttons[i + 1] then
                table.insert(row_children, buttons[i + 1])
            end
            table.insert(body, Zenith.Box({ direction = "row", gap = 8, width = "100%", children = row_children }))
        end
    end
    if show_profiles then
        table.insert(body, Overlay.label("Perfil de energia"))
        table.insert(body, Zenith.Box({ direction = "row", gap = 6, width = "100%", children = profiles }))
    end

    local win_height = 0
    if #buttons == 0 then
        local num_children = 2 + (if show_profiles then 2 else 0)
        local children_h = TITLE_H + EMPTY_H + (if show_profiles then (LABEL_H + PROFILES_H) else 0)
        local gaps_h = (num_children - 1) * GAP
        win_height = PAD_Y + children_h + gaps_h
    else
        local num_rows = math.ceil(#buttons / 2)
        local num_children = 1 + num_rows + (if show_profiles then 2 else 0)
        local children_h = TITLE_H + num_rows * BTN_H + (if show_profiles then (LABEL_H + PROFILES_H) else 0)
        local gaps_h = (num_children - 1) * GAP
        win_height = PAD_Y + children_h + gaps_h
    end
    return Overlay.window({ side = "right", width = 340, height = win_height }, body)
end

Overlay.register("Power", PowerOverlay)
return PowerOverlay()
