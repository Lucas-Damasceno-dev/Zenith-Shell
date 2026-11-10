--!strict
-- Zenith Desktop Shell — Configurações: Dock
-- Liga a superfície do dock (overlays/Dock.luau), ocultação, ampliação e apps fixados.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")

local function pinned(): { any }
    local list = Store.get("dock.pinned", nil)
    return if type(list) == "table" then list else {}
end

local function DockPage()
    local enabled = Store.get("dock.enabled", false) == true
    local rows: { any } = {}
    for i, p in ipairs(pinned()) do
        local class = tostring(p.class or "")
        table.insert(rows, Zenith.Box({
            id = "dock_pin_row_" .. tostring(i),
            direction = "row",
            align_items = "center",
            gap = 10,
            width = "100%",
            height = 40,
            padding = { horizontal = 10, vertical = 4 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.border,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Image({ src = tostring(p.icon or string.lower(class)), width = 24, height = 24 }),
                Zenith.Box({ direction = "column", flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                    Zenith.Text({ text = tostring(p.name or class), font_size = Theme.font.label, font_weight = "medium", color = Theme.text, truncate = true }),
                    Zenith.Text({ text = tostring(p.exec or class), font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                } }),
                C.button("dock_unpin_" .. tostring(i), "󰐃", "Desafixar", function()
                    local list = table.clone(pinned())
                    table.remove(list, i)
                    Store.set("dock.pinned", list)
                end),
            },
        }))
    end
    if #rows == 0 then
        table.insert(rows, Zenith.Text({ text = "Usando os fixados padrão (Terminal, Navegador). Clique direito num ícone do dock fixa/desafixa.", font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }))
    end

    local children: { any } = {
        C.section("Dock", "Superfície própria na base da tela, com apps fixados e abertos.", {
            C.overlay_preview("preview_dock", "Dock"),
            C.row({
                C.toggle("toggle_dock_enabled", "dock.enabled", false, "󱂬", "Mostrar dock", "Cria ou remove a superfície na hora"),
                C.toggle("toggle_dock_autohide", "dock.autoHide", true, "󰘸", "Ocultar automaticamente", "Aparece ao encostar o cursor na base"),
            }),
        }),
    }
    if enabled then
        table.insert(children, C.section("Aparência", "Tamanho dos ícones e comportamento sob o cursor.", {
            C.row({
                C.toggle("toggle_dock_magnification", "dock.magnification", true, "󰍉", "Ampliar sob o cursor", "Ícones crescem perto do ponteiro"),
                C.toggle("toggle_dock_running", "dock.show_running", true, "󰖯", "Mostrar abertos", "Apps não fixados à direita do divisor"),
            }),
            C.grid({
                C.stepper("stepper_dock_icon", "Ícones (px)", "󰀻", tonumber(Store.get("dock.icon_size", 40)) or 40, 28, 64, 4, { 32, 40, 48, 56 }, function(v: number)
                    Store.set("dock.icon_size", v)
                end),
                C.stepper("stepper_dock_height", "Altura da superfície (px)", "󰘵", tonumber(Store.get("dock.height", 58)) or 58, 44, 96, 2, { 52, 58, 64, 72 }, function(v: number)
                    Store.set("dock.height", v)
                end),
            }, 2),
        }))
        table.insert(children, C.section("Fixados", "Ordem do dock. Clique direito num ícone do dock fixa ou desafixa o app.", rows))
    end
    return C.page("settings_page_dock", "Dock", "Lançador de apps na base da tela.", children)
end

return DockPage
