--!strict
-- Zenith Desktop Shell — Barra de Tarefas Integrada (Taskbar na Barra)
-- Lista compacta de janelas abertas / ativas com ícones e foco direto (paridade Quickshell BarTaskbar).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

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

local function resolve_icon(class: string): string
    local lower = string.lower(class)
    for k, v in pairs(APP_ICONS) do
        if string.find(lower, k) then
            return v
        end
    end
    return "󰖯"
end

local function Taskbar(props: any?)
    if Store.get("bar.taskbar.enabled", false) == false then
        return Common.hidden("zenith_taskbar_widget")
    end

    local compact = Common.style(props)
    local max_items = math.max(1, math.min(12, tonumber(Store.get("bar.taskbar.max_items", 6)) or 6))

    local raw_clients = Common.service("Clients")
    local clients: { any } = if type(raw_clients) == "table" then raw_clients else {}

    if #clients == 0 then
        return Common.hidden("zenith_taskbar_widget")
    end

    local children: { any } = {}
    local count = 0

    for _, c in ipairs(clients) do
        if count >= max_items then
            break
        end
        local class = if type(c.class) == "string" then c.class else "App"
        local title = if type(c.title) == "string" then c.title else class
        local is_focused = c.focused == true
        local address = if type(c.address) == "string" then c.address else ""
        local icon = resolve_icon(class)

        count = count + 1
        table.insert(children, Zenith.Box({
            id = "taskbar_item_" .. tostring(count),
            direction = "row",
            align_items = "center",
            justify_content = "center",
            padding = { horizontal = Common.px(if compact then 4 else 6), vertical = Common.px(2) },
            border_radius = Theme.radius.sm,
            background = if is_focused then Theme.primary_container else "transparent",
            hover_background = Theme.hover,
            border_width = if is_focused then 1 else 0,
            border_color = if is_focused then Theme.primary else "transparent",
            cursor = "pointer",
            tooltip = Common.tooltip("taskbar", string.format("%s\nClasse: %s\n• Clique: Focar janela", title, class)),
            on_click = function()
                if address ~= "" then
                    Common.service("FocusWindow", address)
                end
            end,
            children = {
                Zenith.Text({
                    text = icon,
                    font_size = Common.icon_size(compact),
                    color = if is_focused then Theme.primary else Theme.text_muted,
                }),
            },
        }))
    end

    return Common.frame("zenith_taskbar_widget", props, {
        children = children,
        tooltip = string.format("Barra de Tarefas: %d janela(s)\n• Clique: Focar janela\n• Botão Direito: Exposé", #clients),
        on_right_click = "popup:toggle:Expose",
    })
end

return Taskbar
