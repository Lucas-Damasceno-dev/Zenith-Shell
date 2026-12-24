/* Zenith Design Lab — Rodada 1 (app.js)
 * Motor cromático Matte Velvet + Anti-VGA (L <= 0.862), navegação das 6 abas,
 * galeria de snapshots reais v0.5.0, delegação de eventos interativos e persistência VPS.
 */
(function () {
  "use strict";

  const STORAGE_KEY = "zenith_design_lab_round1_v1";

  const WALLPAPER_PRESETS = {
    slate: { label: "Slate", hue: 216, sat: 0.24, tone: "sober" },
    espresso: { label: "Espresso", hue: 28, sat: 0.56, tone: "auto" },
    botanical: { label: "Botanical", hue: 148, sat: 0.44, tone: "auto" },
    violet: { label: "Violet", hue: 268, sat: 0.78, tone: "vibrant" }
  };

  const PILLARS = [
    {
      key: "bar",
      title: "Pilar 1 — Barra",
      subtitle: "Compare 5 arquiteturas de barra em largura total (1366×768) com dados reais da Zenith-Shell.",
      refSnapshot: "bar_01_quickshell.png",
      refLabel: "Referência real atual: Barra Quickshell (v0.5.0)",
      isBar: true
    },
    {
      key: "control_center",
      title: "Pilar 2 — Central de Controle",
      subtitle: "Teste toggles, sliders, gavetas inline e abas internas diretamente nos protótipos.",
      refSnapshot: "overlay_ControlCenter.png",
      refLabel: "Referência real atual: ControlCenter (v0.5.0)",
      isBar: false
    },
    {
      key: "launcher",
      title: "Pilar 3 — Launcher",
      subtitle: "Experimente busca em tempo real e troca de abas nos protótipos carregados.",
      refSnapshot: "overlay_Launcher.png",
      refLabel: "Referência real atual: Launcher (v0.5.0)",
      isBar: false
    },
    {
      key: "settings",
      title: "Pilar 4 — Configurações",
      subtitle: "Navegue por abas, acordeões e toggles nos protótipos do menu de configurações.",
      refSnapshot: "overlay_Settings.png",
      refLabel: "Referência real atual: Settings (v0.5.0)",
      isBar: false
    }
  ];

  const CATEGORY_ORDER = [
    { key: "all", label: "Todos" },
    { key: "pillars", label: "4 Pilares" },
    { key: "bars", label: "15 Presets de Barra" },
    { key: "daily", label: "Overlays Diários" },
    { key: "secondary", label: "Overlays Secundários" },
    { key: "settings", label: "Configurações" }
  ];

  const state = {
    tab: "compare",
    mode: "dark",
    preset: "slate",
    viewMode: "context",
    snapCategory: "all",
    snapSearch: "",
    qsSearch: "",
    craftSearch: "",
    craftGalleryOpen: false,
    mixOverlay: "control_center",
    selections: {
      bar: null,
      control_center: null,
      launcher: null,
      settings: null
    },
    pillarNotes: {
      bar: "",
      control_center: "",
      launcher: "",
      settings: ""
    },
    snapshotNotes: {},
    snapshotsData: null,
    snapshotsError: null,
    lightboxList: [],
    lightboxIndex: -1,
    updatedAt: null,
    savedAt: null
  };

  /* ---------- Color Engine (docs/DESIGN.md §3 + config/zenith/core/theme.luau) ---------- */
  function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v));
  }

  function lerp(a, b, t) {
    return a + (b - a) * clamp(t, 0, 1);
  }

  function hslToHex(h, s, l) {
    const hue = ((h % 360) + 360) % 360;
    const sat = clamp(s, 0, 1);
    const lig = clamp(l, 0, 1);
    const c = (1 - Math.abs(2 * lig - 1)) * sat;
    const hp = hue / 60;
    const x = c * (1 - Math.abs((hp % 2) - 1));
    let r1 = 0, g1 = 0, b1 = 0;
    if (hp < 1) { r1 = c; g1 = x; }
    else if (hp < 2) { r1 = x; g1 = c; }
    else if (hp < 3) { g1 = c; b1 = x; }
    else if (hp < 4) { g1 = x; b1 = c; }
    else if (hp < 5) { r1 = x; b1 = c; }
    else { r1 = c; b1 = x; }
    const m = lig - c / 2;
    const toHex = (v) => clamp(Math.round((v + m) * 255), 0, 255).toString(16).padStart(2, "0");
    return `#${toHex(r1)}${toHex(g1)}${toHex(b1)}`;
  }

  function hexToRgba(hex, alpha) {
    const m = /^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(hex);
    if (!m) return hex;
    return `rgba(${parseInt(m[1], 16)}, ${parseInt(m[2], 16)}, ${parseInt(m[3], 16)}, ${alpha})`;
  }

  function mixHex(a, b, t) {
    const k = clamp(t, 0, 1);
    const pa = [1, 3, 5].map((i) => parseInt(a.slice(i, i + 2), 16));
    const pb = [1, 3, 5].map((i) => parseInt(b.slice(i, i + 2), 16));
    return "#" + pa.map((v, idx) => clamp(Math.round(v + (pb[idx] - v) * k), 0, 255).toString(16).padStart(2, "0")).join("");
  }

  function derivePalette(presetKey, mode) {
    const preset = WALLPAPER_PRESETS[presetKey] || WALLPAPER_PRESETS.slate;
    const h = preset.hue;
    const s = preset.sat;
    const isDark = mode === "dark";
    let vib;
    if (preset.tone === "sober") vib = 0.0;
    else if (preset.tone === "vibrant") vib = 1.0;
    else vib = clamp((s - 0.22) / 0.48, 0, 1);

    if (isDark) {
      const ts = lerp(0.055, 0.175, vib);
      const priS = lerp(0.36, clamp(s, 0.62, 0.86), vib);
      const primary = hslToHex(h, priS, lerp(0.66, 0.69, vib));
      const outline = hslToHex(h, ts, 0.42);
      return {
        bg: hslToHex(h, ts, 0.082),
        surfaceLow: hslToHex(h, ts, 0.100),
        surface: hslToHex(h, ts, 0.122),
        surfaceVar: hslToHex(h, ts, 0.162),
        surfaceHigh: hslToHex(h, ts, 0.208),
        primary,
        onPrimary: hslToHex(h, ts, 0.08),
        primaryContainer: hexToRgba(primary, 0.22),
        secondary: hslToHex((h + 26) % 360, lerp(0.30, Math.min(0.74, priS), vib), 0.70),
        tertiary: hslToHex((h + 52) % 360, lerp(0.28, Math.min(0.70, priS), vib), 0.72),
        text: hslToHex(h, lerp(0.05, 0.13, vib), 0.91),
        textMuted: hslToHex(h, lerp(0.06, 0.15, vib), 0.63),
        border: hslToHex(h, ts, 0.270),
        outline,
        hairline: hexToRgba(outline, 0.18),
        error: mixHex("#cf6f7c", "#ff6b81", vib),
        warning: mixHex("#cfa669", "#f5b963", vib),
        success: mixHex("#68b892", "#5ce0a8", vib),
        wallpaper:
          `radial-gradient(ellipse 75% 66% at 18% 20%, ${hexToRgba(hslToHex(h, clamp(s + 0.1, 0.28, 0.72), 0.34), 0.56)}, transparent 68%), ` +
          `radial-gradient(ellipse 68% 62% at 84% 78%, ${hexToRgba(hslToHex((h + 38) % 360, clamp(s, 0.22, 0.64), 0.24), 0.62)}, transparent 66%), ` +
          `linear-gradient(145deg, ${hslToHex(h, ts + 0.04, 0.07)} 0%, ${hslToHex(h, ts + 0.06, 0.12)} 52%, ${hslToHex((h + 18) % 360, ts + 0.04, 0.08)} 100%)`
      };
    }

    // Light Mode Anti-VGA: teto estrito L <= 0.862 em todas as superfícies
    const ts = lerp(0.050, 0.165, vib);
    const priS = lerp(0.36, clamp(s, 0.60, 0.82), vib);
    const primary = hslToHex(h, priS, lerp(0.36, 0.39, vib));
    const outline = hslToHex(h, ts, 0.46);
    return {
      bg: hslToHex(h, ts, 0.818),
      surfaceLow: hslToHex(h, ts, 0.795),
      surface: hslToHex(h, ts, 0.862),
      surfaceVar: hslToHex(h, ts, 0.765),
      surfaceHigh: hslToHex(h, ts, 0.715),
      primary,
      onPrimary: hslToHex(h, ts, 0.94),
      primaryContainer: hexToRgba(primary, 0.18),
      secondary: hslToHex((h + 24) % 360, lerp(0.28, Math.min(0.68, priS), vib), 0.36),
      tertiary: hslToHex((h + 48) % 360, lerp(0.26, Math.min(0.64, priS), vib), 0.38),
      text: hslToHex(h, lerp(0.08, 0.18, vib), 0.130),
      textMuted: hslToHex(h, lerp(0.08, 0.17, vib), 0.340),
      border: hslToHex(h, ts, 0.560),
      outline,
      hairline: hexToRgba(outline, 0.35),
      error: mixHex("#a13548", "#bd203d", vib),
      warning: mixHex("#8f5d1a", "#9c5705", vib),
      success: mixHex("#2c7351", "#167a47", vib),
      wallpaper:
        `radial-gradient(ellipse 75% 66% at 20% 20%, ${hexToRgba(hslToHex(h, clamp(s, 0.22, 0.56), 0.62), 0.42)}, transparent 66%), ` +
        `radial-gradient(ellipse 68% 62% at 84% 80%, ${hexToRgba(hslToHex((h + 32) % 360, clamp(s * 0.9, 0.18, 0.48), 0.68), 0.46)}, transparent 66%), ` +
        `linear-gradient(145deg, ${hslToHex(h, ts + 0.04, 0.76)} 0%, ${hslToHex(h, ts + 0.05, 0.80)} 52%, ${hslToHex((h + 16) % 360, ts + 0.04, 0.74)} 100%)`
    };
  }

  function applyTheme() {
    const root = document.documentElement;
    const p = derivePalette(state.preset, state.mode);
    root.setAttribute("data-mode", state.mode);
    root.setAttribute("data-preset", state.preset);
    root.setAttribute("data-view-mode", state.viewMode);

    const vars = {
      "--z-bg": p.bg,
      "--z-surface-low": p.surfaceLow,
      "--z-surface": p.surface,
      "--z-surface-var": p.surfaceVar,
      "--z-surface-high": p.surfaceHigh,
      "--z-primary": p.primary,
      "--z-on-primary": p.onPrimary,
      "--z-primary-container": p.primaryContainer,
      "--z-secondary": p.secondary,
      "--z-tertiary": p.tertiary,
      "--z-text": p.text,
      "--z-text-muted": p.textMuted,
      "--z-border": p.border,
      "--z-outline": p.outline,
      "--z-hairline": p.hairline,
      "--z-error": p.error,
      "--z-warning": p.warning,
      "--z-success": p.success,
      "--z-wallpaper": p.wallpaper
    };
    Object.keys(vars).forEach((k) => root.style.setProperty(k, vars[k]));

    document.querySelectorAll("[data-set-mode]").forEach((btn) => {
      const active = btn.getAttribute("data-set-mode") === state.mode;
      btn.classList.toggle("is-active", active);
      btn.setAttribute("aria-pressed", String(active));
    });
    document.querySelectorAll("[data-set-preset]").forEach((btn) => {
      const active = btn.getAttribute("data-set-preset") === state.preset;
      btn.classList.toggle("is-active", active);
      btn.setAttribute("aria-pressed", String(active));
    });
    document.querySelectorAll("[data-set-view]").forEach((btn) => {
      const active = btn.getAttribute("data-set-view") === state.viewMode;
      btn.classList.toggle("is-active", active);
      btn.setAttribute("aria-pressed", String(active));
    });

    // Sincroniza imagens de referência e thumbnails com o modo Dark/Light atual
    updateSnapshotImageModes();
  }

  /* ---------- Utilities ---------- */
  function escapeHtml(str) {
    return String(str == null ? "" : str)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function normalizeText(str) {
    return String(str || "")
      .toLowerCase()
      .normalize("NFD")
      .replace(/[\u0300-\u036f]/g, "");
  }

  let toastTimer = null;
  function showToast(msg, isError) {
    const el = document.getElementById("zdl-toast");
    if (!el) return;
    el.textContent = msg;
    el.classList.toggle("is-error", Boolean(isError));
    el.classList.add("is-visible");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove("is-visible"), 3000);
  }

  function snapshotUrl(name, modeOverride) {
    const m = modeOverride || state.mode;
    return `/snapshots/${m}/${encodeURIComponent(name)}`;
  }

  function craftSnapshotUrl(name, modeOverride) {
    const m = modeOverride || state.mode;
    return `/snapshots/craft-${m}/${encodeURIComponent(name)}`;
  }

  function resolveLightboxSrc(item) {
    if (!item) return "";
    if (item.urlByMode) {
      return item.urlByMode[state.mode] || item.urlByMode.dark || item.urlByMode.light || "";
    }
    if (item.url) return item.url;
    return snapshotUrl(item.name);
  }

  function buildPayload() {
    return {
      round: 1,
      viewport: "1366x768",
      theme: { mode: state.mode, preset: state.preset },
      selections: { ...state.selections },
      pillarNotes: { ...state.pillarNotes },
      snapshotNotes: Object.fromEntries(
        Object.entries(state.snapshotNotes).filter(([, v]) => String(v || "").trim().length > 0)
      ),
      updatedAt: state.updatedAt || new Date().toISOString()
    };
  }

  function persistLocal() {
    state.updatedAt = new Date().toISOString();
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(buildPayload()));
    } catch (_) {
      /* ignore quota errors */
    }
    updateProgressUI();
  }

  function applyLoadedPayload(data) {
    if (!data || typeof data !== "object") return;
    if (data.theme && typeof data.theme === "object") {
      if (data.theme.mode === "dark" || data.theme.mode === "light") state.mode = data.theme.mode;
      if (WALLPAPER_PRESETS[data.theme.preset]) state.preset = data.theme.preset;
    }
    if (data.selections && typeof data.selections === "object") {
      PILLARS.forEach((p) => {
        if (typeof data.selections[p.key] === "string" || data.selections[p.key] === null) {
          state.selections[p.key] = data.selections[p.key];
        }
      });
    }
    if (data.pillarNotes && typeof data.pillarNotes === "object") {
      PILLARS.forEach((p) => {
        if (typeof data.pillarNotes[p.key] === "string") {
          state.pillarNotes[p.key] = data.pillarNotes[p.key];
        }
      });
    }
    if (data.snapshotNotes && typeof data.snapshotNotes === "object") {
      Object.entries(data.snapshotNotes).forEach(([k, v]) => {
        if (typeof v === "string") state.snapshotNotes[k] = v;
      });
    }
    if (typeof data.updatedAt === "string") state.updatedAt = data.updatedAt;
    if (typeof data.saved_at === "string") state.savedAt = data.saved_at;
  }

  function loadFromLocal() {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      if (raw) applyLoadedPayload(JSON.parse(raw));
    } catch (_) {
      /* ignore parse errors */
    }
  }

  async function loadFromServer() {
    try {
      const res = await fetch("/api/selections", { cache: "no-store" });
      if (!res.ok) return;
      const serverData = await res.json();
      if (!serverData || typeof serverData !== "object" || Object.keys(serverData).length === 0) return;

      const localTs = state.updatedAt ? Date.parse(state.updatedAt) : 0;
      const serverTs = serverData.updatedAt ? Date.parse(serverData.updatedAt) : (serverData.saved_at ? Date.parse(serverData.saved_at) : 0);
      if (!localTs || serverTs >= localTs) {
        applyLoadedPayload(serverData);
        try {
          localStorage.setItem(STORAGE_KEY, JSON.stringify(buildPayload()));
        } catch (_) {}
      }
    } catch (_) {
      /* rodando offline ou file:// */
    }
  }

  async function saveToServer() {
    const payload = buildPayload();
    try {
      const res = await fetch("/api/selections", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload)
      });
      const json = await res.json().catch(() => ({}));
      if (!res.ok) {
        showToast(json.error || `Erro HTTP ${res.status} ao salvar na VPS`, true);
        return;
      }
      state.savedAt = json.saved_at || new Date().toISOString();
      showToast("Decisões salvas na VPS (target/design-lab-selections.json).");
      if (state.tab === "summary") renderSummaryPanel();
    } catch (_) {
      showToast("Servidor indisponível — salve via Exportar JSON.", true);
    }
  }

  function exportJsonDownload() {
    const text = JSON.stringify(buildPayload(), null, 2) + "\n";
    const blob = new Blob([text], { type: "application/json;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = "zenith-design-lab-round1.json";
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 500);
    showToast("JSON exportado: zenith-design-lab-round1.json");
  }

  async function copyJsonToClipboard() {
    const text = JSON.stringify(buildPayload(), null, 2);
    try {
      await navigator.clipboard.writeText(text);
      showToast("JSON copiado para a área de transferência.");
    } catch (_) {
      const ta = document.createElement("textarea");
      ta.value = text;
      ta.style.position = "fixed";
      ta.style.opacity = "0";
      document.body.appendChild(ta);
      ta.select();
      try { document.execCommand("copy"); showToast("JSON copiado."); }
      catch (__) { showToast("Não foi possível copiar automaticamente.", true); }
      ta.remove();
    }
  }

  function updateProgressUI() {
    let count = 0;
    PILLARS.forEach((p) => {
      const voted = Boolean(state.selections[p.key]);
      if (voted) count += 1;
      const dot = document.querySelector(`[data-dot="${p.key}"]`);
      if (dot) dot.classList.toggle("is-voted", voted);
    });
    const badge = document.getElementById("zdl-progress");
    if (badge) badge.textContent = `${count}/4 pilares`;
  }

  function updateSnapshotImageModes() {
    document.querySelectorAll("img[data-snap-name]").forEach((img) => {
      const name = img.getAttribute("data-snap-name");
      if (!name) return;
      const desired = snapshotUrl(name);
      if (img.getAttribute("src") !== desired) {
        img.setAttribute("src", desired);
      }
    });
    document.querySelectorAll("img[data-craft-snap-name]").forEach((img) => {
      const name = img.getAttribute("data-craft-snap-name");
      if (!name) return;
      const desired = craftSnapshotUrl(name);
      if (img.getAttribute("src") !== desired) {
        img.setAttribute("src", desired);
      }
    });
    document.querySelectorAll("[data-compare-mode-label]").forEach((el) => {
      el.textContent = state.mode === "light" ? "LIGHT" : "DARK";
    });
    const lb = document.getElementById("zdl-lightbox");
    if (lb && !lb.hidden && state.lightboxIndex >= 0) {
      const item = state.lightboxList[state.lightboxIndex];
      if (item) {
        const src = resolveLightboxSrc(item);
        if (src) document.getElementById("zdl-lb-img").setAttribute("src", src);
        const modeTag = item.fixedModeLabel || state.mode.toUpperCase();
        document.getElementById("zdl-lb-meta").textContent = `${modeTag} · ${item.category_label} (${state.lightboxIndex + 1}/${state.lightboxList.length})`;
      }
    }
  }

  /* ---------- Tab Navigation ---------- */
  function setActiveTab(tabKey) {
    state.tab = tabKey;
    document.querySelectorAll(".zdl-tab").forEach((t) => {
      t.setAttribute("aria-selected", String(t.getAttribute("data-tab") === tabKey));
    });
    document.querySelectorAll(".zdl-panel").forEach((panel) => {
      panel.hidden = panel.id !== `panel-${tabKey}`;
    });
    if (tabKey === "compare") renderComparePanel();
    else if (tabKey === "current") renderCurrentPanel();
    else if (tabKey === "quickshell") renderQuickshellPanel();
    else if (tabKey === "summary") renderSummaryPanel();
    else renderPillarPanel(tabKey);
  }

  /* ---------- Panel: Estado Atual (v0.5.0) ---------- */
  async function fetchSnapshots() {
    try {
      const res = await fetch("/api/snapshots", { cache: "no-store" });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      state.snapshotsData = await res.json();
      state.snapshotsError = null;
    } catch (err) {
      state.snapshotsData = null;
      state.snapshotsError = err && err.message ? err.message : "falha ao consultar /api/snapshots";
    }
    if (state.tab === "compare") renderComparePanel();
    else if (state.tab === "current") renderCurrentPanel();
    else if (state.tab === "quickshell") renderQuickshellPanel();
  }

  /* ---------- Panel: Comparador 3 Vias (Nova Versão feat/quickshell-craft) ---------- */
  const CRAFT_METRICS = [
    { label: "luau-lsp 0 erros", tone: "ok" },
    { label: "139/139 test-fast", tone: "ok" },
    { label: "cargo test --workspace ok", tone: "ok" },
    { label: "Anti-VGA L <= 0.862", tone: "info" },
    { label: "VmRSS 31.4 MB / PSS 20.7 MB", tone: "info" },
    { label: "CPU ociosa 0.4%", tone: "info" }
  ];

  function renderComparePanel() {
    const panel = document.getElementById("panel-compare");
    if (!panel) return;
    const data = state.snapshotsData;
    const modeLabel = state.mode === "light" ? "LIGHT" : "DARK";
    const metricsHtml = CRAFT_METRICS.map(
      (m) => `<span class="zdl-metric-pill is-${escapeHtml(m.tone)}">${escapeHtml(m.label)}</span>`
    ).join("");

    const modeSwitchHtml = `
      <div class="zdl-control-group" role="group" aria-label="Tema do Comparador 3 Vias">
        <button type="button" class="zdl-chip-btn ${state.mode === "dark" ? "is-active" : ""}" data-set-mode="dark" aria-pressed="${String(state.mode === "dark")}">Dark</button>
        <button type="button" class="zdl-chip-btn ${state.mode === "light" ? "is-active" : ""}" data-set-mode="light" aria-pressed="${String(state.mode === "light")}">Light Anti-VGA</button>
      </div>`;

    let bodyHtml = "";
    if (state.snapshotsError) {
      bodyHtml = `<div class="zdl-empty-data"><strong>API de snapshots indisponível</strong><br/>` +
        `Erro: ${escapeHtml(state.snapshotsError)}. Inicie via <code>python3 scripts/serve-design-lab.py --host 127.0.0.1</code>.</div>`;
    } else if (!data) {
      bodyHtml = `<div class="zdl-empty-data">Carregando comparador 3 vias (Quickshell × v0.5.0 × feat/quickshell-craft)…</div>`;
    } else {
      const rows = Array.isArray(data.compare_rows) ? data.compare_rows : [];
      const craftItems = Array.isArray(data.craft_items) ? data.craft_items : [];
      const craftCounts = data.craft_counts || { dark: 0, light: 0, total: 0 };
      const lbList = [];

      const pushLb = (entry) => {
        const idx = lbList.length;
        lbList.push(entry);
        return idx;
      };

      const renderCol = (opts) => {
        const note = state.snapshotNotes[opts.noteKey] || "";
        const hasNote = note.trim().length > 0;
        const headBadge = opts.modeBadge
          ? `<span class="zdl-snap-cat" data-compare-mode-label>${escapeHtml(opts.modeBadge)}</span>`
          : `<span class="zdl-snap-cat">REF</span>`;
        let mediaHtml;
        if (opts.currentUrl) {
          const lbIdx = pushLb(opts.lbEntry);
          const dynamicAttr = opts.dynamicAttr || "";
          mediaHtml = `
            <button type="button" class="zdl-compare-thumb-btn" data-open-lightbox="${lbIdx}" aria-label="Ampliar ${escapeHtml(opts.lbEntry.label)}">
              <img ${dynamicAttr} src="${escapeHtml(opts.currentUrl)}" alt="${escapeHtml(opts.lbEntry.label)}" loading="lazy" />
            </button>`;
        } else {
          mediaHtml = `<div class="zdl-compare-empty">Snapshot ausente: <code>${escapeHtml(opts.fileName)}</code></div>`;
        }
        return `
          <div class="zdl-compare-col ${opts.isCraft ? "is-craft" : ""}">
            <div class="zdl-compare-col-head">
              <span class="zdl-compare-col-title">${escapeHtml(opts.colTitle)}</span>
              ${headBadge}
            </div>
            ${mediaHtml}
            <div class="zdl-compare-col-foot">
              <code class="zdl-compare-file" title="${escapeHtml(opts.fileName)}">${escapeHtml(opts.fileName)}</code>
              ${hasNote ? `<span class="zdl-snap-note-indicator">Com anotação</span>` : `<span class="zdl-compare-zoom-hint">Clique p/ ampliar</span>`}
            </div>
          </div>`;
      };

      const rowsHtml = rows.length === 0
        ? `<div class="zdl-empty-data">Nenhuma linha de comparação retornada por <code>/api/snapshots</code>.</div>`
        : `<div class="zdl-compare-list">${rows.map((row, rIdx) => {
            const num = String(rIdx + 1).padStart(2, "0");
            const v050Url = state.mode === "light" ? row.v050_light_url : row.v050_dark_url;
            const craftUrl = state.mode === "light" ? row.craft_light_url : row.craft_dark_url;
            const qsKey = `quickshell:${row.qs_file}`;
            const v050Key = row.zenith_file;
            const craftKey = `craft:${row.zenith_file}`;
            const noteCount = [qsKey, v050Key, craftKey].filter((k) => String(state.snapshotNotes[k] || "").trim()).length;

            const colQs = renderCol({
              colTitle: "Quickshell (Sua Ref.)",
              fileName: row.qs_file,
              currentUrl: row.qs_url,
              noteKey: qsKey,
              isCraft: false,
              modeBadge: null,
              dynamicAttr: "",
              lbEntry: {
                name: qsKey,
                label: `${row.title} — Quickshell (Ref.)`,
                category_label: "Quickshell Ref. · 1366×768",
                fixedModeLabel: "QUICKSHELL",
                url: row.qs_url
              }
            });

            const colV050 = renderCol({
              colTitle: "Zenith v0.5.0",
              fileName: row.zenith_file,
              currentUrl: v050Url,
              noteKey: v050Key,
              isCraft: false,
              modeBadge: modeLabel,
              dynamicAttr: `data-snap-name="${escapeHtml(row.zenith_file)}"`,
              lbEntry: {
                name: v050Key,
                label: `${row.title} — Zenith v0.5.0`,
                category_label: "Zenith v0.5.0 (Atual)",
                urlByMode: { dark: row.v050_dark_url, light: row.v050_light_url }
              }
            });

            const colCraft = renderCol({
              colTitle: "Zenith Nova Versão (feat/quickshell-craft)",
              fileName: row.zenith_file,
              currentUrl: craftUrl,
              noteKey: craftKey,
              isCraft: true,
              modeBadge: modeLabel,
              dynamicAttr: `data-craft-snap-name="${escapeHtml(row.zenith_file)}"`,
              lbEntry: {
                name: craftKey,
                label: `${row.title} — Nova Versão (feat/quickshell-craft)`,
                category_label: "feat/quickshell-craft",
                urlByMode: { dark: row.craft_dark_url, light: row.craft_light_url }
              }
            });

            return `
              <article class="zdl-compare-row" data-compare-id="${escapeHtml(row.id)}">
                <div class="zdl-compare-row-head">
                  <div class="zdl-compare-row-meta">
                    <div class="zdl-card-title-row">
                      <span class="zdl-ref-badge">${num}</span>
                      <h3 class="zdl-card-title">${escapeHtml(row.title)}</h3>
                      ${noteCount > 0 ? `<span class="zdl-snap-note-indicator">${noteCount} anot.</span>` : ""}
                    </div>
                    <p class="zdl-compare-summary">${escapeHtml(row.summary || "")}</p>
                  </div>
                </div>
                <div class="zdl-compare-grid">
                  ${colQs}
                  ${colV050}
                  ${colCraft}
                </div>
              </article>`;
          }).join("")}</div>`;

      const q = normalizeText(state.craftSearch);
      const filteredCraft = craftItems.filter((item) => {
        if (!q) return true;
        return normalizeText(`${item.name} ${item.label} ${item.category_label}`).includes(q);
      });

      const craftCardsHtml = craftItems.length === 0
        ? `<div class="zdl-empty-data">Nenhum snapshot encontrado em <code>target/snapshots-quickshell-craft-{dark,light}/</code>.</div>`
        : filteredCraft.length === 0
          ? `<div class="zdl-empty-data">Nenhum snapshot da Nova Versão corresponde à busca atual.</div>`
          : `<div class="zdl-snap-grid">${filteredCraft.map((item) => {
              const noteKey = `craft:${item.name}`;
              const note = state.snapshotNotes[noteKey] || "";
              const currentUrl = state.mode === "light" ? (item.light_url || item.dark_url) : (item.dark_url || item.light_url);
              const lbIdx = pushLb({
                name: noteKey,
                label: `${item.label} — feat/quickshell-craft`,
                category_label: `Nova Versão · ${item.category_label}`,
                urlByMode: { dark: item.dark_url, light: item.light_url }
              });
              return `
                <article class="zdl-snap-card">
                  <button type="button" class="zdl-snap-thumb-btn" data-open-lightbox="${lbIdx}" aria-label="Ampliar ${escapeHtml(item.label)}">
                    <img data-craft-snap-name="${escapeHtml(item.name)}" src="${escapeHtml(currentUrl || craftSnapshotUrl(item.name))}" alt="${escapeHtml(item.label)}" loading="lazy" />
                  </button>
                  <div class="zdl-snap-body">
                    <div class="zdl-snap-title-row">
                      <span class="zdl-snap-name" title="${escapeHtml(item.name)}">${escapeHtml(item.label)}</span>
                      <span class="zdl-snap-cat">${escapeHtml(item.is_pillar ? "Pilar" : item.category_label)}</span>
                    </div>
                    ${note.trim() ? `<span class="zdl-snap-note-indicator">Com anotação</span>` : ""}
                    <input type="text" class="zdl-snap-input" data-snap-note-input="${escapeHtml(noteKey)}" value="${escapeHtml(note)}" placeholder="Nota sobre a Nova Versão…" />
                  </div>
                </article>`;
            }).join("")}</div>`;

      state.lightboxList = lbList;

      const galleryHtml = `
        <details class="zdl-ref-banner zdl-craft-gallery" id="zdl-craft-gallery" ${state.craftGalleryOpen ? "open" : ""}>
          <summary>
            <span>Galeria completa da Nova Versão (<code>feat/quickshell-craft</code> · ${craftItems.length} superfícies / ${craftCounts.total} PNGs)</span>
            <span class="zdl-badge"><span data-compare-mode-label>${modeLabel}</span> · dark ${craftCounts.dark} / light ${craftCounts.light}</span>
          </summary>
          <div class="zdl-craft-gallery-body">
            <div class="zdl-snap-toolbar">
              <span class="zdl-muted" style="font-size:12px;">Mostrando ${filteredCraft.length} de ${craftItems.length} snapshots</span>
              <input type="search" class="zdl-search-input" id="zdl-craft-search" value="${escapeHtml(state.craftSearch)}" placeholder="Buscar snapshot (ex.: Weather, bar_01, Settings)…" />
            </div>
            ${craftCardsHtml}
          </div>
        </details>`;

      bodyHtml = `${rowsHtml}${galleryHtml}`;
    }

    panel.innerHTML = `
      <div class="zdl-panel-head">
        <div>
          <h2>Comparador 3 Vias — Nova Versão (feat/quickshell-craft)</h2>
          <p class="zdl-panel-sub">Lado a lado: Quickshell (sua ref.) × Zenith v0.5.0 (atual) × Nova Versão. Clique em qualquer captura para abrir o zoom e registrar notas persistidas.</p>
        </div>
        ${modeSwitchHtml}
      </div>
      <div class="zdl-metrics-banner" role="region" aria-label="Métricas verificadas da branch feat/quickshell-craft">
        ${metricsHtml}
      </div>
      ${bodyHtml}`;
  }

  function getFilteredSnapshots() {
    const data = state.snapshotsData;
    if (!data || !Array.isArray(data.items)) return [];
    const q = normalizeText(state.snapSearch);
    return data.items.filter((item) => {
      if (state.snapCategory === "pillars" && !item.is_pillar) return false;
      if (state.snapCategory !== "all" && state.snapCategory !== "pillars" && item.category !== state.snapCategory) return false;
      if (q) {
        const hay = normalizeText(`${item.name} ${item.label} ${item.category_label}`);
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }

  function renderCurrentPanel() {
    const panel = document.getElementById("panel-current");
    if (!panel) return;
    const data = state.snapshotsData;
    const darkCount = data ? data.dark_count : 0;
    const lightCount = data ? data.light_count : 0;

    let bodyHtml = "";
    if (state.snapshotsError) {
      bodyHtml = `<div class="zdl-empty-data"><strong>API de snapshots indisponível</strong><br/>` +
        `Erro: ${escapeHtml(state.snapshotsError)}. Inicie via <code>python3 scripts/serve-design-lab.py --host 127.0.0.1</code>.</div>`;
    } else if (!data) {
      bodyHtml = `<div class="zdl-empty-data">Carregando snapshots reais da v0.5.0…</div>`;
    } else if (data.total_unique === 0) {
      bodyHtml = `<div class="zdl-empty-data"><strong>Nenhum PNG encontrado neste ambiente</strong><br/>` +
        `O servidor procurou em <code>target/snapshots-v0.5.0-dark/</code> e <code>target/snapshots-v0.5.0-light/</code>.<br/>` +
        `Você já pode comparar e votar normalmente nas abas dos 4 Pilares!</div>`;
    } else {
      const catCounts = {
        all: data.total_unique,
        pillars: (data.categories && data.categories.pillars ? data.categories.pillars.length : 0),
        bars: (data.categories && data.categories.bars ? data.categories.bars.length : 0),
        daily: (data.categories && data.categories.daily ? data.categories.daily.length : 0),
        secondary: (data.categories && data.categories.secondary ? data.categories.secondary.length : 0),
        settings: (data.categories && data.categories.settings ? data.categories.settings.length : 0)
      };
      const filtered = getFilteredSnapshots();
      state.lightboxList = filtered;

      const filterBtns = CATEGORY_ORDER.map((c) => {
        const active = state.snapCategory === c.key ? "is-active" : "";
        return `<button type="button" class="zdl-chip-btn ${active}" data-snap-filter="${c.key}">${escapeHtml(c.label)} <span class="zdl-mono" style="opacity:0.7;">${catCounts[c.key]}</span></button>`;
      }).join("");

      const cardsHtml = filtered.length === 0
        ? `<div class="zdl-empty-data">Nenhum snapshot corresponde ao filtro atual.</div>`
        : `<div class="zdl-snap-grid">${filtered.map((item, idx) => {
            const note = state.snapshotNotes[item.name] || "";
            return `
              <article class="zdl-snap-card">
                <button type="button" class="zdl-snap-thumb-btn" data-open-lightbox="${idx}" aria-label="Ampliar ${escapeHtml(item.label)}">
                  <img data-snap-name="${escapeHtml(item.name)}" src="${snapshotUrl(item.name)}" alt="${escapeHtml(item.label)}" loading="lazy" />
                </button>
                <div class="zdl-snap-body">
                  <div class="zdl-snap-title-row">
                    <span class="zdl-snap-name" title="${escapeHtml(item.name)}">${escapeHtml(item.label)}</span>
                    <span class="zdl-snap-cat">${escapeHtml(item.is_pillar ? "Pilar" : item.category_label)}</span>
                  </div>
                  ${note.trim() ? `<span class="zdl-snap-note-indicator">Com anotação</span>` : ""}
                  <input type="text" class="zdl-snap-input" data-snap-note-input="${escapeHtml(item.name)}" value="${escapeHtml(note)}" placeholder="O que melhorar aqui?" />
                </div>
              </article>`;
          }).join("")}</div>`;

      bodyHtml = `
        <div class="zdl-snap-toolbar">
          <div class="zdl-filter-row" role="group" aria-label="Filtrar snapshots">${filterBtns}</div>
          <input type="search" class="zdl-search-input" id="zdl-snap-search" value="${escapeHtml(state.snapSearch)}" placeholder="Filtrar tela (ex.: ControlCenter, bar_01)…" />
        </div>
        ${cardsHtml}`;
    }

    panel.innerHTML = `
      <div class="zdl-panel-head">
        <div>
          <h2>Estado Atual — Zenith-Shell v0.5.0</h2>
          <p class="zdl-panel-sub">Snapshots reais em <code>dark</code> (${darkCount}) e <code>light</code> (${lightCount}). Alterne o tema no topo para comparar instantaneamente.</p>
        </div>
      </div>
      ${bodyHtml}`;
  }

  /* ---------- Panel: Quickshell (Sua Referência) ---------- */
  function renderQuickshellPanel() {
    const panel = document.getElementById("panel-quickshell");
    if (!panel) return;
    const data = state.snapshotsData;
    const items = data && Array.isArray(data.quickshell_items) ? data.quickshell_items : [];
    const q = normalizeText(state.qsSearch || "");
    const filtered = items.filter((it) => !q || normalizeText(`${it.label} ${it.name}`).includes(q));
    state.lightboxList = filtered.map((it) => ({
      name: `quickshell:${it.name}`,
      rawName: it.name,
      label: `Quickshell — ${it.label}`,
      category_label: "Quickshell (Sua Ref.)",
      url: it.url,
    }));

    const cardsHtml = filtered.length === 0
      ? `<div class="zdl-empty-data">Nenhum snapshot Quickshell encontrado em <code>target/snapshots-quickshell/</code>.</div>`
      : `<div class="zdl-snap-grid" style="grid-template-columns: repeat(auto-fill, minmax(420px, 1fr));">${filtered.map((it, idx) => {
          const noteKey = `quickshell:${it.name}`;
          const note = state.snapshotNotes[noteKey] || "";
          const zMatch = it.zenith_match
            ? `<div style="margin-top:8px;padding-top:8px;border-top:1px solid var(--z-hairline);">
                 <div style="font-size:11px;color:var(--z-text-muted);margin-bottom:4px;">Equivalente Zenith v0.5.0 (${state.mode}): <code>${escapeHtml(it.zenith_match)}</code></div>
                 <img data-snap-name="${escapeHtml(it.zenith_match)}" src="${snapshotUrl(it.zenith_match)}" alt="Zenith ${escapeHtml(it.label)}" loading="lazy" style="max-height:140px;width:100%;object-fit:contain;border-radius:8px;background:var(--z-surface-low);padding:4px;" />
               </div>`
            : "";
          return `
            <article class="zdl-snap-card">
              <button type="button" class="zdl-snap-thumb-btn" data-open-lightbox="${idx}" aria-label="Ampliar Quickshell ${escapeHtml(it.label)}" style="height:240px;">
                <img src="${escapeHtml(it.url)}" alt="Quickshell ${escapeHtml(it.label)}" loading="lazy" style="object-fit:contain;width:100%;height:100%;" />
              </button>
              <div class="zdl-snap-body">
                <div class="zdl-snap-title-row">
                  <span class="zdl-snap-name">${escapeHtml(it.label)}</span>
                  <span class="zdl-snap-cat">Quickshell · 1366×768</span>
                </div>
                ${note.trim() ? `<span class="zdl-snap-note-indicator">Com anotação</span>` : ""}
                <input type="text" class="zdl-snap-input" data-snap-note-input="${escapeHtml(noteKey)}" value="${escapeHtml(note)}" placeholder="O que você gostava aqui e quer trazer pra Zenith?" />
                ${zMatch}
              </div>
            </article>`;
        }).join("")}</div>`;

    panel.innerHTML = `
      <div class="zdl-panel-head">
        <div>
          <h2>Sua Customização Quickshell (${items.length} capturas reais em 1366×768)</h2>
          <p class="zdl-panel-sub">Capturadas diretamente do branch <code>archive/hyprland-quickshell</code> (<code>954a33b</code>) em <code>1366×768</code> com sua paleta Matugen real, com o equivalente da Zenith v0.5.0 logo abaixo para comparação direta.</p>
        </div>
      </div>
      <div class="zdl-snap-toolbar">
        <input type="search" class="zdl-search-input" id="zdl-qs-search" value="${escapeHtml(state.qsSearch || "")}" placeholder="Filtrar tela Quickshell (ex.: weather, calendar, bar, media, audio)…" />
      </div>
      ${cardsHtml}`;
  }

  /* ---------- Lightbox ---------- */
  function openLightbox(idx) {
    const list = state.lightboxList;
    if (!list || idx < 0 || idx >= list.length) return;
    state.lightboxIndex = idx;
    const item = list[idx];
    const lb = document.getElementById("zdl-lightbox");
    const modeTag = item.fixedModeLabel || state.mode.toUpperCase();
    document.getElementById("zdl-lb-title").textContent = item.label;
    document.getElementById("zdl-lb-meta").textContent = `${modeTag} · ${item.category_label} (${idx + 1}/${list.length})`;
    document.getElementById("zdl-lb-img").setAttribute("src", resolveLightboxSrc(item));
    document.getElementById("zdl-lb-note").value = state.snapshotNotes[item.name] || "";
    lb.hidden = false;
  }

  function closeLightbox() {
    const lb = document.getElementById("zdl-lightbox");
    lb.hidden = true;
    state.lightboxIndex = -1;
    if (state.tab === "compare") {
      const galleryEl = document.getElementById("zdl-craft-gallery");
      if (galleryEl) state.craftGalleryOpen = galleryEl.open;
      renderComparePanel();
    } else if (state.tab === "current") renderCurrentPanel();
    else if (state.tab === "quickshell") renderQuickshellPanel();
  }

  function stepLightbox(delta) {
    const len = state.lightboxList.length;
    if (!len || state.lightboxIndex < 0) return;
    openLightbox((state.lightboxIndex + delta + len) % len);
  }

  /* ---------- Panels: 4 Pilares ---------- */
  function getPillarItems(pillarKey) {
    const data = window.ZENITH_LAB_DATA || {};
    return Array.isArray(data[pillarKey]) ? data[pillarKey] : [];
  }

  function renderPillarPanel(pillarKey) {
    const panel = document.getElementById(`panel-${pillarKey}`);
    const meta = PILLARS.find((p) => p.key === pillarKey);
    if (!panel || !meta) return;

    const items = getPillarItems(pillarKey);
    const hasRefSnapshot = state.snapshotsData &&
      Array.isArray(state.snapshotsData.items) &&
      state.snapshotsData.items.some((i) => i.name === meta.refSnapshot);

    const refOpen = meta.isBar ? "open" : "";
    const refBanner = `
      <details class="zdl-ref-banner" ${refOpen}>
        <summary>
          <span>${escapeHtml(meta.refLabel)}</span>
          <span class="zdl-badge">${escapeHtml(state.mode.toUpperCase())}</span>
        </summary>
        <div class="zdl-ref-banner-body">
          ${hasRefSnapshot
            ? `<img data-snap-name="${escapeHtml(meta.refSnapshot)}" src="${snapshotUrl(meta.refSnapshot)}" alt="${escapeHtml(meta.refLabel)}" />`
            : `<div class="zdl-ref-missing">Snapshot <code>${escapeHtml(meta.refSnapshot)}</code> indisponível neste diretório.</div>`}
        </div>
      </details>`;

    const noteBar = `
      <div class="zdl-note-bar">
        <label for="zdl-note-${pillarKey}">Anotações gerais deste pilar</label>
        <textarea id="zdl-note-${pillarKey}" class="zdl-textarea" data-pillar-note="${pillarKey}" placeholder="Ex.: gostei da barra GNOME, mas queria o timer da Dynamic Island…">${escapeHtml(state.pillarNotes[pillarKey] || "")}</textarea>
      </div>`;

    let cardsHtml;
    if (items.length === 0) {
      cardsHtml = `<div class="zdl-empty-data"><strong>Dados deste pilar ainda não carregados</strong><br/>` +
        `Esperando <code>window.ZENITH_LAB_DATA.${escapeHtml(pillarKey)}</code> (arquivo <code>data/pillars-launcher-settings.js</code>).</div>`;
    } else {
      const selectedId = state.selections[pillarKey];
      cardsHtml = `<div class="zdl-cards ${meta.isBar ? "zdl-cards--bars" : ""}">` +
        items.map((item) => {
          const isSel = selectedId === item.id;
          const pros = (item.pros || []).map((t) => `<span class="zdl-tag zdl-tag--pro">+ ${escapeHtml(t)}</span>`).join("");
          const trades = (item.tradeoffs || []).map((t) => `<span class="zdl-tag zdl-tag--trade">− ${escapeHtml(t)}</span>`).join("");
          return `
            <article class="zdl-card ${isSel ? "is-selected" : ""}" data-card-id="${escapeHtml(item.id)}">
              <div class="zdl-card-head">
                <div class="zdl-card-meta">
                  <div class="zdl-card-title-row">
                    <span class="zdl-ref-badge">${escapeHtml(item.refBadge || item.refKey || "")}</span>
                    <h3 class="zdl-card-title">${escapeHtml(item.title)}</h3>
                  </div>
                  <p class="zdl-card-tagline">${escapeHtml(item.tagline || "")}</p>
                </div>
                <button type="button" class="zdl-select-btn" data-select-pillar="${pillarKey}" data-select-id="${escapeHtml(item.id)}">
                  ${isSel ? "Selecionada" : "Escolher esta referência"}
                </button>
              </div>
              <div class="zdl-preview-root ${meta.isBar ? "zdl-preview-root--bar" : "zdl-preview-root--overlay"}">
                ${item.html || ""}
                <span class="zdl-stage-caption">${state.viewMode === "context" ? "1366×768 · " : ""}${escapeHtml(state.preset)} (${escapeHtml(state.mode)})</span>
              </div>
              <div class="zdl-card-foot">
                <div class="zdl-pros">${pros}</div>
                <div class="zdl-tradeoffs">${trades}</div>
              </div>
            </article>`;
        }).join("") +
        `</div>`;
    }

    panel.innerHTML = `
      <div class="zdl-panel-head">
        <div>
          <h2>${escapeHtml(meta.title)}</h2>
          <p class="zdl-panel-sub">${escapeHtml(meta.subtitle)}</p>
        </div>
      </div>
      ${refBanner}
      ${noteBar}
      ${cardsHtml}`;
  }

  /* ---------- Panel: Mix & Match / Decisões ---------- */
  function findItem(pillarKey, id) {
    if (!id) return null;
    return getPillarItems(pillarKey).find((it) => it.id === id) || null;
  }

  function renderSummaryPanel() {
    const panel = document.getElementById("panel-summary");
    if (!panel) return;

    const chosenBar = findItem("bar", state.selections.bar);
    const chosenOverlay = findItem(state.mixOverlay, state.selections[state.mixOverlay]);

    const overlayTabs = [
      { key: "control_center", label: "Central de Controle" },
      { key: "launcher", label: "Launcher" },
      { key: "settings", label: "Configurações" },
      { key: "none", label: "Apenas Barra" }
    ].map((o) => `<button type="button" class="zdl-chip-btn ${state.mixOverlay === o.key ? "is-active" : ""}" data-mix-overlay="${o.key}">${o.label}</button>`).join("");

    const summaryCards = PILLARS.map((p) => {
      const picked = findItem(p.key, state.selections[p.key]);
      const note = state.pillarNotes[p.key] || "";
      return `
        <article class="zdl-summary-card">
          <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;">
            <h3>${escapeHtml(p.title)}</h3>
            <button type="button" class="zdl-chip-btn" data-jump-tab="${p.key}">Editar</button>
          </div>
          ${picked
            ? `<div><span class="zdl-ref-badge">${escapeHtml(picked.refBadge)}</span> <strong>${escapeHtml(picked.title)}</strong></div>`
            : `<div class="zdl-muted">Nenhuma referência selecionada ainda.</div>`}
          ${note.trim() ? `<div style="font-size:11px;color:var(--z-text-muted);border-top:1px solid var(--z-hairline);padding-top:6px;">${escapeHtml(note)}</div>` : ""}
        </article>`;
    }).join("");

    const snapNotesEntries = Object.entries(state.snapshotNotes).filter(([, v]) => String(v || "").trim().length > 0);
    const snapNotesHtml = snapNotesEntries.length === 0
      ? `<p class="zdl-muted" style="margin:0;">Nenhuma anotação por snapshot registrada na aba Estado Atual.</p>`
      : `<ul class="zdl-notes-list">${snapNotesEntries.map(([name, text]) => `<li><strong class="zdl-mono">${escapeHtml(name)}</strong>: ${escapeHtml(text)}</li>`).join("")}</ul>`;

    const jsonText = JSON.stringify(buildPayload(), null, 2);

    panel.innerHTML = `
      <div class="zdl-panel-head">
        <div>
          <h2>Mix &amp; Match / Decisões</h2>
          <p class="zdl-panel-sub">Visualize a combinação escolhida em palco 1366×768 e salve o JSON final na VPS.</p>
        </div>
        <div class="zdl-control-group">${overlayTabs}</div>
      </div>

      <div class="zdl-mix-stage zdl-preview-root">
        <div style="width:100%;">
          ${chosenBar ? chosenBar.html : `<div style="padding:12px 16px;background:var(--z-surface);border-bottom:1px solid var(--z-hairline);font-size:12px;color:var(--z-text-muted);">Selecione uma referência em <strong>Pilar 1 — Barra</strong> para visualizar aqui.</div>`}
        </div>
        <div class="zdl-mix-body ${state.mixOverlay === "control_center" ? "align-top-right" : ""}">
          ${state.mixOverlay === "none"
            ? `<div class="zdl-fake-window">Área de trabalho 1366×768 · tema ${escapeHtml(state.preset)} (${escapeHtml(state.mode)})</div>`
            : chosenOverlay
              ? chosenOverlay.html
              : `<div class="zdl-empty-data" style="max-width:440px;">Nenhuma referência escolhida para <strong>${escapeHtml(state.mixOverlay)}</strong> ainda.</div>`}
        </div>
      </div>

      <div class="zdl-summary-grid">${summaryCards}</div>

      <article class="zdl-summary-card" style="margin-bottom:16px;">
        <h3>Anotações da aba Estado Atual (${snapNotesEntries.length})</h3>
        ${snapNotesHtml}
      </article>

      <article class="zdl-summary-card">
        <div style="display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:10px;">
          <h3>JSON de Decisões (Rodada 1)</h3>
          <div style="display:flex;flex-wrap:wrap;gap:8px;">
            <button type="button" class="zdl-btn zdl-btn-primary" id="zdl-sum-save">Salvar na VPS</button>
            <button type="button" class="zdl-btn" id="zdl-sum-copy">Copiar JSON</button>
            <button type="button" class="zdl-btn" id="zdl-sum-download">Baixar JSON</button>
          </div>
        </div>
        ${state.savedAt ? `<span class="zdl-muted zdl-mono" style="font-size:11px;">Último salvamento VPS: ${escapeHtml(state.savedAt)}</span>` : ""}
        <pre class="zdl-json-box">${escapeHtml(jsonText)}</pre>
      </article>`;
  }

  /* ---------- Delegated Interactivity ---------- */
  function findScope(el) {
    return el.closest(".zdl-preview-root") || el.closest(".zdl-card") || document;
  }

  function handleClick(ev) {
    const target = ev.target;
    if (!(target instanceof Element)) return;

    // Controles globais do header
    const modeBtn = target.closest("[data-set-mode]");
    if (modeBtn) {
      state.mode = modeBtn.getAttribute("data-set-mode");
      applyTheme();
      persistLocal();
      if (state.tab === "compare") {
        const rows = state.snapshotsData && Array.isArray(state.snapshotsData.compare_rows) ? state.snapshotsData.compare_rows : [];
        const needsRerender = rows.some(
          (r) => Boolean(r.v050_dark_url) !== Boolean(r.v050_light_url) || Boolean(r.craft_dark_url) !== Boolean(r.craft_light_url)
        );
        if (needsRerender) renderComparePanel();
      } else if (state.tab === "quickshell") renderQuickshellPanel();
      else if (state.tab !== "current" && state.tab !== "summary") renderPillarPanel(state.tab);
      return;
    }
    const presetBtn = target.closest("[data-set-preset]");
    if (presetBtn) {
      state.preset = presetBtn.getAttribute("data-set-preset");
      applyTheme();
      persistLocal();
      if (state.tab === "quickshell") renderQuickshellPanel();
      else if (state.tab !== "compare" && state.tab !== "current" && state.tab !== "summary") renderPillarPanel(state.tab);
      return;
    }
    const viewBtn = target.closest("[data-set-view]");
    if (viewBtn) {
      state.viewMode = viewBtn.getAttribute("data-set-view");
      applyTheme();
      if (state.tab === "quickshell") renderQuickshellPanel();
      else if (state.tab !== "compare" && state.tab !== "current" && state.tab !== "summary") renderPillarPanel(state.tab);
      return;
    }

    // Abas principais
    const tabBtn = target.closest("[data-tab]");
    if (tabBtn) {
      setActiveTab(tabBtn.getAttribute("data-tab"));
      return;
    }
    const jumpBtn = target.closest("[data-jump-tab]");
    if (jumpBtn) {
      setActiveTab(jumpBtn.getAttribute("data-jump-tab"));
      return;
    }

    // Header / Summary actions
    if (target.closest("#zdl-save-vps") || target.closest("#zdl-sum-save")) {
      saveToServer();
      return;
    }
    if (target.closest("#zdl-export-json") || target.closest("#zdl-sum-download")) {
      exportJsonDownload();
      return;
    }
    if (target.closest("#zdl-sum-copy")) {
      copyJsonToClipboard();
      return;
    }

    // Seleção de referência por pilar
    const selectBtn = target.closest("[data-select-pillar]");
    if (selectBtn) {
      const pKey = selectBtn.getAttribute("data-select-pillar");
      const id = selectBtn.getAttribute("data-select-id");
      state.selections[pKey] = state.selections[pKey] === id ? null : id;
      persistLocal();
      renderPillarPanel(pKey);
      return;
    }

    // Mix & Match overlay selector
    const mixBtn = target.closest("[data-mix-overlay]");
    if (mixBtn) {
      state.mixOverlay = mixBtn.getAttribute("data-mix-overlay");
      renderSummaryPanel();
      return;
    }

    // Filtros da galeria Estado Atual
    const snapFilterBtn = target.closest("[data-snap-filter]");
    if (snapFilterBtn) {
      state.snapCategory = snapFilterBtn.getAttribute("data-snap-filter");
      renderCurrentPanel();
      return;
    }

    // Lightbox
    const openLbBtn = target.closest("[data-open-lightbox]");
    if (openLbBtn) {
      openLightbox(parseInt(openLbBtn.getAttribute("data-open-lightbox"), 10));
      return;
    }
    if (target.closest("#zdl-lb-close") || target.id === "zdl-lightbox") {
      closeLightbox();
      return;
    }
    if (target.closest("#zdl-lb-prev")) { stepLightbox(-1); return; }
    if (target.closest("#zdl-lb-next")) { stepLightbox(1); return; }
    if (target.closest("#zdl-lb-toggle-mode")) {
      state.mode = state.mode === "dark" ? "light" : "dark";
      applyTheme();
      persistLocal();
      return;
    }

    // --- Delegação obrigatória dos 4 pilares ---

    // 1. Subtabs ([data-subtab] <-> [data-subpanel])
    const subtabBtn = target.closest("[data-subtab]");
    if (subtabBtn) {
      const scope = findScope(subtabBtn);
      const val = subtabBtn.getAttribute("data-subtab");
      scope.querySelectorAll("[data-subtab]").forEach((b) => {
        const active = b.getAttribute("data-subtab") === val;
        b.classList.toggle("is-active", active);
        if (b.getAttribute("role") === "tab") b.setAttribute("aria-selected", String(active));
      });
      scope.querySelectorAll("[data-subpanel]").forEach((panel) => {
        const match = panel.getAttribute("data-subpanel") === val;
        panel.hidden = !match;
        panel.classList.toggle("is-active", match);
      });
      return;
    }

    // 2. Gaveta inline ([data-drawer-target])
    const drawerBtn = target.closest("[data-drawer-target]");
    if (drawerBtn) {
      const drawerId = drawerBtn.getAttribute("data-drawer-target");
      const scope = findScope(drawerBtn);
      const drawer = scope.querySelector(`[id="${CSS.escape(drawerId)}"]`) || document.getElementById(drawerId);
      if (drawer) {
        const willOpen = drawer.hidden || !drawer.classList.contains("is-open");
        // Fecha outras gavetas irmãs no mesmo preview para manter altura enxuta
        scope.querySelectorAll(".zcc-drawer, .zdl-drawer").forEach((other) => {
          if (other !== drawer) {
            other.hidden = true;
            other.classList.remove("is-open");
          }
        });
        scope.querySelectorAll("[data-drawer-target]").forEach((b) => {
          if (b !== drawerBtn) b.setAttribute("aria-expanded", "false");
        });
        drawer.hidden = !willOpen;
        drawer.classList.toggle("is-open", willOpen);
        drawerBtn.setAttribute("aria-expanded", String(willOpen));
      }
      return;
    }

    // 3. Simular maximizada em barra ([data-bar-maximize])
    const maxBtn = target.closest("[data-bar-maximize]");
    if (maxBtn) {
      const host = maxBtn.closest(".zb-kde-wrap, .zdl-bar-wrap, .zb-stage, .zdl-preview-root");
      if (host) {
        const active = host.classList.toggle("is-maximized");
        maxBtn.setAttribute("aria-pressed", String(active));
      }
      return;
    }

    // 4. Dynamic Island expansível ([data-island-expand])
    const islandBtn = target.closest("[data-island-expand]");
    if (islandBtn) {
      const expanded = islandBtn.classList.toggle("is-expanded");
      islandBtn.setAttribute("aria-expanded", String(expanded));
      return;
    }

    // 5. Acordeão ([data-accordion-trigger] <-> [data-accordion-body])
    const accBtn = target.closest("[data-accordion-trigger]");
    if (accBtn) {
      const targetId = accBtn.getAttribute("data-accordion-trigger") || accBtn.getAttribute("aria-controls");
      const scope = findScope(accBtn);
      let body = targetId ? (scope.querySelector(`[id="${CSS.escape(targetId)}"]`) || scope.querySelector(`[data-accordion-body="${CSS.escape(targetId)}"]`)) : null;
      if (!body) {
        const item = accBtn.closest(".zdl-accordion-item, [data-accordion-item]");
        body = item ? item.querySelector("[data-accordion-body]") : null;
      }
      if (!body && accBtn.nextElementSibling && accBtn.nextElementSibling.hasAttribute("data-accordion-body")) {
        body = accBtn.nextElementSibling;
      }
      if (body) {
        const willOpen = body.hidden;
        body.hidden = !willOpen;
        body.classList.toggle("is-open", willOpen);
        body.classList.toggle("is-active", willOpen);
        accBtn.setAttribute("aria-expanded", String(willOpen));
        accBtn.classList.toggle("is-open", willOpen);
        accBtn.classList.toggle("is-active", willOpen);
      }
      return;
    }

    // 6. Toggle genérico ([data-toggle-active])
    const toggleBtn = target.closest("[data-toggle-active]");
    if (toggleBtn) {
      const active = toggleBtn.classList.toggle("is-active");
      toggleBtn.setAttribute("aria-pressed", String(active));
    }
  }

  function handleInput(ev) {
    const target = ev.target;
    if (!(target instanceof HTMLInputElement || target instanceof HTMLTextAreaElement)) return;

    // Busca na galeria da Nova Versão (feat/quickshell-craft)
    if (target.id === "zdl-craft-search") {
      state.craftSearch = target.value;
      state.craftGalleryOpen = true;
      const pos = target.selectionStart;
      renderComparePanel();
      const restored = document.getElementById("zdl-craft-search");
      if (restored) {
        restored.focus();
        if (typeof pos === "number") restored.setSelectionRange(pos, pos);
      }
      return;
    }

    // Busca na galeria Quickshell
    if (target.id === "zdl-qs-search") {
      state.qsSearch = target.value;
      const pos = target.selectionStart;
      renderQuickshellPanel();
      const restored = document.getElementById("zdl-qs-search");
      if (restored) {
        restored.focus();
        if (typeof pos === "number") restored.setSelectionRange(pos, pos);
      }
      return;
    }

    // Busca na galeria de snapshots
    if (target.id === "zdl-snap-search") {
      state.snapSearch = target.value;
      const pos = target.selectionStart;
      renderCurrentPanel();
      const restored = document.getElementById("zdl-snap-search");
      if (restored) {
        restored.focus();
        if (typeof pos === "number") restored.setSelectionRange(pos, pos);
      }
      return;
    }

    // Nota rápida de snapshot na galeria
    const snapNoteKey = target.getAttribute("data-snap-note-input");
    if (snapNoteKey) {
      state.snapshotNotes[snapNoteKey] = target.value;
      persistLocal();
      return;
    }

    // Nota do lightbox
    if (target.id === "zdl-lb-note" && state.lightboxIndex >= 0) {
      const item = state.lightboxList[state.lightboxIndex];
      if (item) {
        state.snapshotNotes[item.name] = target.value;
        persistLocal();
      }
      return;
    }

    // Nota geral do pilar
    const pillarKey = target.getAttribute("data-pillar-note");
    if (pillarKey) {
      state.pillarNotes[pillarKey] = target.value;
      persistLocal();
      return;
    }

    // Busca dentro do Launcher (delegada para pillars-launcher-settings.js)
    if (target.matches("input[data-launcher-search]")) {
      const scope = findScope(target);
      const query = normalizeText(target.value);
      let visibleCount = 0;
      scope.querySelectorAll("[data-search-item]").forEach((el) => {
        const hay = normalizeText(`${el.getAttribute("data-search-item") || ""} ${el.getAttribute("data-search-text") || ""} ${el.textContent || ""}`);
        const match = !query || hay.includes(query);
        el.hidden = !match;
        el.style.display = match ? "" : "none";
        if (match) visibleCount += 1;
      });
      const emptyEl = scope.querySelector("[data-search-empty]");
      if (emptyEl) emptyEl.hidden = visibleCount > 0;
      return;
    }

    // Sliders com preenchimento visual
    if (target.matches("input[type='range'][data-slider-fill]")) {
      const min = Number(target.min || 0);
      const max = Number(target.max || 100);
      const pct = max > min ? Math.round(((Number(target.value) - min) / (max - min)) * 100) : 0;
      target.style.setProperty("--val", `${pct}%`);
      const row = target.closest(".zcc-capsule-slider, .zcc-slider-row, .zcc-app-row");
      if (row) {
        row.style.setProperty("--val", `${pct}%`);
        const lbl = row.querySelector("[data-slider-value]");
        if (lbl) lbl.textContent = `${pct}%`;
      }
    }
  }

  function handleKeydown(ev) {
    const target = ev.target;
    if (ev.key === "Enter" || ev.key === " ") {
      if (target instanceof Element && target.matches("[data-island-expand]")) {
        ev.preventDefault();
        const expanded = target.classList.toggle("is-expanded");
        target.setAttribute("aria-expanded", String(expanded));
        return;
      }
    }
    const lb = document.getElementById("zdl-lightbox");
    if (lb && !lb.hidden) {
      if (ev.key === "Escape") closeLightbox();
      else if (ev.key === "ArrowLeft") stepLightbox(-1);
      else if (ev.key === "ArrowRight") stepLightbox(1);
    }
  }

  async function init() {
    loadFromLocal();
    applyTheme();
    updateProgressUI();

    document.addEventListener("click", handleClick);
    document.addEventListener("input", handleInput);
    document.addEventListener("keydown", handleKeydown);
    document.addEventListener("toggle", (ev) => {
      if (ev.target instanceof HTMLDetailsElement && ev.target.id === "zdl-craft-gallery") {
        state.craftGalleryOpen = ev.target.open;
      }
    }, true);

    renderComparePanel();
    await Promise.all([loadFromServer(), fetchSnapshots()]);
    applyTheme();
    updateProgressUI();
    if (state.tab === "compare") renderComparePanel();
    else if (state.tab === "current") renderCurrentPanel();
    else if (state.tab === "quickshell") renderQuickshellPanel();
    else if (state.tab === "summary") renderSummaryPanel();
    else renderPillarPanel(state.tab);
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
