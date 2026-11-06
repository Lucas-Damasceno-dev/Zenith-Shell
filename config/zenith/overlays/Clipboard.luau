--!strict
-- Zenith Desktop Shell — Overlay Histórico do Clipboard (cliphist)
-- Últimas entradas de texto; clique copia de volta (clipboard:copy:<id>).

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local MAX_ITEMS = 8

local function ClipboardOverlay()
    local history = Common.service("ClipboardHistory")
    local items = if type(history) == "table" then history else {}
    local rows: { any } = {
        Overlay.title("󰅌", "Clipboard", string.format("%d entrada(s) • clique para copiar", #items)),
    }
    for i, item in ipairs(items) do
        if i > MAX_ITEMS then
            break
        end
        local text = if item.is_image then "[imagem]" else string.gsub(tostring(item.text or ""), "%s+", " ")
        table.insert(rows, Zenith.Box({
            id = "clipboard_item_" .. tostring(i),
            direction = "row",
            align_items = "center",
            width = "100%",
            height = 32,
            padding = { horizontal = 10, vertical = 4 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.border,
            border_radius = 8,
            cursor = "pointer",
            on_click = "clipboard:copy:" .. tostring(item.id),
            children = {
                Zenith.Text({ text = Strings.truncate(text, 52), font_size = 11, color = if item.is_image then Theme.text_muted else Theme.text }),
            },
        }))
    end
    if #items == 0 then
        table.insert(rows, Zenith.Text({ text = "Histórico vazio (serviço zenith-cliphist ativo?)", font_size = 11, color = Theme.text_muted }))
    end
    return Overlay.window({ side = "right", width = 400, height = 80 + math.max(1, math.min(#items, MAX_ITEMS)) * 38 }, rows)
end

return ClipboardOverlay()
