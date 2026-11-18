# Quickshell vs Zenith-Shell Parity Matrix

This document maps all features from the existing Quickshell configuration (`/etc/nixos/home/lucas/modules/desktop/quickshell`) to Zenith-Shell components, tracking porting progress and implementation plans.

> 📖 **Guia Operacional para IA:** Para instruções passo a passo de desenvolvimento e SOP de migração entre sessões, consulte o [QUICKSHELL_MIGRATION_PLAYBOOK.md](QUICKSHELL_MIGRATION_PLAYBOOK.md).

---

## 📊 Overview Matrix

> **Clean slate (Engine v3):** a shell foi reiniciada; componentes marcados 🗄️ existem apenas no branch
> `backup/zenith-luau-v1`. ✅ Clean slate = implementado na arquitetura atual; 🟡 = parcial.

| Component Area | Quickshell (Qt6/QML) Path | Zenith-Shell (Rust/Luau) Status | Target Milestone |
| :--- | :--- | :--- | :--- |
| **Top Bar** | `modules/bar/Bar.qml` | ✅ **Clean slate** (`config/zenith/bar.luau` → `bar/init.luau`, 14 formatos) | Milestone 1-4 |
| **Material You Theme** | `core/ColorScheme.qml` | ✅ **Implemented** (`Zenith.Theme()`, Matugen JSON) | Milestone 3 |
| **Hardware Telemetry** | `services/SystemMetricsService.qml` | ✅ **Implemented** (CPU, RAM, Battery, Clock) | Milestone 3 |
| **Audio Service** | `services/AudioService.qml` | ✅ **Implemented** (Native `wpctl` polling) | Milestone 3 |
| **Network Service** | `services/NetworkService.qml` | ✅ **Implemented** (NetworkManager via D-Bus + sinais; intensidade de sinal Wi-Fi opcional via `bar.network.show_signal`) | Milestone 3 |
| **Modular UI Kit** | `modules/bar/` widgets | ✅ **Clean slate** (`bar/common.luau`, `core/overlay.luau` com posicionamento adaptativo ao widget, `settings/components.luau` responsivo) | Milestone 4 |
| **Pointer Clicks** | QML `MouseArea` | ✅ **Implemented** (Wayland seat hit-testing) | Milestone 2 |
| **Sub-10ms Reload** | `just qs-restart` (~1.5s) | ✅ **Medido** (`bench_real_shell_bar_hot_reload`; bytecode de módulos cacheado) | Milestone 1 |
| **Workspaces IPC** | Hyprland IPC in QML | ✅ **Implemented** (`zenith-services/hyprland.rs`) | **Milestone 5** |
| **Window Title** | Active window QML property | ✅ **Implemented** (`hyprland.rs activewindow`) | **Milestone 5** |
| **Audio Popup** | `overlays/AudioPopup.qml` | ✅ **Clean slate** (`overlays/Audio.luau`: volume, mudo, sinks e atalhos m/+/-) | **Milestone 6** |
| **Network Popup** | `overlays/NetworkPopup.qml` | ✅ **Clean slate** (`overlays/Network.luau`: Wi-Fi, scan de redes, senha inline mascarada e atalho 'r') | **Milestone 6** |
| **Calendar Popup** | `overlays/CalendarPopup.qml` | ✅ **Clean slate** (`overlays/Calendar.luau`: navegação entre meses e atalhos) | **Milestone 6** |
| **Power Menu** | `modules/dashboard/PowerMenu.qml` | ✅ **Clean slate** (`overlays/Power.luau`: botões configuráveis, logout e prazo ajustável) | **Milestone 6** |
| **Drop Shadows & Blur** | QML RectangularGlow & Blur | ✅ **Implemented** (Tiny-Skia shadows + Hyprland blur) | **Milestone 7** |
| **Spring Animations** | QML NumberAnimation | ✅ **Implemented** (`zenith-core::SpringAnimation`) | **Milestone 7** |
| **App Launcher** | `modules/launcher/` | ✅ **Implemented** (`overlays/Launcher.luau` + `launcher.rs`: busca fuzzy, contagem de uso e prévia) | **Milestone 8** |
| **MPRIS2 Media Player** | `services/MprisService.qml` | ✅ **Clean slate** (`mpris.rs` + `bar/media.luau` + `overlays/Media.luau`: barra de progresso via `MediaPosition` e player configurável) | **Milestone 8** |
| **Notification Center** | `modules/notifications/` | ✅ **Clean slate** (`notifications.rs` opt-in via `notifications.daemon` + `overlays/Notifications.luau`, prévia na página do widget) | **Milestone 8** |
| **OSD HUD** | `overlays/OSD.qml` | ✅ **Clean slate** (`overlays/OSD.luau`, `auto_close_ms`, prévia nas páginas Overlays e Brilho) | **Milestone 8** |
| **NixOS Flake Integration**| `default.nix` in Home Manager | ✅ **Implemented** (`flake.nix` + `home-manager.nix`) | **Milestone 9** |
| **Interactive Dock** | `modules/dock/Dock.qml` | ✅ **Clean slate** (`overlays/Dock.luau`: `dock.enabled`, fixados + abertos, ampliação e prévia registrada) | **Milestone 10** |
| **Dynamic Island HUD** | `modules/island/DynamicIsland.qml` | ✅ **Clean slate** (`overlays/DynamicIsland.luau`: ilha flutuante adaptativa, MPRIS, OSD e alertas) | **Milestone 10** |
| **Desktop Canvas** | `modules/canvas/DesktopCanvas.qml` | ✅ **Clean slate** (`overlays/DesktopCanvas.luau`: relógio gigante, previsão climática e notas rápidas com suporte a preview e menu de configurações) | **Milestone 26** |
| **Bluetooth Popup** | `overlays/BluetoothPopup.qml` | ✅ **Clean slate** (`overlays/Bluetooth.luau`: lista pareados, busca, pareia e remove dispositivos via BlueZ D-Bus nativo — `Services.BluetoothScan/Pair/Remove`, bateria) | **Milestone 11** |
| **Audio Sink Switcher** | Device switcher in AudioPopup | ✅ **Clean slate** (`audio.rs` + `overlays/Audio.luau`) | **Milestone 11** |
| **Weather Telemetry** | Weather in DesktopCanvas | ✅ **Clean slate** (`weather.rs` + `bar/weather.luau`) | **Milestone 11** |
| **Screen Recorder & Snipping** | External scripts (wf-recorder) | ✅ **Clean slate** (`recorder.rs` + `bar/recorder.luau` + `zenith action record:toggle`) | **Milestone 11** |
| **Lock Screen Overlay** | `hyprlock` / lock session | ✅ **Clean slate** (`overlays/LockScreen.luau` em cada superfície `ext-session-lock`, PAM no engine, estado `ephemeral:lock.*`; Energia usa com `overlays.power.lock_mode = "zenith"`) | **Milestone 24** |
| **Multi-Output Cloning** | Quickshell Multi-Screen Bar | ✅ **Clean slate** (uma barra por monitor ou só no primário via `bar.monitor_mode`; workspaces filtram por monitor via `bar.workspaces.per_monitor` e `Services.Workspaces()`) | **Milestone 11** |
| **Generic Text Input** | QML `TextField` / `TextInput` | ✅ **Implemented** (`Zenith.TextInput`, Wayland seat focus, utf8) | **Milestone 12** |
| **Raster & SVG Blitting** | QML `Image` (raster & SVG) | ✅ **Implemented** (`Zenith.Image`, tiny-skia blit, resvg + png) | **Milestone 12** |
| **Scrollable Viewports** | QML `ScrollView` / `Flickable` | ✅ **Implemented** (`overflow = "scroll"`, pointer axis offset) | **Milestone 12** |
| **Dynamic Layer-Shell** | QML Window anchor/margins | ✅ **Implemented** (`Zenith.Window`, dynamic Anchor/Margins/Layer) | **Milestone 12** |
| **Brightness Telemetry** | `services/BrightnessService.qml` | ✅ **Implemented** (`brightness.rs`, `/sys/class/backlight`, piso `bar.brightness.min_brightness` e prévia OSD) | **Milestone 12** |
| **Disk Storage Service** | `services/DiskAnalyzerService.qml` | ✅ **Implemented** (`disk.rs`, libc `statvfs`) | **Milestone 12** |
| **Power Profile Switching** | Power profiles daemon in QML | ✅ **Implemented** (`power.rs`, `powerprofilesctl`) | **Milestone 12** |
| **Settings Hub & Center** | `modules/settings/` | ✅ **Clean slate** (`overlays/Settings.luau` + `settings/`: seções fluidas responsivas, busca sem pontuação, catálogo de custom widgets e `exclude_prefixes`) | **Milestone 13** |
| **Modular Bar Architecture**| `Bar.qml` + `RightBarModules.qml` | ✅ **Clean slate** (`bar/widgets.luau` + 21 widgets `bar/<id>.luau`) | **Milestone 13** |
| **UI Kit & Design System** | Reusable QML Controls | ✅ **Implemented** (`core/theme.luau`: papéis de cor + escalas; contraste WCAG 2.1 em modo claro com bordas ≥ 3.0:1; primitivas em `core/overlay`, `bar/common`, `settings/components`) | **Milestone 13** |
| **Control Center**          | `overlays/ControlCenterPopup.qml` | ✅ **Clean slate** (`overlays/ControlCenter.luau` + `bar/control_center.luau`: toggles rápidos Wi-Fi/BT/DND/Tema e sliders volume/brilho) | **Milestone 28** |
| **Clipboard Popup (Cliphist)**| `overlays/ClipboardPopup.qml` | ✅ **Clean slate** (`overlays/Clipboard.luau` + `bar/clipboard.luau`: busca, limites configuráveis e limpeza via cliphist) | **Milestone 14 (Onda 2.1)** |
| **System Monitor Popup**    | `modules/system_monitor/` / `SystemMonitorUtils.js` | ✅ **Clean slate** (`overlays/SystemMonitor.luau`: CPU, RAM, Disco via `Overlay.meter` e ação htop) | **Milestone 14 (Onda 2.2)** |
| **USB & Removable Media**   | `modules/usb/` / `UsbService.qml` | ✅ **Clean slate** (`overlays/USB.luau` + `bar/usb.luau`: gerenciador de mídias removíveis via udisksctl e ações táteis) | **Milestone 29** |
| **Battery Health & Profiles**| `overlays/BatteryPopup.qml` | ✅ **Implemented** (`overlays/Battery.luau` com popup de saúde, ciclos e perfil de energia) | **Milestone 14 (Onda 2.3)** |
| **Audio & Media Mixer**     | `overlays/AudioPopup.qml` & `MediaPopup.qml` | ✅ **Clean slate** (`overlays/Audio.luau` + `overlays/Media.luau`) | **Milestone 14 (Onda 2.4)** |
| **Window Exposé / Switcher**| `overlays/ExposePopup.qml` | ✅ **Clean slate** (`overlays/Expose.luau`: alternador global de janelas com filtro de workspace e foco) | **Milestone 15 (Onda 5.2)** |
| **Scratchpad Drawer**       | `overlays/ScratchpadDrawer.qml` | ✅ **Clean slate** (`overlays/Scratchpad.luau`: gaveta de janelas especiais Hyprland e toggle de workspace) | **Milestone 15 (Onda 5.3)** |
| **Screen Draw Annotation**  | `overlays/ScreenDrawOverlay.qml` | ✅ **Clean slate** (`overlays/ScreenDraw.luau`: barra de ferramentas de anotação com integração `gromit-mpx`, preview inerte e atalho Esc) | **Milestone 26** |
| **Custom Luau Validation Suite** | QML lint / parity verification | ✅ **Clean slate** (`tests/test_luau_syntax.py --all` + 67 suítes unitárias e de integração no `just test-fast`) | **Milestone 26 (100% Parity)** |

