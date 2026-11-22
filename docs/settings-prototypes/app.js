// Zenith-Shell — Rodada 2: Atelier × Meridian × Zenith Forge (Lore Terraria)
// Todas as 5 direções usam apenas Flexbox, Box, Text, Slider, Switch e Hairlines (100% Luau).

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
  { key: "appearance.palette", cat: "visual", label: "Paleta de cores", hint: "Matugen segue seu papel de parede; Catppuccin mantém tema fixo", type: "enum", options: [["matugen", "Matugen"], ["catppuccin", "Catppuccin"]] },
  { key: "appearance.uiScale", cat: "visual", label: "Escala da interface", hint: "Proporção das superfícies em 1366×768", type: "range", min: 0.8, max: 1.4, step: 0.05, unit: "×" },
  { key: "bar.format_preset", cat: "barra", label: "Formato da barra", hint: "Geometria base e agrupamento das ilhas", type: "enum", options: [["quickshell", "Quickshell"], ["floating", "Flutuante"], ["island", "Cápsula"], ["notch_hugger", "Notch"], ["continuous", "Contínua"]] },
  { key: "bar.position", cat: "barra", label: "Posição na tela", hint: "Overlays acompanham automaticamente", type: "enum", options: [["top", "Topo"], ["bottom", "Base"]] },
  { key: "bar.geometry.height", cat: "barra", label: "Altura da barra", hint: "Espessura em pixels lógicos", type: "range", min: 24, max: 44, step: 2, unit: " px" },
  { key: "bar.autoHide", cat: "barra", label: "Ocultar barra automaticamente", hint: "Recolhe quando uma janela encosta na borda", type: "bool" },
  { key: "dock.enabled", cat: "superficies", label: "Mostrar dock", hint: "Superfície layer-shell com apps fixados e abertos", type: "bool" },
  { key: "dock.position", cat: "superficies", label: "Borda do dock", hint: "Ancoragem da superfície do dock", type: "enum", options: [["bottom", "Base"], ["left", "Esquerda"], ["right", "Direita"]] },
  { key: "dock.magnification", cat: "superficies", label: "Ampliação sob o cursor", hint: "Curva gaussiana nativa no engine", type: "bool" },
  { key: "hyprland.general.gaps_in", cat: "hyprland", hypr: "general:gaps_in", label: "Gaps internos", hint: "Respiro entre janelas em tile", type: "range", min: 0, max: 24, step: 1, unit: " px" },
  { key: "hyprland.general.gaps_out", cat: "hyprland", hypr: "general:gaps_out", label: "Gaps externos", hint: "Margem até as bordas do monitor", type: "range", min: 0, max: 32, step: 2, unit: " px" },
  { key: "hyprland.general.border_size", cat: "hyprland", hypr: "general:border_size", label: "Espessura da borda", hint: "Contorno de foco das janelas", type: "range", min: 0, max: 6, step: 1, unit: " px" },
  { key: "hyprland.general.layout", cat: "hyprland", hypr: "general:layout", label: "Algoritmo de tiling", hint: "Aplicado ao vivo via hl.config", type: "enum", options: [["dwindle", "Dwindle"], ["master", "Master"]] },
  { key: "hyprland.decoration.rounding", cat: "hyprland", hypr: "decoration:rounding", label: "Arredondamento", hint: "Raio dos cantos de todas as janelas", type: "range", min: 0, max: 24, step: 1, unit: " px" },
  { key: "hyprland.decoration.blur.enabled", cat: "hyprland", hypr: "decoration:blur:enabled", label: "Desfoque (Kawase Blur)", hint: "Desligar economiza GPU em notebooks", type: "bool" },
  { key: "hyprland.decoration.blur.size", cat: "hyprland", hypr: "decoration:blur:size", label: "Raio do blur", hint: "Intensidade do desfoque nos overlays", type: "range", min: 1, max: 14, step: 1, unit: " px" },
  { key: "hyprland.animations.enabled", cat: "hyprland", hypr: "animations:enabled", label: "Animações do compositor", hint: "Desligue para resposta instantânea", type: "bool" },
  { key: "hyprland.misc.vfr", cat: "hyprland", hypr: "misc:vfr", label: "Taxa variável (VFR)", hint: "Reduz quadros quando a tela está estática", type: "bool" },
];

