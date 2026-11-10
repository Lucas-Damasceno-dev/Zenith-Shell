--!strict
-- Zenith Desktop Shell — Widget de Janela Ativa (Hyprland IPC)
-- Título da janela focada com truncamento UTF-8 seguro e classe opcional do aplicativo.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local function Window(props: any?)
    if Store.get("bar.window.enabled", true) == false then
        return Common.hidden("zenith_window_widget")
    end

    local compact = Common.style(props)
    local max_chars = math.max(10, math.min(120, tonumber(Store.get("bar.window.max_chars", 40)) or 40))
    local show_class = Store.get("bar.window.show_class", false) == true
    local show_icon = Store.get("bar.window.show_icon", true) ~= false
    local empty_text = Store.get("bar.window.empty_text", "Área de trabalho")

    local snap = Common.service("ActiveWindow") or {}
    local title = if type(snap.title) == "string" then snap.title else ""
    local class = if type(snap.class) == "string" then snap.class else ""
    local is_empty = title == "" and class == ""

    if is_empty and (empty_text == nil or empty_text == "") then
        return Common.hidden("zenith_window_widget")
    end

    local label = if is_empty then empty_text elseif title ~= "" then title else class
    local children: { any } = {}

    if show_icon then
        table.insert(children, Zenith.Text({
            id = "window_widget_icon",
            text = if is_empty then "󰇄" else "󰖯",
            font_size = Common.icon_size(compact),
            color = Theme.primary,
        }))
    end

    if show_class and not is_empty and class ~= "" then
        table.insert(children, Zenith.Text({
            id = "window_widget_class",
            text = Strings.truncate(class, 18),
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = Theme.primary,
            truncate = true,
        }))
    end

    table.insert(children, Zenith.Text({
        id = "window_widget_title",
        text = Strings.truncate(label, max_chars),
        font_size = Common.text_size(compact),
        font_weight = "medium",
        color = if is_empty then Theme.text_muted else Theme.text,
        truncate = true,
    }))

    return Common.frame("zenith_window_widget", props, {
        children = children,
        tooltip = if is_empty then nil else string.format("%s\nClasse: %s", title, class),
    })
end

return Window
