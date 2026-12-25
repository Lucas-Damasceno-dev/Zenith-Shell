# AGENTS.md — Protocolos, Arquitetura & Diretrizes para Agentes Autônomos

> **Documento Normativo do Repositório Zenith-Shell**  
> **Público:** Agentes de IA (Antigravity CLI, Hermes, Claude, Copilot, Subagentes Especialistas) e Desenvolvedores Core.  
> **Status:** Ativo / Vigente

---

## 1. Visão Geral & Identidade do Projeto

O **Zenith-Shell** é uma engine e interface desktop autônoma de altíssima performance para Wayland (otimizada para Hyprland), desenvolvida em **Rust (Engine Base v3)** com camada declarativa e lógica de usuário em **Luau** (VM `mlua` com heap limitado e orçamento de execução).

- **Memória (medida, `just measure-rss`):** pipeline SHM em sway headless (`meu-nixos`, 148 SVGs `resvg`) = `31.5 MB VmRSS` / `24.3 MB PSS` e CPU ociosa `0.6%`; com GPU (EGL/Mesa) o RSS sobe (≈ 88 MB observado no v0.2.0 sob Hyprland). Não declare números sem medir.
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
   - O código legado com os 140+ arquivos e widgets anteriores está 100% preservado no branch histórico `backup/zenith-luau-v1`.

---

## 3. Mapa dos Crates da Engine Base v3 (`crates/`)

