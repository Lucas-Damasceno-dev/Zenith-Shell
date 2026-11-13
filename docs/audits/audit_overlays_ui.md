# Relatório de Auditoria de Interface — Overlays & Interação (Zenith Shell)

> Status: auditoria histórica (Novembro 2026). Itens resolvidos desde então: expansão para 25 overlays ativos com declaração de `Zenith.Window` e tipagem `--!strict`, sistema de atalhos de teclado via `core/keys.luau` implementado para múltiplos overlays (Launcher, Audio, Calendar, Media, Clipboard, Network, Bluetooth, ScreenDraw), catálogo completo de ações `popup:toggle:<Overlay>` em `core/actions.luau`, e suporte a preview inerte (`C.overlay_preview`) para todos os overlays.

> **Data da Auditoria:** Novembro 2026  
> **Status:** Concluído / Normativo  
> **Escopo:** Todos os 14 overlays (`config/zenith/overlays/`), infraestrutura de janelas (`core/overlay.luau`), sistema de atalhos (`core/keys.luau`), catálogo de ações (`core/actions.luau`) e engine Wayland de foco/teclado (`crates/zenith-wayland/src/keyboard.rs`, `crates/zenith-layout/src/lib.rs`).

---

## 1. Resumo Executivo & Arquitetura de Overlays

O subsistema de overlays do **Zenith Shell** adota uma separação estrita entre primitivas declarativas em **Luau** e a execução de renderização/layout acelerada por hardware no **Rust Engine v3** (via SCTK 0.19, `wlr-layer-shell`, `Taffy 0.14` e `cosmic-text`).

Diferente de shells tradicionais para Wayland onde a geometria dos popups é codificada rigidamente no daemon, o Zenith Shell delega a declaração de janela para cada módulo Luau através de `Overlay.window(...)` ou `Zenith.Window(...)`. Os overlays declaram dinamicamente âncoras, margens relativas à barra (`Overlay.placement`), dimensões, modo de teclado (`on_demand`, `exclusive`, `none`), foco inicial (`focus = "<id>"`) e tempo de vida de auto-fechamento (`auto_close_ms`).

### Diagnóstico Global
A arquitetura é extremamente rápida, com reatividade fina e zero flicker na reabertura de overlays (o engine reaproveita a superfície Wayland em `open_popup`). No entanto, a presente auditoria identificou **fricções ergonômicas críticas**, **gaps sistêmicos de acessibilidade por teclado** e **inconsistências de escalabilidade de lista** entre os overlays:

1. **Subutilização Sistêmica de `core/keys.luau`:** A infraestrutura de despacho de teclado Luau (`Keys.on`) está implementada exclusivamente em `settings/init.luau`. Todos os outros 13 overlays deixam o hook vazio, resultando em ausência de atalhos vitais (ex: setas para trocar categorias no Launcher, Esc para desarmar estados perigosos no Power, e navegação de datas no Calendário).
2. **Truncamento Cego de Listas em Menus de Hardware (`Audio`, `Bluetooth`, `Network`):** Em vez de utilizar o container rolável padronizado `Overlay.list` com `scroll_id`, esses três overlays utilizam limites estáticos (`MAX_DEVICES = 6`, `MAX_NETWORKS = 6`, `i > 6`) e cálculos manuais de altura da janela (`height = a + b * rows`). Usuários em ambientes com múltiplos dispositivos ou redes Wi-Fi ficam impossibilitados de visualizar ou conectar a qualquer item além do 6º.
3. **Fricção de Foco na Busca (`Clipboard.luau`):** Enquanto no `Launcher` há um tratamento especial em Rust para permitir que as setas Up/Down naveguem na lista enquanto o campo de busca está focado, no `Clipboard.luau` as setas Up/Down são ignoradas pelo `TextInput`, e o Enter não executa ação padrão. Para selecionar o primeiro item copiado, o usuário é obrigado a tirar o foco manualmente.
4. **Persistência Acidental de Estado ao Fechar (State Leakage):** O estado de armamento de desligamento (`ui.power.confirm`) e o campo de senha expandido de rede (`ui.network.password_for`) não são redefinidos ao fechar o overlay via Escape ou clique fora, criando riscos de acionamento acidental.

---

## 2. Eixo 1 — Navegação por Teclado, Foco e Atalhos

