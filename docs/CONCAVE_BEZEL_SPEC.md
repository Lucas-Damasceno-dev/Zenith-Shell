# 📐 Especificação & Arquitetura: Geometrias Côncavas e Moldura Perimetral de Tela (Zenith Shell)

## 1. 🎯 Visão Geral do Objetivo

O objetivo deste trabalho é dotar o **Zenith Shell** (ambiente desktop declarativo Wayland em Rust/Luau) de geometrias côncavas orgânicas e molduras de tela contínuas de alta precisão estética e matemática, inspirando-se em ecossistemas de referência como **Caelestia Shell** e **Inir**.

Em vez das barras de status tradicionais (retângulos colados ou cápsulas isoladas com cantos arredondados simples), o objetivo é criar superfícies que parecem **nascer e derreter diretamente da carcaça física do monitor**, além de possibilitar um modo de **cockpit futurista completo** que emoldura os quatro lados da tela.

---

## 2. 🧩 Os Três Formatos Côncavos Principais

### A. Notchs Independentes com Orelhas Orgânicas (`split_notches`)
* **Conceito:** A tela não possui barra conectora contínua entre os clusters. O topo da tela fica livre e transparente.
* **Geometria:** Cada cluster ativo (esquerda, centro, direita) atua como um notch individual suspenso do teto (`y = 0`).
* **Curvatura Tangencial Côncava:**
  * Nas junções laterais superiores com o teto da tela, o notch expande suavemente em arcos côncavos invertidos tangenciais (`ear_size = 14px`).
  * O arco começa com tangência perfeitamente horizontal no topo do monitor e desce curvando até encontrar com tangência vertical a parede do notch.
  * A base inferior de cada notch mantém a curvatura convexa voltada para as janelas abertas (`radius_bottom = 16px`).

### B. Bezel Contínua com Cantos Côncavos (`bezel_concave`)
* **Conceito:** A barra superior é contínua e colada de ponta a ponta na moldura física superior do monitor.
* **Geometria dos Cantos:**
  * Em vez de quinas retas de 90° ou arredondamentos convexos que afastam a barra do canto da tela, a barra abre em **arcos côncavos invertidos** (`corner_scoop_size = 18px`).
  * A quina inferior esquerda e direita desce acompanhando a borda vertical do display, criando a sensação visual de uma peça metálica/acrílica unibody fundida ao bisel do monitor.

### C. Bezel Contínua + Moldura Perimetral Completa (`bezel_rails`)
* **Conceito:** Moldura perimetral contínua que envolve **todas as 4 bordas do monitor** (topo, lateral esquerda, lateral direita e base inferior), em estilo cockpit de alta imersão.
* **Estrutura:**
  * **Barra Superior:** Barra contínua com cantos côncavos no teto.
  * **Trilhos Laterais:** Filetes sutis de 3px descendo verticalmente pelas bordas esquerda e direita da tela.
  * **Trilho Inferior:** Filete de 3px acompanhando a base do monitor.
  * **4 Junções Côncavas:** Transições orgânicas de raio 18px nos 4 cantos da tela (Top-Left, Top-Right, Bottom-Left, Bottom-Right), unindo a barra e os trilhos sem descontinuidade ou corte reto.

---

## 3. ⚙️ Arquitetura Técnica & Implementação

### 3.1. Camada Luau (`config/zenith/`)
* **`config/zenith/bar/init.luau`**:
  * Orquestrador de status bar reativo ao Store (`bar.format_preset`).
  * Renderizadores de orelhas (`make_concave_ear`) e cantos côncavos (`make_bezel_corner`) baseados em curvas vetoriais contínuas com `stroke` de espessura correspondente à borda configurada.
* **`config/zenith/overlays/ScreenFrame.luau`**:
  * Overlay dedicado de tela inteira (`anchor = "all"`).
  * Renderiza os trilhos laterais, trilho inferior e os 4 cantos côncavos orgânicos quando o preset `bezel_rails` está ativo.
* **`config/zenith/bar/formats.luau`**:
  * Catálogo de especificações geométricas com dimensões e escopos padrão para cada formato.
* **`config/zenith/settings/pages/bar.luau`**:
  * Menu interativo com mini-wireframes fiéis de cada geometria e seleção em tempo real sem reiniciar o shell.

### 3.2. Camada Rust Wayland (`crates/zenith-wayland/`)
* **Mapeamento de Overlay de Tela Inteira:**
  * Registro de `ScreenFrame` com âncora `Anchor::all()`, garantindo que a superfície cubra `width x height` total do monitor selecionado.
* **Políticas de Input & Foco:**
  * `KeyboardInteractivity::None` para evitar que a moldura roube foco de texto das janelas normais.
  * Imunidade contra fechamento automático por clique fora (`dismiss_popup`).
  * Isenção de animações elásticas tipo popup (spring) para evitar que a moldura "salte" ao carregar.

### 3.3. Camada de Renderização e Shaders (`crates/zenith-render/`)
* Renderização precisa através da pipeline de texturas/vetores com anti-aliasing em ponto flutuante e pré-multiplicação de alfa, garantindo que o wallpaper do usuário apareça sem halos pretos através da curvatura côncava.

---

## 4. 📸 Validação e Testes Visuais

Para testar visualmente no monitor VGA (`DP-1`) no Workspace 3:
1. As capturas de tela foram geradas com `grim` em:
   * `~/Pictures/Screenshots/zenith-preset-bezel-concave.png`
   * `~/Pictures/Screenshots/zenith-preset-split-notches.png`
   * `~/Pictures/Screenshots/zenith-preset-bezel-rails.png`
2. Testes automatizados de regressão:
   * `cargo test -p zenith-wayland`: 33 testes aprovados.
   * `cargo test -p zenith-runtime -- test_all_concave_bar_presets_eval`: 100% aprovado.
   * `cargo check`: 0 erros, 0 warnings.
