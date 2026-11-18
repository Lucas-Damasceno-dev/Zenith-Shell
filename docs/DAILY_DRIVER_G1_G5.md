# Daily Driver Upgrades (G1–G5) & Standalone Hyprland Scripts

## Resumo Arquitetural

1. **G1 — Superfície Wayland Independente para `OSD` / `Toast` (`zenith-wayland`, `zenith-cli`, `zenith-core`, `zenith-services`):**
   - `WaylandApp` mantém `osd: Option<PopupWindow>` separado de `popup: Option<PopupWindow>`, com namespace `zenith-osd`, camada `Layer::Overlay`, `KeyboardInteractivity::None`, `tree_id = "osd"`, `osd_deadline` independente e blur `layerrule` em `HyprlandService::glassmorphism_layer_rules()`.
   - Acionar teclas de volume/brilho (`OSD`) ou receber notificações (`Toast`) jamais fecha, desmonta ou rouba foco de `Launcher`, `Settings`, `Audio` ou `Calendar` abertos em `popup`.
   - `zenith_core::paths` resolve aliases amigáveis (`AudioPopup` → `Audio`, `NetworkPopup` → `Network`, `BluetoothPopup` → `Bluetooth`, `BatteryPopup` → `Battery`, `CalendarPopup` → `Calendar`, `WallpaperPopup` → `Wallpaper`, `ClipboardPopup` → `Clipboard`, `SystemMonitorPopup` → `SystemMonitor`, `PowerMenu` → `Power`) preservando nomes diretos como `DockMenu`.

2. **G2 — Cursor UTF-8 Real, Seleção e Tooltips no Renderer CPU SHM (`zenith-render/src/shm.rs`):**
   - `input.selection_rect` é desenhado como retângulo arredondado semi-transparente antes dos glifos.
   - `input.text` é renderizado sem sufixo artificial `"|"`, e a barra vertical de cursor (`2px`) é posicionada em `input.cursor_pos` medindo o prefixo UTF-8 seguro (`safe_utf8_prefix`) via `cosmic-text`.
   - Passe final renderiza tooltips ativas (`b.tooltip_active && b.tooltip.is_some()`) como pílula escura com borda sutil e clamp estrito em `0..width` × `0..height`.

3. **G3 — System Tray SNI Standalone (`zenith-services/src/tray.rs`):**
   - Registra `org.kde.StatusNotifierWatcher` standalone na sessão D-Bus quando livre (monitorando `NameOwnerChanged` para remover itens encerrados) ou anexa-se como `StatusNotifierHost` a um watcher externo existente.
   - Converte `IconPixmap` (`Vec<(i32, i32, Vec<u8>)>` ARGB32 network byte order) para PNG RGBA8 válido em `$XDG_RUNTIME_DIR/zenith-tray-icons/<sanitized_id>.png` (`0700`), preenchendo `icon` / `icon_path` quando `IconName` está vazio ou não resolve.
   - Clique primário respeita `ItemIsMenu` (`ContextMenu(x, y)` direto quando `ItemIsMenu == true` ou como fallback se `Activate(x, y)` falhar).

4. **G4 — Clima via Open-Meteo HTTPS (`zenith-services/src/weather.rs`):**
   - Substitui TCP porta 80 (`wttr.in`) por HTTPS sem chave na API pública Open-Meteo (`api.open-meteo.com/v1/forecast` e `geocoding-api.open-meteo.com/v1/search`) via `Command::new("curl")` com `["-fsSL", "--max-time", "8", "--", url]`.
   - Coordenada padrão quando `services.weatherCity` está vazia/`auto`: Feira de Santana (`-12.2664, -38.9663`, `timezone=auto`), com mapeamento exaustivo de códigos WMO `0..=99`.

5. **G5 — Portabilidade & Stack TUI `foot` / `yazi` (`config/zenith/` & `config/hypr/`):**
   - `Wallpaper.luau` e `settings/pages/wallpaper.luau` priorizam `~/.config/hypr/scripts/random-wallpaper.sh` via `Zenith.file_exists`.
   - Lançamentos de terminal/arquivos padronizados em `foot` (respeitando `$TERMINAL`) e `foot --app-id floating-yazi -e yazi`.
   - `config/hypr/scripts/` inclui `imv_action.sh` (revelar via `floating-yazi`), `scratchpad_agy.sh` e `scratchpad_opencode.sh` com sintaxe Lua `hl.dsp.workspace.toggle_special` do Hyprland 0.57 e contrato `--self-test`.
