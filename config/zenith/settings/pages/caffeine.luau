--!strict
-- Zenith Desktop Shell — Settings: Cafeína
-- Inibidor de ociosidade: temporizador de desligamento automático, notificações e estilo do ícone.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function CaffeinePage()
    return C.page("settings_page_caffeine", "Cafeína", "Impede bloqueio e suspensão por ociosidade.", {
        C.preview("caffeine_showcase_banner", "caffeine"),
        C.enable_card("caffeine", ""),
        C.section("Aparência", "", {
            C.row({
                C.toggle("toggle_caffeine_show_label", "bar.caffeine.show_label", false, "󰅶", "Mostrar rótulo", nil),
                C.toggle("toggle_caffeine_notify", "bar.caffeine.notify", false, "󰂚", "Notificar ao expirar", nil),
            }),
            C.chips("chip_caffeine_icon_", "bar.caffeine.icon_style", "cup", {
                { value = "cup", label = "Xícara", hint = "󰅶 / 󰾪" },
                { value = "eye", label = "Olho", hint = "󰈈 / 󰈉" },
                { value = "moon", label = "Sol/Lua", hint = "󰖨 / 󰖔" },
            }),
        }),
        C.section("Duração", "0 = infinito", {
            C.chips("chip_caffeine_duration_", "bar.caffeine.duration_min", 0, {
                { value = 0, label = "Infinito" },
                { value = 15, label = "15 min" },
                { value = 30, label = "30 min" },
                { value = 60, label = "1 hora" },
                { value = 120, label = "2 horas" },
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.grid({
                C.button("btn_caffeine_toggle", "󰅶", "Alternar", function()
                    Zenith.action("idle:toggle_inhibit:caffeine")
                end, true),
                C.confirm_button("btn_caffeine_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.caffeine")
                end),
            }, 2),
        }),
    })
end

return CaffeinePage
