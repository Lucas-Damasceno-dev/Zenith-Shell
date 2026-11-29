# Zenith-Shell (Engine Base v3) — Development Roadmap

Zenith-Shell is a Wayland desktop shell engine built in Rust with Luau scripting. The milestones below
record the Engine v2 history; since the clean slate (v3) the shell lives in `config/zenith/` and legacy
overlays only exist on branch `backup/zenith-luau-v1` (status in `QUICKSHELL_PARITY_MATRIX.md`).
Measured numbers (memory, reload) are in the README section "Desempenho Medido" — the older
"<15 MB / 6.8 ms" figures came from synthetic benchmarks.

---

## 🧭 High-Level Phase Overview

```
[Phase 1-4: Completed] ─────► [Phase 5: Compositor IPC] ─────► [Phase 6: Popups & Overlays]
  - Cargo workspace             - Hyprland/KWin socket IPC     - Layer-shell popup windows
  - wlr-layer-shell SCTK        - Active workspaces & title    - Auto-dismiss on click-outside
  - Taffy flexbox + Luau VM     - Window focus tracking        - Anchor positioning
  - Vector tiny-skia + text     - Workspace dispatch on click  - Context menus / Tooltips
  - Pointer events + click                                                │
  - Modular UI Kit                                                        ▼
                                                              [Phase 7: GPU Acceleration]
[Phase 9: NixOS Flake & Dist] ◄──── [Phase 8: Rich Widgets] ◄──── - EGL / WGPU / Skia-GPU
  - Standalone Nix flake              - App Launcher (fzf/grid)    - Drop shadows (Gaussian)
  - Home Manager module               - Media player (MPRIS2)      - Fast Kawase blur / Glass
  - systemd user service              - Notification daemon        - Smooth 60/120fps spring
  - Production binary packaging       - Quick settings drawer        animations
```

---

## 🚀 Detailed Milestones & Action Items

### Milestone 5: Compositor IPC & Dynamic Workspaces
**Goal:** Connect Zenith-Shell to compositor IPC to reflect active workspaces, urgent flags, and focused window titles in real-time.

- [x] **Hyprland IPC Client (`zenith-services/src/hyprland.rs`):**
  - Connect to `$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock`.
  - Non-blocking event streaming via dedicated thread listening to UNIX socket stream.
  - Listen for events: `workspace>>`, `focusedmon>>`, `activewindow>>`, `urgent>>`.
- [x] **Compositor Fallback:**
  - Graceful fallback with mock workspace and window state when not under Hyprland.
- [x] **Luau Bindings:**
  - `Zenith.Services.Workspaces()`: returns `{ active: number, workspaces: { { id: number, name: string, active: boolean, urgent: boolean, windows: number } } }`.
  - `Zenith.Services.ActiveWindow()`: returns `{ title: string, class: string }`.
  - `Zenith.dispatch("workspace", id)`: switches workspace directly via IPC.
- [x] **UI Integration:**
  - Update `config/zenith/lib/widgets/workspaces.luau` to reactively render actual workspaces.
  - Update top bar center/left to display live window title.

---

### Milestone 6: Layer-Shell Popups & Context Overlays
**Goal:** Enable contextual overlay windows (Audio slider, Network menu, Battery stats, Power menu, Calendar) that anchor to bar widgets and auto-dismiss on outside clicks.

- [x] **Secondary Window Management in `zenith-wayland`:**
  - Support multiple `wlr_layer_surface` instances in `WaylandState` / `WaylandApp`.
  - Implement popup layer: `Layer::Top` or `Layer::Overlay`.
  - Keyboard interactivity: `KeyboardInteractivity::OnDemand`.
- [x] **Anchor & Placement Engine:**
  - Coordinate translation from widget screen rect `(x, y, w, h)` to popup anchor margins.
- [x] **Click-Outside Detection:**
  - Global pointer release and bar hit-testing tracking to trigger popup dismiss.
- [x] **Luau Window API:**
  - `Zenith.Window({ width = ..., height = ..., ... })`.
  - State management for toggling popups (`popup:toggle:<id>`, `popup:close`).
- [x] **Core Overlay Widgets:**
  - Volume / Sink selector (`overlays/AudioPopup.luau`).
  - Network selector / WiFi scanning (`overlays/NetworkPopup.luau`).
  - Calendar / Agenda (`overlays/CalendarPopup.luau`).
  - Power / Lock / Suspend dialog (`overlays/PowerMenu.luau`).

---

### Milestone 7: GPU Acceleration, Shadows & Glassmorphism ✅
**Goal:** Deliver modern desktop aesthetics (drop shadows, blur, glassmorphism, smooth animations) without sacrificing the sub-15MB footprint.

- [x] **Vector Drop Shadows in `zenith-wayland`:**
  - Multi-pass soft vector drop shadow in `tiny-skia` with analytical rounded rectangle expansion and quadratic alpha decay.
- [x] **GPU Rendering Backend Evaluation:**
  - Evaluated Mesa/EGL/WGPU vs Tiny-Skia SHM. Mesa driver overhead (+20-35 MB dirty heap) exceeds 15MB VmRSS target. Selected sub-1.2ms CPU rasterization + Compositor GPU hardware blur.
- [x] **Fast Dual-Kawase Blur:**
  - Dynamic compositor hardware blur via Hyprland IPC `keyword layerrule blur` and `ignorezero` on `zenith-bar`, `zenith-popup-.*`, and `zenith-dock` at 0 client CPU/RAM cost.
- [x] **Spring Physics Animation Engine (`zenith-core` / `zenith-layout`):**
  - Analytical damped harmonic oscillator (`SpringAnimation` with `gentle`, `wobbly`, `stiff` presets).
  - Luau runtime bindings in `Zenith.Spring`.

---

### Milestone 8: Full-Featured Desktop Widgets & Daemons ✅
**Goal:** Replace all user scripts and auxiliary daemons with native Rust/Luau widgets.

- [x] **Universal Application Launcher:**
  - XDG Desktop Entry parser indexing `/run/current-system/sw/share/applications`, `~/.local/share/applications`, and user Nix profiles (`zenith-services::launcher`).
  - Score ranking and fuzzy search.
  - Native Luau bindings `Zenith.Services.Launcher(query, limit)` and `Zenith.Services.Launch(exec)`.
  - Modern glassmorphic search overlay in `config/zenith/overlays/Launcher.luau`.
- [x] **MPRIS2 Media Controller:**
  - Fast D-Bus metadata query and transport controls (`play-pause`, `next`, `prev`) in `zenith-services::mpris`.
  - Native Luau bindings `Zenith.Services.Media()` and `Zenith.Services.MediaControl(cmd)`.
  - Bar center pill `widgets/media.luau` and popup overlay `overlays/MediaPopup.luau`.
- [x] **OSD (On-Screen Display):**
  - Instant HUD overlay for Volume and audio feedback in `config/zenith/overlays/OSD.luau`.
- [x] **Native Notification Daemon (`org.freedesktop.Notifications`):**
  - Built-in D-Bus stream parser (`zenith-services::notifications`) capturing `notify-send` and desktop apps.
  - In-memory circular queue with urgency levels, actions, and auto-dismiss.
  - Luau VM bindings `Zenith.Services.Notifications()`, `NotificationClose`, `NotificationClear`, and `Zenith.notify`.
  - Notification Center overlay in `config/zenith/overlays/NotificationCenter.luau` and dynamic bell pill in the bar.

---

### Milestone 9: NixOS Flake Packaging & Production Distribution ✅
**Goal:** Seamless integration into `/etc/nixos` and Home Manager as the primary desktop shell.

- [x] **Flake Package Definition (`flake.nix`):**
  - `packages.zenith-shell = pkgs.rustPlatform.buildRustPackage { ... }` targeting `zenith-cli` binary.
  - Runtime dependencies: `wayland`, `libxkbcommon`, `vulkan-loader`, `libGL`, `dbus`, `pipewire`, `fontconfig`, `freetype`.
- [x] **Home Manager Module (`nix/home-manager.nix`):**
  - `programs.zenith-shell.enable = true;`
  - Declarative configuration option: `programs.zenith-shell.configDir = ../config/zenith;`
  - systemd user unit: `systemd.user.services.zenith-shell.service` (memory limit 50M).
- [x] **Live Symlink Workflow (`justfile` & `mkOutOfStoreSymlink`):**
  - Support `mkOutOfStoreSymlink` for zero-rebuild live iteration just like current Quickshell setup.
  - Standardized recipes: `just run`, `just dev`, `just reload`, `just toggle <popup>`, `just inspect`.
- [x] **CLI Subcommands (`zenith-cli`):**
  - `zenith daemon [path]` / `zenith run` (starts shell daemon).
  - `zenith reload` (sends reload signal via unix socket).
  - `zenith toggle <popup_name>` (triggers popup from hyprland keybindings).
  - `zenith open <popup_name>` / `zenith close`.
  - `zenith inspect` (dumps current VmRSS, layout tree, active widgets as JSON).

---

