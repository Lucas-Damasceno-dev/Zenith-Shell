# Relatório de Auditoria de Interface — Barra & Widgets (Zenith Shell)

> Status: auditoria histórica (08/11/2026). Itens resolvidos desde então: integração dos widgets `control_center` e `usb` na barra (totalizando 21 widgets integrados em `bar/widgets.luau`), tipagem estrita `--!strict` e moldura unificada `Common.frame` em todos os widgets, notch_hugger adaptativo para telas estreitas (base min(46%, 680) sem `max_width`), reatividade fina com `deps` em `bar/widgets.luau`, e ação de clique padrão em telemetria abrindo `popup:toggle:SystemMonitor`.

> **Data:** 08/11/2026  
> **Escopo:** `config/zenith/bar/` (10 presets de formato + 4 experimentais, 19 widgets nativos + custom, sistema de vagas 3×3 e moldura `Common.frame`)  
> **Status:** Concluído / Diagnóstico Técnico & Ergonômico

---

## 1. Resumo Executivo & Metodologia

A presente auditoria avaliou a camada declarativa da barra do Zenith Shell (`config/zenith/bar/`), cobrindo o orquestrador (`init.luau`), o catálogo de formatos (`formats.luau`), a moldura unificada (`common.luau`), o registro reativo (`widgets.luau`), o widget dinâmico (`custom.luau`) e os 19 widgets integrados.

### Metodologia de Inspeção
1. **Inspeção Estática & AST:** Rastreamento de chamadas de primitivas (`Zenith.Box`, `Zenith.Text`, `Common.frame`), verificação de propagação de propriedades flexbox (`flex_grow`, `flex_basis`, `truncate`, `min_width`) e contratos de chave no `Store`.
2. **Auditoria Geométrica:** Análise dimensional cruzada de alturas, raios de borda, margens espelhadas e paddings entre os 14 presets em diferentes resoluções (1080p, 1440p, 4K e Ultra-wide 21:9/32:9).
3. **Auditoria de Acessibilidade & Contraste:** Verificação de contraste de cores (WCAG 2.1 AA/AAA) nos papéis do design system (`core/theme.luau` - Catppuccin Mocha/Latte e Matugen) contra fundos de ilha e wallpapers transparentes.
4. **Verificação Ergonômica:** Mapeamento de gatilhos interativos (`on_click`, `on_right_click`, `on_middle_click`, `on_scroll_*`) e coerência entre ações reais e descrições de tooltips.

---

## 2. Auditoria dos Presets de Formato (`formats.luau` & `init.luau`)

### 2.1. Matriz Dimensional dos 14 Presets

| Preset | Status | Shape | Altura | Margens (T/B/H) | Raio (T/B) | Pad (H/V) | Gap | Borda | Scope Ativo |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| `continuous` | Normativo | `bar` | 32px | 0 / 0 / 0 | 0 / 0 | 14 / 0 | 8px | 0px | `root_bg` |
| `floating` | Normativo | `bar` | 36px | 8 / 0 / 12 | 14 / 14 | 14 / 4 | 8px | 1px | `root_bg` |
| `island` | Normativo | `capsule` | 36px | 8 / 0 / 0 | 999 / 999 | 20 / 4 | 10px | 1px | `root_bg`, `auto_width_center` |
| `compact` | Normativo | `bar` | 24px | 4 / 0 / 8 | 8 / 8 | 8 / 2 | 6px | 1px | `root_bg`, `compact_mode` |
| `split_islands` | Normativo | `bar` | 36px | 8 / 0 / 12 | 12 / 12 | 0 / 0 | 8px | 1px | `section_bg` |
| `segmented` | Normativo | `bar` | 36px | 8 / 0 / 12 | 10 / 10 | 0 / 0 | 6px | 1px | `widget_bg` |
| `corner_hud` | Normativo | `bar` | 36px | 8 / 0 / 12 | 12 / 12 | 0 / 0 | 8px | 1px | `section_bg`, `hide_center` |
| `notch_hugger` | Normativo | `notch` | 32px | 0 / 0 / 0 | 0 / 16 | 20 / 4 | 8px | 1px | `root_bg`, `auto_width_center` |
| `asymmetric` | Normativo | `bar` | 36px | 6 / 0 / 12 | 12 / 12 | 0 / 0 | 8px | 1px | `asymmetric_left_bg` |
| `autohide_dock` | Normativo | `capsule` | 38px | 0 / 0 / 16 | 16 / 16 | 16 / 4 | 8px | 1px | `root_bg`, `auto_width_center`, `autohide` |
| `caelestia` | Construção | `flush` | 36px | 0 / 0 / 0 | 0 / 16 | 16 / 2 | 10px | 1px | `root_bg` |
| `split_notches` | Construção | `split_notches` | 36px | 0 / 0 / 14 | 0 / 16 | 14 / 2 | 10px | 1px | `section_bg` |
| `bezel_concave` | Construção | `bezel_concave`| 36px | 0 / 0 / 0 | 0 / 16 | 20 / 2 | 10px | 1px | `root_bg` |
| `bezel_rails` | Construção | `bezel_rails` | 36px | 0 / 0 / 0 | 0 / 16 | 20 / 2 | 10px | 1px | `root_bg` |

