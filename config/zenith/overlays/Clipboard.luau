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
        table.insert(rows, Overlay.item("clipboard_item_" .. tostring(i), {
            Zenith.Box({ direction = "row", align_items = "center", gap = 8, width = "100%", children = {
                Zenith.Text({ text = if item.is_image then "󰋩" else "󰅍", font_size = 13, color = Theme.text_muted }),
                Zenith.Text({ text = Strings.truncate(text, 48), font_size = Theme.font.label, color = if item.is_image then Theme.text_muted else Theme.text }),
            } }),
        }, { height = 32, on_click = "clipboard:copy:" .. tostring(item.id) }))
    end
    if #items == 0 then
        table.insert(rows, Overlay.empty("󰅌", "Histórico vazio (serviço zenith-cliphist ativo?)"))
    end
    return Overlay.window({ side = "right", width = 400, height = 70 + math.max(1, math.min(#items, MAX_ITEMS)) * 42 }, rows)
end

return ClipboardOverlay()
