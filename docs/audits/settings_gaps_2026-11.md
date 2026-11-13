# Auditoria de Lacunas do Menu de Configurações (Zenith Shell)

> Status: auditoria histórica (Novembro 2026). Itens resolvidos desde então: controles de UI adicionados para `bar.geometry.padding_vertical`, `bar.brightness.min_brightness` e `bar.network.show_signal`, parâmetros configuráveis para overlays em `overlays.power.*`, `overlays.clipboard.*` e `overlays.media.*`, prévias interativas via `C.preview` e `C.overlay_preview`, e sincronização determinística de configurações com `sync_to_config()`.

> **Documento de Auditoria Técnica, Mapeamento de Gaps e Backlog Normativo**  
> **Repositório:** Zenith-Shell (Wayland / Hyprland Desktop Shell)  
> **Escopo:** Menu de Configurações (`config/zenith/settings/`), Barra de Status (`config/zenith/bar/`), Overlays de Janela (`config/zenith/overlays/`), Core Reativo (`config/zenith/core/`) e Declaração de Defaults (`config/zenith/config.json`).  
> **Data:** Novembro de 2026  
> **Status:** Concluído / Pronto para Execução

---

## 1. Visão Geral & Metodologia

Esta auditoria realizou uma varredura estática e funcional exaustiva sobre a camada Luau e os contratos da Engine Rust v3 do **Zenith-Shell**. O objetivo é identificar **lacunas reais** no menu de configurações pós-migração Clean Slate (*Settings-First*): chaves lidas pelo código sem controle na UI, inconsistências de persistência declarativa em `config.json`, páginas de widgets rasas (com ≤ 1 seção), parâmetros de overlays hardcoded, atritos de UX no hub central e ausência de prévias interativas.

Todos os itens reportados contêm evidências verificadas no código atual (`arquivo:linha`), proposta concreta de controle/chave/default, estimativa de esforço (P: pequeno, M: médio, G: grande) e indicação de dependência da engine Rust.

---

## 2. Chaves Sem Controle nas Configurações

Chaves ativamente lidas no código (`bar/`, `overlays/`, `core/` ou CLI Rust) via `Store.get(...)` ou parsing de configuração que **não possuem nenhum controle editável** em nenhuma página do menu de configurações.

