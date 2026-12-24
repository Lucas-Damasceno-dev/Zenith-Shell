--!strict
-- Zenith Desktop Shell — Tema: papéis de cor, escalas de design e utilidades
--
-- Fonte da paleta (appearance.palette):
--   "zenith"     (padrão) Matte Velvet Dinâmico (temperatura + Sóbrio↔Vivo do wallpaper, Anti-VGA no claro)
--   "matugen"    cores diretas do wallpaper via Matugen M3, na variante de appearance.darkMode;
--   "catppuccin" Mocha/Latte embutidos (mesma família do Stylix do sistema).
-- Se o engine não entregar a variante pedida (colors.json só de um modo, engine antigo), a paleta
-- embutida do modo pedido assume: nunca misturar texto de uma paleta com fundo de outra.
--
-- Papéis (todo widget/overlay/página usa SÓ estes nomes):
--   background                 fundo de janelas (overlays, Configurações)
--   surface                    fundo da barra / ilhas / controles inativos
--   surface_container_low      painéis laterais e áreas de amostra
--   surface_variant            cartões (seções, itens de lista, botões de overlay)
--   surface_container_high     elevação extra (trilhos de medidor, chips em cartões)
--   primary / on_primary       destaque e texto sobre destaque
--   primary_container          seleção: destaque translúcido (mesmo tom em qualquer paleta)
--   hover                      véu sob o cursor para elementos de fundo transparente
--   text / text_muted          texto principal / secundário
--   border / outline           divisórias sutis / contornos fortes
--   error / warning / success  estados
--
-- Os campos são recalculados no MESMO objeto quando appearance.* muda: quem importou o módulo
-- enxerga a paleta nova no próximo render, sem hot-reload.

local Store = Zenith.import("core/store")

type Palette = { [string]: string }

-- Catppuccin Mocha (escuro) e Latte (claro) já mapeados nos papéis acima
local BUILTIN: { [string]: Palette } = {
    dark = {
        background = "#181825",
        surface = "#181825",
        surface_container_low = "#1e1e2e",
        surface_variant = "#262637",
        surface_container_high = "#313244",
        primary = "#cba6f7",
        on_primary = "#11111b",
        secondary = "#b4befe",
        tertiary = "#f5c2e7",
        text = "#cdd6f4",
        text_muted = "#a6adc8",
        border = "#45475a",
        outline = "#6c7086",
        error = "#f38ba8",
        warning = "#f9e2af",
        success = "#a6e3a1",
        specular_base = "#ffffff",
    },
    light = {
        background = "#eff1f5",
        surface = "#eff1f5",
        surface_container_low = "#e6e9ef",
        surface_variant = "#e1e4eb",
        surface_container_high = "#dce0e8",
        primary = "#8839ef",
        on_primary = "#eff1f5",
        secondary = "#6a80fd",
        tertiary = "#e44fbc",
        text = "#4c4f69",
        text_muted = "#51576d",
        border = "#7c7f93",
        outline = "#6c6f85",
        error = "#d20f39",
        warning = "#8c5600",
        success = "#1e6e18",
        specular_base = "#ffffff",
    },
}

-- Destaques nomeados (appearance.accentColor = nome): tom Mocha no escuro, Latte no claro, então o
-- destaque continua harmônico ao trocar de modo
local ACCENTS: { { name: string, label: string, dark: string, light: string } } = {
    { name = "mauve", label = "Malva", dark = "#cba6f7", light = "#8839ef" },
    { name = "lavender", label = "Lavanda", dark = "#b4befe", light = "#6a80fd" },
    { name = "blue", label = "Azul", dark = "#89b4fa", light = "#1e66f5" },
    { name = "sapphire", label = "Safira", dark = "#74c7ec", light = "#1e98ac" },
    { name = "teal", label = "Turquesa", dark = "#94e2d5", light = "#179299" },
    { name = "green", label = "Verde", dark = "#a6e3a1", light = "#3f9e2b" },
    { name = "yellow", label = "Amarelo", dark = "#f9e2af", light = "#c27b19" },
    { name = "peach", label = "Pêssego", dark = "#fab387", light = "#ee5a01" },
    { name = "red", label = "Vermelho", dark = "#f38ba8", light = "#d20f39" },
    { name = "pink", label = "Rosa", dark = "#f5c2e7", light = "#e44fbc" },
}

