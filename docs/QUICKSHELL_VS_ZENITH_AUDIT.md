# Auditoria Completa: Quickshell Custom vs Zenith-Shell & Blueprint de Melhorias

> **Escopo:** comparação arquivo-a-arquivo entre a shell Quickshell customizada de referência (`target/quickshell-ref/quickshell/`, 381 arquivos) e o Zenith-Shell v0.5.0 (`config/zenith/`, 154 arquivos; `docs/DESIGN.md`), apoiada nos snapshots reais (`target/snapshots-quickshell/`, 32 PNGs vs `target/snapshots-v0.5.0-dark/`, 55 PNGs).  
> **Hardware-alvo:** `1366×768 @ 1x` (laptop Wayland).  
> **Restrição arquitetural:** Waves de implementação 100% em Luau + `resvg 0.48` (`Zenith.Image`), **zero alteração em Rust**.

---

## §1. Resumo Executivo & DNA Comparado

A Quickshell do usuário não é "mais moderna" por causa de QML ou blur: em vários pontos (leitura de popups, consistência de ícones, Settings, Notificações, uso de CPU/RAM e arquitetura de serviços) o **Zenith-Shell já é nitidamente superior**. A sensação de que certas superfícies da Quickshell parecem mais *"editoriais, respiradas e polidas"* vem de **seis decisões pontuais de composição visual**:

1. **Contenção de bordas (Hierarquia por tom, não por grade de arame):** na barra da Quickshell (`modules/bar/Bar.qml` + `shared/PillWidget.qml`), ícones ociosos respiram sem contorno pesado; só clusters agrupados, controles ativos ou hovered ganham pílula tonal. No Zenith (`bar/common.luau:174-181`, visível em `bar_01_quickshell.png`), `widget_background = true` desenha `border_width = 1` + `inner_highlight` em **todos** os widgets, criando efeito de caixa dentro de caixa.
2. **Micro-visualização de dados (Gráficos nativos onde hoje há só texto/barra reta):** a Quickshell usa `CircularGauge.qml` (barra + Desktop Canvas), curva horária suave com gradiente em `BarWeatherPopup.qml:601-691`, barras min–max térmicas com % chuva (`BarWeatherPopup.qml:721-795`), `WaveformSeekBar.qml` (42 barras em `r=1.5`) e sparklines de área preenchida em `SystemMonitorPopup.qml:457-486`. O Zenith já tem os dados de serviço, mas quase tudo ainda renderiza como texto ou `Overlay.meter` retangular.
3. **Hierarquia clara de ação primária:** botão Play circular sólido em destaque (`BarMediaPopup.qml`, `LockMediaWidget.qml`), dia atual circular no calendário (`CalendarPopup.qml`), anéis circulares semânticos de `88px` no `PowerMenu.qml` e chips de atalho `KeycapBadge.qml`. No Zenith, vários botões de transporte/energia têm peso visual idêntico (todos retangulares com borda).
4. **Resumos de contexto acima das abas ("Hero Editorial"):** `CalendarPopup.qml:717-999` abre com relógio gigante, badges (`Sem`, `Dia`, `UTC-3`) e 4 chips clicáveis de contagem (`tarefas`, `eventos`, `pomodoros`, `notas`); `LockSurface.qml` posiciona pílulas no topo (status + clima) e um card completo de mídia com capa e transporte; `PowerMenu.qml` mostra relógio `84px`, uptime e barra de atalhos de teclado.
5. **Densidade adaptativa em `1366×768`:** `BarWeatherPopup.qml` encaixa 6 métricas em **1 linha horizontal** (`640×395`) em vez de 2×3 (`Weather.luau` em `560×395+`), liberando espaço para 7 horas + 7 dias completos.
6. **Superfície ambiental no desktop:** `modules/canvas/DesktopMetricsWidget.qml` (4 anéis `CircularGauge`), `DesktopNotesWidget.qml` e `DockMprisPill` / espectro acima do dock compõem um canvas vivo — desde que respeitem contraste (ponto onde a própria Quickshell falha).

### Achados honestos de defeitos e drift observados nos snapshots/código

| Origem | Evidência verificada | Impacto |
| :--- | :--- | :--- |
| Quickshell (`qs_audio.png`, `qs_clipboard.png`, `qs_settings.png`, `qs_system_monitor.png`) | Opacidade insuficiente (`panelBg: 0.84`, `glassBg: 0.86`) permite vazamento severo de gauges, notas e texto do desktop por trás dos popups. Em `qs_settings.png`, o CheatSheet e as notas ficam visíveis sob os sliders. | Confirma que **NÃO** devemos reduzir opacidade do Matte Velvet (`0.96`). |
| Quickshell (`qs_bar.png`, `qs_power.png`, `qs_weather.png`) | Tema creme/amarelo claro sobre fundo escuro gera texto ilegível no relógio do Desktop Canvas (`qs_bar.png`), nos rótulos de ação do `PowerMenu` (`qs_power.png`) e no card `SOL` / badge `Muito Alto` (`qs_weather.png`). | Confirma superioridade do motor `core/theme.luau` (contraste garantido). |
| Quickshell (`qs_bar.png`) | `DynamicIsland` aberta em mídia sobrepõe o centro da barra superior. | Zenith deve manter âncora exclusiva abaixo da barra (sem sobrepor widgets). |
| Quickshell (`qs_control_center.png`, `qs_notifications.png`) | Capturas realizadas com os popups **fechados** (apenas desktop/barra visíveis). | Auditoria dessas 2 superfícies na QS baseia-se **exclusivamente no código QML**, não nos PNGs. |
| Zenith (`config/zenith/config.json` vs `AGENTS.md`) | `config.json` define `"format_preset": "compact"` (`height: 24`, `radius: 8`, `widget_background: false`), mas `AGENTS.md` §4.1 ainda lista `quickshell` como padrão. | Drift documental a reconciliar ao evoluir o preset `quickshell`. |
| Zenith (`overlay_LockScreen.png` / `LockScreen.luau:107`) | Relógio `lock_clock` (`font_size = Theme.font.display * 6` = `120px`, `font_weight = "extralight"`, `font_family = "Inter Display"`) **não aparece renderizado** no snapshot `overlay_LockScreen.png`, deixando vão escuro entre o badge `Sessão bloqueada` e as pílulas de clima/mídia. | Bug visual real de alta prioridade (P0): auditar valor do sinal `Time` no headless e/ou peso/tamanho aceito pelo `cosmic-text`. |
| Zenith (`overlay_Media.png` / `Media.luau:468-516`) | No snapshot, a faixa não exibe a linha de waveform nem a barra de progresso/tempos, e o botão `Copiar` ocupa largura desproporcional frente a `Letra` e `62%`. | P0: garantir estado visual coerente da seekbar e hierarquia do botão Play/Pause. |
| Zenith (`overlay_Weather.png` / `Weather.luau:402-560`) | Card `HORÁRIA` mostra apenas 4 horários (sem curva sparkline) e card `3 DIAS` deixa ~45% da altura inferior vazia ao lado da coluna esquerda. | P0: sparkline SVG + preenchimento equilibrado (até 7 dias quando disponível ou densidade justa) + métricas 1×6. |

---

## §2. Matriz Comparativa Superfície-a-Superfície

### Tabela-Resumo (14 superfícies)

