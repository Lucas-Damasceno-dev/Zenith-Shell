--!strict
-- Zenith Desktop Shell — Settings: Pomodoro
-- Temporizador de foco e produtividade na barra (paridade Quickshell BarPomodoro).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")
local PomoEngine = Zenith.import("core/pomodoro")

local function PomodoroPage()
    return C.page("settings_page_pomodoro", "Pomodoro", "Temporizador de foco, ciclos de trabalho e pausas na barra de status.", {
        C.preview("pomodoro_showcase_banner", "pomodoro"),
        C.section("Menu ao clicar", "Prévia do calendário associado ao temporizador Pomodoro.", {
            C.overlay_preview("preview_calendar_pomodoro", "Calendar"),
        }),
        C.enable_card("pomodoro", "Habilita ou oculta o temporizador Pomodoro na barra de status."),
        C.section("Comportamento na Barra", "Visibilidade do temporizador durante o fluxo de trabalho.", {
            C.row({
                C.toggle("toggle_pomodoro_hide_idle", "bar.pomodoro.hide_when_idle", false, "󱎫", "Ocultar quando Inativo", "Oculta a pílula quando não houver contagem ativa"),
            }),
        }),
        C.section("Duração dos Ciclos", "Tempo de foco e intervalos de descanso do método Pomodoro.", {
            C.chips("chip_pomodoro_work_duration_", "services.pomodoro.work_duration_min", 25, {
                { value = 15, label = "15 min", hint = "Rápido" },
                { value = 25, label = "25 min", hint = "Padrão" },
                { value = 45, label = "45 min", hint = "Avançado" },
                { value = 50, label = "50 min", hint = "Extenso" },
            }),
            C.chips("chip_pomodoro_break_duration_", "services.pomodoro.break_duration_min", 5, {
                { value = 3, label = "3 min", hint = "Curta" },
                { value = 5, label = "5 min", hint = "Padrão" },
                { value = 10, label = "10 min", hint = "Média" },
                { value = 15, label = "15 min", hint = "Longa" },
            }),
        }),
        C.section("Controles Rápidos", "Iniciar, pausar ou reiniciar o temporizador de foco.", {
            C.grid({
                C.button("btn_pomodoro_toggle", "󰔛", "Iniciar / Pausar Temporizador", function()
                    local _ = Store.get("services.pomodoro.running", false)
                    PomoEngine.toggle()
                end),
                C.button("btn_pomodoro_reset", "󰦨", "Reiniciar Temporizador", function()
                    Store.set("services.pomodoro.running", false)
                    Store.set("services.pomodoro.is_break", false)
                    local dur = tonumber(Store.get("services.pomodoro.work_duration_min", 25)) or 25
                    Store.set("services.pomodoro.remaining", dur * 60)
                    PomoEngine.reset(false)
                end),
                C.button("btn_pomodoro_calendar", "󰃶", "Abrir Calendário", function()
                    Zenith.action("popup:toggle:Calendar")
                end),
                C.button("btn_pomodoro_reset_options", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.pomodoro")
                    Store.reset("services.pomodoro")
                end),
            }, 2),
        }),
    })
end

return PomodoroPage
