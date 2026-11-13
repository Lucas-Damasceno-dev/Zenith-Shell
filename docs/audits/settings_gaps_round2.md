# Auditoria de Lacunas do Menu de Configurações — Rodada 2 (Zenith Shell)

> Status: auditoria histórica (Novembro 2026). Itens resolvidos desde então: limiares de aviso e perigo de CPU (`cpu_warning_pct`, `cpu_danger_pct`) e comando de terminal em `SystemMonitor.luau`, páginas dedicadas de configurações e widgets de barra para Central de Controle (`bar/control_center.luau` e `settings/pages/control_center.luau`) e Dispositivos USB (`bar/usb.luau` e `settings/pages/usb.luau`), ordenação alfabética estrita em `config.json` e normalização canônica de chaves legadas no StorageEngine.

> **Documento de Auditoria Técnica, Mapeamento de Gaps e Backlog Normativo — Rodada 2**  
> **Repositório:** Zenith-Shell (Wayland / Hyprland Desktop Shell)  
> **Escopo:** Menu de Configurações (`config/zenith/settings/`), Barra de Status (`config/zenith/bar/`), Overlays de Janela (`config/zenith/overlays/`), Core Reativo (`config/zenith/core/`), Declaração Canônica (`config/zenith/config.json`) e Contratos do Engine Rust (`crates/`).  
> **Data:** Novembro de 2026  
> **Status:** Concluído / Executado em Rodada 2

---

## 1. Visão Geral & Metodologia

Esta auditoria representa a **Rodada 2** de inspeção sistemática sobre a camada declarativa em Luau e o framework Rust (Engine Base v3) do **Zenith-Shell**.

A Rodada 1 (`docs/audits/settings_gaps_2026-11.md`) identificou 12 lacunas estruturais que foram implementadas com sucesso ao longo dos commits recentes (`6cb0013` a `e185601`): suporte a fontes da UI, prévias de popups em páginas de widgets, gravação de tela configurável, botões de energia selecionáveis, atalhos do teclado, slider e stepper de precisão, além de ajustes nos overlays de clipboard e dock.

O objetivo desta **Rodada 2** é auditar o código resultante dessa evolução para mapear o que ainda **falta**, o que ficou **frágil**, as **inconsistências de persistência declarativa** criadas pelas novas adições, atritos graves de **responsividade**, **acessibilidade** e **UX do hub**.

Todos os itens reportados contam com evidências reais verificadas no código (`arquivo:linha`), proposta concreta de controle/chave/default, estimativa de esforço (**P**: pequeno, **M**: médio, **G**: grande) e declaração de dependência de alteração no engine Rust.

---

## 2. Chaves Sem Controle nas Configurações

Chaves ativamente consumidas pelo código (`bar/`, `overlays/`, `core/` ou crates Rust) que não dispõem de controle visual editável nas páginas de configurações correspondentes.

