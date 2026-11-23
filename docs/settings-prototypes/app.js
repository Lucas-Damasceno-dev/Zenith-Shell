// Zenith-Shell — 4 Variações Finas do Atelier + Simulador Matugen ao Vivo

const DEFAULTS = {
  "appearance.palette": "matugen",
  "appearance.uiScale": 1.0,
  "bar.format_preset": "quickshell",
  "bar.position": "top",
  "bar.geometry.height": 32,
  "bar.autoHide": false,
  "dock.enabled": false,
  "dock.position": "bottom",
  "dock.magnification": true,
  "hyprland.general.gaps_in": 4,
  "hyprland.general.gaps_out": 8,
  "hyprland.general.border_size": 2,
  "hyprland.general.layout": "dwindle",
  "hyprland.decoration.rounding": 10,
  "hyprland.decoration.blur.enabled": true,
  "hyprland.decoration.blur.size": 6,
  "hyprland.animations.enabled": true,
  "hyprland.misc.vfr": true,
};

const CATALOG = [
  { key: "appearance.palette", cat: "visual", label: "Paleta de cores", hint: "Matugen segue o wallpaper; Catppuccin mantém tema fixo", type: "enum", options: [["matugen", "Matugen"], ["catppuccin", "Catppuccin"]] },
  { key: "appearance.uiScale", cat: "visual", label: "Escala da interface", hint: "Ajuste fino para 1366×768", type: "range", min: 0.8, max: 1.4, step: 0.05, unit: "×" },
  { key: "bar.format_preset", cat: "barra", label: "Formato da barra", hint: "Geometria base e agrupamento das ilhas", type: "enum", options: [["quickshell", "Quickshell"], ["floating", "Flutuante"], ["island", "Cápsula"], ["notch_hugger", "Notch"], ["continuous", "Contínua"]] },
  { key: "bar.position", cat: "barra", label: "Posição na tela", hint: "Overlays acompanham automaticamente", type: "enum", options: [["top", "Topo"], ["bottom", "Base"]] },
  { key: "bar.geometry.height", cat: "barra", label: "Altura da barra", hint: "Espessura em pixels lógicos", type: "range", min: 24, max: 44, step: 2, unit: " px" },
  { key: "bar.autoHide", cat: "barra", label: "Ocultar barra automaticamente", hint: "Recolhe quando uma janela encosta na borda", type: "bool" },
  { key: "dock.enabled", cat: "superficies", label: "Mostrar dock", hint: "Superfície layer-shell com apps fixados e abertos", type: "bool" },
  { key: "dock.position", cat: "superficies", label: "Borda do dock", hint: "Ancoragem da superfície do dock", type: "enum", options: [["bottom", "Base"], ["left", "Esquerda"], ["right", "Direita"]] },
  { key: "dock.magnification", cat: "superficies", label: "Ampliação sob o cursor", hint: "Curva gaussiana nativa no engine", type: "bool" },
  { key: "hyprland.general.gaps_in", cat: "hyprland", label: "Gaps internos", hint: "Respiro entre janelas em tile", type: "range", min: 0, max: 24, step: 1, unit: " px" },
  { key: "hyprland.general.gaps_out", cat: "hyprland", label: "Gaps externos", hint: "Margem até as bordas do monitor", type: "range", min: 0, max: 32, step: 2, unit: " px" },
  { key: "hyprland.general.border_size", cat: "hyprland", label: "Espessura da borda", hint: "Contorno de foco das janelas", type: "range", min: 0, max: 6, step: 1, unit: " px" },
  { key: "hyprland.general.layout", cat: "hyprland", label: "Algoritmo de tiling", hint: "Aplicado ao vivo via hl.config", type: "enum", options: [["dwindle", "Dwindle"], ["master", "Master"]] },
  { key: "hyprland.decoration.rounding", cat: "hyprland", label: "Arredondamento", hint: "Raio dos cantos de todas as janelas", type: "range", min: 0, max: 24, step: 1, unit: " px" },
  { key: "hyprland.decoration.blur.enabled", cat: "hyprland", label: "Desfoque (Kawase Blur)", hint: "Desligar economiza GPU em notebooks", type: "bool" },
  { key: "hyprland.decoration.blur.size", cat: "hyprland", label: "Raio do blur", hint: "Intensidade do desfoque nos overlays", type: "range", min: 1, max: 14, step: 1, unit: " px" },
  { key: "hyprland.animations.enabled", cat: "hyprland", label: "Animações do compositor", hint: "Desligue para resposta instantânea", type: "bool" },
  { key: "hyprland.misc.vfr", cat: "hyprland", label: "Taxa variável (VFR)", hint: "Reduz quadros quando a tela está estática", type: "bool" },
];

