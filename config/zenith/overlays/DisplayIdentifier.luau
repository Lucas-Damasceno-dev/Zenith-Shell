--!strict
-- Zenith Desktop Shell — Overlay DisplayIdentifier
-- Identificador visual de monitores equivalente ao DisplayIdentifierOverlay da Quickshell.
-- Exibe crachá numérico grande, conector (eDP-1, DP-1, HDMI-A-1) e resolução/taxa de atualização.
-- Auto-fecha após 2,5s (auto_close_ms) com layer overlay e sem foco de teclado.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28
local GAP = 10
local TITLE_H = 30
local CARD_H = 150
local WIN_WIDTH = 340

type DisplayInfo = {
    index: number,
    name: string,
    width: number,
    height: number,
    refresh_rate: number,
    focused: boolean,
}

Keys.on("displayidentifier", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

local function get_displays(is_preview: boolean): { DisplayInfo }
    if is_preview then
        return {
            {
                index = 1,
                name = "eDP-1",
                width = 1920,
                height = 1080,
                refresh_rate = 144,
                focused = true,
            },
        }
    end

    local result: { DisplayInfo } = {}
    local raw_list: { any } = {}

    local ok, out = pcall(function()
        local s = (Zenith :: any).Services
        if s and type(s.Outputs) == "function" then
            return s.Outputs()
        end
        if type((Zenith :: any).outputs) == "function" then
            return (Zenith :: any).outputs()
        end
        return nil
    end)

    if ok and type(out) == "table" then
        raw_list = out
    end

    if #raw_list == 0 then
        -- Fallback seguro para 1 monitor padrão
        table.insert(result, {
            index = 1,
            name = "Display-1",
            width = 1920,
            height = 1080,
            refresh_rate = 60,
            focused = true,
        })
    else
        for i, item in ipairs(raw_list) do
            if type(item) == "table" then
                table.insert(result, {
                    index = i,
                    name = tostring(item.name or ("Tela " .. i)),
                    width = tonumber(item.width) or 1920,
                    height = tonumber(item.height) or 1080,
                    refresh_rate = math.floor((tonumber(item.refresh_rate) or 60) + 0.5),
                    focused = item.focused == true,
                })
            end
        end
    end

    return result
end

local function DisplayIdentifierOverlay()
    local is_preview = Overlay.is_preview()
    local displays = get_displays(is_preview)

    local cards: { any } = {}
    for _, d in ipairs(displays) do
        local badge = Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            width = 64,
            height = 64,
            border_radius = Theme.radius.full,
            background = Theme.primary_container,
            border_width = 2,
            border_color = Theme.primary,
            children = {
                Zenith.Text({
                    text = tostring(d.index),
                    font_size = Theme.font.display,
                    font_weight = "bold",
                    color = Theme.primary,
                }),
            },
        })

        local refresh_text = if d.refresh_rate > 0
            then string.format("%dx%d @ %dHz", d.width, d.height, d.refresh_rate)
            else string.format("%dx%d", d.width, d.height)

        local info_box = Zenith.Box({
            direction = "column",
            align_items = "center",
            gap = 4,
            children = {
                Zenith.Text({
                    text = d.name,
                    font_size = Theme.font.headline,
                    font_weight = "bold",
                    color = Theme.text,
                    truncate = true,
                }),
                Zenith.Text({
                    text = refresh_text,
                    font_size = Theme.font.label,
                    color = Theme.text_muted,
                }),
            },
        })

        local monitor_card = Zenith.Box({
            id = "display_card_" .. tostring(d.index),
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 10,
            width = "100%",
            height = CARD_H,
            background = Theme.surface_variant,
            border_width = if d.focused then 2 else 1,
            border_color = if d.focused then Theme.primary else Theme.border,
            border_radius = Theme.radius.lg,
            padding = 12,
            children = {
                badge,
                info_box,
            },
        })

        table.insert(cards, monitor_card)
    end

    local display_count = #displays
    local content_cards_h = (display_count * CARD_H) + (math.max(0, display_count - 1) * GAP)
    local win_height = PAD_Y + TITLE_H + GAP + content_cards_h

    local body: { any } = {
        Overlay.title("󰍹", "Identificador de Telas", "Monitores ativos"),
    }
    for _, c in ipairs(cards) do
        table.insert(body, c)
    end

    return Overlay.window({
        side = "center",
        width = WIN_WIDTH,
        height = win_height,
        keyboard = "none",
        auto_close_ms = 2500,
        overlay_name = "DisplayIdentifier",
    }, body)
end

Overlay.register("DisplayIdentifier", DisplayIdentifierOverlay)
return DisplayIdentifierOverlay()