### 2.1. `search_query` e `selected_index` persistem sem prefixo `ephemeral:` no Launcher
- **Evidência:** [`config/zenith/overlays/Launcher.luau:53`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Launcher.luau#L53), [`Launcher.luau:224`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Launcher.luau#L224), [`Launcher.luau:229`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Launcher.luau#L229).
- **Problema:** Quando o engine não intercepta nativamente via `get_search_query()`, o fallback lê e grava diretamente `Store.get("search_query", "")` e `Store.get("selected_index", 1)`. Como essas chaves não possuem o prefixo `ephemeral:` (nem namespace `ui.`), elas são gravadas no disco em `$XDG_STATE_HOME/zenith/storage.json` na raiz de overrides. Isso polui a persistência com estado volátil de digitação e seleção de menu.
- **Página de destino:** N/A (Correção arquitetural no overlay `Launcher.luau` e contrato em `core/store.luau`).
- **Proposta:**
  Substituir o fallback cru por `ephemeral:launcher.search_query` e `ephemeral:launcher.selected_index`, ou chave de UI `ui.launcher.query`.
- **Chave / Default:** `ephemeral:launcher.search_query` = `""`, `ephemeral:launcher.selected_index` = `1`.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 2.2. `bar.volume.input_mute` / `bar.volume.input_volume` — Controle de microfone (captura de áudio)
- **Evidência:** [`config/zenith/bar/volume.luau:30`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/volume.luau#L30), [`config/zenith/overlays/Audio.luau:101`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Audio.luau#L101), [`config/zenith/settings/pages/volume.luau:20`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/volume.luau#L20).
- **Problema:** O widget de volume e o overlay de áudio operam exclusivamente sobre o sink de saída padrão (`Audio` / `SetVolume` / `ToggleMute`). O usuário não possui controle para exibir status de mudo do microfone na barra nem slider de ganho de entrada no mixer, recurso padrão em ambientes modernos (WirePlumber / PipeWire).
- **Página de destino:** `settings/pages/volume.luau` (Seção Dispositivos de Entrada).
- **Proposta:**
  Adicionar toggle de controle de microfone e ação de clique secundário/médio para mudo do microfone:
  ```luau
  C.toggle("toggle_volume_show_mic", "bar.volume.show_mic", false, "󰍬", "Monitorar Microfone", "Exibe ícone de microfone quando silenciado")
  ```
- **Chave / Default:** `bar.volume.show_mic` = `false`
- **Esforço:** M
- **Precisa de Engine Rust:** Sim (expor `AudioSources` / `ToggleSourceMute` no serviço PipeWire de `zenith-services`).

---

### 2.3. `bar.brightness.min_brightness` — Piso de segurança de brilho da tela
- **Evidência:** [`config/zenith/bar/brightness.luau:24`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/brightness.luau#L24), [`config/zenith/settings/pages/brightness.luau:18`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/brightness.luau#L18).
- **Problema:** Ao rolar o scroll sobre o widget de brilho, o valor pode ser decrementado até `0%`, apagando completamente a luz de fundo (backlight) em monitores e laptops OLED/IPS, impedindo o usuário de enxergar a interface para desfazer a ação sem usar atalhos cegos. Falta uma chave configurável de brilho mínimo de segurança.
- **Página de destino:** `settings/pages/brightness.luau` (Seção Passo da Rolagem).
- **Proposta:**
  ```luau
  C.stepper("stepper_brightness_min", "Brilho mínimo de segurança (%)", "󰃞", tonumber(Store.get("bar.brightness.min_brightness", 5)) or 5, 1, 20, 1, { 1, 5, 10 }, function(v: number)
      Store.set("bar.brightness.min_brightness", v)
  end)
  ```
- **Chave / Default:** `bar.brightness.min_brightness` = `5`
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 2.4. `bar.network.show_ip` e `bar.network.show_signal` — Exibição de IP e intensidade de sinal Wi-Fi
- **Evidência:** [`config/zenith/bar/network.luau:48-60`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/network.luau#L48-L60), [`config/zenith/zenith.d.luau:494`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/zenith.d.luau#L494) (`Network: () -> { connected: boolean, type: string, ssid: string, ip: string, signal: number }`).
- **Problema:** O serviço nativo `Services.Network()` já fornece `ip` e `signal`, porém `bar/network.luau` só oferece os modos `"name"`, `"icon"` e `"both"` de SSID. O usuário não consegue exibir seu IP local nem a porcentagem de sinal Wi-Fi diretamente na barra sem recorrer a scripts externos.
- **Página de destino:** `settings/pages/network.luau` (Seção Rótulo ao Lado do Ícone).
- **Proposta:**
  Expandir as opções de chip de `bar.network.label_mode` ou adicionar toggles dedicados:
  ```luau
  C.toggle("toggle_network_show_ip", "bar.network.show_ip", false, "󰩠", "Exibir IP local", "Mostra o IP atribuído à interface ativa")
  C.toggle("toggle_network_show_signal", "bar.network.show_signal", false, "󰤨", "Exibir intensidade (%)", "Porcentagem da qualidade do sinal Wi-Fi")
  ```
- **Chave / Default:** `bar.network.show_ip` = `false`, `bar.network.show_signal` = `false`
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 2.5. `bar.disk.show_free` — Espaço livre vs espaço usado no disco
- **Evidência:** [`config/zenith/bar/disk.luau:38`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/disk.luau#L38), [`config/zenith/zenith.d.luau:561`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/zenith.d.luau#L561) (`Disk: () -> { total_gb, used_gb, free_gb, percent }`).
- **Problema:** O widget de disco suporta apenas `display = "percent"` ou `display = "used"`. No dia a dia, a maioria dos usuários deseja monitorar quanto espaço *resta* (ex.: "142 GB livres") e não quanto foi ocupado.
- **Página de destino:** `settings/pages/disk.luau` (Seção Modo de Exibição).
- **Proposta:**
  Adicionar a opção `"free"` nos chips de `bar.disk.display`:
  ```luau
  { value = "free", label = "Livre (GB)", hint = "ex.: 120 GB" }
  ```
- **Chave / Default:** `bar.disk.display` = `"percent"` (opções: `"percent"`, `"used"`, `"free"`).
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

## 3. Chaves Órfãs e Descompasso com `config.json`

O contrato normativo do repositório ([`AGENTS.md` §4.3](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/AGENTS.md#L115)) estipula que `config.json` é a **fonte única de verdade declarativa**.
- `storage.json` deve conter apenas overrides que diferem do `config.json`.
- A função `Store.sync_to_config()` só promove overrides cujas seções já existam declaradas em `config.json`.
- Quando um controle volta ao valor padrão, o override é podado apenas se o valor for idêntico ao de `config.json`.

### 3.1. As 24 chaves ausentes de `config.json` introduzidas recentemente
A varredura estática de `Store.get` comprovou que **24 chaves ativamente manipuladas pelas páginas de settings não constam em `config.json`**:
1. `bar.border_color_custom` ([`bar/init.luau:78`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/init.luau#L78))
2. `bar.bluetooth.format` ([`bar/bluetooth.luau:18`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/bluetooth.luau#L18))
3. `bar.caffeine.duration_min` ([`bar/caffeine.luau:38`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/caffeine.luau#L38))
4. `bar.caffeine.icon_style` ([`bar/caffeine.luau:37`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/caffeine.luau#L37))
5. `bar.caffeine.notify` ([`bar/caffeine.luau:25`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/caffeine.luau#L25))
6. `bar.keyboard.aliases` ([`bar/keyboard.luau:70`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/keyboard.luau#L70))
7. `bar.keyboard.format` ([`bar/keyboard.luau:57`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/keyboard.luau#L57))
8. `bar.recorder.audio` ([`bar/recorder.luau:10`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/recorder.luau#L10))
9. `bar.recorder.dir` ([`bar/recorder.luau:13`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/recorder.luau#L13))
10. `bar.recorder.fps` ([`bar/recorder.luau:11`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/recorder.luau#L11))
11. `bar.recorder.mode` ([`bar/recorder.luau:12`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/recorder.luau#L12))
12. `dock.pinned` ([`overlays/Dock.luau:32`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Dock.luau#L32))
13. `overlays.clipboard.max_items` ([`overlays/Clipboard.luau:94`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Clipboard.luau#L94))
14. `overlays.clipboard.width` ([`overlays/Clipboard.luau:95`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Clipboard.luau#L95))
15. `overlays.geometry.gap` ([`core/overlay.luau:33`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/core/overlay.luau#L33))
16. `overlays.geometry.margin_side` ([`core/overlay.luau:36`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/core/overlay.luau#L36))
17. `overlays.power.confirm_timeout_s` ([`overlays/Power.luau:41`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Power.luau#L41))
18. `overlays.power.show_lock` ([`settings/pages/power.luau:21`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/power.luau#L21))
19. `overlays.power.show_suspend` ([`settings/pages/power.luau:22`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/power.luau#L22))
20. `overlays.power.show_logout` ([`settings/pages/power.luau:25`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/power.luau#L25))
21. `overlays.power.show_reboot` ([`settings/pages/power.luau:26`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/power.luau#L26))
22. `overlays.power.show_shutdown` ([`settings/pages/power.luau:29`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/power.luau#L29))
23. `services.bluetoothSettings` ([`overlays/Bluetooth.luau:198`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Bluetooth.luau#L198))
24. `services.networkSettings` ([`overlays/Network.luau:110`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Network.luau#L110))

- **Impacto:** Como nenhuma dessas 24 chaves está declarada em `config.json`:
  1. No boot limpo (sem `storage.json`), o sistema usa fallbacks dispersos no Luau em vez da declaração canônica.
  2. Ao clicar em "Salvar no config.json" na página Sistema, essas seções não são sincronizadas adequadamente se a raiz não existir previamente.
  3. A contagem de modificações em `storage.json` nunca zera quando o usuário restaura essas chaves para seus valores originais.
- **Proposta:** Atualizar `config/zenith/config.json` incluindo todas as 24 chaves com seus valores padrão canônicos.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 3.2. Divergências de Valores Padrão entre `config.json` e Controles de Settings
Três divergências críticas de valores padrão foram constatadas entre `config.json` e as páginas de settings:
1. **`bar.clock.click_action`:**
   - [`config.json:53`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/config.json#L53): `"click_action": "popup:toggle:Calendar"`.
   - [`bar/clock.luau:71`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/clock.luau#L71): `Store.get("bar.clock.click_action", "popup:toggle:Calendar")`.
   - [`settings/pages/clock.luau:38`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/clock.luau#L38): `C.chips("chip_clock_action_", "bar.clock.click_action", "popup:toggle:Settings", ...)`.
   - **Efeito:** Se o usuário não alterou a chave, a UI destaca "popup:toggle:Settings", mas ao clicar no relógio na barra, o sistema abre o Calendário.
2. **`launcher.clear_on_close`:**
   - [`config.json:211`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/config.json#L211): `"clear_on_close": false`.
   - [`crates/zenith-wayland/src/lib.rs:777`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/crates/zenith-wayland/src/lib.rs#L777): lê `launcher.clear_on_close`.
   - [`settings/pages/launcher.luau:48`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/launcher.luau#L48): `C.toggle(..., "launcher.clear_on_close", true, ...)`.
   - **Efeito:** O toggle aparece como `true` (marcado), mas a engine executa o comportamento de `false` vindo do `config.json`.
3. **`bar.telemetry.alert_threshold`:**
   - [`config.json:147`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/config.json#L147): `"alert_threshold": 90`.
   - [`bar/telemetry.luau:23`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/bar/telemetry.luau#L23): `Store.get("bar.telemetry.alert_threshold", 85)`.
   - [`settings/pages/telemetry.luau:27`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/telemetry.luau#L27): `C.chips(..., "bar.telemetry.alert_threshold", 85, ...)`.
- **Proposta:** Unificar `config.json` e páginas de settings para os mesmos defaults (`bar.clock.click_action` = `"popup:toggle:Calendar"`, `launcher.clear_on_close` = `false`, `bar.telemetry.alert_threshold` = `85`).
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

## 4. Páginas Rasas de Widgets (≤ 1 Seção de Opções) & Oportunidades com `zenith.d.luau`

Várias páginas de configurações possuem pouquíssimos controles (apenas 2 ou 3 opções rasas), enquanto os serviços já expostos em `zenith.d.luau` e os padrões de concorrentes modernos (Quickshell, Waybar, Caelestia) oferecem opções altamente desejáveis.

### 4.1. `settings/pages/brightness.luau` (apenas 2 controles)
- **Evidência:** [`settings/pages/brightness.luau:14-25`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/brightness.luau#L14-L25).
- **Situação Atual:** Possui somente o toggle `bar.brightness.show_percent` e o chips `bar.brightness.scroll_step`.
- **Oportunidade Luau / Serviços:**
  - Piso de brilho mínimo (`bar.brightness.min_brightness`, 1% a 20%) para evitar tela 100% preta ao rolar.
  - Inversão do sentido da rolagem do mouse (`bar.brightness.invert_scroll`).
  - Prévia do OSD de brilho (`C.overlay_preview("preview_overlay_osd", "OSD")`), já que o principal feedback visual do ajuste de brilho é o próprio OSD.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 4.2. `settings/pages/tray.luau` (apenas 2 controles)
- **Evidência:** [`settings/pages/tray.luau:14-25`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/tray.luau#L14-L25).
- **Situação Atual:** Possui somente `bar.tray.icon_size` (14/16/18/20/24) e `bar.tray.max_items` (4/6/8/12/16).
- **Oportunidade Luau / Serviços:**
  - Espaçamento entre ícones da bandeja (`bar.tray.spacing`, 2 a 12px via stepper).
  - Filtro / lista de itens ocultos / blacklist (`bar.tray.hidden_items`, ex.: ocultar ícones redundantes como cliente Steam ou Discord).
  - Ação de clique padrão (abrir menu de contexto SNI com clique esquerdo vs direito).
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

### 4.3. `settings/pages/network.luau` (apenas 2 controles ativos)
- **Evidência:** [`settings/pages/network.luau:15-30`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/network.luau#L15-L30).
- **Situação Atual:** Possui a prévia do menu de rede, mas na barra apenas `bar.network.label_mode` e `bar.network.max_chars`.
- **Oportunidade Luau / Serviços:**
  - Exibição de IP local (`bar.network.show_ip`, v4/v6) extraído de `Services.Network().ip`.
  - Exibição de porcentagem de sinal Wi-Fi (`bar.network.show_signal`) extraído de `Services.Network().signal`.
  - Ocultar quando desconectado (`bar.network.hide_when_disconnected`).
  - Intervalo de varredura periódica em segundo plano (`bar.network.rescan_interval_s`).
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 4.4. `settings/pages/window.luau` (apenas título truncado e ícone)
- **Evidência:** [`settings/pages/window.luau:14-35`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/window.luau#L14-L35).
- **Situação Atual:** Configura apenas comprimento máximo do título (20/30/40/60/80), classe e texto quando vazio.
- **Oportunidade Luau / Serviços:**
  - Limpeza de sufixos de navegador e editores (ex.: remover `" — Mozilla Firefox"` ou `" - Visual Studio Code"` para manter a barra limpa).
  - Ação ao clicar no título da janela ativa (`bar.window.click_action`: minimizar via `ToplevelSetMinimized`, fechar via `ToplevelClose` ou alternar float via IPC do Hyprland).
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

### 4.5. `settings/pages/notifications.luau` (sem prévia e opções limitadas)
- **Evidência:** [`settings/pages/notifications.luau:14-25`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/notifications.luau#L14-L25).
- **Situação Atual:** Possui apenas toggles de daemon, toasts na tela, contagem e ocultar vazio. Não possui prévia do centro de notificações.
- **Oportunidade Luau / Serviços:**
  - Inclusão de `C.overlay_preview("preview_overlay_notifications", "Notifications")`.
  - Limite máximo de histórico retido (`notifications.max_history`, 10/20/50/100).
  - Modo Não Perturbe padrão no boot (`notifications.default_dnd`).
  - Filtro de urgência mínima para som de notificação.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

## 5. Overlays Sem Configuração (Parâmetros Hardcoded)

Todos os overlays em `config/zenith/overlays/` declaram janelas layer-shell via `Overlay.window(meta, children)`. Quase todos os dropdowns possuem dimensões e alinhamentos laterais engessados no código-fonte.

### 5.1. Alinhamento lateral (`side = "right"`) hardcoded em 7 dropdowns
- **Evidência:**
  - [`Audio.luau:101`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Audio.luau#L101): `side = "right"`
  - [`Battery.luau:132`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Battery.luau#L132): `side = "right"`
  - [`Bluetooth.luau:342`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Bluetooth.luau#L342): `side = "right"`
  - [`Clipboard.luau:136`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Clipboard.luau#L136): `side = "right"`
  - [`Network.luau:192`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Network.luau#L192): `side = "right"`
  - [`Notifications.luau:111`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Notifications.luau#L111): `side = "right"`
  - [`Power.luau:105`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/overlays/Power.luau#L105): `side = "right"`
- **Problema:** Se o usuário mover o widget de Volume ou de Bateria para a seção `left` (Esquerda) ou `center` (Centro) da barra, ao clicar no widget o popup correspondente abre do outro lado da tela (canto direito extremo). O mesmo ocorre em setups verticais ou monitores ultrawide.
- **Página de destino:** `settings/pages/overlays.luau` (Seção Geometria & Posicionamento).
- **Proposta:**
  Suportar posicionamento inteligente `overlays.position_mode`: `"auto"` (segue a seção do widget gatilho: `left` abre à esquerda, `center` ao centro, `right` à direita) ou permitir override individual por overlay (`overlays.<nome>.side`).
- **Chave / Default:** `overlays.position_mode` = `"auto"`
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

### 5.2. Largura fixa hardcoded nos menus modais
- **Evidência:**
  - `Audio.luau:101`: `width = 360`
  - `Battery.luau:132`: `width = 340`
  - `Bluetooth.luau:342`: `width = 360`
  - `Calendar.luau:174`: `width = 300`
  - `Media.luau:126`: `width = 360`
  - `Network.luau:192`: `width = 360`
  - `Notifications.luau:111`: `width = 380`
  - `Power.luau:105`: `width = 340`
- **Problema:** Apenas `Clipboard` (`overlays.clipboard.width`) e `Launcher` (`launcher.width`) possuem largura ajustável pelo usuário. Em telas 4K / HiDPI ou monitores pequenos de laptops, larguras fixas de 340-380px resultam em truncamento severo de nomes de redes Wi-Fi, dispositivos Bluetooth com nomes longos e títulos de mídia.
- **Página de destino:** `settings/pages/overlays.luau` (Seção Geometria).
- **Proposta:**
  Introduzir uma chave global de escala ou largura base dos dropdowns:
  ```luau
  C.stepper("stepper_overlays_width", "Largura dos Menus Dropdown (px)", "󰹑", tonumber(Store.get("overlays.geometry.dropdown_width", 360)) or 360, 300, 480, 20, { 320, 360, 400, 440 }, function(v: number)
      Store.set("overlays.geometry.dropdown_width", v)
  end)
  ```
- **Chave / Default:** `overlays.geometry.dropdown_width` = `360`
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

## 6. UX do Hub de Configurações, Busca e Responsividade

### 6.1. Bug Crítico de Responsividade: `width = 740` hardcoded em `C.section`
- **Evidência:**
  - [`config/zenith/settings/geometry.luau:39`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/geometry.luau#L39): `content_width = w - sb - 80` (calcula a largura disponível entre 460px e 740px conforme o monitor focado).
  - [`config/zenith/settings/components.luau:79`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/components.luau#L79): `width = 740`
  - [`config/zenith/settings/components.luau:110`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/components.luau#L110): `width = 740`
- **Problema:** Quando a janela de Configurações adapta suas dimensões em telas menores ou com escalonamento de UI (ex.: resolução lógica menor, onde `w = 720` e a área de conteúdo útil tem ~508px), os componentes `C.section` forçam rigidamente `width = 740`. Isso causa **estouro horizontal (overflow)** da página: todos os cartões são cortados em mais de 230 pixels à direita, tornando invisíveis botões, valores de steppers e chips de ponta.
- **Página de destino:** `settings/components.luau` (`C.section`).
- **Proposta:**
  Substituir a largura fixa de 740px por preenchimento fluido e responsivo:
  ```luau
  width = "100%",
  max_width = 740,
  ```
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 6.2. Dessincronia de `EXTRA_PREFIXES` em `settings/registry.luau`
- **Evidência:** [`config/zenith/settings/registry.luau:70-75`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/registry.luau#L70-L75):
  ```luau
  local EXTRA_PREFIXES: { [string]: { string } } = {
      notifications = { "notifications.daemon" },
      weather = { "services.weatherCity", "services.weatherUnits" },
  }
  ```
- **Problema:** Diversas páginas de widgets editam chaves fora do prefixo `bar.<id>`, mas `EXTRA_PREFIXES` foi omitido para elas:
  1. `clipboard.luau` edita `overlays.clipboard.max_items` e `overlays.clipboard.width`.
  2. `power.luau` edita `overlays.power.confirm_timeout_s`, `overlays.power.show_*`.
  3. `notifications.luau` edita `notifications.toasts`.
  4. `telemetry.luau` edita `services.systemMonitor`.
  5. `system.luau` possui `exclude_prefixes = { "services.weatherCity", ... }`, mas renderiza o campo `input_services_weather_city`.
- **Efeito:**
  - O selo de modificação (ponto colorido na sidebar) não acende quando o usuário altera essas opções nessas páginas.
  - O botão "Restaurar página" ignora essas chaves, deixando o usuário sem como resetar as opções daquela tela.
- **Proposta:**
  Atualizar `EXTRA_PREFIXES` em `settings/registry.luau`:
  ```luau
  local EXTRA_PREFIXES: { [string]: { string } } = {
      clipboard = { "overlays.clipboard" },
      power = { "overlays.power" },
      notifications = { "notifications.daemon", "notifications.toasts" },
      telemetry = { "services.systemMonitor" },
      weather = { "services.weatherCity", "services.weatherUnits" },
  }
  ```
  E remover `services.weatherCity` de `system.luau` (mantendo-o em Clima).
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 6.3. Lacunas de Vocabulário na Busca das Configurações
- **Evidência:** Teste funcional sobre `Registry.search(query)` comprovou que consultas usuais retornam zero resultados:
  - `"wi-fi"` (com hífen): não encontra `network` (apenas `"wifi"` sem hífen casa).
  - `"script"`, `"personalizado"`, `"bash"`: não retornam nenhum resultado (não há entrada de catálogo para criar widget customizado).
  - `"cabo"`: não encontra `network`.
  - `"headphone"`, `"caixa de som"`: não encontram `volume` nem `bluetooth`.
  - `"dormir"`: não encontra `caffeine` nem `power`.
  - `"bloqueio"`, `"travar"`: não encontram `power` (lock).
  - `"zoom"`, `"dpi"`: não encontram `appearance` (escala).
  - `"importar"`: não encontra `system` (mesmo com exportar presente).
  - `"screenshot"`, `"print"`: não encontram nada (ação nativa presente em `Actions.list`).
  - `"resolucao"`, `"refresh"`: não encontram `bar` (monitores).
- **Página de destino:** `settings/registry.luau` (`Registry.general` e `EXTRA_KEYWORDS`).
- **Proposta:**
  Expandir as palavras-chave nas categorias gerais e nos widgets para cobrir sinônimos do dia a dia e normalizar termos compostos com hífen na função `Registry.normalize`.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 6.4. Inexistência de Categoria de Descoberta para Widgets Personalizados
- **Evidência:** [`config/zenith/settings/registry.luau:77-115`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/registry.luau#L77-L115), [`config/zenith/settings/pages/custom.luau:10`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/custom.luau#L10).
- **Problema:** Um usuário que deseja adicionar um widget de comando/script precisa navegar até `Barra › Clusters`, rolar a tela até o `Quadro da barra` e clicar em `btn_add_custom_widget`. Na sidebar principal das Configurações ou na busca, não existe nenhuma indicação ou item para "Novo Widget Personalizado". Se nenhum foi criado ainda, `Widgets.all()` não inclui nenhuma entrada customizada, tornando a feature invisível para novos usuários.
- **Página de destino:** `settings/registry.luau` e `settings/pages/custom.luau`.
- **Proposta:**
  Adicionar uma entrada permanente em `Registry.general` ou item de ação no topo da lista de widgets ("Novo Personalizado...") que abra uma página de boas-vindas com botão de criação direta e exemplos de comandos (ex.: clima wttr.in, cotação de moedas, status de VPN).
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

## 7. Prévias de Componentes & Overlays Ausentes

A inclusão de `C.preview` (amostra do widget na barra) e `C.overlay_preview` (amostra do popup correspondente) foi um dos maiores sucessos da rodada anterior. Contudo, lacunas relevantes permanecem:

### 7.1. Ausência de `C.overlay_preview` na página de Notificações
- **Evidência:** [`settings/pages/notifications.luau:1-30`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/notifications.luau#L1-L30).
- **Problema:** O overlay de Notificações (`overlays/Notifications.luau`) implementa uma central completa com histórico, limpeza em 2 cliques e DND, e se registra em `Overlay.register("Notifications", ...)`. No entanto, `settings/pages/notifications.luau` renderiza apenas o banner do ícone da barra (`C.preview("notifications_showcase_banner", "notifications")`), omitindo a prévia da central de notificações aberta.
- **Página de destino:** `settings/pages/notifications.luau` (Seção Central de Notificações).
- **Proposta:**
  ```luau
  C.overlay_preview("preview_overlay_notifications", "Notifications")
  ```
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 7.2. Ausência de `C.overlay_preview` na página de Brilho
- **Evidência:** [`settings/pages/brightness.luau:1-25`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/brightness.luau#L1-L25).
- **Problema:** O widget de brilho não abre um menu dropdown, mas sim o modal transitório de OSD (`overlays/OSD.luau`) ao girar o scroll do mouse ou pressionar teclas de atalho. A página de Brilho não exibe como o OSD se comporta visualmente.
- **Página de destino:** `settings/pages/brightness.luau` (Seção Exibição & OSD).
- **Proposta:**
  Inserir `C.overlay_preview("preview_overlay_osd", "OSD")` na página de Brilho.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 7.3. Ausência de Prévia Interativa de Preset na página Barra
- **Evidência:** [`settings/pages/bar.luau:240-255`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/bar.luau#L240-L255).
- **Problema:** Os presets da barra exibem apenas wireframes estáticos miniaturizados em caixas 2D esquemáticas de 8px de altura. O usuário não consegue ter noção real de como a barra se parecerá (com espaçamentos reais, cores de superfície e módulos) antes de aplicar o formato e alterar todo o seu ambiente de trabalho.
- **Página de destino:** `settings/pages/bar.luau` (Aba Formatos › Topo).
- **Proposta:**
  Criar um componente de prévia em escala da barra (`bar_mini_preview`) usando o pipeline leve de simulação com dados mockados de widgets.
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

## 8. Coerência entre Páginas, Acessibilidade e Desempenho Percebido

### 8.1. Inconsistência na Ordem das Seções e Títulos de Páginas — ✅ Concluído (`657eb2b`)
- **Status:** ✅ Concluído no commit `657eb2b` (Tarefa 3.3; testes: `tests/test_r31_brightness_power.py`).
- **Evidência:** Varredura estrutural em `settings/pages/*.luau`:
  - Nas páginas de widgets que abrem overlays (`battery`, `bluetooth`, `clipboard`, `clock`, `media`, `network`, `volume`), a Seção 1 é invariavelmente `"Menu ao clicar"` com a prévia do overlay no topo.
  - Em [`settings/pages/power.luau:14-25`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/pages/power.luau#L14-L25), a ordem foi invertida: a Seção 1 é `"Exibição na barra"`, e o `"Menu de energia"` aparece somente na Seção 2.
  - Mistura de **Title Case** ("Alerta de Bateria Baixa", "Volume Máximo pela Rolagem", "Formato do Rótulo", "Apelidos Customizados", "Comprimento Máximo do Título") com **Sentence case** ("Paleta em uso", "Cor de destaque", "Fonte da paleta", "Menu ao clicar", "Confirmação e segurança").
- **Proposta:**
  - Padronizar a ordem de seções em `power.luau`: colocar `"Menu ao clicar"` (com `C.overlay_preview`) como Seção 1, unificando com os outros 7 widgets.
  - Adotar estritamente **Sentence case** nos títulos de seções e toggles em português (ex.: "Alerta de bateria baixa", "Volume máximo pela rolagem", "Formato do rótulo").
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 8.2. Acessibilidade: Contraste WCAG no Modo Claro (Light Theme) — ✅ Concluído (`b5114e3`)
- **Status:** ✅ Concluído no commit `b5114e3` (Tarefa 2.2; testes: `tests/test_r13_contrast.py`).
- **Evidência:** Cálculo de luminância relativa WCAG 2.1 em [`config/zenith/core/theme.luau:50-68`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/core/theme.luau#L50-L68):
  - A cor da borda `border = "#bcc0cc"` sobre o fundo `background = "#eff1f5"` apresenta uma razão de contraste de apenas **1.61:1**. A diretriz WCAG 2.1 SC 1.4.11 exige no mínimo **3.0:1** para componentes de interface e divisórias.
  - Em telas IPS/TN ou em ambientes com luz solar direta, as bordas dos cartões e divisórias do menu de configurações ficam praticamente invisíveis no tema claro.
  - Vários acentos nomeados da paleta Latte no modo claro apresentam contraste baixo sobre o fundo: `lavender` (2.81:1), `sapphire` (2.78:1), `green` (2.96:1), `yellow` (2.31:1), `peach` (2.64:1) e `pink` (2.34:1).
- **Página de destino:** `core/theme.luau`.
- **Proposta:**
  Ajustar o tom de `border` no modo claro para `#9ca0b0` (elevando o contraste para 3.1:1, atendendo WCAG AA) e calibrar os tons dos acentos mais claros no modo Latte para variantes com luminância segura quando usados em texto/ícones.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 8.3. Desempenho Percebido: Reavaliação Integral da Janela a Cada Pulso do Store
- **Status:** ⏸️ Backlog futuro (otimização de render da janela; debounce existente agrupa histórico).
- **Evidência:** [`config/zenith/settings/init.luau:75-100`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps2/config/zenith/settings/init.luau#L75-L100).
- **Problema:** A função principal `Settings()` reconstrói toda a hierarquia de nós da janela (sidebar completa, busca, breadcrumbs, rodapé de status, área de conteúdo e a página ativa) a cada alteração no `Store`. Em páginas com muitos controles ou arraste contínuo de sliders (ex.: sliders de geometria da barra ou opacidade), embora o debounce do store agrupe o histórico, a árvore completa de caixas do Luau é descartada e recriada 60 vezes por segundo durante o arraste.
- **Proposta:**
  Aplicar a memoização já utilizada com sucesso na barra (`Widgets.render_memoized`) ou memoizar a sidebar via assinatura de versão (`sidebar_hash`), evitando reconstruir a lista de categorias quando apenas uma chave da página ativa muda.
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

## 9. Backlog Priorizado em Ondas Disjuntas

Backlog normativo composto por **4 ondas sequenciais de 3 tarefas cada**. Dentro de cada onda, os conjuntos de arquivos modificados são **estritamente disjuntos**, viabilizando paralelização total sem conflitos de merge.

```mermaid
flowchart TD
    subgraph O1["Onda 1 — Correções Críticas, Persistência & Geometria"]
        T11["1.1: Declaração canônica das 24 chaves e defaults em config.json"]
        T12["1.2: Responsividade fluida (width 100%) em components.luau"]
        T13["1.3: Saneamento de search_query no Launcher e isolamento ephemeral"]
    end

    subgraph O2["Onda 2 — Hub de Configurações, Prefixos & Busca"]
        T21["2.1: Sincronização de EXTRA_PREFIXES e reset em registry.luau"]
        T22["2.2: Contraste WCAG 2.1 e calibragem light mode em theme.luau"]
        T23["2.3: Descoberta e criação de widgets customizados em custom.luau"]
    end

    subgraph O3["Onda 3 — Prévias Faltantes & Coerência Visual"]
        T31["3.1: Prévia da Central de Notificações em notifications.luau"]
        T32["3.2: Prévia do OSD e piso de segurança em brightness.luau"]
        T33["3.3: Padronização de ordem e seções em power.luau"]
    end

    subgraph O4["Onda 4 — Aprofundamento de Widgets Rasos & Overlays"]
        T41["4.1: Espaço livre (GB) e alerta visual em disk.luau"]
        T42["4.2: Exibição de IP local e qualidade de sinal em network.luau"]
        T43["4.3: Posicionamento adaptativo de dropdowns em core/overlay.luau"]
    end

    O1 --> O2
    O2 --> O3
    O3 --> O4
```

---

### Onda 1 — Correções Críticas, Persistência & Geometria

#### Tarefa 1.1: Declaração canônica das 24 chaves e defaults em `config.json` — ✅ Concluído (`5c1cef5`)
- **Status:** ✅ Concluído no commit `5c1cef5` (testes: `tests/test_r11_config_keys.py`).
- **Objetivo:** Adicionar todas as 24 chaves ausentes mapeadas na Seção 3.1 com seus valores padrão canônicos; corrigir os 3 defaults divergentes (`bar.clock.click_action` = `"popup:toggle:Calendar"`, `launcher.clear_on_close` = `false`, `bar.telemetry.alert_threshold` = `85`).
- **Arquivos:**
  - `config/zenith/config.json`
- **Critério de Aceite:** Um boot limpo sem `storage.json` carrega todos os valores padrão sem recorrer a fallbacks não declarados; `Store.sync_to_config()` promove todas as seções sem perda de chaves.
- **Esforço:** P

#### Tarefa 1.2: Responsividade fluida das seções das configurações — ✅ Concluído (`fcc8fca`)
- **Status:** ✅ Concluído no commit `fcc8fca` (testes: `tests/test_r12_responsive.py`).
- **Objetivo:** Alterar a propriedade `width = 740` em `C.section` de `settings/components.luau` para `width = "100%", max_width = 740`, eliminando o corte horizontal de controles em telas compactas (720px a 900px).
- **Arquivos:**
  - `config/zenith/settings/components.luau`
- **Critério de Aceite:** Em janelas redimensionadas para largura mínima (720px), nenhum controle ultrapassa a borda da janela e o padding lateral é preservado.
- **Esforço:** P

#### Tarefa 1.3: Saneamento de busca volátil no Launcher — ⚠️ Não aplicável
- **Status:** ⚠️ Não aplicável / Descartado de propósito: o engine Rust depende de `search_query` e `selected_index` diretamente no Store para sincronização do foco e execução; renomear para `ephemeral:` quebraria os bindings nativos.
- **Objetivo:** Migrar o fallback de `Store.get("search_query", ...)` e `Store.get("selected_index", ...)` em `overlays/Launcher.luau` para chaves com namespace `ephemeral:launcher.*`, impedindo que buscas inacabadas e índices de seleção persistam no arquivo `storage.json`.
- **Arquivos:**
  - `config/zenith/overlays/Launcher.luau`
- **Critério de Aceite:** Digitar uma busca no Launcher e fechar não polui `$XDG_STATE_HOME/zenith/storage.json` com chaves soltas na raiz de overrides.
- **Esforço:** P

---

### Onda 2 — Hub de Configurações, Prefixos & Busca

#### Tarefa 2.1: Sincronização de `EXTRA_PREFIXES` e expansão de busca em `registry.luau` — ✅ Concluído (`4386b6f`)
- **Status:** ✅ Concluído no commit `4386b6f` (testes: `tests/test_r21_prefixes.py`).
- **Objetivo:** Adicionar prefixos externos em `EXTRA_PREFIXES` para `clipboard`, `power`, `telemetry` e `notifications`; normalizar buscas com hífen (`"wi-fi"`) e adicionar termos essenciais (`"script"`, `"cabo"`, `"headphone"`, `"dormir"`, `"bloqueio"`, `"zoom"`, `"screenshot"`).
- **Arquivos:**
  - `config/zenith/settings/registry.luau`
- **Critério de Aceite:** As páginas Clipboard, Energia e Telemetria acendem o selo colorido na sidebar ao alterar parâmetros de overlay/serviço; "Restaurar página" reseta todas as opções; busca por "wi-fi" encontra a página Rede.
- **Esforço:** P

#### Tarefa 2.2: Calibragem de contraste WCAG 2.1 e tema claro em `theme.luau` — ✅ Concluído (`b5114e3`)
- **Status:** ✅ Concluído no commit `b5114e3` (testes: `tests/test_r13_contrast.py`).
- **Objetivo:** Elevar o contraste da cor `border` do modo claro de `#bcc0cc` (1.61:1) para `#9ca0b0` (≥ 3.0:1) atendendo WCAG 2.1 SC 1.4.11; ajustar acentos mais claros do Catppuccin Latte (`lavender`, `sapphire`, `yellow`, `pink`) para tons com contraste seguro.
- **Arquivos:**
  - `config/zenith/core/theme.luau`
- **Critério de Aceite:** Bordas de cartões e divisórias no modo claro passam na verificação de contraste automatizada (razão ≥ 3.0:1 contra o fundo).
- **Esforço:** P

#### Tarefa 2.3: Descoberta e ponto de entrada para criação de widgets customizados — ✅ Concluído (`74af464`)
- **Status:** ✅ Concluído no commit `74af464` (testes: `tests/test_r22_custom_catalog.py`).
- **Objetivo:** Permitir que `settings/pages/custom.luau` seja exibida como página de catálogo quando nenhuma instância customizada estiver selecionada, exibindo botão direto de criação com templates prontos (clima, cotações, VPN).
- **Arquivos:**
  - `config/zenith/settings/pages/custom.luau`
- **Critério de Aceite:** O usuário consegue criar um widget customizado sem precisar navegar previamente até o quadro de vagas da aba Clusters.
- **Esforço:** M

---

### Onda 3 — Prévias Faltantes & Coerência Visual

#### Tarefa 3.1: Prévia da Central de Notificações — ✅ Concluído (`b3bd7b4`)
- **Status:** ✅ Concluído no commit `b3bd7b4` (testes: `tests/test_r23_notifications_preview.py`).
- **Objetivo:** Incluir `C.overlay_preview("preview_overlay_notifications", "Notifications")` na página `settings/pages/notifications.luau`.
- **Arquivos:**
  - `config/zenith/settings/pages/notifications.luau`
- **Critério de Aceite:** A página Notificações renderiza o cartão visual do painel de notificações com amostras realistas sem abrir uma janela real.
- **Esforço:** P

#### Tarefa 3.2: Prévia de OSD e piso de segurança de brilho — ✅ Concluído (`657eb2b`)
- **Status:** ✅ Concluído no commit `657eb2b` (testes: `tests/test_r31_brightness_power.py`).
- **Objetivo:** Adicionar `C.overlay_preview("preview_overlay_osd", "OSD")` e o controle `bar.brightness.min_brightness` em `settings/pages/brightness.luau` e `bar/brightness.luau`.
- **Arquivos:**
  - `config/zenith/settings/pages/brightness.luau`
  - `config/zenith/bar/brightness.luau`
- **Critério de Aceite:** O usuário visualiza o pop-up de OSD na tela de configuração; o ajuste de brilho pela barra não permite baixar abaixo do piso configurado.
- **Esforço:** P

#### Tarefa 3.3: Padronização de ordem e seções na página de Energia — ✅ Concluído (`657eb2b`)
- **Status:** ✅ Concluído no commit `657eb2b` (testes: `tests/test_r31_brightness_power.py`).
- **Objetivo:** Inverter as seções de `settings/pages/power.luau` para que `"Menu ao clicar"` seja a Seção 1 (com `C.overlay_preview`), uniformizando com todos os demais 7 widgets modais da shell; aplicar Sentence case consistente nos rótulos.
- **Arquivos:**
  - `config/zenith/settings/pages/power.luau`
- **Critério de Aceite:** A estrutura de `power.luau` segue o mesmo layout visual das demais telas modais da barra.
- **Esforço:** P

---

### Onda 4 — Aprofundamento de Widgets Rasos & Overlays

#### Tarefa 4.1: Espaço livre (GB) e alerta visual no widget de Disco — ⚠️ Não aplicável
- **Status:** ⚠️ Não aplicável / Descartado de propósito: a opção `bar.disk.display = "free"` já existia previamente no código (`bar/disk.luau`, `settings/pages/disk.luau`) e em `config.json`.
- **Objetivo:** Adicionar a opção `"free"` no seletor `bar.disk.display` de `bar/disk.luau` e `settings/pages/disk.luau`, permitindo exibir espaço disponível ("X GB livres") com dados do serviço nativo `Services.Disk()`.
- **Arquivos:**
  - `config/zenith/settings/pages/disk.luau`
  - `config/zenith/bar/disk.luau`
- **Critério de Aceite:** O widget de disco exibe o espaço livre em gigabytes conforme a opção escolhida nas configurações.
- **Esforço:** P

#### Tarefa 4.2: Exibição de IP e qualidade de sinal Wi-Fi — ⚠️ Parcial (`8eb2224`)
- **Status:** ⚠️ Parcial no commit `8eb2224` (testes: `tests/test_r32_network_signal.py`): toggle `bar.network.show_signal` implementado e integrado; exibição de IP descartada como "não aplicável" pois `bar.network.label_mode = "ip"` já existia previamente.
- **Objetivo:** Implementar os toggles `bar.network.show_ip` e `bar.network.show_signal` em `bar/network.luau` e na página `settings/pages/network.luau`.
- **Arquivos:**
  - `config/zenith/settings/pages/network.luau`
  - `config/zenith/bar/network.luau`
- **Critério de Aceite:** Habilitar a opção exibe o IP da máquina ou a porcentagem do Wi-Fi na barra ao vivo.
- **Esforço:** P

#### Tarefa 4.3: Posicionamento adaptativo de dropdowns — ✅ Concluído (`0fde648`)
- **Status:** ✅ Concluído no commit `0fde648` (testes: `tests/test_r33_overlay_position.py`): `overlays.position_mode = "auto" | "fixed"`.
- **Objetivo:** Modificar `Overlay.placement` em `core/overlay.luau` para suportar `overlays.position_mode = "auto"`, alinhando os dropdowns à esquerda, centro ou direita conforme a seção do cluster onde o widget de origem estiver posicionado.
- **Arquivos:**
  - `config/zenith/core/overlay.luau`
  - `config/zenith/settings/pages/overlays.luau`
- **Critério de Aceite:** Um widget alocado no cluster esquerdo abre seu dropdown ancorado à esquerda; a página Overlays oferece controle para fixar ou deixar automático.
- **Esforço:** M
