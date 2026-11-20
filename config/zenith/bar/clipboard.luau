--!strict
-- Zenith Desktop Shell — Widget de Histórico do Clipboard (cliphist)
-- Ícone com a quantidade de entradas; clique abre o overlay Clipboard.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function Clipboard(props: any?)
    if Store.get("bar.clipboard.enabled", true) == false then
        return Common.hidden("zenith_clipboard_widget")
    end
    local compact = Common.style(props)
    local show_count = Store.get("bar.clipboard.show_count", false) == true
    local history = Common.service("ClipboardHistory")
    local count = if type(history) == "table" then #history else 0

    local children: { any } = {
        Zenith.Text({ id = "clipboard_widget_icon", text = "󰅌", font_size = Common.icon_size(compact), color = Common.icon_color() }),
    }
    if show_count and count > 0 then
        table.insert(children, Zenith.Text({
            id = "clipboard_widget_text",
            text = tostring(count),
            width_template = "00",
            font_family = Theme.mono,
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = Theme.text,
        }))
    end
    return Common.frame("zenith_clipboard_widget", props, {
        tooltip = string.format("Clipboard: %d entrada(s)\nClique: histórico", count),
        on_click = "popup:toggle:Clipboard",
        children = children,
    })
end

return Clipboard
