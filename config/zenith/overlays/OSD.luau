--!strict
-- Zenith Desktop Shell — OSD de Volume e Brilho
-- Aberto pelos atalhos de mídia (`zenith action ... && zenith open OSD`); fecha sozinho após
-- overlays.osd.timeout_ms e cada nova tecla só atualiza o conteúdo e renova o prazo (auto_close_ms).
-- overlays.osd.side (center|left|right) e overlays.osd.show_brightness vêm de Configurações › Overlays.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local ROW_H = 34 -- altura de cada linha de feedback (ícone + medidor + valor)

local function row(id: string, icon: string, percent: number, color: string?, label: string?, subtitle: string?)
    local c = color or Theme.primary
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        height = ROW_H,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "center",
                width = 30,
                height = 30,
                flex_shrink = 0,
                background = Theme.alpha(c, if Theme.is_dark then 0.16 else 0.12),
                border_width = 1,
                border_color = Theme.alpha(c, if Theme.is_dark then 0.34 else 0.28),
                inner_highlight = if Theme.surface_style == "matte_velvet" then nil else Theme.specular,
                border_radius = Theme.radius.full,
                children = {
                    Icons.resolve(icon, 16, c),
                },
            }),
            Zenith.Box({
                direction = "column",
                gap = 2,
                flex_grow = 1,
                min_width = 0,
                children = {
                    if subtitle ~= nil and subtitle ~= "" then
                        Zenith.Text({ text = subtitle, font_size = Theme.font.caption, font_weight = "semibold", letter_spacing = 0.04, color = Theme.text_muted, truncate = true })
                    else
                        Zenith.Box({ width = 0, height = 0 }),
                    Overlay.meter(percent, nil, c), -- fluido: o trilho chega até o valor
                },
            }),
            Zenith.Text({
                text = label or string.format("%d%%", math.floor(percent)),
                font_size = Theme.font.body,
                font_weight = "semibold",
                font_family = Theme.mono,
                letter_spacing = -0.02,
                width_template = "100%",
                color = c,
            }),
        },
    })
end

local function active_sink_label(): string
    local sinks = Common.service("AudioSinks")
    if type(sinks) == "table" then
        for _, sink in ipairs(sinks) do
            if type(sink) == "table" and sink.is_default == true and type(sink.name) == "string" and sink.name ~= "" then
                return "Volume · " .. Strings.truncate(sink.name, 18)
            end
        end
    end
    return "Volume"
end

local function OSD()
    local audio = Common.service("Audio") or {}
    local volume = tonumber(audio.volume) or 0
    local muted = audio.muted == true or audio.is_muted == true
    local rows: { any } = {
        row("osd_volume",
            if muted or volume <= 0 then "󰝟" elseif volume < 34 then "󰕿" elseif volume < 67 then "󰖀" else "󰕾",
            if muted then 0 else volume,
            if muted then Theme.error elseif volume > 100 then Theme.warning else Theme.primary,
            if muted then "Mudo" else nil,
            active_sink_label()),
    }
    local bright = Common.service("Brightness") or {}
    if Store.get("overlays.osd.show_brightness", true) ~= false and (tonumber(bright.max) or 0) > 0 then
        table.insert(rows, row("osd_brightness", "󰃠", tonumber(bright.percent) or 0, Theme.warning, nil, "Brilho"))
    end
    local side = Store.get("overlays.osd.side", "center")
    local timeout = math.max(500, tonumber(Store.get("overlays.osd.timeout_ms", 1500)) or 1500)
    local win_height = PAD_Y + #rows * ROW_H + (#rows - 1) * GAP
    local win = Overlay.window({
        side = if side == "left" or side == "right" then side else nil,
        width = 272,
        height = win_height,
        border_radius = if #rows == 1 then Theme.radius.full else Theme.radius.xl,
        keyboard = "none",
        auto_close_ms = timeout,
    }, rows)
    return win
end

Overlay.register("OSD", OSD)
return OSD()