```text
crates/
├── zenith-core/        # Tipos compartilhados, física de molas (Springs), KineticScroll, ReloadCoalescer (debounce inotify), tratamento de erros
├── zenith-services/    # Telemetria de hardware (CPU + temp sysfs hwmon/thermal, GPU Linux DRM AMD/Intel, NetStats RX/TX), áudio PipeWire, MPRIS (posição em cache), zbus (D-Bus), Compositor agnóstico (`WindowAction`: Hyprland/Niri/Sway), Distro/NixOS, Bluetooth, Weather (7d + precip_prob), CAVA
├── zenith-layout/      # Flexbox/Grid via Taffy 0.14, cosmic-text sizing, TextEditorEngine, bounded scrolling
├── zenith-render/      # Pipeline gráfico standalone (GLES 3.0 shader blur, tiny-skia SHM, texture atlas, image cache)
├── zenith-runtime/     # Luau VM (mlua), parser, security/lockout, sinais reativos (Zenith.signal), Storage (Zenith.Storage), async worker pool
├── zenith-wayland/     # SCTK 0.19, wlr-layer-shell, EGL 1.5 Wayland platform display (`egl.rs`), pointer, keyboard, gestures, monitor DPMS, headless test engine
│                       # lib.rs = WaylandApp + init; impl por área: bar, autohide, dock, popup, osd, focus,
│                       # draw (pipeline/damage), actions, session_lock (+PAM), protocols (Dispatch), handlers (SCTK)
└── zenith-cli/         # Daemon binário principal, socket IPC UNIX, inotify watcher, `doctor`/`init` (`doctor.rs`), inspeção de telemetria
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
│   ├── formats.luau        # 15 presets estáveis (padrão: `quickshell`; `status = "stable"`); Formats.apply
│   ├── widgets.luau        # Registro: id, módulo, vaga padrão e `deps` (serviços); render memoizado por assinatura
│   ├── common.luau         # Common.frame (moldura ÚNICA de todo widget), separator, tamanhos, serviços
│   ├── custom.luau         # Widget personalizado: saída de comando (sh -c via Zenith.spawn), N instâncias
│   └── <id>.luau           # app_launcher, clock, telemetry, workspaces, window, volume, network, battery, media, tray,
│                           # bluetooth, brightness, keyboard, notifications, power, weather, clipboard,
│                           # recorder, caffeine, disk, control_center, usb, overview, privacy, pomodoro,
│                           # taskbar, kdeconnect, utility, degraded (29 widgets; pomodoro/taskbar com
│                           # `default_enabled = false`, como os FeatureFlags da Quickshell)
│
├── core/
│   ├── store.luau          # Store sobre Zenith.Storage, SEM cache próprio; subscribe → unsubscribe;
│   │                       # reset(prefixo) / overrides() / modified_count / sync_to_config;
│   │                       # histórico undo/redo/batch; perfis (save/load/delete_profile)
│   ├── actions.luau        # Catálogo de ações de clique (popup:toggle:X, media:, cmd:...) por widget
│   ├── keys.luau           # Atalhos por overlay (Keys.on) sobre o gancho __zenith_on_key do engine
│   ├── icons.luau          # Biblioteca vetorial oficial Rounded 2.0px (148 SVGs via resvg, 306 entradas GLYPH_BRIDGE) + emblema Sextante Orgânico (`Icons.emblem`)
│   ├── charts.luau         # Primitivas SVG puras via resvg 0.48 (ring_gauge 24x24, sparkline, range_bar, waveform com object_fit="fill" e cache 512) + keycap nativo
│   ├── theme.luau          # Papéis de cor + escalas + motor Matte Velvet Dinâmico Anti-VGA (`palette = "zenith"`); ver §4.3 Design System e docs/DESIGN.md
│   ├── overlay.luau        # Overlay.window/title/badge/button/icon_button/label/item/list/search/empty/meter
│   │                       # (segue bar.position; list = rolável com scroll_id; search = filtro em ephemeral:)
│   ├── hypr_apply.luau     # Catálogo Hyprland (53 opções), live apply (HyprKeyword), presets e overrides Lua
│   └── strings.luau        # Truncamento UTF-8 (texto não quebra linha no engine: trunque)
│
├── launcher/               # Lógica do overlays/Launcher.luau: apps (categorias, frecência), calc
│                           # (calculadora, url_encode), windows (busca "@" de janelas), view (cartões)
│
├── overlays/               # Cada overlay DECLARA sua Zenith.Window (anchor, margins, width, height,
│   │                       # keyboard, focus, auto_close_ms). O engine não tem geometria de overlay (35+ overlays):
│   ├── Audio.luau          # Mixer PipeWire/WirePlumber (Saídas, Entrada, Apps, Perfis) + aba EQ 10 bandas/7 presets + RNNoise (EasyEffects)
│   ├── Battery.luau        # Detalhes de carga, saúde, ciclos, capacidade projetada e perfil de energia
│   ├── Bluetooth.luau      # Adaptador Bluetooth: pareamento, conexão e remoção de dispositivos via bluetoothctl
│   ├── Calendar.luau       # Calendário mensal/semanal (`M | W`, hotkey `w`), agenda e Notas rápidas
│   ├── Clipboard.luau      # Histórico da área de transferência (cliphist) com busca e remoção
│   ├── ControlCenter.luau  # Central de controle com toggles rápidos (Wi-Fi, BT, DND, tema) e sliders de hardware
│   ├── DesktopCanvas.luau  # Widgets de área de trabalho sobre o papel de parede (compacto ou 3 cantos `corners`): relógio, clima, CPU/RAM/GPU e notas
│   ├── Dock.luau           # Dock flutuante layer-shell (dock.enabled): fixados + abertos com ampliação sob o cursor
│   ├── DockMenu.luau       # Menu de contexto do dock: focar, abrir nova janela, fixar/desafixar e fechar
│   ├── DynamicIsland.luau  # Ilha flutuante adaptativa de topo para alertas, status de mídia MPRIS e OSD
│   ├── Expose.luau         # Visão geral de janelas do Hyprland com filtro por workspace, busca rápida e foco
│   ├── Launcher.luau       # Lançador de apps em cápsula flutuante: busca fuzzy, categorias, calculadora e filtro "@"
│   ├── LockScreen.luau     # Tela de bloqueio (ext-session-lock/PAM): relógio, pontos de senha e lockout contra falhas
│   ├── Media.luau          # Controles de mídia MPRIS2 com metadados, botões de transporte e scrubber sob demanda
│   ├── Network.luau        # Redes Wi-Fi/Ethernet + tráfego RX/TX ao vivo (`Services.NetStats` + `Charts.sparkline`), varredura e conexão sem shell
│   ├── Notifications.luau  # Central e histórico de notificações (agrupamento por app + "Dispensar grupo", DND e limpeza em lote)
│   ├── OSD.luau            # HUD visual transitório para volume (com subtítulo do sink ativo) e brilho (auto_close_ms)
│   ├── Power.luau          # Menu de energia: bloqueio, suspensão, logout, reboot e desligamento com confirmação
│   ├── Scratchpad.luau     # Gaveta de gerenciamento e restauração de janelas em workspaces especiais do Hyprland
│   ├── ScreenDraw.luau     # Barra de ferramentas para anotação e marcação livre na tela via gromit-mpx
│   ├── ScreenFrame.luau    # Moldura perimetral contínua e trilhos laterais estilo cockpit (bezel rails)
│   ├── Settings.luau       # Janela centralizada de configurações com navegação lateral modular e busca
│   ├── SystemMonitor.luau  # Monitor de telemetria em tempo real (CPU+temp, RAM, Swap, GPU DRM+VRAM+temp, disco) com sparklines SVG e atalho htop
│   ├── Toast.luau          # Notificação flutuante transitória na tela quando nenhum outro overlay está aberto
│   ├── USB.luau            # Gerenciamento de pendrives e mídias removíveis (montagem/desmontagem via udisksctl)
│   │   ── Paridade Quickshell (antiga shell em /etc/nixos, branch `hyprland&&quickshell`) ──
│   ├── Weather.luau        # Clima (BarWeatherPopup): atual, sensação, vento, umidade, UV, sol, horária e 3 dias
│   ├── Utility.luau        # Hub de utilidades (UtilityMenu): capturas grim/slurp/swappy, gravação, OCR, cor, Lens
│   ├── RecordingHud.luau   # Pílula de gravação com cronômetro, pausar e parar (RecordingHudOverlay)
│   ├── Wallpaper.luau      # Galeria de wallpapers via random-wallpaper.sh (aplicar, favoritos, retema matugen)
│   ├── CheatSheet.luau     # Atalhos do Hyprland de `hyprctl -j binds` agrupados, busca e keycaps
│   ├── WorkspaceSwitcher.luau # Grade de workspaces com janelas/ícones (WorkspaceSwitcherPopup)
│   ├── Phone.luau          # KDE Connect via kdeconnect-cli: bateria, ping, tocar, enviar arquivo/clipboard
│   ├── ErrorLog.luau       # journalctl -p err + units com falha (alimenta o widget `degraded`)
│   ├── Translator.luau     # Tradutor (Google gtx via curl+jq, ou trans), seleção/clipboard
│   ├── DisplayIdentifier.luau # Número/nome/resolução grandes por saída (DisplayIdentifierOverlay)
│   ├── AiChat.luau         # Chat de IA lateral (agy -p / ollama run, como o ai_chat_runner.py da QS), markdown básico
│   └── WindowLayout.luau   # Snap/zonas da janela ativa (metades, terços, cantos, PIP) + flutuar/fixar/monitor
│
└── settings/
    ├── registry.luau       # FONTE ÚNICA da navegação: 15 categorias gerais em 6 domínios balanceados (visual, barra, paineis, widgets, hypr, system) + uma por widget de bar/widgets
    ├── init.luau           # Hub derivado do registro: rail 6 domínios (Alt+1..6), árvore, busca profunda, rodapé "N ajustes" → Modificadas, selo "modificado", pcall por página
    ├── components.luau     # page, preview, section, row, grid, toggle, chips, stepper, slider, button,
    │                       # icon_button, inline_row, accordion, text_field, action_field, color_picker,
    │                       # confirm_button, placement_card, drag_board, overlay_preview, widget_options, auto_page, error_page
    └── pages/              # 45 páginas dedicadas: app_launcher, appearance, bar, battery, bluetooth, brightness, bubbles, caffeine,
                            # clipboard, clock, control_center, custom, degraded, desktop, disk, dock, dynamic_island, home, hyprland,
                            # kdeconnect, keyboard, launcher, media, network, notifications, overlays (fallback), overview, panels,
                            # pomodoro, power, privacy, recorder, shortcuts, system, taskbar, telemetry, tools, tray,
                            # usb, utility, volume, wallpaper, weather, window, workspaces
```

- **Documentação & Design Showcase (`docs/`):** [`docs/DESIGN.md`](docs/DESIGN.md) (identidade visual oficial v1.0: Matte Velvet Orgânico, Rounded 2.0px, Sextante Orgânico, motor cromático dinâmico Anti-VGA), [`docs/CONCAVE_BEZEL_SPEC.md`](docs/CONCAVE_BEZEL_SPEC.md) (geometria côncava), [`docs/QUICKSHELL_VS_ZENITH_AUDIT.md`](docs/QUICKSHELL_VS_ZENITH_AUDIT.md) (auditoria comparativa Quickshell vs Zenith + primitivas `core/charts.luau`), `docs/design-lab/` (laboratório visual comparativo + `scripts/serve-design-lab.py`, validado por `tests/test_design_lab.py`) e `docs/design-showcase/` (catálogo HTML/JS interativo com 250 variações: 28×5 widgets, 20×5 popups, 5 launchers e 5 docks, validado por `tests/test_design_showcase.py`).