---

### 2.2. Diagnósticos de Consistência Geométrica

1. **Margem Inferior Nula em Presets Flutuantes (`formats.luau:86, 171, 199, 227, 285`):**
   - **Problema:** Os presets `floating`, `split_islands`, `segmented`, `corner_hud` e `asymmetric` definem `margin_top = 8` (ou 6), mas deixam `margin_bottom = 0`.
   - **Impacto Visual:** Na camada LayerShell (`init.luau:302`), a altura total reservada da superfície é `height + margin_top + margin_bottom`. Como `margin_bottom = 0`, as janelas lado a lado (tiled windows do Hyprland) colam diretamente na quina arredondada inferior da barra (`radius_bottom = 12..14px`), criando uma colisão estética severa entre o retângulo reto da janela e a quina arredondada da barra, sem respiro visual.
   - **Recomendação:** Definir `margin_bottom = 8` (simétrico a `margin_top`) em todos os formatos flutuantes para garantir gap consistente com as janelas.

2. **Inconsistência de Margem Superior no Preset `asymmetric` (`formats.luau:283`):**
   - **Problema:** `asymmetric` define `margin_top = 6`, enquanto todos os outros presets flutuantes usam `margin_top = 8`.
   - **Impacto Visual:** Quebra de harmonia ao alternar formatos e alinhamento vertical deslocado em 2px sem justificativa geométrica.
   - **Recomendação:** Padronizar `margin_top = 8`.

3. **Paddings Geométricos Ignorados em Presets de Ilha (`init.luau:145-146` vs `formats.luau`):**
   - **Problema:** Quando `section_background = true` (ex: `split_islands`, `corner_hud`, `split_notches`), `make_cluster_container` calcula o padding horizontal interno via constante fixa:  
     `local c_pad_h = sc(if has_bg then (if is_compact then 10 else 14) else 4)`.
   - **Impacto:** O valor `padding_horizontal` declarado em `geometry` (ou ajustado pelo usuário na aba Geometria das Configurações) só afeta a faixa raiz (`zenith_bar_strip`), que é transparente nesses formatos! As ilhas reais continuam travadas em 14px (ou 10px em compact), inutilizando o ajuste de padding do usuário.
   - **Recomendação:** Usar `geom.padding_horizontal` quando `geom.padding_horizontal > 0` como padding base do cluster.

4. **Raio de Borda do Preset `segmented` Desacoplado do `Common.frame` (`formats.luau:197` vs `common.luau:120`):**
   - **Problema:** O preset `segmented` define `radius_top = 10, radius_bottom = 10`. No entanto, em `Common.frame`, o raio de cada widget em `widget_bg` é fixado estritamente em `Theme.radius.md` (8px).
   - **Impacto:** O ajuste de raio da barra na página de Geometria não tem efeito sobre os widgets individuais no formato segmentado.

5. **Largura Mágica Fixa de 46% no `notch_hugger` (`init.luau:307`):**
   - **Problema:** O orquestrador define `capsule_width = if is_notch then "46%" else nil`.
   - **Impacto em Resoluções Diversas:**
     - Em 1080p (1920px): largura = 883px (moderada, mas ampla para notch).
     - Em 1440p (2560px): largura = 1177px.
     - Em 4K (3840px): largura = 1766px.
     - Em Ultra-wide (3440px / 5120px): largura = 1582px / 2355px! O "notch" central se transforma em uma gigantesca viga flutuante de mais de 2 metros de largura lógica, descaracterizando totalmente o conceito de notch discreto.
   - **Recomendação:** Substituir porcentagem fixa por largura máxima com clamp (`max-width: 640px` ou `width = nil` com padding dinâmico).

