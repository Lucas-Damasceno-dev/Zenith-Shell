--!strict
-- Zenith Desktop Shell — Configurações: Hora e Data
-- Formato da hora, data e ação do clique do widget bar/clock (a alocação fica em Barra › Clusters).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function ClockPage()
    local show_date = Store.get("bar.clock.show_date", true) ~= false
    local children: { any } = {
        C.preview("clock_showcase_banner", "clock"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_calendar", "Calendar"),
        }),
        C.enable_card("clock", ""),
        C.section("Hora", "", {
            C.row({
                C.toggle("toggle_clock_format_24h", "bar.clock.format_24h", true, "󰥔", "Formato 24 horas", "12h AM/PM se desligado"),
                C.toggle("toggle_clock_seconds", "bar.clock.show_seconds", false, "󱑂", "Segundos", nil),
            }),
            C.row({
                C.toggle("toggle_clock_show_icon", "bar.clock.show_icon", true, "󰅐", "Ícone", nil),
                C.toggle("toggle_clock_show_date", "bar.clock.show_date", true, "󰃭", "Mostrar data", nil),
            }),
        }),
    }
    if show_date then
        table.insert(children, C.section("Data", "", {
            C.chips("chip_date_format_", "bar.clock.date_format", "standard", {
                { value = "standard", label = "Padrão", hint = "Ter, 03 Nov" },
                { value = "compact", label = "Compacto", hint = "03/11" },
                { value = "extended", label = "Extenso", hint = "Terça-feira, 03 Nov" },
                { value = "iso", label = "ISO", hint = "2026-11-03" },
            }),
        }))
    end
    table.insert(children, C.section("Calendário", "", {
        C.chips("chip_calendar_week_", "overlays.calendar.week_start", "sunday", {
            { value = "sunday", label = "Domingo" },
            { value = "monday", label = "Segunda" },
        }),
        C.row({
            C.toggle("toggle_calendar_weekends", "overlays.calendar.dim_weekends", true, "󰃶", "Esmaecer fins de semana", nil),
        }),
    }))
    table.insert(children, C.section("Clique", "", {
        C.chips("chip_clock_action_", "bar.clock.click_action", "popup:toggle:Calendar", {
            { value = "popup:toggle:Calendar", label = "󰃭  Calendário", id = "btn_clock_action_calendar" },
            { value = "popup:toggle:Settings", label = "󰒓  Configurações", id = "btn_clock_action_settings" },
        }),
    }))
    table.insert(children, C.section("Ações Rápidas", "", {
        C.row({
            C.confirm_button("btn_clock_reset", "󰦛", "Redefinir", function()
                Store.batch("Redefinir Hora e Data", function()
                    Store.reset("bar.clock")
                    Store.reset("overlays.calendar")
                end)
            end),
        }),
    }))
    return C.page("settings_page_clock", "Hora e Data", "", children)
end

return ClockPage
