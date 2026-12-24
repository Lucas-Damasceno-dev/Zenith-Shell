--!strict
-- Zenith Desktop Shell — Primitivas SVG vetoriais (resvg 0.48) e keycaps nativos
-- Regras obrigatórias (resvg 0.48 + image_cache.rs):
--   1. Nunca emitir hex de 8 dígitos: usar Icons.svg_paint / stop_paint com *-opacity separado.
--   2. Zero hex hardcoded: todas as cores padrão vêm de Theme.*.
--   3. SVGs retangulares (sparkline, range_bar, waveform) omitem object_fit (fill implícito)
--      e declaram width, height e viewBox idênticos ao Zenith.Image.
--   4. Cache interno limitado (CACHE_LIMIT = 512) + quantização anti-churn no LRU nativo.
--   5. Sem elemento <text> em SVG (usvg::Options::default() não carrega fontes do sistema).

local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")

local Charts = {}

export type RingGaugeOpts = {
    color: string?,
    track_color: string?,
    track_alpha: number?,
    stroke_w: number?,
    alert_at: number?,
    alert_color: string?,
    id: string?,
    icon: string?,
    icon_size: number?,
    icon_color: string?,
    center_text: string?,
}

export type SparklineOpts = {
    stroke: string?,
    fill_alpha: number?,
    stroke_w: number?,
    dots: boolean?,
    highlight_last: boolean?,
    smooth: boolean?,
    pad: number?,
    min_v: number?,
    max_v: number?,
    id: string?,
}

export type RangeBarOpts = {
    low_color: string?,
    high_color: string?,
    track_color: string?,
    track_alpha: number?,
    id: string?,
}

export type WaveformOpts = {
    bars: number?,
    played_color: string?,
    idle_color: string?,
    idle_alpha: number?,
    bar_w: number?,
    id: string?,
}

export type KeycapOpts = {
    accent: boolean?,
    size: number?,
    id: string?,
}

local svg_cache: { [string]: string } = {}
local CACHE_LIMIT = 512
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

function Charts.clear_cache()
    svg_cache = {}
    cache_size = 0
end

local function clamp(v: number, lo: number, hi: number): number
    if v ~= v then
        return lo
    end
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

local function parse_hex_paint(color: string, extra_alpha: number?): (string?, number)
    if type(color) ~= "string" or string.sub(color, 1, 1) ~= "#" or #color < 7 then
        return nil, 0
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
    return rgb, clamp(a, 0, 1)
end

-- Emite stop-color + stop-opacity separados (Icons.svg_paint emitiria stop-color-opacity)
local function stop_paint(color: string, extra_alpha: number?): string
    local rgb, a = parse_hex_paint(color, extra_alpha)
    if not rgb then
        return "stop-color='none' stop-opacity='0.00'"
    end
    return string.format("stop-color='%s' stop-opacity='%.2f'", rgb, a)
end

local function extract_svg_body(svg: string): string?
    return string.match(svg, "^%s*<svg[^>]*>(.*)</svg>%s*$")
end

-- Hash determinístico puro em Luau (exato em double IEEE-754, sem bit32)
local HASH_MOD = 2147483647

local function seed_hash(seed: string): number
    local h = 5381
    for i = 1, #seed do
        local b = string.byte(seed, i) or 0
        h = (h * 33 + b) % HASH_MOD
    end
    return if h == 0 then 1337 else h
end

local function next_rand(state: number): (number, number)
    -- LCG Park-Miller: 48271 * (2^31 - 2) << 2^53
    local ns = (state * 48271) % HASH_MOD
    return ns, ns / HASH_MOD
end