6. **Comportamento Flexbox Indefinido no Preset `island` (`init.luau:307, 347-350`):**
   - **Problema:** Em `island`, `capsule_width` é `nil`. O nó `zenith_bar_inner_capsule` contém `left_side`, `center_cluster` e `right_side`. No entanto, `left_side` e `right_side` possuem `flex_grow = 1, flex_basis = 0` (`init.luau:285-286`).
   - **Impacto:** Em flexbox/Taffy, filhos com `flex_grow = 1` dentro de um container com largura intrínseca (`width = nil`) criam dependência circular de medição. Na prática, a cápsula se expande até ocupar o espaço disponível ou sofre colapso dependendo do conteúdo dos clusters, contradizendo a proposta de "uma única cápsula que se ajusta ao conteúdo".

7. **Perda Silenciosa de Widgets Centrais no `corner_hud` (`formats.luau:224` & `init.luau:267-270`):**
   - **Problema:** `corner_hud` ativa `hide_center = true`, ocultando sumariamente `bar_cluster_center`.
   - **Impacto:** Por padrão no `config.json`, `clock` e `media` ficam na seção central. Ao selecionar `corner_hud`, o relógio e a reprodução de mídia simplesmente desaparecem da interface sem qualquer aviso ao usuário ou migração para o cluster lateral.

8. **Triângulos de Borda Vazia no `autohide_dock` (`formats.luau:313-317`):**
   - **Problema:** `autohide_dock` define `margin_top = 0, margin_bottom = 0`, mas mantém `radius_top = 16, radius_bottom = 16`.
   - **Impacto:** Como está colada à borda física da tela, uma quina de raio 16px encostada no topo reto gera pequenos triângulos vazios transparentes entre a barra e a borda da tela. Formatos encostados na tela devem utilizar `flush_radius` (`radius_top = 0` quando no topo, `radius_bottom = 0` quando no rodapé).

---

### 2.3. Comportamento em Telas Extremas (Ultra-wide vs Compactas vs 4K)

- **Ultra-wide (21:9 / 32:9 — 3440×1440, 5120×1440):**
  - Nos formatos contínuos e flutuantes, a distância entre a esquerda (workspaces) e o centro (relógio) atinge mais de 1200px. O olhar do usuário precisa percorrer distâncias exaustivas.
  - A ausência de uma opção de largura máxima delimitada (`max_width` com alinhamento centralizado) prejudica a usabilidade ergonômica em telas ultra-wide.
- **Telas Compactas / Laptops (1366×768, 1280×800, 1080p com escala 1.25):**
  - O cluster direito carrega até 8 widgets ativos simultaneamente no setup padrão (`config.json`), exigindo mais de 650px.
  - O cluster esquerdo (workspaces + título de janela de até 40 caracteres) consome ~350px.
  - O cluster central (relógio + data + mídia) consome ~250px.
  - Soma total: ~1250px. Em telas de 1366px ou 1280px, sobra menos de 30px, causando compressão mútua e colisão.
- **Telas 4K (3840×2160):**
  - Sem escala ativada (`appearance.uiScale = 1.0`), a altura de 36px representa uma tira física de menos de 5mm na maioria dos monitores de 27-32 polegadas. Ícones de 13px e textos de 11px tornam-se virtualmente ilegíveis sem `uiScale >= 1.5`.

---

## 3. Auditoria de Consistência Visual dos Widgets (`Common.frame` & Módulos)

### 3.1. Análise da Moldura `Common.frame` (`bar/common.luau:96-138`)

A função `Common.frame` centraliza a identidade visual dos widgets. Pontos fortes observados:
- **Resolução de Escalas:** Aplica `font_scale` (0.75 a 1.5) e `render_scale` em fontes, paddings e gaps, permitindo miniaturas proporcionais no menu de configurações.
- **Isolamento de Erros:** Módulos com falha ou sem hardware compatível invocam `Common.hidden(id)`, retornando `Zenith.Box` de tamanho `0×0` que não polui o flexbox nem gera quebras de linha (`common.luau:33-35`).
- **Gatilhos Padronizados:** Suporte nativo a `on_click`, `on_right_click`, `on_middle_click`, `on_scroll_up`, `on_scroll_down`. O clique direito padrão abre as Configurações (`popup:toggle:Settings`), salvo override do usuário em `core/actions`.

