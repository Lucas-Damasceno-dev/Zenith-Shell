--!strict
-- Zenith Desktop Shell — Página Aparência
-- Modo escuro/claro, fonte da paleta (Matugen/Catppuccin), cor de destaque (nome ou hex) e escalas
-- (texto da barra, interface dos overlays).
-- core/theme assina appearance.*: barra, overlays e esta página mudam na hora, sem hot-reload.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local HyprApply = Zenith.import("core/hypr_apply")

-- Amostra: os papéis do tema em uso, como cartões rotulados com hex em Theme.mono
local SWATCHES = {
    { key = "background", label = "Fundo" },
    { key = "surface_variant", label = "Cartão" },
    { key = "primary", label = "Destaque" },
    { key = "text", label = "Texto" },
    { key = "text_muted", label = "Secundário" },
    { key = "border", label = "Borda" },
    { key = "success", label = "Sucesso" },
    { key = "warning", label = "Atenção" },
    { key = "error", label = "Erro" },
}

local ALL_TOKENS = {
    { key = "background", label = "background" },
    { key = "surface", label = "surface" },
    { key = "surface_container_low", label = "surface_container_low" },
    { key = "surface_variant", label = "surface_variant" },
    { key = "surface_container_high", label = "surface_container_high" },
    { key = "primary", label = "primary" },
    { key = "on_primary", label = "on_primary" },
    { key = "primary_container", label = "primary_container" },
    { key = "secondary", label = "secondary" },
    { key = "tertiary", label = "tertiary" },
    { key = "text", label = "text" },
    { key = "text_muted", label = "text_muted" },
    { key = "border", label = "border" },
    { key = "outline", label = "outline" },
    { key = "error", label = "error" },
    { key = "warning", label = "warning" },
    { key = "success", label = "success" },
}

local function accent_display_name(accent: any): string
    if accent == nil or accent == "" or accent == "auto" then
        return "Automático"
    end
    local s = tostring(accent)
    for _, a in ipairs(Theme.accents) do
        if a.name == s then
            return a.label
        end
    end
    return s
end

local function wcag_grade(ratio: number): (string, string)
    if ratio >= 7.0 then
        return "AAA", Theme.success
    elseif ratio >= 4.5 then
        return "AA", Theme.success
    elseif ratio >= 3.0 then
        return "AA grande", Theme.warning
    end
    return "Baixo", Theme.error
end

local function swatch(key: string, label: string)
    local hex = Theme.get(key)
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = Theme.space.sm,
        flex_grow = 1,
        flex_basis = 0,
        min_width = 0,
        padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Box({
                width = 20,
                height = 20,
                background = hex,
                border_width = 1,
                border_color = Theme.outline,
                border_radius = Theme.radius.full,
                flex_shrink = 0,
            }),
            Zenith.Box({
                direction = "column",
                gap = Theme.space.xxs,
                flex_grow = 1,
                min_width = 0,
                children = {
                    Zenith.Text({ text = label, font_size = Theme.font.caption, font_weight = "semibold", color = Theme.text, truncate = true }),
                    Zenith.Text({ text = string.upper(hex), font_size = Theme.font.caption, font_family = Theme.mono, color = Theme.text_muted, truncate = true }),
                },
            }),
        },
    })
end

-- Prévia de componentes reais com as cores atuais (barra, seleção, botão aurora, medidor)
local function component_preview()
    local function pill(text: string, selected: boolean)
        return Zenith.Box({
            direction = "row",
            align_items = "center",
            padding = { horizontal = Theme.space.md, vertical = Theme.space.xs },
            background = if selected then Theme.primary_container else Theme.surface,
            gradient = if selected then Theme.gradient("soft") else nil,
            border_width = 1,
            border_color = if selected then Theme.primary else Theme.border,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Text({ text = text, font_size = Theme.font.label, font_weight = "bold", color = if selected then Theme.primary else Theme.text, truncate = true }),
            },
        })
    end
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = Theme.space.sm,
        width = "100%",
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = Theme.space.xs,
                padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.full,
                inner_highlight = Theme.specular,
                children = {
                    Zenith.Box({ width = 14, height = 6, background = Theme.primary, gradient = Theme.gradient("accent"), border_radius = Theme.radius.full }),
                    Zenith.Box({ width = 6, height = 6, background = Theme.outline, border_radius = Theme.radius.full }),
                    Zenith.Text({ text = "12:45", font_size = Theme.font.caption, font_family = Theme.mono, font_weight = "bold", color = Theme.text }),
                },
            }),
            pill("Selecionado", true),
            pill("Normal", false),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                padding = { horizontal = Theme.space.md, vertical = Theme.space.xs },
                background = Theme.primary,
                gradient = Theme.gradient("accent"),
                border_radius = Theme.radius.md,
                inner_highlight = Theme.specular,
                children = {
                    Zenith.Text({ text = "Ação", font_size = Theme.font.label, font_weight = "bold", color = Theme.on_primary, truncate = true }),
                },
            }),
            Zenith.Box({
                direction = "row",
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                height = 8,
                background = Theme.surface_container_high,
                border_radius = Theme.radius.full,
                overflow = "hidden",
                children = {
                    Zenith.Box({ width = "62%", height = 8, background = Theme.primary, gradient = Theme.gradient("accent"), border_radius = Theme.radius.full }),
                },
            }),
        },
    })
