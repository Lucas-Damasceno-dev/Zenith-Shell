--!strict
-- Zenith Desktop Shell — Biblioteca Oficial de Ícones Vetoriais (Rounded 2.0px + Sextante Orgânico)
-- Todos os ícones são SVG 24x24 rasterizados via resvg (Zenith.Image), independentes de Nerd Font.
-- Cores são sempre decompostas em #rrggbb + *-opacity (resvg não lê hex de 8 dígitos).
-- Icons.resolve() aceita nome semântico ("wifi", "sextant") OU glifo Nerd Font legado,
-- promovendo automaticamente ícones de UI para Rounded 2.0px SVG com cache em memória.

local Theme = Zenith.import("core/theme")

local Icons = {}

local svg_cache: { [string]: string } = {}
local CACHE_LIMIT = 1024
local cache_size = 0

local function cache_put(key: string, val: string): string
    if cache_size >= CACHE_LIMIT then
        svg_cache = {}
        cache_size = 0
    end
    svg_cache[key] = val
    cache_size += 1
    return val
end

function Icons.svg_paint(color: string, attr: string, extra_alpha: number?): string
    if type(color) ~= "string" or string.sub(color, 1, 1) ~= "#" or #color < 7 then
        return string.format("%s='none'", attr)
    end
    local rgb = string.sub(color, 1, 7)
    local a = 1.0
    if #color >= 9 then
        local byte = tonumber(string.sub(color, 8, 9), 16)
        if byte then
            a = byte / 255.0
        end
    end
    if extra_alpha ~= nil then
        a = a * extra_alpha
    end
    if a >= 0.995 then
        return string.format("%s='%s'", attr, rgb)
    end
    return string.format("%s='%s' %s-opacity='%.2f'", attr, rgb, attr, math.max(0, math.min(1, a)))
end

-- Emblema Oficial da Zenith-Shell: "Zênite de Sextante Orgânico" (S2)
function Icons.emblem_svg(size: number?, fg: string?, accent: string?, bg_cut: string?): string
    local sz = math.max(10, math.floor((size or 15) + 0.5))
    local c_fg = fg or Theme.text
    local c_acc = accent or Theme.primary
    local c_cut = bg_cut or Theme.surface
    local key = string.format("emblem|%d|%s|%s|%s", sz, c_fg, c_acc, c_cut)
    local hit = svg_cache[key]
    if hit then
        return hit
    end

    local s_fg = Icons.svg_paint(c_fg, "stroke", 1.0)
    local s_acc = Icons.svg_paint(c_acc, "stroke", 1.0)
    local f_fg = Icons.svg_paint(c_fg, "fill", 1.0)
    local f_acc = Icons.svg_paint(c_acc, "fill", 1.0)
    local f_cut = Icons.svg_paint(c_cut, "fill", 1.0)

    local body = string.format(
        "<path d='M10.4 6.8L4.9 15.4M12 7.0V16.0M13.6 6.8L19.1 15.4' fill='none' %s stroke-width='1.95' stroke-linecap='round' />"
            .. "<path d='M7.8 11.0Q12 13.0 16.2 11.0' fill='none' %s stroke-width='1.85' stroke-linecap='round' />"
            .. "<path d='M3.4 15.6A11.5 11.5 0 0 0 20.6 15.6' fill='none' %s stroke-width='1.9' stroke-linecap='round' />"
            .. "<path d='M4.1 14.4A11.2 11.2 0 0 0 19.9 14.4' fill='none' %s stroke-width='2.05' stroke-linecap='round' />"
            .. "<circle cx='12' cy='18.5' r='3.0' %s />"
            .. "<circle cx='12' cy='18.5' r='1.85' %s />"
            .. "<circle cx='12' cy='3.7' r='2.35' %s />",
        s_fg, s_acc, s_acc, s_fg, f_cut, f_fg, f_acc
    )
    local svg = string.format(
        "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 24 24'>%s</svg>",
        sz, sz, body
    )
    return cache_put(key, svg)
end

function Icons.emblem(size: number?, fg: string?, accent: string?, bg_cut: string?, id: string?)
    local sz = math.max(10, math.floor((size or 15) + 0.5))
    return Zenith.Image({
        id = id,
        width = sz,
        height = sz,
        src = Icons.emblem_svg(sz, fg, accent, bg_cut),
    })
end

type IconBuilder = (stroke_attrs: string, fill_attr: string) -> string