---

## 🎯 Direct Component Mapping Reference

### 1. Theming & Design Tokens
- **Quickshell:** `core/DesignTokens.qml`, `core/ColorScheme.qml` parses `~/.cache/quickshell/matugen/colors.json`.
- **Zenith:** `zenith-services` loads the same JSON; exposed to Luau via `Zenith.Theme()`.
- **Colors Available:**
  - `theme.background` (Dark slate base)
  - `theme.surface` (Card and pill backgrounds)
  - `theme.primary` (Accent highlights)
  - `theme.on_surface` (Primary text color)
  - `theme.outline` (Subtle borders)

### 2. Bar Layout Structure
- **Quickshell (`Bar.qml`):**
  - Left: Launcher button (`modules/launcher`), Workspaces (`modules/workspaces`), Active Window Title.
  - Center: Media controller (`MprisWidget`), Clock pill (`ClockWidget`).
  - Right: System metrics (CPU, RAM, Temp), Network pill, Audio pill, Battery pill, Power button.
- **Zenith (`config/zenith/bar.luau`):**
  - Left: `Launcher`, `Workspaces`, Focused app chip.
  - Center: Media status pill, `Clock`.
  - Right: `Hardware` (CPU/RAM), `QuickStatus` (WiFi/Audio/Battery/Power).