function Charts.ring_gauge_svg(size: number, pct: number, opts: RingGaugeOpts?): string
    local sz = math.max(10, math.floor((size or 24) + 0.5))
    local p = math.floor(clamp(tonumber(pct) or 0, 0, 100) + 0.5)
    local default_sw = math.max(2, math.min(6, math.floor(sz * 0.12 * 10 + 0.5) / 10))
    local sw = clamp(tonumber(opts and opts.stroke_w) or default_sw, 1, sz * 0.45)
    local alert_at = opts and opts.alert_at
    local is_alert = alert_at ~= nil and p >= alert_at
    local fg = if is_alert then ((opts and opts.alert_color) or Theme.error) else ((opts and opts.color) or Theme.primary)
    local track_col = (opts and opts.track_color) or Theme.outline
    local raw_track_alpha = opts and opts.track_alpha
    local track_alpha = clamp(if raw_track_alpha ~= nil then raw_track_alpha else 0.24, 0, 1)

    local icon_name = opts and opts.icon
    local icon_key = ""
    local icon_sz = 0
    local icon_col = fg
    if type(icon_name) == "string" and icon_name ~= "" then
        icon_sz = math.floor(clamp(tonumber(opts and opts.icon_size) or (sz * 0.46), 10, math.max(10, sz - 2)) + 0.5)
        icon_col = (opts and opts.icon_color) or fg
        local cut_key = if icon_name == "sextant" then tostring(Theme.surface) else ""
        icon_key = string.format("|%s|%d|%s|%s", icon_name, icon_sz, icon_col, cut_key)
    end

    local key = string.format("ring|%d|%d|%.2f|%s|%s|%.2f%s", sz, p, sw, fg, track_col, track_alpha, icon_key)
    local hit = svg_cache[key]
    if hit then
        return hit
    end

    local vb_scale = 24.0 / sz
    local sw_vb = sw * vb_scale
    local cx = 12.0
    local cy = 12.0
    local r = math.max(1.0, (24.0 - sw_vb) * 0.5)
    local circ = 2 * math.pi * r

    local parts: { string } = {
        string.format(
            "<circle cx='%.2f' cy='%.2f' r='%.2f' fill='none' %s stroke-width='%.2f'/>",
            cx, cy, r, Icons.svg_paint(track_col, "stroke", track_alpha), sw_vb
        ),
    }

    if p >= 100 then
        table.insert(
            parts,
            string.format(
                "<circle cx='%.2f' cy='%.2f' r='%.2f' fill='none' %s stroke-width='%.2f'/>",
                cx, cy, r, Icons.svg_paint(fg, "stroke", 1.0), sw_vb
            )
        )
    elseif p > 0 then
        local dash_offset = circ * (1 - p / 100.0)
        table.insert(
            parts,
            string.format(
                "<circle cx='%.2f' cy='%.2f' r='%.2f' fill='none' %s stroke-width='%.2f' stroke-linecap='round' stroke-dasharray='%.3f %.3f' stroke-dashoffset='%.3f' transform='rotate(-90 %.2f %.2f)'/>",
                cx, cy, r, Icons.svg_paint(fg, "stroke", 1.0), sw_vb, circ, circ, dash_offset, cx, cy
            )
        )
    end

    if type(icon_name) == "string" and icon_name ~= "" then
        local body = extract_svg_body(Icons.svg(icon_name, 24, icon_col))
        if body then
            local scale = icon_sz / sz
            local tx = (24.0 - 24.0 * scale) * 0.5
            local ty = (24.0 - 24.0 * scale) * 0.5
            table.insert(
                parts,
                string.format("<g transform='translate(%.2f %.2f) scale(%.4f)'>%s</g>", tx, ty, scale, body)
            )
        end
    end

    local svg = string.format(
        "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 24 24'>%s</svg>",
        sz, sz, table.concat(parts)
    )
    return cache_put(key, svg)
end

function Charts.ring_gauge(size: number, pct: number, opts: RingGaugeOpts?)
    local sz = math.max(10, math.floor((size or 24) + 0.5))
    local center_text = opts and opts.center_text
    local has_text = type(center_text) == "string" and center_text ~= ""
    local img = Zenith.Image({
        id = if opts and not has_text then opts.id else nil,
        width = sz,
        height = sz,
        src = Charts.ring_gauge_svg(sz, pct, opts),
    })
    -- Sem position absoluto em Taffy nem fontes no resvg: center_text vai em Zenith.Text abaixo do anel
    if has_text then
        return Zenith.Box({
            id = opts and opts.id,
            direction = "column",
            align_items = "center",
            gap = 2,
            children = {
                img,
                Zenith.Text({
                    text = center_text :: string,
                    font_family = Theme.mono,
                    font_size = Theme.font.caption,
                    color = (opts and opts.icon_color) or Theme.text,
                }),
            },
        })
    end
    return img
end