end

local function accent_chip(value: string, label: string, color: string?, selected: boolean)
    local dot: any = if color
        then Zenith.Box({ width = 14, height = 14, background = color, border_radius = Theme.radius.full })
        else Zenith.Text({ text = "󰏘", font_size = Theme.font.label, color = Theme.primary })
    return Zenith.Box({
        id = "chip_accent_" .. value,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = 26,
        height = 26,
        background = if selected then Theme.primary_container else Theme.surface_container_low,
        border_width = if selected then 2 else 1,
        border_color = if selected then Theme.text else Theme.outline,
        border_radius = Theme.radius.full,
        hover_border_color = if selected then nil else Theme.primary,
        cursor = "pointer",
        tooltip = label,
        on_click = function()
            Store.set("appearance.accentColor", value)
        end,
        children = {
            dot,
        },
    })
end

local function AppearancePage()
    local tab = tostring(Store.get("ephemeral:settings.appearance_tab", "all") or "all")
    local show_theme = tab == "all" or tab == "theme"
    local show_surfaces = tab == "all" or tab == "surfaces"
    local show_typography = tab == "all" or tab == "typography"
    local show_scale = tab == "all" or tab == "scale"
    local show_motion = tab == "all" or tab == "motion"
    if not show_theme and not show_surfaces and not show_typography and not show_scale and not show_motion then
        show_theme = true
        show_surfaces = true
        show_typography = true
        show_scale = true
        show_motion = true
    end

    local dark = Store.get("appearance.darkMode", true) ~= false
    local palette = Store.get("appearance.palette", "zenith")
    local accent = Store.get("appearance.accentColor", "auto")
    local raw_font = tostring(Store.get("appearance.fontUI", "Inter") or "Inter")
    local current_font = if raw_font ~= "" then raw_font else "Inter"

    local swatches: { any } = {}
    for _, s in ipairs(SWATCHES) do
        table.insert(swatches, swatch(s.key, s.label))
    end

    local token_rows: { any } = {}
    for _, t in ipairs(ALL_TOKENS) do
        local hex = Theme.get(t.key)
        table.insert(token_rows, Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = Theme.space.xs,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.sm,
            children = {
                Zenith.Box({ width = 10, height = 10, background = hex, border_width = 1, border_color = Theme.outline, border_radius = Theme.radius.full, flex_shrink = 0 }),
                Zenith.Text({ text = t.label, font_size = Theme.font.caption, color = Theme.text, truncate = true, flex_grow = 1 } :: any),
                Zenith.Text({ text = string.upper(hex), font_size = Theme.font.caption, font_family = Theme.mono, color = Theme.text_muted, flex_shrink = 0 }),
            },
        }))
    end

    local accents: { any } = { accent_chip("auto", "Auto (paleta)", nil, accent == "auto" or accent == nil) }
    for _, a in ipairs(Theme.accents) do
        table.insert(accents, accent_chip(a.name, a.label, if dark then a.dark else a.light, accent == a.name))
    end

    -- Pediu Matugen e caiu no embutido: paleta gerada sem a variante do modo
    local matugen_fallback = palette == "matugen" and Theme.source ~= "matugen"
    local fallback_note = if matugen_fallback
        then "Sem variante " .. (if dark then "escura" else "clara") .. ": usando Catppuccin."
        else ""

    local theme_source_label = if Theme.source == "zenith"
        then string.format("Zenith Velvet (%.0f%% vivo)", (Theme.tone_vibrancy or 0) * 100)
        elseif Theme.source == "matugen" then "Matugen"
        else "Catppuccin " .. (if dark then "Mocha" else "Latte")
    local accent_label = accent_display_name(accent)
    local contrast_ratio = Theme.contrast(Theme.primary, Theme.on_primary)
    local grade_label, grade_color = wcag_grade(contrast_ratio)
    local saturation_status = if Theme.accent_fallback
        then "Fallback vibrante"
        else "Nativa"

    local sections: { any } = {}

    if show_theme then
        -- Cartão de Resumo Visual & Ações Rápidas + Contraste Real + Paleta em uso
        table.insert(sections, C.section("Tema Ativo", string.format("%s • %s", if dark then "Escuro" else "Claro", theme_source_label), {
            Zenith.Box({
                direction = "column",
                gap = Theme.space.sm,
                width = "100%",
                padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
                background = Theme.surface_container_low,
                gradient = Theme.gradient("soft"),
                border_width = 1,
                border_color = Theme.alpha(Theme.primary, 0.35),
                border_radius = Theme.radius.lg,
                inner_highlight = Theme.specular,
                children = {
                    Zenith.Box({
                        width = "100%",
                        height = 3,
                        background = Theme.primary,
                        gradient = Theme.gradient("accent"),
                        border_radius = Theme.radius.full,
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        gap = Theme.space.sm,
                        width = "100%",
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = Theme.space.sm,
                                flex_grow = 1,
                                flex_basis = 0,
                                min_width = 0,
                                children = {
                                    Zenith.Box({
                                        width = 16,
                                        height = 16,
                                        background = Theme.primary,
                                        gradient = Theme.gradient("accent"),
                                        border_width = 1,
                                        border_color = Theme.outline,
                                        border_radius = Theme.radius.full,
                                        flex_shrink = 0,
                                    }),
                                    Zenith.Box({
                                        direction = "column",
                                        gap = Theme.space.xxs,
                                        flex_grow = 1,
                                        min_width = 0,
                                        children = {
                                            Zenith.Text({
                                                text = string.format("%s (%s)  •  %s", accent_label, string.upper(Theme.primary), current_font),
                                                font_size = Theme.font.label,
                                                font_weight = "semibold",
                                                color = Theme.text,
                                                truncate = true,
                                            }),
                                            Zenith.Text({
                                                text = string.format("WCAG %.1f:1 (%s)  •  %s", contrast_ratio, grade_label, saturation_status),
                                                font_size = Theme.font.caption,
                                                color = grade_color,
                                                truncate = true,
                                            }),
                                        },
                                    }),
                                },
                            }),
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = Theme.space.xs,
                                flex_shrink = 0,
                                children = {
                                    C.button("btn_appearance_goto_wallpaper", "󰸉", "Papel de Parede", function()
                                        Store.set("ui.settings.category", "wallpaper")
                                    end),
                                    C.icon_button("btn_appearance_toggle_dark", if dark then "󰖨" else "󰖔", if dark then "Modo Claro" else "Modo Escuro", function()
                                        Store.set("appearance.darkMode", not dark)
                                    end),
                                    C.icon_button("btn_appearance_reset_scale", "󰑓", "Redefinir escalas", function()
                                        if type(Store.batch) == "function" then
                                            Store.batch("Redefinir escalas", function()
                                                Store.set("appearance.fontSizeScale", 1.0)
                                                Store.set("appearance.uiScale", 1.0)
                                            end)
                                        else
                                            Store.set("appearance.fontSizeScale", 1.0)
                                            Store.set("appearance.uiScale", 1.0)
                                        end
                                    end),
                                },
                            }),
                        },
                    }),
                    component_preview(),
                },
            }),
            Zenith.Box({ id = "appearance_swatches", direction = "column", width = "100%", padding = { top = Theme.space.xs }, children = { C.grid(swatches, 3) } }),
        }))
        table.insert(sections, C.inline_row("Modo", nil, C.chips("chip_appearance_mode_", "appearance.darkMode", true, {
            { value = true, label = "󰖔  Escuro" },
            { value = false, label = "󰖨  Claro" },
        })))
        table.insert(sections, Zenith.Box({
            direction = "column",
            gap = Theme.space.xs,
            width = "100%",
            max_width = C.content_width(),
            padding = { horizontal = 0, top = 0, bottom = Theme.space.xxs },
            children = {
                Zenith.Box({ width = "100%", height = 1, background = Theme.hairline }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    gap = Theme.space.sm,
                    width = "100%",
                    padding = { top = Theme.space.xs, bottom = 0 },
                    children = {
                        Zenith.Box({
                            direction = "column",
                            gap = Theme.space.xxs,
                            flex_shrink = 0,
                            children = {
                                Zenith.Text({ text = "Cor de destaque", font_size = Theme.font.body, font_weight = "semibold", color = Theme.text }),
                            },
                        }),
                        Zenith.Box({
                            id = "appearance_accents",
                            direction = "row",
                            flex_wrap = "wrap",
                            justify_content = "flex_end",
                            gap = Theme.space.xs,
                            flex_grow = 1,
                            min_width = 0,
                            children = accents,
                        }),
                    },
                }),
                C.color_picker("appearance_accent_picker", "appearance.accentColor", "auto", { swatches = false }),
            },
        }))
        table.insert(sections, Zenith.Box({
            id = "appearance_palette_source",
            direction = "column",
            gap = Theme.space.xs,
            width = "100%",
            max_width = C.content_width(),
            padding = { horizontal = 0, top = 0, bottom = Theme.space.xxs },
            children = {
                Zenith.Box({ width = "100%", height = 1, background = Theme.hairline }),
                Zenith.Box({
                    direction = "column",
                    gap = Theme.space.xxs,
                    width = "100%",
                    padding = { top = Theme.space.xs },
                    children = if fallback_note ~= "" then {
                        Zenith.Text({ text = "Fonte da paleta", font_size = Theme.font.body, font_weight = "semibold", color = Theme.text }),
                        Zenith.Text({ text = fallback_note, font_size = Theme.font.caption, color = Theme.warning, wrap = true }),
                    } else {
                        Zenith.Text({ text = "Fonte da paleta", font_size = Theme.font.body, font_weight = "semibold", color = Theme.text }),
                    },
                }),
                C.chips("chip_appearance_palette_", "appearance.palette", "zenith", {
                    { value = "zenith", label = "Zenith Velvet", hint = "Dinâmico Anti-VGA" },
                    { value = "matugen", label = "Papel de parede", hint = "Matugen M3" },
                    { value = "catppuccin", label = "Catppuccin", hint = "Mocha / Latte" },
                }),
                Zenith.Box({
                    direction = "column",
                    gap = Theme.space.xxs,
                    width = "100%",
                    padding = { top = Theme.space.xs },
                    children = {
                        Zenith.Text({ text = "Intensidade do tom (Zenith Velvet)", font_size = Theme.font.body, font_weight = "semibold", color = Theme.text }),
                        Zenith.Text({ text = "Automático adapta Sóbrio ↔ Vivo pela saturação do papel de parede.", font_size = Theme.font.caption, color = Theme.text_muted, wrap = true }),
                    },
                }),
                C.chips("chip_appearance_tone_", "appearance.tone", "auto", {
                    { value = "auto", label = "Auto", hint = "Wallpaper" },
                    { value = "sober", label = "Sóbrio", hint = "Tint 5.5%" },
                    { value = "vibrant", label = "Vivo", hint = "Tint 17%" },
                }),
            },
        }))
    end

    if show_surfaces then
        local low_power_now = Store.get("appearance.low_power", false) == true
        local glass_op = tonumber(Store.get("appearance.glass_opacity", 0.78)) or 0.78
        local border_op = tonumber(Store.get("appearance.border_opacity", 0.35)) or 0.35
        local effective_glass = if low_power_now then 1.0 else math.max(0.25, math.min(1.0, glass_op))
        local effective_border = math.max(0.0, math.min(1.0, border_op))
        local function fmt_pct(v: number): string
            return string.format("%d%%", math.floor(v * 100 + 0.5))
        end
        local is_velvet = Theme.surface_style == "matte_velvet"
        table.insert(sections, C.section("Superfícies & Vidro", "Material, transparência e bordas dos overlays.", {
            C.chips("chip_appearance_surface_", "appearance.surface_style", "matte_velvet", {
                { value = "matte_velvet", label = "Matte Velvet", hint = "Fosco tonal" },
                { value = "glass", label = "Vidro", hint = "Translúcido" },
            }),
            C.row({
                C.slider("slider_appearance_glass_opacity", "appearance.glass_opacity", 0.78, 0.25, 1.0, 0.05, "󰂵", "Opacidade do vidro", fmt_pct),
                C.slider("slider_appearance_border_opacity", "appearance.border_opacity", 0.35, 0.0, 1.0, 0.05, "󰹑", "Opacidade da borda", fmt_pct),
            }),
            Zenith.Box({
                id = "appearance_surfaces_preview",
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
                background = if is_velvet then Theme.alpha(Theme.background, 0.96) else Theme.alpha(Theme.surface_container_high, effective_glass),
                gradient = if is_velvet then nil else Theme.gradient("glass"),
                inner_highlight = if is_velvet then nil else Theme.specular,
                border_width = 1,
                border_color = if is_velvet then Theme.alpha(Theme.border, 0.62) else Theme.alpha(Theme.primary, effective_border),
                border_radius = if is_velvet then Theme.radius.lg else Theme.radius.md,
                children = {
                    Zenith.Text({
                        text = if is_velvet then "Prévia Matte Velvet (fosco aveludado)" elseif low_power_now then "Superfície sólida (Baixo Consumo ativo)" else "Prévia da superfície de vidro",
                        font_size = Theme.font.label,
                        font_weight = "medium",
                        color = Theme.text,
                        truncate = true,
                    }),
                    Zenith.Text({
                        text = if is_velvet then "Matte 96% • Borda tonal" else string.format("Vidro %d%% • Borda %d%%", math.floor(effective_glass * 100 + 0.5), math.floor(effective_border * 100 + 0.5)),
                        font_family = Theme.mono,
                        font_size = Theme.font.caption,
                        color = Theme.primary,
                    }),
                },
            }),
        }))
    end

    if show_typography then
        table.insert(sections, C.section("Tipografia", "", {
            C.row({
                C.text_field("input_appearance_font_ui", "appearance.fontUI", "Inter", "󰛖", "Fonte", "Inter"),
            }),
            C.chips("chip_appearance_font_", "appearance.fontUI", "Inter", {
                { value = "Inter", label = "Inter" },
                { value = "JetBrainsMono Nerd Font", label = "JetBrainsMono NF" },
                { value = "Noto Sans", label = "Noto Sans" },
                { value = "Cantarell", label = "Cantarell" },
            }),
            Zenith.Box({
                id = "appearance_typography_preview",
                direction = "column",
                gap = Theme.space.xs,
                width = "100%",
                padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                inner_highlight = Theme.specular,
                children = {
                    Zenith.Text({
                        text = current_font,
                        font_family = current_font,
                        font_size = Theme.font.title,
                        font_weight = "semibold",
                        color = Theme.text,
                        truncate = true,
                    }),
                    Zenith.Text({
                        text = "Interface para menus, barra e notificações.",
                        font_family = current_font,
                        font_size = Theme.font.body,
                        color = Theme.text_muted,
                        wrap = true,
                    }),
                    Zenith.Text({
                        text = "12:45:09  •  CPU 18%  •  RAM 4.2 GB  •  " .. string.upper(Theme.primary),
                        font_family = Theme.mono,
                        font_size = Theme.font.label,
                        color = Theme.primary,
                        truncate = true,
                    }),
                },
            }),
            Zenith.Text({
                text = "Requer reinício do daemon.",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
                wrap = true,
            }),
        }))
    end

    if show_scale then
        table.insert(sections, C.section("Escala", "", {
            C.row({
                C.slider("slider_appearance_font_scale", "appearance.fontSizeScale", 1.0, 0.75, 1.5, 0.05, "󰛖", "Texto da barra (%)",
                    function(v: number) return string.format("%d%%", math.floor(v * 100 + 0.5)) end),
                C.slider("slider_appearance_ui_scale", "appearance.uiScale", 1.0, 0.75, 1.5, 0.05, "󰍹", "Interface (%)",
                    function(v: number) return string.format("%d%%", math.floor(v * 100 + 0.5)) end),
            }),
        }))
        table.insert(sections, C.accordion("appearance_palette_tokens", "Tokens da paleta", "17 papéis", false, {
            C.grid(token_rows, 2),
        }))
    end

    if show_motion then
        table.insert(sections, C.section("Movimento", "Transições e economia de GPU.", {
            C.row({
                C.toggle("toggle_appearance_reduced_motion", "appearance.reduced_motion", false, "󰑮", "Movimento reduzido", "Simplifica transições entre páginas"),
                C.toggle("toggle_appearance_low_power", "appearance.low_power", false, "󰂏", "Modo Baixo Consumo", "Desativa transparência de vidro, animações e blur", function(nxt: boolean)
                    Store.set("appearance.low_power", nxt)
                    HyprApply.apply_low_power(nxt)
                end),
            }),
        }))
    end

    return C.page("page_appearance_settings", "Aparência", "Tema, superfícies, tipografia e movimento.", sections)
end

return AppearancePage