### 3. Scripts vs Native Engine Services
- Quickshell executes dozens of external shell scripts in `/etc/nixos/home/lucas/modules/desktop/scripts/`.
- Zenith-Shell replaces fork-exec overhead with native in-process Rust readers:
  - Memory: Direct `/proc/self/statm` + libc `sysinfo`.
  - CPU: Delta tracking on `/proc/stat`.
  - Eliminates subshell forks and bash process spawning during 1-second telemetry ticks.

### 4. Overlays & Specialized Popups
- **Clipboard Popup (`overlays/ClipboardPopup.luau`):** Paridade integral com o histórico cliphist do Quickshell (`cliphist list`, `cliphist decode`, preview de imagem/texto, filtro por categoria, pesquisa em tempo real, wipe de histórico e atalhos de seleção rápida).
- **System Monitor Popup (`overlays/SystemMonitorPopup.luau`):** Telemetria em tempo real (CPU, RAM, Swap, Root/Home Disk), tabela dinâmica de processos ordenados por CPU/RAM com ação de término (`kill -TERM`), visualização de serviços systemd (`pipewire`, etc.) e integração com utilitários de terminal (`btop`, `htop`).
- **USB & Removable Media Popup (`overlays/USBPopup.luau`):** Detecção de dispositivos de bloco e pendrives via `udisks2`/`lsblk`, botões de montagem/desmontagem rápida e ejetar com segurança.
- **Battery Health Popup (`overlays/Battery.luau`):** Estimativa de tempo restante, contagem de ciclos de carga, saúde percentual da bateria e seletor de perfis de energia (`power-profiles-daemon`).
- **Audio & Media Mixer (`overlays/AudioPopup.luau`, `overlays/MediaPopup.luau`):** Controle de volume por aplicação/stream PipeWire, troca de sink/source de áudio e controle de reprodução MPRIS com visualização de capa e scrubber.
- **Control Center (`overlays/ControlCenter.luau`):** Central unificada de toggles rápidos, sliders de áudio/brilho, mini-player MPRIS e perfis de energia.
- **Window Exposé / Overview (`overlays/ExposePopup.luau`):** Visão geral Mission Control de janelas ativas, filtros por workspace e atalhos rápidos de fechamento/foco.
- **Scratchpad Drawer (`overlays/ScratchpadDrawer.luau`):** Gerenciador visual dedicado de janelas em workspaces especiais do Hyprland.
- **Screen Draw & Annotation (`overlays/ScreenDrawOverlay.luau`):** Barra flutuante de ferramentas de marcação vetorial livre e anotação em tempo real.

### 5. Arquitetura Modular Luau & Paridade Sintática
- **Validador Oficial:** `tests/test_luau_syntax.py`
- **Cobertura:** 100+ arquivos Luau modulares em `config/zenith/` (100% aprovados com 0 erros de sintaxe e delimitadores perfeitamente balanceados).
- **Inventário Auditado:**
  - Overlays em `config/zenith/overlays/` (`AudioPopup`, `BatteryPopup`, `ControlCenter`, `Dock`, `Launcher`, `LockScreen`, `OSD`, `PowerMenu`, `Settings`, etc.)
  - Widgets modulares categorizados em `config/zenith/widgets/` (`desktop/`, `media/`, `shared/`, `system/`, `tools/`)
  - Módulos de subsistemas dedicados: `config/zenith/bar/`, `dock/`, `canvas/`, `launcher/`, `osd/`, `settings/`
  - Design tokens (`core/theme.luau`) e primitivas em `config/zenith/core/`
  - Ponto de entrada e contratos de tipos: `bar.luau`, `dock.luau`, `canvas.luau`, `island.luau`, `zenith.d.luau`
