--!strict
-- Zenith Desktop Shell — Overlay Histórico do Clipboard (cliphist)
-- Busca (sem acento/caixa), lista rolável; clique copia de volta (clipboard:copy:<id>), 󰅖 exclui
-- a entrada (clipboard:delete:<id>, sem fechar o overlay).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10   -- gap entre filhos diretos do cartão de Overlay.window
local LIST_GAP = 8 -- gap interno entre itens de Overlay.list
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local SEARCH_H = 34 -- altura do campo Overlay.search
local ITEM_H = 34 -- altura de cada item de histórico (Overlay.item)
local EMPTY_H = 46 -- altura de Overlay.empty

local MAX_ITEMS = 50
local DEFAULT_MAX_ITEMS = 8
local DEFAULT_WIDTH = 400
local QUERY_KEY = "ephemeral:clipboard.query"

Keys.on("clipboard", function(key: string, mods: any): any
    if (key == "f" or key == "F") and mods and mods.ctrl then
        return "focus:clipboard_search_input"
    end
    if key == "Escape" or key == "Esc" then
        local q = tostring(Store.get(QUERY_KEY, "") or "")
        if #q > 0 then
            Store.set(QUERY_KEY, "")
            return true
        end
        return "close"
    end
    return nil
end)

local ACCENTS: { [string]: string } = {
    ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["é"] = "e", ["ê"] = "e", ["í"] = "i",
    ["ó"] = "o", ["ô"] = "o", ["õ"] = "o", ["ú"] = "u", ["ç"] = "c",
}

local function fold(s: string): string
    local out = string.lower(s)
    for from, to in pairs(ACCENTS) do
        out = string.gsub(out, from, to)
    end
    return out
end

local function ClipboardOverlay()
    local history = Common.service("ClipboardHistory")
    local items = if type(history) == "table" then history else {}
    local query = fold(tostring(Store.get(QUERY_KEY, "") or ""))

    local rows: { any } = {}
    local first_item_id: string? = nil
    for i, item in ipairs(items) do
        if #rows >= MAX_ITEMS then
            break
        end
        local text = if item.is_image then "[imagem]" else string.gsub(tostring(item.text or ""), "%s+", " ")
        if query == "" or string.find(fold(text), query, 1, true) then
            if not first_item_id then
                first_item_id = item.id
            end
            table.insert(rows, Overlay.item("clipboard_item_" .. tostring(i), {
                Zenith.Box({ direction = "row", align_items = "center", gap = 8, width = "100%", children = {
                    Zenith.Text({ text = if item.is_image then "󰋩" else "󰅍", font_size = Theme.font.body, color = Theme.text_muted }),
                    Zenith.Text({ text = text, font_size = Theme.font.label, color = if item.is_image then Theme.text_muted else Theme.text, truncate = true }),
                    Zenith.Box({ flex_grow = 1 }),
                    Overlay.icon_button("clipboard_delete_" .. tostring(i), "󰅖", "clipboard:delete:" .. tostring(item.id), "Excluir do histórico"),
                } }),
            }, { height = 34, on_click = "clipboard:copy:" .. tostring(item.id) }))
        end
    end

    local body: { any } = {
        Overlay.title("󰅌", "Clipboard", if query ~= ""
            then string.format("%d de %d • clique para copiar", #rows, #items)
            else string.format("%d entrada(s) • clique para copiar", #items)),
    }
    if #items > 0 then
        table.insert(body, Overlay.search("clipboard_search_input", QUERY_KEY, "Filtrar histórico...", function()
            if first_item_id then
                (Zenith :: any).exec("clipboard:copy:" .. tostring(first_item_id))
                Zenith.close()
            end
        end))
    end
    if #items == 0 then
        table.insert(body, Overlay.empty("󰅌", "Histórico vazio (serviço zenith-cliphist ativo?)"))
    elseif #rows == 0 then
        table.insert(body, Overlay.empty("󰍉", "Nada corresponde à busca"))
    else
        table.insert(body, Overlay.list("clipboard_list", rows))
    end

    -- Altura pelo histórico (não pelo filtro): a janela não pula enquanto se digita
    local max_items = math.max(5, math.min(25, tonumber(Store.get("overlays.clipboard.max_items", DEFAULT_MAX_ITEMS)) or DEFAULT_MAX_ITEMS))
    local width = math.max(320, math.min(600, tonumber(Store.get("overlays.clipboard.width", DEFAULT_WIDTH)) or DEFAULT_WIDTH))
    local win_height = 0
    if #items == 0 then
        win_height = PAD_Y + TITLE_H + EMPTY_H + GAP
    else
        local base_with_search = PAD_Y + TITLE_H + SEARCH_H + 2 * GAP
        if #rows == 0 then
            win_height = base_with_search + EMPTY_H
        else
            local visible = math.max(1, math.min(#items, max_items))
            local list_h = visible * ITEM_H + (visible - 1) * LIST_GAP
            win_height = base_with_search + list_h
        end
    end
    return Overlay.window({
        side = "right",
        width = width,
        height = win_height,
        focus = if #items > 0 then "clipboard_search_input" else nil,
    }, body)
end

Overlay.register("Clipboard", ClipboardOverlay)
return ClipboardOverlay()
