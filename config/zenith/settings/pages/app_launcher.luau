--!strict
-- Zenith Desktop Shell — Configurações: Lançador de Apps
-- Botão dedicado na barra para abrir o Launcher, com personalização do ícone.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function AppLauncherPage()
    return C.page("settings_page_app_launcher", "Lançador de Apps", "", {
        C.preview("app_launcher_showcase_banner", "app_launcher"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_app_launcher", "Launcher"),
        }),
        C.enable_card("app_launcher", ""),
        C.section("Ícone", "", {
            C.row({
                C.text_field("input_app_launcher_icon", "bar.app_launcher.icon", "", "", "Ícone personalizado", "vazio = padrão do tema"),
            }),
            C.chips("chip_app_launcher_icon_", "bar.app_launcher.icon", "", {
                { id = "chip_app_launcher_icon_default", value = "", label = "Padrão" },
                { id = "chip_app_launcher_icon_nixos", value = "󱄅", label = "󱄅  NixOS" },
                { id = "chip_app_launcher_icon_apps", value = "󰀻", label = "󰀻  Apps" },
                { id = "chip_app_launcher_icon_search", value = "󰍉", label = "󰍉  Lupa" },
                { id = "chip_app_launcher_icon_hyprland", value = "", label = "  Hyprland" },
            }),
        }),
        C.section("Ações Rápidas", "", {
            C.row({
                C.confirm_button("btn_app_launcher_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.app_launcher")
                end),
            }),
        }),
    })
end

return AppLauncherPage
