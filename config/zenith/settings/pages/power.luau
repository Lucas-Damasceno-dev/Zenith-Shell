--!strict
-- Zenith Desktop Shell — Settings: Menu de Energia
-- Botões visíveis (bloqueio, suspensão, logout, reboot, desligamento) e tempo de confirmação.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function PowerPage()
    local timeout_s = math.max(3, math.min(15, tonumber(Store.get("overlays.power.confirm_timeout_s", 5)) or 5))
    local lock_mode = Store.get("overlays.power.lock_mode", "command")
    local behavior_children: { any } = {
        C.row({
            C.toggle("toggle_power_confirm", "overlays.power.confirm", true, "󰀦", "Confirmar ações", "Pede 2º clique"),
            C.toggle("toggle_power_profiles", "overlays.power.show_profiles", true, "󰾅", "Perfis de energia", nil),
        }),
        C.stepper("stepper_power_confirm_timeout", "Tempo de confirmação", "󱑂", timeout_s, 3, 15, 1, { 3, 5, 10 }, function(v)
            Store.set("overlays.power.confirm_timeout_s", v)
        end, function(v)
            return string.format("%d s", v)
        end),
        C.chips("chip_power_lock_mode_", "overlays.power.lock_mode", "command", {
            { value = "command", label = "󰌾  Comando externo" },
            { value = "zenith", label = "󰍁  Tela da Zenith" },
        }),
    }
    if lock_mode ~= "zenith" then
        table.insert(behavior_children, C.row({
            C.text_field("input_power_lock_command", "overlays.power.lock_command", "loginctl lock-session", "󰌾", "Comando de bloqueio", "loginctl lock-session"),
        }))
    end

    return C.page("settings_page_power", "Menu de energia", "", {
        C.preview("power_showcase_banner", "power"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_power", "Power"),
        }),
        C.enable_card("power", ""),
        C.section("Exibição na barra", "", {
            C.row({
                C.toggle("toggle_power_show_profile", "bar.power.show_profile", false, "󰓅", "Perfil de energia", nil),
            }),
        }),
        C.section("Ações do menu", "", {
            C.row({
                C.toggle("toggle_power_show_lock", "overlays.power.show_lock", true, "󰌾", "Bloquear tela", nil),
                C.toggle("toggle_power_show_suspend", "overlays.power.show_suspend", true, "󰒲", "Suspender", nil),
            }),
            C.row({
                C.toggle("toggle_power_show_logout", "overlays.power.show_logout", true, "󰗽", "Encerrar sessão", nil),
                C.toggle("toggle_power_show_reboot", "overlays.power.show_reboot", true, "󰜉", "Reiniciar", nil),
            }),
            C.row({
                C.toggle("toggle_power_show_poweroff", "overlays.power.show_poweroff", true, "󰐥", "Desligar", nil),
            }),
        }),
        C.section("Confirmação e bloqueio", "", behavior_children),
        C.section("Ações rápidas", "", {
            C.row({
                C.confirm_button("btn_power_reset_options", "󰦛", "Redefinir", function()
                    Store.batch("Redefinir Menu de Energia", function()
                        Store.reset("bar.power")
                        Store.reset("overlays.power")
                    end)
                end),
            }),
        }),
    })
end

return PowerPage