| # | Superfície | Quickshell (ref.) | Zenith-Shell (atual) | Gap principal | Prioridade |
| :-: | :--- | :--- | :--- | :--- | :-: |
| 1 | Design System & Tokens | `core/{DesignTokens,Style,ColorScheme}.qml` | `core/{theme,overlay,icons}.luau`, `docs/DESIGN.md` | Sem primitivas de gráfico/keycap e excesso de borda em widgets internos | P0 |
| 2 | Barra Superior | `modules/bar/Bar.qml` (`745L`), `RightBarModules.qml` (`277L`), 24 comps | `bar/{init,formats,common}.luau`, 29 widgets | Dupla borda no preset `quickshell`, telemetria textual (sem anéis), mídia sem mini-espectro/progresso | P0 |
| 3 | Dock & Dynamic Island | `modules/dock/` (14 arq.), `modules/island/DynamicIsland.qml` (`857L`) | `overlays/Dock.luau` (`667L`), `overlays/DynamicIsland.luau` (`532L`) | Dock sem pílula MPRIS/barra de espectro discreta e indicador numérico/janela; Island pode ganhar barra de progresso/dimensões por estado | P1 |
| 4 | Desktop Canvas | `modules/canvas/` (6 arq.) | `overlays/DesktopCanvas.luau` (`447L`) | Lista empilhada única (`420px`) vs widgets modulares (4 anéis `CircularGauge`, notas com cabeçalho editorial, relógio poster) | P1 |
| 5 | Weather | `overlays/BarWeatherPopup.qml` (`1642L`) | `overlays/Weather.luau` (`812L`) | Sem curva sparkline horária, só 3 dias (meio vazio), métricas 2×3 em vez de 1×6 | P0 |
| 6 | Calendar | `overlays/CalendarPopup.qml` (`3640L`) | `overlays/Calendar.luau` (`890L`) | Sem hero (relógio + badges + 4 chips de contagem), sem aba `Notas`, sem toggle `M/W`, célula "hoje" quadrada em vez de círculo | P1 |
| 7 | Media | `overlays/BarMediaPopup.qml` (`977L`), `WaveformSeekBar.qml` (`148L`) | `overlays/Media.luau` (`808L`) | 7 botões de transporte com mesmo peso/borda, sem Play circular sólido, sem slider de volume inline, waveform não SVG | P0 |
| 8 | Audio | `overlays/AudioPopup.qml` (`581L`), `AudioEqualizerSection.qml` (`300L`) | `overlays/Audio.luau` (`362L`) | Sem aba `EQ` (10 bandas + 7 presets), sem toggle `RNNoise`, ícones duplicados (`Tudo` e `Mixer` usam `sliders`), sem steppers `- / +` | P1 |
| 9 | Clipboard | `overlays/ClipboardPopup.qml` (`1149L`) | `overlays/Clipboard.luau` (`608L`) | Já tem paridade quase total; falta subtítulo com hint de teclado, badge `#id • categoria`, e visibilidade opcional/consistente de chips | P1 |
| 10 | Control Center, Network & Notifications | `ControlCenterPopup.qml` (`1238L`), `NetworkPopup.qml` (`2196L`), `BarNotificationsPopup.qml` (`1263L`) | `ControlCenter.luau` (`507L`), `Network.luau` (`590L`), `Notifications.luau` (`316L`) | CC sem cabeçalho de host/uptime nem steppers; Network sem aba Bluetooth unificada / velocidade+ping inline / QR inline; Notifications do Zenith já é mais limpo | P1/P2 |
| 11 | System Monitor, Utility & OSD | `SystemMonitorPopup.qml` (`1360L`), `UtilityMenu.qml` (`877L`), `OSD.qml` (`574L`) | `SystemMonitor.luau` (`963L`), `Utility.luau` (`1138L`), `OSD.luau` (`101L`) | SysMon só 2 sparklines de barras (sem GPU/TEMP em curva suave e sem tira GPU CLK/PWR/VRAM); Utility sem grade compacta de atalhos; OSD do Zenith já é superior em limpeza | P1/P2 |
| 12 | Power Menu | `modules/dashboard/PowerMenu.qml` (`338L`) | `overlays/Power.luau` (`196L`) | Card lateral `340px` com botões retangulares vs overlay fullscreen com relógio `84px`, 6 anéis semânticos `88px`, uptime e barra de atalhos | P0 |
| 13 | LockScreen | `modules/lockscreen/LockSurface.qml` (`460L`), `LockMediaWidget.qml` (`177L`), `LockWeatherWidget.qml` (`57L`) | `overlays/LockScreen.luau` (`205L`) | Relógio `120px` invisível no snapshot; falta pílulas de canto (topo-esq/topo-dir), card de mídia com capa (`320×74`) e botão enviar inline | P0 |
| 14 | Launcher & Settings | `modules/launcher/Launcher.qml` (`3838L`), `ModeBar.qml` (`220L`), `SettingsCenterView.qml` (`2191L`) | `overlays/Launcher.luau` (`1345L`), `settings/{init,components,registry}.luau` | Launcher sem `KeycapBadge` consistente nas dicas; Settings do Zenith é **muito superior** (só precisa de badges de atalho e polimento de truncamento nos cards de formato) | P2 |

---

### Análise Detalhada por Superfície

#### 1. Design System, Tokens & Hierarquia de Superfícies
- **Quickshell:** `core/DesignTokens.qml` (`204L`) centraliza espaçamento (`2/4/6/8/12/16/24`), raios (`4/8/12/16/20`), opacidades semânticas (`textOpacitySecondary: 0.72`, `textOpacityTertiary: 0.56`, `hoverBorderOpacity: 0.14`, `activeBorderOpacity: 0.28`), molas (`springDefault: 5.5`, `springBouncy: 8.0`, `springSnappy: 11.0`) e tamanhos de barra (`barExpandedHeight: 44`, `barCompactHeight: 36`, `barItemHeight: 30`). `core/Style.qml` (`139L`) expõe `primaryContainer` (`16%`) e `primarySubtle` (`8%`). `shared/KeycapBadge.qml` (`121L`) desenha teclas com borda inferior em relevo `2px` e destaque especial para `Super`.
- **Zenith-Shell:** `core/theme.luau` (`702L`) já é superior em cor (Matte Velvet Dinâmico, Anti-VGA `L ≤ 0.862`, fallback Zenith Slate `216°`, zero vazamento de hex em 16 arquivos testados por `test_visual_beauty_contracts.py`). Porém `core/overlay.luau` (`553L`) aplica `border_width = 1` + `inner_highlight = Theme.specular` em praticamente todo `Overlay.button`/`Overlay.item`, reduzindo o contraste entre contêiner pai e controle filho. Falta uma biblioteca compartilhada de primitivas visuais (`core/charts.luau` para `ring_gauge`, `sparkline`, `range_bar`, `waveform`, `keycap`) e um helper explícito de **botão tonal sem borda** (`border_width = 0` em estado ocioso, borda apenas em `active`/`hover`).
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):** manter `Theme.radius.*`, `Theme.space.*`, `Theme.font.*` (piso `10px`, sem copiar `9px`/`8px` da QS), e introduzir variante `variant = "ghost" | "tonal"` em `Overlay.button` (mantendo `Overlay.button` padrão compatível com `test_visual_beauty_contracts.py`) + criar `config/zenith/core/charts.luau`.

#### 2. Barra Superior (`Bar.qml` vs `bar/`)
- **O que é melhor na Quickshell:**
  - `Bar.qml:42-48, 117` adota `barCompactHeight = 36` para `screenWidth <= 1366`, pílula única contínua (`radius = 16`, `border.width = 1`).
  - `PillWidget.qml:63-95, 116-121` reserva fundo e borda visíveis fortes para `_activeState` (`checked || popupOpen`); widgets ociosos na barra (`RightBarModules.qml:108-220`) ficam suaves (`surface` a `16%` / borda `outlineVariant` a `35%`, ou apenas ícone) — resultado limpo em `qs_bar.png`.
  - `BarHardwareMonitorTile.qml` (`61L`, `h=26`) + `HardwareMonitors.qml` (`143L`) agrupam **4 `CircularGauge` em cápsula única** (CPU, RAM, GPU, Temp), cor vermelha automática acima de `90%`.
  - `BarMediaStatus.qml` (`615L`) inclui miniatura `r=9`, 3 barras de mini-espectro (`AudioSpectrumService.miniBars`), controles inline compactos (`18×18`, Play `20×20`) e **barra de progresso `2px` na base** da pílula (`L534-546`).
  - `WorkspaceIndicator.qml` (`414L`) usa pílulas expansíveis com **mini-ícones XDG de até 2 apps por workspace** (`12×12`, `L340-351`), número do workspace, ponto de `specialHasWindows` e contraste invertido no ativo.
  - `Clock.qml` (`67L`) coloca hora em `Inter` + acento e data secundária a `65%` sem ícone repetitivo (ou opcional).
- **Estado atual no Zenith-Shell:**
  - `bar/formats.luau:50-77` (`quickshell`): `height = 40`, `margin_top = 6`, `radius = 16`, `widget_background = true`, `auto_compact_width = 1366`. Em `bar_01_quickshell.png`, cada widget recebe `Theme.alpha(Theme.surface, 0.85)` + `border_width = 1` + `Theme.specular`, saturando visualmente a barra com ~14 retângulos contornados.
  - `bar/telemetry.luau` (`161L`): apenas ícone SVG + `12% | 38%` (sem GPU/Temp, sem anéis circulares).
  - `bar/media.luau` (`110L`): capa `16×16` (`r=4`) apenas fora do modo compacto, sem `object_fit = "cover"`, sem mini-espectro e sem progresso na base; no snapshot `bar_01_quickshell.png` usa glifo Nerd Font `"󰏤"` / `"󰐊"` em `Zenith.Text` (`L78-83`) em vez de `Icons.node`!
  - `bar/workspaces.luau` (`225L`): pontos/pílulas/números limpos (`dots` por padrão), sem mini-ícones de apps ocupando o workspace.
  - `config/zenith/config.json` está em `"format_preset": "compact"` (`24px`), não `"quickshell"`.
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - No preset `quickshell` (`bar/formats.luau`), ajustar `height` para `34–36` (em `<=1366`), `widget_background = false` por padrão (mantendo overrides `bar.<id>.style.background = "on"`), e em `bar/common.luau` criar agrupamento tonal sutil para widgets ativos/hovered sem borda `1px` em todo widget ocioso (preservando `inner_highlight = if widget_bg then Theme.specular else nil` exigido por `test_visual_beauty_contracts.py:101`).
  - Adicionar modo `style = "gauges"` em `bar/telemetry.luau` usando `Charts.ring_gauge(18..20, pct, icon, color)` (CPU, RAM, e GPU/Temp opcionais se fornecidos por `Services`).
  - Migrar ícones de `bar/media.luau:52,78-83` de glifos Nerd Font para `Icons.node`, adicionar `object_fit = "cover"` na capa e barra de progresso fina `2px` (via `Zenith.Box`) na base do widget + opção de mini-espectro de 3 barras quando `playing`.
  - Modo opcional em `bar/workspaces.luau` para `style = "pills"` mostrar número + indicador de ocupação (mini-ícones de apps ficam em P2 pois dependem de dados completos de clientes por workspace no sinal `Workspaces`).