### 2.1. `bar.geometry.padding_vertical` — Espaçamento vertical interno da barra
- **Evidência:** [`config/zenith/bar/init.luau:37`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/bar/init.luau#L37) (`local pad_v = sc(Store.get("bar.geometry.padding_vertical", geom.padding_vertical))`). Declarada em [`config/zenith/config.json:44`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/config.json#L44).
- **Problema:** Na aba "Geometria" de [`settings/pages/bar.luau:183`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/settings/pages/bar.luau#L183) existe o stepper de `bar.geometry.padding_horizontal`, mas o padding vertical foi omitido. O usuário não consegue ajustar o respiro interno superior/inferior da barra pela interface.
- **Página de destino:** `settings/pages/bar.luau` (Aba Geometria › Seção Dimensões da Barra).
- **Proposta:**
  ```luau
  C.stepper("stepper_bar_pad_v", "Padding Vertical (px)", "󰘵", tonumber(Store.get("bar.geometry.padding_vertical", 0)) or 0, 0, 16, 1, { 0, 2, 4, 8 }, function(v: number)
      Store.set("bar.geometry.padding_vertical", v)
  end)
  ```
- **Chave / Default:** `bar.geometry.padding_vertical` = `0`
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 2.2. `bar.styling_scope.asymmetric_left_bg` — Fundo sólido no cluster esquerdo (Preset Assimétrico)
- **Evidência:** [`config/zenith/bar/init.luau:52`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/bar/init.luau#L52) (`local asymmetric_left_bg = Store.get("bar.styling_scope.asymmetric_left_bg", scope.asymmetric_left_bg or false)`). Declarada em [`config/zenith/config.json:62`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/config.json#L62).
- **Problema:** O preset `asymmetric` da barra suporta coloração de fundo opaca/contrastante exclusiva para o cluster esquerdo, mas não há toggle para essa opção na aba "Estilo" de `settings/pages/bar.luau`.
- **Página de destino:** `settings/pages/bar.luau` (Aba Estilo › Seção Superfícies e Fundos).
- **Proposta:**
  ```luau
  C.toggle("toggle_bar_asymmetric_left", "bar.styling_scope.asymmetric_left_bg", false, "󰘵", "Fundo Assimétrico", "Aplica fundo sólido de destaque no cluster esquerdo")
  ```
- **Chave / Default:** `bar.styling_scope.asymmetric_left_bg` = `false`
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 2.3. `bar.styling_scope.autohide` — Ocultação automática do preset cápsula
- **Evidência:** [`config/zenith/bar/init.luau:53`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/bar/init.luau#L53) (`local is_autohide_capsule = shape == "capsule" and (scope.autohide == true or Store.get("bar.styling_scope.autohide", scope.autohide or false) == true)`).
- **Problema:** Presets de formato `capsule` (como `autohide_dock`) verificam a flag scoped de autohide. No menu há apenas `bar.autoHide` geral, gerando inconsistência quando o usuário alterna de formato.
- **Página de destino:** `settings/pages/bar.luau` (Aba Comportamento).
- **Proposta:** Sincronizar ou expor toggle contextual quando o formato selecionado for `capsule`.
- **Chave / Default:** `bar.styling_scope.autohide` = `false`
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 2.4. `services.networkSettings` — Comando do gerenciador de rede avançado
- **Evidência:** [`config/zenith/overlays/Network.luau:110`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Network.luau#L110) (`"cmd:" .. tostring(Store.get("services.networkSettings", "foot -e nmtui"))`).
- **Problema:** O botão "Avançado" do overlay de rede executa esse comando via `Zenith.spawn`, mas o usuário não tem como alterar o emulador de terminal (ex.: de `foot` para `kitty`, `ghostty` ou `alacritty`) ou trocar para interface gráfica (`nm-connection-editor`).
- **Página de destino:** `settings/pages/network.luau` e `settings/pages/system.luau`.
- **Proposta:**
  ```luau
  C.text_field("field_services_network_settings", "services.networkSettings", "foot -e nmtui", "󰤨", "Gerenciador Avançado", "foot -e nmtui")
  ```
- **Chave / Default:** `services.networkSettings` = `"foot -e nmtui"`
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 2.5. `services.bluetoothSettings` — Comando do gerenciador Bluetooth avançado
- **Evidência:** [`config/zenith/overlays/Bluetooth.luau:198`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Bluetooth.luau#L198) (`"cmd:" .. tostring(Store.get("services.bluetoothSettings", "blueman-manager"))`).
- **Problema:** O botão "Avançado" do overlay Bluetooth chama `blueman-manager`. Usuários que utilizam `overskride`, `blueberry` ou `foot -e bluetoothctl` não possuem controle para alterar essa preferência.
- **Página de destino:** `settings/pages/bluetooth.luau` e `settings/pages/system.luau`.
- **Proposta:**
  ```luau
  C.text_field("field_services_bt_settings", "services.bluetoothSettings", "blueman-manager", "󰂯", "Gerenciador Avançado", "blueman-manager")
  ```
- **Chave / Default:** `services.bluetoothSettings` = `"blueman-manager"`
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 2.6. `appearance.fontUI` — Família da fonte tipográfica da UI
- **Evidência:** Declarada em [`config/zenith/config.json:6`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/config.json#L6) (`"fontUI": "JetBrainsMono Nerd Font"`), lida na inicialização do daemon Rust em [`crates/zenith-cli/src/main.rs:220`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/crates/zenith-cli/src/main.rs#L220) e [`crates/zenith-cli/src/main.rs:784`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/crates/zenith-cli/src/main.rs#L784).
- **Problema:** [`settings/pages/appearance.luau`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/settings/pages/appearance.luau) possui sliders para escala tipográfica (`fontSizeScale` e `uiScale`), mas zero controle para inspecionar ou alterar a família da fonte `fontUI`.
- **Página de destino:** `settings/pages/appearance.luau` (Seção Tipografia).
- **Proposta:**
  ```luau
  C.text_field("input_appearance_font_ui", "appearance.fontUI", "JetBrainsMono Nerd Font", "󰛖", "Família da Fonte", "JetBrainsMono Nerd Font")
  ```
- **Chave / Default:** `appearance.fontUI` = `"JetBrainsMono Nerd Font"`
- **Esforço:** P para interface Luau / M para recarga de fonte a quente no renderer sem reiniciar o daemon
- **Precisa de Engine Rust:** Não para gravar no store/config; Sim se desejar hot-reload dinâmico do `FontSystem` de `cosmic-text`.

---

### 2.7. `overlays.media.player_command` ausente na página do Widget Mídia
- **Evidência:** Lida em [`config/zenith/overlays/Media.luau:89`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Media.luau#L89). Existe controle em `settings/pages/overlays.luau:48`, mas em [`settings/pages/media.luau`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/settings/pages/media.luau) essa opção inexiste.
- **Problema:** Quem configura o widget de mídia na barra não encontra na página do widget onde definir qual player abrir (`spotify`, `mpv`, `vlc`).
- **Página de destino:** `settings/pages/media.luau` (Seção Aplicativo de Mídia).
- **Proposta:** Espelhar o campo `overlays.media.player_command` e os chips de players comuns na página do widget.
- **Chave / Default:** `overlays.media.player_command` = `"spotify"`
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 2.8. `search_query` e `selected_index` em `Launcher.luau` sem namespace efêmero
- **Evidência:** [`config/zenith/overlays/Launcher.luau:53, 183, 186`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Launcher.luau#L53).
- **Problema:** Lê e escreve diretamente `Store.get("search_query", "")` e `Store.get("selected_index", 1)` sem o prefixo `ephemeral:`. Se persistido no `storage.json`, polui o arquivo com chaves voláteis e pode distorcer a contagem de overrides modificados.
- **Proposta:** Substituir por `ephemeral:launcher.search_query` e `ephemeral:launcher.selected_index`.
- **Chave / Default:** `ephemeral:launcher.search_query` = `""`, `ephemeral:launcher.selected_index` = `1`
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

## 3. Chaves Órfãs e Descompasso com `config.json`

Investigação de chaves declaradas em `config.json` vs código consumidor, e vice-versa.

### 3.1. Chaves consumidas que NÃO estão declaradas em `config.json`
Em [`crates/zenith-runtime/src/storage.rs`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/crates/zenith-runtime/src/storage.rs), a persistência em duas camadas adota `config.json` como verdade declarativa base. Chaves salvas na UI que não constam em `config.json` não possuem âncora declarativa de restauração de fábrica (`Store.clear()` descarta overrides, mas chaves ausentes de `config.json` perdem seus valores canônicos).

| Chave Consumida | Lida / Editada em | Valor Padrão no Código | Status em `config.json` |
| :--- | :--- | :--- | :--- |
| `launcher.width` | `Launcher.luau:189, 683`, `launcher.luau:14` | `640` | ❌ Ausente |
| `launcher.height` | `Launcher.luau:684`, `launcher.luau:17` | `580` | ❌ Ausente |
| `launcher.max_results` | `Launcher.luau:187`, `launcher.luau:23` | `30` | ❌ Ausente |
| `launcher.item_height` | `Launcher.luau:190`, `launcher.luau:26` | `52` | ❌ Ausente |
| `launcher.view_mode` | `Launcher.luau:191`, `launcher.luau:29` | `"list"` | ❌ Ausente |
| `launcher.sort_mode` | `Launcher.luau:192`, `launcher.luau:33` | `"frequent"` | ❌ Ausente |
| `launcher.show_categories` | `Launcher.luau:193`, `launcher.luau:38` | `true` | ❌ Ausente |
| `launcher.enable_cmd_mode` | `Launcher.luau:194`, `launcher.luau:39` | `true` | ❌ Ausente |
| `notifications.daemon` | `notifications.luau:25`, `bar/notifications.luau:23` | `false` | ❌ Ausente em `notifications` |
| `services.networkSettings` | `overlays/Network.luau:110` | `"foot -e nmtui"` | ❌ Ausente em `services` |
| `services.bluetoothSettings` | `overlays/Bluetooth.luau:198` | `"blueman-manager"` | ❌ Ausente em `services` |

- **Proposta:** Adicionar as chaves acima em [`config/zenith/config.json`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/config.json) com seus valores padrão recomendados, garantindo consistência total do snapshot declarativo.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 3.2. Redundância de `bar.<id>.position` e `bar.<id>.slot` em `config.json`
- **Evidência:** Todas as 19 seções de widgets em `config.json` declaram chaves fixas `"position"` e `"slot"` (ex.: `bar.workspaces.position = "left"`, `bar.workspaces.slot = 1`).
- **Análise:** O módulo [`config/zenith/bar/widgets.luau:35-53`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/bar/widgets.luau#L35-L53) já declara `default_position` e `default_slot` na tabela estática `Registry.list`. O leitor [`bar/widgets.luau:170-171`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/bar/widgets.luau#L170-L171) faz fallback para `def.default_position` e `def.default_slot`.
- **Impacto:** Embora sejam lidas dinamicamente (não sendo órfãs mortas), a presença de 38 chaves fixas em `config.json` polui o arquivo com dados que já são o default canônico do código. Caso o usuário queira reposicionar um widget via drag-and-drop, o override em `storage.json` já cuida disso.
- **Proposta:** Manter como está por compatibilidade com `sync_to_config`, mas documentar que `widgets.luau` é a autoridade de default para novas instâncias.
- **Esforço:** N/A (documentação)
- **Precisa de Engine Rust:** Não

---

## 4. Páginas Rasas de Widgets (≤ 1 Seção de Opções)

Identificação de páginas de configuração com apenas 1 seção de opções ou opções mínimas, comparando com o que pares do ecossistema Wayland (Waybar, Quickshell, Caelestia) oferecem e que já é **100% suportado pela Engine Rust** via `zenith.d.luau`.

### 4.1. `settings/pages/bluetooth.luau` (1 seção, 2 toggles)
- **Estado atual:** Apenas `bar.bluetooth.show_device` e `bar.bluetooth.hide_when_off`.
- **Capacidades em `zenith.d.luau:527`:** `Zenith.Services.Bluetooth()` retorna `devices: { { mac, name, connected, battery } }`.
- **Lacunas em relação aos pares:**
  1. *Exibição de Bateria:* Dispositivos Bluetooth conectados (ex.: fones de ouvido) reportam nível de bateria via BlueZ, mas a barra só exibe o nome.
  2. *Formato do Rótulo:* Alternar entre apenas ícone, nome resumido, ou nome + bateria (`bar.bluetooth.format = "icon" | "name" | "name_battery"`).
  3. *Comando Avançado:* Configurar `services.bluetoothSettings` na própria página.
  4. *Ocultar quando Desconectado:* Opção de manter rádio ligado mas sumir da barra se não houver dispositivo pareado em uso (`bar.bluetooth.hide_disconnected`).
- **Proposta Concreta:**
  - Adicionar Seção "Formato e Bateria" com chips para `bar.bluetooth.format` (`"icon"`, `"name"`, `"name_battery"`), default `"name"`.
  - Toggle `bar.bluetooth.show_battery` (default `true`).
  - Campo de texto `services.bluetoothSettings` (default `"blueman-manager"`).
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

### 4.2. `settings/pages/caffeine.luau` (1 seção, 1 toggle)
- **Estado atual:** Apenas `bar.caffeine.show_label` ("Rótulo de Estado").
- **Capacidades:** `zwp_idle_inhibit_manager_v1` ativo no daemon; `Zenith.Services.Timer` permite contagem regressiva em Luau.
- **Lacunas em relação aos pares:**
  1. *Temporizador Automático (Timer):* Desativar a inibição após intervalo determinado (15 min, 30 min, 1 hora, 2 horas, infinito) para evitar descarregar bateria por esquecimento.
  2. *Estilo de Ícone:* Escolher entre xícara de café (`󰅶` / `󰅶`), olho desperto (`󰈈` / `󰈉`), ou lua (`󰖔` / `󰖨`).
  3. *Notificação de Ativação:* Disparar notificação na tela ao alternar o inibidor (`bar.caffeine.notify`).
- **Proposta Concreta:**
  - Seção "Temporizador": `C.chips("chip_caffeine_timer_", "bar.caffeine.timer_minutes", 0, { { value = 0, label = "Infinito" }, { value = 15, label = "15 min" }, { value = 30, label = "30 min" }, { value = 60, label = "1 hora" }, { value = 120, label = "2 horas" } })`.
  - Seção "Estilo do Ícone": chips com as variantes visuais.
  - Toggle `bar.caffeine.notify` (default `false`).
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

### 4.3. `settings/pages/clipboard.luau` (1 seção, 1 toggle)
- **Estado atual:** Apenas `bar.clipboard.show_count` ("Contagem").
- **Capacidades:** `zenith-cliphist`, `Zenith.Services.ClipboardHistory`, overlay `Clipboard.luau`.
- **Lacunas em relação aos pares:**
  1. *Limite de Itens no Menu:* Hoje fixado em 8 em [`Clipboard.luau:50`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Clipboard.luau#L50). Usuários com monitores grandes querem ver 10 a 20 itens.
  2. *Largura da Janela do Histórico:* Fixada em 400px em [`Clipboard.luau:96`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Clipboard.luau#L96).
  3. *Truncamento de Caracteres por Item:* Limitar texto de cada linha para evitar quebras visuais (`bar.clipboard.max_chars`).
  4. *Ação de Limpeza:* Botão para expurgar histórico do cliphist com confirmação de 2 cliques.
- **Proposta Concreta:**
  - Seção "Janela e Histórico": stepper para `overlays.clipboard.max_items` (min 5, max 25, default 8).
  - Stepper para `overlays.clipboard.width` (min 320, max 600, default 400).
  - Seção "Gerenciamento": botão de limpar histórico (`clipboard:wipe`).
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

### 4.4. `settings/pages/keyboard.luau` (1 seção, 3 toggles)
- **Estado atual:** `bar.keyboard.show_icon`, `bar.keyboard.uppercase`, `bar.keyboard.show_name`.
- **Capacidades em `zenith.d.luau:491`:** Hyprland IPC `input:kb_layout`, layouts múltiplos configurados.
- **Lacunas em relação aos pares:**
  1. *Formato de Exibição:* Alternar entre sigla ISO de 2 letras ("BR", "US"), código do layout ("br", "us"), nome completo ("Português (Brasil)") ou emoji de bandeira (`"short" | "code" | "full" | "flag"`).
  2. *Apelidos Customizados (Aliases):* Tabela de substituição para quem tem layouts exóticos (ex.: "us(intl)" -> "US-INTL", "dvorak" -> "DV").
- **Proposta Concreta:**
  - Seção "Formato do Rótulo": chips para `bar.keyboard.format` (`"iso"` [BR], `"code"` [br], `"name"` [Português], `"flag"` [🇧🇷]), default `"iso"`.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 4.5. `settings/pages/power.luau` (1 seção, 1 toggle)
- **Estado atual:** Apenas `bar.power.show_profile` ("Perfil de Energia").
- **Capacidades:** `Power.luau` controla bloqueio, suspensão, hibernação, reboot e poweroff.
- **Lacunas em relação aos pares:**
  1. *Descompasso de Configuração:* As opções de energia estão divididas — `overlays.power.confirm` e `overlays.power.lock_command` estão na página `overlays.luau`, enquanto `bar.power.show_profile` está em `power.luau`.
  2. *Ações Visíveis:* Permitir ao usuário habilitar/desabilitar quais botões aparecem no menu de energia (ex.: ocultar "Suspender" em desktops sem suporte a S3 sleep, ou adicionar "Encerrar Sessão / Logout" do Hyprland via `hyprctl dispatch exit`).
  3. *Timeout de Confirmação:* O tempo para o segundo clique de confirmação de desligar/reiniciar é fixado em 5 segundos no código (`Power.luau:38`).
- **Proposta Concreta:**
  - Trazer as configurações do overlay de energia para dentro da página `power.luau` (mantendo espelhamento em `overlays.luau`).
  - Adicionar toggles para ações individuais: `overlays.power.show_lock`, `overlays.power.show_suspend`, `overlays.power.show_reboot`, `overlays.power.show_poweroff`, `overlays.power.show_logout`.
  - Stepper para timeout de confirmação `overlays.power.confirm_timeout_s` (3s a 10s, default 5s).
- **Esforço:** M
- **Precisa de Engine Rust:** Não

---

### 4.6. `settings/pages/recorder.luau` (1 seção, 2 toggles)
- **Estado atual:** `bar.recorder.show_label`, `bar.recorder.show_duration`.
- **Capacidades:** `wf-recorder` integrado via daemon.
- **Lacunas em relação aos pares:**
  1. *Gravação de Áudio:* Flag para incluir áudio do microfone ou da saída do desktop (`bar.recorder.audio = true/false`).
  2. *Diretório de Gravação:* Onde salvar os arquivos de vídeo (`bar.recorder.directory = "~/Videos/Recordings"`).
  3. *Modo de Captura:* Tela inteira vs seleção de área com `slurp` (`bar.recorder.mode = "screen" | "region"`).
  4. *Taxa de Quadros (FPS):* 30 fps vs 60 fps (`bar.recorder.fps`).
- **Proposta Concreta:**
  - Seção "Opções de Captura": toggle `bar.recorder.audio` (default `false`), chips `bar.recorder.mode` (`"screen"`, `"region"`), chips `bar.recorder.fps` (`30`, `60`).
  - Campo de texto para `bar.recorder.directory` (default `"~/Videos"`).
- **Esforço:** M
- **Precisa de Engine Rust:** Sim (se o backend de gravação estiver embutido no crate `zenith-services`) / Não se o script Luau invocar `Zenith.spawn("wf-recorder ...")`.

---

### 4.7. `settings/pages/shortcuts.luau` (1 seção estática, 0 controles)
- **Estado atual:** Apenas uma tabela estática listando os atalhos fixos do sistema. Zero interatividade.
- **Lacunas:** Não possui campo de busca rápida de teclas, filtro por aplicativo/contexto, nem indicação de como customizar os keybinds globais do Hyprland.
- **Proposta Concreta:**
  - Adicionar campo de busca rápida (`ephemeral:shortcuts.search`) para filtrar a lista de atalhos em tempo real.
  - Adicionar botão para abrir o arquivo de configuração de atalhos do usuário (`cmd:xdg-open ~/.config/hypr/hyprland.conf` ou editor padrão).
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### 4.8. Páginas com 2 Seções Fracas (`brightness`, `tray`, `network`)
- **`brightness.luau` (2 controles):** Falta suporte a controle de brilho de teclado (`bar.brightness.device = "screen" | "kbd"`) e notificação OSD ao girar o scroll da barra (`bar.brightness.show_osd`).
- **`tray.luau` (2 controles):** Falta espaçamento interno entre ícones da bandeja (`bar.tray.gap`, default 4px) e suporte a lista de ícones ocultos / blacklist.
- **`network.luau` (2 controles):** Falta toggle para exibir endereço IP local na barra (`bar.network.show_ip`), toggle para taxa de transferência de dados (`bar.network.show_speed`), e campo de comando do gerenciador (`services.networkSettings`).

---

## 5. Overlays Sem Configuração (Parâmetros Hardcoded)

Inventário de dimensões, limites de itens e timeouts gravados em código fixo dentro de `config/zenith/overlays/` que merecem parametrização na página `settings/pages/overlays.luau` ou nas páginas dedicadas dos widgets.

| Overlay | Parâmetro Hardcoded | Linha de Evidência | Valor Atual | Impacto UX | Proposta (Chave / Controle) |
| :--- | :--- | :--- | :---: | :--- | :--- |
| **Audio** | Largura | [`Audio.luau:101`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Audio.luau#L101) | `360` px | Nomes longos de sinks PipeWire truncam | `overlays.audio.width` (slider 300–480) |
| **Audio** | Lado de ancoragem | [`Audio.luau:101`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Audio.luau#L101) | `"right"` | Se o widget volume estiver no centro/esquerda, abre no lado oposto | `overlays.audio.side` (`"auto" \| "left" \| "center" \| "right"`) |
| **Battery** | Largura | [`Battery.luau:132, 271`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Battery.luau#L132) | `340` px | Fixo | `overlays.battery.width` (300–400) |
| **Bluetooth** | Largura | [`Bluetooth.luau:344`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Bluetooth.luau#L344) | `360` px | Fixo | `overlays.bluetooth.width` (320–440) |
| **Calendar** | Largura | [`Calendar.luau:174`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Calendar.luau#L174) | `300` px | Fixo | `overlays.calendar.width` (280–380) |
| **Clipboard** | Largura | [`Clipboard.luau:96`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Clipboard.luau#L96) | `400` px | Snippets de código não cabem | `overlays.clipboard.width` (340–600) |
| **Clipboard** | Limite de itens | [`Clipboard.luau:50`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Clipboard.luau#L50) | `8` itens | Lista curta força uso de busca | `overlays.clipboard.max_items` (stepper 5–25) |
| **Media** | Largura | [`Media.luau:177`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Media.luau#L177) | `360` px | Títulos longos sofrem truncamento precoce | `overlays.media.width` (320–480) |
| **Media** | Lado de ancoragem | [`Media.luau:177`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Media.luau#L177) | `"center"` | Desalinhado quando mídia está à direita | `overlays.media.side` (`"auto" \| "left" \| "center" \| "right"`) |
| **Network** | Largura | [`Network.luau:194`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Network.luau#L194) | `360` px | SSIDs longos colidem com botão de senha | `overlays.network.width` (320–460) |
| **Network** | Redes visíveis | [`Network.luau:175`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Network.luau#L175) | `6` redes | Em ambientes densos, corta redes salvas | `overlays.network.max_networks` (stepper 4–15) |
| **Notifications** | Largura | [`Notifications.luau:111`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Notifications.luau#L111) | `380` px | Mensagens de erro truncam | `overlays.notifications.width` (340–500) |
| **Notifications** | Limite histórico | [`Notifications.luau:103`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Notifications.luau#L103) | `6` itens | Não permite rolagem longa | `overlays.notifications.max_items` (stepper 4–20) |
| **OSD** | Largura | [`OSD.luau:45`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/OSD.luau#L45) | `280` px | Fixo | `overlays.osd.width` (stepper 240–360) |
| **Power** | Timeout confirmação | [`Power.luau:38`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Power.luau#L38) | `5` seg | 5s pode ser rápido demais para alguns usuários | `overlays.power.confirm_timeout_s` (stepper 3–15) |
| **Toast** | Largura | [`Toast.luau:83`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/overlays/Toast.luau#L83) | `360` px | Fixo | `notifications.toast_width` (stepper 300–480) |
| **Overlay Base** | Gap da barra | [`core/overlay.luau:25`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/core/overlay.luau#L25) | `6` px | Fixo no cálculo de `bar_offset` | `overlays.geometry.gap` (stepper 0–24) |
| **Overlay Base** | Margem lateral | [`core/overlay.luau:33`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/core/overlay.luau#L33) | `12` px | Fixo `margin[side] = 12` | `overlays.geometry.margin_side` (stepper 4–32) |

- **Resumo:** A parametrização das larguras e limites de listas nos overlays não exige nenhuma modificação na engine Rust — é 100% realizável via `Store.get("overlays.<nome>.*", default)` dentro dos módulos Luau.

---

## 6. UX do Hub de Configurações

Auditoria de acessibilidade, busca, teclado, selos de modificação e consistência da central.

### 6.1. Busca Rasa (Metadados vs Conteúdo)
- **Evidência:** [`config/zenith/settings/registry.luau:138-149`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/settings/registry.luau#L138-L149) (`Registry.matches`).
- **Problema:** A busca pesquisa estritamente `label`, `id`, `breadcrumb` e a string fixa `keywords` da categoria. Ela **não busca os controles, títulos de seções, rótulos de toggles ou nomes de chaves dentro das páginas**.
- **Termos ausentes que falham na busca hoje:**
  - Buscar `"wifi"`, `"ip"` ou `"senha"` -> Encontra rede, mas buscar `"ssid"` ou `"nmtui"` falha.
  - Buscar `"fonte"` ou `"tipografia"` -> Falha em encontrar Aparência (keywords só têm "destaque fonte escuro claro").
  - Buscar `"wallpaper"` ou `"matugen"` -> Encontra se digitar matugen, mas "papel de parede" falha.
  - Buscar `"bateria"` -> Falha se digitar `"limite"`, `"alerta"`, `"saúde"` ou `"health"`.
  - Buscar `"brilho"` -> Falha se digitar `"scroll"`, `"passo"` ou `"backlight"`.
  - Buscar `"bluetooth"` -> Falha se digitar `"fone"`, `"headset"` ou `"bateria"`.
  - Buscar `"audio"` ou `"volume"` -> Falha se digitar `"microfone"`, `"mute"`, `"passo"` ou `"150%"`.
  - Buscar `"dock"` -> Falha se digitar `"barra de tarefas"`, `"tamanho"` ou `"ícones"`.
  - Buscar `"launcher"` -> Falha se digitar `"super"`, `"janela"`, `"dimensão"` ou `"frequente"`.
  - Buscar `"energia"` -> Falha se digitar `"suspender"`, `"bloquear"`, `"desligar"` ou `"lock"`.
  - Buscar `"sistema"` -> Falha se digitar `"perfil"`, `"exportar"`, `"limpar"` ou `"storage"`.
- **Proposta:**
  1. Enriquecer exaustivamente o campo `keywords` em `Registry.general` e `bar/widgets.luau` com todos os termos sinônimos e nomes de controles.
  2. Implementar suporte a busca por sub-tópicos (onde clicar no resultado de busca navega para a página e rola até a seção correspondente).

---

### 6.2. Navegação por Teclado na Busca & Abas
- **Evidências:** [`config/zenith/settings/init.luau:58-79`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/settings/init.luau#L58-L79) (`Keys.on("settings")`).
- **Problemas Identificados:**
  1. *Foco na Busca:* Ao digitar no campo de busca (`settings_search_input`), pressionar `Enter` ou tecla `Down` não seleciona nem foca o primeiro resultado da lista. O usuário é obrigado a tirar a mão do teclado e usar o mouse.
  2. *Navegação entre Abas:* Em páginas ricas com abas (como `bar.luau`, com as abas "Formatos", "Geometria", "Clusters", "Comportamento"), não há atalho para alternar entre elas (ex.: `Alt+1..4` ou `Ctrl+Tab`).
  3. *Acessibilidade do Drag Board:* O quadro de alocação de clusters (`C.drag_board`) depende de arrastar com o mouse ou clicar em pequenas setas; não há modo teclado para mover widgets entre seções.

---

### 6.3. Selo "Modificado" e Granularidade de Restauração
- **Evidências:** [`settings/init.luau:152`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/settings/init.luau#L152) e [`core/store.luau:387`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/core/store.luau#L387).
- **Problemas Identificados:**
  1. *Ausência de Indicação no Controle:* O selo amarelo aparece na sidebar indicando que a página possui 3 modificações, e o cabeçalho mostra "Restaurar página (3)". Porém, **dentro da página não há nenhum marcador visual** mostrando quais dos 15 controles foram alterados em relação ao `config.json`. O usuário não sabe qual valor é o de fábrica e qual foi customizado.
  2. *Conflito de Prefixos em `system.luau`:* A página Sistema registra `prefixes = { "services" }`. Se o usuário alterar `services.weatherCity` na página de Clima, tanto a página Clima quanto a página Sistema exibem o selo de modificadas e o botão de restaurar.
  3. *Widgets Customizados Impossibilitados de Reset:* Widgets personalizados (`custom_%d`) têm `prefixes = {}` em `registry.luau:79`. Isso evita apagar o comando acidentalmente, mas impede o usuário de restaurar apenas o intervalo ou os limites de caracteres para os padrões.

---

### 6.4. Estados Vazios & Ações Diretas
- **`custom.luau` sem widgets criados:** Se o usuário navegar para a página genérica de Custom sem instâncias ativas, recebe um texto passivo: `"Crie um em Barra › Clusters › Novo widget personalizado."` sem nenhum botão interativo.
  - *Proposta:* Exibir botão de ação primária: `"Criar Widget Personalizado Agora"`, que já chama `Widgets.add_custom()` e abre a configuração da nova instância na hora.
- **Busca sem resultados:** Apenas o texto `"Nada encontrado para '...'"` em [`settings/init.luau:178`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/settings/init.luau#L178).
  - *Proposta:* Adicionar ícone de lupa vazia, dicas de busca populares e botão de limpar busca (`"Limpar busca"`).

---

### 6.5. Consistência Textual (PT-BR, Maiúsculas e Hints)
- **Title Case vs Sentence Case:** Há mistura evidente entre controles:
  - Em `settings/pages/bluetooth.luau`: `"Nome do Dispositivo"`, `"Ocultar Desligado"` (Title Case).
  - Em `settings/pages/dock.luau`: `"Mostrar dock"`, `"Ocultar automaticamente"`, `"Ampliar sob o cursor"` (Sentence Case).
  - Em `settings/pages/power.luau`: `"Perfil de Energia"` (Title Case).
  - Em `settings/pages/battery.luau`: `"Alerta Bateria Baixa"`, `"Ocultar se Cheia"` (Title Case).
  - *Padrão do Design System:* A documentação normativa e os componentes recomendam **Sentence case** para rótulos em português (ex.: `"Nome do dispositivo"`, `"Ocultar desligado"`, `"Alerta de bateria baixa"`).
- **Tradução de Nomes de Teclas em `shortcuts.luau`:** Mistura de inglês e português: `"Left / PageUp"`, `"Espaço / p"`, `"Esc"`. Deve ser mantida a convenção das teclas de hardware, mas padronizada na legenda.

---

## 7. Prévias de Componentes & Overlays Ausentes

Análise de páginas que deveriam exibir `C.preview` (widget) ou `C.overlay_preview` (janela de overlay) e não o fazem.

### 7.1. Overlays que NÃO registram prévia em `Overlay.register`
Em [`core/overlay.luau:54`](file:///home/lucas/.local/state/agy-delegate/worktrees/settings-gaps/config/zenith/core/overlay.luau#L54), overlays devem chamar `Overlay.register(nome, construtor)` para ficarem disponíveis ao componente `C.overlay_preview`.
- **`overlays/Launcher.luau`:** Não chama `Overlay.register("Launcher", ...)`. Por conta disso, a página `settings/pages/launcher.luau` não possui prévia da janela do Launcher.
- **`overlays/Dock.luau`:** Não chama `Overlay.register("Dock", ...)`. A página `settings/pages/dock.luau` não possui prévia visual do dock.

---

### 7.2. Páginas de Configuração que não exibem prévia de seus Overlays
Diversos widgets da barra abrem overlays ao clicar, mas suas páginas dedicadas de configuração mostram apenas a prévia da barra (`C.preview`), omitindo a prévia da janela do overlay que é o elemento mais complexo e visual:

| Página de Configuração | Prévia do Widget (`C.preview`) | Prévia do Overlay (`C.overlay_preview`) | Overlay Correspondente | Ação Necessária |
| :--- | :---: | :---: | :--- | :--- |
| **Volume** (`volume.luau`) | ✅ Sim | ❌ **Ausente** | `Audio` | Inserir `C.overlay_preview("preview_audio", "Audio")` |
| **Bateria** (`battery.luau`) | ✅ Sim | ❌ **Ausente** | `Battery` | Inserir `C.overlay_preview("preview_battery", "Battery")` |
| **Bluetooth** (`bluetooth.luau`) | ✅ Sim | ❌ **Ausente** | `Bluetooth` | Inserir `C.overlay_preview("preview_bluetooth", "Bluetooth")` |
| **Clipboard** (`clipboard.luau`) | ✅ Sim | ❌ **Ausente** | `Clipboard` | Inserir `C.overlay_preview("preview_clipboard", "Clipboard")` |
| **Rede** (`network.luau`) | ✅ Sim | ❌ **Ausente** | `Network` | Inserir `C.overlay_preview("preview_network", "Network")` |
| **Notificações** (`notifications.luau`) | ✅ Sim | ❌ **Ausente** | `Notifications` | Inserir `C.overlay_preview("preview_notifs", "Notifications")` |
| **Mídia** (`media.luau`) | ✅ Sim | ❌ **Ausente** | `Media` | Inserir `C.overlay_preview("preview_media", "Media")` |
| **Energia** (`power.luau`) | ✅ Sim | ❌ **Ausente** | `Power` | Inserir `C.overlay_preview("preview_power", "Power")` |
| **Hora e Data** (`clock.luau`) | ✅ Sim | ❌ **Ausente** | `Calendar` | Inserir `C.overlay_preview("preview_calendar", "Calendar")` |
| **Launcher** (`launcher.luau`) | N/A | ❌ **Ausente** | `Launcher` | Registrar em `Overlay.register` e inserir prévia |
| **Dock** (`dock.luau`) | N/A | ❌ **Ausente** | `Dock` | Registrar em `Overlay.register` e inserir prévia |

---

## 8. Backlog Priorizado em Ondas Disjuntas

Backlog estruturado em **4 ondas de implementação**. Dentro de cada onda, as 3 tarefas possuem **escopos de arquivos rigorosamente DISJUNTOS**, viabilizando execução paralela por workers isolados sem risco de merge conflicts.

```mermaid
flowchart TD
    subgraph Onda1["Onda 1: Chaves Estruturais, Defaults e Overlays Base"]
        T11["T1.1: Bar Geometry Vertical & Styling Scope\n(bar.luau, config.json)"]
        T12["T1.2: Appearance FontUI & Launcher Defaults\n(appearance.luau, launcher.luau)"]
        T13["T1.3: Overlay Base Gap/Margin & Saneamento Efêmero\n(overlay.luau, Launcher.luau)"]
    end

    subgraph Onda2["Onda 2: Aprofundamento de Widgets - Grupo A"]
        T21["T2.1: Bluetooth com Bateria & Formatos\n(bluetooth.luau, bar/bluetooth.luau)"]
        T22["T2.2: Caffeine com Timer & Estilos de Ícone\n(caffeine.luau, bar/caffeine.luau)"]
        T23["T2.3: Clipboard com Limites, Largura & Wipe\n(clipboard.luau, overlays/Clipboard.luau)"]
    end

    subgraph Onda3["Onda 3: Aprofundamento de Widgets - Grupo B"]
        T31["T3.1: Power com Ações Customizáveis & Timeout\n(power.luau, overlays/Power.luau)"]
        T32["T3.2: Recorder com Áudio, FPS & Diretório\n(recorder.luau, bar/recorder.luau)"]
        T33["T3.3: Keyboard com Formatos & Apelidos\n(keyboard.luau, bar/keyboard.luau)"]
    end

    subgraph Onda4["Onda 4: UX do Hub, Busca & Prévias de Overlays"]
        T41["T4.1: Expansão de Keywords & Busca por Enter\n(registry.luau, init.luau)"]
        T42["T4.2: Registro de Preview do Dock & Launcher\n(overlays/Dock.luau, pages/dock.luau)"]
        T43["T4.3: Prévias dos Overlays nas Páginas de Widgets\n(volume.luau, network.luau, media.luau)"]
    end

    Onda1 --> Onda2
    Onda2 --> Onda3
    Onda3 --> Onda4
```

---

### Onda 1 — Chaves Estruturais, Defaults Declarativos & Overlays Base

#### Tarefa 1.1: Suporte a `padding_vertical` e opções de estilo na barra — ✅ Concluído (`e185601`)
- **Status:** ✅ Concluído no commit `e185601` (testes: `tests/test_s11_bar_style.py`).
- **Objetivo:** Adicionar stepper de padding vertical na aba Geometria e toggles de `asymmetric_left_bg` e `autohide` de cápsula na aba Estilo/Comportamento da barra; sincronizar chaves em `config.json`.
- **Arquivos:**
  - `config/zenith/settings/pages/bar.luau`
  - `config/zenith/config.json`
- **Critério de Aceite:** `padding_vertical` ajustável entre 0 e 16px via stepper; presets assimétricos respondem a `asymmetric_left_bg`; `just gate` passa com 0 erros.
- **Esforço:** P

#### Tarefa 1.2: Controle de `appearance.fontUI` e consolidação declarativa do Launcher — ✅ Concluído (`1971e31`)
- **Status:** ✅ Concluído no commit `1971e31` com defaults em `e185601` (testes: `tests/test_s12_font_launcher.py`).
- **Objetivo:** Adicionar campo de texto `appearance.fontUI` na página de Aparência; incluir todas as 8 chaves consumidas pelo Launcher (`launcher.width`, `launcher.height`, etc.) com seus defaults canônicos em `config.json`.
- **Arquivos:**
  - `config/zenith/settings/pages/appearance.luau`
  - `config/zenith/settings/pages/launcher.luau`
- **Critério de Aceite:** `fontUI` visível e editável em Aparência; reset de defaults do Launcher restaura exatamente os valores canônicos.
- **Esforço:** P

#### Tarefa 1.3: Parametrização de Gap/Margem base em `core/overlay` e saneamento efêmero — ⚠️ Parcial (`1971e31`)
- **Status:** ⚠️ Parcial no commit `1971e31` (testes: `tests/test_s13_overlay_geometry.py`). Gap e margem lateral parametrizados via `overlays.geometry.gap` e `overlays.geometry.margin_side` com steppers em `settings/pages/overlays.luau`. O saneamento efêmero de `search_query` e `selected_index` em `Launcher.luau` foi retido intencionalmente sem prefixo `ephemeral:` para manter compatibilidade com a manipulação direta do engine Rust (`zenith-runtime` e `zenith-wayland`).
- **Objetivo:** Substituir constantes fixas em `core/overlay.luau` (`gap = 6`, `margin_side = 12`) por leitura de `overlays.geometry.gap` e `overlays.geometry.margin_side`; converter `search_query` e `selected_index` em `Launcher.luau` para namespace `ephemeral:`.
- **Arquivos:**
  - `config/zenith/core/overlay.luau`
  - `config/zenith/overlays/Launcher.luau`
- **Critério de Aceite:** Overlays respeitam gap e margem configuráveis; Launcher não polui mais storage com chaves voláteis.
- **Esforço:** P

---

### Onda 2 — Aprofundamento de Widgets (Grupo A)

#### Tarefa 2.1: Enriquecimento do Widget Bluetooth e suporte a bateria de dispositivos — ✅ Concluído (`f9cc1a4`)
- **Status:** ✅ Concluído no commit `f9cc1a4` (testes: `tests/test_s21_bluetooth.py`).
- **Objetivo:** Implementar exibição de porcentagem de bateria de fones/periféricos na barra; adicionar seletor de formato do rótulo (`bar.bluetooth.format`: ícone, nome, nome+bateria) e campo de comando avançado `services.bluetoothSettings` na página de configurações.
- **Arquivos:**
  - `config/zenith/settings/pages/bluetooth.luau`
  - `config/zenith/bar/bluetooth.luau`
- **Critério de Aceite:** Widget Bluetooth exibe bateria de dispositivos conectados quando habilitado; comando avançado customizável pela interface; `test_bar_widgets.py` passa.
- **Esforço:** M

#### Tarefa 2.2: Temporizador automático e estilos de ícone para Cafeína — ✅ Concluído (`a9fba0b`)
- **Status:** ✅ Concluído no commit `a9fba0b` (testes: `tests/test_s22_caffeine.py`).
- **Objetivo:** Adicionar timer em Luau para desativação automática da cafeína após X minutos (15, 30, 60, 120 ou infinito) com cancelamento ao desativar manualmente; seletor de estilo de ícone e toggle de notificação.
- **Arquivos:**
  - `config/zenith/settings/pages/caffeine.luau`
  - `config/zenith/bar/caffeine.luau`
- **Critério de Aceite:** Ao atingir o tempo limite, cafeína desliga e notifica o usuário; opções de ícone refletem na barra.
- **Esforço:** M

#### Tarefa 2.3: Parametrização de limites, largura e limpeza do Clipboard — ✅ Concluído (`dc7ce39`)
- **Status:** ✅ Concluído no commit `dc7ce39` (testes: `tests/test_s23_clipboard.py`).
- **Objetivo:** Tornar configuráveis o limite de itens visíveis (`overlays.clipboard.max_items`, default 8) e a largura do overlay (`overlays.clipboard.width`, default 400); adicionar botão de expurgo com confirmação em `settings/pages/clipboard.luau`.
- **Arquivos:**
  - `config/zenith/settings/pages/clipboard.luau`
  - `config/zenith/overlays/Clipboard.luau`
- **Critério de Aceite:** Janela de clipboard adapta altura e largura conforme as opções salvas; ação de wipe limpa cliphist com segurança.
- **Esforço:** M

---

### Onda 3 — Aprofundamento de Widgets (Grupo B)

#### Tarefa 3.1: Menu de Energia configurável e timeout ajustável — ✅ Concluído (`7676b83`)
- **Status:** ✅ Concluído no commit `7676b83` (testes: `tests/test_s31_power.py`).
- **Objetivo:** Permitir ao usuário habilitar/desabilitar botões específicos no menu de energia (`overlays.power.show_*`); adicionar suporte a botão de Logout do Hyprland; stepper de timeout da confirmação armada (3s–15s); espelhar `lock_command` e `confirm` na página `power.luau`.
- **Arquivos:**
  - `config/zenith/settings/pages/power.luau`
  - `config/zenith/overlays/Power.luau`
- **Critério de Aceite:** Botões desmarcados não são renderizados no menu de energia; timeout obedece ao valor configurado; teste de overlay passa.
- **Esforço:** M

#### Tarefa 3.2: Opções de gravação no Gravador de Tela — ✅ Concluído (`e185e6e`)
- **Status:** ✅ Concluído no commit `e185e6e` (testes: `tests/test_s32_recorder.py`).
- **Objetivo:** Adicionar toggle para inclusão de áudio (`bar.recorder.audio`), chips de FPS (30/60), chips de modo (tela cheia / recorte slurp) e campo de texto de diretório destino em `settings/pages/recorder.luau` e `bar/recorder.luau`.
- **Arquivos:**
  - `config/zenith/settings/pages/recorder.luau`
  - `config/zenith/bar/recorder.luau`
- **Critério de Aceite:** Linha de comando montada para `wf-recorder` reflete flags de áudio e framerate escolhidas.
- **Esforço:** M

#### Tarefa 3.3: Formatos de layout e apelidos customizados no Teclado — ✅ Concluído (`5401508`)
- **Status:** ✅ Concluído no commit `5401508` (testes: `tests/test_s33_keyboard.py`).
- **Objetivo:** Adicionar seletor de formato do rótulo (`bar.keyboard.format`: sigla ISO maiúscula, código xkb, nome completo ou emoji de bandeira); suporte a apelidos customizados em `bar/keyboard.luau`.
- **Arquivos:**
  - `config/zenith/settings/pages/keyboard.luau`
  - `config/zenith/bar/keyboard.luau`
- **Critério de Aceite:** Rótulo do teclado altera instantaneamente entre formatos na barra; `just gate` passa.
- **Esforço:** P

---

### Onda 4 — UX do Hub, Busca & Prévias de Overlays

#### Tarefa 4.1: Expansão do vocabulário de busca, atalho Enter e saneamento de prefixos — ✅ Concluído (`8df80ab`)
- **Status:** ✅ Concluído no commit `8df80ab` (testes: `tests/test_s41_search.py`).
- **Objetivo:** Adicionar ampla cobertura de sinônimos (`keywords`) em todas as categorias gerais e widgets em `settings/registry.luau`; permitir que pressionar Enter no campo de busca navegue imediatamente para o primeiro resultado; corrigir prefixo `services` em `system.luau` para não conflitar com `weather`.
- **Arquivos:**
  - `config/zenith/settings/registry.luau`
  - `config/zenith/settings/init.luau`
- **Critério de Aceite:** Busca por "wifi", "senha", "fonte", "headset", "bateria", "mute", "reboot" encontra as páginas corretas de primeira; Enter na busca abre a página selecionada.
- **Esforço:** M

#### Tarefa 4.2: Registro de preview e inclusão de prévia no Dock e Launcher — ✅ Concluído (`6cb0013`)
- **Status:** ✅ Concluído no commit `6cb0013` (testes: `tests/test_s42_previews.py`).
- **Objetivo:** Registrar `Overlay.register("Dock", ...)` e `Overlay.register("Launcher", ...)` com suporte a flag de prévia; inserir componentes `C.overlay_preview` nas páginas `settings/pages/dock.luau` e `settings/pages/launcher.luau`.
- **Arquivos:**
  - `config/zenith/overlays/Dock.luau`
  - `config/zenith/settings/pages/dock.luau`
- **Critério de Aceite:** Páginas Dock e Launcher renderizam cartões visuais com amostra real da interface sem criar janelas Wayland reais.
- **Esforço:** M

#### Tarefa 4.3: Prévias dos Overlays nas páginas de Widgets correspondentes — ✅ Concluído (`63c60c6`)
- **Status:** ✅ Concluído no commit `63c60c6` (testes: `tests/test_s43_widget_previews.py`).
- **Objetivo:** Adicionar `C.overlay_preview` nas páginas de configuração dos widgets que abrem overlays modais: `volume.luau` (Audio), `network.luau` (Network), `media.luau` (Media), `battery.luau` (Battery), `bluetooth.luau` (Bluetooth), `clipboard.luau` (Clipboard), `clock.luau` (Calendar).
- **Arquivos:**
  - `config/zenith/settings/pages/volume.luau`
  - `config/zenith/settings/pages/network.luau`
  - `config/zenith/settings/pages/media.luau`
  - `config/zenith/settings/pages/clock.luau`
- **Critério de Aceite:** O usuário visualiza tanto a aparência do widget na barra quanto o menu drop-down completo correspondente na mesma página de configuração.
- **Esforço:** M
