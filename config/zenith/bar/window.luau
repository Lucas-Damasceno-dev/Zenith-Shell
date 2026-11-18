--!strict
-- Zenith Desktop Shell — Widget de Janela Ativa (Hyprland IPC)
-- Título da janela focada com truncamento UTF-8 seguro, ícone dinâmico por classe e atalhos completos.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local APP_ICONS: { [string]: string } = {
    kitty = "󰆍", alacritty = "󰆍", foot = "󰆍", wezterm = "󰆍",
    firefox = "󰈹", zen = "󰈹", chrome = "󰈹", chromium = "󰈹", brave = "󰈹",
    code = "󰨞", codium = "󰨞", cursor = "󰨞",
    discord = "󰙯", vesktop = "󰙯", webcord = "󰙯",
    spotify = "󰎆",
    obsidian = "󰠮",
    thunar = "󰉋", nautilus = "󰉋", dolphin = "󰉋",
    nvim = "", neovim = "",
    telegram = "󰔁",
    steam = "󰓓",
}

local function resolve_icon(class: string, is_empty: boolean): string
    if is_empty then
        return "󰇄"
    end
    local lower = string.lower(class)
    for k, v in pairs(APP_ICONS) do
        if string.find(lower, k) then
            return v
        end
    end
    return "󰖯"
end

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
            text = resolve_icon(class, is_empty),
            font_size = Common.icon_size(compact),
            color = Common.icon_color(),
        }))
    end

    if show_class and not is_empty and class ~= "" then
        table.insert(children, Zenith.Text({
            id = "window_widget_class",
            text = Strings.truncate(class, 18),
            font_size = Common.text_size(compact),
            font_weight = "semibold",
            color = Theme.text,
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
        tooltip = if is_empty then nil else string.format("%s\nClasse: %s\n• Clique: Exposé\n• Botão Direito: Alternar Janela Flutuante\n• Botão Meio: Fechar Janela", title, class),
        on_click = "popup:toggle:Expose",
        on_right_click = "dispatch:togglefloating",
        on_middle_click = "dispatch:killactive",
        on_scroll_up = function()
            Zenith.dispatch("cyclenext", "prev")
        end,
        on_scroll_down = function()
            Zenith.dispatch("cyclenext", "")
        end,
    })
end

return Window