-- Catálogo vetorial Rounded 2.0px (viewBox 0 0 24 24, stroke-width=2.0, round/round)
local GLYPHS: { [string]: IconBuilder } = {
    home = function(c)
        return string.format("<path d='M3.5 10.8L12 3.8l8.5 7M5.8 9.2V19a1.8 1.8 0 0 0 1.8 1.8h8.8a1.8 1.8 0 0 0 1.8-1.8V9.2' %s /><path d='M9.8 20.8v-5.6h4.4v5.6' %s />", c, c)
    end,
    search = function(c)
        return string.format("<circle cx='11' cy='11' r='7' %s /><path d='M20.2 20.2l-4.2-4.2' %s />", c, c)
    end,
    grid = function(c)
        return string.format(
            "<rect x='3.2' y='3.2' width='7' height='7' rx='2' %s /><rect x='13.8' y='3.2' width='7' height='7' rx='2' %s /><rect x='3.2' y='13.8' width='7' height='7' rx='2' %s /><rect x='13.8' y='13.8' width='7' height='7' rx='2' %s />",
            c, c, c, c
        )
    end,
    sliders = function(c)
        return string.format(
            "<path d='M4 7h10M18 7h2M4 12h4M12 12h8M4 17h12M20 17h0' %s /><circle cx='16' cy='7' r='2' %s /><circle cx='10' cy='12' r='2' %s /><circle cx='18' cy='17' r='2' %s />",
            c, c, c, c
        )
    end,
    settings = function(c)
        return string.format(
            "<circle cx='12' cy='12' r='3.2' %s /><path d='M12 2.8v2.2M12 19v2.2M4.8 4.8l1.6 1.6M17.6 17.6l1.6 1.6M2.8 12H5M19 12h2.2M4.8 19.2l1.6-1.6M17.6 6.4l1.6-1.6' %s /><circle cx='12' cy='12' r='6.8' %s />",
            c, c, c
        )
    end,
    panel_top = function(c)
        return string.format("<rect x='3' y='4' width='18' height='16' rx='3.2' %s /><path d='M3 9.5h18' %s />", c, c)
    end,
    dock = function(c)
        return string.format("<rect x='3' y='4' width='18' height='16' rx='3.2' %s /><path d='M7 16.5h10' %s />", c, c)
    end,
    layers = function(c)
        return string.format("<path d='M12 3.5L3.5 8.2 12 13l8.5-4.8L12 3.5zM3.5 12.6L12 17.4l8.5-4.8M3.5 16.4L12 21l8.5-4.6' %s />", c)
    end,
    window = function(c, f)
        return string.format("<rect x='3' y='4.2' width='18' height='15.6' rx='3' %s /><path d='M3 9h18' %s /><circle cx='6.4' cy='6.6' r='0.9' %s /><circle cx='9.4' cy='6.6' r='0.9' %s />", c, c, f, f)
    end,
    monitor = function(c)
        return string.format("<rect x='3' y='4' width='18' height='12.5' rx='2.8' %s /><path d='M8.5 20h7M12 16.5V20' %s />", c, c)
    end,
    palette = function(c, f)
        return string.format("<path d='M12 3.2a8.8 8.8 0 1 0 0 17.6h1.4a2.2 2.2 0 0 0 1.6-3.7 1.8 1.8 0 0 1 1.3-3.1h1.5a3.2 3.2 0 0 0 3.2-3.2A8.2 8.2 0 0 0 12 3.2z' %s /><circle cx='7.8' cy='10.2' r='1.1' %s /><circle cx='10.8' cy='7.4' r='1.1' %s /><circle cx='14.8' cy='8.4' r='1.1' %s />", c, f, f, f)
    end,
    image = function(c, f)
        return string.format("<rect x='3.2' y='4' width='17.6' height='16' rx='3' %s /><path d='M3.8 16.5l4.8-4.8 4.2 4.2 2.8-2.8 4.6 4.6' %s /><circle cx='8.6' cy='8.8' r='1.4' %s />", c, c, f)
    end,
    sparkles = function(c)
        return string.format("<path d='M11 3.5l1.6 4.9 4.9 1.6-4.9 1.6-1.6 4.9-1.6-4.9-4.9-1.6 4.9-1.6L11 3.5zM18.2 15.2l.8 2.2 2.2.8-2.2.8-.8 2.2-.8-2.2-2.2-.8 2.2-.8.8-2.2z' %s />", c)
    end,
    close = function(c)
        return string.format("<path d='M6 6l12 12M18 6L6 18' %s />", c)
    end,
    check = function(c)
        return string.format("<path d='M5 12.5l4.5 4.5L19 7.5' %s />", c)
    end,
    plus = function(c)
        return string.format("<path d='M12 5v14M5 12h14' %s />", c)
    end,
    minus = function(c)
        return string.format("<path d='M5 12h14' %s />", c)
    end,
    chevron_right = function(c)
        return string.format("<path d='M9 6l6 6-6 6' %s />", c)
    end,
    chevron_left = function(c)
        return string.format("<path d='M15 6l-6 6 6 6' %s />", c)
    end,
    chevron_down = function(c)
        return string.format("<path d='M6 9l6 6 6-6' %s />", c)
    end,
    chevron_up = function(c)
        return string.format("<path d='M6 15l6-6 6 6' %s />", c)
    end,
    arrow_up = function(c)
        return string.format("<path d='M12 19V5M6.5 10.5L12 5l5.5 5.5' %s />", c)
    end,
    arrow_down = function(c)
        return string.format("<path d='M12 5v14M6.5 13.5L12 19l5.5-5.5' %s />", c)
    end,
    refresh = function(c)
        return string.format("<path d='M20 12a8 8 0 1 1-2.3-5.6L20 8.5' %s /><path d='M20 3.8v4.7h-4.7' %s />", c, c)
    end,
    undo = function(c)
        return string.format("<path d='M9 7H4.5v4.5M5 11.5a7.2 7.2 0 1 1 2.2 6.4' %s />", c)
    end,
    redo = function(c)
        return string.format("<path d='M15 7h4.5v4.5M19 11.5a7.2 7.2 0 1 0-2.2 6.4' %s />", c)
    end,
    save = function(c)
        return string.format("<path d='M5 4h11l4 4v11a1.8 1.8 0 0 1-1.8 1.8H5.8A1.8 1.8 0 0 1 4 19V5.8A1.8 1.8 0 0 1 5.8 4z' %s /><path d='M8 4v5h7V4M8 20.8v-6.5h8v6.5' %s />", c, c)
    end,
    trash = function(c)
        return string.format("<path d='M4.5 7h15M9.5 4h5M7 7l.8 12.2a1.8 1.8 0 0 0 1.8 1.6h4.8a1.8 1.8 0 0 0 1.8-1.6L17 7M10.2 11v5.5M13.8 11v5.5' %s />", c)
    end,
    copy = function(c)
        return string.format("<rect x='8.5' y='8.5' width='11.5' height='11.5' rx='2.5' %s /><path d='M15.5 8.5V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v7.5a2 2 0 0 0 2 2h2.5' %s />", c, c)
    end,
    edit = function(c)
        return string.format("<path d='M4.5 19.5l3.8-.9 10.4-10.4a2.1 2.1 0 0 0-3-3L5.3 15.6l-.8 3.9z' %s />", c)
    end,
    pin = function(c)
        return string.format("<path d='M14.5 4.5l5 5-2 2-1.5-.5-3.5 3.5.5 2-1.8 1.8-3.2-3.2L4.5 19.5l4.4-3.5-3.2-3.2 1.8-1.8 2 .5 3.5-3.5-.5-1.5 2-2z' %s />", c)
    end,
    folder = function(c)
        return string.format("<path d='M3.2 7.2a2.2 2.2 0 0 1 2.2-2.2h4l2 2.2h7.2a2.2 2.2 0 0 1 2.2 2.2v7.4a2.2 2.2 0 0 1-2.2 2.2H5.4a2.2 2.2 0 0 1-2.2-2.2V7.2z' %s />", c)
    end,
    file = function(c)
        return string.format("<path d='M6 3.5h7.5L18.5 8.5V19a1.8 1.8 0 0 1-1.8 1.8H6.8A1.8 1.8 0 0 1 5 19V5.3A1.8 1.8 0 0 1 6.8 3.5z' %s /><path d='M13.5 3.5v5h5' %s />", c, c)
    end,
    terminal = function(c)
        return string.format("<rect x='3' y='4.5' width='18' height='15' rx='3' %s /><path d='M7.2 9.5l3 2.5-3 2.5M12.5 14.5h4.2' %s />", c, c)
    end,
    globe = function(c)
        return string.format("<circle cx='12' cy='12' r='8.8' %s /><path d='M3.5 12h17M12 3.2a12 12 0 0 1 0 17.6M12 3.2a12 12 0 0 0 0 17.6' %s />", c, c)
    end,
    external = function(c)
        return string.format("<path d='M14 4.5h5.5V10M19.2 4.8L11 13M18.5 14v3.5a2 2 0 0 1-2 2H6.5a2 2 0 0 1-2-2V7.5a2 2 0 0 1 2-2H10' %s />", c)
    end,
    wifi = function(c, f)
        return string.format(
            "<path d='M2.8 9c5.1-4.4 13.3-4.4 18.4 0' %s /><path d='M6.2 12.7c3.3-2.8 8.3-2.8 11.6 0' %s /><path d='M9.6 16.3c1.4-1.1 3.4-1.1 4.8 0' %s /><circle cx='12' cy='19.6' r='1.45' %s />",
            c, c, c, f
        )
    end,
    wifi_low = function(c, f)
        return string.format("<path d='M9.2 15.8c1.6-1.3 4.0-1.3 5.6 0' %s /><circle cx='12' cy='19.5' r='1.5' %s />", c, f)
    end,
    wifi_off = function(c, f)
        return string.format(
            "<path d='M3 3l18 18' %s /><path d='M9.2 7.2c4.1-1.3 8.8-.4 12 2.3' %s /><path d='M2.8 9.5c1.1-.9 2.3-1.6 3.6-2.1' %s /><path d='M6.5 13c1.3-1.1 2.9-1.7 4.6-1.9' %s /><circle cx='12' cy='19.5' r='1.45' %s />",
            c, c, c, c, f
        )
    end,
    ethernet = function(c)
        return string.format("<rect x='3.2' y='4.2' width='17.6' height='12.4' rx='2.8' %s /><path d='M8 20h8M12 16.6V20M8 8.4v2.4M12 8.4v2.4M16 8.4v2.4' %s />", c, c)
    end,
    bluetooth = function(c)
        return string.format("<path d='M6.5 7.5l11 9-5.5 4.5V3l5.5 4.5-11 9' %s />", c)
    end,
    bluetooth_off = function(c)
        return string.format("<path d='M3.5 3.5l17 17M12 3l5.5 4.5-3.2 2.6M12 3v5.5M12 15.5V21l3.6-2.9M6.5 16.5l5.5-4.5' %s />", c)
    end,
    phone = function(c, f)
        return string.format("<rect x='6.2' y='2.8' width='11.6' height='18.4' rx='2.8' %s /><circle cx='12' cy='17.8' r='1.1' %s />", c, f)
    end,
    usb = function(c, f)
        return string.format(
            "<path d='M12 4v15M12 4l-2.5 2.8M12 4l2.5 2.8M12 15.5l-5-3.5V9.5M12 13.5l5-3V8.8' %s /><circle cx='12' cy='19.5' r='1.6' %s /><circle cx='7' cy='8.8' r='1.3' %s /><rect x='15.7' y='7.4' width='2.6' height='2.6' rx='0.6' %s />",
            c, f, f, f
        )
    end,
    volume = function(c)
        return string.format(
            "<path d='M3.8 9.6h3.8l5.2-4.1v13l-5.2-4.1H3.8a1.2 1.2 0 0 1-1.2-1.2v-2.4a1.2 1.2 0 0 1 1.2-1.2z' %s /><path d='M16.5 9a4.2 4.2 0 0 1 0 6' %s /><path d='M19.3 6.3a7.8 7.8 0 0 1 0 11.4' %s />",
            c, c, c
        )
    end,
    volume_low = function(c)
        return string.format(
            "<path d='M3.8 9.6h3.8l5.2-4.1v13l-5.2-4.1H3.8a1.2 1.2 0 0 1-1.2-1.2v-2.4a1.2 1.2 0 0 1 1.2-1.2z' %s /><path d='M16.8 9.2a4.0 4.0 0 0 1 0 5.6' %s />",
            c, c
        )
    end,
    volume_mute = function(c)
        return string.format(
            "<path d='M3.8 9.6h3.8l5.2-4.1v13l-5.2-4.1H3.8a1.2 1.2 0 0 1-1.2-1.2v-2.4a1.2 1.2 0 0 1 1.2-1.2z' %s /><path d='M16.5 9.5l4.8 5M21.3 9.5l-4.8 5' %s />",
            c, c
        )
    end,
    headphones = function(c)
        return string.format("<path d='M4 14v-2a8 8 0 0 1 16 0v2' %s /><rect x='3.2' y='13.5' width='3.8' height='6.2' rx='1.8' %s /><rect x='17' y='13.5' width='3.8' height='6.2' rx='1.8' %s />", c, c, c)
    end,
    music = function(c)
        return string.format("<path d='M9 17.5V6.2l10.5-2.2v11.3' %s /><circle cx='6.8' cy='17.5' r='2.3' %s /><circle cx='17.2' cy='15.3' r='2.3' %s />", c, c, c)
    end,
    media_play = function(c)
        return string.format("<path d='M7 5.2l11.5 6.8L7 18.8V5.2z' %s />", c)
    end,
    media_pause = function(c)
        return string.format("<path d='M8.2 5.5v13M15.8 5.5v13' %s />", c)
    end,
    media_prev = function(c)
        return string.format("<path d='M6 5.5v13M18.2 6L9.5 12l8.7 6V6z' %s />", c)
    end,
    media_next = function(c)
        return string.format("<path d='M18 5.5v13M5.8 6l8.7 6-8.7 6V6z' %s />", c)
    end,
    media_stop = function(c)
        return string.format("<rect x='6' y='6' width='12' height='12' rx='2.4' %s />", c)
    end,
    battery = function(c, f)
        return string.format("<rect x='2.5' y='6.5' width='17' height='11' rx='3.2' %s /><rect x='5.3' y='9.2' width='11.2' height='5.6' rx='1.5' %s /><path d='M21.5 10v4' %s />", c, f, c)
    end,
    battery_mid = function(c, f)
        return string.format("<rect x='2.5' y='6.5' width='17' height='11' rx='3.2' %s /><rect x='5.3' y='9.2' width='6.8' height='5.6' rx='1.5' %s /><path d='M21.5 10v4' %s />", c, f, c)
    end,
    battery_low = function(c, f)
        return string.format("<rect x='2.5' y='6.5' width='17' height='11' rx='3.2' %s /><rect x='5.3' y='9.2' width='3.2' height='5.6' rx='1.2' %s /><path d='M21.5 10v4' %s />", c, f, c)
    end,
    battery_charging = function(c)
        return string.format("<rect x='2.5' y='6.5' width='17' height='11' rx='3.2' %s /><path d='M11.6 8.6L8.8 12.2h3.4l-1.4 3.2' %s /><path d='M21.5 10v4' %s />", c, c, c)
    end,
    power = function(c)
        return string.format("<path d='M12 3.2v8.2' %s /><path d='M7.2 6.8a7.4 7.4 0 1 0 9.6 0' %s />", c, c)
    end,
    lock = function(c)
        return string.format("<rect x='4.8' y='10.5' width='14.4' height='10.2' rx='3' %s /><path d='M8.2 10.5V7.6a3.8 3.8 0 0 1 7.6 0v2.9' %s />", c, c)
    end,
    suspend = function(c)
        return string.format("<path d='M19.2 14.8A7.6 7.6 0 1 1 9.2 4.8a6.2 6.2 0 0 0 10 10z' %s />", c)
    end,
    reboot = function(c)
        return string.format("<path d='M20 12a8 8 0 1 1-2.3-5.6L20 8.5' %s /><path d='M20 3.8v4.7h-4.7' %s />", c, c)
    end,
    logout = function(c)
        return string.format("<path d='M10 4.5H6.5a2.5 2.5 0 0 0-2.5 2.5v10a2.5 2.5 0 0 0 2.5 2.5H10M15 8l4.5 4-4.5 4M9.5 12h9.5' %s />", c)
    end,
    zap = function(c)
        return string.format("<path d='M13.2 2.8L5.2 13.2h6.2L10.8 21.2l8-10.4h-6.2l.6-8z' %s />", c)
    end,
    leaf = function(c)
        return string.format("<path d='M5 19C5 10.5 10.5 5 19.5 4.5 19 13.5 13.5 19 5 19zM5 19l6.5-6.5' %s />", c)
    end,
    cpu = function(c)
        return string.format("<rect x='5.2' y='5.2' width='13.6' height='13.6' rx='3.2' %s /><rect x='9.4' y='9.4' width='5.2' height='5.2' rx='1.4' %s /><path d='M9 2.6v2.4M15 2.6v2.4M9 19v2.4M15 19v2.4M2.6 9H5M2.6 15H5M19 9h2.4M19 15h2.4' %s />", c, c, c)
    end,
    memory = function(c)
        return string.format("<rect x='3' y='7' width='18' height='10' rx='2.5' %s /><path d='M7.5 10.5v3M12 10.5v3M16.5 10.5v3M6.5 17v2.4M12 17v2.4M17.5 17v2.4' %s />", c, c)
    end,
    disk = function(c, f)
        return string.format("<rect x='3.5' y='4.2' width='17' height='15.6' rx='3.2' %s /><path d='M3.5 14.5h17' %s /><circle cx='16.5' cy='17.2' r='1.1' %s />", c, c, f)
    end,
    activity = function(c)
        return string.format("<path d='M3 12h4l2.5-6.5 4.5 13 2.5-6.5H21' %s />", c)
    end,
    sun = function(c)
        return string.format("<circle cx='12' cy='12' r='4.2' %s /><path d='M12 2.5v2.2M12 19.3v2.2M4.9 4.9l1.6 1.6M17.5 17.5l1.6 1.6M2.5 12h2.2M19.3 12h2.2M4.9 19.1l1.6-1.6M17.5 6.5l1.6-1.6' %s />", c, c)
    end,
    moon = function(c)
        return string.format("<path d='M19.2 14.8A7.6 7.6 0 1 1 9.2 4.8a6.2 6.2 0 0 0 10 10z' %s />", c)
    end,
    gamepad = function(c, f)
        return string.format("<path d='M6.5 8h11a3.8 3.8 0 0 1 3.7 4.6l-.8 3.6a2.4 2.4 0 0 1-4.1 1.1L14.5 15.5h-5L7.7 17.3a2.4 2.4 0 0 1-4.1-1.1l-.8-3.6A3.8 3.8 0 0 1 6.5 8z' %s /><path d='M7.2 11.8h3M8.7 10.3v3' %s /><circle cx='16.2' cy='11' r='0.9' %s /><circle cx='17.6' cy='12.8' r='0.9' %s />", c, c, f, f)
    end,
    keyboard = function(c)
        return string.format("<rect x='2.8' y='6' width='18.4' height='12' rx='3' %s /><path d='M6.5 10h.5M10 10h.5M13.5 10h.5M17 10h.5M8 14h8' %s />", c, c)
    end,
    clock = function(c)
        return string.format("<circle cx='12' cy='12' r='9' %s /><path d='M12 7.2V12l3.4 2.2' %s />", c, c)
    end,
    calendar = function(c)
        return string.format("<rect x='3.5' y='5' width='17' height='15.5' rx='3' %s /><path d='M3.5 10h17M8 3v3.5M16 3v3.5' %s />", c, c)
    end,
    bell = function(c)
        return string.format("<path d='M6 10a6 6 0 1 1 12 0c0 4.5 2 6.2 2 6.2H4s2-1.7 2-6.2z' %s /><path d='M9.8 19.5a2.3 2.3 0 0 0 4.4 0' %s />", c, c)
    end,
    bell_off = function(c)
        return string.format("<path d='M3.5 3.5l17 17M8.8 5.1A6 6 0 0 1 18 10c0 2.5.6 4.1 1.2 5M6 10c0 4.5-2 6.2-2 6.2h10.5M9.8 19.5a2.3 2.3 0 0 0 4.4 0' %s />", c)
    end,
    shield = function(c)
        return string.format("<path d='M12 2.8L4.5 6v5.6c0 4.8 3.2 8.2 7.5 9.6 4.3-1.4 7.5-4.8 7.5-9.6V6L12 2.8z' %s /><path d='M9 12.2l2 2 4.2-4.2' %s />", c, c)
    end,
    shield_alert = function(c, f)
        return string.format("<path d='M12 2.8L4.5 6v5.6c0 4.8 3.2 8.2 7.5 9.6 4.3-1.4 7.5-4.8 7.5-9.6V6L12 2.8z' %s /><path d='M12 8.5v4.2' %s /><circle cx='12' cy='15.8' r='1.1' %s />", c, c, f)
    end,
    clipboard = function(c)
        return string.format("<rect x='5' y='4.8' width='14' height='16.4' rx='2.8' %s /><rect x='8.5' y='2.8' width='7' height='3.6' rx='1.4' %s /><path d='M8.5 11.2h7M8.5 15h5' %s />", c, c, c)
    end,
    video = function(c)
        return string.format("<rect x='3' y='6.5' width='12.5' height='11' rx='2.6' %s /><path d='M15.5 10.5l5.3-3v9l-5.3-3' %s />", c, c)
    end,
    coffee = function(c)
        return string.format("<path d='M4.5 9h11.5v5.5a4.5 4.5 0 0 1-4.5 4.5H9a4.5 4.5 0 0 1-4.5-4.5V9z' %s /><path d='M16 10.5h2a2.5 2.5 0 0 1 0 5h-2M8 5.8V4M12 5.8V4' %s />", c, c)
    end,
    wrench = function(c)
        return string.format("<path d='M14.7 6.3a4.6 4.6 0 0 0 5.6 5.6l-9.2 9.2a2.4 2.4 0 1 1-3.4-3.4l9.2-9.2a4.6 4.6 0 0 0-2.2-2.2z' %s />", c)
    end,
    warning = function(c, f)
        return string.format("<path d='M10.4 4.2L3.2 17a1.8 1.8 0 0 0 1.6 2.7h14.4a1.8 1.8 0 0 0 1.6-2.7L13.6 4.2a1.8 1.8 0 0 0-3.2 0z' %s /><path d='M12 9.5v4' %s /><circle cx='12' cy='16.4' r='1.1' %s />", c, c, f)
    end,
    info = function(c, f)
        return string.format("<circle cx='12' cy='12' r='9' %s /><path d='M12 11.2v5' %s /><circle cx='12' cy='8' r='1.1' %s />", c, c, f)
    end,
    eye = function(c)
        return string.format("<path d='M2.8 12s3.5-6.2 9.2-6.2S21.2 12 21.2 12s-3.5 6.2-9.2 6.2S2.8 12 2.8 12z' %s /><circle cx='12' cy='12' r='2.8' %s />", c, c)
    end,
    mic = function(c)
        return string.format("<rect x='8.8' y='3.2' width='6.4' height='10.4' rx='3.2' %s /><path d='M5.5 11.2a6.5 6.5 0 0 0 13 0M12 17.7v3.2M8.8 20.9h6.4' %s />", c, c)
    end,
    mic_off = function(c)
        return string.format("<path d='M3.5 3.5l17 17M9 5.5a3.2 3.2 0 0 1 6.2 1v4.2M12 17.7v3.2M8.8 20.9h6.4M5.5 11.2a6.5 6.5 0 0 0 10.6 5' %s />", c)
    end,
    camera = function(c)
        return string.format("<path d='M4 8.2a2.4 2.4 0 0 1 2.4-2.4h2l1.4-2h4.4l1.4 2h2A2.4 2.4 0 0 1 20 8.2v9.2a2.4 2.4 0 0 1-2.4 2.4H6.4A2.4 2.4 0 0 1 4 17.4V8.2z' %s /><circle cx='12' cy='12.8' r='3.2' %s />", c, c)
    end,
    eyedropper = function(c)
        return string.format("<path d='M18.8 5.2a2.4 2.4 0 0 0-3.4 0l-2.1 2.1-1.3-1.3-1.4 1.4 1.3 1.3-6.6 6.6-.8 3.2 3.2-.8 6.6-6.6 1.3 1.3 1.4-1.4-1.3-1.3 2.1-2.1a2.4 2.4 0 0 0 0-3.4z' %s />", c)
    end,
    timer = function(c)
        return string.format("<circle cx='12' cy='13.2' r='7.4' %s /><path d='M12 9.4v3.8l2.5 1.8M9.5 3h5M12 3v2.8' %s />", c, c)
    end,
    bot = function(c, f)
        return string.format("<rect x='4' y='7.5' width='16' height='12' rx='3.2' %s /><path d='M12 4v3.5M9.5 15.5h5' %s /><circle cx='9' cy='12.2' r='1.1' %s /><circle cx='15' cy='12.2' r='1.1' %s />", c, c, f, f)
    end,
    translate = function(c)
        return string.format("<path d='M4 6h9M8.5 4v2M6 6c0 4 2 7 6 9M11 6c-1 3.5-3.5 6.8-7 9M13.5 19.5l3.2-9 3.3 9M14.6 16.5h4.3' %s />", c)
    end,
    weather_sun = function(c)
        return string.format("<circle cx='12' cy='12' r='4.2' %s /><path d='M12 2.5v2.2M12 19.3v2.2M4.9 4.9l1.6 1.6M17.5 17.5l1.6 1.6M2.5 12h2.2M19.3 12h2.2M4.9 19.1l1.6-1.6M17.5 6.5l1.6-1.6' %s />", c, c)
    end,
    weather_moon = function(c)
        return string.format("<path d='M19.2 14.8A7.6 7.6 0 1 1 9.2 4.8a6.2 6.2 0 0 0 10 10z' %s />", c)
    end,
    weather_cloud = function(c)
        return string.format("<path d='M7 18.2h10.2a4.2 4.2 0 0 0 .8-8.3A5.8 5.8 0 0 0 6.8 8.4 4.6 4.6 0 0 0 7 18.2z' %s />", c)
    end,
    weather_partly = function(c)
        return string.format("<path d='M8 19h9.5a3.8 3.8 0 0 0 .7-7.5 5.2 5.2 0 0 0-10-1.2A4.2 4.2 0 0 0 8 19z' %s /><path d='M14.5 6.2a3.2 3.2 0 0 1 4.8 2.8M16.5 3.2v1.4M20.5 6.2l-1 1' %s />", c, c)
    end,
    weather_rain = function(c)
        return string.format("<path d='M7 14.8h10a3.8 3.8 0 0 0 .7-7.5 5.2 5.2 0 0 0-10-1.2 4.2 4.2 0 0 0-.7 8.7z' %s /><path d='M8.5 18l-1 2.4M12.5 18l-1 2.4M16.5 18l-1 2.4' %s />", c, c)
    end,
    weather_storm = function(c)
        return string.format("<path d='M7 14.2h10a3.8 3.8 0 0 0 .7-7.5 5.2 5.2 0 0 0-10-1.2 4.2 4.2 0 0 0-.7 8.7z' %s /><path d='M12.8 14.2l-2.4 3.6h2.8l-1.6 3.2' %s />", c, c)
    end,
    weather_snow = function(c, f)
        return string.format("<path d='M7 14.8h10a3.8 3.8 0 0 0 .7-7.5 5.2 5.2 0 0 0-10-1.2 4.2 4.2 0 0 0-.7 8.7z' %s /><circle cx='8.5' cy='18.8' r='1.1' %s /><circle cx='12.5' cy='19.5' r='1.1' %s /><circle cx='16.5' cy='18.8' r='1.1' %s />", c, f, f, f)
    end,
    weather_fog = function(c)
        return string.format("<path d='M4 9h16M5.5 13h13M4 17h16' %s />", c)
    end,
    qr = function(c, f)
        return string.format(
            "<rect x='3.5' y='3.5' width='6.5' height='6.5' rx='1.5' %s /><rect x='14' y='3.5' width='6.5' height='6.5' rx='1.5' %s /><rect x='3.5' y='14' width='6.5' height='6.5' rx='1.5' %s /><rect x='14' y='14' width='3' height='3' rx='0.6' %s /><path d='M20.5 14v3M17 20.5h3.5M14 20.5h0' %s />",
            c, c, c, f, c
        )
    end,
    pin_off = function(c)
        return string.format("<path d='M3.5 3.5l17 17M14.5 4.5l5 5-2 2-1.5-.5-1.2 1.2M10.5 10.5L8.2 12.8l3.2 3.2 2.3-2.3M8.9 16L4.5 19.5' %s />", c)
    end,
    trash_empty = function(c)
        return string.format("<path d='M4.5 7h15M9.5 4h5M7 7l.8 12.2a1.8 1.8 0 0 0 1.8 1.6h4.8a1.8 1.8 0 0 0 1.8-1.6L17 7' %s />", c)
    end,
    filter = function(c)
        return string.format("<path d='M4 5.5h16l-6.2 7.2v5.8l-3.6-1.8v-4L4 5.5z' %s />", c)
    end,
    filter_off = function(c)
        return string.format("<path d='M3.5 3.5l17 17M8.2 5.5H20l-4.8 5.6M13.8 15.8v2.7l-3.6-1.8v-4L4 5.5h1.5' %s />", c)
    end,
    skip_back = function(c)
        return string.format("<path d='M6 5.5v13M18.2 6L9.5 12l8.7 6V6z' %s />", c)
    end,
    skip_forward = function(c)
        return string.format("<path d='M18 5.5v13M5.8 6l8.7 6-8.7 6V6z' %s />", c)
    end,
    rewind = function(c)
        return string.format("<path d='M11.5 6.5L4.5 12l7 5.5v-11zM19.5 6.5L12.5 12l7 5.5v-11z' %s />", c)
    end,
    fast_forward = function(c)
        return string.format("<path d='M4.5 6.5L11.5 12l-7 5.5v-11zM12.5 6.5L19.5 12l-7 5.5v-11z' %s />", c)
    end,
    shuffle = function(c)
        return string.format("<path d='M3.5 7h3.2c1.4 0 2.6.6 3.5 1.7l4.6 6.6c.9 1.1 2.1 1.7 3.5 1.7h2.2M20.5 7h-2.2c-1.4 0-2.6.6-3.5 1.7l-1.2 1.7M3.5 17h3.2c1.4 0 2.6-.6 3.5-1.7l1.2-1.7M18 4.5l2.5 2.5L18 9.5M18 14.5l2.5 2.5L18 19.5' %s />", c)
    end,
    ["repeat"] = function(c)
        return string.format("<path d='M17 3.8l2.8 2.8L17 9.4M4.2 11V9.6a3 3 0 0 1 3-3h12.6M7 20.2l-2.8-2.8L7 14.6M19.8 13v1.4a3 3 0 0 1-3 3H4.2' %s />", c)
    end,
    link = function(c)
        return string.format("<path d='M10 13.5a4.2 4.2 0 0 0 6 .3l2.6-2.6a4.2 4.2 0 0 0-6-6l-1.4 1.4M14 10.5a4.2 4.2 0 0 0-6-.3L5.4 12.8a4.2 4.2 0 0 0 6 6l1.4-1.4' %s />", c)
    end,
    code = function(c)
        return string.format("<path d='M8.5 7.5L3.8 12l4.7 4.5M15.5 7.5L20.2 12l-4.7 4.5M13.5 5.2l-3 13.6' %s />", c)
    end,
    eye_off = function(c)
        return string.format("<path d='M3.5 3.5l17 17M10.2 6.2A9.8 9.8 0 0 1 12 6c5.7 0 9.2 6 9.2 6a16 16 0 0 1-3.1 3.7M6.3 6.3C4.1 8.1 2.8 12 2.8 12s3.5 6 9.2 6c1.5 0 2.9-.3 4.1-.9M9.9 9.9a3 3 0 0 0 4.2 4.2' %s />", c)
    end,
    heart = function(c)
        return string.format("<path d='M12 19.8l-7.2-7a4.6 4.6 0 0 1 6.5-6.5L12 7l.7-.7a4.6 4.6 0 0 1 6.5 6.5L12 19.8z' %s />", c)
    end,
    bolt = function(c)
        return string.format("<path d='M13.2 2.8L5.2 13.2h6.2L10.8 21.2l8-10.4h-6.2l.6-8z' %s />", c)
    end,
    mouse = function(c)
        return string.format("<rect x='6.5' y='3' width='11' height='18' rx='5.5' %s /><path d='M12 7v3.8' %s />", c, c)
    end,
    maximize = function(c)
        return string.format("<path d='M4 9V5.5A1.5 1.5 0 0 1 5.5 4H9M15 4h3.5A1.5 1.5 0 0 1 20 5.5V9M20 15v3.5a1.5 1.5 0 0 1-1.5 1.5H15M9 20H5.5A1.5 1.5 0 0 1 4 18.5V15' %s />", c)
    end,
    minimize = function(c)
        return string.format("<path d='M9 4v3.5A1.5 1.5 0 0 1 7.5 9H4M20 9h-3.5A1.5 1.5 0 0 1 15 7.5V4M15 20v-3.5a1.5 1.5 0 0 1 1.5-1.5H20M4 15h3.5A1.5 1.5 0 0 1 9 16.5V20' %s />", c)
    end,
    mail = function(c)
        return string.format("<rect x='3' y='5.2' width='18' height='13.6' rx='2.6' %s /><path d='M3.8 7l8.2 5.8L20.2 7' %s />", c, c)
    end,
    message = function(c)
        return string.format("<path d='M4 6.5A2.5 2.5 0 0 1 6.5 4h11A2.5 2.5 0 0 1 20 6.5v7.5a2.5 2.5 0 0 1-2.5 2.5H9.5L4 20.5v-14z' %s />", c)
    end,
    folder_down = function(c)
        return string.format("<path d='M3.2 7.2a2.2 2.2 0 0 1 2.2-2.2h4l2 2.2h7.2a2.2 2.2 0 0 1 2.2 2.2v7.4a2.2 2.2 0 0 1-2.2 2.2H5.4a2.2 2.2 0 0 1-2.2-2.2V7.2z' %s /><path d='M12 10.5v5M9.8 13.5l2.2 2.2 2.2-2.2' %s />", c, c)
    end,
    folder_open = function(c)
        return string.format("<path d='M3.5 17.8V6.8a2 2 0 0 1 2-2h3.8l2 2.2h6.7a2 2 0 0 1 2 2v1.2M3.5 17.8L6.2 11h14.6l-2.6 6.8a2 2 0 0 1-1.9 1.4H5.4a2 2 0 0 1-1.9-1.4z' %s />", c)
    end,
    pencil = function(c)
        return string.format("<path d='M4.5 19.5l3.8-.9 10.4-10.4a2.1 2.1 0 0 0-3-3L5.3 15.6l-.8 3.9zM13.8 6.8l3.4 3.4' %s />", c)
    end,
    eraser = function(c)
        return string.format("<path d='M15.8 4.8l3.4 3.4a2 2 0 0 1 0 2.8l-8 8H6.5L4.8 17.3a2 2 0 0 1 0-2.8l8.2-9.7a2 2 0 0 1 2.8 0zM10 19h9.5' %s />", c)
    end,
    highlighter = function(c)
        return string.format("<path d='M9.5 15.5l-3.5 3.5H4l.8-2.8 3.2-3.2M14.8 4.5l4.7 4.7-7.8 7.8-4.7-4.7 7.8-7.8z' %s />", c)
    end,
    eject = function(c)
        return string.format("<path d='M5 14l7-8.5 7 8.5H5zM5.5 18.5h13' %s />", c)
    end,
    check_square = function(c)
        return string.format("<rect x='3.8' y='3.8' width='16.4' height='16.4' rx='3.2' %s /><path d='M8.2 12.4l2.7 2.8 5.2-5.6' %s />", c, c)
    end,
    square = function(c)
        return string.format("<rect x='3.8' y='3.8' width='16.4' height='16.4' rx='3.2' %s />", c)
    end,
    alert_circle = function(c, f)
        return string.format("<circle cx='12' cy='12' r='9' %s /><path d='M12 7.8v4.8' %s /><circle cx='12' cy='16' r='1.1' %s />", c, c, f)
    end,
    stopwatch = function(c)
        return string.format("<circle cx='12' cy='13.2' r='7.4' %s /><path d='M12 9.4v3.8l2.5 1.8M9.5 3h5M12 3v2.8M18.2 6.8l1.6-1.6' %s />", c, c)
    end,
    smartphone = function(c, f)
        return string.format("<rect x='6.2' y='2.8' width='11.6' height='18.4' rx='2.8' %s /><circle cx='12' cy='17.8' r='1.1' %s />", c, f)
    end,
    laptop = function(c)
        return string.format("<rect x='4' y='5' width='16' height='11' rx='2.2' %s /><path d='M2.5 19h19' %s />", c, c)
    end,
    gpu = function(c)
        return string.format("<rect x='3' y='6.2' width='18' height='11.6' rx='2.6' %s /><circle cx='9' cy='12' r='2.6' %s /><circle cx='15.8' cy='12' r='2.2' %s /><path d='M6 17.8v2.2M10 17.8v2.2' %s />", c, c, c, c)
    end,
    thermometer = function(c, f)
        return string.format("<path d='M14 14.2V5.5a2 2 0 1 0-4 0v8.7a4.2 4.2 0 1 0 4 0z' %s /><circle cx='12' cy='17' r='1.6' %s />", c, f)
    end,
    wind = function(c)
        return string.format("<path d='M3.5 9h10.5a2.4 2.4 0 1 0-2.4-2.4M3.5 13h14a2.4 2.4 0 1 1-2.4 2.4M3.5 17h6.5a2.2 2.2 0 1 1-2.2 2.2' %s />", c)
    end,
    droplet = function(c)
        return string.format("<path d='M12 3.4l5.4 6.8a6.8 6.8 0 1 1-10.8 0L12 3.4z' %s />", c)
    end,
    gauge = function(c)
        return string.format("<path d='M5.2 18.2a8.8 8.8 0 1 1 13.6 0M12 13.5l3.8-4.2' %s />", c)
    end,
    sunrise = function(c)
        return string.format("<path d='M3.5 18h17M7 14.5a5 5 0 0 1 10 0M12 4.5v2.6M5.8 7.5l1.8 1.8M18.2 7.5l-1.8 1.8' %s />", c)
    end,
    map_pin = function(c)
        return string.format("<path d='M12 20.8s6.5-5.6 6.5-10.6a6.5 6.5 0 1 0-13 0c0 5 6.5 10.6 6.5 10.6z' %s /><circle cx='12' cy='10' r='2.3' %s />", c, c)
    end,
    speaker = function(c)
        return string.format("<rect x='5.5' y='3.2' width='13' height='17.6' rx='2.8' %s /><circle cx='12' cy='14' r='3.2' %s /><circle cx='12' cy='7.4' r='0.9' %s />", c, c, c)
    end,
    key = function(c)
        return string.format("<circle cx='8.2' cy='14.8' r='4.2' %s /><path d='M11.3 11.7l8.2-8.2M16.2 6.8l2.6 2.6M13.8 9.2l2.1 2.1' %s />", c, c)
    end,
    star = function(c)
        return string.format("<path d='M12 3.5l2.6 5.3 5.9.8-4.3 4.1 1 5.8-5.2-2.8-5.2 2.8 1-5.8-4.3-4.1 5.9-.8L12 3.5z' %s />", c)
    end,
    list = function(c, f)
        return string.format("<path d='M8.5 7h12M8.5 12h12M8.5 17h12' %s /><circle cx='4.5' cy='7' r='1.1' %s /><circle cx='4.5' cy='12' r='1.1' %s /><circle cx='4.5' cy='17' r='1.1' %s />", c, f, f, f)
    end,
    plug = function(c)
        return string.format("<path d='M9 3.5v4.5M15 3.5v4.5M6.5 8h11v3a5.5 5.5 0 0 1-11 0V8zM12 16.5v4' %s />", c)
    end,
    menu = function(c)
        return string.format("<path d='M4 7h16M4 12h16M4 17h16' %s />", c)
    end,
    upload = function(c)
        return string.format("<path d='M12 15.5V4.5M7.5 9L12 4.5 16.5 9M4.5 15.5v2.2a2 2 0 0 0 2 2h11a2 2 0 0 0 2-2v-2.2' %s />", c)
    end,
}