const CATEGORIES = [
  { id: "hyprland", group: "Compositor", name: "Hyprland", subtitle: "Geometria das janelas, blur e desempenho aplicados ao vivo." },
  { id: "barra", group: "Interface", name: "Barra", subtitle: "Formato, altura, posição e ritmo visual das ilhas." },
  { id: "visual", group: "Interface", name: "Aparência", subtitle: "Paleta viva derivada do papel de parede e escala da UI." },
  { id: "superficies", group: "Superfícies", name: "Dock & Overlays", subtitle: "Superfícies auxiliares e comportamento sob o ponteiro." },
];

const state = {
  ver: "v1-pure",
  mode: "dark",
  matugen: "sand",
  viewport: "desktop",
  cat: "hyprland",
  query: "",
  values: { ...DEFAULTS },
  history: [],
};

function setVal(key, val) {
  const prev = state.values[key];
  if (prev === val) return;
  state.history.push({ key, prev });
  if (state.history.length > 40) state.history.shift();
  state.values[key] = val;
  render();
}

function undo() {
  const last = state.history.pop();
  if (!last) return;
  state.values[last.key] = last.prev;
  render();
}

function modifiedItems() {
  return CATALOG.filter((i) => state.values[i.key] !== DEFAULTS[i.key]);
}

function formatVal(item, v) {
  if (item.type === "bool") return v ? "Ativo" : "Desligado";
  if (item.type === "range") {
    const s = Number.isInteger(item.step) ? String(Math.round(v)) : Number(v).toFixed(2);
    return s + (item.unit || "");
  }
  return String(v);
}

function filteredItems(catId) {
  const q = state.query.trim().toLowerCase();
  if (q) {
    return CATALOG.filter((i) =>
      (i.label + " " + i.hint + " " + i.key).toLowerCase().includes(q)
    );
  }
  return CATALOG.filter((i) => i.cat === catId);
}