-- Escalas: raio e tipografia únicos para barra, overlays e Configurações
-- popup: raio da moldura dos overlays (Quickshell: radius 18 nos popups)
local RADIUS = { xs = 4, sm = 6, md = 8, lg = 12, xl = 16, popup = 18, full = 999 }
local FONT = { caption = 10, label = 11, body = 12, title = 14, headline = 16, display = 20 }
-- Espaçamento (densidade "compacta e arejada"): só estes valores em gap/padding de componentes novos
local SPACE = { xxs = 2, xs = 4, sm = 8, md = 12, lg = 16, xl = 24 }
-- Controles (botões, chips, campos): altura e raio únicos
local CONTROL = { height = 32, height_sm = 26, radius = 8 }
-- Tipografia: sans proporcional (appearance.fontUI, padrão Inter) no texto; mono para números,
-- relógio e código — dígitos de largura igual + `width_template` = valores que não dançam.
-- Os ícones Nerd Font vêm por fallback da própria mono (glifos de uso privado).
local MONO = "JetBrainsMono Nerd Font"
-- Abaixo desta saturação (HSL) o destaque do Matugen é "cinza": wallpaper monocromático gera
-- primary = #ffffff e a seleção some. Estados ativos precisam de cor: cai num destaque Catppuccin.
local MIN_ACCENT_SATURATION = 0.25
-- Cor-irmã de cada destaque (gradientes "aurora": destaque → irmã, vizinhas na roda cromática)
local COMPANION: { [string]: string } = {
    mauve = "pink", lavender = "mauve", blue = "lavender", sapphire = "blue", teal = "sapphire",
    green = "teal", yellow = "peach", peach = "red", red = "pink", pink = "mauve",
}
local FALLBACK_ACCENT = "mauve"

local function channels(color: string): (number?, number?, number?)
    if type(color) ~= "string" or string.sub(color, 1, 1) ~= "#" or #color < 7 then
        return nil
    end
    local r = tonumber(string.sub(color, 2, 3), 16)
    local g = tonumber(string.sub(color, 4, 5), 16)
    local b = tonumber(string.sub(color, 6, 7), 16)
    if not r or not g or not b then
        return nil
    end
    return r, g, b
end

