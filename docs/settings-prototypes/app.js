// Zenith-Shell — 5 Direções Autorais de Design (Estado Reativo Compartilhado)
// Todas as interações aqui são 100% mapeáveis para Box/Text/Slider/Switch em Luau.

const DEFAULTS = {
  // Aparência
  "appearance.palette": "matugen",
  "appearance.uiScale": 1.0,
  "appearance.darkMode": true,
  // Barra
  "bar.format_preset": "quickshell",
  "bar.position": "top",
  "bar.geometry.height": 32,
  "bar.autoHide": false,
  // Dock
  "dock.enabled": false,
  "dock.position": "bottom",
  "dock.magnification": true,
  // Hyprland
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
  { key: "appearance.palette", cat: "visual", label: "Paleta de cores", hint: "Matugen segue seu papel de parede; Catppuccin usa tema fixo", type: "enum", options: [["matugen", "Matugen"], ["catppuccin", "Catppuccin"]] },
  { key: "appearance.uiScale", cat: "visual", label: "Escala da interface", hint: "Amplia superfícies mantendo 1366×768 nítido", type: "range", min: 0.8, max: 1.4, step: 0.05, unit: "×" },
  { key: "bar.format_preset", cat: "barra", label: "Formato da barra", hint: "Define a geometria base e o agrupamento das ilhas", type: "enum", options: [["quickshell", "Quickshell"], ["floating", "Flutuante"], ["island", "Cápsula"], ["notch_hugger", "Notch"], ["continuous", "Contínua"]] },
  { key: "bar.position", cat: "barra", label: "Posição na tela", hint: "Overlays acompanham automaticamente", type: "enum", options: [["top", "Topo"], ["bottom", "Base"]] },
  { key: "bar.geometry.height", cat: "barra", label: "Altura da barra", hint: "Espessura em pixels lógicos", type: "range", min: 24, max: 44, step: 2, unit: " px" },
  { key: "bar.autoHide", cat: "barra", label: "Ocultar barra automaticamente", hint: "Recolhe quando uma janela encosta na borda", type: "bool" },
  { key: "dock.enabled", cat: "superficies", label: "Mostrar dock", hint: "Superfície layer-shell com apps fixados e abertos", type: "bool" },
  { key: "dock.position", cat: "superficies", label: "Borda do dock", hint: "Ancoragem da superfície do dock", type: "enum", options: [["bottom", "Base"], ["left", "Esquerda"], ["right", "Direita"]] },
  { key: "dock.magnification", cat: "superficies", label: "Ampliação sob o cursor", hint: "Curva gaussiana nativa no engine", type: "bool" },
  { key: "hyprland.general.gaps_in", cat: "hyprland", hypr: "general:gaps_in", label: "Gaps internos", hint: "Espaço entre janelas em tile", type: "range", min: 0, max: 24, step: 1, unit: " px" },
  { key: "hyprland.general.gaps_out", cat: "hyprland", hypr: "general:gaps_out", label: "Gaps externos", hint: "Margem entre janelas e borda do monitor", type: "range", min: 0, max: 32, step: 2, unit: " px" },
  { key: "hyprland.general.border_size", cat: "hyprland", hypr: "general:border_size", label: "Espessura da borda", hint: "Contorno de foco das janelas", type: "range", min: 0, max: 6, step: 1, unit: " px" },
  { key: "hyprland.general.layout", cat: "hyprland", hypr: "general:layout", label: "Algoritmo de tiling", hint: "Aplicado ao vivo via hl.config", type: "enum", options: [["dwindle", "Dwindle"], ["master", "Master"]] },
  { key: "hyprland.decoration.rounding", cat: "hyprland", hypr: "decoration:rounding", label: "Arredondamento", hint: "Raio dos cantos de todas as janelas", type: "range", min: 0, max: 24, step: 1, unit: " px" },
  { key: "hyprland.decoration.blur.enabled", cat: "hyprland", hypr: "decoration:blur:enabled", label: "Desfoque (Kawase Blur)", hint: "Desligar economiza GPU em notebooks", type: "bool" },
  { key: "hyprland.decoration.blur.size", cat: "hyprland", hypr: "decoration:blur:size", label: "Raio do blur", hint: "Intensidade do desfoque nos overlays", type: "range", min: 1, max: 14, step: 1, unit: " px" },
  { key: "hyprland.animations.enabled", cat: "hyprland", hypr: "animations:enabled", label: "Animações do compositor", hint: "Desligue para resposta instantânea (Modo Jogo)", type: "bool" },
  { key: "hyprland.misc.vfr", cat: "hyprland", hypr: "misc:vfr", label: "Taxa variável (VFR)", hint: "Reduz quadros quando a tela está estática", type: "bool" },
];

