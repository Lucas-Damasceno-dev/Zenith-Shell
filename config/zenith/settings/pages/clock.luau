--!strict
-- Zenith Desktop Shell — Configurações: Hora e Data
-- Formato da hora, data e ação do clique do widget bar/clock (a alocação fica em Barra › Clusters).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function ClockPage()
    local show_date = Store.get("bar.clock.show_date", true) ~= false
    local children: { any } = {
        C.preview("clock_showcase_banner", "clock"),
        C.section("Menu ao clicar", "Prévia do calendário aberto ao clicar no widget.", {
            C.overlay_preview("preview_calendar", "Calendar"),
        }),
        C.enable_card("clock", "Habilita ou oculta o relógio sem perder as preferências."),
        C.section("Hora", "Formato e precisão do horário.", {
            C.row({
                C.toggle("toggle_clock_format_24h", "bar.clock.format_24h", true, "󰥔", "Formato 24 horas", "Desligado: 12h com AM/PM"),
                C.toggle("toggle_clock_seconds", "bar.clock.show_seconds", false, "󱑂", "Mostrar segundos", "Atualiza a cada segundo"),
            }),
            C.row({
                C.toggle("toggle_clock_show_icon", "bar.clock.show_icon", true, "󰅐", "Ícone do relógio", "Exibe o símbolo de relógio antes do texto"),
                C.toggle("toggle_clock_show_date", "bar.clock.show_date", true, "󰃭", "Mostrar data", "Exibe o dia e mês junto ao horário"),
            }),
        }),
    }
    if show_date then
        table.insert(children, C.section("Data", "Estilo da data ao lado da hora.", {
            C.chips("chip_date_format_", "bar.clock.date_format", "standard", {
                { value = "standard", label = "Padrão", hint = "Ter, 03 Nov" },
                { value = "compact", label = "Compacto", hint = "03/11" },
                { value = "extended", label = "Extenso", hint = "Terça-feira, 03 Nov" },
                { value = "iso", label = "ISO", hint = "2026-11-03" },
            }),
        }))
    end
    table.insert(children, C.section("Clique", "O que abre ao clicar no relógio (clique direito sempre abre Configurações).", {
        C.chips("chip_clock_action_", "bar.clock.click_action", "popup:toggle:Calendar", {
            { value = "popup:toggle:Calendar", label = "󰃭  Calendário", id = "btn_clock_action_calendar" },
            { value = "popup:toggle:Settings", label = "󰒓  Configurações", id = "btn_clock_action_settings" },
        }),
    }))
    table.insert(children, C.section("Ações Rápidas", "Atalhos diretos e manutenção das preferências do relógio.", {
        C.grid({
            C.button("btn_clock_open_calendar", "󰃭", "Abrir Calendário", function()
                Zenith.action("popup:toggle:Calendar")
            end, true),
            C.confirm_button("btn_clock_reset", "󰦛", "Redefinir Opções", function()
                Store.reset("bar.clock")
            end),
        }, 2),
    }))
    return C.page("settings_page_clock", "Hora e Data", "Relógio e data da barra.", children)
end

return ClockPage
