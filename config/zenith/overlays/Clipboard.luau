--!strict
-- Zenith Desktop Shell — Overlay Histórico do Clipboard (cliphist)
-- Categorização inteligente (texto, links, código, cores, imagens), busca instantânea,
-- filtros por abas com contadores ao vivo, prévia de imagens (Zenith.Image via cliphist decode por argv),
-- fixação de itens (pinning), cópia rápida (clipboard:copy:<id>), exclusão individual e limpeza com confirmação.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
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
local EMPTY_H = 92 -- altura de Overlay.empty

local MAX_ITEMS = 80
local DEFAULT_MAX_ITEMS = 8
local DEFAULT_WIDTH = 400
local QUERY_KEY = "ephemeral:clipboard.query"
local CATEGORY_KEY = "ephemeral:clipboard.category"
local SELECTED_IDX_KEY = "ephemeral:clipboard.selected_idx"
local VISIBLE_IDS_KEY = "ephemeral:clipboard.visible_ids"
local FILTER_SIG_KEY = "ephemeral:clipboard.filter_sig"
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

local function get_visible_ids(): { string }
    local raw = Store.get(VISIBLE_IDS_KEY, nil)
    if type(raw) ~= "table" then
        return {}
    end
    local out: { string } = {}
    for _, v in ipairs(raw :: { any }) do
        if v ~= nil then
            local s = tostring(v)
            if s ~= "" then
                table.insert(out, s)
            end
        end
    end
    return out
end

local function same_string_list(a: any, b: { string }): boolean
    if type(a) ~= "table" or #a ~= #b then
        return false
    end
    for i = 1, #b do
        if tostring(a[i]) ~= b[i] then
            return false
        end
    end
    return true
end

