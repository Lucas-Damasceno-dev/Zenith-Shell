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
        else Zenith.Text({ text = "󰏘", font_size = Theme.font.title, color = Theme.primary })
    return Zenith.Box({
        id = "chip_accent_" .. value,
        direction = "row",
        align_items = "center",
        gap = Theme.space.sm,
        width = 138,
        height = 34,
        padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
        background = if selected then Theme.primary_container else Theme.surface,
        border_width = 1,
        border_color = if selected then Theme.primary else Theme.border,
        border_radius = Theme.radius.md,
        hover_border_color = if selected then nil else Theme.outline,
        cursor = "pointer",
        on_click = function()
            Store.set("appearance.accentColor", value)
        end,
        children = {
            dot,
            Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = if selected then "bold" else "medium", color = if selected then Theme.primary else Theme.text, truncate = true }),
        },
    })
end

local function AppearancePage()
    local dark = Store.get("appearance.darkMode", true) ~= false
    local palette = Store.get("appearance.palette", "matugen")
    local accent = Store.get("appearance.accentColor", "auto")
    local font_scale = tonumber(Store.get("appearance.fontSizeScale", 1.0)) or 1.0
    local ui_scale = tonumber(Store.get("appearance.uiScale", 1.0)) or 1.0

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
        then "Paleta automática sem a variante " .. (if dark then "escura" else "clara") .. ": usando Catppuccin como alternativa."
        else "Matugen segue o papel de parede; Catppuccin é a paleta padrão."

    local theme_source_label = if Theme.source == "matugen" then "Papel de Parede (Matugen)" else "Catppuccin " .. (if dark then "Mocha" else "Latte")

    return C.page("page_appearance_settings", "Aparência", "Cores, tipografia e escalas visuais de toda a shell: barra, janelas e menus.", {
        -- Cartão de Resumo Visual & Ações Rápidas
        C.section("Resumo do Tema Ativo", string.format("Modo %s • %s • Texto %d%% / UI %d%%", if dark then "Escuro" else "Claro", theme_source_label, math.floor(font_scale * 100 + 0.5), math.floor(ui_scale * 100 + 0.5)), {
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
                                width = 16,
                                height = 16,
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
                            C.button("btn_appearance_toggle_dark", if dark then "󰖨" else "󰖔", if dark then "Modo Claro" else "Modo Escuro", function()
                                Store.set("appearance.darkMode", not dark)
                            end),
                            C.button("btn_appearance_reset_scale", "󰑓", "Redefinir Escalas", function()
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
        }),
        C.section("Paleta em uso", theme_source_label, {
            Zenith.Box({ id = "appearance_swatches", direction = "row", gap = Theme.space.xs, width = "100%", children = swatches }),
        }),
        C.section("Modo", "Variante escura ou clara da paleta.", {
            C.chips("chip_appearance_mode_", "appearance.darkMode", true, {
                { value = true, label = "󰖔  Escuro" },
                { value = false, label = "󰖨  Claro" },
            }),
        }),
        C.section("Fonte da paleta", fallback_note, {
            C.chips("chip_appearance_palette_", "appearance.palette", "matugen", {
                { value = "matugen", label = "Papel de parede", hint = "Cores do wallpaper" },
                { value = "catppuccin", label = "Catppuccin", hint = "Mocha / Latte" },
            }),
        }),
        C.section("Cor de destaque", "Ícones, seleção e indicadores. Os tons se ajustam ao modo escuro/claro.", {
            Zenith.Box({ id = "appearance_accents", direction = "row", flex_wrap = "wrap", gap = Theme.space.sm, width = "100%", children = accents }),
            Zenith.Text({ text = "Ou qualquer cor em hexadecimal (texto sobre ela é escolhido por contraste):", font_size = Theme.font.caption, color = Theme.text_muted, wrap = true }),
            C.color_picker("appearance_accent_picker", "appearance.accentColor", "auto", { swatches = false }),
        }),
        C.section("Tipografia", "Família da fonte da interface. Salve em Sistema para persistir.", {
            C.row({
                C.text_field("input_appearance_font_ui", "appearance.fontUI", "JetBrainsMono Nerd Font", "󰛖", "Família da Fonte", "JetBrainsMono Nerd Font"),
            }),
            C.chips("chip_appearance_font_", "appearance.fontUI", "JetBrainsMono Nerd Font", {
                { value = "JetBrainsMono Nerd Font", label = "JetBrainsMono NF", hint = "proporcional" },
                { value = "JetBrainsMono Nerd Font Mono", label = "JetBrainsMono NF Mono", hint = "monoespaçada" },
            }),
        }),
        C.section("Escala", "Tamanho do texto da barra e da interface das janelas.", {
            C.row({
                C.slider("slider_appearance_font_scale", "appearance.fontSizeScale", 1.0, 0.75, 1.5, 0.05, "󰛖", "Texto da barra (%)",
                    function(v: number) return string.format("%d%%", math.floor(v * 100 + 0.5)) end),
                C.slider("slider_appearance_ui_scale", "appearance.uiScale", 1.0, 0.75, 1.5, 0.05, "󰍹", "Interface das janelas (%)",
                    function(v: number) return string.format("%d%%", math.floor(v * 100 + 0.5)) end),
            }),
        }),
        C.section("Efeitos & Contraste", "Linhas de contorno, transparência e contraste compatível com WCAG 2.1.", {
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
