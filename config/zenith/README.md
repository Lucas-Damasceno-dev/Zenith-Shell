# Zenith Shell — Nova Arquitetura Limpa (Clean Slate)

> **Snapshot de Segurança:** O código legado com os 140+ arquivos e widgets anteriores está 100% preservado no branch git `backup/zenith-luau-v1`.

---

## 1. Filosofia & Motivação do Reinício

A implementação anterior herdou uma estrutura de desktop suite excessivamente inchada e burocrática, com dezenas de popups paralelos, abstrações redundantes e dependências cruzadas que dificultavam a customização.

### Diretrizes Centrais
1. **Configuração Guiada pelo Menu (Settings-First):** Todo e qualquer comportamento, dimensão, estilo e alocação de módulos da shell deve ser configurável diretamente pelo menu de configurações de forma intuitiva e visual.
2. **Arquitetura Rasa e Direta:** Eliminação de camadas intermediárias desnecessárias. Componentes planos, reativos e legíveis.
3. **Barra Base Minimalista:** A barra começa completamente vazia e funcional, pronta para receber módulos exclusivamente configurados pelo usuário.
4. **Isolamento de Estado (duas camadas):** [`config.json`](config.json) é a configuração declarativa (versionada, editável à mão, recarregada ao salvar). Mudanças feitas pela UI em runtime viram *overrides* em `$XDG_STATE_HOME/zenith/storage.json` (`{"version": 2, "overrides": {...}}`) — o repositório não fica sujo a cada clique. `zenith settings sync` promove os overrides para o `config.json`; `zenith settings reset-defaults` descarta-os (volta exatamente ao `config.json`). Estado de UI (aba/categoria ativa) vive em `ui.*` e nunca é promovido.

---

## 2. Estrutura de Diretórios Atual

```
config/zenith/
├── README.md               # Esta documentação da shell
├── config.json             # Configuração declarativa (padrões do usuário, versionada)
├── zenith.d.luau           # Arquivo de definições Luau (global `Zenith`) — `just luau-check`
├── init.luau / bar.luau    # Entrypoints da barra
├── settings.luau           # Entrypoint direto do menu de configurações
│
├── bar/
│   ├── init.luau           # Orquestrador: clusters × vagas, renderização guiada por `shape` do preset
│   ├── formats.luau        # Catálogo: 15 presets estáveis (padrão: quickshell); Formats.apply (lote)
│   ├── widgets.luau        # Registro único (id, módulo, seção/vaga padrão), render isolado por pcall
│   ├── common.luau         # Common.frame (moldura única dos widgets), separator, tamanhos, serviços
│   ├── custom.luau         # Widget personalizado: saída de comando (sh -c via Zenith.spawn), N instâncias
│   └── <id>.luau           # 29 widgets: app_launcher, clock, telemetry, workspaces, overview, window,
│                           # taskbar, volume, network, battery, media, tray, bluetooth, brightness,
│                           # keyboard, notifications, pomodoro, power, weather, utility, privacy,
│                           # kdeconnect, usb, clipboard, recorder, caffeine, disk, control_center, degraded
│
├── core/
│   ├── store.luau          # Store sobre Zenith.Storage (sem cache próprio) + subscribe/unsubscribe, reset/overrides/sync
│   ├── actions.luau        # Catálogo de ações de clique configuráveis por widget
│   ├── keys.luau           # Atalhos de teclado por overlay (gancho __zenith_on_key)
│   ├── icons.luau          # Biblioteca vetorial Rounded 2.0px (148 SVGs/resvg, 301 entradas GLYPH_BRIDGE; 37/37 overlays migrados) + Sextante (`Icons.emblem`)
│   ├── theme.luau          # Design system v1.0 (`docs/DESIGN.md`): Matte Velvet dinâmico (`palette = "zenith"`, Anti-VGA), escalas e destaque ao vivo
│   ├── overlay.luau        # Janela, título, botão, rótulo, item, estado vazio e medidor dos overlays
│   └── strings.luau        # Truncamento UTF-8
│
├── overlays/               # Cada overlay declara a própria Zenith.Window (âncora, tamanho, teclado)
│   ├── Launcher.luau       # Apps XDG com busca fuzzy (teclado exclusivo, foco no campo de busca); sem busca
│   │                       # ordena por uso (ui.launcher.counts, contado pelo engine) sobre o índice inteiro
│   ├── Settings.luau       # Menu de configurações
│   ├── Calendar.luau       # Calendário mensal (navegação entre meses)
│   ├── Media.luau          # Controles MPRIS (anterior/play-pause/próxima), player e duração
│   ├── Audio.luau          # Mixer: volume (slider/rolagem, teto da página Volume), mudo e saída
│   ├── Power.luau          # Bloquear/suspender/reiniciar/desligar (confirmação em 2 cliques) + perfil
│   ├── Battery.luau        # Detalhes de carga, saúde, ciclos e perfil de energia (aberto pelo widget)
│   ├── Notifications.luau  # Central: histórico rolável (recente no topo), dispensar item, não perturbe, limpar
│   ├── OSD.luau            # Volume/brilho; fecha sozinho (auto_close_ms)
│   ├── Clipboard.luau      # Histórico do cliphist: busca sem acento, clique copia, 󰅖 exclui
│   ├── Network.luau        # Rádio Wi-Fi, redes próximas e senha inline (mascarada); nmcli sem shell
│   ├── Bluetooth.luau      # Liga/desliga e conecta/desconecta pareados (pareamento via bluetoothctl)
│   ├── Toast.luau          # Notificação na tela ao chegar (notifications.toasts; respeita não perturbe)
│   └── ScreenFrame.luau    # Moldura perimetral (shape bezel_rails)
│
└── settings/
    ├── registry.luau       # Fonte única da navegação (gerais + 1 categoria por widget de bar/widgets)
    ├── init.luau           # Hub derivado do registro: busca, selo de modificado, restaurar página
    ├── components.luau     # page, section, toggle, chips, stepper, slider, text_field, color_picker,
    │                       # confirm_button, placement_card, drag_board, overlay_preview,
    │                       # widget_options (estilo/ações), auto_page, error_page
    └── pages/              # appearance, bar, clock, telemetry, dock, launcher, overlays, shortcuts, system, custom + 1 por widget
```