### 4.1. Catálogo de Presets da Barra (`bar/formats.luau`)
Cada preset declara `shape`; `bar/init` (e `ScreenFrame`) desenham pela forma. **15 presets estáveis** (os 4 antigos experimentais — `caelestia`, `split_notches`, `bezel_concave`, `bezel_rails` — estão promovidos para `status = "stable"`):
0. `quickshell` (bar, **padrão do `config.json`**): paridade com a barra da antiga shell Quickshell (`/etc/nixos`, branch
   `hyprland&&quickshell`): flutuante r16, gap 6, pílulas por widget. `styling_scope.auto_compact_width = 1366` liga o
   modo compacto em saídas com largura lógica ≤ 1366 px (Bar.qml `isCompactResolution`).
1. `continuous` (bar): borda a borda, sem margens, sem raio.
2. `floating` (bar): faixa afastada das bordas, cantos arredondados.
3. `island` (capsule): cápsula central em pílula.
4. `compact` (bar): perfil reduzido (24px).
5. `split_islands` (bar): 3 ilhas isoladas sem barra conectora.
6. `segmented` (bar): fundo individual por widget (bento).
7. `corner_hud` (bar): âncoras nos cantos, centro oculto.
8. `notch_hugger` (notch): cápsula central com topo reto colado à tela, base em U. Base flex = min(46% da saída, 680) via `Services.Screen()`, sem `max_width`: em telas estreitas a moldura cresce até envolver os widgets.
9. `asymmetric` (bar): bloco sólido à esquerda (`asymmetric_left_bg`), direita leve.
10. `autohide_dock` (capsule): cápsula com `bar.autoHide`.
11. `caelestia` (flush), `split_notches` (orelhas côncavas), `bezel_concave`, `bezel_rails` (todos promovidos para `status = "stable"`).
Formas coladas à tela (`notch`/`flush`/`split_notches`/`bezel_*`) usam **raio por canto**
(`border_radius = { top = 0, bottom = r }`): lado da tela reto, lado de dentro arredondado. Margens externas
do caminho `bar` são padding de um wrapper (margem no nó raiz é ignorada pelo layout). Cantos côncavos em
SVG recebem a cor da ilha com o alfa separado (`fill-opacity`: o resvg não lê `#rrggbbaa`).

### 4.2. Contrato de Alocação de Vagas (3 Seções × 3 Vagas)
- **Seções:** `left` (Esquerda), `center` (Centro), `right` (Direita).
- **Vagas:** `1`, `2`, `3` em cada seção.
- O painel [`settings/pages/bar.luau`](config/zenith/settings/pages/bar.luau) mantém escopo estrito de alocação de posições e geometria da barra. Sub-opções internas de cada widget residem estritamente em suas páginas dedicadas (`pages/<id>.luau`).
- **Novo overlay:** `overlays/<Nome>.luau` retornando `Overlay.window({...}, children)` (`core/overlay`); `zenith toggle <nome>` resolve sem diferenciar maiúsculas. Teste em `test_overlays_evaluate_with_window_meta`.
- **Novo widget:** registre em [`bar/widgets.luau`](config/zenith/bar/widgets.luau) (`id`, `module`, posição/vaga padrão, `deps`; `page`/`keywords` opcionais) e crie `bar/<id>.luau` usando `bar/common` (id raiz `zenith_<id>_widget`). Sidebar, busca, card na aba Clusters e cartão de estilo/ações saem **sozinhos** do registro; sem `settings/pages/<id>.luau` o widget ganha a página genérica (`C.auto_page`). Defaults em `config.json` e testes (`tests/test_bar_widgets.py` + `test_widget_*` em `crates/zenith-runtime/src/tests.rs`).
- **Nova página de configurações:** uma entrada em `Registry.general` ([`settings/registry.luau`](config/zenith/settings/registry.luau)) com `id`, `module`, `prefixes` (chaves restauradas por "Restaurar página" e contadas como modificadas), `exclude_prefixes` (chaves excluídas de restauração e do selo de modificado, ex.: serviços de clima e monitor em Sistema) e `keywords` (busca). A página é importada sob demanda e isolada por `pcall` (erro vira `C.error_page`). Páginas nunca importam `settings/init` nem desenham `TextInput` à mão (`C.text_field`).
- **Widget personalizado:** `Widgets.add_custom()` cria `custom_<n>` em `bar.custom_widgets` (opções em `bar.custom_<n>.*`: `command`, `interval_s`, `icon`, `label`, `show_label`, `show_icon`, `max_chars`). Um módulo (`bar/custom`) serve todas as instâncias: `render_at` passa o id como 2º argumento. `Widgets.all()` = fixos + personalizados (use-o, não `Widgets.list`, onde instâncias importam). A página `settings/pages/custom.luau` (vinculada à categoria `custom` em `Registry.general`) inclui catálogo de modelos prontos (uptime, IP público, VPN, temperatura da CPU, kernel, clima) quando nenhuma instância estiver selecionada.
- **Quadro de alocação:** `C.drag_board()` (aba Clusters) — grade por linha (`align_items = "stretch"`) alinha as 3 seções por vaga; fichas com `drag_id`, feedback de inserção via `hover_border_color` / `hover_background` e `on_drop` chamando `Widgets.place(id, seção, vaga, antes_de?)` (inserir antes da ficha-alvo; guarda contra auto-soltura); soltura em vaga vazia insere no fim e em "Ocultos" desabilita.
- **Opções comuns a todo widget** (aplicadas por `Common.frame`, editadas no cartão `C.widget_options` anexado por `C.page` ao fim de toda página de widget): `bar.<id>.style.background` = `auto|on|off`, `bar.<id>.style.tooltip` (ativo apenas quando `bar.tooltips = true`; default global `bar.tooltips = false` via `Common.tooltip`), `bar.<id>.actions.{click,right_click,middle_click}` = `default|none|<ação de core/actions>|custom` (+ `<gatilho>_command` → `cmd:`). `bar.<id>.order` ordena widgets que dividem a vaga (`Widgets.move`, setas na aba Clusters).
- **Reatividade fina:** cada widget declara `deps` em `bar/widgets.luau`; `Registry.render_at` só reconstrói o nó quando a assinatura (versão do Store, saída, props, resultado dos serviços) muda. Novo widget sem `deps` é sempre reavaliado — declare-as.
- **Página de configurações:** só a *ausência* de `settings/pages/<id>` vira `C.auto_page`; módulo com erro (ou que não retorna função) vira `C.error_page`. `Registry` acrescenta prefixos fora de `bar.<id>` editados na página do widget (`EXTRA_PREFIXES`: clipboard → `overlays.clipboard`, notificações → `notifications.daemon`/`notifications.toasts`, energia → `overlays.power`, telemetria → `services.systemMonitor`, clima → `services.weather*`, entre outros). Toda página/aba tem seus controles acionados um a um por `test_every_settings_control_runs_without_breaking_the_menu` e auditados estaticamente em 7 eixos por `tests/test_settings_controls_exhaustive.py`.
- **Chaves específicas de widgets:** `bar.brightness.min_brightness` (piso de segurança 0–30%, default 5; impede scroll de zerar o backlight), `bar.network.show_signal` (booleano; exibe % do sinal Wi-Fi no widget).
- **Barra por monitor:** cada saída tem sua árvore (`bar`, `bar@<saída>`), avaliada com `Zenith.current_output()` dela; `Services.Workspaces()` traz `monitor` e `visible` (o visível naquela saída). `bar.workspaces.per_monitor` filtra.
- **Vagas vazias:** não desenham nada; entre vagas com widget visível há respiro extra (`module_gap` + 4, caixa `<cluster>_slot_gap_<n>`); seção sem widget visível não desenha ilha. Guias (•—•) só na barra sem nenhum widget habilitado. Laterais crescem igual (`flex_basis = 0`): o centro fica no centro da tela.

