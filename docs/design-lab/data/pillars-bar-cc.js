/* Zenith Design Lab — Dados dos Pilares 1 (Barra) e 2 (Central de Controle)
 * Ícones inline Rounded 2.0px (SVG 24x24, round/round) — zero emoji, zero Nerd Font PUA.
 * Cores exclusivamente via CSS vars --z-* (Matte Velvet + Anti-VGA).
 */
(function () {
  "use strict";

  const ICON_PATHS = {
    wifi: "<path d='M2.8 8.8A15.2 15.2 0 0 1 21.2 8.8'/><path d='M6.2 12.6a10 10 0 0 1 11.6 0'/><path d='M9.6 16.4a4.6 4.6 0 0 1 4.8 0'/><circle cx='12' cy='19.5' r='1.1' fill='currentColor' stroke='none'/>",
    bluetooth: "<path d='M7 7l10 10-5 5V2l5 5L7 17'/>",
    volume: "<path d='M4 9.5h4l5-4v13l-5-4H4z'/><path d='M16.5 8.8a5 5 0 0 1 0 6.4'/><path d='M19.2 6.2a8.6 8.6 0 0 1 0 11.6'/>",
    battery: "<rect x='2.5' y='6.8' width='16.5' height='10.4' rx='2.2'/><path d='M21.5 10v4'/><rect x='5' y='9.3' width='10.2' height='5.4' rx='1' fill='currentColor' stroke='none'/>",
    power: "<path d='M12 3.2v8.2'/><path d='M7.2 6.4a7.6 7.6 0 1 0 9.6 0'/>",
    sun: "<circle cx='12' cy='12' r='4'/><path d='M12 2.8v2M12 19.2v2M4.8 4.8l1.5 1.5M17.7 17.7l1.5 1.5M2.8 12h2M19.2 12h2M4.8 19.2l1.5-1.5M17.7 6.3l1.5-1.5'/>",
    moon: "<path d='M20 14.2A8.2 8.2 0 1 1 9.8 4a6.4 6.4 0 0 0 10.2 10.2z'/>",
    bell: "<path d='M6 16.5V11a6 6 0 1 1 12 0v5.5l1.6 1.8H4.4z'/><path d='M9.8 20.4a2.4 2.4 0 0 0 4.4 0'/>",
    plane: "<path d='M17.8 19.2l-5.8-4.5-5.8 4.5 1.4-6.9L3 8l6.6-.7L12 2.2l2.4 5.1L21 8l-4.6 4.3z'/>",
    coffee: "<path d='M4 8.5h11.5v5.5a4.5 4.5 0 0 1-4.5 4.5H8.5A4.5 4.5 0 0 1 4 14z'/><path d='M15.5 10h2a2.5 2.5 0 0 1 0 5h-2'/><path d='M7.5 3.5v2.2M11.5 3.5v2.2'/>",
    camera: "<path d='M4 8.2h3.2L8.8 5.5h6.4l1.6 2.7H20a1.8 1.8 0 0 1 1.8 1.8v7.7a1.8 1.8 0 0 1-1.8 1.8H4a1.8 1.8 0 0 1-1.8-1.8V10A1.8 1.8 0 0 1 4 8.2z'/><circle cx='12' cy='13.6' r='3.1'/>",
    lock: "<rect x='4.8' y='10.5' width='14.4' height='10' rx='2.2'/><path d='M8 10.5V7.8a4 4 0 0 1 8 0v2.7'/>",
    settings: "<circle cx='12' cy='12' r='3'/><path d='M12 3v2M12 19v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M3 12h2M19 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4'/><circle cx='12' cy='12' r='6.6'/>",
    music: "<path d='M9.5 17.5V6.2l9.5-2v11.3'/><circle cx='6.8' cy='17.5' r='2.6'/><circle cx='16.3' cy='15.5' r='2.6'/>",
    play: "<path d='M7 5.2l11.5 6.8L7 18.8z' fill='currentColor' stroke='none'/>",
    pause: "<rect x='6.5' y='5' width='4' height='14' rx='1' fill='currentColor' stroke='none'/><rect x='13.5' y='5' width='4' height='14' rx='1' fill='currentColor' stroke='none'/>",
    prev: "<path d='M6 5v14'/><path d='M18.5 5.5L9 12l9.5 6.5z' fill='currentColor' stroke='none'/>",
    next: "<path d='M18 5v14'/><path d='M5.5 5.5L15 12l-9.5 6.5z' fill='currentColor' stroke='none'/>",
    chevron: "<path d='M9 6l6 6-6 6'/>",
    cloud: "<path d='M7 18.2h10.4a3.9 3.9 0 0 0 .8-7.7A5.6 5.6 0 0 0 7.4 9.2 4.5 4.5 0 0 0 7 18.2z'/>",
    cpu: "<rect x='6.5' y='6.5' width='11' height='11' rx='2'/><rect x='10' y='10' width='4' height='4' rx='0.6'/><path d='M9.5 3.2v3.3M14.5 3.2v3.3M9.5 17.5v3.3M14.5 17.5v3.3M3.2 9.5h3.3M3.2 14.5h3.3M17.5 9.5h3.3M17.5 14.5h3.3'/>",
    terminal: "<path d='M4.5 7l5.2 5-5.2 5'/><path d='M12 17h7.5'/>",
    globe: "<circle cx='12' cy='12' r='8.8'/><path d='M3.4 12h17.2'/><path d='M12 3.2a13 13 0 0 1 0 17.6M12 3.2a13 13 0 0 0 0 17.6'/>",
    folder: "<path d='M3.2 7.5a2 2 0 0 1 2-2h4.1l2 2.2h7.5a2 2 0 0 1 2 2v7.8a2 2 0 0 1-2 2H5.2a2 2 0 0 1-2-2z'/>",
    maximize: "<path d='M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5'/>",
    eye: "<path d='M2.8 12s3.5-6.2 9.2-6.2 9.2 6.2 9.2 6.2-3.5 6.2-9.2 6.2S2.8 12 2.8 12z'/><circle cx='12' cy='12' r='2.5'/>",
    zap: "<path d='M13.2 2.8L4.8 13.2h6.4l-.4 8L19.2 10.8h-6.4z'/>",
    shield: "<path d='M12 3.2l7.2 2.8v5.8c0 4.5-3.1 7.9-7.2 9-4.1-1.1-7.2-4.5-7.2-9V6z'/><path d='M9 12l2.1 2.1L15.4 9.8'/>",
    refresh: "<path d='M20 11a8 8 0 1 0-2.1 5.4'/><path d='M20 5.5V11h-5.5'/>",
    suspend: "<path d='M19.5 14A7.6 7.6 0 1 1 10 4.5a6 6 0 0 0 9.5 9.5z'/>",
    check: "<path d='M5 12.6l4.4 4.4L19 7.4'/>",
    edit: "<path d='M4 20h4.2L19.2 9a2.1 2.1 0 0 0-3-3L5.2 17z'/>",
    search: "<circle cx='11' cy='11' r='6.5'/><path d='M19.8 19.8l-4-4'/>",
    layers: "<path d='M12 3.4l8.8 4.4L12 12.2 3.2 7.8z'/><path d='M3.2 12.2L12 16.6l8.8-4.4'/><path d='M3.2 16.6L12 21l8.8-4.4'/>"
  };

  function icon(name, size) {
    const s = size || 14;
    const p = ICON_PATHS[name] || ICON_PATHS.settings;
    return `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${p}</svg>`;
  }

  function sextant(size) {
    const s = size || 15;
    return `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" aria-hidden="true">` +
      `<path d="M10.4 6.8L4.9 15.4M12 7.0V16.0M13.6 6.8L19.1 15.4" stroke="var(--z-text)" stroke-width="1.95" stroke-linecap="round"/>` +
      `<path d="M7.8 11.0Q12 13.0 16.2 11.0" stroke="var(--z-primary)" stroke-width="1.85" stroke-linecap="round"/>` +
      `<path d="M3.4 15.6A11.5 11.5 0 0 0 20.6 15.6" stroke="var(--z-primary)" stroke-width="1.9" stroke-linecap="round"/>` +
      `<path d="M4.1 14.4A11.2 11.2 0 0 0 19.9 14.4" stroke="var(--z-text)" stroke-width="2.05" stroke-linecap="round"/>` +
      `<circle cx="12" cy="18.5" r="3.0" fill="var(--z-surface)"/>` +
      `<circle cx="12" cy="18.5" r="1.85" fill="var(--z-text)"/>` +
      `<circle cx="12" cy="3.7" r="2.35" fill="var(--z-primary)"/>` +
      `</svg>`;
  }

  function earLeft() {
    return `<svg class="zb-wl-ear" viewBox="0 0 12 12" fill="currentColor" aria-hidden="true"><path d="M0 0 H12 V12 A12 12 0 0 0 0 0 Z"/></svg>`;
  }

  function earRight() {
    return `<svg class="zb-wl-ear" viewBox="0 0 12 12" fill="currentColor" aria-hidden="true"><path d="M0 0 H12 A12 12 0 0 0 0 12 Z"/></svg>`;
  }

  function desktopBackdropHint(text) {
    return `<div class="zdl-desktop-hint">` +
      `<div class="zdl-fake-window">${icon("terminal", 12)}<span>zenith-shell — nvim</span></div>` +
      `<span class="zdl-mono" style="opacity:0.7;">${text}</span>` +
      `</div>`;
  }

  const barItems = [
    {
      id: "bar_ios",
      refKey: "ios",
      refBadge: "iOS / macOS",
      title: "Menu Bar Limpa + Dynamic Island",
      tagline: "Faixa superior mínima de 28px com ilha central expansível ao clique para mídia ativa.",
      pros: [
        "Altura mínima preserva área vertical em 1366×768",
        "Mídia e alertas ficam vivos sem poluir os cantos"
      ],
      tradeoffs: [
        "Clique extra para ver controles completos de reprodução"
      ],
      html: `
        <div class="zb-stage">
          <div class="zb-ios-bar">
            <div class="zb-ios-left">
              ${sextant(15)}
              <span class="zb-ios-menu-item is-bold">zenith-shell</span>
              <span class="zb-ios-menu-item zdl-muted hide-sm">nvim</span>
              <div class="zb-ios-ws" aria-label="Workspaces">
                <span class="is-active">1</span><span>2</span><span>3</span><span>4</span>
              </div>
            </div>
            <div class="zb-ios-island-slot">
              <div class="zb-ios-island" data-island-expand="true" role="button" tabindex="0" aria-expanded="false" aria-label="Expandir Dynamic Island">
                <div class="zb-ios-island-compact">
                  <span style="color:var(--z-primary);">${icon("music", 12)}</span>
                  <strong>Clair de Lune</strong>
                  <span class="zb-eq" aria-hidden="true"><i></i><i></i><i></i></span>
                  <span class="zdl-mono zdl-muted">2:18</span>
                </div>
                <div class="zb-ios-island-detail">
                  <div class="zb-island-media-row">
                    <div style="display:flex;align-items:center;gap:9px;">
                      <div class="zb-island-art">${icon("music", 16)}</div>
                      <div>
                        <div style="font-size:12px;font-weight:700;">Clair de Lune</div>
                        <div class="zcc-sub">Claude Debussy · Suite bergamasque</div>
                      </div>
                    </div>
                    <div class="zb-island-controls">
                      <span class="zcc-icon-btn" style="width:24px;height:24px;">${icon("prev", 11)}</span>
                      <span class="zcc-icon-btn is-active" style="width:26px;height:26px;">${icon("pause", 11)}</span>
                      <span class="zcc-icon-btn" style="width:24px;height:24px;">${icon("next", 11)}</span>
                    </div>
                  </div>
                  <div class="zb-mini-prog"><span></span></div>
                </div>
              </div>
            </div>
            <div class="zb-ios-right">
              <span class="zdl-icon" title="Wi-Fi Zenith-5G">${icon("wifi", 13)}</span>
              <span class="zdl-icon" title="Volume 68%">${icon("volume", 13)}</span>
              <span class="zdl-icon" style="gap:4px;" title="Bateria 84%">${icon("battery", 14)}<span class="zdl-mono" style="font-size:10px;">84%</span></span>
              <span class="zdl-mono" style="font-weight:600;font-size:11px;">14:32</span>
              <span class="zdl-icon zdl-muted" title="Energia">${icon("power", 12)}</span>
            </div>
          </div>
          ${desktopBackdropHint("Clique na ilha central para expandir/recolher")}
        </div>`
    },
    {
      id: "bar_gnome",
      refKey: "gnome",
      refBadge: "GNOME Adwaita",
      title: "Top Bar Equilibrada + Pílula Unificada",
      tagline: "Relógio rigorosamente centralizado entre o indicador de atividades e um único bloco de sistema.",
      pros: [
        "Simetria absoluta: zero disputa visual entre widgets",
        "Um único alvo de clique para toda a bandeja de status"
      ],
      tradeoffs: [
        "Não mostra título da janela ativa nem mídia por padrão"
      ],
      html: `
        <div class="zb-stage">
          <div class="zb-gnome-bar">
            <div class="zb-gnome-left">
              <div class="zb-gnome-activities" title="Workspaces 1–4">
                ${sextant(13)}
                <span class="zb-gnome-dot is-active" aria-label="Workspace 1 ativa"></span>
                <span class="zb-gnome-dot" aria-label="Workspace 2"></span>
                <span class="zb-gnome-dot" aria-label="Workspace 3"></span>
                <span class="zb-gnome-dot" aria-label="Workspace 4"></span>
              </div>
              <span class="zdl-muted hide-sm" style="font-size:11px;">zenith-shell — nvim</span>
            </div>
            <div class="zb-gnome-clock">
              <span class="zdl-mono">24 dez  14:32</span>
              <span class="zb-notif-dot" title="3 notificações"></span>
            </div>
            <div class="zb-gnome-right">
              <span class="zdl-muted hide-sm" style="display:inline-flex;align-items:center;gap:4px;font-size:11px;">
                ${icon("music", 12)}<span>Clair de Lune</span>
              </span>
              <div class="zb-gnome-syspill">
                <span class="zdl-icon">${icon("wifi", 13)}</span>
                <span class="zdl-icon">${icon("volume", 13)}</span>
                <span class="zdl-icon" style="gap:4px;">${icon("battery", 14)}<span class="zdl-mono">84%</span></span>
                <span class="zdl-icon">${icon("power", 12)}</span>
              </div>
            </div>
          </div>
          ${desktopBackdropHint("Top bar 30px · centro matemático")}
        </div>`
    },
    {
      id: "bar_kde",
      refKey: "kde",
      refBadge: "KDE Plasma 6",
      title: "Barra Flutuante Inteligente",
      tagline: "Painel de 36px com pager e taskbar rotulada que cola automaticamente nas bordas ao maximizar.",
      pros: [
        "Rótulos de janela facilitam alternar apps rapidamente",
        "Transição flutuante ↔ maximizada evita desperdiçar pixels"
      ],
      tradeoffs: [
        "Mais alta que uma menu bar e visualmente mais carregada"
      ],
      html: `
        <div class="zb-stage">
          <div class="zb-kde-wrap">
            <div class="zb-kde-bar">
              <div class="zb-kde-left">
                ${sextant(16)}
                <div class="zb-kde-pager" aria-label="Pager 1 a 4">
                  <span class="is-active">1</span><span>2</span><span>3</span><span>4</span>
                </div>
                <div class="zb-kde-tasks">
                  <span class="zb-kde-task is-active">${icon("terminal", 12)}<span>zenith-shell — nvim</span></span>
                  <span class="zb-kde-task hide-sm">${icon("globe", 12)}<span>Firefox</span></span>
                  <span class="zb-kde-task hide-sm">${icon("folder", 12)}<span>Files</span></span>
                </div>
              </div>
              <div class="zb-kde-right">
                <button type="button" class="zb-action-chip" data-bar-maximize="true">
                  ${icon("maximize", 11)}<span>Simular Maximizada</span>
                </button>
                <span class="zdl-muted hide-sm" style="display:inline-flex;align-items:center;gap:4px;font-size:11px;">
                  ${icon("music", 12)}<span>Clair de Lune</span>
                </span>
                <span class="zb-wl-sep"></span>
                <span class="zdl-icon">${icon("wifi", 13)}</span>
                <span class="zdl-icon">${icon("volume", 13)}</span>
                <span class="zdl-icon" style="gap:3px;">${icon("battery", 13)}<span class="zdl-mono" style="font-size:10px;">84%</span></span>
                <div class="zb-kde-clock"><strong>14:32</strong><span>24 dez</span></div>
                <span class="zdl-icon zdl-muted">${icon("power", 12)}</span>
              </div>
            </div>
          </div>
          ${desktopBackdropHint("Teste o botão 'Simular Maximizada' acima")}
        </div>`
    },
    {
      id: "bar_windows",
      refKey: "windows",
      refBadge: "Windows 11 Fluent",
      title: "Faixa Calma com Centro de Ícones",
      tagline: "Clima leve à esquerda, workspaces/apps no centro com traço inferior e status agrupado à direita.",
      pros: [
        "Indicador de foco inferior é imediato e de baixo ruído",
        "Bloco único de conectividade + relógio 2 linhas dá leitura calma"
      ],
      tradeoffs: [
        "Ocupe 38px fixos se mantida no topo com janelas maximizadas"
      ],
      html: `
        <div class="zb-stage">
          <div class="zb-win-bar">
            <div class="zb-win-weather">
              <span style="color:var(--z-warning);">${icon("cloud", 15)}</span>
              <span class="zdl-mono" style="font-weight:700;">24°C</span>
              <span class="zdl-muted hide-sm">Parcialmente nublado</span>
            </div>
            <div class="zb-win-center">
              <span class="zb-win-btn" title="Launcher">${sextant(15)}</span>
              <span class="zb-win-btn is-active" title="Workspace 1 · nvim">${icon("terminal", 14)}<span class="hide-sm">1</span></span>
              <span class="zb-win-btn" title="Workspace 2 · Firefox">${icon("globe", 14)}<span class="hide-sm">2</span></span>
              <span class="zb-win-btn" title="Workspace 3 · Files">${icon("folder", 14)}<span class="hide-sm">3</span></span>
              <span class="zb-win-btn" title="Workspace 4 · Mídia">${icon("music", 14)}<span class="hide-sm">4</span></span>
            </div>
            <div class="zb-win-right">
              <div class="zb-win-cluster">
                <span class="zdl-icon">${icon("wifi", 13)}</span>
                <span class="zdl-icon">${icon("volume", 13)}</span>
                <span class="zdl-icon" style="gap:3px;">${icon("battery", 13)}<span class="zdl-mono" style="font-size:10px;">84%</span></span>
              </div>
              <div class="zb-kde-clock"><strong>14:32</strong><span>24/12</span></div>
              <span class="zb-win-badge" title="3 notificações">3</span>
              <span class="zdl-icon zdl-muted">${icon("power", 12)}</span>
            </div>
          </div>
          ${desktopBackdropHint("Foco central · relógio 2 linhas + contador")}
        </div>`
    },
    {
      id: "bar_wayland",
      refKey: "wayland",
      refBadge: "Wayland Shells",
      title: "3 Notches Côncavos (Caelestia / Noctalia)",
      tagline: "Três ilhas moldadas à borda superior com orelhas côncavas, dots expansíveis e micro-telemetria.",
      pros: [
        "Assinatura autoral forte que valoriza o emblema Sextante",
        "Mostra CPU/RAM, mídia e janela ativa sem peso contínuo"
      ],
      tradeoffs: [
        "Exige atenção a cantos côncavos em telas de baixa densidade"
      ],
      html: `
        <div class="zb-stage">
          <div class="zb-wl-bar">
            <div class="zb-wl-notch-group">
              ${earLeft()}
              <div class="zb-wl-island">
                ${sextant(15)}
                <span class="zb-wl-sep"></span>
                <div class="zb-wl-dots" aria-label="Workspaces 1–4">
                  <span class="zb-wl-dot is-active" title="Workspace 1"></span>
                  <span class="zb-wl-dot is-occupied" title="Workspace 2"></span>
                  <span class="zb-wl-dot" title="Workspace 3"></span>
                  <span class="zb-wl-dot" title="Workspace 4"></span>
                </div>
              </div>
              ${earRight()}
            </div>
            <div class="zb-wl-notch-group">
              ${earLeft()}
              <div class="zb-wl-island">
                <span class="zdl-muted hide-sm" style="max-width:150px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">zenith-shell — nvim</span>
                <span class="zb-wl-sep hide-sm"></span>
                <strong class="zdl-mono" style="font-size:12px;">14:32</strong>
                <span class="zb-wl-sep hide-sm"></span>
                <span class="hide-sm" style="display:inline-flex;align-items:center;gap:4px;color:var(--z-primary);">
                  ${icon("music", 12)}<span style="color:var(--z-text);">Clair de Lune</span>
                </span>
              </div>
              ${earRight()}
            </div>
            <div class="zb-wl-notch-group">
              ${earLeft()}
              <div class="zb-wl-island">
                <span class="zb-wl-metric hide-sm">${icon("cpu", 11)}<strong>18%</strong></span>
                <span class="zb-wl-metric hide-sm">RAM <strong>6.2G</strong></span>
                <span class="zb-wl-sep hide-sm"></span>
                <span class="zdl-icon">${icon("wifi", 13)}</span>
                <span class="zdl-icon">${icon("volume", 13)}</span>
                <span class="zdl-icon" style="gap:3px;">${icon("battery", 13)}<span class="zdl-mono" style="font-size:10px;">84%</span></span>
                <span class="zdl-icon" style="color:var(--z-error);">${icon("power", 12)}</span>
              </div>
              ${earRight()}
            </div>
          </div>
          ${desktopBackdropHint("Notches independentes · cantos côncavos SVG")}
        </div>`
    }
  ];

  const ccItems = [
    {
      id: "cc_ios",
      refKey: "ios",
      refBadge: "iOS / macOS",
      title: "Bento Assimétrico + Sliders em Cápsula",
      tagline: "Bloco 2×2 de conectividade ao lado da mídia, barras táteis largas e tiles rápidos na base.",
      pros: [
        "Alvos grandes fáceis de acertar sem olhar com atenção",
        "Hierarquia imediata entre rádio, mídia e ajustes rápidos"
      ],
      tradeoffs: [
        "Menos espaço para listas inline detalhadas de redes Wi-Fi"
      ],
      html: `
        <div class="zcc" aria-label="Control Center estilo iOS/macOS">
          <div class="zcc-ios-top">
            <div class="zcc-ios-bento">
              <button type="button" class="zcc-ios-round is-active" data-toggle-active="true" aria-pressed="true">
                ${icon("wifi", 16)}<span>Wi-Fi</span>
              </button>
              <button type="button" class="zcc-ios-round is-active" data-toggle-active="true" aria-pressed="true">
                ${icon("bluetooth", 16)}<span>BT</span>
              </button>
              <button type="button" class="zcc-ios-round" data-toggle-active="true" aria-pressed="false">
                ${icon("plane", 16)}<span>Avião</span>
              </button>
              <button type="button" class="zcc-ios-round" data-toggle-active="true" aria-pressed="false">
                ${icon("moon", 16)}<span>DND</span>
              </button>
            </div>
            <div class="zcc-ios-media">
              <div style="display:flex;align-items:center;gap:8px;">
                <div class="zcc-ios-cover">${icon("music", 16)}</div>
                <div style="min-width:0;">
                  <div style="font-size:12px;font-weight:700;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">Clair de Lune</div>
                  <div class="zcc-sub">Debussy</div>
                </div>
              </div>
              <div style="display:flex;justify-content:space-between;align-items:center;gap:6px;">
                <button type="button" class="zcc-icon-btn" style="width:28px;height:28px;">${icon("prev", 12)}</button>
                <button type="button" class="zcc-icon-btn is-active" style="width:32px;height:32px;" data-toggle-active="true">${icon("pause", 13)}</button>
                <button type="button" class="zcc-icon-btn" style="width:28px;height:28px;">${icon("next", 12)}</button>
              </div>
            </div>
          </div>

          <div class="zcc-capsule-slider" style="--val:74%;">
            <span class="zcc-capsule-fill"></span>
            <span class="zdl-icon">${icon("sun", 15)}</span>
            <input type="range" class="zcc-range" min="0" max="100" value="74" data-slider-fill="true" aria-label="Brilho" />
            <span class="zdl-mono" style="font-size:10px;width:30px;text-align:right;" data-slider-value="true">74%</span>
          </div>

          <div class="zcc-capsule-slider" style="--val:62%;">
            <span class="zcc-capsule-fill"></span>
            <span class="zdl-icon">${icon("volume", 15)}</span>
            <input type="range" class="zcc-range" min="0" max="100" value="62" data-slider-fill="true" aria-label="Volume" />
            <span class="zdl-mono" style="font-size:10px;width:30px;text-align:right;" data-slider-value="true">62%</span>
          </div>

          <div class="zcc-ios-tiles">
            <button type="button" class="zcc-toggle zcc-ios-tile" data-toggle-active="true" aria-pressed="false">
              ${icon("coffee", 16)}<span>Cafeína</span>
            </button>
            <button type="button" class="zcc-toggle zcc-ios-tile" data-toggle-active="true" aria-pressed="false">
              ${icon("camera", 16)}<span>Captura</span>
            </button>
            <button type="button" class="zcc-toggle zcc-ios-tile" data-toggle-active="true" aria-pressed="false">
              ${icon("lock", 16)}<span>Bloquear</span>
            </button>
            <button type="button" class="zcc-toggle zcc-ios-tile" data-toggle-active="true" aria-pressed="false">
              ${icon("power", 16)}<span>Energia</span>
            </button>
          </div>
        </div>`
    },
    {
      id: "cc_gnome",
      refKey: "gnome",
      refBadge: "GNOME Adwaita",
      title: "Quick Settings + Gaveta Inline",
      tagline: "Pílulas split com seta '>' que expandem redes Wi-Fi e dispositivos Bluetooth sem abrir outro popup.",
      pros: [
        "Fluxo sem troca de janela para trocar rede ou fone",
        "Visual arejado com ótima separação de ações de sistema"
      ],
      tradeoffs: [
        "Altura cresce bastante quando uma gaveta é expandida"
      ],
      html: `
        <div class="zcc" aria-label="Control Center estilo GNOME Quick Settings">
          <div class="zcc-gnome-head">
            <span class="zcc-bat-pill">${icon("battery", 15)}<span class="zdl-mono">84%</span><span class="zcc-sub">4h 20m</span></span>
            <div style="display:flex;align-items:center;gap:6px;">
              <button type="button" class="zcc-icon-btn" title="Captura">${icon("camera", 14)}</button>
              <button type="button" class="zcc-icon-btn" title="Configurações">${icon("settings", 14)}</button>
              <button type="button" class="zcc-icon-btn" title="Bloquear">${icon("lock", 14)}</button>
              <button type="button" class="zcc-icon-btn" title="Energia">${icon("power", 14)}</button>
            </div>
          </div>

          <div class="zcc-slider-row" style="--val:68%;">
            <span class="zdl-icon zdl-muted">${icon("volume", 15)}</span>
            <input type="range" class="zcc-range" min="0" max="100" value="68" data-slider-fill="true" aria-label="Volume" />
            <span class="zdl-mono zcc-sub" style="width:28px;text-align:right;" data-slider-value="true">68%</span>
          </div>

          <div class="zcc-slider-row" style="--val:78%;">
            <span class="zdl-icon zdl-muted">${icon("sun", 15)}</span>
            <input type="range" class="zcc-range" min="0" max="100" value="78" data-slider-fill="true" aria-label="Brilho" />
            <span class="zdl-mono zcc-sub" style="width:28px;text-align:right;" data-slider-value="true">78%</span>
          </div>

          <div class="zcc-gnome-grid">
            <div class="zcc-split-pill">
              <button type="button" class="zcc-split-main is-active" data-toggle-active="true" aria-pressed="true">
                ${icon("wifi", 15)}<span><strong>Wi-Fi</strong><span class="zcc-sub">Zenith-5G</span></span>
              </button>
              <button type="button" class="zcc-split-arrow" data-drawer-target="gnome-wifi-drawer" aria-expanded="false" aria-label="Listar redes Wi-Fi">
                ${icon("chevron", 13)}
              </button>
            </div>
            <div class="zcc-split-pill">
              <button type="button" class="zcc-split-main is-active" data-toggle-active="true" aria-pressed="true">
                ${icon("bluetooth", 15)}<span><strong>Bluetooth</strong><span class="zcc-sub">WH-1000XM5</span></span>
              </button>
              <button type="button" class="zcc-split-arrow" data-drawer-target="gnome-bt-drawer" aria-expanded="false" aria-label="Listar dispositivos Bluetooth">
                ${icon("chevron", 13)}
              </button>
            </div>
            <button type="button" class="zcc-toggle" style="border-radius:999px;padding:9px 12px;display:flex;align-items:center;gap:8px;font-size:11px;font-weight:600;" data-toggle-active="true" aria-pressed="false">
              ${icon("moon", 15)}<span>Não perturbe</span>
            </button>
            <button type="button" class="zcc-toggle is-active" style="border-radius:999px;padding:9px 12px;display:flex;align-items:center;gap:8px;font-size:11px;font-weight:600;" data-toggle-active="true" aria-pressed="true">
              ${icon("zap", 15)}<span>Equilibrado</span>
            </button>
          </div>

          <div class="zcc-drawer" id="gnome-wifi-drawer" hidden>
            <div style="display:flex;justify-content:space-between;align-items:center;font-size:11px;font-weight:700;padding:0 2px;">
              <span>Redes Wi-Fi próximas</span><span class="zcc-sub">3 redes</span>
            </div>
            <button type="button" class="zcc-drawer-item is-active" data-toggle-active="true">
              <span style="display:inline-flex;align-items:center;gap:7px;">${icon("wifi", 13)}Zenith-5G</span>
              <span class="zdl-mono" style="font-size:10px;">Conectado</span>
            </button>
            <button type="button" class="zcc-drawer-item" data-toggle-active="true">
              <span style="display:inline-flex;align-items:center;gap:7px;">${icon("wifi", 13)}Lab-Office</span>
              <span class="zdl-mono zcc-sub">72%</span>
            </button>
            <button type="button" class="zcc-drawer-item" data-toggle-active="true">
              <span style="display:inline-flex;align-items:center;gap:7px;">${icon("wifi", 13)}Visitantes</span>
              <span class="zdl-mono zcc-sub">48%</span>
            </button>
          </div>

          <div class="zcc-drawer" id="gnome-bt-drawer" hidden>
            <div style="display:flex;justify-content:space-between;align-items:center;font-size:11px;font-weight:700;padding:0 2px;">
              <span>Dispositivos Bluetooth</span><span class="zcc-sub">2 pareados</span>
            </div>
            <button type="button" class="zcc-drawer-item is-active" data-toggle-active="true">
              <span style="display:inline-flex;align-items:center;gap:7px;">${icon("bluetooth", 13)}WH-1000XM5</span>
              <span class="zdl-mono" style="font-size:10px;">88%</span>
            </button>
            <button type="button" class="zcc-drawer-item" data-toggle-active="true">
              <span style="display:inline-flex;align-items:center;gap:7px;">${icon("bluetooth", 13)}Keychron K2</span>
              <span class="zdl-mono zcc-sub">Desconect.</span>
            </button>
          </div>
        </div>`
    },
    {
      id: "cc_kde",
      refKey: "kde",
      refBadge: "KDE Plasma 6",
      title: "Painel Denso com Abas de Subsistema",
      tagline: "Alterna entre Controles, Áudio por app e Rede com telemetria real e rodapé completo de sessão.",
      pros: [
        "Concentra telemetria, mixer e Wi-Fi num único container compacto",
        "Abas mantêm a altura previsível em 1366×768"
      ],
      tradeoffs: [
        "Densidade maior exige leitura mais atenta que o Bento iOS"
      ],
      html: `
        <div class="zcc" aria-label="Control Center estilo KDE Plasma 6">
          <div class="zcc-subtabs" role="tablist">
            <button type="button" class="zcc-subtab is-active" data-subtab="kde-controls" role="tab" aria-selected="true">Controles</button>
            <button type="button" class="zcc-subtab" data-subtab="kde-audio" role="tab" aria-selected="false">Áudio</button>
            <button type="button" class="zcc-subtab" data-subtab="kde-net" role="tab" aria-selected="false">Rede</button>
          </div>

          <div data-subpanel="kde-controls" style="display:flex;flex-direction:column;gap:9px;">
            <div class="zcc-meter-grid">
              <div class="zcc-meter-card">
                <span class="zcc-sub">CPU</span>
                <strong class="zdl-mono" style="font-size:14px;">18%</strong>
                <div class="zcc-meter-bar"><span style="width:18%;"></span></div>
              </div>
              <div class="zcc-meter-card">
                <span class="zcc-sub">RAM</span>
                <strong class="zdl-mono" style="font-size:14px;">6.2G</strong>
                <div class="zcc-meter-bar"><span style="width:42%;"></span></div>
              </div>
              <div class="zcc-meter-card">
                <span class="zcc-sub">Temp</span>
                <strong class="zdl-mono" style="font-size:14px;">46°C</strong>
                <div class="zcc-meter-bar"><span style="width:46%;"></span></div>
              </div>
            </div>
            <div style="display:grid;grid-template-columns:1fr 1fr;gap:7px;">
              <button type="button" class="zcc-toggle is-active" style="border-radius:10px;padding:8px 10px;display:flex;align-items:center;gap:7px;font-size:11px;font-weight:600;" data-toggle-active="true">
                ${icon("wifi", 14)}<span>Zenith-5G</span>
              </button>
              <button type="button" class="zcc-toggle is-active" style="border-radius:10px;padding:8px 10px;display:flex;align-items:center;gap:7px;font-size:11px;font-weight:600;" data-toggle-active="true">
                ${icon("bluetooth", 14)}<span>Bluetooth</span>
              </button>
              <button type="button" class="zcc-toggle" style="border-radius:10px;padding:8px 10px;display:flex;align-items:center;gap:7px;font-size:11px;font-weight:600;" data-toggle-active="true">
                ${icon("coffee", 14)}<span>Sem dormir</span>
              </button>
              <button type="button" class="zcc-toggle" style="border-radius:10px;padding:8px 10px;display:flex;align-items:center;gap:7px;font-size:11px;font-weight:600;" data-toggle-active="true">
                ${icon("shield", 14)}<span>Modo foco</span>
              </button>
            </div>
            <div class="zcc-slider-row" style="--val:70%;">
              <span class="zdl-icon zdl-muted">${icon("sun", 14)}</span>
              <input type="range" class="zcc-range" min="0" max="100" value="70" data-slider-fill="true" aria-label="Brilho" />
              <span class="zdl-mono zcc-sub" style="width:28px;text-align:right;" data-slider-value="true">70%</span>
            </div>
          </div>

          <div data-subpanel="kde-audio" hidden style="display:flex;flex-direction:column;gap:8px;">
            <div class="zcc-app-row" style="--val:64%;">
              <div style="display:flex;justify-content:space-between;font-size:11px;font-weight:600;">
                <span style="display:inline-flex;align-items:center;gap:6px;">${icon("volume", 13)}PipeWire · Fone XM5</span>
                <span class="zdl-mono" data-slider-value="true">64%</span>
              </div>
              <input type="range" class="zcc-range" min="0" max="100" value="64" data-slider-fill="true" aria-label="Volume master" />
            </div>
            <div class="zcc-app-row" style="--val:82%;">
              <div style="display:flex;justify-content:space-between;font-size:11px;">
                <span style="display:inline-flex;align-items:center;gap:6px;">${icon("music", 13)}Clair de Lune</span>
                <span class="zdl-mono zcc-sub" data-slider-value="true">82%</span>
              </div>
              <input type="range" class="zcc-range" min="0" max="100" value="82" data-slider-fill="true" aria-label="Volume música" />
            </div>
            <div class="zcc-app-row" style="--val:45%;">
              <div style="display:flex;justify-content:space-between;font-size:11px;">
                <span style="display:inline-flex;align-items:center;gap:6px;">${icon("globe", 13)}Firefox</span>
                <span class="zdl-mono zcc-sub" data-slider-value="true">45%</span>
              </div>
              <input type="range" class="zcc-range" min="0" max="100" value="45" data-slider-fill="true" aria-label="Volume Firefox" />
            </div>
          </div>

          <div data-subpanel="kde-net" hidden style="display:flex;flex-direction:column;gap:7px;">
            <button type="button" class="zcc-drawer-item is-active" data-toggle-active="true">
              <span style="display:inline-flex;align-items:center;gap:7px;">${icon("wifi", 13)}Zenith-5G</span>
              <span class="zdl-mono" style="font-size:10px;">92% · 5 GHz</span>
            </button>
            <button type="button" class="zcc-drawer-item" data-toggle-active="true">
              <span style="display:inline-flex;align-items:center;gap:7px;">${icon("wifi", 13)}Lab-Office</span>
              <span class="zdl-mono zcc-sub">71% · 2.4 GHz</span>
            </button>
            <button type="button" class="zcc-drawer-item" data-toggle-active="true">
              <span style="display:inline-flex;align-items:center;gap:7px;">${icon("shield", 13)}Tailscale</span>
              <span class="zdl-mono zcc-sub">Ativo</span>
            </button>
          </div>

          <div class="zcc-session-foot">
            <button type="button" class="zcc-session-btn">${icon("lock", 13)}<span>Bloquear</span></button>
            <button type="button" class="zcc-session-btn">${icon("suspend", 13)}<span>Suspender</span></button>
            <button type="button" class="zcc-session-btn">${icon("refresh", 13)}<span>Reiniciar</span></button>
            <button type="button" class="zcc-session-btn" style="color:var(--z-error);">${icon("power", 13)}<span>Desligar</span></button>
          </div>
        </div>`
    },
    {
      id: "cc_windows",
      refKey: "windows",
      refBadge: "Windows 11 Fluent",
      title: "Grade Simétrica 3×2 + Sliders Limpos",
      tagline: "Seis tiles táteis uniformes, controles de brilho/volume na base e rodapé discreto de bateria.",
      pros: [
        "Extremamente previsível e rápido de escanear",
        "Menor altura fixa entre as 5 referências"
      ],
      tradeoffs: [
        "Não inclui player de mídia nem telemetria inline"
      ],
      html: `
        <div class="zcc" aria-label="Control Center estilo Windows 11 Fluent">
          <div class="zcc-win-grid">
            <button type="button" class="zcc-toggle zcc-win-tile is-active" data-toggle-active="true" aria-pressed="true">
              ${icon("wifi", 16)}<span>Wi-Fi</span>
            </button>
            <button type="button" class="zcc-toggle zcc-win-tile is-active" data-toggle-active="true" aria-pressed="true">
              ${icon("bluetooth", 16)}<span>Bluetooth</span>
            </button>
            <button type="button" class="zcc-toggle zcc-win-tile" data-toggle-active="true" aria-pressed="false">
              ${icon("plane", 16)}<span>Avião</span>
            </button>
            <button type="button" class="zcc-toggle zcc-win-tile" data-toggle-active="true" aria-pressed="false">
              ${icon("zap", 16)}<span>Economia</span>
            </button>
            <button type="button" class="zcc-toggle zcc-win-tile is-active" data-toggle-active="true" aria-pressed="true">
              ${icon("eye", 16)}<span>Luz noturna</span>
            </button>
            <button type="button" class="zcc-toggle zcc-win-tile" data-toggle-active="true" aria-pressed="false">
              ${icon("moon", 16)}<span>Foco</span>
            </button>
          </div>

          <div style="display:flex;flex-direction:column;gap:10px;padding:6px 2px 2px;">
            <div class="zcc-slider-row" style="--val:76%;">
              <span class="zdl-icon zdl-muted">${icon("sun", 15)}</span>
              <input type="range" class="zcc-range" min="0" max="100" value="76" data-slider-fill="true" aria-label="Brilho" />
              <span class="zdl-mono zcc-sub" style="width:28px;text-align:right;" data-slider-value="true">76%</span>
            </div>
            <div class="zcc-slider-row" style="--val:58%;">
              <span class="zdl-icon zdl-muted">${icon("volume", 15)}</span>
              <input type="range" class="zcc-range" min="0" max="100" value="58" data-slider-fill="true" aria-label="Volume" />
              <span class="zdl-mono zcc-sub" style="width:28px;text-align:right;" data-slider-value="true">58%</span>
            </div>
          </div>

          <div class="zcc-win-foot">
            <span style="display:inline-flex;align-items:center;gap:6px;font-size:11px;font-weight:600;">
              ${icon("battery", 15)}<span class="zdl-mono">84%</span>
            </span>
            <div style="display:flex;align-items:center;gap:6px;">
              <button type="button" class="zcc-icon-btn" style="width:28px;height:28px;" title="Editar tiles">${icon("edit", 13)}</button>
              <button type="button" class="zcc-icon-btn" style="width:28px;height:28px;" title="Configurações">${icon("settings", 13)}</button>
              <button type="button" class="zcc-icon-btn" style="width:28px;height:28px;color:var(--z-error);" title="Energia">${icon("power", 13)}</button>
            </div>
          </div>
        </div>`
    },
    {
      id: "cc_wayland",
      refKey: "wayland",
      refBadge: "Wayland Shells",
      title: "Dashboard Híbrido (Perfil + Mídia + Clima)",
      tagline: "Cabeçalho de sessão, card largo de mídia com progresso, toggles 2×2, sliders e faixa clima/sistema.",
      pros: [
        "Sensação de hub completo característico das shells Wayland modernas",
        "Valoriza a identidade visual Matte Velvet com degraus de superfície"
      ],
      tradeoffs: [
        "Painel mais alto — precisa respeitar margens confortáveis em 768px"
      ],
      html: `
        <div class="zcc" aria-label="Control Center estilo Wayland Dashboard">
          <div class="zcc-wl-profile">
            <div style="display:flex;align-items:center;gap:9px;">
              <span class="zdl-emblem" style="width:32px;height:32px;">${sextant(18)}</span>
              <div>
                <div style="font-size:12px;font-weight:700;">zenith@nixos</div>
                <div class="zcc-sub zdl-mono">up 4h 12m · Hyprland</div>
              </div>
            </div>
            <div style="display:flex;align-items:center;gap:5px;">
              <button type="button" class="zcc-icon-btn" style="width:29px;height:29px;" title="Bloquear">${icon("lock", 13)}</button>
              <button type="button" class="zcc-icon-btn" style="width:29px;height:29px;color:var(--z-error);" title="Energia">${icon("power", 13)}</button>
            </div>
          </div>

          <div class="zcc-wl-media">
            <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;">
              <div style="display:flex;align-items:center;gap:9px;min-width:0;">
                <div class="zcc-ios-cover">${icon("music", 16)}</div>
                <div style="min-width:0;">
                  <div style="font-size:12px;font-weight:700;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">Clair de Lune</div>
                  <div class="zcc-sub">Claude Debussy</div>
                </div>
              </div>
              <div style="display:flex;align-items:center;gap:5px;">
                <button type="button" class="zcc-icon-btn" style="width:26px;height:26px;">${icon("prev", 11)}</button>
                <button type="button" class="zcc-icon-btn is-active" style="width:28px;height:28px;" data-toggle-active="true">${icon("pause", 11)}</button>
                <button type="button" class="zcc-icon-btn" style="width:26px;height:26px;">${icon("next", 11)}</button>
              </div>
            </div>
            <div class="zb-mini-prog"><span style="width:56%;"></span></div>
          </div>

          <div class="zcc-gnome-grid">
            <button type="button" class="zcc-toggle is-active" style="border-radius:12px;padding:9px 10px;display:flex;align-items:center;gap:8px;text-align:left;" data-toggle-active="true" aria-pressed="true">
              ${icon("wifi", 15)}<span style="display:flex;flex-direction:column;"><strong style="font-size:11px;">Wi-Fi</strong><span class="zcc-sub">Zenith-5G</span></span>
            </button>
            <button type="button" class="zcc-toggle is-active" style="border-radius:12px;padding:9px 10px;display:flex;align-items:center;gap:8px;text-align:left;" data-toggle-active="true" aria-pressed="true">
              ${icon("bluetooth", 15)}<span style="display:flex;flex-direction:column;"><strong style="font-size:11px;">Bluetooth</strong><span class="zcc-sub">WH-1000XM5</span></span>
            </button>
            <button type="button" class="zcc-toggle" style="border-radius:12px;padding:9px 10px;display:flex;align-items:center;gap:8px;text-align:left;" data-toggle-active="true" aria-pressed="false">
              ${icon("coffee", 15)}<span style="display:flex;flex-direction:column;"><strong style="font-size:11px;">Cafeína</strong><span class="zcc-sub">Desligado</span></span>
            </button>
            <button type="button" class="zcc-toggle" style="border-radius:12px;padding:9px 10px;display:flex;align-items:center;gap:8px;text-align:left;" data-toggle-active="true" aria-pressed="false">
              ${icon("moon", 15)}<span style="display:flex;flex-direction:column;"><strong style="font-size:11px;">DND</strong><span class="zcc-sub">Silêncio</span></span>
            </button>
          </div>

          <div style="display:flex;flex-direction:column;gap:8px;">
            <div class="zcc-slider-row" style="--val:74%;">
              <span class="zdl-icon zdl-muted">${icon("sun", 14)}</span>
              <input type="range" class="zcc-range" min="0" max="100" value="74" data-slider-fill="true" aria-label="Brilho" />
              <span class="zdl-mono zcc-sub" style="width:28px;text-align:right;" data-slider-value="true">74%</span>
            </div>
            <div class="zcc-slider-row" style="--val:64%;">
              <span class="zdl-icon zdl-muted">${icon("volume", 14)}</span>
              <input type="range" class="zcc-range" min="0" max="100" value="64" data-slider-fill="true" aria-label="Volume" />
              <span class="zdl-mono zcc-sub" style="width:28px;text-align:right;" data-slider-value="true">64%</span>
            </div>
          </div>

          <div class="zcc-wl-weather-strip">
            <span style="display:inline-flex;align-items:center;gap:6px;">
              <span style="color:var(--z-warning);">${icon("cloud", 14)}</span>
              <strong class="zdl-mono">24°C</strong>
              <span class="zcc-sub">Nublado</span>
            </span>
            <span class="zdl-mono zcc-sub">CPU 18% · RAM 6.2G · 46°C</span>
          </div>
        </div>`
    }
  ];

  window.ZENITH_LAB_DATA = Object.assign(window.ZENITH_LAB_DATA || {}, {
    bar: barItems,
    control_center: ccItems
  });
})();