---

## 3. Estado Atual da Entrega: Catálogo de Formatos & Controles Interativos

### 3.1. Catálogo de Formatos da Barra (`bar/formats.luau`)
**15 presets estáveis** (`status = "stable"`). Cada preset declara um `shape`
(`bar`, `capsule`, `notch`, `flush`, `split_notches`, `bezel_concave`, `bezel_rails`) e `bar/init`
desenha pela forma, nunca comparando ids. Formas `notch`/`flush` têm topo reto colado à tela via raio por
canto (`border_radius = { top = 0, bottom = r }`). Presets:
0. **Quickshell (`quickshell`, padrão do `config.json`):** flutuante r16, gap 6, pílulas por widget e `auto_compact_width = 1366`.
1. **Contínua (`continuous` / Edge-to-Edge):** 100% de largura, sem margens, sem raio, fundo contínuo.
2. **Flutuante (`floating` / Docked Pill):** Destacada das bordas com margens simétricas (`8px 12px 0 12px`) e cantos arredondados (`14px`).
3. **Ilha Dinâmica (`island` / Dynamic Island):** Cápsula centralizada com bordas em pílula completa (`999px`) e largura ajustada ao conteúdo.
4. **Compacta (`compact` / Minimal Pill):** Altura reduzida (`24px`), fonte compacta e ocultação automática de rótulos secundários.
5. **Módulos Separados (`split_islands` / Multi-Island):** Sem fundo na raiz, 3 ilhas independentes com fundo individual nos clusters Esquerda, Centro e Direita.
6. **Segmentada (`segmented` / Bento Chips):** Fundo individual por card/módulo com espaçamento dedicado.
7. **HUD de Cantos (`corner_hud` / Corner Anchors):** Dois blocos nas extremidades, centro livre.
8. **Acoplada (`notch_hugger` / Notch Bezel):** Topo reto encostado na moldura superior e base com raio (`16px`) em U invertido.
9. **Assimétrica (`asymmetric` / Split-Weight):** Lado esquerdo em bloco sólido agrupado e lado direito em ícones flutuantes leves.
10. **Gaveta Oculta (`autohide_dock` / Trigger Dock):** Cápsula central com `bar.autoHide`: zero reserva de espaço, expande ao aproximar o cursor.
11. **Bezel Extension (`caelestia`, `flush`, estável)**, **Notchs Independentes (`split_notches`, estável)**, **Bezel Côncava (`bezel_concave`, estável)** e **Bezel + Moldura (`bezel_rails`, estável, completa a moldura via `ScreenFrame`)**.