#### 3. Dock & Dynamic Island
- **O que é melhor na Quickshell:**
  - `Dock.qml` (`988L`, `dockHeight: 60`, `dockItemSize: 46`, `radius: 20`) integra `DockMprisPill.qml` (`246L`, capa `32×32`, progresso `2px` no topo/base, `prev/play/next` `24×24`), `DockItem.qml` (`637L`, badge de contagem `14–16px`, barra de progresso no ícone, indicador de áudio `14px`, hover ring), e **barra de espectro** discreta acima do dock (visível em `qs_bar.png`).
  - `DynamicIsland.qml` (`857L`) + `DynamicIslandUtils.js` (`L37-52`) adaptam dimensões dinamicamente por estado e hover: `recording` (`230→270×40`), `battery_critical` (`280→310×44`), `kde_connect` (`310→340×44`), `media` (`330×42 → 380×56`), `pomodoro` (`220→260×38`), `privacy` (`180→220×34`), com capa redimensionada no hover (`28→38px`) e mini-espectro de barras `2.5px`.
- **Estado atual no Zenith-Shell:**
  - `overlays/Dock.luau` (`667L`, `dock.height: 58`, `icon_size: 40`, `magnification_scale: 1.55`) já possui `show_mpris`, `show_recent_files`, `show_running`, `show_scratchpad`, `show_trash`, `show_utilities` e `DockMenu.luau` (`659L`).
  - `overlays/DynamicIsland.luau` (`532L`) já cobre os 6 estados (`recording`, `battery`, `kde`, `media`, `privacy`, `pomodoro` + `osd`) com `Theme.radial_gradient` e `Common.service("Spectrum", 4)`, mas mantém largura travada em `380–420px` (`L521`), desperdiçando espaço horizontal em estados simples (`privacy`/`pomodoro`).
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - Em `DynamicIsland.luau`, dimensionar largura por estado (`privacy: 200`, `pomodoro: 236`, `recording: 252`, `battery/kde: 300`, `media: 360–390`), **sempre** com âncora logo abaixo da barra (nunca sobrepor a barra como `qs_bar.png`), mantendo `Theme.radial_gradient` e `object_fit = "cover"`.
  - No `Dock.luau`, refinar o `DockMprisPill` com barra fina `2px` de progresso e badge de contagem com contraste `Theme.on_primary` sobre `Theme.primary`/`Theme.error`. Espectro acima do dock fica em P2 (evitar overlay extra permanente na faixa inferior em `1366×768`).

#### 4. Desktop Canvas (`modules/canvas/` vs `overlays/DesktopCanvas.luau`)
- **O que é melhor na Quickshell:**
  - Layout **distribuído em 3 cantos** (`qs_bar.png`): `DesktopClockWidget.qml` (topo-esquerda, relógio poster), `DesktopMetricsWidget.qml` (`150L`, topo-direita, **4 `CircularGauge` lado a lado**: CPU, RAM, GPU, Temp com rótulo mono abaixo), `DesktopNotesWidget.qml` (`159L`, base-direita, `260×200`, `radius: 12`, cabeçalho `NOTAS RÁPIDAS` com ponto colorido `8px`). O centro do papel de parede fica livre.
- **Estado atual no Zenith-Shell:**
  - `overlays/DesktopCanvas.luau` (`447L`) é um **card central único empilhado** (`CANVAS_WIDTH = 420`, `side = "center"`, `layer = "bottom"` se `persistent`), agrupando relógio (`76px`), métricas retangulares (`48px`), espectro (`36px`), clima (`48px`) e notas. Em `1366×768`, uma caixa central opaca tampa o ponto focal do wallpaper.
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - Substituir o bloco de métricas textuais/barras (`METRICS_H = 48`) por fileira de **4 anéis `Charts.ring_gauge(48, ...)`** (CPU, RAM, Disco/GPU, Temp) com legenda mono (`Theme.font.caption`).
  - Oferecer layout `overlays.desktop_canvas.layout = "compact" | "corners"` (padrão seguro: manter `layer = "bottom"`, **nunca** texto escuro sobre fundo escuro — usar superfície Matte Velvet `0.88–0.94` ou halo/sombra legível no relógio). P1 para os gauges circulares + cartão de notas com ponto indicador; P2 para desacoplar os 3 cantos em janelas independentes.

#### 5. Weather (`BarWeatherPopup.qml` vs `Weather.luau`)
- **O que é melhor na Quickshell:**
  - `width: 640`, `height: 395` (`L120-121`), bem equilibrado em `1366×768`.
  - **Gráfico de temperatura horária (`tempChart`, `L601-691`):** curva quadrática suave (`quadraticCurveTo`) com preenchimento gradiente vertical (`accent` `30%→0%`), pontos `r=2.2` e rótulos de temperatura acima de cada 2º ponto, cobrindo até 12 horas em tira rolável (7 visíveis em `qs_weather.png`).
  - **Previsão 7 dias (`L721-795`):** cada linha traz dia (`32px`), ícone (`16px`), % chuva azul (`26px`), mínima (`20px`), **barra de amplitude térmica `4px`** posicionada relativamente ao `wMin..wMax` da semana, e máxima (`20px`). Sem espaço morto!
  - **Faixa inferior 1×6 (`L815+`):** 6 tiles lado a lado (`SENSAÇÃO`, `VENTO`, `UMIDADE`, `ÍNDICE UV`, `PRESSÃO`, `SOL`) com ícone `26×26` tinted (`r=7`), mantendo altura total enxuta em `395px`.
- **Estado atual no Zenith-Shell:**
  - `overlays/Weather.luau` (`812L`, `WIN_WIDTH = 560`, `WIN_HEIGHT = 395`) já tem abas (`Previsão` / `Opções`), hero com ícone Rounded 2.0px, temperatura `Inter/mono` com `letter_spacing = -0.02`, selo `Online`, e os 6 tiles de telemetria.
  - Pontos fracos claros em `overlay_Weather.png`: (a) `HORÁRIA` mostra só **4 colunas de texto** (teto `idx > 5`, sem sparkline); (b) `3 DIAS` fica metade vazio por esticar junto à coluna esquerda (`hero + hourly`); (c) 6 métricas quebram em **2 linhas × 3 colunas**, aumentando a altura vertical.
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - Alargar `WIN_WIDTH` de `560` para `620–640px` (45% da largura em `1366px`, zero aperto) e alinhar os 6 tiles de telemetria em **1 linha horizontal (`1×6`)** com `padding` enxuto e `font_size = Theme.font.caption` (`10px`, respeitando o piso!).
  - Renderizar `Charts.sparkline(292, 44, temps, { fill = true, dots = true, labels = true, stroke = Theme.primary })` **abaixo** da linha de ícones/horas dentro de `weather_hourly_card` (`object_fit = "fill"` — ver alerta técnico em §4!).
  - Em `daily_card`, substituir a barra `Zenith.Box` interna estática por `Charts.range_bar(72, 6, d_low, d_high, week_min, week_max, ...)` com gradiente térmico (`secondary/blue → warning/primary`), e preencher até 7 dias (quando `snap.daily` retornar; no preview `SAMPLE_DAILY`, popular 5–7 dias para eliminar o vazio visível em `overlay_Weather.png`).
  - Preservar `letter_spacing = -0.02` e `letter_spacing = 0.06` (`test_visual_beauty_contracts.py:143-145`).

#### 6. Calendar (`CalendarPopup.qml` vs `Calendar.luau`)
- **O que é melhor na Quickshell:**
  - **Hero superior (`L717-985`, `radius: 14`):** relógio `28px`, saudação + data longa, 3 micro-badges (`Sem 52`, `Dia 358`, `Local (UTC-3)`), linha divisória `1px` e **4 chips clicáveis de resumo com contagem** (`0 tarefas` → aba 1, `1 eventos` → aba 0, `0 pomodoros` → aba 3, `0 notas` → aba 2).
  - **5 abas (`L992-1003`):** `Calendário`, `Tarefas`, `Notas`, `Pomodoro`, `Cronômetro` com badge numérico de contagem nas abas.
  - **Toggle `M | W` (Mês / Semana)** (`monthViewMinWidth: 440`, `weekViewMinWidth: 560`).
  - **Grade mensal sempre cheia (6×7):** dias do mês anterior/seguinte aparecem esmaecidos em vez de buracos vazios; "hoje" é **círculo perfeito** (`border-radius: full`).
- **Estado atual no Zenith-Shell:**
  - `overlays/Calendar.luau` (`890L`, `width = 320`) é mais compacto, já tem 4 abas (`Mês`, `Tarefas`, `Foco`, `Crono`), `week_start`, `dim_weekends`, saudação no sub-título, bolinhas de eventos e fórmula de altura dinâmica verificada por `test_ux2_overlay_heights.py`.
  - Falta: hero compacto com contagem clicável, 5ª aba **`Notas`** (persistida em `Store`), preenchimento dos dias adjacentes (opacity baixa), célula "hoje" circular em vez de rounded-square (`overlay_Calendar.png`), e largura um pouco mais respirada (`360–400px`).
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - Ampliar `width` para `380–400px`, adicionar **Hero compacto** (`HERO_H = 62`) com hora/data, badges `Sem`/`Dia` e 4 chips clicáveis de contagem (`tarefas`, `eventos`, `pomos`, `notas`), preservando a fórmula de altura nomeada com `HERO_H` (atualizar `test_ux2_overlay_heights.py` de forma consciente se `HERO_H` entrar em `win_height` — ver §5!).
  - Adicionar dias adjacentes esmaecidos (`Theme.alpha(Theme.text_muted, 0.35)`) e `border_radius = Theme.radius.full` no dia atual.
  - Integrar 5ª aba `Notas` (P1) ligada ao mesmo armazenamento de notas rápidas do `DesktopCanvas` (sinergia direta!). Toggle `M | W` (visão Semanal `520px`) fica em P2.

