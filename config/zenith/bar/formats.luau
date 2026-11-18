--!strict
-- Zenith Desktop Shell — Catálogo de Formatos da Barra (bar_format / layout_mode)
-- 10 formatos normativos + 4 experimentais (status = "construction"), com geometria, styling_scope e shape

export type BarGeometry = {
    height: number,
    margin_top: number,
    margin_bottom: number,
    margin_horizontal: number,
    module_gap: number,
    radius_top: number,
    radius_bottom: number,
    border_width: number,
    padding_horizontal: number,
    padding_vertical: number,
}

export type BarStylingScope = {
    root_background: boolean,
    section_background: boolean,
    widget_background: boolean,
    compact_mode: boolean,
    auto_width_center: boolean,
    hide_center: boolean?,
    asymmetric_left_bg: boolean?,
    autohide: boolean?,
    -- Compacto automático em saídas com largura lógica <= N px (Quickshell: compactMode em telas <= 1366)
    auto_compact_width: number?,
}

-- Forma geométrica que bar/init renderiza (desacopla o desenho do id do preset):
-- bar (faixa/ilhas) | capsule (cápsula central) | notch (cápsula com borda reta colada à tela)
-- | flush (faixa com borda reta colada à tela) | split_notches | bezel_concave | bezel_rails
export type BarShape = "bar" | "capsule" | "notch" | "flush" | "split_notches" | "bezel_concave" | "bezel_rails"

export type BarFormatDefinition = {
    id: string,
    shape: BarShape,
    name: string,
    subtitle: string,
    description: string,
    icon: string,
    status: string?,
    geometry: BarGeometry,
    styling_scope: BarStylingScope,
}

local Formats: { [string]: BarFormatDefinition } = {}

Formats["quickshell"] = {
    id = "quickshell",
    shape = "bar",
    name = "Quickshell",
    subtitle = "Barra flutuante Caelestia",
    description = "Barra flutuante translúcida com pílulas Material 3, cantos arredondados r16, margem simétrica e espaçamentos idênticos à Quickshell.",
    icon = "󱄅",
    geometry = {
        height = 40,
        margin_top = 6,
        margin_bottom = 4,
        margin_horizontal = 12,
        module_gap = 6,
        radius_top = 16,
        radius_bottom = 16,
        border_width = 1,
        padding_horizontal = 12,
        padding_vertical = 4,
    },
    styling_scope = {
        root_background = true,
        section_background = false,
        widget_background = true,
        compact_mode = false,
        auto_width_center = false,
        auto_compact_width = 1366,
    },
}

Formats["continuous"] = {
    id = "continuous",
    shape = "bar",
    name = "Contínua",
    subtitle = "Borda a borda",
    description = "Barra única preenchendo 100% da largura da tela, colada às bordas com reserva vertical total.",
    icon = "󰘵",
    geometry = {
        height = 32,
        margin_top = 0,
        margin_bottom = 0,
        margin_horizontal = 0,
        module_gap = 8,
        radius_top = 0,
        radius_bottom = 0,
        border_width = 0,
        padding_horizontal = 14,
        padding_vertical = 0,
    },
    styling_scope = {
        root_background = true,
        section_background = false,
        widget_background = false,
        compact_mode = false,
        auto_width_center = false,
    },
}

Formats["floating"] = {
    id = "floating",
    shape = "bar",
    name = "Flutuante",
    subtitle = "Faixa destacada",
    description = "Barra única quase total, destacada das bordas com cantos arredondados e margens simétricas.",
    icon = "󰖰",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 8,
        margin_horizontal = 12,
        module_gap = 8,
        radius_top = 14,
        radius_bottom = 14,
        border_width = 1,
        padding_horizontal = 14,
        padding_vertical = 4,
    },
    styling_scope = {
        root_background = true,
        section_background = false,
        widget_background = false,
        compact_mode = false,
        auto_width_center = false,
    },
}

Formats["island"] = {
    id = "island",
    shape = "capsule",
    name = "Ilha Dinâmica",
    subtitle = "Cápsula central",
    description = "Uma única cápsula centralizada com bordas em pílula completa (999px) que se ajusta ao conteúdo.",
    icon = "󰺕",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 8,
        margin_horizontal = 0,
        module_gap = 10,
        radius_top = 999,
        radius_bottom = 999,
        border_width = 1,
        padding_horizontal = 20,
        padding_vertical = 4,
    },
    styling_scope = {
        root_background = true,
        section_background = false,
        widget_background = false,
        compact_mode = false,
        auto_width_center = true,
        auto_compact_width = 1366,
    },
}

Formats["compact"] = {
    id = "compact",
    shape = "bar",
    name = "Compacta",
    subtitle = "Perfil reduzido",
    description = "Versão de altura reduzida e densidade máxima com ocultação automática de rótulos secundários.",
    icon = "󰍹",
    geometry = {
        height = 24,
        margin_top = 4,
        margin_bottom = 0,
        margin_horizontal = 8,
        module_gap = 6,
        radius_top = 8,
        radius_bottom = 8,
        border_width = 1,
        padding_horizontal = 8,
        padding_vertical = 2,
    },
    styling_scope = {
        root_background = true,
        section_background = false,
        widget_background = false,
        compact_mode = true,
        auto_width_center = false,
    },
}

