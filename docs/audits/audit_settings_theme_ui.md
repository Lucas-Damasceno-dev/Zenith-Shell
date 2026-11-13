# Auditoria de Interface — Menu de Configurações & Design System (Zenith Shell)

> Status: auditoria histórica (Novembro 2026). Itens resolvidos desde então: geometria responsiva da janela de configurações (`settings/geometry.luau`) com layout fluido e modo compacto para resoluções abaixo de 900px, contraste WCAG 2.1 em modo claro com bordas reforçadas (≥ 3.0:1), componentes semânticos unificados (`C.slider`, `C.stepper`, `C.color_picker`), navegação modular com 29 páginas dedicadas isoladas por `pcall`, e persistência canônica em duas camadas (`config.json` ⊕ `storage.json`) com sincronização e descarte de overrides limpos.

> **Documento de Auditoria Técnica e Avaliação Heurística de UI/UX**  
> **Repositório:** Zenith-Shell (Wayland / Hyprland Desktop Shell)  
> **Escopo:** Central de Configurações (`settings/`), Design System (`core/theme.luau`), Componentes Modulares (`settings/components.luau`), Store Reativo (`core/store.luau`) e Páginas Dedicadas (`settings/pages/*.luau`).  
> **Data:** Novembro de 2026  
> **Status:** Concluído / Pronto para Revisão

---

## 1. Visão Geral & Contexto Arquitetural

A interface do **Zenith-Shell** passou pela transição para a **Arquitetura Limpa (Clean Slate)** orientada ao menu de configurações (*Settings-First*), reduzindo a base legada de centenas de arquivos para uma árvore declarativa em Luau com alta modularidade, tipagem estrita (`--!strict`), desacoplamento estrito entre a engine Rust v3 e os scripts de usuário, e garantia de hot-reload determinístico.

Esta auditoria inspecionou a conformidade do design system, a consistência de papéis de cor e contrastes WCAG 2.1, a ergonomia dos componentes modulares de formulário, a usabilidade da navegação e busca, o ciclo de vida da persistência em duas camadas (`config.json` ⊕ `storage.json`) e a experiência do usuário na personalização da shell.

---

## 2. Design System & Papéis de Cor (`core/theme.luau`)

### 2.1. Mapeamento de Papéis Semânticos e Conformidade