#### 7. Media (`BarMediaPopup.qml` + `WaveformSeekBar.qml` vs `Media.luau`)
- **O que é melhor na Quickshell:**
  - `width: 420`, capa `144px` (`r=14`), `WaveformSeekBar.qml` (`148L`): **42 barras finas (`3px`, `r=1.5`)** geradas deterministicamente a partir da chave `artist + title`, cor `accent` até o progresso e `text` a `20%` depois, com knob circular `12px` no hover e tooltip de tempo.
  - **Hierarquia clara no transporte (`qs_media.png`):** botões `prev` e `next` limpos/sem borda pesada flanqueando um **Play/Pause circular sólido grande** (`fill = accent`, ícone `onPrimary`).
  - **Rodapé enxuto:** slider de volume inline do player + duas pílulas compactas (`Copiar`, `Letra`), sem nenhum botão inflado.
  - Badge de codec/qualidade (`audioQualityBadge`) e suporte a múltiplas abas de player (`playerTab`, `r=11`).
- **Estado atual no Zenith-Shell:**
  - `overlays/Media.luau` (`808L`, `width = 360`) já tem pontos fortíssimos: `Theme.radial_gradient` ambiente da capa, `object_fit = "cover"`, espectro CAVA (`16` barras), letras LRC roláveis (`140px`), badge de player + `Hi-Res`, `shuffle`/`rewind`/`prev`/`pause`/`next`/`fast_forward`/`repeat`.
  - Problemas visíveis em `overlay_Media.png`: (a) **7 botões retangulares com borda idêntica** na mesma linha — o botão Pause não se destaca; (b) `Copiar` tem `grow = true` e fica desproporcional perto de `Letra` e `62%`; (c) quando `has_progress` é falso/zero no preview ou stream, some a barra de onda e tempos; (d) `bar_boxes` cria N nós `Zenith.Box` individuais no layout em vez de 1 único SVG leve.
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - Trocar `bar_boxes` procedural por **`Charts.waveform(332, 22, seed, progress, Theme.primary, Theme.surface_container_high)`** (42 barras `r=1.5`, determinístico pela faixa, **1 único nó `Zenith.Image`** com `object_fit = "fill"`, mais suave e barato no `taffy`!). Garantir fallback visual discreto (barra plana de baixa opacidade) mesmo sem `length` se `available`.
  - Reestruturar linha de transporte: `shuffle` / `prev` / **`play_pause` circular sólido (`40×40`, `Theme.radius.full`, `background = Theme.primary`, `color = Theme.on_primary`)** / `next` / `repeat`, mantendo `rewind`/`fast_forward` ou tornando os secundários `ghost` (`border_width = 0` ocioso).
  - Compactar rodapé em `[slider volume inline | Copiar | Letra]` sem `grow = true` exagerado em `Copiar`.
  - Preservar `Theme.radial_gradient` e `object_fit = "cover"` (`test_visual_beauty_contracts.py:121,131`).

#### 8. Audio (`AudioPopup.qml` + `AudioEqualizerSection.qml` vs `Audio.luau`)
- **O que é melhor na Quickshell:**
  - `width: 370`, **5 abas em pílula (`r=14`, `h=28`):** `Tudo`, `Saída`, `Microfone`, `EQ`, `Apps (N)` (`AudioPopup.qml:499-503`), altura máxima adaptativa por aba (`all: 640`, `eq: 380`).
  - `AudioEqualizerSection.qml` (`300L`): **Equalizador de 10 bandas** (`-12dB..+12dB`), **7 presets** (`Flat`, `Grave+`, `Agudo+`, `Vocal`, `Rock`, `Pop`, `Eletrônica`), indicadores de dB e reset por clique duplo.
  - Toggle dedicado de **Supressão de Ruído (RNNoise)** na seção de microfone (visível em `qs_audio.png`).
  - `SmartSlider.qml` (`230L`) com botões circulares `-` / `+` (`r=12`) para ajuste fino com mouse/touchpad.
- **Estado atual no Zenith-Shell:**
  - `overlays/Audio.luau` (`362L`, `width = 360`) é muito mais legível (Matte Velvet `0.96`), tem 4 abas (`Tudo`, `Saída`, `Entrada`, `Mixer`), sliders nativos limpos e troca de sink/source/streams sem subprocessos pesados.
  - Gaps: (a) **ícone duplicado** em `Audio.luau:28,31` (`Tudo` e `Mixer` usam `"sliders"`); (b) sem aba `EQ`; (c) sem toggle `RNNoise` (só se PipeWire/WirePlumber/EasyEffects estiver presente); (d) sem botões `-` / `+` finos ao lado do slider; (e) botões de sink (`Alto-falantes`, `Fone USB`) parecem barras de alerta largas.
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - P1: corrigir ícone da aba `Tudo` (`"grid"`) vs `Mixer` (`"sliders"`), adicionar badge de contagem em `Apps (N)`, compactar steppers `-`/`+` (`24×24`, `r=full`, ghost) e converter cards de saída em linhas `Overlay.item` mais calmas (bolinha ativa em vez de barra vermelha cheia).
  - P2: adicionar aba `EQ` de 10 bandas em modo degradável gracioso (detecta `easyeffects` / `pipewire` filter-chain sem quebrar `test_zero_subprocess_overlays.py` — nunca chamar `python3`/`bash` direto!).

#### 9. Clipboard (`ClipboardPopup.qml` vs `Clipboard.luau`)
- **O que é melhor na Quickshell:**
  - `width: 430`, `height: 540`, subtítulo utilitário (`34 itens · ↑↓ navegar · ↵ colar`), **6 chips de filtro sempre visíveis** (`Todos`, `Texto`, `Código`, `Cores`, `Links`, `Imagens`), micro-metadados por linha (`#11877 • TEXT`, `#11876 • domínio`) e toast transitório de confirmação.
- **Estado atual no Zenith-Shell:**
  - `overlays/Clipboard.luau` (`608L`, `width = 400`) já entrega **quase toda a paridade funcional** com legibilidade muito superior: busca instantânea, fixação (pin), confirmação de limpeza, prévia de imagem (`Zenith.Image` + `object_fit = "cover"`), botão `Abrir` em links, swatch de cor e contadores dinâmicos (`cat_defs` em `L518-525`). Os chips `Código` e `Cores` só ficam ocultos quando `count == 0` (`L529-531` — decisão consciente de economia de espaço!).
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - P1 (micro-polish): adicionar subtítulo de atalhos (`↑↓ navegar · ↵ colar`), micro-badge discreto de categoria/domínio (`TEXT`, `CODE`, `URL`, `#RRGGBB`) nos itens e botão de copiar como texto plano/swatch maior (`22×22`) em itens de cor. Manter ocultação de chips vazios (ou expor via flag) para não poluir em `400px`.

#### 10. Control Center, Network & Notifications
- **O que é melhor na Quickshell (análise via código QML — `qs_control_center.png` e `qs_notifications.png` foram capturados fechados):**
  - `ControlCenterPopup.qml` (`1238L`, `width: 380`): cabeçalho com avatar circular (`38×38`), host + **Uptime**, botões rápidos (`Configurações`, `Bloquear`, `Energia`), grade 2×3 de tiles (`Wi-Fi`, `Bluetooth`, `Não Perturbe`, `Luz Noturna`, `Modo Leitura`, `Modo Jogo`), chevron `>` em Wi-Fi/BT que navega direto ao popup detalhado, `SmartSlider` / `BrightnessSlider` com steppers, card de mídia e atalho `System Hub & Tweaks`.
  - `NetworkPopup.qml` (`2196L`): abas `Wi-Fi` / `Bluetooth` (`NetworkBluetoothTab.qml`, `707L`), métricas inline de **velocidade RX/TX**, **ping (ms)**, **QR Code** da rede ativa, ações de desconectar/esquecer e redes salvas.
  - `BarNotificationsPopup.qml` (`1263L`): agrupamento por app, arquivo histórico (`dismissedNotificationModel`), `dismissByApp` e filtros por urgência.