### 2.1 Mecanismo de Foco do Engine (`zenith-wayland` & `zenith-layout`)
O foco do teclado é arbitrado em dois níveis:
1. **Nível Rust Engine (`crates/zenith-wayland/src/keyboard.rs:148` e `crates/zenith-layout/src/lib.rs:2086`):**
   - A função `is_focusable` considera focável qualquer caixa visível que possua `on_click`, `slider` ou `switch` e que não seja `text_input`.
   - `move_keyboard_focus` percorre controles focáveis e campos `text_input` em ordem de documento (Tab / Shift+Tab).
   - O anel de foco visual é renderizado por `apply_focus` (`crates/zenith-layout/src/lib.rs:2100`), aplicando uma borda de 2px com a cor obtida de `ephemeral:theme.focus`.
2. **Nível Luau (`config/zenith/core/keys.luau`):**
   - O engine invoca `__zenith_on_key(popup, key, mods)` antes da navegação padrão.
   - O hook permite retornar `"focus:<id>"`, `"close"` ou `true` (tratado).

### 2.2 Auditoria Detalhada de Teclado por Overlay

| Overlay | Modo Teclado | Foco Inicial | Tab / Shift+Tab | Setas (↑/↓/←/→) | Enter / Espaço | Esc Dismiss | `Keys.on` Ativo? |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`Launcher.luau`** | `exclusive` | `launcher_search_input` | Inoperante (só 1 input) | ↑↓ rola `selected_index` | Executa app selecionado | Fecha janela | ❌ Não (`keyboard.rs:131` bypass) |
| **`Settings.luau`** | `on_demand` | Nenhum (Tab entra) | Total (sidebar + página) | ←→ sliders; PageUp/Down abas | Ativa botões e switches | Fecha / tira foco |  Sim (`settings/init.luau:61`) |
| **`Audio.luau`** | `on_demand` | Nenhum | Mute → Slider → Saídas | ←→ ajusta volume (1%) | Muta / Seleciona saída | Fecha janela | ❌ Não |
| **`Bluetooth.luau`** | `on_demand` | Nenhum | Power → Parear → Itens | Tab entre itens | Conecta / Desconecta | Fecha janela | ❌ Não |
| **`Calendar.luau`** | `on_demand` | Nenhum | Prev → Next → Hoje | Inoperante nos dias | Dispara Prev/Next/Hoje | Fecha janela | ❌ Não |
| **`Clipboard.luau`** | `on_demand` | `clipboard_search_input` | Input → [Clear] → Itens | Bloqueadas no input | Sem ação no search | Fecha janela | ❌ Não |
| **`Dock.luau`** | `none` | Nenhum | Inoperante | Inoperante | Inoperante | Inoperante | ❌ Não |
| **`Media.luau`** | `on_demand` | Nenhum | Prev → Toggle → Next | Tab entre botões | Prev / Play-Pause / Next | Fecha janela | ❌ Não |
| **`Network.luau`** | `on_demand` | Condicional (senha) | Toggle → Avanc. → Itens | Tab entre itens | Expande / Submete senha | Fecha janela | ❌ Não |
| **`Notifications.luau`** | `on_demand` | Nenhum | DND → Limpar → Fechar_i | Tab entre botões | Toggle DND / Limpar | Fecha janela | ❌ Não |
| **`OSD.luau`** | `none` | Nenhum | Inoperante | Inoperante | Inoperante | Auto (timer) | ❌ Não |
| **`Power.luau`** | `on_demand` | Nenhum | 4 Ações → 3 Perfis | Tab entre botões | Arma / Confirma ação | Fecha janela | ❌ Não |
| **`ScreenFrame.luau`** | `none` | Nenhum | Inoperante | Inoperante | Inoperante | Inoperante | ❌ Não |
| **`Toast.luau`** | `none` | Nenhum | Inoperante | Inoperante | Inoperante | Auto (timer) | ❌ Não |