---

### 3.2. Diagnósticos de Tipografia e Hierarquia Visual

1. **Inconsistência de Peso de Fonte (`font_weight`) entre Widgets:**
   - **Títulos/Textos em Negrito (`bold`):**
     - `clock.luau:146` (Hora)
     - `telemetry.luau:100, 132` (CPU / Memória)
     - `battery.luau:67` (Percentual)
     - `brightness.luau:38` (Percentual)
     - `volume.luau:57` (Percentual)
     - `network.luau:63` (Nome da Rede / IP)
     - `keyboard.luau:30` (Layout)
     - `weather.luau:29` (Temperatura)
     - `clipboard.luau:22` (Contagem)
     - `disk.luau:23` (Percentual)
   - **Títulos/Textos em Médio (`medium`):**
     - `clock.luau:160` (Data)
     - `window.luau:60` (Título da Janela — enquanto a Classe da Janela na linha 52 usa `bold`!)
     - `media.luau:60` (Título da Mídia)
     - `custom.luau:78` (Texto do Comando)
   - **Diagnóstico:** Não há critério documentado para o uso de `bold` vs `medium`. Dados de telemetria rápida usam `bold`, mas textos longos usam `medium`. No entanto, na janela ativa, a classe (secundária) é `bold` e o título (principal) é `medium`.
   - **Recomendação:** Padronizar: valores numéricos e badges usam `bold`; rótulos textuais e descrições usam `medium`.

2. **Tamanho de Fonte Avulso no Relógio (`clock.luau:145`):**
   - O relógio utiliza `Common.text_size(is_compact) + 1` (12px em vez do padrão 11px da barra). Embora justificado pela ênfase horária, gera um desnível sutil de altura de linha quando combinado com o separador e a data (`Common.text_size`, 11px).

3. **Anomalia de Escala de Ícones no Widget de Bandeja (`tray.luau:20, 28`):**
   - `tray.luau` lê `icon_size` diretamente de `Store.get("bar.tray.icon_size", 16)` e o passa sem aplicar `Common.px(icon_size)` nem considerar `render_scale`.
   - Quando a barra é desenhada em escala reduzida (como na prévia das Configurações), os ícones da bandeja continuam desenhados em 16px cravados, estourando a altura da moldura em miniaturas.

---

### 3.3. Diagnóstico Crítico de Truncamento (`Strings.truncate` vs `truncate = true`)

Conforme estipulado no Design System (`AGENTS.md` §4.3):
> *"Texto longo: `truncate = true` no `Text` deixa o item encolher no flex (e no máximo 100% do pai) e corta com '…' pela largura real medida... `Strings.truncate` fica para limites de caracteres configuráveis."*

**Vulnerabilidade Encontrada em Todos os Widgets Textuais:**
- `window.luau:58`: usa apenas `Strings.truncate(label, max_chars)`. Não declara `truncate = true`.
- `media.luau:58`: usa apenas `Strings.truncate(label, max_chars)`. Não declara `truncate = true`.
- `network.luau:62`: usa apenas `Strings.truncate(label, max_chars)`. Não declara `truncate = true`.
- `bluetooth.luau:47`: usa `Strings.truncate(snap.device_name, 16)`. Não declara `truncate = true`.
- `custom.luau:78`: usa `Strings.truncate(output, max_chars)`. Não declara `truncate = true`.
- `weather.luau:32`: se `show_condition = true`, insere `condition` **sem qualquer truncamento** (`Strings.truncate` ausente e `truncate = true` ausente). Uma condição como "Encoberto com pancadas de chuva isoladas" adiciona ~280px incondicionais ao centro da barra.
- `keyboard.luau:29`: se `show_name = true`, insere o nome completo da variante do teclado sem truncamento.

**Impacto:** Em fontes de largura proporcional, caracteres como `W`, `M` e glifos CJK ocupam até o triplo do espaço de `i`, `l`. Um corte por contagem de caracteres (`Strings.truncate`) não previne estouro de pixels. Quando o espaço acaba no flexbox, a ausência de `truncate = true` impede o Taffy de encolher o nó, empurrando as seções adjacentes para fora da tela.