const CATEGORIES = [
  { id: "hyprland", num: "01", deg: "00°", icon: "◈", name: "Hyprland", subtitle: "Compositor, geometria de janelas e desempenho ao vivo." },
  { id: "barra", num: "02", deg: "01°", icon: "▬", name: "Barra", subtitle: "Formato, altura, posição e ritmo visual das ilhas." },
  { id: "visual", num: "03", deg: "02°", icon: "◐", name: "Aparência", subtitle: "Paleta derivada do wallpaper e escala tipográfica." },
  { id: "superficies", num: "04", deg: "03°", icon: "◫", name: "Dock & Superfícies", subtitle: "Superfícies auxiliares e interação sob o ponteiro." },
];

const MANIFESTOS = {
  "v1-braun": {
    code: "01",
    title: "Braun / Field",
    desc: "Trata o Zenith-Shell como um instrumento de precisão em Rust — não um dashboard SaaS. Zero cards dentro de cards, zero gradientes decorativos, divisórias secas de 1px e um único laranja sinalizador (ou acento Matugen) reservado para estado ativo.",
    refs: "Dieter Rams (Braun T3 / ET66), Teenage Engineering (OP-1 Field / TP-7), manuais técnicos suíços.",
    luau: [
      "Box sem sombras, border_radius = 2, border_width = 1 (hairline)",
      "Rocker switch [ON|OFF] = 2 Text dentro de 1 Box com on_click",
      "Fader graduado = Slider nativo com barra vertical fina + Text em Theme.mono",
      "Rodapé de telemetria real ligado aos signals do engine (VmRSS, Hyprland)",
    ],
    fit: "Identidade industrial fortíssima, leitura instantânea em 1366×768 e sensação de hardware físico de alta precisão.",
  },
  "v2-washi": {
    code: "02",
    title: "Washi / Atelier",
    desc: "Orgânico, calmo e humano. Superfícies quentes (papel washi / carvão sumi), muito espaço negativo, títulos com elegância editorial e controles que não gritam. A hierarquia nasce da proporção e da respiração, não de bordas.",
    refs: "Design editorial japonês (Muji), Arc Browser, revistas impressas e papelaria artesanal.",
    luau: [
      "Fundo quente via Theme.mix(background, accent, 0.03)",
      "Sidebar minimalista sem bordas pesadas — só texto + ponto de acento",
      "Separação por linha fina horizontal (height = 1) e padding amplo",
      "Combina perfeitamente com wallpapers fotográficos e Matugen",
    ],
    fit: "Uma interface que descansa os olhos, parece feita à mão por um humano e envelhece sem cansar.",
  },
  "v3-meridian": {
    code: "03",
    title: "Zenith / Meridian",
    desc: "Nasce literalmente do nome ZENITH (astronomia / ponto culminante / horologia suíça). Navegação superior estilo bússola/altímetro (00°..03°) + coluna direita fixa de Espelho Ao Vivo mostrando simulação dos gaps/rounding e o código Lua gerado em tempo real.",
    refs: "Instrumentos astronômicos, relógios mecânicos suíços, visores Leica M, cartas celestes.",
    luau: [
      "Navegação superior libera 100% da largura horizontal para 2 colunas",
      "Espelho ao vivo = Box simulando tiles do Hyprland com gap/border_radius reais do Store",
      "Bloco de código Lua gerado direto por HyprApply.pending_entries()",
      "Assinatura visual única no ecossistema Linux/Wayland",
    ],
    fit: "Marca própria inconfundível ligada ao nome Zenith + feedback visual imediato ao mexer em Hyprland/Barra.",
  },
  "v4-carbon": {
    code: "04",
    title: "Carbon / TUI-Next",
    desc: "Conectado 100% à sua stack real (foot, yazi, btop, Neovim, NixOS). Um inspetor de propriedades estilo Zed/Ghostty onde cada linha mostra a chave real (hyprland.general.gaps_in), atalhos de teclado [1..4] e uma barra de comando/busca no topo.",
    refs: "Zed Editor, Ghostty, Helix, Linear Command Bar, TUI moderno de alta densidade.",
    luau: [
      "Lista densa em 1 linha por opção (scroll_id) — cabe 2× mais opções em 1366×768",
      "TextInput no topo filtrando opções individuais em tempo real",
      "Atalhos [1..4], [/], [u] direto no Keys.on('settings', ...)",
      "Zero desperdício de pixels: eficiência máxima no teclado",
    ],
    fit: "Velocidade pura, teclado-first e transparência total com seu NixOS/Hyprland.",
  },
  "v5-atmos": {
    code: "05",
    title: "Atmos / Sculpted",
    desc: "Tátil e escultural sem cair no clichê roxo de IA. Zero bordas duras — os blocos se separam apenas por degraus sutis de luminância derivados do wallpaper, com rail flutuante de ícones e sliders de bloco inteiro preenchido (você arrasta o próprio botão).",
    refs: "Caelestia Shell, Material You Tonal real, Apple Control Center tátil.",
    luau: [
      "Rail lateral estreito (72px) sobra ~940px pro conteúdo em 1040px",
      "Sliders de bloco cheio = Box com barra interna de largura proporcional em %",
      "Toggles em pílula grande (height = 44) com troca direta para primary/on_primary",
      "Totalmente adaptativo ao Matugen sem precisar de cores hardcoded",
    ],
    fit: "Visual moderno, fluido e tátil de OS dedicado — o mais próximo de Caelestia/Apple com DNA próprio.",
  },
};