### Milestone 10: Multi-Surface Desktop Ecosystem — Interactive Dock & Dynamic Island ✅
**Goal:** Provide full Quickshell desktop ecosystem parity: floating app dock, reactive dynamic island pill, and multi-surface layer management.

- [x] **Hyprland Client Tracker & Dispatcher (`zenith-services::hyprland`):**
  - Direct socket query and cache for active toplevel clients (`j/clients`).
  - Real-time client lifecycle event interception (`openwindow`, `closewindow`, `movewindow`, `activewindowv2`).
  - Native Luau bindings: `Zenith.Services.Clients()` and `Zenith.focus_window(address)`.
- [x] **Interactive Floating Dock (`config/zenith/dock.luau` & `overlays/Dock.luau`):**
  - Bottom layer surface (`Anchor::BOTTOM`, margin 12) with drop shadow and glassmorphic surface.
  - Pinned application icons with dynamic active indicators (running dots/badges).
  - Unpinned running window chips.
  - Window focus / raise on click (`focus:<address>`).
- [x] **Dynamic Island HUD (`config/zenith/island.luau` & `overlays/DynamicIsland.luau`):**
  - Floating top center pill expanding with spring physics on notifications, media track changes, and volume adjustments.
- [x] **Multi-Surface Engine Architecture (`zenith-wayland`):**
  - Native support for concurrent top bar, bottom dock, and transient overlays with adaptive 4-axis margins and anchor definitions.

---

### Milestone 11: Multi-Output Independence, Audio Routing & Security ✅
**Goal:** Implement independent multi-monitor bar rendering, PipeWire sink routing, telemetry services, screen recording, and secure screen locking.

- [x] **Per-Output Workspace Filtering (`zenith-services::hyprland`, `zenith-runtime`):**
  - Hyprland workspace JSON parser extracts `monitor` metadata.
  - Runtime tracks active output context via `Zenith.current_output()` / `Zenith.get_current_output()`.
  - Layer shell draw engine contextualizes each monitor independently before evaluating UI tree.
  - `config/zenith/lib/widgets/workspaces.luau` filters workspaces by active display.
- [x] **Double-Buffering Damage Ring per Output (`zenith-wayland`):**
  - Independent SHM damage tracking across multiple connected displays.
- [x] **PipeWire Audio Sink Switcher (`zenith-services::audio`, `zenith-runtime`):**
  - `wpctl status` parser enumerating all audio sinks and active default sink.
  - Native Luau bindings: `Zenith.Services.AudioSinks()` and `Zenith.Services.SetAudioSink(id)`.
  - Interactive radio sink selector in `config/zenith/overlays/AudioPopup.luau` via `audio:set_sink:<id>`.
- [x] **Weather Telemetry Service (`zenith-services::weather`):**
  - Non-blocking async background fetcher querying `wttr.in/?format=j1` with 10-minute TTL cache.
  - Glyph resolver mapping WMO weather codes to Nerd Font icons.
  - Exposed via `Zenith.Services.Weather()` into `DesktopCanvas.luau` and `LockScreen.luau`.
- [x] **Screen Recorder & Snipping Tool (`zenith-services::recorder`):**
  - Detects active `wf-recorder` process with toggle dispatch `record:toggle`.
  - Integrates `grim` + `slurp` for area and fullscreen screenshot captures (`screenshot:area`, `screenshot:full`).
  - Active `● REC` pill and snipping tool icon `󰄀` in `config/zenith/bar.luau`.
- [x] **Lock Screen Protocol & Locker Overlay (`zenith-wayland`, `zenith-cli`):**
  - Fullscreen overlay `config/zenith/overlays/LockScreen.luau` rendered at `Layer::Overlay` with `KeyboardInteractivity::Exclusive`.
  - Ambient clock, date, weather, user profile avatar, masked password input, and power management actions.
  - IPC and CLI command `zenith lock` to instantly lock screen.
- [x] **Interactive Launcher Cursor & Clear Action:**
  - Fast search clear button `󰅖` (`search:clear`), keyboard up/down selection, Backspace editing, and Enter launch.

---

### Milestone 13: Zenith Base v3 Architecture Evolution ✅
*(Consulte a especificação normativa completa em [`docs/CORE_ARCHITECTURE_EVOLUTION.md`](CORE_ARCHITECTURE_EVOLUTION.md))*

**Goal:** Transformar a engine em um framework de classe mundial desacoplado da shell de usuário, com zero CPU em repouso e aceleração de hardware nativa.

- [x] **Frente 1: Hardware Acceleration via Wayland EGL / OpenGL ES 3.0 (`zenith-wayland::egl`, `render`):**
  - Backend nativo EGL/GLES 3.0 via `glow` integrado ao SCTK 0.19.
  - SDF Shaders analíticos em GPU para retângulos arredondados, bordas e sombras.
  - VRAM Texture Atlas para glifos tipográficos do `cosmic-text`.
  - Shaders customizados GLSL executáveis via chamadas em Luau (`Zenith.Shader`, `style.shader`).
- [x] **Frente 2: Protocolos Wayland Avançados (`zenith-wayland::fractional_scale`):**
  - Suporte nativo a `wp_fractional_scale_v1` e `wp_viewport` eliminando borrão em monitores com escalas fracionárias.
  - Listener dinâmico de `wl_output` com hotplug e reconexão automática de superfícies.
  - Suporte a subsurfaces (`wl_subsurface`) para tooltips e menus ancorados.
- [x] **Frente 3: Fine-Grained Reactive Signals (`zenith-runtime::reactive`):**
  - Modelo reativo tipo SolidJS/Leptos com `Zenith.signal` e `Zenith.effect`.
  - Persistência da árvore de nós no Rust (`mount_tree`) com mutações cirúrgicas sem re-avaliação de AST.
  - Frame-skip inteligente a 0.00% de CPU em repouso.
- [x] **Frente 4: Comunicação D-Bus Nativa (`zbus`) & Zero-Panic (`zenith-services`):**
  - Telemetria assíncrona D-Bus em Rust puro via `zbus` (Notifications, MPRIS, NetworkManager, UPower).
  - Socket do Hyprland com reconexão resiliente e backoff exponencial em recargas do compositor.
- [x] **Frente 5: Concorrência e Background Workers (`zenith-runtime::worker`, `async_bridge`):**
  - Threadpool nativo em Rust integrado ao Luau via Promises assíncronas (`Zenith.Promise`, `Zenith.spawn`, `Zenith.delay`).
- [x] **Frente 6: State Storage Engine (`zenith-runtime::storage`):**
  - Persistência chave-valor leve em `$XDG_STATE_HOME/zenith/storage.json` com cache em RAM e escrita atômica.
  - Exposto via `Zenith.Storage` com tipos formais em `config/zenith/zenith.d.luau`.
- [x] **Frente 7: DevTools & Diagnóstico (`zenith-cli`, `zenith-runtime`, `zenith-wayland`):**
  - Modo visual `--inspect` / `inspect:toggle` com visualização de bounding boxes do Taffy e FPS sliding-window.
  - Live REPL interativo via Unix socket (`zenith repl`) e execução remota pontual (`zenith eval <code>`).
- [x] **Frente 8: Headless Engine & Testes de Regressão Off-Screen (`zenith-wayland::headless`):**
  - Motor `HeadlessEngine` para layout e sintetização de buffers RGBA off-screen para CI/CD sem compositor ativo.


---

### Milestone 14: Tier 3 — Polimento Industrial do Core ✅
**Goal:** Elevar a engine ao padrão de robustez industrial de elite com edição de texto avançada, partial damage tracking, gerenciamento dinâmico de monitores e física inercial com gestos Wayland.

- [x] **Pilar 1: Motor de Edição de Texto Avançado (`TextEditorEngine`):**
  * Em `crates/zenith-layout/src/editor.rs` e `crates/zenith-runtime/`:
    * Seleção por clique e arrasto, clique duplo (palavra) e clique triplo (linha inteira).
    * Navegação com `Shift + Setas`, `Shift + Home/End`.
    * Atalhos nativos de edição no `Zenith.TextInput`: `Ctrl+A` (selecionar tudo), `Ctrl+C`/`Ctrl+V`/`Ctrl+X` (clipboard bidirecional), `Ctrl+Z` (Undo) e `Ctrl+Shift+Z` / `Ctrl+Y` (Redo).
    * Renderização em GPU (GLES 3.0): quad de destaque de seleção e cursor pulsante suave com física de spring.
- [x] **Pilar 2: Partial Damage Tracking na GPU (`eglSwapBuffersWithDamageEXT/KHR` & `glScissor`):**
  * Em `crates/zenith-wayland/src/render/damage.rs` e `crates/zenith-wayland/src/egl.rs`:
    * Rastreamento da menor caixa delimitadora suja (`DamageRect`) entre frames com base nos nós alterados.
    * Rasterização restrita via `glScissor(x, y, w, h)` e submissão via `wl_surface.damage_buffer`.
    * Fallback dinâmico entre `eglSwapBuffersWithDamageEXT` e `KHR` via `eglGetProcAddress`.
    * Frame-skip inteligente a 0.00% CPU/GPU com reativação garantida via `request_redraw()`.
