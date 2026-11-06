--!strict
-- Zenith Desktop Shell — OSD de Volume e Brilho
-- Aberto pelos atalhos de mídia (`zenith action ... && zenith open OSD`); fecha sozinho em 1,5s e
-- cada nova tecla só atualiza o conteúdo e renova o prazo (auto_close_ms).

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")

local function row(id: string, icon: string, percent: number, color: string?)
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        children = {
            Zenith.Text({ text = icon, font_size = 16, color = color or Theme.primary }),
            Overlay.meter(percent, 170, color),
            Zenith.Text({ text = string.format("%d%%", math.floor(percent)), font_size = Theme.font.body, font_weight = "bold", color = Theme.text }),
        },
    })
end

local function OSD()
    local audio = Common.service("Audio") or {}
    local volume = tonumber(audio.volume) or 0
    local muted = audio.muted == true or audio.is_muted == true
    local rows: { any } = {
        row("osd_volume", if muted then "󰝟" else "󰕾", if muted then 0 else volume, if muted then Theme.text_muted else nil),
    }
    local bright = Common.service("Brightness") or {}
    if (tonumber(bright.max) or 0) > 0 then
        table.insert(rows, row("osd_brightness", "󰃠", tonumber(bright.percent) or 0))
    end
    local win = Overlay.window({ width = 280, height = 34 + #rows * 30, keyboard = "none", auto_close_ms = 1500 }, rows)
    return win
end

return OSD()