### 4.3. Design System (`core/theme.luau`, `core/icons.luau`, `docs/DESIGN.md`)
- **Identidade Visual v1.0:** **Matte Velvet Orgânico** (`appearance.surface_style = "matte_velvet"`), ícones vetoriais **Rounded 2.0px** (`core/icons.luau`, `viewBox 0 0 24 24`, `stroke-width=2.0`, `round/round` via `resvg`: **148 SVGs**, **306 entradas** no `GLYPH_BRIDGE`, **100% dos 37 overlays migrados** — 12 diários + 19 secundários + demais; guarda `tests/test_icons_v1_coverage.py`) e emblema oficial **Zênite de Sextante Orgânico (`S2`)** (`Icons.emblem`, usado por padrão em `bar/app_launcher.luau`, `overlays/LockScreen.luau` e `settings/`). Especificação completa em [`docs/DESIGN.md`](docs/DESIGN.md).
- **Papéis de cor** (únicos nomes permitidos): `background`, `surface`, `surface_container_low`, `surface_variant` (cartões), `surface_container_high`, `primary`/`on_primary`, `primary_container` (seleção = destaque translúcido), `text`/`text_muted`, `border`/`outline`, `error`/`warning`/`success`.
- **Fonte:** `appearance.palette` = `"zenith"` (**padrão — Matte Velvet Dinâmico**: deriva temperatura contínua pelo matiz + intensidade **Sóbrio↔Vivo** pela saturação do wallpaper via Matugen, com `appearance.tone = "auto"|"sober"|"vibrant"`, proteção **Anti-VGA** no Claro `L ≤ 0.862` e fallback Zenith Slate `216°`), `"matugen"` (M3 direto via `Zenith.Theme("dark"|"light")`) ou `"catppuccin"` (Mocha/Latte). Se o Matugen não tiver a variante pedida (luminância do fundo não bate com o modo), a paleta embutida assume **inteira** — nunca misturar texto de uma paleta com fundo de outra. `Theme.source` diz qual está em uso. No modo claro, bordas cumprem WCAG 2.1 (contraste ≥ 3.0:1).
- **Destaque:** `appearance.accentColor` = `"auto"` | nome (`mauve`, `teal`… → tom Mocha/Latte por modo) | hex. `on_primary` sai por contraste.
- **Ao vivo:** `Theme.refresh()` reescreve o mesmo objeto quando `appearance.*` muda (Store.subscribe) — sem hot-reload.
- **Escalas:** `Theme.radius` (xs 4, sm 6, md 8, lg 12, xl 16, popup 18, full) e `Theme.font` (caption 10, label 11, body 12, title 14, headline 16, display 20). Nada abaixo de 10px. **Espaçamento** `Theme.space` (xxs 2, xs 4, sm 8, md 12, lg 16, xl 24) e **controles** `Theme.control` (`height` 32, `height_sm` 26, `radius` 8): componentes novos só usam esses valores (densidade "compacta e arejada"). Constantes de altura que medem `Overlay.button` = 32.
- **Tipografia:** texto em sans proporcional (`appearance.fontUI`, padrão Inter; o engine lê do `config.json`); **números, relógio e código em `Theme.mono`** (JetBrainsMono Nerd Font) + `width_template`. Ícones Nerd Font vêm por fallback da mono. `just snapshots` usa a mesma fonte da config.
- **Destaque garantido:** com `appearance.accentColor = "auto"` e primário do Matugen dessaturado (HSL < 0,25 — wallpaper monocromático gera `#ffffff`), o destaque vira o tom Catppuccin `mauve` do modo (`Theme.accent_fallback = true`); fundo/superfícies/texto seguem o wallpaper.
- **Ícones da barra:** identidade (relógio, volume, rede, clima...) em `Common.icon_color()` — neutro (`text_muted`) por padrão; destaque só para ESTADO (workspace ativo, mídia tocando, pendências, conectado/montado) e erro para alerta. `bar.icon_tint = "accent"` volta tudo ao destaque (chips na aba Clusters). Divisória `Common.separator` = `alpha(outline, 0.35)`.
- **Linhas de botões nunca transbordam:** `Overlay.button` com `grow` tem `min_width = 0` e rótulo `truncate`; `natural = true` (com `grow`) parte da largura do rótulo em vez de colunas iguais — para linhas cujos rótulos somados cabem ("Desconectar | Esquecer | QR Code", perfis de energia). Transporte de mídia só com ícones. Grades de métricas em linhas de 3 (Clima).
- **Selos:** `Overlay.chip(texto, destaque?)` para texto em pílula ("WS 2", "1280×720", contadores); `Overlay.badge` é só bloco de ÍCONE. Seletores com muitas opções (modos do Launcher) mostram rótulo só no item ativo; atalhos (Alt+N) vão no tooltip, não no chip.
- **Medidores:** `Overlay.meter(p, largura?, cor?)` — trilho em pílula de 6 px; sem largura é fluido (preenchimento em %).
- **Gradientes (linguagem "aurora"):** Box aceita `gradient = { from, to, angle, kind = "linear"|"radial", cx?, cy?, radius? }` (linear: graus, 0 = esq→dir, 90 = cima→baixo; radial: centro normalizado `cx/cy`, raio `radius * max(w, h)`) — tanto no SHM (`tiny_skia::LinearGradient`/`RadialGradient`) quanto no GLES 3.0 (`SdfRectShader`; declare `background` como cor base). Em `Slider`, o gradiente vai na trilha ativa, mapeado na trilha inteira. Tokens: `Theme.gradient("accent"|"soft"|"sheen"|"control"|"glass"|"radial_ambient")`, `Theme.radial_gradient(cor, alfa?, cx?, cy?, r?)`, `Theme.specular` (risco specular superior 1 px), `Theme.gradient_for(cor)` (aurora só se a cor é o destaque), `Theme.accent_companion` (cor-irmã: malva→rosa, azul→lavanda…) e `Theme.glow(cor?, força?)` (sombra colorida; só em pontos focais — custo no SHM). Assinatura: `Overlay.badge` em aurora cheio com brilho; vidro do `Overlay.window` iluminado de cima (`inner_highlight = Theme.specular`) com aro do destaque; mídia (`Media`/`ControlCenter`/`DynamicIsland`) tingida pela cor dominante da capa (`DominantColor` + `Theme.radial_gradient`); OSD em pílula minimalista (`272 px`, raio `full`/`xl`); pílula do workspace ativo em aurora com brilho.
- **Imagens, Vidro Físico & Tipografia de Precisão:** `Zenith.Image` suporta `object_fit = "fill"|"cover"|"contain"`, recorte arredondado (`border_radius`/`corner_radii`) e interseção com `clip_mask` no SHM e no GLES (`ImageCache`). `Zenith.Box` aceita `inner_highlight` (traço especular interno superior de 1 px em SHM e GLES) e `pressed_background` (cor sob clique pressionado). `Zenith.Text` aceita `letter_spacing` (em `em`, ex.: `0.06` em rótulos caixa alta, `-0.02`/`-0.03` em títulos/relógios display) e `line_height` (multiplicador `<= 4.0` ou px absoluto `> 4.0`) tanto na medição (`zenith-layout`) quanto no render (SHM e GLES).
- **Momentos de arte:** bloqueio = pôster (fundo OPACO em gradiente `Theme.mix(fundo, destaque/irmã)`, relógio Inter Display extralight 120 px, pontos e aro da senha em aurora); Ilha dinâmica usa a assinatura aurora no ícone (cor semântica vira véu da própria cor); Dock: app em foco com véu aurora e traço indicador com brilho. `Theme.mix(a, b, t)` = mistura opaca hex. Brilho é estático por decisão: pulso animado forçaria redesenho contínuo (CPU).
- **Contorno de controles e cartões:** papel `Theme.hairline` (`alpha(outline, 0.18)` escuro / `0.35` claro) — botões, toggles, chips, seções, barra (`Common.frame`, `bar/init`), Launcher, Configurações e todos os overlays (diários e secundários); `Theme.border` cheio fica restrito a divisórias/casos que exigem contraste próprio. Ativo = `alpha(primary, 0.6)`.
- **Renderizador SHM geométrico (`crates/zenith-render/src/shm.rs`):** `build_rect_path_radii` usa curvas de Bézier cúbicas circulares (`KAPPA = 0.55228475`, não `quad_to`); bordas aplicam recuo de meio pixel (`inset = border_width * 0.5`) para nunca cortar traços na origem `(0, 0)`; sombras/brilhos usam 3–8 passos com decaimento quadrático respeitando `corner_radii`; `Slider` e `Switch` respeitam `clip_mask`, têm sombra sutil no polegar/knob (e anel + ponto de destaque no slider; gradiente aurora no switch ativo); tooltips usam contorno neutro translúcido e sombra suave. Sliders em modo claro usam polegar claro (`if Theme.is_dark then Theme.text else Theme.background`).
- **Estado ativo único:** inativo = `surface_variant` + contorno `Theme.hairline`; ativo = `primary_container` (véu 22% escuro / 18% claro) + contorno `alpha(primary, 0.6)` + texto/ícone `primary`, peso semibold (`Overlay.button` `accent`, abas do Calendário). Botões `grow` numa linha têm `flex_basis = 0`: colunas iguais.
- **Moldura de overlay (paridade Quickshell):** `Overlay.window` = vidro `glassPopup` — `Theme.alpha(Theme.surface_container_high, 0.60 escuro / 0.80 claro)`, borda `Theme.border`, `Theme.radius.popup` (18). O blur vem do Hyprland (`layerrule` em `zenith-popup-*`); a barra (`zenith-bar`) segue sem blur.
- **Clima:** `Zenith.Services.Weather()` (**Open-Meteo HTTPS** — geocoding + forecast WMO `0..99`, cache 10 min, fallback Feira de Santana; parser `wttr.in` mantido apenas para compatibilidade/testes) traz `temp/condition/icon/city` e, quando disponíveis, `feels_like`, `humidity`, `wind_kmh`, `wind_dir`, `uv`, `pressure`, `sunrise`, `sunset`, `hourly[]` e `daily[]` — campo ausente esconde o bloco no overlay `Weather` (nunca valor fixo).
- **Elevação:** `Theme.elevation(0..3)` → `{ background, border_color, shadow? }` (0 fundo, 1 painel, 2 cartão, 3 flutuante com sombra). `Overlay.item` e `C.section` usam o nível 2; sombra só no 3 (custo no SHM).
- **Hover & Press:** `hover_background`/`hover_border_color`/`pressed_background` em qualquer Box; o engine interpola suavemente o hover em 100 ms ease-out cúbico (`zenith_layout::apply_hover_animated` + `HoverAnimState` por superfície, parando de pedir frames ao assentar — zero CPU ociosa) e aplica feedback tátil imediato no estado pressionado (`apply_pressed`) sem reavaliar Luau. Use `Theme.hover` em fundo transparente e `Theme.surface_container_high` em cartões; selecionado não muda no hover.
- **Texto longo:** `truncate = true` no `Text` deixa o item encolher no flex (e no máximo 100% do pai) e corta com "…" pela largura real medida (largura medida arredondada para cima: o arredondamento do Taffy não gera "…" falso); `Strings.truncate` fica para limites de caracteres configuráveis.
- **Componentes de página:** `C.page/section/row/grid/toggle(hint)/chips(id por opção)/stepper/button/placement_card` — páginas novas não desenham controles à mão.
- **Transitórios:** overlay com `auto_close_ms` (OSD, Toast) não fecha por troca de foco nem com o ponteiro em cima (o prazo recomeça ao sair; `held_popup_deadline`). `TextInput.secret` mascara senha (submit recebe o texto real; copiar/recortar bloqueados).
- **Parâmetros e Opções de Overlays:** `overlays.geometry.{gap,margin_side}` definem o respiro da barra e o recuo lateral dos overlays; `overlays.position_mode` (`"fixed"` ou `"auto"`: em `"auto"`, o menu alinha à seção do widget de origem na barra); `overlays.power.*` (`show_lock`, `show_suspend`, `show_reboot`, `show_poweroff`, `show_logout`, `confirm_timeout_s`, `lock_command`); `overlays.clipboard.*` (`max_items`, `width`); `overlays.media.player_command` (comando ao clicar no estado vazio). `Zenith.Services.MediaPosition()` obtém a posição de reprodução sob demanda para a barra de progresso (exclusivo do overlay de Mídia — nunca na barra, pois é chamada D-Bus bloqueante).
- **Interação (engine):** `Slider` (`C.slider`; o valor chega como string), `drag_id`/`on_drop` (arrastar e soltar; clique sem mover executa o `on_click`), `transition = { key, kind = "fade"|"slide" }` (mola ~250 ms quando a chave muda; `C.page` já desliza ao trocar de página), `opacity` por caixa (herdada), `animate = true` (Box com `id` estável: posição/tamanho seguem mola ~250 ms quando o layout muda e a subárvore acompanha; `zenith_layout::apply_layout_animations` na barra e nos popups, sem reavaliar Luau — pílulas de workspace e cápsula central usam), `Text.wrap` (quebra na largura do pai, altura medida em 2 passes), `min_height = 0` e `scroll_id` (lista rolável com `flex_grow` e rolagem própria por container — o wheel rola o container sob o cursor até o conteúdo real).
- **Teclado nos overlays:** Tab/Shift+Tab percorrem controles e campos na ordem do documento (anel na cor `ephemeral:theme.focus`, publicada por `Theme.refresh`), Enter/Espaço ativam, setas movem/ajustam slider, Esc tira o foco. Atalhos por overlay em `core/keys` (`Keys.on("settings", fn)` → true / `"focus:<input>"` / `"close"` / nil). Configurações: Ctrl+Z/Ctrl+Shift+Z, Ctrl+F, Ctrl+↑/↓ ou PageUp/PageDown. Launcher: Tab/Shift+Tab e Alt+1..6 trocam a categoria, `@` busca janelas abertas (`focus:` conta na seleção), 1º Esc limpa a busca (o engine passa ao `Keys.on` antes do próprio tratamento em todo overlay, Launcher incluso). Demais overlays: Audio (`m` mudo, `+/-` volume), Calendar (`Left`/`Right`/`PageUp`/`PageDown` meses, `t` hoje), Media (`Espaço`/`p` play-pause, `Left`/`Right` faixas), Clipboard (`Ctrl+F` foca busca, `Esc` limpa/fecha), Network (`r` rescan Wi-Fi), Bluetooth (`r` parear/scan); `Esc` fecha todos.
- **Escala de UI:** `appearance.uiScale` (0,75–1,5) → `Zenith.Window{ ui_scale }` em todo `Overlay.window` e nas Configurações; o engine amplia a superfície e as caixas após o layout (Luau segue em px lógicos).
- **Geometria Responsiva das Configurações (`settings/geometry.luau`):** A janela de Configurações adapta suas dimensões ao monitor focado (`Zenith.outputs`): largura = `min(1040, 92% da largura lógica)`, altura = `min(660, 88% da altura lógica)`, mínimos `720×480`. A resolução lógica é obtida dividindo a resolução da saída pelo `appearance.uiScale`. Abaixo de 900px (`is_compact`), a sidebar entra no modo compacto (`sidebar_width = 180`, ícones e rótulos reduzidos, badges pontuais de 6px) e `content_width = width - sidebar_width - 48` (divisória + padding 16+16 + respiro da rolagem) consome a largura restante. Sem saídas utilizáveis (headless/testes), cai deterministamente no tamanho padrão 1040×660 (content_width = 772). Seções e cartões em `settings/components.luau` usam `max_width = content_width` fluido para evitar overflow em larguras compactas.
- **Hyprland 0.57 (dispatch em Lua):** `hyprctl dispatch <sintaxe clássica>` **falha** (o argumento vira `hl.dispatch(...)`). Nunca use `cmd:hyprctl dispatch ...` nem `Zenith.spawn("hyprctl", {"dispatch", ...})`: use a ação `dispatch:<dispatcher>:<arg>` ou `Zenith.dispatch(dispatcher, arg)`, que passam por `zenith_services::hypr_lua::legacy_dispatch_to_lua` (cobre workspace/movetoworkspace[silent]/togglespecialworkspace/focuswindow/closewindow/killactive/togglefloating/setfloating/settiled/pin/fullscreen/movewindow [direção ou `mon:`]/resizewindowpixel/movewindowpixel/resizeactive/moveactive/...). Coordenadas de `movewindowpixel exact` são globais (some a origem do monitor).
- **Ações nativas de serviços (sem CLI na config):** overlays/widgets **nunca** fazem `Zenith.spawn("bluetoothctl"|"nmcli"|"wpctl"|"pactl"|"playerctl")` nem `cmd:playerctl ...` (guarda: `tests/test_native_service_actions.py`). Use `Zenith.Services` (`crates/zenith-runtime/src/native_actions.rs`): BlueZ `BluetoothScan(s?)` → Promise da lista `{mac,name,paired}`, `BluetoothPair(mac)` (pair→trust→connect) e `BluetoothRemove(mac)` → Promise; NetworkManager `WifiDisconnect(id)`/`WifiForget(id)`/`WifiRescan()` → Promise e `ConnectHiddenWifi(ssid, senha?)`; áudio `AudioSource()` (mic real, cache 2 s), `SetSourceVolume`/`ToggleSourceMute`, `AudioStreams()` (sink-inputs por app) e `SetStreamVolume(id, %)`/`ToggleStreamMute(id)`; MPRIS `MediaSeek(s)` e as ações `media:shuffle|loop|seek_forward|seek_back|volume_up|volume_down`. Tarefas longas rodam no worker pool (`TaskOutput::Json` vira tabela). `MUTATING_ACTIONS` ficam inertes em `LuauRuntime::new_isolated()` — ação nova com efeito colateral entra nessa lista. O worker de áudio só funde volumes **consecutivos** do mesmo alvo (`coalesce_commands`); mudo/troca de saída nunca são descartados.
- **Dados nunca em `cmd:` (shell):** `cmd:` roda `sh -c` quando há metacaracteres. Texto/URL/classe de janela/ID vindos de fora usam `copy:<texto>` (`wl-copy --` por argv) e `open:<alvo>` (`xdg-open` por argv) — `spawner::data_action_argv` — ou `Zenith.spawn(prog, {args})`. Quando o shell é o objetivo (rodar no terminal o comando digitado), cite com `Strings.shell_quote`. `copy:`/`open:` contam em `actionable_indices` (seleção do Launcher) como `cmd:`. `cmd:`/`copy:`/`open:` são inertes em `new_isolated()` (`spawn_enabled = false`). Guarda: `test_data_never_concatenated_into_shell_copy_open`.
- **Imagens (`ImageService`) & Cache SHM Compacto (v0.5.0):** raster é reduzido ao tamanho da caixa no decode (`fit_to_target`; o renderer só estica). Cache SVG/imagem em `zenith-services/src/image.rs` limitado por bytes (`16 MB`) e entradas (`96`) com chave **FNV-1a** (`fnv1a_64`); cache raster SHM em `zenith-render/src/shm.rs` limitado a `8 MB` / `64` entradas também com chave **FNV-1a**. Renderers pedem a imagem no tamanho **final** da caixa (sem a mola): tamanho que muda a cada frame re-rasteriza SVG por frame.
- **Mola de abertura do popup:** `zenith_render::spring_rect` — uma transformação em torno da raiz para todas as caixas (nunca escalar cada caixa no próprio centro).
- **Opções do Hyprland em runtime & página Hyprland (estilo HyprMod):** `Services.HyprKeyword(chave, valor)` aplica via socket (`hl.config` no 0.57; `animations:speed` traduz para `hl.animation` no nó `global`); `Services.HyprGetOption(chave)` lê via `j/getoption`; `Services.HyprSaveOverrides(mapa)` persiste atomicamente em `~/.config/hypr/zenith-overrides.lua` (compatível com NixOS/Home Manager read-only via `pcall(dofile, ...)`); `Services.HyprOverridesWired()` detecta se `hyprland.lua` já o carrega; `Services.HyprReload()` recarrega o compositor. `HyprKeyword`/`HyprSaveOverrides`/`HyprReload` ficam em `MUTATING_ACTIONS` (inertes em `new_isolated()`). Página: `settings/pages/hyprland.luau` + `core/hypr_apply.luau`.
- **Texto dinâmico sem dança:** número que muda (sinais `Cpu`/`Memory`, %, relógio) declara `width_template = "100%"`/`"00:00"` no `Text` — largura reservada pelo modelo; sem isso a pílula/cápsula muda de largura a cada tick. `apply_layout_animations` não anima variações ≤ `SNAP_PX` (2 px).
- **Smoke de uso diário:** `just smoke` (sway headless + D-Bus isolados; todo overlay, notificação real, serviços nativos, log sem ERROR/panic). Rode antes de deploy de mudança de engine.
- **Filhos opcionais:** `children = { if c then A else nil, B }` é válido: o parser (`ordered_child_tables`) percorre os índices em ordem e pula buracos (antes `sequence_values` parava no 1º `nil` e descartava B).
- **Ações a partir de callbacks e timers:** função Luau em `on_click`/`on_right_click`, `Zenith.delay` ou `Promise:andThen` não abre popup com `Zenith.exec` (isso roda shell); use `Zenith.action("popup:toggle:X")` — o engine drena a fila tanto após cliques quanto após `poll_async_tasks` no event loop. Catálogos de arquivos/imagens e ações do sistema (**Zero-Subprocess v2, v0.5.0**) usam `Zenith.Services` nativos em Rust (`ScanWallpapers`, `RecentFiles`, `RecentProjects`, `TrashCount`, `EmptyTrash`, `CalendarEvents`, `DominantColor`, `HyprKeybinds`) e **UDisks2 D-Bus** (`crates/zenith-services/src/usb.rs`: `Mount`, `Unmount`, `PowerOff`) — zero-subprocess `python3`/`hyprctl` em `config/zenith/`. Letras em `overlays/Media.luau` usam `curl` + parser JSON/LRC puro em Luau e cópia segura usa `copy:` (incluindo `overlays/Translator.luau`).
- **Backoff Anti Crash-Loop (v0.5.0):** `bar/kdeconnect.luau` aplica backoff exponencial progressivo (`20s → 60s → 180s → 300s`) em falhas consecutivas de `kdeconnect-cli` (`tests/test_kdeconnect_no_crash_spam.py`).
- **CLI de Diagnóstico & Bootstrap (v0.4.0+):** `zenith doctor [--json]` diagnostica sessão Wayland, compositor, config, fontes e ferramentas opcionais; `zenith init [dir] [--force]` faz bootstrap seguro dos templates de `config/zenith` (incl. `/usr/share/zenith-shell/config/zenith` nos pacotes Arch/AUR em `packaging/aur/PKGBUILD` e tarballs de release; `crates/zenith-cli/src/doctor.rs`).
- **Multi-Compositor (`CompositorService::dispatch` & `WindowAction`, v0.5.0):** roteamento de comandos `CompositorService::dispatch(dispatcher, arg)` e ações de janela `dispatch_window_action(WindowAction)` (`CloseActive`, `ToggleFloating`, `ToggleFullscreen`, `MoveToWorkspace`) de ponta a ponta em [`crates/zenith-services/src/compositor.rs`](crates/zenith-services/src/compositor.rs) suportam **Hyprland**, **Sway** e **Niri**; nas Configurações, páginas exclusivas de Hyprland degradam graciosamente quando `supports_hypr_config = false`.
- **Contratos Visuais Anti-VGA & Estabilidade de Memória (v0.4.0):** `test_visual_antivga_and_render_contracts` (`tests/tests/visual_snapshots.rs`) e `test_theme_switch_and_svg_icons_memory_stability` (`tests/tests/memory_vmrss.rs`) validam luminância Anti-VGA, contratos de renderização e ausência de vazamento em trocas repetidas de tema + ícones SVG.
- **Cliques seguros e dados reais:** clique de widget nunca executa ação destrutiva direta (suspender, matar janela/processo) — abre o overlay que confirma (guarda: `tests/test_click_defaults.py`); fora de `Overlay.is_preview()` dado ausente vira `Overlay.empty`/"Carregando…", nunca amostra (`tests/test_overlay_no_fake_data.py`); todo controle das Configurações tem consumidor (`tests/test_settings_options_wired.py`).
- **Prévia de overlay:** overlays chamam `Overlay.register(nome, construtor)`; `C.overlay_preview` renderiza o cartão (sem `Zenith.Window`) com `Overlay.is_preview()` = true — use dados de amostra e **ações inertes** (Energia não pode suspender a partir da prévia).
- **Regras:** sem hex fixo fora de `core/theme` (texto sobre `primary` = `Theme.on_primary`); widgets da barra só via `Common.frame`; overlays só via `Overlay.*`; páginas via `settings/components`. Revise visualmente com `just snapshots` (PNG por preset e overlay, serviços com dados fixos).

