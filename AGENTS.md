# AGENTS.md — Protocolos, Arquitetura & Diretrizes para Agentes Autônomos

> **Documento Normativo do Repositório Zenith-Shell**  
> **Público:** Agentes de IA (Antigravity CLI, Hermes, Claude, Copilot, Subagentes Especialistas) e Desenvolvedores Core.  
> **Status:** Ativo / Vigente

---

## 1. Visão Geral & Identidade do Projeto

O **Zenith-Shell** é uma engine e interface desktop autônoma de altíssima performance para Wayland (otimizada para Hyprland), desenvolvida em **Rust (Engine Base v3)** com camada declarativa e lógica de usuário em **Luau** (VM `mlua` com heap limitado e orçamento de execução).

- **Memória (medida, `just measure-rss`):** pipeline SHM em sway headless ≈ `21 MB VmRSS` / `16 MB PSS`; com GPU (EGL/Mesa) o RSS sobe (≈ 88 MB observado no v0.2.0 sob Hyprland). Não declare números sem medir.
- **Hot-reload / re-render da barra real:** medidos por `bench_real_shell_bar_hot_reload` (`tests/tests/bench_hot_reload.rs`); SLA p95 < 10 ms em release. Bytecode dos módulos é cacheado por hash do fonte (só recompila o que mudou).
- **Pipeline Gráfico:** Dual-pipeline acelerado por hardware via EGL + OpenGL ES 3.0 (Dual-Pass Kawase Blur, Texture Atlas para `cosmic-text`, partial damage tracking via `eglSwapBuffersWithDamageEXT/KHR`) com fallback SHM via `tiny-skia`.
- **Isolamento da VM Luau:** `LUAU_MEMORY_LIMIT` (128 MB) + `DEFAULT_LUAU_BUDGET` (1 s por entrada: render, callback, eval) via interrupt — loop infinito em widget vira erro, não congela o event loop. Stdlib Luau sem `io`/`os.execute`; `Zenith.exec` é capacidade explícita. Zero Qt/Electron/QML.

---

## 2. Princípio Fundamental de Arquitetura: Desacoplamento Engine Base vs Shell

1. **Zenith Base (Engine Framework em Rust):**
   - Agnóstica de estética e focada estritamente em protocolos Wayland, escalonamento, medição de layout flexbox, tipografia e aceleração gráfica.
   - Organizada em crates modulares no diretório [`crates/`](crates/).
