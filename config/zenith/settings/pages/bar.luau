--!strict
-- Zenith Desktop Shell — Configurações: Barra
-- Quatro abas (formatos, geometria, clusters, comportamento) montadas com settings/components.
-- A prévia é a própria barra (bar/init) renderizada no painel: nenhum simulador paralelo para
-- manter em sincronia. Sub-opções de cada widget ficam nas páginas dedicadas (pages/<id>.luau).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Formats = Zenith.import("bar/formats")
local WidgetSettings = Zenith.import("settings/components")
local Bar = Zenith.import("bar/init")
local Widgets = Zenith.import("bar/widgets")
local _Geometry = Zenith.import("settings/geometry")

local C = WidgetSettings

-- Miniatura do formato derivada da forma e do escopo de estilo (não de um desenho por id)
local function wireframe(p: any, active: boolean)
    local sc, g, shape = p.styling_scope, p.geometry, p.shape
    local fill = if active then Theme.primary_container else Theme.surface
    local line = if active then Theme.primary else Theme.alpha(Theme.outline, 0.45)
    local gradient = if active then Theme.gradient("soft") else nil
    local flush = shape == "notch" or shape == "flush" or shape == "split_notches" or shape == "bezel_concave" or shape == "bezel_rails"
    local r = if (g.radius_top or 0) >= 999 then 4 else math.min(4, math.floor((g.radius_top or 0) / 3))
    local radius: any = if flush then { top = 0, bottom = r } else r

    local function piece(width: any, rad: any?)
        return Zenith.Box({ width = width, height = 8, background = fill, gradient = gradient, border_width = 1, border_color = line, border_radius = rad or radius })
    end
    local function island(width: any)
        if sc.widget_background then
            return Zenith.Box({ direction = "row", gap = 2, width = width, children = { piece("48%", Theme.radius.xs), piece("48%", Theme.radius.xs) } })
        end
        return piece(width)
    end

    local content: any
    if shape == "capsule" or shape == "notch" then
        content = Zenith.Box({ direction = "row", justify_content = "center", width = "100%", children = { piece(if shape == "notch" then "46%" else "40%") } })
    elseif sc.asymmetric_left_bg then
        content = Zenith.Box({ direction = "row", justify_content = "space_between", width = "100%", children = {
            piece("38%"),
            Zenith.Box({ width = "30%", height = 8, border_width = 1, border_color = line, border_radius = Theme.radius.xs }),
        } })
    elseif sc.section_background or sc.widget_background then
        content = Zenith.Box({ direction = "row", justify_content = "space_between", width = "100%", children = {
            island("30%"),
            if sc.hide_center then Zenith.Box({ width = 0, height = 0 }) else island("22%"),
            island("30%"),
        } })
    else
        content = piece("100%")
    end

    return Zenith.Box({
        direction = "column",
        justify_content = "flex_start",
        width = "100%",
        height = 26,
        padding = {
            top = if flush or (g.margin_top or 0) == 0 then 0 else 3,
            left = if (g.margin_horizontal or 0) > 0 then 6 else 0,
            right = if (g.margin_horizontal or 0) > 0 then 6 else 0,
        },
        background = Theme.surface_container_high,
        border_radius = Theme.radius.sm,
        overflow = "hidden",
        children = { content },
    })
end

-- Cards de alocação de TODOS os widgets do registro, agrupados por seção × vaga na ordem de montagem
local SECTION_LABELS = { { "left", "Esquerda" }, { "center", "Centro" }, { "right", "Direita" } }

local function placement_cards(): { any }
    local cards: { any } = {}
    for _, sec in ipairs(SECTION_LABELS) do
        local group: { any } = {}
        for slot = 1, 3 do
            for _, def in ipairs(Widgets.slot_members(sec[1], slot)) do
                table.insert(group, WidgetSettings.placement_card(def.id))
            end
        end
        if #group > 0 then
            table.insert(cards, Zenith.Text({ id = "label_clusters_" .. sec[1], text = string.upper(sec[2]), font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }))
            for _, card in ipairs(group) do
                table.insert(cards, card)
            end
        end
    end
    return cards
end