---

## 5. Diretrizes de Execução & Comandos de Teste

### 4.3. Persistência em Duas Camadas (`crates/zenith-runtime/src/storage.rs`)
- `config.json` = configuração declarativa. O engine **só** o escreve em `sync_to_config()` (`zenith settings sync`), promovendo overrides de seções já existentes. Editar o arquivo recarrega a camada (`AppEvent::ConfigChanged`).
- `$XDG_STATE_HOME/zenith/storage.json` = `{"version": 2, "overrides": {...}}`: só o que mudou em runtime. Formato v1 (snapshot achatado) é movido para `storage.json.v1.bak`.
- Cache = `flatten(config ⊕ overrides)`; set de objeto faz merge profundo. Sem aliases planos: nomes legados (`barHeight`, `barAutoHide`, `accentColor`...) passam por `StorageEngine::canonical_key`.
- `ui.*` = estado de UI (aba/categoria): persiste no storage, nunca vai ao `config.json`. `ephemeral:*`/busca/seleção: só memória.
- `ui.launcher.counts.<chave>` = aberturas por app: o engine incrementa a cada `launch:<exec>` (`launch_count_key`: bytes fora de `[A-Za-z0-9_-]` → `_`, máx. 64; o Launcher usa a mesma regra). Seleção do Launcher = n-ésima caixa `launch:`/`cmd:` (`actionable_indices`): Enter, setas e rolagem até a seleção contam igual — o engine não conhece medidas do `Launcher.luau`.
- `clear()` (reset-defaults) descarta overrides → volta exatamente ao `config.json`.
- `set` de um valor igual ao do `config.json` **remove** o override (a página deixa de contar como modificada; desfazer volta ao estado limpo). Set de **objeto** (aplicar formato, restaurar geometria) só guarda as folhas que diferem; no boot, no `reload_from_config` e no `load_profile` overrides redundantes são podados e chaves legadas migram para o caminho canônico (`dockMagnification` → `dock.magnification`, `secondPrecision` → `bar.clock.show_seconds`).
- Busca dos overlays zera a cada abertura; o Launcher com `launcher.clear_on_close = false` retoma a última (`reopen_search_query`).
- **Desfazer:** toda mudança de configuração (não `ui.*`/`ephemeral:*`/`temp:*`) entra no histórico do `core/store`; a mesma chave em ≤ 1 s funde (arraste de slider); `Store.batch(rótulo, fn)` agrupa (formato, restaurar página, mover widget, perfil).
- **Perfis:** `$XDG_STATE_HOME/zenith/profiles/<nome>.json` (overrides sem `ui`); `Zenith.Storage.save_profile/load_profile/delete_profile/list_profiles`, página Sistema e `zenith settings profile list|save|load|delete <nome>`.
- Luau: `Zenith.Storage.overrides()` (árvore sem `ui`), `Store.reset(prefixo)` (desfaz overrides de um subtree), `Store.sync_to_config()`. Página **Sistema** lista as chaves alteradas, salva no `config.json` e descarta (confirmação em 2 cliques, estado `ephemeral:`). Seção nova no `config.json` precisa existir lá para o `sync` promovê-la (ex.: `overlays`).

