/**
 * Zenith-Shell Settings Studio — Protótipos Interativos
 * 5 Versões de Arquitetura de Informação & UX viáveis em Luau (Taffy + SHM)
 */

(function () {
  'use strict';

  // --- Ícones SVG Inline (Zero Dependência Externa / 100% Offline) ---
  const ICONS = {
    settings: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1-2-2 2 2 0 0 1 2 2v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>',
    palette: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="13.5" cy="6.5" r=".5" fill="currentColor"/><circle cx="17.5" cy="10.5" r=".5" fill="currentColor"/><circle cx="8.5" cy="7.5" r=".5" fill="currentColor"/><circle cx="6.5" cy="12.5" r=".5" fill="currentColor"/><path d="M12 2C6.5 2 2 6.5 2 12s4.5 10 10 10c.93 0 1.5-.67 1.5-1.5 0-.39-.15-.74-.39-1.01-.24-.26-.38-.61-.38-.99 0-.83.67-1.5 1.5-1.5H16c3.31 0 6-2.69 6-6 0-4.97-4.48-9-10-9z"/></svg>',
    bar: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="3" width="18" height="6" rx="2"/><rect x="3" y="13" width="18" height="8" rx="2"/></svg>',
    hyprland: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polygon points="12 2 2 7 12 12 22 7 12 2"/><polyline points="2 17 12 22 22 17"/><polyline points="2 12 12 17 22 12"/></svg>',
    dock: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="2" y="17" width="20" height="4" rx="2"/><circle cx="6" cy="11" r="2"/><circle cx="12" cy="11" r="2"/><circle cx="18" cy="11" r="2"/></svg>',
    wallpaper: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="8.5" cy="8.5" r="1.5"/><polyline points="21 15 16 10 5 21"/></svg>',
    overlays: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="4" y="4" width="16" height="16" rx="2"/><rect x="8" y="2" width="8" height="4" rx="1"/></svg>',
    widgets: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="3" width="7" height="7"/><rect x="14" y="3" width="7" height="7"/><rect x="14" y="14" width="7" height="7"/><rect x="3" y="14" width="7" height="7"/></svg>',
    shortcuts: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="2" y="4" width="20" height="16" rx="2"/><path d="M6 8h.001M10 8h.001M14 8h.001M18 8h.001M8 12h.001M12 12h.001M16 12h.001M7 16h10"/></svg>',
    system: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 14 14"/></svg>',
    search: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="8"/><line x1="21" y1="21" x2="16.65" y2="16.65"/></svg>',
    undo: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="1 4 1 10 7 10"/><path d="M3.51 15a9 9 0 1 0 2.13-9.36L1 10"/></svg>',
    redo: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="23 4 23 10 17 10"/><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"/></svg>',
    check: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="20 6 9 17 4 12"/></svg>',
    reset: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="23 4 23 10 17 10"/><path d="M20.49 15a9 9 0 1 1-2.12-9.36L23 10"/></svg>',
    chevronRight: '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="9 18 15 12 9 6"/></svg>',
    arrowLeft: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><line x1="19" y1="12" x2="5" y2="12"/><polyline points="12 19 5 12 12 5"/></svg>',
    sun: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="5"/><line x1="12" y1="1" x2="12" y2="3"/><line x1="12" y1="21" x2="12" y2="23"/><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"/><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"/><line x1="1" y1="12" x2="3" y2="12"/><line x1="21" y1="12" x2="23" y2="12"/><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"/><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"/></svg>',
    moon: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/></svg>',
    info: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><line x1="12" y1="16" x2="12" y2="12"/><line x1="12" y1="8" x2="12.01" y2="8"/></svg>',
    close: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><line x1="18" y1="6" x2="6" y2="18"/><line x1="6" y1="6" x2="18" y2="18"/></svg>'
  };

  // Helper para renderizar ícone seguro
  function icon(name) {
    return ICONS[name] || ICONS.settings;
  }

  // --- Baseline Defaults de Configuração do Zenith-Shell ---
  const BASE_CONFIG = {
    'appearance.palette': 'matugen',
    'appearance.accentColor': 'mauve',
    'appearance.darkMode': true,
    'appearance.fontSizeScale': 1.0,
    'appearance.uiScale': 1.0,
    'appearance.fontUI': 'JetBrainsMono Nerd Font',

    'bar.format_preset': 'notch_hugger',
    'bar.position': 'top',
    'bar.height': 32,
    'bar.border_radius': 16,
    'bar.opacity': 95,
    'bar.autoHide': true,
    'bar.autoHideDelayMs': 250,
    'bar.autohide_mode': 'always',
    'bar.icon_tint': 'muted',

    'hyprland.gaps_in': 4,
    'hyprland.gaps_out': 8,
    'hyprland.border_size': 2,
    'hyprland.rounding': 10,
    'hyprland.blur_enabled': true,
    'hyprland.blur_size': 5,
    'hyprland.blur_passes': 2,
    'hyprland.animations_enabled': true,

    'dock.enabled': false,
    'dock.autohide': true,
    'dock.icon_size': 48,
    'dock.zoom_scale': 1.3,
    'dock.position': 'bottom',

    'wallpaper.mode': 'dynamic',
    'wallpaper.path': 'catppuccin_waves.png',
    'wallpaper.matugen_sync': true,

    'launcher.view_mode': 'list',
    'launcher.show_calc': true,
    'launcher.show_windows': true,

    'overlays.island_enabled': true,
    'overlays.osd_duration_ms': 1800,

    'bar.clock.format_24h': true,
    'bar.clock.show_seconds': false,
    'bar.battery.show_percent': true,
    'services.systemMonitor.interval': 2,
    'system.profile': 'default'
  };

  // --- Catálogo de Itens de Configuração (Usado por Busca e V1..V5) ---
  const SETTINGS_SCHEMA = [
    // Aparência
    {
      key: 'appearance.palette',
      label: 'Paleta de Cores Base',
      desc: 'Matugen extrai tons do wallpaper; Catppuccin usa cores calibradas Mocha/Latte.',
      type: 'chips',
      category: 'appearance',
      tags: ['visual', 'cores', 'tema'],
      options: [
        { label: 'Matugen (Dinâmico)', value: 'matugen' },
        { label: 'Catppuccin Mocha', value: 'catppuccin' }
      ]
    },
    {
      key: 'appearance.accentColor',
      label: 'Cor de Destaque (Accent)',
      desc: 'Cor de foco de botões, chips ativos e bordas ativas do sistema.',
      type: 'chips',
      category: 'appearance',
      tags: ['visual', 'acento', 'mauve', 'teal'],
      options: [
        { label: 'Auto', value: 'auto' },
        { label: 'Mauve', value: 'mauve' },
        { label: 'Teal', value: 'teal' },
        { label: 'Sapphire', value: 'sapphire' },
        { label: 'Peach', value: 'peach' }
      ]
    },
    {
      key: 'appearance.darkMode',
      label: 'Modo Escuro (Dark Mode)',
      desc: 'Alterna entre as variantes Dark e Light da interface.',
      type: 'switch',
      category: 'appearance',
      tags: ['visual', 'tema', 'escuro', 'claro']
    },
    {
      key: 'appearance.uiScale',
      label: 'Escala da Interface',
      desc: 'Multiplicador de escala geométrica para telas de alta densidade (HiDPI).',
      type: 'range',
      category: 'appearance',
      tags: ['visual', 'escala', 'zoom', 'dpi'],
      min: 0.8,
      max: 1.5,
      step: 0.05,
      unit: 'x'
    },

    // Barra de Status
    {
      key: 'bar.format_preset',
      label: 'Preset da Barra',
      desc: 'Formato arquitetural e ancoragem da barra no layer-shell.',
      type: 'chips',
      category: 'bar',
      tags: ['barra', 'preset', 'notch', 'floating', 'quickshell'],
      options: [
        { label: 'Notch Hugger', value: 'notch_hugger' },
        { label: 'Quickshell Parity', value: 'quickshell' },
        { label: 'Floating', value: 'floating' },
        { label: 'Continuous', value: 'continuous' },
        { label: 'Split Islands', value: 'split_islands' }
      ]
    },
    {
      key: 'bar.height',
      label: 'Altura da Barra',
      desc: 'Dimensão vertical da barra de status em pixels.',
      type: 'range',
      category: 'bar',
      tags: ['barra', 'geometria', 'altura'],
      min: 24,
      max: 48,
      step: 2,
      unit: 'px'
    },
    {
      key: 'bar.border_radius',
      label: 'Raio das Bordas',
      desc: 'Arredondamento dos cantos da moldura da barra.',
      type: 'range',
      category: 'bar',
      tags: ['barra', 'geometria', 'raio', 'cantos'],
      min: 0,
      max: 24,
      step: 2,
      unit: 'px'
    },
    {
      key: 'bar.opacity',
      label: 'Opacidade do Fundo',
      desc: 'Nível de transparência do fundo da barra.',
      type: 'range',
      category: 'bar',
      tags: ['barra', 'visual', 'transparência', 'blur'],
      min: 50,
      max: 100,
      step: 5,
      unit: '%'
    },
    {
      key: 'bar.autoHide',
      label: 'Autohide Inteligente',
      desc: 'Oculta a barra automaticamente quando janelas cobrem a área.',
      type: 'switch',
      category: 'bar',
      tags: ['barra', 'comportamento', 'autohide']
    },
    {
      key: 'bar.icon_tint',
      label: 'Coloração dos Ícones',
      desc: 'Muted para neutro discreto; Accent para destaque vibrante.',
      type: 'chips',
      category: 'bar',
      tags: ['barra', 'ícones', 'estilo'],
      options: [
        { label: 'Neutro (Muted)', value: 'muted' },
        { label: 'Destaque (Accent)', value: 'accent' }
      ]
    },

    // Hyprland
    {
      key: 'hyprland.gaps_in',
      label: 'Gaps Internos (Gaps In)',
      desc: 'Espaçamento interno entre janelas vizinhas no Hyprland.',
      type: 'range',
      category: 'hyprland',
      tags: ['hyprland', 'gaps', 'espaçamento'],
      min: 0,
      max: 20,
      step: 1,
      unit: 'px'
    },
    {
      key: 'hyprland.gaps_out',
      label: 'Gaps Externos (Gaps Out)',
      desc: 'Espaçamento entre as janelas e as bordas da tela.',
      type: 'range',
      category: 'hyprland',
      tags: ['hyprland', 'gaps', 'margem'],
      min: 0,
      max: 30,
      step: 2,
      unit: 'px'
    },
    {
      key: 'hyprland.rounding',
      label: 'Arredondamento de Janelas',
      desc: 'Raio de curvatura dos cantos das janelas de clientes Wayland.',
      type: 'range',
      category: 'hyprland',
      tags: ['hyprland', 'rounding', 'cantos'],
      min: 0,
      max: 20,
      step: 1,
      unit: 'px'
    },
    {
      key: 'hyprland.border_size',
      label: 'Espessura da Borda',
      desc: 'Largura do contorno ao redor da janela ativa/inativa.',
      type: 'range',
      category: 'hyprland',
      tags: ['hyprland', 'borda', 'border'],
      min: 0,
      max: 6,
      step: 1,
      unit: 'px'
    },
    {
      key: 'hyprland.blur_enabled',
      label: 'Dual-Pass Kawase Blur',
      desc: 'Desfoque de fundo acelerado por hardware via shaders GLES.',
      type: 'switch',
      category: 'hyprland',
      tags: ['hyprland', 'blur', 'desfoque', 'performance']
    },
    {
      key: 'hyprland.animations_enabled',
      label: 'Animações Suaves',
      desc: 'Transições por curvas de Bézier e molas físicas.',
      type: 'switch',
      category: 'hyprland',
      tags: ['hyprland', 'animações', 'molas', 'performance']
    },

    // Dock
    {
      key: 'dock.enabled',
      label: 'Dock de Aplicativos',
      desc: 'Exibe dock flutuante inferior estilo macOS / iPadOS.',
      type: 'switch',
      category: 'dock',
      tags: ['dock', 'superfícies', 'apps']
    },
    {
      key: 'dock.icon_size',
      label: 'Tamanho dos Ícones',
      desc: 'Dimensão base dos ícones de apps fixados no dock.',
      type: 'range',
      category: 'dock',
      tags: ['dock', 'ícones', 'tamanho'],
      min: 32,
      max: 64,
      step: 4,
      unit: 'px'
    },
    {
      key: 'dock.zoom_scale',
      label: 'Ampliação sob o Cursor',
      desc: 'Fator de zoom suave quando o mouse passa sobre os apps.',
      type: 'range',
      category: 'dock',
      tags: ['dock', 'zoom', 'efeito'],
      min: 1.0,
      max: 1.6,
      step: 0.05,
      unit: 'x'
    },

    // Papel de Parede
    {
      key: 'wallpaper.matugen_sync',
      label: 'Sincronizar Tema com Wallpaper',
      desc: 'Executa Matugen automaticamente para recalcular paleta ao trocar papel de parede.',
      type: 'switch',
      category: 'wallpaper',
      tags: ['wallpaper', 'matugen', 'sincronização', 'tema']
    },

    // Overlays
    {
      key: 'overlays.island_enabled',
      label: 'Dynamic Island no Topo',
      desc: 'Pílula expansível para alertas de mídia, volume e notificações.',
      type: 'switch',
      category: 'overlays',
      tags: ['overlays', 'ilha', 'dynamic island', 'notificações']
    },
    {
      key: 'overlays.osd_duration_ms',
      label: 'Tempo de Exibição do OSD',
      desc: 'Duração em milissegundos dos HUDs de volume e brilho antes de fechar.',
      type: 'range',
      category: 'overlays',
      tags: ['overlays', 'osd', 'hud', 'timeout'],
      min: 800,
      max: 4000,
      step: 200,
      unit: 'ms'
    },

    // Widgets & Sistema
    {
      key: 'bar.clock.format_24h',
      label: 'Formato de Horário 24h',
      desc: 'Desative para formato 12h com indicador AM/PM.',
      type: 'switch',
      category: 'widgets',
      tags: ['widgets', 'relógio', 'hora', 'tempo']
    },
    {
      key: 'services.systemMonitor.interval',
      label: 'Intervalo de Telemetria',
      desc: 'Frequência de leitura de CPU, RAM e sensores em segundos.',
      type: 'range',
      category: 'widgets',
      tags: ['widgets', 'telemetria', 'cpu', 'ram', 'performance'],
      min: 1,
      max: 10,
      step: 1,
      unit: 's'
    }
  ];

  // --- Informações Arquiteturais & Viabilidade Luau das 5 Versões ---
  const VERSION_ANALYSIS = {
    v1: {
      title: 'V1 — Cockpit Modular',
      concept: 'Evolução refinada da Sidebar Agrupada tradicional com abas em pílula e grade de 2 colunas.',
      pros: [
        'Curva de aprendizado zero: usuários já dominam o modelo de sidebar lateral.',
        'Mapeamento 1:1 exato com a estrutura existente de registry.luau e components.luau.',
        'Densidade balanceada: duas colunas flex comportam muitas opções sem rolagem excessiva.',
        'Rodapé fixo mantém o status de overrides e botões de ação sempre visíveis.'
      ],
      cons: [
        'Em telas estreitas (1366×768 / largura < 860px), a sidebar consome ~230px, deixando menos espaço para os cartões.',
        'Requer navegar até a página específica para ajustar qualquer parâmetro.'
      ],
      luauFeasibility: 'Extremamente Alta. É a implementação mais direta no motor Luau: um Flexbox horizontal contendo Sidebar (Flex Col 230px) + Content (Flex 1). Usa Taffy padrão sem nenhum truque de layout. Custo de memória mínimo e re-render rápido memoizado por categoria.',
      luauSnippet: `-- Estrutura Taffy Luau (V1 Cockpit)
local function CockpitWindow()
    return Box({
        direction = "row",
        width = "100%", height = "100%",
    }, {
        SidebarView({ width = 230 }), -- Lista agrupada + Busca
        Box({ direction = "column", flex_grow = 1 }, {
            PageHeader(),
            TabBar({ tabs = active_tabs }),
            ScrollView({ scroll_id = "v1_body" }, {
                CardGrid({ columns = 2, children = active_controls }),
            }),
        }),
    })
end`
    },

    v2: {
      title: 'V2 — Command Hub',
      concept: 'Home Dashboard com grade de cartões expressivos por domínio e drill-down focado estilo GNOME/macOS moderno.',
      pros: [
        'Visualmente impressionante: exibe o status de todo o sistema na tela inicial de relance.',
        'Reduz ruído visual: ao entrar numa categoria, o usuário tem 100% da largura focada no assunto.',
        'Barra de busca central estilo Command Palette no topo facilita saltar direto para qualquer recurso.',
        'Excelente em telas compactas (1366×768), pois não há sidebar dividindo a largura horizontal.'
      ],
      cons: [
        'Requer 1 clique a mais (drill-down) para acessar opções profundas a partir da home.',
        'Usuários acostumados a alternar rapidamente entre 3 abas precisam voltar à Home ou usar a busca.'
      ],
      luauFeasibility: 'Alta. Máquina de estados simples no Luau (state = "home" | "drilldown:<categoria>"). Taffy lida com a grade de cartões via `flex_wrap = "wrap"` e `gap = 16`. Ao transicionar, um simples fade/slide de 200ms com Spring do zenith-core entrega fluidez nativa.',
      luauSnippet: `-- Máquina de Estados Luau (V2 Command Hub)
local function CommandHubWindow()
    if active_view == "home" then
        return ScrollView({ scroll_id = "v2_home" }, {
            HeroHeader(),
            CommandSearchBox(),
            HubCardsGrid({ on_select = function(cat) set_view(cat) end }),
        })
    else
        return Box({ direction = "column", flex_grow = 1 }, {
            DrilldownHeader({ breadcrumb = "Início › " .. cat_name, on_back = go_home }),
            ScrollView({ scroll_id = "v2_drill" }, {
                FullWidthCategoryCards(active_category),
            }),
        })
    end
end`
    },

    v3: {
      title: 'V3 — Split Studio',
      concept: 'Layout de 3 Colunas: Rail estreito de ícones (56px) + Lista de Opções central + Painel Inspetor/Diff fixo à direita.',
      pros: [
        'Feedback visual imediato: mexer em qualquer slider atualiza a mini-barra ou mini-janela em tempo real.',
        'Aba de Diff Luau exibe exatamente o que será gravado no storage.json/config.json, ideal para desenvolvedores.',
        'Rail de 56px ocupa muito pouco espaço lateral em comparação com uma sidebar cheia de 230px.',
        'Fluxo de trabalho contínuo sem janelas modais separadas de prévia.'
      ],
      cons: [
        'Requer largura mínima de ~980px para as 3 colunas respirarem confortavelmente.',
        'Em telas de 1366×768 no modo compacto, a coluna central de opções pode ficar comprimida se o inspetor for muito largo.'
      ],
      luauFeasibility: 'Média-Alta. O layout de 3 colunas em Taffy é simples (`row` com larguras fixas no rail e inspetor, e flex_grow no centro). O desafio é manter o preview leve: a mini-barra deve ser desenhada com Boxes simples e texto, sem acionar o pipeline Wayland real.',
      luauSnippet: `-- Layout 3 Colunas Luau (V3 Split Studio)
local function SplitStudioWindow()
    return Box({ direction = "row", width = "100%", height = "100%" }, {
        IconRail({ width = 56, items = CATEGORIES }),
        Box({ direction = "column", flex_grow = 1 }, {
            ListHeaderWithFilter(),
            ScrollView({ scroll_id = "v3_opts" }, {
                FlatSettingsList(active_category),
            }),
        }),
        InspectorPanel({ width = 340 }, {
            InspectorTabBar({ "Prévia Gráfica", "Diff Luau" }),
            active_inspector_tab == 1 and LiveWidgetPreview() or LiveDiffViewer(),
        }),
    })
end`
    },

    v4: {
      title: 'V4 — Top-Nav Minimal',
      concept: 'Navegação Superior em Abas com Sub-pills contextuais e corpo de largura total. Zero sidebar lateral.',
      pros: [
        'Campeão de aproveitamento de espaço em telas widescreen compactas (1366×768 e 1080p).',
        'Todo o eixo horizontal de 1040px fica livre para formulários limpos, cartões e métricas.',
        'Sub-pills contextuais permitem salto instantâneo por âncoras dentro da mesma seção.',
        'Visual extremamente limpo e arejado, similar a navegadores e ferramentas modernas.'
      ],
      cons: [
        'Com mais de 7 categorias principais, as abas superiores podem precisar de rolagem horizontal se a janela for muito pequena.',
        'A barra superior consome ~76px verticais (topo + sub-pills).'
      ],
      luauFeasibility: 'Extremamente Alta. É a estrutura mais simples em Taffy Flexbox: uma coluna vertical com Header (Tabs + SubPills) seguido por um ScrollView de largura total. Zero aninhamento complexo, máxima performance de layout.',
      luauSnippet: `-- Top-Nav Minimal em Luau (V4)
local function TopNavWindow()
    return Box({ direction = "column", width = "100%", height = "100%" }, {
        TopBarHeader({
            LogoSection(),
            DomainTabs({ "Visual", "Barra", "Superfícies", "Hyprland", "Widgets", "Sistema" }),
            SearchAndStatus(),
        }),
        SubPillAnchors({ anchors = get_anchors_for_domain(active_domain) }),
        ScrollView({ scroll_id = "v4_body", flex_grow = 1 }, {
            AccordionCardSections(active_domain),
        }),
    })
end`
    },

    v5: {
      title: 'V5 — Spotlight / Search-First',
      concept: 'Filosofia Keyboard-first estilo VS Code Settings: barra de busca heroica, chips de filtro rápido e edição inline direta de controles individuais.',
      pros: [
        'Eficiência máxima para power-users: digite "blur" ou "gaps" e o controle aparece imediatamente na tela.',
        'Sem hierarquias escondidas: busca por valor, nome da chave ou tag contextual.',
        'Filtro rápido "Modificados (N)" isola em 1 clique tudo o que foi alterado em relação aos padrões.',
        'Navegação lateral ultra-leve tipo "outline" serve apenas para rolagem suave até o grupo desejado.'
      ],
      cons: [
        'Menos convidativo para descoberta passiva: usuários que não sabem o nome do recurso precisam navegar pelo outline.',
        'Pode parecer uma lista longa e técnica se não houver um bom agrupamento visual.'
      ],
      luauFeasibility: 'Alta. O motor Luau lida com busca de texto instantaneamente via strings.match() em cache na memória. A lista filtrada gera nós Box em uma única coluna vertical. Suporta atalhos de teclado nativos via `__zenith_on_key` (`/` para focar busca).',
      luauSnippet: `-- Search-First em Luau (V5)
local function SpotlightWindow()
    return Box({ direction = "column", width = "100%", height = "100%" }, {
        SearchHeroSection({
            SpotlightInput({ placeholder = "Digite para buscar qualquer ajuste (Ctrl+F ou /)..." }),
            FilterChips({ "Todos", "Modificados", "Visual", "Hyprland", "Barra", "Widgets" }),
        }),
        Box({ direction = "row", flex_grow = 1 }, {
            OutlineNavigation({ width = 180, groups = visible_groups }),
            ScrollView({ scroll_id = "v5_stream", flex_grow = 1 }, {
                FlatFilteredControlsList(query, active_chip),
            }),
        }),
    })
end`
    }
  };

  // --- Sistema de Estado Reativo Unificado (Store) ---
  class SettingsStore {
    constructor(baseConfig) {
      this.base = { ...baseConfig };
      this.state = { ...baseConfig };
      this.history = [];
      this.redoStack = [];
      this.listeners = new Set();
    }

    get(key, fallback) {
      return this.state[key] !== undefined ? this.state[key] : fallback;
    }

    set(key, val, pushHistory = true) {
      if (this.state[key] === val) return;
      if (pushHistory) {
        this.history.push({ key, oldVal: this.state[key], newVal: val });
        this.redoStack = [];
      }
      this.state[key] = val;
      this.notify();
    }

    undo() {
      if (this.history.length === 0) return;
      const last = this.history.pop();
      this.redoStack.push({ key: last.key, oldVal: this.state[last.key], newVal: last.oldVal });
      this.state[last.key] = last.oldVal;
      this.notify();
    }

    redo() {
      if (this.redoStack.length === 0) return;
      const next = this.redoStack.pop();
      this.history.push({ key: next.key, oldVal: this.state[next.key], newVal: next.newVal });
      this.state[next.key] = next.newVal;
      this.notify();
    }

    canUndo() {
      return this.history.length > 0;
    }

    canRedo() {
      return this.redoStack.length > 0;
    }

    isModified(key) {
      return this.state[key] !== this.base[key];
    }

    resetKey(key) {
      if (this.isModified(key)) {
        this.set(key, this.base[key], true);
      }
    }

    resetCategory(category) {
      const items = SETTINGS_SCHEMA.filter(s => s.category === category);
      items.forEach(item => {
        if (this.isModified(item.key)) {
          this.set(item.key, this.base[item.key], true);
        }
      });
    }

    resetAll() {
      Object.keys(this.base).forEach(key => {
        if (this.isModified(key)) {
          this.set(key, this.base[key], true);
        }
      });
    }

    modifiedKeys() {
      return Object.keys(this.state).filter(k => this.state[k] !== this.base[k]);
    }

    modifiedCount() {
      return this.modifiedKeys().length;
    }

    subscribe(fn) {
      this.listeners.add(fn);
      return () => this.listeners.delete(fn);
    }

    notify() {
      this.listeners.forEach(fn => fn(this.state));
    }
  }

  const store = new SettingsStore(BASE_CONFIG);

  // --- Estado Global da Aplicação de Demonstração ---
  const AppState = {
    activeVersion: 'v1',      // 'v1' | 'v2' | 'v3' | 'v4' | 'v5'
    isDark: true,
    isCompact: false,
    drawerOpen: false,
    inspectorTab: 'preview',  // 'preview' | 'diff' (para V3)

    // Estados locais por versão
    v1: { activeNav: 'bar', activeTab: 'geometria', search: '' },
    v2: { view: 'home', activeCategory: 'bar', search: '' },
    v3: { activeCategory: 'bar', search: '', inspectorTab: 'preview' },
    v4: { activeDomain: 'bar', activeSubPill: 'all', search: '' },
    v5: { search: '', activeChip: 'all', activeOutline: 'all' }
  };

  // --- Helpers de Criação de Elementos DOM Reutilizáveis ---

  function createSwitch(key, onChange) {
    const label = document.createElement('label');
    label.className = 'zenith-switch';
    const input = document.createElement('input');
    input.type = 'checkbox';
    input.checked = !!store.get(key, false);
    input.addEventListener('change', () => {
      store.set(key, input.checked);
      if (onChange) onChange(input.checked);
    });
    const slider = document.createElement('span');
    slider.className = 'zenith-switch-slider';
    label.appendChild(input);
    label.appendChild(slider);
    return label;
  }

  function createSlider(key, min, max, step, unit, onChange) {
    const wrap = document.createElement('div');
    wrap.className = 'zenith-slider-container';

    const input = document.createElement('input');
    input.type = 'range';
    input.className = 'zenith-range';
    input.min = min;
    input.max = max;
    input.step = step;
    input.value = store.get(key, min);

    const valBadge = document.createElement('span');
    valBadge.className = 'zenith-slider-val';
    valBadge.textContent = `${input.value}${unit || ''}`;

    input.addEventListener('input', () => {
      const val = parseFloat(input.value);
      valBadge.textContent = `${val}${unit || ''}`;
      store.set(key, val);
      if (onChange) onChange(val);
    });

    wrap.appendChild(input);
    wrap.appendChild(valBadge);
    return wrap;
  }

  function createChips(key, options, onChange) {
    const wrap = document.createElement('div');
    wrap.style.display = 'flex';
    wrap.style.gap = '6px';
    wrap.style.flexWrap = 'wrap';

    const current = store.get(key);
    options.forEach(opt => {
      const chip = document.createElement('button');
      chip.type = 'button';
      chip.className = `zenith-chip ${current === opt.value ? 'active' : ''}`;
      chip.textContent = opt.label;
      chip.addEventListener('click', () => {
        store.set(key, opt.value);
        wrap.querySelectorAll('.zenith-chip').forEach(c => c.classList.remove('active'));
        chip.classList.add('active');
        if (onChange) onChange(opt.value);
      });
      wrap.appendChild(chip);
    });
    return wrap;
  }

  function createSettingRow(item) {
    const row = document.createElement('div');
    row.className = 'setting-row';

    const info = document.createElement('div');
    info.className = 'setting-info';

    const labelRow = document.createElement('div');
    labelRow.className = 'setting-label';
    labelRow.textContent = item.label;

    if (store.isModified(item.key)) {
      const dot = document.createElement('span');
      dot.className = 'mod-indicator';
      dot.title = 'Modificado em relação aos padrões';
      labelRow.appendChild(dot);

      const revertBtn = document.createElement('button');
      revertBtn.className = 'revert-mini-btn';
      revertBtn.title = 'Restaurar valor padrão';
      revertBtn.innerHTML = icon('reset');
      revertBtn.addEventListener('click', (e) => {
        e.stopPropagation();
        store.resetKey(item.key);
      });
      labelRow.appendChild(revertBtn);
    }

    const desc = document.createElement('div');
    desc.className = 'setting-desc';
    desc.textContent = item.desc;

    info.appendChild(labelRow);
    info.appendChild(desc);

    const control = document.createElement('div');
    control.className = 'setting-control';

    if (item.type === 'switch') {
      control.appendChild(createSwitch(item.key));
    } else if (item.type === 'range') {
      control.appendChild(createSlider(item.key, item.min, item.max, item.step, item.unit));
    } else if (item.type === 'chips') {
      control.appendChild(createChips(item.key, item.options));
    }

    row.appendChild(info);
    row.appendChild(control);
    return row;
  }

  // --- RENDERIZADORES DAS 5 VERSÕES ---

  // =========================================================================
  // V1: COCKPIT MODULAR (Sidebar Agrupada + Tabs + 2 Colunas Flex)
  // =========================================================================
  function renderV1(container) {
    container.innerHTML = '';
    const layout = document.createElement('div');
    layout.className = 'v1-layout';

    // Sidebar
    const sidebar = document.createElement('div');
    sidebar.className = 'v1-sidebar';

    const searchBox = document.createElement('div');
    searchBox.className = 'v1-sidebar-search';
    searchBox.innerHTML = `
      <div class="zenith-search-box">
        ${icon('search')}
        <input type="text" class="zenith-search-input" placeholder="Filtrar categorias..." value="${AppState.v1.search}">
      </div>
    `;
    const searchInput = searchBox.querySelector('input');
    searchInput.addEventListener('input', (e) => {
      AppState.v1.search = e.target.value.toLowerCase();
      renderV1NavList(navList);
    });
    sidebar.appendChild(searchBox);

    const navList = document.createElement('div');
    navList.className = 'v1-nav-list';
    sidebar.appendChild(navList);

    // Grupos de Navegação V1
    const GROUPS = [
      {
        title: 'Sistema Visual',
        items: [
          { id: 'appearance', label: 'Aparência', icon: 'palette', badge: store.get('appearance.darkMode') ? 'Dark' : 'Light' },
          { id: 'wallpaper', label: 'Papel de Parede', icon: 'wallpaper', badge: 'Dinâmico' }
        ]
      },
      {
        title: 'Superfícies',
        items: [
          { id: 'bar', label: 'Barra de Status', icon: 'bar', badge: store.get('bar.format_preset') },
          { id: 'dock', label: 'Dock', icon: 'dock', badge: store.get('dock.enabled') ? 'Ativo' : 'Oculto' },
          { id: 'overlays', label: 'Overlays', icon: 'overlays', badge: 'Popup' }
        ]
      },
      {
        title: 'Compositor',
        items: [
          { id: 'hyprland', label: 'Hyprland', icon: 'hyprland', badge: `${store.get('hyprland.gaps_in')}px gaps` }
        ]
      },
      {
        title: 'Componentes',
        items: [
          { id: 'widgets', label: 'Widgets da Barra', icon: 'widgets', badge: '12 ativos' },
          { id: 'shortcuts', label: 'Atalhos de Teclado', icon: 'shortcuts', badge: 'Keybinds' }
        ]
      },
      {
        title: 'Manutenção',
        items: [
          { id: 'system', label: 'Sistema & Perfis', icon: 'system', badge: store.get('system.profile') }
        ]
      }
    ];

    function renderV1NavList(target) {
      target.innerHTML = '';
      const filter = AppState.v1.search;

      GROUPS.forEach(grp => {
        const filteredItems = grp.items.filter(it => !filter || it.label.toLowerCase().includes(filter));
        if (filteredItems.length === 0) return;

        const gTitle = document.createElement('div');
        gTitle.className = 'v1-group-title';
        gTitle.textContent = grp.title;
        target.appendChild(gTitle);

        filteredItems.forEach(item => {
          const itemEl = document.createElement('div');
          itemEl.className = `v1-nav-item ${AppState.v1.activeNav === item.id ? 'active' : ''}`;
          itemEl.innerHTML = `
            <div class="v1-nav-item-left">
              ${icon(item.icon)}
              <span>${item.label}</span>
            </div>
            <span class="v1-nav-badge">${item.badge}</span>
          `;
          itemEl.addEventListener('click', () => {
            AppState.v1.activeNav = item.id;
            renderV1NavList(target);
            renderV1Content(contentPane);
          });
          target.appendChild(itemEl);
        });
      });
    }

    renderV1NavList(navList);

    // Rodapé da Sidebar
    const footer = document.createElement('div');
    footer.className = 'v1-sidebar-footer';
    const modCount = store.modifiedCount();
    footer.innerHTML = `
      <div class="v1-status-row">
        <span>Alterações</span>
        <span class="badge-counter ${modCount === 0 ? 'zero' : ''}">${modCount} alteradas</span>
      </div>
      <div style="display: flex; gap: 6px;">
        <button class="zenith-btn sm primary" style="flex: 1;" id="v1-save-btn">
          ${icon('check')} Salvar
        </button>
        <button class="zenith-btn sm" id="v1-undo-btn" title="Desfazer (Ctrl+Z)" ${!store.canUndo() ? 'disabled' : ''}>
          ${icon('undo')}
        </button>
      </div>
    `;
    footer.querySelector('#v1-undo-btn').addEventListener('click', () => store.undo());
    footer.querySelector('#v1-save-btn').addEventListener('click', () => {
      alert(`Configurações gravadas com sucesso no config.json!\n${store.modifiedCount()} overrides persistidos.`);
    });
    sidebar.appendChild(footer);

    // Painel de Conteúdo
    const contentPane = document.createElement('div');
    contentPane.className = 'v1-content-pane';

    function renderV1Content(target) {
      target.innerHTML = '';
      const cat = AppState.v1.activeNav;
      const catTitle = GROUPS.flatMap(g => g.items).find(i => i.id === cat)?.label || 'Configuração';

      // Cabeçalho da Página
      const header = document.createElement('div');
      header.className = 'v1-page-header';
      header.innerHTML = `
        <div class="v1-page-title-box">
          <div class="v1-breadcrumb">Configurações › ${catTitle}</div>
          <div class="v1-page-title">${catTitle}</div>
        </div>
        <div style="display: flex; gap: 8px;">
          <button class="zenith-btn sm" id="v1-reset-cat-btn" title="Restaurar padrões desta categoria">
            ${icon('reset')} Restaurar Padrões
          </button>
        </div>
      `;
      header.querySelector('#v1-reset-cat-btn').addEventListener('click', () => {
        store.resetCategory(cat);
      });
      target.appendChild(header);

      // Abas de sub-seções
      const tabsBar = document.createElement('div');
      tabsBar.className = 'v1-tab-bar';
      const TABS = ['Geral', 'Geometria', 'Comportamento', 'Estilo'];
      TABS.forEach(tabName => {
        const tabBtn = document.createElement('button');
        tabBtn.className = `v1-tab-btn ${AppState.v1.activeTab === tabName.toLowerCase() ? 'active' : ''}`;
        tabBtn.textContent = tabName;
        tabBtn.addEventListener('click', () => {
          AppState.v1.activeTab = tabName.toLowerCase();
          tabsBar.querySelectorAll('.v1-tab-btn').forEach(b => b.classList.remove('active'));
          tabBtn.classList.add('active');
        });
        tabsBar.appendChild(tabBtn);
      });
      target.appendChild(tabsBar);

      // Corpo rolável com grade de 2 colunas
      const scrollBody = document.createElement('div');
      scrollBody.className = 'v1-scroll-body';

      const items = SETTINGS_SCHEMA.filter(s => s.category === cat);
      if (items.length === 0) {
        scrollBody.innerHTML = `
          <div style="padding: 40px; text-align: center; color: var(--text-dim);">
            ${icon('info')} Nenhuma configuração editável nesta categoria de demonstração.
          </div>
        `;
      } else {
        const grid = document.createElement('div');
        grid.className = 'v1-cards-grid';

        const col1 = document.createElement('div');
        col1.className = 'v1-card-col';
        const col2 = document.createElement('div');
        col2.className = 'v1-card-col';

        // Cartão 1
        const card1 = document.createElement('div');
        card1.className = 'setting-card';
        card1.innerHTML = `
          <div class="card-header">
            <span class="card-title">${icon(cat)} Parâmetros Primários</span>
            <span class="card-subtitle">Opções essenciais</span>
          </div>
        `;
        items.slice(0, Math.ceil(items.length / 2)).forEach(it => {
          card1.appendChild(createSettingRow(it));
        });
        col1.appendChild(card1);

        // Cartão 2
        const card2 = document.createElement('div');
        card2.className = 'setting-card';
        card2.innerHTML = `
          <div class="card-header">
            <span class="card-title">${icon('settings')} Parâmetros Secundários</span>
            <span class="card-subtitle">Ajustes refinados</span>
          </div>
        `;
        items.slice(Math.ceil(items.length / 2)).forEach(it => {
          card2.appendChild(createSettingRow(it));
        });
        col2.appendChild(card2);

        grid.appendChild(col1);
        grid.appendChild(col2);
        scrollBody.appendChild(grid);
      }

      target.appendChild(scrollBody);
    }

    renderV1Content(contentPane);

    layout.appendChild(sidebar);
    layout.appendChild(contentPane);
    container.appendChild(layout);
  }

  // =========================================================================
  // V2: COMMAND HUB (Home Dashboard + Drill Down)
  // =========================================================================
  function renderV2(container) {
    container.innerHTML = '';
    const layout = document.createElement('div');
    layout.className = 'v2-layout';

    if (AppState.v2.view === 'home') {
      // Estado Home
      const home = document.createElement('div');
      home.className = 'v2-home-container';

      // Header com Command Palette
      const hero = document.createElement('div');
      hero.className = 'v2-hero-header';
      hero.innerHTML = `
        <div class="v2-hero-title">Painel de Controle Zenith</div>
        <div class="v2-hero-subtitle">Selecione uma área do sistema para personalizar ou use o comando rápido para filtrar parâmetros.</div>
      `;
      home.appendChild(hero);

      // Barra de busca Command Palette
      const palette = document.createElement('div');
      palette.className = 'v2-command-palette';
      palette.innerHTML = `
        <div class="v2-command-search">
          ${icon('search')}
          <input type="text" placeholder="Buscar opções diretamente (ex: blur, gaps, relógio, dock)..." value="${AppState.v2.search}">
          <kbd>Ctrl+K</kbd>
        </div>
      `;
      const pInput = palette.querySelector('input');
      pInput.addEventListener('input', (e) => {
        AppState.v2.search = e.target.value.toLowerCase();
        renderHubCards(grid);
      });
      home.appendChild(palette);

      // Grade de Cartões Hub
      const grid = document.createElement('div');
      grid.className = 'v2-hub-grid';

      const HUB_ITEMS = [
        {
          id: 'appearance',
          title: 'Aparência & Cores',
          icon: 'palette',
          desc: 'Paletas Matugen, Catppuccin Mocha/Latte e escala de tipografia.',
          getStatus: () => `${store.get('appearance.palette')} • ${store.get('appearance.darkMode') ? 'Escuro' : 'Claro'} • ${store.get('appearance.accentColor')}`
        },
        {
          id: 'bar',
          title: 'Barra de Status',
          icon: 'bar',
          desc: 'Presets de geometria, autohide inteligente, clusters e vagas de widgets.',
          getStatus: () => `Preset: ${store.get('bar.format_preset')} • ${store.get('bar.height')}px`
        },
        {
          id: 'hyprland',
          title: 'Compositor Hyprland',
          icon: 'hyprland',
          desc: 'Gaps, curvatura de janelas, blur Dual-Pass Kawase e animações de molas.',
          getStatus: () => `${store.get('hyprland.gaps_in')}px in • ${store.get('hyprland.rounding')}px round • Blur ${store.get('hyprland.blur_enabled') ? 'ON' : 'OFF'}`
        },
        {
          id: 'dock',
          title: 'Dock de Apps',
          icon: 'dock',
          desc: 'Dock flutuante com ampliação suave e indicador de janelas abertas.',
          getStatus: () => `${store.get('dock.enabled') ? 'Ativo' : 'Oculto'} • Ícones ${store.get('dock.icon_size')}px`
        },
        {
          id: 'wallpaper',
          title: 'Papel de Parede',
          icon: 'wallpaper',
          desc: 'Sincronização contínua com Matugen e troca aleatória de imagens.',
          getStatus: () => `${store.get('wallpaper.mode')} • Sincronia ON`
        },
        {
          id: 'overlays',
          title: 'Overlays & HUDs',
          icon: 'overlays',
          desc: 'Dynamic Island de alertas, OSD transitório de volume e Central de Controle.',
          getStatus: () => `Ilha ${store.get('overlays.island_enabled') ? 'ON' : 'OFF'} • OSD ${store.get('overlays.osd_duration_ms')}ms`
        },
        {
          id: 'widgets',
          title: 'Widgets & Sensores',
          icon: 'widgets',
          desc: 'Relógio, telemetria de CPU/RAM, áudio PipeWire, rede e bateria.',
          getStatus: () => `Telemetria a cada ${store.get('services.systemMonitor.interval')}s`
        },
        {
          id: 'system',
          title: 'Sistema & Perfis',
          icon: 'system',
          desc: 'Backup de overrides, restauração de padrões e perfis do usuário.',
          getStatus: () => `Perfil: ${store.get('system.profile')} • ${store.modifiedCount()} overrides`
        }
      ];

      function renderHubCards(target) {
        target.innerHTML = '';
        const q = AppState.v2.search;

        HUB_ITEMS.forEach(item => {
          if (q && !item.title.toLowerCase().includes(q) && !item.desc.toLowerCase().includes(q)) {
            return;
          }

          const card = document.createElement('div');
          card.className = 'v2-hub-card';
          card.innerHTML = `
            <div class="v2-card-icon-box">${icon(item.icon)}</div>
            <div class="v2-card-content">
              <div class="v2-card-heading">
                <span>${item.title}</span>
                ${icon('chevronRight')}
              </div>
              <div class="v2-live-status-pill">${item.getStatus()}</div>
              <div class="v2-card-desc">${item.desc}</div>
            </div>
          `;
          card.addEventListener('click', () => {
            AppState.v2.activeCategory = item.id;
            AppState.v2.view = 'drilldown';
            renderV2(container);
          });
          target.appendChild(card);
        });
      }

      renderHubCards(grid);
      home.appendChild(grid);
      layout.appendChild(home);
    } else {
      // Estado Drill-Down
      const catId = AppState.v2.activeCategory;
      const catSchema = SETTINGS_SCHEMA.filter(s => s.category === catId);

      const header = document.createElement('div');
      header.className = 'v2-drilldown-header';
      header.innerHTML = `
        <div class="v2-drill-nav">
          <button class="v2-back-btn" id="v2-back">
            ${icon('arrowLeft')} Início
          </button>
          <div style="font-size: 13px; font-weight: 600; color: var(--text-main);">
            Configurações › ${catId.toUpperCase()}
          </div>
        </div>
        <div style="display: flex; gap: 8px;">
          <button class="zenith-btn sm" id="v2-reset-cat">
            ${icon('reset')} Restaurar Categoria
          </button>
        </div>
      `;
      header.querySelector('#v2-back').addEventListener('click', () => {
        AppState.v2.view = 'home';
        renderV2(container);
      });
      header.querySelector('#v2-reset-cat').addEventListener('click', () => {
        store.resetCategory(catId);
        renderV2(container);
      });
      layout.appendChild(header);

      const body = document.createElement('div');
      body.className = 'v2-drill-body';

      const card = document.createElement('div');
      card.className = 'setting-card';
      card.innerHTML = `
        <div class="card-header">
          <span class="card-title">${icon(catId)} Opções da Categoria</span>
          <span class="card-subtitle">${catSchema.length} opções disponíveis</span>
        </div>
      `;
      catSchema.forEach(item => {
        card.appendChild(createSettingRow(item));
      });
      body.appendChild(card);
      layout.appendChild(body);
    }

    container.appendChild(layout);
  }

  // =========================================================================
  // V3: SPLIT STUDIO (Rail 56px + Lista Opções + Inspetor/Diff Fixo)
  // =========================================================================
  function renderV3(container) {
    container.innerHTML = '';
    const layout = document.createElement('div');
    layout.className = 'v3-layout';

    // Coluna 1: Rail estreito (56px)
    const rail = document.createElement('div');
    rail.className = 'v3-rail';

    const RAIL_ITEMS = [
      { id: 'appearance', label: 'Aparência', icon: 'palette' },
      { id: 'bar', label: 'Barra', icon: 'bar' },
      { id: 'hyprland', label: 'Hyprland', icon: 'hyprland' },
      { id: 'dock', label: 'Dock', icon: 'dock' },
      { id: 'overlays', label: 'Overlays', icon: 'overlays' },
      { id: 'widgets', label: 'Widgets', icon: 'widgets' }
    ];

    RAIL_ITEMS.forEach(it => {
      const btn = document.createElement('button');
      btn.className = `v3-rail-btn ${AppState.v3.activeCategory === it.id ? 'active' : ''}`;
      btn.title = it.label;
      btn.innerHTML = icon(it.icon);
      btn.addEventListener('click', () => {
        AppState.v3.activeCategory = it.id;
        renderV3(container);
      });
      rail.appendChild(btn);
    });
    layout.appendChild(rail);

    // Coluna 2: Lista Central de Opções
    const center = document.createElement('div');
    center.className = 'v3-center-list';

    const listHeader = document.createElement('div');
    listHeader.className = 'v3-list-header';
    listHeader.innerHTML = `
      <div style="display: flex; justify-content: space-between; align-items: center;">
        <span style="font-size: 14px; font-weight: 600;">${AppState.v3.activeCategory.toUpperCase()}</span>
        <span class="badge-counter">${SETTINGS_SCHEMA.filter(s => s.category === AppState.v3.activeCategory).length} itens</span>
      </div>
      <div class="zenith-search-box">
        ${icon('search')}
        <input type="text" class="zenith-search-input" placeholder="Filtrar parâmetros..." value="${AppState.v3.search}">
      </div>
    `;
    const searchInput = listHeader.querySelector('input');
    searchInput.addEventListener('input', (e) => {
      AppState.v3.search = e.target.value.toLowerCase();
      renderV3ListItems(scrollList);
    });
    center.appendChild(listHeader);

    const scrollList = document.createElement('div');
    scrollList.className = 'v3-scroll-list';

    function renderV3ListItems(target) {
      target.innerHTML = '';
      const items = SETTINGS_SCHEMA.filter(s => s.category === AppState.v3.activeCategory)
        .filter(s => !AppState.v3.search || s.label.toLowerCase().includes(AppState.v3.search));

      const card = document.createElement('div');
      card.className = 'setting-card';
      items.forEach(item => {
        card.appendChild(createSettingRow(item));
      });
      target.appendChild(card);
    }

    renderV3ListItems(scrollList);
    center.appendChild(scrollList);
    layout.appendChild(center);

    // Coluna 3: Painel Inspetor / Diff
    const inspector = document.createElement('div');
    inspector.className = 'v3-inspector-panel';

    const tabsBar = document.createElement('div');
    tabsBar.className = 'v3-inspector-tabs';
    tabsBar.innerHTML = `
      <button class="zenith-chip ${AppState.v3.inspectorTab === 'preview' ? 'active' : ''}" id="v3-tab-prev">
        ${icon('bar')} Prévia Gráfica
      </button>
      <button class="zenith-chip ${AppState.v3.inspectorTab === 'diff' ? 'active' : ''}" id="v3-tab-diff">
        ${icon('settings')} Diff Luau
      </button>
    `;
    tabsBar.querySelector('#v3-tab-prev').addEventListener('click', () => {
      AppState.v3.inspectorTab = 'preview';
      renderV3(container);
    });
    tabsBar.querySelector('#v3-tab-diff').addEventListener('click', () => {
      AppState.v3.inspectorTab = 'diff';
      renderV3(container);
    });
    inspector.appendChild(tabsBar);

    const inspectorBody = document.createElement('div');
    inspectorBody.className = 'v3-inspector-body';

    if (AppState.v3.inspectorTab === 'preview') {
      // Prévia Gráfica Dinâmica
      const previewCard = document.createElement('div');
      previewCard.className = 'mini-preview-frame';

      const barPreset = store.get('bar.format_preset');
      const barHeight = store.get('bar.height');
      const barRadius = store.get('bar.border_radius');
      const barOpacity = store.get('bar.opacity') / 100;
      const gapsIn = store.get('hyprland.gaps_in');
      const rounding = store.get('hyprland.rounding');

      previewCard.innerHTML = `
        <div style="font-size: 11px; color: var(--text-dim); margin-bottom: 12px; font-family: var(--font-mono);">
          SIMULAÇÃO EM TEMPO REAL
        </div>
        <!-- Mini Barra Zenith -->
        <div class="mini-bar-preview" style="
          height: ${barHeight}px;
          border-radius: ${barPreset === 'notch_hugger' ? `0 0 ${barRadius}px ${barRadius}px` : `${barRadius}px`};
          opacity: ${barOpacity};
          margin-bottom: 20px;
        ">
          <span>󰍜 1 2 3</span>
          <span style="font-weight: 700;">12:00</span>
          <span>󰖩 󰁹 98%</span>
        </div>

        <!-- Mini Janela Hyprland -->
        <div class="mini-hypr-window" style="
          border-radius: ${rounding}px;
          border-width: ${store.get('hyprland.border_size')}px;
          margin-top: ${gapsIn}px;
        ">
          <div class="mini-hypr-titlebar">
            <span>alacritty • zenith-shell</span>
            <span>✕</span>
          </div>
          <div style="font-family: var(--font-mono); font-size: 9px; color: var(--text-dim);">
            $ zenith-bench<br>
            [OK] Render time: 2.1ms (SHM)
          </div>
        </div>
      `;
      inspectorBody.appendChild(previewCard);
    } else {
      // Diff Luau
      const diffCard = document.createElement('div');
      diffCard.className = 'diff-view';
      const mods = store.modifiedKeys();

      if (mods.length === 0) {
        diffCard.innerHTML = '<span class="diff-meta">-- Nenhum override ativo em storage.json</span>\nreturn {}';
      } else {
        let diffCode = '<span class="diff-meta">-- storage.json (Overrides Ativos)</span>\n{\n';
        mods.forEach(k => {
          diffCode += `  <span class="diff-add">["${k}"] = ${JSON.stringify(store.get(k))}</span>,\n`;
        });
        diffCode += '}';
        diffCard.innerHTML = diffCode;
      }
      inspectorBody.appendChild(diffCard);
    }

    inspector.appendChild(inspectorBody);
    layout.appendChild(inspector);
    container.appendChild(layout);
  }

  // =========================================================================
  // V4: TOP-NAV MINIMAL (Zero Sidebar + Abas Horizontais + Sub-Pills)
  // =========================================================================
  function renderV4(container) {
    container.innerHTML = '';
    const layout = document.createElement('div');
    layout.className = 'v4-layout';

    // Header Unificado
    const header = document.createElement('div');
    header.className = 'v4-header';

    const topRow = document.createElement('div');
    topRow.className = 'v4-top-row';

    const navTabs = document.createElement('div');
    navTabs.className = 'v4-nav-tabs';

    const DOMAINS = [
      { id: 'appearance', label: 'Visual', icon: 'palette' },
      { id: 'bar', label: 'Barra', icon: 'bar' },
      { id: 'hyprland', label: 'Hyprland', icon: 'hyprland' },
      { id: 'dock', label: 'Dock', icon: 'dock' },
      { id: 'overlays', label: 'Superfícies', icon: 'overlays' },
      { id: 'widgets', label: 'Widgets', icon: 'widgets' }
    ];

    DOMAINS.forEach(dom => {
      const tab = document.createElement('div');
      tab.className = `v4-tab ${AppState.v4.activeDomain === dom.id ? 'active' : ''}`;
      tab.innerHTML = `${icon(dom.icon)} <span>${dom.label}</span>`;
      tab.addEventListener('click', () => {
        AppState.v4.activeDomain = dom.id;
        renderV4(container);
      });
      navTabs.appendChild(tab);
    });
    topRow.appendChild(navTabs);

    const tools = document.createElement('div');
    tools.style.display = 'flex';
    tools.style.gap = '8px';
    tools.style.alignItems = 'center';
    tools.innerHTML = `
      <div class="zenith-search-box" style="padding: 4px 8px;">
        ${icon('search')}
        <input type="text" class="zenith-search-input" placeholder="Buscar..." value="${AppState.v4.search}">
      </div>
      <button class="zenith-btn sm" id="v4-reset-btn" title="Restaurar padrões">
        ${icon('reset')}
      </button>
    `;
    tools.querySelector('input').addEventListener('input', (e) => {
      AppState.v4.search = e.target.value.toLowerCase();
      renderV4Body(body);
    });
    tools.querySelector('#v4-reset-btn').addEventListener('click', () => {
      store.resetCategory(AppState.v4.activeDomain);
    });
    topRow.appendChild(tools);
    header.appendChild(topRow);

    // Sub-Pills de Navegação por Âncora
    const subPills = document.createElement('div');
    subPills.className = 'v4-sub-pills';

    const ANCHORS = ['Todos', 'Primários', 'Avançados', 'Performance'];
    ANCHORS.forEach(anc => {
      const pill = document.createElement('button');
      pill.className = `zenith-chip ${AppState.v4.activeSubPill === anc.toLowerCase() ? 'active' : ''}`;
      pill.textContent = anc;
      pill.addEventListener('click', () => {
        AppState.v4.activeSubPill = anc.toLowerCase();
        subPills.querySelectorAll('.zenith-chip').forEach(p => p.classList.remove('active'));
        pill.classList.add('active');
        renderV4Body(body);
      });
      subPills.appendChild(pill);
    });
    header.appendChild(subPills);
    layout.appendChild(header);

    // Corpo de Conteúdo Amplo
    const body = document.createElement('div');
    body.className = 'v4-body-container';

    function renderV4Body(target) {
      target.innerHTML = '';
      const items = SETTINGS_SCHEMA.filter(s => s.category === AppState.v4.activeDomain)
        .filter(s => !AppState.v4.search || s.label.toLowerCase().includes(AppState.v4.search));

      const card = document.createElement('div');
      card.className = 'setting-card';
      card.innerHTML = `
        <div class="card-header">
          <span class="card-title">${icon(AppState.v4.activeDomain)} Painel Aberto de Configurações</span>
          <span class="card-subtitle">Largura Total Otimizada</span>
        </div>
      `;
      items.forEach(it => {
        card.appendChild(createSettingRow(it));
      });
      target.appendChild(card);
    }

    renderV4Body(body);
    layout.appendChild(body);
    container.appendChild(layout);
  }

  // =========================================================================
  // V5: SPOTLIGHT / SEARCH-FIRST (Hero Search + Tag Chips + Inline Edit)
  // =========================================================================
  function renderV5(container) {
    container.innerHTML = '';
    const layout = document.createElement('div');
    layout.className = 'v5-layout';

    // Seção Heroica de Busca
    const hero = document.createElement('div');
    hero.className = 'v5-search-hero';

    const spotlightBar = document.createElement('div');
    spotlightBar.className = 'v5-spotlight-bar';
    spotlightBar.innerHTML = `
      ${icon('search')}
      <input type="text" class="v5-spotlight-input" placeholder="Filtrar instantaneamente qualquer controle por nome, chave ou tag (Ctrl+F ou /)..." value="${AppState.v5.search}">
      <kbd>Ctrl+F</kbd>
    `;
    const sInput = spotlightBar.querySelector('input');
    sInput.addEventListener('input', (e) => {
      AppState.v5.search = e.target.value.toLowerCase();
      renderV5Results(results);
    });
    hero.appendChild(spotlightBar);

    // Linha de Chips de Filtro Rápido
    const chipsRow = document.createElement('div');
    chipsRow.className = 'v5-chips-row';

    const CHIPS = [
      { id: 'all', label: 'Todos os Controles' },
      { id: 'modified', label: `Modificados (${store.modifiedCount()})` },
      { id: 'visual', label: 'Visual & Cores' },
      { id: 'hyprland', label: 'Hyprland' },
      { id: 'bar', label: 'Barra' },
      { id: 'dock', label: 'Dock' },
      { id: 'performance', label: 'Performance' }
    ];

    CHIPS.forEach(ch => {
      const chip = document.createElement('button');
      chip.className = `zenith-chip ${AppState.v5.activeChip === ch.id ? 'active' : ''}`;
      chip.textContent = ch.label;
      chip.addEventListener('click', () => {
        AppState.v5.activeChip = ch.id;
        chipsRow.querySelectorAll('.zenith-chip').forEach(c => c.classList.remove('active'));
        chip.classList.add('active');
        renderV5Results(results);
      });
      chipsRow.appendChild(chip);
    });
    hero.appendChild(chipsRow);
    layout.appendChild(hero);

    // Palco Principal: Outline Lateral + Lista de Resultados
    const stage = document.createElement('div');
    stage.className = 'v5-main-stage';

    const outline = document.createElement('div');
    outline.className = 'v5-outline-nav';
    outline.innerHTML = `
      <div class="v5-outline-title">Grupos</div>
      <div class="v5-outline-item ${AppState.v5.activeOutline === 'all' ? 'active' : ''}" data-cat="all">Todos</div>
      <div class="v5-outline-item ${AppState.v5.activeOutline === 'appearance' ? 'active' : ''}" data-cat="appearance">Aparência</div>
      <div class="v5-outline-item ${AppState.v5.activeOutline === 'bar' ? 'active' : ''}" data-cat="bar">Barra</div>
      <div class="v5-outline-item ${AppState.v5.activeOutline === 'hyprland' ? 'active' : ''}" data-cat="hyprland">Hyprland</div>
      <div class="v5-outline-item ${AppState.v5.activeOutline === 'dock' ? 'active' : ''}" data-cat="dock">Dock</div>
      <div class="v5-outline-item ${AppState.v5.activeOutline === 'overlays' ? 'active' : ''}" data-cat="overlays">Overlays</div>
      <div class="v5-outline-item ${AppState.v5.activeOutline === 'widgets' ? 'active' : ''}" data-cat="widgets">Widgets</div>
    `;
    outline.querySelectorAll('.v5-outline-item').forEach(item => {
      item.addEventListener('click', () => {
        AppState.v5.activeOutline = item.dataset.cat;
        outline.querySelectorAll('.v5-outline-item').forEach(i => i.classList.remove('active'));
        item.classList.add('active');
        renderV5Results(results);
      });
    });
    stage.appendChild(outline);

    const results = document.createElement('div');
    results.className = 'v5-results-stream';

    function renderV5Results(target) {
      target.innerHTML = '';
      const q = AppState.v5.search;
      const chip = AppState.v5.activeChip;
      const outCat = AppState.v5.activeOutline;

      let filtered = SETTINGS_SCHEMA.filter(item => {
        if (outCat !== 'all' && item.category !== outCat) return false;
        if (chip === 'modified' && !store.isModified(item.key)) return false;
        if (chip === 'visual' && !item.tags.includes('visual')) return false;
        if (chip === 'hyprland' && item.category !== 'hyprland') return false;
        if (chip === 'bar' && item.category !== 'bar') return false;
        if (chip === 'dock' && item.category !== 'dock') return false;
        if (chip === 'performance' && !item.tags.includes('performance')) return false;

        if (q) {
          const matchLabel = item.label.toLowerCase().includes(q);
          const matchKey = item.key.toLowerCase().includes(q);
          const matchDesc = item.desc.toLowerCase().includes(q);
          const matchTag = item.tags.some(t => t.toLowerCase().includes(q));
          return matchLabel || matchKey || matchDesc || matchTag;
        }
        return true;
      });

      if (filtered.length === 0) {
        target.innerHTML = `
          <div style="padding: 40px; text-align: center; color: var(--text-dim);">
            ${icon('search')} Nenhum parâmetro encontrado para "${q || chip}".
          </div>
        `;
        return;
      }

      // Agrupar por categoria
      const groups = {};
      filtered.forEach(it => {
        groups[it.category] = groups[it.category] || [];
        groups[it.category].push(it);
      });

      Object.keys(groups).forEach(cat => {
        const groupHeader = document.createElement('div');
        groupHeader.className = 'v5-group-header';
        groupHeader.innerHTML = `${icon(cat)} <span>${cat.toUpperCase()} (${groups[cat].length})</span>`;
        target.appendChild(groupHeader);

        const card = document.createElement('div');
        card.className = 'setting-card';
        groups[cat].forEach(it => {
          card.appendChild(createSettingRow(it));
        });
        target.appendChild(card);
      });
    }

    renderV5Results(results);
    stage.appendChild(results);
    layout.appendChild(stage);
    container.appendChild(layout);
  }

  // --- Router Principal de Renderização da Janela ---
  function renderActiveVersion() {
    const area = document.getElementById('zenith-content-area');
    if (!area) return;

    if (AppState.activeVersion === 'v1') renderV1(area);
    else if (AppState.activeVersion === 'v2') renderV2(area);
    else if (AppState.activeVersion === 'v3') renderV3(area);
    else if (AppState.activeVersion === 'v4') renderV4(area);
    else if (AppState.activeVersion === 'v5') renderV5(area);

    updateGlobalUI();
  }

  // Atualiza indicadores e badges globais da barra do topo
  function updateGlobalUI() {
    // Contador de modificados
    const count = store.modifiedCount();
    const badge = document.getElementById('global-mod-counter');
    if (badge) {
      badge.textContent = `${count} alterados`;
      badge.className = `badge-counter ${count === 0 ? 'zero' : ''}`;
    }

    // Botões de Undo / Redo da barra de título da janela
    const undoBtn = document.getElementById('win-undo-btn');
    const redoBtn = document.getElementById('win-redo-btn');
    if (undoBtn) undoBtn.disabled = !store.canUndo();
    if (redoBtn) redoBtn.disabled = !store.canRedo();

    // Rótulo da janela
    const winLabel = document.getElementById('win-title-label');
    if (winLabel) {
      const vLabels = {
        v1: 'V1 — Cockpit Modular',
        v2: 'V2 — Command Hub',
        v3: 'V3 — Split Studio',
        v4: 'V4 — Top-Nav Minimal',
        v5: 'V5 — Spotlight Search'
      };
      winLabel.textContent = `Configurações do Zenith-Shell • ${vLabels[AppState.activeVersion]}`;
    }

    // Atualiza Drawer lateral de Prós/Contras
    renderDrawerInfo();
  }

  // Renderiza conteúdo do Drawer Lateral
  function renderDrawerInfo() {
    const vKey = AppState.activeVersion;
    const info = VERSION_ANALYSIS[vKey];
    const drawerBody = document.getElementById('drawer-body-content');
    if (!drawerBody || !info) return;

    drawerBody.innerHTML = `
      <div class="drawer-card">
        <div class="drawer-card-title">${icon('info')} Proposta Arquitetural</div>
        <div class="drawer-card-text">${info.concept}</div>
      </div>

      <div class="drawer-card">
        <div class="drawer-card-title" style="color: var(--accent-green);">${icon('check')} Prós & Vantagens de UX</div>
        <ul class="pros-list">
          ${info.pros.map(p => `<li>${p}</li>`).join('')}
        </ul>
      </div>

      <div class="drawer-card">
        <div class="drawer-card-title" style="color: var(--accent-red);">${icon('close')} Contras & Trade-offs</div>
        <ul class="cons-list">
          ${info.cons.map(c => `<li>${c}</li>`).join('')}
        </ul>
      </div>

      <div class="drawer-card">
        <div class="drawer-card-title">${icon('hyprland')} Viabilidade & Complexidade no Motor Luau</div>
        <div class="drawer-card-text">${info.luauFeasibility}</div>
        <pre class="code-snippet"><code>${escapeHTML(info.luauSnippet)}</code></pre>
      </div>
    `;
  }

  function escapeHTML(str) {
    return str.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
  }

  // --- Inicialização e Escuta de Eventos Globais ---
  function init() {
    // Alternância de Versão
    document.querySelectorAll('.version-btn').forEach(btn => {
      btn.addEventListener('click', () => {
        const v = btn.dataset.v;
        if (AppState.activeVersion === v) return;
        AppState.activeVersion = v;
        document.querySelectorAll('.version-btn').forEach(b => b.classList.remove('active'));
        btn.classList.add('active');
        renderActiveVersion();
      });
    });

    // Toggle Tema Escuro / Claro
    const themeBtn = document.getElementById('tool-theme-btn');
    if (themeBtn) {
      themeBtn.addEventListener('click', () => {
        AppState.isDark = !AppState.isDark;
        store.set('appearance.darkMode', AppState.isDark);
        document.body.classList.toggle('theme-light', !AppState.isDark);
        themeBtn.innerHTML = AppState.isDark ? `${icon('sun')} Escuro` : `${icon('moon')} Claro`;
      });
    }

    // Toggle Tamanho da Janela (1040x660 vs 820x560)
    const sizeBtn = document.getElementById('tool-size-btn');
    if (sizeBtn) {
      sizeBtn.addEventListener('click', () => {
        AppState.isCompact = !AppState.isCompact;
        document.body.classList.toggle('size-compact', AppState.isCompact);
        sizeBtn.textContent = AppState.isCompact ? '󰍹 Compacto (820x560)' : '󰹑 Padrão (1040x660)';
      });
    }

    // Toggle Drawer Lateral
    const drawerBtn = document.getElementById('tool-drawer-btn');
    const drawer = document.getElementById('info-drawer');
    const closeDrawerBtn = document.getElementById('drawer-close-btn');

    if (drawerBtn && drawer) {
      drawerBtn.addEventListener('click', () => {
        AppState.drawerOpen = !AppState.drawerOpen;
        drawer.classList.toggle('open', AppState.drawerOpen);
        drawerBtn.classList.toggle('active', AppState.drawerOpen);
      });
    }

    if (closeDrawerBtn && drawer) {
      closeDrawerBtn.addEventListener('click', () => {
        AppState.drawerOpen = false;
        drawer.classList.remove('open');
        if (drawerBtn) drawerBtn.classList.remove('active');
      });
    }

    // Reset Global
    const resetAllBtn = document.getElementById('tool-reset-all');
    if (resetAllBtn) {
      resetAllBtn.addEventListener('click', () => {
        if (store.modifiedCount() > 0) {
          if (confirm('Deseja restaurar todos os parâmetros alterados para os padrões de fábrica?')) {
            store.resetAll();
          }
        }
      });
    }

    // Undo / Redo na barra de título
    const winUndo = document.getElementById('win-undo-btn');
    const winRedo = document.getElementById('win-redo-btn');
    if (winUndo) winUndo.addEventListener('click', () => store.undo());
    if (winRedo) winRedo.addEventListener('click', () => store.redo());

    // Inscrição reativa no Store
    store.subscribe(() => {
      renderActiveVersion();
    });

    // Atalhos de Teclado
    window.addEventListener('keydown', (e) => {
      // Ignora se estiver digitando em campo de input
      const tag = e.target.tagName.toLowerCase();
      if (tag === 'input' || tag === 'textarea') {
        if (e.key === 'Escape') {
          e.target.blur();
        }
        return;
      }

      if ((e.ctrlKey || e.metaKey) && (e.key === 'z' || e.key === 'Z')) {
        if (e.shiftKey) store.redo();
        else store.undo();
        e.preventDefault();
      } else if ((e.ctrlKey || e.metaKey) && (e.key === 'y' || e.key === 'Y')) {
        store.redo();
        e.preventDefault();
      } else if ((e.ctrlKey || e.metaKey) && (e.key === 'f' || e.key === 'F') || e.key === '/') {
        // Foca no campo de busca da versão atual
        const searchInput = document.querySelector('.zenith-search-input, .v5-spotlight-input, .v2-command-search input');
        if (searchInput) {
          searchInput.focus();
          e.preventDefault();
        }
      } else if (e.key >= '1' && e.key <= '5') {
        const v = `v${e.key}`;
        const btn = document.querySelector(`.version-btn[data-v="${v}"]`);
        if (btn) btn.click();
      } else if (e.key === 't' || e.key === 'T') {
        if (themeBtn) themeBtn.click();
      } else if (e.key === 's' || e.key === 'S') {
        if (sizeBtn) sizeBtn.click();
      } else if (e.key === 'Escape') {
        if (AppState.drawerOpen && closeDrawerBtn) {
          closeDrawerBtn.click();
        }
      }
    });

    // Render Inicial
    renderActiveVersion();
  }

  // Executa inicialização quando DOM estiver pronto
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }

})();
