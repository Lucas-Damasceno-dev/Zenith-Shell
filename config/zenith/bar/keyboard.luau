--!strict
-- Zenith Desktop Shell — Widget de Layout de Teclado (evento activelayout do Hyprland)
-- Sigla ISO, nome, bandeira ou apelidos do layout ativo; clique alterna para o próximo layout configurado.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local FLAGS: { [string]: string } = {
    br = "🇧🇷",
    us = "🇺🇸",
    gb = "🇬🇧",
    pt = "🇵🇹",
    es = "🇪🇸",
    fr = "🇫🇷",
    de = "🇩🇪",
    it = "🇮🇹",
    jp = "🇯🇵",
    ru = "🇷🇺",
}

local function trim(s: string): string
    return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

local function parse_aliases(raw: any): { [string]: string }
    local map: { [string]: string } = {}
    if type(raw) ~= "string" or raw == "" then
        return map
    end
    for entry in string.gmatch(raw, "[^,;]+") do
        local eq = string.find(entry, "=")
        if eq then
            local k = trim(string.sub(entry, 1, eq - 1))
            local v = trim(string.sub(entry, eq + 1))
            if k ~= "" and v ~= "" then
                map[k] = v
                map[string.lower(k)] = v
            end
        end
    end
    return map
end

local function Keyboard(props: any?)
    if Store.get("bar.keyboard.enabled", true) == false then
        return Common.hidden("zenith_keyboard_widget")
    end

    local compact = Common.style(props)
    local show_name = Store.get("bar.keyboard.show_name", false) == true
    local show_icon = Store.get("bar.keyboard.show_icon", true) ~= false
    local uppercase = Store.get("bar.keyboard.uppercase", true) ~= false

    local default_format = if show_name then "name" else "short"
    local format_raw = Store.get("bar.keyboard.format", default_format)
    local format = if format_raw == "name" or format_raw == "flag" or format_raw == "short" then format_raw else default_format

    local snap = Common.service("KeyboardLayout") or {}
    local short_raw = if type(snap.short) == "string" and snap.short ~= "" then snap.short else "??"
    local short = if uppercase then string.upper(short_raw) else short_raw
    local name = if type(snap.name) == "string" and snap.name ~= "" then snap.name else short

    local display_text: string = if format == "name"
        then Strings.truncate(name, 16)
        elseif format == "flag" then (FLAGS[string.lower(short_raw)] or short)
        else short

    local aliases_raw = Store.get("bar.keyboard.aliases", "")
    local aliases = parse_aliases(aliases_raw)
    local alias_match = aliases[string.lower(short_raw)]
        or aliases[short_raw]
        or aliases[string.lower(display_text)]
        or aliases[display_text]
        or aliases[string.lower(name)]
        or aliases[name]

    if alias_match ~= nil and alias_match ~= "" then
        display_text = alias_match
    end

    display_text = Strings.truncate(display_text, 16)

    local children: { any } = {}
    if show_icon then
        table.insert(children, Icons.node("keyboard", Common.svg_icon_size(compact), Common.icon_color(), "keyboard_widget_icon"))
    end
    table.insert(children, Zenith.Text({
        id = "keyboard_widget_text",
        text = display_text,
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
