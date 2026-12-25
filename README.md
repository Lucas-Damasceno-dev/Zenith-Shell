<div align="center">

# ⚡ ZENITH-SHELL
### Next-Generation Linux Desktop Shell & Standalone Wayland Engine
*Powered by **Hyprland**, **Rust (Engine v3)** & **Luau Scripting***

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Hyprland](https://img.shields.io/badge/Hyprland-Wayland-00c8ff.svg)](https://hyprland.org)
[![Rust Engine](https://img.shields.io/badge/Engine-Rust_v3-red.svg)](crates/)
[![Luau](https://img.shields.io/badge/Scripting-Luau-blue.svg)](config/zenith/)
[![Memory](https://img.shields.io/badge/Memory-~31.5_MB_RSS_(SHM)-brightgreen.svg)](#-desempenho-medido)
[![Luau](https://img.shields.io/badge/Luau-strict_0_erros-blue.svg)](#-testes--verificação-contínua)

**Zenith-Shell** é uma engine e shell de desktop para Wayland (multi-compositor: Hyprland, Sway e Niri; otimizada para Hyprland), em Rust com UI declarativa em Luau. A release **v0.6.0** entrega o salto de craft visual inspirado na shell Quickshell/Caelestia + telemetria 100% real de hardware: primitivas SVG nativas (`core/charts.luau`: `ring_gauge`, `sparkline`, `range_bar`, `waveform` e `keycap`), 12+ superfícies editoriais redesenhadas (`SystemMonitor`, `Network`, `Audio` com EQ 10 bandas + RNNoise, `Calendar` M/W + Notas, `Weather` 7d, `Media`, `Notifications`, `OSD`, `DesktopCanvas` em 3 cantos, `LockScreen`, `Power`, `ControlCenter`), `ReloadCoalescer` anti-tempestade de inotify, **EGL 1.5 Wayland platform display** (`eglGetPlatformDisplay(EGL_PLATFORM_WAYLAND_KHR)` + RPATH `/run/opengl-driver/lib`), telemetria real de **CPU temp (sysfs)**, **GPU Linux DRM (AMD/Intel)**, **NetStats RX/TX**, **Open-Meteo 7d `precip_prob`** e **MPRIS `position` em cache**, além de **15 formatos** estáveis, **29 widgets**, Identidade Visual v1.0 (**Matte Velvet · Rounded 2.0px · Sextante**, **148 SVGs**, **306 entradas `GLYPH_BRIDGE`**) e zero Qt/Electron. Números de memória/latência: ver [Desempenho medido](#-desempenho-medido).

</div>

---

## 📸 Screenshots (Identidade Visual v1.0 — Matte Velvet)

**Barra (`quickshell` preset — Dark & Light Anti-VGA `L ≤ 0.862`)**

![Barra Dark](docs/screenshots/bar-dark.png)
![Barra Light Anti-VGA](docs/screenshots/bar-light.png)

| Central de Controle (Dark) | Central de Controle (Light Anti-VGA) |
| :---: | :---: |
| ![Control Center Dark](docs/screenshots/control-center-dark.png) | ![Control Center Light](docs/screenshots/control-center-light.png) |

| Configurações (6 Domínios) | Launcher |
| :---: | :---: |
| ![Settings Dark](docs/screenshots/settings-dark.png) | ![Launcher Dark](docs/screenshots/launcher-dark.png) |

---

## 🌟 Principais Recursos

- ⚡ **Engine Rust (v3) & Luau:** hot-reload por inotify/IPC, sinais reativos (`Zenith.signal`, `Zenith.effect`) e persistência em duas camadas (`config.json` declarativo + overrides de runtime em `storage.json`).
- 🛡️ **VM Luau com limites:** heap limitado (128 MB) e orçamento de execução por entrada (1 s): um loop infinito num widget é interrompido em vez de congelar a shell (`pcall` não suprime). A stdlib Luau não tem `io`/`os.execute`; `Zenith.exec` é a capacidade explícita de spawn.
- 📐 **15 Formatos da Barra (15 presets estáveis):** todos os 15 presets têm status estável (`status = "stable"`): os 11 normativos originais (`quickshell` como padrão, `continuous`, `floating`, `island`, `compact`, `split_islands`, `segmented`, `corner_hud`, `notch_hugger`, `asymmetric`, `autohide_dock`) + os 4 experimentais promovidos para `stable` (`caelestia`, `split_notches`, `bezel_concave`, `bezel_rails`), renderizados por `shape` ([`CONCAVE_BEZEL_SPEC.md`](docs/CONCAVE_BEZEL_SPEC.md)).
- 🧩 **Clean Slate Settings-First:** 3 seções × 3 vagas, **29 widgets** (28 widgets de status + `app_launcher`: workspaces, visão geral, janela, barra de tarefas, mídia, notificações, relógio, pomodoro, clima, utilidades, privacidade, kdeconnect, bandeja, usb, clipboard, telemetria, disco, rede, volume, bateria, brilho, bluetooth, teclado, estado do sistema, gravação, cafeína, central de controle, energia — além de suporte a N widgets personalizados `custom_<n>`) organizados em **6 domínios balanceados** (`Visual`, `Barra & Dock`, `Painéis & Tela`, `Widgets`, `Hyprland`, `Sistema`) com 45 páginas dedicadas em `settings/pages/` (incl. `Início`, `Superfícies & Vidro`, `Movimento`, `Área de Trabalho`, `Painéis Laterais`, `Bolhas & OSD`, `Ilha Dinâmica`, `Janelas & Ferramentas`, `Monitores` e `windowrulev2`) ou genérica (`C.auto_page`) e opções comuns (fundo, tooltip, ações de clique, ordem na vaga). Menu derivado de registros, com busca profunda, resumo de modificações, restauração por página, modo Baixo Consumo / Reduced Motion, perfis nomeados, desfazer/refazer e arrastar-e-soltar.
- 🪟 **Overlays declarativos & Slots Independentes (`OSD` + `DesktopCanvas`):** cada overlay declara sua `Zenith.Window` (âncora, tamanho, camada, teclado, foco, `auto_close_ms`), com aliases amigáveis (`AudioPopup` → `Audio`, `PowerMenu` → `Power`, etc.). `OSD` e `Toast` rodam no slot dedicado `zenith-osd` (`Layer::Overlay`, `KeyboardInteractivity::None`), e `DesktopCanvas` roda no slot persistente `self.desktop` (`Layer::Bottom`, `KeyboardInteractivity::None`), nunca fechando ao abrir `Launcher`, `Settings` ou outros popups.
- 🚀 **Pipeline Gráfico Dual Standalone (`zenith-render`):** Por padrão (`auto`) utiliza aceleração por hardware via **Wayland EGL 1.5** (`eglGetPlatformDisplay(EGL_PLATFORM_WAYLAND_KHR)` + RPATH `/run/opengl-driver/lib` em NixOS) + OpenGL ES 3.0 (`glow` + SDF shaders com gradiente linear/radial e micro-bevel especular + Texture Atlas + `ImageCache` com `object_fit` e recorte arredondado + `eglSwapBuffersWithDamageEXT/KHR`) em sessões com GPU real, com fallback automático para o rasterizador SHM em CPU (`tiny-skia` + `cosmic-text`, `31.5 MB VmRSS` / `24.3 MB PSS` com 148 SVGs `resvg`) em ambientes headless/pixman ou via `ZENITH_RENDERER=shm`. Inclui `ReloadCoalescer` anti-tempestade de inotify, caches SVG/SHM compactos com chave **FNV-1a**, cursor UTF-8 posicional de 2px, retângulo de seleção, passe flutuante de tooltips, `DamageRing` incremental por superfície e blur Dual-Kawase nativo do compositor via `layerrule`.
- 📈 **Visualizações SVG Puras & Craft Editorial (v0.6.0):** Biblioteca [`core/charts.luau`](config/zenith/core/charts.luau) (`ring_gauge`, `sparkline`, `range_bar`, `waveform` e `keycap` nativos via `resvg`) alimentando `SystemMonitor` (CPU/RAM/Swap/GPU DRM real + VRAM + temperatura), `Network` (RX/TX ao vivo via `Services.NetStats()`), `Weather` (previsão 7d com `precip_prob`), `Audio` (mixer PipeWire + aba **EQ** 10 bandas/7 presets + toggle **RNNoise** EasyEffects), `Calendar` (**M | W** Mês/Semana + Notas), `Notifications` (dispensar grupo por app), `OSD` (subtítulo do sink ativo), `DesktopCanvas` (anel de GPU + layout 3 cantos `corners`) e `bar/workspaces` (ícones opcionais de apps `show_app_icons`).
- 🔍 **Telemetria Honesta & Serviços Standalone:** Bandeja SNI completa (assume `org.kde.StatusNotifierWatcher` standalone na sessão D-Bus quando livre ou anexa-se como `StatusNotifierHost`, limpa clientes via `NameOwnerChanged`, converte `IconPixmap` ARGB32 em PNG RGBA8 `0700` e respeita `ItemIsMenu`), clima confiável via **Open-Meteo HTTPS** (geocoding + códigos WMO `0..99` + 7d `precip_prob`, fallback Feira de Santana), CPU + temperatura sysfs (`hwmon`/`thermal_zone`), **GPU Linux DRM** (`/sys/class/drm/card*/device`), **NetStats RX/TX** (`/proc/net/dev`), áudio (`AudioService`), MPRIS com `position` em cache, janelas (`HyprlandService`) e clipboard retornam estados reais — dados demonstrativos existem apenas em `Overlay.is_preview()` e fixtures de teste.
- 🎨 **Identidade Visual v1.0 & Cores Dinâmicas ([`docs/DESIGN.md`](docs/DESIGN.md)):** Superfície **Matte Velvet Orgânico** (`appearance.surface_style = "matte_velvet"`), biblioteca vetorial própria **Rounded 2.0px** (`core/icons.luau` via `resvg`: **148 SVGs**, **306 entradas** no `GLYPH_BRIDGE`, **100% dos 37 overlays migrados**, zero PUA em texto de UI), emblema **Zênite de Sextante Orgânico** (`S2`) e motor cromático dinâmico **`palette = "zenith"`** integrado ao **Matugen** (temperatura contínua pelo matiz + intensidade Sóbrio↔Vivo pela saturação do wallpaper + proteção **Anti-VGA** no modo claro `L ≤ 0.862`), com recarga automática via `theme_watcher`.
- 🧹 **Zero-Subprocess v2 em `config/zenith/` (v0.5.0):** catálogos e utilitários migrados para serviços nativos em Rust (`ScanWallpapers`, `RecentFiles`, `RecentProjects`, `TrashCount`, `EmptyTrash`, `CalendarEvents`, `DominantColor`, `HyprKeybinds`), operações de mídia removível via **UDisks2 D-Bus** (`org.freedesktop.UDisks2`), sem spawns de `python3`/`hyprctl`, letras em `overlays/Media.luau` via `curl` + parser JSON/LRC puro em Luau e ações seguras de dados via `copy:`/`open:` (argv, sem shell — incluindo `overlays/Translator.luau` migrado para `copy:`).
- 🌐 **Multi-Compositor (v0.5.0):** `CompositorService::dispatch` de ponta a ponta e `WindowAction` em [`crates/zenith-services/src/compositor.rs`](crates/zenith-services/src/compositor.rs) abstraem comandos e ações de janela (`CloseActive`, `ToggleFloating`, `ToggleFullscreen`, `MoveToWorkspace`) para **Hyprland**, **Sway** e **Niri**, com degradação graciosa nas Configurações quando `supports_hypr_config = false`.
- 🛡️ **Resiliência de Widgets (v0.5.0):** backoff exponencial anti crash-loop em `bar/kdeconnect.luau` (`tests/test_kdeconnect_no_crash_spam.py`) para evitar tempestades de spawn quando o daemon KDE Connect não está disponível.
- 🔍 **Launcher Inteligente & Editor Interativo:** Busca rápida de aplicativos XDG com fuzzy search, navegação por teclado e editor de texto multilinhas integrado em `zenith-layout` com cursor, seleção e histórico undo/redo.
- 🖥️ **Multi-Monitor:** uma barra por monitor ou só no primário (`bar.monitor_mode`), recriada em runtime ao mudar camada/modo; tracking de janelas via `zwlr_foreign_toplevel_manager_v1` e DPMS.
- 🔒 **Lock:** `ext-session-lock-v1` com `SecurePasswordBuffer` e `LockoutManager`; sem o protocolo, delega a `loginctl lock-session` (hypridle/hyprlock) em vez de falhar em silêncio.
- 🎛️ **Áudio & Clipboard:** volume/mudo/sink via WirePlumber (`wpctl`), mixer no overlay Audio e histórico do cliphist no overlay Clipboard.
- 📊 **Telemetria de Sistema & Alertas em Tempo Real:** Módulos reativos de CPU e RAM com binds diretos em Rust (zero overhead na VM Luau), formatação flexível (`%` ou `GB`) e alertas dinâmicos de sobrecarga com limiares configuráveis.

---

## 📦 Arquitetura do Projeto

```text
Zenith-Shell/
├── crates/                     # Rust Engine Base v3 (Standalone Shell Framework)
│   ├── zenith-core/            # Tipos compartilhados, física de molas (Springs), KineticScroll e logging
│   ├── zenith-services/        # Telemetria, Hyprland IPC, Audio PipeWire, Bluetooth, Weather, CAVA
│   ├── zenith-layout/          # Flexbox/Grid via Taffy 0.14, cosmic-text sizing, TextEditorEngine e bounded scrolling
│   ├── zenith-render/          # Pipeline gráfico standalone (GLES 3.0 hardware blur, tiny-skia SHM, texture atlas)
│   ├── zenith-runtime/         # VM Luau (mlua), parser, security/lockout, sinais reativos, Storage e async workers
│   ├── zenith-wayland/         # SCTK 0.19, wlr-layer-shell, pointer, keyboard, gestures, monitor DPMS e headless engine
│   └── zenith-cli/             # Daemon principal, watcher inotify, CLI avançada e controle IPC via socket UNIX
├── config/
│   ├── zenith/                 # Nova Arquitetura Limpa Luau (Clean Slate / Settings-First)
│   │   ├── bar.luau            # Entrypoint direto da barra de status
│   │   ├── settings.luau       # Entrypoint direto para a janela de configurações
│   │   ├── bar/                # Orquestrador (shape do preset), catálogo de 15 formatos e 29 widgets (28 de status + app_launcher; + custom_<n>)
│   │   │   ├── init.luau       # Montagem dos clusters (3 seções × 3 vagas)
│   │   │   ├── formats.luau    # 15 presets estáveis (padrão: quickshell); Formats.apply em lote
│   │   │   ├── widgets.luau    # Registro único de widgets (id, módulo, seção/vaga padrão)
│   │   │   └── <widget>.luau   # app_launcher, clock, telemetry, workspaces, overview, window, taskbar, volume,
│   │   │                       # network, battery, media, notifications, pomodoro, weather, utility, privacy,
│   │   │                       # kdeconnect, tray, usb, clipboard, disk, brightness, bluetooth, keyboard,
│   │   │                       # degraded, recorder, caffeine, control_center, power, custom
│   │   ├── overlays/           # 35+ overlays (37 arquivos: Launcher, Settings, Calendar, Media, Audio, Power,
│   │   │                       # Notifications, OSD, Clipboard, ControlCenter, SystemMonitor, USB, Expose...)
│   │   ├── settings/           # registry (6 domínios, navegação única) + hub + components + 45 páginas em pages/
│   │   ├── core/               # Store, ícones Rounded 2.0px (148 SVGs, 306 GLYPH_BRIDGE) + Sextante (`icons.luau`), gráficos SVG (`charts.luau`), tema Matte Velvet (`theme.luau`), overlay e primitivas UI
│   │   ├── config.json         # Configuração declarativa (overrides de runtime ficam em storage.json)
│   │   ├── zenith.d.luau       # Arquivo de definições do global Zenith (`just luau-check`)
│   │   └── README.md           # Guia completo da arquitetura limpa da shell
│   └── hypr/                   # Configurações do compositor Hyprland e scripts de integração
├── docs/                       # Identidade Visual v1.0 (DESIGN.md), bordas côncavas (CONCAVE_BEZEL_SPEC.md) e Design Showcase (docs/design-showcase/)
├── tests/                      # Suites automatizadas de testes (Fast-path Python incl. test_settings_controls_exhaustive.py + Rust Headless)
├── flake.nix                   # Flake NixOS com pacotes e devShell reproduzível
└── nix/home-manager.nix        # Módulo declarativo para Home Manager
```

> **Snapshot de Segurança:** O código legado com os 140+ arquivos e widgets anteriores está 100% preservado no branch histórico `backup/zenith-luau-v1`.

---

## 💻 CLI & Controle IPC (`zenith`)

```bash
zenith daemon [path] [--inspect]  # Inicia o daemon (default: primeiro bar.luau em ZENITH_CONFIG_DIR, ~/.config/zenith, repo)
zenith reload                     # Recarrega a configuração Luau
zenith toggle <overlay>           # Launcher, Settings, Calendar, Media, Audio, Power, Notifications, OSD, Clipboard
zenith open <overlay>             # Abre (reabrir só atualiza e renova auto_close_ms — ex.: OSD)
zenith close                      # Fecha o overlay ativo
zenith action <ação>              # Action do engine: audio:volume_step:5, brightness:step:-5, screenshot:area, record:toggle
zenith lock                       # ext-session-lock; sem suporte → loginctl lock-session
zenith inspect                    # Telemetria do daemon (VmRSS, heap, socket)
zenith inspect:toggle             # Bounding boxes visuais para debug
zenith settings get <key>         # Lê configuração (aceita nomes legados: barHeight → bar.geometry.height)
zenith settings set <key> <val>   # Override de runtime (persistido em storage.json, não no config.json)
zenith settings list              # Configuração efetiva (config.json ⊕ overrides) como JSON
zenith settings sync              # Promove os overrides para o config.json
zenith settings reload            # Recarrega o config.json do disco (também automático ao salvar)
zenith settings reset-defaults    # Descarta os overrides: volta exatamente ao config.json
zenith eval <code>                # Avalia expressão Luau no daemon
zenith repl                       # REPL Luau conectado ao daemon
zenith doctor [--json]            # Diagnóstico de Wayland, compositor, config, fontes e ferramentas opcionais
zenith init [dir] [--force]       # Bootstrap seguro de templates config/zenith no diretório alvo
```

---

## 🚀 Instalação

### Opção 1: NixOS / Home Manager (Flake) — recomendado

Veja a seção abaixo. É o caminho mantido e testado (pacote + serviço systemd via módulo Home Manager).

---

### Opção 2: Arch Linux / AUR (`packaging/aur/PKGBUILD`)

Os manifests AUR estão versionados em [`packaging/aur/PKGBUILD`](packaging/aur/PKGBUILD) (release estável `0.6.0`) e [`packaging/aur/PKGBUILD-git`](packaging/aur/PKGBUILD-git) (branch principal):

```bash
# Release estável (ou copie packaging/aur/PKGBUILD-git para PKGBUILD)
cd packaging/aur
makepkg -si

# Bootstrap dos templates em ~/.config/zenith (de /usr/share/zenith-shell/config/zenith) e diagnóstico
zenith init
zenith doctor

# Habilitar serviços systemd do usuário
systemctl --user enable --now zenith-shell.service zenith-cliphist.service
```

---

### Opção 3: Build from source (qualquer distro)

Dependências de build: `rust`/`cargo`, `pkg-config`, `wayland`, `libxkbcommon`, `libGL`/EGL, `dbus`, `pipewire`, `fontconfig`, `freetype`.

```bash
git clone https://github.com/Lucas-Damasceno-dev/Zenith-Shell.git
cd Zenith-Shell
mkdir -p ~/.config/zenith && cp -r config/zenith/* ~/.config/zenith/
just install      # cargo install em ~/.local/bin + units zenith-shell/zenith-cliphist habilitadas
# just uninstall  # remove binário e units
```

---

### NixOS / Home Manager (Flake)

No seu `flake.nix`:
```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    zenith-shell = {
      url = "github:Lucas-Damasceno-dev/Zenith-Shell";
      # Mantém a mesma glibc do host (evita mismatch com /run/opengl-driver/lib no EGL/Mesa)
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, zenith-shell, ... }: {
    # No seu Home Manager:
    homeConfigurations."usuario" = home-manager.lib.homeManagerConfiguration {
      modules = [
        zenith-shell.homeManagerModules.default
        {
          programs.zenith-shell = {
            enable = true;
            # Config mutável direto do repositório (hot-reload sem rebuild):
            devPath = "/caminho/para/Zenith-Shell/config/zenith";
            enableClipboardHistory = true; # serviço zenith-cliphist
          };
        }
      ];
    };
  };
}
```

---

## ⌨️ Atalhos Principais (`config/hypr/hyprland.conf`)

| Atalho | Ação |
| :--- | :--- |
| `SUPER + Space` | Launcher |
| `SUPER + S` | Configurações |
| `SUPER + ,` | Calendário |
| `SUPER + .` | Central de notificações |
| `SUPER + M` / `SUPER + SHIFT + M` | Mídia / Menu de energia |
| `SUPER + F7` | Mixer de áudio |
| `Volume ±`, `Mudo`, `Brilho ±` | `zenith action ...` + OSD (atualização instantânea) |
| `Print` / `SUPER + Print` | Screenshot tela cheia / região |
| `SUPER + R` | Gravar tela (alternar) |
| `SUPER + L` | Bloquear (`hyprlock`) |
| `SUPER + Return` | Scratchpad terminal |
| `SUPER + N` / `SUPER + T` | Nota rápida / OCR |
| `SUPER + SHIFT/CTRL/ALT + W` | Próximo / anterior / favoritar wallpaper |

---

## 🛠️ Personalização

- **Monitores:** Crie o arquivo `~/.config/hypr/monitors.conf` para sobrescrever as taxas de atualização e resoluções dos seus monitores.
- **Wallpapers:** Coloque suas imagens em `~/.local/share/wallpapers/`. O script `random-wallpaper.sh` selecionará automaticamente e extrairá a paleta de cores.
- **Terminais & Apps padrão (Stack TUI `foot`/`yazi`):** Edite o topo de `~/.config/hypr/hyprland.conf`:
  ```ini
  $terminal = foot
  $browser = brave
  $fileManager = foot --app-id floating-yazi -e yazi
  ```

---

## 🧪 Testes & Verificação Contínua

```bash
just ci            # = lint (clippy -D warnings) + cargo test --workspace + luau-check + test-fast
just luau-check    # luau-lsp analyze (strict) de toda a shell contra zenith.d.luau
just test-fast     # asserts estáticos Python (incl. test_settings_controls_exhaustive.py e test_design_showcase.py)
just gate          # fast-path de worker: luau-check + test-fast em segundos
just measure-rss   # memória real do daemon release num sway headless isolado
nix flake check    # pacote + Luau strict + asserts estáticos (o mesmo roda no GitHub Actions)
```

O comportamento da shell é coberto no engine (`crates/zenith-runtime/src/tests.rs`): cada widget com
serviços mockados, cada overlay com sua `Zenith.Window`, forma de cada preset, storage em duas camadas,
limites da VM Luau. Layout real em `tests/tests/headless_suites.rs`, contratos visuais Anti-VGA em
`tests/tests/visual_snapshots.rs` (`test_visual_antivga_and_render_contracts`) e estabilidade de memória
na troca de tema + ícones SVG em `tests/tests/memory_vmrss.rs` (`test_theme_switch_and_svg_icons_memory_stability`).

---

## 📊 Desempenho Medido

Medições reprodutíveis (`just measure-rss`, `cargo test -p zenith-tests --test bench_hot_reload -- --nocapture`):

| Métrica | Valor | Como |
|---|---|---|
| Memória do daemon (pipeline SHM) | VmRSS = 31.5 MB, PSS = 24.3 MB | `meu-nixos`, release, sway headless, 148 SVGs `resvg` |
| CPU ociosa do daemon (SHM) | 0.6% | `meu-nixos`, release, sway headless |
| Memória com GPU (EGL/Mesa) | ≈ 88 MB VmRSS (v0.2.0 em Hyprland) | drivers Mesa dominam; medir com `inspect` |
| Re-render da barra real (sem limpar cache) | média 4,5 ms • p95 6,0 ms (release) | bench `bench_real_shell_bar_hot_reload` |
| Hot-reload da barra real (cache limpo) | média 6,1 ms • p95 7,5 ms (release) | idem, módulos recarregados do disco |

---

## 📄 Licença

Este projeto é distribuído sob a licença [MIT](LICENSE). Desenvolvido com carinho por **Lucas Damasceno**.