---

### 3.4. Contraste Visual e Legibilidade (Temas Claros, Escuros e Wallpapers)

1. **Presets com Fundo Transparente (`asymmetric` — `init.luau:263, 270, 273`):**
   - No preset `asymmetric`, o cluster esquerdo tem fundo (`Theme.surface`), mas o centro e a direita são **100% transparentes**, desenhados diretamente sobre o papel de parede.
   - **Falha de Contraste:** Em papéis de parede com alta variação de luminosidade (ex: céu claro, ilustrações vibrantes), o texto `Theme.text` do tema Dark (`#cdd6f4`) sobre partes claras do wallpaper perde totalmente a legibilidade (relação de contraste cai para menos de 1.5:1). Zenith não aplica sombra projetada (`text-shadow`) nem filtro de contorno em textos soltos.
   - **Recomendação:** Em presets com fundo transparente, aplicar leve cápsula translúcida ou suporte a `shadow` no motor de texto do Zenith.

2. **Contraste no Tema Claro (Catppuccin Latte — `core/theme.luau:51-67`):**
   - `surface = #eff1f5` contra `text = #4c4f69`: Contraste de ~6.5:1 (ótimo).
   - `surface = #eff1f5` contra `text_muted = #6c6f85`: Contraste de ~4.8:1 (adequado para WCAG AA normal).
   - No entanto, `Theme.border = #bcc0cc` sobre `#eff1f5` em ilhas flutuantes com `opacity < 1.0` fica extremamente tênue em monitores com calibração de gama alta.

3. **Semântica Inadequada do Botão de Energia (`power.luau:24`):**
   - O ícone `󰐥` do widget de energia é renderizado com `color = Theme.error` permanentemente.
   - **Problema de UX:** No design system, `Theme.error` é reservado para alertas críticos, desconexões e falhas (bateria baixa, CPU > 85%, rede desconectada). Ter o botão de energia perpetuamente vermelho gera fadiga visual e a falsa impressão de que há uma anomalia no sistema.
   - **Recomendação:** Usar `Theme.primary` ou `Theme.text` em repouso, reservando `Theme.error` para menus abertos ou confirmação de desligamento.

---

## 4. Ergonomia do Sistema de Vagas 3×3

### 4.1. Desbalanceamento Crítico de Alocação Padrão (`config.json`)

A distribuição padrão de fábrica dos 19 widgets na barra revela um desequilíbrio funcional severo:

```text
[ ESQUERDA (2) ]               [ CENTRO (2) ]               [ DIREITA (8 ATIVOS) ]
Vaga 1: workspaces            Vaga 1: (vazia)               Vaga 1: tray, telemetry, recorder
Vaga 2: window                Vaga 2: clock                 Vaga 2: volume, brightness
Vaga 3: (vazia)               Vaga 3: media, [weather]      Vaga 3: network, battery, power, [kb], [notif]
```

- **Esquerda:** 2 widgets ativos (baixo consumo horizontal).
- **Centro:** 2 widgets ativos (médio consumo horizontal).
- **Direita:** **8 widgets ativos simultaneamente** no mesmo cluster!
  - 3 widgets na vaga 1 (Bandeja com múltiplos ícones + Telemetria CPU/RAM + Gravador).
  - 2 widgets na vaga 2 (Volume + Brilho).
  - 3 widgets na vaga 3 (Rede + Bateria + Energia).

**Consequência Ergonômica:**
A metade direita da barra fica densamente saturada, enquanto o lado esquerdo fica com espaço ocioso considerável. Em resoluções como 1080p, a barra parece visualmente "pesada" à direita.

---

### 4.2. Achatamento das Vagas no Cluster (`init.luau:158-189, 219, 255`)

O conceito arquitetural propõe um sistema de 3 seções × 3 vagas (9 vagas no total). No entanto, o código de montagem do cluster em `init.luau`:

```luau
local slot_items = {}
for s = 1, 3 do
    local mounted = Widgets.render_at(section_id, s, widget_props)
    for _, node in ipairs(mounted) do
        table.insert(slot_items, node)
    end
end
...
Zenith.Box({ id = id, direction = "row", align_items = "center", gap = module_gap, children = slot_items })
```

