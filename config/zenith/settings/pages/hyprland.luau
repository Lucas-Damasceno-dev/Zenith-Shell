--!strict
-- Zenith Desktop Shell — Configurações: Compositor Hyprland
-- Painel nativo completo (estilo HyprMod) com controle ao vivo, perfis rápidos,
-- persistência isolada (~/.config/hypr/zenith-overrides.lua) e inspeção de monitores.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local WidgetSettings = Zenith.import("settings/components")
local HyprApply = Zenith.import("core/hypr_apply")

local C = WidgetSettings

-- Helper para chips de escolha única com live apply e auto-save
local function hypr_chips(id_prefix: string, key: string, default_val: any, options: { any })
    local current = Store.get(key, default_val)
    local items: { any } = {}
    for _, opt in ipairs(options) do
        local selected = current == opt.value
        local value = opt.value
        local labels: { any } = {
            Zenith.Text({
                text = opt.label,
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = if selected then Theme.primary else Theme.text,
                truncate = true,
            }),
        }
        if opt.hint then
            table.insert(labels, Zenith.Text({
                text = opt.hint,
                font_size = Theme.font.caption,
                color = if selected then Theme.primary else Theme.text_muted,
                truncate = true,
            }))
        end
        table.insert(items, Zenith.Box({
            id = opt.id or (id_prefix .. tostring(opt.value)),
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 2,
            flex_grow = 1,
            flex_basis = if #options > 4 then 80 else 0,
            min_width = 0,
            overflow = "hidden",
            height = if opt.hint then 48 else 36,
            padding = { horizontal = 8, vertical = 4 },
            background = if selected then Theme.primary_container else Theme.surface,
            border_width = 1,
            border_color = if selected then Theme.alpha(Theme.primary, 0.6) else Theme.hairline,
            border_radius = Theme.radius.md,
            hover_border_color = if selected then nil else Theme.outline,
            cursor = "pointer",
            on_click = function()
                HyprApply.set_and_apply(key, value)
            end,
            children = {
                Zenith.Box({
                    direction = "column",
                    align_items = "center",
                    justify_content = "center",
                    gap = 2,
                    width = "100%",
                    min_width = 0,
                    children = labels,
                }),
            },
        }))
    end
    if #options > 4 then
        return Zenith.Box({
            direction = "row",
            flex_wrap = "wrap",
            gap = 10,
            width = "100%",
            children = items,
        })
    else
        return C.row(items)
    end
end

-- Helper para ajuste numérico (stepper) com live apply e auto-save
local function hypr_stepper(id: string, key: string, label: string, icon: string, default_val: number, min_v: number, max_v: number, step: number, quick: { number }?, fmt: ((number) -> string)?)
    local val = tonumber(Store.get(key, default_val)) or default_val
    return C.stepper(id, label, icon, val, min_v, max_v, step, quick, function(new_v: number)
        HyprApply.set_and_apply(key, new_v)
    end, fmt)
end

-- Helper para toggle booleano com live apply e auto-save
local function hypr_toggle(id: string, key: string, default_val: boolean, icon: string, label: string, hint: string?)
    return C.toggle(id, key, default_val, icon, label, hint, function(new_v: boolean)
        HyprApply.set_and_apply(key, new_v)
    end)
end

-- Obtém lista de monitores de forma resiliente
local function get_outputs(): { any }
    local outs = nil
    if (Zenith :: any).outputs then
        if type((Zenith :: any).outputs) == "function" then
            local ok, res = pcall((Zenith :: any).outputs)
            if ok then outs = res end
        elseif type((Zenith :: any).outputs) == "table" then
            outs = (Zenith :: any).outputs
        end
    end
    if not outs and (Zenith :: any).Services then
        local s = (Zenith :: any).Services
        local fn = s.Outputs or s.outputs
        if type(fn) == "function" then
            local ok, res = pcall(fn)
            if ok then outs = res end
        end
    end
    if type(outs) == "table" then
        return outs
    end
    return {}
end

-- Obtém metadados do compositor ativo
local function get_compositor(): { kind: string, name: string, supports_hypr_config: boolean }
    local comp = nil
    if (Zenith :: any).Services then
        local s = (Zenith :: any).Services
        local fn = s.Compositor or s.compositor
        if type(fn) == "function" then
            local ok, res = pcall(fn)
            if ok and type(res) == "table" then
                comp = res
            end
        end
    end
    if comp then
        return {
            kind = tostring(comp.kind or "hyprland"),
            name = tostring(comp.name or "Hyprland"),
            supports_hypr_config = if comp.supports_hypr_config ~= nil then comp.supports_hypr_config else true,
        }
    end
    return { kind = "hyprland", name = "Hyprland", supports_hypr_config = true }
