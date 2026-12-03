--!strict
-- Zenith Desktop Shell — Overlay Histórico do Clipboard (cliphist)
-- Categorização inteligente (texto, links, código, cores, imagens), busca instantânea,
-- filtros por abas com contadores ao vivo, prévia de imagens (Zenith.Image via cliphist decode por argv),
-- fixação de itens (pinning), cópia rápida (clipboard:copy:<id>), exclusão individual e limpeza com confirmação.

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
local FILTER_H = 28 -- altura da barra de categorias
local ITEM_H = 34 -- altura de cada item de histórico (Overlay.item)
local EMPTY_H = 46 -- altura de Overlay.empty

local MAX_ITEMS = 80
local DEFAULT_MAX_ITEMS = 8
local DEFAULT_WIDTH = 400
local QUERY_KEY = "ephemeral:clipboard.query"
local CATEGORY_KEY = "ephemeral:clipboard.category"
local PINNED_KEY = "clipboard.pinned"
local PREVIEW_DIR = "/tmp/zenith-cliphist-preview"

export type ClipItem = {
    id: string,
    text: string,
    content: string?,
    is_image: boolean?,
    thumb: string?,
}

-- Amostras para prévia inertes nas Configurações
local SAMPLE_CLIPS: { ClipItem } = {
    {
        id = "sample_clip_1",
        text = "git commit -m 'feat(clipboard): paridade completa com quickshell'",
        is_image = false,
    },
    {
        id = "sample_clip_2",
        text = "https://github.com/hyprwm/Hyprland",
        is_image = false,
    },
    {
        id = "sample_clip_3",
        text = "local function render_item(clip: ClipItem) return true end",
        is_image = false,
    },
    {
        id = "sample_clip_4",
        text = "rgb(137, 180, 250)",
        is_image = false,
    },
    {
        id = "sample_clip_5",
        text = "[[ binary data 1920x1080 png ]]",
        is_image = true,
        thumb = "/home/lucas/modules/theme/assets/wallpaper.jpg",
    },
    {
        id = "sample_clip_6",
        text = "nix build .#zenith-shell --print-build-logs",
        is_image = false,
    },
    {
        id = "sample_clip_7",
        text = "https://wezterm.org/config/lua/config/index.html",
        is_image = false,
    },
    {
        id = "sample_clip_8",
        text = "rgba(243, 139, 168, 0.85)",
        is_image = false,
    },
}

