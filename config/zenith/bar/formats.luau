--!strict
-- Zenith Desktop Shell — Catálogo de Formatos da Barra (bar_format / layout_mode)
-- Mapeamento normativo dos 10 formatos com geometria e styling_scope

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
}

export type BarFormatDefinition = {
    id: string,
    name: string,
    subtitle: string,
    description: string,
    icon: string,
    status: string?,
    geometry: BarGeometry,
    styling_scope: BarStylingScope,
}

local Formats: { [string]: BarFormatDefinition } = {}

Formats["continuous"] = {
    id = "continuous",
    name = "Contínua",
    subtitle = "Edge-to-Edge",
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
    name = "Flutuante",
    subtitle = "Docked Pill",
    description = "Barra única quase total, destacada das bordas com cantos arredondados e margens simétricas.",
    icon = "󰖰",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 0,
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
    name = "Ilha Dinâmica",
    subtitle = "Dynamic Island",
    description = "Uma única cápsula centralizada com bordas em pílula completa (999px) que se ajusta ao conteúdo.",
    icon = "󰺕",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 0,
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
    },
}

Formats["compact"] = {
    id = "compact",
    name = "Compacta",
    subtitle = "Minimal Pill",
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
    name = "Módulos Separados",
    subtitle = "Multi-Island",
    description = "Sem fundo contínuo. Divide a barra em 3 ilhas independentes para Esquerda, Centro e Direita.",
    icon = "󰟀",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 0,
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
    name = "Segmentada",
    subtitle = "Bento / Chips",
    description = "Cada widget ou micro-grupo é renderizado em seu próprio card independente com gap dedicado.",
    icon = "󰕰",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 0,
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
    name = "HUD de Cantos",
    subtitle = "Corner Anchors",
    description = "Sem bloco central. Apenas duas âncoras nas extremidades, deixando o meio do monitor livre.",
    icon = "󰓡",
    geometry = {
        height = 36,
        margin_top = 8,
        margin_bottom = 0,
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
    name = "Acoplada",
    subtitle = "Notch / Bezel",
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
    },
}

Formats["asymmetric"] = {
    id = "asymmetric",
    name = "Assimétrica",
    subtitle = "Split-Weight",
    description = "Lado esquerdo em bloco sólido agrupado e lado direito em formato leve de ícones flutuantes.",
    icon = "󰘵",
    geometry = {
        height = 36,
        margin_top = 6,
        margin_bottom = 0,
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
    name = "Gaveta Oculta",
    subtitle = "Trigger Dock",
    description = "Permanece recolhida com zero reserva de espaço e expande automaticamente sob aproximação do cursor.",
    icon = "󱂬",
    geometry = {
        height = 38,
        margin_top = 0,
        margin_bottom = 0,
        margin_horizontal = 16,
        module_gap = 8,
        radius_top = 16,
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
    status = "construction",
    name = "Bezel Extension (Caelestia)",
    subtitle = "Unibody Shell Frame",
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
    status = "construction",
    name = "Notchs Independentes (Caelestia)",
    subtitle = "Zero-Bar Screen Bezel Notches",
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
    status = "construction",
    name = "Bezel Contínua (Cantos Côncavos)",
    subtitle = "Inverted Screen Edge Fillets",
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
    status = "construction",
    name = "Bezel Contínua + Moldura de Tela Completa",
    subtitle = "Frame with Screen Side Rails",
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

return {
    map = Formats,
    list = FormatsList,
    get = function(id: string): BarFormatDefinition
        return Formats[id] or Formats["split_islands"]
    end,
}