end

-- Obtém janelas e clientes ativos
local function get_clients(): { any }
    local cls = nil
    if (Zenith :: any).Services then
        local s = (Zenith :: any).Services
        local fn = s.Clients or s.clients
        if type(fn) == "function" then
            local ok, res = pcall(fn)
            if ok and type(res) == "table" then
                cls = res
            end
        end
    end
    if type(cls) == "table" then
        return cls
    end
    return {}
end

-- Chips compactos para seleção de Curva Bézier HyprMod
local function hypr_bezier_chips()
    local current = Store.get("hyprland.animations.bezier_preset", "smooth")
    local items: { any } = {}
    for _, opt in ipairs(HyprApply.BEZIER_PRESETS) do
        local selected = current == opt.id
        local id_val = opt.id
        table.insert(items, Zenith.Box({
            id = "chip_hypr_bezier_" .. id_val,
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 2,
            flex_grow = 1,
            flex_basis = 80,
            min_width = 0,
            overflow = "hidden",
            height = 48,
            padding = { horizontal = 8, vertical = 4 },
            background = if selected then Theme.primary_container else Theme.surface,
            border_width = 1,
            border_color = if selected then Theme.alpha(Theme.primary, 0.6) else Theme.hairline,
            border_radius = Theme.radius.md,
            hover_border_color = if selected then nil else Theme.outline,
            cursor = "pointer",
            on_click = function()
                HyprApply.apply_bezier(id_val)
            end,
            children = {
                Zenith.Box({
                    direction = "column",
                    align_items = "center",
                    justify_content = "center",
                    gap = 2,
                    width = "100%",
                    min_width = 0,
                    children = {
                        Zenith.Text({
                            text = opt.name,
                            font_size = Theme.font.caption,
                            font_weight = "bold",
                            color = if selected then Theme.primary else Theme.text,
                            truncate = true,
                        }),
                        Zenith.Text({
                            text = opt.curve,
                            font_size = Theme.font.caption,
                            color = if selected then Theme.primary else Theme.text_muted,
                            truncate = true,
                        }),
                    },
                }),
            },
        }))
    end
    return Zenith.Box({
        direction = "row",
        flex_wrap = "wrap",
        gap = 10,
        width = "100%",
        children = items,
    })
end

