/**
 * Zenith-Shell Design Showcase — Popups Part 1
 * Contém 5 variações de design completas para os 10 primeiros popups da barra.
 * Popups: Audio, Battery, Bluetooth, Calendar, Clipboard, ControlCenter, ErrorLog, Expose, Media, Network.
 */
(function () {
  var root = typeof window !== 'undefined' ? window : (typeof global !== 'undefined' ? (global.window || global) : this);
  root.ZenithShowcase = root.ZenithShowcase || { widgets: [], popups: [], launchers: [], docks: [] };
  if (!root.ZenithShowcase.popups) {
    root.ZenithShowcase.popups = [];
  }
  if (typeof window !== 'undefined') {
    window.ZenithShowcase = root.ZenithShowcase;
  }

  if (typeof document !== 'undefined') {
    if (!document.getElementById('zs-popups-p1-styles')) {
      var style = document.createElement('style');
      style.id = 'zs-popups-p1-styles';
      style.textContent = `:root {
  --bg: #11111b;
  --surface: #181825;
  --surface-low: #14141f;
  --surface-variant: #1e1e2e;
  --surface-high: #24253a;
  --primary: #cba6f7;
  --primary-companion: #f5c2e7;
  --on-primary: #11111b;
  --primary-container: rgba(203, 166, 247, 0.15);
  --text: #cdd6f4;
  --text-muted: #a6adc8;
  --border: rgba(205, 214, 244, 0.12);
  --outline: rgba(205, 214, 244, 0.08);
  --error: #f38ba8;
  --warning: #f9e2af;
  --success: #a6e3a1;
  --glass-bg: rgba(24, 24, 37, 0.72);
  --glass-border: rgba(205, 214, 244, 0.18);
  --specular: rgba(255, 255, 255, 0.18);
  --aurora: linear-gradient(135deg, #cba6f7 0%, #f5c2e7 50%, #89b4fa 100%);
  --aurora-soft: rgba(203, 166, 247, 0.3);
  --font-ui: "Inter", system-ui, -apple-system, sans-serif;
  --font-mono: "JetBrains Mono", monospace;
}

/* Zenith Design Showcase — Popups Part 1 Styles */
.zp1-card {
  width: 320px;
  max-width: 100%;
  box-sizing: border-box;
  font-family: var(--font-ui, system-ui, -apple-system, sans-serif);
  color: var(--text, #cdd6f4);
  line-height: 1.4;
  user-select: none;
  font-size: 13px;
  display: flex;
  flex-direction: column;
  position: relative;
  transition: all 0.2s ease;
}

.zp1-card * {
  box-sizing: border-box;
}

/* 1. Glass Aurora */
.zp1-glass {
  background: var(--glass-bg, rgba(24, 24, 37, 0.72));
  backdrop-filter: blur(20px);
  -webkit-backdrop-filter: blur(20px);
  border: 1px solid var(--glass-border, rgba(205, 214, 244, 0.18));
  border-radius: 18px;
  padding: 16px;
  gap: 12px;
  box-shadow: 0 16px 36px rgba(0, 0, 0, 0.4), inset 0 1px 0 var(--specular, rgba(255, 255, 255, 0.18));
}

/* 2. Minimal Flat */
.zp1-minimal {
  background: var(--surface, #181825);
  border: 1px solid var(--border, rgba(205, 214, 244, 0.12));
  border-radius: 12px;
  padding: 16px;
  gap: 12px;
  box-shadow: none;
}

/* 3. Bento Pill */
.zp1-bento {
  background: var(--surface-low, #14141f);
  border: 1px solid var(--border, rgba(205, 214, 244, 0.12));
  border-radius: 20px;
  padding: 14px;
  gap: 10px;
  box-shadow: 0 8px 24px rgba(0, 0, 0, 0.25);
}

/* 4. Compact Mono */
.zp1-mono {
  background: var(--surface-high, #24253a);
  border: 1px solid var(--border, rgba(205, 214, 244, 0.16));
  border-radius: 6px;
  padding: 12px;
  gap: 8px;
  font-family: var(--font-mono, "JetBrains Mono", monospace);
  font-size: 11px;
  box-shadow: 0 4px 12px rgba(0, 0, 0, 0.3);
}

/* 5. Expressive Accent */
.zp1-expressive {
  background: var(--surface, #181825);
  border: 1px solid var(--border, rgba(205, 214, 244, 0.14));
  border-radius: 16px;
  padding: 0;
  overflow: hidden;
  box-shadow: 0 14px 32px rgba(0, 0, 0, 0.35);
}

/* Common Header Styles */
.zp1-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
}
.zp1-header-title {
  display: flex;
  align-items: center;
  gap: 8px;
  font-weight: 600;
  font-size: 14px;
}
.zp1-aurora-badge {
  background: var(--aurora, linear-gradient(135deg, #cba6f7, #f5c2e7));
  color: var(--on-primary, #11111b);
  font-size: 10px;
  font-weight: 700;
  text-transform: uppercase;
  letter-spacing: 0.6px;
  padding: 2px 8px;
  border-radius: 9999px;
  box-shadow: 0 0 10px var(--aurora-soft, rgba(203, 166, 247, 0.3));
}
.zp1-minimal-divider {
  border: none;
  border-top: 1px solid var(--outline, rgba(205, 214, 244, 0.08));
  margin: 4px 0;
}
.zp1-hero-header {
  background: linear-gradient(135deg, var(--primary, #cba6f7), var(--primary-companion, #f5c2e7));
  color: var(--on-primary, #11111b);
  padding: 14px 16px;
  display: flex;
  align-items: center;
  justify-content: space-between;
}
.zp1-expressive-body {
  padding: 14px 16px;
  display: flex;
  flex-direction: column;
  gap: 12px;
}
.zp1-mono-header {
  background: var(--surface-variant, #1e1e2e);
  padding: 5px 8px;
  border: 1px solid var(--outline, rgba(205, 214, 244, 0.08));
  border-radius: 4px;
  display: flex;
  justify-content: space-between;
  align-items: center;
  font-weight: 700;
  color: var(--primary, #cba6f7);
}

/* Bento Cards */
.zp1-bento-grid {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 8px;
}
.zp1-bento-card {
  background: var(--surface-variant, #1e1e2e);
  border: 1px solid var(--outline, rgba(205, 214, 244, 0.08));
  border-radius: 14px;
  padding: 10px 12px;
  display: flex;
  flex-direction: column;
  gap: 6px;
}
.zp1-bento-card.full {
  grid-column: 1 / -1;
}

/* Pills & Badges */
.zp1-pill {
  display: inline-flex;
  align-items: center;
  gap: 4px;
  padding: 3px 8px;
  border-radius: 9999px;
  font-size: 11px;
  font-weight: 600;
  background: var(--primary-container, rgba(203, 166, 247, 0.15));
  color: var(--primary, #cba6f7);
}
.zp1-pill-success {
  background: rgba(166, 227, 161, 0.18);
  color: var(--success, #a6e3a1);
}
.zp1-pill-warning {
  background: rgba(249, 226, 175, 0.18);
  color: var(--warning, #f9e2af);
}
.zp1-pill-error {
  background: rgba(243, 139, 168, 0.18);
  color: var(--error, #f38ba8);
}
.zp1-pill-muted {
  background: var(--surface-high, #313244);
  color: var(--text-muted, #a6adc8);
}

/* Sliders & Tracks */
.zp1-slider {
  display: flex;
  flex-direction: column;
  gap: 4px;
}
.zp1-slider-meta {
  display: flex;
  justify-content: space-between;
  align-items: center;
  font-size: 11px;
  color: var(--text-muted, #a6adc8);
}
.zp1-track {
  height: 6px;
  background: var(--surface-variant, #1e1e2e);
  border-radius: 9999px;
  overflow: hidden;
  position: relative;
}
.zp1-track-fill {
  height: 100%;
  background: var(--primary, #cba6f7);
  border-radius: 9999px;
}
.zp1-track-fill-aurora {
  background: var(--aurora, linear-gradient(135deg, #cba6f7, #89b4fa));
  box-shadow: 0 0 8px var(--aurora-soft, rgba(203, 166, 247, 0.4));
}

/* Buttons */
.zp1-btn {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 6px;
  padding: 6px 12px;
  border-radius: 8px;
  border: 1px solid var(--border, rgba(205, 214, 244, 0.12));
  background: var(--surface-variant, #1e1e2e);
  color: var(--text, #cdd6f4);
  cursor: pointer;
  font-size: 12px;
  font-family: inherit;
  font-weight: 500;
  transition: all 0.15s ease;
}
.zp1-btn:hover {
  filter: brightness(1.1);
  border-color: var(--primary, #cba6f7);
}
.zp1-btn-primary {
  background: var(--primary, #cba6f7);
  color: var(--on-primary, #11111b);
  border-color: transparent;
  font-weight: 600;
  box-shadow: 0 2px 8px var(--aurora-soft, rgba(203, 166, 247, 0.3));
}
.zp1-btn-ghost {
  background: transparent;
  border-color: transparent;
  color: var(--text-muted, #a6adc8);
  padding: 4px;
  border-radius: 6px;
}
.zp1-btn-ghost:hover {
  background: var(--primary-container, rgba(203, 166, 247, 0.15));
  color: var(--primary, #cba6f7);
}
.zp1-btn-sm {
  padding: 3px 8px;
  font-size: 11px;
  border-radius: 6px;
}

/* Rows and Lists */
.zp1-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
}
.zp1-list {
  display: flex;
  flex-direction: column;
  gap: 6px;
}
.zp1-list-item {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 8px 10px;
  border-radius: 8px;
  background: var(--surface-variant, #1e1e2e);
  border: 1px solid var(--outline, rgba(205, 214, 244, 0.08));
  font-size: 12px;
  transition: all 0.15s ease;
}
.zp1-list-item.active {
  background: var(--primary-container, rgba(203, 166, 247, 0.15));
  border-color: var(--primary, #cba6f7);
  font-weight: 600;
}

/* Input Search Field */
.zp1-input-box {
  display: flex;
  align-items: center;
  gap: 8px;
  background: var(--surface-variant, #1e1e2e);
  border: 1px solid var(--border, rgba(205, 214, 244, 0.12));
  border-radius: 8px;
  padding: 6px 10px;
  color: var(--text, #cdd6f4);
  font-size: 12px;
}
.zp1-input-text {
  color: var(--text-muted, #a6adc8);
  font-size: 12px;
}

/* Icons */
.zp1-icon {
  width: 14px;
  height: 14px;
  stroke: currentColor;
  fill: none;
  stroke-width: 2;
  stroke-linecap: round;
  stroke-linejoin: round;
  vertical-align: middle;
  flex-shrink: 0;
  display: inline-block;
}
.zp1-icon-sm {
  width: 10px;
  height: 10px;
}
.zp1-icon-lg {
  width: 20px;
  height: 20px;
}

/* Typography & Utilities */
.zp1-text-muted {
  color: var(--text-muted, #a6adc8);
  font-size: 11px;
}
.zp1-text-xs {
  font-size: 10px;
}
.zp1-font-mono {
  font-family: var(--font-mono, monospace);
}
.zp1-truncate {
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
  max-width: 180px;
}
.zp1-switch {
  width: 34px;
  height: 18px;
  background: var(--surface-high, #313244);
  border-radius: 9999px;
  position: relative;
  display: inline-block;
  cursor: pointer;
  border: 1px solid var(--border, rgba(205, 214, 244, 0.15));
}
.zp1-switch.active {
  background: var(--primary, #cba6f7);
}
.zp1-switch-thumb {
  width: 12px;
  height: 12px;
  background: #ffffff;
  border-radius: 50%;
  position: absolute;
  top: 2px;
  left: 3px;
  transition: transform 0.15s ease;
}
.zp1-switch.active .zp1-switch-thumb {
  transform: translateX(16px);
  background: var(--on-primary, #11111b);
}`;
      document.head.appendChild(style);
    }
  }

  var popupsData = [
  {
    "id": "Audio",
    "label": "Áudio & Mixer",
    "category": "Hardware",
    "linkedWidget": "volume",
    "variations": [
      {
        "variant": 1,
        "id": "Audio-v1",
        "style": "Glass Aurora",
        "description": "Cartão vidro fosco com specular highlight, badge aurora, sliders suaves e lista de dispositivos e mixer com glow etéreo.",
        "html": "<div class=\"zp1-card zp1-glass\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"11 5 6 9 2 9 2 15 6 15 11 19 11 5\"></polygon><path d=\"M15.54 8.46a5 5 0 0 1 0 7.07\"></path><path d=\"M19.07 4.93a10 10 0 0 1 0 14.14\"></path></svg> <span>Áudio &amp; Mixer</span></div>\n    <span class=\"zp1-aurora-badge\">PipeWire</span>\n  </div>\n  <div class=\"zp1-slider\">\n    <div class=\"zp1-slider-meta\"><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"11 5 6 9 2 9 2 15 6 15 11 19 11 5\"></polygon><path d=\"M15.54 8.46a5 5 0 0 1 0 7.07\"></path><path d=\"M19.07 4.93a10 10 0 0 1 0 14.14\"></path></svg> Saída Principal</span><span style=\"font-weight:600; color:var(--primary);\">68%</span></div>\n    <div class=\"zp1-track\"><div class=\"zp1-track-fill zp1-track-fill-aurora\" style=\"width: 68%;\"></div></div>\n  </div>\n  <div class=\"zp1-slider\">\n    <div class=\"zp1-slider-meta\"><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3Z\"></path><path d=\"M19 10v2a7 7 0 0 1-14 0v-2\"></path><line x1=\"12\" y1=\"19\" x2=\"12\" y2=\"22\"></line></svg> Microfone</span><span style=\"font-weight:600; color:var(--text-muted);\">75%</span></div>\n    <div class=\"zp1-track\"><div class=\"zp1-track-fill\" style=\"width: 75%; background: var(--text-muted);\"></div></div>\n  </div>\n  <div style=\"font-size:11px; font-weight:600; color:var(--text-muted); text-transform:uppercase; letter-spacing:0.5px;\">Dispositivos de Saída</div>\n  <div class=\"zp1-list\">\n    <div class=\"zp1-list-item active\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M3 18v-6a9 9 0 0 1 18 0v6\"></path><path d=\"M21 19a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3zM3 19a2 2 0 0 0 2 2h1a2 2 0 0 0 2-2v-3a2 2 0 0 0-2-2H3z\"></path></svg> <span>Fones de Ouvido</span></div>\n      <span class=\"zp1-pill\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"20 6 9 17 4 12\"></polyline></svg> Ativo</span>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"4\" y=\"2\" width=\"16\" height=\"20\" rx=\"2\"></rect><circle cx=\"12\" cy=\"14\" r=\"4\"></circle><line x1=\"12\" y1=\"6\" x2=\"12.01\" y2=\"6\"></line></svg> <span>Alto-falantes Integrados</span></div>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"3\" width=\"20\" height=\"14\" rx=\"2\"></rect><line x1=\"8\" y1=\"21\" x2=\"16\" y2=\"21\"></line><line x1=\"12\" y1=\"17\" x2=\"12\" y2=\"21\"></line></svg> <span>Áudio Digital HDMI</span></div>\n    </div>\n  </div>\n  <div style=\"font-size:11px; font-weight:600; color:var(--text-muted); text-transform:uppercase; letter-spacing:0.5px;\">Mixer de Aplicativos</div>\n  <div class=\"zp1-list\">\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"3\" width=\"18\" height=\"18\" rx=\"2\"></rect><line x1=\"3\" y1=\"9\" x2=\"21\" y2=\"9\"></line><line x1=\"9\" y1=\"21\" x2=\"9\" y2=\"9\"></line></svg> <span>Firefox</span></div>\n      <div style=\"display:flex; align-items:center; gap:6px; width:100px;\">\n        <div class=\"zp1-track\" style=\"flex:1;\"><div class=\"zp1-track-fill\" style=\"width: 85%;\"></div></div>\n        <span style=\"font-size:11px; font-weight:600;\">85%</span>\n      </div>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg> <span>Spotify</span></div>\n      <div style=\"display:flex; align-items:center; gap:6px; width:100px;\">\n        <div class=\"zp1-track\" style=\"flex:1;\"><div class=\"zp1-track-fill\" style=\"width: 60%;\"></div></div>\n        <span style=\"font-size:11px; font-weight:600;\">60%</span>\n      </div>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 2,
        "id": "Audio-v2",
        "style": "Minimal Flat",
        "description": "Visual minimalista matte editorial, linhas hairline finas e divisórias sutis sem sombras pesadas.",
        "html": "<div class=\"zp1-card zp1-minimal\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\" style=\"font-size:13px; font-weight:600; letter-spacing:0.3px;\">ÁUDIO &amp; MIXER</div>\n    <span class=\"zp1-text-muted\">68% / 75%</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-slider\">\n    <div class=\"zp1-slider-meta\"><span>Volume Mestre</span><span>68%</span></div>\n    <div class=\"zp1-track\" style=\"height:4px;\"><div class=\"zp1-track-fill\" style=\"width: 68%;\"></div></div>\n  </div>\n  <div class=\"zp1-slider\">\n    <div class=\"zp1-slider-meta\"><span>Entrada de Microfone</span><span>75%</span></div>\n    <div class=\"zp1-track\" style=\"height:4px;\"><div class=\"zp1-track-fill\" style=\"width: 75%; background:var(--text-muted);\"></div></div>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"display:flex; flex-direction:column; gap:6px;\">\n    <div class=\"zp1-row\" style=\"padding:4px 0;\">\n      <span style=\"font-weight:500;\">● Fones de Ouvido</span>\n      <span class=\"zp1-text-muted\">Padrão</span>\n    </div>\n    <div class=\"zp1-row\" style=\"padding:4px 0; color:var(--text-muted);\">\n      <span>○ Alto-falantes</span>\n      <span class=\"zp1-text-xs\">Analog</span>\n    </div>\n    <div class=\"zp1-row\" style=\"padding:4px 0; color:var(--text-muted);\">\n      <span>○ Áudio HDMI</span>\n      <span class=\"zp1-text-xs\">Digital</span>\n    </div>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\">\n    <span>Firefox</span>\n    <span class=\"zp1-text-muted\">85%</span>\n  </div>\n  <div class=\"zp1-row\">\n    <span>Spotify</span>\n    <span class=\"zp1-text-muted\">60%</span>\n  </div>\n</div>"
      },
      {
        "variant": 3,
        "id": "Audio-v3",
        "style": "Bento Pill",
        "description": "Mosaico modular bento com sub-cards independentes, cantos generosos e pílulas de status coloridas.",
        "html": "<div class=\"zp1-card zp1-bento\">\n  <div class=\"zp1-bento-grid\">\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><span class=\"zp1-text-muted\">Saída</span><span class=\"zp1-pill\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"11 5 6 9 2 9 2 15 6 15 11 19 11 5\"></polygon><path d=\"M15.54 8.46a5 5 0 0 1 0 7.07\"></path><path d=\"M19.07 4.93a10 10 0 0 1 0 14.14\"></path></svg> 68%</span></div>\n      <div class=\"zp1-track\"><div class=\"zp1-track-fill\" style=\"width: 68%;\"></div></div>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><span class=\"zp1-text-muted\">Mic</span><span class=\"zp1-pill zp1-pill-muted\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3Z\"></path><path d=\"M19 10v2a7 7 0 0 1-14 0v-2\"></path><line x1=\"12\" y1=\"19\" x2=\"12\" y2=\"22\"></line></svg> 75%</span></div>\n      <div class=\"zp1-track\"><div class=\"zp1-track-fill\" style=\"width: 75%; background:var(--text-muted);\"></div></div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M3 18v-6a9 9 0 0 1 18 0v6\"></path><path d=\"M21 19a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3zM3 19a2 2 0 0 0 2 2h1a2 2 0 0 0 2-2v-3a2 2 0 0 0-2-2H3z\"></path></svg> <span style=\"font-weight:600;\">Fones de Ouvido</span></div>\n        <span class=\"zp1-pill zp1-pill-success\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"20 6 9 17 4 12\"></polyline></svg> PipeWire</span>\n      </div>\n      <div style=\"display:flex; gap:6px; margin-top:2px;\">\n        <span class=\"zp1-pill zp1-pill-muted\" style=\"cursor:pointer;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"4\" y=\"2\" width=\"16\" height=\"20\" rx=\"2\"></rect><circle cx=\"12\" cy=\"14\" r=\"4\"></circle><line x1=\"12\" y1=\"6\" x2=\"12.01\" y2=\"6\"></line></svg> Alto-falantes</span>\n        <span class=\"zp1-pill zp1-pill-muted\" style=\"cursor:pointer;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"3\" width=\"20\" height=\"14\" rx=\"2\"></rect><line x1=\"8\" y1=\"21\" x2=\"16\" y2=\"21\"></line><line x1=\"12\" y1=\"17\" x2=\"12\" y2=\"21\"></line></svg> HDMI</span>\n      </div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\" style=\"margin-bottom:2px;\"><span style=\"font-size:11px; font-weight:600; color:var(--text-muted);\">STREAMS</span><span class=\"zp1-pill\">2 Apps</span></div>\n      <div class=\"zp1-row\" style=\"font-size:12px;\"><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"3\" width=\"18\" height=\"18\" rx=\"2\"></rect><line x1=\"3\" y1=\"9\" x2=\"21\" y2=\"9\"></line><line x1=\"9\" y1=\"21\" x2=\"9\" y2=\"9\"></line></svg> Firefox</span><span class=\"zp1-pill\">85%</span></div>\n      <div class=\"zp1-row\" style=\"font-size:12px;\"><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg> Spotify</span><span class=\"zp1-pill\">60%</span></div>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 4,
        "id": "Audio-v4",
        "style": "Compact Mono",
        "description": "Painel técnico monospace em densidade industrial com barras segmentadas ASCII e tags de hardware.",
        "html": "<div class=\"zp1-card zp1-mono\">\n  <div class=\"zp1-mono-header\">\n    <span>[AUDIO.MIXER // PW-01]</span>\n    <span>ONLINE</span>\n  </div>\n  <div style=\"display:flex; flex-direction:column; gap:4px; margin-top:2px;\">\n    <div class=\"zp1-row\"><span>OUT.MASTER</span><span>[████████████░░░░] 68%</span></div>\n    <div class=\"zp1-row\"><span>IN.MIC</span><span>[█████████████░░░] 75%</span></div>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px; margin-top:2px;\">\n    <div style=\"color:var(--text-muted); margin-bottom:2px;\">ROUTE.SINKS:</div>\n    <div>[*] 01 SINK.HEADPHONES (ACTIVE)</div>\n    <div style=\"color:var(--text-muted);\">[ ] 02 SINK.ALSA_SPEAKER</div>\n    <div style=\"color:var(--text-muted);\">[ ] 03 SINK.HDMI_DIGITAL</div>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px;\">\n    <div style=\"color:var(--text-muted); margin-bottom:2px;\">CLIENT.STREAMS:</div>\n    <div class=\"zp1-row\"><span>PID:1820 FIREFOX</span><span>85% [RUN]</span></div>\n    <div class=\"zp1-row\"><span>PID:2401 SPOTIFY</span><span>60% [RUN]</span></div>\n  </div>\n</div>"
      },
      {
        "variant": 5,
        "id": "Audio-v5",
        "style": "Expressive Accent",
        "description": "Design vibrante com cabeçalho hero em gradiente tonal, métrica gigante de volume e controles de alto contraste.",
        "html": "<div class=\"zp1-card zp1-expressive\">\n  <div class=\"zp1-hero-header\">\n    <div>\n      <div style=\"font-size:11px; text-transform:uppercase; letter-spacing:0.8px; opacity:0.85;\">Saída Atual</div>\n      <div style=\"font-size:18px; font-weight:700;\">Áudio &amp; Mixer</div>\n    </div>\n    <div style=\"font-size:32px; font-weight:800; font-family:var(--font-mono);\">68%</div>\n  </div>\n  <div class=\"zp1-expressive-body\">\n    <div class=\"zp1-slider\">\n      <div class=\"zp1-slider-meta\"><span style=\"font-weight:600;\">Volume Principal</span><span>Fones de Ouvido</span></div>\n      <div class=\"zp1-track\" style=\"height:8px;\"><div class=\"zp1-track-fill\" style=\"width: 68%;\"></div></div>\n    </div>\n    <div class=\"zp1-slider\">\n      <div class=\"zp1-slider-meta\"><span>Microfone de Entrada</span><span style=\"font-weight:600;\">75%</span></div>\n      <div class=\"zp1-track\" style=\"height:8px;\"><div class=\"zp1-track-fill\" style=\"width: 75%; background:var(--primary-companion);\"></div></div>\n    </div>\n    <div class=\"zp1-row\">\n      <button class=\"zp1-btn zp1-btn-primary\" style=\"flex:1;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M3 18v-6a9 9 0 0 1 18 0v6\"></path><path d=\"M21 19a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3zM3 19a2 2 0 0 0 2 2h1a2 2 0 0 0 2-2v-3a2 2 0 0 0-2-2H3z\"></path></svg> Fones</button>\n      <button class=\"zp1-btn\" style=\"flex:1;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"4\" y=\"2\" width=\"16\" height=\"20\" rx=\"2\"></rect><circle cx=\"12\" cy=\"14\" r=\"4\"></circle><line x1=\"12\" y1=\"6\" x2=\"12.01\" y2=\"6\"></line></svg> Caixas</button>\n      <button class=\"zp1-btn\" style=\"flex:1;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"3\" width=\"20\" height=\"14\" rx=\"2\"></rect><line x1=\"8\" y1=\"21\" x2=\"16\" y2=\"21\"></line><line x1=\"12\" y1=\"17\" x2=\"12\" y2=\"21\"></line></svg> HDMI</button>\n    </div>\n    <div class=\"zp1-list\" style=\"margin-top:2px;\">\n      <div class=\"zp1-list-item\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"3\" width=\"18\" height=\"18\" rx=\"2\"></rect><line x1=\"3\" y1=\"9\" x2=\"21\" y2=\"9\"></line><line x1=\"9\" y1=\"21\" x2=\"9\" y2=\"9\"></line></svg> <b>Firefox</b></div>\n        <span class=\"zp1-pill\" style=\"font-weight:700;\">85%</span>\n      </div>\n      <div class=\"zp1-list-item\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg> <b>Spotify</b></div>\n        <span class=\"zp1-pill\" style=\"font-weight:700;\">60%</span>\n      </div>\n    </div>\n  </div>\n</div>"
      }
    ]
  },
  {
    "id": "Battery",
    "label": "Bateria & Energia",
    "category": "Hardware",
    "linkedWidget": "battery",
    "variations": [
      {
        "variant": 1,
        "id": "Battery-v1",
        "style": "Glass Aurora",
        "description": "Cartão vidro fosco com brilho specular, indicador de carga com aura translúcida e seletor suave de perfil energético.",
        "html": "<div class=\"zp1-card zp1-glass\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"7\" width=\"16\" height=\"10\" rx=\"2\"></rect><line x1=\"22\" y1=\"11\" x2=\"22\" y2=\"13\"></line></svg> <span>Bateria &amp; Energia</span></div>\n    <span class=\"zp1-aurora-badge\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"13 2 3 14 12 14 11 22 21 10 12 10 13 2\"></polygon></svg> 86%</span>\n  </div>\n  <div style=\"display:flex; align-items:baseline; justify-content:space-between; margin-top:4px;\">\n    <div style=\"font-size:28px; font-weight:700; color:var(--primary); font-family:var(--font-mono);\">86%</div>\n    <div class=\"zp1-text-muted\" style=\"font-size:12px;\">4h 20m restantes</div>\n  </div>\n  <div class=\"zp1-track\" style=\"height:8px;\">\n    <div class=\"zp1-track-fill zp1-track-fill-aurora\" style=\"width: 86%;\"></div>\n  </div>\n  <div style=\"font-size:11px; font-weight:600; color:var(--text-muted); text-transform:uppercase; letter-spacing:0.5px;\">Perfil de Desempenho</div>\n  <div style=\"display:flex; gap:6px;\">\n    <button class=\"zp1-btn\" style=\"flex:1; padding:6px 2px; font-size:11px;\">Economia</button>\n    <button class=\"zp1-btn zp1-btn-primary\" style=\"flex:1; padding:6px 2px; font-size:11px;\">Equilibrado</button>\n    <button class=\"zp1-btn\" style=\"flex:1; padding:6px 2px; font-size:11px;\">Desempenho</button>\n  </div>\n  <div class=\"zp1-row\" style=\"background:var(--surface-variant); padding:8px 10px; border-radius:10px; font-size:12px; margin-top:2px;\">\n    <span>Saúde: <b style=\"color:var(--success);\">94%</b></span>\n    <span class=\"zp1-text-muted\">•</span>\n    <span>Ciclos: <b>142</b></span>\n    <span class=\"zp1-text-muted\">•</span>\n    <span class=\"zp1-text-muted\">Li-poly</span>\n  </div>\n</div>"
      },
      {
        "variant": 2,
        "id": "Battery-v2",
        "style": "Minimal Flat",
        "description": "Visual minimalista matte editorial, tipografia limpa, métricas diretas e seletor de perfis sem relevo.",
        "html": "<div class=\"zp1-card zp1-minimal\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\" style=\"font-size:13px; font-weight:600; letter-spacing:0.3px;\">ENERGIA &amp; BATERIA</div>\n    <span style=\"font-family:var(--font-mono); font-weight:600;\">86%</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\">\n    <div>\n      <div style=\"font-size:22px; font-weight:600;\">86%</div>\n      <div class=\"zp1-text-muted\">4h 20m restantes (descarga)</div>\n    </div>\n    <span class=\"zp1-pill zp1-pill-success\">Normal</span>\n  </div>\n  <div class=\"zp1-track\" style=\"height:4px;\"><div class=\"zp1-track-fill\" style=\"width: 86%;\"></div></div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\" style=\"gap:4px;\">\n    <button class=\"zp1-btn\" style=\"flex:1; border-color:var(--outline); font-size:11px;\">Economia</button>\n    <button class=\"zp1-btn\" style=\"flex:1; border-color:var(--primary); color:var(--primary); font-weight:600; font-size:11px;\">Equilibrado</button>\n    <button class=\"zp1-btn\" style=\"flex:1; border-color:var(--outline); font-size:11px;\">Desempenho</button>\n  </div>\n  <div class=\"zp1-row\" style=\"font-size:11px; color:var(--text-muted); margin-top:4px;\">\n    <span>Saúde da Bateria: 94%</span>\n    <span>Ciclos: 142</span>\n  </div>\n</div>"
      },
      {
        "variant": 3,
        "id": "Battery-v3",
        "style": "Bento Pill",
        "description": "Grid bento com sub-cards modulares, pílulas de status vibrantes e perfil de energia agrupado.",
        "html": "<div class=\"zp1-card zp1-bento\">\n  <div class=\"zp1-bento-grid\">\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><span class=\"zp1-text-muted\">Nível</span><span class=\"zp1-pill zp1-pill-success\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"13 2 3 14 12 14 11 22 21 10 12 10 13 2\"></polygon></svg> 86%</span></div>\n      <div style=\"font-size:20px; font-weight:700; margin-top:2px;\">86%</div>\n      <div class=\"zp1-track\"><div class=\"zp1-track-fill\" style=\"width: 86%;\"></div></div>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><span class=\"zp1-text-muted\">Autonomia</span><span class=\"zp1-pill\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"7\" width=\"16\" height=\"10\" rx=\"2\"></rect><line x1=\"22\" y1=\"11\" x2=\"22\" y2=\"13\"></line></svg> 4h20</span></div>\n      <div style=\"font-size:16px; font-weight:600; margin-top:2px;\">4h 20m</div>\n      <span class=\"zp1-text-muted\">Tempo restante</span>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\">\n        <span style=\"font-size:11px; font-weight:600; color:var(--text-muted);\">PERFIL ATIVO</span>\n        <span class=\"zp1-pill\">Equilibrado</span>\n      </div>\n      <div style=\"display:flex; gap:6px; margin-top:4px;\">\n        <span class=\"zp1-pill zp1-pill-muted\" style=\"cursor:pointer; flex:1; justify-content:center;\">Economia</span>\n        <span class=\"zp1-pill\" style=\"cursor:pointer; flex:1; justify-content:center; background:var(--primary); color:var(--on-primary);\">Equilibrado</span>\n        <span class=\"zp1-pill zp1-pill-muted\" style=\"cursor:pointer; flex:1; justify-content:center;\">Desempenho</span>\n      </div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\" style=\"font-size:12px;\">\n        <span>Saúde: <b style=\"color:var(--success);\">94%</b></span>\n        <span>Ciclos: <b>142</b></span>\n        <span class=\"zp1-pill zp1-pill-muted\">54.2 Wh</span>\n      </div>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 4,
        "id": "Battery-v4",
        "style": "Compact Mono",
        "description": "Painel industrial monospace de alta densidade técnica com registradores de bateria e estados ACPI.",
        "html": "<div class=\"zp1-card zp1-mono\">\n  <div class=\"zp1-mono-header\">\n    <span>[PWR.BAT0 // STAT: DISCHG]</span>\n    <span>86%</span>\n  </div>\n  <div style=\"display:flex; flex-direction:column; gap:4px; margin-top:2px;\">\n    <div class=\"zp1-row\"><span>CHARGE:</span><span>[█████████████████░░░] 86%</span></div>\n    <div class=\"zp1-row\"><span>TIME.REM:</span><span>04:20:00 (ESTIMATED)</span></div>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px; margin-top:2px;\">\n    <div class=\"zp1-row\"><span>SYS.PROFILE:</span><span>[ECO] >[BALANCED]< [PERF]</span></div>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px;\">\n    <div class=\"zp1-row\"><span>HEALTH: 94%</span><span>CYCLES: 142</span></div>\n    <div class=\"zp1-row\"><span>DESIGN: 58.0WH</span><span>NOW: 54.2WH</span></div>\n  </div>\n</div>"
      },
      {
        "variant": 5,
        "id": "Battery-v5",
        "style": "Expressive Accent",
        "description": "Hero tonal expansivo de alto contraste com medidor gigante, gráficos de saúde e botões vibrantes.",
        "html": "<div class=\"zp1-card zp1-expressive\">\n  <div class=\"zp1-hero-header\">\n    <div>\n      <div style=\"font-size:11px; text-transform:uppercase; letter-spacing:0.8px; opacity:0.85;\">Autonomia Estimada</div>\n      <div style=\"font-size:18px; font-weight:700;\">4h 20m restantes</div>\n    </div>\n    <div style=\"font-size:32px; font-weight:800; font-family:var(--font-mono);\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"13 2 3 14 12 14 11 22 21 10 12 10 13 2\"></polygon></svg> 86%</div>\n  </div>\n  <div class=\"zp1-expressive-body\">\n    <div class=\"zp1-track\" style=\"height:10px;\"><div class=\"zp1-track-fill\" style=\"width: 86%;\"></div></div>\n    <div style=\"font-size:11px; font-weight:700; color:var(--text-muted); text-transform:uppercase;\">Seletor de Perfil</div>\n    <div class=\"zp1-row\">\n      <button class=\"zp1-btn\" style=\"flex:1;\">Economia</button>\n      <button class=\"zp1-btn zp1-btn-primary\" style=\"flex:1.2; font-weight:700;\">Equilibrado</button>\n      <button class=\"zp1-btn\" style=\"flex:1;\">Turbo</button>\n    </div>\n    <div class=\"zp1-row\" style=\"background:var(--surface-variant); padding:10px 12px; border-radius:12px; font-size:12px;\">\n      <div>\n        <div style=\"font-size:10px; color:var(--text-muted);\">SAÚDE GERAL</div>\n        <div style=\"font-size:16px; font-weight:700; color:var(--success);\">94% Ótima</div>\n      </div>\n      <div style=\"text-align:right;\">\n        <div style=\"font-size:10px; color:var(--text-muted);\">CONTAGEM CICLOS</div>\n        <div style=\"font-size:16px; font-weight:700;\">142 ciclos</div>\n      </div>\n    </div>\n  </div>\n</div>"
      }
    ]
  },
  {
    "id": "Bluetooth",
    "label": "Bluetooth",
    "category": "Conectividade",
    "linkedWidget": "bluetooth",
    "variations": [
      {
        "variant": 1,
        "id": "Bluetooth-v1",
        "style": "Glass Aurora",
        "description": "Cartão vidro fosco com specular highlight, switch de adaptador luminoso e lista de periféricos com telemetria.",
        "html": "<div class=\"zp1-card zp1-glass\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"6.5 6.5 17.5 17.5 12 23 12 1 17.5 6.5 6.5 17.5\"></polyline></svg> <span>Bluetooth</span></div>\n    <span class=\"zp1-aurora-badge\">Ativo</span>\n  </div>\n  <div class=\"zp1-row\" style=\"padding:2px 0;\">\n    <span>Adaptador Bluetooth</span>\n    <div class=\"zp1-switch active\"><div class=\"zp1-switch-thumb\"></div></div>\n  </div>\n  <div style=\"font-size:11px; font-weight:600; color:var(--text-muted); text-transform:uppercase; letter-spacing:0.5px;\">Dispositivo Conectado</div>\n  <div class=\"zp1-list-item active\" style=\"padding:10px;\">\n    <div style=\"display:flex; align-items:center; gap:10px;\">\n      <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M3 18v-6a9 9 0 0 1 18 0v6\"></path><path d=\"M21 19a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3zM3 19a2 2 0 0 0 2 2h1a2 2 0 0 0 2-2v-3a2 2 0 0 0-2-2H3z\"></path></svg>\n      <div>\n        <div style=\"font-weight:600;\">Sony WH-1000XM5</div>\n        <div class=\"zp1-text-muted\" style=\"font-size:11px;\">Áudio LDAC • Bateria 90%</div>\n      </div>\n    </div>\n    <span class=\"zp1-pill zp1-pill-success\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"7\" width=\"16\" height=\"10\" rx=\"2\"></rect><line x1=\"22\" y1=\"11\" x2=\"22\" y2=\"13\"></line></svg> 90%</span>\n  </div>\n  <div style=\"font-size:11px; font-weight:600; color:var(--text-muted); text-transform:uppercase; letter-spacing:0.5px;\">Dispositivos Pareados</div>\n  <div class=\"zp1-list\">\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"4\" width=\"20\" height=\"16\" rx=\"2\"></rect><line x1=\"6\" y1=\"8\" x2=\"6.01\" y2=\"8\"></line><line x1=\"10\" y1=\"8\" x2=\"10.01\" y2=\"8\"></line><line x1=\"14\" y1=\"8\" x2=\"14.01\" y2=\"8\"></line><line x1=\"18\" y1=\"8\" x2=\"18.01\" y2=\"8\"></line><line x1=\"6\" y1=\"12\" x2=\"6.01\" y2=\"12\"></line><line x1=\"18\" y1=\"12\" x2=\"18.01\" y2=\"12\"></line><line x1=\"7\" y1=\"16\" x2=\"17\" y2=\"16\"></line></svg> <span>Keychron K2</span></div>\n      <button class=\"zp1-btn zp1-btn-sm\">Conectar</button>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"5\" y=\"2\" width=\"14\" height=\"20\" rx=\"7\"></rect><line x1=\"12\" y1=\"6\" x2=\"12\" y2=\"10\"></line></svg> <span>MX Master 3S</span></div>\n      <button class=\"zp1-btn zp1-btn-sm\">Conectar</button>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 2,
        "id": "Bluetooth-v2",
        "style": "Minimal Flat",
        "description": "Lista minimalista editorial com divisórias finas hairline, toggles limpos e status de bateria sutil.",
        "html": "<div class=\"zp1-card zp1-minimal\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\" style=\"font-size:13px; font-weight:600; letter-spacing:0.3px;\">BLUETOOTH</div>\n    <span class=\"zp1-text-muted\">Ligado</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\">\n    <span>Visibilidade do Sistema</span>\n    <div class=\"zp1-switch active\"><div class=\"zp1-switch-thumb\"></div></div>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"display:flex; flex-direction:column; gap:6px;\">\n    <div class=\"zp1-row\" style=\"padding:4px 0;\">\n      <div>\n        <div style=\"font-weight:500;\">● Sony WH-1000XM5</div>\n        <div class=\"zp1-text-muted\">Conectado (90% bateria)</div>\n      </div>\n      <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\">Desconectar</button>\n    </div>\n    <div class=\"zp1-row\" style=\"padding:4px 0; color:var(--text-muted);\">\n      <div>○ Keychron K2</div>\n      <div class=\"zp1-text-xs\">Pareado</div>\n    </div>\n    <div class=\"zp1-row\" style=\"padding:4px 0; color:var(--text-muted);\">\n      <div>○ MX Master 3S</div>\n      <div class=\"zp1-text-xs\">Pareado</div>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 3,
        "id": "Bluetooth-v3",
        "style": "Bento Pill",
        "description": "Mosaico bento com sub-cards para adaptador e periféricos, badges de bateria em pílula e botões arredondados.",
        "html": "<div class=\"zp1-card zp1-bento\">\n  <div class=\"zp1-bento-grid\">\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"6.5 6.5 17.5 17.5 12 23 12 1 17.5 6.5 6.5 17.5\"></polyline></svg> <span style=\"font-weight:600;\">Bluetooth Ativo</span></div>\n        <span class=\"zp1-pill zp1-pill-success\">ON</span>\n      </div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M3 18v-6a9 9 0 0 1 18 0v6\"></path><path d=\"M21 19a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3zM3 19a2 2 0 0 0 2 2h1a2 2 0 0 0 2-2v-3a2 2 0 0 0-2-2H3z\"></path></svg> <span style=\"font-weight:600;\">Sony WH-1000XM5</span></div>\n        <span class=\"zp1-pill zp1-pill-success\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"7\" width=\"16\" height=\"10\" rx=\"2\"></rect><line x1=\"22\" y1=\"11\" x2=\"22\" y2=\"13\"></line></svg> 90%</span>\n      </div>\n      <div class=\"zp1-row\" style=\"margin-top:2px;\">\n        <span class=\"zp1-text-muted\">Codec LDAC • 24bit</span>\n        <span class=\"zp1-pill\" style=\"cursor:pointer; background:var(--surface-high); color:var(--text);\">Desconectar</span>\n      </div>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"4\" width=\"20\" height=\"16\" rx=\"2\"></rect><line x1=\"6\" y1=\"8\" x2=\"6.01\" y2=\"8\"></line><line x1=\"10\" y1=\"8\" x2=\"10.01\" y2=\"8\"></line><line x1=\"14\" y1=\"8\" x2=\"14.01\" y2=\"8\"></line><line x1=\"18\" y1=\"8\" x2=\"18.01\" y2=\"8\"></line><line x1=\"6\" y1=\"12\" x2=\"6.01\" y2=\"12\"></line><line x1=\"18\" y1=\"12\" x2=\"18.01\" y2=\"12\"></line><line x1=\"7\" y1=\"16\" x2=\"17\" y2=\"16\"></line></svg> <span class=\"zp1-pill zp1-pill-muted\">OFF</span></div>\n      <div style=\"font-weight:600; font-size:12px; margin-top:2px;\">Keychron K2</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">Teclado</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"5\" y=\"2\" width=\"14\" height=\"20\" rx=\"7\"></rect><line x1=\"12\" y1=\"6\" x2=\"12\" y2=\"10\"></line></svg> <span class=\"zp1-pill zp1-pill-muted\">OFF</span></div>\n      <div style=\"font-weight:600; font-size:12px; margin-top:2px;\">MX Master 3S</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">Mouse</span>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 4,
        "id": "Bluetooth-v4",
        "style": "Compact Mono",
        "description": "Painel BlueZ D-Bus em densidade monospace com endereços MAC, estado HCI e tags de bateria.",
        "html": "<div class=\"zp1-card zp1-mono\">\n  <div class=\"zp1-mono-header\">\n    <span>[BT.BLUEZ // HCI0 UP]</span>\n    <span>DISC:OFF</span>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px; margin-top:2px;\">\n    <div style=\"color:var(--primary); font-weight:700;\">CONNECTED DEV:</div>\n    <div class=\"zp1-row\">\n      <span>> SONY WH-1000XM5</span>\n      <span>[BAT:90%] [LDAC]</span>\n    </div>\n    <div style=\"color:var(--text-muted); font-size:10px;\">MAC: 14:3F:A6:22:90:8E</div>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px;\">\n    <div style=\"color:var(--text-muted); margin-bottom:2px;\">PAIRED POOL (2):</div>\n    <div class=\"zp1-row\"><span>KEYCHRON K2 [KB]</span><span style=\"color:var(--text-muted);\">[IDLE] [CONN]</span></div>\n    <div class=\"zp1-row\"><span>MX MASTER 3S [MSE]</span><span style=\"color:var(--text-muted);\">[IDLE] [CONN]</span></div>\n  </div>\n  <div class=\"zp1-row\" style=\"margin-top:2px; font-size:10px;\">\n    <span>SCAN: IDLE</span>\n    <span>AUTH: TRUSTED</span>\n  </div>\n</div>"
      },
      {
        "variant": 5,
        "id": "Bluetooth-v5",
        "style": "Expressive Accent",
        "description": "Header hero tonal vibrante com indicador de fone conectado, barras de bateria destacadas e cartões táteis.",
        "html": "<div class=\"zp1-card zp1-expressive\">\n  <div class=\"zp1-hero-header\">\n    <div>\n      <div style=\"font-size:11px; text-transform:uppercase; letter-spacing:0.8px; opacity:0.85;\">Conexões Sem Fio</div>\n      <div style=\"font-size:18px; font-weight:700;\">Bluetooth Ativo</div>\n    </div>\n    <div style=\"font-size:24px; font-weight:800; font-family:var(--font-mono);\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"6.5 6.5 17.5 17.5 12 23 12 1 17.5 6.5 6.5 17.5\"></polyline></svg></div>\n  </div>\n  <div class=\"zp1-expressive-body\">\n    <div style=\"background:var(--primary-container); border:1px solid var(--primary); padding:10px 12px; border-radius:12px;\">\n      <div class=\"zp1-row\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M3 18v-6a9 9 0 0 1 18 0v6\"></path><path d=\"M21 19a2 2 0 0 1-2 2h-1a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2h3zM3 19a2 2 0 0 0 2 2h1a2 2 0 0 0 2-2v-3a2 2 0 0 0-2-2H3z\"></path></svg> <b style=\"color:var(--primary);\">Sony WH-1000XM5</b></div>\n        <span class=\"zp1-pill zp1-pill-success\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"7\" width=\"16\" height=\"10\" rx=\"2\"></rect><line x1=\"22\" y1=\"11\" x2=\"22\" y2=\"13\"></line></svg> 90%</span>\n      </div>\n      <div class=\"zp1-track\" style=\"height:6px; margin-top:8px;\"><div class=\"zp1-track-fill\" style=\"width: 90%;\"></div></div>\n    </div>\n    <div style=\"font-size:11px; font-weight:700; color:var(--text-muted); text-transform:uppercase;\">Outros Dispositivos</div>\n    <div class=\"zp1-list\">\n      <div class=\"zp1-list-item\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"2\" y=\"4\" width=\"20\" height=\"16\" rx=\"2\"></rect><line x1=\"6\" y1=\"8\" x2=\"6.01\" y2=\"8\"></line><line x1=\"10\" y1=\"8\" x2=\"10.01\" y2=\"8\"></line><line x1=\"14\" y1=\"8\" x2=\"14.01\" y2=\"8\"></line><line x1=\"18\" y1=\"8\" x2=\"18.01\" y2=\"8\"></line><line x1=\"6\" y1=\"12\" x2=\"6.01\" y2=\"12\"></line><line x1=\"18\" y1=\"12\" x2=\"18.01\" y2=\"12\"></line><line x1=\"7\" y1=\"16\" x2=\"17\" y2=\"16\"></line></svg> <span>Keychron K2</span></div>\n        <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\">Parear</button>\n      </div>\n      <div class=\"zp1-list-item\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"5\" y=\"2\" width=\"14\" height=\"20\" rx=\"7\"></rect><line x1=\"12\" y1=\"6\" x2=\"12\" y2=\"10\"></line></svg> <span>MX Master 3S</span></div>\n        <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\">Parear</button>\n      </div>\n    </div>\n  </div>\n</div>"
      }
    ]
  },
  {
    "id": "Calendar",
    "label": "Calendário",
    "category": "Diário",
    "linkedWidget": "clock",
    "variations": [
      {
        "variant": 1,
        "id": "Calendar-v1",
        "style": "Glass Aurora",
        "description": "Cartão vidro fosco com specular highlight, cabeçalho de Novembro 2026, dia 29 com aura circular e agenda de eventos.",
        "html": "<div class=\"zp1-card zp1-glass\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"4\" width=\"18\" height=\"18\" rx=\"2\"></rect><line x1=\"16\" y1=\"2\" x2=\"16\" y2=\"6\"></line><line x1=\"8\" y1=\"2\" x2=\"8\" y2=\"6\"></line><line x1=\"3\" y1=\"10\" x2=\"21\" y2=\"10\"></line></svg> <span>Novembro 2026</span></div>\n    <span class=\"zp1-aurora-badge\">Hoje 29</span>\n  </div>\n  <div style=\"display:grid; grid-template-columns:repeat(7, 1fr); text-align:center; font-size:11px; color:var(--text-muted); font-weight:600; margin-top:2px;\">\n    <span>D</span><span>S</span><span>T</span><span>Q</span><span>Q</span><span>S</span><span>S</span>\n  </div>\n  <div style=\"display:grid; grid-template-columns:repeat(7, 1fr); text-align:center; font-size:12px; row-gap:6px; margin-top:4px;\">\n    <span>1</span><span>2</span><span>3</span><span>4</span><span>5</span><span>6</span><span>7</span>\n    <span>8</span><span>9</span><span>10</span><span>11</span><span>12</span><span>13</span><span>14</span>\n    <span>15</span><span>16</span><span>17</span><span>18</span><span>19</span><span>20</span><span>21</span>\n    <span>22</span><span>23</span><span>24</span><span>25</span><span>26</span><span>27</span><span>28</span>\n    <span style=\"background:var(--aurora); color:var(--on-primary); font-weight:700; border-radius:50%; width:24px; height:24px; line-height:24px; margin:0 auto; box-shadow:0 0 10px var(--aurora-soft);\">29</span>\n    <span>30</span><span style=\"color:var(--text-muted); opacity:0.3;\">1</span><span style=\"color:var(--text-muted); opacity:0.3;\">2</span><span style=\"color:var(--text-muted); opacity:0.3;\">3</span><span style=\"color:var(--text-muted); opacity:0.3;\">4</span><span style=\"color:var(--text-muted); opacity:0.3;\">5</span>\n  </div>\n  <div style=\"font-size:11px; font-weight:600; color:var(--text-muted); text-transform:uppercase; letter-spacing:0.5px; margin-top:4px;\">Eventos de Hoje</div>\n  <div class=\"zp1-list\">\n    <div class=\"zp1-list-item\">\n      <div>\n        <div style=\"font-weight:600;\">10:30 Reunião Zenith Core</div>\n        <div class=\"zp1-text-muted\">Arquitetura Wayland v0.3</div>\n      </div>\n      <span class=\"zp1-pill\">Agenda</span>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div>\n        <div style=\"font-weight:600;\">15:00 Lançamento &amp; Feriado</div>\n        <div class=\"zp1-text-muted\">Deploy Release Desktop</div>\n      </div>\n      <span class=\"zp1-pill zp1-pill-success\">Feriado</span>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 2,
        "id": "Calendar-v2",
        "style": "Minimal Flat",
        "description": "Visual minimalista tipográfico, grade de dias limpa em hairline e agenda concisa com marcadores pontuais.",
        "html": "<div class=\"zp1-card zp1-minimal\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\" style=\"font-size:13px; font-weight:600; letter-spacing:0.3px;\">NOVEMBRO 2026</div>\n    <span class=\"zp1-text-muted\">Dom, 29</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"display:grid; grid-template-columns:repeat(7, 1fr); text-align:center; font-size:11px; color:var(--text-muted); margin-bottom:4px;\">\n    <span>Dom</span><span>Seg</span><span>Ter</span><span>Qua</span><span>Qui</span><span>Sex</span><span>Sáb</span>\n  </div>\n  <div style=\"display:grid; grid-template-columns:repeat(7, 1fr); text-align:center; font-size:11px; row-gap:4px;\">\n    <span>1</span><span>2</span><span>3</span><span>4</span><span>5</span><span>6</span><span>7</span>\n    <span>8</span><span>9</span><span>10</span><span>11</span><span>12</span><span>13</span><span>14</span>\n    <span>15</span><span>16</span><span>17</span><span>18</span><span>19</span><span>20</span><span>21</span>\n    <span>22</span><span>23</span><span>24</span><span>25</span><span>26</span><span>27</span><span>28</span>\n    <span style=\"color:var(--primary); font-weight:700; border-bottom:2px solid var(--primary);\">29</span>\n    <span>30</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"display:flex; flex-direction:column; gap:6px;\">\n    <div class=\"zp1-row\">\n      <span>10:30 Reunião de Arquitetura</span>\n      <span class=\"zp1-text-muted\">Trabalho</span>\n    </div>\n    <div class=\"zp1-row\">\n      <span>15:00 Lançamento v0.3</span>\n      <span class=\"zp1-text-muted\">Feriado</span>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 3,
        "id": "Calendar-v3",
        "style": "Bento Pill",
        "description": "Mosaico modular bento com pílula de data gigante, mini-matriz mensal e cartões de compromissos.",
        "html": "<div class=\"zp1-card zp1-bento\">\n  <div class=\"zp1-bento-grid\">\n    <div class=\"zp1-bento-card\">\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">HOJE</span>\n      <div style=\"font-size:26px; font-weight:800; color:var(--primary); line-height:1;\">29</div>\n      <span class=\"zp1-pill\" style=\"margin-top:2px;\">Domingo</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">MÊS</span>\n      <div style=\"font-weight:700; font-size:14px;\">Nov 2026</div>\n      <span class=\"zp1-text-muted\">Semana 48</span>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div style=\"display:grid; grid-template-columns:repeat(7, 1fr); text-align:center; font-size:10px; color:var(--text-muted); margin-bottom:2px;\">\n        <span>D</span><span>S</span><span>T</span><span>Q</span><span>Q</span><span>S</span><span>S</span>\n      </div>\n      <div style=\"display:grid; grid-template-columns:repeat(7, 1fr); text-align:center; font-size:10px; row-gap:2px;\">\n        <span>1</span><span>2</span><span>3</span><span>4</span><span>5</span><span>6</span><span>7</span>\n        <span>8</span><span>9</span><span>10</span><span>11</span><span>12</span><span>13</span><span>14</span>\n        <span>15</span><span>16</span><span>17</span><span>18</span><span>19</span><span>20</span><span>21</span>\n        <span>22</span><span>23</span><span>24</span><span>25</span><span>26</span><span>27</span><span>28</span>\n        <span class=\"zp1-pill\" style=\"padding:1px 0; justify-content:center;\">29</span><span>30</span>\n      </div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\"><span style=\"font-weight:600; font-size:11px;\">10:30 Core Sync</span><span class=\"zp1-pill\">Zenith</span></div>\n      <div class=\"zp1-row\"><span style=\"font-weight:600; font-size:11px;\">15:00 Feriado / v0.3</span><span class=\"zp1-pill zp1-pill-success\">Release</span></div>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 4,
        "id": "Calendar-v4",
        "style": "Compact Mono",
        "description": "Grade de calendário estilo cal terminal ASCII em monospace estrito com destaques pontuais.",
        "html": "<div class=\"zp1-card zp1-mono\">\n  <div class=\"zp1-mono-header\">\n    <span>[CAL.SYS // NOV 2026]</span>\n    <span>W48-DOM</span>\n  </div>\n  <div style=\"line-height:1.3; margin-top:2px;\">\n<pre style=\"margin:0; font-family:inherit;\">\nSU MO TU WE TH FR SA\n 1  2  3  4  5  6  7\n 8  9 10 11 12 13 14\n15 16 17 18 19 20 21\n22 23 24 25 26 27 28\n<span style=\"color:var(--primary); font-weight:700;\">[29]</span>30</pre>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px; margin-top:2px;\">\n    <div style=\"color:var(--primary); font-weight:700;\">AGENDA: 2026-11-29</div>\n    <div>* 10:30 REUNIAO ZENITH CORE</div>\n    <div>* 15:00 FERIADO MUNICIPAL / REL</div>\n  </div>\n</div>"
      },
      {
        "variant": 5,
        "id": "Calendar-v5",
        "style": "Expressive Accent",
        "description": "Hero header de alto impacto tonal, data proeminente em tipografia de destaque e cartões de agenda vibrantes.",
        "html": "<div class=\"zp1-card zp1-expressive\">\n  <div class=\"zp1-hero-header\">\n    <div>\n      <div style=\"font-size:11px; text-transform:uppercase; letter-spacing:0.8px; opacity:0.85;\">Calendário &amp; Feriados</div>\n      <div style=\"font-size:18px; font-weight:700;\">Novembro 2026</div>\n    </div>\n    <div style=\"font-size:22px; font-weight:800; font-family:var(--font-mono); text-align:right;\">\n      <div>29</div>\n      <div style=\"font-size:10px; opacity:0.85;\">DOMINGO</div>\n    </div>\n  </div>\n  <div class=\"zp1-expressive-body\">\n    <div style=\"display:grid; grid-template-columns:repeat(7, 1fr); text-align:center; font-size:11px; font-weight:600; color:var(--text-muted);\">\n      <span>D</span><span>S</span><span>T</span><span>Q</span><span>Q</span><span>S</span><span>S</span>\n    </div>\n    <div style=\"display:grid; grid-template-columns:repeat(7, 1fr); text-align:center; font-size:12px; row-gap:6px;\">\n      <span>1</span><span>2</span><span>3</span><span>4</span><span>5</span><span>6</span><span>7</span>\n      <span>8</span><span>9</span><span>10</span><span>11</span><span>12</span><span>13</span><span>14</span>\n      <span>15</span><span>16</span><span>17</span><span>18</span><span>19</span><span>20</span><span>21</span>\n      <span>22</span><span>23</span><span>24</span><span>25</span><span>26</span><span>27</span><span>28</span>\n      <span style=\"background:var(--primary); color:var(--on-primary); font-weight:800; border-radius:8px; padding:3px 0;\">29</span>\n      <span>30</span>\n    </div>\n    <div style=\"background:var(--surface-variant); border-left:3px solid var(--primary); padding:8px 10px; border-radius:0 8px 8px 0;\">\n      <div style=\"font-weight:700; font-size:12px;\">10:30 Reunião Zenith Core</div>\n      <div class=\"zp1-text-muted\">Apresentação da arquitetura limpa</div>\n    </div>\n    <div style=\"background:var(--surface-variant); border-left:3px solid var(--success); padding:8px 10px; border-radius:0 8px 8px 0;\">\n      <div style=\"font-weight:700; font-size:12px; color:var(--success);\">15:00 Feriado / Lançamento v0.3</div>\n      <div class=\"zp1-text-muted\">Deploy dos novos popups e widgets</div>\n    </div>\n  </div>\n</div>"
      }
    ]
  },
  {
    "id": "Clipboard",
    "label": "Área de Transferência",
    "category": "Produtividade",
    "linkedWidget": "clipboard",
    "variations": [
      {
        "variant": 1,
        "id": "Clipboard-v1",
        "style": "Glass Aurora",
        "description": "Cartão vidro fosco com campo de busca com glow suave, chips com specular e ações de copiar/remover translúcidas.",
        "html": "<div class=\"zp1-card zp1-glass\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2\"></path><rect x=\"8\" y=\"2\" width=\"8\" height=\"4\" rx=\"1\"></rect></svg> <span>Histórico do Clipboard</span></div>\n    <span class=\"zp1-aurora-badge\">4 Itens</span>\n  </div>\n  <div class=\"zp1-input-box\">\n    <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><circle cx=\"11\" cy=\"11\" r=\"8\"></circle><line x1=\"21\" y1=\"21\" x2=\"16.65\" y2=\"16.65\"></line></svg>\n    <span class=\"zp1-input-text\">Buscar no histórico...</span>\n  </div>\n  <div class=\"zp1-list\">\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px; min-width:0;\">\n        <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"4 17 10 11 4 5\"></polyline><line x1=\"12\" y1=\"19\" x2=\"20\" y2=\"19\"></line></svg>\n        <span class=\"zp1-truncate zp1-font-mono\" style=\"font-size:11px;\">cargo test -p zenith-wayland</span>\n      </div>\n      <div style=\"display:flex; gap:2px;\">\n        <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\" title=\"Copiar\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></button>\n        <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\" title=\"Remover\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></button>\n      </div>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px; min-width:0;\">\n        <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71\"></path><path d=\"M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71\"></path></svg>\n        <span class=\"zp1-truncate\" style=\"font-size:11px;\">https://github.com/zenith-shell/zenith</span>\n      </div>\n      <div style=\"display:flex; gap:2px;\">\n        <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></button>\n        <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></button>\n      </div>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px; min-width:0;\">\n        <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"16 18 22 12 16 6\"></polyline><polyline points=\"8 6 2 12 8 18\"></polyline></svg>\n        <span class=\"zp1-truncate zp1-font-mono\" style=\"font-size:11px;\">local Theme = Zenith.import(\"core/theme\")</span>\n      </div>\n      <div style=\"display:flex; gap:2px;\">\n        <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></button>\n        <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></button>\n      </div>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px; min-width:0;\">\n        <div style=\"width:12px; height:12px; border-radius:3px; background:#cba6f7; border:1px solid rgba(255,255,255,0.4);\"></div>\n        <span class=\"zp1-truncate zp1-font-mono\" style=\"font-size:11px;\">#cba6f7 (Catppuccin Mauve)</span>\n      </div>\n      <div style=\"display:flex; gap:2px;\">\n        <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></button>\n        <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></button>\n      </div>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 2,
        "id": "Clipboard-v2",
        "style": "Minimal Flat",
        "description": "Lista minimalista editorial com busca linear fina, divisórias sutis e botões discretos ao toque.",
        "html": "<div class=\"zp1-card zp1-minimal\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\" style=\"font-size:13px; font-weight:600; letter-spacing:0.3px;\">ÁREA DE TRANSFERÊNCIA</div>\n    <span class=\"zp1-text-muted\">cliphist</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"padding:4px 0; color:var(--text-muted); font-size:12px;\">🔍 Filtrar registros...</div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"display:flex; flex-direction:column; gap:8px;\">\n    <div class=\"zp1-row\">\n      <span class=\"zp1-font-mono zp1-truncate\" style=\"font-size:11px;\">cargo test -p zenith-wayland</span>\n      <div style=\"display:flex; gap:6px;\"><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></span><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></span></div>\n    </div>\n    <div class=\"zp1-row\">\n      <span class=\"zp1-truncate\" style=\"font-size:11px;\">https://github.com/zenith-shell/zenith</span>\n      <div style=\"display:flex; gap:6px;\"><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></span><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></span></div>\n    </div>\n    <div class=\"zp1-row\">\n      <span class=\"zp1-font-mono zp1-truncate\" style=\"font-size:11px;\">local Theme = Zenith.import(\"core/theme\")</span>\n      <div style=\"display:flex; gap:6px;\"><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></span><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></span></div>\n    </div>\n    <div class=\"zp1-row\">\n      <span class=\"zp1-font-mono zp1-truncate\" style=\"font-size:11px;\">#cba6f7</span>\n      <div style=\"display:flex; gap:6px;\"><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></span><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></span></div>\n    </div>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\" style=\"font-size:11px; color:var(--text-muted);\">\n    <span>4 itens armazenados</span>\n    <span style=\"cursor:pointer; color:var(--error);\">Limpar Histórico</span>\n  </div>\n</div>"
      },
      {
        "variant": 3,
        "id": "Clipboard-v3",
        "style": "Bento Pill",
        "description": "Mosaico bento com chips temáticos por tipo de dado (Terminal, Web, Luau, Hex) e cópia rápida.",
        "html": "<div class=\"zp1-card zp1-bento\">\n  <div class=\"zp1-bento-card full\" style=\"padding:8px 12px;\">\n    <div class=\"zp1-row\">\n      <div style=\"display:flex; align-items:center; gap:6px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><circle cx=\"11\" cy=\"11\" r=\"8\"></circle><line x1=\"21\" y1=\"21\" x2=\"16.65\" y2=\"16.65\"></line></svg> <span class=\"zp1-text-muted\" style=\"font-size:11px;\">Pesquisar cliphist...</span></div>\n      <span class=\"zp1-pill\">4 Clipes</span>\n    </div>\n  </div>\n  <div class=\"zp1-bento-grid\">\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\"><span class=\"zp1-pill zp1-pill-muted\">CMD</span><div style=\"display:flex; gap:4px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg> <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></div></div>\n      <div class=\"zp1-font-mono zp1-truncate\" style=\"font-size:11px; margin-top:2px;\">cargo test -p zenith-wayland</div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\"><span class=\"zp1-pill\">URL</span><div style=\"display:flex; gap:4px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg> <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></div></div>\n      <div class=\"zp1-truncate\" style=\"font-size:11px; margin-top:2px;\">https://github.com/zenith-shell/zenith</div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\"><span class=\"zp1-pill zp1-pill-success\">LUAU</span><div style=\"display:flex; gap:4px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg> <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></div></div>\n      <div class=\"zp1-font-mono zp1-truncate\" style=\"font-size:11px; margin-top:2px;\">local Theme = Zenith.import(\"core/theme\")</div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\"><span class=\"zp1-pill zp1-pill-warning\">COLOR</span><div style=\"display:flex; gap:4px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg> <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"3 6 5 6 21 6\"></polyline><path d=\"M19 6v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V6m3 0V4a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2\"></path></svg></div></div>\n      <div class=\"zp1-font-mono zp1-truncate\" style=\"font-size:11px; margin-top:2px;\">#cba6f7</div>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 4,
        "id": "Clipboard-v4",
        "style": "Compact Mono",
        "description": "Interface monospace técnica de buffers de memória com identificadores numéricos e comandos de terminal.",
        "html": "<div class=\"zp1-card zp1-mono\">\n  <div class=\"zp1-mono-header\">\n    <span>[CLIPHIST // 4 SLOTS]</span>\n    <span>MEM: 12KB</span>\n  </div>\n  <div style=\"color:var(--text-muted); margin-top:2px;\">QUERY: [____________________]</div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px; margin-top:2px; display:flex; flex-direction:column; gap:4px;\">\n    <div class=\"zp1-row\">\n      <span class=\"zp1-truncate\">01 [CMD] cargo test -p zenith-wayland</span>\n      <span>[CP][DEL]</span>\n    </div>\n    <div class=\"zp1-row\">\n      <span class=\"zp1-truncate\">02 [URL] github.com/zenith-shell/zenith</span>\n      <span>[CP][DEL]</span>\n    </div>\n    <div class=\"zp1-row\">\n      <span class=\"zp1-truncate\">03 [LUA] local Theme = Zenith.import...</span>\n      <span>[CP][DEL]</span>\n    </div>\n    <div class=\"zp1-row\">\n      <span class=\"zp1-truncate\">04 [HEX] #cba6f7 (Catppuccin Mauve)</span>\n      <span>[CP][DEL]</span>\n    </div>\n  </div>\n  <div class=\"zp1-row\" style=\"margin-top:2px; font-size:10px; color:var(--text-muted);\">\n    <span>SELECT: ENTER</span>\n    <span>DELETE: BACKSPACE</span>\n  </div>\n</div>"
      },
      {
        "variant": 5,
        "id": "Clipboard-v5",
        "style": "Expressive Accent",
        "description": "Header hero chamativo em gradiente tonal com contador de itens, campo de busca com borda de destaque e botões de ação vibrantes.",
        "html": "<div class=\"zp1-card zp1-expressive\">\n  <div class=\"zp1-hero-header\">\n    <div>\n      <div style=\"font-size:11px; text-transform:uppercase; letter-spacing:0.8px; opacity:0.85;\">Área de Transferência</div>\n      <div style=\"font-size:18px; font-weight:700;\">4 Itens Salvos</div>\n    </div>\n    <div style=\"font-size:24px; font-weight:800; font-family:var(--font-mono);\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2\"></path><rect x=\"8\" y=\"2\" width=\"8\" height=\"4\" rx=\"1\"></rect></svg></div>\n  </div>\n  <div class=\"zp1-expressive-body\">\n    <div class=\"zp1-input-box\" style=\"border-color:var(--primary);\">\n      <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><circle cx=\"11\" cy=\"11\" r=\"8\"></circle><line x1=\"21\" y1=\"21\" x2=\"16.65\" y2=\"16.65\"></line></svg>\n      <span style=\"font-size:12px; font-weight:500;\">Filtrar histórico...</span>\n    </div>\n    <div class=\"zp1-list\">\n      <div class=\"zp1-list-item\" style=\"border-left:3px solid var(--primary);\">\n        <div style=\"min-width:0;\">\n          <div style=\"font-size:10px; color:var(--primary); font-weight:700;\">COMANDO TERMINAL</div>\n          <div class=\"zp1-truncate zp1-font-mono\" style=\"font-size:11px;\">cargo test -p zenith-wayland</div>\n        </div>\n        <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg> Copiar</button>\n      </div>\n      <div class=\"zp1-list-item\" style=\"border-left:3px solid var(--primary-companion);\">\n        <div style=\"min-width:0;\">\n          <div style=\"font-size:10px; color:var(--primary-companion); font-weight:700;\">WEBSITE / REPO</div>\n          <div class=\"zp1-truncate\" style=\"font-size:11px;\">https://github.com/zenith-shell/zenith</div>\n        </div>\n        <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></button>\n      </div>\n      <div class=\"zp1-list-item\" style=\"border-left:3px solid var(--success);\">\n        <div style=\"min-width:0;\">\n          <div style=\"font-size:10px; color:var(--success); font-weight:700;\">SNIPPET LUAU</div>\n          <div class=\"zp1-truncate zp1-font-mono\" style=\"font-size:11px;\">local Theme = Zenith.import(\"core/theme\")</div>\n        </div>\n        <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></button>\n      </div>\n      <div class=\"zp1-list-item\" style=\"border-left:3px solid var(--warning);\">\n        <div style=\"min-width:0;\">\n          <div style=\"font-size:10px; color:var(--warning); font-weight:700;\">CÓDIGO HEX</div>\n          <div class=\"zp1-truncate zp1-font-mono\" style=\"font-size:11px;\">#cba6f7</div>\n        </div>\n        <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"9\" y=\"9\" width=\"13\" height=\"13\" rx=\"2\"></rect><path d=\"M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1\"></path></svg></button>\n      </div>\n    </div>\n  </div>\n</div>"
      }
    ]
  },
  {
    "id": "ControlCenter",
    "label": "Central de Controle",
    "category": "Sistema",
    "linkedWidget": "control_center",
    "variations": [
      {
        "variant": 1,
        "id": "ControlCenter-v1",
        "style": "Glass Aurora",
        "description": "Cartão vidro fosco com specular highlight, 4 toggles rápidos em cápsula, sliders suaves e mini player translúcido.",
        "html": "<div class=\"zp1-card zp1-glass\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"3\"></circle><path d=\"M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 2-2 2 2 0 0 1 2 2v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09a1.65 1.65 0 0 0-1.51 1z\"></path></svg> <span>Central de Controle</span></div>\n    <span class=\"zp1-aurora-badge\">Zenith OS</span>\n  </div>\n  <div style=\"display:grid; grid-template-columns:1fr 1fr; gap:8px;\">\n    <div class=\"zp1-list-item active\" style=\"padding:8px 10px;\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M5 12.55a11 11 0 0 1 14.08 0\"></path><path d=\"M1.42 9a16 16 0 0 1 21.16 0\"></path><path d=\"M8.53 16.11a6 6 0 0 1 6.95 0\"></path><line x1=\"12\" y1=\"20\" x2=\"12.01\" y2=\"20\"></line></svg> <span>Wi-Fi</span></div>\n      <div class=\"zp1-switch active\"><div class=\"zp1-switch-thumb\"></div></div>\n    </div>\n    <div class=\"zp1-list-item active\" style=\"padding:8px 10px;\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"6.5 6.5 17.5 17.5 12 23 12 1 17.5 6.5 6.5 17.5\"></polyline></svg> <span>Bluetooth</span></div>\n      <div class=\"zp1-switch active\"><div class=\"zp1-switch-thumb\"></div></div>\n    </div>\n    <div class=\"zp1-list-item\" style=\"padding:8px 10px;\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z\"></path></svg> <span>DND</span></div>\n      <div class=\"zp1-switch\"><div class=\"zp1-switch-thumb\"></div></div>\n    </div>\n    <div class=\"zp1-list-item active\" style=\"padding:8px 10px;\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"5\"></circle><line x1=\"12\" y1=\"1\" x2=\"12\" y2=\"3\"></line><line x1=\"12\" y1=\"21\" x2=\"12\" y2=\"23\"></line><line x1=\"4.22\" y1=\"4.22\" x2=\"5.64\" y2=\"5.64\"></line><line x1=\"18.36\" y1=\"18.36\" x2=\"19.78\" y2=\"19.78\"></line><line x1=\"1\" y1=\"12\" x2=\"3\" y2=\"12\"></line><line x1=\"21\" y1=\"12\" x2=\"23\" y2=\"12\"></line><line x1=\"4.22\" y1=\"19.78\" x2=\"5.64\" y2=\"18.36\"></line><line x1=\"18.36\" y1=\"5.64\" x2=\"19.78\" y2=\"4.22\"></line></svg> <span>Escuro</span></div>\n      <div class=\"zp1-switch active\"><div class=\"zp1-switch-thumb\"></div></div>\n    </div>\n  </div>\n  <div class=\"zp1-slider\">\n    <div class=\"zp1-slider-meta\"><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"11 5 6 9 2 9 2 15 6 15 11 19 11 5\"></polygon><path d=\"M15.54 8.46a5 5 0 0 1 0 7.07\"></path><path d=\"M19.07 4.93a10 10 0 0 1 0 14.14\"></path></svg> Volume de Saída</span><span>68%</span></div>\n    <div class=\"zp1-track\"><div class=\"zp1-track-fill zp1-track-fill-aurora\" style=\"width: 68%;\"></div></div>\n  </div>\n  <div class=\"zp1-slider\">\n    <div class=\"zp1-slider-meta\"><span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"5\"></circle><line x1=\"12\" y1=\"1\" x2=\"12\" y2=\"3\"></line><line x1=\"12\" y1=\"21\" x2=\"12\" y2=\"23\"></line><line x1=\"4.22\" y1=\"4.22\" x2=\"5.64\" y2=\"5.64\"></line><line x1=\"18.36\" y1=\"18.36\" x2=\"19.78\" y2=\"19.78\"></line><line x1=\"1\" y1=\"12\" x2=\"3\" y2=\"12\"></line><line x1=\"21\" y1=\"12\" x2=\"23\" y2=\"12\"></line><line x1=\"4.22\" y1=\"19.78\" x2=\"5.64\" y2=\"18.36\"></line><line x1=\"18.36\" y1=\"5.64\" x2=\"19.78\" y2=\"4.22\"></line></svg> Brilho da Tela</span><span>80%</span></div>\n    <div class=\"zp1-track\"><div class=\"zp1-track-fill\" style=\"width: 80%; background:var(--warning);\"></div></div>\n  </div>\n  <div class=\"zp1-row\" style=\"background:var(--surface-variant); padding:8px 10px; border-radius:10px; border:1px solid var(--outline);\">\n    <div style=\"display:flex; align-items:center; gap:10px; min-width:0;\">\n      <div style=\"width:28px; height:28px; border-radius:6px; background:var(--aurora); display:flex; align-items:center; justify-content:center; color:var(--on-primary);\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg></div>\n      <div style=\"min-width:0;\">\n        <div class=\"zp1-truncate\" style=\"font-weight:600; font-size:12px;\">Midnight City</div>\n        <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:10px;\">M83 • Tocando</div>\n      </div>\n    </div>\n    <div style=\"display:flex; align-items:center; gap:6px;\">\n      <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"19 20 9 12 19 4 19 20\"></polygon><line x1=\"5\" y1=\"19\" x2=\"5\" y2=\"5\"></line></svg></button>\n      <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\" style=\"border-radius:50%; width:26px; height:26px; padding:0;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"6\" y=\"4\" width=\"4\" height=\"16\"></rect><rect x=\"14\" y=\"4\" width=\"4\" height=\"16\"></rect></svg></button>\n      <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"5 4 15 12 5 20 5 4\"></polygon><line x1=\"19\" y1=\"5\" x2=\"19\" y2=\"19\"></line></svg></button>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 2,
        "id": "ControlCenter-v2",
        "style": "Minimal Flat",
        "description": "Visual minimalista matte editorial com 4 toggles geométricos, sliders finos hairline e mini player de 1 linha.",
        "html": "<div class=\"zp1-card zp1-minimal\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\" style=\"font-size:13px; font-weight:600; letter-spacing:0.3px;\">CENTRAL DE CONTROLE</div>\n    <span class=\"zp1-text-muted\">Atalhos</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"display:grid; grid-template-columns:repeat(4, 1fr); gap:6px; text-align:center;\">\n    <div class=\"zp1-btn\" style=\"border-color:var(--primary); color:var(--primary); padding:6px 2px; flex-direction:column; gap:2px; font-size:10px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M5 12.55a11 11 0 0 1 14.08 0\"></path><path d=\"M1.42 9a16 16 0 0 1 21.16 0\"></path><path d=\"M8.53 16.11a6 6 0 0 1 6.95 0\"></path><line x1=\"12\" y1=\"20\" x2=\"12.01\" y2=\"20\"></line></svg> Wi-Fi</div>\n    <div class=\"zp1-btn\" style=\"border-color:var(--primary); color:var(--primary); padding:6px 2px; flex-direction:column; gap:2px; font-size:10px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"6.5 6.5 17.5 17.5 12 23 12 1 17.5 6.5 6.5 17.5\"></polyline></svg> BT</div>\n    <div class=\"zp1-btn\" style=\"color:var(--text-muted); padding:6px 2px; flex-direction:column; gap:2px; font-size:10px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z\"></path></svg> DND</div>\n    <div class=\"zp1-btn\" style=\"border-color:var(--primary); color:var(--primary); padding:6px 2px; flex-direction:column; gap:2px; font-size:10px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"5\"></circle><line x1=\"12\" y1=\"1\" x2=\"12\" y2=\"3\"></line><line x1=\"12\" y1=\"21\" x2=\"12\" y2=\"23\"></line><line x1=\"4.22\" y1=\"4.22\" x2=\"5.64\" y2=\"5.64\"></line><line x1=\"18.36\" y1=\"18.36\" x2=\"19.78\" y2=\"19.78\"></line><line x1=\"1\" y1=\"12\" x2=\"3\" y2=\"12\"></line><line x1=\"21\" y1=\"12\" x2=\"23\" y2=\"12\"></line><line x1=\"4.22\" y1=\"19.78\" x2=\"5.64\" y2=\"18.36\"></line><line x1=\"18.36\" y1=\"5.64\" x2=\"19.78\" y2=\"4.22\"></line></svg> Dark</div>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-slider\">\n    <div class=\"zp1-slider-meta\"><span>Volume</span><span>68%</span></div>\n    <div class=\"zp1-track\" style=\"height:4px;\"><div class=\"zp1-track-fill\" style=\"width: 68%;\"></div></div>\n  </div>\n  <div class=\"zp1-slider\">\n    <div class=\"zp1-slider-meta\"><span>Brilho</span><span>80%</span></div>\n    <div class=\"zp1-track\" style=\"height:4px;\"><div class=\"zp1-track-fill\" style=\"width: 80%; background:var(--text-muted);\"></div></div>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\" style=\"font-size:11px;\">\n    <span class=\"zp1-truncate\">▶ Midnight City - M83</span>\n    <span class=\"zp1-text-muted\">01:48 / 03:54</span>\n  </div>\n</div>"
      },
      {
        "variant": 3,
        "id": "ControlCenter-v3",
        "style": "Bento Pill",
        "description": "Mosaico modular bento com quadrantes de toggles, pílulas de status e mini player incorporado.",
        "html": "<div class=\"zp1-card zp1-bento\">\n  <div class=\"zp1-bento-grid\">\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M5 12.55a11 11 0 0 1 14.08 0\"></path><path d=\"M1.42 9a16 16 0 0 1 21.16 0\"></path><path d=\"M8.53 16.11a6 6 0 0 1 6.95 0\"></path><line x1=\"12\" y1=\"20\" x2=\"12.01\" y2=\"20\"></line></svg> <span class=\"zp1-pill zp1-pill-success\">ON</span></div>\n      <div style=\"font-weight:600; font-size:12px; margin-top:2px;\">Wi-Fi</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">Zenith-5G</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"6.5 6.5 17.5 17.5 12 23 12 1 17.5 6.5 6.5 17.5\"></polyline></svg> <span class=\"zp1-pill zp1-pill-success\">ON</span></div>\n      <div style=\"font-weight:600; font-size:12px; margin-top:2px;\">Bluetooth</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">Sony XM5</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z\"></path></svg> <span class=\"zp1-pill zp1-pill-muted\">OFF</span></div>\n      <div style=\"font-weight:600; font-size:12px; margin-top:2px;\">Não Perturbe</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">Desativado</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"5\"></circle><line x1=\"12\" y1=\"1\" x2=\"12\" y2=\"3\"></line><line x1=\"12\" y1=\"21\" x2=\"12\" y2=\"23\"></line><line x1=\"4.22\" y1=\"4.22\" x2=\"5.64\" y2=\"5.64\"></line><line x1=\"18.36\" y1=\"18.36\" x2=\"19.78\" y2=\"19.78\"></line><line x1=\"1\" y1=\"12\" x2=\"3\" y2=\"12\"></line><line x1=\"21\" y1=\"12\" x2=\"23\" y2=\"12\"></line><line x1=\"4.22\" y1=\"19.78\" x2=\"5.64\" y2=\"18.36\"></line><line x1=\"18.36\" y1=\"5.64\" x2=\"19.78\" y2=\"4.22\"></line></svg> <span class=\"zp1-pill zp1-pill-success\">DARK</span></div>\n      <div style=\"font-weight:600; font-size:12px; margin-top:2px;\">Modo Escuro</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">Matugen</span>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\"><span class=\"zp1-text-muted\">Volume 68%</span><span class=\"zp1-text-muted\">Brilho 80%</span></div>\n      <div class=\"zp1-track\" style=\"margin-top:2px;\"><div class=\"zp1-track-fill\" style=\"width: 68%;\"></div></div>\n      <div class=\"zp1-track\" style=\"margin-top:4px;\"><div class=\"zp1-track-fill\" style=\"width: 80%; background:var(--primary-companion);\"></div></div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg> <span style=\"font-weight:600; font-size:12px;\">Midnight City</span></div>\n        <span class=\"zp1-pill\">M83</span>\n      </div>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 4,
        "id": "ControlCenter-v4",
        "style": "Compact Mono",
        "description": "Painel de telemetria industrial monospace com toggles em matriz ASCII e controles diretos de hardware.",
        "html": "<div class=\"zp1-card zp1-mono\">\n  <div class=\"zp1-mono-header\">\n    <span>[SYS.CONTROL // DASH-01]</span>\n    <span>HYPRLAND</span>\n  </div>\n  <div style=\"margin-top:2px; display:flex; flex-direction:column; gap:4px;\">\n    <div class=\"zp1-row\"><span>NET.WIFI: [ON]</span><span>BT.BLUEZ: [ON]</span></div>\n    <div class=\"zp1-row\"><span>DND.MODE: [OFF]</span><span>DARK.UI:  [ON]</span></div>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px; margin-top:2px;\">\n    <div class=\"zp1-row\"><span>VOL.MASTER</span><span>[████████████░░░░] 68%</span></div>\n    <div class=\"zp1-row\"><span>BL.BACKLGT</span><span>[████████████████] 80%</span></div>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px;\">\n    <div style=\"color:var(--text-muted); font-size:10px;\">MPRIS.TRACK:</div>\n    <div class=\"zp1-row\"><span>> MIDNIGHT CITY - M83</span><span>[PLAYING]</span></div>\n  </div>\n</div>"
      },
      {
        "variant": 5,
        "id": "ControlCenter-v5",
        "style": "Expressive Accent",
        "description": "Header hero vibrante com gradiente tonal de alto contraste, botões táteis expressivos e mini player com arte.",
        "html": "<div class=\"zp1-card zp1-expressive\">\n  <div class=\"zp1-hero-header\">\n    <div>\n      <div style=\"font-size:11px; text-transform:uppercase; letter-spacing:0.8px; opacity:0.85;\">Painel de Sistema</div>\n      <div style=\"font-size:18px; font-weight:700;\">Central de Controle</div>\n    </div>\n    <div style=\"font-size:24px; font-weight:800; font-family:var(--font-mono);\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"3\"></circle><path d=\"M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 2-2 2 2 0 0 1 2 2v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09a1.65 1.65 0 0 0-1.51 1z\"></path></svg></div>\n  </div>\n  <div class=\"zp1-expressive-body\">\n    <div style=\"display:grid; grid-template-columns:1fr 1fr; gap:8px;\">\n      <button class=\"zp1-btn zp1-btn-primary\" style=\"padding:10px; justify-content:flex-start; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M5 12.55a11 11 0 0 1 14.08 0\"></path><path d=\"M1.42 9a16 16 0 0 1 21.16 0\"></path><path d=\"M8.53 16.11a6 6 0 0 1 6.95 0\"></path><line x1=\"12\" y1=\"20\" x2=\"12.01\" y2=\"20\"></line></svg> <b>Wi-Fi Ativo</b></button>\n      <button class=\"zp1-btn zp1-btn-primary\" style=\"padding:10px; justify-content:flex-start; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"6.5 6.5 17.5 17.5 12 23 12 1 17.5 6.5 6.5 17.5\"></polyline></svg> <b>BT Pareado</b></button>\n      <button class=\"zp1-btn\" style=\"padding:10px; justify-content:flex-start; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z\"></path></svg> DND Silencioso</button>\n      <button class=\"zp1-btn zp1-btn-primary\" style=\"padding:10px; justify-content:flex-start; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><circle cx=\"12\" cy=\"12\" r=\"5\"></circle><line x1=\"12\" y1=\"1\" x2=\"12\" y2=\"3\"></line><line x1=\"12\" y1=\"21\" x2=\"12\" y2=\"23\"></line><line x1=\"4.22\" y1=\"4.22\" x2=\"5.64\" y2=\"5.64\"></line><line x1=\"18.36\" y1=\"18.36\" x2=\"19.78\" y2=\"19.78\"></line><line x1=\"1\" y1=\"12\" x2=\"3\" y2=\"12\"></line><line x1=\"21\" y1=\"12\" x2=\"23\" y2=\"12\"></line><line x1=\"4.22\" y1=\"19.78\" x2=\"5.64\" y2=\"18.36\"></line><line x1=\"18.36\" y1=\"5.64\" x2=\"19.78\" y2=\"4.22\"></line></svg> <b>Modo Escuro</b></button>\n    </div>\n    <div class=\"zp1-slider\">\n      <div class=\"zp1-slider-meta\"><span style=\"font-weight:600;\">Volume 68%</span><span>Fones de Ouvido</span></div>\n      <div class=\"zp1-track\" style=\"height:8px;\"><div class=\"zp1-track-fill\" style=\"width: 68%;\"></div></div>\n    </div>\n    <div class=\"zp1-slider\">\n      <div class=\"zp1-slider-meta\"><span style=\"font-weight:600;\">Brilho 80%</span><span>eDP-1</span></div>\n      <div class=\"zp1-track\" style=\"height:8px;\"><div class=\"zp1-track-fill\" style=\"width: 80%; background:var(--primary-companion);\"></div></div>\n    </div>\n    <div style=\"background:var(--surface-variant); padding:8px 10px; border-radius:10px; display:flex; align-items:center; justify-content:space-between;\">\n      <div style=\"display:flex; align-items:center; gap:8px;\">\n        <span style=\"font-size:16px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg></span>\n        <div><div style=\"font-weight:700; font-size:12px;\">Midnight City</div><div class=\"zp1-text-muted\">M83</div></div>\n      </div>\n      <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\" style=\"border-radius:50%; width:28px; height:28px; padding:0;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"6\" y=\"4\" width=\"4\" height=\"16\"></rect><rect x=\"14\" y=\"4\" width=\"4\" height=\"16\"></rect></svg></button>\n    </div>\n  </div>\n</div>"
      }
    ]
  },
  {
    "id": "ErrorLog",
    "label": "Log de Erros",
    "category": "Sistema",
    "linkedWidget": "degraded",
    "variations": [
      {
        "variant": 1,
        "id": "ErrorLog-v1",
        "style": "Glass Aurora",
        "description": "Cartão vidro fosco com aura de advertência translúcida, contador de falhas com specular e entradas de journalctl destacadas.",
        "html": "<div class=\"zp1-card zp1-glass\" style=\"border-color:rgba(243, 139, 168, 0.3);\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3Z\"></path><line x1=\"12\" y1=\"9\" x2=\"12\" y2=\"13\"></line><line x1=\"12\" y1=\"17\" x2=\"12.01\" y2=\"17\"></line></svg> <span style=\"color:var(--error);\">Log de Erros</span></div>\n    <span class=\"zp1-pill zp1-pill-error\">3 Falhas</span>\n  </div>\n  <div class=\"zp1-row\" style=\"background:rgba(243, 139, 168, 0.1); border:1px solid rgba(243, 139, 168, 0.2); padding:8px 10px; border-radius:10px;\">\n    <div>\n      <div style=\"font-weight:600; color:var(--error);\">Estado Degradado</div>\n      <div class=\"zp1-text-muted\" style=\"font-size:11px;\">1 unit systemd em falha</div>\n    </div>\n    <span class=\"zp1-pill zp1-pill-error\">systemd</span>\n  </div>\n  <div style=\"font-size:11px; font-weight:600; color:var(--text-muted); text-transform:uppercase; letter-spacing:0.5px;\">Entradas Recentes (journalctl -p err)</div>\n  <div class=\"zp1-list\">\n    <div class=\"zp1-list-item\" style=\"flex-direction:column; align-items:flex-start; gap:2px;\">\n      <div class=\"zp1-row\" style=\"width:100%;\"><span class=\"zp1-font-mono\" style=\"color:var(--error); font-weight:700;\">user-backup.service</span><span class=\"zp1-text-xs zp1-text-muted\">08:14:22</span></div>\n      <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:11px;\">Unit entered failed state (code 1)</div>\n    </div>\n    <div class=\"zp1-list-item\" style=\"flex-direction:column; align-items:flex-start; gap:2px;\">\n      <div class=\"zp1-row\" style=\"width:100%;\"><span class=\"zp1-font-mono\" style=\"color:var(--warning); font-weight:700;\">pipewire-pulse</span><span class=\"zp1-text-xs zp1-text-muted\">08:16:05</span></div>\n      <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:11px;\">Buffer underrun detected on default audio sink</div>\n    </div>\n    <div class=\"zp1-list-item\" style=\"flex-direction:column; align-items:flex-start; gap:2px;\">\n      <div class=\"zp1-row\" style=\"width:100%;\"><span class=\"zp1-font-mono\" style=\"color:var(--error); font-weight:700;\">hyprland</span><span class=\"zp1-text-xs zp1-text-muted\">08:19:40</span></div>\n      <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:11px;\">Failed to acquire target output layer surface</div>\n    </div>\n  </div>\n  <div class=\"zp1-row\" style=\"margin-top:2px;\">\n    <button class=\"zp1-btn zp1-btn-sm\" style=\"flex:1;\">Copiar Diagnóstico</button>\n    <button class=\"zp1-btn zp1-btn-sm\" style=\"flex:1;\">Limpar Logs</button>\n  </div>\n</div>"
      },
      {
        "variant": 2,
        "id": "ErrorLog-v2",
        "style": "Minimal Flat",
        "description": "Visual minimalista editorial escuro, lista em hairline fina, carimbos de data/hora discretos e status compacto.",
        "html": "<div class=\"zp1-card zp1-minimal\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\" style=\"font-size:13px; font-weight:600; letter-spacing:0.3px;\">LOG DE ERROS</div>\n    <span style=\"color:var(--error); font-weight:600; font-size:11px;\">● 3 erros</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"font-size:12px; color:var(--text-muted);\">\n    Unit falha: <b style=\"color:var(--error);\">user-backup.service</b> (exit:1)\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"display:flex; flex-direction:column; gap:6px;\">\n    <div>\n      <div class=\"zp1-row\"><span class=\"zp1-font-mono\" style=\"font-size:11px; color:var(--error);\">user-backup.service</span><span class=\"zp1-text-xs zp1-text-muted\">08:14</span></div>\n      <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:11px;\">Unit entered failed state (code 1)</div>\n    </div>\n    <hr class=\"zp1-minimal-divider\" />\n    <div>\n      <div class=\"zp1-row\"><span class=\"zp1-font-mono\" style=\"font-size:11px; color:var(--warning);\">pipewire</span><span class=\"zp1-text-xs zp1-text-muted\">08:16</span></div>\n      <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:11px;\">Buffer underrun detected on default audio sink</div>\n    </div>\n    <hr class=\"zp1-minimal-divider\" />\n    <div>\n      <div class=\"zp1-row\"><span class=\"zp1-font-mono\" style=\"font-size:11px; color:var(--error);\">hyprland</span><span class=\"zp1-text-xs zp1-text-muted\">08:19</span></div>\n      <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:11px;\">Failed to acquire target output layer surface</div>\n    </div>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\" style=\"font-size:11px;\">\n    <span class=\"zp1-text-muted\">journalctl -p err</span>\n    <span style=\"color:var(--primary); cursor:pointer;\">Atualizar</span>\n  </div>\n</div>"
      },
      {
        "variant": 3,
        "id": "ErrorLog-v3",
        "style": "Bento Pill",
        "description": "Grid bento com pílulas de alerta destacadas, sub-card de unit falha e entradas em cartões modulares.",
        "html": "<div class=\"zp1-card zp1-bento\">\n  <div class=\"zp1-bento-grid\">\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3Z\"></path><line x1=\"12\" y1=\"9\" x2=\"12\" y2=\"13\"></line><line x1=\"12\" y1=\"17\" x2=\"12.01\" y2=\"17\"></line></svg> <span class=\"zp1-pill zp1-pill-error\">3 ERROS</span></div>\n      <div style=\"font-size:18px; font-weight:700; color:var(--error); margin-top:2px;\">Degradado</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">Sistema com falhas</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><span class=\"zp1-text-muted\">UNIT</span><span class=\"zp1-pill zp1-pill-error\">EXIT 1</span></div>\n      <div class=\"zp1-truncate\" style=\"font-weight:600; font-size:11px; margin-top:2px;\">user-backup</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">Falha ao iniciar</span>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\"><span class=\"zp1-pill zp1-pill-error\">ERR 1</span><span class=\"zp1-text-xs zp1-text-muted\">08:14:22</span></div>\n      <div class=\"zp1-font-mono zp1-truncate\" style=\"font-size:11px;\">user-backup.service: Unit entered failed state (code 1)</div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\"><span class=\"zp1-pill zp1-pill-warning\">WARN 2</span><span class=\"zp1-text-xs zp1-text-muted\">08:16:05</span></div>\n      <div class=\"zp1-font-mono zp1-truncate\" style=\"font-size:11px;\">pipewire: Buffer underrun detected on default audio sink</div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\"><span class=\"zp1-pill zp1-pill-error\">ERR 3</span><span class=\"zp1-text-xs zp1-text-muted\">08:19:40</span></div>\n      <div class=\"zp1-font-mono zp1-truncate\" style=\"font-size:11px;\">hyprland: Failed to acquire target output layer surface</div>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 4,
        "id": "ErrorLog-v4",
        "style": "Compact Mono",
        "description": "Log de console industrial monospace direto do systemd com formatação de terminal e códigos de saída.",
        "html": "<div class=\"zp1-card zp1-mono\">\n  <div class=\"zp1-mono-header\" style=\"color:var(--error); border-color:var(--error);\">\n    <span>[SYS.LOG // DEGRADED]</span>\n    <span>FAIL: 03</span>\n  </div>\n  <div style=\"margin-top:2px;\">\n    <div style=\"color:var(--error); font-weight:700;\">FAILED UNITS (1):</div>\n    <div>* user-backup.service [EXIT_STATUS=1]</div>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px; margin-top:2px;\">\n    <div style=\"color:var(--text-muted); font-size:10px;\">JOURNALCTL -P ERR --USER:</div>\n    <div style=\"color:var(--error); margin-top:2px;\">! 08:14:22 [systemd] user-backup.service failed</div>\n    <div style=\"color:var(--warning);\">! 08:16:05 [pipewire] buffer underrun detected</div>\n    <div style=\"color:var(--error);\">! 08:19:40 [hyprland] acquire layer surface fail</div>\n  </div>\n  <div class=\"zp1-row\" style=\"margin-top:4px; border-top:1px dashed var(--outline); padding-top:4px;\">\n    <span>[COPY DUMP]</span>\n    <span>[RELOAD UNITS]</span>\n    <span>[CLEAR]</span>\n  </div>\n</div>"
      },
      {
        "variant": 5,
        "id": "ErrorLog-v5",
        "style": "Expressive Accent",
        "description": "Header hero vibrante com gradiente de alerta em tons de erro, cartões de erro detalhados e botões de ação com IA.",
        "html": "<div class=\"zp1-card zp1-expressive\">\n  <div class=\"zp1-hero-header\" style=\"background:linear-gradient(135deg, var(--error), #fab387);\">\n    <div>\n      <div style=\"font-size:11px; text-transform:uppercase; letter-spacing:0.8px; opacity:0.85;\">Diagnóstico do Sistema</div>\n      <div style=\"font-size:18px; font-weight:700;\">3 Falhas Ativas</div>\n    </div>\n    <div style=\"font-size:24px; font-weight:800; font-family:var(--font-mono);\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"m21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 1.73-3Z\"></path><line x1=\"12\" y1=\"9\" x2=\"12\" y2=\"13\"></line><line x1=\"12\" y1=\"17\" x2=\"12.01\" y2=\"17\"></line></svg></div>\n  </div>\n  <div class=\"zp1-expressive-body\">\n    <div style=\"background:rgba(243, 139, 168, 0.15); border:1px solid var(--error); padding:10px 12px; border-radius:12px;\">\n      <div class=\"zp1-row\"><b style=\"color:var(--error);\">user-backup.service</b><span class=\"zp1-pill zp1-pill-error\">Falhou (1)</span></div>\n      <div class=\"zp1-text-muted\" style=\"margin-top:2px; font-size:11px;\">Falha na execução da tarefa de sincronização.</div>\n    </div>\n    <div class=\"zp1-list\">\n      <div class=\"zp1-list-item\" style=\"border-left:3px solid var(--warning);\">\n        <div style=\"min-width:0;\">\n          <div style=\"font-weight:700; font-size:11px; color:var(--warning);\">PIPEWIRE-PULSE</div>\n          <div class=\"zp1-truncate\" style=\"font-size:11px;\">Buffer underrun detected on default audio sink</div>\n        </div>\n      </div>\n      <div class=\"zp1-list-item\" style=\"border-left:3px solid var(--error);\">\n        <div style=\"min-width:0;\">\n          <div style=\"font-weight:700; font-size:11px; color:var(--error);\">HYPRLAND LAYER</div>\n          <div class=\"zp1-truncate\" style=\"font-size:11px;\">Failed to acquire target output layer surface</div>\n        </div>\n      </div>\n    </div>\n    <div class=\"zp1-row\">\n      <button class=\"zp1-btn zp1-btn-primary\" style=\"flex:1;\">Diagnosticar com IA</button>\n      <button class=\"zp1-btn\" style=\"flex:1;\">Reiniciar Units</button>\n    </div>\n  </div>\n</div>"
      }
    ]
  },
  {
    "id": "Expose",
    "label": "Exposé (Janelas)",
    "category": "Janelas",
    "linkedWidget": "overview",
    "variations": [
      {
        "variant": 1,
        "id": "Expose-v1",
        "style": "Glass Aurora",
        "description": "Cartão vidro fosco com specular highlight, filtro por workspaces com badge aurora e grade de janelas ativas.",
        "html": "<div class=\"zp1-card zp1-glass\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"3\" width=\"18\" height=\"18\" rx=\"2\"></rect><line x1=\"3\" y1=\"9\" x2=\"21\" y2=\"9\"></line><line x1=\"9\" y1=\"21\" x2=\"9\" y2=\"9\"></line></svg> <span>Exposé de Janelas</span></div>\n    <span class=\"zp1-aurora-badge\">4 Abertas</span>\n  </div>\n  <div style=\"display:flex; gap:6px;\">\n    <span class=\"zp1-pill\" style=\"background:var(--aurora); color:var(--on-primary); cursor:pointer;\">Todos (4)</span>\n    <span class=\"zp1-pill zp1-pill-muted\" style=\"cursor:pointer;\">WS 1</span>\n    <span class=\"zp1-pill zp1-pill-muted\" style=\"cursor:pointer;\">WS 2</span>\n    <span class=\"zp1-pill zp1-pill-muted\" style=\"cursor:pointer;\">WS 3</span>\n  </div>\n  <div class=\"zp1-list\">\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px; min-width:0;\">\n        <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"16 18 22 12 16 6\"></polyline><polyline points=\"8 6 2 12 8 18\"></polyline></svg>\n        <div style=\"min-width:0;\">\n          <div style=\"font-weight:600; font-size:12px;\">Neovim</div>\n          <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:10px;\">zenith-runtime/src/lib.rs • WS 1</div>\n        </div>\n      </div>\n      <button class=\"zp1-btn zp1-btn-sm zp1-btn-primary\">Focar</button>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px; min-width:0;\">\n        <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"3\" width=\"18\" height=\"18\" rx=\"2\"></rect><line x1=\"3\" y1=\"9\" x2=\"21\" y2=\"9\"></line><line x1=\"9\" y1=\"21\" x2=\"9\" y2=\"9\"></line></svg>\n        <div style=\"min-width:0;\">\n          <div style=\"font-weight:600; font-size:12px;\">Brave Browser</div>\n          <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:10px;\">Zenith-Shell Documentation • WS 2</div>\n        </div>\n      </div>\n      <button class=\"zp1-btn zp1-btn-sm\">Focar</button>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px; min-width:0;\">\n        <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"4 17 10 11 4 5\"></polyline><line x1=\"12\" y1=\"19\" x2=\"20\" y2=\"19\"></line></svg>\n        <div style=\"min-width:0;\">\n          <div style=\"font-weight:600; font-size:12px;\">Foot Terminal</div>\n          <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:10px;\">journalctl -f • WS 1</div>\n        </div>\n      </div>\n      <button class=\"zp1-btn zp1-btn-sm\">Focar</button>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px; min-width:0;\">\n        <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg>\n        <div style=\"min-width:0;\">\n          <div style=\"font-weight:600; font-size:12px;\">Spotify</div>\n          <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:10px;\">Daft Punk - Tron Legacy • WS 3</div>\n        </div>\n      </div>\n      <button class=\"zp1-btn zp1-btn-sm\">Focar</button>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 2,
        "id": "Expose-v2",
        "style": "Minimal Flat",
        "description": "Visual minimalista matte editorial com alternância direta de foco por teclado e divisórias sutis.",
        "html": "<div class=\"zp1-card zp1-minimal\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\" style=\"font-size:13px; font-weight:600; letter-spacing:0.3px;\">JANELAS ATIVAS</div>\n    <span class=\"zp1-text-muted\">4 clientes</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\" style=\"font-size:11px; color:var(--text-muted);\">\n    <span style=\"color:var(--primary); font-weight:600;\">[Todos]</span>\n    <span>[WS 1]</span>\n    <span>[WS 2]</span>\n    <span>[WS 3]</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"display:flex; flex-direction:column; gap:6px;\">\n    <div class=\"zp1-row\" style=\"padding:2px 0;\">\n      <div><span style=\"font-weight:600;\">1. Neovim</span> <span class=\"zp1-text-muted\">(WS 1)</span></div>\n      <span class=\"zp1-text-xs zp1-font-mono\">zenith-runtime</span>\n    </div>\n    <div class=\"zp1-row\" style=\"padding:2px 0;\">\n      <div><span style=\"font-weight:600;\">2. Brave</span> <span class=\"zp1-text-muted\">(WS 2)</span></div>\n      <span class=\"zp1-text-xs\">Documentação</span>\n    </div>\n    <div class=\"zp1-row\" style=\"padding:2px 0;\">\n      <div><span style=\"font-weight:600;\">3. Foot</span> <span class=\"zp1-text-muted\">(WS 1)</span></div>\n      <span class=\"zp1-text-xs zp1-font-mono\">journalctl</span>\n    </div>\n    <div class=\"zp1-row\" style=\"padding:2px 0;\">\n      <div><span style=\"font-weight:600;\">4. Spotify</span> <span class=\"zp1-text-muted\">(WS 3)</span></div>\n      <span class=\"zp1-text-xs\">Daft Punk</span>\n    </div>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\" style=\"font-size:10px; color:var(--text-muted);\">\n    <span>Pressione 1-4 para focar</span>\n    <span>Hyprland IPC</span>\n  </div>\n</div>"
      },
      {
        "variant": 3,
        "id": "Expose-v3",
        "style": "Bento Pill",
        "description": "Grid bento com sub-cards por janela, pílulas de workspace numeradas e gatilhos de foco rápido.",
        "html": "<div class=\"zp1-card zp1-bento\">\n  <div class=\"zp1-bento-grid\">\n    <div class=\"zp1-bento-card full\" style=\"padding:8px 12px;\">\n      <div class=\"zp1-row\">\n        <span style=\"font-weight:600; font-size:12px;\">Filtrar Workspace</span>\n        <div style=\"display:flex; gap:4px;\">\n          <span class=\"zp1-pill\">Todos</span>\n          <span class=\"zp1-pill zp1-pill-muted\">1</span>\n          <span class=\"zp1-pill zp1-pill-muted\">2</span>\n          <span class=\"zp1-pill zp1-pill-muted\">3</span>\n        </div>\n      </div>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"16 18 22 12 16 6\"></polyline><polyline points=\"8 6 2 12 8 18\"></polyline></svg> <span class=\"zp1-pill\">WS 1</span></div>\n      <div style=\"font-weight:600; font-size:12px; margin-top:2px;\">Neovim</div>\n      <span class=\"zp1-text-muted zp1-truncate\" style=\"font-size:10px;\">zenith-runtime</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"3\" width=\"18\" height=\"18\" rx=\"2\"></rect><line x1=\"3\" y1=\"9\" x2=\"21\" y2=\"9\"></line><line x1=\"9\" y1=\"21\" x2=\"9\" y2=\"9\"></line></svg> <span class=\"zp1-pill\">WS 2</span></div>\n      <div style=\"font-weight:600; font-size:12px; margin-top:2px;\">Brave Browser</div>\n      <span class=\"zp1-text-muted zp1-truncate\" style=\"font-size:10px;\">Documentação</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"4 17 10 11 4 5\"></polyline><line x1=\"12\" y1=\"19\" x2=\"20\" y2=\"19\"></line></svg> <span class=\"zp1-pill\">WS 1</span></div>\n      <div style=\"font-weight:600; font-size:12px; margin-top:2px;\">Foot Terminal</div>\n      <span class=\"zp1-text-muted zp1-truncate\" style=\"font-size:10px;\">journalctl -f</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg> <span class=\"zp1-pill\">WS 3</span></div>\n      <div style=\"font-weight:600; font-size:12px; margin-top:2px;\">Spotify</div>\n      <span class=\"zp1-text-muted zp1-truncate\" style=\"font-size:10px;\">Daft Punk</span>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 4,
        "id": "Expose-v4",
        "style": "Compact Mono",
        "description": "Painel industrial monospace estilo hyprctl clients com endereços de janela e foco rápido numérico.",
        "html": "<div class=\"zp1-card zp1-mono\">\n  <div class=\"zp1-mono-header\">\n    <span>[HYPR.CLIENTS // 4 WINDOWS]</span>\n    <span>FOCUS:ACT</span>\n  </div>\n  <div style=\"color:var(--text-muted); margin-top:2px;\">WS: [ALL*] [1:2] [2:1] [3:1]</div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px; margin-top:2px; display:flex; flex-direction:column; gap:4px;\">\n    <div class=\"zp1-row\">\n      <span class=\"zp1-truncate\">01 [WS1] NEOVIM (lib.rs)</span>\n      <span>[FOCUS]</span>\n    </div>\n    <div class=\"zp1-row\">\n      <span class=\"zp1-truncate\">02 [WS2] BRAVE (Zenith Docs)</span>\n      <span>[FOCUS]</span>\n    </div>\n    <div class=\"zp1-row\">\n      <span class=\"zp1-truncate\">03 [WS1] FOOT (journalctl)</span>\n      <span>[FOCUS]</span>\n    </div>\n    <div class=\"zp1-row\">\n      <span class=\"zp1-truncate\">04 [WS3] SPOTIFY (Tron)</span>\n      <span>[FOCUS]</span>\n    </div>\n  </div>\n  <div class=\"zp1-row\" style=\"margin-top:2px; font-size:10px; color:var(--text-muted);\">\n    <span>CMD: hyprctl dispatch focuswindow</span>\n  </div>\n</div>"
      },
      {
        "variant": 5,
        "id": "Expose-v5",
        "style": "Expressive Accent",
        "description": "Hero header de alto impacto tonal com visão geral de janelas, miniaturas estilizadas e botões táteis de foco.",
        "html": "<div class=\"zp1-card zp1-expressive\">\n  <div class=\"zp1-hero-header\">\n    <div>\n      <div style=\"font-size:11px; text-transform:uppercase; letter-spacing:0.8px; opacity:0.85;\">Gerenciador Hyprland</div>\n      <div style=\"font-size:18px; font-weight:700;\">Visão Geral de Janelas</div>\n    </div>\n    <div style=\"font-size:24px; font-weight:800; font-family:var(--font-mono);\">4</div>\n  </div>\n  <div class=\"zp1-expressive-body\">\n    <div style=\"display:flex; gap:6px;\">\n      <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\" style=\"flex:1;\">Todos (4)</button>\n      <button class=\"zp1-btn zp1-btn-sm\" style=\"flex:1;\">WS 1</button>\n      <button class=\"zp1-btn zp1-btn-sm\" style=\"flex:1;\">WS 2</button>\n      <button class=\"zp1-btn zp1-btn-sm\" style=\"flex:1;\">WS 3</button>\n    </div>\n    <div class=\"zp1-list\">\n      <div class=\"zp1-list-item\" style=\"border-left:3px solid var(--primary);\">\n        <div style=\"min-width:0;\">\n          <div style=\"font-weight:700; font-size:12px; color:var(--primary);\">Neovim • Workspace 1</div>\n          <div class=\"zp1-truncate zp1-font-mono\" style=\"font-size:11px;\">zenith-runtime/src/lib.rs</div>\n        </div>\n        <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\">Focar</button>\n      </div>\n      <div class=\"zp1-list-item\" style=\"border-left:3px solid var(--primary-companion);\">\n        <div style=\"min-width:0;\">\n          <div style=\"font-weight:700; font-size:12px; color:var(--primary-companion);\">Brave • Workspace 2</div>\n          <div class=\"zp1-truncate\" style=\"font-size:11px;\">Zenith-Shell Documentation</div>\n        </div>\n        <button class=\"zp1-btn zp1-btn-sm\">Focar</button>\n      </div>\n      <div class=\"zp1-list-item\" style=\"border-left:3px solid var(--success);\">\n        <div style=\"min-width:0;\">\n          <div style=\"font-weight:700; font-size:12px; color:var(--success);\">Foot • Workspace 1</div>\n          <div class=\"zp1-truncate zp1-font-mono\" style=\"font-size:11px;\">journalctl -f</div>\n        </div>\n        <button class=\"zp1-btn zp1-btn-sm\">Focar</button>\n      </div>\n      <div class=\"zp1-list-item\" style=\"border-left:3px solid var(--warning);\">\n        <div style=\"min-width:0;\">\n          <div style=\"font-weight:700; font-size:12px; color:var(--warning);\">Spotify • Workspace 3</div>\n          <div class=\"zp1-truncate\" style=\"font-size:11px;\">Daft Punk - Tron Legacy</div>\n        </div>\n        <button class=\"zp1-btn zp1-btn-sm\">Focar</button>\n      </div>\n    </div>\n  </div>\n</div>"
      }
    ]
  },
  {
    "id": "Media",
    "label": "Mídia (MPRIS)",
    "category": "Mídia",
    "linkedWidget": "media",
    "variations": [
      {
        "variant": 1,
        "id": "Media-v1",
        "style": "Glass Aurora",
        "description": "Cartão vidro fosco com brilho specular, capa de álbum estilizada com gradiente dominante, barra de progresso e controles suaves.",
        "html": "<div class=\"zp1-card zp1-glass\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg> <span>Mídia MPRIS</span></div>\n    <span class=\"zp1-aurora-badge\">Tocando</span>\n  </div>\n  <div class=\"zp1-row\" style=\"gap:12px; margin-top:2px;\">\n    <div style=\"width:64px; height:64px; border-radius:12px; background:linear-gradient(135deg, #cba6f7, #89b4fa); display:flex; align-items:center; justify-content:center; color:#11111b; font-size:24px; box-shadow:0 6px 18px rgba(0,0,0,0.3); flex-shrink:0;\">\n      <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg>\n    </div>\n    <div style=\"min-width:0; flex:1;\">\n      <div class=\"zp1-truncate\" style=\"font-weight:700; font-size:14px;\">Midnight City</div>\n      <div class=\"zp1-truncate\" style=\"color:var(--primary); font-size:12px;\">M83</div>\n      <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:10px;\">Hurry Up, We're Dreaming</div>\n    </div>\n  </div>\n  <div class=\"zp1-slider\">\n    <div class=\"zp1-track\" style=\"height:6px;\">\n      <div class=\"zp1-track-fill zp1-track-fill-aurora\" style=\"width: 46%;\"></div>\n    </div>\n    <div class=\"zp1-slider-meta\">\n      <span style=\"font-family:var(--font-mono);\">01:48</span>\n      <span style=\"font-family:var(--font-mono);\">03:54</span>\n    </div>\n  </div>\n  <div class=\"zp1-row\" style=\"justify-content:center; gap:16px;\">\n    <button class=\"zp1-btn zp1-btn-ghost\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"16 3 21 3 21 8\"></polyline><line x1=\"4\" y1=\"20\" x2=\"21\" y2=\"3\"></line><polyline points=\"21 16 21 21 16 21\"></polyline><line x1=\"15\" y1=\"15\" x2=\"21\" y2=\"21\"></line><line x1=\"4\" y1=\"4\" x2=\"9\" y2=\"9\"></line></svg></button>\n    <button class=\"zp1-btn zp1-btn-ghost\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"19 20 9 12 19 4 19 20\"></polygon><line x1=\"5\" y1=\"19\" x2=\"5\" y2=\"5\"></line></svg></button>\n    <button class=\"zp1-btn zp1-btn-primary\" style=\"border-radius:50%; width:38px; height:38px; padding:0;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"6\" y=\"4\" width=\"4\" height=\"16\"></rect><rect x=\"14\" y=\"4\" width=\"4\" height=\"16\"></rect></svg></button>\n    <button class=\"zp1-btn zp1-btn-ghost\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"5 4 15 12 5 20 5 4\"></polygon><line x1=\"19\" y1=\"5\" x2=\"19\" y2=\"19\"></line></svg></button>\n    <button class=\"zp1-btn zp1-btn-ghost\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"17 1 21 5 17 9\"></polyline><path d=\"M3 11V9a4 4 0 0 1 4-4h14\"></path><polyline points=\"7 23 3 19 7 15\"></polyline><path d=\"M21 13v2a4 4 0 0 1-4 4H3\"></path></svg></button>\n  </div>\n</div>"
      },
      {
        "variant": 2,
        "id": "Media-v2",
        "style": "Minimal Flat",
        "description": "Visual minimalista matte editorial sem sombras pesadas, arte compacta, linha hairline de progresso e controles vetoriais.",
        "html": "<div class=\"zp1-card zp1-minimal\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\" style=\"font-size:13px; font-weight:600; letter-spacing:0.3px;\">REPRODUTOR MPRIS</div>\n    <span class=\"zp1-text-muted\">Spotify</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\">\n    <div>\n      <div style=\"font-size:15px; font-weight:600;\">Midnight City</div>\n      <div class=\"zp1-text-muted\">M83 • Hurry Up, We're Dreaming</div>\n    </div>\n    <div style=\"font-family:var(--font-mono); font-size:11px; color:var(--text-muted);\">01:48 / 03:54</div>\n  </div>\n  <div class=\"zp1-track\" style=\"height:3px;\"><div class=\"zp1-track-fill\" style=\"width: 46%;\"></div></div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\" style=\"justify-content:center; gap:24px;\">\n    <span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"19 20 9 12 19 4 19 20\"></polygon><line x1=\"5\" y1=\"19\" x2=\"5\" y2=\"5\"></line></svg></span>\n    <span style=\"color:var(--primary); font-weight:700;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"6\" y=\"4\" width=\"4\" height=\"16\"></rect><rect x=\"14\" y=\"4\" width=\"4\" height=\"16\"></rect></svg></span>\n    <span><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"5 4 15 12 5 20 5 4\"></polygon><line x1=\"19\" y1=\"5\" x2=\"19\" y2=\"19\"></line></svg></span>\n  </div>\n</div>"
      },
      {
        "variant": 3,
        "id": "Media-v3",
        "style": "Bento Pill",
        "description": "Mosaico modular bento com capa e metadados agrupados, pílula de tempo com tags e controles em cápsula.",
        "html": "<div class=\"zp1-card zp1-bento\">\n  <div class=\"zp1-bento-grid\">\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\">\n        <div style=\"display:flex; align-items:center; gap:10px; min-width:0;\">\n          <div style=\"width:40px; height:40px; border-radius:10px; background:linear-gradient(135deg, #cba6f7, #f5c2e7); display:flex; align-items:center; justify-content:center; color:#11111b; flex-shrink:0;\">\n            <svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M9 18V5l12-2v13\"></path><circle cx=\"6\" cy=\"18\" r=\"3\"></circle><circle cx=\"18\" cy=\"16\" r=\"3\"></circle></svg>\n          </div>\n          <div style=\"min-width:0;\">\n            <div class=\"zp1-truncate\" style=\"font-weight:700; font-size:13px;\">Midnight City</div>\n            <div class=\"zp1-text-muted zp1-truncate\" style=\"font-size:11px;\">M83</div>\n          </div>\n        </div>\n        <span class=\"zp1-pill\">MPRIS</span>\n      </div>\n    </div>\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-track\"><div class=\"zp1-track-fill\" style=\"width: 46%;\"></div></div>\n      <div class=\"zp1-row\" style=\"margin-top:2px;\">\n        <span class=\"zp1-pill zp1-pill-muted\">01:48</span>\n        <span class=\"zp1-text-muted\" style=\"font-size:10px;\">Hurry Up, We're Dreaming</span>\n        <span class=\"zp1-pill zp1-pill-muted\">03:54</span>\n      </div>\n    </div>\n    <div class=\"zp1-bento-card full\" style=\"padding:8px 12px;\">\n      <div class=\"zp1-row\" style=\"justify-content:space-around;\">\n        <span style=\"cursor:pointer;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"16 3 21 3 21 8\"></polyline><line x1=\"4\" y1=\"20\" x2=\"21\" y2=\"3\"></line><polyline points=\"21 16 21 21 16 21\"></polyline><line x1=\"15\" y1=\"15\" x2=\"21\" y2=\"21\"></line><line x1=\"4\" y1=\"4\" x2=\"9\" y2=\"9\"></line></svg></span>\n        <span style=\"cursor:pointer;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"19 20 9 12 19 4 19 20\"></polygon><line x1=\"5\" y1=\"19\" x2=\"5\" y2=\"5\"></line></svg></span>\n        <span class=\"zp1-pill\" style=\"padding:6px 14px; background:var(--primary); color:var(--on-primary); cursor:pointer;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"6\" y=\"4\" width=\"4\" height=\"16\"></rect><rect x=\"14\" y=\"4\" width=\"4\" height=\"16\"></rect></svg></span>\n        <span style=\"cursor:pointer;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"5 4 15 12 5 20 5 4\"></polygon><line x1=\"19\" y1=\"5\" x2=\"19\" y2=\"19\"></line></svg></span>\n        <span style=\"cursor:pointer;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"17 1 21 5 17 9\"></polyline><path d=\"M3 11V9a4 4 0 0 1 4-4h14\"></path><polyline points=\"7 23 3 19 7 15\"></polyline><path d=\"M21 13v2a4 4 0 0 1-4 4H3\"></path></svg></span>\n      </div>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 4,
        "id": "Media-v4",
        "style": "Compact Mono",
        "description": "Painel técnico monospace estilo reprodutor Curses com barra de progresso ASCII e registradores D-Bus.",
        "html": "<div class=\"zp1-card zp1-mono\">\n  <div class=\"zp1-mono-header\">\n    <span>[MPRIS.MEDIA // SPOTIFY]</span>\n    <span>PLAYING</span>\n  </div>\n  <div style=\"margin-top:2px;\">\n    <div class=\"zp1-row\"><span>TRACK:</span><span style=\"font-weight:700;\">MIDNIGHT CITY</span></div>\n    <div class=\"zp1-row\"><span>ARTIST:</span><span style=\"color:var(--primary);\">M83</span></div>\n    <div class=\"zp1-row\"><span>ALBUM:</span><span class=\"zp1-text-muted\">HURRY UP, WE'RE DREAMING</span></div>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px; margin-top:2px;\">\n    <div class=\"zp1-row\"><span>POS:</span><span>[█████████░░░░░░░░░░] 46%</span></div>\n    <div class=\"zp1-row\"><span>TIME:</span><span>01:48 / 03:54</span></div>\n  </div>\n  <div class=\"zp1-row\" style=\"margin-top:4px; border-top:1px dashed var(--outline); padding-top:4px; justify-content:center; gap:16px;\">\n    <span>[<<]</span>\n    <span style=\"color:var(--primary); font-weight:700;\">[ PAUSE ]</span>\n    <span>[>>]</span>\n  </div>\n</div>"
      },
      {
        "variant": 5,
        "id": "Media-v5",
        "style": "Expressive Accent",
        "description": "Hero header de capa cheia com gradiente dominante vibrante, tipografia imponente e botão de reprodução flutuante.",
        "html": "<div class=\"zp1-card zp1-expressive\">\n  <div style=\"background:linear-gradient(135deg, #cba6f7 0%, #89b4fa 100%); padding:20px 16px; color:#11111b; position:relative;\">\n    <div style=\"font-size:11px; text-transform:uppercase; letter-spacing:0.8px; font-weight:700; opacity:0.8;\">Tocando Agora</div>\n    <div style=\"font-size:20px; font-weight:800; margin-top:2px;\">Midnight City</div>\n    <div style=\"font-size:13px; font-weight:600; opacity:0.9;\">M83</div>\n    <div style=\"position:absolute; right:16px; bottom:-16px; width:44px; height:44px; border-radius:50%; background:#11111b; color:#ffffff; display:flex; align-items:center; justify-content:center; box-shadow:0 8px 20px rgba(0,0,0,0.3);\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"6\" y=\"4\" width=\"4\" height=\"16\"></rect><rect x=\"14\" y=\"4\" width=\"4\" height=\"16\"></rect></svg></div>\n  </div>\n  <div class=\"zp1-expressive-body\" style=\"padding-top:24px;\">\n    <div class=\"zp1-slider\">\n      <div class=\"zp1-track\" style=\"height:8px;\"><div class=\"zp1-track-fill\" style=\"width: 46%;\"></div></div>\n      <div class=\"zp1-slider-meta\"><span>01:48</span><span>03:54</span></div>\n    </div>\n    <div class=\"zp1-row\" style=\"justify-content:center; gap:20px;\">\n      <button class=\"zp1-btn zp1-btn-ghost\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"16 3 21 3 21 8\"></polyline><line x1=\"4\" y1=\"20\" x2=\"21\" y2=\"3\"></line><polyline points=\"21 16 21 21 16 21\"></polyline><line x1=\"15\" y1=\"15\" x2=\"21\" y2=\"21\"></line><line x1=\"4\" y1=\"4\" x2=\"9\" y2=\"9\"></line></svg></button>\n      <button class=\"zp1-btn zp1-btn-ghost\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"19 20 9 12 19 4 19 20\"></polygon><line x1=\"5\" y1=\"19\" x2=\"5\" y2=\"5\"></line></svg></button>\n      <button class=\"zp1-btn zp1-btn-ghost\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polygon points=\"5 4 15 12 5 20 5 4\"></polygon><line x1=\"19\" y1=\"5\" x2=\"19\" y2=\"19\"></line></svg></button>\n      <button class=\"zp1-btn zp1-btn-ghost\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><polyline points=\"17 1 21 5 17 9\"></polyline><path d=\"M3 11V9a4 4 0 0 1 4-4h14\"></path><polyline points=\"7 23 3 19 7 15\"></polyline><path d=\"M21 13v2a4 4 0 0 1-4 4H3\"></path></svg></button>\n    </div>\n    <div style=\"text-align:center; font-size:11px; color:var(--text-muted);\">\n      Álbum: <b>Hurry Up, We're Dreaming</b>\n    </div>\n  </div>\n</div>"
      }
    ]
  },
  {
    "id": "Network",
    "label": "Redes & Wi-Fi",
    "category": "Conectividade",
    "linkedWidget": "network",
    "variations": [
      {
        "variant": 1,
        "id": "Network-v1",
        "style": "Glass Aurora",
        "description": "Cartão vidro fosco com specular highlight, cartão da rede ativa com telemetria (88%, IP) e lista de redes com cadeados translúcidos.",
        "html": "<div class=\"zp1-card zp1-glass\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M5 12.55a11 11 0 0 1 14.08 0\"></path><path d=\"M1.42 9a16 16 0 0 1 21.16 0\"></path><path d=\"M8.53 16.11a6 6 0 0 1 6.95 0\"></path><line x1=\"12\" y1=\"20\" x2=\"12.01\" y2=\"20\"></line></svg> <span>Redes &amp; Wi-Fi</span></div>\n    <span class=\"zp1-aurora-badge\">Conectado</span>\n  </div>\n  <div class=\"zp1-list-item active\" style=\"padding:10px;\">\n    <div style=\"min-width:0;\">\n      <div class=\"zp1-row\"><b style=\"color:var(--primary); font-size:13px;\">Zenith-5G</b><span class=\"zp1-pill zp1-pill-success\">88%</span></div>\n      <div class=\"zp1-text-muted\" style=\"font-size:11px; margin-top:2px;\">IP: 192.168.1.42 • 5 GHz</div>\n    </div>\n    <button class=\"zp1-btn zp1-btn-sm\" style=\"margin-left:8px;\">Desconectar</button>\n  </div>\n  <div style=\"font-size:11px; font-weight:600; color:var(--text-muted); text-transform:uppercase; letter-spacing:0.5px;\">Redes Disponíveis</div>\n  <div class=\"zp1-list\">\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 10 0v4\"></path></svg> <span>Home-Fiber-5G</span></div>\n      <span class=\"zp1-pill zp1-pill-muted\">94%</span>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 10 0v4\"></path></svg> <span>Cafe-Workspace</span></div>\n      <span class=\"zp1-pill zp1-pill-muted\">76%</span>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 9.9-1\"></path></svg> <span>Public-Free-WiFi</span></div>\n      <span class=\"zp1-pill zp1-pill-muted\">62%</span>\n    </div>\n    <div class=\"zp1-list-item\">\n      <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 10 0v4\"></path></svg> <span>Office-Guest-Net</span></div>\n      <span class=\"zp1-pill zp1-pill-muted\">48%</span>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 2,
        "id": "Network-v2",
        "style": "Minimal Flat",
        "description": "Visual minimalista matte editorial com dados de rede limpos, divisórias finas hairline e lista sem sombras.",
        "html": "<div class=\"zp1-card zp1-minimal\">\n  <div class=\"zp1-header\">\n    <div class=\"zp1-header-title\" style=\"font-size:13px; font-weight:600; letter-spacing:0.3px;\">WI-FI &amp; REDES</div>\n    <span class=\"zp1-text-muted\">wlan0</span>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\">\n    <div>\n      <div style=\"font-weight:600;\">● Zenith-5G</div>\n      <div class=\"zp1-text-muted\">192.168.1.42 • Sinal: 88%</div>\n    </div>\n    <button class=\"zp1-btn zp1-btn-ghost zp1-btn-sm\">Desconectar</button>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div style=\"display:flex; flex-direction:column; gap:6px;\">\n    <div class=\"zp1-row\" style=\"color:var(--text-muted);\">\n      <span>🔒 Home-Fiber-5G</span>\n      <span class=\"zp1-text-xs\">94%</span>\n    </div>\n    <div class=\"zp1-row\" style=\"color:var(--text-muted);\">\n      <span>🔒 Cafe-Workspace</span>\n      <span class=\"zp1-text-xs\">76%</span>\n    </div>\n    <div class=\"zp1-row\" style=\"color:var(--text-muted);\">\n      <span>🔓 Public-Free-WiFi</span>\n      <span class=\"zp1-text-xs\">62%</span>\n    </div>\n    <div class=\"zp1-row\" style=\"color:var(--text-muted);\">\n      <span>🔒 Office-Guest-Net</span>\n      <span class=\"zp1-text-xs\">48%</span>\n    </div>\n  </div>\n  <hr class=\"zp1-minimal-divider\" />\n  <div class=\"zp1-row\" style=\"font-size:11px; color:var(--text-muted);\">\n    <span>4 redes no alcance</span>\n    <span style=\"color:var(--primary); cursor:pointer;\">Escanear</span>\n  </div>\n</div>"
      },
      {
        "variant": 3,
        "id": "Network-v3",
        "style": "Bento Pill",
        "description": "Mosaico modular bento com cartão principal para rede ativa com IP pill e sub-cards de redes vizinhas.",
        "html": "<div class=\"zp1-card zp1-bento\">\n  <div class=\"zp1-bento-grid\">\n    <div class=\"zp1-bento-card full\">\n      <div class=\"zp1-row\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M5 12.55a11 11 0 0 1 14.08 0\"></path><path d=\"M1.42 9a16 16 0 0 1 21.16 0\"></path><path d=\"M8.53 16.11a6 6 0 0 1 6.95 0\"></path><line x1=\"12\" y1=\"20\" x2=\"12.01\" y2=\"20\"></line></svg> <b style=\"font-size:13px;\">Zenith-5G</b></div>\n        <span class=\"zp1-pill zp1-pill-success\">88%</span>\n      </div>\n      <div class=\"zp1-row\" style=\"margin-top:2px;\">\n        <span class=\"zp1-pill zp1-pill-muted\">192.168.1.42</span>\n        <span class=\"zp1-pill\" style=\"cursor:pointer; background:var(--surface-high); color:var(--text);\">Desconectar</span>\n      </div>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 10 0v4\"></path></svg> <span class=\"zp1-pill\">94%</span></div>\n      <div class=\"zp1-truncate\" style=\"font-weight:600; font-size:11px; margin-top:2px;\">Home-Fiber</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">WPA3</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 10 0v4\"></path></svg> <span class=\"zp1-pill\">76%</span></div>\n      <div class=\"zp1-truncate\" style=\"font-weight:600; font-size:11px; margin-top:2px;\">Cafe-Work</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">WPA2</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 9.9-1\"></path></svg> <span class=\"zp1-pill zp1-pill-warning\">62%</span></div>\n      <div class=\"zp1-truncate\" style=\"font-weight:600; font-size:11px; margin-top:2px;\">Public-Free</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">Aberta</span>\n    </div>\n    <div class=\"zp1-bento-card\">\n      <div class=\"zp1-row\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 10 0v4\"></path></svg> <span class=\"zp1-pill\">48%</span></div>\n      <div class=\"zp1-truncate\" style=\"font-weight:600; font-size:11px; margin-top:2px;\">Office-Guest</div>\n      <span class=\"zp1-text-muted\" style=\"font-size:10px;\">WPA2</span>\n    </div>\n  </div>\n</div>"
      },
      {
        "variant": 4,
        "id": "Network-v4",
        "style": "Compact Mono",
        "description": "Painel de conectividade industrial monospace com identificadores de interface wlan0 e varredura iwctl.",
        "html": "<div class=\"zp1-card zp1-mono\">\n  <div class=\"zp1-mono-header\">\n    <span>[NET.WLAN0 // LINK: UP]</span>\n    <span>5.0GHZ</span>\n  </div>\n  <div style=\"margin-top:2px;\">\n    <div class=\"zp1-row\"><span style=\"color:var(--primary); font-weight:700;\">SSID: ZENITH-5G</span><span>[88%]</span></div>\n    <div class=\"zp1-row\"><span>IPV4: 192.168.1.42/24</span><span>GW: 192.168.1.1</span></div>\n  </div>\n  <div style=\"border-top:1px dashed var(--outline); padding-top:4px; margin-top:2px;\">\n    <div style=\"color:var(--text-muted); font-size:10px;\">SCAN RESULTS (4 NETWORKS):</div>\n    <div class=\"zp1-row\"><span>* HOME-FIBER-5G</span><span>[94%] [SEC:WPA3]</span></div>\n    <div class=\"zp1-row\"><span>* CAFE-WORKSPACE</span><span>[76%] [SEC:WPA2]</span></div>\n    <div class=\"zp1-row\"><span>* PUBLIC-FREE-WIFI</span><span>[62%] [SEC:OPEN]</span></div>\n    <div class=\"zp1-row\"><span>* OFFICE-GUEST-NET</span><span>[48%] [SEC:WPA2]</span></div>\n  </div>\n  <div class=\"zp1-row\" style=\"margin-top:2px; border-top:1px dashed var(--outline); padding-top:4px;\">\n    <span>[DISCONNECT]</span>\n    <span>[RESCAN]</span>\n  </div>\n</div>"
      },
      {
        "variant": 5,
        "id": "Network-v5",
        "style": "Expressive Accent",
        "description": "Header hero tonal vibrante com detalhes de conexão em alta legibilidade e botões de rede em destaque.",
        "html": "<div class=\"zp1-card zp1-expressive\">\n  <div class=\"zp1-hero-header\">\n    <div>\n      <div style=\"font-size:11px; text-transform:uppercase; letter-spacing:0.8px; opacity:0.85;\">Conexão de Rede</div>\n      <div style=\"font-size:18px; font-weight:700;\">Zenith-5G</div>\n    </div>\n    <div style=\"font-size:24px; font-weight:800; font-family:var(--font-mono);\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><path d=\"M5 12.55a11 11 0 0 1 14.08 0\"></path><path d=\"M1.42 9a16 16 0 0 1 21.16 0\"></path><path d=\"M8.53 16.11a6 6 0 0 1 6.95 0\"></path><line x1=\"12\" y1=\"20\" x2=\"12.01\" y2=\"20\"></line></svg></div>\n  </div>\n  <div class=\"zp1-expressive-body\">\n    <div style=\"background:var(--primary-container); border:1px solid var(--primary); padding:10px 12px; border-radius:12px;\">\n      <div class=\"zp1-row\">\n        <div>\n          <div style=\"font-size:10px; color:var(--primary); font-weight:700;\">ENDEREÇO IP</div>\n          <div class=\"zp1-font-mono\" style=\"font-weight:700; font-size:13px;\">192.168.1.42</div>\n        </div>\n        <span class=\"zp1-pill zp1-pill-success\" style=\"font-weight:700;\">Sinal 88%</span>\n      </div>\n      <div class=\"zp1-row\" style=\"margin-top:8px;\">\n        <button class=\"zp1-btn zp1-btn-primary zp1-btn-sm\" style=\"flex:1;\">Desconectar</button>\n        <button class=\"zp1-btn zp1-btn-sm\" style=\"flex:1;\">Propriedades</button>\n      </div>\n    </div>\n    <div style=\"font-size:11px; font-weight:700; color:var(--text-muted); text-transform:uppercase;\">Outras Redes Próximas</div>\n    <div class=\"zp1-list\">\n      <div class=\"zp1-list-item\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 10 0v4\"></path></svg> <b>Home-Fiber-5G</b></div>\n        <button class=\"zp1-btn zp1-btn-sm\">94% • Conectar</button>\n      </div>\n      <div class=\"zp1-list-item\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 10 0v4\"></path></svg> <b>Cafe-Workspace</b></div>\n        <button class=\"zp1-btn zp1-btn-sm\">76% • Conectar</button>\n      </div>\n      <div class=\"zp1-list-item\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 9.9-1\"></path></svg> <b>Public-Free-WiFi</b></div>\n        <button class=\"zp1-btn zp1-btn-sm\">62% • Conectar</button>\n      </div>\n      <div class=\"zp1-list-item\">\n        <div style=\"display:flex; align-items:center; gap:8px;\"><svg class=\"zp1-icon\" viewBox=\"0 0 24 24\"><rect x=\"3\" y=\"11\" width=\"18\" height=\"11\" rx=\"2\"></rect><path d=\"M7 11V7a5 5 0 0 1 10 0v4\"></path></svg> <b>Office-Guest-Net</b></div>\n        <button class=\"zp1-btn zp1-btn-sm\">48% • Conectar</button>\n      </div>\n    </div>\n  </div>\n</div>"
      }
    ]
  }
];

  popupsData.forEach(function (popup) {
    root.ZenithShowcase.popups.push(popup);
  });
})();