Keys.on("clipboard", function(key: string, mods: any): any
    if (key == "f" or key == "F") and mods and mods.ctrl then
        return "focus:clipboard_search_input"
    end
    if (key == "l" or key == "L") and mods and mods.ctrl then
        Store.set(QUERY_KEY, "")
        return true
    end
    if key == "Escape" or key == "Esc" then
        if Store.get("ui.clipboard.confirm_clear", false) == true then
            Store.set("ui.clipboard.confirm_clear", false)
            return true
        end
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

local function detect_category(text: string, is_img: boolean): string
    if is_img then
        return "image"
    end
    local t = string.gsub(text, "^%s+", "")
    t = string.gsub(t, "%s+$", "")
    if t == "" then
        return "text"
    end
    if string.sub(t, 1, 15) == "[[ binary data" then
        return "image"
    end
    if string.sub(t, 1, 7) == "http://" or string.sub(t, 1, 8) == "https://" or string.sub(t, 1, 4) == "www." then
        return "url"
    end
    if (string.sub(t, 1, 1) == "#" and (#t == 4 or #t == 7 or #t == 9))
        or string.sub(t, 1, 4) == "rgb(" or string.sub(t, 1, 5) == "rgba("
        or string.sub(t, 1, 4) == "hsl(" or string.sub(t, 1, 5) == "hsla(" then
        return "color"
    end
    if string.sub(t, 1, 6) == "local " or string.sub(t, 1, 9) == "function " or string.sub(t, 1, 6) == "const "
        or string.sub(t, 1, 4) == "let " or string.sub(t, 1, 7) == "import " or string.sub(t, 1, 6) == "class "
        or string.sub(t, 1, 4) == "def " or string.sub(t, 1, 5) == "curl " or string.sub(t, 1, 4) == "nix "
        or string.sub(t, 1, 2) == "#!" or string.sub(t, 1, 1) == "{" or string.sub(t, 1, 7) == "SELECT "
        or string.sub(t, 1, 7) == "select " or string.find(t, "\n") ~= nil then
        return "code"
    end
    return "text"
end

local function category_icon(cat: string): string
    if cat == "image" then
        return "󰋩"
    elseif cat == "url" then
        return "󰌷"
    elseif cat == "code" then
        return "󰅩"
    elseif cat == "color" then
        return "󰏘"
    end
    return "󰈙"
end

local function extract_domain(url: string): string
    local t = string.gsub(url, "^%s+", "")
    t = string.gsub(t, "%s+$", "")
    local no_proto = string.gsub(t, "^https?://", "")
    no_proto = string.gsub(no_proto, "^www%.", "")
    local domain = string.match(no_proto, "^([^/%?#:]+)")
    return domain or no_proto
end

local function attach_catch(promise: any, on_error: ((err: any) -> ())?)
    if type(promise) == "table" and type(promise.catch) == "function" then
        promise:catch(function(err: any): any
            if on_error then
                on_error(err)
            end
            return nil
        end)
    end
end

local function spawn_safe(cmd: string, args: { string }, timeout_ms: number?, on_error: ((err: any) -> ())?)
    local spawn_fn = (Zenith :: any).spawn
    if type(spawn_fn) ~= "function" then
        if on_error then
            on_error("spawn_unavailable")
        end
        return
    end
    local ok, p = pcall(function()
        return Zenith.spawn(cmd, args, timeout_ms)
    end)
    if not ok or type(p) ~= "table" then
        if on_error then
            on_error("spawn_failed")
        end
        return
    end
    if type(p.andThen) == "function" then
        local chained = p:andThen(function(res: any): any
            if type(res) == "table" and res.code ~= nil and res.code ~= 0 and on_error then
                on_error("exit_code_" .. tostring(res.code))
            end
            return nil
        end)
        attach_catch(chained, on_error)
    else
        attach_catch(p, on_error)
    end
end

local function ensure_image_preview(clip_id: string): string
    local out_file = PREVIEW_DIR .. "/" .. clip_id .. ".png"
    if not Overlay.is_preview() then
        spawn_safe("bash", {
            "-c",
            'mkdir -p "$1" && if [ ! -s "$2" ]; then cliphist "decode" "$3" > "$2" 2>/dev/null || rm -f "$2"; fi',
            "--",
            PREVIEW_DIR,
            out_file,
            clip_id,
        }, 5000)
    end
    return out_file
end

local function get_pinned_map(): { [string]: boolean }
    local raw = Store.get(PINNED_KEY, {})
    if type(raw) == "table" then
        return raw :: { [string]: boolean }
    end
    return {}
end

local function is_item_pinned(pinned_map: { [string]: boolean }, id: string, text: string): boolean
    return pinned_map[id] == true or pinned_map[text] == true
end

local function toggle_pin(id: string, text: string)
    local pinned_map = get_pinned_map()
    local new_map = table.clone(pinned_map)
    local cur = is_item_pinned(pinned_map, id, text)
    if cur then
        new_map[id] = nil
        new_map[text] = nil
    else
        new_map[id] = true
        new_map[text] = true
    end
    Store.set(PINNED_KEY, new_map)
end

local function ClipboardOverlay()
    local is_preview = Overlay.is_preview()
    local raw_history = if is_preview then SAMPLE_CLIPS else Common.service("ClipboardHistory")
    local items: { any } = if type(raw_history) == "table" then raw_history else {}
    local query = fold(tostring(Store.get(QUERY_KEY, "") or ""))
    local active_cat = tostring(Store.get(CATEGORY_KEY, "all") or "all")
    local pinned_map = get_pinned_map()

    -- Contagem de categorias
    local count_total = #items
    local count_text = 0
    local count_code = 0
    local count_url = 0
    local count_color = 0
    local count_image = 0

    -- Altura real de cada item (mesma regra do render: imagem 48, link 40, resto 34)
    local item_heights: { number } = {}
    for _, it in ipairs(items) do
        local rtext = tostring(it.text or "")
        local cat = detect_category(rtext, it.is_image == true)
        table.insert(item_heights, if it.is_image == true then 48 elseif cat == "url" then 40 else ITEM_H)
        if cat == "text" then count_text += 1
        elseif cat == "code" then count_code += 1
        elseif cat == "url" then count_url += 1
        elseif cat == "color" then count_color += 1
        elseif cat == "image" then count_image += 1
        end
    end

    local confirm_clear = false
    if not is_preview then
        confirm_clear = Store.get("ui.clipboard.confirm_clear", false) == true
        local confirm_at = tonumber(Store.get("ui.clipboard.confirm_at", 0)) or 0
        if confirm_clear and os.time() - confirm_at > 5 then
            confirm_clear = false
            Store.set("ui.clipboard.confirm_clear", false)
        end
    end

    local on_clear: any = nil
    if not is_preview then
        if confirm_clear then
            on_clear = function()
                Store.set("ui.clipboard.confirm_clear", false)
                spawn_safe("cliphist", { "wipe" }, 3000, function(_err: any)
                    Store.set("ephemeral:clipboard.status", "Falha ao limpar histórico")
                end)
            end
        else
            on_clear = function()
                Store.set("ui.clipboard.confirm_clear", true)
                Store.set("ui.clipboard.confirm_at", os.time())
            end
        end
    end

    -- Ordenação com fixados primeiro
    local sorted_items: { any } = {}
    for _, it in ipairs(items) do
        table.insert(sorted_items, it)
    end
    table.sort(sorted_items, function(a, b)
        local a_pin = is_item_pinned(pinned_map, tostring(a.id), tostring(a.text or ""))
        local b_pin = is_item_pinned(pinned_map, tostring(b.id), tostring(b.text or ""))
        if a_pin ~= b_pin then
            return a_pin
        end
        return false
    end)

    local rows: { any } = {}
    local first_item_id: string? = nil
    for i, item in ipairs(sorted_items) do
        if #rows >= MAX_ITEMS then
            break
        end
        local raw_text = tostring(item.text or "")
        local is_img = item.is_image == true
        local cat = detect_category(raw_text, is_img)
        local matches_cat = (active_cat == "all") or (active_cat == cat)

        local display_text = if is_img then "[Imagem]" else string.gsub(raw_text, "%s+", " ")
        if matches_cat and (query == "" or string.find(fold(display_text), query, 1, true)) then
            if not first_item_id then
                first_item_id = item.id
            end

            local it_pinned = is_item_pinned(pinned_map, tostring(item.id), raw_text)
            local item_id_str = tostring(item.id)

            local item_content: any
            if is_img then
                local img_path = if is_preview and item.thumb then item.thumb else ensure_image_preview(item_id_str)
                item_content = Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    width = "100%",
                    children = {
                        Zenith.Box({
                            width = 36,
                            height = 36,
                            border_radius = Theme.radius.sm,
                            overflow = "hidden",
                            background = Theme.surface_container_high,
                            align_items = "center",
                            justify_content = "center",
                            children = {
                                Zenith.Image({
                                    id = "clip_thumb_" .. tostring(i),
                                    src = img_path,
                                    width = 36,
                                    height = 36,
                                    border_radius = Theme.radius.sm,
                                    object_fit = "cover",
                                }),
                            },
                        }),
                        Zenith.Box({
                            direction = "column",
                            gap = 2,
                            flex_grow = 1,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 4,
                                    children = {
                                        Zenith.Text({ text = "󰋩", font_size = Theme.font.caption, color = Theme.primary }),
                                        Zenith.Text({ text = "Imagem #" .. item_id_str, font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                                        if it_pinned then
                                            Zenith.Text({ text = "󰐃", font_size = Theme.font.caption, color = Theme.primary })
                                        else nil,
                                    },
                                }),
                                Zenith.Text({ text = raw_text ~= "" and raw_text or "Imagem", font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Overlay.icon_button("clipboard_pin_" .. tostring(i), if it_pinned then "󰐃" else "󰤱", if is_preview then nil else function()
                                    toggle_pin(item_id_str, raw_text)
                                end, if it_pinned then "Desafixar" else "Fixar"),
                                Overlay.icon_button("clipboard_delete_" .. tostring(i), "󰅖", if is_preview then nil else ("clipboard:delete:" .. item_id_str), "Excluir"),
                            },
                        }),
                    },
                })
            elseif cat == "url" then
                local domain = extract_domain(raw_text)
                item_content = Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    width = "100%",
                    children = {
                        Zenith.Text({ text = "󰌷", font_size = Theme.font.body, color = Theme.primary }),
                        Zenith.Box({
                            direction = "column",
                            gap = 1,
                            flex_grow = 1,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 6,
                                    children = {
                                        Zenith.Text({ text = domain, font_size = Theme.font.caption, font_weight = "bold", color = Theme.primary }),
                                        if it_pinned then
                                            Zenith.Text({ text = "󰐃", font_size = Theme.font.caption, color = Theme.primary })
                                        else nil,
                                    },
                                }),
                                Zenith.Text({ text = display_text, font_size = Theme.font.label, color = Theme.text, truncate = true }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Overlay.icon_button("clipboard_open_" .. tostring(i), "󰌹", if is_preview then nil else function()
                                    spawn_safe("xdg-open", { raw_text }, 3000)
                                end, "Abrir"),
                                Overlay.icon_button("clipboard_pin_" .. tostring(i), if it_pinned then "󰐃" else "󰤱", if is_preview then nil else function()
                                    toggle_pin(item_id_str, raw_text)
                                end, if it_pinned then "Desafixar" else "Fixar"),
                                Overlay.icon_button("clipboard_delete_" .. tostring(i), "󰅖", if is_preview then nil else ("clipboard:delete:" .. item_id_str), "Excluir"),
                            },
                        }),
                    },
                })
            else
                local icon = category_icon(cat)
                local icon_color = if cat == "code" then Theme.warning elseif cat == "color" then Theme.success else Theme.text_muted
                item_content = Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    width = "100%",
                    children = {
                        Zenith.Text({ text = icon, font_size = Theme.font.body, color = icon_color }),
                        Zenith.Text({ text = display_text, font_size = Theme.font.label, color = Theme.text, truncate = true, flex_grow = 1 }),
                        if it_pinned then
                            Zenith.Text({ text = "󰐃", font_size = Theme.font.caption, color = Theme.primary })
                        else nil,
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Overlay.icon_button("clipboard_pin_" .. tostring(i), if it_pinned then "󰐃" else "󰤱", if is_preview then nil else function()
                                    toggle_pin(item_id_str, raw_text)
                                end, if it_pinned then "Desafixar" else "Fixar"),
                                Overlay.icon_button("clipboard_delete_" .. tostring(i), "󰅖", if is_preview then nil else ("clipboard:delete:" .. item_id_str), "Excluir"),
                            },
                        }),
                    },
                })
            end

            local item_h = if is_img then 48 else (if cat == "url" then 40 else 34)
            table.insert(rows, Overlay.item("clipboard_item_" .. tostring(i), { item_content }, {
                height = item_h,
                on_click = if is_preview then nil else ("clipboard:copy:" .. item_id_str),
                highlight = if it_pinned then Theme.primary else nil,
            }))
        end
    end

    local body: { any } = {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = TITLE_H,
            children = {
                Overlay.title("󰅌", "Clipboard", if query ~= ""
                    then string.format("%d de %d", #rows, #items)
                    else string.format("%d %s", #items, if #items == 1 then "item" else "itens")),
                if #items > 0 then
                    Overlay.button("clipboard_wipe", "󰎟", if confirm_clear then "Confirmar" else "Limpar", on_clear, { danger = true, accent = confirm_clear, grow = false })
                else
                    Zenith.Box({ width = 0, height = 0 }),
            },
        }),
    }

    if #items > 0 then
        table.insert(body, Overlay.search("clipboard_search_input", QUERY_KEY, "Buscar...", function()
            if first_item_id and not is_preview then
                Zenith.action("clipboard:copy:" .. tostring(first_item_id))
                Zenith.close()
            end
        end))

        -- Categorias / Chips de filtro com contadores
        local chips: { any } = {}
        local cat_defs = {
            { id = "all", label = "Todos", icon = "󰅌", count = count_total },
            { id = "text", label = "Texto", icon = "󰈙", count = count_text },
            { id = "code", label = "Código", icon = "󰅩", count = count_code },
            { id = "url", label = "Links", icon = "󰌷", count = count_url },
            { id = "color", label = "Cores", icon = "󰏘", count = count_color },
            { id = "image", label = "Imagens", icon = "󰋩", count = count_image },
        }
        for _, cdef in ipairs(cat_defs) do
            local is_active = active_cat == cdef.id
            -- Categoria vazia não vira chip ("Código 0" só ocupava espaço e empurrava os outros para fora)
            if cdef.id ~= "all" and not is_active and (tonumber(cdef.count) or 0) == 0 then
                continue
            end
            table.insert(chips, Zenith.Box({
                id = "clip_cat_" .. cdef.id,
                direction = "row",
                align_items = "center",
                gap = 4,
                padding = { horizontal = 8, vertical = 2 },
                background = if is_active then Theme.primary_container else Theme.surface_variant,
                border_width = 1,
                border_color = if is_active then Theme.primary else Theme.border,
                border_radius = Theme.radius.full,
                cursor = "pointer",
                on_click = function() Store.set(CATEGORY_KEY, cdef.id) end,
                children = {
                    Zenith.Text({ text = cdef.icon, font_size = Theme.font.caption, color = if is_active then Theme.primary else Theme.text_muted }),
                    Zenith.Text({ text = cdef.label, font_size = Theme.font.caption, font_weight = if is_active then "bold" else "medium", color = if is_active then Theme.primary else Theme.text }),
                    Zenith.Box({
                        padding = { horizontal = 4, vertical = 1 },
                        border_radius = Theme.radius.full,
                        background = if is_active then Theme.alpha(Theme.primary, 0.20) else Theme.surface_container_high,
                        children = {
                            Zenith.Text({ text = tostring(cdef.count), font_size = Theme.font.caption, font_weight = "bold", color = if is_active then Theme.primary else Theme.text_muted }),
                        },
                    }),
                },
            }))
        end

        table.insert(body, Zenith.Box({
            id = "clipboard_categories_row",
            direction = "row",
            align_items = "center",
            gap = 6,
            width = "100%",
            height = FILTER_H,
            children = chips,
        }))
    end

    if #items == 0 then
        table.insert(body, Overlay.empty("󰅌", "Histórico vazio"))
    elseif #rows == 0 then
        table.insert(body, Overlay.empty("󰍉", "Sem resultados"))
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
        local base_with_search = PAD_Y + TITLE_H + SEARCH_H + FILTER_H + 3 * GAP
        if #rows == 0 then
            win_height = base_with_search + EMPTY_H
        else
            local visible = math.max(1, math.min(#items, max_items))
            -- Soma das alturas reais (antes 34 por item: imagens e links cortavam a lista)
            local list_h = (visible - 1) * LIST_GAP
            for k = 1, visible do
                list_h += item_heights[k] or ITEM_H
            end
            win_height = base_with_search + list_h
        end
    end
    return Overlay.window({
        side = "right",
        width = width,
        height = win_height,
        focus = if #items > 0 then "clipboard_search_input" else nil,
        overlay_name = "Clipboard",
    }, body)
end

Overlay.register("Clipboard", ClipboardOverlay)
return ClipboardOverlay()