### 5.1. Fast-Path de Testes Luau / UI (Execução Instantânea)
Para validação rápida de integridade da shell sem acionar compilação pesada do workspace:
```bash
just gate        # luau-check + test-fast em segundos, sem nix develop (fast-path padrão)
python3 tests/test_clean_shell.py
python3 tests/test_clock_widget.py
python3 tests/test_telemetry_widget.py
python3 tests/test_bar_widgets.py
python3 tests/test_settings_modular.py
python3 tests/test_luau_syntax.py
python3 tests/test_overlays_calendar_network.py
python3 tests/test_theme_tokens.py
python3 tests/test_overlay_item_title_corner.py
python3 tests/test_system_page_groups.py
python3 tests/test_settings_controls_exhaustive.py
python3 tests/test_visual_settings.py
python3 tests/test_design_showcase.py
python3 tests/test_hypr_anim_and_wallpaper_path.py
```

### 5.2. Suite Completa do Workspace Rust (Via Nix Develop)
Como o ambiente utiliza NixOS / Nix Flakes, a compilação do Rust com dependências Wayland (`wayland-sys`, `smithay-client-toolkit`) deve ser executada dentro da shell do dev:
```bash
nix develop --command cargo test --workspace
```
> ⚠️ **Isolamento de storage em testes:** `~/.config/zenith` é symlink para `config/zenith/` deste repo. Testes **nunca** devem usar `LuauRuntime::new()` / `StorageEngine::new(None)` (escrevem no config real do usuário). Use `LuauRuntime::new_isolated()` / `StorageEngine::new_isolated()` (diretório temporário + cópia do `config.json`). `HeadlessEngine` já usa storage isolado. `new_isolated()` também torna `Zenith.spawn`/`Zenith.exec` inertes (promessa vazia): testes acionam handlers de verdade e não podem lançar processos no desktop (scripts de wallpaper, `xdg-open`, matugen).

