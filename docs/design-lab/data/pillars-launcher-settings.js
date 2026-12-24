/**
 * Zenith-Shell Design Lab — Pilares 3 (Launcher) & 4 (Configurações 1366×768)
 *
 * Exporta window.ZENITH_LAB_DATA.{launcher, settings} com 5 variações de
 * referência cada (iOS/macOS, GNOME Adwaita, KDE Plasma 6, Windows 11 Fluent,
 * Wayland Shells), aderentes a docs/DESIGN.md:
 *   - Matte Velvet Orgânico (zero glass neon, zero bordas duplas)
 *   - Anti-VGA no Claro (zero branco puro em hex ou rgb)
 *   - Ícones SVG inline Rounded 2.0px + Emblema Zênite de Sextante Orgânico (S2)
 *   - Zero emojis e zero glifos PUA Nerd Font
 */
(function () {
  "use strict";

  var STYLE_ID = "zdl-ls-styles";
  var CSS = [
    ".zdl-ls-root, .zdl-ls-root * { box-sizing: border-box; }",
    ".zdl-ls-root {",
    "  font-family: var(--z-font-ui, 'Inter', system-ui, -apple-system, sans-serif);",
    "  color: var(--z-text);",
    "  width: 100%;",
    "  display: flex;",
    "  justify-content: center;",
    "  -webkit-font-smoothing: antialiased;",
    "}",
    ".zdl-ls-svg { display: block; flex-shrink: 0; }",
    ".zdl-ls-mono { font-family: var(--z-font-mono, 'JetBrainsMono Nerd Font', ui-monospace, monospace); font-variant-numeric: tabular-nums; }",
    ".zdl-ls-muted { color: var(--z-text-muted); }",
    ".zdl-ls-btn {",
    "  font: inherit;",
    "  color: var(--z-text);",
    "  background: transparent;",
    "  border: 0;",
    "  cursor: pointer;",
    "  padding: 0;",
    "  display: inline-flex;",
    "  align-items: center;",
    "  justify-content: center;",
    "  gap: 6px;",
    "  transition: background 140ms ease, border-color 140ms ease, color 140ms ease;",
    "}",
    ".zdl-ls-btn:focus-visible, .zdl-ls-input:focus-visible, .zdl-ls-switch:focus-visible, .zdl-ls-chip:focus-visible {",
    "  outline: 2px solid var(--z-primary);",
    "  outline-offset: 1px;",
    "}",
    ".zdl-ls-input {",
    "  width: 100%;",
    "  min-width: 0;",
    "  border: 0;",
    "  outline: 0;",
    "  background: transparent;",
    "  color: var(--z-text);",
    "  font-family: inherit;",
    "}",
    ".zdl-ls-input::placeholder { color: var(--z-text-muted); opacity: 0.85; }",
    ".zdl-ls-kbd {",
    "  font-family: var(--z-font-mono, ui-monospace, monospace);",
    "  font-size: 10px;",
    "  line-height: 1;",
    "  padding: 3px 6px;",
    "  border-radius: 5px;",
    "  background: var(--z-surface-high);",
    "  color: var(--z-text-muted);",
    "  border: 1px solid var(--z-hairline);",
    "  white-space: nowrap;",
    "}",
    ".zdl-ls-chip {",
    "  font: inherit;",
    "  font-size: 11px;",
    "  font-weight: 500;",
    "  line-height: 1;",
    "  padding: 6px 10px;",
    "  border-radius: 999px;",
    "  border: 1px solid var(--z-hairline);",
    "  background: var(--z-surface-low);",
    "  color: var(--z-text-muted);",
    "  cursor: pointer;",
    "  white-space: nowrap;",
    "  transition: background 140ms ease, border-color 140ms ease, color 140ms ease;",
    "}",
    ".zdl-ls-chip:hover { color: var(--z-text); background: var(--z-surface-var); }",
    ".zdl-ls-chip.is-active {",
    "  background: var(--z-primary-container);",
    "  border-color: var(--z-primary);",
    "  color: var(--z-primary);",
    "}",
    ".zdl-ls-switch {",
    "  position: relative;",
    "  width: 34px;",
    "  height: 20px;",
    "  border-radius: 999px;",
    "  border: 1px solid var(--z-border);",
    "  background: var(--z-surface-high);",
    "  padding: 0;",
    "  cursor: pointer;",
    "  flex-shrink: 0;",
    "  transition: background 140ms ease, border-color 140ms ease;",
    "}",
    ".zdl-ls-switch::after {",
    "  content: '';",
    "  position: absolute;",
    "  top: 2px;",
    "  left: 2px;",
    "  width: 14px;",
    "  height: 14px;",
    "  border-radius: 999px;",
    "  background: var(--z-text-muted);",
    "  transition: transform 140ms ease, background 140ms ease;",
    "}",
    ".zdl-ls-switch.is-active {",
    "  background: var(--z-primary);",
    "  border-color: var(--z-primary);",
    "}",
    ".zdl-ls-switch.is-active::after {",
    "  transform: translateX(14px);",
    "  background: var(--z-on-primary);",
    "}",
    ".zdl-ls-pill-btn {",
    "  font: inherit;",
    "  font-size: 11px;",
    "  font-weight: 500;",
    "  padding: 6px 12px;",
    "  border-radius: 8px;",
    "  border: 1px solid var(--z-hairline);",
    "  background: var(--z-surface-var);",
    "  color: var(--z-text);",
    "  cursor: pointer;",
    "  display: inline-flex;",
    "  align-items: center;",
    "  gap: 6px;",
    "  white-space: nowrap;",
    "}",
    ".zdl-ls-pill-btn:hover { background: var(--z-surface-high); }",
    ".zdl-ls-pill-btn.is-primary {",
    "  background: var(--z-primary);",
    "  border-color: var(--z-primary);",
    "  color: var(--z-on-primary);",
    "  font-weight: 600;",
    "}",
    ".zdl-ls-subpanel:not([hidden]) { display: flex; flex-direction: column; }",
    ".zdl-ls-acc-body:not([hidden]) { display: flex; flex-direction: column; }",
    ".zdl-ls-chev { transition: transform 160ms ease; color: var(--z-text-muted); }",
    ".zdl-ls-acc-trigger.is-active .zdl-ls-chev { transform: rotate(180deg); color: var(--z-primary); }",
    ".zdl-ls-subtab {",
    "  font: inherit;",
    "  font-size: 12px;",
    "  font-weight: 500;",
    "  padding: 6px 12px;",
    "  border-radius: 8px;",
    "  border: 1px solid transparent;",
    "  background: transparent;",
    "  color: var(--z-text-muted);",
    "  cursor: pointer;",
    "  display: inline-flex;",
    "  align-items: center;",
    "  gap: 6px;",
    "  white-space: nowrap;",
    "}",
    ".zdl-ls-subtab:hover { color: var(--z-text); background: var(--z-surface-var); }",
    ".zdl-ls-subtab.is-active {",
    "  background: var(--z-primary-container);",
    "  border-color: var(--z-primary);",
    "  color: var(--z-primary);",
    "}",

    /* ---- Launchers ---- */
    ".zdl-ls-spot {",
    "  width: 100%; max-width: 720px; border-radius: 18px;",
    "  background: var(--z-surface); border: 1px solid var(--z-border);",
    "  box-shadow: 0 18px 40px rgba(0, 0, 0, 0.28); overflow: hidden;",
    "  display: flex; flex-direction: column;",
    "}",
    ".zdl-ls-spot-body { display: grid; grid-template-columns: minmax(0, 58fr) minmax(0, 42fr); min-height: 318px; }",
    ".zdl-ls-spot-row {",
    "  display: flex; align-items: center; gap: 10px; padding: 7px 10px;",
    "  border-radius: 10px; border: 1px solid transparent; cursor: pointer;",
    "}",
    ".zdl-ls-spot-row:hover { background: var(--z-surface-low); }",
    ".zdl-ls-spot-row.is-active { background: var(--z-primary-container); border-color: var(--z-primary); }",
    ".zdl-ls-spot-ico {",
    "  width: 30px; height: 30px; border-radius: 9px; flex-shrink: 0;",
    "  display: flex; align-items: center; justify-content: center;",
    "  background: var(--z-surface-var); color: var(--z-text);",
    "}",
    ".zdl-ls-spot-row.is-active .zdl-ls-spot-ico { background: var(--z-primary); color: var(--z-on-primary); }",

    ".zdl-ls-gnome-ov {",
    "  width: 100%; max-width: 700px; border-radius: 18px;",
    "  background: var(--z-bg); border: 1px solid var(--z-hairline);",
    "  padding: 22px 24px 20px; display: flex; flex-direction: column; align-items: center; gap: 18px;",
    "}",
    ".zdl-ls-gnome-pill {",
    "  width: 100%; max-width: 360px; display: flex; align-items: center; gap: 10px;",
    "  padding: 10px 16px; border-radius: 999px;",
    "  background: var(--z-surface); border: 1px solid var(--z-border);",
    "}",
    ".zdl-ls-gnome-grid { width: 100%; max-width: 560px; display: grid; grid-template-columns: repeat(6, minmax(0, 1fr)); gap: 8px; }",
    ".zdl-ls-gnome-app {",
    "  display: flex; flex-direction: column; align-items: center; gap: 7px;",
    "  padding: 10px 4px; border-radius: 14px; cursor: pointer; text-align: center;",
    "}",
    ".zdl-ls-gnome-app:hover { background: var(--z-surface); }",
    ".zdl-ls-gnome-tile {",
    "  width: 44px; height: 44px; border-radius: 14px; display: flex; align-items: center; justify-content: center;",
    "  background: var(--z-surface-var); color: var(--z-primary);",
    "}",
    ".zdl-ls-gnome-group { width: 100%; max-width: 560px; background: var(--z-surface); border-radius: 14px; overflow: hidden; }",
    ".zdl-ls-gnome-row {",
    "  display: flex; align-items: center; gap: 12px; padding: 9px 14px;",
    "  border-top: 1px solid var(--z-hairline); cursor: pointer;",
    "}",
    ".zdl-ls-gnome-row:first-child { border-top: 0; }",
    ".zdl-ls-gnome-row:hover { background: var(--z-surface-var); }",

    ".zdl-ls-kde-wrap {",
    "  width: 100%; max-width: 680px; border-radius: 14px;",
    "  background: var(--z-surface); border: 1px solid var(--z-border);",
    "  box-shadow: 0 16px 36px rgba(0, 0, 0, 0.24); overflow: hidden; display: flex; flex-direction: column;",
    "}",
    ".zdl-ls-kde-row {",
    "  display: flex; align-items: center; gap: 10px; padding: 8px 12px;",
    "  border-left: 3px solid transparent; border-radius: 6px; cursor: pointer;",
    "}",
    ".zdl-ls-kde-row:hover { background: var(--z-surface-low); }",
    ".zdl-ls-kde-row.is-active { background: var(--z-primary-container); border-left-color: var(--z-primary); }",
    ".zdl-ls-kickoff-body { display: grid; grid-template-columns: 168px minmax(0, 1fr); min-height: 280px; }",
    ".zdl-ls-kickoff-cat {",
    "  display: flex; align-items: center; gap: 8px; padding: 7px 10px; border-radius: 7px;",
    "  font-size: 12px; color: var(--z-text-muted); cursor: pointer;",
    "}",
    ".zdl-ls-kickoff-cat.is-active { background: var(--z-primary-container); color: var(--z-primary); font-weight: 600; }",
    ".zdl-ls-kickoff-grid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 6px; align-content: start; }",
    ".zdl-ls-kickoff-tile {",
    "  display: flex; flex-direction: column; align-items: center; gap: 6px; padding: 10px 6px;",
    "  border-radius: 8px; cursor: pointer; text-align: center;",
    "}",
    ".zdl-ls-kickoff-tile:hover { background: var(--z-surface-var); }",

    ".zdl-ls-win-start {",
    "  width: 100%; max-width: 560px; border-radius: 16px;",
    "  background: var(--z-surface); border: 1px solid var(--z-border);",
    "  box-shadow: 0 20px 44px rgba(0, 0, 0, 0.28); overflow: hidden; display: flex; flex-direction: column;",
    "}",
    ".zdl-ls-win-grid { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 4px; }",
    ".zdl-ls-win-pin {",
    "  display: flex; flex-direction: column; align-items: center; gap: 6px; padding: 10px 4px;",
    "  border-radius: 8px; cursor: pointer; text-align: center;",
    "}",
    ".zdl-ls-win-pin:hover { background: var(--z-surface-var); }",
    ".zdl-ls-win-rec { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 6px; }",

    ".zdl-ls-wl-shell {",
    "  width: 100%; max-width: 670px; border-radius: 18px;",
    "  background: var(--z-surface); border: 1px solid var(--z-border);",
    "  box-shadow: 0 18px 38px rgba(0, 0, 0, 0.26); overflow: hidden;",
    "  display: grid; grid-template-columns: 56px minmax(0, 1fr);",
    "}",
    ".zdl-ls-wl-rail {",
    "  background: var(--z-surface-low); border-right: 1px solid var(--z-hairline);",
    "  padding: 12px 0; display: flex; flex-direction: column; align-items: center; gap: 8px;",
    "}",
    ".zdl-ls-wl-mode {",
    "  width: 34px; height: 34px; border-radius: 10px; border: 1px solid transparent;",
    "  background: transparent; color: var(--z-text-muted); cursor: pointer;",
    "  display: flex; align-items: center; justify-content: center;",
    "}",
    ".zdl-ls-wl-mode:hover { background: var(--z-surface-var); color: var(--z-text); }",
    ".zdl-ls-wl-mode.is-active { background: var(--z-primary-container); border-color: var(--z-primary); color: var(--z-primary); }",
    ".zdl-ls-wl-row {",
    "  display: grid; grid-template-columns: 26px minmax(0, 1fr) auto auto; align-items: center; gap: 10px;",
    "  padding: 6px 10px; border-radius: 9px; border-left: 2px solid transparent; cursor: pointer;",
    "}",
    ".zdl-ls-wl-row:hover { background: var(--z-surface-low); }",
    ".zdl-ls-wl-row.is-active { background: var(--z-primary-container); border-left-color: var(--z-primary); }",

    /* ---- Settings Windows (1366x768 -> ~960x580 proportion) ---- */
    ".zdl-ls-win {",
    "  width: 100%; max-width: 960px; min-height: 520px; border-radius: 16px;",
    "  background: var(--z-bg); border: 1px solid var(--z-border);",
    "  box-shadow: 0 20px 44px rgba(0, 0, 0, 0.24); overflow: hidden;",
    "  display: grid; grid-template-columns: 190px minmax(0, 1fr);",
    "}",
    ".zdl-ls-win-ios { grid-template-columns: 222px minmax(0, 1fr); }",
    ".zdl-ls-win-kde { grid-template-columns: 206px minmax(0, 1fr); }",
    ".zdl-ls-win-win { grid-template-columns: 204px minmax(0, 1fr); }",
    ".zdl-ls-win-zen { grid-template-columns: 62px 168px minmax(0, 1fr); }",
    ".zdl-ls-side {",
    "  background: var(--z-surface-low); border-right: 1px solid var(--z-hairline);",
    "  padding: 12px 10px; display: flex; flex-direction: column; gap: 4px;",
    "}",
    ".zdl-ls-searchbox {",
    "  display: flex; align-items: center; gap: 8px; padding: 6px 10px; border-radius: 8px;",
    "  background: var(--z-surface); border: 1px solid var(--z-hairline); margin-bottom: 8px;",
    "}",
    ".zdl-ls-nav {",
    "  position: relative; display: flex; align-items: center; gap: 9px; padding: 7px 10px;",
    "  border-radius: 8px; font-size: 12px; color: var(--z-text-muted); cursor: pointer;",
    "}",
    ".zdl-ls-nav:hover { background: var(--z-surface-var); color: var(--z-text); }",
    ".zdl-ls-nav.is-active { background: var(--z-primary-container); color: var(--z-text); font-weight: 600; }",
    ".zdl-ls-nav-bar {",
    "  position: absolute; left: 2px; top: 7px; bottom: 7px; width: 3px;",
    "  border-radius: 999px; background: var(--z-primary);",
    "}",
    ".zdl-ls-group {",
    "  background: var(--z-surface); border: 1px solid var(--z-hairline);",
    "  border-radius: 12px; overflow: hidden;",
    "}",
    ".zdl-ls-row {",
    "  display: flex; align-items: center; justify-content: space-between; gap: 14px;",
    "  padding: 11px 14px; border-top: 1px solid var(--z-hairline);",
    "}",
    ".zdl-ls-row:first-child { border-top: 0; }",
    ".zdl-ls-row-title { font-size: 12px; font-weight: 600; color: var(--z-text); line-height: 1.3; }",
    ".zdl-ls-row-sub { font-size: 11px; color: var(--z-text-muted); line-height: 1.35; margin-top: 2px; }",
    ".zdl-ls-sec-label {",
    "  font-size: 11px; font-weight: 600; letter-spacing: 0.02em;",
    "  color: var(--z-text-muted); margin: 0 0 6px 2px;",
    "}",
    ".zdl-ls-ios-badge {",
    "  width: 22px; height: 22px; border-radius: 6px; flex-shrink: 0;",
    "  display: flex; align-items: center; justify-content: center; color: #e8edf3;",
    "}",
    ".zdl-ls-dot {",
    "  width: 6px; height: 6px; border-radius: 999px; background: var(--z-primary); flex-shrink: 0;",
    "}",
    ".zdl-ls-acc {",
    "  background: var(--z-surface); border: 1px solid var(--z-hairline);",
    "  border-radius: 10px; overflow: hidden;",
    "}",
    ".zdl-ls-acc-trigger {",
    "  width: 100%; border: 0; background: transparent; color: var(--z-text); font: inherit;",
    "  display: flex; align-items: center; justify-content: space-between; gap: 12px;",
    "  padding: 12px 14px; cursor: pointer; text-align: left;",
    "}",
    ".zdl-ls-acc-trigger:hover { background: var(--z-surface-low); }",
    ".zdl-ls-acc-body {",
    "  border-top: 1px solid var(--z-hairline); background: var(--z-surface-low);",
    "  padding: 10px 14px; gap: 10px;",
    "}",
    ".zdl-ls-zen-rail {",
    "  background: var(--z-surface-low); border-right: 1px solid var(--z-hairline);",
    "  padding: 12px 6px; display: flex; flex-direction: column; align-items: center; gap: 6px;",
    "}",
    ".zdl-ls-zen-dom {",
    "  width: 48px; padding: 6px 2px; border-radius: 10px; border: 1px solid transparent;",
    "  background: transparent; color: var(--z-text-muted); font: inherit; font-size: 10px;",
    "  font-weight: 500; cursor: pointer; display: flex; flex-direction: column; align-items: center; gap: 4px;",
    "}",
    ".zdl-ls-zen-dom:hover { background: var(--z-surface-var); color: var(--z-text); }",
    ".zdl-ls-zen-dom.is-active { background: var(--z-primary-container); border-color: var(--z-primary); color: var(--z-primary); }",
    "@media (max-width: 720px) {",
    "  .zdl-ls-spot-body { grid-template-columns: 1fr; }",
    "  .zdl-ls-gnome-grid { grid-template-columns: repeat(3, minmax(0, 1fr)); }",
    "  .zdl-ls-win, .zdl-ls-win-ios, .zdl-ls-win-kde, .zdl-ls-win-win { grid-template-columns: 1fr; }",
    "  .zdl-ls-win-zen { grid-template-columns: 58px minmax(0, 1fr); }",
    "  .zdl-ls-zen-sub { display: none; }",
    "}"
  ].join("\n");

  if (typeof document !== "undefined" && !document.getElementById(STYLE_ID)) {
    var styleEl = document.createElement("style");
    styleEl.id = STYLE_ID;
    styleEl.textContent = CSS;
    document.head.appendChild(styleEl);
  }

  // ---- Ícones SVG Rounded 2.0px (viewBox 0 0 24 24, zero emoji, zero PUA) ----
  var ICON_PATHS = {
    search: '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.6-3.6"/>',
    neovim: '<path d="M5 4v16l4-3V9l6 11h4V4l-4 3v8L9 4H5z"/>',
    globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3a14 14 0 0 1 0 18"/><path d="M12 3a14 14 0 0 0 0 18"/>',
    terminal: '<polyline points="4 17 10 11 4 5"/><line x1="12" y1="19" x2="20" y2="19"/>',
    folder: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7z"/>',
    music: '<path d="M9 18V6l11-2v12"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="17.5" cy="16" r="2.5"/>',
    settings: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09a1.65 1.65 0 0 0-1-1.51 1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09a1.65 1.65 0 0 0 1.51-1 1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c0 .7.4 1.3 1 1.51H21a2 2 0 0 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z"/>',
    calc: '<rect x="4" y="3" width="16" height="18" rx="2"/><line x1="8" y1="7" x2="16" y2="7"/><line x1="8" y1="12" x2="8.01" y2="12"/><line x1="12" y1="12" x2="12.01" y2="12"/><line x1="16" y1="12" x2="16.01" y2="12"/><line x1="8" y1="16" x2="8.01" y2="16"/><line x1="12" y1="16" x2="12.01" y2="16"/><line x1="16" y1="16" x2="16.01" y2="16"/>',
    window: '<rect x="3" y="4" width="18" height="16" rx="2"/><line x1="3" y1="9" x2="21" y2="9"/><line x1="7" y1="6.5" x2="7.01" y2="6.5"/>',
    file: '<path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8l-5-5z"/><polyline points="14 3 14 8 19 8"/>',
    command: '<path d="M18 3a3 3 0 0 0-3 3v12a3 3 0 1 0 3-3H6a3 3 0 1 0 3 3V6a3 3 0 1 0-3 3h12a3 3 0 0 0 0-6z"/>',
    clipboard: '<rect x="8" y="2" width="8" height="4" rx="1"/><path d="M16 4h2a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2h2"/>',
    pin: '<path d="M12 17v5"/><path d="M9 10.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24V16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V7a1 1 0 0 1 1-1 1 1 0 0 0 0-2H8a1 1 0 0 0 0 2 1 1 0 0 1 1 1z"/>',
    power: '<path d="M12 2v10"/><path d="M18.36 6.64a9 9 0 1 1-12.73 0"/>',
    lock: '<rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
    user: '<circle cx="12" cy="8" r="4"/><path d="M5 20a7 7 0 0 1 14 0"/>',
    chevR: '<polyline points="9 18 15 12 9 6"/>',
    chevD: '<polyline points="6 9 12 15 18 9"/>',
    palette: '<circle cx="12" cy="12" r="9"/><circle cx="8.5" cy="10" r="1"/><circle cx="12" cy="7.5" r="1"/><circle cx="15.5" cy="10" r="1"/><path d="M12 21a2.5 2.5 0 0 1-1.5-4.5c.8-.6 1.5-1.1 2.7-1.1H16a3 3 0 0 0 3-3"/>',
    panelTop: '<rect x="3" y="4" width="18" height="16" rx="2"/><line x1="3" y1="9" x2="21" y2="9"/>',
    sliders: '<line x1="4" y1="21" x2="4" y2="14"/><line x1="4" y1="10" x2="4" y2="3"/><line x1="12" y1="21" x2="12" y2="12"/><line x1="12" y1="8" x2="12" y2="3"/><line x1="20" y1="21" x2="20" y2="16"/><line x1="20" y1="12" x2="20" y2="3"/><line x1="2" y1="14" x2="6" y2="14"/><line x1="10" y1="8" x2="14" y2="8"/><line x1="18" y1="16" x2="22" y2="16"/>',
    grid: '<rect x="4" y="4" width="6" height="6" rx="1.5"/><rect x="14" y="4" width="6" height="6" rx="1.5"/><rect x="4" y="14" width="6" height="6" rx="1.5"/><rect x="14" y="14" width="6" height="6" rx="1.5"/>',
    home: '<path d="M3 10.5 12 3l9 7.5"/><path d="M5 9.5V20h14V9.5"/>',
    image: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="9" r="1.5"/><path d="m21 15-5-5L5 20"/>',
    bell: '<path d="M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9"/><path d="M10 21a2 2 0 0 0 4 0"/>',
    keyboard: '<rect x="2" y="5" width="20" height="14" rx="2"/><line x1="6" y1="9" x2="6.01" y2="9"/><line x1="10" y1="9" x2="10.01" y2="9"/><line x1="14" y1="9" x2="14.01" y2="9"/><line x1="18" y1="9" x2="18.01" y2="9"/><line x1="7" y1="15" x2="17" y2="15"/>',
    layers: '<polygon points="12 3 3 8 12 13 21 8 12 3"/><polyline points="3 13 12 18 21 13"/>',
    rotateCcw: '<polyline points="3 4 3 10 9 10"/><path d="M3.5 15a9 9 0 1 0 2.13-9.36L3 10"/>',
    undo: '<polyline points="9 14 4 9 9 4"/><path d="M20 20v-7a4 4 0 0 0-4-4H4"/>',
    check: '<polyline points="20 6 9 17 4 12"/>',
    moon: '<path d="M21 12.8A9 9 0 1 1 11.2 3 7 7 0 0 0 21 12.8z"/>',
    type: '<polyline points="4 7 4 4 20 4 20 7"/><line x1="9" y1="20" x2="15" y2="20"/><line x1="12" y1="4" x2="12" y2="20"/>',
    zap: '<polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/>',
    shield: '<path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/>',
    dock: '<rect x="3" y="4" width="18" height="16" rx="2"/><rect x="6" y="15" width="12" height="2" rx="1"/>',
    star: '<polygon points="12 3 14.8 8.7 21 9.6 16.5 14 17.6 20.2 12 17.2 6.4 20.2 7.5 14 3 9.6 9.2 8.7 12 3"/>',
    clock: '<circle cx="12" cy="12" r="9"/><polyline points="12 7 12 12 15.5 14"/>',
  };

  function ic(name, size, extraStyle) {
    var sz = size || 15;
    var p = ICON_PATHS[name] || ICON_PATHS.grid;
    var st = extraStyle ? ' style="' + extraStyle + '"' : "";
    return (
      '<svg class="zdl-ls-svg" width="' + sz + '" height="' + sz +
      '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"' +
      st + ">" + p + "</svg>"
    );
  }

  // Emblema oficial: Zênite de Sextante Orgânico (S2) — config/zenith/core/icons.luau
  function emblem(size, bgCut) {
    var sz = size || 20;
    var cut = bgCut || "var(--z-surface-low)";
    return (
      '<svg class="zdl-ls-svg" width="' + sz + '" height="' + sz +
      '" viewBox="0 0 24 24" aria-hidden="true">' +
      '<path d="M10.4 6.8L4.9 15.4M12 7.0V16.0M13.6 6.8L19.1 15.4" fill="none" stroke="var(--z-text)" stroke-width="1.95" stroke-linecap="round"/>' +
      '<path d="M7.8 11.0Q12 13.0 16.2 11.0" fill="none" stroke="var(--z-primary)" stroke-width="1.85" stroke-linecap="round"/>' +
      '<path d="M3.4 15.6A11.5 11.5 0 0 0 20.6 15.6" fill="none" stroke="var(--z-primary)" stroke-width="1.9" stroke-linecap="round"/>' +
      '<path d="M4.1 14.4A11.2 11.2 0 0 0 19.9 14.4" fill="none" stroke="var(--z-text)" stroke-width="2.05" stroke-linecap="round"/>' +
      '<circle cx="12" cy="18.5" r="3.0" fill="' + cut + '"/>' +
      '<circle cx="12" cy="18.5" r="1.85" fill="var(--z-text)"/>' +
      '<circle cx="12" cy="3.7" r="2.35" fill="var(--z-primary)"/>' +
      "</svg>"
    );
  }

  function sw(active, label) {
    return (
      '<button type="button" class="zdl-ls-switch' + (active ? " is-active" : "") +
      '" data-toggle-active aria-label="' + label + '" title="' + label + '"></button>'
    );
  }

  // Catálogo único dos 7 itens obrigatórios de Launcher
  var LAUNCHER_APPS = [
    { name: "Neovim", sub: "Editor modal · Dev", cat: "Dev", cmd: "nvim", icon: "neovim", keys: "neovim nvim editor codigo dev" },
    { name: "Brave Browser", sub: "Navegador · Internet", cat: "Web", cmd: "brave", icon: "globe", keys: "brave browser navegador web internet" },
    { name: "Foot Terminal", sub: "Terminal Wayland · Sistema", cat: "Term", cmd: "foot", icon: "terminal", keys: "foot terminal shell wayland console" },
    { name: "Yazi", sub: "Gerenciador de arquivos", cat: "Arq", cmd: "yazi", icon: "folder", keys: "yazi arquivos file manager pasta" },
    { name: "Spotify", sub: "Streaming de música", cat: "Mídia", cmd: "spotify", icon: "music", keys: "spotify musica midia audio streaming" },
    { name: "Configurações", sub: "Preferências do Zenith", cat: "Sistema", cmd: "zenith settings", icon: "settings", keys: "configuracoes settings preferencias zenith painel" },
    { name: "= 24 * 60", sub: "Calculadora · Resultado: 1440", cat: "Calc", cmd: "1440", icon: "calc", keys: "calculadora calc matematica = 24 * 60 1440" },
  ];

  // =========================================================================
  // PILAR 3 — LAUNCHER (5 Referências)
  // =========================================================================

  function buildLauncherIOS() {
    var rows = LAUNCHER_APPS.map(function (a, i) {
      var active = i === 0 ? " is-active" : "";
      var isCalc = a.cat === "Calc";
      return (
        '<div class="zdl-ls-spot-row' + active + '" data-search-item data-search-text="' + a.keys + '">' +
        '<div class="zdl-ls-spot-ico">' + ic(a.icon, 15) + "</div>" +
        '<div style="flex:1;min-width:0;">' +
        '<div style="font-size:12px;font-weight:600;line-height:1.25;' + (isCalc ? "font-family:var(--z-font-mono);" : "") + '">' + a.name + "</div>" +
        '<div style="font-size:11px;color:var(--z-text-muted);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">' + a.sub + "</div>" +
        "</div>" +
        (i === 0 ? '<span class="zdl-ls-kbd">↵</span>' : '<span style="font-size:10px;color:var(--z-text-muted);">' + a.cat + "</span>") +
        "</div>"
      );
    }).join("");

    return (
      '<div class="zdl-ls-root">' +
      '<div class="zdl-ls-spot">' +
      '<div style="display:flex;align-items:center;gap:10px;padding:13px 16px;border-bottom:1px solid var(--z-hairline);">' +
      '<span style="color:var(--z-primary);">' + ic("search", 17) + "</span>" +
      '<input type="text" class="zdl-ls-input" data-launcher-search placeholder="Buscar apps, janelas, arquivos ou = 24 * 60..." autocomplete="off" style="font-size:15px;font-weight:500;">' +
      '<span class="zdl-ls-kbd">ESC</span>' +
      "</div>" +
      '<div style="display:flex;align-items:center;gap:6px;padding:8px 16px;border-bottom:1px solid var(--z-hairline);background:var(--z-surface-low);overflow-x:auto;">' +
      '<button type="button" class="zdl-ls-chip is-active" data-toggle-active>Tudo</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Apps</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Janelas</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Calc</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Arquivos</button>' +
      "</div>" +
      '<div class="zdl-ls-spot-body">' +
      '<div style="padding:8px;display:flex;flex-direction:column;gap:2px;border-right:1px solid var(--z-hairline);">' +
      rows +
      "</div>" +
      '<div style="padding:16px;background:var(--z-surface-low);display:flex;flex-direction:column;justify-content:space-between;gap:12px;">' +
      '<div style="display:flex;flex-direction:column;gap:12px;">' +
      '<div style="display:flex;align-items:center;gap:12px;">' +
      '<div style="width:46px;height:46px;border-radius:13px;background:var(--z-primary-container);border:1px solid var(--z-primary);color:var(--z-primary);display:flex;align-items:center;justify-content:center;">' + ic("neovim", 22) + "</div>" +
      '<div><div style="font-size:15px;font-weight:700;line-height:1.2;">Neovim</div>' +
      '<div style="font-size:11px;color:var(--z-text-muted);margin-top:2px;">Editor · Workspace 1</div></div>' +
      "</div>" +
      '<div style="background:var(--z-surface);border:1px solid var(--z-hairline);border-radius:10px;padding:10px 12px;display:flex;flex-direction:column;gap:6px;font-size:11px;">' +
      '<div style="display:flex;justify-content:space-between;gap:8px;"><span class="zdl-ls-muted">Comando</span><span class="zdl-ls-mono" style="color:var(--z-primary);">foot -e nvim</span></div>' +
      '<div style="display:flex;justify-content:space-between;gap:8px;border-top:1px solid var(--z-hairline);padding-top:6px;"><span class="zdl-ls-muted">Janela ativa</span><span>zenith-shell</span></div>' +
      '<div style="display:flex;justify-content:space-between;gap:8px;border-top:1px solid var(--z-hairline);padding-top:6px;"><span class="zdl-ls-muted">Último uso</span><span>agora</span></div>' +
      "</div>" +
      '<div style="font-size:11px;color:var(--z-text-muted);line-height:1.45;">Editor modal leve para terminal Wayland com LSP, treesitter e atalhos rápidos.</div>' +
      "</div>" +
      '<div style="display:flex;gap:8px;">' +
      '<button type="button" class="zdl-ls-pill-btn is-primary" style="flex:1;justify-content:center;">Abrir</button>' +
      '<button type="button" class="zdl-ls-pill-btn" data-toggle-active>' + ic("pin", 13) + "Fixar</button>" +
      "</div>" +
      "</div>" +
      "</div>" +
      '<div style="display:flex;align-items:center;justify-content:space-between;padding:8px 16px;border-top:1px solid var(--z-hairline);font-size:11px;color:var(--z-text-muted);background:var(--z-surface);">' +
      '<span style="display:inline-flex;align-items:center;gap:6px;">' + emblem(14, "var(--z-surface)") + "<span>7 itens · Frecência ativa</span></span>" +
      '<span style="display:inline-flex;align-items:center;gap:8px;"><span><span class="zdl-ls-kbd">↵</span> Abrir</span><span><span class="zdl-ls-kbd">⌘K</span> Ações</span><span><span class="zdl-ls-kbd">Tab</span> Prévia</span></span>' +
      "</div>" +
      "</div></div>"
    );
  }

  function buildLauncherGNOME() {
    var freq = LAUNCHER_APPS.slice(0, 6).map(function (a) {
      var shortName = a.name === "Brave Browser" ? "Brave" : a.name === "Foot Terminal" ? "Foot" : a.name;
      return (
        '<div class="zdl-ls-gnome-app" data-search-item data-search-text="' + a.keys + '">' +
        '<div class="zdl-ls-gnome-tile">' + ic(a.icon, 21) + "</div>" +
        '<span style="font-size:11px;font-weight:500;color:var(--z-text);line-height:1.2;">' + shortName + "</span>" +
        "</div>"
      );
    }).join("");

    var calc = LAUNCHER_APPS[6];
    return (
      '<div class="zdl-ls-root">' +
      '<div class="zdl-ls-gnome-ov">' +
      '<div class="zdl-ls-gnome-pill">' +
      '<span style="color:var(--z-text-muted);">' + ic("search", 16) + "</span>" +
      '<input type="text" class="zdl-ls-input" data-launcher-search placeholder="Digite para pesquisar..." autocomplete="off" style="font-size:13px;">' +
      "</div>" +
      '<div class="zdl-ls-gnome-grid">' + freq + "</div>" +
      '<div style="width:100%;max-width:560px;display:flex;flex-direction:column;gap:12px;">' +
      '<div>' +
      '<div class="zdl-ls-sec-label">Calculadora</div>' +
      '<div class="zdl-ls-gnome-group">' +
      '<div class="zdl-ls-gnome-row" data-search-item data-search-text="' + calc.keys + '">' +
      '<span style="color:var(--z-primary);">' + ic("calc", 16) + "</span>" +
      '<span style="flex:1;font-size:12px;font-weight:600;" class="zdl-ls-mono">= 24 * 60</span>' +
      '<span class="zdl-ls-mono" style="font-size:14px;font-weight:700;color:var(--z-primary);">1440</span>' +
      "</div></div></div>" +
      '<div>' +
      '<div class="zdl-ls-sec-label">Janelas Abertas</div>' +
      '<div class="zdl-ls-gnome-group">' +
      '<div class="zdl-ls-gnome-row" data-search-item data-search-text="foot dotfiles terminal janela workspace 2">' +
      '<span style="color:var(--z-text-muted);">' + ic("window", 15) + "</span>" +
      '<div style="flex:1;min-width:0;"><div style="font-size:12px;font-weight:600;">Foot — dotfiles</div><div style="font-size:11px;color:var(--z-text-muted);">Workspace 2</div></div>' +
      '<span class="zdl-ls-kbd">WS 2</span>' +
      "</div>" +
      '<div class="zdl-ls-gnome-row" data-search-item data-search-text="brave zenith docs navegador janela workspace 1">' +
      '<span style="color:var(--z-text-muted);">' + ic("globe", 15) + "</span>" +
      '<div style="flex:1;min-width:0;"><div style="font-size:12px;font-weight:600;">Brave — Zenith Docs</div><div style="font-size:11px;color:var(--z-text-muted);">Workspace 1</div></div>' +
      '<span class="zdl-ls-kbd">WS 1</span>' +
      "</div></div></div>" +
      '<div>' +
      '<div class="zdl-ls-sec-label">Arquivos Recentes</div>' +
      '<div class="zdl-ls-gnome-group">' +
      '<div class="zdl-ls-gnome-row" data-search-item data-search-text="theme.luau arquivo recente config zenith core">' +
      '<span style="color:var(--z-text-muted);">' + ic("file", 15) + "</span>" +
      '<span style="flex:1;font-size:12px;" class="zdl-ls-mono">theme.luau</span>' +
      '<span style="font-size:11px;color:var(--z-text-muted);">config/zenith/core</span>' +
      "</div>" +
      '<div class="zdl-ls-gnome-row" data-search-item data-search-text="design.md arquivo recente docs">' +
      '<span style="color:var(--z-text-muted);">' + ic("file", 15) + "</span>" +
      '<span style="flex:1;font-size:12px;" class="zdl-ls-mono">DESIGN.md</span>' +
      '<span style="font-size:11px;color:var(--z-text-muted);">docs/</span>' +
      "</div></div></div>" +
      "</div></div></div>"
    );
  }

  function buildLauncherKDE() {
    var krunnerRows = [LAUNCHER_APPS[6]].concat(LAUNCHER_APPS.slice(0, 6)).map(function (a, i) {
      var groupLabel = i === 0 ? "Cálculo" : i === 1 ? "Aplicativos" : "";
      var header = groupLabel
        ? '<div style="font-size:10px;font-weight:600;text-transform:uppercase;letter-spacing:0.05em;color:var(--z-text-muted);padding:6px 12px 2px;">' + groupLabel + "</div>"
        : "";
      return (
        header +
        '<div class="zdl-ls-kde-row' + (i === 0 ? " is-active" : "") + '" data-search-item data-search-text="' + a.keys + '">' +
        '<span style="color:' + (i === 0 ? "var(--z-primary)" : "var(--z-text-muted)") + ';">' + ic(a.icon, 16) + "</span>" +
        '<div style="flex:1;min-width:0;">' +
        '<div style="font-size:12px;font-weight:600;' + (a.cat === "Calc" ? "font-family:var(--z-font-mono);" : "") + '">' +
        (a.cat === "Calc" ? "= 24 * 60 → 1440" : a.name) + "</div>" +
        '<div style="font-size:11px;color:var(--z-text-muted);">' + a.sub + "</div>" +
        "</div>" +
        '<span class="zdl-ls-mono" style="font-size:10px;color:var(--z-text-muted);">' + a.cmd + "</span>" +
        "</div>"
      );
    }).join("");

    var kickoffTiles = LAUNCHER_APPS.map(function (a) {
      var lbl = a.name === "Brave Browser" ? "Brave" : a.name === "Foot Terminal" ? "Foot" : a.name === "= 24 * 60" ? "= 24 * 60" : a.name;
      return (
        '<div class="zdl-ls-kickoff-tile" data-search-item data-search-text="' + a.keys + '">' +
        '<div style="width:36px;height:36px;border-radius:10px;background:var(--z-surface-var);color:var(--z-primary);display:flex;align-items:center;justify-content:center;">' + ic(a.icon, 18) + "</div>" +
        '<span style="font-size:11px;font-weight:500;line-height:1.2;' + (a.cat === "Calc" ? "font-family:var(--z-font-mono);" : "") + '">' + lbl + "</span>" +
        (a.cat === "Calc" ? '<span class="zdl-ls-mono" style="font-size:10px;color:var(--z-primary);">1440</span>' : "") +
        "</div>"
      );
    }).join("");

    return (
      '<div class="zdl-ls-root">' +
      '<div class="zdl-ls-kde-wrap">' +
      '<div style="display:flex;align-items:center;justify-content:space-between;gap:8px;padding:8px 12px;background:var(--z-surface-low);border-bottom:1px solid var(--z-hairline);">' +
      '<div style="display:inline-flex;gap:4px;">' +
      '<button type="button" class="zdl-ls-subtab is-active" data-subtab="krunner">' + ic("search", 13) + "KRunner</button>" +
      '<button type="button" class="zdl-ls-subtab" data-subtab="kickoff">' + ic("grid", 13) + "Kickoff</button>" +
      "</div>" +
      '<span style="font-size:11px;color:var(--z-text-muted);">Alternância ao vivo · <span class="zdl-ls-kbd">Alt+Espaço</span></span>' +
      "</div>" +

      '<div class="zdl-ls-subpanel is-active" data-subpanel="krunner">' +
      '<div style="display:flex;align-items:center;gap:10px;padding:11px 14px;border-bottom:2px solid var(--z-primary);">' +
      '<span style="color:var(--z-primary);">' + ic("search", 16) + "</span>" +
      '<input type="text" class="zdl-ls-input" data-launcher-search placeholder="Pesquisar, calcular = 24 * 60 ou executar comando..." autocomplete="off" style="font-size:14px;">' +
      '<button type="button" class="zdl-ls-btn" data-toggle-active title="Fixar janela" style="width:26px;height:26px;border-radius:6px;color:var(--z-text-muted);">' + ic("pin", 14) + "</button>" +
      "</div>" +
      '<div style="padding:6px 0 8px;display:flex;flex-direction:column;gap:1px;">' +
      krunnerRows +
      '<div style="font-size:10px;font-weight:600;text-transform:uppercase;letter-spacing:0.05em;color:var(--z-text-muted);padding:6px 12px 2px;">Sistema</div>' +
      '<div class="zdl-ls-kde-row" data-search-item data-search-text="bloquear tela lock sessao sistema">' +
      '<span style="color:var(--z-text-muted);">' + ic("lock", 15) + "</span>" +
      '<div style="flex:1;font-size:12px;font-weight:500;">Bloquear tela</div>' +
      '<span class="zdl-ls-mono" style="font-size:10px;color:var(--z-text-muted);">loginctl</span>' +
      "</div></div></div>" +

      '<div class="zdl-ls-subpanel" data-subpanel="kickoff" hidden>' +
      '<div style="display:flex;align-items:center;gap:10px;padding:10px 14px;border-bottom:1px solid var(--z-hairline);">' +
      '<span style="color:var(--z-text-muted);">' + ic("search", 15) + "</span>" +
      '<input type="text" class="zdl-ls-input" data-launcher-search placeholder="Filtrar aplicativos no Kickoff..." autocomplete="off" style="font-size:13px;">' +
      "</div>" +
      '<div class="zdl-ls-kickoff-body">' +
      '<div style="padding:8px;border-right:1px solid var(--z-hairline);background:var(--z-surface-low);display:flex;flex-direction:column;gap:2px;">' +
      '<div class="zdl-ls-kickoff-cat is-active">' + ic("star", 14) + "Favoritos</div>" +
      '<div class="zdl-ls-kickoff-cat">' + ic("neovim", 14) + "Desenvolvimento</div>" +
      '<div class="zdl-ls-kickoff-cat">' + ic("globe", 14) + "Internet</div>" +
      '<div class="zdl-ls-kickoff-cat">' + ic("music", 14) + "Multimídia</div>" +
      '<div class="zdl-ls-kickoff-cat">' + ic("folder", 14) + "Utilitários</div>" +
      '<div class="zdl-ls-kickoff-cat">' + ic("settings", 14) + "Sistema</div>" +
      "</div>" +
      '<div style="padding:12px;" class="zdl-ls-kickoff-grid">' + kickoffTiles + "</div>" +
      "</div>" +
      '<div style="display:flex;align-items:center;justify-content:space-between;padding:8px 14px;border-top:1px solid var(--z-hairline);background:var(--z-surface-low);font-size:11px;">' +
      '<span class="zdl-ls-muted">Lucas · Wayland</span>' +
      '<div style="display:inline-flex;gap:6px;">' +
      '<button type="button" class="zdl-ls-pill-btn">' + ic("lock", 12) + "Bloquear</button>" +
      '<button type="button" class="zdl-ls-pill-btn">' + ic("power", 12) + "Energia</button>" +
      "</div></div></div>" +
      "</div></div>"
    );
  }

  function buildLauncherWindows() {
    var pinned = LAUNCHER_APPS.concat([
      { name: "Arquivos", sub: "Pastas locais", cat: "Arq", cmd: "yazi ~", icon: "layers", keys: "arquivos pastas documentos home" },
    ]).map(function (a) {
      var shortLabel = a.name === "Brave Browser" ? "Brave" : a.name === "Foot Terminal" ? "Foot" : a.name;
      return (
        '<div class="zdl-ls-win-pin" data-search-item data-search-text="' + a.keys + '">' +
        '<div style="width:38px;height:38px;border-radius:10px;background:var(--z-surface-var);color:var(--z-primary);display:flex;align-items:center;justify-content:center;">' + ic(a.icon, 19) + "</div>" +
        '<span style="font-size:11px;font-weight:500;line-height:1.2;' + (a.cat === "Calc" ? "font-family:var(--z-font-mono);" : "") + '">' + shortLabel + "</span>" +
        (a.cat === "Calc" ? '<span class="zdl-ls-mono" style="font-size:10px;color:var(--z-text-muted);">1440</span>' : "") +
        "</div>"
      );
    }).join("");

    var recs = [
      { title: "DESIGN.md", sub: "Editado há 4 min", icon: "file", keys: "design.md docs" },
      { title: "theme.luau", sub: "Editado há 12 min", icon: "file", keys: "theme.luau lua core" },
      { title: "config.json", sub: "Aberto hoje", icon: "settings", keys: "config.json zenith" },
      { title: "Captura 13:40", sub: "Imagens · hoje", icon: "image", keys: "captura screenshot imagem" },
    ].map(function (r) {
      return (
        '<div style="display:flex;align-items:center;gap:10px;padding:7px 8px;border-radius:8px;cursor:pointer;" data-search-item data-search-text="' + r.keys + '">' +
        '<span style="width:28px;height:28px;border-radius:7px;background:var(--z-surface-low);color:var(--z-text-muted);display:flex;align-items:center;justify-content:center;flex-shrink:0;">' + ic(r.icon, 14) + "</span>" +
        '<div style="min-width:0;"><div style="font-size:12px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">' + r.title + '</div><div style="font-size:10px;color:var(--z-text-muted);">' + r.sub + "</div></div>" +
        "</div>"
      );
    }).join("");

    return (
      '<div class="zdl-ls-root">' +
      '<div class="zdl-ls-win-start">' +
      '<div style="padding:18px 22px 14px;display:flex;flex-direction:column;gap:16px;">' +
      '<div style="display:flex;align-items:center;gap:10px;padding:8px 14px;border-radius:999px;background:var(--z-surface-low);border:1px solid var(--z-hairline);border-bottom:2px solid var(--z-primary);">' +
      '<span style="color:var(--z-primary);">' + ic("search", 15) + "</span>" +
      '<input type="text" class="zdl-ls-input" data-launcher-search placeholder="Pesquisar aplicativos, arquivos e cálculos..." autocomplete="off" style="font-size:12px;">' +
      "</div>" +
      '<div>' +
      '<div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:8px;padding:0 4px;">' +
      '<span style="font-size:12px;font-weight:600;">Fixados</span>' +
      '<span style="font-size:11px;color:var(--z-text-muted);display:inline-flex;align-items:center;gap:3px;">Todos' + ic("chevR", 12) + "</span>" +
      "</div>" +
      '<div class="zdl-ls-win-grid">' + pinned + "</div>" +
      "</div>" +
      '<div>' +
      '<div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:6px;padding:0 4px;">' +
      '<span style="font-size:12px;font-weight:600;">Recomendados</span>' +
      '<span style="font-size:11px;color:var(--z-text-muted);display:inline-flex;align-items:center;gap:3px;">Mais' + ic("chevR", 12) + "</span>" +
      "</div>" +
      '<div class="zdl-ls-win-rec">' + recs + "</div>" +
      "</div>" +
      "</div>" +
      '<div style="display:flex;align-items:center;justify-content:space-between;padding:10px 22px;background:var(--z-surface-low);border-top:1px solid var(--z-hairline);">' +
      '<div style="display:flex;align-items:center;gap:9px;">' +
      '<div style="width:28px;height:28px;border-radius:999px;background:var(--z-primary-container);color:var(--z-primary);border:1px solid var(--z-primary);display:flex;align-items:center;justify-content:center;">' + ic("user", 14) + "</div>" +
      '<div><div style="font-size:12px;font-weight:600;line-height:1.15;">Lucas</div><div style="font-size:10px;color:var(--z-text-muted);">Sessão local</div></div>' +
      "</div>" +
      '<button type="button" class="zdl-ls-btn" title="Energia" aria-label="Energia" style="width:32px;height:32px;border-radius:8px;color:var(--z-text-muted);border:1px solid var(--z-hairline);background:var(--z-surface);">' + ic("power", 15) + "</button>" +
      "</div>" +
      "</div></div>"
    );
  }

  function buildLauncherWayland() {
    var rows = LAUNCHER_APPS.map(function (a, i) {
      var active = i === 0 ? " is-active" : "";
      var label = a.cat === "Calc" ? "= 24 * 60" : a.name;
      return (
        '<div class="zdl-ls-wl-row' + active + '" data-search-item data-search-text="' + a.keys + '">' +
        '<span style="color:' + (i === 0 ? "var(--z-primary)" : "var(--z-text-muted)") + ';display:flex;justify-content:center;">' + ic(a.icon, 14) + "</span>" +
        '<div style="min-width:0;display:flex;align-items:baseline;gap:8px;">' +
        '<span style="font-size:12px;font-weight:600;' + (a.cat === "Calc" ? "font-family:var(--z-font-mono);" : "") + '">' + label + "</span>" +
        '<span style="font-size:11px;color:var(--z-text-muted);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">' + a.sub + "</span>" +
        "</div>" +
        '<span class="zdl-ls-mono" style="font-size:10px;color:' + (i === 0 ? "var(--z-primary)" : "var(--z-text-muted)") + ';">' + a.cmd + "</span>" +
        '<span class="zdl-ls-kbd">' + (i === 0 ? "↵" : "^" + (i + 1)) + "</span>" +
        "</div>"
      );
    }).join("");

    return (
      '<div class="zdl-ls-root">' +
      '<div class="zdl-ls-wl-shell">' +
      '<div class="zdl-ls-wl-rail">' +
      '<div style="margin-bottom:6px;" title="Zênite de Sextante">' + emblem(24, "var(--z-surface-low)") + "</div>" +
      '<button type="button" class="zdl-ls-wl-mode is-active" data-toggle-active title="Aplicativos">' + ic("grid", 15) + "</button>" +
      '<button type="button" class="zdl-ls-wl-mode" data-toggle-active title="Janelas (@)">' + ic("window", 15) + "</button>" +
      '<button type="button" class="zdl-ls-wl-mode" data-toggle-active title="Calculadora (=)">' + ic("calc", 15) + "</button>" +
      '<button type="button" class="zdl-ls-wl-mode" data-toggle-active title="Shell (>)">' + ic("terminal", 15) + "</button>" +
      '<button type="button" class="zdl-ls-wl-mode" data-toggle-active title="Clipboard (:)">' + ic("clipboard", 15) + "</button>" +
      "</div>" +
      '<div style="display:flex;flex-direction:column;min-width:0;">' +
      '<div style="display:flex;align-items:center;gap:10px;padding:11px 14px;border-bottom:1px solid var(--z-hairline);">' +
      '<span class="zdl-ls-mono" style="color:var(--z-primary);font-size:14px;font-weight:700;">&gt;</span>' +
      '<input type="text" class="zdl-ls-input zdl-ls-mono" data-launcher-search placeholder="app, @janela, =24*60, >cmd, :clip" autocomplete="off" style="font-size:13px;">' +
      '<span class="zdl-ls-kbd">7/7</span>' +
      "</div>" +
      '<div style="display:flex;align-items:center;gap:10px;padding:6px 14px;background:var(--z-surface-low);border-bottom:1px solid var(--z-hairline);font-size:10px;" class="zdl-ls-mono">' +
      '<span><strong style="color:var(--z-primary);">@</strong> janelas</span>' +
      '<span class="zdl-ls-muted">·</span>' +
      '<span><strong style="color:var(--z-primary);">=</strong> calc</span>' +
      '<span class="zdl-ls-muted">·</span>' +
      '<span><strong style="color:var(--z-primary);">&gt;</strong> shell</span>' +
      '<span class="zdl-ls-muted">·</span>' +
      '<span><strong style="color:var(--z-primary);">:</strong> clipboard</span>' +
      "</div>" +
      '<div style="padding:8px;display:flex;flex-direction:column;gap:2px;">' + rows + "</div>" +
      '<div style="display:flex;align-items:center;justify-content:space-between;padding:7px 14px;border-top:1px solid var(--z-hairline);background:var(--z-surface-low);font-size:10px;color:var(--z-text-muted);" class="zdl-ls-mono">' +
      "<span>1366×768 · matte_velvet</span>" +
      "<span>↑↓ mover · ↵ abrir · esc sair</span>" +
      "</div></div></div></div>"
    );
  }

  // =========================================================================
  // PILAR 4 — CONFIGURAÇÕES EM 1366×768 (5 Referências, ~960×580)
  // =========================================================================

  function buildSettingsGNOME() {
    var nav = [
      { id: "home", icon: "home", label: "Início" },
      { id: "app", icon: "palette", label: "Aparência", active: true },
      { id: "bar", icon: "panelTop", label: "Barra & Dock" },
      { id: "pan", icon: "sliders", label: "Painéis" },
      { id: "wid", icon: "grid", label: "Widgets" },
      { id: "hyp", icon: "window", label: "Hyprland" },
      { id: "sys", icon: "settings", label: "Sistema" },
    ].map(function (n) {
      return '<div class="zdl-ls-nav' + (n.active ? " is-active" : "") + '">' + ic(n.icon, 14) + "<span>" + n.label + "</span></div>";
    }).join("");

    return (
      '<div class="zdl-ls-root">' +
      '<div class="zdl-ls-win" data-window-spec="960x580">' +
      '<div class="zdl-ls-side">' +
      '<div style="padding:4px 6px 8px;display:flex;align-items:center;justify-content:space-between;">' +
      '<span style="font-size:12px;font-weight:700;">Configurações</span>' +
      emblem(15, "var(--z-surface-low)") +
      "</div>" +
      '<div class="zdl-ls-searchbox">' +
      '<span style="color:var(--z-text-muted);">' + ic("search", 13) + "</span>" +
      '<input type="text" class="zdl-ls-input" placeholder="Buscar..." style="font-size:11px;">' +
      "</div>" +
      nav +
      "</div>" +
      '<div style="padding:26px 28px;display:flex;flex-direction:column;align-items:center;">' +
      '<div style="width:100%;max-width:520px;display:flex;flex-direction:column;gap:20px;">' +
      '<div>' +
      '<div style="font-size:18px;font-weight:700;line-height:1.2;">Aparência</div>' +
      '<div style="font-size:12px;color:var(--z-text-muted);margin-top:4px;">Preferências de cor, material fosco e tipografia em lista agrupada.</div>' +
      "</div>" +
      '<div>' +
      '<div class="zdl-ls-sec-label">Tema &amp; Superfície</div>' +
      '<div class="zdl-ls-group">' +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Modo escuro</div><div class="zdl-ls-row-sub">Usa a rampa Matte Velvet de baixa luminância</div></div>' + sw(true, "Modo escuro") + "</div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Seguir papel de parede</div><div class="zdl-ls-row-sub">Temperatura contínua via Matugen</div></div>' + sw(true, "Seguir papel de parede") + "</div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Proteção Anti-VGA</div><div class="zdl-ls-row-sub">Limita o claro em L ≤ 0.862 para evitar estourar brancos</div></div>' + sw(true, "Proteção Anti-VGA") + "</div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Tom cromático</div><div class="zdl-ls-row-sub">Regula a saturação das superfícies</div></div>' +
      '<div style="display:inline-flex;gap:4px;">' +
      '<button type="button" class="zdl-ls-chip is-active" data-toggle-active>Auto</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Sóbrio</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Vivo</button>' +
      "</div></div>" +
      "</div></div>" +
      '<div>' +
      '<div class="zdl-ls-sec-label">Tipografia &amp; Movimento</div>' +
      '<div class="zdl-ls-group">' +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Fonte da interface</div><div class="zdl-ls-row-sub">Monospace tabular mantida para relógio e métricas</div></div><span style="font-size:12px;color:var(--z-text-muted);">Inter</span></div>' +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Animações reduzidas</div><div class="zdl-ls-row-sub">Transições secas para maior fluidez em 60 Hz</div></div>' + sw(false, "Animações reduzidas") + "</div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Escala da interface</div><div class="zdl-ls-row-sub">Calibrada para 1366×768 @ 1x</div></div><span class="zdl-ls-mono" style="font-size:12px;color:var(--z-text-muted);">100%</span></div>' +
      "</div></div>" +
      "</div></div></div></div>"
    );
  }

  function buildSettingsIOS() {
    var items = [
      { icon: "palette", label: "Aparência", bg: "#7c5cbf", active: true },
      { icon: "panelTop", label: "Barra & Dock", bg: "#3b76c4" },
      { icon: "bell", label: "Notificações", bg: "#c4514b" },
      { icon: "image", label: "Papel de Parede", bg: "#2e8b7d" },
      { icon: "keyboard", label: "Atalhos", bg: "#5d687a" },
      { icon: "window", label: "Hyprland", bg: "#4e61b8" },
      { icon: "settings", label: "Sistema", bg: "#6f6a61" },
    ].map(function (it) {
      return (
        '<div class="zdl-ls-nav' + (it.active ? " is-active" : "") + '">' +
        '<span class="zdl-ls-ios-badge" style="background:' + it.bg + ';">' + ic(it.icon, 13) + "</span>" +
        "<span>" + it.label + "</span></div>"
      );
    }).join("");

    return (
      '<div class="zdl-ls-root">' +
      '<div class="zdl-ls-win zdl-ls-win-ios" data-window-spec="960x580">' +
      '<div class="zdl-ls-side">' +
      '<div class="zdl-ls-searchbox">' +
      '<span style="color:var(--z-text-muted);">' + ic("search", 13) + "</span>" +
      '<input type="text" class="zdl-ls-input" placeholder="Buscar ajustes" style="font-size:11px;">' +
      "</div>" +
      items +
      "</div>" +
      '<div style="padding:22px 26px;display:flex;flex-direction:column;gap:16px;">' +
      '<div style="display:flex;align-items:center;gap:12px;padding-bottom:6px;border-bottom:1px solid var(--z-hairline);">' +
      '<span class="zdl-ls-ios-badge" style="width:38px;height:38px;border-radius:10px;background:#7c5cbf;">' + ic("palette", 20) + "</span>" +
      '<div><div style="font-size:16px;font-weight:700;line-height:1.2;">Aparência</div>' +
      '<div style="font-size:11px;color:var(--z-text-muted);margin-top:2px;">Ajuste o tema Matte Velvet, a cor de destaque e o comportamento de bordas e transparência.</div></div>' +
      "</div>" +
      '<div class="zdl-ls-group">' +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Estilo de aparência</div><div class="zdl-ls-row-sub">Claro, Escuro ou Automático</div></div>' +
      '<div style="display:inline-flex;gap:4px;">' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Claro</button>' +
      '<button type="button" class="zdl-ls-chip is-active" data-toggle-active>Escuro</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Auto</button>' +
      "</div></div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Paleta Dinâmica</div><div class="zdl-ls-row-sub">Matugen → Matte Velvet (Sextante)</div></div><span style="display:inline-flex;align-items:center;gap:4px;font-size:11px;color:var(--z-text-muted);">Zenith' + ic("chevR", 14) + "</span></div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Tipografia &amp; Mono</div><div class="zdl-ls-row-sub">Inter + JetBrainsMono Nerd Font</div></div><span style="display:inline-flex;align-items:center;gap:4px;font-size:11px;color:var(--z-text-muted);">Padrão' + ic("chevR", 14) + "</span></div>" +
      "</div>" +
      '<div class="zdl-ls-group">' +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Proteção Anti-VGA</div><div class="zdl-ls-row-sub">Trava superfícies claras abaixo de L = 0.862</div></div>' + sw(true, "Proteção Anti-VGA") + "</div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Reduzir transparência</div><div class="zdl-ls-row-sub">Força opacidade sólida em menus e popups</div></div>' + sw(true, "Reduzir transparência") + "</div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Dicas de barra (Tooltips)</div><div class="zdl-ls-row-sub">Exibe descrições ao parar o cursor sobre widgets</div></div>' + sw(false, "Dicas de barra") + "</div>" +
      "</div>" +
      "</div></div></div>"
    );
  }

  function buildSettingsKDE() {
    var nav = [
      { icon: "home", label: "Início Rápido", active: true },
      { icon: "palette", label: "Aparência", mod: true },
      { icon: "panelTop", label: "Barra & Dock", mod: true },
      { icon: "bell", label: "Notificações" },
      { icon: "keyboard", label: "Atalhos" },
      { icon: "window", label: "Hyprland", mod: true },
      { icon: "settings", label: "Sistema" },
    ].map(function (n) {
      return (
        '<div class="zdl-ls-nav' + (n.active ? " is-active" : "") + '">' +
        (n.active ? '<span class="zdl-ls-nav-bar"></span>' : "") +
        ic(n.icon, 14) +
        '<span style="flex:1;">' + n.label + "</span>" +
        (n.mod ? '<span class="zdl-ls-dot" title="Contém ajustes modificados"></span>' : "") +
        "</div>"
      );
    }).join("");

    return (
      '<div class="zdl-ls-root">' +
      '<div class="zdl-ls-win zdl-ls-win-kde" data-window-spec="960x580">' +
      '<div class="zdl-ls-side">' +
      '<div class="zdl-ls-searchbox">' +
      '<span style="color:var(--z-text-muted);">' + ic("search", 13) + "</span>" +
      '<input type="text" class="zdl-ls-input" placeholder="Filtrar módulos..." style="font-size:11px;">' +
      "</div>" +
      nav +
      '<div style="margin-top:auto;padding:8px 10px;border-top:1px solid var(--z-hairline);display:flex;align-items:center;gap:6px;font-size:11px;color:var(--z-text-muted);">' +
      '<span class="zdl-ls-dot"></span><span>3 módulos modificados</span>' +
      "</div></div>" +
      '<div style="display:flex;flex-direction:column;min-width:0;">' +
      '<div style="display:flex;align-items:center;justify-content:space-between;padding:12px 20px;border-bottom:1px solid var(--z-hairline);background:var(--z-surface);">' +
      '<div style="display:inline-flex;gap:6px;">' +
      '<button type="button" class="zdl-ls-subtab is-active" data-subtab="home">' + ic("home", 13) + "Início Rápido</button>" +
      '<button type="button" class="zdl-ls-subtab" data-subtab="appearance">' + ic("palette", 13) + "Aparência" + '<span class="zdl-ls-dot"></span></button>' +
      "</div>" +
      '<span class="zdl-ls-mono" style="font-size:10px;color:var(--z-text-muted);">1366×768 · Matte Velvet</span>' +
      "</div>" +

      '<div style="flex:1;padding:18px 20px;display:flex;flex-direction:column;">' +
      '<div class="zdl-ls-subpanel is-active" data-subpanel="home" style="gap:14px;">' +
      '<div style="display:flex;align-items:center;justify-content:space-between;gap:12px;padding:12px 14px;border-radius:12px;background:var(--z-surface);border:1px solid var(--z-hairline);">' +
      '<div><div style="font-size:13px;font-weight:700;">Tema do Ambiente</div><div style="font-size:11px;color:var(--z-text-muted);margin-top:2px;">Matte Velvet Dinâmico · Zenith Slate 216°</div></div>' +
      '<div style="display:inline-flex;gap:6px;">' +
      '<button type="button" class="zdl-ls-chip is-active" data-toggle-active>Escuro</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Claro</button>' +
      "</div></div>" +
      '<div class="zdl-ls-group">' +
      '<div class="zdl-ls-row"><div style="display:flex;align-items:center;gap:8px;"><span class="zdl-ls-dot"></span><div><div class="zdl-ls-row-title">Modo escuro ativo</div><div class="zdl-ls-row-sub">appearance.mode = "dark"</div></div></div>' + sw(true, "Modo escuro ativo") + "</div>" +
      '<div class="zdl-ls-row"><div style="display:flex;align-items:center;gap:8px;"><span class="zdl-ls-dot"></span><div><div class="zdl-ls-row-title">Dock flutuante</div><div class="zdl-ls-row-sub">dock.enabled = false</div></div></div>' + sw(false, "Dock flutuante") + "</div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Proteção Anti-VGA</div><div class="zdl-ls-row-sub">Limita branco no modo claro (L ≤ 0.862)</div></div>' + sw(true, "Proteção Anti-VGA") + "</div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Tooltips na barra</div><div class="zdl-ls-row-sub">Desligado por padrão para menos ruído visual</div></div>' + sw(false, "Tooltips na barra") + "</div>" +
      "</div></div>" +

      '<div class="zdl-ls-subpanel" data-subpanel="appearance" hidden style="gap:14px;">' +
      '<div class="zdl-ls-sec-label">Ajustes de Aparência (• alterado do padrão)</div>' +
      '<div class="zdl-ls-group">' +
      '<div class="zdl-ls-row"><div style="display:flex;align-items:center;gap:8px;"><span class="zdl-ls-dot"></span><div><div class="zdl-ls-row-title">Paleta de cores</div><div class="zdl-ls-row-sub">appearance.palette</div></div></div>' +
      '<div style="display:inline-flex;gap:4px;">' +
      '<button type="button" class="zdl-ls-chip is-active" data-toggle-active>Zenith</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Matugen</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Catppuccin</button>' +
      "</div></div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Tom cromático</div><div class="zdl-ls-row-sub">Auto regula intensidade pela saturação do wallpaper</div></div><span class="zdl-ls-mono" style="font-size:11px;color:var(--z-primary);">auto</span></div>' +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Opacidade Matte Velvet</div><div class="zdl-ls-row-sub">Alta legibilidade em 1366×768</div></div><span class="zdl-ls-mono" style="font-size:11px;color:var(--z-text-muted);">0.96</span></div>' +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Movimento reduzido</div><div class="zdl-ls-row-sub">Desativa molas elásticas</div></div>' + sw(false, "Movimento reduzido") + "</div>" +
      "</div></div>" +
      "</div>" +

      '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:10px 20px;border-top:1px solid var(--z-hairline);background:var(--z-surface);">' +
      '<button type="button" class="zdl-ls-pill-btn">' + ic("rotateCcw", 13) + "Restaurar Padrões</button>" +
      '<div style="display:inline-flex;gap:8px;">' +
      '<button type="button" class="zdl-ls-pill-btn">' + ic("undo", 13) + "Desfazer</button>" +
      '<button type="button" class="zdl-ls-pill-btn is-primary">' + ic("check", 13) + "Aplicar</button>" +
      "</div></div></div></div></div>"
    );
  }

  function buildSettingsWindows() {
    var nav = [
      { icon: "home", label: "Início" },
      { icon: "palette", label: "Aparência", active: true },
      { icon: "panelTop", label: "Barra" },
      { icon: "dock", label: "Dock" },
      { icon: "sliders", label: "Painéis" },
      { icon: "window", label: "Hyprland" },
      { icon: "settings", label: "Sistema" },
    ].map(function (n) {
      return (
        '<div class="zdl-ls-nav' + (n.active ? " is-active" : "") + '">' +
        (n.active ? '<span class="zdl-ls-nav-bar"></span>' : "") +
        ic(n.icon, 14) + "<span>" + n.label + "</span></div>"
      );
    }).join("");

    function expander(key, icon, title, summary, bodyHtml, open) {
      return (
        '<div class="zdl-ls-acc">' +
        '<button type="button" class="zdl-ls-acc-trigger' + (open ? " is-active" : "") + '" data-accordion-trigger="' + key + '">' +
        '<div style="display:flex;align-items:center;gap:12px;min-width:0;">' +
        '<span style="color:var(--z-primary);">' + ic(icon, 16) + "</span>" +
        '<div style="min-width:0;"><div class="zdl-ls-row-title">' + title + '</div><div class="zdl-ls-row-sub">' + summary + "</div></div>" +
        "</div>" +
        '<span class="zdl-ls-chev">' + ic("chevD", 15) + "</span>" +
        "</button>" +
        '<div class="zdl-ls-acc-body" data-accordion-body="' + key + '"' + (open ? "" : " hidden") + ">" +
        bodyHtml +
        "</div></div>"
      );
    }

    return (
      '<div class="zdl-ls-root">' +
      '<div class="zdl-ls-win zdl-ls-win-win" data-window-spec="960x580">' +
      '<div class="zdl-ls-side">' +
      '<div style="display:flex;align-items:center;gap:8px;padding:4px 8px 10px;">' +
      emblem(18, "var(--z-surface-low)") +
      '<span style="font-size:12px;font-weight:700;">Zenith</span>' +
      "</div>" +
      '<div class="zdl-ls-searchbox">' +
      '<input type="text" class="zdl-ls-input" placeholder="Localizar configuração" style="font-size:11px;">' +
      '<span style="color:var(--z-text-muted);">' + ic("search", 13) + "</span>" +
      "</div>" +
      nav +
      "</div>" +
      '<div style="padding:20px 24px;display:flex;flex-direction:column;gap:14px;">' +
      '<div style="display:flex;align-items:center;gap:6px;font-size:15px;">' +
      '<button type="button" class="zdl-ls-btn" style="color:var(--z-text-muted);font-weight:500;">Aparência</button>' +
      '<span class="zdl-ls-muted">' + ic("chevR", 14) + "</span>" +
      '<span style="font-weight:700;">Superfícies &amp; Vidro</span>' +
      "</div>" +
      expander(
        "surface",
        "layers",
        "Material de superfície",
        "Matte Velvet · Opacidade 0.96 · Anti-VGA ligado",
        '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:wrap;">' +
        '<span style="font-size:11px;color:var(--z-text-muted);">Perfil base</span>' +
        '<div style="display:inline-flex;gap:5px;">' +
        '<button type="button" class="zdl-ls-chip is-active" data-toggle-active>Matte Velvet</button>' +
        '<button type="button" class="zdl-ls-chip" data-toggle-active>Sólido</button>' +
        '<button type="button" class="zdl-ls-chip" data-toggle-active>Fosco Leve</button>' +
        "</div></div>" +
        '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;border-top:1px solid var(--z-hairline);padding-top:8px;">' +
        '<span style="font-size:12px;">Proteção Anti-VGA (L ≤ 0.862 no claro)</span>' + sw(true, "Proteção Anti-VGA") +
        "</div>",
        true
      ) +
      expander(
        "palette",
        "palette",
        "Paleta &amp; destaque",
        "Dinâmico · Fallback Zenith Slate 216°",
        '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;">' +
        '<span style="font-size:12px;">Derivar cor do papel de parede (Matugen)</span>' + sw(true, "Derivar cor do wallpaper") +
        "</div>" +
        '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;border-top:1px solid var(--z-hairline);padding-top:8px;">' +
        '<span style="font-size:11px;color:var(--z-text-muted);">Intensidade</span>' +
        '<div style="display:inline-flex;gap:5px;">' +
        '<button type="button" class="zdl-ls-chip is-active" data-toggle-active>Auto</button>' +
        '<button type="button" class="zdl-ls-chip" data-toggle-active>Sóbrio</button>' +
        '<button type="button" class="zdl-ls-chip" data-toggle-active>Vivo</button>' +
        "</div></div>",
        false
      ) +
      expander(
        "motion",
        "zap",
        "Movimento &amp; desempenho",
        "Normal · Molas ativas em 60 Hz",
        '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;">' +
        '<span style="font-size:12px;">Reduzir animações</span>' + sw(false, "Reduzir animações") +
        "</div>" +
        '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;border-top:1px solid var(--z-hairline);padding-top:8px;">' +
        '<span style="font-size:12px;">Modo baixo consumo (sem blur)</span>' + sw(false, "Modo baixo consumo") +
        "</div>",
        false
      ) +
      expander(
        "type",
        "type",
        "Tipografia &amp; escala",
        "Inter · JetBrainsMono Nerd Font · 100%",
        '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;">' +
        '<span style="font-size:12px;">Números tabulares em relógio e métricas</span>' + sw(true, "Números tabulares") +
        "</div>",
        false
      ) +
      "</div></div></div>"
    );
  }

  function buildSettingsWayland() {
    var domains = [
      { id: "visual", icon: "palette", label: "Visual", active: true, key: "Alt+1" },
      { id: "barra", icon: "panelTop", label: "Barra", key: "Alt+2" },
      { id: "paineis", icon: "sliders", label: "Painéis", key: "Alt+3" },
      { id: "widgets", icon: "grid", label: "Widgets", key: "Alt+4" },
      { id: "hypr", icon: "window", label: "Hypr", key: "Alt+5" },
      { id: "system", icon: "settings", label: "Sistema", key: "Alt+6" },
    ].map(function (d) {
      return (
        '<button type="button" class="zdl-ls-zen-dom' + (d.active ? " is-active" : "") + '" title="' + d.label + " (" + d.key + ')">' +
        ic(d.icon, 15) + "<span>" + d.label + "</span></button>"
      );
    }).join("");

    return (
      '<div class="zdl-ls-root">' +
      '<div class="zdl-ls-win zdl-ls-win-zen" data-window-spec="960x580">' +
      '<div class="zdl-ls-zen-rail">' +
      '<div style="margin-bottom:6px;" title="Zenith-Shell">' + emblem(24, "var(--z-surface-low)") + "</div>" +
      domains +
      "</div>" +
      '<div class="zdl-ls-side zdl-ls-zen-sub" style="background:var(--z-surface);">' +
      '<div style="font-size:10px;font-weight:700;text-transform:uppercase;letter-spacing:0.06em;color:var(--z-text-muted);padding:4px 8px 6px;">Visual</div>' +
      '<div class="zdl-ls-nav">' + ic("home", 13) + "<span>Início</span></div>" +
      '<div class="zdl-ls-nav is-active">' + ic("palette", 13) + '<span style="flex:1;">Aparência</span><span class="zdl-ls-dot"></span></div>' +
      '<div class="zdl-ls-nav">' + ic("image", 13) + "<span>Papel de Parede</span></div>" +
      '<div style="margin-top:auto;padding:8px;border-top:1px solid var(--z-hairline);font-size:10px;color:var(--z-text-muted);" class="zdl-ls-mono">Alt+1..6 · 2 ajustes</div>' +
      "</div>" +
      '<div style="padding:18px 22px;display:flex;flex-direction:column;gap:14px;min-width:0;">' +
      '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;">' +
      '<div><div style="font-size:15px;font-weight:700;line-height:1.2;">Aparência</div>' +
      '<div style="font-size:11px;color:var(--z-text-muted);margin-top:2px;">Matte Velvet Orgânico · 1366×768 @ 1x</div></div>' +
      '<span class="zdl-ls-kbd">matte_velvet</span>' +
      "</div>" +

      '<div style="border-radius:12px;background:var(--z-bg);border:1px solid var(--z-hairline);padding:12px 14px;display:flex;flex-direction:column;gap:12px;">' +
      '<div style="display:flex;align-items:center;justify-content:space-between;font-size:10px;color:var(--z-text-muted);">' +
      '<span>PREVIEW AO VIVO</span><span class="zdl-ls-mono">quickshell · r16</span></div>' +
      '<div style="display:flex;align-items:center;justify-content:space-between;padding:5px 10px;border-radius:999px;background:var(--z-surface);border:1px solid var(--z-border);font-size:10px;">' +
      '<span style="display:inline-flex;align-items:center;gap:6px;">' + emblem(12, "var(--z-surface)") + '<span style="color:var(--z-primary);font-weight:700;">1</span><span class="zdl-ls-muted">2</span><span class="zdl-ls-muted">3</span></span>' +
      '<span class="zdl-ls-mono" style="font-weight:600;">14:32</span>' +
      '<span class="zdl-ls-muted zdl-ls-mono">62% · 84%</span>' +
      "</div>" +
      '<div style="display:flex;align-items:center;justify-content:space-between;gap:10px;padding:8px 10px;border-radius:10px;background:var(--z-surface);border:1px solid var(--z-hairline);">' +
      '<span style="font-size:11px;font-weight:600;">Cartão de superfície</span>' +
      '<span style="font-size:10px;padding:3px 8px;border-radius:999px;background:var(--z-primary-container);border:1px solid var(--z-primary);color:var(--z-primary);font-weight:600;">Ativo</span>' +
      "</div></div>" +

      '<div class="zdl-ls-group">' +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Modo &amp; Paleta</div><div class="zdl-ls-row-sub">appearance.palette = "zenith"</div></div>' +
      '<div style="display:inline-flex;gap:4px;">' +
      '<button type="button" class="zdl-ls-chip is-active" data-toggle-active>Zenith</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Matugen</button>' +
      '<button type="button" class="zdl-ls-chip" data-toggle-active>Catppuccin</button>' +
      "</div></div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Proteção Anti-VGA no Claro</div><div class="zdl-ls-row-sub">Trava cartões em L ≤ 0.862</div></div>' + sw(true, "Proteção Anti-VGA no Claro") + "</div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Intensidade automática</div><div class="zdl-ls-row-sub">Sóbrio ↔ Vivo pela saturação do wallpaper</div></div>' + sw(true, "Intensidade automática") + "</div>" +
      '<div class="zdl-ls-row"><div><div class="zdl-ls-row-title">Reduzir movimento</div><div class="zdl-ls-row-sub">Desativa molas em telas 60 Hz</div></div>' + sw(false, "Reduzir movimento") + "</div>" +
      "</div>" +
      "</div></div></div>"
    );
  }

  var launcher = [
    {
      id: "launcher_ios",
      refKey: "ios",
      refBadge: "iOS / macOS",
      title: "Spotlight / Raycast Split-Preview",
      tagline: "Busca ampla com chips sutis, lista 58% à esquerda e prévia de ações rápidas 42% à direita.",
      pros: [
        "Mostra comando, workspace e ações rápidas sem abrir o app",
        "Chips discretos reduzem ruído em buscas mistas",
        "Atalhos de teclado explícitos no rodapé aceleram a curva de aprendizado",
      ],
      tradeoffs: [
        "Largura maior (~720px) exige mais área útil central em 1366×768",
        "Painel lateral de prévia pede estado de seleção bem sincronizado",
      ],
      html: buildLauncherIOS(),
    },
    {
      id: "launcher_gnome",
      refKey: "gnome",
      refBadge: "GNOME Adwaita",
      title: "Overview Search",
      tagline: "Pílula central flutuante, grade limpa de apps frequentes e resultados agrupados sem excesso de bordas.",
      pros: [
        "Baixíssima carga visual com hierarquia por espaço e agrupamento",
        "Reconhecimento imediato de apps frequentes por ícone grande",
        "Separa claramente calculadora, janelas abertas e arquivos recentes",
      ],
      tradeoffs: [
        "Menos informações técnicas inline por resultado (sem comando exec)",
        "Mais rolagem vertical se houver muitos arquivos ou janelas abertas",
      ],
      html: buildLauncherGNOME(),
    },
    {
      id: "launcher_kde",
      refKey: "kde",
      refBadge: "KDE Plasma 6",
      title: "KRunner ↔ Kickoff (Dual)",
      tagline: "Alterna ao vivo entre faixa compacta de busca instantânea e menu clássico por categorias.",
      pros: [
        "Atende tanto quem navega por teclado (KRunner) quanto por mouse (Kickoff)",
        "Resultados agrupados por tipo com ação de cálculo no topo",
        "Rodapé de sessão pronto para bloquear ou desligar com um clique",
      ],
      tradeoffs: [
        "Dois modos aumentam o código de estado e layout para manter",
        "Alternador no topo acrescenta uma linha extra acima da busca",
      ],
      html: buildLauncherKDE(),
    },
    {
      id: "launcher_windows",
      refKey: "windows",
      refBadge: "Windows 11 Fluent",
      title: "Start / PowerToys Run",
      tagline: "Cartão arredondado equilibrado com grade 4×2 de fixados, recentes em 2 colunas e rodapé de perfil.",
      pros: [
        "Proporção confortável em 1366×768 sem ocupar toda a largura",
        "Grade 4×2 favorece memória muscular para 8 apps principais",
        "Acesso direto ao perfil e botão de energia no rodapé",
      ],
      tradeoffs: [
        "Não expõe prévia lateral de comandos nem prefixos explícitos",
        "Seção de recomendados perde utilidade quando o usuário prefere só buscar",
      ],
      html: buildLauncherWindows(),
    },
    {
      id: "launcher_wayland",
      refKey: "wayland",
      refBadge: "Wayland Shells",
      title: "Rofi / Walker / Caelestia",
      tagline: "Cápsula rápida orientada a teclado com faixa de prefixos, rail Sextante e lista densa Matte Velvet.",
      pros: [
        "Máxima densidade informativa e foco total em teclado (^1..^7)",
        "Prefixos @ = > : ficam descobertos e clicáveis no próprio rail",
        "Identidade nativa Zenith com emblema Sextante e highlight Matte Velvet",
      ],
      tradeoffs: [
        "Curva inicial ligeiramente maior para usuários casuais de mouse",
        "Comandos em mono podem truncar em nomes de apps muito longos",
      ],
      html: buildLauncherWayland(),
    },
  ];

  var settings = [
    {
      id: "settings_gnome",
      refKey: "gnome",
      refBadge: "GNOME Adwaita",
      title: "Libadwaita Boxed Lists",
      tagline: "Sidebar enxuta e coluna central (520px) com grupos AdwPreferencesGroup sem caixas aninhadas.",
      pros: [
        "Zero bordas duplas: leitura calma e previsível em qualquer página",
        "Coluna centralizada de 520px evita linhas largas demais em 1366×768",
        "Padrão fácil de escalar para as 45 páginas de configuração do Zenith",
      ],
      tradeoffs: [
        "Não oferece preview visual embutido no topo da página",
        "Menos destaque para estado modificado comparado ao KDE",
      ],
      html: buildSettingsGNOME(),
    },
    {
      id: "settings_ios",
      refKey: "ios",
      refBadge: "iOS / macOS",
      title: "System Settings com Badges",
      tagline: "Sidebar com quadradinhos coloridos de 22px, grupos arredondados, switches e disclosures.",
      pros: [
        "Varredura visual ultrarrápida na sidebar pelos ícones coloridos",
        "Subpáginas com chevron mantêm cada tela curta e respirável",
        "Cabeçalho descritivo contextualiza imediatamente o módulo ativo",
      ],
      tradeoffs: [
        "Badges coloridos podem competir com paletas dinâmicas muito sóbrias",
        "Disclosures escondem opções que no Zenith ficam visíveis direto",
      ],
      html: buildSettingsIOS(),
    },
    {
      id: "settings_kde",
      refKey: "kde",
      refBadge: "KDE Plasma 6",
      title: "Quick Settings Home + Modificados",
      tagline: "Abas internas Início Rápido / Aparência, ponto indicador nos itens modificados e barra Aplicar.",
      pros: [
        "Visibilidade imediata do que foi alterado em relação ao config.json",
        "Fluxo explícito Restaurar / Desfazer / Aplicar evita mudanças acidentais",
        "Início Rápido reduz cliques para toggles diários",
      ],
      tradeoffs: [
        "Barra inferior fixa consome ~46px verticais em janelas de 580px",
        "Requer modelo de rascunho se o Aplicar deixar de ser ao vivo",
      ],
      html: buildSettingsKDE(),
    },
    {
      id: "settings_windows",
      refKey: "windows",
      refBadge: "Windows 11 Fluent",
      title: "Breadcrumb + Expanders",
      tagline: "Navegação por breadcrumb no topo e cartões expansíveis com resumo do estado atual.",
      pros: [
        "Progressão clara: resumo primeiro, controles detalhados ao expandir",
        "Reduz drasticamente a altura vertical inicial em 1366×768",
        "Breadcrumb deixa explícita a hierarquia da subpágina",
      ],
      tradeoffs: [
        "Exige um clique extra para revelar controles dentro de expanders fechados",
        "Muitos expanders empilhados parecem repetitivos se os resumos forem vagos",
      ],
      html: buildSettingsWindows(),
    },
    {
      id: "settings_wayland",
      refKey: "wayland",
      refBadge: "Wayland Shells",
      title: "Zenith 6-Domínios Refinado",
      tagline: "Evolução limpa da arquitetura atual com rail fino, sub-lista, preview ao vivo e zero bordas duplas.",
      pros: [
        "Preserva 100% da taxonomia real (Visual, Barra, Painéis, Widgets, Hypr, Sistema)",
        "Preview ao vivo no topo valida paleta e barra r16 sem sair do menu",
        "Atalhos Alt+1..6 e ponto de modificado cabem confortavelmente em 960×580",
      ],
      tradeoffs: [
        "Três colunas em telas abaixo de 900px exigem colapsar a sub-lista",
        "Preview ocupa área vertical nas páginas que têm muitas linhas",
      ],
      html: buildSettingsWayland(),
    },
  ];

  window.ZENITH_LAB_DATA = Object.assign(window.ZENITH_LAB_DATA || {}, {
    launcher: launcher,
    settings: settings,
  });
})();
