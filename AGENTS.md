# AGENTS.md — Protocolos, Arquitetura & Diretrizes para Agentes Autônomos

> **Documento Normativo do Repositório Zenith-Shell**  
> **Público:** Agentes de IA (Antigravity CLI, Hermes, Claude, Copilot, Subagentes Especialistas) e Desenvolvedores Core.  
> **Status:** Ativo / Vigente

---

## 1. Visão Geral & Identidade do Projeto

O **Zenith-Shell** é uma engine e interface desktop autônoma de altíssima performance para Wayland (otimizada para Hyprland), desenvolvida em **Rust (Engine Base v3)** com camada declarativa e lógica de usuário em **Luau** (VM sandboxed via `mlua`).

- **Consumo de Memória:** `< 15.0 MB VmRSS` (medido em `~12.9 MB`, vs `180-260 MB` do Quickshell/Qt6).
- **Latência de Hot-Reload:** `< 10.0 ms` (medido em `~6.8 ms` via inotify e socket UNIX).
- **Cold Startup:** `< 50.0 ms` (medido em `~24 ms`).
- **Pipeline Gráfico:** Dual-pipeline acelerado por hardware via EGL + OpenGL ES 3.0 (Dual-Pass Kawase Blur, Texture Atlas para `cosmic-text`, partial damage tracking via `eglSwapBuffersWithDamageEXT/KHR`) com fallback SHM via `tiny-skia`.
- **Zero Segfaults & Sandboxing:** Runtime Luau isolado da engine Rust, sem dependências de frameworks pesados (zero Qt, zero Electron, zero QML).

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
├── config.json             # Estado persistente da configuração (bar, appearance, etc.)
├── zenith.d.luau           # Definições formais de tipos Luau para LSP e checagem estática
├── init.luau               # Bootstrapper padrão da shell (retorna a barra)
├── bar.luau                # Entrypoint direto da barra de status
├── settings.luau           # Entrypoint direto para o menu de configurações
├── ui_kit.luau             # Primitivas visuais do Design System (Card, Button, etc.)
│
├── bar/
│   ├── init.luau           # Orquestrador reativo da barra com slots de clusters (esquerda, centro, direita)
│   ├── formats.luau        # Catálogo com especificações geométricas dos 10 presets normativos
│   ├── clock.luau          # Widget modular de data e hora com reatividade e formatação
│   └── telemetry.luau      # Widget modular reativo de telemetria (CPU & RAM) com alertas visuais
│
├── core/
│   ├── store.luau          # Store reativo conectado ao Zenith.Storage com invalidação de cache
│   ├── theme.luau          # Resolutor de design tokens e paleta de cores (Material You / Matugen)
│   ├── strings.luau        # Utilitários de truncamento e tratamento seguro de UTF-8
│   └── ui/                 # Primitivas atômicas do design system (button, card, icons, slider, switch, virtual_list)
│
├── overlays/
│   ├── Launcher.luau       # Launcher inteligente de aplicativos XDG com busca fuzzy e navegação
│   ├── ScreenFrame.luau    # Moldura perimetral contínua estilo cockpit para preset bezel_rails
│   └── Settings.luau       # Wrapper de layer-shell para o overlay de configurações
│
└── settings/
    ├── init.luau           # Janela de configurações (sidebar com navegação primária)
    └── pages/
        ├── bar.luau        # Painel de customização estrutural da barra e alocação de vagas (1 a 3)
        ├── clock.luau      # Página dedicada de configuração de data, hora e calendário
        ├── telemetry.luau  # Página dedicada de monitoramento de CPU e RAM
        └── launcher.luau   # Painel de configuração do launcher de aplicativos
```

### 4.1. Catálogo dos 10 Presets da Barra (`bar/formats.luau`)
1. `continuous`: Borda a borda, sem margens, sem raio.
2. `floating`: Cápsula flutuante afastada das bordas com cantos arredondados (`14px`).
3. `island`: Dynamic island centralizada com bordas em pílula completa (`999px`).
4. `compact`: Perfil reduzido (`24px`), ideal para telas compactas.
5. `split_islands`: 3 ilhas isoladas (Esquerda, Centro, Direita) suspensas sem barra conectora.
6. `segmented`: Fundo individual por card/módulo estilo bento box.
7. `corner_hud`: Blocos de ancoragem nos cantos e centro livre.
8. `notch_hugger`: Notchs independentes com orelhas orgânicas tangenciais (`split_notches`).
9. `asymmetric`: Bezel contínua com cantos côncavos fundidos à carcaça do monitor (`bezel_concave`).
10. `autohide_dock`: Bezel contínua integrada a moldura perimetral completa (`bezel_rails`).

### 4.2. Contrato de Alocação de Vagas (3 Seções × 3 Vagas)
- **Seções:** `left` (Esquerda), `center` (Centro), `right` (Direita).
- **Vagas:** `1`, `2`, `3` em cada seção.
- O painel [`settings/pages/bar.luau`](config/zenith/settings/pages/bar.luau) mantém escopo estrito de alocação de posições e geometria da barra. Sub-opções internas de cada widget residem estritamente em suas páginas dedicadas (`pages/clock.luau`, `pages/telemetry.luau`).

---

## 5. Diretrizes de Execução & Comandos de Teste

### 5.1. Fast-Path de Testes Luau / UI (Execução Instantânea)
Para validação rápida de integridade da shell sem acionar compilação pesada do workspace:
```bash
python3 tests/test_clean_shell.py
python3 tests/test_clock_widget.py
python3 tests/test_telemetry_widget.py
python3 tests/test_luau_syntax.py
```

### 5.2. Suite Completa do Workspace Rust (Via Nix Develop)
Como o ambiente utiliza NixOS / Nix Flakes, a compilação do Rust com dependências Wayland (`wayland-sys`, `smithay-client-toolkit`) deve ser executada dentro da shell do dev:
```bash
nix develop --command cargo test --workspace
```
Ou utilizando os atalhos declarados no [`justfile`](justfile):
```bash
just qa         # Executa toda a suite de testes no devShell Nix
just test-fast  # Roda os testes sintáticos e arquiteturais Luau
```

---

## 6. Protocolo de Anti-Regressão & Documentação Contínua (Regras 8 & 9)

1. **Obrigatoriedade de Testes Automatizados:** Nenhuma alteração de código ou funcionalidade é aceita sem teste automatizado associado executando e passando (exit code 0).
2. **Zero Drift de Documentação:** Toda mudança estrutural, novo widget, refatoração de crate ou convenção técnica deve ser imediatamente sincronizada nos arquivos de documentação (`README.md`, `docs/`, `AGENTS.md`) e no servidor MCP `ai-memory`.
3. **Modo Caveman Ativo:** Respostas aos usuários devem ser diretas, telegráficas, sem preâmbulos decorativos ou filler words.
4. **Surgical Patch:** Proibido reescrever arquivos inteiros para correções pontuais; use substituições cirúrgicas ou unified diffs.