function escapeHtml(s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
function escapeAttr(s) { return escapeHtml(s).replace(/"/g, "&quot;"); }

function renderMiniBar() {
  const preset = state.values["bar.format_preset"];
  const rad = preset === "continuous" ? "0px" : preset === "island" ? "99px" : "8px";
  return `
    <div class="mini-bar" style="border-radius:${rad}; height:${Math.min(34, state.values["bar.geometry.height"])}px">
      <div class="mini-bar-group">
        <span class="mini-pill on">1</span>
        <span class="mini-pill">2</span>
        <span class="mini-pill">3</span>
      </div>
      <div class="mini-bar-group"><span class="mini-pill">21:05 · Dom</span></div>
      <div class="mini-bar-group"><span class="mini-pill">${state.values["hyprland.decoration.blur.enabled"] ? "BLUR" : "RAW"}</span></div>
    </div>`;
}

function renderScreenSim() {
  const gap = state.values["hyprland.general.gaps_in"];
  const pad = state.values["hyprland.general.gaps_out"];
  const rad = state.values["hyprland.decoration.rounding"];
  const bw = state.values["hyprland.general.border_size"];
  return `
    <div class="screen-sim" style="padding:${Math.max(4, Math.round(pad / 2))}px">
      ${renderMiniBar()}
      <div class="wm-tiles" style="gap:${Math.max(2, gap)}px">
        <div class="wm-tile" style="border-radius:${Math.round(rad * 0.7)}px;border-width:${bw}px">foot</div>
        <div class="wm-tile" style="border-radius:${Math.round(rad * 0.7)}px;border-width:${bw}px;opacity:0.62">yazi</div>
      </div>
    </div>`;
}

function renderControl(item) {
  const v = state.values[item.key];
  if (item.type === "bool") {
    return `<button class="pill-toggle" data-toggle="${item.key}" data-on="${v}" aria-label="${item.label}"></button>`;
  }
  if (item.type === "range") {
    const pct = ((v - item.min) / (item.max - item.min)) * 100;
    return `
      <div class="inline-slider">
        <div class="inline-slider-track" data-slider="${item.key}" data-min="${item.min}" data-max="${item.max}" data-step="${item.step}">
          <div class="inline-slider-fill" style="width:${pct}%"></div>
        </div>
        <span class="inline-slider-val">${formatVal(item, v)}</span>
      </div>`;
  }
  return `
    <div class="soft-chips">
      ${item.options.map(([ov, ol]) => `<button class="${v === ov ? "active" : ""}" data-enum="${item.key}" data-val="${ov}">${ol}</button>`).join("")}
    </div>`;
}

function renderRows(items) {
  return items.map((item) => `
    <div class="at-row">
      <div style="min-width:0;flex:1">
        <div class="at-row-label">${item.label}</div>
        <div class="at-row-hint">${item.hint}</div>
      </div>
      ${renderControl(item)}
    </div>`).join("");
}

function renderFooterActions(mods) {
  return `
    <div style="display:flex;flex-direction:column;gap:8px;padding-top:14px;border-top:1px solid var(--line)">
      <span style="font-size:11.5px;color:var(--muted)">${mods.length ? `${mods.length} ${mods.length === 1 ? "ajuste feito" : "ajustes feitos"}` : "Tudo no padrão"}</span>
      <div style="display:flex;gap:6px">
        <button class="action-btn" data-act="undo">Desfazer</button>
        <button class="action-btn primary" style="flex:1" data-act="save">Salvar</button>
      </div>
    </div>`;
}

// ── 01: Atelier Pure (Editorial Clássico) ────────────────────────────────────
function renderPure() {
  const mods = modifiedItems();
  const items = filteredItems(state.cat);
  const catObj = CATEGORIES.find((c) => c.id === state.cat);
  return `
    <div class="at-shell">
      <aside class="at-rail">
        <div style="display:flex;flex-direction:column;gap:18px;flex:1;min-height:0">
          <div class="at-brand">
            <strong>Zenith</strong>
            <span>Ateliê do sistema</span>
          </div>
          <div class="at-search">
            <span style="font-family:var(--font-mono);font-size:10px;color:var(--muted)">/</span>
            <input id="proto-search" placeholder="Buscar ajuste..." value="${escapeAttr(state.query)}" />
          </div>
          <nav class="at-nav">
            ${CATEGORIES.map((c) => {
              const hasMod = CATALOG.some((i) => i.cat === c.id && state.values[i.key] !== DEFAULTS[i.key]);
              return `<button class="${state.cat === c.id && !state.query ? "active" : ""}" data-cat="${c.id}"><span>${c.name}</span>${hasMod ? '<span class="at-dot"></span>' : ""}</button>`;
            }).join("")}
          </nav>
        </div>
        ${renderFooterActions(mods)}
      </aside>
      <section class="at-content">
        <div class="at-head">
          <div>
            <h1>${state.query ? `Busca: "${escapeHtml(state.query)}"` : catObj.name}</h1>
            <p>${state.query ? `${items.length} resultados encontrados` : catObj.subtitle}</p>
          </div>
        </div>
        <div class="at-frame">
          <div class="at-frame-cap"><span>Prévia viva da barra</span><span>${state.values["bar.format_preset"]} · ${state.values["bar.geometry.height"]}px</span></div>
          ${renderMiniBar()}
        </div>
        <div>${renderRows(items)}</div>
      </section>
    </div>`;
}

// ── 02: Atelier Compact (Agrupado + 2 Colunas para 1366×768) ─────────────────
function renderCompact() {
  const mods = modifiedItems();
  const items = filteredItems(state.cat);
  const catObj = CATEGORIES.find((c) => c.id === state.cat);
  const groups = ["Compositor", "Interface", "Superfícies"];
  return `
    <div class="at-shell">
      <aside class="at-rail slim">
        <div style="display:flex;flex-direction:column;gap:12px;flex:1;min-height:0">
          <div class="at-brand">
            <strong>Zenith</strong>
            <span>Modo compacto</span>
          </div>
          <nav class="at-nav">
            ${groups.map((g) => `
              <div class="at-nav-group">${g}</div>
              ${CATEGORIES.filter((c) => c.group === g).map((c) => {
                const hasMod = CATALOG.some((i) => i.cat === c.id && state.values[i.key] !== DEFAULTS[i.key]);
                return `<button class="${state.cat === c.id && !state.query ? "active" : ""}" data-cat="${c.id}"><span>${c.name}</span>${hasMod ? '<span class="at-dot"></span>' : ""}</button>`;
              }).join("")}
            `).join("")}
          </nav>
        </div>
        ${renderFooterActions(mods)}
      </aside>
      <section class="at-content compact">
        <div class="at-head">
          <div>
            <h1>${state.query ? `Busca: "${escapeHtml(state.query)}"` : catObj.name}</h1>
            <p>${catObj.subtitle}</p>
          </div>
          <div class="at-search-line">
            <span style="font-family:var(--font-mono);font-size:10px;color:var(--muted)">/</span>
            <input id="proto-search" placeholder="Filtrar..." value="${escapeAttr(state.query)}" />
          </div>
        </div>
        <div class="at-two-col">${renderRows(items)}</div>
      </section>
    </div>`;
}

// ── 03: Atelier + Prancha Viva (Sidebar leve + Prancha direita suave) ────────
function renderPlate() {
  const mods = modifiedItems();
  const items = filteredItems(state.cat);
  const catObj = CATEGORIES.find((c) => c.id === state.cat);
  return `
    <div class="at-shell">
      <aside class="at-rail slim">
        <div style="display:flex;flex-direction:column;gap:16px;flex:1;min-height:0">
          <div class="at-brand">
            <strong>Zenith</strong>
            <span>Ateliê · Prancha</span>
          </div>
          <nav class="at-nav">
            ${CATEGORIES.map((c) => {
              const hasMod = CATALOG.some((i) => i.cat === c.id && state.values[i.key] !== DEFAULTS[i.key]);
              return `<button class="${state.cat === c.id ? "active" : ""}" data-cat="${c.id}"><span>${c.name}</span>${hasMod ? '<span class="at-dot"></span>' : ""}</button>`;
            }).join("")}
          </nav>
        </div>
        ${renderFooterActions(mods)}
      </aside>
      <section class="at-content narrow">
        <div class="at-head">
          <div>
            <h1>${catObj.name}</h1>
            <p>${catObj.subtitle}</p>
          </div>
        </div>
        <div>${renderRows(items)}</div>
      </section>
      <aside class="at-plate">
        <div class="at-plate-title"><span>PRANCHA VIVA</span><span>1366×768</span></div>
        ${renderScreenSim()}
        <div class="at-plate-title"><span>AJUSTES RECENTES</span><span>${mods.length}</span></div>
        <div class="change-list">
          ${mods.length
            ? mods.map((m) => `<div class="change-item"><span>${m.label}</span><code>${formatVal(m, state.values[m.key])}</code></div>`).join("")
            : `<span style="font-size:11.5px;color:var(--muted);line-height:1.5">Nenhuma alteração pendente. Tudo segue seu config.json.</span>`
          }
        </div>
      </aside>
    </div>`;
}

// ── 04: Atelier Ribbon (Sem Sidebar — Máxima largura em 1366×768) ────────────
function renderRibbon() {
  const mods = modifiedItems();
  const items = filteredItems(state.cat);
  const catObj = CATEGORIES.find((c) => c.id === state.cat);
  return `
    <div class="at-shell column">
      <header class="at-ribbon-head">
        <div class="at-ribbon-top">
          <div style="display:flex;align-items:baseline;gap:12px">
            <strong style="font-family:var(--font-serif);font-size:22px;font-weight:500">Zenith</strong>
            <span style="font-size:12px;color:var(--muted)">${catObj.subtitle}</span>
          </div>
          <div class="at-search-line">
            <span style="font-family:var(--font-mono);font-size:10px;color:var(--muted)">/</span>
            <input id="proto-search" placeholder="Buscar qualquer opção..." value="${escapeAttr(state.query)}" />
          </div>
        </div>
        <nav class="at-ribbon-tabs">
          ${CATEGORIES.map((c) => {
            const hasMod = CATALOG.some((i) => i.cat === c.id && state.values[i.key] !== DEFAULTS[i.key]);
            return `<button class="${state.cat === c.id && !state.query ? "active" : ""}" data-cat="${c.id}"><span>${c.name}</span>${hasMod ? '<span class="at-dot"></span>' : ""}</button>`;
          }).join("")}
        </nav>
      </header>
      <section class="at-content compact">
        <div class="at-frame">
          <div class="at-frame-cap"><span>Prévia viva da barra</span><span>${state.values["bar.format_preset"]} · ${state.values["bar.geometry.height"]}px</span></div>
          ${renderMiniBar()}
        </div>
        <div class="at-two-col">${renderRows(items)}</div>
      </section>
      <footer class="at-ribbon-foot">
        <span>${mods.length ? `${mods.length} ${mods.length === 1 ? "alteração pendente" : "alterações pendentes"}` : "Tudo sincronizado com config.json"}</span>
        <div style="display:flex;gap:8px">
          <button class="action-btn" data-act="undo">Desfazer</button>
          <button class="action-btn primary" data-act="save">Salvar alterações</button>
        </div>
      </footer>
    </div>`;
}

function render() {
  document.documentElement.dataset.variant = state.ver;
  document.documentElement.dataset.mode = state.mode;
  document.documentElement.dataset.matugen = state.matugen;
  document.documentElement.dataset.viewport = state.viewport;

  const win = document.getElementById("zenith-window");
  const activeId = document.activeElement && document.activeElement.id;
  const selStart = activeId === "proto-search" ? document.activeElement.selectionStart : null;

  if (state.ver === "v1-pure") win.innerHTML = renderPure();
  else if (state.ver === "v2-compact") win.innerHTML = renderCompact();
  else if (state.ver === "v3-plate") win.innerHTML = renderPlate();
  else win.innerHTML = renderRibbon();

  if (activeId === "proto-search") {
    const inp = document.getElementById("proto-search");
    if (inp) { inp.focus(); if (selStart !== null) inp.setSelectionRange(selStart, selStart); }
  }
}

document.getElementById("zenith-window").addEventListener("click", (e) => {
  const catBtn = e.target.closest("[data-cat]");
  if (catBtn) { state.cat = catBtn.dataset.cat; state.query = ""; render(); return; }

  const toggleBtn = e.target.closest("[data-toggle]");
  if (toggleBtn) { const k = toggleBtn.dataset.toggle; setVal(k, !state.values[k]); return; }

  const enumBtn = e.target.closest("[data-enum]");
  if (enumBtn) { setVal(enumBtn.dataset.enum, enumBtn.dataset.val); return; }

  const slider = e.target.closest("[data-slider]");
  if (slider) {
    const rect = slider.getBoundingClientRect();
    const ratio = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
    const min = parseFloat(slider.dataset.min), max = parseFloat(slider.dataset.max), step = parseFloat(slider.dataset.step);
    const snapped = Math.round((min + ratio * (max - min)) / step) * step;
    setVal(slider.dataset.slider, Number(snapped.toFixed(4)));
    return;
  }

  const act = e.target.closest("[data-act]");
  if (act) {
    if (act.dataset.act === "undo") undo();
    else if (act.dataset.act === "save") { act.textContent = "Salvo ✓"; setTimeout(render, 850); }
  }
});

document.getElementById("zenith-window").addEventListener("input", (e) => {
  if (e.target.id === "proto-search") { state.query = e.target.value; render(); }
});

document.querySelectorAll(".ver-btn").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".ver-btn").forEach((b) => b.classList.remove("active"));
    btn.classList.add("active");
    state.ver = btn.dataset.ver;
    render();
  });
});

document.querySelectorAll(".swatch").forEach((sw) => {
  sw.addEventListener("click", () => {
    document.querySelectorAll(".swatch").forEach((s) => s.classList.remove("active"));
    sw.classList.add("active");
    state.matugen = sw.dataset.matugen;
    render();
  });
});

document.getElementById("btn-mode").addEventListener("click", (e) => {
  state.mode = state.mode === "dark" ? "light" : "dark";
  e.target.textContent = state.mode === "dark" ? "Escuro" : "Claro";
  render();
});

document.getElementById("btn-viewport").addEventListener("click", (e) => {
  state.viewport = state.viewport === "desktop" ? "compact" : "desktop";
  e.target.textContent = state.viewport === "desktop" ? "1040×660" : "860×556";
  render();
});

window.addEventListener("keydown", (e) => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "z") { e.preventDefault(); undo(); }
  else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "f") {
    const inp = document.getElementById("proto-search");
    if (inp) { e.preventDefault(); inp.focus(); }
  }
});

render();