### 3.2. Schema de Estado (`config.json`)
Fonte única por configuração (sem aliases): a altura vive só em `bar.geometry.height`, o auto-hide só em
`bar.autoHide`. Nomes legados (`barHeight`, `barAutoHide`, `accentColor`...) são aceitos pela API e
resolvidos para o caminho canônico (`StorageEngine::canonical_key`).
```json
{
  "appearance": { "palette": "zenith", "surface_style": "matte_velvet", "tone": "auto", "accentColor": "auto", "darkMode": true, "fontSizeScale": 1.0, "fontUI": "Inter" },
  "bar": {
    "format_preset": "split_islands",
    "position": "top", "layer": "top", "monitor_mode": "all", "exclusive_zone": true,
    "autoHide": false, "autoHideDelayMs": 250, "autohide_mode": "smart", "trigger_height": 3,
    "geometry": { "height": 36, "margin_top": 8, "margin_bottom": 0, "margin_horizontal": 12, "module_gap": 8,
                  "radius_top": 12, "radius_bottom": 12, "border_width": 1, "padding_horizontal": 0, "padding_vertical": 0 },
    "styling_scope": { "root_background": false, "section_background": true, "widget_background": false,
                       "compact_mode": false, "auto_width_center": false, "hide_center": false, "asymmetric_left_bg": false },
    "<widget>": { "enabled": true, "position": "right", "slot": 1 }
  },
  "dock": { "enabled": false },
  "notifications": { "daemon": false, "toasts": true, "toast_timeout_ms": 6000, "toast_urgent_timeout_ms": 10000,
                     "toast_side": "right", "toast_show_body": true },
  "overlays": {
    "osd": { "timeout_ms": 1500, "side": "center", "show_brightness": true },
    "calendar": { "week_start": "sunday", "dim_weekends": true },
    "power": { "confirm": true, "lock_command": "loginctl lock-session", "show_profiles": true }
  },
  "services": { "systemMonitor": "foot -e btop", "weatherUnits": "metric" }
}
```
- **Opções comuns a todo widget** (sem default no `config.json`; valem `auto`/`default`):
  `bar.<id>.style.background` (`auto` segue o formato, `on`/`off` força), `bar.<id>.style.tooltip`,
  `bar.<id>.actions.{click,right_click,middle_click}` (`default`, `none`, ação de `core/actions` ou `custom` +
  `bar.<id>.actions.<gatilho>_command`) e `bar.<id>.order` (ordem entre widgets da mesma vaga).
- `appearance.palette`: `"zenith"` (**padrão** — Matte Velvet Dinâmico Anti-VGA derivado do matiz/saturação do Matugen), `"matugen"` (cores M3 diretas do wallpaper, na variante de `darkMode`) ou `"catppuccin"` (Mocha/Latte, a família do Stylix). Se o `colors.json` não trouxer a variante pedida, a paleta embutida assume inteira (nunca texto de uma paleta sobre fundo de outra).
- `appearance.accentColor`: `"auto"` segue a paleta; um nome (`mauve`, `lavender`, `blue`, `sapphire`, `teal`, `green`, `yellow`, `peach`, `red`, `pink`) usa o tom Catppuccin do modo atual; um hex sobrescreve a cor primária.
- Tudo de `appearance.*` é editável em **Configurações › Aparência** e aplica na hora (o tema se recalcula sem hot-reload).
- `appearance.fontUI`: fonte padrão do renderer (aplicada ao iniciar o daemon). `fontSizeScale` (0,75–1,5) escala textos e ícones da barra.
- `bar.layer` e `bar.monitor_mode` (`all`/`primary`) recriam as superfícies da barra em runtime.
- `notifications.daemon`: registra `org.freedesktop.Notifications` (opt-in, reiniciar a shell).
- `notifications.toasts` (padrão `true`): exibe o `Toast` no slot dedicado `zenith-osd` (`KeyboardInteractivity::None`) sem fechar nem roubar foco de outros overlays abertos (`Settings`, `Launcher`, etc.). Não Perturbe só deixa passar urgência crítica.
- `services.networkSettings` / `services.bluetoothSettings`: comando do botão "Avançado"/"Parear…" (padrões `foot -e nmtui` / `foot -e bluetoothctl`).