- [x] **Pilar 3: Gerenciador de Ciclo de Vida de Monitores (`MonitorLifecycleManager`):**
  * Em `crates/zenith-wayland/src/monitor.rs` e `OutputHandler`:
    * Tratamento de eventos dinâmicos de `wl_output` (resolução, taxa de atualização, hotplug e remoção sem crash).
    * Detecção e tratamento de DPMS (display sleep) pausando loops de renderização para garantir 0.00% de GPU/CPU com telas desligadas.
    * Redimensionamento e recriação graciosa de `WlEglSurface` sem memory leaks ou buffers órfãos.
- [x] **Pilar 4: Scroll Cinético Inercial & Gestos Wayland (`KineticScrollEngine`):**
  * Em `crates/zenith-core/src/kinetic_scroll.rs` e `crates/zenith-wayland/src/gestures.rs`:
    * Física inercial com atrito e desaceleração suave (usando `SpringAnimation`) para qualquer container com `overflow = "scroll"`.
    * Integração com protocolo Wayland `zwp_pointer_gestures_v1` (swipes e pinch-to-zoom) com repasse de eventos para Luau.

---

### Milestone 15: Clean Slate Luau Architecture, 10 Formatos & Widgets Modulares ✅
**Goal:** Reiniciar a camada declarativa Luau com arquitetura limpa (*Settings-First*), catálogo normativo de 10 formatos geométricos de barra, curvaturas côncavas orgânicas e módulos dedicados com alocação estrita de vagas (3 seções × 3 vagas).

- [x] **Pilar 1: Arquitetura Limpa da Shell Luau (Clean Slate):**
  * Eliminação de dezenas de popups legados e abstrações redundantes (preservados em `backup/zenith-luau-v1`).
  * Organização modular rasa em `config/zenith/`: `bar/`, `core/`, `overlays/`, `settings/`.
  * Definições estáticas de tipos enriquecidas em `config/zenith/zenith.d.luau`.
- [x] **Pilar 2: Catálogo de 10 Formatos Normativos & Geometrias Côncavas:**
  * Em `config/zenith/bar/formats.luau`: `continuous`, `floating`, `island`, `compact`, `split_islands`, `segmented`, `corner_hud`, `notch_hugger`, `asymmetric`, `autohide_dock`.
  * Geometrias orgânicas côncavas com arcos tangenciais de transição e moldura perimetral contínua de cockpit em `ScreenFrame.luau` e `docs/CONCAVE_BEZEL_SPEC.md`.
- [x] **Pilar 3: Contrato de Alocação de Vagas (3x3) & Live Reaction:**
  * Status bar com 3 clusters (`left`, `center`, `right`) e 3 vagas nominais (1 a 3) por seção.
  * Painel `settings/pages/bar.luau` com escopo estrito de alocação e controles táteis de geometria (steppers de altura, margens, raio e gaps).
  * Reatividade ao vivo instantânea via `core/store.luau` (invalidação em cascata no cache) e chamada imediata de recálculo da barra.
- [x] **Pilar 4: Widgets Modulares & Páginas Dedicadas de Configuração:**
  * **Data & Hora (`bar/clock.luau`, `pages/clock.luau`):** Binds reativos a `Zenith.Signals.Time`/`Date`, seletor 24h/12h, precisão de segundos e 4 estilos de data.
  * **Telemetria de Sistema (`bar/telemetry.luau`, `pages/telemetry.luau`):** Binds a `Zenith.Signals.Cpu`/`Memory`, formatação `%`/`GB` e alerta dinâmico de sobrecarga configurável.
  * Itens primários de navegação na sidebar da janela de configurações.
- [x] **Pilar 5: Suites de Testes Automatizados Luau (Fast-Path):**
  * `tests/test_clean_shell.py`: valida integridade estrutural, catálogo de 10 presets e balanceamento sintático de todos os delimitadores.
  * `tests/test_clock_widget.py`: valida contratos do widget de relógio, página dedicada e alocação 3x3.
  * `tests/test_telemetry_widget.py`: valida binds de telemetria, limiares de alerta e roteamento de sidebar.
  * `tests/test_luau_syntax.py`: varredura de integridade estática e tokens em 27 arquivos Luau.

---

### Milestone 16: Design System, Coesão Visual & UX ✅
**Goal:** Uma linguagem visual única (tema, escalas, componentes) e lacunas de UX fechadas.

- [x] **Tema:** papéis de cor sem mistura de paletas; `Zenith.Theme("dark"|"light")` (variante do Matugen) com fallback Catppuccin; destaques nomeados por modo; página **Aparência**.
- [x] **Engine de UI:** `hover_background`/`hover_border_color`, raio por canto (`border_radius` em tabela; fim da margem negativa e da heurística de "teto" no SHM), `Text.truncate` (reticências pela largura medida), `flex_basis`/`min_width`, clip de containers roláveis no SHM, `TextInput.secret`/`accent_color`.
- [x] **Overlays:** primitivas `Overlay.*`; novos Rede (senha inline, nmcli sem shell), Bluetooth, Toast (notificação na tela, respeita não perturbe) e Dock reescrito.
- [x] **Configurações:** páginas da Barra/Hora/Telemetria/Launcher sobre `settings/components` (≈3.900 → ≈550 linhas); prévia = a própria barra em miniatura.
- [x] **Reatividade e multi-monitor:** widgets com `deps` (render memoizado), tick sem limpar o cache de módulos; uma árvore de barra por saída e workspaces por monitor.
- [x] **Revisão visual:** `just snapshots` (PNG por preset/overlay, dados fixos).

---

### Milestone 17: Configurações Modulares & Customização Total ✅
**Goal:** O menu de configurações deixa de ser montado à mão: tudo sai de registros, e todo widget/overlay ganha opções.

- [x] **Registro de categorias (`settings/registry.luau`):** sidebar, breadcrumb, busca, selo "modificado" e restauração por página derivados; widgets entram sozinhos a partir de `bar/widgets` (página genérica `C.auto_page` quando não há página dedicada); páginas importadas sob demanda e isoladas por `pcall`.
- [x] **Busca nas Configurações:** sem acento/caixa sobre rótulo e palavras-chave; Enter abre o 1º resultado (estado efêmero).
- [x] **Opções comuns a todo widget:** fundo próprio (`auto|on|off`), tooltip e ações de clique/direito/meio (`core/actions` ou comando livre) aplicadas por `Common.frame`; ordem dentro da vaga (`bar.<id>.order`, setas na aba Clusters, agrupada por seção × vaga).
- [x] **Página Overlays:** OSD (prazo, lado, brilho), Toast (prazo normal/urgente, lado, corpo), Calendário (início da semana, fins de semana) e Energia (confirmação, perfis, comando de bloqueio).
- [x] **Página Sistema:** overrides de runtime listados (reset por chave), atalhos para páginas modificadas, salvar no `config.json`, descartar tudo; comandos `services.*` e cidade do clima editáveis (`C.text_field`).
- [x] **Engine:** `Zenith.Storage.overrides()` (árvore sem `ui`); `Store.reset/overrides/modified_count/sync_to_config`.

---

### Milestone 18: Interação Rica nas Configurações ✅
**Goal:** Controles diretos, teclado completo, desfazer e extensão por comando.

- [x] **Controles:** `C.slider` (Slider do engine), `C.color_picker` (paleta + hex), destaque e borda da barra com cor livre.
- [x] **Perfis:** `StorageEngine::save/load/list/delete_profile` (`$XDG_STATE_HOME/zenith/profiles`), página Sistema e `zenith settings profile`.
- [x] **Arrastar e soltar:** `drag_id`/`on_drop` no engine (clique sem mover vira clique; origem esmaecida, cursor de agarrar); quadro na aba Clusters.
- [x] **Teclado:** foco por Tab/setas com anel na cor do tema, Enter/Espaço ativam, ←/→ ajustam slider, rolagem até o foco; gancho Luau `__zenith_on_key` (`core/keys`) — Ctrl+Z/F, Ctrl+↑/↓.
- [x] **Prévias** de OSD/Toast/Calendário/Energia (`Overlay.register` / `Overlay.preview`).
- [x] **Desfazer/refazer:** histórico no `core/store` (fusão por chave, lotes rotulados); `set` igual ao `config.json` remove o override.
- [x] **Widget personalizado** (`bar/custom`, instâncias `custom_<n>`, `Widgets.all/add_custom/remove_custom/place`).
- [x] **Animações:** `transition = { key, kind }` (mola criticamente amortecida) e `opacity` por caixa renderizada (SHM e GLES).
- [x] **Polimento:** `Text.wrap` (2º passe de layout), `min_height`, overflow do Taffy em containers roláveis (encolhem no flex), `scroll_max` do layout real, rolagem por container (`scroll_id`), `ui_scale` por overlay (`appearance.uiScale`).

---

### Milestone 19: Refinamento dos Overlays ✅
**Goal:** Overlays do dia a dia completos e fiéis ao que o serviço entrega.

