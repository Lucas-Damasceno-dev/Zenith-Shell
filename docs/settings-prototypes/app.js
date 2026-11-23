// Zenith-Shell — Sidebar Lab (5 Variações da Coluna Esquerda no Atelier Pure)

const GENERAL = [
  { id: "appearance", group: "Visual", domain: "visual", icon: "◐", label: "Aparência", mod: true },
  { id: "wallpaper", group: "Visual", domain: "visual", icon: "▤", label: "Papel de Parede", mod: false },
  { id: "bar", group: "Superfícies", domain: "barra", icon: "▬", label: "Barra", mod: true },
  { id: "dock", group: "Superfícies", domain: "visual", icon: "◫", label: "Dock", mod: true },
  { id: "launcher", group: "Superfícies", domain: "visual", icon: "⌕", label: "Launcher", mod: false },
  { id: "overlays", group: "Superfícies", domain: "visual", icon: "◱", label: "Overlays", mod: false },
  { id: "hyprland", group: "Compositor", domain: "hypr", icon: "◈", label: "Hyprland", mod: true },
  { id: "shortcuts", group: "Sistema", domain: "sys", icon: "⌘", label: "Atalhos", mod: false },
  { id: "system", group: "Sistema", domain: "sys", icon: "⚙", label: "Sistema", mod: false },
];

const WIDGETS = [
  { id: "clock", icon: "◷", label: "Hora e Data", mod: true },
  { id: "telemetry", icon: "▣", label: "Telemetria", mod: true },
  { id: "workspaces", icon: "⊞", label: "Workspaces", mod: true },
  { id: "window", icon: "▭", label: "Janela Ativa", mod: false },
  { id: "media", icon: "♪", label: "Mídia", mod: true },
  { id: "volume", icon: "◉", label: "Volume", mod: false },
  { id: "network", icon: "◌", label: "Rede", mod: false },
  { id: "bluetooth", icon: "ᛒ", label: "Bluetooth", mod: false },
  { id: "battery", icon: "▮", label: "Bateria", mod: false },
  { id: "notifications", icon: "◈", label: "Notificações", mod: false },
  { id: "clipboard", icon: "▤", label: "Clipboard", mod: false },
  { id: "weather", icon: "☁", label: "Clima", mod: false },
  { id: "power", icon: "⏻", label: "Energia", mod: false },
];

const DOMAINS = [
  { id: "visual", icon: "◐", label: "Visual" },
  { id: "barra", icon: "▬", label: "Barra" },
  { id: "hypr", icon: "◈", label: "Hypr" },
  { id: "sys", icon: "⚙", label: "Sistema" },
];

const state = {
  ver: "s1-grouped",
  mode: "dark",
  matugen: "sand",
  viewport: "desktop",
  activeId: "appearance",
  domain: "visual",
  sbTab: "general",
  widgetsOpen: false,
  query: "",
  toggles: { blur: true, vfr: true, anims: true, dock: false },
  modeChip: "dark",
};