### 3.3. Painel Interativo de Configurações (`settings/pages/bar.luau`)
- **Vitrine do Preset Ativo:** Banner superior destacando ícone, nome, subtítulo, descrição e métricas instantâneas.
- **Grade dos 15 Presets:** Cards interativos em 2 colunas com ativação ao clique (`Store.set("bar.format_preset", ...)`).
- **Ajustes Finos de Geometria:** Steppers táteis (`−` / `+`) para ajuste dinâmico de Altura, Margem Lateral, Margem Superior, Arredondamento e Espaço entre Módulos, com botão para Restaurar Padrões do Preset.
- **Toggles de Escopo:** Controles diretos para Modo Compacto e Centralização de Cápsula.

### 3.4. Reatividade Ao Vivo Instantânea (Zero Delay / Live Reaction)
- **WaylandApp Pipeline:** Toda interação disparada no menu (`execute_action`, `toggled_switch`, ajuste de sliders/steppers) invoca imediatamente `self.reload_bar()`, recalculando a árvore Luau da barra sem esperar o fechamento do overlay.
- **Store sem cache próprio (`core/store.luau`):** o `StorageEngine` mantém `flatten(config ⊕ overrides)` coerente (set de objeto faz merge profundo; ancestrais e folhas sempre consistentes). `Store.subscribe` retorna a função de cancelamento e notifica mudanças da chave, de ancestrais e de descendentes.
- **Redimensionamento Dinâmico de LayerSurface:** `get_bar_height` recalcula altura física e margens instantaneamente, atualizando `set_size` e `set_exclusive_zone` no compositor Wayland.

### 3.5. Widget de Data & Hora (`bar/clock.luau`), Categoria Dedicada e Alocação na Barra
- **Módulo Reativo de Relógio (`bar/clock.luau`):**
  - Integração nativa com `Zenith.Signals.Time` e `Zenith.Signals.Date` para atualização zero-CPU sem reavaliação de scripts na VM.
  - Fallback determinístico com `Zenith.Services.time()` e `Zenith.Services.date()` com lookup tables em português/universal.
  - Suporte completo a formato 24h / 12h (AM/PM), precisão de segundos (`bar.clock.show_seconds`; `secondPrecision` é alias legado), estilo de data (Padrão `Ter, 03 Nov`, Compacto `03/11`, Extenso `Terça-feira, 03 Nov`, ISO `2026-11-03`) e ícone indicador.
- **Categoria Dedicada no Menu de Configurações (`settings/pages/clock.luau`):**
  - Item primário de primeiro nível na sidebar (`nav_item_clock`: "Hora e Data").
  - Live Preview interativo com banner superior destacando as opções selecionadas em tempo real.
  - Controles completos de horário: ativação global, formato militar 24h vs 12h, atualização de alta precisão em segundos.
  - Controles de calendário: exibição de data, estilos de data e ação disparada ao clicar (Configurações ou Calendário).
- **Escopo Estrito e Alocação de Posição na Barra (`settings/pages/bar.luau`):**
  - O painel da barra mantém escopo 100% voltado para a barra (4 abas: Formatos, Geometria, Clusters, Comportamento), sem sub-opções de relógio.
  - Na aba de Clusters, a barra gerencia apenas a alocação física do widget:
    - **Seção do Cluster:** Esquerda, Centro ou Direita (`bar.clock.position`).
    - **Vaga na Seção:** Vaga 1, Vaga 2 ou Vaga 3 (`bar.clock.slot`).
    - Link direto para a página de configurações de "Hora e Data".