**Diagnóstico Estrutural:**
1. Todos os nós renderizados nas vagas 1, 2 e 3 são inseridos consecutivamente no mesmo array plano (`slot_items`).
2. O espaçamento entre o último widget da Vaga 1 e o primeiro da Vaga 2 é exatamente `module_gap` (8px) — o mesmo espaçamento existente entre widgets dentro da mesma vaga!
3. **Ausência de Hierarquia Visual:** O usuário aloca widgets na "Vaga 1", "Vaga 2" ou "Vaga 3" no menu de configurações, mas na tela física não existe qualquer separador, agrupamento ou variação de gap entre as vagas. A vaga atua unicamente como chave de ordenação primária, sem representação geométrica perceptível.
4. **Recomendação:** Inserir um separador sutil (`Common.separator`) ou gap aumentado (`slot_gap = module_gap * 1.75`) entre vagas distintas dentro de uma mesma seção com fundo contínuo.

---

### 4.3. Guias de Vagas e Estados Vazios (`init.luau:64-70, 170-188`)

- **Comportamento das Guias (`show_slot_guides`):**
  - O código desativa as guias se houver **qualquer** widget habilitado na barra (`if (Widgets.placement(def)) then show_slot_guides = false break end`).
  - Portanto, numa barra comum com vagas intermediárias vazias (ex: Vaga 3 da esquerda vazia, Vaga 1 do centro vazia), a vaga vazia produz 0 pixels. Isso evita ruído ("guias viravam ruído visual").
  - No entanto, se uma seção inteira ficar vazia (ex: todos os widgets do centro desativados), a seção produz um nó de largura zero (`init.luau:193-200`), mantendo a integridade do flexbox.

---

## 5. Auditoria Individual dos 19 Widgets Nativos + Custom

| Widget | Arquivo | Vaga Def. | Deps Reativas | Truncamento | Gatilho Clique (Default) | Gatilho Scroll / Meio | Tooltip Coerente? |
| :--- | :--- | :---: | :--- | :---: | :--- | :--- | :---: |
| `workspaces` | `workspaces.luau` | Left 1 | `Workspaces` | N/A | Troca de workspace | Scroll: troca `e±1` | Sim |
| `window` | `window.luau` | Left 2 | `ActiveWindow` | `Strings.truncate` | **Nenhum (nil)** | Nenhum | Sim |
| `clock` | `clock.luau` | Center 1* | `time`, `date` | N/A | `popup:toggle:Settings`* | Nenhum | Divergente* |
| `telemetry` | `telemetry.luau` | Right 1 | `cpu`, `memory` | N/A | `popup:toggle:Settings`* | Nenhum | Divergente* |
| `volume` | `volume.luau` | Right 2 | `Audio` | N/A | `mute` | Scroll: vol ±step / Meio: mute | Sim |
| `network` | `network.luau` | Right 3 | `Network` | `Strings.truncate` | `popup:toggle:Network` | Meio: liga/desliga Wi-Fi | Sim |
| `battery` | `battery.luau` | Right 3 | `Battery` | N/A | **Nenhum (nil)** | Nenhum | Sim |
| `media` | `media.luau` | Center 3 | `Media` | `Strings.truncate` | `media:play_pause` | Scroll: faixas / Meio: popup | Sim |
| `tray` | `tray.luau` | Right 1 | `Tray` | N/A | Ação do SNI | Clique direito: menu SNI | Sim |
| `bluetooth` | `bluetooth.luau` | Right 2 | `Bluetooth` | `Strings.truncate` (fixo 16) | `popup:toggle:Bluetooth` | Meio: liga/desliga BT | Sim |
| `brightness` | `brightness.luau`| Right 2 | `Brightness` | N/A | **Nenhum (nil)** | Scroll: brilho ±step | Sim |
| `keyboard` | `keyboard.luau` | Right 3 | `KeyboardLayout`| **Ausente** | `cmd:hyprctl switchxkblayout` | Nenhum | Sim |
| `notifications`| `notifications.luau`| Right 3 | `NotificationHistory`, `IsDND` | N/A | `popup:toggle:Notifications` | Meio: alterna DND | Sim |
| `power` | `power.luau` | Right 3 | `PowerProfile` | N/A | `popup:toggle:Power` | Nenhum | Sim |
| `weather` | `weather.luau` | Center 3 | `Weather` | **Ausente** | **Nenhum (nil)** | Nenhum | Sim |
| `clipboard` | `clipboard.luau` | Right 1 | `ClipboardHistory` | N/A | `popup:toggle:Clipboard` | Nenhum | Sim |
| `recorder` | `recorder.luau` | Right 1 | `IsRecording` | N/A | `record:toggle` | Nenhum | Sim |
| `caffeine` | `caffeine.luau` | Right 1 | `{}` | N/A | `idle:toggle_inhibit:caffeine` | Nenhum | Sim |
| `disk` | `disk.luau` | Right 1 | *(sem deps)* | N/A | **Nenhum (nil)** | Nenhum | Sim |
| `custom` | `custom.luau` | *(dinâmico)*| *(timer/spawn)* | `Strings.truncate` | Roda comando agora | Customizável | Sim |