function Charts.sparkline_svg(w: number, h: number, values: { number }, opts: SparklineOpts?): string
    local W = math.max(8, math.floor((w or 120) + 0.5))
    local H = math.max(8, math.floor((h or 32) + 0.5))
    local stroke = (opts and opts.stroke) or Theme.primary
    local raw_fill_alpha = opts and opts.fill_alpha
    local fill_alpha = clamp(if raw_fill_alpha ~= nil then raw_fill_alpha else 0.28, 0, 1)
    local stroke_w = clamp(tonumber(opts and opts.stroke_w) or 1.8, 0.5, 8)
    local raw_pad = opts and opts.pad
    local pad = clamp(if raw_pad ~= nil then raw_pad else math.max(2, stroke_w + 1.5), 0, math.min(W, H) * 0.4)
    local dots = opts ~= nil and opts.dots == true
    local raw_highlight_last = opts and opts.highlight_last
    local highlight_last = if raw_highlight_last ~= nil then raw_highlight_last else true
    local raw_smooth = opts and opts.smooth
    local smooth = if raw_smooth ~= nil then raw_smooth else true

    local raw_count = if type(values) == "table" then #values else 0
    if raw_count == 0 then
        local empty_key = string.format("spark|empty|%d|%d|%s|%.2f|%.2f", W, H, stroke, stroke_w, pad)
        local hit = svg_cache[empty_key]
        if hit then
            return hit
        end
        local mid_y = H * 0.5
        local x1 = math.min(pad, W * 0.5)
        local x2 = math.max(x1, W - pad)
        local svg = string.format(
            "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'>"
                .. "<line x1='%.2f' y1='%.2f' x2='%.2f' y2='%.2f' %s stroke-width='%.2f' stroke-linecap='round'/>"
                .. "</svg>",
            W, H, W, H, x1, mid_y, x2, mid_y, Icons.svg_paint(stroke, "stroke", 0.20), stroke_w
        )
        return cache_put(empty_key, svg)
    end

    local pts_val: { number } = {}
    if raw_count == 1 then
        local v = tonumber(values[1]) or 0
        if v ~= v then
            v = 0
        end
        pts_val[1] = v
        pts_val[2] = v
    else
        for i = 1, raw_count do
            local v = tonumber(values[i]) or 0
            if v ~= v then
                v = 0
            end
            pts_val[i] = v
        end
    end

    local data_min = pts_val[1]
    local data_max = pts_val[1]
    for i = 2, #pts_val do
        if pts_val[i] < data_min then
            data_min = pts_val[i]
        end
        if pts_val[i] > data_max then
            data_max = pts_val[i]
        end
    end

    local raw_min_v = opts and opts.min_v
    local raw_max_v = opts and opts.max_v
    local lo = if raw_min_v ~= nil then raw_min_v else data_min
    local hi = if raw_max_v ~= nil then raw_max_v else data_max
    local span = hi - lo
    local inner_w = math.max(1, W - pad * 2)
    local inner_h = math.max(1, H - pad * 2)
    local count = #pts_val

    local coords: { { x: number, y: number } } = {}
    local coord_sig: { string } = {}
    for i = 1, count do
        local x = pad + inner_w * ((i - 1) / (count - 1))
        local y: number
        if span <= 0 then
            y = pad + inner_h * 0.5
        else
            local norm = clamp((pts_val[i] - lo) / span, 0, 1)
            y = pad + inner_h * (1 - norm)
        end
        coords[i] = { x = x, y = y }
        coord_sig[i] = string.format("%.1f,%.1f", x, y)
    end

    local key = string.format(
        "spark|%d|%d|%s|%.2f|%.2f|%.2f|%s|%s|%s|%s",
        W, H, stroke, fill_alpha, stroke_w, pad,
        tostring(dots), tostring(highlight_last), tostring(smooth),
        table.concat(coord_sig, ";")
    )
    local hit = svg_cache[key]
    if hit then
        return hit
    end

    local line_parts: { string } = {
        string.format("M %.2f %.2f", coords[1].x, coords[1].y),
    }
    if smooth and count >= 3 then
        for i = 2, count - 1 do
            local cx = coords[i].x
            local cy = coords[i].y
            local mx = (cx + coords[i + 1].x) * 0.5
            local my = (cy + coords[i + 1].y) * 0.5
            table.insert(line_parts, string.format("Q %.2f %.2f %.2f %.2f", cx, cy, mx, my))
        end
        local last = coords[count]
        -- Segmento linear até o ponto final preserva tangente C1 do ponto médio anterior
        table.insert(line_parts, string.format("L %.2f %.2f", last.x, last.y))
    else
        for i = 2, count do
            table.insert(line_parts, string.format("L %.2f %.2f", coords[i].x, coords[i].y))
        end
    end
    local d_line = table.concat(line_parts, " ")

    local svg_parts: { string } = {}
    if fill_alpha > 0.004 then
        local base_y = H - pad
        local d_area = string.format("%s L %.2f %.2f L %.2f %.2f Z", d_line, coords[count].x, base_y, coords[1].x, base_y)
        table.insert(
            svg_parts,
            string.format(
                "<defs><linearGradient id='sg' x1='0' y1='0' x2='0' y2='1'><stop offset='0%%' %s/><stop offset='100%%' %s/></linearGradient></defs>",
                stop_paint(stroke, fill_alpha),
                stop_paint(stroke, 0)
            )
        )
        table.insert(svg_parts, string.format("<path d='%s' fill='url(#sg)'/>", d_area))
    end

    table.insert(
        svg_parts,
        string.format(
            "<path d='%s' fill='none' %s stroke-width='%.2f' stroke-linecap='round' stroke-linejoin='round'/>",
            d_line, Icons.svg_paint(stroke, "stroke", 1.0), stroke_w
        )
    )

    local dot_fill = Icons.svg_paint(stroke, "fill", 1.0)
    if dots then
        local limit = if highlight_last then count - 1 else count
        for i = 1, limit do
            table.insert(
                svg_parts,
                string.format("<circle cx='%.2f' cy='%.2f' r='2.2' %s/>", coords[i].x, coords[i].y, dot_fill)
            )
        end
    end
    if highlight_last then
        local last = coords[count]
        table.insert(
            svg_parts,
            string.format("<circle cx='%.2f' cy='%.2f' r='3.0' %s/>", last.x, last.y, dot_fill)
        )
    end

    local svg = string.format(
        "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'>%s</svg>",
        W, H, W, H, table.concat(svg_parts)
    )
    return cache_put(key, svg)
