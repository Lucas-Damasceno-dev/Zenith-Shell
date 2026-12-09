--!strict
-- Zenith Desktop Shell — Settings: Pomodoro
-- Temporizador de foco e produtividade na barra (paridade Quickshell BarPomodoro).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")
local PomoEngine = Zenith.import("core/pomodoro")

local function PomodoroPage()
    return C.page("settings_page_pomodoro", "Pomodoro", "", {
        C.preview("pomodoro_showcase_banner", "pomodoro"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_calendar_pomodoro", "Calendar"),
        }),
        C.enable_card("pomodoro", ""),
        C.section("Comportamento na Barra", "", {
            C.row({
                C.toggle("toggle_pomodoro_hide_idle", "bar.pomodoro.hide_when_idle", false, "󱎫", "Ocultar inativo", nil),
            }),
        }),
        C.section("Foco & Pausa", "", {
            C.chips("chip_pomodoro_work_duration_", "services.pomodoro.work_duration_min", 25, {
                { value = 15, label = "15 min" },
                { value = 25, label = "25 min" },
                { value = 45, label = "45 min" },
                { value = 50, label = "50 min" },
            }),
            C.chips("chip_pomodoro_break_duration_", "services.pomodoro.break_duration_min", 5, {
                { value = 3, label = "3 min" },
                { value = 5, label = "5 min" },
                { value = 10, label = "10 min" },
                { value = 15, label = "15 min" },
            }),
        }),
        C.section("Controles", "", {
            C.grid({
                C.button("btn_pomodoro_toggle", "󰔛", "Iniciar / Pausar", function()
                    local _ = Store.get("services.pomodoro.running", false)
                    PomoEngine.toggle()
                end),
                C.button("btn_pomodoro_reset", "󰦨", "Reiniciar", function()
                    Store.set("services.pomodoro.running", false)
                    Store.set("services.pomodoro.is_break", false)
                    local dur = tonumber(Store.get("services.pomodoro.work_duration_min", 25)) or 25
                    Store.set("services.pomodoro.remaining", dur * 60)
                    PomoEngine.reset(false)
                end),
                C.button("btn_pomodoro_calendar", "󰃶", "Calendário", function()
                    Zenith.action("popup:toggle:Calendar")
                end),
                C.confirm_button("btn_pomodoro_reset_options", "󰦛", "Redefinir", function()
                    Store.batch("Redefinir Pomodoro", function()
                        Store.reset("bar.pomodoro")
                        Store.reset("services.pomodoro")
                    end)
                end),
            }, 2),
        }),
    })
end

return PomodoroPage