local function BarPage()
    local active_preset_id = Store.get("bar.format_preset", "split_islands")
    local active_def = Formats.get(active_preset_id)
    local geom = active_def.geometry
    local scope = active_def.styling_scope
    local active_tab = Store.get("ui.settings.bar_tab", "formats")
    local position = Store.get("bar.position", "top")

    local function make_tab_button(tab_id: string, label: string, icon: string)
        local is_current = active_tab == tab_id
        return Zenith.Box({
            id = "tab_btn_" .. tab_id,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 6,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = 32,
            background = if is_current then Theme.primary_container else "transparent",
            gradient = if is_current then Theme.gradient("soft") else nil,
            border_width = 1,
            border_color = if is_current then Theme.alpha(Theme.primary, 0.48) else "transparent",
            border_radius = Theme.radius.md,
            hover_background = if is_current then nil else Theme.hover,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.settings.bar_tab", tab_id)
            end,
            children = {
                Zenith.Text({ text = icon, font_size = Theme.font.title, color = if is_current then Theme.primary else Theme.text_muted }),
                Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = if is_current then "bold" else "medium", color = if is_current then Theme.primary else Theme.text, truncate = true }),
            },
        })
    end

    -- Prévia: a barra de verdade em miniatura proporcional à tela (mesmos widgets e cores)
    local function live_preview()
        local screen = (Zenith :: any).Services and (Zenith :: any).Services.Screen and (Zenith :: any).Services.Screen()
        local screen_w = if type(screen) == "table" and tonumber(screen.width) then tonumber(screen.width) :: number else 1366
        local max_w = C.content_width()
        local k = math.min(1, (max_w - 2) / math.max(1, screen_w))
        local function sc(v: any): number
            return math.floor((tonumber(v) or 0) * k + 0.5)
        end
        local h = sc(Store.get("bar.geometry.height", geom.height))
            + sc(Store.get("bar.geometry.margin_top", geom.margin_top))
            + sc(Store.get("bar.geometry.margin_bottom", geom.margin_bottom))
        local ok, bar = pcall(Bar, { scale = k })
        return Zenith.Box({
            id = "bar_live_preview_container",
            direction = "column",
            justify_content = if position == "bottom" then "flex_end" else "flex_start",
            width = "100%",
            max_width = C.content_width(),
            height = h + 14,
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.lg,
            overflow = "hidden",
            children = {
                if ok and bar then Zenith.Box({ direction = "column", width = "100%", max_width = C.content_width(), height = h, children = { bar } })
                else Zenith.Text({ text = "Prévia indisponível", font_size = Theme.font.caption, color = Theme.text_muted }),
            },
        })
    end

    local function preset_card(p: any)
        local is_active = p.id == active_preset_id
        local experimental = p.status == "construction"
        local scope_label = if p.styling_scope.widget_background then "Bento"
            elseif p.styling_scope.section_background then "Ilhas"
            elseif p.styling_scope.asymmetric_left_bg then "Assimétrico"
            else "Faixa"
        local badge: any = if is_active then Zenith.Box({
            flex_shrink = 0,
            padding = { horizontal = 6, vertical = 1 },
            background = Theme.primary,
            gradient = Theme.gradient("accent"),
            border_radius = Theme.radius.full,
            children = { Zenith.Text({ text = "Ativo", font_size = Theme.font.caption, font_weight = "bold", color = Theme.on_primary }) },
        }) elseif experimental then Zenith.Box({
            flex_shrink = 0,
            padding = { horizontal = 6, vertical = 1 },
            background = Theme.alpha(Theme.warning, 0.18),
            border_radius = Theme.radius.full,
            children = { Zenith.Text({ text = "Experimental", font_size = Theme.font.caption, font_weight = "bold", color = Theme.warning }) },
        }) else Zenith.Box({ width = 0, height = 0 })
        return Zenith.Box({
            id = "preset_card_" .. p.id,
            direction = "column",
            gap = 8,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            padding = 10,
            background = if is_active then Theme.primary_container else Theme.surface,
            gradient = if is_active then Theme.gradient("soft") else Theme.gradient("control"),
            border_width = 1,
            border_color = if is_active then Theme.alpha(Theme.primary, 0.7) else Theme.hairline,
            border_radius = Theme.radius.lg,
            hover_background = if is_active then nil else Theme.surface_variant,
            hover_border_color = if is_active then nil else Theme.alpha(Theme.outline, 0.45),
            cursor = "pointer",
            on_click = function()
                Formats.apply(Store, p.id)
            end,
            children = {
                Zenith.Box({ direction = "row", align_items = "center", justify_content = "space_between", width = "100%", gap = 6, children = {
                    Zenith.Box({ direction = "row", align_items = "center", gap = 6, flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                        Zenith.Text({ text = p.icon, font_size = Theme.font.title, color = if is_active then Theme.primary else Theme.text_muted }),
                        Zenith.Text({ text = p.name, font_size = Theme.font.body, font_weight = "bold", color = Theme.text, truncate = true }),
                    } }),
                    badge,
                } }),
                wireframe(p, is_active),
                Zenith.Text({ text = p.description, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                Zenith.Text({
                    text = string.format("%dpx • raio %s • %s", p.geometry.height, if p.geometry.radius_top >= 999 then "pílula" else tostring(p.geometry.radius_top), scope_label),
                    font_size = Theme.font.caption,
                    font_family = Theme.mono,
                    color = if is_active then Theme.primary else Theme.outline,
                    truncate = true,
                }),
            },
        })
    end

    local function render_tab_formats()
        local normative: { any } = {}
        local experimental: { any } = {}
        for _, p in ipairs(Formats.list) do
            table.insert(if p.status == "construction" then experimental else normative, preset_card(p))
        end
        local cols = if C.content_width() >= 700 then 2 else 1
        local is_active_experimental = active_def and active_def.status == "construction"
        local show_exp = Store.get("ui.settings.bar.show_experimental", false) == true
        local exp_open = is_active_experimental or show_exp
        local exp_btn = if exp_open then
            C.button("btn_toggle_experimental", "󰅃", "Ocultar", function()
                Store.set("ui.settings.bar.show_experimental", false)
            end)
        else
            C.button("btn_toggle_experimental", "󰅀", string.format("Mostrar (%d)", #experimental), function()
                Store.set("ui.settings.bar.show_experimental", true)
            end)

        -- Formato ativo experimental: seção sempre aberta, sem botão de recolher
        local exp_children: { any } = if is_active_experimental then {} else { C.row({ exp_btn }) }
        if exp_open then
            table.insert(exp_children, C.grid(experimental, cols))
        end

        return {
            Zenith.Box({
                id = "bar_active_showcase",
                direction = "row",
                align_items = "center",
                gap = 12,
                width = "100%",
                max_width = C.content_width(),
                padding = 12,
                background = Theme.surface_variant,
                border_width = 1,
                border_color = Theme.primary,
                border_radius = Theme.radius.lg,
                children = {
                    Zenith.Box({ direction = "row", align_items = "center", justify_content = "center", width = 40, height = 40, flex_shrink = 0,
                        background = Theme.primary_container, border_radius = Theme.radius.md, children = {
                            Zenith.Text({ text = active_def.icon, font_size = Theme.font.display, color = Theme.primary }),
                        } }),
                    Zenith.Box({ direction = "column", gap = 2, flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                        Zenith.Box({ direction = "row", align_items = "center", gap = 6, width = "100%", min_width = 0, children = {
                            Zenith.Text({ text = active_def.name, font_size = Theme.font.title, font_weight = "bold", color = Theme.text, truncate = true }),
                            Zenith.Text({ text = active_def.subtitle, font_size = Theme.font.caption, color = Theme.primary, truncate = true }),
                        } }),
                        Zenith.Text({ text = active_def.description, font_size = Theme.font.caption, color = Theme.text_muted, wrap = true }),
                    } }),
                },
            }),
            C.section("Catálogo de Formatos", "Clique em um formato para aplicar estilo; ajuste nas abas.", {
                C.grid(normative, cols),
            }),
            C.section("Experimentais", "Formas côncavas em evolução — podem mudar entre versões.", exp_children),
        }
    end

    local function render_tab_geometry()
        local height = Store.get("bar.geometry.height", geom.height)
        local radius = Store.get("bar.geometry.radius_top", geom.radius_top)
        return {
            C.section("Posição", "Borda da tela onde a barra fica fixada.", {
                C.chips("chip_bar_position_", "bar.position", "top", {
                    { value = "top", label = "󰁞  Topo" },
                    { value = "bottom", label = "󰁆  Base" },
                }),
            }),
            C.section("Dimensões", "Valores do formato ativo; o botão abaixo volta ao padrão dele.", {
                C.grid({
                    C.stepper("stepper_bar_height", "Altura (px)", "󰘵", height, 20, 64, 2, { 24, 32, 36, 40, 48 }, function(v: number)
                        Store.set("bar.geometry.height", v)
                    end),
                    C.stepper("stepper_bar_radius", "Arredondamento (px)", "󰺕", radius, 0, 999, 2, { 0, 8, 12, 16, 999 }, function(v: number)
                        -- Pílula (999) − passo volta a um raio real, não a 997
                        local r = if radius >= 999 and v < 999 then 32 else v
                        Store.batch("Arredondamento", function()
                            Store.set("bar.geometry.radius_top", r)
                            Store.set("bar.geometry.radius_bottom", r)
                        end)
                    end, function(v: number) return if v >= 999 then "pílula" else tostring(v) end),
                    C.stepper("stepper_bar_margin_h", "Margem lateral (px)", "󰖰", Store.get("bar.geometry.margin_horizontal", geom.margin_horizontal), 0, 48, 2, { 0, 8, 12, 16, 24 }, function(v: number)
                        Store.set("bar.geometry.margin_horizontal", v)
                    end),
                    C.stepper("stepper_bar_margin_t", "Margem da borda (px)", "󰹑", Store.get("bar.geometry.margin_top", geom.margin_top), 0, 32, 1, { 0, 4, 8, 12, 16 }, function(v: number)
                        Store.set("bar.geometry.margin_top", v)
                    end),
                    C.stepper("stepper_bar_gap", "Espaço entre módulos (px)", "󰕰", Store.get("bar.geometry.module_gap", geom.module_gap), 0, 24, 1, { 4, 6, 8, 12 }, function(v: number)
                        Store.set("bar.geometry.module_gap", v)
                    end),
                    C.stepper("stepper_bar_pad_h", "Preenchimento lateral (px)", "󰖰", Store.get("bar.geometry.padding_horizontal", geom.padding_horizontal), 0, 32, 2, { 0, 8, 12, 16 }, function(v: number)
                        Store.set("bar.geometry.padding_horizontal", v)
                    end),
                    C.stepper("stepper_bar_pad_v", "Preenchimento vertical (px)", "󰘵", tonumber(Store.get("bar.geometry.padding_vertical", geom.padding_vertical)) or 0, 0, 16, 1, { 0, 2, 4, 8 }, function(v: number)
                        Store.set("bar.geometry.padding_vertical", v)
                    end),
                    C.stepper("stepper_bar_border_w", "Espessura da borda (px)", "󰹑", Store.get("bar.geometry.border_width", geom.border_width), 0, 4, 1, { 0, 1, 2 }, function(v: number)
                        Store.set("bar.geometry.border_width", v)
                    end),
                }, 2),
                C.row({
                    C.button("btn_reset_preset_geometry", "󰑓", "Restaurar padrão de " .. active_def.name, function()
                        Store.set("bar.geometry", table.clone(geom))
                    end),
                }),
            }),
        }
    end

    local function render_tab_clusters()
        local border_rows: { any } = {
            C.chips("chip_border_color_", "bar.border_color_type", "subtle", {
                { value = "subtle", label = "Borda sutil" },
                { value = "accent", label = "Borda no destaque" },
                { value = "custom", label = "Cor própria" },
                { value = "none", label = "Sem borda" },
            }),
        }
        -- Ícones neutros deixam o destaque só para estado (workspace ativo, mídia, alertas)
        table.insert(border_rows, C.chips("chip_bar_icon_tint_", "bar.icon_tint", "muted", {
            { value = "muted", label = "Ícones neutros", hint = "Destaque só em estados" },
            { value = "accent", label = "Ícones no destaque", hint = "Todos coloridos" },
        }))
        if Store.get("bar.border_color_type", "subtle") == "custom" then
            table.insert(border_rows, C.color_picker("bar_border_color_picker", "bar.border_color_custom", "mauve"))
        end
        return {
            C.section("Superfície", "Fundo contínuo, por seção ou por widget individual.", {
                C.grid({
                    C.toggle("toggle_root_background", "bar.styling_scope.root_background", scope.root_background, "󰘵", "Fundo contínuo", "Uma superfície cobrindo a barra"),
                    C.toggle("toggle_section_background", "bar.styling_scope.section_background", scope.section_background, "󰟀", "Fundo por seção", "Ilhas esquerda, centro e direita"),
                    C.toggle("toggle_widget_background", "bar.styling_scope.widget_background", scope.widget_background or false, "󰕰", "Fundo por widget", "Cada widget em seu cartão (bento)"),
                    C.toggle("toggle_compact_mode", "bar.styling_scope.compact_mode", scope.compact_mode, "󰘖", "Modo compacto", "Ícones, textos e paddings menores"),
                    C.toggle("toggle_auto_width_center", "bar.styling_scope.auto_width_center", scope.auto_width_center, "󰺕", "Cápsula centralizada", "Largura pelo conteúdo, no meio da tela"),
                    C.toggle("toggle_hide_center", "bar.styling_scope.hide_center", scope.hide_center or false, "󰓡", "Ocultar centro", "Deixa o meio da tela livre (HUD)"),
                    C.toggle("toggle_bar_asymmetric_left", "bar.styling_scope.asymmetric_left_bg", scope.asymmetric_left_bg or false, "󰘵", "Fundo assimétrico", "Fundo de destaque sólido na seção esquerda"),
                }, 2),
            }),
            C.section("Seções e acabamento", "Seções visíveis, opacidade e cor da borda.", {
                C.row({
                    C.toggle("toggle_cluster_left", "bar.cluster_left_visible", true, "󰘵", "Seção esquerda", "Exibe os módulos da esquerda"),
                    C.toggle("toggle_cluster_right", "bar.cluster_right_visible", true, "󰘵", "Seção direita", "Exibe os módulos da direita"),
                }),
                C.row({
                    C.slider("slider_bar_opacity", "bar.opacity", 1.0, 0.1, 1.0, 0.05, "󰺕", "Opacidade do fundo (%)",
                        function(v: number) return string.format("%d%%", math.floor(v * 100 + 0.5)) end),
                }),
                table.unpack(border_rows),
            }),
            C.section("Quadro da barra", "Arraste as fichas entre as vagas para organizar.", {
                C.drag_board(),
                C.row({
                    C.button("btn_add_custom_widget", "󰐕", "Novo widget personalizado (comando)", function()
                        Store.set("ui.settings.category", Widgets.add_custom())
                    end, true),
                }),
            }),
            C.section("Alocação dos widgets", "Organização acessível: seção, vaga e ordem de cada widget.", placement_cards()),
        }
    end

    local function render_tab_behavior()
        local autohide = Store.get("bar.autoHide", false) == true
        local behavior: { any } = {
            C.row({
                C.toggle("toggle_bar_autohide", "bar.autoHide", false, "󱂬", "Ocultar automaticamente", "Some quando uma janela encosta na barra"),
                C.toggle("toggle_exclusive_zone", "bar.exclusive_zone", true, "󰍹", "Reservar espaço", "Janelas não cobrem a barra visível"),
            }),
            C.row({
                C.toggle("toggle_bar_capsule_autohide", "bar.styling_scope.autohide", scope.autohide or false, "󰺕", "Ocultar cápsula", "Oculta a cápsula automaticamente"),
            }),
        }
        if autohide then
            table.insert(behavior, C.chips("chip_autohide_mode_", "bar.autohide_mode", "smart", {
                { value = "smart", label = "Inteligente", hint = "só com janela por cima" },
                { value = "always", label = "Sempre", hint = "aparece ao aproximar" },
            }))
            table.insert(behavior, C.grid({
                C.stepper("stepper_bar_autohide_delay", "Atraso para ocultar (ms)", "󰔚", tonumber(Store.get("bar.autoHideDelayMs", 250)) or 250, 150, 1000, 50, { 250, 450, 600, 800 }, function(v: number)
                    Store.set("bar.autoHideDelayMs", v)
                end),
                C.stepper("stepper_bar_trigger", "Faixa de revelação (px)", "󰁞", tonumber(Store.get("bar.trigger_height", 3)) or 3, 1, 12, 1, { 3, 6, 10 }, function(v: number)
                    Store.set("bar.trigger_height", v)
                end),
            }, 2))
            table.insert(behavior, C.row({
                C.toggle("btn_toggle_fs_guard", "bar.autohide_block_fullscreen", false, "󰍹", "Nunca sobre tela cheia", "Não revela por cima de jogos/vídeos"),
            }))
        end
        return {
            C.section("Visibilidade", "Como a barra divide a tela com as janelas.", behavior),
            C.section("Dicas", "Balões informativos sobre os widgets da barra.", {
                C.row({
                    C.toggle("toggle_bar_tooltips", "bar.tooltips", false, "󰋽", "Dicas ao passar o mouse", "Exibe balões de texto sobre os widgets da barra"),
                }),
            }),
            C.section("Camada", "Sobreposição da barra em relação às outras janelas.", {
                C.chips("chip_bar_layer_", "bar.layer", "top", {
                    { value = "top", label = "Acima das janelas" },
                    { value = "bottom", label = "Abaixo das janelas" },
                    { value = "overlay", label = "Sobreposição" },
                }),
            }),
            C.section("Monitores", "Em quais saídas a barra aparece.", {
                C.chips("chip_bar_monitor_", "bar.monitor_mode", "all", {
                    { value = "all", label = "Todos os monitores" },
                    { value = "primary", label = "Só o principal" },
                }),
            }),
        }
    end

    local tab_content = if active_tab == "geometry" then render_tab_geometry()
        elseif active_tab == "clusters" then render_tab_clusters()
        elseif active_tab == "behavior" then render_tab_behavior()
        else render_tab_formats()

    local center_widgets: { any } = {}
    for _, def in ipairs(Widgets.all()) do
        local enabled, pos = Widgets.placement(def)
        if enabled and pos == "center" then
            table.insert(center_widgets, def)
        end
    end

    local warning_banner: any = nil
    if active_preset_id == "corner_hud" and #center_widgets > 0 then
        local widget_items: { string } = {}
        for _, def in ipairs(center_widgets) do
            table.insert(widget_items, string.format("%s (%s)", def.label, def.id))
        end
        local list_text = table.concat(widget_items, ", ")
        warning_banner = Zenith.Box({
            id = "banner_corner_hud_warning",
            direction = "row",
            align_items = "center",
            gap = 10,
            width = "100%",
            max_width = C.content_width(),
            padding = { horizontal = 14, vertical = 10 },
            background = Theme.alpha(Theme.warning, 0.12),
            border_width = 1,
            border_color = Theme.warning,
            border_radius = Theme.radius.lg,
            children = {
                Zenith.Text({ text = "󰀦", font_size = Theme.font.headline, color = Theme.warning }),
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        Zenith.Text({
                            text = "O formato Cantos oculta o centro: mova estes widgets para as laterais",
                            font_size = Theme.font.label,
                            font_weight = "bold",
                            color = Theme.warning,
                            wrap = true,
                        }),
                        Zenith.Text({
                            text = list_text,
                            font_size = Theme.font.caption,
                            color = Theme.text,
                            wrap = true,
                        }),
                    },
                }),
            },
        })
    end

    local children: { any } = {
        live_preview(),
        Zenith.Box({
            direction = "row",
            gap = 4,
            width = "100%",
            max_width = C.content_width(),
            padding = 3,
            background = Theme.surface_variant,
            border_radius = Theme.radius.lg,
            children = {
                make_tab_button("formats", "Formatos", "󰘵"),
                make_tab_button("geometry", "Geometria", "󰆤"),
                make_tab_button("clusters", "Clusters & Superfície", "󰟀"),
                make_tab_button("behavior", "Comportamento", "󱂬"),
            },
        }),
    }
    if warning_banner then
        table.insert(children, warning_banner)
    end
    for _, node in ipairs(tab_content) do
        table.insert(children, node)
    end
    return C.page("settings_page_bar", "Configurações da Barra", "Formato, geometria, seções e comportamento da barra de status.", children)
end

return BarPage