### 3.6. Widget de Telemetria do Sistema (`bar/telemetry.luau`), Categoria Dedicada e Alocação na Barra
- **Módulo Reativo de Telemetria (`bar/telemetry.luau`):**
  - Integração de alta performance com `Zenith.Signals.Cpu` e `Zenith.Signals.Memory` (zero-GC e sem overhead de polling na VM Luau).
  - Fallback determinístico com `Zenith.Services.cpu()` e `Zenith.Services.memory()`.
  - Suporte a toggles independentes para exibição de CPU, Memória RAM e Ícones.
  - Formato flexível de memória: porcentagem relativa (`%`) ou gigabytes alocados (`GB`).
  - Alerta dinâmico de sobrecarga: ícones mudam para a cor de alerta (`Theme.error`) quando ultrapassam o limiar configurado (`alert_threshold`: 70%, 80%, 85%, 90%).
- **Categoria Dedicada no Menu de Configurações (`settings/pages/telemetry.luau`):**
  - Item primário de navegação na sidebar (`nav_item_telemetry`: "Telemetria").
  - Banner de amostra em tempo real (`telemetry_showcase_banner`).
  - Seletores táteis de formato de memória, limiares de alerta e comportamento de clique (abrir configurações ou monitor do sistema).
- **Alocação na Barra (`settings/pages/bar.luau`):**
  - Card dedicado `card_clusters_telemetry_widget` na aba de Clusters.
  - Seleção livre entre 3 seções (Esquerda, Centro, Direita) e 3 vagas (1, 2, 3), sem misturar sub-opções internas com as configurações geométricas da barra.

### 3.7. Registro de Widgets & Widgets de Sistema (`bar/widgets.luau`)
- **Registro único:** cada widget declara `id`, `module`, `default_position` e `default_slot`. `bar/init` monta via `Widgets.render_at(seção, vaga)`; vários widgets na mesma vaga ficam lado a lado (ordem do registro). Erro em um widget o oculta sem derrubar a barra (`pcall`).
- **Contrato de chaves:** `bar.<id>.enabled`, `bar.<id>.position` (`left|center|right`), `bar.<id>.slot` (1–3, com clamp).
- **Widgets:**
  | Widget | Fonte | Chaves próprias (`bar.<id>.*`) |
  |---|---|---|
  | `media` | `Services.Media()` (MPRIS) | `show_artist`, `max_chars`, `hide_when_idle`, `click_action` (toggle/popup) |
  | `tray` | `Services.Tray()` (SNI Watcher/Host standalone, `IconName` + PNG `IconPixmap`, `ItemIsMenu`) | `icon_size`, `max_items` |
  | `bluetooth` | `Services.Bluetooth()` | `show_device`, `hide_when_off`, `format` (icon/name/name_battery) |
  | `brightness` | `Services.Brightness()` | `show_percent`, `scroll_step`, `min_brightness` (piso de segurança 0–30%, oculto sem backlight) |
  | `keyboard` | `Services.KeyboardLayout()` | `show_name`, `show_icon`, `uppercase`, `format` (iso/code/name/flag), `aliases` |
  | `notifications` | `Services.NotificationHistory()`, `IsDND()` | `show_count`, `hide_when_empty` |
  | `power` | `Services.PowerProfile()` → overlay Power | `show_profile` |
  | `weather` | `Services.Weather()` (Open-Meteo HTTPS + WMO `0..99`, `services.weatherCity`) | `show_condition`, `show_city` |
  | `clipboard` | `Services.ClipboardHistory()` → overlay Clipboard | `show_count` |
  | `recorder` | `Services.IsRecording()` | `hide_when_idle`, `show_label`, `audio`, `fps` (30/60), `mode` (screen/region), `dir` |
  | `caffeine` | `ephemeral:idle_inhibitors` (espelhado pelo engine) | `show_label`, `duration_min` (0/15/30/60/120 min), `icon_style` (coffee/eye/moon), `notify` |
  | `disk` | `Services.Disk(mount)` | `mount`, `alert_threshold`, `display` (percent/free/used) |
  | `workspaces` | `Services.Workspaces()` + `Zenith.dispatch("workspace", n)` | `style` (pills/dots/numbers), `count_mode` (fixed/dynamic), `fixed_count`, `show_occupied`, `scroll_switch` |
  | `window` | `Services.ActiveWindow()` | `max_chars`, `show_icon`, `show_class`, `empty_text` ("" oculta) |
  | `volume` | `Services.Audio()`, `SetVolume`, `ToggleMute` | `show_percent`, `scroll_step`, `max_volume` (100/150), `click_action` |
  | `network` | `Services.Network()` | `label_mode` (name/ip/none), `show_signal`, `max_chars` |
  | `battery` | `Services.Battery()` | `show_percent`, `show_time`, `low_threshold`, `hide_when_absent`, `hide_when_full` |