### 2.3 Diagnósticos de Fricção e Falhas de Foco
1. **Launcher: Pílulas de Categoria Inacessíveis via Teclado (`config/zenith/overlays/Launcher.luau:403-438`)**
   - As pílulas de categoria (`cat_pill_*`) possuem `on_click`, porém como o `Launcher` roda com `keyboard = "exclusive"` e o engine em `crates/zenith-wayland/src/keyboard.rs:131` faz bypass de `is_launcher_popup` para a rotina de navegação geral de Tab (`move_keyboard_focus`), a navegação por Tab no Launcher restringe-se a alternar entre campos `TextInput` (`keyboard.rs:197`).
   - Como existe apenas um campo de texto no Launcher, o Tab não realiza nenhuma ação e as categorias **nunca recebem foco pelo teclado**.
   - **Correção recomendada:** Permitir navegação horizontal por categorias via `Left`/`Right` quando o cursor estiver no início do input, ou via atalho dedicado (`Tab` para alternar foco entre busca e pílulas, ou `Alt+1..6`).
2. **Clipboard: Travamento de Navegação no Campo de Busca (`config/zenith/overlays/Clipboard.luau:53` e `core/overlay.luau:210`)**
   - O campo `Overlay.search` não implementa `on_submit`. Quando o usuário digita um termo para filtrar o histórico da área de transferência e pressiona `Enter`, nada ocorre.
   - Adicionalmente, quando o `TextInput` está focado, as setas `Down` e `Up` caem no fallback de digitação (`crates/zenith-wayland/src/keyboard.rs:459`), sendo descartadas.
   - Para selecionar e colar a primeira entrada, o usuário é forçado a pressionar `Tab` duas vezes (passando pelo botão de limpar busca) ou `Escape` (para perder o foco de edição) e então `Down`.
   - **Correção recomendada:** Adicionar `on_submit` em `Overlay.search` e permitir que `Down` transfira imediatamente o foco para o primeiro item de `Overlay.list`.
3. **Calendário: Células de Dias Não Focáveis (`config/zenith/overlays/Calendar.luau:71-87`)**
   - Os dias do mês são criados como `Zenith.Box` sem callback `on_click`. Consequentemente, `zenith_layout::is_focusable` retorna `false` para todos os dias do grid.
   - O usuário consegue usar o teclado apenas para focar nos botões do topo (`calendar_prev`, `calendar_next`) e no rodapé (`calendar_today`), sendo impossível navegar pelos dias do mês via setas direcionais ou selecionar uma data.
   - **Correção recomendada:** Adicionar `on_click` nos dias válidos e registrar handler em `Keys.on("calendar")` para navegar pelo grid de dias com setas `Up/Down/Left/Right`.
4. **Vazamento de Estado Crítico no Menu de Energia (`config/zenith/overlays/Power.luau:28-48`)**
   - O menu de energia utiliza uma janela de confirmação de 5 segundos (`ui.power.confirm` e `ui.power.confirm_at`) para evitar desligamentos acidentais.
   - Se o usuário selecionar "Desligar" (o botão fica vermelho armado com "Confirmar Desligar") e decidir cancelar pressionando `Escape`, a janela fecha, mas o valor de `ui.power.confirm` permanece gravado no `Store`.
   - Se o overlay for reaberto em menos de 5 segundos, o botão continua **armado**. Um pressionamento acidental de `Enter` ou `Espaço` disparará `power:poweroff` imediatamente.
   - **Correção recomendada:** Registrar `Keys.on("power")` para limpar `Store.set("ui.power.confirm", "")` ao receber `Escape` ou ao fechar o overlay.
5. **Vazamento de Estado no Menu de Rede (`config/zenith/overlays/Network.luau:87-142`)**
   - Ao clicar em uma rede Wi-Fi protegida, a linha se expande exibindo o campo de senha (`ui.network.password_for = ssid`).
   - Se o usuário fechar o overlay com `Escape`, `ui.network.password_for` não é resetado. Ao reabrir o menu de rede, a mesma rede reaparece expandida com o campo de senha aberto.

---

## 3. Eixo 2 — Consistência de Layout, Geometria e Overflow

### 3.1 Geometria e Posicionamento (`core/overlay.luau:29-40`)
Todos os overlays utilizam `Overlay.placement(side, gap)` para calcular a âncora do Layer Shell Wayland e as margens relativas à barra de status:
- A distância da borda considera dinamicamente a posição da barra (`bar.position = "top" | "bottom"`), a altura da barra (`bar.geometry.height`) e as margens da barra (`margin_top`, `margin_bottom`) acrescidas do gap (padrão 6px).
- Overlays com `side = "right"` (Áudio, Bluetooth, Rede, Notificações, Clipboard, Energia) ancoram na lateral direita com margem de 12px.
- Overlays sem `side` (Launcher, Calendário, Configurações, Mídia) centralizam horizontalmente na tela.