const CATEGORIES = [
  { id: "hyprland", deg: "00°", blade: "var(--blade-1)", shard: "Lâmina I · Compositor", name: "Hyprland", subtitle: "Geometria de janelas, blur e desempenho aplicados ao vivo." },
  { id: "barra", deg: "01°", blade: "var(--blade-2)", shard: "Lâmina II · Horizonte", name: "Barra", subtitle: "Formato, altura, posição e ritmo visual das ilhas." },
  { id: "visual", deg: "02°", blade: "var(--blade-3)", shard: "Lâmina III · Tinta", name: "Aparência", subtitle: "Paleta derivada do papel de parede e proporção tipográfica." },
  { id: "superficies", deg: "03°", blade: "var(--blade-4)", shard: "Lâmina IV · Órbita", name: "Superfícies", subtitle: "Dock, overlays e comportamento sob o ponteiro." },
];

const MANIFESTOS = {
  "v1-atelier": {
    code: "01",
    title: "Washi Atelier (Base)",
    desc: "Sua base editorial aprovada: superfícies quentes (sumi/washi), títulos leves, muito espaço negativo e controles discretos que descansam os olhos.",
    refs: "Muji, editorial japonês, Arc Browser, papelaria artesanal.",
    luau: [
      "Fundo quente com Theme.mix(background, accent, 0.03)",
      "Sidebar limpa sem caixas — só texto + ponto de modificação",
      "Separação exclusivamente por fios de cabelo (height = 1) e respiro",
    ],
    fit: "Máxima calma visual e simplicidade absoluta sem painel lateral de código.",
  },
  "v2-meridian": {
    code: "02",
    title: "Zenith Meridian (Base)",
    desc: "Sua base autoral aprovada: obsidiana + ouro fosco, navegação superior tipo bússola (00°..03°) e espelho ao vivo mostrando os tiles e o Lua gerado.",
    refs: "Horologia suíça, instrumentos astronômicos, visores Leica.",
    luau: [
      "Header horizontal de graus libera largura para 2 colunas",
      "Espelho ao vivo desenhado com Box usando gaps/rounding reais do Store",
      "Bloco de código gerado direto de HyprApply.pending_entries()",
    ],
    fit: "Visual mais técnico/preciso com feedback imediato ao ajustar Hyprland e Barra.",
  },
  "v3-fusion": {
    code: "03",
    title: "Atelier Meridian (Fusão 50/50)",
    desc: "Une o calor orgânico e a tipografia editorial do Atelier com a assinatura autoral (⌖ ZENITH, graus 00°..03°) e o Espelho Vivo emoldurado como uma prancha do Meridian.",
    refs: "Fusão direta: Washi Atelier + Zenith Meridian.",
    luau: [
      "Mesmo layout 2 colunas do Meridian, mas sem caixas pesadas ao redor das opções",
      "Paleta quente (sumi/areia/ouro suave) adaptável automaticamente ao Matugen",
      "Prancha lateral direita com prévia da barra + simulação de tiles + overrides Lua",
    ],
    fit: "O equilíbrio mais natural entre beleza humana/orgânica e a identidade autoral do Zenith.",
  },
  "v4-forge": {
    code: "04",
    title: "Zenith Forge (Lore Terraria)",
    desc: "Inspirada diretamente na espada Zenith do Terraria — o artefato final forjado pela convergência de todas as lâminas conquistadas. Cada módulo do seu desktop (Hyprland, Barra, Aparência, Superfícies) é uma 'lâmina' com micro-gema própria que converge no artefato final.",
    refs: "Espada Zenith (Terraria) + relojoaria de precisão + acabamento editorial do Atelier.",
    luau: [
      "Barra superior de Convergência mostrando os módulos ativos como fragmentos",
      "Sidebar limpa do Atelier com micro-losangos coloridos sutis por domínio",
      "Rodapé de Forja com contagem real de overrides e botão 'Forjar / Salvar Lua'",
    ],
    fit: "Carregar a história pessoal de por que você escolheu o nome Zenith de forma sutil, adulta e elegante (sem virar tema gamer caricato).",
  },
  "v5-codex": {
    code: "05",
    title: "Nocturne Codex (Otimizado 1366×768)",
    desc: "Variação editorial noturna de Atelier + Meridian feita sob medida para sua tela 1366×768: sem sidebar fixa nem coluna direita apertando os controles — o Espelho Vivo vira uma faixa horizontal panorâmica no topo e as opções fluem em 2 colunas limpas como um caderno de astronomia.",
    refs: "Cadernos celestes, livros tipográficos, Atelier + Meridian em largura total.",
    luau: [
      "100% da largura aproveitada em 860×556 (zero aperto em 1366×768)",
      "Busca integrada em linha fina no topo + abas com sublinhado dourado",
      "Faixa panorâmica superior combinando miniatura de tiles + snippet Lua",
    ],
    fit: "O melhor aproveitamento de tela em notebook 1366×768 mantendo a alma editorial + espelho vivo.",
  },
};