function escapeHtml(s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
function escapeAttr(s) { return escapeHtml(s).replace(/"/g, "&quot;"); }

function allItems() {
  return [...GENERAL, ...WIDGETS.map((w) => ({ ...w, group: "Widgets", domain: "barra" }))];
}

function searchList() {
  const q = state.query.trim().toLowerCase();
  if (!q) return null;
  return allItems().filter((i) => i.label.toLowerCase().includes(q));
}

function renderFooter() {
  return `
    <div class="sb-footer">
      <div class="sb-foot-status">
        <span>4 ajustes pendentes</span>
        <span class="sb-dot"></span>
      </div>
      <div class="sb-foot-btns">
        <button class="btn-ghost">Desfazer</button>
        <button class="btn-solid">Salvar</button>
      </div>
    </div>`;
}

function renderItem(item, extraClass = "", hideIcon = false) {
  const isAct = state.activeId === item.id;
  return `
    <button class="sb-item ${extraClass} ${isAct ? "active" : ""}" data-pick="${item.id}">
      <span class="sb-item-left">
        ${hideIcon ? "" : `<span class="sb-ic">${item.icon}</span>`}
        <span style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${item.label}</span>
      </span>
      ${item.mod ? '<span class="sb-dot"></span>' : ""}
    </button>`;
}

// ── 01: Agrupada + Widgets Colapsáveis ───────────────────────────────────────
function renderS1() {
  const found = searchList();
  const groups = ["Visual", "Superfícies", "Compositor", "Sistema"];
  return `
    <aside class="sb">
      <div style="display:flex;flex-direction:column;gap:9px;flex:1;min-height:0">
        <div class="sb-brand"><strong>Zenith</strong><span>Ateliê do sistema</span></div>
        <div class="sb-search">
          <span style="font-family:var(--font-mono);font-size:10px;color:var(--muted)">/</span>
          <input id="sb-search" placeholder="Buscar ajuste..." value="${escapeAttr(state.query)}" />
        </div>
        <div class="sb-scroll">
          ${found
            ? found.map((i) => renderItem(i)).join("")
            : groups.map((g) => `
                <div class="sb-group-title"><span>${g}</span></div>
                ${GENERAL.filter((i) => i.group === g).map((i) => renderItem(i)).join("")}
              `).join("") + `
              <div class="sb-group-title clickable" data-toggle-widgets="1">
                <span>Widgets da barra (${WIDGETS.length})</span>
                <span>${state.widgetsOpen ? "▾" : "▸"}</span>
              </div>
              ${state.widgetsOpen ? WIDGETS.map((w) => renderItem(w)).join("") : ""}
            `
          }
        </div>
      </div>
      ${renderFooter()}
    </aside>`;
}

// ── 02: Abas Geral | Widgets no topo da Sidebar ──────────────────────────────
function renderS2() {
  const found = searchList();
  const list = found || (state.sbTab === "general" ? GENERAL : WIDGETS);
  return `
    <aside class="sb">
      <div style="display:flex;flex-direction:column;gap:9px;flex:1;min-height:0">
        <div class="sb-brand"><strong>Zenith</strong><span>Ateliê do sistema</span></div>
        <div class="sb-search">
          <span style="font-family:var(--font-mono);font-size:10px;color:var(--muted)">/</span>
          <input id="sb-search" placeholder="Buscar ajuste..." value="${escapeAttr(state.query)}" />
        </div>
        ${!found ? `
          <div class="sb-seg">
            <button class="${state.sbTab === "general" ? "active" : ""}" data-sbtab="general">Geral (${GENERAL.length})</button>
            <button class="${state.sbTab === "widgets" ? "active" : ""}" data-sbtab="widgets">Widgets (${WIDGETS.length})</button>
          </div>` : ""}
        <div class="sb-scroll">
          ${list.map((i) => renderItem(i)).join("")}
        </div>
      </div>
      ${renderFooter()}
    </aside>`;
}

// ── 03: Editorial Sem Ícones (barra vertical 2px) ────────────────────────────
function renderS3() {
  const found = searchList();
  const groups = ["Visual", "Superfícies", "Compositor", "Sistema"];
  return `
    <aside class="sb editorial">
      <div style="display:flex;flex-direction:column;gap:12px;flex:1;min-height:0">
        <div class="sb-brand" style="padding:0"><strong>Zenith</strong><span>Ateliê do sistema</span></div>
        <div class="sb-search underline">
          <input id="sb-search" placeholder="Filtrar..." value="${escapeAttr(state.query)}" />
        </div>
        <div class="sb-scroll">
          ${found
            ? found.map((i) => renderItem(i, "editorial-item", true)).join("")
            : groups.map((g) => `
                <div class="sb-group-title" style="padding-left:0"><span>${g}</span></div>
                ${GENERAL.filter((i) => i.group === g).map((i) => renderItem(i, "editorial-item", true)).join("")}
              `).join("") + `
              <div class="sb-group-title clickable" style="padding-left:0" data-toggle-widgets="1">
                <span>Widgets (${WIDGETS.length})</span>
                <span>${state.widgetsOpen ? "−" : "+"}</span>
              </div>
              ${state.widgetsOpen ? WIDGETS.map((w) => renderItem(w, "editorial-item", true)).join("") : ""}
            `
          }
        </div>
      </div>
      ${renderFooter()}
    </aside>`;
}

// ── 04: Rail de 4 Domínios + Sublista Focada ─────────────────────────────────
function renderS4() {
  const found = searchList();
  const domItems = state.domain === "barra"
    ? [GENERAL.find((g) => g.id === "bar"), ...WIDGETS]
    : GENERAL.filter((g) => g.domain === state.domain);
  const domObj = DOMAINS.find((d) => d.id === state.domain);
  return `
    <aside class="sb-dual">
      <nav class="sb-rail-icons">
        <div style="font-family:var(--font-display);font-size:15px;font-weight:500;margin-bottom:6px;color:var(--accent)">Z</div>
        ${DOMAINS.map((d) => `
          <button class="rail-btn ${state.domain === d.id ? "active" : ""}" data-domain="${d.id}" title="${d.label}">
            <div>${d.icon}</div>
            <span>${d.label}</span>
          </button>`).join("")}
      </nav>
      <div class="sb-sublist">
        <div style="display:flex;flex-direction:column;gap:8px;flex:1;min-height:0">
          <div style="padding:2px 6px">
            <div style="font-family:var(--font-display);font-size:15px;font-weight:500">${domObj.label}</div>
            <div style="font-size:10px;color:var(--muted)">${domItems.length} páginas</div>
          </div>
          <div class="sb-search">
            <input id="sb-search" placeholder="Buscar..." value="${escapeAttr(state.query)}" />
          </div>
          <div class="sb-scroll">
            ${(found || domItems).map((i) => renderItem(i, "", true)).join("")}
          </div>
        </div>
        ${renderFooter()}
      </div>
    </aside>`;
}

// ── 05: Folha Flutuante + Chips de Widgets ───────────────────────────────────
function renderS5() {
  const found = searchList();
  return `
    <div class="sb-float-wrap">
      <aside class="sb floating">
        <div style="display:flex;flex-direction:column;gap:8px;flex:1;min-height:0">
          <div class="sb-brand"><strong>Zenith</strong><span>Ateliê do sistema</span></div>
          <div class="sb-search underline">
            <span style="font-family:var(--font-mono);font-size:10px;color:var(--muted)">/</span>
            <input id="sb-search" placeholder="Buscar ajuste..." value="${escapeAttr(state.query)}" />
          </div>
          <div class="sb-scroll">
            ${found
              ? found.map((i) => renderItem(i)).join("")
              : GENERAL.map((i) => renderItem(i)).join("") + `
                <div class="sb-group-title"><span>Widgets da barra</span></div>
                <div class="sb-widget-grid">
                  ${WIDGETS.map((w) => `<button class="sb-chip-w ${state.activeId === w.id ? "active" : ""}" data-pick="${w.id}">${w.label}</button>`).join("")}
                </div>`
            }
          </div>
        </div>
        ${renderFooter()}
      </aside>
    </div>`;
}

// ── Área direita (igual nas 5 para comparação justa) ─────────────────────────
function renderContent() {
  const active = allItems().find((i) => i.id === state.activeId) || GENERAL[0];
  return `
    <section class="content">
      <div class="content-top">
        <span>Zenith › <strong style="color:var(--ink)">${active.label}</strong></span>
        <span style="cursor:pointer">×</span>
      </div>
      <div class="content-head">
        <h1>${active.label}</h1>
        <p>Ajustes aplicados ao vivo em toda a interface com adaptação automática ao Matugen.</p>
      </div>

      <div class="sec-line"></div>
      <div>
        <div class="sec-title">Modo e Paleta</div>
        <div class="sec-sub">Escolha direta sem caixas pesadas — pílulas orgânicas no tamanho do texto.</div>
      </div>
      <div class="chips-row">
        <button class="chip-btn ${state.modeChip === "dark" ? "active" : ""}" data-mchip="dark">Escuro</button>
        <button class="chip-btn ${state.modeChip === "light" ? "active" : ""}" data-mchip="light">Claro</button>
      </div>

      <div class="sec-line"></div>
      <div>
        <div class="sec-title">Comportamento &amp; Eficiência</div>
        <div class="sec-sub">Controles em 2 colunas fluidas com switches orgânicos.</div>
      </div>
      <div class="two-col">
        <div class="opt-row">
          <div><div class="opt-name">Desfoque Kawase (Blur)</div><div class="opt-hint">Efeito translúcido nos overlays</div></div>
          <button class="pill-toggle" data-t="blur" data-on="${state.toggles.blur}"></button>
        </div>
        <div class="opt-row">
          <div><div class="opt-name">Taxa variável (VFR)</div><div class="opt-hint">Economiza CPU/bateria em repouso</div></div>
          <button class="pill-toggle" data-t="vfr" data-on="${state.toggles.vfr}"></button>
        </div>
        <div class="opt-row">
          <div><div class="opt-name">Animações do compositor</div><div class="opt-hint">Molas suaves ao abrir janelas</div></div>
          <button class="pill-toggle" data-t="anims" data-on="${state.toggles.anims}"></button>
        </div>
        <div class="opt-row">
          <div><div class="opt-name">Mostrar dock na base</div><div class="opt-hint">Superfície layer-shell com ampliação</div></div>
          <button class="pill-toggle" data-t="dock" data-on="${state.toggles.dock}"></button>
        </div>
      </div>
    </section>`;
}

function render() {
  document.documentElement.dataset.sidebar = state.ver;
  document.documentElement.dataset.mode = state.mode;
  document.documentElement.dataset.matugen = state.matugen;
  document.documentElement.dataset.viewport = state.viewport;

  const activeEl = document.activeElement && document.activeElement.id;
  const selStart = activeEl === "sb-search" ? document.activeElement.selectionStart : null;

  let sidebar = "";
  if (state.ver === "s1-grouped") sidebar = renderS1();
  else if (state.ver === "s2-tabs") sidebar = renderS2();
  else if (state.ver === "s3-editorial") sidebar = renderS3();
  else if (state.ver === "s4-rail") sidebar = renderS4();
  else sidebar = renderS5();

  document.getElementById("zenith-window").innerHTML = sidebar + renderContent();

  if (activeEl === "sb-search") {
    const inp = document.getElementById("sb-search");
    if (inp) { inp.focus(); if (selStart !== null) inp.setSelectionRange(selStart, selStart); }
  }
}

document.getElementById("zenith-window").addEventListener("click", (e) => {
  const pick = e.target.closest("[data-pick]");
  if (pick) { state.activeId = pick.dataset.pick; render(); return; }

  const tw = e.target.closest("[data-toggle-widgets]");
  if (tw) { state.widgetsOpen = !state.widgetsOpen; render(); return; }

  const st = e.target.closest("[data-sbtab]");
  if (st) { state.sbTab = st.dataset.sbtab; render(); return; }

  const dm = e.target.closest("[data-domain]");
  if (dm) { state.domain = dm.dataset.domain; render(); return; }

  const tg = e.target.closest("[data-t]");
  if (tg) { const k = tg.dataset.t; state.toggles[k] = !state.toggles[k]; render(); return; }

  const mc = e.target.closest("[data-mchip]");
  if (mc) { state.modeChip = mc.dataset.mchip; render(); return; }
});

document.getElementById("zenith-window").addEventListener("input", (e) => {
  if (e.target.id === "sb-search") { state.query = e.target.value; render(); }
});

document.querySelectorAll(".ver-btn").forEach((b) => {
  b.addEventListener("click", () => {
    document.querySelectorAll(".ver-btn").forEach((x) => x.classList.remove("active"));
    b.classList.add("active");
    state.ver = b.dataset.ver;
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

render();
