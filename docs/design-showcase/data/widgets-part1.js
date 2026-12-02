/**
 * Zenith-Shell — Design Showcase: Widgets Parte 1 (14 Primeiros Widgets)
 * Contém 5 variações de design distintas para cada widget (70 variações no total).
 * Padrão de variáveis de tema CSS do Zenith-Shell:
 * --bg, --surface, --surface-low, --surface-variant, --surface-high,
 * --primary, --primary-companion, --on-primary, --primary-container,
 * --text, --text-muted, --border, --outline, --error, --warning, --success,
 * --glass-bg, --glass-border, --specular, --aurora, --aurora-soft,
 * --font-ui, --font-mono
 */

(function () {
  var root = typeof window !== "undefined" ? window : (typeof global !== "undefined" ? (global.window || global) : this);
  root.ZenithShowcase = root.ZenithShowcase || { widgets: [], popups: [], launchers: [], docks: [] };
  if (!root.ZenithShowcase.widgets) {
    root.ZenithShowcase.widgets = [];
  }

  // Injeção de estilos para o showcase dos widgets parte 1
  if (typeof document !== "undefined") {
    if (!document.getElementById("zs-widgets-p1-styles")) {
      var styleEl = document.createElement("style");
      styleEl.id = "zs-widgets-p1-styles";
      styleEl.textContent = `
        /* ── Base Container de Widget de Barra ── */
        .zw1-widget {
          display: inline-flex;
          align-items: center;
          box-sizing: border-box;
          user-select: none;
          vertical-align: middle;
          line-height: 1;
          cursor: pointer;
          transition: all 0.15s ease;
          font-family: var(--font-ui);
        }

        /* ── Estilo V1: Glass Aurora ── */
        .zw1-glass {
          background: var(--glass-bg);
          backdrop-filter: blur(12px);
          -webkit-backdrop-filter: blur(12px);
          border: 1px solid var(--glass-border);
          box-shadow: inset 0 1px 0 var(--specular), 0 2px 6px rgba(0, 0, 0, 0.15);
          border-radius: 8px;
          height: 28px;
          padding: 0 10px;
          gap: 6px;
          color: var(--text);
        }
        .zw1-glass:hover {
          border-color: var(--outline);
        }

        /* ── Estilo V2: Minimal Flat ── */
        .zw1-minimal {
          background: transparent;
          border: none;
          height: 28px;
          padding: 0 6px;
          border-radius: 6px;
          gap: 6px;
          color: var(--text);
        }
        .zw1-minimal:hover {
          background: var(--surface-low);
        }

        /* ── Estilo V3: Bento Pill ── */
        .zw1-bento {
          background: var(--surface-variant);
          border: 1px solid var(--border);
          border-radius: 9999px;
          height: 28px;
          padding: 2px 4px 2px 8px;
          gap: 6px;
          color: var(--text);
        }
        .zw1-bento:hover {
          border-color: var(--outline);
        }

        /* ── Estilo V4: Compact Mono ── */
        .zw1-mono {
          background: var(--surface-low);
          border: 1px solid var(--outline);
          border-radius: 4px;
          height: 26px;
          padding: 0 7px;
          font-family: var(--font-mono);
          font-size: 11px;
          gap: 6px;
          color: var(--text);
        }
        .zw1-mono:hover {
          background: var(--surface);
        }

        /* ── Estilo V5: Expressive Accent ── */
        .zw1-accent {
          background: var(--primary-container);
          border: 1px solid var(--primary);
          border-radius: 8px;
          height: 28px;
          padding: 0 8px;
          gap: 6px;
          color: var(--text);
        }
        .zw1-accent:hover {
          box-shadow: 0 0 8px var(--aurora-soft);
        }

        /* ── Elementos Comuns & Tipografia ── */
        .zw1-text {
          font-family: var(--font-ui);
          font-size: 12px;
          font-weight: 500;
          color: var(--text);
          white-space: nowrap;
        }
        .zw1-text-mono {
          font-family: var(--font-mono);
          font-size: 12px;
          font-weight: 500;
          color: var(--text);
          white-space: nowrap;
        }
        .zw1-muted {
          color: var(--text-muted);
          font-size: 11px;
          white-space: nowrap;
        }
        .zw1-icon {
          display: inline-flex;
          align-items: center;
          justify-content: center;
          flex-shrink: 0;
          color: var(--text-muted);
        }
        .zw1-icon svg {
          display: block;
          width: 14px;
          height: 14px;
        }
        .zw1-icon-accent {
          color: var(--primary);
        }
        .zw1-hairline {
          width: 1px;
          height: 12px;
          background: var(--outline);
          margin: 0 2px;
          flex-shrink: 0;
          opacity: 0.6;
        }
        .zw1-badge {
          display: inline-flex;
          align-items: center;
          justify-content: center;
          font-size: 10px;
          font-weight: 600;
          padding: 1px 5px;
          border-radius: 9999px;
          white-space: nowrap;
          line-height: 1;
        }
        .zw1-badge-aurora {
          background: var(--aurora);
          color: var(--on-primary);
          box-shadow: 0 0 8px var(--aurora-soft);
        }
        .zw1-badge-accent {
          background: var(--primary);
          color: var(--on-primary);
          border-radius: 4px;
          padding: 1px 5px;
        }
        .zw1-chip {
          display: inline-flex;
          align-items: center;
          justify-content: center;
          background: var(--surface-high);
          border: 1px solid var(--border);
          border-radius: 9999px;
          height: 22px;
          padding: 0 7px;
          color: var(--text);
          font-size: 11px;
          font-weight: 500;
          gap: 4px;
          white-space: nowrap;
        }
        .zw1-chip-accent {
          background: var(--primary);
          color: var(--on-primary);
          border-color: transparent;
        }
        .zw1-accent-icon-box {
          display: inline-flex;
          align-items: center;
          justify-content: center;
          width: 20px;
          height: 20px;
          border-radius: 5px;
          background: var(--primary);
          color: var(--on-primary);
          flex-shrink: 0;
        }
        .zw1-accent-icon-box svg {
          width: 12px;
          height: 12px;
          display: block;
        }

        /* ── Workspaces Components ── */
        .zw1-ws-list {
          display: inline-flex;
          align-items: center;
          gap: 4px;
        }
        .zw1-ws-pill {
          display: inline-flex;
          align-items: center;
          justify-content: center;
          font-size: 11px;
          font-family: var(--font-mono);
          width: 18px;
          height: 18px;
          border-radius: 4px;
          transition: all 0.15s ease;
        }
        .zw1-ws-active {
          background: var(--aurora);
          color: var(--on-primary);
          font-weight: 700;
          box-shadow: 0 0 8px var(--aurora-soft);
        }
        .zw1-ws-occupied {
          background: var(--surface-low);
          color: var(--text);
        }
        .zw1-ws-empty {
          color: var(--text-muted);
          opacity: 0.45;
        }
        .zw1-ws-flat {
          font-family: var(--font-mono);
          font-size: 12px;
          padding: 0 3px;
          color: var(--text-muted);
        }
        .zw1-ws-flat-active {
          color: var(--primary);
          font-weight: 700;
          border-bottom: 2px solid var(--primary);
        }
        .zw1-ws-flat-occ {
          color: var(--text);
        }
        .zw1-ws-dot-empty {
          width: 5px;
          height: 5px;
          border-radius: 50%;
          background: var(--text-muted);
          opacity: 0.35;
        }
        .zw1-ws-mono-box {
          display: inline-flex;
          gap: 5px;
        }
        .zw1-mono-active {
          color: var(--primary);
          font-weight: 700;
        }
        .zw1-mono-led {
          width: 5px;
          height: 5px;
          border-radius: 1px;
          background: var(--primary);
          display: inline-block;
          box-shadow: 0 0 4px var(--primary);
          flex-shrink: 0;
        }
        .zw1-mono-led-success {
          background: var(--success);
          box-shadow: 0 0 4px var(--success);
        }
        .zw1-mono-led-warn {
          background: var(--warning);
          box-shadow: 0 0 4px var(--warning);
        }
        .zw1-accent-pill-active {
          background: var(--primary);
          color: var(--on-primary);
          font-weight: 700;
          border-radius: 4px;
          padding: 0 6px;
          height: 18px;
          display: inline-flex;
          align-items: center;
          justify-content: center;
          font-size: 11px;
          font-family: var(--font-mono);
        }

        /* ── Micro Equalizer Waves ── */
        .zw1-waves {
          display: inline-flex;
          align-items: center;
          gap: 2px;
          height: 12px;
        }
        .zw1-wave-bar {
          width: 2px;
          border-radius: 1px;
          background: var(--primary);
        }
        .zw1-wave-bar-aurora {
          background: var(--aurora);
        }
        .zw1-wave-1 { height: 6px; }
        .zw1-wave-2 { height: 12px; }
        .zw1-wave-3 { height: 8px; }
        .zw1-wave-4 { height: 10px; }

        /* ── Micro Barra de Progresso ── */
        .zw1-progress-bar {
          width: 28px;
          height: 4px;
          border-radius: 2px;
          background: var(--outline);
          overflow: hidden;
          display: inline-block;
          vertical-align: middle;
        }
        .zw1-progress-fill {
          height: 100%;
          background: var(--primary);
          border-radius: 2px;
        }
        .zw1-progress-fill-aurora {
          background: var(--aurora);
        }

        /* ── Privacy Indicators ── */
        .zw1-priv-dot {
          width: 6px;
          height: 6px;
          border-radius: 50%;
          display: inline-block;
          flex-shrink: 0;
        }
        .zw1-priv-mic {
          background: var(--warning);
          box-shadow: 0 0 4px var(--warning);
        }
        .zw1-priv-screen {
          background: var(--error);
          box-shadow: 0 0 4px var(--error);
        }
      `;
      document.head.appendChild(styleEl);
    }
  }

  // ── SVGs Reutilizáveis Limpos (14x14, stroke-width=2, sem PUA) ──
  var SVGS = {
    grid: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="3" width="7" height="7"></rect><rect x="14" y="3" width="7" height="7"></rect><rect x="14" y="14" width="7" height="7"></rect><rect x="3" y="14" width="7" height="7"></rect></svg>',
    overview: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="3" width="20" height="14" rx="2"></rect><line x1="8" y1="21" x2="16" y2="21"></line><line x1="12" y1="17" x2="12" y2="21"></line></svg>',
    window: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="4 17 10 11 4 5"></polyline><line x1="12" y1="19" x2="20" y2="19"></line></svg>',
    code: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="16 18 22 12 16 6"></polyline><polyline points="8 6 2 12 8 18"></polyline></svg>',
    term: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="4 17 10 11 4 5"></polyline><line x1="12" y1="19" x2="20" y2="19"></line></svg>',
    browser: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"></circle><line x1="2" y1="12" x2="22" y2="12"></line><path d="M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z"></path></svg>',
    music: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M9 18V5l12-2v13"></path><circle cx="6" cy="18" r="3"></circle><circle cx="18" cy="16" r="3"></circle></svg>',
    play: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polygon points="5 3 19 12 5 21 5 3"></polygon></svg>',
    pause: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="4" width="4" height="16"></rect><rect x="14" y="4" width="4" height="16"></rect></svg>',
    bell: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"></path><path d="M13.73 21a2 2 0 0 1-3.46 0"></path></svg>',
    clock: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"></circle><polyline points="12 6 12 12 16 14"></polyline></svg>',
    calendar: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4" width="18" height="18" rx="2" ry="2"></rect><line x1="16" y1="2" x2="16" y2="6"></line><line x1="8" y1="2" x2="8" y2="6"></line><line x1="3" y1="10" x2="21" y2="10"></line></svg>',
    pomodoro: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="13" r="8"></circle><path d="M12 9v4l2 2"></path><path d="M5 3L2 6"></path><path d="M22 6l-3-3"></path><path d="M12 2v3"></path></svg>',
    sun: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="5"></circle><line x1="12" y1="1" x2="12" y2="3"></line><line x1="12" y1="21" x2="12" y2="23"></line><line x1="4.22" y1="4.22" x2="5.64" y2="5.64"></line><line x1="18.36" y1="18.36" x2="19.78" y2="19.78"></line><line x1="1" y1="12" x2="3" y2="12"></line><line x1="21" y1="12" x2="23" y2="12"></line><line x1="4.22" y1="19.78" x2="5.64" y2="18.36"></line><line x1="18.36" y1="5.64" x2="19.78" y2="4.22"></line></svg>',
    spark: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="m12 3-1.912 5.813a2 2 0 0 1-1.275 1.275L3 12l5.813 1.912a2 2 0 0 1 1.275 1.275L12 21l1.912-5.813a2 2 0 0 1 1.275-1.275L21 12l-5.813-1.912a2 2 0 0 1-1.275-1.275L12 3Z"></path></svg>',
    scissors: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="6" cy="6" r="3"></circle><circle cx="6" cy="18" r="3"></circle><line x1="20" y1="4" x2="8.12" y2="15.88"></line><line x1="14.47" y1="14.48" x2="20" y2="20"></line><line x1="8.12" y1="8.12" x2="12" y2="12"></line></svg>',
    mic: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 1a3 3 0 0 0-3 3v8a3 3 0 0 0 6 0V4a3 3 0 0 0-3-3z"></path><path d="M19 10v2a7 7 0 0 1-14 0v-2"></path><line x1="12" y1="19" x2="12" y2="23"></line><line x1="8" y1="23" x2="16" y2="23"></line></svg>',
    screen: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="2" y="3" width="20" height="14" rx="2"></rect><line x1="8" y1="21" x2="16" y2="21"></line><line x1="12" y1="17" x2="12" y2="21"></line></svg>',
    phone: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="2" width="14" height="20" rx="2" ry="2"></rect><line x1="12" y1="18" x2="12.01" y2="18"></line></svg>',
    discord: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M18 6h0a14.5 14.5 0 0 0-4-1.2 11.5 11.5 0 0 0-.5 1.2 12.6 12.6 0 0 0-3 0 11.5 11.5 0 0 0-.5-1.2A14.5 14.5 0 0 0 6 6a15.8 15.8 0 0 0-2 11.5 14.6 14.6 0 0 0 4.5 2.3 11 11 0 0 0 1-1.6 9.4 9.4 0 0 1-1.6-.8l.4-.3a10.8 10.8 0 0 0 7.4 0l.4.3a9.4 9.4 0 0 1-1.6.8 11 11 0 0 0 1 1.6 14.6 14.6 0 0 0 4.5-2.3A15.8 15.8 0 0 0 18 6Z"></path><circle cx="9.5" cy="12" r="1.5"></circle><circle cx="14.5" cy="12" r="1.5"></circle></svg>',
    obs: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="10"></circle><circle cx="12" cy="12" r="3"></circle></svg>',
    steam: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"></circle><path d="m8 15 4-2"></path><circle cx="15.5" cy="8.5" r="2.5"></circle><circle cx="8" cy="15" r="2"></circle></svg>',
    telegram: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="22" y1="2" x2="11" y2="13"></line><polygon points="22 2 15 22 11 13 2 9 22 2"></polygon></svg>',
    chevronRight: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="9 18 15 12 9 6"></polyline></svg>',
    usb: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><rect x="6" y="9" width="12" height="12" rx="2"></rect><path d="M9 9V3h6v6"></path><line x1="10" y1="5" x2="10" y2="6"></line><line x1="14" y1="5" x2="14" y2="6"></line></svg>'
  };

  // ── Catálogo dos 14 Primeiros Widgets ──
  var widgetsPart1 = [
    // 1. Workspaces
    {
      id: "workspaces",
      label: "Workspaces",
      section: "left",
      slot: 1,
      popup: "WorkspaceSwitcher",
      variations: [
        {
          variant: 1,
          id: "workspaces-v1",
          style: "Glass Aurora",
          name: "Workspaces Glass Aurora",
          description: "Superfície translúcida com specular highlight e pílula ativa em gradiente aurora.",
          html: '<div class="zw1-widget zw1-glass"><div class="zw1-ws-list"><span class="zw1-ws-pill zw1-ws-active">1</span><span class="zw1-ws-pill zw1-ws-occupied">2</span><span class="zw1-ws-pill zw1-ws-occupied">3</span><span class="zw1-ws-pill zw1-ws-empty">4</span><span class="zw1-ws-pill zw1-ws-empty">5</span></div></div>'
        },
        {
          variant: 2,
          id: "workspaces-v2",
          style: "Minimal Flat",
          name: "Workspaces Minimal Flat",
          description: "Indicadores numéricos planos sem container, traço hairline no workspace ativo.",
          html: '<div class="zw1-widget zw1-minimal"><div class="zw1-ws-list"><span class="zw1-ws-flat zw1-ws-flat-active">1</span><span class="zw1-ws-flat zw1-ws-flat-occ">2</span><span class="zw1-ws-flat zw1-ws-flat-occ">3</span><span class="zw1-ws-flat zw1-ws-flat-empty">4</span><span class="zw1-ws-flat zw1-ws-flat-empty">5</span></div><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "workspaces-v3",
          style: "Bento Pill",
          name: "Workspaces Bento Pill",
          description: "Cápsula bento arredondada com sub-chips táteis e alto contraste no foco.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-chip zw1-chip-accent">1</span><span class="zw1-chip">2</span><span class="zw1-chip">3</span><span class="zw1-ws-dot-empty"></span><span class="zw1-ws-dot-empty"></span></div>'
        },
        {
          variant: 4,
          id: "workspaces-v4",
          style: "Compact Mono",
          name: "Workspaces Compact Mono",
          description: "Grade técnica em fonte monospace com cantos retos de 4px e indicador industrial.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-mono-led"></span><div class="zw1-ws-mono-box"><span class="zw1-mono-active">[1]</span><span class="zw1-text-mono">2</span><span class="zw1-text-mono">3</span><span class="zw1-muted">·</span><span class="zw1-muted">·</span></div></div>'
        },
        {
          variant: 5,
          id: "workspaces-v5",
          style: "Expressive Accent",
          name: "Workspaces Expressive Accent",
          description: "Container tonal vibrante com badge preenchido e destaque marcante no ativo.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.grid + '</span><div class="zw1-ws-list"><span class="zw1-accent-pill-active">1</span><span class="zw1-text">2</span><span class="zw1-text">3</span><span class="zw1-muted">4</span><span class="zw1-muted">5</span></div></div>'
        }
      ]
    },

    // 2. Visão Geral (Overview / Expose)
    {
      id: "overview",
      label: "Visão Geral",
      section: "left",
      slot: 1,
      popup: "Expose",
      variations: [
        {
          variant: 1,
          id: "overview-v1",
          style: "Glass Aurora",
          name: "Visão Geral Glass Aurora",
          description: "Gatilho de Exposé em vidro translúcido com badge aurora para contagem de janelas.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon zw1-icon-accent">' + SVGS.overview + '</span><span class="zw1-text">Visão Geral</span><span class="zw1-badge zw1-badge-aurora">6</span></div>'
        },
        {
          variant: 2,
          id: "overview-v2",
          style: "Minimal Flat",
          name: "Visão Geral Minimal Flat",
          description: "Ícone de grade limpo e contagem textual direta com micro-separador hairline.",
          html: '<div class="zw1-widget zw1-minimal"><span class="zw1-icon">' + SVGS.overview + '</span><span class="zw1-text">6 janelas</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "overview-v3",
          style: "Bento Pill",
          name: "Visão Geral Bento Pill",
          description: "Pílula bento com chip elevado contendo o contador de janelas abertas.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-icon">' + SVGS.overview + '</span><span class="zw1-text">Exposé</span><span class="zw1-chip">6 abertas</span></div>'
        },
        {
          variant: 4,
          id: "overview-v4",
          style: "Compact Mono",
          name: "Visão Geral Compact Mono",
          description: "Display técnico OVR com contagem monospace e micro-LED de atividade.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-mono-led zw1-mono-led-success"></span><span class="zw1-text-mono">OVR [06]</span></div>'
        },
        {
          variant: 5,
          id: "overview-v5",
          style: "Expressive Accent",
          name: "Visão Geral Expressive Accent",
          description: "Container tonal com ícone em badge preenchido e número de janelas vibrante.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.overview + '</span><span class="zw1-text">Janelas</span><span class="zw1-badge zw1-badge-accent">6 ativas</span></div>'
        }
      ]
    },

    // 3. Janela Ativa (Window)
    {
      id: "window",
      label: "Janela Ativa",
      section: "left",
      slot: 2,
      popup: null,
      variations: [
        {
          variant: 1,
          id: "window-v1",
          style: "Glass Aurora",
          name: "Janela Ativa Glass Aurora",
          description: "Vidro fosco com specular e título da janela em destaque aurora.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon zw1-icon-accent">' + SVGS.window + '</span><span class="zw1-text" style="font-weight:600; color:var(--primary);">Neovim</span><span class="zw1-muted">—</span><span class="zw1-text">bar/init.luau</span></div>'
        },
        {
          variant: 2,
          id: "window-v2",
          style: "Minimal Flat",
          name: "Janela Ativa Minimal Flat",
          description: "Título limpo e minimalista com separador hairline entre app e documento.",
          html: '<div class="zw1-widget zw1-minimal"><span class="zw1-icon">' + SVGS.code + '</span><span class="zw1-text">Neovim — bar/init.luau</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "window-v3",
          style: "Bento Pill",
          name: "Janela Ativa Bento Pill",
          description: "Cápsula com chip dedicado para o aplicativo e texto fluido para o arquivo.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-chip zw1-chip-accent">' + SVGS.code + ' Neovim</span><span class="zw1-text" style="padding-right:6px;">bar/init.luau</span></div>'
        },
        {
          variant: 4,
          id: "window-v4",
          style: "Compact Mono",
          name: "Janela Ativa Compact Mono",
          description: "Identificador monospaçado estilo terminal com prefixo do executável e cantos 4px.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-mono-led"></span><span class="zw1-text-mono">NVIM: bar/init.luau</span></div>'
        },
        {
          variant: 5,
          id: "window-v5",
          style: "Expressive Accent",
          name: "Janela Ativa Expressive Accent",
          description: "Container tonal com badge de aplicativo proeminente e tipografia encorpada.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.code + '</span><span class="zw1-text">Neovim</span><span class="zw1-badge zw1-badge-accent">bar/init.luau</span></div>'
        }
      ]
    },

    // 4. Barra de Tarefas (Taskbar)
    {
      id: "taskbar",
      label: "Barra de Tarefas",
      section: "left",
      slot: 3,
      popup: null,
      variations: [
        {
          variant: 1,
          id: "taskbar-v1",
          style: "Glass Aurora",
          name: "Barra de Tarefas Glass Aurora",
          description: "Mini-ícones sobre vidro com pílula aurora e glow sob o app focado.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon" style="opacity:0.7;">' + SVGS.term + '</span><span class="zw1-icon" style="opacity:0.7;">' + SVGS.browser + '</span><span class="zw1-ws-pill zw1-ws-active" style="width:22px; height:22px;">' + SVGS.code + '</span><span class="zw1-icon" style="opacity:0.7;">' + SVGS.music + '</span></div>'
        },
        {
          variant: 2,
          id: "taskbar-v2",
          style: "Minimal Flat",
          name: "Barra de Tarefas Minimal Flat",
          description: "Ícones planos alinhados com micro-traço hairline inferior no aplicativo ativo.",
          html: '<div class="zw1-widget zw1-minimal" style="gap:8px;"><span class="zw1-icon">' + SVGS.term + '</span><span class="zw1-icon">' + SVGS.browser + '</span><span class="zw1-icon zw1-icon-accent" style="border-bottom:2px solid var(--primary); padding-bottom:1px;">' + SVGS.code + '</span><span class="zw1-icon">' + SVGS.music + '</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "taskbar-v3",
          style: "Bento Pill",
          name: "Barra de Tarefas Bento Pill",
          description: "Cápsula arredondada agrupando sub-chips circulares táteis para cada aplicativo.",
          html: '<div class="zw1-widget zw1-bento" style="padding:2px 6px;"><span class="zw1-chip" style="width:22px; padding:0;">' + SVGS.term + '</span><span class="zw1-chip" style="width:22px; padding:0;">' + SVGS.browser + '</span><span class="zw1-chip zw1-chip-accent" style="width:22px; padding:0;">' + SVGS.code + '</span><span class="zw1-chip" style="width:22px; padding:0;">' + SVGS.music + '</span></div>'
        },
        {
          variant: 4,
          id: "taskbar-v4",
          style: "Compact Mono",
          name: "Barra de Tarefas Compact Mono",
          description: "Módulos retangulares compactos de 4px com LED indicador no aplicativo focado.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-muted">TERM</span><span class="zw1-muted">WEB</span><span class="zw1-mono-active"><span class="zw1-mono-led" style="margin-right:2px;"></span>DEV</span><span class="zw1-muted">SPOT</span></div>'
        },
        {
          variant: 5,
          id: "taskbar-v5",
          style: "Expressive Accent",
          name: "Barra de Tarefas Expressive Accent",
          description: "Container tonal com badge preenchido em destaque para o app em primeiro plano.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-icon" style="color:var(--text-muted);">' + SVGS.term + '</span><span class="zw1-icon" style="color:var(--text-muted);">' + SVGS.browser + '</span><span class="zw1-accent-icon-box">' + SVGS.code + '</span><span class="zw1-icon" style="color:var(--text-muted);">' + SVGS.music + '</span></div>'
        }
      ]
    },

    // 5. Mídia (Media)
    {
      id: "media",
      label: "Mídia",
      section: "center",
      slot: 1,
      popup: "Media",
      variations: [
        {
          variant: 1,
          id: "media-v1",
          style: "Glass Aurora",
          name: "Mídia Glass Aurora",
          description: "Player em vidro fosco com equalizador animado em aurora e controle de play.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-waves"><span class="zw1-wave-bar zw1-wave-bar-aurora zw1-wave-1"></span><span class="zw1-wave-bar zw1-wave-bar-aurora zw1-wave-2"></span><span class="zw1-wave-bar zw1-wave-bar-aurora zw1-wave-3"></span><span class="zw1-wave-bar zw1-wave-bar-aurora zw1-wave-4"></span></span><span class="zw1-text">Starboy — The Weeknd</span><span class="zw1-icon zw1-icon-accent">' + SVGS.pause + '</span></div>'
        },
        {
          variant: 2,
          id: "media-v2",
          style: "Minimal Flat",
          name: "Mídia Minimal Flat",
          description: "Título e artista em traço leve sem fundo com micro-ondas sonoras discretas.",
          html: '<div class="zw1-widget zw1-minimal"><span class="zw1-icon">' + SVGS.music + '</span><span class="zw1-text">Starboy — The Weeknd</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "media-v3",
          style: "Bento Pill",
          name: "Mídia Bento Pill",
          description: "Pílula com sub-chip para o botão play/pause e metadados da faixa em cápsula tátil.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-chip zw1-chip-accent">' + SVGS.play + '</span><span class="zw1-text">Starboy — The Weeknd</span></div>'
        },
        {
          variant: 4,
          id: "media-v4",
          style: "Compact Mono",
          name: "Mídia Compact Mono",
          description: "Telemetria de reprodução monospaçada com tag de estado e contador de tempo.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-mono-led zw1-mono-led-success"></span><span class="zw1-text-mono">PLAY: Weeknd - Starboy</span><span class="zw1-muted">03:12</span></div>'
        },
        {
          variant: 5,
          id: "media-v5",
          style: "Expressive Accent",
          name: "Mídia Expressive Accent",
          description: "Container tonal com botão de transporte vibrante e tipografia expressiva da faixa.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.pause + '</span><span class="zw1-text">Starboy</span><span class="zw1-muted">The Weeknd</span></div>'
        }
      ]
    },

    // 6. Notificações (Notifications)
    {
      id: "notifications",
      label: "Notificações",
      section: "center",
      slot: 1,
      popup: "Notifications",
      variations: [
        {
          variant: 1,
          id: "notifications-v1",
          style: "Glass Aurora",
          name: "Notificações Glass Aurora",
          description: "Sino com specular highlight e badge numérico flutuante em gradiente aurora.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon zw1-icon-accent">' + SVGS.bell + '</span><span class="zw1-text">Avisos</span><span class="zw1-badge zw1-badge-aurora">3</span></div>'
        },
        {
          variant: 2,
          id: "notifications-v2",
          style: "Minimal Flat",
          name: "Notificações Minimal Flat",
          description: "Ícone neutro em traço fino com micro-ponto de alerta em cor primária.",
          html: '<div class="zw1-widget zw1-minimal"><span class="zw1-icon" style="position:relative;">' + SVGS.bell + '<span style="position:absolute; top:-1px; right:-1px; width:4px; height:4px; border-radius:50%; background:var(--primary);"></span></span><span class="zw1-text">3 novas</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "notifications-v3",
          style: "Bento Pill",
          name: "Notificações Bento Pill",
          description: "Cápsula bento com chip elevado contendo o contador de notificações pendentes.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-icon">' + SVGS.bell + '</span><span class="zw1-chip zw1-chip-accent">3 alertas</span></div>'
        },
        {
          variant: 4,
          id: "notifications-v4",
          style: "Compact Mono",
          name: "Notificações Compact Mono",
          description: "Indicador técnico monospace com contagem digital de alertas e LED de status.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-mono-led zw1-mono-led-warn"></span><span class="zw1-text-mono">NOTIF [03]</span></div>'
        },
        {
          variant: 5,
          id: "notifications-v5",
          style: "Expressive Accent",
          name: "Notificações Expressive Accent",
          description: "Badge tonal com sino contrastante e contador de alta visibilidade.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.bell + '</span><span class="zw1-text">Notificações</span><span class="zw1-badge zw1-badge-accent">3</span></div>'
        }
      ]
    },

    // 7. Hora e Data (Clock)
    {
      id: "clock",
      label: "Hora e Data",
      section: "center",
      slot: 2,
      popup: "Calendar",
      variations: [
        {
          variant: 1,
          id: "clock-v1",
          style: "Glass Aurora",
          name: "Hora e Data Glass Aurora",
          description: "Hora monospace em vidro com specular suave e data em tom translúcido.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon zw1-icon-accent">' + SVGS.clock + '</span><span class="zw1-text-mono" style="font-weight:700;">14:32</span><span class="zw1-muted">Dom, 29 Nov</span></div>'
        },
        {
          variant: 2,
          id: "clock-v2",
          style: "Minimal Flat",
          name: "Hora e Data Minimal Flat",
          description: "Hora e data puras sem moldura, separadas por divisor hairline ultra-fino.",
          html: '<div class="zw1-widget zw1-minimal"><span class="zw1-text-mono" style="font-weight:600;">14:32</span><span class="zw1-muted">Dom, 29 Nov</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "clock-v3",
          style: "Bento Pill",
          name: "Hora e Data Bento Pill",
          description: "Cápsula bento com hora abrigada em sub-chip elevado e data na pílula externa.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-chip" style="font-family:var(--font-mono); font-weight:700;">14:32</span><span class="zw1-text" style="padding-right:6px;">Dom, 29 Nov</span></div>'
        },
        {
          variant: 4,
          id: "clock-v4",
          style: "Compact Mono",
          name: "Hora e Data Compact Mono",
          description: "Display digital industrial com segundos e data no formato técnico ISO.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-text-mono" style="font-weight:700; color:var(--primary);">14:32:00</span><span class="zw1-muted">|</span><span class="zw1-text-mono">2026-11-29</span></div>'
        },
        {
          variant: 5,
          id: "clock-v5",
          style: "Expressive Accent",
          name: "Hora e Data Expressive Accent",
          description: "Container vibrante com badge de calendário e dígitos de hora com peso visual.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.calendar + '</span><span class="zw1-text-mono" style="font-weight:700; font-size:13px;">14:32</span><span class="zw1-text">Dom, 29 Nov</span></div>'
        }
      ]
    },

    // 8. Pomodoro (Pomodoro)
    {
      id: "pomodoro",
      label: "Pomodoro",
      section: "center",
      slot: 2,
      popup: null,
      variations: [
        {
          variant: 1,
          id: "pomodoro-v1",
          style: "Glass Aurora",
          name: "Pomodoro Glass Aurora",
          description: "Contador regressivo com micro-barra de progresso em gradiente aurora.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon zw1-icon-accent">' + SVGS.pomodoro + '</span><span class="zw1-text-mono" style="font-weight:700;">24:15</span><span class="zw1-progress-bar"><span class="zw1-progress-fill zw1-progress-fill-aurora" style="width:75%;"></span></span></div>'
        },
        {
          variant: 2,
          id: "pomodoro-v2",
          style: "Minimal Flat",
          name: "Pomodoro Minimal Flat",
          description: "Timer plano minimalista com micro-dot de foco e tipografia limpa.",
          html: '<div class="zw1-widget zw1-minimal"><span class="zw1-icon">' + SVGS.pomodoro + '</span><span class="zw1-text">Foco</span><span class="zw1-text-mono" style="color:var(--primary); font-weight:600;">24:15</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "pomodoro-v3",
          style: "Bento Pill",
          name: "Pomodoro Bento Pill",
          description: "Pílula bento com tag de estado Foco e timer em sub-chips separados.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-chip zw1-chip-accent">Foco</span><span class="zw1-text-mono" style="font-weight:700;">24:15</span><span class="zw1-progress-bar" style="width:20px;"><span class="zw1-progress-fill" style="width:75%;"></span></span></div>'
        },
        {
          variant: 4,
          id: "pomodoro-v4",
          style: "Compact Mono",
          name: "Pomodoro Compact Mono",
          description: "Timer industrial com barra de caracteres de progresso e cantos retos de 4px.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-mono-led"></span><span class="zw1-text-mono">POMO 24:15</span><span class="zw1-muted">[|||·]</span></div>'
        },
        {
          variant: 5,
          id: "pomodoro-v5",
          style: "Expressive Accent",
          name: "Pomodoro Expressive Accent",
          description: "Container tonal com badge de timer preenchido e indicador de ciclo ativo.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.pomodoro + '</span><span class="zw1-text">Foco</span><span class="zw1-badge zw1-badge-accent" style="font-family:var(--font-mono);">24:15</span></div>'
        }
      ]
    },

    // 9. Clima (Weather)
    {
      id: "weather",
      label: "Clima",
      section: "center",
      slot: 3,
      popup: "Weather",
      variations: [
        {
          variant: 1,
          id: "weather-v1",
          style: "Glass Aurora",
          name: "Clima Glass Aurora",
          description: "Temperatura e ícone solar sobre vidro com aura calorosa e sensação térmica.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon zw1-icon-accent">' + SVGS.sun + '</span><span class="zw1-text-mono" style="font-weight:700;">26°C</span><span class="zw1-muted">Sens. 28°</span></div>'
        },
        {
          variant: 2,
          id: "weather-v2",
          style: "Minimal Flat",
          name: "Clima Minimal Flat",
          description: "Ícone em linha e temperatura direta com separador hairline para a condição.",
          html: '<div class="zw1-widget zw1-minimal"><span class="zw1-icon">' + SVGS.sun + '</span><span class="zw1-text-mono">26°C</span><span class="zw1-muted">Ensolarado</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "weather-v3",
          style: "Bento Pill",
          name: "Clima Bento Pill",
          description: "Cápsula com chip elevado para a temperatura e condição na borda da pílula.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-icon">' + SVGS.sun + '</span><span class="zw1-chip" style="font-family:var(--font-mono); font-weight:700;">26°C</span><span class="zw1-text" style="padding-right:6px;">Ensolarado</span></div>'
        },
        {
          variant: 4,
          id: "weather-v4",
          style: "Compact Mono",
          name: "Clima Compact Mono",
          description: "Telemetria meteorológica monospace com temperatura, umidade e pressão.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-text-mono">26°C</span><span class="zw1-muted">HUM:64%</span><span class="zw1-muted">1013hPa</span></div>'
        },
        {
          variant: 5,
          id: "weather-v5",
          style: "Expressive Accent",
          name: "Clima Expressive Accent",
          description: "Container tonal com badge meteorológico colorido e temperatura bem legível.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.sun + '</span><span class="zw1-text-mono" style="font-weight:700; font-size:13px;">26°C</span><span class="zw1-text">Sens. 28°</span></div>'
        }
      ]
    },

    // 10. Hub de Utilidades (Utility)
    {
      id: "utility",
      label: "Hub de Utilidades",
      section: "center",
      slot: 3,
      popup: "Utility",
      variations: [
        {
          variant: 1,
          id: "utility-v1",
          style: "Glass Aurora",
          name: "Hub de Utilidades Glass Aurora",
          description: "Atalho translúcido para ferramentas rápidas e IA com brilho specular e aurora.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon zw1-icon-accent">' + SVGS.spark + '</span><span class="zw1-text">Hub</span><span class="zw1-badge zw1-badge-aurora">IA</span></div>'
        },
        {
          variant: 2,
          id: "utility-v2",
          style: "Minimal Flat",
          name: "Hub de Utilidades Minimal Flat",
          description: "Ícones de captura, OCR e IA em traço direto com micro-espaçamento.",
          html: '<div class="zw1-widget zw1-minimal"><span class="zw1-icon">' + SVGS.scissors + '</span><span class="zw1-icon">' + SVGS.spark + '</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "utility-v3",
          style: "Bento Pill",
          name: "Hub de Utilidades Bento Pill",
          description: "Pílula bento com botões táteis dedicados para cada ação de utilidade.",
          html: '<div class="zw1-widget zw1-bento" style="padding:2px 6px;"><span class="zw1-chip" style="width:22px; padding:0;">' + SVGS.scissors + '</span><span class="zw1-chip zw1-chip-accent" style="width:22px; padding:0;">' + SVGS.spark + '</span><span class="zw1-text" style="font-size:11px; padding:0 4px;">Tools</span></div>'
        },
        {
          variant: 4,
          id: "utility-v4",
          style: "Compact Mono",
          name: "Hub de Utilidades Compact Mono",
          description: "Console de comandos rápidos com tags monospace de ferramentas e cantos 4px.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-muted">[SCR]</span><span class="zw1-mono-active">[IA]</span><span class="zw1-muted">[REC]</span></div>'
        },
        {
          variant: 5,
          id: "utility-v5",
          style: "Expressive Accent",
          name: "Hub de Utilidades Expressive Accent",
          description: "Container vibrante com botão de destaque primário para assistente de IA.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.spark + '</span><span class="zw1-text">Assistente IA</span><span class="zw1-badge zw1-badge-accent">Pronto</span></div>'
        }
      ]
    },

    // 11. Privacidade (Privacy)
    {
      id: "privacy",
      label: "Privacidade",
      section: "right",
      slot: 1,
      popup: null,
      variations: [
        {
          variant: 1,
          id: "privacy-v1",
          style: "Glass Aurora",
          name: "Privacidade Glass Aurora",
          description: "Indicadores de microfone e gravação com reflexo specular e pulso suave.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-priv-dot zw1-priv-mic"></span><span class="zw1-icon" style="color:var(--warning);">' + SVGS.mic + '</span><span class="zw1-priv-dot zw1-priv-screen"></span><span class="zw1-icon" style="color:var(--error);">' + SVGS.screen + '</span></div>'
        },
        {
          variant: 2,
          id: "privacy-v2",
          style: "Minimal Flat",
          name: "Privacidade Minimal Flat",
          description: "Micro-pontos coloridos diretos indicando microfone e tela ativos sem fundo.",
          html: '<div class="zw1-widget zw1-minimal" style="gap:5px;"><span class="zw1-priv-dot zw1-priv-mic"></span><span class="zw1-icon" style="color:var(--text-muted);">' + SVGS.mic + '</span><span class="zw1-priv-dot zw1-priv-screen"></span><span class="zw1-icon" style="color:var(--text-muted);">' + SVGS.screen + '</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "privacy-v3",
          style: "Bento Pill",
          name: "Privacidade Bento Pill",
          description: "Pílula bento com chips individuais elevados para cada permissão ativa.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-chip" style="color:var(--warning);">' + SVGS.mic + ' Mic</span><span class="zw1-chip" style="color:var(--error);">' + SVGS.screen + ' Rec</span></div>'
        },
        {
          variant: 4,
          id: "privacy-v4",
          style: "Compact Mono",
          name: "Privacidade Compact Mono",
          description: "Matriz de segurança técnica com status ON/OFF por dispositivo em fonte mono.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-text-mono" style="color:var(--warning);">MIC:ON</span><span class="zw1-muted">|</span><span class="zw1-text-mono" style="color:var(--error);">REC:ON</span></div>'
        },
        {
          variant: 5,
          id: "privacy-v5",
          style: "Expressive Accent",
          name: "Privacidade Expressive Accent",
          description: "Badges de alerta coloridos e chamativos para segurança e gravação ativas.",
          html: '<div class="zw1-widget zw1-accent" style="border-color:var(--warning);"><span class="zw1-accent-icon-box" style="background:var(--warning); color:var(--bg);">' + SVGS.mic + '</span><span class="zw1-text" style="font-weight:600;">Gravação Ativa</span></div>'
        }
      ]
    },

    // 12. KDE Connect (Phone)
    {
      id: "kdeconnect",
      label: "KDE Connect",
      section: "right",
      slot: 1,
      popup: "Phone",
      variations: [
        {
          variant: 1,
          id: "kdeconnect-v1",
          style: "Glass Aurora",
          name: "KDE Connect Glass Aurora",
          description: "Smartphone integrado com medidor de bateria e reflexo aurora no vidro.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon zw1-icon-accent">' + SVGS.phone + '</span><span class="zw1-text">Pixel 8</span><span class="zw1-text-mono zw1-badge zw1-badge-aurora">84%</span></div>'
        },
        {
          variant: 2,
          id: "kdeconnect-v2",
          style: "Minimal Flat",
          name: "KDE Connect Minimal Flat",
          description: "Ícone de telefone em traço fino com porcentagem de bateria e hairline.",
          html: '<div class="zw1-widget zw1-minimal"><span class="zw1-icon">' + SVGS.phone + '</span><span class="zw1-text-mono">84%</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "kdeconnect-v3",
          style: "Bento Pill",
          name: "KDE Connect Bento Pill",
          description: "Cápsula bento com nome do smartphone e chip elevado para nível de carga.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-icon">' + SVGS.phone + '</span><span class="zw1-text">Pixel 8</span><span class="zw1-chip" style="font-family:var(--font-mono); font-weight:700;">84%</span></div>'
        },
        {
          variant: 4,
          id: "kdeconnect-v4",
          style: "Compact Mono",
          name: "KDE Connect Compact Mono",
          description: "Status de telemetria do dispositivo móvel com carga em mono e cantos 4px.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-mono-led zw1-mono-led-success"></span><span class="zw1-text-mono">PHONE: 84%</span><span class="zw1-muted">[LINK]</span></div>'
        },
        {
          variant: 5,
          id: "kdeconnect-v5",
          style: "Expressive Accent",
          name: "KDE Connect Expressive Accent",
          description: "Container tonal com badge de smartphone primário e indicador de carga em destaque.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.phone + '</span><span class="zw1-text">Pixel 8</span><span class="zw1-badge zw1-badge-accent" style="font-family:var(--font-mono);">84%</span></div>'
        }
      ]
    },

    // 13. Bandeja (Tray)
    {
      id: "tray",
      label: "Bandeja",
      section: "right",
      slot: 1,
      popup: null,
      variations: [
        {
          variant: 1,
          id: "tray-v1",
          style: "Glass Aurora",
          name: "Bandeja Glass Aurora",
          description: "Agrupamento harmonioso de ícones da bandeja sobre vidro translúcido contínuo.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon" style="opacity:0.8;">' + SVGS.discord + '</span><span class="zw1-icon" style="opacity:0.8;">' + SVGS.obs + '</span><span class="zw1-icon" style="opacity:0.8;">' + SVGS.steam + '</span><span class="zw1-icon" style="opacity:0.8;">' + SVGS.telegram + '</span><span class="zw1-icon zw1-icon-accent">' + SVGS.chevronRight + '</span></div>'
        },
        {
          variant: 2,
          id: "tray-v2",
          style: "Minimal Flat",
          name: "Bandeja Minimal Flat",
          description: "Ícones de sistema alinhados diretamente na barra sem container de fundo.",
          html: '<div class="zw1-widget zw1-minimal" style="gap:7px;"><span class="zw1-icon">' + SVGS.discord + '</span><span class="zw1-icon">' + SVGS.obs + '</span><span class="zw1-icon">' + SVGS.steam + '</span><span class="zw1-icon">' + SVGS.telegram + '</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "tray-v3",
          style: "Bento Pill",
          name: "Bandeja Bento Pill",
          description: "Pílula bento contendo os ícones da bandeja com separadores táteis suaves.",
          html: '<div class="zw1-widget zw1-bento" style="padding:2px 8px;"><span class="zw1-icon">' + SVGS.discord + '</span><span class="zw1-icon">' + SVGS.obs + '</span><span class="zw1-icon">' + SVGS.steam + '</span><span class="zw1-icon">' + SVGS.telegram + '</span></div>'
        },
        {
          variant: 4,
          id: "tray-v4",
          style: "Compact Mono",
          name: "Bandeja Compact Mono",
          description: "Dock técnico com cantos retos de 4px e espaçamento milimétrico entre ícones.",
          html: '<div class="zw1-widget zw1-mono" style="gap:5px;"><span class="zw1-icon">' + SVGS.discord + '</span><span class="zw1-icon">' + SVGS.obs + '</span><span class="zw1-icon">' + SVGS.steam + '</span><span class="zw1-icon">' + SVGS.telegram + '</span><span class="zw1-muted">»</span></div>'
        },
        {
          variant: 5,
          id: "tray-v5",
          style: "Expressive Accent",
          name: "Bandeja Expressive Accent",
          description: "Container tonal unificado com moldura vibrante e chevron de expansão destacado.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-icon" style="color:var(--text);">' + SVGS.discord + '</span><span class="zw1-icon" style="color:var(--text);">' + SVGS.obs + '</span><span class="zw1-icon" style="color:var(--text);">' + SVGS.steam + '</span><span class="zw1-icon" style="color:var(--text);">' + SVGS.telegram + '</span><span class="zw1-accent-icon-box" style="width:16px; height:16px;">' + SVGS.chevronRight + '</span></div>'
        }
      ]
    },

    // 14. Dispositivos USB (USB)
    {
      id: "usb",
      label: "Dispositivos USB",
      section: "right",
      slot: 1,
      popup: "USB",
      variations: [
        {
          variant: 1,
          id: "usb-v1",
          style: "Glass Aurora",
          name: "Dispositivos USB Glass Aurora",
          description: "Ícone de drive removível com badge de unidades montadas e reflexo aurora.",
          html: '<div class="zw1-widget zw1-glass"><span class="zw1-icon zw1-icon-accent">' + SVGS.usb + '</span><span class="zw1-text">SanDisk</span><span class="zw1-badge zw1-badge-aurora">2</span></div>'
        },
        {
          variant: 2,
          id: "usb-v2",
          style: "Minimal Flat",
          name: "Dispositivos USB Minimal Flat",
          description: "Ícone USB minimalista com contagem numérica direta e hairline separator.",
          html: '<div class="zw1-widget zw1-minimal"><span class="zw1-icon">' + SVGS.usb + '</span><span class="zw1-text">2 drives</span><span class="zw1-hairline"></span></div>'
        },
        {
          variant: 3,
          id: "usb-v3",
          style: "Bento Pill",
          name: "Dispositivos USB Bento Pill",
          description: "Cápsula bento com ícone de pendrive e chip elevado informando mídias ativas.",
          html: '<div class="zw1-widget zw1-bento"><span class="zw1-icon">' + SVGS.usb + '</span><span class="zw1-chip">2 montados</span></div>'
        },
        {
          variant: 4,
          id: "usb-v4",
          style: "Compact Mono",
          name: "Dispositivos USB Compact Mono",
          description: "Monitor de periféricos de armazenamento com contagem e tag MNT em mono.",
          html: '<div class="zw1-widget zw1-mono"><span class="zw1-mono-led zw1-mono-led-success"></span><span class="zw1-text-mono">USB: 2 DEV</span><span class="zw1-muted">[MNT]</span></div>'
        },
        {
          variant: 5,
          id: "usb-v5",
          style: "Expressive Accent",
          name: "Dispositivos USB Expressive Accent",
          description: "Container tonal com badge USB primário e indicador chamativo de volume montado.",
          html: '<div class="zw1-widget zw1-accent"><span class="zw1-accent-icon-box">' + SVGS.usb + '</span><span class="zw1-text">2 Mídias</span><span class="zw1-badge zw1-badge-accent">Ativas</span></div>'
        }
      ]
    }
  ];

  // Adiciona os 14 widgets ao registro global do Showcase
  for (var i = 0; i < widgetsPart1.length; i++) {
    root.ZenithShowcase.widgets.push(widgetsPart1[i]);
  }
})();
