// Zenith-Shell — Design Showcase: Widgets da Barra (Parte 2: 14 Widgets Restantes)
// 14 widgets x 5 variações visuais = 70 designs de widgets de barra

(function () {
  'use strict';

  var root = typeof window !== 'undefined' ? window : (typeof global !== 'undefined' ? global : this);
  root.ZenithShowcase = root.ZenithShowcase || { widgets: [], popups: [], launchers: [], docks: [] };
  if (typeof window !== 'undefined') {
    window.ZenithShowcase = root.ZenithShowcase;
  }

  var CSS_STYLES = [
    '/* Zenith Showcase — Widgets Part 2 Styles */',
    '.zw2-widget {',
    '  display: inline-flex;',
    '  align-items: center;',
    '  gap: 6px;',
    '  height: 28px;',
    '  padding: 0 10px;',
    '  font-family: var(--font-ui);',
    '  font-size: 12px;',
    '  font-weight: 500;',
    '  color: var(--text);',
    '  line-height: 1;',
    '  user-select: none;',
    '  cursor: pointer;',
    '  transition: all 0.15s ease;',
    '  box-sizing: border-box;',
    '  white-space: nowrap;',
    '}',
    '',
    '.zw2-icon {',
    '  width: 14px;',
    '  height: 14px;',
    '  flex-shrink: 0;',
    '  display: inline-block;',
    '  vertical-align: middle;',
    '}',
    '',
    '/* Variant 1: Glass Aurora */',
    '.zw2-v1-glass {',
    '  background: var(--glass-bg);',
    '  backdrop-filter: blur(12px);',
    '  -webkit-backdrop-filter: blur(12px);',
    '  border: 1px solid var(--glass-border);',
    '  box-shadow: inset 0 1px 0 var(--specular), 0 2px 6px rgba(0, 0, 0, 0.1);',
    '  border-radius: 14px;',
    '}',
    '.zw2-v1-glass:hover {',
    '  background: var(--surface-variant);',
    '  border-color: var(--outline);',
    '}',
    '.zw2-v1-badge {',
    '  display: inline-flex;',
    '  align-items: center;',
    '  justify-content: center;',
    '  padding: 2px 6px;',
    '  border-radius: 8px;',
    '  background: var(--aurora-soft);',
    '  color: var(--primary);',
    '  font-family: var(--font-mono);',
    '  font-size: 11px;',
    '  font-weight: 600;',
    '}',
    '.zw2-v1-meter {',
    '  width: 32px;',
    '  height: 4px;',
    '  background: var(--surface-high);',
    '  border-radius: 2px;',
    '  overflow: hidden;',
    '  position: relative;',
    '  display: inline-block;',
    '}',
    '.zw2-v1-meter-fill {',
    '  display: block;',
    '  height: 100%;',
    '  background: var(--aurora);',
    '  border-radius: 2px;',
    '}',
    '',
    '/* Variant 2: Minimal Flat */',
    '.zw2-v2-flat {',
    '  background: transparent;',
    '  border: none;',
    '  border-radius: 6px;',
    '  padding: 0 6px;',
    '  color: var(--text);',
    '}',
    '.zw2-v2-flat:hover {',
    '  background: var(--surface-low);',
    '}',
    '.zw2-v2-flat .zw2-icon {',
    '  color: var(--text-muted);',
    '}',
    '.zw2-v2-sep {',
    '  width: 1px;',
    '  height: 12px;',
    '  background: var(--outline);',
    '  opacity: 0.4;',
    '  margin: 0 2px;',
    '}',
    '.zw2-v2-sub {',
    '  color: var(--text-muted);',
    '  font-family: var(--font-mono);',
    '  font-size: 11px;',
    '}',
    '',
    '/* Variant 3: Bento Pill */',
    '.zw2-v3-pill {',
    '  background: var(--surface-variant);',
    '  border: 1px solid var(--border);',
    '  border-radius: 999px;',
    '  padding: 0 4px 0 8px;',
    '  gap: 6px;',
    '}',
    '.zw2-v3-pill:hover {',
    '  background: var(--surface-high);',
    '  border-color: var(--outline);',
    '}',
    '.zw2-v3-chip {',
    '  display: inline-flex;',
    '  align-items: center;',
    '  justify-content: center;',
    '  gap: 4px;',
    '  padding: 2px 7px;',
    '  border-radius: 999px;',
    '  background: var(--primary-container);',
    '  color: var(--primary);',
    '  font-family: var(--font-mono);',
    '  font-size: 10px;',
    '  font-weight: 600;',
    '  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.06);',
    '}',
    '.zw2-v3-chip-neutral {',
    '  background: var(--surface);',
    '  color: var(--text);',
    '  border: 1px solid var(--border);',
    '}',
    '',
    '/* Variant 4: Compact Mono */',
    '.zw2-v4-mono {',
    '  background: var(--surface-low);',
    '  border: 1px solid var(--outline);',
    '  border-radius: 4px;',
    '  padding: 0 6px;',
    '  font-family: var(--font-mono);',
    '  font-size: 11px;',
    '  letter-spacing: -0.2px;',
    '  gap: 5px;',
    '}',
    '.zw2-v4-mono:hover {',
    '  border-color: var(--primary);',
    '  background: var(--surface);',
    '}',
    '.zw2-v4-led {',
    '  width: 6px;',
    '  height: 6px;',
    '  border-radius: 1px;',
    '  background: var(--success);',
    '  box-shadow: 0 0 4px var(--success);',
    '  display: inline-block;',
    '  flex-shrink: 0;',
    '}',
    '.zw2-v4-led-warn {',
    '  background: var(--warning);',
    '  box-shadow: 0 0 4px var(--warning);',
    '}',
    '.zw2-v4-led-err {',
    '  background: var(--error);',
    '  box-shadow: 0 0 4px var(--error);',
    '}',
    '.zw2-v4-bar {',
    '  width: 24px;',
    '  height: 6px;',
    '  background: var(--surface-high);',
    '  border-radius: 1px;',
    '  overflow: hidden;',
    '  display: inline-block;',
    '}',
    '.zw2-v4-bar-fill {',
    '  display: block;',
    '  height: 100%;',
    '  background: var(--text-muted);',
    '}',
    '',
    '/* Variant 5: Expressive Accent */',
    '.zw2-v5-accent {',
    '  background: var(--primary-container);',
    '  border: 1px solid var(--primary-companion);',
    '  border-radius: 10px;',
    '  padding: 0 8px 0 4px;',
    '  color: var(--text);',
    '  gap: 6px;',
    '}',
    '.zw2-v5-accent:hover {',
    '  box-shadow: 0 2px 8px var(--aurora-soft);',
    '}',
    '.zw2-v5-badge {',
    '  display: inline-flex;',
    '  align-items: center;',
    '  justify-content: center;',
    '  width: 22px;',
    '  height: 22px;',
    '  border-radius: 7px;',
    '  background: var(--aurora);',
    '  color: var(--on-primary);',
    '  box-shadow: 0 1px 4px rgba(0, 0, 0, 0.15);',
    '  flex-shrink: 0;',
    '}',
    '.zw2-v5-val {',
    '  font-family: var(--font-mono);',
    '  font-weight: 700;',
    '  color: var(--primary);',
    '  font-size: 11px;',
    '}',
    '',
    '/* Common utility & animation classes */',
    '.zw2-mono {',
    '  font-family: var(--font-mono);',
    '}',
    '.zw2-rec-dot {',
    '  width: 8px;',
    '  height: 8px;',
    '  border-radius: 50%;',
    '  background: var(--error);',
    '  display: inline-block;',
    '  box-shadow: 0 0 6px var(--error);',
    '}',
    '.zw2-rec-dot-mini {',
    '  width: 6px;',
    '  height: 6px;',
    '  border-radius: 50%;',
    '  background: currentColor;',
    '  display: inline-block;',
    '}',
    '@keyframes zw2-pulse-dot {',
    '  0%, 100% { opacity: 1; transform: scale(1); }',
    '  50% { opacity: 0.35; transform: scale(0.85); }',
    '}',
    '.zw2-pulse {',
    '  animation: zw2-pulse-dot 1.4s ease-in-out infinite;',
    '}'
  ].join('\n');

  if (typeof document !== 'undefined') {
    if (!document.getElementById('zs-widgets-p2-styles')) {
      var styleEl = document.createElement('style');
      styleEl.id = 'zs-widgets-p2-styles';
      styleEl.textContent = CSS_STYLES;
      (document.head || document.documentElement).appendChild(styleEl);
    }
  }

  var ICONS = {
    clipboard: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/><rect x="8" y="2" width="8" height="4" rx="1" ry="1"/></svg>',
    cpu: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="4" width="16" height="16" rx="2"/><rect x="9" y="9" width="6" height="6"/><path d="M9 1v3M15 1v3M9 20v3M15 20v3M20 9h3M20 14h3M1 9h3M1 14h3"/></svg>',
    ram: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 9h20M2 15h20M6 9v6M10 9v6M14 9v6M18 9v6"/><rect x="2" y="5" width="20" height="14" rx="2"/></svg>',
    disk: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><ellipse cx="12" cy="5" rx="9" ry="3"/><path d="M21 12c0 1.66-4 3-9 3s-9-1.34-9-3"/><path d="M3 5v14c0 1.66 4 3 9 3s9-1.34 9-3V5"/></svg>',
    wifi: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.55a11 11 0 0 1 14.08 0"/><path d="M1.42 9a16 16 0 0 1 21.16 0"/><path d="M8.53 16.11a6 6 0 0 1 6.95 0"/><line x1="12" y1="20" x2="12.01" y2="20"/></svg>',
    download: '<svg class="zw2-icon" width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 17V3M6 11l6 6 6-6M19 21H5"/></svg>',
    volume: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="11 5 6 9 2 9 2 15 6 15 11 19 11 5"/><path d="M15.54 8.46a5 5 0 0 1 0 7.07"/><path d="M19.07 4.93a10 10 0 0 1 0 14.14"/></svg>',
    battery: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="7" width="16" height="10" rx="2" ry="2"/><line x1="22" y1="11" x2="22" y2="13"/><line x1="6" y1="11" x2="6" y2="13"/><line x1="10" y1="11" x2="10" y2="13"/><line x1="14" y1="11" x2="14" y2="13"/></svg>',
    batteryCharging: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="7" width="16" height="10" rx="2" ry="2"/><line x1="22" y1="11" x2="22" y2="13"/><path d="m11 9-3 3h4l-3 3"/></svg>',
    brightness: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/></svg>',
    bluetooth: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="6.5 6.5 17.5 17.5 12 23 12 1 17.5 6.5 6.5 17.5"/></svg>',
    keyboard: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="4" width="20" height="16" rx="2"/><line x1="6" y1="8" x2="6.01" y2="8"/><line x1="10" y1="8" x2="10.01" y2="8"/><line x1="14" y1="8" x2="14.01" y2="8"/><line x1="18" y1="8" x2="18.01" y2="8"/><line x1="6" y1="12" x2="6.01" y2="12"/><line x1="18" y1="12" x2="18.01" y2="12"/><line x1="7" y1="16" x2="17" y2="16"/></svg>',
    alert: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3Z"/><line x1="12" y1="9" x2="12" y2="13"/><line x1="12" y1="17" x2="12.01" y2="17"/></svg>',
    record: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><circle cx="12" cy="12" r="3" fill="currentColor"/></svg>',
    coffee: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M17 8h1a4 4 0 0 1 0 8h-1"/><path d="M3 8h14v9a4 4 0 0 1-4 4H7a4 4 0 0 1-4-4Z"/><line x1="6" y1="2" x2="6" y2="4"/><line x1="10" y1="2" x2="10" y2="4"/><line x1="14" y1="2" x2="14" y2="4"/></svg>',
    sliders: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="4" y1="21" x2="4" y2="14"/><line x1="4" y1="10" x2="4" y2="3"/><line x1="12" y1="21" x2="12" y2="12"/><line x1="12" y1="8" x2="12" y2="3"/><line x1="20" y1="21" x2="20" y2="16"/><line x1="20" y1="12" x2="20" y2="3"/><line x1="1" y1="14" x2="7" y2="14"/><line x1="9" y1="8" x2="15" y2="8"/><line x1="17" y1="16" x2="23" y2="16"/></svg>',
    power: '<svg class="zw2-icon" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M18.36 6.64a9 9 0 1 1-12.73 0"/><line x1="12" y1="2" x2="12" y2="12"/></svg>'
  };

  var widgets = [
    // 1. Clipboard
    {
      id: 'clipboard',
      label: 'Clipboard',
      section: 'right',
      slot: 1,
      popup: 'Clipboard',
      variations: [
        {
          id: 'clipboard-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Fosco com Badge Aurora',
          description: 'Vidro translúcido com specular no topo, ícone de prancheta e badge aurora exibindo 12 itens salvos.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Área de Transferência: 12 itens salvos">' + ICONS.clipboard + '<span>Clip</span><span class="zw2-v1-badge">12</span></div>'
        },
        {
          id: 'clipboard-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Plano com Hairline',
          description: 'Aparência minimalista sem fundo, ícone neutro atenuado, micro-separador e contagem mono.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Área de Transferência: 12 itens">' + ICONS.clipboard + '<span class="zw2-v2-sep"></span><span class="zw2-v2-sub">12</span></div>'
        },
        {
          id: 'clipboard-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento com Sub-Chip',
          description: 'Cápsula tátil arredondada com sub-chip contrastante em relevo para contagem rápida.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Histórico da Área de Transferência">' + ICONS.clipboard + '<span class="zw2-v3-chip">12 itens</span></div>'
        },
        {
          id: 'clipboard-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Mono Técnico Industrial',
          description: 'Estrutura técnica com cantos retos de 4px, moldura de alta densidade e formato CLIP:[12].',
          html: '<div class="zw2-widget zw2-v4-mono" title="Histórico Cliphist: 12 entradas"><span class="zw2-v4-led"></span><span>CLIP:[12]</span></div>'
        },
        {
          id: 'clipboard-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Container Tonal Vibrante',
          description: 'Container preenchido em tom primário suave, ícone em badge aurora e contagem destacada.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Área de Transferência"><span class="zw2-v5-badge">' + ICONS.clipboard + '</span><span>12</span><span class="zw2-v5-val">itens</span></div>'
        }
      ]
    },

    // 2. Telemetria
    {
      id: 'telemetry',
      label: 'Telemetria',
      section: 'right',
      slot: 1,
      popup: 'SystemMonitor',
      variations: [
        {
          id: 'telemetry-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro com Barras Duplas Aurora',
          description: 'Vidro fosco com barras duplas de gradiente aurora para uso de CPU (24%) e memória RAM (6.4G).',
          html: '<div class="zw2-widget zw2-v1-glass" title="CPU: 24% | RAM: 6.4 GB">' + ICONS.cpu + '<span>24%</span><span class="zw2-v1-meter"><span class="zw2-v1-meter-fill" style="width:24%"></span></span><span class="zw2-v2-sep"></span>' + ICONS.ram + '<span>6.4G</span><span class="zw2-v1-meter"><span class="zw2-v1-meter-fill" style="width:40%"></span></span></div>'
        },
        {
          id: 'telemetry-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Telemetria Inline Discreta',
          description: 'Tipografia limpa e compacta com pontos separadores e indicadores percentuais discretos.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Uso de Recursos">' + ICONS.cpu + '<span class="zw2-mono">24%</span><span class="zw2-v2-sep"></span>' + ICONS.ram + '<span class="zw2-mono">6.4G</span></div>'
        },
        {
          id: 'telemetry-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Dupla Bento',
          description: 'Cápsula bento com dois chips elevados segmentados para processador e memória.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Telemetria">' + ICONS.cpu + '<span class="zw2-v3-chip">24%</span><span class="zw2-v3-chip zw2-v3-chip-neutral">6.4G</span></div>'
        },
        {
          id: 'telemetry-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Micro-Métricas Monospace',
          description: 'Métricas industriais monospace em cantos retos de 4px com sparklines micro-barras.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Telemetria do Sistema"><span>C:24%</span><span class="zw2-v4-bar"><span class="zw2-v4-bar-fill" style="width:24%"></span></span><span>R:6.4G</span><span class="zw2-v4-bar"><span class="zw2-v4-bar-fill" style="width:40%"></span></span></div>'
        },
        {
          id: 'telemetry-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Monitor Expressivo com Badge',
          description: 'Badge gradiente aurora marcante com visualização de carga dinâmica e alto contraste.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Monitor de Hardware"><span class="zw2-v5-badge">' + ICONS.cpu + '</span><span class="zw2-v5-val">24%</span><span class="zw2-v2-sep"></span><span>6.4G</span></div>'
        }
      ]
    },

    // 3. Disco
    {
      id: 'disk',
      label: 'Disco',
      section: 'right',
      slot: 1,
      popup: null,
      variations: [
        {
          id: 'disk-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Translúcido com Barra Aurora',
          description: 'Ícone de drive em vidro fosco com indicador de preenchimento aurora em 62% e partição raiz.',
          html: '<div class="zw2-widget zw2-v1-glass" title="SSD Principal: 62% usado (148G livres)">' + ICONS.disk + '<span>/ 62%</span><span class="zw2-v1-meter"><span class="zw2-v1-meter-fill" style="width:62%"></span></span></div>'
        },
        {
          id: 'disk-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Espaço Livre Minimalista',
          description: 'Métrica limpa informando 148G livres com ícone atenuado e tipografia refinada.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Disco /: 148G livres">' + ICONS.disk + '<span class="zw2-v2-sep"></span><span class="zw2-v2-sub">148G livres</span></div>'
        },
        {
          id: 'disk-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento com Chip de Armazenamento',
          description: 'Pílula tátil com chip contrastante exibindo partição raiz e 62% de ocupação.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Armazenamento">' + ICONS.disk + '<span>SSD</span><span class="zw2-v3-chip">62%</span></div>'
        },
        {
          id: 'disk-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Capacidade Industrial Mono',
          description: 'Visual de servidor monospace com cantos de 4px, micro-barra de partição e 148G livres.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Partição /: 62% ocupada"><span>SSD:62%</span><span class="zw2-v4-bar"><span class="zw2-v4-bar-fill" style="width:62%"></span></span><span>[148G]</span></div>'
        },
        {
          id: 'disk-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Container Expressivo com Medidor',
          description: 'Container tonal vibrante com badge preenchido e medidor de alta legibilidade para o SSD.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Armazenamento NVMe"><span class="zw2-v5-badge">' + ICONS.disk + '</span><span>/</span><span class="zw2-v5-val">62%</span></div>'
        }
      ]
    },

    // 4. Rede
    {
      id: 'network',
      label: 'Rede',
      section: 'right',
      slot: 2,
      popup: 'Network',
      variations: [
        {
          id: 'network-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Aurora com SSID e Sinal',
          description: 'Vidro com specular iluminado, ondas Wi-Fi, SSID Zenith-5G e badge aurora de 88% de sinal.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Wi-Fi Conectado: Zenith-5G (88%)">' + ICONS.wifi + '<span>Zenith-5G</span><span class="zw2-v1-badge">88%</span></div>'
        },
        {
          id: 'network-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Taxa de Download Minimalista',
          description: 'Ícone Wi-Fi atenuado com taxa de transferência instantânea em ↓ 4.2M sem ruído visual.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Rede: Zenith-5G">' + ICONS.wifi + '<span class="zw2-v2-sep"></span>' + ICONS.download + '<span class="zw2-v2-sub">4.2M</span></div>'
        },
        {
          id: 'network-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento Conectada',
          description: 'Cápsula arredondada com identificação de rede e sub-chip colorido exibindo sinal e velocidade.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Wi-Fi: Zenith-5G">' + ICONS.wifi + '<span>Zenith-5G</span><span class="zw2-v3-chip">88%</span></div>'
        },
        {
          id: 'network-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Link de Rede Monospace',
          description: 'Status técnico de link com LED verde de conexão ativa, SSID abreviado e telemetria mono.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Interface WLAN: Zenith-5G"><span class="zw2-v4-led"></span><span>NET:5G [88%]</span><span>↓4.2M</span></div>'
        },
        {
          id: 'network-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Badge Tonal de Conexão Rápida',
          description: 'Container tonal marcante com badge vibrante de Wi-Fi e indicador de alta velocidade.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Conexão Wi-Fi"><span class="zw2-v5-badge">' + ICONS.wifi + '</span><span>Zenith-5G</span><span class="zw2-v5-val">↓ 4.2M</span></div>'
        }
      ]
    },

    // 5. Volume
    {
      id: 'volume',
      label: 'Volume',
      section: 'right',
      slot: 2,
      popup: 'Audio',
      variations: [
        {
          id: 'volume-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Aurora com Medidor Gradiente',
          description: 'Vidro fosco com specular, alto-falante ativo, 72% de volume e mini medidor em gradiente aurora.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Volume Master: 72%">' + ICONS.volume + '<span>72%</span><span class="zw2-v1-meter"><span class="zw2-v1-meter-fill" style="width:72%"></span></span></div>'
        },
        {
          id: 'volume-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Volume Minimalista com Hairline',
          description: 'Design plano com ícone de áudio atenuado, separador sutil e porcentagem limpa.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Volume: 72%">' + ICONS.volume + '<span class="zw2-v2-sep"></span><span class="zw2-v2-sub">72%</span></div>'
        },
        {
          id: 'volume-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento com Slider Tátil',
          description: 'Pílula ergonômica com chip tonal e mini trilho de volume responsivo.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Saída de Áudio">' + ICONS.volume + '<span class="zw2-v3-chip">72%</span></div>'
        },
        {
          id: 'volume-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Áudio Monospace em Cantos Retos',
          description: 'Visual industrial com medidor em blocos, cantos de 4px e porcentagem em mono.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Mixer de Áudio"><span>VOL:72%</span><span class="zw2-v4-bar"><span class="zw2-v4-bar-fill" style="width:72%"></span></span></div>'
        },
        {
          id: 'volume-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Container Tonal com Badge de Som',
          description: 'Container vibrante com badge de som preenchido por gradiente aurora e nível 72%.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Volume do Sistema"><span class="zw2-v5-badge">' + ICONS.volume + '</span><span class="zw2-v5-val">72%</span></div>'
        }
      ]
    },

    // 6. Bateria
    {
      id: 'battery',
      label: 'Bateria',
      section: 'right',
      slot: 2,
      popup: 'Battery',
      variations: [
        {
          id: 'battery-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro com Indicador de Carga Aurora',
          description: 'Vidro fosco com ícone de carregamento, nível de 86% e tempo restante de 2h 45m.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Bateria: 86% Carregando (2h 45m restantes)">' + ICONS.batteryCharging + '<span>86%</span><span class="zw2-v1-badge">2h 45m</span></div>'
        },
        {
          id: 'battery-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Bateria Plana Minimalista',
          description: 'Ícone minimalista de energia, separador fino e percentual de 86% em tom refinado.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Bateria: 86%">' + ICONS.battery + '<span class="zw2-v2-sep"></span><span class="zw2-v2-sub">86%</span></div>'
        },
        {
          id: 'battery-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento com Barra Interna',
          description: 'Cápsula arredondada com mini barra interna preenchida em 86% e sub-chip de status.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Bateria">' + ICONS.batteryCharging + '<span class="zw2-v3-chip">86% ⚡</span></div>'
        },
        {
          id: 'battery-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Energia Industrial Monospace',
          description: 'Monitor de bateria monospace com LED de carga, indicador de nível e tempo restante estimado.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Estado da Bateria"><span class="zw2-v4-led"></span><span>BAT:86% [2h45]</span></div>'
        },
        {
          id: 'battery-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Container Tonal com Destaque de Carga',
          description: 'Container vibrante com badge de bateria em gradiente aurora e destaque de status ativo.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Bateria Carregando"><span class="zw2-v5-badge">' + ICONS.batteryCharging + '</span><span class="zw2-v5-val">86%</span><span>⚡</span></div>'
        }
      ]
    },

    // 7. Brilho
    {
      id: 'brightness',
      label: 'Brilho',
      section: 'right',
      slot: 2,
      popup: 'OSD',
      variations: [
        {
          id: 'brightness-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Translúcido com Sol Aurora',
          description: 'Vidro fosco com ícone solar, nível de 80% e medidor linear com degradê aurora.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Brilho da Tela: 80%">' + ICONS.brightness + '<span>80%</span><span class="zw2-v1-meter"><span class="zw2-v1-meter-fill" style="width:80%"></span></span></div>'
        },
        {
          id: 'brightness-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Luminosidade Minimalista',
          description: 'Ícone neutro de brilho com valor percentual discreto e separador elegante.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Brilho: 80%">' + ICONS.brightness + '<span class="zw2-v2-sep"></span><span class="zw2-v2-sub">80%</span></div>'
        },
        {
          id: 'brightness-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento com Slider Integrado',
          description: 'Pílula tátil com sol estilizado, chip de 80% e micro barra de retroiluminação.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Iluminação">' + ICONS.brightness + '<span class="zw2-v3-chip">80%</span></div>'
        },
        {
          id: 'brightness-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Controle de Backlight Monospace',
          description: 'Display técnico de brilho em 4px de raio com barra retangular em 80%.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Backlight: 80%"><span>BRI:80%</span><span class="zw2-v4-bar"><span class="zw2-v4-bar-fill" style="width:80%"></span></span></div>'
        },
        {
          id: 'brightness-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Badge Tonal Solar',
          description: 'Container de alto contraste com badge solar em gradiente aurora e valor expressivo.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Brilho do Monitor"><span class="zw2-v5-badge">' + ICONS.brightness + '</span><span class="zw2-v5-val">80%</span></div>'
        }
      ]
    },

    // 8. Bluetooth
    {
      id: 'bluetooth',
      label: 'Bluetooth',
      section: 'right',
      slot: 2,
      popup: 'Bluetooth',
      variations: [
        {
          id: 'bluetooth-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Aurora com Dispositivo Ativo',
          description: 'Vidro translúcido com runa Bluetooth, nome do fone XM5 e badge de dispositivo conectado.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Bluetooth Conectado: XM5">' + ICONS.bluetooth + '<span>XM5</span><span class="zw2-v1-badge">1</span></div>'
        },
        {
          id: 'bluetooth-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Bluetooth Plano com Dispositivo',
          description: 'Ícone atenuado, separador fino e sigla do fone XM5 conectado com tipografia leve.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Bluetooth: XM5">' + ICONS.bluetooth + '<span class="zw2-v2-sep"></span><span class="zw2-v2-sub">XM5</span></div>'
        },
        {
          id: 'bluetooth-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento com Periférico Pareado',
          description: 'Cápsula contínua com sub-chip elevado exibindo o nome do fone ativo.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Dispositivos Bluetooth">' + ICONS.bluetooth + '<span class="zw2-v3-chip">XM5</span></div>'
        },
        {
          id: 'bluetooth-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Conexão BT Monospace',
          description: 'Indicador industrial com LED ativo, identificador de dispositivo e status pareado.',
          html: '<div class="zw2-widget zw2-v4-mono" title="BlueZ D-Bus: Pareado"><span class="zw2-v4-led"></span><span>BT:XM5 [1]</span></div>'
        },
        {
          id: 'bluetooth-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Container Tonal Bluetooth',
          description: 'Container com badge azul/aurora vibrante e destaque tipográfico para o dispositivo XM5.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Bluetooth Ativo"><span class="zw2-v5-badge">' + ICONS.bluetooth + '</span><span>XM5</span><span class="zw2-v5-val">1 Conectado</span></div>'
        }
      ]
    },

    // 9. Teclado
    {
      id: 'keyboard',
      label: 'Teclado',
      section: 'right',
      slot: 2,
      popup: null,
      variations: [
        {
          id: 'keyboard-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Fosco com Layout BR',
          description: 'Vidro translúcido com ícone de teclado e badge aurora destacando o layout brasileiro BR.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Layout do Teclado: Português Brasileiro">' + ICONS.keyboard + '<span class="zw2-v1-badge">BR</span></div>'
        },
        {
          id: 'keyboard-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Sigla de Layout Minimalista',
          description: 'Tipografia refinada exibindo BR com micro-separador e ícone neutro de teclado.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Teclado: BR">' + ICONS.keyboard + '<span class="zw2-v2-sep"></span><span class="zw2-v2-sub">BR</span></div>'
        },
        {
          id: 'keyboard-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento ABNT2',
          description: 'Cápsula arredondada com sub-chip elevado indicando norma ABNT2 com alto contraste tátil.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Layout Ativo">' + ICONS.keyboard + '<span class="zw2-v3-chip">ABNT2</span></div>'
        },
        {
          id: 'keyboard-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Layout Técnico Monospace',
          description: 'Estrutura compacta com cantos retos de 4px e sigla de mapa de caracteres em colchetes.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Mapeamento de Teclas"><span>KEY:[BR]</span></div>'
        },
        {
          id: 'keyboard-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Container Tonal com Badge de Entrada',
          description: 'Container primário vibrante com badge de teclado e selo de layout BR em destaque.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Layout do Teclado"><span class="zw2-v5-badge">' + ICONS.keyboard + '</span><span class="zw2-v5-val">ABNT2</span></div>'
        }
      ]
    },

    // 10. Estado do Sistema (Degraded)
    {
      id: 'degraded',
      label: 'Estado do Sistema',
      section: 'right',
      slot: 2,
      popup: 'ErrorLog',
      variations: [
        {
          id: 'degraded-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro de Alerta Translúcido',
          description: 'Vidro com aura de advertência âmbar/aurora e badge sinalizando 2 serviços degradados.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Serviços Degradados: 2 erros">' + ICONS.alert + '<span style="color:var(--warning)">Sistema</span><span class="zw2-v1-badge" style="background:var(--warning);color:var(--bg)">2 err</span></div>'
        },
        {
          id: 'degraded-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Alerta Plano com Hairline',
          description: 'Ícone de aviso sutil em cor de advertência, separador fino e indicador de 2 falhas.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Estado do Sistema: 2 erros"><span style="color:var(--warning)">' + ICONS.alert + '</span><span class="zw2-v2-sep"></span><span class="zw2-v2-sub" style="color:var(--warning)">2 err</span></div>'
        },
        {
          id: 'degraded-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento de Diagnóstico',
          description: 'Cápsula arredondada com chip em tom de alerta informando falhas de unidades systemd.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Diagnóstico de Falhas"><span style="color:var(--warning)">' + ICONS.alert + '</span><span class="zw2-v3-chip" style="background:var(--warning);color:var(--bg)">2 err</span></div>'
        },
        {
          id: 'degraded-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Diagnóstico Industrial Monospace',
          description: 'Status de integridade com LED de alerta pulsante âmbar e contagem de erros em 4px.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Alerta de Falha do Sistema"><span class="zw2-v4-led zw2-v4-led-warn zw2-pulse"></span><span style="color:var(--warning)">SYS:[2 ERR]</span></div>'
        },
        {
          id: 'degraded-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Container de Alerta Vibrante',
          description: 'Container tonal de alta visibilidade com badge de advertência e contagem destacada de erros.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Estado Degradado" style="border-color:var(--warning)"><span class="zw2-v5-badge" style="background:var(--warning);color:var(--bg)">' + ICONS.alert + '</span><span class="zw2-v5-val" style="color:var(--warning)">2 err</span></div>'
        }
      ]
    },

    // 11. Gravação
    {
      id: 'recorder',
      label: 'Gravação',
      section: 'right',
      slot: 3,
      popup: 'RecordingHud',
      variations: [
        {
          id: 'recorder-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Aurora com REC Pulsante',
          description: 'Vidro fosco com specular, ponto vermelho de gravação em pulso e cronômetro em 01:42.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Gravando Tela: 01:42"><span class="zw2-rec-dot zw2-pulse"></span><span>REC</span><span class="zw2-v1-badge" style="color:var(--error)">01:42</span></div>'
        },
        {
          id: 'recorder-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Gravação Minimalista com Cronômetro',
          description: 'Ponto sutil de captura com separador e tempo decorrido em tipografia monospace limpa.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Gravação em Andamento"><span class="zw2-rec-dot zw2-pulse"></span><span class="zw2-v2-sep"></span><span class="zw2-v2-sub" style="color:var(--error)">01:42</span></div>'
        },
        {
          id: 'recorder-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento de Gravação',
          description: 'Cápsula tátil com sub-chip vermelho elevado abrigando o temporizador de gravação.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Gravação de Tela">' + ICONS.record + '<span class="zw2-v3-chip" style="background:var(--error);color:var(--on-primary)"><span class="zw2-rec-dot-mini zw2-pulse"></span> 01:42</span></div>'
        },
        {
          id: 'recorder-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Gravador Industrial Monospace',
          description: 'Display técnico com LED vermelho pulsante, cantos retos de 4px e formato REC:01:42.',
          html: '<div class="zw2-widget zw2-v4-mono" title="wf-recorder Ativo"><span class="zw2-v4-led zw2-v4-led-err zw2-pulse"></span><span style="color:var(--error)">REC:01:42</span></div>'
        },
        {
          id: 'recorder-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Container Expressivo de Gravação',
          description: 'Container de alta atenção com badge vermelho preenchido e tempo de gravação em destaque.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Captura de Vídeo Ativa" style="border-color:var(--error)"><span class="zw2-v5-badge" style="background:var(--error);color:var(--on-primary)"><span class="zw2-rec-dot-mini zw2-pulse"></span></span><span class="zw2-v5-val" style="color:var(--error)">01:42</span></div>'
        }
      ]
    },

    // 12. Cafeína
    {
      id: 'caffeine',
      label: 'Cafeína',
      section: 'right',
      slot: 3,
      popup: null,
      variations: [
        {
          id: 'caffeine-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Aurora com Xícara Iluminada',
          description: 'Vidro translúcido com xícara ativa iluminada em gradiente aurora e status de inibição.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Cafeína: Inibição de Ociosidade Ativa">' + ICONS.coffee + '<span>Cafeína</span><span class="zw2-v1-badge">Ativo</span></div>'
        },
        {
          id: 'caffeine-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Inibidor de Ociosidade Plano',
          description: 'Ícone minimalista de xícara com ponto ativo atenuado e sem fundo distrativo.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Cafeína Ativa">' + ICONS.coffee + '<span class="zw2-v2-sep"></span><span class="zw2-v2-sub" style="color:var(--primary)">On</span></div>'
        },
        {
          id: 'caffeine-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento de Cafeína',
          description: 'Cápsula contínua com sub-chip elevado destacando a inibição de suspensão ativada.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Inibição de Descanso">' + ICONS.coffee + '<span class="zw2-v3-chip">Ativo</span></div>'
        },
        {
          id: 'caffeine-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Inibidor Monospace em 4px',
          description: 'Módulo industrial com LED indicador verde e status CAF:[ON] em monospace nítido.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Idle Inhibitor: Ativo"><span class="zw2-v4-led"></span><span>CAF:[ON]</span></div>'
        },
        {
          id: 'caffeine-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Container Tonal Cafeinado',
          description: 'Container tonal vibrante com badge de xícara em gradiente aurora e selo de tela ativa.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Tela Sempre Ligada"><span class="zw2-v5-badge">' + ICONS.coffee + '</span><span class="zw2-v5-val">Ativo</span></div>'
        }
      ]
    },

    // 13. Central de Controle
    {
      id: 'control_center',
      label: 'Central de Controle',
      section: 'right',
      slot: 3,
      popup: 'ControlCenter',
      variations: [
        {
          id: 'control_center-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Aurora com Sliders Rápidos',
          description: 'Botão de vidro fosco com specular no topo, ícone de controles rápidos e aura suave.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Abrir Central de Controle">' + ICONS.sliders + '<span>Controles</span></div>'
        },
        {
          id: 'control_center-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Central Minimalista com Hairline',
          description: 'Design plano refinado com glifo de toggles neutro e micro-separador discreto.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Central de Controle">' + ICONS.sliders + '</div>'
        },
        {
          id: 'control_center-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento de Ajustes Rápidos',
          description: 'Pílula circular ergonômica com chip tátil para invocação da central de controle.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Painel Rápido">' + ICONS.sliders + '<span class="zw2-v3-chip">Ajustes</span></div>'
        },
        {
          id: 'control_center-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Painel de Controle Monospace',
          description: 'Acesso rápido industrial em 4px de raio com identificador [CC] em monospace.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Control Center">' + ICONS.sliders + '<span>[CC]</span></div>'
        },
        {
          id: 'control_center-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Container Tonal de Central',
          description: 'Container tonal de alto impacto com badge preenchido e rótulo de toggles rápidos.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Central de Ajustes Rápidos"><span class="zw2-v5-badge">' + ICONS.sliders + '</span><span class="zw2-v5-val">Central</span></div>'
        }
      ]
    },

    // 14. Energia
    {
      id: 'power',
      label: 'Energia',
      section: 'right',
      slot: 3,
      popup: 'Power',
      variations: [
        {
          id: 'power-v1',
          variant: 1,
          style: 'Glass Aurora',
          name: 'Vidro Aurora com Perfil de Energia',
          description: 'Vidro translúcido com botão de desligamento, perfil Equilibrado e specular no topo.',
          html: '<div class="zw2-widget zw2-v1-glass" title="Menu de Energia (Equilibrado)">' + ICONS.power + '<span>Equilibrado</span><span class="zw2-v1-badge">Bal</span></div>'
        },
        {
          id: 'power-v2',
          variant: 2,
          style: 'Minimal Flat',
          name: 'Botão de Energia Minimalista',
          description: 'Glifo clássico de energia plano com micro-separador e sem peso visual excessivo.',
          html: '<div class="zw2-widget zw2-v2-flat" title="Menu de Energia">' + ICONS.power + '</div>'
        },
        {
          id: 'power-v3',
          variant: 3,
          style: 'Bento Pill',
          name: 'Pílula Bento com Chip de Perfil',
          description: 'Cápsula circular ergonômica com sub-chip destacando o perfil de energia Equilibrado.',
          html: '<div class="zw2-widget zw2-v3-pill" title="Sessão & Energia">' + ICONS.power + '<span class="zw2-v3-chip">Equilibrado</span></div>'
        },
        {
          id: 'power-v4',
          variant: 4,
          style: 'Compact Mono',
          name: 'Controle de Energia Monospace',
          description: 'Módulo de energia industrial com perfil PWR:[BAL] e cantos nítidos de 4px.',
          html: '<div class="zw2-widget zw2-v4-mono" title="Gerenciamento de Energia">' + ICONS.power + '<span>PWR:[BAL]</span></div>'
        },
        {
          id: 'power-v5',
          variant: 5,
          style: 'Expressive Accent',
          name: 'Botão Circular Expressivo de Energia',
          description: 'Botão de energia em container tonal com badge circular vibrante em gradiente aurora.',
          html: '<div class="zw2-widget zw2-v5-accent" title="Menu de Desligamento e Sessão"><span class="zw2-v5-badge">' + ICONS.power + '</span><span class="zw2-v5-val">Energia</span></div>'
        }
      ]
    }
  ];

  widgets.forEach(function (w) {
    root.ZenithShowcase.widgets.push(w);
  });
})();