- **Estado atual no Zenith-Shell:**
  - `ControlCenter.luau` (`507L`) já é **excelente** (`overlay_ControlCenter.png` é um dos overlays mais polidos do Zenith!): grade 2×3 (`Wi-Fi`, `Bluetooth`, `Tema Escuro`, `Não Perturbe`, `Luz Noturna`, `Modo Jogo`), sliders limpos, card MPRIS com `Theme.radial_gradient`, rodapé com `Sistema` e `Utilidades` + ícones topo (`Config`, `Lock`, `Power`).
  - `Network.luau` (`590L`, `width = 360`) já tem Ethernet/Wi-Fi, hero da rede ativa, rede oculta, QR Code, busca e senha inline.
  - `Notifications.luau` (`316L`, `width = 380`) já supera a QS em legibilidade (`overlay_Notifications.png`): agrupamento por app com badge, filtro `Todas` / `Críticas`, borda semântica de urgência, `line_height = 1.35` e `wrap = true`.
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - P1 em `ControlCenter.luau`: adicionar chevron discreto (clique direito/seta) em Wi-Fi/BT para abrir `Network`/`Bluetooth` direto, exibir **Uptime / Host** opcional no subtítulo do cabeçalho e steppers discretos opcionalmente.
  - P2 em `Network.luau`: opcionalmente mostrar RX/TX e latência de gateway caso expostos por serviço nativo em Rust (respeitando zero subprocessos em Luau).
  - `Notifications.luau`: apenas adicionar botão `Dispensar grupo` por cabeçalho de app (P2).

#### 11. System Monitor, Utility Hub & OSD
- **O que é melhor na Quickshell:**
  - `SystemMonitorPopup.qml` (`1360L`, `480×520`): **4 sparkline tiles em 1 linha (`CPU`, `RAM`, `GPU`, `TEMP`, `h=52`, `r=9`)** com curvas `Canvas` preenchidas em gradiente (`30%→0%`), tira de GPU (`CLK`, `PWR`, `EDGE`, `HOTSPOT`, `LOAD`), barras `VRAM` / `GTT`, `DISK /` e `/home`, **3 abas** (`Processes`, `Services`, `Disco & GC`), busca + ordenação (`Sort: CPU`) e botão kill `×` inline.
  - `UtilityMenu.qml` (`877L`): hub modular com cards dedicados em `overlays/utility/` (`Display`, `Video`, `Tools`, `Gallery`, `Wallpaper`) e seleção rápida de perfil de monitor.
  - `OSD.qml` (`574L`): subtítulo do dispositivo ativo (`deviceSubtitle`, ex. nome do fone ao mudar volume) e indicador visual para amplificação `> 100%`.
- **Estado atual no Zenith-Shell:**
  - `SystemMonitor.luau` (`963L`, `width = 360`) já tem **3 abas** (`Hardware`, `Processos`, `Serviços`), alerta térmico `>= 80°C`, barras `CPU/RAM/Swap/Armazenamento`, perfil de energia e botão `htop`. Porém os **sparklines usam barras retangulares** (`sparkline_bars` em `L463`) e só mostram 2 tiles (`CPU`, `RAM`) — no snapshot `overlay_SystemMonitor.png` há só 1 barra visível por card!
  - `Utility.luau` (`1138L`, `500×420` center) já é bem completo (captura, vídeo, display, galeria, ferramentas).
  - `OSD.luau` (`101L`, `width = 272`) é ultra-limpo e segue `test_visual_beauty_contracts.py` + `test_ux2_overlay_heights.py`.
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - P1 em `SystemMonitor.luau`: ampliar `width` para `420–440px`, substituir `sparkline_bars` por **`Charts.sparkline`** (curva + área gradiente + último ponto destacado), expandir de 2 para **4 tiles** (`CPU`, `RAM`, `GPU`, `TEMP`) quando o sinal trouxer dados, e renderizar tira compacta de métricas GPU (`CLK / VRAM / TEMP`) quando disponível.
  - P2 em `OSD.luau`: exibir micro-subtítulo opcional com nome do sink quando mudar volume (sem violar `ROW_H = 34` / fórmula `PAD_Y + #rows * ROW_H + (#rows - 1) * GAP` de `test_ux2_overlay_heights.py`).

#### 12. Power Menu (`PowerMenu.qml` vs `Power.luau`)
- **O que é melhor na Quickshell:**
  - **Experiência fullscreen dramática** (`modules/dashboard/PowerMenu.qml`, `338L`): relógio gigante `84px`, linha de contexto (`Atividade: 6h 38m • Alimentação AC • performance`), **6 anéis circulares de `88×88` (`r=44`, `width: 110, height: 140`)** em cores semânticas distintas (Desligar vermelho, Reiniciar azul, Suspender mauve, Hibernar ciano, Sair âmbar, Bloquear verde), foco por teclado (`Tab/Setas/Enter` + hotkeys `S/R/U/H/E/L/ESC`), **badge de hotkey no canto do anel** (`18×18`, `r=9`), proteção de duplo clique com atraso mínimo (`minConfirmDelayMs: 250`) e legenda de atalhos no rodapé.
- **Estado atual no Zenith-Shell:**
  - `overlays/Power.luau` (`196L`, `width = 340`, `side = "right"`): card lateral compacto com 6 botões retangulares 2×3 (`Overlay.button`), confirmação em 2 cliques com timeout (`confirm_timeout_s = 5`), hotkeys já declaradas em `ACTIONS` (`L22-27`), e **3 perfis de energia** (`Economia`, `Equilíbrio`, `Desempenho`) — feature útil que o `PowerMenu.qml` da QS não oferece como botões clicáveis!
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - P0: adicionar modo `overlays.power.style = "modal" | "panel"` (ou promover `"modal"` como padrão visual de assinatura em `side = "center"`): relógio `56–64px` em `Inter Display` / `Theme.mono`, subtítulo com uptime/bateria/perfil, **6 círculos `76×76` (`r=38`)** com `Charts.ring_gauge`/anel semântico colorido + ícone `26px` Rounded 2.0px + **badge `keycap`** da tecla (`L/U/H/E/R/S`) + linha compacta dos **3 perfis de energia** preservados abaixo + dica de atalhos `Tab · Enter · L U H E R S · Esc`. Usar `Theme.background` a `0.94–0.96` para contraste perfeito (corrigindo o bug de `qs_power.png`!). Manter `local PAD_Y` e compatibilidade com `test_ux2_overlay_heights.py`.

#### 13. LockScreen (`LockSurface.qml` + widgets vs `LockScreen.luau`)
- **O que é melhor na Quickshell:**
  - **Pílulas de canto no topo** (`LockSurface.qml:111-124`, `LockWeatherWidget.qml`, `57L`): esquerda `Sessão Bloqueada` (cadeado + texto); direita `29°C | Céu limpo` (`h=36, r=18`).
  - **Relógio `72px` + data** bem centralizado e visível no topo-centro (`qs_lockscreen.png`).
  - **`LockMediaWidget.qml` (`177L`, `320×74`, `r=14`):** card completo de mídia com **capa do álbum**, título, artista e 3 botões (`prev`, **Play circular sólido**, `next`).
  - **Card de autenticação (`r=18`):** avatar circular `32×32` + usuário + campo de senha (`r=10`) com **botão circular enviar `→` inline** + indicadores de `CAPS LOCK`, status e teclado virtual.
- **Estado atual no Zenith-Shell:**
  - `overlays/LockScreen.luau` (`205L`): emblema **Zênite de Sextante Orgânico `S2` em `52px`** (marca única lindíssima!), badge de usuário, lockout contra força bruta (`Zenith.lockout_remaining_secs()`), pílulas inline de clima e mídia (sem capa e sem botão Play sólido).
  - **BUG visível em `overlay_LockScreen.png`:** `lock_clock` (`font_size = Theme.font.display * 6` = `120px`, `font_weight = "extralight"`, `font_family = "Inter Display"`, `letter_spacing = -0.03`) **não renderizou no snapshot**! (Possível combinação de `font_size` acima do atlas/limite, peso `extralight` ausente no fontconfig ou sinal `Time` vazio no harness headless — precisa ser investigado/validado no Wave 1!).
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - P0: (1) corrigir renderização de `lock_clock` (testar `72–88px` com fallback de peso `light`/`regular` e validação quando `hhmm == ""`); (2) reposicionar `Sessão bloqueada` + `LockWeatherWidget` como pílulas de topo (canto esq/dir, `margin = 20–24px`), mantendo o Sextante `S2` (`44–52px`) acima do relógio central; (3) evoluir `lock_media_widget` para card `320×68` com miniatura `44×44` (`object_fit = "cover"`), título/artista e botão Play circular sólido; (4) adicionar indicador de `Caps Lock` e botão `→` inline dentro de `password_field()`. Preservar `letter_spacing = -0.03` (`test_visual_beauty_contracts.py:141`).

#### 14. Launcher & Settings (`Launcher.qml` + `SettingsCenterView.qml` vs `Launcher.luau` + `settings/`)
- **O que é melhor na Quickshell:**
  - `Launcher.qml` (`3838L`, `600px` / `962px` com preview) + `ModeBar.qml` (`220L`, 18 modos com atalhos numéricos `0–9` e badges `KeycapBadge.qml`, `h=32, r=8`). `PreviewPanel.qml` (`1158L`) rico em metadados.
  - `SettingsCenterView.qml` (`2191L`): tem badge de `Game: OFF/ON` no topo e barra de `Live Compositor Telemetry` (preview de gaps/borders em tempo real).
- **Estado atual no Zenith-Shell:**
  - `overlays/Launcher.luau` (`1345L`, `640×78` vazio / `640×580` aberto) já suporta todos os modos equivalentes (`calc`, `cmd`, `window`, `clipboard`, `emoji`, `snippet`, `unicode`, `recent_files`, `hardware_controls`, `web_search`), além de `ESC` keycap limpo em `overlay_Launcher.png` e `launcher/preview.luau`.
  - **`settings/` do Zenith (`overlay_Settings.png`) é DRASTICAMENTE superior ao `qs_settings.png`:** rail de 6 domínios (`Alt+1..6`), árvore lateral com busca profunda, breadcrumb, catálogo visual de 15 presets com mini-preview, rodapé `N ajustes` + `Desfazer`/`Salvar`, `Restaurar (N)`, contraste impecável e **zero vazamento de fundo**!
