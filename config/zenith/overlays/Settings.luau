--!strict
-- Zenith Desktop Shell — Settings Overlay Entrypoint
-- Janela layer-shell centralizada do lado da barra; teclado sob demanda (campos de texto).
local Settings = Zenith.import("settings/init")
local Overlay = Zenith.import("core/overlay")
local Geometry = Zenith.import("settings/geometry")

local geom = Geometry.current()
local anchor, margin = Overlay.placement(nil, 6)
return Zenith.Window({
    anchor = anchor,
    margins = margin,
    width = geom.width,
    height = geom.height,
    layer = "overlay",
    keyboard = "on_demand",
    ui_scale = Overlay.ui_scale(),
    children = { Settings() },
} :: any)