2. **Zenith Shell (Configuração do Usuário em Luau):**
   - Localizada em [`config/zenith/`](config/zenith/).
   - Segue a **Nova Arquitetura Limpa (Clean Slate)**: estrutura rasa, reativa, orientada ao menu de configurações (*Settings-First*), sem código legado bloated.
   - O código legado com os 140+ arquivos e widgets anteriores está 100% preservado no branch histórico [`backup/zenith-luau-v1`](file:///home/lucas/Documents/03_Desenvolvimento/code/projects/personal/portfolio/desktop/Zenith-Shell).

---

## 3. Mapa dos Crates da Engine Base v3 (`crates/`)

```text
crates/
├── zenith-core/        # Tipos compartilhados, física de molas (Springs), KineticScroll, tratamento de erros
├── zenith-services/    # Telemetria de hardware, áudio PipeWire, zbus (D-Bus), Hyprland IPC, Bluetooth, Weather, CAVA
├── zenith-layout/      # Flexbox/Grid via Taffy 0.14, cosmic-text sizing, TextEditorEngine, bounded scrolling
├── zenith-render/      # Pipeline gráfico standalone (GLES 3.0 shader blur, tiny-skia SHM, texture atlas, image cache)
├── zenith-runtime/     # Luau VM (mlua), parser, security/lockout, sinais reativos (Zenith.signal), Storage (Zenith.Storage), async worker pool
├── zenith-wayland/     # SCTK 0.19, wlr-layer-shell, pointer, keyboard, gestures, monitor DPMS, headless test engine
└── zenith-cli/         # Daemon binário principal, socket IPC UNIX, inotify watcher, inspeção de telemetria
```

---

## 4. Arquitetura da Shell Luau Clean Slate (`config/zenith/`)

```text
config/zenith/
├── README.md               # Documentação da arquitetura limpa da shell
├── config.json             # Configuração DECLARATIVA (versionada); overrides de runtime vão para storage.json
├── zenith.d.luau           # Arquivo de definições do global `Zenith` (luau-lsp `--definitions`, `just luau-check`)
├── init.luau / bar.luau    # Entrypoints da barra
├── settings.luau           # Entrypoint direto para o menu de configurações
│
├── bar/
│   ├── init.luau           # Orquestrador: clusters × vagas; desenha pelo `shape` do preset (nunca por id)
│   ├── formats.luau        # 10 presets normativos + 4 experimentais (`status = "construction"`); Formats.apply
│   ├── widgets.luau        # Registro: id, módulo, vaga padrão e `deps` (serviços); render memoizado por assinatura
│   ├── common.luau         # Common.frame (moldura ÚNICA de todo widget), separator, tamanhos, serviços
│   └── <id>.luau           # clock, telemetry, workspaces, window, volume, network, battery, media, tray,
│                           # bluetooth, brightness, keyboard, notifications, power, weather, clipboard,
│                           # recorder, caffeine, disk (19 widgets)
│
├── core/
│   ├── store.luau          # Store sobre Zenith.Storage, SEM cache próprio; subscribe → unsubscribe
│   ├── theme.luau          # Papéis de cor + escalas (radius, font); ver §4.3 Design System
│   ├── overlay.luau        # Overlay.window/title/badge/button/label/item/empty/meter (segue bar.position)
│   └── strings.luau        # Truncamento UTF-8 (texto não quebra linha no engine: trunque)
│
├── overlays/               # Cada overlay DECLARA sua Zenith.Window (anchor, margins, width, height,
│                           # keyboard, focus, auto_close_ms). O engine não tem geometria de overlay.
│   ├── Launcher / Settings / Calendar / Media / Audio / Power / Notifications / OSD / Clipboard
│   ├── Network / Bluetooth # Menus abertos pelos widgets (rede: senha inline mascarada; nmcli sem shell)
│   ├── Toast.luau          # Notificação na tela (daemon abre se nada estiver aberto; notifications.toasts)
│   ├── Dock.luau           # Superfície própria (dock.enabled): fixados + abertos, ampliação no engine
│   └── ScreenFrame.luau    # Moldura perimetral (shape bezel_rails)
│
└── settings/
    ├── init.luau           # Sidebar (primary_nav): Aparência, Barra, Hora e Data, Telemetria, widgets, Launcher
    ├── components.luau     # page, preview, section, row, toggle, chips, placement_card
    └── pages/              # appearance, bar, clock, telemetry, launcher + settings/pages/<id>.luau por widget
```

### 4.1. Catálogo de Presets da Barra (`bar/formats.luau`)
Cada preset declara `shape`; `bar/init` (e `ScreenFrame`) desenham pela forma. Normativos:
1. `continuous` (bar): borda a borda, sem margens, sem raio.
2. `floating` (bar): faixa afastada das bordas, cantos arredondados.
3. `island` (capsule): cápsula central em pílula.
4. `compact` (bar): perfil reduzido (24px).
5. `split_islands` (bar): 3 ilhas isoladas sem barra conectora.
6. `segmented` (bar): fundo individual por widget (bento).
7. `corner_hud` (bar): âncoras nos cantos, centro oculto.
8. `notch_hugger` (notch): cápsula central com topo reto colado à tela, base em U.
9. `asymmetric` (bar): bloco sólido à esquerda (`asymmetric_left_bg`), direita leve.
10. `autohide_dock` (capsule): cápsula com `bar.autoHide`.

Experimentais: `caelestia` (flush), `split_notches` (orelhas côncavas), `bezel_concave`, `bezel_rails`.
Formas coladas à tela (`notch`/`flush`/`split_notches`/`bezel_*`) usam **raio por canto**
(`border_radius = { top = 0, bottom = r }`): lado da tela reto, lado de dentro arredondado. Margens externas
do caminho `bar` são padding de um wrapper (margem no nó raiz é ignorada pelo layout). Cantos côncavos em
SVG recebem a cor da ilha com o alfa separado (`fill-opacity`: o resvg não lê `#rrggbbaa`).

### 4.2. Contrato de Alocação de Vagas (3 Seções × 3 Vagas)
- **Seções:** `left` (Esquerda), `center` (Centro), `right` (Direita).
- **Vagas:** `1`, `2`, `3` em cada seção.
- O painel [`settings/pages/bar.luau`](config/zenith/settings/pages/bar.luau) mantém escopo estrito de alocação de posições e geometria da barra. Sub-opções internas de cada widget residem estritamente em suas páginas dedicadas (`pages/<id>.luau`).
- **Novo overlay:** `overlays/<Nome>.luau` retornando `Overlay.window({...}, children)` (`core/overlay`); `zenith toggle <nome>` resolve sem diferenciar maiúsculas. Teste em `test_overlays_evaluate_with_window_meta`.
- **Novo widget:** registre em [`bar/widgets.luau`](config/zenith/bar/widgets.luau) (`id`, `module`, posição/vaga padrão), crie `bar/<id>.luau` usando `bar/common`, a página `settings/pages/<id>.luau` com `settings/components`, a categoria em `settings/init.luau`, `placement_card("<id>")` na aba Clusters, defaults em `config.json` e testes (`tests/test_bar_widgets.py` + `test_widget_*` em `crates/zenith-runtime/src/tests.rs`).
- **Reatividade fina:** cada widget declara `deps` em `bar/widgets.luau`; `Registry.render_at` só reconstrói o nó quando a assinatura (versão do Store, saída, props, resultado dos serviços) muda. Novo widget sem `deps` é sempre reavaliado — declare-as.
- **Barra por monitor:** cada saída tem sua árvore (`bar`, `bar@<saída>`), avaliada com `Zenith.current_output()` dela; `Services.Workspaces()` traz `monitor` e `visible` (o visível naquela saída). `bar.workspaces.per_monitor` filtra.
- **Vagas vazias:** não desenham nada; seção sem widget visível não desenha ilha. Guias (•—•) só na barra sem nenhum widget habilitado. Laterais crescem igual (`flex_basis = 0`): o centro fica no centro da tela.

### 4.3. Design System (`core/theme.luau`)
- **Papéis de cor** (únicos nomes permitidos): `background`, `surface`, `surface_container_low`, `surface_variant` (cartões), `surface_container_high`, `primary`/`on_primary`, `primary_container` (seleção = destaque translúcido), `text`/`text_muted`, `border`/`outline`, `error`/`warning`/`success`.
- **Fonte:** `appearance.palette` = `"matugen"` (variante de `appearance.darkMode` via `Zenith.Theme("dark"|"light")`) ou `"catppuccin"` (Mocha/Latte). Se o Matugen não tiver a variante pedida (luminância do fundo não bate com o modo), a paleta embutida assume **inteira** — nunca misturar texto de uma paleta com fundo de outra. `Theme.source` diz qual está em uso.
- **Destaque:** `appearance.accentColor` = `"auto"` | nome (`mauve`, `teal`… → tom Mocha/Latte por modo) | hex. `on_primary` sai por contraste.
- **Ao vivo:** `Theme.refresh()` reescreve o mesmo objeto quando `appearance.*` muda (Store.subscribe) — sem hot-reload.
- **Escalas:** `Theme.radius` (xs 4, sm 6, md 8, lg 12, xl 16, full) e `Theme.font` (caption 10, label 11, body 12, title 14, headline 16, display 20). Nada abaixo de 10px.
- **Hover:** `hover_background`/`hover_border_color` em qualquer Box; o engine troca a cor da caixa mais ao topo sob o cursor sem reavaliar Luau (`zenith_layout::apply_hover` após o layout). Use `Theme.hover` em fundo transparente e `Theme.surface_container_high` em cartões; selecionado não muda no hover.
- **Texto longo:** `truncate = true` no `Text` deixa o item encolher no flex (e no máximo 100% do pai) e corta com "…" pela largura real medida; `Strings.truncate` fica para limites de caracteres configuráveis.
- **Componentes de página:** `C.page/section/row/grid/toggle(hint)/chips(id por opção)/stepper/button/placement_card` — páginas novas não desenham controles à mão.
- **Transitórios:** overlay com `auto_close_ms` (OSD, Toast) não fecha por troca de foco. `TextInput.secret` mascara senha (submit recebe o texto real; copiar/recortar bloqueados).
- **Regras:** sem hex fixo fora de `core/theme` (texto sobre `primary` = `Theme.on_primary`); widgets da barra só via `Common.frame`; overlays só via `Overlay.*`; páginas via `settings/components`. Revise visualmente com `just snapshots` (PNG por preset e overlay, serviços com dados fixos).

---

## 5. Diretrizes de Execução & Comandos de Teste

### 4.3. Persistência em Duas Camadas (`crates/zenith-runtime/src/storage.rs`)
- `config.json` = configuração declarativa. O engine **só** o escreve em `sync_to_config()` (`zenith settings sync`), promovendo overrides de seções já existentes. Editar o arquivo recarrega a camada (`AppEvent::ConfigChanged`).
- `$XDG_STATE_HOME/zenith/storage.json` = `{"version": 2, "overrides": {...}}`: só o que mudou em runtime. Formato v1 (snapshot achatado) é movido para `storage.json.v1.bak`.
- Cache = `flatten(config ⊕ overrides)`; set de objeto faz merge profundo. Sem aliases planos: nomes legados (`barHeight`, `barAutoHide`, `accentColor`...) passam por `StorageEngine::canonical_key`.
- `ui.*` = estado de UI (aba/categoria): persiste no storage, nunca vai ao `config.json`. `ephemeral:*`/busca/seleção: só memória.
- `clear()` (reset-defaults) descarta overrides → volta exatamente ao `config.json`.

### 5.1. Fast-Path de Testes Luau / UI (Execução Instantânea)
Para validação rápida de integridade da shell sem acionar compilação pesada do workspace:
```bash
python3 tests/test_clean_shell.py
python3 tests/test_clock_widget.py
python3 tests/test_telemetry_widget.py
python3 tests/test_bar_widgets.py
python3 tests/test_luau_syntax.py
```

### 5.2. Suite Completa do Workspace Rust (Via Nix Develop)
Como o ambiente utiliza NixOS / Nix Flakes, a compilação do Rust com dependências Wayland (`wayland-sys`, `smithay-client-toolkit`) deve ser executada dentro da shell do dev:
```bash
nix develop --command cargo test --workspace
```
> ⚠️ **Isolamento de storage em testes:** `~/.config/zenith` é symlink para `config/zenith/` deste repo. Testes **nunca** devem usar `LuauRuntime::new()` / `StorageEngine::new(None)` (escrevem no config real do usuário). Use `LuauRuntime::new_isolated()` / `StorageEngine::new_isolated()` (diretório temporário + cópia do `config.json`). `HeadlessEngine` já usa storage isolado.

Ou utilizando os atalhos declarados no [`justfile`](justfile):
```bash
just ci          # clippy -D warnings + cargo test --workspace + luau-check + test-fast (= GitHub Actions)
just luau-check  # luau-lsp analyze strict contra zenith.d.luau (deve ficar em 0 erros)
just test-fast   # asserts estáticos Python
just measure-rss # memória real do daemon release em sway headless isolado
```
> `cargo fmt --check` não é gate: o código anterior nunca foi formatado com rustfmt; não reformate arquivos inteiros (regra de patch cirúrgico).

---

## 6. Protocolo de Anti-Regressão & Documentação Contínua (Regras 8 & 9)

1. **Obrigatoriedade de Testes Automatizados:** Nenhuma alteração de código ou funcionalidade é aceita sem teste automatizado associado executando e passando (exit code 0).
2. **Zero Drift de Documentação:** Toda mudança estrutural, novo widget, refatoração de crate ou convenção técnica deve ser imediatamente sincronizada nos arquivos de documentação (`README.md`, `docs/`, `AGENTS.md`) e no servidor MCP `ai-memory`.
3. **Modo Caveman Ativo:** Respostas aos usuários devem ser diretas, telegráficas, sem preâmbulos decorativos ou filler words.
4. **Surgical Patch:** Proibido reescrever arquivos inteiros para correções pontuais; use substituições cirúrgicas ou unified diffs.