- **Adaptação para Zenith (`1366×768` + Luau/`resvg`):**
  - P2 (baixa urgência): reusar `Charts.keycap` nas dicas de rodapé e atalhos de modo do `Launcher.luau` (e opcionalmente no `CheatSheet.luau`), além de corrigir truncamento de descrições nos cartões do Catálogo de Formatos em `settings/pages/bar.luau` (visível em `overlay_Settings.png`: `"Barra flutuante translúcida com pílulas Material 3, cantos arredondados..."`).

---

## §3. O que o Zenith-Shell já faz melhor (Guardrails Anti-Regressão)

Nenhuma melhoria vinda da Quickshell pode violar os pilares abaixo:

| Pilar / Guardrail | Evidência no repositório | Por que NÃO regredir |
| :--- | :--- | :--- |
| **Matte Velvet Opaco (`0.96`)** | `docs/DESIGN.md` §2, `core/overlay.luau:182` (`Theme.alpha(Theme.background, 0.96)`), `overlay_*.png` vs `qs_audio.png`/`qs_settings.png` | Elimina 100% do vazamento visual de texto/widgets do desktop por trás dos popups. |
| **Proteção Anti-VGA Light Mode (`L ≤ 0.862`)** | `docs/DESIGN.md` §3, `core/theme.luau:295-318` | Proíbe `#ffffff` puro em superfícies e garante contraste WCAG ≥ 3:1 nas bordas no modo claro. |
| **Motor Cromático Dinâmico (`palette = "zenith"`)** | `core/theme.luau:268-318`, `qs_bar.png` vs `bar_01_quickshell.png` | Evita bugs de contraste (como texto escuro sobre fundo escuro no canvas/power da QS) e mantém Sóbrio↔Vivo automático. |
| **Ícones Vetoriais Rounded 2.0px (SVG)** | `core/icons.luau` (148 SVGs + 301 entradas `GLYPH_BRIDGE`), `tests/test_icons_v1_coverage.py` | Independência de Nerd Font em overlays (nitidez em 13–16px em `1366×768`). Nunca reintroduzir glifos PUA em `Zenith.Text`! |
| **Emblema Sextante Orgânico (`S2`)** | `core/icons.luau:49-90`, `LockScreen.luau:87`, `bar/app_launcher.luau`, `settings/` | Identidade própria marcante e superior a ícones genéricos de NixOS/arch. |
| **Zero-Subprocess v2** | `tests/test_zero_subprocess_overlays.py` | Bloqueia `Zenith.spawn/exec` com `python3`, `hyprctl`, `gio`, `udisksctl` e `wl-copy` nos overlays migrados. |
| **Multi-Compositor Agnóstico** | `AGENTS.md` §3 (`zenith-services`: Hyprland/Niri/Sway) | A Quickshell é acoplada diretamente ao `Hyprland` QML; novas features de UI no Zenith devem consumir `Common.service(...)`. |
| **Orçamento de Memória & Hot-Reload** | `AGENTS.md` §1 (`31.5 MB VmRSS` / `24.3 MB PSS` SHM, `0.6%` CPU ociosa, hot-reload p95 `< 10 ms`) | Cada gráfico novo em SVG (`Zenith.Image`) deve ter cache e ser **1 nó** em vez de dezenas de `Zenith.Box` filhos. |
| **Settings Center & Notifications** | `overlay_Settings.png`, `overlay_Notifications.png` | Já são significativamente mais organizados, legíveis e responsivos do que na Quickshell. |
| **Contratos de Testes Existentes** | `test_visual_beauty_contracts.py`, `test_icons_v1_coverage.py`, `test_zero_subprocess_overlays.py`, `test_ux2_overlay_heights.py`, `test_bar_widgets.py`, `test_click_defaults.py` | Qualquer alteração de Wave deve manter a suíte verde (ajustando apenas fórmulas explicitamente evoluídas com justificativa). |

---

## §4. Primitivas Visuais Viáveis em Luau + `resvg 0.48` (Zero Rust Risk)

### Verificação real do pipeline SVG no Engine Rust (somente leitura)
- **Dependência:** `resvg = "0.48"` (`crates/zenith-services/Cargo.toml:14`).
- **Rasterizador:** `SystemService::render_svg` (`crates/zenith-services/src/lib.rs:969-990`) cria `resvg::usvg::Tree::from_str` com `Options::default()`, aloca `Pixmap::new(width, height)` e escala por `(width / svg_w, height / svg_h)`.
- **Cache nativo:** `ImageService::load_image` (`crates/zenith-services/src/image.rs:50-97`) cacheia SVGs inline por `svg:{fnv1a_64}:{len}:{target_w}:{target_h}` em LRU — portanto **arredondar entradas dinâmicas** (ex.: porcentagem inteira `0..100`, amplitudes quantizadas) evita churn de cache!
- **Achado crítico de aspecto (`crates/zenith-render/src/image_cache.rs:86-94`):**
  ```rust
  if fit == ImageFit::Fill {
      return ImageService::load_image(src, Some(target_w), Some(target_h)).ok();
  }
  if is_svg {
      let side = target_w.max(target_h);
      return ImageService::load_image(src, Some(side), Some(side)).ok();
  }
  ```
  - **Regra obrigatória:** para todo SVG **retangular** (`sparkline`, `range_bar`, `waveform`, `keycap`), **omita `object_fit` ou use `object_fit = "fill"`** e defina `width='W' height='H' viewBox='0 0 W H'` idênticos ao `Zenith.Image`. Se alguém passar `object_fit = "cover"` ou `"contain"` num gráfico `280×48`, o engine rasteriza em `280×280` com `scale_x != scale_y`, distorcendo linhas e círculos! SVGs quadrados (`ring_gauge`) são imunes.
- **Subconjunto SVG seguro no `resvg 0.48` (reaproveitando `Icons.svg_paint`):**
  - ✅ **Suportado e rápido:** `<path>` (linhas `M/L`, Bézier quadrática `Q`, arcos `A`), `<circle>`, `<rect rx>`, `<line>`, `<polyline>`, `<polygon>`, `<defs><linearGradient x1..y2><stop offset stop-color stop-opacity/></linearGradient></defs>`, `<text>` (preferir texto nativo via `Zenith.Text` quando precisar de alinhamento/fonte `Inter`/`Theme.mono` garantidos, pois `usvg::Options::default()` não herda necessariamente `fontUI`!), `stroke-linecap="round"`, `stroke-linejoin="round"`, `stroke-dasharray` / `stroke-dashoffset`.
  - ❌ **Evitar:** `#rrggbbaa` (hex 8 dígitos — **sempre** usar `Icons.svg_paint(color, attr, alpha)` que emite `#rrggbb` + `*-opacity`), `<filter>`/`feGaussianBlur` (caro no SHM), `animate`/`SMIL`, CSS externo, e strings gigantes sem quantização.

### Módulo proposto: `config/zenith/core/charts.luau` (`--!strict`)

Centralizar **5 primitivas puras** (retornando nó `Zenith.Image` ou `Zenith.Box` composto com `Zenith.Text` quando houver rótulo nítido em `cosmic-text`), com cache interno limitado (ex.: `CACHE_LIMIT = 512`, mesmo padrão de `core/icons.luau:14-24`):

