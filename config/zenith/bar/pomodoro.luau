--!strict
-- Zenith Desktop Shell — Widget Pomodoro (Produtividade & Foco)
-- Pílula de status do timer Pomodoro da barra (paridade Quickshell BarPomodoro).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function format_timer(secs: number): string
    local s = math.max(0, math.floor(secs))
    local m = math.floor(s / 60)
    local rem_s = s % 60
    return string.format("%02d:%02d", m, rem_s)
end

local function Pomodoro(props: any?)
    if Store.get("bar.pomodoro.enabled", false) == false then
        return Common.hidden("zenith_pomodoro_widget")
    end

    local compact = Common.style(props)
    local hide_when_idle = Store.get("bar.pomodoro.hide_when_idle", false) == true

    local running = Store.get("services.pomodoro.running", false) == true
    local is_break = Store.get("services.pomodoro.is_break", false) == true
    local remaining = tonumber(Store.get("services.pomodoro.remaining", 1500)) or 1500

    if not running and hide_when_idle then
        return Common.hidden("zenith_pomodoro_widget")
    end

    local icon = if is_break then "󰄉" else (if running then "󰔛" else "󱎫")
    local color = if is_break then Theme.success elseif running then Theme.primary else Theme.text_muted

    local children: { any } = {
        Zenith.Text({
            id = "pomodoro_widget_icon",
            text = icon,
            font_size = Common.icon_size(compact),
            color = color,
        }),
        Zenith.Text({
            id = "pomodoro_widget_time",
            text = format_timer(remaining),
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = if running then Theme.text else Theme.text_muted,
            truncate = true,
        }),
    }

    local state_label = if is_break then "Pausa" elseif running then "Foco" else "Inativo"

    return Common.frame("zenith_pomodoro_widget", props, {
        children = children,
        tooltip = string.format("Pomodoro: %s (%s)\n• Clique: Iniciar / Pausar\n• Botão Direito: Calendário", state_label, format_timer(remaining)),
        on_click = function()
            local cur = Store.get("services.pomodoro.running", false) == true
            Store.set("services.pomodoro.running", not cur)
        end,
        on_right_click = "popup:toggle:Calendar",
    })
end

return Pomodoro