O design system estabelece 17 papéis semânticos universais (`ROLE_KEYS` em [`core/theme.luau:173-177`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/core/theme.luau#L173-L177)):
- `background`, `surface`, `surface_container_low`, `surface_variant`, `surface_container_high` (camadas de elevação e superfícies);
- `primary`, `on_primary`, `primary_container` (destaques, texto sobre destaque e fundos de seleção translúcidos);
- `secondary`, `tertiary` (acentos auxiliares);
- `text`, `text_muted` (hierarquia tipográfica);
- `border`, `outline` (divisórias sutis e contornos contrastantes);
- `error`, `warning`, `success` (estados e alertas semânticos);
- Utilitários derivados: `Theme.hover` (véu translúcido sob o cursor) e `ephemeral:theme.focus` (anel de foco para navegação por teclado).

**Auditoria de Hex Hardcoded:**
A varredura estática confirmou que **nenhum valor hexadecimal arbitrário está hardcoded** em `config/zenith/settings/` ou nas 26 páginas de configuração. Todas as superfícies consom estritamente os papéis do `Theme`.

Porém, foi identificada **uma exceção crítica no próprio módulo de tema**:
- Em [`core/theme.luau:203`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/core/theme.luau#L203):
  ```luau
  if is_hex(accent) then
      Theme.primary = accent
      Theme.on_primary = if luminance(accent) > 0.35 then BUILTIN.dark.on_primary else "#ffffff"
  end
  ```
  O valor `"#ffffff"` está hardcoded como fallback de `on_primary`, em vez de utilizar o token semântico da paleta correspondente (`BUILTIN.light.on_primary` ou `#eff1f5`), além de adotar um limiar fixo de luminância (0.35) que falha em calcular a relação de contraste ideal para cores médias.

---

### 2.2. Avaliação de Contraste WCAG 2.1 (Escuro vs Claro)

Foram calculadas as razões de contraste segundo o algoritmo de luminância relativa WCAG 2.1 para todas as combinações de superfície e texto nos temas **Catppuccin Mocha** (escuro) e **Catppuccin Latte** (claro):

| Papel de Texto | Fundo Aplicado | Catppuccin Mocha (Dark) | Status Dark | Catppuccin Latte (Light) | Status Light |
| :--- | :--- | :---: | :---: | :---: | :---: |
| `text` | `background` | **12.14 : 1** | AAA | **7.06 : 1** | AAA |
| `text` | `surface_variant` (cartões) | **10.26 : 1** | AAA | **6.27 : 1** | AA |
| `text` | `surface_container_high` | **8.69 : 1** | AAA | **6.04 : 1** | AA |
| `text_muted` | `background` | **7.89 : 1** | AAA | **4.37 : 1** | ⚠️ Falha AA normal (<4.5) |
| `text_muted` | `surface_variant` (cartões) | **6.67 : 1** | AA | **3.88 : 1** | ❌ **FAIL WCAG AA** (<4.5) |
| `text_muted` | `surface_container_high` | **5.65 : 1** | AA | **3.73 : 1** | ❌ **FAIL WCAG AA** (<4.5) |
| `primary` | `background` | **8.64 : 1** | AAA | **4.79 : 1** | AA |
| `primary` | `surface_variant` (cartões) | **7.31 : 1** | AAA | **4.25 : 1** | ❌ **FAIL WCAG AA** (<4.5) |
| `primary` | `surface_container_high` | **6.19 : 1** | AA | **4.09 : 1** | ❌ **FAIL WCAG AA** (<4.5) |
| `secondary` | `background` | **9.81 : 1** | AAA | **2.81 : 1** | ❌ **FAIL WCAG AA** |
| `warning` | `background` | **13.81 : 1** | AAA | **2.31 : 1** | ❌ **FAIL GRAVE** |
| `success` | `background` | **11.81 : 1** | AAA | **2.96 : 1** | ❌ **FAIL GRAVE** |
| `on_primary` | `primary` (botão de destaque) | **9.23 : 1** | AAA | **4.79 : 1** | AA (mínimo) |

#### Diagnóstico Crítico de Acessibilidade no Modo Claro:
1. **Legibilidade de Textos Secundários nos Cartões:** Em modo claro, `text_muted` (`#6c6f85`) sobre os cartões `surface_variant` (`#e1e4eb`) atinge apenas **3.88 : 1**, reprovando o critério WCAG AA para textos de corpo e legenda (que na shell operam entre 10px e 12px). Como legendas, descrições de seção e hints dependem de `text_muted`, a legibilidade fica severamente comprometida sob luz ambiente alta.
2. **Estados Semânticos Ilegíveis no Modo Claro:** `warning` (`#df8e1d`) e `success` (`#40a02b`) possuem contraste inferior a **3:1** contra o fundo claro (`#eff1f5`), tornando alertas, selos de modificação na sidebar e indicadores de status quase invisíveis.
3. **Acentos Nomeados (`ACCENTS`) como Texto:** No modo escuro, todos os 10 acentos (`mauve`, `lavender`, `blue`, etc.) mantêm contraste acima de 7.5:1. No modo claro, acentos como `lavender` (2.81:1), `sapphire` (2.78:1), `teal` (3.31:1), `green` (2.96:1), `peach` (2.64:1) e `pink` (2.34:1) falham para uso em rótulos sobre fundo claro.

---

### 2.3. Consistência das Escalas de Tipografia e Cantos

A especificação normativa define escalas rígidas em [`core/theme.luau:86-87`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/core/theme.luau#L86-L87):
- **Tipografia:** `caption = 10`, `label = 11`, `body = 12`, `title = 14`, `headline = 16`, `display = 20`. Proibido texto < 10px.
- **Cantos:** `xs = 4`, `sm = 6`, `md = 8`, `lg = 12`, `xl = 16`, `full = 999`.

#### Desvios Identificados de Tipografia (Tamanhos Hardcoded):
Embora os componentes utilizem `Theme.font.*` na maioria dos textos, identificamos **27 ocorrências de `font_size` numérico hardcoded** (especialmente valores 13px e 15px, inexistentes na escala oficial):
1. **Ícones com tamanho 13px arbitrário em [`settings/components.luau`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau):**
   - [`components.luau:232, 238`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L232-L238): Ícone de toggle e caixa de seleção (`font_size = 13`).
   - [`components.luau:262`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L262): Ícone em `C.button` (`font_size = 13`).
   - [`components.luau:287, 317`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L287-L317): Glifos `−`/`+` e ícone do stepper (`font_size = 13`).
   - [`components.luau:573`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L573): Ícone em `C.text_field` (`font_size = 13`).
   - [`components.luau:641`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L641): Ícone em `C.confirm_button` (`font_size = 13`).
   - [`components.luau:770`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L770): Ícone em `C.slider` (`font_size = 13`).
2. **Ícones com tamanho 13px e 15px em [`settings/init.luau`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/init.luau):**
   - [`init.luau:144-145`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/init.luau#L144-L145): `font_size = if compact then 14 else 15` e `if compact then 12 else 13` nos itens da sidebar.
   - [`init.luau:252, 273, 294`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/init.luau#L252-L294): Ícones das ações de cabeçalho (desfazer, refazer, fechar) com `font_size = 13`.
   - [`init.luau:344`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/init.luau#L344): Ícone de marca da shell com `font_size = 15`.
3. **Páginas de Configurações:**
   - [`settings/pages/appearance.luau:95`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/pages/appearance.luau#L95): `font_size = 13` no ícone de destaque.
   - [`settings/pages/bar.luau:121`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/pages/bar.luau#L121): `font_size = 13` no seletor de abas.

#### Desvios Identificados de Cantos (Border Radius Hardcoded):
- [`settings/components.luau:520`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L520): `border_radius = 4` (deveria usar `Theme.radius.xs` ou `full`).
- [`settings/init.luau:128, 148, 424`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/init.luau#L128-L424): `border_radius = 3` nos badges compactos e indicadores circulares de modificação (deveria usar `Theme.radius.full`).
- [`settings/pages/bar.luau:42`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/pages/bar.luau#L42): `border_radius = 2` na miniatura de wireframe.

---

## 3. Biblioteca de Componentes Modulares (`settings/components.luau`)

### 3.1. Ergonomia e Clareza dos Controles de Formulário

#### A. Sliders (`C.slider`, [`components.luau:751-800`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L751-L800))
- **Pontos Fortes:** Atualização em tempo real via `Zenith.Slider`, suporte a função de formatação customizada (`fmt`, ex: `120%`, `1.5 s`), snap matemático com passo configurável e mitigação de imprecisão de ponto flutuante binário (`snapped = math.floor(snapped * 1000 + 0.5) / 1000`). Fusão automática de eventos sucessivos em ≤ 1s no histórico de undo do `Store`.
- **Oportunidades de Refinamento:**
  - *Ausência de Ajuste Fino (+/−):* Para sliders de alta sensibilidade (ex: escalas de 0.75 a 1.50 com passo 0.05 em [`pages/appearance.luau:164`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/pages/appearance.luau#L164)), o ajuste por arraste em touchpads ou mouses de alta resolução é impreciso. A adição de pequenos botões de micropasso ou clique direto no rótulo de valor aumentaria a precisão.
  - *Falta de Rótulos de Limites:* O slider exibe apenas o valor atual à direita do rótulo, sem indicar visualmente os limites mínimo e máximo nas extremidades do trilho, exigindo que o usuário arraste até o fim para descobrir os extremos permitidos.

#### B. Steppers (`C.stepper`, [`components.luau:269-346`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L269-L346))
- **Pontos Fortes:** Excelente integração de botões de incremento/decremento com chips rápidos (`quick`, ex: `{ 32, 40, 48, 56 }`), permitindo saltar instantaneamente para os presets mais comuns.
- **Oportunidades de Refinamento:**
  - *Vazamento de Domínio no Componente Genérico:* Na linha 323 ([`components.luau:323`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L323)):
    ```luau
    Zenith.Text({ text = if v >= 999 then "pílula" else tostring(v), ... })
    ```
    O componente genérico assume que qualquer valor numérico `>= 999` representa um raio de canto do tipo "pílula". Se outro controle numérico (ex: timeout em milissegundos) atingir 999, exibirá a palavra "pílula". O rótulo especial deve ser parametrizado por callback opcional de formatação.
  - *Área de Toque dos Botões:* Os botões `−` e `+` possuem dimensões de 28×28px. Aumentar para 32×32px proporcionaria maior conforto ergonômico.

#### C. Toggles (`C.toggle`, [`components.luau:190-242`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L190-L242))
- **Pontos Fortes:** O azulejo inteiro é interativo, com contraste claro entre o estado desligado (`Theme.surface`) e ligado (`Theme.primary_container` com borda `Theme.primary`). Transição suave (`fade`) na troca do ícone (`󰄲` / `󰄱`).
- **Oportunidades de Refinamento:**
  - *Truncamento Cego de Hints:* Tanto o rótulo quanto o hint usam `truncate = true`. Em telas com escala elevada ou grids de 2 colunas, se o hint for truncado com "…", o usuário não tem como visualizar a explicação completa por falta de `tooltip` associado.

---

### 3.2. Comportamento de Componentes Complexos

#### A. Seletor de Cores (`C.color_picker`, [`components.luau:809-917`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L809-L917))
- **Pontos Fortes:** Oferece swatches rápidos baseados na paleta Catppuccin, caixa de amostra da cor resolvida ao vivo e campo para entrada de valores hexadecimais arbitrários (com expansão de shorthand `#rgb` para `#rrggbb`).
- **Problemas de UX Diagnosticados:**
  1. *Falta de Feedback em Entrada Inválida:* Se o usuário digitar caracteres não-hexadecimais ou um hex incompleto (ex: 4 ou 5 dígitos), o submit falha silenciosamente ([`components.luau:904-909`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L904-L909)). Não há borda vermelha, mensagem de erro ou aviso indicando que a cor foi rejeitada.
  2. *Perda de Alteração ao Clicar Fora:* A gravação depende estritamente do evento `on_submit` (teclar Enter). Se o usuário colar ou digitar o hex e clicar em outra categoria ou fechar a janela, o valor digitado é perdido sem aviso.
  3. *Ausência de Roda/Gradiente de Cores:* Para além dos 10 swatches pré-definidos, o usuário precisa digitar o código hexadecimal de cor externamente. Um seletor de espectro contínuo simplificaria a exploração visual.

#### B. Quadro de Vagas por Arrastar (`C.drag_board`, [`components.luau:943-1065`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L943-L1065))
- **Pontos Fortes:** Visualização intuitiva das 3 seções (Esquerda, Centro, Direita) × 3 vagas cada. Suporte nativo a arrastar e soltar (`drag_id` e `on_drop`). Fichas arrastáveis funcionam com clique duplo/simples para navegação direta à página de opções do widget. Área dedicada "OCULTOS" com feedback de remoção (`hover_border_color = Theme.error`).
- **Problemas de UX Diagnosticados:**
  1. *Desalinhamento Vertical por Wrap:* Cada vaga possui `direction = "row", flex_wrap = "wrap"`. Se a Seção Esquerda / Vaga 1 contiver 3 widgets volumosos e a Seção Centro / Vaga 1 contiver 1 widget, a primeira caixa expande verticalmente, quebrando o alinhamento horizontal com as vagas 1 das colunas vizinhas.
  2. *Falta de Placeholder Durante o Voo:* Durante o arraste, o alvo sob o cursor altera a borda (`hover_border_color = Theme.primary`), mas não há abertura de espaço ou indicador visual de onde a ficha cairá entre as fichas já existentes na vaga.

#### C. Cartão de Alocação Compacto (`C.placement_card`, [`components.luau:410-556`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L410-L556))
- **Pontos Fortes:** Serve como alternativa ergonômica acessível ao drag-and-drop, permitindo alocar seções e vagas com cliques discretos e reordenar itens com setas cima/baixo (`Widgets.move`).
- **Oportunidades de Refinamento:** Quando múltiplos widgets ocupam a mesma vaga, os botões de movimentação não informam a posição atual (ex: "Posição 2 de 3"), exigindo que o usuário infira a ordem visualmente na barra.

#### D. Prévias ao Vivo (`C.preview` e `C.overlay_preview`, [`components.luau:60-95, 920-939`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L60-L95))
- **Pontos Fortes:** Reutilizam os próprios nós de renderização dos widgets e overlays (`Overlay.preview()`) ativando o modo de prévia (`Overlay.is_preview() == true`), garantindo fidelidade absoluta de pixels e bloqueando comandos reais perigosos (ex: suspender/desligar no overlay Power).

---

### 3.3. Transições de Página e Feedback de Persistência

- **Transições Visuais:** Todas as páginas utilizam `transition = { key = id, kind = "slide" }` em [`components.luau:52`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L52), proporcionando um deslize fluido baseado em física de molas ao alternar categorias na barra lateral.
- **Botões Destrutivos com Confirmação (`C.confirm_button`, [`components.luau:611-645`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L611-L645)):**
  - Implementação elegante sem modais bloqueantes: o primeiro clique arma o botão por 5 segundos no storage efêmero (`ephemeral:settings.confirm`), alterando cor para `Theme.error` e texto para "Confirmar: [Ação]". O segundo clique dentro do prazo dispara a ação. Se expirar, desarma silenciosamente.

---

## 4. Navegação, Orquestração & Ergonomia do Hub (`settings/init.luau`)

### 4.1. Geometria da Janela e Acomodação em Diferentes Monitores

A janela principal das Configurações possui geometria rígida em [`settings/init.luau:301-302`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/init.luau#L301-L302):
- Largura: `1040 px`
- Altura: `660 px`
- Sidebar: `220 px`
- Área de conteúdo: `740 px` de largura útil nos cartões (`CONTENT_W`).

**Diagnóstico Ergonômico:**
Em telas de notebooks comuns (ex: 1366×768 ou 1920×1080 com escala de display do Wayland em 1.25x/1.5x), uma janela fixa de 660px de altura somada às margens de tela e barra de status superior pode exceder o espaço vertical disponível, provocando clipping ou corte de cabeçalhos caso a escala de interface `appearance.uiScale` esteja acima de 1.0. A janela deve consultar o tamanho do monitor via `Zenith.current_output()` ou limitar sua altura a uma porcentagem da viewport.

---

### 4.2. Busca Global de Configurações (`Registry.search`)

A busca implementada em [`settings/registry.luau:114-148`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/registry.luau#L114-L148) possui excelente desempenho:
- Normaliza acentos diacríticos (`Registry.normalize`) e ignora maiúsculas/minúsculas.
- Divide a consulta em tokens independentes (`string.gmatch(q, "%S+")`).
- Atalho global `Ctrl+F` foca imediatamente no campo de busca (`focus:settings_search_input`).

#### 🚨 Lacuna Crítica Diagnosticada na Busca:
Ao analisar [`bar/widgets.luau:35-53`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/bar/widgets.luau#L35-L53), constatou-se que **nenhum dos 19 widgets nativos declara o campo `keywords`**. Apenas as categorias gerais de [`settings/registry.luau:37-59`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/registry.luau#L37-L59) e instâncias de widgets customizados possuem termos de busca extras.

Como resultado, a busca falha para termos sinônimos básicos do dia a dia do usuário:
- Buscar por *"som"*, *"áudio"*, *"pipewire"* ou *"fone"* **não encontra** o widget Volume (apenas o termo literal "volume" dá match).
- Buscar por *"wifi"*, *"ethernet"* ou *"ip"* **não encontra** o widget Rede.
- Buscar por *"carga"*, *"notebook"* ou *"alimentação"* **não encontra** o widget Bateria.
- Buscar por *"música"*, *"player"* ou *"spotify"* **não encontra** o widget Mídia.
- Buscar por *"temperatura"*, *"previsão"* ou *"tempo"* **não encontra** o widget Clima.
- Buscar por *"memória"*, *"armazenamento"*, *"hd"* ou *"ssd"* **não encontra** o widget Disco.
- Buscar por *"vídeo"* ou *"captura"* **não encontra** o widget Gravação.

---

### 4.3. Indicadores de Modificação e Fluxo de Restauração

- **Selo na Barra Lateral:** Cada item da sidebar exibe um indicador circular discreto (5×5px) na cor `Theme.warning` ([`init.luau:148`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/init.luau#L148)) quando a categoria possui overrides em relação ao `config.json`.
- **Status Geral no Rodapé:** O rodapé da sidebar exibe o total agregado de alterações pendentes ("N alterações pendentes" / "Igual ao config.json") e serve como atalho clicável direto para a página de Sistema ([`init.luau:406-440`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/init.luau#L406-L440)).
- **Botão "Restaurar página (N)":** Presente no cabeçalho superior direito ([`init.luau:277-280`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/init.luau#L277-L280)), utiliza confirmação em dois cliques para limpar apenas os prefixos da página ativa via `Registry.reset(active)`.
- **Desfazer / Refazer:** O cabeçalho exibe o botão contextual com o rótulo legível da última ação (ex: "Desfazer: Relógio › show_seconds" ou "Desfazer: Formato Island"), operando via atalhos universais `Ctrl+Z` e `Ctrl+Shift+Z` / `Ctrl+Y`.

---

## 5. Persistência, Overrides & Perfis (`core/store.luau` & `settings/pages/system.luau`)

### 5.1. Arquitetura de Persistência em Duas Camadas

O modelo de persistência implementado no Zenith Shell é tecnicamente exemplar:
1. **Camada Declarativa (`config.json`):** Arquivo estático base, versionado no repositório do usuário.
2. **Camada de Sobrescrita de Runtime (`$XDG_STATE_HOME/zenith/storage.json`):** Armazena estritamente o delta de modificações em relação ao `config.json`.
3. **Mapeamento de Objetos e Remoção de Overrides Idênticos:** O motor Rust garante que salvar um valor idêntico ao default do `config.json` poda a chave do `storage.json`, fazendo a página deixar de constar como modificada.
4. **Isolamento de Estado Volátil:** Prefixes `ui.*` persistem apenas em disco local (abas ativas, seleção de categoria), enquanto `ephemeral:*` (consultas de busca, confirmações armadas) e `temp:*` residem puramente em memória RAM.

---

### 5.2. Análise da Página de Sistema (`settings/pages/system.luau`)

A página de Sistema e Backup ([`settings/pages/system.luau`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/pages/system.luau)) provê controle centralizado de toda a camada de persistência:
- **Promoção Segura:** O botão "Salvar no config.json" dispara `Store.sync_to_config()` (`zenith settings sync`), gravando os overrides diretamente no arquivo base de forma atômica.
- **Descarte em Massa:** Botão "Descartar tudo" com confirmação em dois cliques, agrupado em um único lote desfazível (`Store.batch("Descartar tudo", ...)`).
- **Inspeção Granular de Chaves:** Lista todas as chaves alteradas com seus caminhos pontuados, valores truncados e botão individual `󰑓` para restaurar chave a chave.
- **Gerenciador de Perfis:** Criação de perfis nomeados salvos em `$XDG_STATE_HOME/zenith/profiles/<nome>.json`, com carregamento desfazível em um único passo (`Ctrl+Z` reverte a aplicação de um perfil inteiro).

#### Oportunidades de Refinamento na Página de Sistema:
- *Agrupamento de Chaves por Módulo:* A seção "Chaves Alteradas" apresenta uma lista alfabética plana. Quando há mais de 15 alterações, a navegação se torna densa. Agrupar as chaves por módulos (`Barra`, `Aparência`, `Dock`, `Serviços`) facilitaria a leitura.
- *Feedback Visual após Sincronização:* Ao clicar em "Salvar no config.json", o número de alterações zera instantaneamente, mas a ausência de um toast temporário ("Configuração gravada em config.json com sucesso") deixa o usuário na dúvida se a operação em disco concluiu.
- *Exportação/Importação Externa de Perfis:* Os perfis ficam restritos ao diretório de estado local. Uma opção de exportar/importar arquivos `.json` permitiria compartilhar configurações entre máquinas.

---

## 6. Resumo Executivo & Backlog Priorizado

### 6.1. Resumo Executivo de Diagnóstico

A central de configurações e o design system do Zenith Shell exibem maturidade arquitetural notável: desacoplamento rigoroso via `settings/registry`, ausência de valores hexadecimais dispersos pelo código, tratamento de erros resiliente com `pcall` em cada página, sistema reativo sem polling e suporte avançado a desfazer/refazer com batches atômicos.

Os principais pontos que necessitam de intervenção concentram-se na **acessibilidade cromática do tema claro (Catppuccin Latte)**, na **ausência de palavras-chave de busca nos widgets nativos** e na **padronização rigorosa de tokens de tipografia (eliminando tamanhos 13px e 15px hardcoded)**.

---

### 6.2. Backlog Priorizado de Melhorias

#### 🔴 [Crítico] — Acessibilidade Cromática e Contraste WCAG
1. **Correção do Contraste de Textos e Estados no Modo Claro (`core/theme.luau`):**
   - Ajustar o token `text_muted` no Catppuccin Latte de `#6c6f85` para `#51576d` ou `#4c4f69`, elevando a razão de contraste sobre `surface_variant` acima do limiar obrigatório de **4.5 : 1** (atualmente em 3.88:1).
   - Ajustar as cores semânticas de estado no modo claro: `warning` (atualmente 2.31:1) e `success` (atualmente 2.96:1) para tons mais escuros (ex: `#8a5a00` para aviso e `#1e6e18` para sucesso), assegurando legibilidade de alertas e selos.
   - Refatorar o cálculo de `Theme.on_primary` ([`theme.luau:203`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/core/theme.luau#L203)): substituir a condicional com `#ffffff` hardcoded por uma comparação real de contraste entre as cores escura (`#11111b`) e clara (`#eff1f5`) da paleta ativa contra a cor de destaque escolhida.

#### 🟡 [Melhoria de UX] — Usabilidade, Busca e Controles
2. **Preenchimento das Palavras-Chave de Busca dos Widgets (`bar/widgets.luau`):**
   - Declarar explicitamente sinônimos em `keywords` para todos os 19 widgets nativos da barra (ex: `volume` com "som áudio pipewire fone mixer", `network` com "wifi rede ethernet internet ip", `battery` com "carga notebook energia bateria", `weather` com "clima tempo temperatura previsão", `disk` com "disco armazenamento hd ssd espaço").
3. **Resiliência e Feedback do Seletor de Cores (`C.color_picker`):**
   - Adicionar indicação visual de erro (borda `Theme.error` ou mensagem explicativa) quando o usuário digitar um valor hexadecimal inválido no campo de texto.
   - Salvar a cor digitada tanto no `on_submit` (Enter) quanto na perda de foco ou fechamento da janela.
4. **Desacoplamento do Stepper Numérico (`C.stepper`):**
   - Remover a regra de domínio fixa `if v >= 999 then "pílula"` em [`components.luau:323`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau#L323). Substituir por um callback opcional de formatação `fmt(v: number): string`.
5. **Micropassos nos Sliders Contínuos (`C.slider`):**
   - Adicionar botões auxiliares compactos de micropasso (`−` / `+`) nas laterais dos sliders de precisão (como escalas de interface e fontes) para facilitar o ajuste fino sem depender exclusivamente de arrastar o ponteiro.

#### 🟢 [Polimento Estético] — Design Tokens e Coesão Visual
6. **Eliminação de `font_size` e `border_radius` Hardcoded:**
   - Substituir os 27 literais numéricos de `font_size = 13` e `15` em [`components.luau`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/components.luau) e [`settings/init.luau`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/config/zenith/settings/init.luau) pelos tokens semânticos `Theme.font.label` (11px), `Theme.font.body` (12px) ou `Theme.font.title` (14px).
   - Substituir os literais de cantos `border_radius = 3` e `4` pelos tokens correspondentes `Theme.radius.full` ou `Theme.radius.xs`.
7. **Agrupamento Modular de Chaves na Página de Sistema (`system.luau`):**
   - Agrupar a lista plana de overrides em blocos sanfonados ou categorias (`Barra`, `Aparência`, `Dock`, `Serviços`), exibindo a contagem por seção.
8. **Feedback Visual de Sincronização:**
   - Exibir mensagem temporária ou indicador de confirmação verde ao clicar em "Salvar no config.json", assegurando ao usuário que a gravação atômica em disco foi concluída.

#### 💡 [Ideia Futura] — Recursos Avançados
9. **Seletor de Cores com Gradiente 2D / HSL:**
   - Integrar um canvas visual ou slider de matiz/saturação/luminosidade no `color_picker` para seleção intuitiva sem exigir digitação de código hexadecimal.
10. **Geometria Dinâmica Responsiva da Janela:**
    - Ajustar a largura e altura da janela de Configurações dinamicamente conforme a resolução reportada pelo compositor Wayland para o monitor ativo (`Zenith.current_output()`), prevenindo sobreposição em monitores compactos.
11. **Exportação e Importação de Perfis em Arquivo:**
    - Permitir exportar perfis salvos para arquivos externos selecionáveis (ex: `zenith-profile-dark.json`) para backup e compartilhamento entre sistemas.

---

## 7. Rastreabilidade & Validação

- **Relatório Gerado:** [`docs/audits/audit_settings_theme_ui.md`](file:///home/lucas/.local/state/agy-delegate/worktrees/audit-settings/docs/audits/audit_settings_theme_ui.md)
- **Integridade do Código:** Zero arquivos em `config/zenith/` alterados (auditoria puramente não-invasiva).
- **Quality Gates Aprovados:**
  - `python3 tests/test_settings_modular.py` (Exit Code 0)
  - `python3 tests/test_clean_shell.py` (Exit Code 0)