const state = {
  ver: "v3-fusion",
  mode: "dark",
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

function modifiedKeys() {
  return Object.keys(DEFAULTS).filter((k) => state.values[k] !== DEFAULTS[k]);
}

function formatVal(item, v) {
  if (item.type === "bool") return v ? "ON" : "OFF";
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
      (i.label + " " + i.hint + " " + i.key + " " + (i.hypr || "")).toLowerCase().includes(q)
    );
  }
  return CATALOG.filter((i) => i.cat === catId);
}

function generateLuaPreview() {
  const lines = [];
  for (const item of CATALOG) {
    if (!item.hypr) continue;
    const v = state.values[item.key];
    if (v === DEFAULTS[item.key]) continue;
    const parts = item.hypr.split(":");
    let rhs = typeof v === "string" ? `"${v}"` : String(v);
    for (let i = parts.length - 1; i >= 0; i--) rhs = `{ ${parts[i]} = ${rhs} }`;
    lines.push(`hl.config(${rhs})`);
  }
  if (!lines.length) return "-- Nenhum override pendente.\n-- Ajuste qualquer opção para gerar Lua.";
  return "-- ~/.config/hypr/zenith-overrides.lua\n" + lines.join("\n");
}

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
      <div class="mini-bar-group"><span class="mini-pill">20:48 · Dom</span></div>
      <div class="mini-bar-group">
        <span class="mini-pill">${state.values["hyprland.decoration.blur.enabled"] ? "BLUR" : "RAW"}</span>
      </div>
    </div>`;
}

function renderScreenSim(compact = false) {
  const gap = state.values["hyprland.general.gaps_in"];
  const pad = state.values["hyprland.general.gaps_out"];
  const rad = state.values["hyprland.decoration.rounding"];
  const bw = state.values["hyprland.general.border_size"];
  return `
    <div class="screen-sim" style="padding:${Math.max(4, Math.round(pad / 2))}px;${compact ? "min-height:92px;flex:1" : ""}">
      ${renderMiniBar()}
      <div class="wm-tiles" style="gap:${Math.max(2, gap)}px">
        <div class="wm-tile" style="border-radius:${Math.round(rad * 0.7)}px;border-width:${bw}px">foot</div>
        <div class="wm-tile" style="border-radius:${Math.round(rad * 0.7)}px;border-width:${bw}px;opacity:0.65">yazi</div>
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

