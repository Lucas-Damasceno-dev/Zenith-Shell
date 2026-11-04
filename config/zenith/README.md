# Zenith Shell — Nova Arquitetura Limpa (Clean Slate)

> **Snapshot de Segurança:** O código legado com os 140+ arquivos e widgets anteriores está 100% preservado no branch git [`backup/zenith-luau-v1`](file:///home/lucas/Documents/03_Desenvolvimento/code/projects/personal/portfolio/desktop/Zenith-Shell).

---

## 1. Filosofia & Motivação do Reinício

A implementação anterior herdou uma estrutura de desktop suite excessivamente inchada e burocrática, com dezenas de popups paralelos, abstrações redundantes e dependências cruzadas que dificultavam a customização.

### Diretrizes Centrais
1. **Configuração Guiada pelo Menu (Settings-First):** Todo e qualquer comportamento, dimensão, estilo e alocação de módulos da shell deve ser configurável diretamente pelo menu de configurações de forma intuitiva e visual.
2. **Arquitetura Rasa e Direta:** Eliminação de camadas intermediárias desnecessárias. Componentes planos, reativos e legíveis.
3. **Barra Base Minimalista:** A barra começa completamente vazia e funcional, pronta para receber módulos exclusivamente configurados pelo usuário.
4. **Isolamento de Estado:** Configurações persistidas em [`config.json`](file:///home/lucas/Documents/03_Desenvolvimento/code/projects/personal/portfolio/desktop/Zenith-Shell/config/zenith/config.json) com reatividade síncrona/debounced via `Zenith.Storage`.

---

## 2. Estrutura de Diretórios Atual

```
config/zenith/
├── README.md               # Esta documentação da shell
├── config.json             # Estado persistente da configuração (bar, appearance, etc.)
├── zenith.d.luau           # Definições de tipos Luau para LSP e checagem estática
├── init.luau               # Bootstrapper padrão da shell (retorna a barra)
├── bar.luau                # Entrypoint direto da barra de status
├── settings.luau           # Entrypoint direto para o menu de configurações
├── ui_kit.luau             # Primitivas visuais do Design System (Card, Button, etc.)
│
├── bar/
│   ├── init.luau           # Barra de status com slots de clusters (left, center, right)
│   ├── formats.luau        # Catálogo com especificações geométricas dos 10 presets
│   ├── clock.luau          # Widget modular de data e hora com reatividade e formatação
│   └── telemetry.luau      # Widget modular reativo de telemetria (CPU & RAM)
│
├── core/
│   ├── store.luau          # Store reativo conectado ao Zenith.Storage
│   ├── theme.luau          # Resolutor de design tokens e paleta de cores
│   ├── strings.luau        # Utilitários de truncamento e tratamento seguro de UTF-8
│   └── ui/                 # Primitivas atômicas do design system
│       ├── button.luau
│       ├── card.luau
│       ├── icons.luau
│       ├── init.luau
│       ├── slider.luau
│       ├── switch.luau
│       └── virtual_list.luau
│
├── overlays/
│   └── Settings.luau       # Wrapper de layer-shell para o overlay de configurações
│
└── settings/
    ├── init.luau           # Janela de configurações (sidebar com categorias "Barra", "Hora e Data", "Telemetria", "Launcher")
    └── pages/
        ├── bar.luau        # Painel de customização estrutural da barra e alocação de vagas (1 a 3)
        ├── clock.luau      # Página dedicada de configuração de data, hora e calendário
        ├── telemetry.luau  # Página dedicada de monitoramento de CPU e RAM
        └── launcher.luau   # Painel de configuração do launcher de aplicativos
```

---

## 3. Estado Atual da Entrega: Catálogo de Formatos & Controles Interativos

### 3.1. Catálogo de Formatos da Barra (`bar/formats.luau`)
Mapeia de forma normativa os 10 modelos estruturais da barra de status:
1. **Contínua (`continuous` / Edge-to-Edge):** 100% de largura, sem margens, sem raio, fundo contínuo.
2. **Flutuante (`floating` / Docked Pill):** Destacada das bordas com margens simétricas (`8px 12px 0 12px`) e cantos arredondados (`14px`).
3. **Ilha Dinâmica (`island` / Dynamic Island):** Cápsula centralizada com bordas em pílula completa (`999px`) e largura ajustada ao conteúdo.
4. **Compacta (`compact` / Minimal Pill):** Altura reduzida (`24px`), fonte compacta e ocultação automática de rótulos secundários.
5. **Módulos Separados (`split_islands` / Multi-Island):** Sem fundo na raiz, 3 ilhas independentes com fundo individual nos clusters Esquerda, Centro e Direita.
6. **Segmentada (`segmented` / Bento Chips):** Fundo individual por card/módulo com espaçamento dedicado.
7. **HUD de Cantos (`corner_hud` / Corner Anchors):** Dois blocos nas extremidades, centro livre.
8. **Acoplada (`notch_hugger` / Notch Bezel):** Topo reto encostado na moldura superior e base com raio (`16px`) em U invertido.
9. **Assimétrica (`asymmetric` / Split-Weight):** Lado esquerdo em bloco sólido agrupado e lado direito em ícones flutuantes leves.
10. **Gaveta Oculta (`autohide_dock` / Trigger Dock):** Zero reserva de espaço, expande ao aproximar o cursor.

### 3.2. Schema de Estado (`config.json`)
```json
{
  "bar": {
    "format_preset": "split_islands",
    "position": "top",
    "layer": "top",
    "exclusive_zone": true,
    "height": 36,
    "border_radius": 12,
    "geometry": {
      "height": 36,
      "margin_top": 8,
      "margin_bottom": 0,
      "margin_horizontal": 12,
      "module_gap": 8,
      "radius_top": 12,
      "radius_bottom": 12,
      "border_width": 1,
      "padding_horizontal": 0,
      "padding_vertical": 0
    },
    "styling_scope": {
      "root_background": false,
      "section_background": true,
      "widget_background": false,
      "compact_mode": false,
      "auto_width_center": false
    }
  }
}
```

### 3.3. Painel Interativo de Configurações (`settings/pages/bar.luau`)
- **Vitrine do Preset Ativo:** Banner superior destacando ícone, nome, subtítulo, descrição e métricas instantâneas.
- **Grade dos 10 Presets:** Cards interativos em 2 colunas com ativação ao clique (`Store.set("bar.format_preset", ...)`).
- **Ajustes Finos de Geometria:** Steppers táteis (`−` / `+`) para ajuste dinâmico de Altura, Margem Lateral, Margem Superior, Arredondamento e Espaço entre Módulos, com botão para Restaurar Padrões do Preset.
- **Toggles de Escopo:** Controles diretos para Modo Compacto e Centralização de Cápsula.

### 3.4. Reatividade Ao Vivo Instantânea (Zero Delay / Live Reaction)
- **WaylandApp Pipeline:** Toda interação disparada no menu (`execute_action`, `toggled_switch`, ajuste de sliders/steppers) invoca imediatamente `self.reload_bar()`, recalculando a árvore Luau da barra sem esperar o fechamento do overlay.
- **Invalidator de Cache do Store (`core/store.luau`):** Atualizações em tabelas-mãe (`Store.set("bar.geometry", ...)`) limpam recursivamente as chaves filhas em cache, garantindo que leituras subsequentes reflitam o novo estado.
- **Redimensionamento Dinâmico de LayerSurface:** `get_bar_height` recalcula altura física e margens instantaneamente, atualizando `set_size` e `set_exclusive_zone` no compositor Wayland.

### 3.5. Widget de Data & Hora (`bar/clock.luau`), Categoria Dedicada e Alocação na Barra
- **Módulo Reativo de Relógio (`bar/clock.luau`):**
  - Integração nativa com `Zenith.Signals.Time` e `Zenith.Signals.Date` para atualização zero-CPU sem reavaliação de scripts na VM.
  - Fallback determinístico com `Zenith.Services.time()` e `Zenith.Services.date()` com lookup tables em português/universal.
  - Suporte completo a formato 24h / 12h (AM/PM), precisão de segundos (`secondPrecision`), estilo de data (Padrão `Ter, 03 Nov`, Compacto `03/11`, Extenso `Terça-feira, 03 Nov`, ISO `2026-11-03`) e ícone indicador.
- **Categoria Dedicada no Menu de Configurações (`settings/pages/clock.luau`):**
  - Item primário de primeiro nível na sidebar (`nav_item_clock`: "Hora e Data").
  - Live Preview interativo com banner superior destacando as opções selecionadas em tempo real.
  - Controles completos de horário: ativação global, formato militar 24h vs 12h, atualização de alta precisão em segundos.
  - Controles de calendário: exibição de data, estilos de data e ação disparada ao clicar (Configurações ou Calendário).
- **Escopo Estrito e Alocação de Posição na Barra (`settings/pages/bar.luau`):**
  - O painel da barra mantém escopo 100% voltado para a barra (4 abas: Formatos, Geometria, Clusters, Comportamento), sem sub-opções de relógio.
  - Na aba de Clusters, a barra gerencia apenas a alocação física do widget:
    - **Seção do Cluster:** Esquerda, Centro ou Direita (`bar.clock.position`).
    - **Vaga na Seção:** Vaga 1, Vaga 2 ou Vaga 3 (`bar.clock.slot`).
    - Link direto para a página de configurações de "Hora e Data".

### 3.6. Widget de Telemetria do Sistema (`bar/telemetry.luau`), Categoria Dedicada e Alocação na Barra
- **Módulo Reativo de Telemetria (`bar/telemetry.luau`):**
  - Integração de alta performance com `Zenith.Signals.Cpu` e `Zenith.Signals.Memory` (zero-GC e sem overhead de polling na VM Luau).
  - Fallback determinístico com `Zenith.Services.cpu()` e `Zenith.Services.memory()`.
  - Suporte a toggles independentes para exibição de CPU, Memória RAM e Ícones.
  - Formato flexível de memória: porcentagem relativa (`%`) ou gigabytes alocados (`GB`).
  - Alerta dinâmico de sobrecarga: ícones mudam para a cor de alerta (`Theme.error`) quando ultrapassam o limiar configurado (`alert_threshold`: 70%, 80%, 85%, 90%).
- **Categoria Dedicada no Menu de Configurações (`settings/pages/telemetry.luau`):**
  - Item primário de navegação na sidebar (`nav_item_telemetry`: "Telemetria").
  - Banner de amostra em tempo real (`telemetry_showcase_banner`).
  - Seletores táteis de formato de memória, limiares de alerta e comportamento de clique (abrir configurações ou monitor do sistema).
- **Alocação na Barra (`settings/pages/bar.luau`):**
  - Card dedicado `card_clusters_telemetry_widget` na aba de Clusters.
  - Seleção livre entre 3 seções (Esquerda, Centro, Direita) e 3 vagas (1, 2, 3), sem misturar sub-opções internas com as configurações geométricas da barra.

---

## 4. Próxima Etapa (Roadmap)

1. **Alocação e Gerenciamento de Módulos da Barra:**
   - Adicionar interface de alocação de módulos nos 3 clusters (Esquerda, Centro, Direita) via menu de configurações.
   - Suporte a ligar/desligar módulos individuais (Relógio, Workspaces, Áudio, Wi-Fi, Bateria, Tray).
2. **Integração Visual com Wayland Layer-Shell:**
   - Validação contínua do comportamento da zona exclusiva (`exclusive_zone`) e auto-hide.
