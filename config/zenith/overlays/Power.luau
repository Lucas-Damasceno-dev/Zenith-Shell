--!strict
-- Zenith Desktop Shell — Overlay Energia
-- Bloquear / suspender / reiniciar / desligar com confirmação em dois cliques e perfil de energia.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")

local ACTIONS = {
    { id = "lock", icon = "󰌾", label = "Bloquear", action = "cmd:loginctl lock-session", confirm = false },
    { id = "suspend", icon = "󰤄", label = "Suspender", action = "power:suspend", confirm = true },
    { id = "reboot", icon = "󰜉", label = "Reiniciar", action = "power:reboot", confirm = true },
    { id = "poweroff", icon = "󰐥", label = "Desligar", action = "power:poweroff", confirm = true },
}

local PROFILES = {
    { id = "power-saver", icon = "󰾆", label = "Economia" },
    { id = "balanced", icon = "󰾅", label = "Equilíbrio" },
    { id = "performance", icon = "󰓅", label = "Desempenho" },
}

local function PowerOverlay()
    -- Ações destrutivas exigem confirmação: o 1º clique arma (expira em 5s), o 2º executa a action do engine
    local pending = Store.get("ui.power.confirm", "")
    local armed_at = tonumber(Store.get("ui.power.confirm_at", 0)) or 0
    if pending ~= "" and os.time() - armed_at > 5 then
        pending = ""
    end
    local buttons: { any } = {}
    for _, a in ipairs(ACTIONS) do
        local armed = pending == a.id
        local on_click: any = a.action
        if a.confirm and not armed then
            on_click = function()
                Store.set("ui.power.confirm", a.id)
                Store.set("ui.power.confirm_at", os.time())
            end
        end
        table.insert(buttons, Overlay.button("power_" .. a.id, a.icon, if armed then "Confirmar " .. a.label else a.label, on_click,
            { danger = a.id ~= "lock", accent = armed, grow = true }))
    end

    local current = Common.service("PowerProfile")
    local profiles: { any } = {}
    for _, p in ipairs(PROFILES) do
        table.insert(profiles, Overlay.button("power_profile_" .. p.id, p.icon, p.label, "power:profile:" .. p.id, { accent = current == p.id, grow = true }))
    end

    return Overlay.window({ side = "right", width = 340, height = 250 }, {
        Overlay.title("󰐥", "Energia", if pending ~= "" then "Clique novamente para confirmar" else "Sessão e perfil de energia"),
        Zenith.Box({ direction = "row", gap = 8, width = "100%", children = { buttons[1], buttons[2] } }),
        Zenith.Box({ direction = "row", gap = 8, width = "100%", children = { buttons[3], buttons[4] } }),
        Zenith.Text({ text = "Perfil de energia", font_size = 10, font_weight = "bold", color = Theme.text_muted }),
        Zenith.Box({ direction = "row", gap = 6, width = "100%", children = profiles }),
    })
end

return PowerOverlay()