### 3.2 Problema Crítico de Escalabilidade: Limites Rígidos vs Listas Roláveis
Existe uma divergência grave de arquitetura na exibição de coleções de itens:

```text
Padronizado (Overlay.list com scroll_id e flex_grow/min_height):
├── Clipboard.luau     -> Overlay.list("clipboard_list", rows) [OK: suporta até 50 itens]
├── Notifications.luau -> Overlay.list("notifications_list", rows) [OK: suporta até 50 itens]
└── Launcher.luau      -> Zenith.Box(scroll_id="launcher_apps_scroll") [OK: suporta centenas]

Anti-padrão (Sem container de rolagem, limitação forçada em 6 itens):
├── Audio.luau         -> if i > 6 then break end [FALHA: corta mixers com > 6 saídas]
├── Bluetooth.luau     -> MAX_DEVICES = 6 [FALHA: oculta dispositivos pareados > 6]
└── Network.luau       -> MAX_NETWORKS = 6 [FALHA: oculta redes Wi-Fi > 6]
```

#### Impacto Prático nos Menus de Hardware:
1. **`config/zenith/overlays/Audio.luau:31`:**
   ```luau
   for i, sink in ipairs(sinks) do
       if i > 6 then break end -- Limite cego
       ...
   end
   ```
   Em setups modernos de áudio com PipeWire (onde coexistem saídas físicas, caixas Bluetooth, sinks virtuais de streaming, Discord e cancelamento de ruído), dispositivos legítimos ficam completamente inacessíveis pelo menu de áudio da barra.
2. **`config/zenith/overlays/Bluetooth.luau:10`:**
   ```luau
   local MAX_DEVICES = 6
   ...
   height = 28 + 30 + 10 + 34 + 10 + 13 + rows * (ROW_H + 10) + empty_h + 6
   ```
   Além de amputar a lista no 6º dispositivo, a altura da janela varia matematicamente a cada dispositivo conectado/desconectado, provocando "pulos" de layout (*layout jitter*) na tela.
3. **`config/zenith/overlays/Network.luau:11`:**
   ```luau
   local MAX_NETWORKS = 6
   ```
   Em qualquer condomínio, escritório ou espaço público, existem facilmente de 10 a 30 redes Wi-Fi. Usuários cuja rede possua sinal intermediário não conseguem visualizar sua rede na interface gráfica, sendo obrigados a abrir o terminal com `nmtui`.

### 3.3 Auditoria de Estados Vazios (Empty States)

| Overlay | Condição de Vazio | Ícone | Mensagem | Ação de Recuperação | Avaliação |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **`Launcher.luau:572`** | Busca sem resultado | `󰅙` | "Nenhum aplicativo para "<query>"" | Tecla Esc para limpar |  Excelente (feedback claro) |
| **`Launcher.luau:572`** | Categoria sem apps | `󰅙` | "Nenhum aplicativo nesta categoria" | Trocar categoria |  Excelente |
| **`Clipboard.luau:56`** | Histórico zerado | `󰅌` | "Histórico vazio (serviço zenith-cliphist ativo?)" | Nenhuma |  Muito bom (diagnóstico) |
| **`Clipboard.luau:58`** | Busca sem resultado | `󰍉` | "Nada corresponde à busca" | Botão limpar busca |  Excelente |
| **`Notifications.luau:67`** | Sem notificações | `󰂜` | "Nada por aqui." / "Central desativada" | Nenhuma |  Bom |
| **`Audio.luau:70`** | Sem saídas PipeWire | `󰓄` | "Nenhuma saída detectada (wpctl status)" | Nenhuma |  Bom |
| **`Bluetooth.luau:81`** | Sem dispositivos | `󰂲` | "Nenhum dispositivo pareado" | Botão "Parear…" |  Muito bom (ação direta) |
| **`Network.luau:146`** | Wi-Fi escaneando | `󰤯` | "Procurando redes… reabra em instantes" | Nenhuma (pede reabrir) | ⚠️ Fraco (falta botão scan) |
| **`Media.luau:40`** | Sem player MPRIS | `󰝚` | "Nenhum player MPRIS ativo" | Nenhuma | ⚠️ Fraco (sem arte/botão app) |
| **`Calendar.luau`** | N/A | N/A | N/A | N/A | Neutro (grid fixo) |
| **`Power.luau`** | N/A | N/A | N/A | N/A | Neutro (ações fixas) |
| **`Toast.luau:74`** | Sem notificação | `󰂜` | "Nenhuma notificação ativa" | Nenhuma | Neutro (transitório) |