- [x] **Engine:** `truncate` sem reticências falsas (largura medida arredondada para cima; o Taffy arredondava 57,6 → 57); `HeadlessEngine` mede texto com a fonte real (snapshots = layout do daemon).
- [x] **Notificações:** histórico sem duplicatas (fechar/limpar/estouro reinseriam o item; substituição atualiza no lugar), `notification:forget:<id>`; central rolável com o mais recente no topo, hora a partir do `timestamp` e dispensar por item.
- [x] **Clipboard:** busca sem acento/caixa (`Overlay.search`), lista rolável, excluir por entrada (`clipboard:delete:` não fecha o overlay).
- [x] **Áudio/Mídia/OSD:** slider ocupa a linha com porcentagem e rolagem, teto e passo da página Volume; player legível e duração da faixa; OSD com ícone por nível e "Mudo".
- [x] **Coesão:** Launcher respeita `appearance.uiScale`; subtítulos dos formatos em português; `art_url` no tipo de `Services.Media`.

---

### Milestone 20: Coesão do Launcher & Escala Única ✅
**Goal:** O Launcher e os overlays restantes falam a mesma língua visual e o engine não replica layout do Luau.

- [x] **Launcher funcional:** "Mais usados" deixou de ser inerte — o engine conta aberturas em `ui.launcher.counts` (estado de UI, fora do `config.json`); sem busca ou com categoria o índice inteiro é ordenado/filtrado antes do corte em `max_results` (antes só os 30 primeiros alfabéticos entravam); ordem sem diferenciar caixa.
- [x] **Rolagem até a seleção genérica:** a n-ésima linha `launch:`/`cmd:` do layout anterior é revelada (`scroll_focus_into_view`); saem do Rust as constantes de altura do Launcher (46+38+24+48, passo `item_height + 6`) que quebravam no modo compacto. `actionable_indices` substitui 6 cópias do filtro em `keyboard.rs`.
- [x] **Design system:** Launcher só com `Theme.radius`/`Theme.font` (fim do texto de 9 px), lista flexível (`launcher.height` manda), `truncate` pela largura real, estado vazio `Overlay.empty`, selos de categoria XDG em português.
- [x] **Overlays:** Rede, Bluetooth e Toast truncam pela largura medida e registram prévia; snapshots incluem Rede/Bluetooth/Toast.
- [x] **Configurações:** botão de exibição do widget em caixa normal ("Na barra"/"Oculto"); tamanhos de texto pelos tokens.


### Milestone 21: Configurações sem Arestas ✅
**Goal:** Todo controle do menu tem efeito real, conta como alteração só quando muda algo e desfaz em um passo.

- [x] **Alterações pendentes reais:** set de objeto e boot podam overrides iguais ao `config.json` (aplicar um formato gravava `bar.geometry`/`styling_scope` inteiros e o rodapé acusava dezenas de "alterações"); `reload_from_config`/`load_profile` também podam.
- [x] **Chaves canônicas:** `dockMagnification` → `dock.magnification` (conta e restaura com a página Dock); `secondPrecision` → `bar.clock.show_seconds` (o sinal de hora do engine e o widget leem a mesma chave — restaurar Hora e Data não deixa mais segundos presos). Overrides legados migram no boot.
- [x] **Launcher:** `launcher.clear_on_close` deixou de ser inerte (desligado retoma a última busca).
- [x] **Barra:** "Vagas por seção" saiu (vagas 4–6 nunca recebiam widget e 1–2 escondiam widgets calados; contrato fixo 3×3); arredondamento topo/base num passo de desfazer, e "pílula − passo" volta a um raio real; cor própria da borda entra em "Restaurar página".
- [x] **Robustez:** página de widget com erro mostra o erro (antes caía calada na página genérica); confirmação em 2 cliques confere o prazo no clique; Sistema lista todas as chaves alteradas; Notificações/Clima restauram as chaves `notifications.daemon`/`services.weather*`.
- [x] **Varredura:** teste aciona os ~2000 handlers de todas as páginas/abas (clique, slider, campo, soltura) e exige o menu de pé sem página de erro.

### Milestone 22: Polimento de Interação ✅
**Goal:** Cliques e teclas fazem o que o usuário espera, sem estados mortos.

- [x] **Overlays:** dia selecionável no Calendário; "Procurar redes agora" na Rede; título com botão fechar; item `selected`.
- [x] **Barra:** respiro entre vagas com widget; bateria abre Energia, disco abre a pasta pessoal; `on_primary` por contraste WCAG.
- [x] **Transitórios:** Toast/OSD não fecham com o ponteiro em cima (`held_popup_deadline`).
- [x] **Launcher:** Tab/Shift+Tab e Alt+1..6 trocam categoria; o engine repassa teclas ao `Keys.on` em todo overlay.
- [x] **Ações:** `notification:invoke:<id>` (clique no Toast/central emite `ActionInvoked(id, "default")` + `NotificationClosed(id, 2)`; fechar também emite `NotificationClosed`); `weather:refresh` (clique padrão do clima invalida o cache; nova consulta no próximo poll).

---

### Milestone 23: Sincronização de Overlays, Teclado & Configurações (Novembro 2026) ✅
**Goal:** Fechar lacunas de overlays, navegação por teclado, prévias interativas e ondas S1–S4 das Configurações com testes e gates rápidos.

- [x] **Atalhos nos overlays (`core/keys.luau`):** Atalhos contextuais via `Keys.on(...)` em Audio (`m` mudo, `+/-` volume), Calendar (`Left`/`Right`/`PageUp`/`PageDown` meses, `t` hoje), Media (`Espaço`/`p` play-pause, `Left`/`Right` faixas), Clipboard (`Ctrl+F` foca busca, `Esc` limpa/fecha, `Enter` copia o primeiro item), Network (`r` rescan Wi-Fi), Bluetooth (`r` scan/parear).
- [x] **Overlay de Bateria (`overlays/Battery.luau`):** Menu dedicado aberto pelo widget exibindo nível de carga, tempo estimado restante, estado de carregamento, saúde percentual, contagem de ciclos e seletor de perfil de energia (`power-profiles-daemon`).
- [x] **Pareamento Bluetooth (`overlays/Bluetooth.luau`):** Busca assíncrona, pareamento, conexão e esquecimento de dispositivos via `bluetoothctl`, com alerta de bateria baixa para periféricos conectados.
- [x] **Posição MPRIS sob demanda (`Zenith.Services.MediaPosition()`):** Progresso de reprodução sob demanda para barra interativa no overlay de Mídia (isolado no overlay para evitar bloqueio D-Bus na barra).
- [x] **Página de Atalhos (`settings/pages/shortcuts.luau`):** Referência centralizada de navegação por teclado na shell e nos overlays (somente leitura).
- [x] **Opções novas de widgets na barra:**
  - `caffeine`: desligamento automático (`bar.caffeine.duration_min`), aviso de expiração (`bar.caffeine.notify`) e estilos visuais de ícone (`bar.caffeine.icon_style`).
  - `recorder`: captura de áudio (`bar.recorder.audio`), taxa de quadros (`bar.recorder.fps`: 30/60), modo tela cheia vs seleção slurp (`bar.recorder.mode`), pasta de saída (`bar.recorder.dir`).
  - `keyboard`: formato do rótulo (`bar.keyboard.format`: sigla, nome ou bandeira) e tabela de apelidos customizados (`bar.keyboard.aliases`).
  - `bluetooth`: seletor de formato (`bar.bluetooth.format`: ícone, nome, nome+bateria) e alerta de bateria baixa de dispositivos.
  - `battery`: exibição opcional de tempo restante (`bar.battery.show_time`).
  - `brightness`: piso de segurança de rolagem (`bar.brightness.min_brightness`: 0–30%, default 5).
  - `disk`: seletor de formato de exibição (`bar.disk.display`: percent/free/used).
  - `network`: exibição opcional da intensidade do sinal Wi-Fi (`bar.network.show_signal`).
  - `weather`: toggle de exibição do nome da cidade (`bar.weather.show_city`).
- [x] **Ondas S1–S4 das Configurações (`docs/audits/settings_gaps_2026-11.md`):**
  - *Onda S1:* Stepper de `bar.geometry.padding_vertical`, fundo assimétrico (`bar.styling_scope.asymmetric_left_bg`), `autohide` da cápsula, família tipográfica `appearance.fontUI`, consolidação declarativa do Launcher em `config.json` e geometria padrão de overlays (`overlays.geometry.{gap,margin_side}`).
  - *Onda S2:* Bluetooth com formato e alerta de bateria, Caffeine com timer e estilos, Clipboard com limites de itens/largura e limpeza de histórico (`cliphist wipe`) com confirmação.
  - *Onda S3:* Menu de Energia com seleção de botões visíveis (`overlays.power.show_*`), Logout do Hyprland e prazo de confirmação ajustável; Gravador com áudio, FPS, modo e diretório; Teclado com formatos e apelidos.
  - *Onda S4:* Busca do menu enriquecida com sinônimos e abertura imediata do primeiro resultado com Enter; prévias do Dock e Launcher registradas (`Overlay.register`); prévias dos overlays embutidas nas páginas de Volume, Rede, Mídia, Hora e Data, Bateria, Bluetooth e Clipboard.