Formats["split_islands"] = {
    id = "split_islands",
    shape = "bar",
    name = "Módulos Separados",
    subtitle = "Três ilhas",
    description = "Sem fundo contínuo. Divide a barra em 3 ilhas independentes para Esquerda, Centro e Direita.",
    icon = "󰟀",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 8,
        margin_horizontal = 12,
        module_gap = 8,
        radius_top = 12,
        radius_bottom = 12,
        border_width = 1,
        padding_horizontal = 0,
        padding_vertical = 0,
    },
    styling_scope = {
        root_background = false,
        section_background = true,
        widget_background = false,
        compact_mode = false,
        auto_width_center = false,
        hide_center = false,
    },
}

Formats["segmented"] = {
    id = "segmented",
    shape = "bar",
    name = "Segmentada",
    subtitle = "Bento por widget",
    description = "Cada widget ou micro-grupo é renderizado em seu próprio card independente com gap dedicado.",
    icon = "󰕰",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 8,
        margin_horizontal = 12,
        module_gap = 6,
        radius_top = 10,
        radius_bottom = 10,
        border_width = 1,
        padding_horizontal = 0,
        padding_vertical = 0,
    },
    styling_scope = {
        root_background = false,
        section_background = false,
        widget_background = true,
        compact_mode = false,
        auto_width_center = false,
    },
}

Formats["corner_hud"] = {
    id = "corner_hud",
    shape = "bar",
    name = "HUD de Cantos",
    subtitle = "Âncoras nos cantos",
    description = "Sem bloco central. Apenas duas âncoras nas extremidades, deixando o meio do monitor livre.",
    icon = "󰓡",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 8,
        margin_horizontal = 12,
        module_gap = 8,
        radius_top = 12,
        radius_bottom = 12,
        border_width = 1,
        padding_horizontal = 0,
        padding_vertical = 0,
    },
    styling_scope = {
        root_background = false,
        section_background = true,
        widget_background = false,
        compact_mode = false,
        auto_width_center = false,
        hide_center = true,
    },
}

Formats["notch_hugger"] = {
    id = "notch_hugger",
    shape = "notch",
    name = "Acoplada",
    subtitle = "Entalhe colado à tela",
    description = "Topo reto encostado na moldura superior e cantos inferiores arredondados em formato U invertido.",
    icon = "󰹑",
    geometry = {
        height = 32,
        margin_top = 0,
        margin_bottom = 0,
        margin_horizontal = 0,
        module_gap = 8,
        radius_top = 0,
        radius_bottom = 16,
        border_width = 1,
        padding_horizontal = 20,
        padding_vertical = 4,
    },
    styling_scope = {
        root_background = true,
        section_background = false,
        widget_background = false,
        compact_mode = false,
        auto_width_center = true,
        auto_compact_width = 1366,
    },
}

Formats["asymmetric"] = {
    id = "asymmetric",
    shape = "bar",
    name = "Assimétrica",
    subtitle = "Peso assimétrico",
    description = "Lado esquerdo em bloco sólido agrupado e lado direito em formato leve de ícones flutuantes.",
    icon = "󰘵",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 8,
        margin_horizontal = 12,
        module_gap = 8,
        radius_top = 12,
        radius_bottom = 12,
        border_width = 1,
        padding_horizontal = 0,
        padding_vertical = 0,
    },
    styling_scope = {
        root_background = false,
        section_background = false,
        widget_background = false,
        compact_mode = false,
        auto_width_center = false,
        asymmetric_left_bg = true,
    },
}

Formats["autohide_dock"] = {
    id = "autohide_dock",
    shape = "capsule",
    name = "Gaveta Oculta",
    subtitle = "Revela ao apontar",
    description = "Permanece recolhida com zero reserva de espaço e expande automaticamente sob aproximação do cursor.",
    icon = "󱂬",
    geometry = {
        height = 38,
        margin_top = 0,
        margin_bottom = 0,
        margin_horizontal = 16,
        module_gap = 8,
        radius_top = 0,
        radius_bottom = 16,
        border_width = 1,
        padding_horizontal = 16,
        padding_vertical = 4,
    },
    styling_scope = {
        root_background = true,
        section_background = false,
        widget_background = false,
        compact_mode = false,
        auto_width_center = true,
        autohide = true,
    },
}