// ── 01: Washi Atelier ────────────────────────────────────────────────────────
function renderAtelier() {
  const mods = modifiedKeys();
  const items = filteredItems(state.cat);
  const catObj = CATEGORIES.find((c) => c.id === state.cat);
  return `
    <div class="atelier-shell">
      <aside class="atelier-rail">
        <div>
          <div class="atelier-brand">
            <strong>Zenith</strong>
            <span>Ateliê do sistema</span>
          </div>
          <nav class="atelier-nav">
            ${CATEGORIES.map((c) => {
              const hasMod = CATALOG.some((i) => i.cat === c.id && state.values[i.key] !== DEFAULTS[i.key]);
              return `<button class="${state.cat === c.id ? "active" : ""}" data-cat="${c.id}"><span>${c.name}</span>${hasMod ? '<span style="width:5px;height:5px;border-radius:99px;background:var(--accent)"></span>' : ""}</button>`;
            }).join("")}
          </nav>
        </div>
        <div style="display:flex;flex-direction:column;gap:8px;padding-top:14px;border-top:1px solid var(--line)">
          <span style="font-size:11.5px;color:var(--muted)">${mods.length ? `${mods.length} ajustes feitos` : "Tudo no padrão"}</span>
          <div style="display:flex;gap:6px">
            <button class="action-btn" data-act="undo">Desfazer</button>
            <button class="action-btn primary" style="flex:1" data-act="save">Salvar</button>
          </div>
        </div>
      </aside>
      <section class="atelier-content">
        <div class="atelier-head">
          <h1>${catObj.name}</h1>
          <p>${catObj.subtitle}</p>
        </div>
        <div style="padding:14px 16px;border-radius:12px;background:var(--surface);display:flex;flex-direction:column;gap:10px">
          <div style="display:flex;justify-content:space-between;font-size:11px;color:var(--muted)">
            <span>Prévia viva da barra</span>
            <span>${state.values["bar.format_preset"]} · ${state.values["bar.geometry.height"]}px</span>
          </div>
          ${renderMiniBar()}
        </div>
        <div>
          ${items.map((item) => `
            <div class="atelier-row">
              <div>
                <div style="font-size:13.5px">${item.label}</div>
                <div style="font-size:12px;color:var(--muted);margin-top:2px">${item.hint}</div>
              </div>
              ${renderControl(item)}
            </div>`).join("")}
        </div>
      </section>
    </div>`;
}

// ── 02: Zenith Meridian ──────────────────────────────────────────────────────
function renderMeridian() {
  const items = filteredItems(state.cat);
  return `
    <div class="meridian-shell">
      <header class="meridian-top">
        <div class="meridian-mark">
          <span style="color:var(--accent);font-size:14px">⌖</span>
          <span>ZENITH MERIDIAN</span>
        </div>
        <nav class="meridian-tabs">
          ${CATEGORIES.map((c) => `
            <button class="${state.cat === c.id ? "active" : ""}" data-cat="${c.id}">
              <span style="font-size:9.5px;color:var(--accent)">${c.deg}</span>
              <span>${c.name.toUpperCase()}</span>
            </button>`).join("")}
        </nav>
        <button class="action-btn" data-act="undo">UNDO</button>
      </header>
      <div class="meridian-split">
        <section class="meridian-controls">
          <div style="border:1px solid var(--line);border-radius:8px;padding:14px 16px;background:var(--surface)">
            <div class="mirror-kicker" style="margin-bottom:10px">
              <span>+ PARÂMETROS ATIVOS</span><span>${items.length} ITENS</span>
            </div>
            ${items.map((item) => `
              <div style="display:flex;align-items:center;justify-content:space-between;gap:14px;padding:10px 0;border-top:1px solid var(--line)">
                <div>
                  <div style="font-size:12.5px;font-weight:500">${item.label}</div>
                  <div style="font-size:11px;color:var(--muted)">${item.hint}</div>
                </div>
                ${renderControl(item)}
              </div>`).join("")}
          </div>
        </section>
        <aside class="meridian-mirror">
          <div class="mirror-kicker"><span>ESPELHO AO VIVO</span><span>1366×768</span></div>
          ${renderScreenSim()}
          <div class="mirror-kicker"><span>ZENITH-OVERRIDES.LUA</span><span>${modifiedKeys().length} Δ</span></div>
          <pre class="lua-box">${escapeHtml(generateLuaPreview())}</pre>
          <button class="action-btn primary" data-act="save">Gravar overrides Lua</button>
        </aside>
      </div>
    </div>`;
}