const state = {
  ver: "v1-braun",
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

function resetAll() {
  state.values = { ...DEFAULTS };
  state.history = [];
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
    for (let i = parts.length - 1; i >= 0; i--) {
      rhs = `{ ${parts[i]} = ${rhs} }`;
    }
    lines.push(`hl.config(${rhs})`);
  }
  if (!lines.length) return "-- Nenhum override pendente.\n-- Altere qualquer controle ao lado.";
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
      <div class="mini-bar-group">
        <span class="mini-pill">20:42 • Dom 22 Nov</span>
      </div>
      <div class="mini-bar-group">
        <span class="mini-pill">CPU 4%</span>
        <span class="mini-pill">${state.values["hyprland.decoration.blur.enabled"] ? "BLUR" : "RAW"}</span>
      </div>
    </div>
  `;
}

// ── Renderizador V1: BRAUN / FIELD ───────────────────────────────────────────
function renderV1() {
  const mods = modifiedKeys();
  const items = filteredItems(state.cat);
  const catObj = CATEGORIES.find((c) => c.id === state.cat);

  return `
    <div class="v1-shell">
      <div class="v1-top">
        <div class="v1-brand">
          <span class="v1-led"></span>
          <span class="v1-brand-title">ZENITH // SYSTEM INSTRUMENT</span>
          <span class="v1-brand-rev">REV 0.3 · SHM</span>
        </div>
        <div class="v1-search-wrap">
          <span style="font-family:var(--font-mono);font-size:10px;color:var(--muted)">/</span>
          <input id="proto-search" placeholder="FILTRAR PARÂMETRO..." value="${escapeAttr(state.query)}" />
        </div>
      </div>

      <div class="v1-body">
        <aside class="v1-index">
          ${CATEGORIES.map((c) => {
            const count = CATALOG.filter((i) => i.cat === c.id && state.values[i.key] !== DEFAULTS[i.key]).length;
            return `
              <button class="v1-index-item ${state.cat === c.id && !state.query ? "active" : ""}" data-cat="${c.id}">
                <span>${c.num} / ${c.name.toUpperCase()}</span>
                <span class="v1-index-meta">${count > 0 ? "+" + count : "—"}</span>
              </button>
            `;
          }).join("")}
        </aside>

        <section class="v1-main">
          <div class="v1-page-head">
            <h1>${state.query ? `RESULTADOS: "${escapeHtml(state.query)}"` : `${catObj.num} — ${catObj.name}`}</h1>
            <span>${items.length} PARÂMETROS</span>
          </div>

          <div class="v1-group">
            <div class="v1-group-label">CONTROLES DIRETOS</div>
            ${items.map((item) => {
              const v = state.values[item.key];
              let ctrl = "";
              if (item.type === "bool") {
                ctrl = `
                  <div class="v1-rocker" data-toggle="${item.key}" data-on="${v}">
                    <span class="rk-off">OFF</span>
                    <span class="rk-on">ON</span>
                  </div>`;
              } else if (item.type === "range") {
                const pct = ((v - item.min) / (item.max - item.min)) * 100;
                ctrl = `
                  <div class="v1-fader">
                    <div class="v1-fader-track" data-slider="${item.key}" data-min="${item.min}" data-max="${item.max}" data-step="${item.step}">
                      <div class="v1-fader-fill" style="width:${pct}%"></div>
                    </div>
                    <span class="v1-fader-val">${formatVal(item, v)}</span>
                  </div>`;
              } else {
                ctrl = `
                  <div class="v1-seg">
                    ${item.options.map(([ov, ol]) => `<button class="${v === ov ? "active" : ""}" data-enum="${item.key}" data-val="${ov}">${ol}</button>`).join("")}
                  </div>`;
              }
              return `
                <div class="v1-row">
                  <div class="v1-row-info">
                    <span class="v1-row-title">${item.label}</span>
                    <span class="v1-row-sub">${item.hint}</span>
                  </div>
                  ${ctrl}
                </div>`;
            }).join("")}
          </div>
        </section>
      </div>

      <footer class="v1-footer">
        <span>HYPRLAND 0.57.2  •  RSS 21.4 MB  •  ${mods.length} OVERRIDES ATIVOS</span>
        <div class="v1-footer-actions">
          <button class="v1-btn" data-act="undo">DESFAZER</button>
          <button class="v1-btn" data-act="reset">RESET</button>
          <button class="v1-btn primary" data-act="save">GRAVAR LUA</button>
        </div>
      </footer>
    </div>
  `;
}

// ── Renderizador V2: WASHI / ATELIER ─────────────────────────────────────────
function renderV2() {
  const mods = modifiedKeys();
  const items = filteredItems(state.cat);
  const catObj = CATEGORIES.find((c) => c.id === state.cat);

  return `
    <div class="v2-shell">
      <aside class="v2-rail">
        <div>
          <div class="v2-brand">
            <strong>Zenith</strong>
            <span>Ateliê do sistema</span>
          </div>
          <nav class="v2-nav">
            ${CATEGORIES.map((c) => {
              const hasMod = CATALOG.some((i) => i.cat === c.id && state.values[i.key] !== DEFAULTS[i.key]);
              return `
                <button class="${state.cat === c.id ? "active" : ""}" data-cat="${c.id}">
                  <span>${c.name}</span>
                  ${hasMod ? '<span class="dot"></span>' : ""}
                </button>`;
            }).join("")}
          </nav>
        </div>
        <div style="display:flex;flex-direction:column;gap:8px;padding-top:16px;border-top:1px solid var(--line)">
          <span style="font-size:11.5px;color:var(--muted)">${mods.length === 0 ? "Tudo no padrão" : `${mods.length} ajustes feitos`}</span>
          <div style="display:flex;gap:6px">
            <button class="v2-chips" style="border:1px solid var(--line);padding:6px 10px;border-radius:8px;background:transparent;color:var(--ink);font-size:11.5px;cursor:pointer" data-act="undo">Desfazer</button>
            <button style="border:none;padding:6px 12px;border-radius:8px;background:var(--accent);color:#fff;font-size:11.5px;cursor:pointer;flex:1" data-act="save">Salvar</button>
          </div>
        </div>
      </aside>

      <section class="v2-content">
        <div class="v2-head">
          <h1>${catObj.name}</h1>
          <p>${catObj.subtitle}</p>
        </div>

        <div class="v2-bar-frame">
          <div class="v2-bar-caption">
            <span>Prévia viva da barra</span>
            <span>${state.values["bar.format_preset"]} · ${state.values["bar.geometry.height"]}px</span>
          </div>
          ${renderMiniBar()}
        </div>

        <div>
          ${items.map((item) => {
            const v = state.values[item.key];
            let ctrl = "";
            if (item.type === "bool") {
              ctrl = `<button class="v2-pill-toggle" data-toggle="${item.key}" data-on="${v}" aria-label="${item.label}"></button>`;
            } else if (item.type === "range") {
              const pct = ((v - item.min) / (item.max - item.min)) * 100;
              ctrl = `
                <div style="display:flex;align-items:center;gap:12px;width:230px">
                  <div style="flex:1;height:6px;border-radius:99px;background:var(--surface-2);cursor:pointer;overflow:hidden" data-slider="${item.key}" data-min="${item.min}" data-max="${item.max}" data-step="${item.step}">
                    <div style="height:100%;width:${pct}%;background:var(--accent);border-radius:99px"></div>
                  </div>
                  <span style="font-family:var(--font-mono);font-size:12px;width:48px;text-align:right;color:var(--muted)">${formatVal(item, v)}</span>
                </div>`;
            } else {
              ctrl = `
                <div class="v2-chips">
                  ${item.options.map(([ov, ol]) => `<button class="${v === ov ? "active" : ""}" data-enum="${item.key}" data-val="${ov}">${ol}</button>`).join("")}
                </div>`;
            }
            return `
              <div class="v2-row">
                <div>
                  <div class="v2-row-label">${item.label}</div>
                  <div class="v2-row-hint">${item.hint}</div>
                </div>
                ${ctrl}
              </div>`;
          }).join("")}
        </div>
      </section>
    </div>
  `;
}

// ── Renderizador V3: ZENITH / MERIDIAN ───────────────────────────────────────
function renderV3() {
  const items = filteredItems(state.cat);
  const gap = state.values["hyprland.general.gaps_in"];
  const pad = state.values["hyprland.general.gaps_out"];
  const rad = state.values["hyprland.decoration.rounding"];
  const bw = state.values["hyprland.general.border_size"];

  return `
    <div class="v3-shell">
      <header class="v3-compass">
        <div class="v3-mark">
          <span class="v3-reticle">⌖</span>
          <span>ZENITH MERIDIAN</span>
        </div>
        <nav class="v3-tabs">
          ${CATEGORIES.map((c) => `
            <button class="${state.cat === c.id ? "active" : ""}" data-cat="${c.id}">
              <span class="v3-deg">${c.deg}</span>
              <span>${c.name.toUpperCase()}</span>
            </button>`).join("")}
        </nav>
        <button class="v1-btn" style="border-color:var(--accent);color:var(--accent)" data-act="undo">UNDO</button>
      </header>

      <div class="v3-split">
        <section class="v3-controls">
          <div class="v3-section">
            <div class="v3-section-title">
              <span>+ PARÂMETROS ATIVOS</span>
              <span>${items.length} ITENS</span>
            </div>
            ${items.map((item) => {
              const v = state.values[item.key];
              let ctrl = "";
              if (item.type === "bool") {
                ctrl = `<button class="v1-btn ${v ? "primary" : ""}" style="${v ? "background:var(--accent);border-color:var(--accent);color:#0b0e14" : ""}" data-toggle="${item.key}">${v ? "● ATIVO" : "○ INATIVO"}</button>`;
              } else if (item.type === "range") {
                const pct = ((v - item.min) / (item.max - item.min)) * 100;
                ctrl = `
                  <div style="display:flex;align-items:center;gap:10px;width:210px">
                    <div style="flex:1;height:4px;background:var(--surface-2);cursor:pointer;position:relative" data-slider="${item.key}" data-min="${item.min}" data-max="${item.max}" data-step="${item.step}">
                      <div style="height:100%;width:${pct}%;background:var(--accent)"></div>
                    </div>
                    <span style="font-family:var(--font-mono);font-size:11.5px;width:46px;text-align:right;color:var(--accent)">${formatVal(item, v)}</span>
                  </div>`;
              } else {
                ctrl = `
                  <div class="v1-seg" style="border-color:var(--line)">
                    ${item.options.map(([ov, ol]) => `<button style="${v === ov ? "background:var(--accent);color:#0b0e14" : ""}" data-enum="${item.key}" data-val="${ov}">${ol}</button>`).join("")}
                  </div>`;
              }
              return `
                <div style="display:flex;align-items:center;justify-content:space-between;gap:12px;padding:8px 0;border-top:1px solid var(--line)">
                  <div>
                    <div style="font-size:12.5px;font-weight:500">${item.label}</div>
                    <div style="font-size:11px;color:var(--muted)">${item.hint}</div>
                  </div>
                  ${ctrl}
                </div>`;
            }).join("")}
          </div>
        </section>

        <aside class="v3-mirror">
          <div class="v3-mirror-head">
            <span>ESPELHO AO VIVO</span>
            <span>1366×768</span>
          </div>
          <div class="v3-screen-sim" style="padding:${Math.max(4, Math.round(pad / 2))}px">
            ${renderMiniBar()}
            <div class="v3-wm-tiles" style="gap:${Math.max(2, gap)}px">
              <div class="v3-wm-tile" style="border-radius:${Math.round(rad * 0.7)}px;border-width:${bw}px">foot</div>
              <div class="v3-wm-tile" style="border-radius:${Math.round(rad * 0.7)}px;border-width:${bw}px;opacity:0.65">yazi</div>
            </div>
          </div>
          <div class="v3-mirror-head">
            <span>ZENITH-OVERRIDES.LUA</span>
            <span>${modifiedKeys().length} Δ</span>
          </div>
          <pre class="v3-code-box">${escapeHtml(generateLuaPreview())}</pre>
        </aside>
      </div>
    </div>
  `;
}

// ── Renderizador V4: CARBON / TUI-NEXT ───────────────────────────────────────
function renderV4() {
  const mods = modifiedKeys();
  const items = filteredItems(state.cat);

  return `
    <div class="v4-shell">
      <div class="v4-cmdbar">
        <span class="v4-prompt">zenith://settings &gt;</span>
        <input id="proto-search" placeholder="digite chave ou termo (ex: blur, gaps, dock)..." value="${escapeAttr(state.query)}" />
        <span class="v4-kbd">Ctrl+F</span>
        <span class="v4-kbd">Ctrl+Z</span>
      </div>

      <div class="v4-body">
        <aside class="v4-tree">
          ${CATEGORIES.map((c, idx) => `
            <button class="${state.cat === c.id && !state.query ? "active" : ""}" data-cat="${c.id}">
              <span>[${idx + 1}] ${c.id}</span>
              <span style="opacity:0.6">${CATALOG.filter((i) => i.cat === c.id).length}</span>
            </button>`).join("")}
          <div style="margin-top:auto;padding:8px;border-top:1px solid var(--line);font-size:10px;color:var(--muted);line-height:1.5">
            <div>[u] undo</div>
            <div>[r] reset</div>
            <div>[s] write lua</div>
          </div>
        </aside>

        <section class="v4-table">
          ${items.map((item) => {
            const v = state.values[item.key];
            const isMod = v !== DEFAULTS[item.key];
            let ctrl = "";
            if (item.type === "bool") {
              ctrl = `<button class="v1-btn" style="color:${v ? "var(--ok)" : "var(--muted)"};border-color:${v ? "var(--ok)" : "var(--line)"}" data-toggle="${item.key}">${v ? "true" : "false"}</button>`;
            } else if (item.type === "range") {
              const pct = ((v - item.min) / (item.max - item.min)) * 100;
              ctrl = `
                <div style="display:flex;align-items:center;gap:8px;width:190px">
                  <div style="flex:1;height:12px;background:var(--surface-2);border:1px solid var(--line);cursor:pointer" data-slider="${item.key}" data-min="${item.min}" data-max="${item.max}" data-step="${item.step}">
                    <div style="height:100%;width:${pct}%;background:var(--accent)"></div>
                  </div>
                  <span style="font-size:11px;width:44px;text-align:right;color:var(--accent)">${formatVal(item, v)}</span>
                </div>`;
            } else {
              ctrl = `
                <div style="display:flex;gap:4px">
                  ${item.options.map(([ov, ol]) => `<button class="v1-btn" style="${v === ov ? "border-color:var(--accent);color:var(--accent)" : "color:var(--muted)"}" data-enum="${item.key}" data-val="${ov}">${ol}</button>`).join("")}
                </div>`;
            }
            return `
              <div class="v4-prop">
                <div class="v4-prop-key">
                  <code>${isMod ? '<span class="v4-mod-dot">●</span>' : ""}${item.key}</code>
                  <span>${item.label} — ${item.hint}</span>
                </div>
                ${ctrl}
              </div>`;
          }).join("")}
        </section>
      </div>

      <footer class="v4-status">
        <span>MODE: LIVE-IPC  |  OVERRIDES: ${mods.length}  |  TARGET: ~/.config/hypr/zenith-overrides.lua</span>
        <span>${mods.length ? "UNSAVED CHANGES" : "CLEAN"}</span>
      </footer>
    </div>
  `;
}

// ── Renderizador V5: ATMOS / SCULPTED ────────────────────────────────────────
function renderV5() {
  const items = filteredItems(state.cat);
  const catObj = CATEGORIES.find((c) => c.id === state.cat);
  const ranges = items.filter((i) => i.type === "range");
  const bools = items.filter((i) => i.type === "bool");
  const enums = items.filter((i) => i.type === "enum");

  return `
    <div class="v5-shell">
      <nav class="v5-dock">
        ${CATEGORIES.map((c) => `
          <button class="v5-dock-btn ${state.cat === c.id ? "active" : ""}" data-cat="${c.id}">
            <span class="ic">${c.icon}</span>
            <span class="lb">${c.name.slice(0, 6)}</span>
          </button>`).join("")}
        <div style="margin-top:auto"></div>
        <button class="v5-dock-btn" data-act="undo" title="Desfazer">
          <span class="ic">↺</span>
          <span class="lb">Undo</span>
        </button>
      </nav>

      <section class="v5-stage">
        <div class="v5-hero">
          <div>
            <h1>${catObj.name}</h1>
            <p>${catObj.subtitle}</p>
          </div>
          <div style="width:320px">${renderMiniBar()}</div>
        </div>

        ${bools.length ? `
          <div class="v5-bento-row" style="flex-wrap:wrap">
            ${bools.map((item) => {
              const v = state.values[item.key];
              return `
                <button class="v5-pill-btn" style="flex:1 1 220px" data-toggle="${item.key}" data-on="${v}">
                  <span>${item.label}</span>
                  <span style="font-family:var(--font-mono);font-size:11px">${v ? "ATIVO" : "OFF"}</span>
                </button>`;
            }).join("")}
          </div>` : ""}

        ${ranges.length ? `
          <div class="v5-tile">
            <div class="v5-tile-head"><span>Ajustes contínuos (arraste ou clique no bloco)</span><span>${ranges.length}</span></div>
            <div style="display:flex;flex-wrap:wrap;gap:10px">
              ${ranges.map((item) => {
                const v = state.values[item.key];
                const pct = ((v - item.min) / (item.max - item.min)) * 100;
                return `
                  <div class="v5-block-slider" style="flex:1 1 260px" data-slider="${item.key}" data-min="${item.min}" data-max="${item.max}" data-step="${item.step}">
                    <div class="v5-block-fill" style="width:${pct}%"></div>
                    <span>${item.label}</span>
                    <strong>${formatVal(item, v)}</strong>
                  </div>`;
              }).join("")}
            </div>
          </div>` : ""}

        ${enums.length ? `
          <div class="v5-bento-row" style="flex-wrap:wrap">
            ${enums.map((item) => {
              const v = state.values[item.key];
              return `
                <div class="v5-tile" style="flex:1 1 260px">
                  <div class="v5-tile-head"><span>${item.label}</span></div>
                  <div style="display:flex;gap:6px;flex-wrap:wrap">
                    ${item.options.map(([ov, ol]) => `
                      <button class="v5-pill-btn" style="height:34px;flex:1;justify-content:center;font-size:12px" data-enum="${item.key}" data-val="${ov}" data-on="${v === ov}">${ol}</button>
                    `).join("")}
                  </div>
                </div>`;
            }).join("")}
          </div>` : ""}
      </section>
    </div>
  `;
}

function escapeHtml(s) {
  return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

function escapeAttr(s) {
  return escapeHtml(s).replace(/"/g, "&quot;");
}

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
  const activeElId = document.activeElement && document.activeElement.id;
  const selStart = activeElId === "proto-search" ? document.activeElement.selectionStart : null;

  if (state.ver === "v1-braun") win.innerHTML = renderV1();
  else if (state.ver === "v2-washi") win.innerHTML = renderV2();
  else if (state.ver === "v3-meridian") win.innerHTML = renderV3();
  else if (state.ver === "v4-carbon") win.innerHTML = renderV4();
  else win.innerHTML = renderV5();

  updateManifesto();

  if (activeElId === "proto-search") {
    const inp = document.getElementById("proto-search");
    if (inp) {
      inp.focus();
      if (selStart !== null) inp.setSelectionRange(selStart, selStart);
    }
  }
}

// ── Eventos delegados ────────────────────────────────────────────────────────
document.getElementById("zenith-window").addEventListener("click", (e) => {
  const catBtn = e.target.closest("[data-cat]");
  if (catBtn) {
    state.cat = catBtn.dataset.cat;
    state.query = "";
    render();
    return;
  }

  const toggleBtn = e.target.closest("[data-toggle]");
  if (toggleBtn) {
    const k = toggleBtn.dataset.toggle;
    setVal(k, !state.values[k]);
    return;
  }

  const enumBtn = e.target.closest("[data-enum]");
  if (enumBtn) {
    setVal(enumBtn.dataset.enum, enumBtn.dataset.val);
    return;
  }

  const slider = e.target.closest("[data-slider]");
  if (slider) {
    const rect = slider.getBoundingClientRect();
    const ratio = Math.max(0, Math.min(1, (e.clientX - rect.left) / rect.width));
    const min = parseFloat(slider.dataset.min);
    const max = parseFloat(slider.dataset.max);
    const step = parseFloat(slider.dataset.step);
    const raw = min + ratio * (max - min);
    const snapped = Math.round(raw / step) * step;
    setVal(slider.dataset.slider, Number(snapped.toFixed(4)));
    return;
  }

  const act = e.target.closest("[data-act]");
  if (act) {
    if (act.dataset.act === "undo") undo();
    else if (act.dataset.act === "reset") resetAll();
    else if (act.dataset.act === "save") {
      act.textContent = "SALVO ✓";
      setTimeout(render, 900);
    }
  }
});

document.getElementById("zenith-window").addEventListener("input", (e) => {
  if (e.target.id === "proto-search") {
    state.query = e.target.value;
    render();
  }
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
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "z") {
    e.preventDefault();
    undo();
  } else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "f") {
    const inp = document.getElementById("proto-search");
    if (inp) {
      e.preventDefault();
      inp.focus();
    }
  }
});

render();