end

function Charts.sparkline(w: number, h: number, values: { number }, opts: SparklineOpts?)
    local W = math.max(8, math.floor((w or 120) + 0.5))
    local H = math.max(8, math.floor((h or 32) + 0.5))
    return Zenith.Image({
        id = opts and opts.id,
        width = W,
        height = H,
        src = Charts.sparkline_svg(W, H, values, opts),
    })
end

function Charts.range_bar_svg(
    w: number,
    h: number,
    low: number,
    high: number,
    global_min: number,
    global_max: number,
    opts: RangeBarOpts?
): string
    local W = math.max(8, math.floor((w or 72) + 0.5))
    local H = math.max(2, math.floor((h or 6) + 0.5))
    local low_col = (opts and opts.low_color) or Theme.secondary
    local high_col = (opts and opts.high_color) or Theme.warning
    local track_col = (opts and opts.track_color) or Theme.outline
    local raw_track_alpha = opts and opts.track_alpha
    local track_alpha = clamp(if raw_track_alpha ~= nil then raw_track_alpha else 0.22, 0, 1)

    local gmin = tonumber(global_min) or 0
    local gmax = tonumber(global_max) or 0
    local lo = tonumber(low) or gmin
    local hi = tonumber(high) or gmax
    if lo > hi then
        lo, hi = hi, lo
    end

    local sx: number
    local sw: number
    if gmax <= gmin then
        sx = 0
        sw = W
    else
        local span = gmax - gmin
        local t0 = clamp((lo - gmin) / span, 0, 1)
        local t1 = clamp((hi - gmin) / span, 0, 1)
        sx = t0 * W
        sw = (t1 - t0) * W
        local min_w = math.min(W, H)
        if sw < min_w then
            sw = min_w
        end
        if sx + sw > W then
            sx = math.max(0, W - sw)
        end
    end

    local key = string.format(
        "range|%d|%d|%.1f|%.1f|%s|%s|%s|%.2f",
        W, H, sx, sw, low_col, high_col, track_col, track_alpha
    )
    local hit = svg_cache[key]
    if hit then
        return hit
    end

    local r = H * 0.5
    local svg = string.format(
        "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'>"
            .. "<defs><linearGradient id='rg' x1='0' y1='0' x2='1' y2='0'><stop offset='0%%' %s/><stop offset='100%%' %s/></linearGradient></defs>"
            .. "<rect x='0' y='0' width='%d' height='%d' rx='%.2f' %s/>"
            .. "<rect x='%.2f' y='0' width='%.2f' height='%d' rx='%.2f' fill='url(#rg)'/>"
            .. "</svg>",
        W, H, W, H,
        stop_paint(low_col, 1.0),
        stop_paint(high_col, 1.0),
        W, H, r, Icons.svg_paint(track_col, "fill", track_alpha),
        sx, sw, H, r
    )
    return cache_put(key, svg)
end