-- Ponte automática de glifos Nerd Font MDI legados -> nomes semânticos Rounded 2.0px
local GLYPH_BRIDGE: { [string]: string } = {
    ["󰅖"] = "close", ["✕"] = "close", ["×"] = "close",
    ["󰍉"] = "search", ["󰄬"] = "check", ["󰐕"] = "plus", ["󰍴"] = "minus",
    ["󰁔"] = "chevron_left", ["󰁌"] = "chevron_left", ["󰅁"] = "chevron_left", ["󰅂"] = "chevron_right", ["󰅀"] = "chevron_down", ["󰁅"] = "chevron_down", ["󰅃"] = "chevron_up", ["󰁝"] = "chevron_up",
    ["󰑓"] = "refresh", ["󰑐"] = "refresh", ["󰑮"] = "refresh", ["󰦛"] = "refresh", ["󰜉"] = "reboot", ["󰑌"] = "undo", ["󰑎"] = "redo", ["󰆓"] = "save",
    ["󰆴"] = "trash", ["󰩺"] = "trash", ["󰆏"] = "copy", ["󰏫"] = "edit", ["󰐃"] = "pin", ["󰘸"] = "pin",
    ["󰤨"] = "wifi", ["󰤥"] = "wifi", ["󰤢"] = "wifi", ["󰤟"] = "wifi_low", ["󰤯"] = "wifi_low", ["󰤮"] = "wifi_off", ["󰤭"] = "wifi_off", ["󰛳"] = "wifi", ["󰈀"] = "ethernet",
    ["󰂯"] = "bluetooth", ["󰂲"] = "bluetooth_off", ["󰂱"] = "bluetooth",
    ["󰕾"] = "volume", ["󰖀"] = "volume_low", ["󰕿"] = "volume_low", ["󰝟"] = "volume_mute", ["󰋋"] = "headphones", ["󰓃"] = "sliders",
    ["󰝚"] = "music", ["󰎆"] = "music", ["󰐊"] = "media_play", ["󰏤"] = "media_pause", ["󰒮"] = "media_prev", ["󰒭"] = "media_next", ["󰓛"] = "media_stop",
    ["󰁹"] = "battery", ["󰂂"] = "battery", ["󰂁"] = "battery", ["󰂀"] = "battery_mid", ["󰁿"] = "battery_mid", ["󰁾"] = "battery_mid",
    ["󰁽"] = "battery_mid", ["󰁼"] = "battery_low", ["󰁻"] = "battery_low", ["󰁺"] = "battery_low", ["󰂄"] = "battery_charging", ["󱉝"] = "battery_low",
    ["󰐥"] = "power", ["󰌾"] = "lock", ["󰀝"] = "lock", ["󰤄"] = "suspend", ["󰒲"] = "suspend", ["󰍃"] = "logout",
    ["󰓅"] = "zap", ["󰾆"] = "leaf", ["󰾅"] = "sliders",
    ["󰍛"] = "cpu", ["󰘚"] = "memory", ["󰋊"] = "disk", ["󰄪"] = "activity",
    ["󰃠"] = "sun", ["󰖨"] = "sun", ["󰖔"] = "moon", ["󱩌"] = "moon", ["󰃟"] = "sun", ["󰃞"] = "sun",
    ["󰂚"] = "bell", ["󰂜"] = "bell", ["󰂛"] = "bell_off",
    ["󰥔"] = "clock", ["󰅐"] = "clock", ["󱑂"] = "clock", ["󰃭"] = "calendar", ["󰔟"] = "timer",
    ["󰅌"] = "clipboard", ["󰒘"] = "shield", ["󰌌"] = "keyboard",
    ["󰕮"] = "sliders", ["󰒓"] = "settings", ["󰕰"] = "grid", ["󱂬"] = "grid", ["󱗼"] = "grid", ["󰀻"] = "grid", ["󰋜"] = "home", ["󰕳"] = "panel_top", ["󰘵"] = "panel_top", ["󰖲"] = "layers",
    ["󰏘"] = "palette", ["󰸉"] = "image", ["󰋩"] = "image", ["󰂵"] = "layers", ["󰹑"] = "layers", ["󰘳"] = "sparkles", ["󰓎"] = "sparkles", ["󱄅"] = "sextant",
    ["󰍹"] = "monitor", ["󰖯"] = "window", [""] = "window", ["󰞅"] = "gamepad", ["󰊴"] = "gamepad", ["󰊵"] = "gamepad",
    ["󰄀"] = "camera", ["󰄄"] = "camera", ["󰍬"] = "mic", ["󰍭"] = "mic_off", ["󰑋"] = "video", ["󰈊"] = "eyedropper",
    ["󰅶"] = "coffee", ["󰾪"] = "coffee", ["󰙵"] = "wrench", ["󰀦"] = "warning", ["󰋼"] = "info",
    ["󰚞"] = "usb", ["󰌹"] = "usb", ["󰄡"] = "phone", ["󰉋"] = "folder", ["󰉖"] = "folder", ["󰈔"] = "file", ["󰈙"] = "file", ["󰌋"] = "terminal", ["󰞷"] = "terminal", ["󰖟"] = "globe",
    ["󰚩"] = "bot", ["󰗊"] = "translate",
    ["󰖙"] = "weather_sun", ["󰖐"] = "weather_cloud", ["󰖕"] = "weather_partly",
    ["󰖗"] = "weather_rain", ["󰖖"] = "weather_rain", ["󰖓"] = "weather_storm", ["󰖘"] = "weather_snow", ["󰖑"] = "weather_fog",
    -- Wave 2: cobertura completa de glifos PUA em overlays/ e settings/
    ["󰀉"] = "warning", ["󰁆"] = "arrow_down", ["󰁍"] = "arrow_up", ["󰁞"] = "arrow_up",
    ["󰂃"] = "battery_low", ["󰂏"] = "leaf", ["󰂑"] = "heart", ["󰃢"] = "eraser", ["󰃶"] = "calendar",
    ["󰄉"] = "timer", ["󰄛"] = "qr", ["󰄱"] = "square", ["󰄲"] = "check_square",
    ["󰅍"] = "copy", ["󰅙"] = "close", ["󰅚"] = "alert_circle", ["󰅩"] = "code", ["󰅴"] = "sparkles",
    ["󰆍"] = "terminal", ["󰆤"] = "sliders", ["󰇄"] = "monitor", ["󰇮"] = "mail",
    ["󰈈"] = "eye", ["󰈉"] = "eye_off", ["󰈦"] = "file", ["󰈮"] = "code",
    ["󰈲"] = "filter", ["󰈳"] = "filter_off", ["󰈹"] = "globe", ["󰉈"] = "layers", ["󰉍"] = "folder_down",
    ["󰊓"] = "maximize", ["󰊗"] = "gamepad", ["󰊠"] = "sparkles", ["󰊯"] = "globe", ["󰋽"] = "info",
    ["󰌑"] = "chevron_left", ["󰌢"] = "laptop", ["󰌷"] = "link", ["󰌽"] = "terminal",
    ["󰍁"] = "lock", ["󰍎"] = "map_pin", ["󰍜"] = "menu", ["󰍡"] = "message", ["󰍽"] = "mouse",
    ["󰎟"] = "trash_empty", ["󰎤"] = "grid", ["󰎦"] = "keyboard", ["󰎧"] = "grid", ["󰎪"] = "grid",
    ["󰎭"] = "grid", ["󰎱"] = "grid", ["󰎳"] = "grid", ["󰎶"] = "grid", ["󰎹"] = "grid", ["󰎼"] = "grid",
    ["󰏌"] = "external", ["󰏰"] = "battery", ["󰏲"] = "smartphone", ["󰐎"] = "media_play",
    ["󰑊"] = "video", ["󰑕"] = "pencil", ["󰑖"] = "repeat",
    ["󰒃"] = "square", ["󰒅"] = "camera", ["󰒍"] = "layers", ["󰒝"] = "shuffle",
    ["󰒺"] = "list", ["󰓄"] = "sliders", ["󰓇"] = "music", ["󰓓"] = "gamepad",
    ["󰓡"] = "panel_top", ["󰓥"] = "speaker", ["󰓦"] = "refresh", ["󰓩"] = "terminal",
    ["󰔄"] = "thermometer", ["󰔅"] = "thermometer", ["󰔎"] = "moon", ["󰔏"] = "thermometer",
    ["󰔚"] = "sparkles", ["󰔛"] = "timer", ["󰕌"] = "undo", ["󰕧"] = "video", ["󰕲"] = "video",
    ["󰕷"] = "code", ["󰕼"] = "video", ["󰖂"] = "shield", ["󰖚"] = "sunrise", ["󰖝"] = "wind",
    ["󰖰"] = "minimize", ["󰗽"] = "logout", ["󰘍"] = "sliders", ["󰘖"] = "minimize", ["󰘦"] = "code",
    ["󰙅"] = "sliders", ["󰙯"] = "message", ["󰙾"] = "weather_rain", ["󰚌"] = "close", ["󰚥"] = "plug",
    ["󰛀"] = "upload", ["󰛖"] = "pencil", ["󰛫"] = "folder", ["󰛴"] = "arrow_down",
    ["󰝛"] = "music", ["󰝤"] = "square", ["󰝰"] = "folder_open", ["󰟀"] = "layers",
    ["󰠃"] = "music", ["󰠮"] = "pencil", ["󰠳"] = "eject", ["󰡄"] = "bot", ["󰡊"] = "layers",
    ["󰢮"] = "gpu", ["󰢻"] = "battery", ["󰣆"] = "window", ["󰣇"] = "layers",
    ["󰤉"] = "layers", ["󰤩"] = "smartphone", ["󰤱"] = "pin_off", ["󰦨"] = "message",
    ["󰧨"] = "monitor", ["󰨞"] = "code", ["󰩠"] = "globe", ["󰩨"] = "maximize", ["󰩹"] = "trash_empty",
    ["󰪚"] = "sliders", ["󰬁"] = "code", ["󰬚"] = "keyboard", ["󰭹"] = "message", ["󰯬"] = "translate",
    ["󰳝"] = "highlighter", ["󰴪"] = "rewind", ["󰵱"] = "fast_forward", ["󰸗"] = "calendar",
    ["󰺕"] = "sliders", ["󰻠"] = "clock", ["󰽉"] = "search", ["󰿩"] = "grid",
    ["󱁐"] = "keyboard", ["󱂪"] = "dock", ["󱂫"] = "dock", ["󱊞"] = "usb", ["󱎫"] = "stopwatch",
    ["󱐋"] = "bolt", ["󱓧"] = "palette", ["󱓷"] = "file", ["󱔓"] = "dock",
    ["󱚝"] = "sparkles", ["󱚤"] = "bot", ["󱫡"] = "timer",
    ["󰊖"] = "gamepad", ["󰖩"] = "wifi", ["󰆦"] = "disk", ["󰊢"] = "code", ["󰋚"] = "clock",
}