- [x] **Ondas R1–R3 (settings_gaps_round2):**
  - *Onda R1 (Correções Críticas & Contraste):* Declaração canônica das 24 chaves e defaults em `config.json` (`5c1cef5`), seções com largura responsiva fluida (`width = "100%"`, `max_width = content_width` em `components.luau`, `fcc8fca`), contraste WCAG 2.1 no modo claro com bordas ≥ 3.0:1 (`#7c7f93`) e acentos Latte calibrados em `theme.luau` (`b5114e3`). (1.3 descartado: engine depende de `search_query`/`selected_index` no Store).
  - *Onda R2 (Hub, Prefixos & Catálogo):* Sincronização de `EXTRA_PREFIXES` (clipboard, power, telemetry, notifications), exclusões em `exclude_prefixes` (clima, monitor) e normalização de busca sem pontuação/hífen em `registry.luau` (`4386b6f`), catálogo de modelos prontos para widgets personalizados em `custom.luau` (`74af464`), prévia da central de notificações em `notifications.luau` com amostras inertes (`b3bd7b4`).
  - *Onda R3 (Widgets, OSD & Posicionamento Adaptativo):* Prévia do OSD e piso de segurança de brilho (`bar.brightness.min_brightness` 0–30%) em `brightness.luau` + padronização de seções em `power.luau` (`657eb2b`), intensidade de sinal Wi-Fi opcional (`bar.network.show_signal`) em `network.luau` (`8eb2224`), posicionamento adaptativo de dropdowns alinhados à seção do widget de origem (`overlays.position_mode = "auto" | "fixed"`) em `core/overlay.luau` (`0fde648`). (4.1 e IP da 4.2 descartados: `bar.disk.display = "free"` e `bar.network.label_mode = "ip"` já existiam).
- [x] **Gates rápidos e sccache:** `sccache` integrado na devShell do Nix Flake; atalhos `just gate` (validação Luau/Python em segundos) e `just gate-rust <crate>` para iteração ágil dos workers.
- [x] **Dock (`overlays/Dock.luau`):** lista de fixados vazia é válida; fixar app aberto resolve o executável real pelo índice do Launcher; clique do meio configurável (`dock.middle_click_action`, padrão nova janela); reordenar fixados na página; até 3 pontos por janela (`dock.multi_window_indicator`) e clique que alterna o foco entre as janelas do app.
- [x] **Launcher:** calculadora com parser próprio (`launcher.enable_calc_mode`), busca web como último item (`launcher.web_search_fallback`, `launcher.web_search_engine`), Ctrl+N/P/J/K, `launcher.tab_behavior`, zerar contadores de abertura; lista rola acima do rodapé.
- [x] **Estética:** alturas dos overlays derivadas do conteúdo; página Barra fluida; rótulos de seção em maiúsculas (com acentos), bordas sutis, botões de perigo e cabeçalho tingido em `core/overlay`.
- [x] **Renderer:** RUNPATH de libGL no deploy; GPU opt-in via `ZENITH_RENDERER=gpu`.
- [x] **Pendências de engine:** texto no pipeline GLES e cápsula do `notch_hugger` em telas estreitas (ver Milestone 24).
- [x] **Launcher (ranking e janelas):** acrônimos ("gc" → Google Chrome) e tolerância a typos (Damerau–Levenshtein, ≥ 4 chars) em `zenith-services/src/launcher.rs`; frequência × recência pesa também com busca (`launcher.score_frequency_boost`), o engine grava `ui.launcher.last.<chave>` e envelhece os contadores (×0,9 acima de 1000); prefixo `@` e seção "Janelas" focam janelas abertas (`launcher.enable_windows_search`, `focus:` conta na seleção).
- [x] **Dock (menu e engine):** clique direito abre `overlays/DockMenu.luau` (janelas do app, nova janela, fixar, fechar todas; `dock.enable_context_menu`), lógica de fixados em `core/dock_pins.luau`; `Zenith.action(...)` deixa callbacks Luau pedirem ações do engine (`popup:toggle:X`); `dock.autohide_mode` (`intellihide`/`always`), `dock.autohide_delay_ms`, indicador recolhido na cor `ephemeral:theme.primary`, `dock.magnification_scale`/`dock.magnification_radius`.
- [x] **Pendências de Dock/Launcher:** Desktop Actions XDG, dock lateral e multi-monitor (ver Milestone 24). Miniaturas de janelas seguem no backlog (exigem captura `hyprland-toplevel-export`).

### Milestone 24: Movimento & Paridade (Novembro 2026) ✅
**Goal:** Fechar as pendências de engine e de paridade com o Quickshell: GPU com texto, animação de layout, tela de bloqueio própria e dock em qualquer borda/monitor.

- [x] **Texto no GLES:** glifos posicionados na baseline (`gles::positioned_glyphs`; antes `line_top` + x somado duas vezes punham o texto fora do recorte). Teste `test_gles_glyphs_sit_on_baseline_inside_box`. GPU segue opt-in (`ZENITH_RENDERER=gpu`) até validação visual no desktop.
- [x] **`animate = true`:** Box com `id` anima posição/tamanho com mola entre layouts (`zenith_layout::apply_layout_animations`, barra e popups); pílulas de workspace e cápsula central usam.
- [x] **Notch em telas estreitas:** base flex = min(46% da saída, 680) sem `max_width`; `test_notch_capsule_wraps_content_on_narrow_outputs` (1024 e 1366 px).
- [x] **Tela de bloqueio (`overlays/LockScreen.luau`):** relógio, data, pontos da senha, "Verificando…", falhas e lockout; engine publica `ephemeral:lock.{authenticating,failures}`. `overlays.power.lock_mode = "zenith"` usa a tela da Zenith no menu de Energia (padrão segue `lock_command`).
- [x] **Dock:** `dock.position` (bottom|left|right; lateral em coluna, ampliação em y por transposição, faixa de revelar e colisão por borda) e `dock.monitor` ("" | "focused" | saída), recriando a superfície quando muda.
- [x] **Launcher:** dividido em `launcher/{apps,calc,windows,view}.luau` (overlay 1551 → ~630 linhas); Desktop Actions XDG indexadas (`AppEntry.actions`).
- [x] **Tema:** `Theme.elevation(0..3)` em `Overlay.item` e `C.section`; seção "Experimentais" da página Barra recolhível (`ui.settings.bar.show_experimental`).

---

### Milestone 25: Paridade de Overlays Avançados Clean Slate (Novembro 2026) ✅
**Goal:** Portar os overlays avançados remanescentes do ecossistema para a arquitetura limpa (*Clean Slate*), operando com tokens semânticos de tema, cálculo dinâmico de altura sem faixas vazias, atalhos via `Keys.on`, suporte a preview e 100% de cobertura com testes anti-regressão.

- [x] **Overlay USB & Mídias Removíveis (`overlays/USB.luau`):**
  - Listagem de pendrives e discos de bloco via `udisks2` / `Zenith.Storage.get("usb_devices")`.
  - Ações de montagem, desmontagem e ejeção segura (`udisksctl mount/unmount/power-off -b`).
  - Amostras em preview inerte e tratamento de estado vazio.
  - Teste: `tests/test_usb_overlay.py` (10 asserções automatizadas).
- [x] **Overlay Monitor do Sistema (`overlays/SystemMonitor.luau`):**
  - Telemetria de hardware em tempo real (CPU, RAM, Armazenamento raiz `/`) com barras de progresso `Overlay.meter`.
  - Atalho tátil para lançar utilitário completo no terminal `foot -e htop`.
  - Teste: `tests/test_system_monitor_overlay.py` (10 asserções automatizadas).
- [x] **Overlay Central de Controle (`overlays/ControlCenter.luau`):**
  - Grade unificada de toggles rápidos táteis: Wi-Fi, Bluetooth, Modo Escuro (`Store`) e Não Perturbe (`Store`).
  - Sliders compactos interativos para Volume do Sistema e Brilho da Tela.
  - Teste: `tests/test_control_center_overlay.py` (11 asserções automatizadas).
- [x] **Overlay Dynamic Island HUD (`overlays/DynamicIsland.luau`):**
  - Pílula flutuante de topo central com largura adaptativa (380-420 px) e altura derivada do conteúdo.
  - Alternância contextual entre estado de mídia MPRIS (controles de reprodução), alertas/OSD e repouso.
  - Teste: `tests/test_dynamic_island_overlay.py` (11 asserções automatizadas).
- [x] **Overlay Exposé / Window Switcher (`overlays/Expose.luau`):**
  - Visão geral de janelas abertas do Hyprland com filtro por workspace, busca rápida em tempo real e foco por clique (`focus:<address>`).
  - Teste: `tests/test_expose_overlay.py` (13 asserções automatizadas).