// ── 03: Atelier Meridian (Fusão 50/50) ───────────────────────────────────────
function renderFusion() {
  const mods = modifiedKeys();
  const items = filteredItems(state.cat);
  const catObj = CATEGORIES.find((c) => c.id === state.cat);
  return `
    <div class="fusion-shell">
      <header class="fusion-header">
        <div class="fusion-brand">
          <strong>Zenith</strong>
          <span>⌖ MERIDIAN</span>
        </div>
        <nav class="fusion-tabs">
          ${CATEGORIES.map((c) => `
            <button class="${state.cat === c.id ? "active" : ""}" data-cat="${c.id}">
              <span class="deg">${c.deg}</span>
              <span>${c.name}</span>
            </button>`).join("")}
        </nav>
        <div style="display:flex;gap:6px">
          <button class="action-btn" data-act="undo">Desfazer</button>
          <button class="action-btn primary" data-act="save">Salvar</button>
        </div>
      </header>
      <div class="fusion-body">
        <section class="fusion-main">
          <div class="atelier-head">
            <h1>${catObj.name}</h1>
            <p>${catObj.subtitle}</p>
          </div>
          <div>
            ${items.map((item) => `
              <div class="atelier-row">
                <div>
                  <div style="font-size:13.5px">${item.label}</div>
                  <div style="font-size:11.5px;color:var(--muted);margin-top:2px">${item.hint}</div>
                </div>
                ${renderControl(item)}
              </div>`).join("")}
          </div>
        </section>
        <aside class="fusion-aside">
          <div class="mirror-kicker"><span>PRANCHA VIVA</span><span>${catObj.deg}</span></div>
          <div class="fusion-plate">
            ${renderScreenSim()}
          </div>
          <div class="mirror-kicker"><span>OVERRIDES LUA</span><span>${mods.length} ${mods.length === 1 ? "ajuste" : "ajustes"}</span></div>
          <pre class="lua-box">${escapeHtml(generateLuaPreview())}</pre>
        </aside>
      </div>
    </div>`;
}

// ── 04: Zenith Forge (Lore Terraria — Convergência das Lâminas) ──────────────
function renderForge() {
  const mods = modifiedKeys();
  const items = filteredItems(state.cat);
  const catObj = CATEGORIES.find((c) => c.id === state.cat);
  return `
    <div class="forge-shell">
      <header class="forge-convergence">
        <div class="forge-title">
          <span style="color:var(--accent);font-size:13px">✦</span>
          <strong>Zenith</strong>
          <span>CONVERGÊNCIA DE 4 LÂMINAS</span>
        </div>
        <div class="forge-shards">
          ${CATEGORIES.map((c) => `
            <button class="forge-shard ${state.cat === c.id ? "active" : ""}" data-cat="${c.id}">
              <span class="blade-gem" style="background:${c.blade}"></span>
              <span>${c.name}</span>
            </button>`).join("")}
        </div>
      </header>
      <div class="forge-body">
        <aside class="forge-rail">
          ${CATEGORIES.map((c) => {
            const count = CATALOG.filter((i) => i.cat === c.id && state.values[i.key] !== DEFAULTS[i.key]).length;
            return `
              <button class="forge-blade-btn ${state.cat === c.id ? "active" : ""}" data-cat="${c.id}">
                <span class="blade-gem" style="background:${c.blade}"></span>
                <div style="flex:1;min-width:0">
                  <div style="font-size:13px;font-weight:500">${c.name}</div>
                  <div style="font-family:var(--font-mono);font-size:9.5px;color:var(--muted)">${c.shard}</div>
                </div>
                ${count ? `<span style="font-family:var(--font-mono);font-size:10px;color:var(--accent)">+${count}</span>` : ""}
              </button>`;
          }).join("")}
          <div style="margin-top:auto;padding-top:14px;border-top:1px solid var(--line);display:flex;flex-direction:column;gap:8px">
            <div class="mirror-kicker"><span>ESPELHO DA FORJA</span></div>
            ${renderScreenSim(true)}
          </div>
        </aside>
        <section class="forge-main">
          <div style="display:flex;align-items:center;gap:12px">
            <span class="blade-gem" style="width:11px;height:11px;background:${catObj.blade}"></span>
            <div>
              <h1 style="font-family:var(--font-serif);font-size:26px;font-weight:400">${catObj.name}</h1>
              <p style="font-size:12.5px;color:var(--muted)">${catObj.subtitle}</p>
            </div>
          </div>
          <div>
            ${items.map((item) => `
              <div class="atelier-row">
                <div>
                  <div style="font-size:13.5px">${item.label}</div>
                  <div style="font-size:11.5px;color:var(--muted);margin-top:2px">${item.hint}</div>
                </div>
                ${renderControl(item)}
              </div>`).join("")}
          </div>
          <pre class="lua-box">${escapeHtml(generateLuaPreview())}</pre>
        </section>
      </div>
      <footer class="forge-footer">
        <span>ARTEFATO ZENITH · HYPRLAND 0.57.2 · 21.4 MB SHM · ${mods.length} OVERRIDES</span>
        <div style="display:flex;gap:8px">
          <button class="action-btn" data-act="undo">Desfazer</button>
          <button class="action-btn primary" data-act="save">Forjar zenith-overrides.lua</button>
        </div>
      </footer>
    </div>`;
}

