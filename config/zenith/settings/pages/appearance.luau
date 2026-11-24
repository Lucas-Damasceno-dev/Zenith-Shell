--!strict
-- Zenith Desktop Shell — Página Aparência
-- Modo escuro/claro, fonte da paleta (Matugen/Catppuccin), cor de destaque (nome ou hex) e escalas
-- (texto da barra, interface dos overlays).
-- core/theme assina appearance.*: barra, overlays e esta página mudam na hora, sem hot-reload.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")

-- Amostra: os papéis do tema em uso, como swatches rotulados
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

local function swatch(key: string, label: string)
    return Zenith.Box({
        direction = "column",
        align_items = "center",
        gap = Theme.space.xs,
        flex_grow = 1,
        children = {
            Zenith.Box({
                width = 36,
                height = 36,
                background = Theme.get(key),
                border_width = 1,
                border_color = Theme.outline,
                border_radius = Theme.radius.full,
            }),
            Zenith.Text({ text = label, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
        },
    })
end

-- Prévia de componentes reais com as cores atuais (seleção, botão, medidor)
local function component_preview()
    local function pill(text: string, selected: boolean)
        return Zenith.Box({
            direction = "row",
            align_items = "center",
            padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
            background = if selected then Theme.primary_container else Theme.surface,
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
            pill("Selecionado", true),
            pill("Normal", false),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
                background = Theme.primary,
                gradient = Theme.gradient("accent"),
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Text({ text = "Ação", font_size = Theme.font.label, font_weight = "bold", color = Theme.on_primary, truncate = true }),
                },
            }),
            Zenith.Box({
                direction = "row",
                flex_grow = 1,
                height = 8,
                background = Theme.surface_container_high,
                border_radius = Theme.radius.xs,
                overflow = "hidden",
                children = {
                    Zenith.Box({ width = "62%", height = 8, background = Theme.primary, border_radius = Theme.radius.xs }),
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
    local dark = Store.get("appearance.darkMode", true) ~= false
    local palette = Store.get("appearance.palette", "matugen")
    local accent = Store.get("appearance.accentColor", "auto")

    local swatches: { any } = {}
    for _, s in ipairs(SWATCHES) do
        table.insert(swatches, swatch(s.key, s.label))
    end

    local accents: { any } = { accent_chip("auto", "Auto (paleta)", nil, accent == "auto" or accent == nil) }
    for _, a in ipairs(Theme.accents) do
        table.insert(accents, accent_chip(a.name, a.label, if dark then a.dark else a.light, accent == a.name))
    end

    -- Pediu Matugen e caiu no embutido: paleta gerada sem a variante do modo
    local fallback_note = if palette ~= "catppuccin" and Theme.source ~= "matugen"
        then "Paleta automática sem variante " .. (if dark then "escura" else "clara") .. ": usando Catppuccin."
        else "Matugen segue wallpaper; Catppuccin é padrão."

    local theme_source_label = if Theme.source == "matugen" then "Papel de Parede (Matugen)" else "Catppuccin " .. (if dark then "Mocha" else "Latte")

    return C.page("page_appearance_settings", "Aparência", "Cores, tipografia e escalas visuais de toda a shell.", {
        -- Cartão de Resumo Visual & Ações Rápidas + Paleta em uso
        C.section("Resumo do Tema Ativo", string.format("Modo %s • %s", if dark then "Escuro" else "Claro", theme_source_label), {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                gap = Theme.space.sm,
                width = "100%",
                padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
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
                                width = 14,
                                height = 14,
                                background = Theme.primary,
                                border_radius = Theme.radius.full,
                            }),
                            Zenith.Text({
                                text = string.format("Destaque: %s  |  Fonte: %s", tostring(accent), tostring(Store.get("appearance.fontUI", "Inter"))),
                                font_size = Theme.font.caption,
                                color = Theme.text,
                                truncate = true,
                            }),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = Theme.space.xs,
                        children = {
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
            Zenith.Box({ id = "appearance_swatches", direction = "row", gap = Theme.space.xs, width = "100%", padding = { top = Theme.space.xs }, children = swatches }),
        }),
        C.inline_row("Modo", "Variante escura ou clara", C.chips("chip_appearance_mode_", "appearance.darkMode", true, {
            { value = true, label = "󰖔  Escuro" },
            { value = false, label = "󰖨  Claro" },
        })),
        Zenith.Box({
            direction = "column",
            gap = 6,
            width = "100%",
            max_width = C.content_width(),
            padding = { horizontal = 0, top = 0, bottom = 2 },
            children = {
                Zenith.Box({ width = "100%", height = 1, background = Theme.hairline }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    gap = Theme.space.sm,
                    width = "100%",
                    padding = { top = 5, bottom = 0 },
                    children = {
                        Zenith.Box({
                            direction = "column",
                            gap = 1,
                            flex_shrink = 0,
                            children = {
                                Zenith.Text({ text = "Cor de destaque", font_size = Theme.font.body, font_weight = "semibold", color = Theme.text }),
                                Zenith.Text({ text = "Ajustada ao modo claro/escuro", font_size = Theme.font.caption, color = Theme.text_muted }),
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
        }),
        C.accordion("appearance_palette_source", "Fonte da paleta", "· " .. (if palette == "matugen" then "Matugen" else "Catppuccin"), false, {
            Zenith.Text({ text = fallback_note, font_size = Theme.font.caption, color = Theme.text_muted, wrap = true }),
            C.chips("chip_appearance_palette_", "appearance.palette", "matugen", {
                { value = "matugen", label = "Papel de parede", hint = "Cores do wallpaper" },
                { value = "catppuccin", label = "Catppuccin", hint = "Mocha / Latte" },
            }),
        }),
        C.section("Tipografia", "Família da fonte da interface", {
            C.row({
                C.text_field("input_appearance_font_ui", "appearance.fontUI", "JetBrainsMono Nerd Font", "󰛖", "Família da Fonte", "JetBrainsMono Nerd Font"),
            }),
            C.chips("chip_appearance_font_", "appearance.fontUI", "JetBrainsMono Nerd Font", {
                { value = "JetBrainsMono Nerd Font", label = "JetBrainsMono NF", hint = "proporcional" },
                { value = "JetBrainsMono Nerd Font Mono", label = "JetBrainsMono NF Mono", hint = "monoespaçada" },
            }),
        }),
        C.section("Escala", "Texto da barra e janelas", {
            C.row({
                C.slider("slider_appearance_font_scale", "appearance.fontSizeScale", 1.0, 0.75, 1.5, 0.05, "󰛖", "Texto da barra (%)",
                    function(v: number) return string.format("%d%%", math.floor(v * 100 + 0.5)) end),
                C.slider("slider_appearance_ui_scale", "appearance.uiScale", 1.0, 0.75, 1.5, 0.05, "󰍹", "Interface das janelas (%)",
                    function(v: number) return string.format("%d%%", math.floor(v * 100 + 0.5)) end),
            }),
        }),
        C.section("Efeitos & Contraste", "Contorno e elevação de cartões", {
            Zenith.Box({
                direction = "row",
                gap = Theme.space.sm,
                width = "100%",
                children = {
                    Zenith.Box({
                        direction = "column",
                        gap = Theme.space.xxs,
                        flex_grow = 1,
                        flex_basis = 0,
                        padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
                        background = Theme.surface_container_low,
                        border_width = 1,
                        border_color = Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({ text = "Contorno Hairline", font_size = Theme.font.label, font_weight = "bold", color = Theme.text, truncate = true }),
                            Zenith.Text({ text = if dark then "Alfa 18% (sutil)" else "Alfa 35% (WCAG)", font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                        },
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = Theme.space.xxs,
                        flex_grow = 1,
                        flex_basis = 0,
                        padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
                        background = Theme.surface_container_low,
                        border_width = 1,
                        border_color = Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({ text = "Elevação de Cartões", font_size = Theme.font.label, font_weight = "bold", color = Theme.text, truncate = true }),
                            Zenith.Text({ text = "Surface Variant + Borda", font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                        },
                    }),
                    Zenith.Box({
                        direction = "column",
                        gap = Theme.space.xxs,
                        flex_grow = 1,
                        flex_basis = 0,
                        padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
                        background = Theme.surface_container_low,
                        border_width = 1,
                        border_color = Theme.hairline,
                        border_radius = Theme.radius.md,
                        children = {
                            Zenith.Text({ text = "Contraste de Acentos", font_size = Theme.font.label, font_weight = "bold", color = Theme.text, truncate = true }),
                            Zenith.Text({ text = if Theme.accent_fallback then "Tom vibrante ativado" else "Automático equilibrado", font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                        },
                    }),
                },
            }),
        }),
    })
end

return AppearancePage