-- Luminância relativa (WCAG) de "#rrggbb[aa]"; -1 quando não é hex
local function luminance(color: string): number
    local r, g, b = channels(color)
    if not r or not g or not b then
        return -1
    end
    local function lin(c: number): number
        local s = c / 255
        return if s <= 0.03928 then s / 12.92 else ((s + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
end

-- Razão de contraste WCAG 2.1 ((L1 + 0.05) / (L2 + 0.05)) entre duas cores hex; 1.0 se inválido
local function contrast(a: string, b: string): number
    local l1 = luminance(a)
    local l2 = luminance(b)
    if l1 < 0 or l2 < 0 then
        return 1.0
    end
    local lighter = math.max(l1, l2)
    local darker = math.min(l1, l2)
    return (lighter + 0.05) / (darker + 0.05)
end

local function alpha(color: string, alpha_val: number): string
    local r, g, b = channels(color)
    if not r or not g or not b then
        return color
    end
    local a = if alpha_val <= 1.0 then math.floor(alpha_val * 255 + 0.5) else math.floor(alpha_val)
    return string.format("#%02x%02x%02x%02x", r, g, b, math.max(0, math.min(255, a)))
end

-- Saturação HSL (0–1) de "#rrggbb[aa]"; 0 quando não é hex
local function saturation(color: string): number
    local r, g, b = channels(color)
    if not r or not g or not b then
        return 0
    end
    local mx = math.max(r, g, b) / 255
    local mn = math.min(r, g, b) / 255
    local l = (mx + mn) / 2
    if mx == mn then
        return 0
    end
    local d = mx - mn
    return if l > 0.5 then d / (2 - mx - mn) else d / (mx + mn)
end

local function is_hex(v: any): boolean
    return type(v) == "string" and channels(v) ~= nil
end

local function rgb_to_hsl(color: string): (number, number, number)
    local r0, g0, b0 = channels(color)
    if not r0 or not g0 or not b0 then
        return 216, 0, 0.5
    end
    local r, g, b = r0 / 255, g0 / 255, b0 / 255
    local mx = math.max(r, g, b)
    local mn = math.min(r, g, b)
    local l = (mx + mn) / 2
    if mx == mn then
        return 216, 0, l
    end
    local d = mx - mn
    local s = if l > 0.5 then d / (2 - mx - mn) else d / (mx + mn)
    local h = 0
    if mx == r then
        h = (g - b) / d + (if g < b then 6 else 0)
    elseif mx == g then
        h = (b - r) / d + 2
    else
        h = (r - g) / d + 4
    end
    return h * 60, s, l
end

local function hsl_to_hex(h: number, s: number, l: number): string
    h = ((h % 360) + 360) % 360
    s = math.max(0, math.min(1, s))
    l = math.max(0, math.min(1, l))
    local c = (1 - math.abs(2 * l - 1)) * s
    local x = c * (1 - math.abs((h / 60) % 2 - 1))
    local m = l - c / 2
    local r1, g1, b1 = 0, 0, 0
    if h < 60 then
        r1, g1, b1 = c, x, 0
    elseif h < 120 then
        r1, g1, b1 = x, c, 0
    elseif h < 180 then
        r1, g1, b1 = 0, c, x
    elseif h < 240 then
        r1, g1, b1 = 0, x, c
    elseif h < 300 then
        r1, g1, b1 = x, 0, c
    else
        r1, g1, b1 = c, 0, x
    end
    local function ch(v: number): number
        return math.max(0, math.min(255, math.floor((v + m) * 255 + 0.5)))
    end
    return string.format("#%02x%02x%02x", ch(r1), ch(g1), ch(b1))
end

local function lerp(a: number, b: number, t: number): number
    return a + (b - a) * math.max(0, math.min(1, t))
end

-- Motor Matte Velvet Dinâmico (temperatura contínua pelo matiz + Sóbrio↔Vivo pela saturação do wallpaper)
-- No Claro, trava o teto de luminosidade em L <= 0.862 (proteção Anti-VGA contra estouro de branco).
local function derive_zenith_palette(seed_hex: string?, dark: boolean, tone_mode: string?): (Palette, number, number)
    local h, s = 216, 0.24
    if type(seed_hex) == "string" then
        local sh, ss = rgb_to_hsl(seed_hex)
        if ss >= 0.08 then
            h, s = sh, ss
        end
    end

    local mode = tostring(tone_mode or "auto")
    local vibrancy: number
    if mode == "sober" then
        vibrancy = 0.0
    elseif mode == "vibrant" then
        vibrancy = 1.0
    else
        vibrancy = math.max(0, math.min(1, (s - 0.22) / 0.48))
    end

    local function mix_hex(a: string, b: string, t: number): string
        local ar, ag, ab = channels(a)
        local br, bg, bb = channels(b)
        if not ar or not ag or not ab or not br or not bg or not bb then
            return a
        end
        local k = math.max(0, math.min(1, t))
        return string.format(
            "#%02x%02x%02x",
            math.floor(ar + (br - ar) * k + 0.5),
            math.floor(ag + (bg - ag) * k + 0.5),
            math.floor(ab + (bb - ab) * k + 0.5)
        )
    end

    if dark then
        local ts = lerp(0.055, 0.175, vibrancy)
        local pri_s = lerp(0.36, math.max(0.62, math.min(0.86, s)), vibrancy)
        local primary = hsl_to_hex(h, pri_s, lerp(0.66, 0.69, vibrancy))
        local on_pri = hsl_to_hex(h, ts, 0.08)
        return {
            background = hsl_to_hex(h, ts, 0.082),
            surface = hsl_to_hex(h, ts, 0.122),
            surface_container_low = hsl_to_hex(h, ts, 0.100),
            surface_variant = hsl_to_hex(h, ts, 0.162),
            surface_container_high = hsl_to_hex(h, ts, 0.208),
            primary = primary,
            on_primary = on_pri,
            secondary = hsl_to_hex((h + 26) % 360, lerp(0.30, math.min(0.74, pri_s), vibrancy), 0.70),
            tertiary = hsl_to_hex((h + 52) % 360, lerp(0.28, math.min(0.70, pri_s), vibrancy), 0.72),
            text = hsl_to_hex(h, lerp(0.05, 0.13, vibrancy), 0.91),
            text_muted = hsl_to_hex(h, lerp(0.06, 0.15, vibrancy), 0.63),
            border = hsl_to_hex(h, ts, 0.27),
            outline = hsl_to_hex(h, ts, 0.42),
            error = mix_hex("#cf6f7c", "#ff6b81", vibrancy),
            warning = mix_hex("#cfa669", "#f5b963", vibrancy),
            success = mix_hex("#68b892", "#5ce0a8", vibrancy),
            specular_base = BUILTIN.dark.specular_base,
        }, vibrancy, h
    end

    local ts = lerp(0.050, 0.165, vibrancy)
    local pri_s = lerp(0.36, math.max(0.60, math.min(0.82, s)), vibrancy)
    local primary = hsl_to_hex(h, pri_s, lerp(0.36, 0.39, vibrancy))
    local on_pri = hsl_to_hex(h, ts, 0.94)
    return {
        background = hsl_to_hex(h, ts, 0.818),
        surface = hsl_to_hex(h, ts, 0.862),
        surface_container_low = hsl_to_hex(h, ts, 0.795),
        surface_variant = hsl_to_hex(h, ts, 0.765),
        surface_container_high = hsl_to_hex(h, ts, 0.715),
        primary = primary,
        on_primary = on_pri,
        secondary = hsl_to_hex((h + 24) % 360, lerp(0.28, math.min(0.68, pri_s), vibrancy), 0.36),
        tertiary = hsl_to_hex((h + 48) % 360, lerp(0.26, math.min(0.64, pri_s), vibrancy), 0.38),
        text = hsl_to_hex(h, lerp(0.08, 0.18, vibrancy), 0.13),
        text_muted = hsl_to_hex(h, lerp(0.08, 0.17, vibrancy), 0.34),
        border = hsl_to_hex(h, ts, 0.56),
        outline = hsl_to_hex(h, ts, 0.46),
        error = mix_hex("#a13548", "#bd203d", vibrancy),
        warning = mix_hex("#8f5d1a", "#9c5705", vibrancy),
        success = mix_hex("#2c7351", "#167a47", vibrancy),
        specular_base = BUILTIN.light.specular_base,
    }, vibrancy, h
end

local function matugen_seed(dark: boolean): string?
    local ok, t = pcall(function(): any
        local fn = (Zenith :: any).Theme
        return if type(fn) == "function" then fn(if dark then "dark" else "light") else nil
    end)
    if not ok or type(t) ~= "table" then
        return nil
    end
    if is_hex(t.primary) and saturation(t.primary) >= 0.08 then
        return t.primary
    end
    if is_hex(t.tertiary) and saturation(t.tertiary) >= 0.08 then
        return t.tertiary
    end
    if is_hex(t.secondary) and saturation(t.secondary) >= 0.08 then
        return t.secondary
    end
    return if is_hex(t.primary) then t.primary else nil
end

-- Paleta do Matugen nos papéis da shell; nil se o engine não entregou a variante do modo pedido
local function from_engine(dark: boolean): Palette?
    local ok, t = pcall(function(): any
        local fn = (Zenith :: any).Theme
        return if type(fn) == "function" then fn(if dark then "dark" else "light") else nil
    end)
    if not ok or type(t) ~= "table" or not is_hex(t.background) or not is_hex(t.on_surface) then
        return nil
    end
    -- Variante errada (engine antigo ignora o argumento): fundo claro com modo escuro e vice-versa
    if (luminance(t.background) < 0.4) ~= dark then
        return nil
    end
    local base = BUILTIN[if dark then "dark" else "light"]
    local function role(key: string, fallback: string): string
        local v = t[key]
        return if is_hex(v) then v else fallback
    end
    return {
        background = role("background", base.background),
        surface = role("surface", base.surface),
        surface_container_low = role("surface_container_low", base.surface_container_low),
        surface_variant = role("surface_container", base.surface_variant),
        surface_container_high = role("surface_container_high", base.surface_container_high),
        primary = role("primary", base.primary),
        on_primary = role("on_primary", base.on_primary),
        secondary = role("secondary", base.secondary),
        tertiary = role("tertiary", base.tertiary),
        text = role("on_surface", base.text),
        text_muted = role("on_surface_variant", base.text_muted),
        border = role("outline_variant", base.border),
        outline = role("outline", base.outline),
        error = role("error", base.error),
        -- base16 do Matugen não tem semântica de estado estável: verde/amarelo vêm da paleta embutida
        warning = base.warning,
        success = base.success,
    }
end

local Theme: any = {
    radius = RADIUS,
    font = FONT,
    space = SPACE,
    control = CONTROL,
    mono = MONO,
    display_font = "Inter Display",
    is_dark = true,
    accent_fallback = false,
    surface_style = "matte_velvet",
    tone_vibrancy = 0.0,
    tone_hue = 216,
    glass_opacity = 0.78,
    border_opacity = 0.35,
    reduced_motion = false,
    low_power = false,
}

local ROLE_KEYS = {
    "background", "surface", "surface_container_low", "surface_variant", "surface_container_high",
    "primary", "on_primary", "primary_container", "secondary", "tertiary",
    "text", "text_muted", "border", "outline", "error", "warning", "success",
}

-- Resolve a paleta conforme appearance.* e grava os papéis neste mesmo objeto
function Theme.refresh()
    local dark = Store.get("appearance.darkMode", true) ~= false
    local source = Store.get("appearance.palette", "zenith")
    local tone_mode = tostring(Store.get("appearance.tone", "auto") or "auto")
    local palette: Palette

    if source == "zenith" then
        local seed = matugen_seed(dark)
        local derived, vib, hue = derive_zenith_palette(seed, dark, tone_mode)
        palette = derived
        Theme.source = "zenith"
        Theme.tone_vibrancy = vib
        Theme.tone_hue = hue
    else
        local engine_palette = if source ~= "catppuccin" then from_engine(dark) else nil
        palette = engine_palette or BUILTIN[if dark then "dark" else "light"]
        Theme.source = if engine_palette then "matugen" else "catppuccin"
        local h0, s0 = rgb_to_hsl(palette.primary)
        Theme.tone_hue = h0
        Theme.tone_vibrancy = math.max(0, math.min(1, (s0 - 0.22) / 0.48))
    end

    local raw_surface = Store.get("appearance.surface_style", nil)
    if raw_surface == "matte_velvet" or raw_surface == "glass" then
        Theme.surface_style = raw_surface
    else
        Theme.surface_style = if Theme.source == "zenith" then "matte_velvet" else "glass"
    end

    for _, key in ipairs(ROLE_KEYS) do
        Theme[key] = palette[key]
    end
    Theme.is_dark = dark

    local font_ui = Store.get("appearance.fontUI", "Inter")
    local font_str = if type(font_ui) == "string" and font_ui ~= "" then font_ui else "Inter"
    Theme.display_font = if font_str == "Inter" then "Inter Display" else font_str

    local accent_name: string? = nil
    -- appearance.accentColor: "auto" segue a paleta; nome (ACCENTS) ou hex sobrescreve o destaque
    -- (texto sobre ele escolhido por contraste)
    local accent = Store.get("appearance.accentColor", "auto")
    -- "auto" com paleta dessaturada: o destaque vira o tom Catppuccin (o resto segue o wallpaper)
    Theme.accent_fallback = false
    if (accent == "auto" or accent == nil) and saturation(Theme.primary) < MIN_ACCENT_SATURATION then
        accent = FALLBACK_ACCENT
        Theme.accent_fallback = true
    end
    for _, a in ipairs(ACCENTS) do
        if a.name == accent then
            accent_name = a.name
            accent = if dark then a.dark else a.light
        end
    end
    if is_hex(accent) then
        Theme.primary = accent
        local c_dark = contrast(accent, BUILTIN.dark.on_primary)
        local c_light = contrast(accent, BUILTIN.light.on_primary)
        Theme.on_primary = if c_dark >= c_light then BUILTIN.dark.on_primary else BUILTIN.light.on_primary
    end
    -- Seleção: véu do destaque forte o bastante para ler "ativo" num relance (era 0.16/0.14)
    Theme.primary_container = alpha(Theme.primary, if dark then 0.22 else 0.18)
    Theme.hover = alpha(Theme.text, if dark then 0.08 else 0.07)
    -- Cor-irmã do destaque: nomeado → vizinho na roda (COMPANION); senão o terciário da paleta quando
    -- tem cor; em último caso o próprio destaque (gradiente vira tom sobre tom)
    local companion = Theme.primary
    if accent_name and COMPANION[accent_name] then
        for _, a in ipairs(ACCENTS) do
            if a.name == COMPANION[accent_name] then
                companion = if dark then a.dark else a.light
            end
        end
    elseif is_hex(Theme.tertiary) and saturation(Theme.tertiary) >= MIN_ACCENT_SATURATION then
        companion = Theme.tertiary
    end
    Theme.accent_companion = companion
    -- Contorno sutil de controles e cartões (botões, toggles, seções). No claro mais forte: a fronteira
    -- continua legível (o fundo do controle também o separa do fundo da janela)
    Theme.hairline = alpha(Theme.outline, if dark then 0.18 else 0.35)
    -- Risco especular de 1 px no topo de superfícies: em Matte Velvet claro respeita teto Anti-VGA (sem #ffffff)
    local is_velvet = Theme.surface_style == "matte_velvet"
    if is_velvet and not dark then
        Theme.specular = alpha(Theme.surface, 0.25)
    else
        Theme.specular = alpha(BUILTIN.light.specular_base, if is_velvet then 0.06 elseif dark then 0.14 else 0.72)
    end
    local low_power = Store.get("appearance.low_power", false) == true
    local reduced_motion = Store.get("appearance.reduced_motion", false) == true
    local raw_glass = tonumber(Store.get("appearance.glass_opacity", 0.78)) or 0.78
    local raw_border = tonumber(Store.get("appearance.border_opacity", 0.35)) or 0.35
    Theme.low_power = low_power
    Theme.reduced_motion = reduced_motion
    Theme.glass_opacity = if low_power then 1.0 else math.max(0.2, math.min(1.0, raw_glass))
    Theme.border_opacity = math.max(0.0, math.min(1.0, raw_border))
    -- Anel de foco do teclado e cor primária para engine (dock/overlays): direto no Storage, sem notificar ouvintes
    local storage = (Zenith :: any).Storage
    if storage and type(storage.set) == "function" then
        pcall(storage.set, "ephemeral:theme.focus", Theme.primary)
        pcall(storage.set, "ephemeral:theme.primary", Theme.primary)
    end
end

-- Cor configurável: hex direto ou nome de destaque (tom do modo atual); senão `fallback`
function Theme.resolve(value: any, fallback: string): string
    if is_hex(value) then
        return value
    end
    for _, a in ipairs(ACCENTS) do
        if a.name == value then
            return if Theme.is_dark then a.dark else a.light
        end
    end
    return fallback
end

function Theme.get(name: string, fallback: string?): string
    local val = Theme[name]
    if type(val) == "string" then
        return val
    end
    return fallback or Theme.text
end

function Theme.alpha(color: string, alpha_val: number): string
    return alpha(color, alpha_val)
end

function Theme.luminance(color: string): number
    return luminance(color)
end

function Theme.contrast(a: string, b: string): number
    return contrast(a, b)
end

-- Gradientes da linguagem visual ("aurora"): `Zenith.Box{ background = fallback, gradient = Theme.gradient(k) }`
--   accent         destaque → irmã (preenchimentos fortes: pílula ativa, medidores)
--   soft           véu translúcido do destaque → irmã (seleção, botões ativos)
--   sheen          brilho suave para blocos de ícone/títulos
--   glass          vidro iluminado de cima (moldura de overlays)
--   radial_ambient brilho radial ambiente centrado no destaque
function Theme.radial_gradient(
    color: string,
    peak_alpha: number?,
    cx: number?,
    cy: number?,
    radius: number?
): { kind: "radial", from: string, to: string, cx: number, cy: number, radius: number }
    return {
        kind = "radial" :: "radial",
        from = alpha(color, peak_alpha or (if Theme.is_dark then 0.24 else 0.16)),
        to = alpha(color, 0),
        cx = cx or 0.25,
        cy = cy or 0.0,
        radius = radius or 0.9,
    }
end

function Theme.gradient(kind: string): { from: string, to: string, angle: number?, kind: ("linear" | "radial")?, cx: number?, cy: number?, radius: number? }
    local dark = Theme.is_dark
    local velvet = Theme.surface_style == "matte_velvet"
    if kind == "accent" then
        local to_c = if velvet then Theme.primary else Theme.accent_companion
        return { from = Theme.primary, to = to_c, angle = 135 }
    elseif kind == "soft" then
        if velvet then
            local c = alpha(Theme.primary, if dark then 0.22 else 0.16)
            return { from = c, to = c, angle = 135 }
        end
        return { from = alpha(Theme.primary, if dark then 0.30 else 0.22), to = alpha(Theme.accent_companion, if dark then 0.12 else 0.10), angle = 135 }
    elseif kind == "control" then
        if velvet then
            return { from = Theme.surface_variant, to = Theme.surface_variant, angle = 90 }
        end
        return { from = Theme.surface_container_high, to = Theme.surface_variant, angle = 90 }
    elseif kind == "sheen" then
        if velvet then
            local c = alpha(Theme.primary, if dark then 0.18 else 0.14)
            return { from = c, to = c, angle = 135 }
        end
        return { from = alpha(Theme.primary, if dark then 0.30 else 0.20), to = alpha(Theme.accent_companion, 0.08), angle = 135 }
    elseif kind == "radial_ambient" then
        return Theme.radial_gradient(Theme.primary)
    else -- glass
        if Theme.low_power or velvet then
            return {
                from = Theme.background,
                to = Theme.background,
                angle = 90,
            }
        end
        local g_op = Theme.glass_opacity or (if dark then 0.72 else 0.86)
        return {
            from = alpha(Theme.surface_container_high, math.min(1.0, g_op + 0.04)),
            to = alpha(Theme.surface_container_low, math.max(0.2, g_op - 0.06)),
            angle = 90,
        }
    end
end

-- Mistura opaca de duas cores hex ("#rrggbb"): t = 0 → a, t = 1 → b (fundos tingidos, sem alfa)
function Theme.mix(a: string, b: string, t: number): string
    local ar, ag, ab = channels(a)
    local br, bg, bb = channels(b)
    if not ar or not ag or not ab or not br or not bg or not bb then
        return a
    end
    local k = math.max(0, math.min(1, t))
    local function m(x: number, y: number): number
        return math.floor(x + (y - x) * k + 0.5)
    end
    return string.format("#%02x%02x%02x", m(ar, br), m(ag, bg), m(ab, bb))
end

-- Aurora só quando a cor efetiva é o destaque (mudo/aviso/erro ficam chapados)
function Theme.gradient_for(color: string): { from: string, to: string, angle: number }?
    return if color == Theme.primary then Theme.gradient("accent") else nil
end

-- Brilho do destaque (sombra colorida sem deslocamento): só em pontos focais (custo no SHM)
function Theme.glow(color: string?, strength: number?): { color: string, blur: number, offset_y: number }
    return { color = alpha(color or Theme.primary, strength or 0.45), blur = 10, offset_y = 0 }
end

-- Saturação HSL (0–1): usada para decidir se a paleta tem cor de destaque
function Theme.saturation(color: string): number
    return saturation(color)
end

-- Exposição do motor Matte Velvet Dinâmico (para prévias e testes determinísticos)
function Theme.derive_zenith(seed_hex: string?, dark: boolean, tone_mode: string?): (Palette, number, number)
    return derive_zenith_palette(seed_hex, dark, tone_mode)
end

function Theme.glass(opacity: number?): string
    local op = if Theme.low_power then 1.0 else (opacity or Theme.glass_opacity or 0.78)
    return alpha(Theme.surface, op)
end

export type Elevation = {
    background: string,
    border_color: string,
    shadow: { color: string, blur: number, offset_y: number }?,
}

-- 4 níveis de elevação (0–3) para cartões, overlays e seções
function Theme.elevation(level: number): Elevation
    local l = tonumber(level) or 0
    local lvl = math.max(0, math.min(3, math.floor(l + 0.5)))
    if lvl == 0 then
        return {
            background = Theme.background,
            border_color = Theme.alpha(Theme.outline, 0),
            shadow = nil,
        }
    elseif lvl == 1 then
        return {
            background = Theme.surface_container_low,
            border_color = Theme.alpha(Theme.outline, 0.18),
            shadow = nil,
        }
    elseif lvl == 2 then
        return {
            background = Theme.surface_variant,
            border_color = Theme.alpha(Theme.outline, 0.28),
            shadow = nil,
        }
    else
        return {
            background = Theme.surface_container_high,
            border_color = Theme.alpha(Theme.outline, 0.40),
            shadow = {
                color = Theme.alpha("#000000", 0.28),
                blur = 10,
                offset_y = 3,
            },
        }
    end
end

-- Cópia plana dos papéis (amostras na página Aparência, depuração)
function Theme.tokens(): { [string]: string }
    local out: { [string]: string } = {}
    for _, key in ipairs(ROLE_KEYS) do
        out[key] = Theme[key]
    end
    return out
end

-- Paletas embutidas e destaques nomeados (página Aparência)
Theme.builtin = BUILTIN
Theme.accents = ACCENTS

Theme.refresh()
Store.subscribe("appearance", function()
    Theme.refresh()
end)

return Theme
