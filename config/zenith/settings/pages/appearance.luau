--!strict
-- Zenith Desktop Shell — Página Aparência
-- Modo escuro/claro, fonte da paleta (Matugen/Catppuccin), cor de destaque e escala de texto da barra.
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
        gap = 4,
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
            Zenith.Text({ text = label, font_size = Theme.font.caption, color = Theme.text_muted }),
        },
    })
end

-- Prévia de componentes reais com as cores atuais (seleção, botão, medidor)
local function component_preview()
    local function pill(text: string, selected: boolean)
        return Zenith.Box({
            direction = "row",
            align_items = "center",
            padding = { horizontal = 12, vertical = 6 },
            background = if selected then Theme.primary_container else Theme.surface,
            border_width = 1,
            border_color = if selected then Theme.primary else Theme.border,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Text({ text = text, font_size = Theme.font.label, font_weight = "bold", color = if selected then Theme.primary else Theme.text }),
            },
        })
    end
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        children = {
            pill("Selecionado", true),
            pill("Normal", false),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                padding = { horizontal = 12, vertical = 6 },
                background = Theme.primary,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Text({ text = "Ação", font_size = Theme.font.label, font_weight = "bold", color = Theme.on_primary }),
                },
            }),
            Zenith.Box({
                direction = "row",
                flex_grow = 1,
                height = 8,
                background = Theme.surface_container_high,
                border_radius = Theme.radius.xs,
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
        else Zenith.Text({ text = "󰏘", font_size = 13, color = Theme.primary })
    return Zenith.Box({
        id = "chip_accent_" .. value,
        direction = "row",
        align_items = "center",
        gap = 8,
        width = 138,
        height = 34,
        padding = { horizontal = 10, vertical = 4 },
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
            Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = if selected then "bold" else "medium", color = if selected then Theme.primary else Theme.text }),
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

    -- Pediu Matugen e caiu no embutido: colors.json sem a variante do modo (ou engine antigo)
    local fallback_note = if palette ~= "catppuccin" and Theme.source ~= "matugen"
        then "O colors.json do Matugen não tem a variante " .. (if dark then "escura" else "clara") .. ": usando Catppuccin até gerar a paleta de novo."
        else "Matugen segue o wallpaper; Catppuccin é a mesma família do Stylix do sistema."

    return C.page("page_appearance_settings", "Aparência", "Cores e tipografia de toda a shell: barra, overlays e este menu.", {
        C.section("Paleta em uso", if Theme.source == "matugen" then "Matugen (wallpaper) • " .. (if dark then "escuro" else "claro") else "Catppuccin " .. (if dark then "Mocha" else "Latte"), {
            Zenith.Box({ id = "appearance_swatches", direction = "row", gap = 6, width = "100%", children = swatches }),
            component_preview(),
        }),
        C.section("Modo", "Variante escura ou clara da paleta.", {
            C.chips("chip_appearance_mode_", "appearance.darkMode", true, {
                { value = true, label = "󰖔  Escuro" },
                { value = false, label = "󰖨  Claro" },
            }),
        }),
        C.section("Fonte da paleta", fallback_note, {
            C.chips("chip_appearance_palette_", "appearance.palette", "matugen", {
                { value = "matugen", label = "Wallpaper", hint = "Matugen" },
                { value = "catppuccin", label = "Catppuccin", hint = "Mocha / Latte" },
            }),
        }),
        C.section("Cor de destaque", "Ícones, seleção e indicadores. Os tons se ajustam ao modo escuro/claro.", {
            Zenith.Box({ id = "appearance_accents", direction = "row", flex_wrap = "wrap", gap = 8, width = "100%", children = accents }),
        }),
        C.section("Tamanho do texto da barra", "Escala de textos e ícones de todos os widgets.", {
            C.chips("chip_appearance_scale_", "appearance.fontSizeScale", 1.0, {
                { value = 0.9, label = "Pequeno", hint = "90%" },
                { value = 1.0, label = "Padrão", hint = "100%" },
                { value = 1.1, label = "Grande", hint = "110%" },
                { value = 1.25, label = "Maior", hint = "125%" },
            }),
        }),
    })
end

return AppearancePage