function Icons.has(name: string): boolean
    return name == "sextant" or GLYPHS[name] ~= nil
end

function Icons.from_glyph(glyph: string?): string?
    if type(glyph) ~= "string" or glyph == "" then
        return nil
    end
    if Icons.has(glyph) then
        return glyph
    end
    return GLYPH_BRIDGE[glyph]
end

function Icons.names(): { string }
    local out: { string } = { "sextant" }
    for k in pairs(GLYPHS) do
        table.insert(out, k)
    end
    table.sort(out)
    return out
end

function Icons.clear_cache()
    svg_cache = {}
    cache_size = 0
end

function Icons.svg(name: string, size: number?, color: string?): string
    if name == "sextant" then
        return Icons.emblem_svg(size, color or Theme.text, Theme.primary, Theme.surface)
    end
    local sz = math.max(10, math.floor((size or 14) + 0.5))
    local col = color or Theme.text
    local key = string.format("%s|%d|%s", name, sz, col)
    local hit = svg_cache[key]
    if hit then
        return hit
    end
    local builder = GLYPHS[name] or GLYPHS.grid
    local stroke = Icons.svg_paint(col, "stroke", 1.0)
    local fill = Icons.svg_paint(col, "fill", 1.0)
    local stroke_attrs = string.format("fill='none' %s stroke-width='2.0' stroke-linecap='round' stroke-linejoin='round'", stroke)
    local body = builder(stroke_attrs, fill)
    local svg = string.format(
        "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 24 24'>%s</svg>",
        sz, sz, body
    )
    return cache_put(key, svg)
end

function Icons.node(name: string, size: number?, color: string?, id: string?)
    local sz = math.max(10, math.floor((size or 14) + 0.5))
    return Zenith.Image({
        id = id,
        width = sz,
        height = sz,
        src = Icons.svg(name, sz, color),
    })
end

function Icons.resolve(icon_or_glyph: string, size: number?, color: string?, id: string?)
    local mapped = Icons.from_glyph(icon_or_glyph)
    if mapped then
        return Icons.node(mapped, size, color, id)
    end
    return Zenith.Text({
        id = id,
        text = icon_or_glyph,
        font_size = size or 14,
        color = color or Theme.text,
    })
end

return Icons
