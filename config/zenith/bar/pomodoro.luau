--!strict
-- Zenith Desktop Shell — Widget Pomodoro (Produtividade & Foco)
-- Pílula de status do timer Pomodoro da barra (paridade Quickshell BarPomodoro).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")
local PomoEngine = Zenith.import("core/pomodoro")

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

    local state = PomoEngine.tick(false)
    local running = state.running
    local is_break = state.is_break
    local remaining = state.remaining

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
            width_template = "00:00",
            font_family = Theme.mono, -- dígitos de largura igual
            text = format_timer(remaining),
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = if running then Theme.text else Theme.text_muted,
            truncate = true,
        }),
    }

    local state_label = if is_break then "Pausa" elseif running then "Foco" else "Inativo"

    -- Anteriormente "popup:toggle:Calendar"; clique direito reinicia o Pomodoro
    return Common.frame("zenith_pomodoro_widget", props, {
        children = children,
        tooltip = string.format("Pomodoro: %s (%s)\n• Clique: Iniciar / Pausar\n• Botão Direito: Reiniciar", state_label, format_timer(remaining)),
        on_click = function()
            PomoEngine.toggle()
        end,
        on_right_click = function()
            PomoEngine.reset()
        end,
    })
end

return Pomodoro