- [x] **Overlay Scratchpad Drawer (`overlays/Scratchpad.luau`):**
  - Gerenciador de janelas em workspaces especiais do Hyprland (`togglespecialworkspace`, mover de volta para workspace ativo, foco direto).
  - Teste: `tests/test_scratchpad_overlay.py` (8 asserções automatizadas).
- [x] **Validação no Engine Rust (`crates/zenith-runtime`):**
  - `test_overlays_evaluate_with_window_meta` cobrindo todos os 20 overlays simultaneamente no runtime Luau nativo com âncoras e dimensões válidas.

---

### Milestone 26: Paridade 100% dos Overlays & Configurações Clean Slate (Novembro 2026) ✅
**Goal:** Alcançar 100% de paridade com o ecossistema legado, portando os overlays restantes (`DesktopCanvas` e `ScreenDraw`), integrando-os de ponta a ponta no menu de configurações com previews inertes e testes anti-regressão, e expandindo a validação do runtime nativo para 22 overlays.

- [x] **Overlay Desktop Canvas (`overlays/DesktopCanvas.luau`):**
  - Superfície central com widgets de área de trabalho sobre o wallpaper (relógio gigante, previsão climática e notas rápidas com suporte a preview).
  - Teste: `tests/test_desktop_canvas_overlay.py` (13 asserções automatizadas).
- [x] **Overlay Screen Draw (`overlays/ScreenDraw.luau`):**
  - Barra de ferramentas de anotação com integração `gromit-mpx` (pincel, limpar, desfazer, visibilidade), atalho `Esc` via `Keys.on`, preview inerte e geometria justa.
  - Teste: `tests/test_screen_draw_overlay.py` (10 asserções automatizadas).
- [x] **Evolução do Menu de Configurações (`settings/`):**
  - Adicionadas seções "Área de Trabalho (Desktop Canvas)" e "Anotações na Tela (Screen Draw)" em `settings/pages/overlays.luau` com `C.overlay_preview`.
  - Atalho `Esc` documentado no grupo Screen Draw em `settings/pages/shortcuts.luau`.
  - Novas palavras-chave (`"canvas"`, `"desktop"`, `"desenho"`, `"screendraw"`, `"gromit"`) registradas em `settings/registry.luau`.
  - Configurações canônicas adicionadas a `config.json` em ordem alfabética estrita.
  - Teste: `tests/test_settings_canvas_screendraw.py` (4 asserções automatizadas).
- [x] **Validação no Engine Rust (`crates/zenith-runtime`):**
  - `test_overlays_evaluate_with_window_meta` cobrindo todos os 22 overlays concorrentemente no runtime Luau nativo.

---

### Milestone 27: Ações de Overlays, Polimento de Telemetria e Tipagem Estrita Luau (Novembro 2026) ✅
**Goal:** Expandir o catálogo unificado de ações do usuário (`core/actions.luau`), unificar os botões táteis de alternância de overlays nas configurações, refinar limiares configuráveis de telemetria e aplicar tipagem estrita com testes de anti-regressão.

- [x] **Catálogo Unificado de Ações (`core/actions.luau` & `settings/pages/overlays.luau`):**
  - Registro de ações `popup:toggle:<Overlay>` para todos os novos overlays (`ControlCenter`, `SystemMonitor`, `USB`, `Expose`, `Scratchpad`, `DesktopCanvas`, `ScreenDraw`).
  - Adição de botões táteis dedicados "Abrir <Overlay>" em cada seção de `settings/pages/overlays.luau` utilizando `Zenith.action("popup:toggle:...")`.
- [x] **Polimento de Telemetria & Monitor do Sistema (`overlays/SystemMonitor.luau` & `bar/telemetry.luau`):**
  - Limiares dinâmicos de alerta (`cpu_warning_pct` / `cpu_danger_pct`) e comando customizável de terminal (`overlays.system_monitor.terminal_command`, padrão `foot -e htop`).
  - Ação de clique padrão do widget `bar/telemetry.luau` atualizada para abrir `popup:toggle:SystemMonitor`.
- [x] **Tipagem Estrita e Parâmetros (`overlays/USB.luau` & `overlays/ScreenDraw.luau`):**
  - Tipagem estrita com contrato de tipo `Device` e toggle `overlays.usb.show_size` em `USB.luau`.
  - Comando configurável de utilitário de desenho (`overlays.screen_draw.command`) em `ScreenDraw.luau`.
- [x] **Validação & Testes:**
  - Teste: `tests/test_ui_actions_and_typecheck.py` (8 asserções automatizadas) e regressões validadas em `tests/test_screen_draw_overlay.py` e `tests/test_bar_audit_sweep.py`.

---

### Milestone 28: Widget da Central de Controle na Barra e Página Dedicada (Novembro 2026) ✅
**Goal:** Introduzir o widget dedicado da Central de Controle na barra de status com alternância tátil rápida, integração no registro modular, defaults canônicos e página dedicada de configurações.

- [x] **Widget da Barra (`bar/control_center.luau`):**
  - Componente de barra com `--!strict`, moldura `Common.frame`, ícone temático (`󰕮`), tooltip descritivo e alternância direta via `popup:toggle:ControlCenter`.
  - Suporte a rótulo textual opcional ("Controles") controlado por `bar.control_center.show_label`.
- [x] **Registro e Defaults Canônicos:**
  - Registrado em `bar/widgets.luau` (seção `right`, vaga 3, ordem 1).
  - Defaults canônicos declarados em `config.json` em ordem alfabética estrita (`bar.control_center`).
- [x] **Página Dedicada de Configurações (`settings/pages/control_center.luau`):**
  - Página com `C.preview`, cartão de ativação `C.enable_card` e toggle para `bar.control_center.show_label`.
- [x] **Validação & Testes:**
  - Teste: `tests/test_control_center_widget.py` (5 asserções automatizadas) e validação de contagem em `tests/test_bar_widgets.py`.

---

### Milestone 29: Widget de Dispositivos USB na Barra e Página Dedicada (Novembro 2026) ✅
**Goal:** Disponibilizar acesso visual e status imediato de dispositivos USB e pendrives diretamente na barra de status, com reatividade fina e página dedicada de configurações.

- [x] **Widget da Barra (`bar/usb.luau`):**
  - Componente de barra com `--!strict`, consulta reativa de dispositivos conectados via `Zenith.Storage.get("usb_devices")` com fallback para `Common.service("Usb")`.
  - Ícone dinâmico por estado (montado `󰚞` vs não montado `󰌹`), opção de ocultar quando vazio (`bar.usb.hide_when_empty`), contador opcional de unidades (`bar.usb.show_count`), tooltip contextual com quantidade/estado e clique para `popup:toggle:USB`.
- [x] **Registro e Reatividade:**
  - Registrado em `bar/widgets.luau` com dependência de serviço `deps = { "Usb" }` (seção `right`, vaga 1, ordem 2), elevando o total para 21 widgets integrados.
  - Defaults canônicos declarados em `config.json` em ordem alfabética estrita (`bar.usb`).
- [x] **Página Dedicada de Configurações (`settings/pages/usb.luau`):**
  - Página com `C.preview`, cartão de ativação `C.enable_card` e controles para `hide_when_empty` e `show_count`.
- [x] **Validação & Testes:**
  - Teste: `tests/test_bar_usb_widget.py` (6 asserções automatizadas) e atualização da lista em `tests/test_bar_widgets.py`.

---

### Milestone 30: Serviço Nativo de Dispositivos USB no Engine Rust (Novembro 2026) ✅
**Goal:** Implementar o serviço nativo de telemetria e gerenciamento assíncrono de dispositivos USB e blocos removíveis no engine base Rust (`crates/zenith-services`), eliminando processos auxiliares de shell e garantindo segurança estrita nas chamadas de sistema.

- [x] **Serviço Nativo `Zenith.Services.Usb()` no Engine:**
  - Varredura síncrona e barata de `/sys/block` (removível ou link `/usb`; ignora loop/ram/zram/sr) e `/proc/mounts` (sem spawn de shell; `crates/zenith-services/src/usb.rs`), expondo a lista de dispositivos com metadados (nome, dispositivo, ponto de montagem, status montado e capacidade) diretamente à VM Luau.
  - Alimentação reativa em tempo real para o widget `bar/usb.luau` e o overlay `overlays/USB.luau`.
- [x] **Execução Segura de Operações de Disco via `udisksctl`:**
  - Ações de montagem (`mount`), desmontagem (`unmount`) e ejeção segura (`power-off`) despachadas pelo engine através de `Zenith.spawn` utilizando vetor estrito de argumentos (`argv`, sem interpolação em shell string), com `device` validado por `^/dev/[%w%-_]+$`.
- [x] **Testes:** unitários em `usb.rs` (árvore sysfs fake) e `test_widget_usb_service_mounted_count_and_empty` / `test_widget_control_center_toggle_label_and_disabled` no runtime.

### Milestone 31: Resiliência a Panic & Teste de Vazamento (Novembro 2026) ✅
**Goal:** Um panic isolado numa thread não pode derrubar o daemon em cascata, e o ciclo abrir/fechar overlays deve ter prova automatizada de ausência de vazamento.