*\* Notas detalhadas de divergências na subseção 5.1.*

---

### 5.1. Inconsistências de UX e Interação Detectadas nos Widgets

1. **Divergência entre Tooltip e Ação de Clique no Relógio (`clock.luau:100, 163-168`):**
   - O tooltip declara: `• Clique: Abrir Calendário` (quando `click_action == "popup:toggle:Calendar"`).
   - Porém, a ação padrão de fábrica (`Store.get("bar.clock.click_action", "popup:toggle:Settings")`) aponta para **Configurações**, e não para o Calendário! O usuário clica no relógio esperando a folha de calendário e recebe a tela de ajustes gerais.
   - **Recomendação:** Mudar o default de `bar.clock.click_action` para `"popup:toggle:Calendar"`.

2. **Divergência de Ação na Telemetria (`telemetry.luau:35, 145-151`):**
   - O tooltip declara explicitamente: `• Clique: Monitor do Sistema`.
   - Contudo, a ação de clique padrão é `click_action = "popup:toggle:Settings"`! Apenas quando o usuário manualmente configura `app:system-monitor` é que o terminal abre `btop`.
   - **Recomendação:** Mudar o default de `bar.telemetry.click_action` para `"app:system-monitor"`.

3. **Widgets sem Ação de Clique Primário:**
   - `battery.luau`: clicar não faz nada (deveria abrir o overlay de Energia/Perfil ou Estatísticas).
   - `brightness.luau`: clicar não faz nada (apenas scroll). Poderia alternar presets de brilho (25%, 50%, 75%, 100%) ou abrir menu de exibição.
   - `weather.luau`: clicar não faz nada (deveria forçar atualização do wttr.in ou abrir previsão detalhada).
   - `disk.luau`: clicar não faz nada (deveria abrir gerenciador de arquivos ou analisador de uso como `baobab`/`ncdu`).
   - `window.luau`: clicar não faz nada (poderia focar a janela, alternar overview ou listar janelas abertas).

4. **Tratamento de Estado Oculto não Padronizado no Clock e Telemetry:**
   - Em `clock.luau:84-91` e `telemetry.luau:19-26`, quando desativados, os módulos constroem um `Zenith.Box({ width = 0, height = 0, ... })` manualmente em vez de invocar `Common.hidden(id)`.
   - **Recomendação:** Padronizar para `Common.hidden("zenith_clock_widget")` e `Common.hidden("zenith_telemetry_widget")`.

5. **Acoplamento a Comando Externo no Teclado (`keyboard.luau:34`):**
   - A ação de clique executa `"cmd:hyprctl switchxkblayout all next"`.
   - Em caso de execução sob Sway ou outro compositor Wayland, a chamada falha silenciosamente. Deveria existir uma capacidade de serviço de alto nível no engine (`Zenith.Services.NextKeyboardLayout`).

---

## 6. Backlog Priorizado de Recomendações

### [Crítico] — Correções Estruturais e Estabilidade Visual
1. **Ativar `truncate = true` em Todos os Textos de Widgets com Truncamento:**
   - Arquivos: `window.luau:58`, `media.luau:58`, `network.luau:62`, `bluetooth.luau:47`, `custom.luau:78`.
   - Incluir `Strings.truncate` combinado com `truncate = true` no nó `Zenith.Text` para garantir que o Taffy encolha o elemento no flexbox sob restrição de espaço, eliminando quebras de layout e overflow.
2. **Adicionar Truncamento no Clima e Teclado:**
   - Arquivos: `weather.luau:32` (truncar string de condição em 20 caracteres + `truncate = true`), `keyboard.luau:29` (truncar nome expandido em 16 caracteres + `truncate = true`).