Formats["caelestia"] = {
    id = "caelestia",
    shape = "flush",
    status = "construction",
    name = "Bezel Extension (Caelestia)",
    subtitle = "Moldura unibody",
    description = "Extensão orgânica da borda da tela. Zero margem superior, cantos superiores fundidos ao bezel e base com curva contínua elegante.",
    icon = "󰟀",
    geometry = {
        height = 36,
        margin_top = 0,
        margin_bottom = 0,
        margin_horizontal = 0,
        module_gap = 10,
        radius_top = 0,
        radius_bottom = 16,
        border_width = 1,
        padding_horizontal = 16,
        padding_vertical = 2,
    },
    styling_scope = {
        root_background = true,
        section_background = false,
        widget_background = false,
        compact_mode = false,
        auto_width_center = false,
    },
}

Formats["split_notches"] = {
    id = "split_notches",
    shape = "split_notches",
    status = "construction",
    name = "Notchs Independentes (Caelestia)",
    subtitle = "Orelhas sem barra",
    description = "Sem barra conectora entre eles! Cada cluster (esquerda, centro, direita) é um notch independente fundido diretamente na moldura da tela, com espaço 100% livre e transparente entre eles.",
    icon = "󰟀",
    geometry = {
        height = 36,
        margin_top = 0,
        margin_bottom = 0,
        margin_horizontal = 14,
        module_gap = 10,
        radius_top = 0,
        radius_bottom = 16,
        border_width = 1,
        padding_horizontal = 14,
        padding_vertical = 2,
    },
    styling_scope = {
        root_background = false,
        section_background = true,
        widget_background = false,
        compact_mode = false,
        auto_width_center = false,
    },
}

Formats["bezel_concave"] = {
    id = "bezel_concave",
    shape = "bezel_concave",
    status = "construction",
    name = "Bezel Contínua (Cantos Côncavos)",
    subtitle = "Cantos côncavos invertidos",
    description = "Barra contínua no teto onde as quinas inferiores esquerda e direita abrem curvas suaves para fora, encontrando a borda vertical da tela de forma orgânica.",
    icon = "󰟀",
    geometry = {
        height = 36,
        margin_top = 0,
        margin_bottom = 0,
        margin_horizontal = 0,
        module_gap = 10,
        radius_top = 0,
        radius_bottom = 16,
        border_width = 1,
        padding_horizontal = 20,
        padding_vertical = 2,
    },
    styling_scope = {
        root_background = true,
        section_background = false,
        widget_background = false,
        compact_mode = false,
        auto_width_center = false,
    },
}

Formats["bezel_rails"] = {
    id = "bezel_rails",
    shape = "bezel_rails",
    status = "construction",
    name = "Bezel Contínua + Moldura de Tela Completa",
    subtitle = "Moldura com trilhos laterais",
    description = "Barra contínua com cantos côncavos no teto que se estendem em moldura completa ao redor de toda a tela acompanhando as bordas (trilhos laterais, fundo e 4 cantos orgânicos).",
    icon = "󰍹",
    geometry = {
        height = 36,
        margin_top = 0,
        margin_bottom = 0,
        margin_horizontal = 0,
        module_gap = 10,
        radius_top = 0,
        radius_bottom = 16,
        border_width = 1,
        padding_horizontal = 20,
        padding_vertical = 2,
    },
    styling_scope = {
        root_background = true,
        section_background = false,
        widget_background = false,
        compact_mode = false,
        auto_width_center = false,
    },
}

local FormatsList: { BarFormatDefinition } = {
    Formats["quickshell"],
    Formats["continuous"],
    Formats["floating"],
    Formats["island"],
    Formats["compact"],
    Formats["split_islands"],
    Formats["segmented"],
    Formats["corner_hud"],
    Formats["notch_hugger"],
    Formats["asymmetric"],
    Formats["autohide_dock"],
    Formats["caelestia"],
    Formats["split_notches"],
    Formats["bezel_concave"],
    Formats["bezel_rails"],
}

local function get(id: string): BarFormatDefinition
    return Formats[id] or Formats["split_islands"]
end

local apply_raw: (store: any, p: BarFormatDefinition) -> ()

-- Aplica o preset em lote: geometria e styling_scope completos (chaves ausentes viram false).
-- styling_scope.autohide é só o padrão do preset; a preferência fica em bar.autoHide.
local function apply(store: any, id: string)
    local p = get(id)
    -- Um único passo de desfazer quando o Store suporta lotes
    if type(store.batch) == "function" then
        store.batch("Formato " .. p.name, function() apply_raw(store, p) end)
        return
    end
    apply_raw(store, p)
end

apply_raw = function(store: any, p: BarFormatDefinition)
    local sc = p.styling_scope
    store.set("bar.format_preset", p.id)
    store.set("bar.geometry", table.clone(p.geometry))
    store.set("bar.styling_scope", {
        root_background = sc.root_background == true,
        section_background = sc.section_background == true,
        widget_background = sc.widget_background == true,
        compact_mode = sc.compact_mode == true,
        auto_width_center = sc.auto_width_center == true,
        hide_center = sc.hide_center == true,
        asymmetric_left_bg = sc.asymmetric_left_bg == true,
    })
    store.set("bar.autoHide", sc.autohide == true)
end

return {
    map = Formats,
    list = FormatsList,
    get = get,
    apply = apply,
}
