# Auditoria de Lacunas do Dock e do Launcher (Zenith Shell)

> Status: auditoria histórica (Novembro 2026). Itens resolvidos desde então: chaves canônicas `launcher.*` e `dock.*` declaradas em `config/zenith/config.json`, Dock fixa com resolução de executáveis desktop via `core/dock_pins.luau` (`resolve_desktop_app`), menu de contexto do dock (`overlays/DockMenu.luau`), dock lateral e multi-monitor (`dock.position`, `dock.monitor`) com ampliação por eixo, Launcher modularizado (`launcher/{apps,calc,windows,view}.luau`) com calculadora integrada (`launcher/calc.luau`), busca de janelas com prefixo `@` (`launcher/windows.luau`), suporte a Desktop Actions XDG e ranking por frequência (`ui.launcher.counts.<key>`).

> **Documento de Auditoria Técnica, Mapeamento de Gaps e Backlog Normativo**  
> **Repositório:** Zenith-Shell (Wayland / Hyprland Desktop Shell)  
> **Escopo:** Componentes de Dock (`config/zenith/overlays/Dock.luau`, `config/zenith/settings/pages/dock.luau`), Launcher de Aplicativos (`config/zenith/overlays/Launcher.luau`, `config/zenith/settings/pages/launcher.luau`), Core Reativo (`config/zenith/core/`), serviços nativos em Rust (`crates/zenith-services/src/launcher.rs`, `crates/zenith-wayland/src/lib.rs`, `crates/zenith-wayland/src/keyboard.rs`) e declarações em `config/zenith/config.json`.  
> **Data:** Novembro de 2026  
> **Status:** Concluído / Pronto para Execução

---

## 1. Visão Geral & Metodologia

Esta auditoria realizou uma varredura estática, funcional e arquitetural detalhada sobre os dois componentes centrais de lançamento e gerenciamento de tarefas do **Zenith-Shell**: o **Dock** flutuante e o **Launcher** de aplicativos.

O objetivo é confrontar a implementação atual em **Luau Clean Slate** e a **Engine Rust v3** com o estado da arte de shells e lançadores modernos para Wayland/X11 (tais como **Quickshell / Caelestia / end-4**, **Walker**, **Rofi / Fuzzel**, **nwg-dock** e o **macOS Dock**), identificando:
1. Modos ausentes ou incompletos (calculadora, arquivos, alternador de janelas, web search, comandos de terminal).
2. Fragilidades de pontuação e ranking (descarte de frequência com busca ativa, ausência de decay temporal).
3. Limitações de usabilidade do Dock (reordenação inexistente, bug ao fixar aplicativos abertos, ausência de menu de contexto, falta de suporte multi-janela).
4. Controles faltantes nas páginas de configuração correspondentes.
5. Bugs de código e regressões potenciais com evidência estrita `arquivo:linha`.

Para cada item levantado, são apresentados: **evidência**, **problema identificado**, **proposta concreta** (chave de storage, valor default e componente de UI recomendado), **esforço estimado** (P, M, G) e se a mudança **precisa de engine Rust** ou é realizável 100% em Luau sobre as APIs de `config/zenith/zenith.d.luau`.

---

## 2. Auditoria do Launcher (`Launcher.luau` e `settings/pages/launcher.luau`)

### 2.1. Modos de Operação