local function HyprlandPage()
    local active_tab = Store.get("ui.settings.hyprland_tab", "geral")

    local function make_tab_button(tab_id: string, label: string, icon: string)
        local is_current = active_tab == tab_id
        return Zenith.Box({
            id = "hypr_tab_btn_" .. tab_id,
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
                Store.set("ui.settings.hyprland_tab", tab_id)
            end,
            children = {
                Zenith.Text({ text = icon, font_size = Theme.font.title, color = if is_current then Theme.primary else Theme.text_muted }),
                Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = if is_current then "bold" else "medium", color = if is_current then Theme.primary else Theme.text, truncate = true }),
            },
        })
    end

    local tab_bar = Zenith.Box({
        id = "hyprland_tab_bar",
        direction = "row",
        gap = 4,
        width = "100%",
        max_width = C.content_width(),
        padding = 2,
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            make_tab_button("geral", "Geral & Layout", "󱂬"),
            make_tab_button("decoracao", "Decoração", "󰂵"),
            make_tab_button("animacoes", "Animações & Perf", "󰑮"),
            make_tab_button("entrada", "Entrada & Cursor", "󰌌"),
            make_tab_button("regras", "Regras & Binds", "󰄲"),
            make_tab_button("overrides", "Overrides & Monitores", "󰆓"),
        },
    })

    -- Banner condicional caso o hyprland.lua ainda não carregue o zenith-overrides.lua no boot
    local wired = HyprApply.is_wired()
    local banner: any = nil
    if not wired then
        banner = Zenith.Box({
            id = "hypr_nixos_persistence_banner",
            direction = "column",
            gap = 6,
            width = "100%",
            max_width = C.content_width(),
            padding = { horizontal = 12, vertical = 10 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    gap = 8,
                    width = "100%",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 8,
                            children = {
                                Zenith.Text({ text = "󰋼", font_size = Theme.font.title, color = Theme.warning }),
                                Zenith.Text({
                                    text = "Persistência no Boot do Hyprland",
                                    font_size = Theme.font.label,
                                    font_weight = "bold",
                                    color = Theme.text,
                                }),
                            },
                        }),
                        C.button("btn_copy_dofile_snippet", "󰆏", "Copiar linha", "copy:" .. HyprApply.DOFILE_SNIPPET, true),
                    },
                }),
                Zenith.Text({
                    text = "As mudanças são aplicadas ao vivo e salvas em ~/.config/hypr/zenith-overrides.lua. Para carregá-las no boot do Hyprland, inclua no final do seu hyprland.lua / hyprland.conf:",
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                    wrap = true,
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    width = "100%",
                    padding = { horizontal = 10, vertical = 6 },
                    background = Theme.surface_container_low,
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.sm,
                    children = {
                        Zenith.Text({
                            text = HyprApply.DOFILE_SNIPPET,
                            font_family = Theme.mono,
                            font_size = Theme.font.caption,
                            color = Theme.primary,
                            wrap = true,
                        }),
                    },
                }),
            },
        })
    end

    local tab_content: { any } = {}

    if active_tab == "geral" then
        table.insert(tab_content, C.section("Espaçamento & Bordas", "Gaps internos/externos, espessura da borda e redimensionamento", {
            C.row({
                hypr_stepper("stepper_hypr_gaps_in", "hyprland.general.gaps_in", "Gaps internos", "󰹑", 4, 0, 32, 1, { 0, 4, 8, 12 }),
                hypr_stepper("stepper_hypr_gaps_out", "hyprland.general.gaps_out", "Gaps externos", "󰹑", 8, 0, 48, 1, { 0, 8, 16, 24 }),
            }),
            C.row({
                hypr_stepper("stepper_hypr_border_size", "hyprland.general.border_size", "Espessura da borda", "󰒃", 2, 0, 8, 1, { 0, 1, 2, 4 }),
                hypr_toggle("toggle_hypr_resize_on_border", "hyprland.general.resize_on_border", true, "󰩨", "Redimensionar na borda", "Permite arrastar bordas para redimensionar"),
            }),
            C.row({
                hypr_toggle("toggle_hypr_allow_tearing", "hyprland.general.allow_tearing", false, "󰹑", "Permitir tearing", "Latência mínima para jogos (requer suporte de GPU)"),
            }),
        }))

        table.insert(tab_content, C.section("Layout de Janelas", "Algoritmo de divisão e organização das janelas na tela", {
            hypr_chips("chip_hypr_layout_", "hyprland.general.layout", "dwindle", {
                { value = "dwindle", label = "Dwindle", hint = "Árvore binária de divisões dinâmicas" },
                { value = "master", label = "Master", hint = "Janela principal com pilha lateral de janelas" },
            }),
            C.row({
                hypr_toggle("toggle_hypr_dwindle_pseudotile", "hyprland.dwindle.pseudotile", true, "󱂬", "Pseudotile (Dwindle)", "Preserva proporção original de janelas ao dividir"),
                hypr_toggle("toggle_hypr_dwindle_preserve_split", "hyprland.dwindle.preserve_split", true, "󰤉", "Preservar divisões (Dwindle)", "Mantém arranjo das divisões ao fechar janelas"),
            }),
            Zenith.Text({ text = "Opções do Layout Master", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            hypr_chips("chip_hypr_master_orient_", "hyprland.master.orientation", "left", {
                { value = "left", label = "Esquerda" },
                { value = "right", label = "Direita" },
                { value = "top", label = "Cima" },
                { value = "bottom", label = "Baixo" },
                { value = "center", label = "Centro" },
            }),
            C.row({
                hypr_stepper("stepper_hypr_master_mfact", "hyprland.master.mfact", "Proporção master (mfact)", "󰙅", 0.55, 0.25, 0.85, 0.05, { 0.50, 0.55, 0.60, 0.65 }, function(v) return string.format("%.2f", v) end),
            }),
        }))

    elseif active_tab == "decoracao" then
        table.insert(tab_content, C.section("Cantos & Opacidade", "Arredondamento das janelas e controle de transparência e escurecimento", {
            C.row({
                hypr_stepper("stepper_hypr_rounding", "hyprland.decoration.rounding", "Raio dos cantos", "󰝤", 10, 0, 24, 1, { 0, 6, 10, 14, 18 }),
                hypr_stepper("stepper_hypr_active_opacity", "hyprland.decoration.active_opacity", "Opacidade ativa", "󰂵", 1.0, 0.5, 1.0, 0.05, { 0.85, 0.90, 0.95, 1.0 }, function(v) return string.format("%.2f", v) end),
            }),
            C.row({
                hypr_stepper("stepper_hypr_inactive_opacity", "hyprland.decoration.inactive_opacity", "Opacidade inativa", "󰂵", 0.95, 0.5, 1.0, 0.05, { 0.80, 0.85, 0.90, 0.95 }, function(v) return string.format("%.2f", v) end),
                hypr_stepper("stepper_hypr_dim_strength", "hyprland.decoration.dim_strength", "Intensidade do escurecimento", "󰃟", 0.15, 0.0, 0.6, 0.05, { 0.10, 0.15, 0.20, 0.30 }, function(v) return string.format("%.2f", v) end),
            }),
            C.row({
                hypr_toggle("toggle_hypr_dim_inactive", "hyprland.decoration.dim_inactive", false, "󰃟", "Escurecer janelas inativas", "Aplica sombreamento leve em janelas sem foco"),
            }),
        }))

        table.insert(tab_content, C.section("Desfoque (Blur)", "Efeito de blur sob janelas transparentes e superfícies Wayland", {
            C.row({
                hypr_toggle("toggle_hypr_blur_enabled", "hyprland.decoration.blur.enabled", true, "󰂵", "Ativar Blur", "Desfoque de fundo sob superfícies translúcidas"),
                hypr_stepper("stepper_hypr_blur_size", "hyprland.decoration.blur.size", "Tamanho do blur", "󰂵", 6, 1, 16, 1, { 3, 6, 8, 12 }),
            }),
            C.row({
                hypr_stepper("stepper_hypr_blur_passes", "hyprland.decoration.blur.passes", "Passes de blur", "󰂵", 2, 1, 6, 1, { 1, 2, 3, 4 }),
                hypr_stepper("stepper_hypr_blur_vibrancy", "hyprland.decoration.blur.vibrancy", "Vivacidade do blur", "󰏘", 0.17, 0.0, 1.0, 0.05, { 0.0, 0.17, 0.30, 0.50 }, function(v) return string.format("%.2f", v) end),
            }),
            C.row({
                hypr_toggle("toggle_hypr_blur_xray", "hyprland.decoration.blur.xray", false, "󰈈", "Modo Raio-X", "Janelas flutuantes veem wallpaper direto através do blur"),
                hypr_toggle("toggle_hypr_blur_new_opt", "hyprland.decoration.blur.new_optimizations", true, "󰓅", "Novas Otimizações", "Otimizações de performance nos shaders de blur"),
            }),
        }))

        table.insert(tab_content, C.section("Sombras", "Projeção de sombras sob as janelas ativas e inativas", {
            C.row({
                hypr_toggle("toggle_hypr_shadow_enabled", "hyprland.decoration.shadow.enabled", true, "󰡊", "Ativar Sombras", "Desenha sombras suaves sob as janelas"),
                hypr_stepper("stepper_hypr_shadow_range", "hyprland.decoration.shadow.range", "Alcance da sombra", "󰡊", 12, 0, 40, 2, { 0, 8, 12, 16, 24 }),
            }),
            C.row({
                hypr_stepper("stepper_hypr_shadow_power", "hyprland.decoration.shadow.render_power", "Potência da sombra", "󰡊", 3, 1, 4, 1, { 1, 2, 3, 4 }),
            }),
        }))

    elseif active_tab == "animacoes" then
        local preset_cards: { any } = {}
        for _, p in ipairs(HyprApply.PRESETS) do
            table.insert(preset_cards, Zenith.Box({
                id = "hypr_preset_" .. p.id,
                direction = "column",
                gap = 4,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                padding = { horizontal = 12, vertical = 10 },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                hover_border_color = Theme.outline,
                cursor = "pointer",
                on_click = function()
                    HyprApply.apply_preset(p.id)
                end,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 8,
                        children = {
                            Zenith.Text({ text = p.icon, font_size = Theme.font.title, color = Theme.primary }),
                            Zenith.Text({ text = p.name, font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                        },
                    }),
                    Zenith.Text({ text = p.desc, font_size = Theme.font.caption, color = Theme.text_muted, wrap = true }),
                },
            }))
        end

        table.insert(tab_content, C.section("Perfis Rápidos", "Configurações completas de estética e desempenho em um único clique", {
            C.grid(preset_cards, 2),
        }))

        table.insert(tab_content, C.section("Animações & Vídeo", "Transições de janelas, workspaces e taxa de atualização adaptativa", {
            C.row({
                hypr_toggle("toggle_hypr_animations_enabled", "hyprland.animations.enabled", true, "󰑮", "Ativar Animações", "Transições suaves de janelas e workspaces"),
                hypr_toggle("toggle_hypr_misc_vfr", "hyprland.misc.vfr", true, "󱎫", "Taxa Variável (VFR)", "Taxa de quadros variável — economiza bateria/CPU"),
            }),
            C.row({
                hypr_stepper("stepper_hypr_anim_speed", "hyprland.animations.speed", "Velocidade da animação", "󰑮", 1.0, 0.2, 3.0, 0.1, { 0.5, 1.0, 1.5, 2.0 }, function(v) return string.format("%.1fx", v) end),
            }),
            Zenith.Text({ text = "Curvas Bézier (HyprMod)", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            hypr_bezier_chips(),
            Zenith.Text({ text = "Taxa de Atualização Variável (VRR)", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            hypr_chips("chip_hypr_vrr_", "hyprland.misc.vrr", 0, {
                { value = 0, label = "0: Desligado", hint = "Sem VRR / Adaptive Sync" },
                { value = 1, label = "1: Sempre", hint = "VRR ativo em todas as janelas" },
                { value = 2, label = "2: Tela cheia", hint = "VRR ativo apenas em tela cheia" },
            }),
        }))

        table.insert(tab_content, C.section("Sistema & DPMS", "Gerenciamento de energia dos monitores e comportamento ao inicializar", {
            C.row({
                hypr_toggle("toggle_hypr_disable_logo", "hyprland.misc.disable_hyprland_logo", true, "󰊠", "Desativar logo", "Não renderizar logo do Hyprland no fundo"),
                hypr_toggle("toggle_hypr_disable_splash", "hyprland.misc.disable_splash_rendering", true, "󰏘", "Desativar splash", "Não exibir tela de inicialização"),
            }),
            C.row({
                hypr_toggle("toggle_hypr_mouse_dpms", "hyprland.misc.mouse_move_enables_dpms", true, "󰍽", "Mouse acorda tela", "Mover cursor acorda telas em repouso"),
                hypr_toggle("toggle_hypr_key_dpms", "hyprland.misc.key_press_enables_dpms", true, "󰌌", "Teclado acorda tela", "Pressionar tecla acorda telas em repouso"),
            }),
            C.row({
                hypr_toggle("toggle_hypr_focus_activate", "hyprland.misc.focus_on_activate", false, "󰖲", "Focar ao ativar", "Transfere foco quando app requisitar ativação"),
            }),
        }))

    elseif active_tab == "entrada" then
        table.insert(tab_content, C.section("Teclado", "Layout, taxa de repetição de teclas e comportamento", {
            C.row({
                C.text_field("field_hypr_kb_layout", "hyprland.input.kb_layout", "br", "󰌌", "Layout do teclado", "br", function(text)
                    HyprApply.set_and_apply("hyprland.input.kb_layout", text)
                end),
                C.text_field("field_hypr_kb_variant", "hyprland.input.kb_variant", "", "󰌌", "Variante do teclado", "abnt2", function(text)
                    HyprApply.set_and_apply("hyprland.input.kb_variant", text)
                end),
            }),
            C.row({
                hypr_stepper("stepper_hypr_repeat_rate", "hyprland.input.repeat_rate", "Taxa de repetição", "󰌌", 35, 10, 80, 5, { 25, 35, 50 }),
                hypr_stepper("stepper_hypr_repeat_delay", "hyprland.input.repeat_delay", "Atraso de repetição", "󰌌", 300, 150, 800, 50, { 250, 300, 400, 600 }),
            }),
            C.row({
                hypr_toggle("toggle_hypr_numlock_default", "hyprland.input.numlock_by_default", false, "󰎦", "NumLock ativo", "Habilita teclado numérico por padrão"),
            }),
        }))

        table.insert(tab_content, C.section("Mouse & Foco", "Sensibilidade, perfil de aceleração do cursor e rastreamento de foco", {
            Zenith.Text({ text = "Comportamento do Foco ao Mover o Cursor", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            hypr_chips("chip_hypr_follow_mouse_", "hyprland.input.follow_mouse", 1, {
                { value = 0, label = "0: Clique", hint = "Foco apenas com clique do mouse" },
                { value = 1, label = "1: Cursor", hint = "Foco acompanha a posição do cursor" },
                { value = 2, label = "2: Solto", hint = "Foco desanexado do cursor" },
                { value = 3, label = "3: Estrito", hint = "Foco estritamente bloqueado no cursor" },
            }),
            C.row({
                hypr_stepper("stepper_hypr_sensitivity", "hyprland.input.sensitivity", "Sensibilidade do mouse", "󰍽", 0.0, -1.0, 1.0, 0.1, { -0.5, 0.0, 0.5 }, function(v) return string.format("%.1f", v) end),
            }),
            Zenith.Text({ text = "Perfil de Aceleração", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            hypr_chips("chip_hypr_accel_profile_", "hyprland.input.accel_profile", "flat", {
                { value = "flat", label = "Linear (flat)", hint = "Velocidade constante sem aceleração" },
                { value = "adaptive", label = "Adaptativo", hint = "Aceleração conforme a velocidade do movimento" },
            }),
        }))

        table.insert(tab_content, C.section("Touchpad", "Rolagem natural, toques e proteção contra digitação acidental", {
            C.row({
                hypr_toggle("toggle_hypr_natural_scroll", "hyprland.input.touchpad.natural_scroll", true, "󰛴", "Rolagem natural", "Inverte a direção de rolagem do touchpad"),
                hypr_toggle("toggle_hypr_tap_to_click", "hyprland.input.touchpad.tap_to_click", true, "󰟀", "Toque para clicar", "Permite clicar tocando na superfície"),
            }),
            C.row({
                hypr_toggle("toggle_hypr_disable_typing", "hyprland.input.touchpad.disable_while_typing", true, "󰌌", "Desativar ao digitar", "Evita toques acidentais durante digitação"),
                hypr_stepper("stepper_hypr_scroll_factor", "hyprland.input.touchpad.scroll_factor", "Fator de rolagem", "󰛴", 1.0, 0.2, 3.0, 0.2, { 0.5, 1.0, 1.5, 2.0 }, function(v) return string.format("%.1f", v) end),
            }),
        }))

        table.insert(tab_content, C.section("Gestos & Cursor", "Navegação por gestos no touchpad e comportamento do cursor", {
            C.row({
                hypr_toggle("toggle_hypr_workspace_swipe", "hyprland.gestures.workspace_swipe", true, "󰟀", "Swipe de workspace", "Alterna workspaces ao deslizar dedos no touchpad"),
                hypr_stepper("stepper_hypr_swipe_fingers", "hyprland.gestures.workspace_swipe_fingers", "Dedos para swipe", "󰟀", 3, 3, 5, 1, { 3, 4 }),
            }),
            C.row({
                hypr_stepper("stepper_hypr_swipe_distance", "hyprland.gestures.workspace_swipe_distance", "Distância do swipe (px)", "󰛴", 300, 100, 800, 50, { 200, 300, 400 }),
                hypr_stepper("stepper_hypr_cursor_inactive", "hyprland.cursor.inactive_timeout", "Ocultar cursor inativo (s)", "󰍽", 5, 0, 60, 5, { 0, 3, 5, 10 }),
            }),
            C.row({
                hypr_toggle("toggle_hypr_no_hardware_cursors", "hyprland.cursor.no_hardware_cursors", false, "󰍽", "Cursor por software", "Renderiza cursor por software caso haja glitches de GPU"),
            }),
        }))

    elseif active_tab == "regras" then
        table.insert(tab_content, C.section("Sistema & Compatibilidade", "Ajustes de emulação XWayland e registros de depuração", {
            C.row({
                hypr_toggle("toggle_hypr_xwayland_zero_scaling", "hyprland.xwayland.force_zero_scaling", true, "󰖲", "Escala zero no XWayland", "Evita borrões em aplicativos legados X11"),
                hypr_toggle("toggle_hypr_debug_disable_logs", "hyprland.debug.disable_logs", true, "󰋼", "Desativar logs de debug", "Economiza CPU e espaço de log no journal"),
            }),
        }))

        table.insert(tab_content, C.section("Atalhos do Teclado", "Visualizador interativo de todas as combinações de teclas registradas", {
            C.row({
                C.button("btn_open_cheatsheet", "󰌌", "Abrir CheatSheet de Atalhos", function()
                    Zenith.action("popup:toggle:CheatSheet")
                end, true),
            }),
        }))

        local clients = get_clients()
        local client_rows: { any } = {}
        if #clients == 0 then
            table.insert(client_rows, Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = Theme.space.sm,
                padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Text({ text = "󰖲", font_size = Theme.font.title, color = Theme.text_muted }),
                    Zenith.Text({
                        text = "Nenhuma janela ativa reportada pelo compositor no momento.",
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }),
                },
            }))
        else
            for i, c in ipairs(clients) do
                local cls_name = if type(c.class) == "string" and c.class ~= "" then c.class else "Sem classe"
                local win_title = if type(c.title) == "string" and c.title ~= "" then c.title else cls_name
                local ws_num = if type(c.workspace) == "number" then tostring(c.workspace) else "?"
                local is_floating = (c :: any).floating == true

                table.insert(client_rows, Zenith.Box({
                    id = "hypr_client_row_" .. tostring(i),
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    gap = Theme.space.sm,
                    width = "100%",
                    padding = { horizontal = Theme.space.md, vertical = Theme.space.xs },
                    background = Theme.surface,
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
                                Zenith.Text({ text = "󱂬", font_size = Theme.font.body, color = Theme.primary }),
                                Zenith.Box({
                                    direction = "column",
                                    gap = 2,
                                    flex_grow = 1,
                                    min_width = 0,
                                    children = {
                                        Zenith.Text({
                                            text = cls_name,
                                            font_family = Theme.mono,
                                            font_size = Theme.font.label,
                                            font_weight = "bold",
                                            color = Theme.text,
                                            truncate = true,
                                        }),
                                        Zenith.Text({
                                            text = win_title,
                                            font_size = Theme.font.caption,
                                            color = Theme.text_muted,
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
                            children = {
                                Zenith.Box({
                                    padding = { horizontal = 6, vertical = 2 },
                                    background = Theme.primary_container,
                                    border_radius = Theme.radius.sm,
                                    children = {
                                        Zenith.Text({
                                            text = "WS " .. ws_num,
                                            font_family = Theme.mono,
                                            font_size = Theme.font.caption,
                                            font_weight = "bold",
                                            color = Theme.primary,
                                        }),
                                    },
                                }),
                                Zenith.Box({
                                    padding = { horizontal = 6, vertical = 2 },
                                    background = if is_floating then Theme.surface_variant else Theme.surface_container_low,
                                    border_radius = Theme.radius.sm,
                                    children = {
                                        Zenith.Text({
                                            text = if is_floating then "Flutuante" else "Tiled",
                                            font_size = Theme.font.caption,
                                            color = Theme.text_muted,
                                        }),
                                    },
                                }),
                            },
                        }),
                    },
                }))
            end
        end

        table.insert(tab_content, C.section("Janelas Abertas & Regras (Window Rules)", "Classes e propriedades das janelas ativas para criação de regras de janela", client_rows))

    elseif active_tab == "overrides" then
        table.insert(tab_content, C.section("Persistência & Sincronização", "Salvar e sincronizar customizações com zenith-overrides.lua", {
            hypr_toggle("toggle_hypr_auto_save", "hyprland.auto_save", true, "󰆓", "Salvar automaticamente em zenith-overrides.lua", "Grava imediatamente todas as alterações em disco"),
            Zenith.Box({
                direction = "row",
                flex_wrap = "wrap",
                gap = 8,
                width = "100%",
                children = {
                    C.button("btn_hypr_save_now", "󰆓", "Salvar agora", function()
                        HyprApply.save_overrides()
                    end, true),
                    C.button("btn_hypr_apply_all", "󰑮", "Aplicar tudo", function()
                        HyprApply.apply_all()
                    end),
                    C.button("btn_hypr_sync_from", "󰓦", "Sincronizar do Hyprland", function()
                        HyprApply.sync_from_hyprland()
                    end),
                    C.button("btn_hypr_reload_comp", "󰑓", "Recarregar compositor", function()
                        HyprApply.reload()
                    end),
                    C.confirm_button("btn_hypr_reset_defaults", "󰦛", "Restaurar padrões", function()
                        Store.reset("hyprland")
                        HyprApply.save_overrides()
                    end),
                },
            }),
        }))

        -- Alterações pendentes
        local pending = HyprApply.pending_entries()
        local pending_nodes: { any } = {}
        if #pending == 0 then
            table.insert(pending_nodes, Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                padding = { horizontal = 12, vertical = 10 },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Text({ text = "󰄲", font_size = Theme.font.title, color = Theme.success }),
                    Zenith.Text({
                        text = "Nenhuma alteração pendente — todas as opções correspondem aos padrões do sistema.",
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }),
                },
            }))
        else
            for _, item in ipairs(pending) do
                table.insert(pending_nodes, Zenith.Box({
                    id = "hypr_pending_" .. item.hypr_key,
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    gap = 8,
                    width = "100%",
                    padding = { horizontal = 12, vertical = 6 },
                    background = Theme.surface,
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.md,
                    children = {
                        Zenith.Box({
                            direction = "column",
                            gap = 2,
                            flex_grow = 1,
                            flex_basis = 0,
                            min_width = 0,
                            children = {
                                Zenith.Text({ text = item.label, font_size = Theme.font.label, font_weight = "medium", color = Theme.text }),
                                Zenith.Text({ text = item.hypr_key, font_family = Theme.mono, font_size = Theme.font.caption, color = Theme.text_muted }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 10,
                            children = {
                                Zenith.Box({
                                    padding = { horizontal = 8, vertical = 2 },
                                    background = Theme.primary_container,
                                    border_radius = Theme.radius.sm,
                                    children = {
                                        Zenith.Text({ text = item.value, font_family = Theme.mono, font_size = Theme.font.caption, font_weight = "bold", color = Theme.primary }),
                                    },
                                }),
                                C.button("btn_reset_key_" .. item.hypr_key, "󰦛", "Redefinir", function()
                                    Store.reset(item.store_key)
                                    HyprApply.apply_option(item.store_key, Store.get(item.store_key, nil))
                                    if Store.get("hyprland.auto_save", true) == true then
                                        HyprApply.save_overrides()
                                    end
                                end),
                            },
                        }),
                    },
                }))
            end
        end

        table.insert(tab_content, C.section("Alterações Pendentes (zenith-overrides.lua)", "Valores modificados ativos em relação aos padrões do sistema", pending_nodes))

        -- Monitores detectados
        local outputs = get_outputs()
        local output_nodes: { any } = {}
        if #outputs == 0 then
            table.insert(output_nodes, Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                padding = { horizontal = 12, vertical = 10 },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Text({ text = "󰍹", font_size = Theme.font.title, color = Theme.text_muted }),
                    Zenith.Text({
                        text = "Nenhum monitor reportado pelo compositor no momento.",
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }),
                },
            }))
        else
            for _, o in ipairs(outputs) do
                local name_str = if type(o.name) == "string" and o.name ~= "" then o.name else "Monitor"
                local w = tonumber(o.width) or 0
                local h = tonumber(o.height) or 0
                local res_str = string.format("%d×%d", w, h)
                local extra_str = ""
                if o.refresh_rate then
                    extra_str = string.format(" @ %dHz", math.floor(tonumber(o.refresh_rate) or 60))
                elseif o.scale then
                    extra_str = string.format(" (escala %.2fx)", tonumber(o.scale) or 1)
                end

                table.insert(output_nodes, Zenith.Box({
                    id = "hypr_monitor_" .. name_str,
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    padding = { horizontal = 12, vertical = 8 },
                    background = Theme.surface_variant,
                    border_width = 1,
                    border_color = Theme.hairline,
                    border_radius = Theme.radius.md,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 8,
                            children = {
                                Zenith.Text({ text = "󰍹", font_size = Theme.font.title, color = Theme.primary }),
                                Zenith.Text({ text = name_str, font_family = Theme.mono, font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                            },
                        }),
                        Zenith.Text({
                            text = res_str .. extra_str,
                            font_family = Theme.mono,
                            font_size = Theme.font.caption,
                            color = Theme.text_muted,
                        }),
                    },
                }))
            end
        end

        table.insert(tab_content, C.section("Monitores Detectados", "Saídas ativas reportadas pela sessão Wayland/Hyprland", output_nodes))
    end

    local comp = get_compositor()
    local comp_banner: any = nil
    if not comp.supports_hypr_config then
        comp_banner = Zenith.Box({
            id = "hypr_compositor_readonly_banner",
            direction = "row",
            align_items = "center",
            gap = Theme.space.sm,
            width = "100%",
            max_width = C.content_width(),
            padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Text({ text = "󰌌", font_size = Theme.font.title, color = Theme.warning }),
                Zenith.Text({
                    text = "Compositor ativo: " .. comp.name .. " — ajustes específicos do Hyprland ficam em modo somente leitura",
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                    truncate = true,
                }),
            },
        })
    end

    local children: { any } = { tab_bar }
    if comp_banner then
        table.insert(children, comp_banner)
    end
    if banner then
        table.insert(children, banner)
    end
    for _, node in ipairs(tab_content) do
        table.insert(children, node)
    end

    return C.page(
        "settings_page_hyprland",
        "Hyprland",
        "Configuração completa de janelas, estética e performance do compositor Wayland",
        children
    )
end

return HyprlandPage
