# Zenith-Shell — Design System & Identidade Visual (`DESIGN.md`)

> **Status:** Vigente (v1.0 — Matte Velvet · Rounded 2.0px · Zênite de Sextante)  
> **Hardware de referência:** calibrado para `1366×768 @ 1x` e monitores analógicos/VGA (zero clipping de branco, stroke óptico nítido em 13–16px).

---

## 1. Essência & Marca

**Zênite** (*astronomia*): o ponto na esfera celeste diretamente acima do observador (`+90°`).

- **Emblema Oficial:** **Zênite de Sextante Orgânico (`S2`)** — implementado em [`config/zenith/core/icons.luau`](../config/zenith/core/icons.luau) (`Icons.emblem()`).
  - **Anatomia (`viewBox="0 0 24 24"`):**
    - Astro zenital sólido no ápice (`cx=12, cy=3.7, r=2.35`, `fill = primary`).
    - Três hastes radiais arredondadas (`stroke-width="1.95"`, `stroke-linecap="round"`, `stroke = text`).
    - Arco interno curvo em `primary` (`stroke-width="1.85"`).
    - Limbo curvo duplo na base: arco principal em `text` (`stroke-width="2.05"`) + friso graduado inferior em `primary` (`stroke-width="1.9"`).
    - Nó circular central do observador com anel de recorte na cor do fundo (`r=3.0`) + núcleo sólido (`r=1.85`, `fill = text`).
  - **Uso:** botão do Launcher na barra (`bar/app_launcher.luau`), tela de bloqueio (`overlays/LockScreen.luau` em `52px`), cabeçalho de Configurações (`settings/init.luau` e `settings/pages/home.luau`).

---

## 2. Superfície & Forma — Matte Velvet Orgânico

Linguagem táctil, fosca e aveludada: hierarquia construída por **degraus tonais limpos** em vez de vidro brilhante ou glow neon.

| Elemento | Regra | Token |
| :--- | :--- | :--- |
| **Material base** | Superfície fosca de alta opacidade (`0.96`), sem gradiente especular espalhafatoso nem arco-íris aurora em sliders/controles | `appearance.surface_style = "matte_velvet"` |
| **Separação de camadas** | Degraus fixos de luminosidade (`bg → surface → surface_variant → surface_container_high`) + borda sutil | `Theme.border` / `Theme.hairline` |
| **Estado ativo (controles)** | Tonal suave: fundo `primary` translúcido (`22%` dark / `18%` claro) + borda `primary` nítida + texto/ícone em `primary` | `Theme.primary_container` |
| **Raios orgânicos** | Overlays `18px`, cartões `16px`, controles/tiles `14px`, chips/sliders/barra em pílula `999px` | `Theme.radius.*` |
| **Barra** | Perfil compacto limpo (`24–28px`), pílula ou bezel orgânico | `bar.geometry.*` |

---

## 3. Motor Cromático Dinâmico (Matugen → Matte Velvet + Anti-VGA)

Implementado em [`config/zenith/core/theme.luau`](../config/zenith/core/theme.luau) (`appearance.palette = "zenith"`, padrão oficial):

1. **Temperatura Dinâmica Contínua (pelo Matiz `hue` do wallpaper via Matugen):**
   - Extrai o `hue` da cor dominante (`primary`) do wallpaper e tinge suavemente todas as superfícies neutras:
     - **Quente** (pôr do sol, madeira, dourado) → **Espresso Velvet** (dark) / **Claro Papel** (light).
     - **Frio** (oceano, céu, azul) → **Ardósia Velvet** (dark) / **Claro Névoa** (light).
     - **Botânico / Noturno / Outros** → transição contínua sem saltos discretos.
   - Sem Matugen (ou wallpaper acromático `S < 0.08`): fallback **Zenith Slate (`hue = 216°`)**, substituindo Catppuccin como identidade nativa (`"matugen"` M3 direto e `"catppuccin"` Mocha/Latte permanecem selecionáveis).

2. **Intensidade Dinâmica Sóbrio ↔ Vivo (`appearance.tone = "auto" | "sober" | "vibrant"`):**
   - No modo **`auto` (padrão)**, a saturação HSL (`s`) do wallpaper regula continuamente a tintura das superfícies e a vivacidade do acento:
     - `t = clamp((s - 0.22) / 0.48, 0, 1)`
     - **Wallpaper sóbrio (`t ≈ 0`):** tintura `~5.5%` (quase grafite/pedra neutra) + acento editorial contido (`S ≈ 0.36`).
     - **Wallpaper vibrante (`t ≈ 1`):** tintura `~17.5%` + acento vivo (`S ≈ 0.62–0.86`).
   - `appearance.tone = "sober"` ou `"vibrant"` permite travar manualmente um extremo.

3. **Proteção Anti-VGA no Modo Claro (`L ≤ 0.862`):**
   - **Proibido `#ffffff` puro** em fundos ou cartões (evita estourar highlights em monitores VGA / adaptadores HDMI→VGA).
   - Rampa clara travada em luminância HSL:
     - `surface` (cartão mais claro): `L = 0.862` · `background`: `L = 0.818` · `surface_container_low`: `L = 0.795` · `surface_variant`: `L = 0.765` · `surface_container_high`: `L = 0.715` · `border`: `L = 0.560` · `text`: `L = 0.130` · `text_muted`: `L = 0.340`.
   - Rampa escura Matte Velvet:
     - `background`: `L = 0.082` · `surface_container_low`: `L = 0.100` · `surface`: `L = 0.122` · `surface_variant`: `L = 0.162` · `surface_container_high`: `L = 0.208` · `border`: `L = 0.270`.

---

## 4. Linguagem de Ícones — Rounded 2.0px (SVG Vetorial)

Implementado em [`config/zenith/core/icons.luau`](../config/zenith/core/icons.luau):

- **Especificação técnica:**
  - `viewBox="0 0 24 24"`, `stroke-width="2.0"`, `stroke-linecap="round"`, `stroke-linejoin="round"`.
  - Rasterizado nativamente via `resvg` (`Zenith.Image`) com cache em memória por `(nome, tamanho, cor)`.
  - Compatível com `resvg`: cores sempre decompostas em `stroke="#rrggbb"` + `stroke-opacity` / `fill-opacity` (nunca `#rrggbbaa`).
  - `Icons.resolve(icon_or_glyph, size, color)` promove automaticamente tanto nomes semânticos quanto glifos Nerd Font legados em `Overlay.*` e `settings/components` para SVG vetorial Rounded 2.0px.
- **Tamanhos padrão:**
  - Barra compacta / padrão: `13px` / `15px` (`14–16px` para o emblema Sextante).
  - Controles / tiles / listas: `14–16px`.
  - Cabeçalhos / destaques de overlay: `16–22px`; `LockScreen`: `52px`.
- **Ícones de apps de terceiros e bandeja (tray):** permanecem resolvidos via `XdgIconResolver` (tema XDG do sistema).

---

## 5. Tipografia

- **UI / Rótulos:** `Inter` (`appearance.fontUI`) e `Inter Display` em títulos.
- **Números, relógio, telemetria e código:** `JetBrainsMono Nerd Font` (`Theme.mono`) + `width_template` para dígitos tabulares que não pulam.
- **Escala:** `caption = 10`, `label = 11`, `body = 12`, `title = 14`, `headline = 16`, `display = 20` (nada abaixo de `10px`).
