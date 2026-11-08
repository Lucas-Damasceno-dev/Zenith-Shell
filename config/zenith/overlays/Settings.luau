--!strict
-- Zenith Desktop Shell — Settings Overlay Entrypoint
-- Janela layer-shell centralizada do lado da barra; teclado sob demanda (campos de texto).
local Settings = Zenith.import("settings/init")
local Overlay = Zenith.import("core/overlay")

local anchor, margin = Overlay.placement(nil, 6)
return Zenith.Window({
    anchor = anchor,
    margins = margin,
    width = 1040,
    height = 660,
    layer = "overlay",
    keyboard = "on_demand",
    ui_scale = Overlay.ui_scale(),
    children = { Settings() },
} :: any)
