--!strict
-- Zenith Desktop Shell — Widget de Layout de Teclado (evento activelayout do Hyprland)
-- Sigla ISO do layout ativo; clique alterna para o próximo layout configurado.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local function Keyboard(props: any?)
    if Store.get("bar.keyboard.enabled", true) == false then
        return Common.hidden("zenith_keyboard_widget")
    end

    local compact = Common.style(props)
    local show_name = Store.get("bar.keyboard.show_name", false) == true
    local show_icon = Store.get("bar.keyboard.show_icon", true) ~= false
    local uppercase = Store.get("bar.keyboard.uppercase", true) ~= false

    local snap = Common.service("KeyboardLayout") or {}
    local short_raw = if type(snap.short) == "string" and snap.short ~= "" then snap.short else "??"
    local short = if uppercase then string.upper(short_raw) else short_raw
    local name = if type(snap.name) == "string" and snap.name ~= "" then snap.name else short

    local children: { any } = {}
    if show_icon then
        table.insert(children, Zenith.Text({ id = "keyboard_widget_icon", text = "󰌌", font_size = Common.icon_size(compact), color = Theme.primary }))
    end
    table.insert(children, Zenith.Text({
        id = "keyboard_widget_text",
        text = if show_name then Strings.truncate(name, 16) else short,
        font_size = Common.text_size(compact),
        font_weight = "bold",
        color = Theme.text,
        truncate = true,
    }))

    return Common.frame("zenith_keyboard_widget", props, {
        tooltip = string.format("Layout: %s\nClique: próximo layout", name),
        on_click = "cmd:hyprctl switchxkblayout all next",
        children = children,
    })
end

return Keyboard