- **Atualização:** workspaces/janela re-renderizam nos eventos do Hyprland (inclusive `windowtitlev2`); rajadas de eventos são coalescidas em um único re-render por iteração do loop. Volume/bateria/rede via `SystemService::bar_status_fingerprint()` no tick; atalhos de volume/brilho passam por `zenith action ...` e atualizam na hora.
- **Configurações:** páginas em `settings/pages/<id>.luau` montadas com `settings/components.luau` (a amostra renderiza o próprio widget); sem página própria o widget usa `C.auto_page`. A sidebar e a aba Clusters (agrupada por seção × vaga, com setas de ordem e ponto liga/desliga) saem do registro.

### 3.8. Configurações Modulares (`settings/registry.luau`)
- **Registro único de categorias:** `Registry.general` (Aparência, Barra, Hora e Data, Telemetria, Dock, Launcher, Overlays, Atalhos, Sistema) + `Registry.widgets()` derivado de `bar/widgets`. Cada categoria declara `module`, `prefixes`, `exclude_prefixes` opcionais (chaves excluídas de restauração e do selo de modificado, ex.: clima e monitor em Sistema) e `keywords`.
- **Prefixos externos (`EXTRA_PREFIXES`):** páginas de widgets cobrem suas chaves de overlays/serviços (`clipboard` → `overlays.clipboard`, `notifications` → `notifications.daemon`/`notifications.toasts`, `power` → `overlays.power`, `telemetry` → `services.systemMonitor`, `weather` → `services.weatherCity`/`services.weatherUnits`).
- **Busca** na sidebar: normalização sem acentos, pontuação ou hífens (ex: "wi-fi" acha Rede); Enter abre o 1º resultado. Estado em `ephemeral:settings.search` (não persiste).
- **Modificado / Restaurar página:** ponto de aviso no item cuja página difere do `config.json`; "Restaurar página (N)" (2 cliques) desfaz os overrides dos `prefixes` respeitando `exclude_prefixes`.
- **Cartão comum de widget** (`C.widget_options`, anexado automaticamente): fundo próprio, tooltip e ações de clique / clique direito / clique do meio.
- **Overlays:** prazo/lado do OSD e do Toast, corpo do Toast, início da semana do Calendário, confirmação/perfis/comando de bloqueio do menu de Energia, alinhamento adaptativo (`overlays.position_mode = "auto"|"fixed"` para seguir o widget de origem na barra).
- **Widgets personalizados:** catálogo com templates prontos (uptime, IP público, VPN, temperatura da CPU, kernel, clima) exibido em `settings/pages/custom.luau` para criação direta de instâncias.
- **Sistema:** lista dos overrides com reset por chave, atalhos para as páginas modificadas, salvar no `config.json` e descartar tudo; comandos externos (`services.*`) e cidade do clima.
- **Isolamento:** cada página é importada sob demanda com `pcall`; erro vira `C.error_page` sem derrubar o menu.

