--!strict
-- Zenith Desktop Shell — Widget de Bandeja do Sistema (StatusNotifierItem)
-- Ícone por item (tema de ícones XDG); clique ativa, clique direito abre o menu do app,
-- clique do meio dispara a ação secundária.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function Tray(props: any?)
    if Store.get("bar.tray.enabled", true) == false then
        return Common.hidden("zenith_tray_widget")
    end

    local compact = Common.style(props)
    local icon_size = math.max(12, math.min(24, tonumber(Store.get("bar.tray.icon_size", 16)) or 16))
    local icon_px = Common.px(icon_size)
    local max_items = math.max(1, math.min(16, tonumber(Store.get("bar.tray.max_items", 8)) or 8))

    local items = Common.service("Tray")
    if type(items) ~= "table" or #items == 0 then
        return Common.hidden("zenith_tray_widget")
    end

    local children: { any } = {}
    for i, item in ipairs(items) do
        if i > max_items then
            break
        end
        local title = tostring(item.title or item.id or "app")
        local glyph = if type(item.icon_path) == "string" and item.icon_path ~= ""
            then Zenith.Image({ src = item.icon_path, width = icon_px, height = icon_px })
            else Zenith.Text({ text = string.upper(string.sub(title, 1, 1)), font_size = Common.text_size(compact), font_weight = "bold", color = Theme.text })
        table.insert(children, Zenith.Box({
            id = "tray_item_" .. tostring(i),
            direction = "row",
            align_items = "center",
            justify_content = "center",
            padding = { horizontal = 2, vertical = 1 },
            border_radius = Theme.radius.xs,
            hover_background = Theme.hover,
            cursor = "pointer",
            tooltip = Common.tooltip("tray", title),
            on_click = item.action,
            on_right_click = item.context_action,
            on_middle_click = item.secondary_action,
            children = { glyph },
        }))
    end

    return Common.frame("zenith_tray_widget", props, {
        gap = if compact then 4 else 6,
        children = children,
    })
end

return Tray