function Charts.range_bar(
    w: number,
    h: number,
    low: number,
    high: number,
    global_min: number,
    global_max: number,
    opts: RangeBarOpts?
)
    local W = math.max(8, math.floor((w or 72) + 0.5))
    local H = math.max(2, math.floor((h or 6) + 0.5))
    return Zenith.Image({
        id = opts and opts.id,
        width = W,
        height = H,
        src = Charts.range_bar_svg(W, H, low, high, global_min, global_max, opts),
    })
end

function Charts.waveform_svg(w: number, h: number, seed: string, progress: number, opts: WaveformOpts?): string
    local W = math.max(16, math.floor((w or 240) + 0.5))
    local H = math.max(8, math.floor((h or 22) + 0.5))
    local safe_seed = tostring(seed or "")
    local p = math.floor(clamp(tonumber(progress) or 0, 0, 1) * 50 + 0.5) / 50

    local max_bars = math.max(1, math.floor(W / 2))
    local bars = math.floor(clamp(tonumber(opts and opts.bars) or 42, 1, max_bars) + 0.5)
    local slot = W / bars
    local default_bw = math.min(3.0, math.max(1.5, slot * 0.5))
    local bar_w = clamp(tonumber(opts and opts.bar_w) or default_bw, 1.0, slot)

    local played_col = (opts and opts.played_color) or Theme.primary
    local idle_col = (opts and opts.idle_color) or Theme.surface_container_high
    local raw_idle_alpha = opts and opts.idle_alpha
    local idle_alpha = clamp(if raw_idle_alpha ~= nil then raw_idle_alpha else 0.85, 0, 1)

    local sh = seed_hash(safe_seed)
    local key = string.format(
        "wave|%d|%d|%d:%d|%.2f|%d|%.2f|%s|%s|%.2f",
        W, H, sh, #safe_seed, p, bars, bar_w, played_col, idle_col, idle_alpha
    )
    local hit = svg_cache[key]
    if hit then
        return hit
    end

    local played_paint = Icons.svg_paint(played_col, "fill", 1.0)
    local idle_paint = Icons.svg_paint(idle_col, "fill", idle_alpha)
    local rx = math.min(1.5, bar_w * 0.5)
    local step = if bars > 1 then (W - bar_w) / (bars - 1) else 0
    local state = sh
    local parts: { string } = {}

    for i = 1, bars do
        local r: number
        state, r = next_rand(state)
        local env = 0.5 + 0.5 * math.sin(i * 0.45)
        local amp = 0.22 + 0.70 * (0.65 * r + 0.35 * env)
        local bh = H * amp
        local y = (H - bh) * 0.5
        local x = if bars > 1 then (i - 1) * step else (W - bar_w) * 0.5
        local paint = if (i / bars) <= p then played_paint else idle_paint
        table.insert(
            parts,
            string.format("<rect x='%.2f' y='%.2f' width='%.2f' height='%.2f' rx='%.2f' %s/>", x, y, bar_w, bh, rx, paint)
        )
    end

    local svg = string.format(
        "<svg xmlns='http://www.w3.org/2000/svg' width='%d' height='%d' viewBox='0 0 %d %d'>%s</svg>",
        W, H, W, H, table.concat(parts)
    )
    return cache_put(key, svg)
end

function Charts.waveform(w: number, h: number, seed: string, progress: number, opts: WaveformOpts?)
    local W = math.max(16, math.floor((w or 240) + 0.5))
    local H = math.max(8, math.floor((h or 22) + 0.5))
    return Zenith.Image({
        id = opts and opts.id,
        width = W,
        height = H,
        src = Charts.waveform_svg(W, H, seed, progress, opts),
    })
end

function Charts.keycap(keys: string, opts: KeycapOpts?)
    local accent = opts ~= nil and opts.accent == true
    local font_sz = math.max(Theme.font.caption, tonumber(opts and opts.size) or Theme.font.caption)
    return Zenith.Box({
        id = opts and opts.id,
        direction = "row",
        justify_content = "center",
        align_items = "center",
        padding = { horizontal = 5, vertical = 1 },
        border_radius = Theme.radius.xs,
        border_width = 1,
        background = if accent then Theme.primary_container else Theme.surface_container_high,
        border_color = if accent then Theme.alpha(Theme.primary, 0.45) else Theme.border,
        children = {
            Zenith.Text({
                text = tostring(keys or ""),
                font_family = Theme.mono,
                font_size = font_sz,
                font_weight = "semibold",
                color = if accent then Theme.primary else Theme.text,
            }),
        },
    })
end

return Charts
