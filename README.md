<div align="center">

# ⚡ ZENITH-SHELL
### Next-Generation Linux Desktop Shell & Standalone Wayland Engine
*Powered by **Hyprland**, **Rust (Engine v3)** & **Luau Scripting***

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Hyprland](https://img.shields.io/badge/Hyprland-Wayland-00c8ff.svg)](https://hyprland.org)
[![Rust Engine](https://img.shields.io/badge/Engine-Rust_v3-red.svg)](crates/)
[![Luau](https://img.shields.io/badge/Scripting-Luau-blue.svg)](config/zenith/)
[![Memory](https://img.shields.io/badge/Memory-12.9_MB_VmRSS-brightgreen.svg)](#)
[![Reload](https://img.shields.io/badge/Reload-6.8_ms-brightgreen.svg)](#)

**Zenith-Shell** é uma interface e engine de desktop de altíssima performance para Wayland. Construída em Rust com estilização e lógica declarativa em Luau, consome menos de 15 MB de RAM, suporta recarga sub-10ms e oferece paridade total e independente: launcher inteligente, docking interativa com magnificação e auto-hide, painel dinâmico (dynamic island), lock screen de alta segurança, aceleração gráfica GLES 3.0 com blur Kawase, roteamento PipeWire e telemetria de hardware em tempo real sem qualquer dependência de runtimes pesados (zero Qt/Electron).

</div>

---

## 🌟 Principais Recursos

- ⚡ **Standalone Rust Engine (v3) & Luau Reativo:** Sub-10ms hot-reload (`6.8ms`), consumo ínfimo de memória (`~12.9 MB VmRSS`), sistema de sinais reativos (`Zenith.signal`, `Zenith.computed`, `Zenith.effect`) e persistência atômica chave-valor (`Zenith.Storage`).
- 📐 **Catálogo de 10 Formatos Normativos & Geometrias Côncavas:** Presets estéticos prontos (`continuous`, `floating`, `island`, `compact`, `split_islands`, `segmented`, `corner_hud`, `notch_hugger`, `asymmetric`, `autohide_dock`), orelhas tangenciais orgânicas e moldura perimetral contínua de cockpit (`ScreenFrame.luau`, `CONCAVE_BEZEL_SPEC.md`).
- 🧩 **Arquitetura Luau Clean Slate (Settings-First):** Barra modular e minimalista com alocação estruturada de 3 seções × 3 vagas (1 a 3), desacoplada de sub-opções internas, com páginas dedicadas para Relógio & Data (`pages/clock.luau`) e Telemetria de Hardware (`pages/telemetry.luau`).
- 🚀 **Pipeline Gráfico Dual Standalone (`zenith-render`):** Renderizador acelerado por hardware via Wayland EGL + OpenGL ES 3.0 com shader Dual-Pass Kawase Blur, Texture Atlas para `cosmic-text` e partial damage tracking por monitor (`eglSwapBuffersWithDamageEXT/KHR`), com fallback eficiente em memória compartilhada via `tiny-skia`.
- 🎨 **Sincronização Dinâmica de Cores (Material You):** Integração com **Matugen** e Stylix gerando paletas tonais em tempo real com recarga automática via `theme_watcher`.
- 🔍 **Launcher Inteligente & Editor Interativo:** Busca rápida de aplicativos XDG com fuzzy search, navegação por teclado e editor de texto multilinhas integrado em `zenith-layout` com cursor, seleção e histórico undo/redo.
- 🖥️ **Multi-Monitor Cloning & Foreign Toplevel:** Renderização independente por monitor filtrando workspaces via `Zenith.current_output()`, com tracking global de janelas via protocolo `zwlr_foreign_toplevel_manager_v1` e suporte DPMS com 0.00% de CPU/GPU em standby.
- 🔒 **Screen Locker & Segurança Nativa:** Overlay em tela cheia com proteção exclusiva de teclado (`Layer::Overlay`), buffer seguro de senha (`SecurePasswordBuffer`) e gerenciador de lockout (`LockoutManager`).
- 🎛️ **Audio Sink Switcher & Cliphist:** Seletor interativo de saída de áudio PipeWire via `wpctl status` e histórico de clipboard integrado.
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
│   │   ├── bar/                # Orquestrador reativo da barra, catálogo de 10 presets e widgets modulares
│   │   │   ├── init.luau       # Montagem dinâmica dos clusters e alocação de 3 vagas
│   │   │   ├── formats.luau    # Especificações geométricas dos 10 presets normativos
│   │   │   ├── clock.luau      # Widget modular de data e hora (24h/12h, segundos, date styles)
│   │   │   └── telemetry.luau  # Widget modular de telemetria reativa (CPU & RAM) com alertas
│   │   ├── overlays/           # Overlays de tela cheia e menus contextuais
│   │   │   ├── Launcher.luau   # Launcher de aplicativos XDG com busca fuzzy
│   │   │   ├── ScreenFrame.luau# Moldura perimetral contínua de cockpit (bezel_rails)
│   │   │   └── Settings.luau   # Painel unificado de configurações com sidebar e reatividade ao vivo
│   │   ├── settings/           # Módulos do menu de configurações
│   │   │   ├── init.luau       # Hub de navegação primária (Barra, Hora e Data, Telemetria, Launcher)
│   │   │   └── pages/          # Páginas dedicadas de configuração
│   │   │       ├── bar.luau    # Geometria da barra, seleção de presets e alocação de vagas
│   │   │       ├── clock.luau  # Configurações avançadas de data, hora e calendário
│   │   │       ├── telemetry.luau # Configurações de CPU, RAM e limiares de alerta
│   │   │       └── launcher.luau  # Ajustes de busca, colunas e atalhos do launcher
│   │   ├── core/               # Store reativo, temas e primitivas UI do Design System
│   │   ├── config.json         # Estado persistente da configuração da shell
│   │   ├── zenith.d.luau       # Definições formais de tipos para Luau LSP
│   │   └── README.md           # Guia completo da arquitetura limpa da shell
│   └── hypr/                   # Configurações do compositor Hyprland e scripts de integração
├── docs/                       # Especificações técnicas, guias de migração e matrizes de paridade
├── tests/                      # Suites automatizadas de testes (Fast-path Python + Rust Headless)
├── flake.nix                   # Flake NixOS com pacotes e devShell reproduzível
└── nix/home-manager.nix        # Módulo declarativo para Home Manager
```

> **Snapshot de Segurança:** O código legado com os 140+ arquivos e widgets anteriores está 100% preservado no branch histórico [`backup/zenith-luau-v1`](file:///home/lucas/Documents/03_Desenvolvimento/code/projects/personal/portfolio/desktop/Zenith-Shell).

---

## 💻 CLI & Controle IPC (`zenith`)

```bash
zenith daemon [path] [--inspect]  # Inicia o daemon do shell (default: config/zenith/bar.luau)
zenith reload                     # Recarrega a configuração Luau em sub-10ms
zenith toggle <popup_id>          # Alterna overlay (ex: Launcher, AudioPopup, CalendarPopup)
zenith open <popup_id>            # Abre overlay especificado
zenith close                      # Fecha o overlay ativo
zenith lock                       # Bloqueia a sessão com o Lock Screen nativo
zenith inspect                    # Exibe telemetria em tempo real (VmRSS, heap, popups)
zenith inspect:toggle             # Alterna bounding boxes visuais na tela para debug
zenith settings get <key>         # Obtém valor de configuração via IPC
zenith settings set <key> <val>   # Altera configuração e persiste atomicamente em disco
zenith settings list              # Lista todas as configurações como JSON
zenith settings sync              # Força flush e persistência de configurações no config.json
zenith settings reload            # Recarrega configurações do config.json no estado em tempo real
zenith eval <code>                # Avalia expressão Luau arbitrária no daemon
zenith repl                       # Inicia sessão interativa Luau REPL conectada ao daemon
```

---

## 🚀 Instalação

### Opção 1: Instalador Universal (Arch, Fedora, Ubuntu, Debian)

```bash
git clone https://github.com/Lucas-Damasceno-dev/Zenith-Shell.git
cd Zenith-Shell
./install.sh
```
*O instalador detectará seu gerenciador de pacotes (`pacman`, `dnf`, `apt`), instalará as dependências e configurará os arquivos em `~/.config/hypr` e `~/.config/zenith`.*

---

### Opção 2: Arch Linux (AUR / PKGBUILD)

```bash
cd Zenith-Shell
makepkg -si
zenith-shell-installer
```

Ou com `paru` / `yay`:
```bash
paru -S zenith-shell-git
```

---

### Opção 3: NixOS / Home Manager (Flake)

No seu `flake.nix`:
```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    zenith-shell.url = "github:Lucas-Damasceno-dev/Zenith-Shell";
  };

  outputs = { self, nixpkgs, zenith-shell, ... }: {
    # No seu Home Manager:
    homeConfigurations."usuario" = home-manager.lib.homeManagerConfiguration {
      modules = [
        zenith-shell.homeManagerModules.default
        {
          programs.zenith-shell = {
            enable = true;
            terminal = "kitty";
            browser = "brave";
          };
        }
      ];
    };
  };
}
```

---

## ⌨️ Atalhos Principais (Cheatsheet)

| Atalho | Ação |
| :--- | :--- |
| `SUPER` | Abre o Lançador Rápido (Launcher) |
| `SUPER + Space` | Alterna a Visão Geral de Janelas (Overview) |
| `SUPER + Q` | Abre o Terminal (`kitty`) |
| `SUPER + W` | Abre o Navegador Web (`brave`) |
| `SUPER + E` | Gerenciador de Arquivos (`thunar`) |
| `SUPER + C` | Fecha a Janela Ativa |
| `SUPER + V` | Alterna modo Flutuante (Floating) |
| `SUPER + F` | Alterna Modo Tela Cheia (Fullscreen) |
| `SUPER + Tab` | Seletor de Workspaces |
| `SUPER + M` | Menu de Mídia / Playerctl |
| `SUPER + S` | Hub de Utilitários |
| `SUPER + /` | Cheat Sheet de Teclas e Comandos |
| `SUPER + Return` | Scratchpad Terminal do Sistema |
| `SUPER + N` | Bloco de Notas Rápidas (Quick Note) |
| `SUPER + T` | OCR na Tela (Extrair texto selecionado) |
| `SUPER + SHIFT + W` | Próximo Wallpaper & Atualização de Tema Dinâmico |
| `SUPER + CTRL + W` | Wallpaper Anterior |
| `SUPER + ALT + W` | Salvar Wallpaper atual como Favorito |
| `Print` | Screenshot de Tela Cheia |
| `SUPER + ALT + Print` | Screenshot de Região Selecionada |
| `SUPER + R` | Alternar Gravação de Tela (Região) |
| `SUPER + L` | Bloquear Tela (`hyprlock`) |

---

## 🛠️ Personalização

- **Monitores:** Crie o arquivo `~/.config/hypr/monitors.conf` para sobrescrever as taxas de atualização e resoluções dos seus monitores.
- **Wallpapers:** Coloque suas imagens em `~/.local/share/wallpapers/`. O script `random-wallpaper.sh` selecionará automaticamente e extrairá a paleta de cores.
- **Terminais & Apps padrão:** Edite o topo de `~/.config/hypr/hyprland.conf`:
  ```ini
  $terminal = kitty
  $browser = brave
  $fileManager = thunar
  ```

---

## 🧪 Testes & Verificação Contínua

O projeto possui validação determinística em múltiplos níveis (Fast-Path estático em Python e suites unitárias e de integração no workspace Rust via Nix Flake):

```bash
# 1. Fast-Path UI & Luau (instantâneo, sem compilação do Rust):
python3 tests/test_clean_shell.py        # Valida contratos da arquitetura limpa e balanceamento
python3 tests/test_clock_widget.py       # Valida widget de relógio, página dedicada e alocação 3x3
python3 tests/test_telemetry_widget.py   # Valida widget de telemetria (CPU/RAM) e alertas
python3 tests/test_luau_syntax.py        # Valida sintaxe e balanceamento de todos os arquivos Luau

# Ou através do Justfile:
just test-fast

# 2. Workspace Rust & Testes Headless (via Nix Flake devShell):
nix develop --command cargo test --workspace
just gate-test                           # Executa testes com trava contra concorrência
just gate-headless                       # Executa suites headless off-screen
```

---

## 📄 Licença

Este projeto é distribuído sob a licença [MIT](LICENSE). Desenvolvido com carinho por **Lucas Damasceno**.