---

## 4. Eixo 3 — Ergonomia, Micro-interações e Proteção de Dados

### 4.1 Hierarquia Visual e Papéis de Cor
O Zenith adota papéis semânticos estritos (`core/theme.luau`), com variantes claras e escuras (Matugen e Catppuccin):
- **Botões e Ações (`Overlay.button`):**
  - Estado normal: fundo `Theme.surface_variant`, borda `Theme.border`, texto `Theme.text`.
  - Estado selecionado / ativo: fundo `Theme.primary_container`, borda `Theme.primary`, texto `Theme.primary`.
  - Estado de perigo / destrutivo: ícone `Theme.error`, texto normal.
  - Estado armado para confirmação (`armed`): fundo sólido `Theme.error`, borda `Theme.error`, texto e ícone contrastantes `Theme.background`.
  - Hover: elevação para `Theme.surface_container_high` e borda `Theme.outline`.
- **Itens de Lista (`Overlay.item`):**
  - Fundo `Theme.surface_variant`, com transição no hover para `Theme.surface_container_high`.
  - **Fricção Ergonômica:** Os itens de lista não expõem a propriedade `accent` ou `selected`. Quando um item recebe foco por teclado, apenas a borda de 2px do anel de foco do engine é aplicada. Não há preenchimento tonal sutil em `primary_container` para indicar seleção de item como ocorre no Launcher (`Launcher.luau:271`).

### 4.2 Proteção de Dados Sensíveis
- **Entrada de Senha Wi-Fi (`config/zenith/overlays/Network.luau:129`):**
  - Implementa `secret = true` no `Zenith.TextInput`.
  - O Rust Engine intercepta o flag no editor de texto (`crates/zenith-wayland/src/keyboard.rs:405`):
    ```rust
    // Campo de senha: copiar/recortar não levam o texto ao clipboard (nem ao cliphist)
    Keysym::c | Keysym::C | Keysym::x | Keysym::X if is_ctrl && inp.secret => {
        return;
    }
    ```
  - **Resultado:** A senha é mascarada visualmente, não pode ser copiada com `Ctrl+C`, e não é capturada pelo histórico do `cliphist`. Excelente implementação de segurança.

### 4.3 Ergonomia de Overlays Transitórios (OSD & Toast)
1. **Toast de Notificação (`config/zenith/overlays/Toast.luau`):**
   - Configurado com `keyboard = "none"`, evitando que notificações repentinas roubem o foco durante digitação intensa em outros aplicativos.
   - Suporta clique esquerdo para abrir a central completa (`popup:toggle:Notifications`) e clique direito para descartar (`popup:close`).
   - **Fricção de Interação:** Não há pausa do temporizador de auto-close (`auto_close_ms`) quando o mouse está sobre o Toast. Se o usuário mover o cursor para ler uma mensagem longa, ela pode desaparecer sob o ponteiro do mouse.
2. **OSD de Volume e Brilho (`config/zenith/overlays/OSD.luau`):**
   - Exibição de meter (`Overlay.meter`) com resposta instantânea e sem recriação de superfície Wayland (reaproveitamento in-place via `open_popup`).
   - Diferenciação visual para volume > 100% usando a cor de destaque `Theme.warning`.

---

## 5. Matriz Completa de Auditoria dos Overlays