### 3.9. Interação (Milestone 18)
- **Sliders** (`C.slider`) para valores contínuos: opacidade da barra, escalas de texto/interface, prazos do OSD/Toast, intervalo/caracteres do widget personalizado.
- **Seletor de cor** (`C.color_picker`): tons da paleta + hex livre (`#rgb`/`#rrggbb`); destaque em hex na Aparência e cor própria da borda da barra (`bar.border_color_type = "custom"`, `bar.border_color_custom` = nome ou hex).
- **Perfis:** salvar/aplicar/excluir conjuntos nomeados de alterações (Sistema ou `zenith settings profile ...`); aplicar é desfazível.
- **Arrastar e soltar** na aba Clusters: fichas entre vagas, sobre outra ficha (ordem) ou em Ocultos.
- **Teclado:** Tab/Shift+Tab/setas/Enter/Esc em todos os overlays; nas Configurações Ctrl+Z/Ctrl+Shift+Z (desfazer/refazer), Ctrl+F (busca), Ctrl+↑/↓ e PageUp/PageDown (página anterior/próxima).
- **Prévias ao vivo** em todos os modais registrados via `Overlay.register`: Overlays (OSD, Toast, Calendário, Energia), páginas individuais de widgets (`battery`, `bluetooth`, `brightness`, `clipboard`, `clock`, `media`, `network`, `notifications`, `power`, `volume`) e superfícies (`dock`, `launcher`).
- **Desfazer** no cabeçalho ("Desfazer: <página › opção>") e refazer.
- **Widget personalizado** (`bar/custom`): saída de qualquer comando na barra; várias instâncias; página própria com catálogo de modelos.
- **Animações:** páginas entram deslizando, toggles com fade (mola no engine).
- **Polimento & Acessibilidade:** descrições quebram linha; seções e cartões com responsividade fluida (`width = "100%"`, `max_width = content_width`, sem corte horizontal em 720–900px); contraste WCAG 2.1 no modo claro (bordas `#7c7f93` com razão ≥ 3.0:1 contra `#eff1f5` e acentos Latte calibrados); rolagem por container; `appearance.uiScale` escala overlays e este menu.

### 3.10. Marcos da Release `v0.5.0`
- **Identidade Visual v1.0 (100%):** `core/icons.luau` com **148 SVGs Rounded 2.0px**, **301 entradas** no `GLYPH_BRIDGE`, emblema **Sextante Orgânico (`S2`)** e **100% dos 37 overlays migrados** (12 diários + 19 secundários + demais; guarda `tests/test_icons_v1_coverage.py`).
- **Zero-Subprocess v2:** serviços nativos em Rust (`ScanWallpapers`, `RecentFiles`, `RecentProjects`, `TrashCount`, `EmptyTrash`, `CalendarEvents`, `DominantColor`, `HyprKeybinds`) + **UDisks2 D-Bus** (`Mount`/`Unmount`/`PowerOff`), letras em `overlays/Media.luau` via `curl` + parser JSON/LRC puro em Luau e ações seguras de cópia via `copy:` (incluindo `overlays/Translator.luau`).
- **Multi-Compositor de ponta a ponta:** `CompositorService::dispatch` e `WindowAction` em `crates/zenith-services/src/compositor.rs` para Hyprland, Sway e Niri + degradação graciosa nas Configurações quando `supports_hypr_config = false`.
- **Resiliência & Caches Compactos:** backoff exponencial anti crash-loop em `bar/kdeconnect.luau` (`tests/test_kdeconnect_no_crash_spam.py`) e caches SVG/SHM compactos com chave **FNV-1a** (`16 MB`/96 entradas em `image.rs`, `8 MB`/64 entradas em `shm.rs`).
- **Empacotamento & Métricas (`meu-nixos`):** `packaging/aur/PKGBUILD`, `packaging/aur/PKGBUILD-git`, workflow `.github/workflows/release.yml`; SHM/sway headless medido em **`31.5 MB VmRSS / 24.3 MB PSS`** com 148 SVGs `resvg` e CPU ociosa **`0.6%`**.
- **CLI & Verificação:** `zenith doctor [--json]`, `zenith init [dir] [--force]`, `test_visual_antivga_and_render_contracts` (`tests/tests/visual_snapshots.rs`) e `test_theme_switch_and_svg_icons_memory_stability` (`tests/tests/memory_vmrss.rs`).

---

## 4. Próxima Etapa (Roadmap)

Concluído: reatividade fina por `deps` (render memoizado por widget; o tick não limpa mais o cache de módulos),
barra/workspaces por monitor, Dock reescrito, raio por canto no renderer (sem margem negativa) e texto com
reticências pela largura real.

1. **Signals por propriedade:** além do memo por widget, ligar ícone/cor a sinais do engine (hoje só texto) para
   atualizar sem reavaliar o widget.
2. **Quebra de linha:** `truncate` corta em uma linha; texto multi-linha com altura medida exige measure function no Taffy.