3. **Limitar Largura Dinâmica do Notch (`notch_hugger`):**
   - Arquivo: `init.luau:307`.
   - Substituir largura rígida de `"46%"` por largura máxima com clamp (`max_width = 680px`), impedindo deformação colossal em monitores Ultra-wide e 4K.
4. **Resolver Dependência Flexbox Indefinida na Ilha Dinâmica (`island`):**
   - Arquivo: `init.luau:307, 347-350`.
   - Assegurar que, quando `auto_width_center = true` e a forma for cápsula, as laterais não usem `flex_basis = 0` descontrolado, permitindo que a cápsula central realmente abrace o conteúdo.

---

### [Melhoria de UX] — Ergonomia, Interações e Padrões
5. **Corrigir Defaults de Ação de Clique do Relógio e Telemetria:**
   - Arquivos: `clock.luau:100` (default: `"popup:toggle:Calendar"`), `telemetry.luau:35` (default: `"app:system-monitor"`), sincronizando a ação real com o texto dos tooltips.
6. **Rebalancear Distribuição Padrão de Widgets (`config.json`):**
   - Mover widgets utilitários da direita para desafogar a Vaga 3:
     - Mover `weather` para a Esquerda (Vaga 3).
     - Mover `notifications` para a Direita (Vaga 1).
     - Desativar por padrão widgets secundários duplicados (`brightness` ativado em setups de desktop onde não há backlight).
7. **Adicionar Ações de Clique Primário nos Widgets Estáticos:**
   - `battery.luau`: clique abre `popup:toggle:Power`.
   - `weather.luau`: clique força re-fetch das condições meteorológicas.
   - `disk.luau`: clique abre gerenciador de arquivos padrão (`cmd:xdg-open ~`).
8. **Avisar Usuário sobre Omissão Central no Preset `corner_hud`:**
   - Em `settings/pages/bar.luau`, exibir aviso quando `corner_hud` for ativado e houver widgets alocados no centro, orientando a realocação para as laterais.

---

### [Polimento Estético] — Acabamento Visual & Design System
9. **Corrigir Margem Inferior nos Presets Flutuantes:**
   - Arquivo: `formats.luau` (`floating`, `split_islands`, `segmented`, `corner_hud`, `asymmetric`).
   - Definir `margin_bottom = 8` para manter gap simétrico contra janelas lado a lado do Hyprland.
10. **Ajustar Margem Superior no `asymmetric`:**
    - Arquivo: `formats.luau:283`.
    - Alterar de 6px para 8px para alinhar com a métrica universal dos demais formatos.
11. **Substituir Cor do Ícone de Energia em Repouso:**
    - Arquivo: `power.luau:24`.
    - Trocar `Theme.error` por `Theme.text` ou `Theme.primary`, reservando `Theme.error` para alertas reais.
12. **Criar Diferenciação Visual entre Vagas Intra-Cluster:**
    - Arquivo: `init.luau:160-189`.
    - Adicionar micro-separador ou gap aumentado entre a transição de vagas 1→2 e 2→3, tornando a alocação em 3 vagas visivelmente reconhecível.
13. **Corrigir Raio por Canto no Preset `autohide_dock`:**
    - Arquivo: `formats.luau:316-317` & `init.luau:458`.
    - Aplicar `flush_radius` para zerar o raio na face colada à borda física da tela, eliminando vazios triangulares.
14. **Adequar Ícones da Bandeja na Redução de Escala:**
    - Arquivo: `tray.luau:20, 28`.
    - Escalar `icon_size` via `Common.px(icon_size)` para suportar miniaturas da prévia sem distorção.

---

### [Ideia Futura] — Recursos de Próxima Geração
15. **Suporte a `max_width` Centralizado para Ultra-wides:**
    - Opção de limitar a barra a uma largura máxima (ex: 1800px) centralizada na tela em monitores 21:9/32:9.
16. **Agrupamento Inteligente de Ícones na Bandeja (Collapsible Tray):**
    - Drawer expansível para esconder ícones ociosos da bandeja sob uma seta retrátil quando exceder 4 itens.
17. **Cápsula Translúcida Protetora para Presets Transparentes:**
    - Em presets como `asymmetric`, aplicar véu dinâmico ou blur inteligente sob textos soltos para garantir legibilidade sobre qualquer papel de parede.