| Componente / Overlay | Arquivo Luau | Linhas | Foco & Teclado | Scroll & Listas | Empty State | Dismiss / Escape | Risco / Severidade |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`core/overlay.luau`** | `core/overlay.luau` | 1-319 | Base sólida | `Overlay.list` presente | `Overlay.empty` padronizado | Centralizado | Baixo |
| **`core/keys.luau`** | `core/keys.luau` | 1-37 | Despacho global | N/A | N/A | Suporte a "close" | Médio (subutilizado) |
| **`Launcher`** | `overlays/Launcher.luau` | 1-616 | Pílulas sem teclado | Bounded scroll | Dois empty states | Esc fecha janela | 🟡 Médio |
| **`Settings`** | `overlays/Settings.luau` | 1-17 | Atalhos completos | Scrollbar em seções | Error page por módulo | Esc fecha / tira foco | 🟢 Baixo |
| **`Audio`** | `overlays/Audio.luau` | 1-85 | Sem foco inicial | Hardcoded max 6 | Feedback wpctl | Padrão | 🔴 Alto (escalabilidade) |
| **`Bluetooth`** | `overlays/Bluetooth.luau` | 1-91 | Sem foco inicial | Hardcoded max 6 | Estado parear ativo | Padrão | 🔴 Alto (escalabilidade) |
| **`Network`** | `overlays/Network.luau` | 1-160 | Senha segura | Hardcoded max 6 | Reabrir instantes | Senha não reseta | 🔴 Alto (escalabilidade/estado) |
| **`Clipboard`** | `overlays/Clipboard.luau` | 1-79 | Setas presas no input | Bounded scroll | Dois empty states | Padrão | 🟡 Médio (ergonomia) |
| **`Notifications`** | `overlays/Notifications.luau` | 1-77 | Itens sem clique | Bounded scroll | Feedback vazio | Limpar sem confirmação | 🟡 Médio (ação/segurança) |
| **`Power`** | `overlays/Power.luau` | 1-74 | Armamento em 2 cliques | Layout fixo | N/A | Confirmação não reseta | 🔴 Alto (risco acidental) |
| **`Calendar`** | `overlays/Calendar.luau` | 1-108 | Dias não focáveis | Layout fixo | N/A | Padrão | 🟡 Médio (acessibilidade) |
| **`Media`** | `overlays/Media.luau` | 1-61 | Sem seek bar/volume | Layout fixo | Título esmaecido | Padrão | 🟢 Baixo |
| **`OSD`** | `overlays/OSD.luau` | 1-54 | `keyboard = "none"` | Layout fixo | N/A | Auto timer | 🟢 Baixo |
| **`Toast`** | `overlays/Toast.luau` | 1-90 | `keyboard = "none"` | Layout fixo | Mensagem estática | Auto timer / sem hover pause | 🟢 Baixo |
| **`Dock`** | `overlays/Dock.luau` | 1-166 | Teclado inoperante | Risco em muitas janelas | N/A | N/A (superfície contínua) | 🟡 Médio |
| **`ScreenFrame`** | `overlays/ScreenFrame.luau` | 1-143 | `keyboard = "none"` | Decorativo SVG | N/A | Decorativo | 🟢 Baixo |

---

## 6. Backlog Priorizado de Melhorias e Recomendações

### [Crítico] — Correções Funcionais e de Escalabilidade
1. **Migração dos Menus de Hardware para `Overlay.list` com Rolagem Dinâmica:**
   - **Arquivos:** `config/zenith/overlays/Audio.luau:31`, `Bluetooth.luau:10`, `Network.luau:11`
   - **Problema:** Remoção imediata dos cortes arbitrários (`MAX_DEVICES = 6`, `MAX_NETWORKS = 6`, `if i > 6`).
   - **Solução:** Envolver as linhas em `Overlay.list("audio_sinks_list", sink_rows)`, `Overlay.list("bluetooth_devices_list", device_rows)` e `Overlay.list("network_wifi_list", network_rows)` com altura máxima delimitada (`max_height = 360`) e `overflow = "scroll"`. A janela deve adotar altura estável baseada em `math.min(#items, MAX_VISIBLE)`.
2. **Prevenção de Vazamento de Estado Armado no Menu de Energia:**
   - **Arquivo:** `config/zenith/overlays/Power.luau:28-48`
   - **Problema:** Estado `ui.power.confirm` permanece armado por até 5 segundos mesmo após fechar o overlay com Esc.
   - **Solução:** Adicionar gancho de teclado via `Keys.on("power", function(key) if key == "Escape" then Store.set("ui.power.confirm", "") return "close" end end)` e garantir limpeza de confirmação ao sair.
3. **Resolução de Foco e Ação no Campo de Busca do Clipboard:**
   - **Arquivo:** `config/zenith/overlays/Clipboard.luau:53` e `core/overlay.luau:210`
   - **Problema:** Pressionar Enter na busca não copia o primeiro item; setas Up/Down não descem para a lista.
   - **Solução:** Adicionar `on_submit` em `Overlay.search` que dispara `clipboard:copy:<id>` do primeiro item exibido. Permitir tecla `Down` transferir o foco do input para o primeiro item da lista.