Keys.on("clipboard", function(key: string, mods: any): any
    if (key == "f" or key == "F") and mods and mods.ctrl then
        return "focus:clipboard_search_input"
    end
    if (key == "l" or key == "L") and mods and mods.ctrl then
        Store.set(QUERY_KEY, "")
        Store.set(SELECTED_IDX_KEY, 1)
        return true
    end
    if key == "Down" or (key == "j" and not (mods and mods.input)) then
        local vis = get_visible_ids()
        if #vis == 0 then
            return nil
        end
        local cur = math.floor(tonumber(Store.get(SELECTED_IDX_KEY, 1)) or 1)
        local next_idx = if cur >= 1 and cur < #vis then cur + 1 else 1
        Store.set(SELECTED_IDX_KEY, next_idx)
        return true
    end
    if key == "Up" or (key == "k" and not (mods and mods.input)) then
        local vis = get_visible_ids()
        if #vis == 0 then
            return nil
        end
        local cur = math.floor(tonumber(Store.get(SELECTED_IDX_KEY, 1)) or 1)
        local prev_idx = if cur > 1 and cur <= #vis then cur - 1 else #vis
        Store.set(SELECTED_IDX_KEY, prev_idx)
        return true
    end
    if key == "Return" or key == "KP_Enter" then
        local vis = get_visible_ids()
        if #vis == 0 then
            return nil
        end
        local cur = math.floor(tonumber(Store.get(SELECTED_IDX_KEY, 1)) or 1)
        if cur < 1 then
            cur = 1
        elseif cur > #vis then
            cur = #vis
        end
        local id = vis[cur]
        if id and id ~= "" then
            Zenith.action("clipboard:copy:" .. id)
            return "close"
        end
        return nil
    end
    if key == "Escape" or key == "Esc" then
        if Store.get("ui.clipboard.confirm_clear", false) == true then
            Store.set("ui.clipboard.confirm_clear", false)
            return true
        end
        local q = tostring(Store.get(QUERY_KEY, "") or "")
        if #q > 0 then
            Store.set(QUERY_KEY, "")
            Store.set(SELECTED_IDX_KEY, 1)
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
        return "image"
    elseif cat == "url" then
        return "link"
    elseif cat == "code" then
        return "code"
    elseif cat == "color" then
        return "palette"
    end
    return "file"
end

local function extract_domain(url: string): string
    local t = string.gsub(url, "^%s+", "")
    t = string.gsub(t, "%s+$", "")
    local no_proto = string.gsub(t, "^https?://", "")
    no_proto = string.gsub(no_proto, "^www%.", "")
    local domain = string.match(no_proto, "^([^/%?#:]+)")
    return domain or no_proto
end

local function clamp_byte(v: number): number
    return math.floor(math.max(0, math.min(255, v)) + 0.5)
end

local function format_hex_rgb(r: number, g: number, b: number, a: number?): (string, string)
    local rb, gb, bb = clamp_byte(r), clamp_byte(g), clamp_byte(b)
    local short_hex = string.format("#%02X%02X%02X", rb, gb, bb)
    if a ~= nil and a < 1 then
        local ab = clamp_byte(a * 255)
        return string.format("#%02X%02X%02X%02X", rb, gb, bb, ab), short_hex
    end
    return short_hex, short_hex
end

local function hsl_to_rgb(h_deg: number, s_pct: number, l_pct: number): (number, number, number)
    local h = (h_deg % 360) / 360
    local s = math.max(0, math.min(1, s_pct / 100))
    local l = math.max(0, math.min(1, l_pct / 100))
    if s == 0 then
        local v = l * 255
        return v, v, v
    end
    local q = if l < 0.5 then l * (1 + s) else l + s - l * s
    local p = 2 * l - q
    local function hue2rgb(t_in: number): number
        local t = t_in
        if t < 0 then t += 1 end
        if t > 1 then t -= 1 end
        if t < 1 / 6 then return p + (q - p) * 6 * t end
        if t < 1 / 2 then return q end
        if t < 2 / 3 then return p + (q - p) * (2 / 3 - t) * 6 end
        return p
    end
    return hue2rgb(h + 1 / 3) * 255, hue2rgb(h) * 255, hue2rgb(h - 1 / 3) * 255
end

-- Valida e normaliza cores do histórico para o parser nativo (#RRGGBB / #RRGGBBAA)
local function parse_swatch_color(raw: string): (string?, string?)
    local t = string.gsub(raw, "^%s+", "")
    t = string.gsub(t, "%s+$", "")
    if string.sub(t, 1, 1) == "#" and (#t == 4 or #t == 7 or #t == 9) then
        local body = string.upper(string.sub(t, 2))
        if string.match(body, "^%x+$") then
            if #body == 3 then
                local r = string.sub(body, 1, 1)
                local g = string.sub(body, 2, 2)
                local b = string.sub(body, 3, 3)
                local expanded = "#" .. r .. r .. g .. g .. b .. b
                return expanded, expanded
            end
            return "#" .. body, "#" .. string.sub(body, 1, 6)
        end
        return nil, nil
    end
    local low = string.lower(t)
    local r_s, g_s, b_s, a_s = string.match(low, "^rgba?%s*%(%s*(%d+%.?%d*)%s*,%s*(%d+%.?%d*)%s*,%s*(%d+%.?%d*)%s*,?%s*(%d*%.?%d*)%s*%)%s*$")
    if r_s and g_s and b_s then
        local r, g, b = tonumber(r_s), tonumber(g_s), tonumber(b_s)
        local a = if a_s and a_s ~= "" then tonumber(a_s) else nil
        if r and g and b then
            return format_hex_rgb(r, g, b, if a then math.max(0, math.min(1, a)) else nil)
        end
    end
    local h_s, s_s, l_s, ha_s = string.match(low, "^hsla?%s*%(%s*(%d+%.?%d*)%s*,%s*(%d+%.?%d*)%%%s*,%s*(%d+%.?%d*)%%%s*,?%s*(%d*%.?%d*)%s*%)%s*$")
    if h_s and s_s and l_s then
        local h, s, l = tonumber(h_s), tonumber(s_s), tonumber(l_s)
        local a = if ha_s and ha_s ~= "" then tonumber(ha_s) else nil
        if h and s and l then
            local r, g, b = hsl_to_rgb(h, s, l)
            return format_hex_rgb(r, g, b, if a then math.max(0, math.min(1, a)) else nil)
        end
    end
    return nil, nil
end

local function category_badge(label: string, accent: string?)
    return Zenith.Box({
        padding = { horizontal = 5, vertical = 1 },
        border_radius = Theme.radius.xs,
        background = if accent then Theme.alpha(accent, 0.14) else Theme.surface_container_high,
        border_width = 1,
        border_color = if accent then Theme.alpha(accent, 0.35) else Theme.border,
        flex_shrink = 0,
        children = {
            Zenith.Text({
                text = label,
                font_family = Theme.mono,
                font_size = Theme.font.caption,
                font_weight = "semibold",
                color = accent or Theme.text_muted,
            }),
        },
    })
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

    local visible_entries: { { orig_idx: number, item: any, raw_text: string, is_img: boolean, cat: string, display_text: string } } = {}
    local visible_ids: { string } = {}
    for i, item in ipairs(sorted_items) do
        if #visible_entries >= MAX_ITEMS then
            break
        end
        local raw_text = tostring(item.text or "")
        local is_img = item.is_image == true
        local cat = detect_category(raw_text, is_img)
        local matches_cat = (active_cat == "all") or (active_cat == cat)

        local display_text = if is_img then "[Imagem]" else string.gsub(raw_text, "%s+", " ")
        if matches_cat and (query == "" or string.find(fold(display_text), query, 1, true)) then
            table.insert(visible_entries, {
                orig_idx = i,
                item = item,
                raw_text = raw_text,
                is_img = is_img,
                cat = cat,
                display_text = display_text,
            })
            table.insert(visible_ids, tostring(item.id))
        end
    end

    local filter_sig = active_cat .. "::" .. query
    local prev_sig = tostring(Store.get(FILTER_SIG_KEY, "") or "")
    local filter_changed = prev_sig ~= filter_sig
    local raw_sel = if filter_changed then 1 else math.floor(tonumber(Store.get(SELECTED_IDX_KEY, 1)) or 1)
    local selected_idx = if #visible_entries > 0
        then math.max(1, math.min(#visible_entries, raw_sel))
        else 1
    if not is_preview then
        if filter_changed then
            Store.set(FILTER_SIG_KEY, filter_sig)
            Store.set(SELECTED_IDX_KEY, 1)
        elseif #visible_entries > 0 and raw_sel ~= selected_idx then
            Store.set(SELECTED_IDX_KEY, selected_idx)
        end
        if not same_string_list(Store.get(VISIBLE_IDS_KEY, nil), visible_ids) then
            Store.set(VISIBLE_IDS_KEY, visible_ids)
        end
    end

    local rows: { any } = {}
    local first_item_id: string? = if #visible_entries > 0 then tostring(visible_entries[1].item.id) else nil
    local selected_item_id: string? = if #visible_entries > 0 then tostring(visible_entries[selected_idx].item.id) else first_item_id
    for vis_idx, entry in ipairs(visible_entries) do
        local i = entry.orig_idx
        local item = entry.item
        local raw_text = entry.raw_text
        local is_img = entry.is_img
        local cat = entry.cat
        local display_text = entry.display_text
        local is_selected = vis_idx == selected_idx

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
                                        Icons.node("image", Theme.font.caption, Theme.primary),
                                        Zenith.Text({ text = "Imagem #" .. item_id_str, font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                                        category_badge("IMG", Theme.primary),
                                        if it_pinned then
                                            Icons.node("pin", Theme.font.caption, Theme.primary)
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
                                Overlay.icon_button("clipboard_delete_" .. tostring(i), "close", if is_preview then nil else ("clipboard:delete:" .. item_id_str), "Excluir"),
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
                        Icons.node("link", Theme.font.body, Theme.primary),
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
                                        category_badge("URL", Theme.primary),
                                        Zenith.Text({ text = domain, font_family = Theme.mono, font_size = Theme.font.caption, font_weight = "bold", color = Theme.primary, truncate = true, flex_grow = 1 }),
                                        if it_pinned then
                                            Icons.node("pin", Theme.font.caption, Theme.primary)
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
                                Overlay.icon_button("clipboard_open_" .. tostring(i), "external", if is_preview then nil else function()
                                    spawn_safe("xdg-open", { raw_text }, 3000)
                                end, "Abrir"),
                                Overlay.icon_button("clipboard_pin_" .. tostring(i), if it_pinned then "󰐃" else "󰤱", if is_preview then nil else function()
                                    toggle_pin(item_id_str, raw_text)
                                end, if it_pinned then "Desafixar" else "Fixar"),
                                Overlay.icon_button("clipboard_delete_" .. tostring(i), "close", if is_preview then nil else ("clipboard:delete:" .. item_id_str), "Excluir"),
                            },
                        }),
                    },
                })
        else
                local icon = category_icon(cat)
                local icon_color = if cat == "code" then Theme.warning elseif cat == "color" then Theme.success else Theme.text_muted
                local swatch_fill: string? = nil
                local swatch_label: string? = nil
                if cat == "color" then
                    swatch_fill, swatch_label = parse_swatch_color(raw_text)
                end
                local leading: any = if cat == "color" and swatch_fill ~= nil
                    then Zenith.Box({
                        id = "clip_swatch_" .. tostring(i),
                        width = 22,
                        height = 22,
                        flex_shrink = 0,
                        border_radius = Theme.radius.sm,
                        background = swatch_fill,
                        border_width = 1,
                        border_color = Theme.border,
                    })
                    else Icons.node(icon, Theme.font.body, icon_color)
                local badge_label = if cat == "code" then "CODE" elseif cat == "color" then (swatch_label or "COLOR") else "TEXT"
                local badge_color: string? = if cat == "code" then Theme.warning else nil
                item_content = Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    width = "100%",
                    children = {
                        leading,
                        Zenith.Text({ text = display_text, font_size = Theme.font.label, color = Theme.text, truncate = true, flex_grow = 1 }),
                        category_badge(badge_label, badge_color),
                        if it_pinned then
                            Icons.node("pin", Theme.font.caption, Theme.primary)
                        else nil,
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Overlay.icon_button("clipboard_pin_" .. tostring(i), if it_pinned then "󰐃" else "󰤱", if is_preview then nil else function()
                                    toggle_pin(item_id_str, raw_text)
                                end, if it_pinned then "Desafixar" else "Fixar"),
                                Overlay.icon_button("clipboard_delete_" .. tostring(i), "close", if is_preview then nil else ("clipboard:delete:" .. item_id_str), "Excluir"),
                            },
                        }),
                    },
                })
        end

        local item_h = if is_img then 48 else (if cat == "url" then 40 else 34)
        table.insert(rows, Overlay.item("clipboard_item_" .. tostring(i), { item_content }, {
            height = item_h,
            on_click = if is_preview then nil else ("clipboard:copy:" .. item_id_str),
            highlight = if is_selected then Theme.primary elseif it_pinned then Theme.alpha(Theme.primary, 0.55) else nil,
        }))
    end

    local body: { any } = {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = TITLE_H,
            children = {
                Overlay.title("clipboard", "Clipboard", if #items == 0
                    then "0 itens"
                    elseif query ~= ""
                    then string.format("%d de %d · ↑↓ navegar · ↵ colar", #rows, #items)
                    else string.format("%d %s · ↑↓ navegar · ↵ colar", #items, if #items == 1 then "item" else "itens")),
                if #items > 0 then
                    Overlay.button("clipboard_wipe", "trash_empty", if confirm_clear then "Confirmar" else "Limpar", on_clear, { danger = true, accent = confirm_clear, grow = false })
                else
                    Zenith.Box({ width = 0, height = 0 }),
            },
        }),
    }

    if #items > 0 then
        table.insert(body, Overlay.search("clipboard_search_input", QUERY_KEY, "Buscar...", function()
            if selected_item_id and not is_preview then
                Zenith.action("clipboard:copy:" .. tostring(selected_item_id))
                Zenith.close()
            end
        end))

        -- Categorias / Chips de filtro com contadores
        local chips: { any } = {}
        local cat_defs = {
            { id = "all", label = "Todos", icon = "clipboard", count = count_total },
            { id = "text", label = "Texto", icon = "file", count = count_text },
            { id = "code", label = "Código", icon = "code", count = count_code },
            { id = "url", label = "Links", icon = "link", count = count_url },
            { id = "color", label = "Cores", icon = "palette", count = count_color },
            { id = "image", label = "Imagens", icon = "image", count = count_image },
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
                on_click = function()
                    Store.set(CATEGORY_KEY, cdef.id)
                    Store.set(SELECTED_IDX_KEY, 1)
                end,
                children = {
                    Icons.node(cdef.icon, Theme.font.caption, if is_active then Theme.primary else Theme.text_muted),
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
        table.insert(body, Overlay.empty("clipboard", "Histórico vazio"))
    elseif #rows == 0 then
        table.insert(body, Overlay.empty("search", "Sem resultados"))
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