Ou utilizando os atalhos declarados no [`justfile`](justfile):
```bash
just ci          # clippy -D warnings + cargo test --workspace + luau-check + test-fast (= GitHub Actions)
just luau-check  # luau-lsp analyze strict contra zenith.d.luau (deve ficar em 0 erros)
just test-fast   # asserts estáticos Python (todo tests/test_*.py, descoberto sozinho)
just gate        # luau-check + test-fast em segundos, sem nix develop: gate de worker para mudanças Luau
just gate-rust <crate> # cargo test -p <crate> com ZENITH_CONFIG_DIR do worktree: gate de worker para Rust
just measure-rss # memória real do daemon release em sway headless isolado
just deploy      # recompila release e reinicia zenith-shell.service (o desktop roda target/release/zenith)
# Renderer: padrão `auto` (EGL + GLES 3.0 em sessões Wayland com GPU real; fallback automático para SHM
# tiny-skia em headless/pixman ou falha EGL; `ZENITH_RENDERER=shm|gpu` sobrescreve). O deploy grava o RUNPATH de libGL/vulkan ($ZENITH_GL_RPATH da devShell) no binário.
```
> `cargo fmt --check` não é gate: o código anterior nunca foi formatado com rustfmt; não reformate arquivos inteiros (regra de patch cirúrgico).

---

## 6. Protocolo de Anti-Regressão & Documentação Contínua (Regras 8 & 9)

1. **Obrigatoriedade de Testes Automatizados:** Nenhuma alteração de código ou funcionalidade é aceita sem teste automatizado associado executando e passando (exit code 0).
2. **Zero Drift de Documentação:** Toda mudança estrutural, novo widget, refatoração de crate ou convenção técnica deve ser imediatamente sincronizada nos arquivos de documentação (`README.md`, `docs/`, `AGENTS.md`) e no servidor MCP `ai-memory`.
3. **Modo Caveman Ativo:** Respostas aos usuários devem ser diretas, telegráficas, sem preâmbulos decorativos ou filler words.
4. **Surgical Patch:** Proibido reescrever arquivos inteiros para correções pontuais; use substituições cirúrgicas ou unified diffs.