### [Melhoria de UX] — Ergonomia e Fluidez de Interação
1. **Navegação de Categorias por Teclado no Launcher:**
   - **Arquivo:** `config/zenith/overlays/Launcher.luau:403-438`
   - **Solução:** Permitir alternar entre as categorias usando `Tab` / `Shift+Tab` a partir da barra de busca ou atalhos direcionais `Alt+1` a `Alt+6`.
2. **Esc para Limpar Busca Antes de Fechar o Launcher:**
   - **Arquivo:** `config/zenith/overlays/Launcher.luau:453` e `crates/zenith-wayland/src/keyboard.rs:242`
   - **Solução:** Se o campo de busca contiver texto, a primeira tecla `Escape` deve limpar a busca (`Store.set("search_query", "")`); a segunda tecla `Escape` fecha a janela.
3. **Confirmação para "Limpar Notificações":**
   - **Arquivo:** `config/zenith/overlays/Notifications.luau:30`
   - **Solução:** Adicionar confirmação em dois cliques no botão "Limpar" (`notifications_clear`), seguindo o padrão de segurança implementado com sucesso em `Power.luau`.
4. **Tornar Notificações Clicáveis para Abrir o Aplicativo de Origem:**
   - **Arquivo:** `config/zenith/overlays/Notifications.luau:59`
   - **Solução:** Passar `on_click = "notification:invoke:" .. tostring(n.id)` no `Overlay.item` de cada notificação.
5. **Navegação do Grid do Calendário por Teclado:**
   - **Arquivo:** `config/zenith/overlays/Calendar.luau:71-87`
   - **Solução:** Adicionar `on_click` para seleção de data nos dias válidos, permitindo que o foco por setas do engine (`Left/Right` dia -1/+1, `Up/Down` dia -7/+7) percorra o mês.
6. **Pausa do Timer do Toast no Hover:**
   - **Arquivo:** `config/zenith/overlays/Toast.luau:29` e `crates/zenith-wayland/src/lib.rs:1460`
   - **Solução:** Suspender o prazo de `auto_close_ms` enquanto o cursor do mouse estiver sobre a caixa da notificação.

### [Polimento Estético] — Acabamento Visual e Consistência
1. **Botão de Fechar Opcional nos Cabeçalhos de Overlay:**
   - **Arquivo:** `config/zenith/core/overlay.luau:125`
   - **Solução:** Adicionar parâmetro opcional `show_close: boolean?` em `Overlay.title` para renderizar um `Overlay.icon_button("close", "󰅖", "popup:close", "Fechar")` alinhado à direita, facilitando o fechamento em telas touch ou uso exclusivo de mouse.
2. **Feedback Visual de Seleção em `Overlay.item`:**
   - **Arquivo:** `config/zenith/core/overlay.luau:152`
   - **Solução:** Suportar `opts.selected: boolean?` aplicando `Theme.primary_container` como fundo quando verdadeiro, unificando a identidade visual com as linhas do Launcher.
3. **Indicador de Tempo Restante no Toast:**
   - **Arquivo:** `config/zenith/overlays/Toast.luau`
   - **Solução:** Barra de progresso sutil na base do Toast esvaziando ao longo do timeout.
4. **Botão de Recarregar/Reescanear no Vazio de Rede Wi-Fi:**
   - **Arquivo:** `config/zenith/overlays/Network.luau:146`
   - **Solução:** Trocar o texto estático "reabra em instantes" por um botão "Procurar redes agora" disparando um scan imediato no NetworkManager.

### [Ideia Futura] — Recursos Avançados
1. **Controle de Volume e Barra de Busca (Seek) no Overlay de Mídia:**
   - **Arquivo:** `config/zenith/overlays/Media.luau`
   - **Conceito:** Integrar um slider sutil de progresso da música (`mpris:position`) e slider de volume do player específico.
2. **Navegação Global do Dock por Teclado:**
   - **Arquivo:** `config/zenith/overlays/Dock.luau`
   - **Conceito:** Atalho global (ex: `Super+D`) para transferir foco temporário ao Dock, permitindo navegação entre apps fixos e abertos com as setas esquerda/direita.