#### 2.1.1. Modo Comandos de Terminal (`:`, `>`, `!`) sem TTY e poluição de lista
- **Evidência:** [`config/zenith/overlays/Launcher.luau:240-242`](config/zenith/overlays/Launcher.luau#L240-L242), [`Launcher.luau:251`](config/zenith/overlays/Launcher.luau#L251), [`Launcher.luau:319`](config/zenith/overlays/Launcher.luau#L319) e [`crates/zenith-runtime/src/lib.rs:2206`](crates/zenith-runtime/src/lib.rs#L2206).
- **Problema:** Quando o usuário digita `:` ou `>` ou `!`, o comando é executado via `cmd:<comando>`, que invoca `spawner::spawn_detached(cmd)` (via `sh -c`). Se o comando for uma aplicação interativa de terminal (ex: `htop`, `nvim`, `btop`, `nix repl`), ele executa sem emulador de terminal gráfico e falha silenciosamente. Além disso, a linha 251 define `search_term = ""` em modo comando, o que faz o serviço buscar até 2000 aplicativos normais que são despejados logo abaixo do card de comando.
- **Comparação:** Walker, Rofi (`-show run`) e Krunner suportam abrir comandos interativos no terminal padrão do sistema (`$TERMINAL -e <cmd>` ou tecla modificadora como `Shift+Enter`).
- **Proposta:** 
  1. No Luau, isolar o modo comando: quando `is_cmd_mode` estiver ativo, não buscar nem renderizar a lista geral de 2000 apps (ou exibir apenas histórico de comandos executados).
  2. Adicionar suporte a execução em terminal gráfico via `Shift+Enter` ou prefixo `$` (`launch:foot -e ` .. cmd_trimmed).
  3. Adicionar configuração de terminal preferido na página de configurações.
- **Chave / Default / Controle:** `launcher.terminal_exec` = `"foot -e"` (campo de texto em `settings/pages/launcher.luau`).
- **Esforço:** M
- **Precisa Engine:** Não.

#### 2.1.2. Ausência de Modo Calculadora (Expressões Matemáticas Inline)
- **Evidência:** [`config/zenith/overlays/Launcher.luau:239-270`](config/zenith/overlays/Launcher.luau#L239-L270).
- **Problema:** O launcher só pesquisa nomes de arquivos `.desktop`. Digitar expressões matemáticas comuns como `128*1024`, `15% de 850`, `sqrt(144)` ou prefixo `= 25 + 30` não produz nenhum resultado, exibindo tela vazia.
- **Comparação:** Walker (plugin calc), Rofi (rofi-calc), Krunner e Caelestia calculam expressões aritméticas em tempo real e oferecem tecla Enter para copiar o resultado diretamente ao clipboard (`Zenith.exec("wl-copy", ...)`).
- **Proposta:** Implementar avaliador seguro de expressões matemáticas em Luau. Se a query começar com `=` ou casar com padrão aritmético puro `^[%d%s%+%-*%/%^%(%)%.]+$`, renderizar card de topo "Resultado: <valor>" com clique/Enter acionando cópia via `cmd:wl-copy <resultado>` e fechamento do overlay.
- **Chave / Default / Controle:** `launcher.enable_calc_mode` = `true` (toggle em `settings/pages/launcher.luau`).
- **Esforço:** M
- **Precisa Engine:** Não.

#### 2.1.3. Ausência de Busca de Arquivos Recentes ou Diretórios
- **Evidência:** [`config/zenith/overlays/Launcher.luau:254-266`](config/zenith/overlays/Launcher.luau#L254-L266) e [`crates/zenith-services/src/launcher.rs:18-28`](crates/zenith-services/src/launcher.rs#L18-L28).
- **Problema:** A indexação é restrita a arquivos `.desktop`. O launcher não oferece busca de documentos recentes (`~/.local/share/recently-used.xbel`) nem navegação por pastas com prefixo `~` ou `/`.
- **Comparação:** Walker, Rofi (file-browser-extended) e Krunner permitem abrir rapidamente arquivos recentes e navegar por pastas do usuário com `xdg-open`.
- **Proposta:** Suporte a modo arquivos via prefixo `/` ou `~`, ou leitura assíncrona dos arquivos recentes via `Zenith.spawn("fd", ...)` / parser de `recently-used.xbel`.
- **Chave / Default / Controle:** `launcher.enable_file_search` = `false` (toggle em `settings/pages/launcher.luau`).
- **Esforço:** G
- **Precisa Engine:** Não (pode ser executado com `Zenith.spawn("fd", ...)` em segundo plano).

#### 2.1.4. Falta de Modo Alternador de Janelas Abertas (Window Switcher)
- **Evidência:** [`config/zenith/overlays/Launcher.luau:244-270`](config/zenith/overlays/Launcher.luau#L244-L270) e [`config/zenith/zenith.d.luau:188-193`](config/zenith/zenith.d.luau#L188-L193).
- **Problema:** O Launcher ignora completamente a API `Zenith.Services.Clients()`. Se o usuário busca uma janela já aberta (ex: aba do navegador com título de documento), o Launcher só oferece abrir uma nova instância do navegador.
- **Comparação:** Rofi (`-show window`), Walker e Caelestia unificam janelas abertas e aplicativos, exibindo badge "Aberto" e focando a janela existente via Hyprland IPC (`focuswindow address:...`).
- **Proposta:** Adicionar categoria rápida "Janelas" (ou prefixo `@`) que lista as janelas retornadas por `Zenith.Services.Clients()`, com clique disparando `window:toggle_minimize:<address>` ou `focus_window:<address>`.
- **Chave / Default / Controle:** `launcher.enable_windows_search` = `true` (toggle em `settings/pages/launcher.luau`).
- **Esforço:** M
- **Precisa Engine:** Não.

#### 2.1.5. Ausência de Fallback para Web Search
- **Evidência:** [`config/zenith/overlays/Launcher.luau:643-645`](config/zenith/overlays/Launcher.luau#L643-L645).
- **Problema:** Quando a busca não encontra nenhum aplicativo, o Launcher exibe apenas o estado vazio estático `Overlay.empty(...)`, sem nenhuma ação de continuidade.
- **Comparação:** Raycast, Alfred, Krunner e Caelestia: quando a busca não casa com nenhum executável local, o card de fallback oferece "Pesquisar '<query>' no DuckDuckGo/Google".
- **Proposta:** Quando `#filtered_apps == 0` e `#query > 0`, renderizar um card de ação interativo para busca web disparando `launch:xdg-open https://duckduckgo.com/?q=...`.
- **Chave / Default / Controle:** `launcher.web_search_engine` = `"duckduckgo"` (chips: `"duckduckgo"`, `"google"`, `"none"` em `settings/pages/launcher.luau`).
- **Esforço:** P
- **Precisa Engine:** Não.

---

### 2.2. Ranking, Frequência e Algoritmo Fuzzy

#### 2.2.1. Descarte Total da Frequência de Uso quando há Termo de Busca
- **Evidência:** [`config/zenith/overlays/Launcher.luau:276`](config/zenith/overlays/Launcher.luau#L276) (`if #search_term == 0 then local counts = Store.get("ui.launcher.counts", {}) ... end`).
- **Problema:** A ordenação por frequência (`ui.launcher.counts`) **só é aplicada se o campo de busca estiver estritamente vazio**. Assim que o usuário digita qualquer caractere (ex: `"f"`), a lista passa a ser ordenada exclusivamente pelo critério do backend Rust (`crates/zenith-services/src/launcher.rs:136-138`), que ignora o histórico de uso! Um app aberto centenas de vezes perde prioridade para apps raramente usados que tenham nomes ligeiramente mais curtos.
- **Comparação:** Fuzzel, Rofi e Krunner utilizam uma fórmula combinada: `score_final = score_texto + peso_frequencia * log(contagem + 1)`.
- **Proposta:** No Luau, reordenar os resultados filtrados aplicando um multiplicador baseado na contagem de aberturas de `ui.launcher.counts`, desempatando e promovendo aplicativos habituais.
- **Chave / Default / Controle:** `launcher.score_frequency_boost` = `true` (toggle em `settings/pages/launcher.luau`).
- **Esforço:** P
- **Precisa Engine:** Não.

#### 2.2.2. Acúmulo Indefinido de Frequência sem Decaimento (Decay) nem Limpeza
- **Evidência:** [`crates/zenith-runtime/src/lib.rs:2209-2212`](crates/zenith-runtime/src/lib.rs#L2209-L2212) e [`config/zenith/settings/pages/launcher.luau:38-48`](config/zenith/settings/pages/launcher.luau#L38-L48).
- **Problema:** A chave `ui.launcher.counts.<app>` cresce monotonicamente sem fator de decaimento temporal. Aplicativos intensamente usados há meses permanecem eternamente no topo dos mais usados. Além disso, não há botão na página de configurações do Launcher para resetar esse histórico.
- **Proposta:** Incluir botão de limpeza do histórico de uso em `settings/pages/launcher.luau` (`Store.set("ui.launcher.counts", {})`) e implementar limite de saturação (ex: normalização a cada 100 lançamentos).
- **Chave / Default / Controle:** Botão `C.confirm_button` em `settings/pages/launcher.luau`.
- **Esforço:** P
- **Precisa Engine:** Não.

#### 2.2.3. Limitações de Acronym Matching e Tolerância a Typos no Rust
- **Evidência:** [`crates/zenith-services/src/launcher.rs:200-245`](crates/zenith-services/src/launcher.rs#L200-L245) (`fuzzy_match_score`).
- **Problema:** O algoritmo no Rust calcula correspondência de subsequência de caracteres com bônus de início de palavra, mas não suporta acrônimos puros (ex: digitar `"gc"` não prioriza `"Google Chrome"` sobre outro aplicativo que contenha as letras g e c espalhadas) nem distância de edição de Levenshtein para pequenos erros de digitação (ex: `"firfox"` não encontra `"Firefox"`).
- **Proposta:** Aprimorar o `fuzzy_match_score` em `crates/zenith-services/src/launcher.rs` adicionando bônus específico para correspondência exata de iniciais de palavras (acronym matching).
- **Esforço:** M
- **Precisa Engine:** Sim.

---

### 2.3. Ações Secundárias e Atalhos de Teclado

#### 2.3.1. Ausência de Ações Secundárias (Desktop Actions da XDG)
- **Evidência:** [`config/zenith/overlays/Launcher.luau:369`](config/zenith/overlays/Launcher.luau#L369) e [`crates/zenith-services/src/launcher.rs:18-28`](crates/zenith-services/src/launcher.rs#L18-L28).
- **Problema:** O Launcher apenas executa o comando principal `launch:<exec>`. A especificação XDG de Desktop Entries define `[Desktop Action <id>]` (ex: "Nova Janela Anônima" do Chrome, "Abrir Nova Janela" do VSCode), que não são parseadas pelo `LauncherService` nem apresentadas ao usuário.
- **Proposta:** No futuro, parsear seções `Actions` em `crates/zenith-services/src/launcher.rs`. Em Luau imediato, suportar Shift+Enter para rodar no terminal e Alt+Enter para abrir diretório do app.
- **Esforço:** G (para parsing completo XDG) / P (para Shift+Enter terminal).
- **Precisa Engine:** Sim para Desktop Actions XDG; Não para atalhos secundários simples.

#### 2.3.2. Conflito de Teclado: Tecla Tab Sequestrada para Troca de Categorias
- **Evidência:** [`config/zenith/overlays/Launcher.luau:77-82`](config/zenith/overlays/Launcher.luau#L77-L82).
- **Problema:** Pressionar `Tab` ou `Shift+Tab` no Launcher aciona `cycle_category(delta)`. Em launchers tradicionais (Rofi, Fuzzel, Krunner), `Tab` é universalmente usado para autocompletar o termo ou descer na lista de itens selecionáveis. Usuários acostumados com `Tab` para autocompletar acabam trocando de categoria sem querer.
- **Proposta:** Permitir configurar o comportamento de `Tab` ou mover a troca de categoria para `Ctrl+Tab` / `Alt+1..6`, liberando `Tab` para autocompletar ou mover seleção para baixo.
- **Chave / Default / Controle:** `launcher.tab_behavior` = `"categories"` (chips: `"categories"`, `"navigate"`, `"autocomplete"` em `settings/pages/launcher.luau`).
- **Esforço:** P
- **Precisa Engine:** Não.

#### 2.3.3. Ausência de Atalhos Vim/Readline (`Ctrl+N`, `Ctrl+P`, `Ctrl+J`, `Ctrl+K`)
- **Evidência:** [`config/zenith/overlays/Launcher.luau:48-85`](config/zenith/overlays/Launcher.luau#L48-L85) e [`crates/zenith-wayland/src/keyboard.rs:274-297`](crates/zenith-wayland/src/keyboard.rs#L274-L297).
- **Problema:** O input do Launcher tem foco ativo de teclado, mas `Keys.on("launcher")` não trata combinações com `Ctrl` para navegar na lista. Usuários de teclado modal (vim/emacs) não conseguem navegar sem tirar as mãos da linha base para usar as setas direcionais.
- **Proposta:** Adicionar em `Keys.on("launcher")` tratamento para `Ctrl+J` / `Ctrl+N` (descer seleção) e `Ctrl+K` / `Ctrl+P` (subir seleção).
- **Esforço:** P
- **Precisa Engine:** Não.

---

### 2.4. Desempenho e Virtualização com Grande Volume de Aplicativos

#### 2.4.1. Carga Excessiva de 2000 Apps e Falta de VirtualList
- **Evidência:** [`config/zenith/overlays/Launcher.luau:258`](config/zenith/overlays/Launcher.luau#L258) (`get_apps(search_term, if whole_index then 2000 else max_apps)`), [`Launcher.luau:264-270`](config/zenith/overlays/Launcher.luau#L264-L270) e [`Launcher.luau:623-637`](config/zenith/overlays/Launcher.luau#L623-L637).
- **Problema:** Em modo sem busca ou com categoria ativa, o Luau pede 2000 apps do Rust e itera por todos eles aplicando regex `gmatch(pattern, "[^|]+")` a cada ciclo de renderização. Apesar do limite final `max_apps` (default 30), a construção de dezenas de nós de UI em Box comum sobrecarrega a VM Luau se o limite for aumentado.
- **Proposta:** Fazer cache do resultado do mapeamento de categorias por hash ou adotar `Zenith.VirtualList` (já exposto em `zenith.d.luau:8`) para reaproveitamento de nós de linha.
- **Esforço:** M
- **Precisa Engine:** Não.

---

## 3. Auditoria do Dock (`Dock.luau` e `settings/pages/dock.luau`)

### 3.1. Fixação, Desafixação e Reordenação

#### 3.1.1. Bug Crítico: Desafixar Todos os Apps Restaura Forçadamente os Defaults
- **Evidência:** [`config/zenith/overlays/Dock.luau:32-43`](config/zenith/overlays/Dock.luau#L32-L43) (`if type(stored) == "table" and #stored > 0 then ... return out end; return DEFAULT_PINNED`) e [`config/zenith/settings/pages/dock.luau:40-42`](config/zenith/settings/pages/dock.luau#L40-L42).
- **Problema:** Se o usuário desafixar todos os aplicativos em `dock.pinned` querendo um dock minimalista que mostre apenas os aplicativos em execução no momento (`dock.show_running = true`), a tabela armazenada vira `{}` (`#stored == 0`). A função `pinned_list()` interpreta isso como ausência de configuração e restaura compulsoriamente os aplicativos padrão (`Terminal` e `Navegador`). É impossível ter 0 apps fixados.
- **Proposta:** Diferenciar tabela vazia configurada `{}` (usuário optou por zero fixados) de `nil` (chave inexistente no storage, aí sim usa `DEFAULT_PINNED`).
- **Esforço:** P
- **Precisa Engine:** Não.

#### 3.1.2. Bug Crítico: Fixar App em Execução Salva a Classe no Lugar do Executável Real
- **Evidência:** [`config/zenith/overlays/Dock.luau:151`](config/zenith/overlays/Dock.luau#L151) (`table.insert(extra, app_icon(..., run.title, run.class, nil, run.class, run, false))`) e [`Dock.luau:120`](config/zenith/overlays/Dock.luau#L120) (`table.insert(list, { name = name, exec = exec, class = class, icon = icon or class })`).
- **Problema:** Quando um aplicativo aberto não-fixado é clicado com o botão direito no Dock para fixar, o argumento `exec` passado para `app_icon` é a classe da janela (`run.class`). Em diversos aplicativos Linux, a classe difere do binário executável (ex: Nautilus tem classe `org.gnome.Nautilus`, Brave tem classe `Brave-browser`, VSCode tem classe `code-url-handler`). Ao tentar abrir esse app depois que ele for fechado, `launch:org.gnome.Nautilus` falha porque esse binário não existe no PATH do sistema.
- **Proposta:** No momento da fixação, buscar o aplicativo correspondente no índice do `Zenith.Services.Launcher` pela classe ou nome para recuperar o executável real (`app.exec`) e o ícone correto antes de salvar no Store.
- **Esforço:** P
- **Precisa Engine:** Não.

#### 3.1.3. Ausência de Reordenação no Próprio Dock e nas Configurações
- **Evidência:** [`config/zenith/overlays/Dock.luau:111-123`](config/zenith/overlays/Dock.luau#L111-L123) e [`config/zenith/settings/pages/dock.luau:18-44`](config/zenith/settings/pages/dock.luau#L18-L44).
- **Problema:** Não há como reordenar os aplicativos fixados diretamente no Dock por arraste. Na página de configurações, os fixados aparecem apenas com botão "Desafixar", sem botões de "Mover para Cima" / "Mover para Baixo" nem suporte a drag-board.
- **Comparação:** macOS Dock, Plank e Dash to Dock permitem arrastar ícones para mudar sua posição instantaneamente.
- **Proposta:** Adicionar botões de movimentação (󰁝 Subir / 󰁅 Descer) em cada linha de aplicativo em `settings/pages/dock.luau`, permitindo reorganizar a ordem visual dos fixados sem precisar editar arquivos JSON manualmente.
- **Esforço:** P
- **Precisa Engine:** Não.

---

### 3.2. Indicadores de Janelas Abertas e Gerenciamento Multi-Janelas

#### 3.2.1. Indicador Inadequado para Múltiplas Janelas da Mesma Aplicação
- **Evidência:** [`config/zenith/overlays/Dock.luau:95`](config/zenith/overlays/Dock.luau#L95) (`local dot_w = if focused then 14 elseif run then 5 else 0`) e [`Dock.luau:127-133`](config/zenith/overlays/Dock.luau#L127-L133).
- **Problema:** Quando um aplicativo possui 2, 3 ou mais janelas abertas, o Dock exibe exatamente a mesma linha cinza de 5px (ou traço primário de 14px se focado) de uma aplicação com janela única. A quantidade de janelas só é descoberta se o usuário pairar o cursor e ler o tooltip (`run.count > 1`).
- **Comparação:** macOS Dock e Dash to Dock exibem múltiplos pontos (ex: 2 pontos para 2 janelas, 3 pontos para 3 janelas) ou um número indicativo discreto.
- **Proposta:** Se `run.count > 1`, renderizar múltiplos pontos redondos de 4px separados por 2px de gap, ou um pequeno contador badge no canto do ícone.
- **Chave / Default / Controle:** `dock.multi_window_indicator` = `"dots"` (chips: `"dots"`, `"badge"`, `"bar"` em `settings/pages/dock.luau`).
- **Esforço:** P
- **Precisa Engine:** Não.

#### 3.2.2. Impossibilidade de Alternar entre Múltiplas Janelas pelo Clique
- **Evidência:** [`config/zenith/overlays/Dock.luau:94`](config/zenith/overlays/Dock.luau#L94) (`local on_click = if is_prev then nil elseif run and run.address ~= "" then "window:toggle_minimize:" .. run.address else "launch:" .. exec`).
- **Problema:** Se o usuário tem 3 janelas do navegador ou terminal abertas, o clique no Dock sempre alterna a minimização apenas da primeira janela (`run.address`). As outras janelas daquele mesmo app são inacessíveis via Dock!
- **Proposta:** Se `run.count > 1`, cliques sucessivos no ícone devem ciclar o foco sequencialmente entre todos os endereços daquele app (`clients`), ou abrir um mini-menu com a lista de janelas.
- **Esforço:** M
- **Precisa Engine:** Não.

#### 3.2.3. Comportamento Destrutivo do Clique do Meio
- **Evidência:** [`config/zenith/overlays/Dock.luau:110`](config/zenith/overlays/Dock.luau#L110) (`on_middle_click = ... "dispatch:closewindow:address:" .. run.address`).
- **Problema:** O clique do meio no Dock fecha a janela imediatamente sem confirmação (`dispatch:closewindow`). Na maioria dos ambientes de desktop modernos (Windows, KDE Plasma, GNOME Dash to Dock), o clique do meio em um ícone de aplicativo serve para **abrir uma nova instância** daquele programa! Um clique do meio acidental no Zenith fecha o navegador ou editor de código com risco de perda de dados.
- **Proposta:** Mudar o comportamento padrão do clique do meio para abrir nova instância (`launch:<exec>`) e permitir ao usuário configurar a ação em `settings/pages/dock.luau`.
- **Chave / Default / Controle:** `dock.middle_click_action` = `"new_instance"` (chips: `"new_instance"`, `"close_window"`, `"none"` em `settings/pages/dock.luau`).
- **Esforço:** P
- **Precisa Engine:** Não.

---

### 3.3. Menu de Contexto do Dock

#### 3.3.1. Ausência de Menu de Contexto (Clique Direito Apenas Fixa/Desafixa)
- **Evidência:** [`config/zenith/overlays/Dock.luau:111-123`](config/zenith/overlays/Dock.luau#L111-L123) e [`Dock.luau:195`](config/zenith/overlays/Dock.luau#L195).
- **Problema:** Clicar com o botão direito em um ícone do dock alterna a fixação abruptamente sem fornecer opções contextuais essenciais:
  - "Nova Janela"
  - Lista de janelas abertas com seus títulos para foco direto
  - "Fixar no Dock" / "Desafixar do Dock"
  - "Fechar Todas as Janelas"
  E na linha 195, o clique direito no fundo vazio do dock dispara `popup:toggle:Settings`, abrindo a tela cheia de configurações.
- **Comparação:** Quickshell, Caelestia, macOS Dock e Plank oferecem menus de contexto ricos e elegantes ao clicar com botão direito em qualquer ícone do dock.
- **Proposta:** Implementar menu de contexto leve em Luau acionado pelo clique direito no ícone do aplicativo.
- **Chave / Default / Controle:** `dock.enable_context_menu` = `true` (toggle em `settings/pages/dock.luau`).
- **Esforço:** M
- **Precisa Engine:** Não.

---

### 3.4. Autohide, Intellihide e Estilo Visual

#### 3.4.1. Parâmetros de Autohide Hardcoded e Indicador Oculto com Cor Estática no Rust
- **Evidência:** [`crates/zenith-wayland/src/lib.rs:2074-2077`](crates/zenith-wayland/src/lib.rs#L2074-L2077) (delay hardcoded em 350ms em `dock_last_leave`) e [`crates/zenith-wayland/src/lib.rs:2530-2542`](crates/zenith-wayland/src/lib.rs#L2530-L2542) (desenho de tira azul `rgba(130, 170, 255, 120)`).
- **Problema:** 
  1. O tempo de tolerância para esconder o dock após o cursor sair está fixo no engine em 350ms (`Duration::from_millis(350)`).
  2. Quando o dock está recolhido, o engine desenha uma pílula fina de 2px com cor azul clara estática hardcoded no código Rust, ignorando a paleta de cores do usuário (Matugen/Catppuccin).
  3. O dock só suporta o modo "Intellihide" (esconder se houver colisão de janela). Não suporta o modo "Autohide Puro" (esconder sempre que o mouse sair, mesmo com workspace vazio).
- **Proposta:**
  - Ler `dock.autohide_delay_ms` no Rust a partir do storage (default 350ms).
  - Obter a cor primária do tema para desenhar o indicador de dock oculto.
  - Adicionar suporte ao modo de autohide puro em `should_dock_hide`.
- **Chave / Default / Controle:** `dock.autohide_delay_ms` = `350`, `dock.autohide_mode` = `"intellihide"` (stepper e chips em `settings/pages/dock.luau`).
- **Esforço:** M
- **Precisa Engine:** Sim.

---

### 3.5. Posição, Alinhamento, Dimensões e Multi-Monitor

#### 3.5.1. Posição Fixa na Base da Tela (Incompatível com Setups Verticais / Ultrawide)
- **Evidência:** [`crates/zenith-wayland/src/lib.rs:2184`](crates/zenith-wayland/src/lib.rs#L2184) (`layer_surface.set_anchor(Anchor::BOTTOM | Anchor::LEFT | Anchor::RIGHT)`).
- **Problema:** O dock é forçado na base da tela pelo engine Wayland. Usuários de monitores verticais ou ultrawide que preferem o dock na lateral esquerda ou direita não têm essa possibilidade.
- **Proposta:** Parametrizar a âncora Wayland do dock no Rust para suportar `Anchor::LEFT` e `Anchor::RIGHT`, adaptando a orientação do flexbox em `Dock.luau` para coluna (`direction = "column"`).
- **Chave / Default / Controle:** `dock.position` = `"bottom"` (chips: `"bottom"`, `"left"`, `"right"` em `settings/pages/dock.luau`).
- **Esforço:** G
- **Precisa Engine:** Sim.

#### 3.5.2. Dock Restrito a um Único Monitor (Sem Suporte Multi-Monitor)
- **Evidência:** [`crates/zenith-wayland/src/lib.rs:2187`](crates/zenith-wayland/src/lib.rs#L2187) (`create_layer_surface(..., None)`).
- **Problema:** O layer surface do dock é criado com `output = None`, o que faz o compositor Wayland exibi-lo exclusivamente no monitor padrão/primário. Não é possível ter o dock replicado em todos os monitores nem movê-lo para o monitor ativo sob o foco.
- **Proposta:** Suporte a `dock.monitor` = `"all"` | `"focused"` | `<nome_saida>`, instanciando uma superfície por monitor ou acompanhando o foco do usuário.
- **Esforço:** G
- **Precisa Engine:** Sim.

---

### 3.6. Ampliação (Magnification) e Prévias de Janelas

#### 3.6.1. Parâmetros da Ampliação Gaussiana Hardcoded no Rust
- **Evidência:** [`crates/zenith-wayland/src/lib.rs:601`](crates/zenith-wayland/src/lib.rs#L601) (`MagnificationModel::new(zenith_core::MagnificationConfig::default())`) e [`crates/zenith-wayland/src/headless.rs:135-150`](crates/zenith-wayland/src/headless.rs#L135-L150).
- **Problema:** `dock.magnification` é um simples toggle booleano. O fator de escala máxima (1.35x), o sigma da curva gaussiana e o offset de elevação vertical (`rise_offset`) estão hardcoded no Rust, sem controle de intensidade pelo usuário.
- **Proposta:** Ler `dock.magnification_scale` (1.1 a 1.8) e `dock.magnification_radius` do storage na inicialização e atualização do modelo de magnificação.
- **Chave / Default / Controle:** `dock.magnification_scale` = `1.35` (slider em `settings/pages/dock.luau`).
- **Esforço:** M
- **Precisa Engine:** Sim.

#### 3.6.2. Ausência de Miniaturas / Prévias de Janelas Flutuantes (Window Previews)
- **Evidência:** [`config/zenith/overlays/Dock.luau:108`](config/zenith/overlays/Dock.luau#L108).
- **Problema:** Passar o mouse sobre um ícone do dock exibe apenas um tooltip textual (`tooltip = name .. " • aberto"`). Não há exibição de miniaturas visuais nem lista de títulos das janelas ativas daquele aplicativo.
- **Comparação:** KDE Plasma, Dash to Dock e macOS exibem miniaturas ou popups com prévia interativa das janelas daquele aplicativo.
- **Proposta:** Apresentar popup suspenso com lista rica de janelas e mini-botões para focar ou fechar cada janela individual.
- **Esforço:** M
- **Precisa Engine:** Não (para lista de títulos e controles com `Clients()`); Sim (para screencopy / live thumbnails de buffers Wayland).

---

## 4. Auditoria das Páginas de Configurações

### 4.1. Página do Dock (`settings/pages/dock.luau`)

| Recurso / Controle | Situação Atual | Proposta Concreta | Precisa Engine |
| :--- | :--- | :--- | :--- |
| **Adicionar App aos Fixados** | Inexistente (só desafixa) | Botão `C.button` "Adicionar App..." abrindo seletor de aplicativos indexados | Não |
| **Reordenar Fixados** | Inexistente (ordem fixa) | Botões de subir (󰁝) e descer (󰁅) em cada linha de app fixado | Não |
| **Ação do Clique do Meio** | Inexistente (hardcoded: fecha) | `C.chips` para `dock.middle_click_action` (`new_instance`, `close`, `none`) | Não |
| **Espaçamento entre Ícones** | Inexistente (gap fixo em 4px) | `C.stepper` para `dock.gap` (2 a 16px, default 4) | Não |
| **Indicador Multi-Janelas** | Inexistente (apenas ponto fixo) | `C.chips` para `dock.multi_window_indicator` (`dots`, `badge`, `bar`) | Não |
| **Modo de Autohide** | Inexistente (apenas toggle) | `C.chips` para `dock.autohide_mode` (`intellihide`, `always`) | Sim |
| **Delay de Autohide** | Inexistente (350ms no Rust) | `C.stepper` para `dock.autohide_delay_ms` (100 a 1000ms, step 50ms) | Sim |
| **Escala de Ampliação** | Inexistente (1.35x no Rust) | `C.stepper` para `dock.magnification_scale` (1.10 a 1.70x) | Sim |

### 4.2. Página do Launcher (`settings/pages/launcher.luau`)

| Recurso / Controle | Situação Atual | Proposta Concreta | Precisa Engine |
| :--- | :--- | :--- | :--- |
| **Terminal Padrão para Comandos** | Inexistente (executa `sh -c`) | `C.text_field` para `launcher.terminal_exec` (default `"foot -e"`) | Não |
| **Modo Calculadora** | Inexistente no código | `C.toggle` para `launcher.enable_calc_mode` (default `true`) | Não |
| **Mecanismo de Busca Web** | Inexistente no código | `C.chips` para `launcher.web_search_engine` (`duckduckgo`, `google`, `none`) | Não |
| **Comportamento da Tecla Tab** | Inexistente (hardcoded: cat) | `C.chips` para `launcher.tab_behavior` (`categories`, `navigate`, `autocomplete`) | Não |
| **Limpeza de Histórico de Uso** | Inexistente | `C.confirm_button` "Limpar histórico de uso" (`Store.set("ui.launcher.counts", {})`) | Não |
| **Boost de Frequência na Busca** | Inexistente (descarte total) | `C.toggle` para `launcher.score_frequency_boost` (default `true`) | Não |
| **Busca de Janelas Abertas** | Inexistente | `C.toggle` para `launcher.enable_windows_search` (default `true`) | Não |

---

## 5. Bugs e Fragilidades Críticas Mapeadas

```mermaid
flowchart TD
    subgraph DOCK_BUGS["Bugs Críticos no Dock"]
        B1["Desafixar todos os apps<br/>(Dock.luau:32-43)"] -->|stored == 0| R1["Restaura DEFAULT_PINNED<br/>(Terminal e Navegador forçados)"]
        B2["Fixar app em execução<br/>(Dock.luau:151)"] -->|exec = run.class| R2["Comando inválido gravado<br/>(launch:org.gnome.Nautilus falha)"]
        B3["Clique direito no fundo<br/>(Dock.luau:195)"] -->|zenith_dock 100%| R3["Abre Settings de tela cheia<br/>acidentalmente na base"]
    end

    subgraph LAUNCHER_BUGS["Fragilidades no Launcher"]
        F1["Digitação no campo de busca<br/>(Launcher.luau:276)"] -->|#search_term > 0| RF1["Descarte total da contagem<br/>(Frequência ignorada na busca)"]
        F2["Modo de comandos : ou ><br/>(Launcher.luau:251)"] -->|search_term = ''| RF2["Despejo de 2000 aplicativos<br/>desktop comuns abaixo do comando"]
        F3["Execução de comando CLI<br/>(crates/zenith-runtime:2206)"] -->|cmd: via spawn_detached| RF3["Execução sem terminal gráfico<br/>(htop, btop morrem silenciosamente)"]
    end
```

### 5.1. Resumo das Evidências de Bugs
1. **Desafixar todos restaura defaults:** [`config/zenith/overlays/Dock.luau:32-43`](config/zenith/overlays/Dock.luau#L32-L43) e [`settings/pages/dock.luau:40-42`](config/zenith/settings/pages/dock.luau#L40-L42).
2. **Fixar aplicativo aberto salva classe no lugar do comando executável:** [`config/zenith/overlays/Dock.luau:151`](config/zenith/overlays/Dock.luau#L151) e [`Dock.luau:120`](config/zenith/overlays/Dock.luau#L120).
3. **Trigger de Settings no fundo do Dock em tela inteira:** [`config/zenith/overlays/Dock.luau:195`](config/zenith/overlays/Dock.luau#L195).
4. **Descarte de frequência de uso quando busca está ativa:** [`config/zenith/overlays/Launcher.luau:276`](config/zenith/overlays/Launcher.luau#L276).
5. **Modo comando puxa e renderiza 2000 apps comuns:** [`config/zenith/overlays/Launcher.luau:251-258`](config/zenith/overlays/Launcher.luau#L251-L258).
6. **Comandos CLI rodam sem TTY:** [`config/zenith/overlays/Launcher.luau:319`](config/zenith/overlays/Launcher.luau#L319) e [`crates/zenith-runtime/src/lib.rs:2206`](crates/zenith-runtime/src/lib.rs#L2206).

---

## 6. Comparativo Técnico de Referência com Shells Maduras

| Capacidade | Zenith Shell Atual | Walker / Rofi / Fuzzel | Quickshell / Caelestia / end-4 | macOS Dock / Dash to Dock |
| :--- | :--- | :--- | :--- | :--- |
| **Modo Calculadora** | ❌ Inexistente | ✅ Rofi-calc / Walker calc | ✅ Avaliador JS/QML inline | ✅ Spotlight integrado |
| **Modo Janelas Abertas** | ❌ Inexistente | ✅ `rofi -show window` / Walker | ✅ Integrado via Hyprland IPC | ✅ Exposé / Mission Control |
| **Modo Terminal para CLI** | ❌ Inexistente (executa `sh -c`) | ✅ `$TERMINAL -e` com Shift+Enter | ✅ Terminal configurável | ❌ Spotlight básico |
| **Ranking Híbrido Texto+Uso** | ❌ Frequência descartada na busca | ✅ Fórmula combinada de score | ✅ Algoritmo fuzzy ponderado | ✅ MRU/MFU adaptativo |
| **Reordenação no Dock** | ❌ Impossível (ordem fixa) | N/A | ✅ Drag and drop reativo | ✅ Drag and drop nativo |
| **Resolução de Executável ao Fixar** | ❌ Salva `class` (bug) | N/A | ✅ Lookup em `.desktop` por class | ✅ Bundle ID resolution |
| **Indicador Multi-Janelas** | ❌ Apenas ponto simples | N/A | ✅ Múltiplos pontos / badges | ✅ Múltiplos pontos / números |
| **Ciclo de Janelas pelo Clique** | ❌ Foca apenas 1ª janela | N/A | ✅ Cicla entre janelas abertas | ✅ Cicla ou abre Mission Control |
| **Clique do Meio no Dock** | ⚠️ Destrutivo (fecha janela) | N/A | ✅ Abre nova instância | ✅ Abre nova instância |
| **Menu de Contexto no Dock** | ❌ Inexistente | N/A | ✅ Menu QML com ações ricas | ✅ Menu nativo completo |
| **Posicionamento da Borda** | ❌ Base fixa no Rust | N/A | ✅ Topo, base, esquerda, direita | ✅ Base, esquerda, direita |

---

## 7. Backlog Normativo de Execução

Plano de execução estruturado em **3 ondas sucessivas** com **3 tarefas cada** (total de 9 tarefas).
- **Escopos estritamente disjuntos** dentro de cada onda (sem colisões de arquivos).
- **Priorização do que não precisa de engine** (Ondas 1 e 2 são 100% Luau; Onda 3 lida com aprimoramentos do engine Rust e recursos avançados).
- **Regra de persistência:** Nenhuma tarefa da mesma onda toca em `config.json` junto com outra (apenas a Tarefa 1.3 toca em `config.json` em todo o backlog).

```mermaid
flowchart TD
    subgraph ONDA1["Onda 1 — Correções Críticas, Resiliência e Defaults (100% Luau)"]
        T11["T1.1: Correção do Bug de Pinagem e Ações do Dock<br/>(config/zenith/overlays/Dock.luau)"]
        T12["T1.2: Reordenação Visual e Gestão de Fixados<br/>(config/zenith/settings/pages/dock.luau)"]
        T13["T1.3: Consolidação dos Defaults Declarativos<br/>(config/zenith/config.json)"]
    end

    subgraph ONDA2["Onda 2 — Enriquecimento Funcional e UX do Launcher (100% Luau)"]
        T21["T2.1: Modos Calculadora, Web Search e Isolamento CLI<br/>(config/zenith/overlays/Launcher.luau)"]
        T22["T2.2: Controles de UX do Launcher e Limpeza de Histórico<br/>(config/zenith/settings/pages/launcher.luau)"]
        T23["T2.3: Navegação de Teclado Readline/Vim no Launcher<br/>(config/zenith/core/keys.luau)"]
    end

    subgraph ONDA3["Onda 3 — Gestão Multi-Janela, Ranking e Engine Rust"]
        T31["T3.1: Indicadores Multi-Janelas e Ciclo de Foco no Dock<br/>(config/zenith/overlays/Dock.luau)"]
        T32["T3.2: Acronym Matching e Tolerância a Typos no Rust<br/>(crates/zenith-services/src/launcher.rs)"]
        T33["T3.3: Parametrização de Autohide e Cor do Indicador no Engine<br/>(crates/zenith-wayland/src/lib.rs)"]
    end

    ONDA1 --> ONDA2 --> ONDA3
```

---

### Onda 1 — Correções Críticas, Resiliência e Defaults (100% Luau)

#### Tarefa 1.1: Correção do Bug de Pinagem, Resolução de Executáveis e Ações do Dock
- **Objetivo:**
  1. Corrigir o bug em que desafixar todos os aplicativos restaura `DEFAULT_PINNED` forçadamente: suportar lista vazia `{}` em `dock.pinned`.
  2. Corrigir o bug da fixação de aplicativo em execução: resolver o executável real (`exec`) via lookup no `Zenith.Services.Launcher` pela classe ou nome, em vez de salvar cegamente `run.class`.
  3. Remover o trigger de clique direito no container raiz `zenith_dock` que abria a janela de configurações em tela cheia ao clicar na base.
  4. Mudar a ação padrão do clique do meio de `closewindow` para `launch:<exec>` (abrir nova instância).
- **Arquivos:**
  - `config/zenith/overlays/Dock.luau`
- **Critério de Aceite:**
  - Desafixar todos os apps deixa o dock com 0 fixados sem restaurar defaults;
  - Fixar aplicativo aberto grava executável real no storage;
  - Clique do meio abre nova instância do app;
  - `test_clean_shell.py` e `test_luau_syntax.py` passam sem erros.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

#### Tarefa 1.2: Reordenação Visual e Gestão de Fixados na Página do Dock
- **Objetivo:**
  1. Adicionar botões de subir (󰁝) e descer (󰁅) na lista de aplicativos fixados em `settings/pages/dock.luau` para reorganização da ordem do dock.
  2. Adicionar componente de seleção de ação do clique do meio (`dock.middle_click_action`: nova instância, fechar janela, nenhum).
  3. Adicionar stepper de espaçamento entre ícones (`dock.gap`, 2 a 16px, default 4).
  4. Tratar graciosamente o estado vazio da lista sem quebrar a UI.
- **Arquivos:**
  - `config/zenith/settings/pages/dock.luau`
- **Critério de Aceite:**
  - Usuário consegue subir e descer a ordem dos aplicativos fixados na lista;
  - Opções de clique do meio e gap alteram as chaves no storage;
  - `test_settings_modular.py` passa com sucesso.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

#### Tarefa 1.3: Consolidação dos Defaults Declarativos de Dock e Launcher
- **Objetivo:**
  1. Sincronizar e consolidar todas as novas chaves normativas de comportamento e estilo de Dock e Launcher no schema de configuração declarativo central.
  2. Incluir defaults canônicos para `dock.gap`, `dock.middle_click_action`, `launcher.terminal_exec`, `launcher.enable_calc_mode`, `launcher.web_search_engine`, `launcher.score_frequency_boost` e `launcher.tab_behavior`.
- **Arquivos:**
  - `config/zenith/config.json`
- **Critério de Aceite:**
  - `config.json` contém todas as chaves declaradas e formatadas com tipagem estrita;
  - Execução de `zenith settings sync` preserva a integridade estrutural do JSON.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### Onda 2 — Enriquecimento Funcional e UX do Launcher (100% Luau)

#### Tarefa 2.1: Modos Calculadora, Web Search e Isolamento de Comandos no Launcher
- **Objetivo:**
  1. Implementar avaliador aritmético em Luau para expressões com prefixo `=` ou operadores matemáticos puros, exibindo card de resultado com cópia para o clipboard via `cmd:wl-copy`.
  2. Implementar card de fallback para busca na web no DuckDuckGo/Google quando `#filtered_apps == 0` e `#query > 0`.
  3. Isolar o modo de comandos (`:`, `>`, `!`): quando ativo, não listar os 2000 apps desktop comuns abaixo do comando.
  4. Adicionar suporte a `Shift+Enter` ou prefixo `$` para execução de comandos dentro do terminal configurado (`launcher.terminal_exec`).
- **Arquivos:**
  - `config/zenith/overlays/Launcher.luau`
- **Critério de Aceite:**
  - Digitar `= 15 * 60` exibe card "Resultado: 900" que copia para o clipboard;
  - Digitar termo inexistente exibe card de busca web;
  - Digitar `: htop` exibe apenas o card de comando sem despejar a lista inteira de apps;
  - `test_clean_shell.py` e testes de syntax passam.
- **Esforço:** M
- **Precisa de Engine Rust:** Não

#### Tarefa 2.2: Controles de UX do Launcher e Limpeza de Histórico nas Configurações
- **Objetivo:**
  1. Adicionar campo de texto para o comando de terminal padrão (`launcher.terminal_exec`, default `"foot -e"`).
  2. Adicionar botão `C.confirm_button` para expurgar o histórico de contagem de frequência (`ui.launcher.counts`).
  3. Adicionar toggles para ativação do modo calculadora e busca web.
  4. Adicionar seletor chips para o comportamento da tecla Tab (`launcher.tab_behavior`: `"categories"`, `"navigate"`, `"autocomplete"`).
- **Arquivos:**
  - `config/zenith/settings/pages/launcher.luau`
- **Critério de Aceite:**
  - Todos os novos controles renderizam na página de configurações do Launcher;
  - Limpeza de histórico reseta a chave no Store;
  - `test_settings_modular.py` passa sem regressões.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

#### Tarefa 2.3: Navegação de Teclado Readline/Vim no Launcher e Configuração de Atalhos
- **Objetivo:**
  1. Mapear atalhos de navegação de teclado estilo vim/readline em `core/keys.luau`: `Ctrl+J` e `Ctrl+N` para descer na seleção da lista; `Ctrl+K` e `Ctrl+P` para subir na seleção.
  2. Respeitar o comportamento configurado em `launcher.tab_behavior`: se diferente de `"categories"`, liberar a tecla `Tab` para que o engine navegue entre os itens executáveis em vez de trocar a categoria.
- **Arquivos:**
  - `config/zenith/core/keys.luau`
- **Critério de Aceite:**
  - Com o Launcher aberto, pressionar `Ctrl+J`/`Ctrl+K` move a linha selecionada para baixo/cima;
  - Atalhos existentes de troca de categoria via `Alt+1..6` continuam funcionando intactos.
- **Esforço:** P
- **Precisa de Engine Rust:** Não

---

### Onda 3 — Gestão Multi-Janela no Dock, Ranking e Engine Rust

#### Tarefa 3.1: Indicadores Multi-Janelas e Ciclo de Foco no Dock
- **Objetivo:**
  1. Renderizar múltiplos pontos de estado (ou badge contador discreto) quando `run.count > 1`, dando feedback visual imediato de quantas janelas estão ativas.
  2. Implementar ciclo sequencial de foco: se o app tiver múltiplas janelas, cliques subsequentes no ícone do dock alternam o foco entre as janelas abertas daquela classe (`Clients()`), em vez de apenas minimizar a primeira janela.
  3. Menu contextual leve ao clicar com botão direito: listar os títulos das janelas abertas para foco direto, além de opções de Nova Janela e Fixar/Desafixar.
- **Arquivos:**
  - `config/zenith/overlays/Dock.luau`
- **Critério de Aceite:**
  - Aplicativos com 2+ janelas exibem visualmente a multiplicidade;
  - Cliques sucessivos ciclam entre as janelas abertas;
  - Clique direito abre opções contextuais do app.
- **Esforço:** M
- **Precisa de Engine Rust:** Não

#### Tarefa 3.2: Acronym Matching e Tolerância a Typos no Serviço de Launcher do Engine
- **Objetivo:**
  1. Aprimorar a função `calculate_score` em `crates/zenith-services/src/launcher.rs` para suportar detecção de acrônimos de palavras (ex: `"gc"` pontua alto para `"Google Chrome"`, `"ff"` para `"Firefox"`).
  2. Implementar penalização gradual para transposições de caracteres adjacentes (tolerância leve a erros de digitação para termos curtos).
  3. Retornar o score bruto de relevância na estrutura de dados exportada para o Luau para viabilizar ranking composto com frequência de uso.
- **Arquivos:**
  - `crates/zenith-services/src/launcher.rs`
- **Critério de Aceite:**
  - Busca por "gc" retorna Google Chrome no topo;
  - Busca com pequena inversão de letras encontra o aplicativo pretendido;
  - Testes unitários do crate `zenith-services` passam.
- **Esforço:** M
- **Precisa de Engine Rust:** Sim

#### Tarefa 3.3: Parametrização de Autohide, Cor do Indicador e Borda da Tela no Engine Wayland
- **Objetivo:**
  1. Substituir o delay hardcoded de 350ms em `should_dock_hide` pelo valor lido da storage (`dock.autohide_delay_ms`).
  2. Desenhar a pílula do dock oculto em `draw_dock` respeitando a cor primária do tema do usuário em vez do valor estático `rgba(130, 170, 255, 120)`.
  3. Suportar posicionamento da âncora Wayland (`dock.position`: `"bottom"`, `"left"`, `"right"`), ajustando a geometria da camada layer-shell correspondente.
- **Arquivos:**
  - `crates/zenith-wayland/src/lib.rs`
- **Critério de Aceite:**
  - Delay de autohide obedece à configuração salva;
  - Indicador de dock oculto se harmoniza com a paleta do tema ativo;
  - Testes de headless e layer-shell passam.
- **Esforço:** G
- **Precisa de Engine Rust:** Sim
