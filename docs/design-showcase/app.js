/**
 * Zenith Shell — Design Studio & Interactive Showcase
 * Orchestrates themes, backdrops, live bar simulation, interactive previews,
 * and JSON configuration exports.
 */

(function () {
  'use strict';

  // 1. Inicialização segura do namespace de dados
  window.ZenithShowcase = window.ZenithShowcase || {};
  window.ZenithShowcase.widgets = window.ZenithShowcase.widgets || [];
  window.ZenithShowcase.popups = window.ZenithShowcase.popups || [];
  window.ZenithShowcase.launchers = window.ZenithShowcase.launchers || [];
  window.ZenithShowcase.docks = window.ZenithShowcase.docks || [];

  // Normaliza variant numérico (1..5) ou string ("v1".."V5") para "v1".."v5"
  function normalizeVariant(v) {
    if (v === null || v === undefined) return 'v1';
    const s = String(v).trim().toLowerCase();
    return s.startsWith('v') ? s : 'v' + s;
  }

  // Normaliza variant numérico (1..5) ou string ("v1".."V5") para chave "v1".."v5"
  function normalizeVariant(v) {
    if (v === null || v === undefined || v === '') return 'v1';
    if (typeof v === 'number') return 'v' + v;
    const s = String(v).trim().toLowerCase();
    return s.startsWith('v') ? s : 'v' + s;
  }

  // 2. Chaves de Armazenamento Local
  const STORAGE_KEYS = {
    THEME: 'zenith_showcase_theme',
    BACKDROP: 'zenith_showcase_backdrop',
    SELECTIONS: 'zenith_showcase_selections',
    TAB: 'zenith_showcase_tab',
  };

  // 3. Estado da Aplicação
  const state = {
    theme: localStorage.getItem(STORAGE_KEYS.THEME) || 'mocha',
    backdrop: localStorage.getItem(STORAGE_KEYS.BACKDROP) || 'aurora',
    activeTab: localStorage.getItem(STORAGE_KEYS.TAB) || 'widgets',
    widgetFilter: {
      section: 'all',
      style: 'all',
      search: '',
    },
    popupFilter: {
      style: 'all',
      search: '',
    },
    launcherFilter: 'all',
    dockFilter: 'all',
    selections: {
      widgets: {},
      popups: {},
      launcher: 'v1',
      dock: 'v1',
    },
  };

  // Carregar seleções salvas
  try {
    const saved = localStorage.getItem(STORAGE_KEYS.SELECTIONS);
    if (saved) {
      const parsed = JSON.parse(saved);
      if (parsed && typeof parsed === 'object') {
        state.selections = Object.assign(state.selections, parsed);
      }
    }
  } catch (e) {
    console.warn('Erro ao carregar seleções salvas:', e);
  }

  // 4. Catálogo de Ícones SVG Padrão (Zero Nerd Font PUA)
  const ICONS = {
    check: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5"><polyline points="20 6 9 17 4 12"/></svg>',
    star: '<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" stroke="none"><polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/></svg>',
    starOutline: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/></svg>',
    expand: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polyline points="15 3 21 3 21 9"/><polyline points="9 21 3 21 3 15"/><line x1="21" y1="3" x2="14" y2="10"/><line x1="3" y1="21" x2="10" y2="14"/></svg>',
    clock: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>',
    volume: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M19.07 4.93a10 10 0 0 1 0 14.14M15.54 8.46a5 5 0 0 1 0 7.07"/></svg>',
    wifi: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M5 12.55a11 11 0 0 1 14.08 0"/><path d="M1.42 9a16 16 0 0 1 21.16 0"/><path d="M8.53 16.11a6 6 0 0 1 6.95 0"/><line x1="12" y1="20" x2="12.01" y2="20"/></svg>',
    battery: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="1" y="6" width="18" height="12" rx="2"/><line x1="23" y1="10" x2="23" y2="14"/></svg>',
    cpu: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="4" y="4" width="16" height="16" rx="2"/><rect x="9" y="9" width="6" height="6"/><line x1="9" y1="1" x2="9" y2="4"/><line x1="15" y1="1" x2="15" y2="4"/><line x1="9" y1="20" x2="9" y2="23"/><line x1="15" y1="20" x2="15" y2="23"/><line x1="20" y1="9" x2="23" y2="9"/><line x1="20" y1="14" x2="23" y2="14"/><line x1="1" y1="9" x2="4" y2="9"/><line x1="1" y1="14" x2="4" y2="14"/></svg>',
    sparkles: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="m12 3-1.912 5.813a2 2 0 0 1-1.275 1.275L3 12l5.813 1.912a2 2 0 0 1 1.275 1.275L12 21l1.912-5.813a2 2 0 0 1 1.275-1.275L21 12l-5.813-1.912a2 2 0 0 1-1.275-1.275L12 3Z"/></svg>',
  };

  // 5. Dados de Exemplo / Fallback Elegante
  // Usados se os scripts de dados data/*.js ainda estiverem vazios ou não carregados
  const FALLBACK_DATA = {
    widgets: [
      {
        id: 'workspaces',
        label: 'Workspaces',
        section: 'left',
        slot: 1,
        variations: [
          { id: 'workspaces-v1', variant: 'v1', style: 'Glass Aurora', name: 'Aurora Island', description: 'Pílulas translúcidas com aro de luz e indicador ativo no gradiente aurora.', html: '<div class="zs-widget-pill zs-widget-v1"><span style="color:var(--primary);font-weight:700">● 1</span><span>2</span><span>3</span></div>' },
          { id: 'workspaces-v2', variant: 'v2', style: 'Minimal Flat', name: 'Crisp Dots', description: 'Pontos geométricos de alto contraste e bordas limpas.', html: '<div class="zs-widget-pill zs-widget-v2"><span>[1]</span><span>2</span><span>3</span></div>' },
          { id: 'workspaces-v3', variant: 'v3', style: 'Bento Pill', name: 'Segmented Bento', description: 'Cápsulas individuais independentes no formato bento.', html: '<div class="zs-widget-pill zs-widget-v3"><span style="background:var(--primary-container);color:var(--primary);padding:2px 6px;border-radius:4px">1</span><span>2</span></div>' },
          { id: 'workspaces-v4', variant: 'v4', style: 'Compact Mono', name: 'ASCII Terminal', description: 'Dígitos em largura fixa mono com estética cyber.', html: '<div class="zs-widget-pill zs-widget-v4">WS:01* 02  03</div>' },
          { id: 'workspaces-v5', variant: 'v5', style: 'Expressive Accent', name: 'Saturated Bubble', description: 'Pílula colorida viva com brilho radial dinâmico.', html: '<div class="zs-widget-pill zs-widget-v5">★ WS 1 · 2 · 3</div>' },
        ]
      },
      {
        id: 'clock',
        label: 'Hora e Data',
        section: 'center',
        slot: 2,
        popup: 'Calendar',
        variations: [
          { id: 'clock-v1', variant: 'v1', style: 'Glass Aurora', name: 'Aurora Glass Clock', description: 'Tipografia mono tabular com divisor pulsante e reflexo especular.', html: '<div class="zs-widget-pill zs-widget-v1"><span style="font-family:var(--font-mono);font-weight:600">14:32</span><span style="opacity:0.6;font-size:10px">TER 29</span></div>' },
          { id: 'clock-v2', variant: 'v2', style: 'Minimal Flat', name: 'Flat Minimal Clock', description: 'Hora limpa em fonte sans moderna sem enfeites.', html: '<div class="zs-widget-pill zs-widget-v2"><span style="font-weight:600">14:32</span></div>' },
          { id: 'clock-v3', variant: 'v3', style: 'Bento Pill', name: 'Dual Bento Card', description: 'Dois compartimentos: relógio à esquerda e data em chip.', html: '<div class="zs-widget-pill zs-widget-v3"><span style="font-family:var(--font-mono)">14:32</span><span class="zs-pill-chip">29 NOV</span></div>' },
          { id: 'clock-v4', variant: 'v4', style: 'Compact Mono', name: 'Cyber Terminal Time', description: 'Timestamp denso em fonte mono para máxima economia de pixels.', html: '<div class="zs-widget-pill zs-widget-v4">2026-11-29 14:32:00</div>' },
          { id: 'clock-v5', variant: 'v5', style: 'Expressive Accent', name: 'Accent Highlight Time', description: 'Destaque saturado na hora e pílula vibrante.', html: '<div class="zs-widget-pill zs-widget-v5"><span>14:32:05</span></div>' },
        ]
      },
      {
        id: 'volume',
        label: 'Volume',
        section: 'right',
        slot: 2,
        popup: 'Audio',
        variations: [
          { id: 'volume-v1', variant: 'v1', style: 'Glass Aurora', name: 'Aurora Glass Meter', description: 'Ícone de alto-falante e medidor em pílula de 6px com gradiente.', html: '<div class="zs-widget-pill zs-widget-v1"><span>🔊</span><span style="font-family:var(--font-mono)">68%</span></div>' },
          { id: 'volume-v2', variant: 'v2', style: 'Minimal Flat', name: 'Minimal Icon Only', description: 'Apenas ícone e porcentagem direta com alto contraste.', html: '<div class="zs-widget-pill zs-widget-v2"><span>Vol 68%</span></div>' },
          { id: 'volume-v3', variant: 'v3', style: 'Bento Pill', name: 'Bento Segmented Audio', description: 'Contêiner separado com controle rotativo integrado.', html: '<div class="zs-widget-pill zs-widget-v3"><span>󰕾 68%</span></div>' },
          { id: 'volume-v4', variant: 'v4', style: 'Compact Mono', name: 'Compact Audio Bar', description: 'Barra de caracteres ASCII [====··] 68%.', html: '<div class="zs-widget-pill zs-widget-v4">VOL [■■■□] 68%</div>' },
          { id: 'volume-v5', variant: 'v5', style: 'Expressive Accent', name: 'Dynamic Color Level', description: 'Cor dinâmica conforme o nível do volume.', html: '<div class="zs-widget-pill zs-widget-v5"><span>󰕾 68%</span></div>' },
        ]
      }
    ],
    popups: [
      {
        id: 'calendar',
        label: 'Calendário & Eventos',
        category: 'Status',
        linkedWidget: 'clock',
        variations: [
          { id: 'calendar-v1', variant: 'v1', style: 'Glass Aurora', name: 'Aurora Glass Calendar', description: 'Calendário mensal com grade suave, dia atual em aurora e eventos.', html: '<div class="zs-popup-stage" style="width:260px"><div style="font-weight:700;margin-bottom:8px">Novembro 2026</div><div style="display:grid;grid-template-columns:repeat(7,1fr);gap:4px;text-align:center;font-size:11px"><span style="color:var(--text-muted)">D</span><span>S</span><span>T</span><span>Q</span><span>Q</span><span>S</span><span>S</span><span>22</span><span>23</span><span>24</span><span>25</span><span>26</span><span>27</span><span>28</span><span style="background:var(--primary);color:var(--on-primary);border-radius:4px;font-weight:700">29</span><span>30</span></div></div>' },
          { id: 'calendar-v2', variant: 'v2', style: 'Minimal Flat', name: 'Flat Grid Calendar', description: 'Grade pura e direta sem sombras ou vidros.', html: '<div class="zs-popup-stage" style="width:260px;background:var(--surface)"><b>Novembro 2026</b><p style="font-size:12px;margin-top:6px">Sem eventos hoje.</p></div>' },
          { id: 'calendar-v3', variant: 'v3', style: 'Bento Pill', name: 'Bento Calendar & Agenda', description: 'Cartões modulares de calendário e lista de tarefas.', html: '<div class="zs-popup-stage" style="width:260px"><div class="zs-pill-chip">Agenda</div><p style="font-size:12px;margin-top:6px">Hoje: 14h Reunião</p></div>' },
          { id: 'calendar-v4', variant: 'v4', style: 'Compact Mono', name: 'Cal Terminal Matrix', description: 'Matriz estilo utilitário cal UNIX em fonte mono.', html: '<div class="zs-popup-stage" style="width:260px;font-family:var(--font-mono);font-size:11px">Nov 2026<br>Su Mo Tu We Th Fr Sa<br>22 23 24 25 26 27 28<br><b>29</b> 30</div>' },
          { id: 'calendar-v5', variant: 'v5', style: 'Expressive Accent', name: 'Accent Ribbon Calendar', description: 'Faixa colorida com destaques vibrantes.', html: '<div class="zs-popup-stage" style="width:260px;border-top:3px solid var(--primary)"><div style="font-weight:700">Hoje, 29 de Novembro</div></div>' },
        ]
      }
    ],
    launchers: [
      { id: 'launcher-v1', variant: 'v1', style: 'Glass Aurora', name: 'Aurora Spotlight Launcher', description: 'Cápsula centralizada estilo Spotlight com campo de busca com anel aurora, aplicativos frequentes em grade e calculadora instantânea.', html: '<div class="zs-popup-stage" style="width:480px;box-shadow:var(--shadow-lg)"><div style="display:flex;align-items:center;gap:10px;padding:8px 12px;background:var(--surface-variant);border-radius:var(--radius-md);border:1px solid var(--primary)"><span style="color:var(--primary)">🔍</span><input type="text" class="zs-search-input" data-launcher-search placeholder="Buscar apps, arquivos ou calcular (ex: 42 * 8)..." style="border:none;background:transparent"><span class="zs-pill-chip">Esc</span></div><div style="display:grid;grid-template-columns:repeat(4,1fr);gap:10px;margin-top:16px"><div class="zs-card" style="align-items:center;text-align:center;padding:12px"><span>🌐</span><span style="font-size:11px;font-weight:600">Firefox</span></div><div class="zs-card" style="align-items:center;text-align:center;padding:12px"><span>💻</span><span style="font-size:11px;font-weight:600">Alacritty</span></div><div class="zs-card" style="align-items:center;text-align:center;padding:12px"><span>📁</span><span style="font-size:11px;font-weight:600">Thunar</span></div><div class="zs-card" style="align-items:center;text-align:center;padding:12px"><span>⚙️</span><span style="font-size:11px;font-weight:600">Ajustes</span></div></div></div>' },
      { id: 'launcher-v2', variant: 'v2', style: 'Minimal Flat', name: 'Command Center Flat', description: 'Painel compacto com lista vertical minimalista e filtros rápidos de categoria.', html: '<div class="zs-popup-stage" style="width:440px"><input type="text" class="zs-search-input" placeholder="Comando..."><div style="margin-top:12px;font-size:12px">❯ Terminal<br>❯ Navegador Web<br>❯ Gerenciador de Arquivos</div></div>' },
      { id: 'launcher-v3', variant: 'v3', style: 'Bento App Drawer', name: 'Bento Grid Drawer', description: 'Divisões bento categorizadas (Produtividade, Sistema, Mídia, Desenvolvimento).', html: '<div class="zs-popup-stage" style="width:500px"><div style="display:grid;grid-template-columns:1fr 1fr;gap:10px"><div class="zs-card"><b>Produtividade</b><p style="font-size:11px">Obsidian, LibreOffice</p></div><div class="zs-card"><b>Desenvolvimento</b><p style="font-size:11px">VS Code, Neovim</p></div></div></div>' },
      { id: 'launcher-v4', variant: 'v4', style: 'Compact Mono', name: 'Cyber Terminal Fuzzy', description: 'Lançador de linha de comando com pontuação de fuzzy search e tags mono.', html: '<div class="zs-popup-stage" style="width:460px;font-family:var(--font-mono)"><div style="color:var(--primary)">zenith-run&gt; _</div><div style="margin-top:8px;font-size:11px">[98%] /usr/bin/alacritty<br>[85%] /usr/bin/firefox</div></div>' },
      { id: 'launcher-v5', variant: 'v5', style: 'Expressive Accent', name: 'Cockpit HUD Launcher', description: 'Interface arrojada com cartões grandes, badges de status de app e atalhos de energia integrados.', html: '<div class="zs-popup-stage" style="width:500px;border-left:4px solid var(--primary)"><div style="display:flex;justify-content:space-between"><h3>Cockpit Launcher</h3><span class="zs-badge zs-badge-v5">HYPRLAND</span></div><input type="text" class="zs-search-input" style="margin-top:10px" placeholder="Digite para buscar..."></div>' },
    ],
    docks: [
      { id: 'dock-v1', variant: 'v1', style: 'Glass Aurora', name: 'Aurora Floating Dock', description: 'Dock flutuante com curvatura r24, efeito vidro fosco, ampliação sob cursor e indicadores de apps abertos.', html: '<div class="zs-bar-track" style="height:52px;padding:0 16px;gap:12px;width:auto;display:inline-flex;box-shadow:var(--shadow-lg)"><span style="font-size:24px;cursor:pointer">🌐</span><span style="font-size:24px;cursor:pointer">💻</span><span style="font-size:24px;cursor:pointer">📁</span><span style="font-size:24px;cursor:pointer">🎵</span><span style="font-size:24px;cursor:pointer">⚙️</span></div>' },
      { id: 'dock-v2', variant: 'v2', style: 'Minimal Flush Bar', name: 'Flush Edge Dock', description: 'Barra encostada na borda inferior da tela, sem margens ou raio nos cantos inferiores.', html: '<div style="background:var(--surface);padding:8px 20px;border-top:1px solid var(--border);display:inline-flex;gap:16px"><span style="font-size:20px">🌐</span><span style="font-size:20px">💻</span><span style="font-size:20px">📁</span></div>' },
      { id: 'dock-v3', variant: 'v3', style: 'Bento Island Modules', name: 'Split Islands Dock', description: 'Três ilhas flutuantes separadas: Apps Fixados, Apps Abertos e Hub de Ações Rápidas.', html: '<div style="display:inline-flex;gap:10px"><div class="zs-bar-track" style="height:44px;width:auto;display:inline-flex"><span>🌐</span><span>💻</span></div><div class="zs-bar-track" style="height:44px;width:auto;display:inline-flex"><span>📁</span><span>🎵</span></div></div>' },
      { id: 'dock-v4', variant: 'v4', style: 'Compact Cyber Strip', name: 'Cyber Strip Dock', description: 'Dock extremamente estreito com ícones minimalistas e pontos de contagem.', html: '<div class="zs-widget-pill zs-widget-v4" style="height:32px;gap:10px"><span style="color:var(--primary)">[1] WEB</span><span>[2] TERM</span><span>[3] FILE</span></div>' },
      { id: 'dock-v5', variant: 'v5', style: 'Expressive Accent', name: 'Accent Glow Cockpit Dock', description: 'Cores vibrantes sob os ícones com halos de luz quando ativos.', html: '<div class="zs-bar-track" style="height:54px;border-color:var(--primary);box-shadow:var(--shadow-aurora);width:auto;display:inline-flex;gap:14px"><span style="font-size:24px">🌐</span><span style="font-size:24px">💻</span><span style="font-size:24px">📁</span></div>' },
    ]
  };

  // 6. Resolução dos Dados (Usa os carregados de window.ZenithShowcase ou fallback)
  function getData() {
    const raw = window.ZenithShowcase;
    return {
      widgets: (raw.widgets && raw.widgets.length > 0) ? raw.widgets : FALLBACK_DATA.widgets,
      popups: (raw.popups && raw.popups.length > 0) ? raw.popups : FALLBACK_DATA.popups,
      launchers: (raw.launchers && raw.launchers.length > 0) ? raw.launchers : FALLBACK_DATA.launchers,
      docks: (raw.docks && raw.docks.length > 0) ? raw.docks : FALLBACK_DATA.docks,
    };
  }

  // 7. Utilitários de Interface e Notificações (Toast)
  function showToast(message) {
    const toast = document.getElementById('zs-toast');
    const msg = document.getElementById('zs-toast-msg');
    if (!toast || !msg) return;

    msg.textContent = message;
    toast.classList.add('is-visible');

    if (toast._timer) clearTimeout(toast._timer);
    toast._timer = setTimeout(() => {
      toast.classList.remove('is-visible');
    }, 2800);
  }

  function saveSelections() {
    try {
      localStorage.setItem(STORAGE_KEYS.SELECTIONS, JSON.stringify(state.selections));
    } catch (e) {
      console.warn('Erro ao salvar no localStorage:', e);
    }
    updateSelectionsBadge();
  }

  function updateSelectionsBadge() {
    const badge = document.getElementById('zs-selected-badge');
    if (!badge) return;

    let count = 0;
    if (state.selections.widgets) count += Object.keys(state.selections.widgets).length;
    if (state.selections.popups) count += Object.keys(state.selections.popups).length;
    if (state.selections.launcher) count += 1;
    if (state.selections.dock) count += 1;

    badge.textContent = count;
  }

  // 8. Aplicação de Tema e Backdrop
  function applyTheme(themeName) {
    state.theme = themeName;
    document.documentElement.setAttribute('data-theme', themeName);
    localStorage.setItem(STORAGE_KEYS.THEME, themeName);
    const select = document.getElementById('zs-theme-select');
    if (select) select.value = themeName;
  }

  function applyBackdrop(backdropName) {
    state.backdrop = backdropName;
    document.documentElement.setAttribute('data-backdrop', backdropName);
    localStorage.setItem(STORAGE_KEYS.BACKDROP, backdropName);
    const select = document.getElementById('zs-backdrop-select');
    if (select) select.value = backdropName;
  }

  // 9. Atualização de Contadores do Cabeçalho e Abas
  function updateCounters() {
    const data = getData();

    let widgetVariationsCount = 0;
    data.widgets.forEach(w => {
      widgetVariationsCount += (w.variations ? w.variations.length : 0);
    });

    let popupVariationsCount = 0;
    data.popups.forEach(p => {
      popupVariationsCount += (p.variations ? p.variations.length : 0);
    });

    const launcherCount = data.launchers.length;
    const dockCount = data.docks.length;
    const totalVariations = widgetVariationsCount + popupVariationsCount + launcherCount + dockCount;

    const counterText = document.getElementById('zs-counter-text');
    if (counterText) {
      counterText.textContent = `${totalVariations} variações carregadas (${data.widgets.length} widgets, ${data.popups.length} popups, ${launcherCount} launchers, ${dockCount} docks)`;
    }

    const cWidgets = document.getElementById('count-widgets');
    if (cWidgets) cWidgets.textContent = data.widgets.length;

    const cPopups = document.getElementById('count-popups');
    if (cPopups) cPopups.textContent = data.popups.length;

    const cLaunchers = document.getElementById('count-launchers');
    if (cLaunchers) cLaunchers.textContent = launcherCount;

    const cDocks = document.getElementById('count-docks');
    if (cDocks) cDocks.textContent = dockCount;

    updateSelectionsBadge();
  }

  // 10. Renderizador do Simulador de Barra Ao Vivo (Live Bar Simulator)
  function renderLiveBar() {
    const data = getData();
    const leftCluster = document.getElementById('zs-bar-left');
    const centerCluster = document.getElementById('zs-bar-center');
    const rightCluster = document.getElementById('zs-bar-right');

    if (!leftCluster || !centerCluster || !rightCluster) return;

    leftCluster.innerHTML = '';
    centerCluster.innerHTML = '';
    rightCluster.innerHTML = '';

    // Agrupar widgets por seção
    const sections = { left: [], center: [], right: [] };

    data.widgets.forEach(widget => {
      const sec = (widget.section || 'right').toLowerCase();
      if (sections[sec]) {
        sections[sec].push(widget);
      } else {
        sections.right.push(widget);
      }
    });

    // Ordenar por slot
    ['left', 'center', 'right'].forEach(secKey => {
      sections[secKey].sort((a, b) => (a.slot || 1) - (b.slot || 1));
    });

    // Função de inserção de nó do widget na barra
    function insertWidgets(targetCluster, widgetList) {
      widgetList.forEach(widget => {
        // Encontra a variação selecionada (ou a primeira V1 por padrão)
        const selectedVariantKey = (state.selections.widgets && state.selections.widgets[widget.id]) || 'v1';
        let variation = null;

        if (widget.variations && widget.variations.length > 0) {
          variation = widget.variations.find(v => normalizeVariant(v.variant) === normalizeVariant(selectedVariantKey)) || widget.variations[0];
        }

        if (!variation) return;

        const vKey = normalizeVariant(variation.variant);
        const widgetEl = document.createElement('div');
        widgetEl.className = 'zs-live-widget-item';
        widgetEl.setAttribute('data-widget-id', widget.id);
        widgetEl.setAttribute('title', `${widget.label} (${vKey.toUpperCase()} - ${variation.style})\nClique para rolar até o widget`);
        widgetEl.innerHTML = variation.html;

        // Clique no simulador rola suavemente até o bloco do widget
        widgetEl.addEventListener('click', () => {
          const targetBlock = document.getElementById(`widget-block-${widget.id}`);
          if (targetBlock) {
            targetBlock.scrollIntoView({ behavior: 'smooth', block: 'center' });
            targetBlock.style.outline = '2px solid var(--primary)';
            setTimeout(() => { targetBlock.style.outline = 'none'; }, 1600);
          }
        });

        targetCluster.appendChild(widgetEl);
      });
    }

    insertWidgets(leftCluster, sections.left);
    insertWidgets(centerCluster, sections.center);
    insertWidgets(rightCluster, sections.right);
  }

  // 11. Renderizador da Aba de Widgets
  function renderWidgetsTab() {
    const data = getData();
    const container = document.getElementById('zs-widgets-container');
    if (!container) return;

    container.innerHTML = '';

    const secFilter = state.widgetFilter.section;
    const styleFilter = state.widgetFilter.style;
    const searchFilter = state.widgetFilter.search.trim().toLowerCase();

    const filteredWidgets = data.widgets.filter(widget => {
      // Filtro de seção
      if (secFilter !== 'all' && (widget.section || 'right').toLowerCase() !== secFilter) {
        return false;
      }
      // Filtro de texto
      if (searchFilter) {
        const matchesName = (widget.label || '').toLowerCase().includes(searchFilter);
        const matchesId = (widget.id || '').toLowerCase().includes(searchFilter);
        const matchesKeywords = (widget.keywords || '').toLowerCase().includes(searchFilter);
        if (!matchesName && !matchesId && !matchesKeywords) return false;
      }
      return true;
    });

    if (filteredWidgets.length === 0) {
      container.innerHTML = `
        <div class="zs-item-block" style="text-align:center;padding:48px 24px;">
          <p style="color:var(--text-muted);font-size:14px;">Nenhum widget encontrado para o filtro atual.</p>
        </div>
      `;
      return;
    }

    filteredWidgets.forEach(widget => {
      const block = document.createElement('div');
      block.className = 'zs-item-block';
      block.id = `widget-block-${widget.id}`;

      const selectedVariant = (state.selections.widgets && state.selections.widgets[widget.id]) || 'v1';

      // Header do Bloco do Widget
      const header = document.createElement('div');
      header.className = 'zs-item-header';
      header.innerHTML = `
        <div class="zs-item-title-group">
          <span class="zs-item-name">${widget.label || widget.id}</span>
          <span class="zs-item-id">bar/${widget.id}</span>
          <span class="zs-pill-chip">Seção: ${(widget.section || 'right').toUpperCase()} (Vaga ${widget.slot || 1})</span>
          ${widget.popup ? `<span class="zs-pill-chip" style="color:var(--primary)">Overlay: ${widget.popup}</span>` : ''}
        </div>
        <div class="zs-item-meta">
          <span class="zs-text-muted" style="font-size:11px;">Selecionado: <strong style="color:var(--primary)">${selectedVariant.toUpperCase()}</strong></span>
        </div>
      `;
      block.appendChild(header);

      // Grade das 5 Variações
      const grid = document.createElement('div');
      grid.className = 'zs-variations-grid';

      const variations = widget.variations || [];
      variations.forEach(variation => {
        const vKey = normalizeVariant(variation.variant);

        // Se houver filtro de estilo ativo e não casar, oculta o card
        if (styleFilter !== 'all' && vKey !== normalizeVariant(styleFilter)) {
          return;
        }

        const isSelected = normalizeVariant(selectedVariant) === vKey;

        const card = document.createElement('div');
        card.className = `zs-card ${isSelected ? 'is-selected' : ''}`;
        card.id = `card-${widget.id}-${vKey}`;

        card.innerHTML = `
          <div class="zs-card-top">
            <span class="zs-badge zs-badge-${vKey}">${vKey.toUpperCase()}</span>
            <span class="zs-card-style-title">${variation.style || 'Custom Style'}</span>
          </div>
          <div class="zs-card-preview zs-bar-stage">
            ${variation.html}
          </div>
          <div class="zs-card-desc">
            <strong>${variation.name || ''}</strong><br>
            ${variation.description || 'Variação visual do widget.'}
          </div>
          <div class="zs-card-footer">
            <button class="zs-btn zs-btn-sm ${isSelected ? 'zs-btn-primary' : 'zs-btn-secondary'} zs-btn-select" data-select-widget="${widget.id}" data-variant="${vKey}">
              ${isSelected ? ICONS.check + ' Selecionado' : ICONS.starOutline + ' Selecionar'}
            </button>
          </div>
        `;

        // Botão Selecionar
        const selectBtn = card.querySelector('.zs-btn-select');
        selectBtn.addEventListener('click', (e) => {
          e.stopPropagation();
          state.selections.widgets = state.selections.widgets || {};
          state.selections.widgets[widget.id] = vKey;
          saveSelections();

          // Atualiza cards desse widget
          block.querySelectorAll('.zs-card').forEach(c => c.classList.remove('is-selected'));
          block.querySelectorAll('.zs-btn-select').forEach(b => {
            b.className = 'zs-btn zs-btn-sm zs-btn-secondary zs-btn-select';
            b.innerHTML = ICONS.starOutline + ' Selecionar';
          });

          card.classList.add('is-selected');
          selectBtn.className = 'zs-btn zs-btn-sm zs-btn-primary zs-btn-select';
          selectBtn.innerHTML = ICONS.check + ' Selecionado';

          // Atualiza live bar
          renderLiveBar();
          showToast(`Widget "${widget.label}" atualizado para ${vKey.toUpperCase()}!`);
        });

        grid.appendChild(card);
      });

      block.appendChild(grid);
      container.appendChild(block);
    });
  }

  // 12. Renderizador da Aba de Popups
  function renderPopupsTab() {
    const data = getData();
    const container = document.getElementById('zs-popups-container');
    if (!container) return;

    container.innerHTML = '';

    const styleFilter = state.popupFilter.style;
    const searchFilter = state.popupFilter.search.trim().toLowerCase();

    const filteredPopups = data.popups.filter(popup => {
      if (searchFilter) {
        const matchesName = (popup.label || '').toLowerCase().includes(searchFilter);
        const matchesId = (popup.id || '').toLowerCase().includes(searchFilter);
        const matchesCat = (popup.category || '').toLowerCase().includes(searchFilter);
        if (!matchesName && !matchesId && !matchesCat) return false;
      }
      return true;
    });

    if (filteredPopups.length === 0) {
      container.innerHTML = `
        <div class="zs-item-block" style="text-align:center;padding:48px 24px;">
          <p style="color:var(--text-muted);font-size:14px;">Nenhum popup encontrado para o filtro atual.</p>
        </div>
      `;
      return;
    }

    filteredPopups.forEach(popup => {
      const block = document.createElement('div');
      block.className = 'zs-item-block';
      block.id = `popup-block-${popup.id}`;

      const selectedVariant = (state.selections.popups && state.selections.popups[popup.id]) || 'v1';

      // Header do Popup
      const header = document.createElement('div');
      header.className = 'zs-item-header';
      header.innerHTML = `
        <div class="zs-item-title-group">
          <span class="zs-item-name">${popup.label || popup.id}</span>
          <span class="zs-item-id">overlays/${popup.id}.luau</span>
          <span class="zs-pill-chip">Categoria: ${popup.category || 'Geral'}</span>
          ${popup.linkedWidget ? `<span class="zs-pill-chip" style="color:var(--primary)">Widget: ${popup.linkedWidget}</span>` : ''}
        </div>
        <div class="zs-item-meta">
          <span class="zs-text-muted" style="font-size:11px;">Selecionado: <strong style="color:var(--primary)">${selectedVariant.toUpperCase()}</strong></span>
        </div>
      `;
      block.appendChild(header);

      // Grade das 5 Variações
      const grid = document.createElement('div');
      grid.className = 'zs-variations-grid';

      const variations = popup.variations || [];
      variations.forEach(variation => {
        const vKey = normalizeVariant(variation.variant);

        if (styleFilter !== 'all' && vKey !== normalizeVariant(styleFilter)) {
          return;
        }

        const isSelected = normalizeVariant(selectedVariant) === vKey;

        const card = document.createElement('div');
        card.className = `zs-card ${isSelected ? 'is-selected' : ''}`;

        card.innerHTML = `
          <div class="zs-card-top">
            <span class="zs-badge zs-badge-${vKey}">${vKey.toUpperCase()}</span>
            <span class="zs-card-style-title">${variation.style || 'Popup Style'}</span>
          </div>
          <div class="zs-card-preview" style="min-height:120px;">
            ${variation.html}
          </div>
          <div class="zs-card-desc">
            <strong>${variation.name || ''}</strong><br>
            ${variation.description || 'Variação visual do popup.'}
          </div>
          <div class="zs-card-footer">
            <button class="zs-btn zs-btn-sm zs-btn-ghost zs-btn-expand" title="Ver em tamanho real">
              ${ICONS.expand} Expandir
            </button>
            <button class="zs-btn zs-btn-sm ${isSelected ? 'zs-btn-primary' : 'zs-btn-secondary'} zs-btn-select">
              ${isSelected ? ICONS.check + ' Selecionado' : ICONS.starOutline + ' Selecionar'}
            </button>
          </div>
        `;

        // Botão Expandir Modal
        const expandBtn = card.querySelector('.zs-btn-expand');
        expandBtn.addEventListener('click', (e) => {
          e.stopPropagation();
          openPreviewModal(`${popup.label} — ${variation.name || variation.style}`, variation.html);
        });

        // Botão Selecionar
        const selectBtn = card.querySelector('.zs-btn-select');
        selectBtn.addEventListener('click', (e) => {
          e.stopPropagation();
          state.selections.popups = state.selections.popups || {};
          state.selections.popups[popup.id] = vKey;
          saveSelections();

          block.querySelectorAll('.zs-card').forEach(c => c.classList.remove('is-selected'));
          block.querySelectorAll('.zs-btn-select').forEach(b => {
            b.className = 'zs-btn zs-btn-sm zs-btn-secondary zs-btn-select';
            b.innerHTML = ICONS.starOutline + ' Selecionar';
          });

          card.classList.add('is-selected');
          selectBtn.className = 'zs-btn zs-btn-sm zs-btn-primary zs-btn-select';
          selectBtn.innerHTML = ICONS.check + ' Selecionado';

          showToast(`Popup "${popup.label}" definido para ${vKey.toUpperCase()}!`);
        });

        grid.appendChild(card);
      });

      block.appendChild(grid);
      container.appendChild(block);
    });
  }

  // 13. Renderizador da Aba de Launcher
  function renderLauncherTab() {
    const data = getData();
    const container = document.getElementById('zs-launchers-container');
    if (!container) return;

    container.innerHTML = '';

    const filter = state.launcherFilter;
    const selectedVariant = state.selections.launcher || 'v1';

    const itemsToRender = data.launchers.filter(launcher => {
      if (filter === 'all') return true;
      return normalizeVariant(launcher.variant) === normalizeVariant(filter);
    });

    itemsToRender.forEach(launcher => {
      const vKey = normalizeVariant(launcher.variant);
      const isSelected = normalizeVariant(selectedVariant) === vKey;

      const stageBlock = document.createElement('div');
      stageBlock.className = 'zs-item-block';
      stageBlock.style.marginBottom = '32px';

      stageBlock.innerHTML = `
        <div class="zs-item-header">
          <div class="zs-item-title-group">
            <span class="zs-badge zs-badge-${vKey}">${vKey.toUpperCase()}</span>
            <span class="zs-item-name">${launcher.name || launcher.style}</span>
            <span class="zs-pill-chip">${launcher.style || ''}</span>
          </div>
          <button class="zs-btn zs-btn-sm ${isSelected ? 'zs-btn-primary' : 'zs-btn-secondary'} zs-btn-launcher-select">
            ${isSelected ? ICONS.check + ' Launcher Padrão' : ICONS.starOutline + ' Escolher este Launcher'}
          </button>
        </div>
        <p class="zs-card-desc" style="margin-bottom:16px;">${launcher.description || ''}</p>
        <div class="zs-desktop-stage">
          ${launcher.html}
        </div>
      `;

      const btn = stageBlock.querySelector('.zs-btn-launcher-select');
      btn.addEventListener('click', () => {
        state.selections.launcher = vKey;
        saveSelections();
        renderLauncherTab();
        showToast(`Launcher padrão alterado para ${vKey.toUpperCase()} (${launcher.name})!`);
      });

      container.appendChild(stageBlock);
    });
  }

  // 14. Renderizador da Aba de Dock
  function renderDockTab() {
    const data = getData();
    const container = document.getElementById('zs-docks-container');
    if (!container) return;

    container.innerHTML = '';

    const filter = state.dockFilter;
    const selectedVariant = state.selections.dock || 'v1';

    const itemsToRender = data.docks.filter(dock => {
      if (filter === 'all') return true;
      return normalizeVariant(dock.variant) === normalizeVariant(filter);
    });

    itemsToRender.forEach(dock => {
      const vKey = normalizeVariant(dock.variant);
      const isSelected = normalizeVariant(selectedVariant) === vKey;

      const stageBlock = document.createElement('div');
      stageBlock.className = 'zs-item-block';
      stageBlock.style.marginBottom = '32px';

      stageBlock.innerHTML = `
        <div class="zs-item-header">
          <div class="zs-item-title-group">
            <span class="zs-badge zs-badge-${vKey}">${vKey.toUpperCase()}</span>
            <span class="zs-item-name">${dock.name || dock.style}</span>
            <span class="zs-pill-chip">${dock.style || ''}</span>
          </div>
          <button class="zs-btn zs-btn-sm ${isSelected ? 'zs-btn-primary' : 'zs-btn-secondary'} zs-btn-dock-select">
            ${isSelected ? ICONS.check + ' Dock Padrão' : ICONS.starOutline + ' Escolher este Dock'}
          </button>
        </div>
        <p class="zs-card-desc" style="margin-bottom:16px;">${dock.description || ''}</p>
        <div class="zs-desktop-stage zs-desktop-stage-dock">
          ${dock.html}
        </div>
      `;

      const btn = stageBlock.querySelector('.zs-btn-dock-select');
      btn.addEventListener('click', () => {
        state.selections.dock = vKey;
        saveSelections();
        renderDockTab();
        showToast(`Dock padrão alterado para ${vKey.toUpperCase()} (${dock.name})!`);
      });

      container.appendChild(stageBlock);
    });
  }

  // 15. Modal de Zoom / Preview Expandido
  function openPreviewModal(title, html) {
    const modal = document.getElementById('zs-preview-modal');
    const modalTitle = document.getElementById('zs-preview-modal-title');
    const modalBody = document.getElementById('zs-preview-modal-body');

    if (!modal || !modalBody) return;

    if (modalTitle) modalTitle.textContent = title;
    modalBody.innerHTML = html;
    modal.classList.add('is-open');
    modal.setAttribute('aria-hidden', 'false');
  }

  function closePreviewModal() {
    const modal = document.getElementById('zs-preview-modal');
    if (!modal) return;
    modal.classList.remove('is-open');
    modal.setAttribute('aria-hidden', 'true');
  }

  // 16. Modal de Exportação JSON
  function openExportModal() {
    const modal = document.getElementById('zs-export-modal');
    const codeBlock = document.getElementById('zs-export-json-code');
    if (!modal || !codeBlock) return;

    const exportPayload = {
      $schema: 'zenith-showcase-v1',
      generated_at: new Date().toISOString(),
      theme: state.theme,
      backdrop: state.backdrop,
      bar: {
        preset: 'quickshell',
        widgets: state.selections.widgets || {},
      },
      popups: state.selections.popups || {},
      launcher: state.selections.launcher || 'v1',
      dock: state.selections.dock || 'v1',
    };

    codeBlock.textContent = JSON.stringify(exportPayload, null, 2);
    modal.classList.add('is-open');
    modal.setAttribute('aria-hidden', 'false');
  }

  function closeExportModal() {
    const modal = document.getElementById('zs-export-modal');
    if (!modal) return;
    modal.classList.remove('is-open');
    modal.setAttribute('aria-hidden', 'true');
  }

  // 17. Delegação Interativa de Controles dentro dos Previews
  function setupInteractiveDelegation() {
    document.addEventListener('click', (e) => {
      // Toggles [data-toggle]
      const toggle = e.target.closest('[data-toggle]');
      if (toggle) {
        toggle.classList.toggle('is-active');
        showToast('Toggle alternado!');
        return;
      }

      // Tabs dentro de preview [data-tab]
      const previewTab = e.target.closest('[data-tab]');
      if (previewTab && !previewTab.classList.contains('zs-tab-btn')) {
        const parent = previewTab.parentElement;
        if (parent) {
          parent.querySelectorAll('[data-tab]').forEach(t => t.classList.remove('is-active'));
          previewTab.classList.add('is-active');
        }
      }
    });

    // Sliders de volume/brilho dentro dos previews
    document.addEventListener('input', (e) => {
      if (e.target.type === 'range') {
        const val = e.target.value;
        const display = e.target.parentElement.querySelector('[data-range-val]');
        if (display) {
          display.textContent = `${val}%`;
        }
      }

      // Busca interativa no launcher [data-launcher-search]
      if (e.target.matches('[data-launcher-search]')) {
        const term = e.target.value.toLowerCase();
        const stage = e.target.closest('.zs-popup-stage');
        if (stage) {
          const cards = stage.querySelectorAll('.zs-card');
          cards.forEach(c => {
            const text = c.textContent.toLowerCase();
            c.style.display = text.includes(term) ? '' : 'none';
          });
        }
      }
    });
  }

  // 18. Configuração de Event Listeners Globais da Shell
  function setupEventListeners() {
    // Seletor de Tema
    const themeSelect = document.getElementById('zs-theme-select');
    if (themeSelect) {
      themeSelect.addEventListener('change', (e) => {
        applyTheme(e.target.value);
        showToast(`Tema alterado para "${e.target.options[e.target.selectedIndex].text}"`);
      });
    }

    // Seletor de Backdrop
    const backdropSelect = document.getElementById('zs-backdrop-select');
    if (backdropSelect) {
      backdropSelect.addEventListener('change', (e) => {
        applyBackdrop(e.target.value);
        showToast(`Plano de fundo alterado para "${e.target.options[e.target.selectedIndex].text}"`);
      });
    }

    // Troca de Abas Principais
    const tabsContainer = document.getElementById('zs-nav-tabs');
    if (tabsContainer) {
      tabsContainer.addEventListener('click', (e) => {
        const btn = e.target.closest('.zs-tab-btn');
        if (!btn) return;

        const target = btn.getAttribute('data-tab-target');
        if (!target) return;

        // Atualiza botões
        tabsContainer.querySelectorAll('.zs-tab-btn').forEach(b => {
          b.classList.remove('is-active');
          b.setAttribute('aria-selected', 'false');
        });
        btn.classList.add('is-active');
        btn.setAttribute('aria-selected', 'true');

        // Atualiza painéis
        document.querySelectorAll('.zs-tab-panel').forEach(p => p.classList.remove('is-active'));
        const activePanel = document.getElementById(`panel-${target}`);
        if (activePanel) activePanel.classList.add('is-active');

        state.activeTab = target;
        localStorage.setItem(STORAGE_KEYS.TAB, target);

        // Renderiza conteúdo da aba se necessário
        if (target === 'widgets') renderWidgetsTab();
        else if (target === 'popups') renderPopupsTab();
        else if (target === 'launchers') renderLauncherTab();
        else if (target === 'docks') renderDockTab();
      });
    }

    // Filtros de Seção de Widgets
    const secFilterGroup = document.getElementById('zs-widget-section-filter');
    if (secFilterGroup) {
      secFilterGroup.addEventListener('click', (e) => {
        const chip = e.target.closest('.zs-filter-chip');
        if (!chip) return;

        secFilterGroup.querySelectorAll('.zs-filter-chip').forEach(c => c.classList.remove('is-active'));
        chip.classList.add('is-active');

        state.widgetFilter.section = chip.getAttribute('data-section') || 'all';
        renderWidgetsTab();
      });
    }

    // Filtros de Estilo de Widgets
    const styleFilterGroup = document.getElementById('zs-widget-style-filter');
    if (styleFilterGroup) {
      styleFilterGroup.addEventListener('click', (e) => {
        const chip = e.target.closest('.zs-filter-chip');
        if (!chip) return;

        styleFilterGroup.querySelectorAll('.zs-filter-chip').forEach(c => c.classList.remove('is-active'));
        chip.classList.add('is-active');

        state.widgetFilter.style = chip.getAttribute('data-style') || 'all';
        renderWidgetsTab();
      });
    }

    // Busca de Widgets
    const widgetSearch = document.getElementById('zs-widget-search');
    const widgetSearchClear = document.getElementById('zs-widget-search-clear');
    if (widgetSearch) {
      widgetSearch.addEventListener('input', (e) => {
        const val = e.target.value;
        state.widgetFilter.search = val;
        if (widgetSearchClear) widgetSearchClear.style.display = val ? 'block' : 'none';
        renderWidgetsTab();
      });
    }
    if (widgetSearchClear) {
      widgetSearchClear.addEventListener('click', () => {
        if (widgetSearch) {
          widgetSearch.value = '';
          state.widgetFilter.search = '';
          widgetSearchClear.style.display = 'none';
          renderWidgetsTab();
        }
      });
    }

    // Filtros de Estilo de Popups
    const popupStyleGroup = document.getElementById('zs-popup-style-filter');
    if (popupStyleGroup) {
      popupStyleGroup.addEventListener('click', (e) => {
        const chip = e.target.closest('.zs-filter-chip');
        if (!chip) return;

        popupStyleGroup.querySelectorAll('.zs-filter-chip').forEach(c => c.classList.remove('is-active'));
        chip.classList.add('is-active');

        state.popupFilter.style = chip.getAttribute('data-style') || 'all';
        renderPopupsTab();
      });
    }

    // Busca de Popups
    const popupSearch = document.getElementById('zs-popup-search');
    const popupSearchClear = document.getElementById('zs-popup-search-clear');
    if (popupSearch) {
      popupSearch.addEventListener('input', (e) => {
        const val = e.target.value;
        state.popupFilter.search = val;
        if (popupSearchClear) popupSearchClear.style.display = val ? 'block' : 'none';
        renderPopupsTab();
      });
    }
    if (popupSearchClear) {
      popupSearchClear.addEventListener('click', () => {
        if (popupSearch) {
          popupSearch.value = '';
          state.popupFilter.search = '';
          popupSearchClear.style.display = 'none';
          renderPopupsTab();
        }
      });
    }

    // Seletores de Variação de Launcher
    const launcherSelector = document.getElementById('zs-launcher-selector');
    if (launcherSelector) {
      launcherSelector.addEventListener('click', (e) => {
        const btn = e.target.closest('.zs-stage-btn');
        if (!btn) return;
        launcherSelector.querySelectorAll('.zs-stage-btn').forEach(b => b.classList.remove('is-active'));
        btn.classList.add('is-active');
        state.launcherFilter = btn.getAttribute('data-variant') || 'all';
        renderLauncherTab();
      });
    }

    // Seletores de Variação de Dock
    const dockSelector = document.getElementById('zs-dock-selector');
    if (dockSelector) {
      dockSelector.addEventListener('click', (e) => {
        const btn = e.target.closest('.zs-stage-btn');
        if (!btn) return;
        dockSelector.querySelectorAll('.zs-stage-btn').forEach(b => b.classList.remove('is-active'));
        btn.classList.add('is-active');
        state.dockFilter = btn.getAttribute('data-variant') || 'all';
        renderDockTab();
      });
    }

    // Reset da Barra Ao Vivo para V1
    const resetBarBtn = document.getElementById('zs-btn-reset-bar');
    if (resetBarBtn) {
      resetBarBtn.addEventListener('click', () => {
        state.selections.widgets = {};
        saveSelections();
        renderLiveBar();
        renderWidgetsTab();
        showToast('Barra redefinida para todas as variações V1.');
      });
    }

    // Modais: Exportar
    const exportBtn = document.getElementById('zs-btn-export');
    if (exportBtn) exportBtn.addEventListener('click', openExportModal);

    const exportCloseBtn = document.getElementById('zs-export-modal-close');
    const exportBackdrop = document.getElementById('zs-export-modal-backdrop');
    if (exportCloseBtn) exportCloseBtn.addEventListener('click', closeExportModal);
    if (exportBackdrop) exportBackdrop.addEventListener('click', closeExportModal);

    // Botão Copiar JSON
    const copyJsonBtn = document.getElementById('zs-btn-copy-json');
    if (copyJsonBtn) {
      copyJsonBtn.addEventListener('click', () => {
        const codeBlock = document.getElementById('zs-export-json-code');
        if (!codeBlock) return;
        const text = codeBlock.textContent;

        if (navigator.clipboard && navigator.clipboard.writeText) {
          navigator.clipboard.writeText(text).then(() => {
            showToast('JSON copiado para a área de transferência!');
          }).catch(() => {
            fallbackCopy(text);
          });
        } else {
          fallbackCopy(text);
        }
      });
    }

    function fallbackCopy(text) {
      const textarea = document.createElement('textarea');
      textarea.value = text;
      textarea.style.position = 'fixed';
      textarea.style.opacity = '0';
      document.body.appendChild(textarea);
      textarea.select();
      try {
        document.execCommand('copy');
        showToast('JSON copiado com sucesso!');
      } catch (err) {
        showToast('Não foi possível copiar automaticamente.');
      }
      document.body.removeChild(textarea);
    }

    // Botão Baixar JSON
    const downloadJsonBtn = document.getElementById('zs-btn-download-json');
    if (downloadJsonBtn) {
      downloadJsonBtn.addEventListener('click', () => {
        const codeBlock = document.getElementById('zs-export-json-code');
        if (!codeBlock) return;
        const blob = new Blob([codeBlock.textContent], { type: 'application/json' });
        const url = URL.createObjectURL(blob);
        const a = document.createElement('a');
        a.href = url;
        a.download = `zenith-showcase-config-${state.theme}.json`;
        document.body.appendChild(a);
        a.click();
        document.body.removeChild(a);
        URL.revokeObjectURL(url);
        showToast('Download do arquivo JSON iniciado!');
      });
    }

    // Botão Limpar Seleções
    const clearBtn = document.getElementById('zs-btn-clear-selections');
    if (clearBtn) {
      clearBtn.addEventListener('click', () => {
        state.selections = {
          widgets: {},
          popups: {},
          launcher: 'v1',
          dock: 'v1',
        };
        saveSelections();
        renderLiveBar();
        renderWidgetsTab();
        renderPopupsTab();
        renderLauncherTab();
        renderDockTab();
        closeExportModal();
        showToast('Todas as preferências foram redefinidas.');
      });
    }

    // Modais: Preview
    const previewClose = document.getElementById('zs-preview-modal-close');
    const previewDismiss = document.getElementById('zs-preview-modal-dismiss');
    const previewBackdrop = document.getElementById('zs-preview-modal-backdrop');
    if (previewClose) previewClose.addEventListener('click', closePreviewModal);
    if (previewDismiss) previewDismiss.addEventListener('click', closePreviewModal);
    if (previewBackdrop) previewBackdrop.addEventListener('click', closePreviewModal);

    // Tecla Escape para fechar modais
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape') {
        closePreviewModal();
        closeExportModal();
      }
    });
  }

  // 19. Inicialização Global do App
  function init() {
    applyTheme(state.theme);
    applyBackdrop(state.backdrop);

    // Ativar aba salva
    const savedTab = state.activeTab || 'widgets';
    const tabBtn = document.querySelector(`.zs-tab-btn[data-tab-target="${savedTab}"]`);
    if (tabBtn) {
      document.querySelectorAll('.zs-tab-btn').forEach(b => b.classList.remove('is-active'));
      tabBtn.classList.add('is-active');
      document.querySelectorAll('.zs-tab-panel').forEach(p => p.classList.remove('is-active'));
      const panel = document.getElementById(`panel-${savedTab}`);
      if (panel) panel.classList.add('is-active');
    }

    updateCounters();
    renderLiveBar();
    renderWidgetsTab();
    renderPopupsTab();
    renderLauncherTab();
    renderDockTab();

    setupEventListeners();
    setupInteractiveDelegation();

    // Expõe método de recarregamento para dados carregados de forma assíncrona
    window.ZenithShowcase.refresh = function () {
      updateCounters();
      renderLiveBar();
      renderWidgetsTab();
      renderPopupsTab();
      renderLauncherTab();
      renderDockTab();
    };
  }

  // Executar no carregamento do DOM
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();
