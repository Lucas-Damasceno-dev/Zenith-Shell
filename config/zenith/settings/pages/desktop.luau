--!strict
-- Zenith Desktop Shell — Configurações: Área de Trabalho
-- Controles do canvas ambiental (DesktopCanvas) e moldura perimetral (ScreenFrame).

local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")

local function DesktopPage()
    return C.page("settings_page_desktop", "Área de Trabalho", "Widgets sobre o papel de parede e moldura.", {
        C.section("Área de Trabalho (Desktop Canvas)", "", {
            C.overlay_preview("preview_overlay_desktop_canvas", "DesktopCanvas"),
            C.row({
                C.button("btn_open_desktop_canvas", "󰹑", "Abrir Área de Trabalho", function()
                    Zenith.action("popup:toggle:DesktopCanvas")
                end),
            }),
            C.chips("chip_desktop_canvas_layout_", "overlays.desktop_canvas.layout", "compact", {
                { value = "compact", label = "Compacto", hint = "Cartão único" },
                { value = "corners", label = "3 Cantos", hint = "Centro do papel livre" },
            }),
            C.row({
                C.toggle("toggle_canvas_persistent", "overlays.desktop_canvas.persistent", true, "󰐃", "Persistente na camada inferior", "Mantém o canvas fixo abaixo das janelas"),
                C.toggle("toggle_canvas_clock", "overlays.desktop_canvas.show_clock", true, "󰅐", "Relógio", nil),
            }),
            C.row({
                C.toggle("toggle_canvas_weather", "overlays.desktop_canvas.show_weather", true, "󰖐", "Clima", nil),
                C.toggle("toggle_canvas_notes", "overlays.desktop_canvas.show_notes", true, "󰠮", "Notas Rápidas", nil),
            }),
        }),
        C.section("Moldura de Tela (ScreenFrame)", "", {
            C.overlay_preview("preview_screenframe", "ScreenFrame"),
            Zenith.Box({
                id = "card_screenframe_info",
                direction = "row",
                align_items = "center",
                gap = Theme.space.sm,
                width = "100%",
                padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Text({ text = "󰍹", font_size = Theme.font.title, color = Theme.primary }),
                    Zenith.Box({
                        direction = "column",
                        gap = Theme.space.xxs,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = "Moldura perimetral automática",
                                font_size = Theme.font.label,
                                font_weight = "semibold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            Zenith.Text({
                                text = "Ativa automaticamente nos formatos côncavos com trilhos (bezel_rails) configurados em Barra › Formatos.",
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                                wrap = true,
                            }),
                        },
                    }),
                },
            }),
        }),
    })
end

return DesktopPage