| Primitiva | Equivalente Quickshell | Assinatura Luau sugerida | Estrutura SVG / Técnica segura (`resvg 0.48`) |
| :--- | :--- | :--- | :--- |
| **`ring_gauge`** | `shared/CircularGauge.qml` (`105L`) | `Charts.ring_gauge(size, pct, opts?)` (`opts`: `color`, `track_color`, `stroke_w`, `icon`, `label`, `alert_at`, `id`) | Quadrado `viewBox='0 0 S S'`. Trilha `<circle r fill='none' stroke-opacity>` + arco de progresso via `<circle stroke-dasharray='L C' stroke-dashoffset='...' transform='rotate(-90 cx cy)' stroke-linecap='round'/>` (sem bug em `pct == 100`!). Quantizar `pct` em `math.floor(pct + 0.5)` (`0..100`) para máximo hit-rate no LRU. Ícone central opcional via `Icons.node` sobreposto em `Zenith.Box` ou path inline. |
| **`sparkline`** | `BarWeatherPopup.qml:601-691` & `SystemMonitorPopup.qml:457-486` | `Charts.sparkline(w, h, values, opts?)` (`opts`: `stroke`, `fill_alpha`, `stroke_w`, `dots`, `smooth`, `pad`, `min_v`, `max_v`, `id`) | Retangular `object_fit = "fill"` (default), `width=w height=h viewBox='0 0 w h'`. Curva suave `M x0 y0 Q ...` (ponto médio entre amostras, mesma matemática de `BarWeatherPopup.qml:646-668`). Área abaixo fechada preenchida com `<linearGradient id='g' x1='0' y1='0' x2='0' y2='1'>` (`stop-opacity='0.28' → '0.00'`). Pontos opcionais `<circle r='2.2'/>` (e destaque no último ponto). Rótulos de temperatura/valor ficam em `Zenith.Text` alinhados (zero risco de falta de fonte no `resvg`). |
| **`range_bar`** | `BarWeatherPopup.qml:774-795` | `Charts.range_bar(w, h, low, high, global_min, global_max, opts?)` (`opts`: `low_color`, `high_color`, `track_color`, `id`) | Retangular `object_fit = "fill"`. Trilha `<rect x='0' y='0' width='w' height='h' rx='h/2'/>` + barra interna `<rect x='sx' width='sw' rx='h/2' fill='url(#t)'/>` com `<linearGradient>` horizontal (`low_color` → `high_color`, ex.: `secondary` → `warning`/`primary`). Mínimo visual `sw >= h` para nunca sumir quando `low == high`. |
| **`waveform`** | `overlays/WaveformSeekBar.qml` (`148L`) | `Charts.waveform(w, h, seed, progress, opts?)` (`opts`: `bars`, `played_color`, `idle_color`, `bar_w`, `id`) | Retangular `object_fit = "fill"`. Determinístico via hash simples de `seed` (`artist .. "::" .. title`) gerando `bars` (default `42`) `<rect width='3' height='bh' rx='1.5'/>` centralizados verticalmente. Barras com `i/bars <= progress` usam `played_color`; demais usam `idle_color` (`fill-opacity='0.22'`). Quantizar `progress` em `0.02` (50 passos máx.) para cache estável e baixo churn de RAM. |
| **`keycap`** | `shared/KeycapBadge.qml` (`121L`) | `Charts.keycap(keys, opts?)` (`opts`: `accent`, `size`, `id`) | Para nitidez máxima de texto no `cosmic-text`, compor como `Zenith.Box` leve (pílula `padding: {horizontal: 5, vertical: 1}`, `border_radius = Theme.radius.xs`, `border_width = 1`, `border_bottom`/fundo `Theme.surface_container_high`, destaque `Theme.primary_container` para `Super`), ou SVG de fundo com texto nativo. Reusar em `Power`, `Launcher`, `Clipboard`, `CheatSheet`. |

> **Nota de performance:** evitar recriar SVG de `waveform` a cada segundo em faixas longas — como `progress` é quantizado em `2%` (50 valores por música), uma música de 3 min só gera ~50 entradas no LRU (`< 100 KB` em pixmaps `332×22`), e o `bar/telemetry.luau` só varia entre `0..100` (101 pixmaps `20×20` = `~160 KB` totais).

---

## §5. Blueprint de Implementação em Waves (`feat/quickshell-craft`)

### Priorização P0 / P1 / P2

- **P0 — Impacto Visual Máximo / Assinatura (faz parte das Waves 1 e 2):**
  1. Módulo `config/zenith/core/charts.luau` (`ring_gauge`, `sparkline`, `range_bar`, `waveform`, `keycap`) + testes unitários SVG (sem `#rrggbbaa`, quantização, aspectos).
  2. **LockScreen (`LockScreen.luau`):** corrigir bug crítico do relógio invisível em `overlay_LockScreen.png`, pílulas de topo (status + clima), card de mídia com capa (`object_fit = "cover"`) e botão `→` inline.
  3. **Power Menu (`Power.luau`):** layout modal central de 6 anéis semânticos (`76×76`) + relógio + uptime/bateria + badges `keycap` + preservação dos 3 perfis de energia.
  4. **Barra preset `quickshell` (`bar/formats.luau`, `bar/common.luau`, `bar/telemetry.luau`, `bar/media.luau`):** remover borda dupla de todo widget ocioso no preset `quickshell`, `height` `34–36px` em `<=1366`, anéis `ring_gauge` opcionais em telemetria, migrar glifos PUA de `bar/media.luau` para `Icons.node` + barra de progresso `2px` + `object_fit = "cover"`.
  5. **Weather (`Weather.luau`):** largura `620–640px`, sparkline horária SVG com área gradiente e pontos, `range_bar` térmica gradiente nos dias (preencher 5–7 dias eliminando área vazia) e faixa de 6 métricas `1×6`.
  6. **Media (`Media.luau`):** `Charts.waveform` (42 barras, 1 nó SVG) + botão Play/Pause circular sólido + botões secundários `ghost` + slider de volume inline + `Copiar`/`Letra` compactos.
- **P1 — Craft Editorial de Overlays Diários (Wave 3):**
  7. **Calendar (`Calendar.luau`):** hero compacto (hora/data + badges `Sem`/`Dia` + 4 chips clicáveis de contagem), células de meses adjacentes esmaecidas, dia atual circular, 5ª aba **`Notas`** (integrada ao armazenamento de `DesktopCanvas`).
  8. **Audio (`Audio.luau`):** corrigir ícone duplicado (`Tudo` vs `Mixer`), badge `Apps (N)`, steppers `-`/`+` finos e cards de saída mais calmos.
  9. **Clipboard (`Clipboard.luau`):** subtítulo com hint de teclado (`↑↓ navegar · ↵ colar`), micro-badge de categoria/domínio e swatch maior para cores.
  10. **SystemMonitor (`SystemMonitor.luau`):** substituir `sparkline_bars` por `Charts.sparkline` suave com gradiente, largura `420px`, expandir para até 4 tiles (`CPU`, `RAM`, `GPU`, `TEMP`) quando houver dados.
  11. **DesktopCanvas (`DesktopCanvas.luau`):** fileira de 4 anéis `Charts.ring_gauge(48, ...)` no lugar das métricas planas + cartão de notas com ponto indicador e contraste garantido.
  12. **DynamicIsland (`DynamicIsland.luau`) & ControlCenter (`ControlCenter.luau`):** largura adaptativa por estado na ilha (sem nunca sobrepor a barra); uptime/host opcional e chevron `>` de navegação rápida em Wi-Fi/BT no ControlCenter.
- **P2 — Refinamentos Estruturais / Futuros (fora do bloco imediato P0+P1):**
  - Aba `EQ` 10 bandas + toggle `RNNoise` em `Audio.luau` (via serviço nativo sem subprocessos `python3`/`bash`).
  - Visão Semanal (`M | W`) em `Calendar.luau` (`520px`).
  - Desacoplar `DesktopCanvas.luau` em 3 janelas layer-shell independentes (top-left, top-right, bottom-right).
  - Mini-ícones XDG de apps nos workspaces (`bar/workspaces.luau`) e métricas RX/TX + ping no `Network.luau` (requer campos extras nos sinais Rust).
  - Espectro permanente discreto acima do `Dock.luau` (avaliar custo em `1366×768`).
  - `Charts.keycap` no `Launcher.luau` e `CheatSheet.luau`; ajustar descrições truncadas em `settings/pages/bar.luau`.
  - Subtítulo do sink ativo no `OSD.luau` e botão `Dispensar grupo` em `Notifications.luau`.
  - Reconciliar drift documental: `config/zenith/config.json` (`compact`) vs `AGENTS.md` §4.1 (`quickshell`).

---

### Plano de Execução em 3 Waves Disjuntas por Arquivo (Compatível com 2 Workers Paralelos `agy-delegate`)

> **Garantia de isolamento:** dentro de cada wave, os escopos **A** e **B** não compartilham nenhum arquivo. Waves sequenciais apenas onde há dependência (Wave 1 cria `core/charts.luau` antes de Waves 2 e 3 consumirem).

#### Wave 1 — Fundação SVG + Barra Assinatura (P0)
- **Worker 1A — Primitivas SVG & Testes (`core/charts.luau`)**
  - **Arquivos:** *criar* `config/zenith/core/charts.luau`, *criar* `tests/test_charts_svg.py`
  - **Mudanças concretas:** implementar `ring_gauge`, `sparkline`, `range_bar`, `waveform` e `keycap` seguindo §4 (quantização para LRU, `Icons.svg_paint`, zero `#rrggbbaa`, `object_fit = "fill"` implícito em SVGs retangulares, cache com limite `512`). Cobrir em `tests/test_charts_svg.py`: ausência de hex 8 dígitos, presença de `viewBox` casando `width/height`, clamping em `0..100` e `low == high`, determinismo do `waveform`.
  - **Contratos a preservar:** `tests/test_icons_v1_coverage.py` (não alterar `GLYPHS`/`GLYPH_BRIDGE`), `tests/test_visual_beauty_contracts.py` (zero hex hardcoded em `core/charts.luau`).