- [x] **Locks resistentes a envenenamento:** `.read()/.write()/.lock().unwrap()` e `expect("...poisoned")` do código de produção de `zenith-runtime` (`lib.rs`, `storage.rs`, `reactive.rs`), `zenith-services` (`hyprland.rs`, `hypr_lua.rs`, `clipboard.rs`, `launcher.rs`, `network.rs`, `tray.rs`, `weather.rs`, `bluetooth.rs`) e `zenith-core/src/sync.rs` recuperam com `PoisonError::into_inner`. Testes: `test_poisoned_lock_recovery` (storage), `test_hyprland_state_poison_recovery` e testes de `sync.rs`.
- [x] **Teste de vazamento (checklist 10.3 automatizado):** `crates/zenith-runtime/tests/overlay_leak.rs` avalia todos os overlays (exceto Dock, LockScreen e ScreenFrame, que exigem superfícies próprias) + barra por 20 ciclos de aquecimento e 300 medidos, com Store reativo alternando; exige ΔVmRSS < 4 MB e sem crescimento linear entre janelas de 100 ciclos.

### Milestone 32: Cobertura de Módulos sem Testes (Novembro 2026) ✅
**Goal:** Fechar os módulos centrais que não tinham nenhum teste unitário.

- [x] **IPC (`zenith-cli/src/ipc.rs`):** roundtrip real de todos os `ShellCommand` por socket temporário, comandos malformados, stop/Drop removem o socket, permissão 0600; parse de `/proc` extraído para funções puras (`parse_vmrss_kb_from_status`, `parse_statm_heap_mb`).
- [x] **Renderer SHM (`zenith-render/src/shm.rs`):** bounds de paths (raios por canto, raios excedentes, dimensões ≤ 0) e pixels reais de `render_boxes` (cor, opacidade 0, `scale_factor`, `damage_rect`, cantos arredondados, buffer inválido → `Err`).
- [x] **Parser Luau→UiNode (`zenith-runtime/src/parser.rs`):** cores, dimensões, estilos, nós (Box/Text/TextInput/widgets/tipo desconhecido) e `WindowMeta`.
- [x] **`overlay_leak`:** removido o assert de tempo de parede (< 60 s), que falhava sob carga do host (83 s) sem relação com vazamento; asserts de memória mantidos.

### Milestone 33: Teclado Testável & Layout Modular (Novembro 2026) ✅
**Goal:** Tornar o roteamento de teclas testável e quebrar o maior arquivo do layout, sem mudar comportamento.

- [x] **`zenith-wayland/src/keyboard.rs`:** decisão separada dos efeitos — `KeyCtx` (estado copiável) + `route_key(ctx, keysym, utf8) -> KeyRoute` pura; `press_key` só monta o contexto, tenta `Keys.on` (Luau) e executa a rota. `input_focused` (passado ao Luau e que bloqueia a navegação por foco) segue estrito (`active && id == focado`); `text_input_target` reproduz a regra antiga da edição (`id == focado || active`). 13 testes de rota + `key_name`.
- [x] **`zenith-layout/src/lib.rs` (2863 linhas) → `types`, `interaction`, `animation`, `engine`, `tests`:** movimento mecânico (conjunto de linhas idêntico), API pública inalterada via `pub use`.
- [x] **`test_notch_capsule_wraps_content_on_narrow_outputs`:** desliga o widget `window` no script — o título vinha do Hyprland vivo e a largura variava com a janela focada (falha não determinística em 1024 px).


### Milestone 34: Ações Nativas de Serviços na Config (Novembro 2026) ✅
**Goal:** Tirar `bluetoothctl`/`nmcli`/`wpctl`/`pactl`/`playerctl` da config Luau: os overlays chamam o engine, que já fala D-Bus.

- [x] **BlueZ (`zenith-services/src/bluetooth.rs`):** `scan` (`StartDiscovery`/`StopDiscovery` + `GetManagedObjects` → `DiscoveredDevice {mac,name,paired}`), `pair_trust_connect` (`Pair` tolera `AlreadyExists`, `Trusted = true`, `Connect`) e `remove` (`Adapter1.RemoveDevice`). Some o parse de texto de `bluetoothctl devices` no Luau.
- [x] **NetworkManager (`network.rs`):** `disconnect` (`DeactivateConnection` da conexão ativa com o `Id`), `forget` (`Settings.Connection.Delete` por `connection.id`), `request_scan` (`Device.Wireless.RequestScan`; `NotAllowed` = varredura recente) e `connect_hidden_wifi_async` (argv `hidden yes`, sem shell).
- [x] **Áudio (`audio.rs`):** microfone real (`AudioService::source`, antes o overlay lia `audio.source.volume` do Store — valor inventado), streams por app (`streams`, `pactl -f json` parseado com `serde_json` no Rust) e setters na fila do worker. **Bug corrigido:** a fusão de volumes do worker consumia e descartava um `Mute`/`DefaultSink` que chegasse logo após um volume; `coalesce_commands` só funde volumes consecutivos do mesmo alvo.
- [x] **MPRIS (`mpris.rs`):** `shuffle`, `loop` (None → Track → Playlist), `volume_up/down` (Volume do player; sem suporte → volume do sistema), `seek_forward/back` (±10 s) e `set_position` (`SetPosition` com `mpris:trackid`; sem ele, `Seek` relativo).
- [x] **Runtime (`native_actions.rs`):** `Zenith.Services.*` novos; tarefas longas no worker pool com `Zenith.Promise` (`TaskOutput::Json` → tabela). `MUTATING_ACTIONS` inertes em `new_isolated()`.
- [x] **Config:** `Bluetooth`, `Network`, `Audio`, `Media`, `RecordingHud`, `bar/volume`, `bar/media` migrados; guarda `tests/test_native_service_actions.py` impede regressão.

### Milestone 35: `zenith-wayland/src/lib.rs` Modular (Novembro 2026) ✅
**Goal:** Quebrar o maior arquivo do workspace (5034 linhas) sem mudar comportamento, como o M33 fez no `zenith-layout`.

- [x] **`lib.rs` (5034 → 1114 linhas):** fica `WaylandApp` (struct + `init`), estado de hover/tooltip, recarga de scripts e idle-inhibit. O `impl WaylandApp` foi repartido por área em `bar`, `autohide`, `dock`, `popup`, `osd`, `focus`, `draw` (pipeline SHM/GPU, damage, subsuperfícies), `actions` (`execute_action`) e `session_lock` (+ `Dispatch` do ext-session-lock e PAM, reexportado `verify_pam_password`); `protocols` (delegates SCTK e `Dispatch` de data device/escala/viewporter/gestos/idle/cursor) e `handlers` (Seat/Compositor/Output/Shm/LayerShell).
- [x] **Movimento mecânico verificado por script:** multiconjunto de linhas não vazias idêntico (só entram cabeçalhos `//!`, `use super::*`, wrappers `impl WaylandApp` e `mod`); itens privados movidos viram `pub(crate)` (7 métodos + 2 funções do PAM). Módulo de desenho chama-se `draw` (o crate já reexporta `zenith_render as render`).

### Milestone 36: Auditoria de Shell na Config (Novembro 2026) ✅
**Goal:** Nenhum dado vindo de fora (janela, dispositivo, busca, emoji) concatenado numa string de shell.

- [x] **Auditoria:** os `bash -c` da config já passavam dados como `$1` (QR do Wi-Fi, wl-copy da Mídia/Tradutor, scripts de wallpaper por argv). O risco estava nas ações `cmd:` montadas com `..`: `cmd:wl-copy <classe>` e `cmd:killall -9 <classe>` no DockMenu (classe de janela é controlada pelo app → `x;rm -rf ~` executaria), ID do KDE Connect, URL de busca, emoji/símbolo/cálculo no Launcher (um `'` quebrava a citação).
- [x] **Engine:** ações `copy:<texto>` e `open:<alvo>` (argv, sem shell; `spawner::data_action_argv`), contadas em `actionable_indices`; `spawn_enabled` deixa `cmd:`/`copy:`/`open:` inertes em `new_isolated()`.
- [x] **Config:** Launcher (cálculo, busca web, emoji, símbolo, prévia), DockMenu (copiar classe; SIGKILL por `Zenith.spawn("killall", {"-9", "--", classe})`), KDE Connect (ID só `[%w_]`). Botões "Terminal" usam `Strings.shell_quote` em vez de apagar aspas (comando `echo 'a b'` chegava como `echo a b`).

### Milestone 37: Onda de Uso Diário (Novembro 2026) ✅
**Goal:** Conferir o que se usa todo dia no desktop real (1366×768, SHM) e corrigir o que não funcionava como devia.

