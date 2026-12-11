--!strict
-- Zenith Desktop Shell — Configurações: Ilha Dinâmica
-- Largura, mídia MPRIS e alertas da cápsula flutuante (overlays/DynamicIsland.luau).

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function DynamicIslandPage()
    return C.page("settings_page_dynamic_island", "Ilha Dinâmica", "Cápsula flutuante de mídia e alertas.", {
        C.section("Ilha Dinâmica (Dynamic Island)", "", {
            C.overlay_preview("preview_overlay_dynamic_island", "DynamicIsland"),
            C.row({
                C.button("btn_open_dynamic_island", "󰘵", "Abrir Ilha Dinâmica", function()
                    Zenith.action("popup:toggle:DynamicIsland")
                end),
            }),
            C.row({
                C.stepper(
                    "stepper_dynamic_island_width",
                    "Largura (px)",
                    "󰘵",
                    tonumber(Store.get("overlays.dynamic_island.width", 380)) or 380,
                    320,
                    520,
                    10,
                    { 340, 380, 420, 460 },
                    function(v: number)
                        Store.set("overlays.dynamic_island.width", v)
                    end
                ),
            }),
            C.row({
                C.toggle("toggle_di_media", "overlays.dynamic_island.show_media", true, "󰝚", "Mídia MPRIS", nil),
                C.toggle("toggle_di_alerts", "overlays.dynamic_island.show_alerts", true, "󰂚", "Alertas", nil),
            }),
        }),
    })
end

return DynamicIslandPage