- **Worker 1B — Barra Preset `quickshell` & Fix LockScreen/Power (sem depender ainda de `core/charts.luau` para paralelizar!)**
  - **Nota de paralelismo:** para manter 1A e 1B 100% paralelos, 1B usa `Icons.node`, `Theme.*` e `Zenith.Box` agora; `ring_gauge` em `bar/telemetry.luau` e anéis SVG do `Power.luau` entram na Wave 2 assim que `core/charts.luau` estiver pronto!
  - **Arquivos:** `config/zenith/bar/formats.luau`, `config/zenith/bar/common.luau`, `config/zenith/bar/media.luau`, `config/zenith/overlays/LockScreen.luau`
  - **Mudanças concretas:**
    - `bar/formats.luau`: no preset `quickshell`, `height = 36`, `widget_background = false` (eliminar dupla moldura ociosa em `bar_01_quickshell.png`), `auto_compact_width = 1366`.
    - `bar/common.luau`: adicionar fundo tonal suave apenas no `hover` / estado ativo (`active` opcional em `FrameOpts`), preservando `inner_highlight = if widget_bg then Theme.specular else nil` (`test_visual_beauty_contracts.py:101`).
    - `bar/media.luau`: trocar `"󰝛"`, `"󰏤"`, `"󰐊"` por `Icons.node("music"|"media_pause"|"media_play", ...)`, adicionar `object_fit = "cover"` na miniatura `16×16` e barra de progresso `2px` na base quando `length > 0`.
    - `overlays/LockScreen.luau`: diagnosticar e corrigir `lock_clock` invisível (`font_size = 76–88`, `font_weight = "light"` / fallback seguro se `"extralight"` não existir no sistema, `letter_spacing = -0.03` mantido), pílulas de topo (`Sessão bloqueada` esq. / clima dir. `h=36, r=18`), card de mídia `320×68` com capa `44×44` (`object_fit = "cover"`) + Play circular sólido, botão `→` inline no campo de senha e `Caps Lock`.
  - **Contratos a preservar:** `test_visual_beauty_contracts.py` (LockScreen `letter_spacing = -0.03`, `bar/common` `inner_highlight`, zero hex), `test_bar_widgets.py`, `test_click_defaults.py`, `test_icons_v1_coverage.py`.

#### Wave 2 — Overlays de Assinatura P0 (consumindo `core/charts.luau`)
- **Worker 2A — Weather + Media**
  - **Arquivos:** `config/zenith/overlays/Weather.luau`, `config/zenith/overlays/Media.luau`
  - **Mudanças concretas:**
    - `Weather.luau`: `WIN_WIDTH = 620`, `WIN_HEIGHT = 395`; `Charts.sparkline(292, 42, temps, { fill_alpha = 0.28, dots = true })` no `hourly_card` (exibindo até 7 horas); `Charts.range_bar(72, 6, d_low, d_high, w_min, w_max, { low_color = Theme.secondary, high_color = Theme.warning })` no `daily_card` (popular 7 dias em `SAMPLE_DAILY` para eliminar vazio em `overlay_Weather.png`); faixa inferior **1×6** (`METRICS_ROW_H = 44`, `gap = 6`). Preservar `letter_spacing = -0.02` e `0.06`.
    - `Media.luau`: `width = 380–400`; substituir `bar_boxes` por `Charts.waveform(340, 22, seed, progress)` (fallback discreto se `length == 0`); transporte com **Play/Pause circular sólido `40×40`** (`Theme.primary`/`Theme.on_primary`) e controles secundários `ghost` (`border_width = 0` ocioso); rodapé `[volume inline | Copiar | Letra]` compacto sem `grow = true` excessivo em `Copiar`. Preservar `object_fit = "cover"`, `Theme.radial_gradient`, `local PAD_Y` e zero hex.
  - **Contratos a preservar:** `test_visual_beauty_contracts.py` (`Weather`, `Media`), `test_ux2_overlay_heights.py` (`Media`), `test_zero_subprocess_overlays.py` (parser LRC/copy nativo).
- **Worker 2B — Power Menu + Telemetria em Anéis na Barra**
  - **Arquivos:** `config/zenith/overlays/Power.luau`, `config/zenith/bar/telemetry.luau`
  - **Mudanças concretas:**
    - `Power.luau`: layout modal central (`side = "center"`, `width = 620–680`, `bg` opaco `0.95` Matte Velvet) com relógio `56–64px`, linha `uptime / perfil`, grade horizontal de **6 anéis semânticos `76×76`** (usando `Charts.ring_gauge` com `pct = 100` e cores semânticas `Theme.error`, `Theme.secondary`, `Theme.primary`, etc.) + badge `Charts.keycap` de hotkey (`L/U/H/E/R/S`) + faixa de **3 perfis de energia** abaixo + legenda de teclado no rodapé. **Atenção:** se alterar `width`/fórmula, manter `local PAD_Y` e atualizar/validar `test_ux2_overlay_heights.py` (`Power` está na lista `OVERLAYS`).
    - `bar/telemetry.luau`: adicionar suporte a `style = "gauges"` (padrão ou ativado no preset `quickshell`) com `Charts.ring_gauge(18..20, cpu_pct, ...)` e `mem_pct` (+ `gpu`/`temp` quando disponíveis), mantendo `text` mode como opção em `bar.telemetry.*` e preservando `click_action = "popup:toggle:SystemMonitor"`.
  - **Contratos a preservar:** `test_bar_widgets.py`, `test_click_defaults.py`, `test_ux2_overlay_heights.py` (`Power`).

#### Wave 3 — Craft Editorial P1 (Overlays Diários & Ambiente)
- **Worker 3A — Calendar + Audio + Clipboard**
  - **Arquivos:** `config/zenith/overlays/Calendar.luau`, `config/zenith/overlays/Audio.luau`, `config/zenith/overlays/Clipboard.luau`
  - **Mudanças concretas:**
    - `Calendar.luau`: `width = 380`; **Hero compacto** (`HERO_H = 62`) com hora/data + badges `Sem`/`Dia` + 4 chips clicáveis de contagem (`tarefas`, `eventos`, `pomos`, `notas`); dias adjacentes esmaecidos (`0.35`); "hoje" circular (`Theme.radius.full`); 5ª aba **`Notas`** lendo/gravando no mesmo prefixo de `Store` usado por `DesktopCanvas.luau`. **Revisão consciente de teste:** `test_ux2_overlay_heights.py:57` exige regex exata `win_height = PAD_Y + TABS_H + GAP + NAV_H + grid_h` — se `HERO_H + GAP` entrar na soma, atualizar essa asserção na mesma mudança documentando o novo termo!
    - `Audio.luau`: ícone `"grid"` na aba `Tudo` (eliminando duplicação com `"sliders"` em `Mixer`), badge de contagem em `Apps (N)`, steppers `-`/`+` (`24×24`, `r=full`) ao lado dos sliders, e itens de sink mais calmos (bolinha ativa em vez de barra vermelha larga).
    - `Clipboard.luau`: subtítulo com hint de teclado (`↑↓ navegar · ↵ colar`), micro-badge de categoria/domínio (`TEXT`/`CODE`/`URL`/cor), swatch maior (`22×22`) em itens de cor. Preservar `object_fit = "cover"` e zero hex (`test_visual_beauty_contracts.py`).
  - **Contratos a preservar:** `test_ux2_overlay_heights.py` (`Calendar`, `Audio`, `Clipboard`), `test_visual_beauty_contracts.py` (`Clipboard`), `test_zero_subprocess_overlays.py` (`Calendar` sem `bash`).
- **Worker 3B — SystemMonitor + DesktopCanvas + DynamicIsland + ControlCenter**
  - **Arquivos:** `config/zenith/overlays/SystemMonitor.luau`, `config/zenith/overlays/DesktopCanvas.luau`, `config/zenith/overlays/DynamicIsland.luau`, `config/zenith/overlays/ControlCenter.luau`
  - **Mudanças concretas:**
    - `SystemMonitor.luau`: `width = 420`; trocar `sparkline_bars` por `Charts.sparkline` suave com gradiente em até **4 tiles** (`CPU`, `RAM`, `GPU`, `TEMP`, `h=50`) + tira compacta de métricas GPU (`CLK / VRAM / TEMP`) quando presentes no sinal.
    - `DesktopCanvas.luau`: substituir bloco plano de métricas por **4 anéis `Charts.ring_gauge(48, ...)`** + legenda mono; cartão de notas com ponto indicador `8px` e leitura/gravação alinhada à aba `Notas` do `Calendar`.
    - `DynamicIsland.luau`: largura adaptativa por estado (`privacy: 200`, `pomodoro: 236`, `recording: 252`, `battery/kde: 300`, `media: 360–390`), mantendo âncora abaixo da barra, `Theme.radial_gradient` e `object_fit = "cover"`.
    - `ControlCenter.luau`: subtítulo opcional com `Uptime`, chevron discreto em Wi-Fi/BT abrindo `Network`/`Bluetooth` sem bloquear o toggle principal; preservar `Theme.radial_gradient` e `ephemeral:media.dynamic_accent`.
  - **Contratos a preservar:** `test_visual_beauty_contracts.py` (`ControlCenter`, `DynamicIsland`), `test_icons_v1_coverage.py`, `test_zero_subprocess_overlays.py`.

### Checklist de verificação pós-wave (antes de fechar cada PR)
1. `python3 -m unittest tests/test_visual_beauty_contracts.py tests/test_icons_v1_coverage.py tests/test_zero_subprocess_overlays.py tests/test_ux2_overlay_heights.py tests/test_bar_widgets.py tests/test_click_defaults.py` (+ `tests/test_charts_svg.py` a partir da Wave 1).
2. `just luau-check` (tipagem `--!strict` com `config/zenith/zenith.d.luau`).
3. Regenerar snapshots (`just snapshots`) e inspecionar visualmente em `1366×768` dark **e** light: `bar_01_quickshell`, `overlay_LockScreen`, `overlay_Power`, `overlay_Weather`, `overlay_Media`, `overlay_Calendar`, `overlay_Audio`, `overlay_Clipboard`, `overlay_SystemMonitor`, `overlay_ControlCenter`, `overlay_DynamicIsland`.