// ── 05: Nocturne Codex (Editorial + Espelho Panorâmico para 1366×768) ────────
function renderCodex() {
  const mods = modifiedKeys();
  const items = filteredItems(state.cat);
  return `
    <div class="codex-shell">
      <header class="codex-top">
        <div class="codex-bar">
          <div class="codex-title">
            <strong>Zenith</strong>
            <span>⌖ CODEX · 1366×768</span>
          </div>
          <div class="codex-search">
            <span style="font-family:var(--font-mono);font-size:11px;color:var(--muted)">/</span>
            <input id="proto-search" placeholder="Buscar qualquer ajuste..." value="${escapeAttr(state.query)}" />
          </div>
        </div>
        <div class="codex-ribbon">
          <nav class="codex-nav">
            ${CATEGORIES.map((c) => `
              <button class="${state.cat === c.id && !state.query ? "active" : ""}" data-cat="${c.id}">
                <span style="font-family:var(--font-mono);font-size:10px;color:var(--accent)">${c.deg}</span>
                <span>${c.name}</span>
              </button>`).join("")}
          </nav>
          <div style="display:flex;align-items:center;gap:8px">
            <span style="font-family:var(--font-mono);font-size:10.5px;color:var(--muted)">${mods.length} Δ</span>
            <button class="action-btn" data-act="undo">Desfazer</button>
            <button class="action-btn primary" data-act="save">Salvar Lua</button>
          </div>
        </div>
      </header>
      <section class="codex-body">
        <div class="codex-preview-strip">
          ${renderScreenSim(true)}
          <pre class="lua-box" style="flex:1;max-height:110px">${escapeHtml(generateLuaPreview())}</pre>
        </div>
        <div class="codex-columns">
          ${items.map((item) => `
            <div class="codex-item">
              <div style="min-width:0;flex:1">
                <div style="font-size:13px">${item.label}</div>
                <div style="font-size:11.5px;color:var(--muted);margin-top:2px">${item.hint}</div>
              </div>
              ${renderControl(item)}
            </div>`).join("")}
        </div>
      </section>
    </div>`;
}

function escapeHtml(s) { return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
function escapeAttr(s) { return escapeHtml(s).replace(/"/g, "&quot;"); }

function updateManifesto() {
  const m = MANIFESTOS[state.ver];
  document.getElementById("manifesto-code").textContent = m.code;
  document.getElementById("manifesto-title").textContent = m.title;
  document.getElementById("manifesto-desc").textContent = m.desc;
  document.getElementById("manifesto-refs").textContent = m.refs;
  document.getElementById("manifesto-fit").textContent = m.fit;
  document.getElementById("manifesto-luau").innerHTML = m.luau.map((l) => `<li>${escapeHtml(l)}</li>`).join("");
}

function render() {
  document.documentElement.dataset.theme = state.ver;
  document.documentElement.dataset.mode = state.mode;
  document.documentElement.dataset.viewport = state.viewport;

  const win = document.getElementById("zenith-window");
  const activeId = document.activeElement && document.activeElement.id;
  const selStart = activeId === "proto-search" ? document.activeElement.selectionStart : null;

  if (state.ver === "v1-atelier") win.innerHTML = renderAtelier();
  else if (state.ver === "v2-meridian") win.innerHTML = renderMeridian();
  else if (state.ver === "v3-fusion") win.innerHTML = renderFusion();
  else if (state.ver === "v4-forge") win.innerHTML = renderForge();
  else win.innerHTML = renderCodex();

  updateManifesto();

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

document.getElementById("btn-notes").addEventListener("click", () => {
  document.getElementById("manifesto-drawer").classList.toggle("hidden");
});
document.getElementById("manifesto-close").addEventListener("click", () => {
  document.getElementById("manifesto-drawer").classList.add("hidden");
});

window.addEventListener("keydown", (e) => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "z") { e.preventDefault(); undo(); }
  else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "f") {
    const inp = document.getElementById("proto-search");
    if (inp) { e.preventDefault(); inp.focus(); }
  }
});

render();