- [x] **`just smoke` (`scripts/daily-smoke.sh`):** sway headless + D-Bus de sessão isolados (ambiente preparado ANTES do barramento: serviços ativados não alcançam o Wayland/Hyprland reais; encerrados no fim). Abre os 36 overlays e fotografa (grim), notificação real, serviços nativos via `zenith eval`, recarga; falha com ERROR/panic no log. RSS por overlay em `target/smoke/rss-per-overlay.txt`.
- [x] **Memória (Clipboard +68 MB):** `ImageService` decodificava raster em resolução cheia (captura 1920×1080 = 8,3 MB numa miniatura) e o cache limitava por quantidade. Agora `fit_to_target` reduz ao tamanho da caixa (média por área ponderada pelo alfa), cache ≤ 32 MB e ≤ 128 entradas com LRU por acesso; PNG indexado/16 bits normalizado (antes falhava/era lido errado). RSS após os 36 overlays: 146 → 72 MB (o serviço tem `MemoryHigh=120M`).
- [x] **Abertura de popups:** a mola escalava cada caixa em torno do próprio centro (cartão encolhia ~40 px, texto não: rodapé do Launcher "vazava"); `zenith_render::spring_rect` aplica uma transformação em torno da raiz (SHM e GLES). Imagens decodificadas no tamanho final da caixa: antes cada frame da mola re-rasterizava todo ícone SVG (abertura em câmera lenta).
- [x] **Modo Jogo:** `Zenith.dispatch("animations"/"blur")` não é dispatcher (log: "unknown dispatcher"); `Services.HyprKeyword("animations:enabled"|"decoration:blur:enabled", ...)`. `HyprlandService::keyword` passa a devolver erro fora do Hyprland/sem socket.
- [x] **Textos:** `Signals.Date` em pt-BR (`SystemService::format_date_pt`, "Qua, 18 Nov" — era "Wed, Nov 18"); `MediaSnapshot` sem player tem título vazio (o ControlCenter exibia cartão falso "No Media Playing" com botões inertes).
- [x] **Diagnóstico de crash:** `strip = "debuginfo"` no release mantém a tabela de símbolos (3 abortos "panic in a function that cannot unwind" de 10–13/11 só mostravam `zenith + 0x…`).
- [x] **CPU ociosa ~20% no desktop real (preset com cápsula `animate`, `auto_width_center`):** texto ligado a sinal (CPU/RAM) muda de largura a cada tick → cápsula varia 2–6 px → mola de 250 ms reinicia → relayout + shaping (com fallback de fonte falhando, "Noto Sans Symbols2") a cada frame. Correções: `Text.width_template` (largura do modelo, ex. `"100%"`, `"00:00"`) nos números da barra; `apply_layout_animations` encaixa variações ≤ `SNAP_PX` (2 px) sem mola; memo de largura de texto no layout (`TEXT_WIDTH_MEMO`). Medido com o `storage.json` real: 10% → 0,2%.
- [x] **Latência por tecla do Launcher (~25 ms → 2,40 ms média / 4,63 ms P95 em `--release`):** cache persistente em `Apps._runtime_cache` (snapshot de config por `Store.version()`, `whole_index`, `filtered_apps`, linhas não selecionadas), `Services.Clients()` sob demanda + pré-normalização, pré-computação lowercase/acrônimo e seleção top-K (`select_nth_unstable_by`) em `LauncherService`, pré-alocação de tabelas no binding FFI, e reescrita em passagem única (`parse_style_and_extras`) no `parser.rs` eliminando ~37 mil lookups `tbl.get` por tecla. Gate determinístico: `bench_launcher_keystroke_latency` (`tests/tests/bench_hot_reload.rs`, SLA P95 < 5 ms em release).

### Milestone 38: Polimento Estético "Aurora & Hairline" & Geometria SHM (Novembro 2026) ✅
**Goal:** Unificar 100% da interface (renderizador SHM, barra, primitivas, Launcher, Configurações e todos os 20+ overlays) sob a linguagem visual "Aurora & Hairline", eliminando imperfeições geométricas, bordas duras e inconsistências entre modos claro e escuro.

- [x] **Renderizador SHM (`crates/zenith-render/src/shm.rs`):** arcos circulares reais por curvas de Bézier cúbicas (`KAPPA = 0.55228475`) em `build_rect_path_radii` (elimina achatamento parabólico em círculos/pílulas/thumbs), bordas com recuo de 0,5px (`inset stroke`) sem corte em superfícies ancoradas em `(0, 0)`, sombras/brilhos quadráticos de 3–8 passos respeitando `corner_radii`, `Slider` e `Switch` táteis (sombra, anel, núcleo de destaque, gradiente no switch ativo e `clip_mask`), tooltips neutros com sombra suave. Testes: `test_rounded_rect_uses_cubic_circular_arcs`, `test_inset_border_at_origin_stays_inside_canvas`, `test_slider_and_switch_respect_clip_mask_and_switch_gradient`.
- [x] **Barra & Primitivas (`bar/common.luau`, `bar/init.luau`, `core/overlay.luau`):** pílulas da barra com `Theme.hairline`, gradiente tátil `control` e `hover_border_color`; ilhas da barra com `Theme.hairline`, leve gradiente de vidro e `gap = sc(6)` impedindo colisão em 1366px; `Overlay.item`/`chip`/`search`/`icon_button` (26×26) e emblema circular tonal em `Overlay.empty`. Teste: `tests/test_ui_polish_wave1.py`.
- [x] **Overlays diários (`ControlCenter`, `Media`, `Weather`, `SystemMonitor`, `Notifications`, `Audio`, `Network`, `Battery`):** eliminação de `Theme.border` em favor de `Theme.hairline`, gradientes `sheen`/`soft`/`control`, alinhamento tabular `Theme.mono` + `width_template`, correção do ícone play/pause no `ControlCenter` (`status == "Playing"`), gating do espectro CAVA em `Media` com barras verticais `radius.xs`, polegares de slider claros no modo claro. Teste: `tests/test_ui_polish_wave2_overlays.py`.
- [x] **Launcher & Configurações (`overlays/Launcher.luau`, `launcher/{view,preview}.luau`, `settings/init.luau`, `settings/pages/bar.luau`):** moldura translúcida `glass` com aro aurora nas duas colunas do Launcher, ícone real do app no `PreviewPanel`, divisória hairline acima do rodapé transparente, fim de `font_size` numéricos crus; marca `ZENITH SHELL` em aurora + brilho, item ativo ancorado na sidebar, cartões de formato com gradiente tátil e metadados em `Theme.mono`. Teste: `tests/test_ui_polish_wave2_launcher_settings.py` + `tests/test_ux5_launcher_list.py`.
- [x] **Overlays secundários (`WorkspaceSwitcher`, `Expose`, `Wallpaper`, `Utility`, `CheatSheet`, `WindowLayout`, `Translator`, `Phone`, `RecordingHud`, `Scratchpad`, `ScreenDraw`, `AiChat`):** unificação completa de `Theme.hairline`, keycaps e cronômetros em `Theme.mono`, contraste `Theme.on_primary` no badge `ATIVO` do `WorkspaceSwitcher`, superfícies táteis `accent`/`soft`/`control`. Teste: `tests/test_ui_polish_wave3_secondary.py`.
---

## 📊 Acceptance Criteria & Benchmark Gates

| Metric | Target | Current Status | Gate Status |
| :--- | :--- | :--- | :--- |
| **Memory Footprint (VmRSS)** | `< 15.0 MB` | **≈21 MB RSS / 16 MB PSS (SHM)** | ❌ meta revista (medido com `just measure-rss`) |
| **Config Reload Latency** | `< 10.0 ms` | **6.1 ms médio / 7.5 ms p95 (barra real)** | ✅ PASSED |
| **Cold Startup Time** | `< 50.0 ms` | **~24 ms** | ✅ PASSED |
| **Vector AA Rendering** | Sub-pixel clean | `tiny-skia` + `cosmic-text` | ✅ PASSED |
| **Interactive Clicks** | Instant pointer hit-test | Hit-testing + Luau actions | ✅ PASSED |
| **Hyprland IPC Events** | `< 2 ms` response | Sub-ms socket2 streaming | ✅ PASSED |
| **Secondary Overlays** | Zero flicker layer-shell | Fast layer-shell overlays | ✅ PASSED |
| **NixOS Flake Integration** | Pure build, devShell ok | Flake & Home Manager ready | ✅ PASSED |
| **Hardware GPU Pipeline** | EGL / GLES 3.0 120Hz | Native EGL + SDF Shaders + Atlas | ✅ PASSED |
| **Partial Damage Tracking** | glScissor + damage_buffer | EXT/KHR swap damage + dirty_rect | ✅ PASSED |
| **Monitor DPMS Power Save** | 0.00% GPU on display sleep| MonitorLifecycleManager + pause | ✅ PASSED |
| **Kinetic Scroll & Gestos** | Smooth inertial physics | KineticScrollEngine + zwp_pointer_gestures | ✅ PASSED |
| **Advanced Text Editor** | Undo/redo + selection | TextEditorEngine + Spring cursor | ✅ PASSED |
| **Test Suite Coverage** | 100% green tests | **468/468 (`just ci`, 2026-11-13)** | ✅ PASSED |
