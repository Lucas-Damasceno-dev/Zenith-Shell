//! Zenith Layout - Taffy Flexbox tree and cosmic-text layout calculations.

use std::sync::Arc;
use taffy::prelude::*;
pub use taffy::style::ExpandedDimension;
pub use taffy::prelude::{AlignItems, Dimension, FlexDirection, FlexWrap, JustifyContent, auto, length, percent};

/// Color representation in RGBA (0-255).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Color {
    pub r: u8,
    pub g: u8,
    pub b: u8,
    pub a: u8,
}

impl Color {
    pub const fn rgba(r: u8, g: u8, b: u8, a: u8) -> Self {
        Self { r, g, b, a }
    }

    pub const fn rgb(r: u8, g: u8, b: u8) -> Self {
        Self { r, g, b, a: 255 }
    }

    pub const fn transparent() -> Self {
        Self { r: 0, g: 0, b: 0, a: 0 }
    }

    pub fn to_argb_u32(self) -> u32 {
        ((self.a as u32) << 24)
            | ((self.r as u32) << 16)
            | ((self.g as u32) << 8)
            | (self.b as u32)
    }
}

/// Viewport overflow behavior.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Overflow {
    #[default]
    Visible,
    Hidden,
    Scroll,
}

/// Layer-shell window surface placement metadata.
#[derive(Debug, Clone, PartialEq, Default)]
pub struct WindowMeta {
    pub anchor_top: bool,
    pub anchor_bottom: bool,
    pub anchor_left: bool,
    pub anchor_right: bool,
    pub margin_top: i32,
    pub margin_right: i32,
    pub margin_bottom: i32,
    pub margin_left: i32,
    pub width: Option<u32>,
    pub height: Option<u32>,
    pub layer: Option<String>,
    pub exclusive_zone: Option<i32>,
    pub keyboard_mode: Option<String>,
    /// Id do `TextInput` que recebe foco (texto zerado) ao abrir o overlay.
    pub focus: Option<String>,
    /// Fecha o overlay sozinho após N ms (OSD); reabrir o mesmo overlay renova o prazo.
    pub auto_close_ms: Option<u32>,
    /// Escala de toda a interface do overlay (0,5–2): superfície ampliada e caixas escaladas após o layout
    pub ui_scale: Option<f32>,
}

pub mod editor;
pub use editor::{CursorDirection, TextEditorEngine};

/// Computed text input parameters for Wayland focus and text rendering.
#[derive(Debug, Clone, PartialEq)]
pub struct ComputedTextInput {
    pub id: Option<String>,
    pub text: String,
    pub placeholder: String,
    pub font_size: f32,
    pub color: Color,
    pub placeholder_color: Color,
    pub active: bool,
    pub cursor_pos: usize,
    pub selection_range: Option<(usize, usize)>,
    pub cursor_offset_x: f32,
    pub selection_rect: Option<(f32, f32, f32, f32)>,
    /// Cor do anel de foco e da seleção (tema); None = violeta padrão do engine
    pub accent_color: Option<Color>,
    /// Campo de senha: `text` já chega mascarado (•) e copiar/recortar ficam bloqueados
    pub secret: bool,
    pub on_change: Option<Arc<str>>,
    pub on_submit: Option<Arc<str>>,
}

/// Computed slider parameters for interactive range controls.
#[derive(Debug, Clone, PartialEq)]
pub struct ComputedSlider {
    pub id: Option<String>,
    pub min: f32,
    pub max: f32,
    pub value: f32,
    pub track_height: f32,
    pub thumb_radius: f32,
    pub track_color: Color,
    pub active_track_color: Color,
    pub thumb_color: Color,
    pub on_change: Option<Arc<str>>,
}

/// Computed switch parameters for animated toggle controls.
#[derive(Debug, Clone, PartialEq)]
pub struct ComputedSwitch {
    pub id: Option<String>,
    pub checked: bool,
    pub active_color: Color,
    pub inactive_color: Color,
    pub thumb_color: Color,
    pub on_toggle: Option<Arc<str>>,
}

/// Shadow parameters for vector drop shadows.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct ShadowStyle {
    pub color: Color,
    pub blur: f32,
    pub offset_x: f32,
    pub offset_y: f32,
}

/// Custom GLSL ES 3.0 fragment shader style.
#[derive(Debug, Clone, PartialEq)]
pub struct CustomShaderStyle {
    pub fragment: String,
    pub uniforms: Vec<(String, f32)>,
}

/// Node style properties for Zenith UI elements.
#[derive(Debug, Clone, PartialEq)]
pub struct NodeStyle {
    pub width: Option<Dimension>,
    pub height: Option<Dimension>,
    pub padding: [f32; 4], // top, right, bottom, left
    pub margin: [f32; 4],
    pub flex_direction: FlexDirection,
    pub flex_wrap: FlexWrap,
    pub justify_content: Option<JustifyContent>,
    pub align_items: Option<AlignItems>,
    pub gap: f32,
    pub background_color: Color,
    pub border_color: Color,
    pub border_width: f32,
    pub border_radius: f32,
    pub flex_grow: f32,
    pub flex_shrink: f32,
    /// Base flexível (`flex_basis = 0` + `flex_grow` = colunas iguais que ainda respeitam o conteúdo,
    /// ao contrário de `width = 0`, que zera o mínimo e deixa o conteúdo sobrepor)
    pub flex_basis: Option<Dimension>,
    /// `min_width = 0` em item flex: pode encolher abaixo do conteúdo (colunas iguais de verdade)
    pub min_width: Option<Dimension>,
    /// `min_height = 0` em coluna flex: a caixa encolhe abaixo do conteúdo (lista rolável que ocupa o resto)
    pub min_height: Option<Dimension>,
    pub max_width: Option<Dimension>,
    pub hover_background: Option<Color>,
    pub hover_border_color: Option<Color>,
    /// `border_radius = { top_left, top_right, bottom_right, bottom_left }` (ou top/bottom/left/right)
    pub corner_radii: Option<[f32; 4]>,
    /// Text: pode encolher até 0 no flex (e no máximo 100% do pai); o excedente vira "…" medido com a fonte
    pub truncate: bool,
    pub shadow: Option<ShadowStyle>,
    pub custom_shader: Option<CustomShaderStyle>,
    pub overflow: Overflow,
    pub scroll_offset_y: f32,
    pub opacity: Option<f32>,
    pub scale: Option<f32>,
    /// Text: quebra linhas na largura disponível (altura medida num 2º passe de layout)
    pub wrap: bool,
    /// Container rolável: o deslocamento é preservado entre recargas por esta chave (senão pela ordem)
    pub scroll_id: Option<Arc<str>>,
    /// Box arrastável: o id é entregue ao `on_drop` da caixa onde for solto
    pub drag_id: Option<Arc<str>>,
    /// Alvo de soltura: callback/ação que recebe o `drag_id` arrastado
    pub on_drop: Option<Arc<str>>,
    /// Transição de entrada quando `chave` muda entre renders (página nova, estado do toggle)
    pub transition: Option<(Arc<str>, TransitionKind)>,
    /// `animate = true` (chave = `id` da Box): posição/tamanho seguem uma mola quando o layout muda
    pub animate: Option<Arc<str>>,
}

/// Animação de entrada de uma subárvore (mola criticamente amortecida, ~250 ms)
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum TransitionKind {
    /// Só opacidade 0 → 1
    Fade,
    /// Opacidade + sobe 10 px até o lugar
    Slide,
}

impl TransitionKind {
    pub fn parse(s: &str) -> Option<Self> {
        match s.to_ascii_lowercase().as_str() {
            "fade" => Some(Self::Fade),
            "slide" | "slide_up" => Some(Self::Slide),
            _ => None,
        }
    }
}

/// Progresso (0→1) de uma mola criticamente amortecida após `t` segundos: 1 − (1 + ωt)·e^(−ωt)
pub fn spring_progress(t: f32) -> f32 {
    const OMEGA: f32 = 24.0;
    if t <= 0.0 {
        return 0.0;
    }
    let wt = OMEGA * t;
    (1.0 - (1.0 + wt) * (-wt).exp()).clamp(0.0, 1.0)
}

/// Duração após a qual a mola é considerada assentada (progresso > 0.999)
pub const TRANSITION_SECS: f32 = 0.42;


impl Default for NodeStyle {
    fn default() -> Self {
        Self {
            width: None,
            height: None,
            padding: [0.0; 4],
            margin: [0.0; 4],
            flex_direction: FlexDirection::Row,
            flex_wrap: FlexWrap::NoWrap,
            justify_content: None,
            align_items: Some(AlignItems::CENTER),
            gap: 0.0,
            background_color: Color::transparent(),
            border_color: Color::transparent(),
            border_width: 0.0,
            border_radius: 0.0,
            flex_grow: 0.0,
            flex_shrink: 1.0,
            flex_basis: None,
            min_width: None,
            min_height: None,
            max_width: None,
            hover_background: None,
            hover_border_color: None,
            corner_radii: None,
            truncate: false,
            shadow: None,
            custom_shader: None,
            overflow: Overflow::Visible,
            scroll_offset_y: 0.0,
            opacity: None,
            scale: None,
            wrap: false,
            scroll_id: None,
            drag_id: None,
            on_drop: None,
            transition: None,
            animate: None,
        }
    }
}

/// Abstract representation of a UI element.
#[derive(Debug, Clone, PartialEq)]
pub enum UiNode {
    Box {
        style: NodeStyle,
        children: Vec<UiNode>,
        on_click: Option<Arc<str>>,
        on_right_click: Option<Arc<str>>,
        on_middle_click: Option<Arc<str>>,
        on_scroll_up: Option<Arc<str>>,
        on_scroll_down: Option<Arc<str>>,
        tooltip: Option<Arc<str>>,
    },
    Text {
        text: Arc<str>,
        font_size: f32,
        color: Color,
        font_family: Option<Arc<str>>,
        font_weight: Option<u16>,
        style: NodeStyle,
    },
    TextInput {
        id: Option<String>,
        text: String,
        placeholder: String,
        font_size: f32,
        color: Color,
        placeholder_color: Color,
        active: bool,
        cursor_pos: usize,
        selection_range: Option<(usize, usize)>,
        accent_color: Option<Color>,
        secret: bool,
        style: NodeStyle,
        on_change: Option<Arc<str>>,
        on_submit: Option<Arc<str>>,
    },
    Image {
        src: Arc<str>,
        style: NodeStyle,
    },
    Shader {
        fragment: String,
        uniforms: Vec<(String, f32)>,
        style: NodeStyle,
    },
    Slider {
        id: Option<String>,
        min: f32,
        max: f32,
        value: f32,
        track_height: f32,
        thumb_radius: f32,
        track_color: Color,
        active_track_color: Color,
        thumb_color: Color,
        style: NodeStyle,
        on_change: Option<Arc<str>>,
    },
    Switch {
        id: Option<String>,
        checked: bool,
        active_color: Color,
        inactive_color: Color,
        thumb_color: Color,
        style: NodeStyle,
        on_toggle: Option<Arc<str>>,
    },
    Window {
        meta: WindowMeta,
        style: NodeStyle,
        children: Vec<UiNode>,
    },
}

impl UiNode {
    pub fn window_meta(&self) -> Option<&WindowMeta> {
        match self {
            UiNode::Window { meta, .. } => Some(meta),
            _ => None,
        }
    }
}

/// Computed geometry ready for rendering.
#[derive(Debug, Clone, PartialEq)]
pub struct ComputedBox {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
    pub background_color: Color,
    pub border_color: Color,
    pub border_width: f32,
    pub border_radius: f32,
    pub shadow: Option<ShadowStyle>,
    pub custom_shader: Option<CustomShaderStyle>,
    pub text: Option<(Arc<str>, Color, f32)>,
    pub image: Option<Arc<str>>,
    pub text_input: Option<ComputedTextInput>,
    pub slider: Option<ComputedSlider>,
    pub switch: Option<ComputedSwitch>,
    pub overflow: Overflow,
    pub scroll_offset_y: f32,
    pub clip_rect: Option<[f32; 4]>,
    pub on_click: Option<Arc<str>>,
    pub on_right_click: Option<Arc<str>>,
    pub on_middle_click: Option<Arc<str>>,
    pub on_scroll_up: Option<Arc<str>>,
    pub on_scroll_down: Option<Arc<str>>,
    pub tooltip: Option<Arc<str>>,
    pub tooltip_active: bool,
    /// Fundo/borda sob o cursor (Box com hover_background/hover_border_color); `hovered` é ligado por
    /// `apply_hover` logo após o layout, com a posição do ponteiro na superfície
    pub hover_background: Option<Color>,
    pub hover_border_color: Option<Color>,
    pub hovered: bool,
    /// Raio por canto (tl, tr, br, bl); None = `border_radius` uniforme
    pub corner_radii: Option<[f32; 4]>,
    pub font_family: Option<Arc<str>>,
    pub font_weight: Option<u16>,
    /// Opacidade efetiva (produto da cadeia de ancestrais × transição em curso)
    pub opacity: f32,
    /// Texto quebrado na largura da caixa (renderer limita a largura do buffer)
    pub wrap: bool,
    /// Container rolável: deslocamento máximo medido do layout real (conteúdo − altura visível)
    pub scroll_max: f32,
    pub scroll_id: Option<Arc<str>>,
    pub drag_id: Option<Arc<str>>,
    pub on_drop: Option<Arc<str>>,
    /// Foco de teclado (anel desenhado na borda)
    pub focused: bool,
    /// Subárvore com transição: (ordem do container, hash da chave, tipo)
    pub transition: Option<(u32, u64, TransitionKind)>,
    /// Animação de layout: (hash do id, índice final exclusivo da subárvore em `boxes`)
    pub anim: Option<(u64, u32)>,
}

/// Texto exibido de um campo de senha: um • por caractere
pub fn secret_mask(real: &str) -> String {
    "•".repeat(real.chars().count())
}

/// Índice de byte no texto real → índice de byte no texto mascarado
pub fn secret_to_display(real: &str, idx: usize) -> usize {
    real.get(..idx).map_or_else(|| real.chars().count(), |s| s.chars().count()) * '•'.len_utf8()
}

/// Índice de byte no texto mascarado → índice de byte no texto real
pub fn secret_to_real(real: &str, idx: usize) -> usize {
    let chars = idx / '•'.len_utf8();
    real.char_indices().nth(chars).map_or(real.len(), |(b, _)| b)
}

impl ComputedTextInput {
    /// Byte clicado no texto exibido → byte no texto real do editor
    pub fn display_to_real(&self, real: &str, idx: usize) -> usize {
        if self.secret { secret_to_real(real, idx) } else { idx }
    }

    /// Atualiza a exibição com o estado do editor (texto real), mascarando quando `secret`
    pub fn sync_editor(&mut self, real: &str, cursor: usize, selection: Option<(usize, usize)>) {
        if self.secret {
            self.text = secret_mask(real);
            self.cursor_pos = secret_to_display(real, cursor);
            self.selection_range = selection.map(|(a, b)| (secret_to_display(real, a), secret_to_display(real, b)));
        } else {
            self.text = real.to_string();
            self.cursor_pos = cursor;
            self.selection_range = selection;
        }
    }
}

impl ComputedBox {
    /// Fundo efetivo (troca pelo de hover quando a caixa está sob o cursor)
    pub fn effective_background(&self) -> Color {
        match (self.hovered, self.hover_background) {
            (true, Some(c)) => c,
            _ => self.background_color,
        }
    }

    /// Borda efetiva (troca pela de hover quando a caixa está sob o cursor)
    pub fn effective_border(&self) -> Color {
        match (self.hovered, self.hover_border_color) {
            (true, Some(c)) => c,
            _ => self.border_color,
        }
    }

    fn has_hover_style(&self) -> bool {
        self.hover_background.is_some() || self.hover_border_color.is_some()
    }
}

/// Índice da caixa mais ao topo sob `pointer` que declara estilo de hover (fora do clip não conta)
pub fn hover_target(boxes: &[ComputedBox], pointer: Option<(f32, f32)>) -> Option<usize> {
    let (px, py) = pointer?;
    boxes.iter().enumerate().rev().find_map(|(i, b)| {
        let inside = px >= b.x && px <= b.x + b.width && py >= b.y && py <= b.y + b.height;
        let clipped = b.clip_rect.is_some_and(|[cx, cy, cw, ch]| px < cx || px > cx + cw || py < cy || py > cy + ch);
        (inside && !clipped && b.has_hover_style()).then_some(i)
    })
}

/// Marca como `hovered` a caixa mais ao topo sob `pointer` que declara estilo de hover (respeitando o
/// clip de containers roláveis) e desmarca as demais. Retorna o índice marcado.
pub fn apply_hover(boxes: &mut [ComputedBox], pointer: Option<(f32, f32)>) -> Option<usize> {
    let target = hover_target(boxes, pointer);
    for (i, b) in boxes.iter_mut().enumerate() {
        b.hovered = Some(i) == target;
    }
    target
}

impl Default for ComputedBox {
    fn default() -> Self {
        Self {
            x: 0.0,
            y: 0.0,
            width: 0.0,
            height: 0.0,
            background_color: Color::transparent(),
            border_color: Color::transparent(),
            border_width: 0.0,
            border_radius: 0.0,
            shadow: None,
            custom_shader: None,
            text: None,
            image: None,
            text_input: None,
            slider: None,
            switch: None,
            overflow: Overflow::Visible,
            scroll_offset_y: 0.0,
            clip_rect: None,
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
            tooltip_active: false,
            hover_background: None,
            hover_border_color: None,
            hovered: false,
            corner_radii: None,
            font_family: None,
            font_weight: None,
            opacity: 1.0,
            wrap: false,
            scroll_max: 0.0,
            scroll_id: None,
            drag_id: None,
            on_drop: None,
            focused: false,
            transition: None,
            anim: None,
        }
    }
}

impl ComputedBox {
    /// Computes horizontal center of this box.
    #[inline]
    pub fn center_x(&self) -> f32 {
        self.x + self.width * 0.5
    }

    /// Computes vertical center of this box.
    #[inline]
    pub fn center_y(&self) -> f32 {
        self.y + self.height * 0.5
    }

    /// Scales box dimensions in-place, anchoring either to bottom shelf or center.
    pub fn apply_magnification_scale(&mut self, scale: f32, anchor_bottom: bool) {
        if (scale - 1.0).abs() < 0.0001 {
            return;
        }
        let original_w = self.width;
        let original_h = self.height;
        let new_w = original_w * scale;
        let new_h = original_h * scale;

        if anchor_bottom {
            let baseline = self.y + original_h;
            self.y = baseline - new_h;
        } else {
            self.y -= (new_h - original_h) * 0.5;
        }

        self.width = new_w;
        self.height = new_h;
        self.border_radius = (self.border_radius * scale).min(new_h * 0.5);
    }
}

/// Applies smooth in-place dock magnification across a sequence of computed item boxes.
///
/// Modifies box dimensions and horizontal positions in-place without triggering a full
/// Taffy flexbox re-layout pass, enabling sub-microsecond deformation at 120Hz/240Hz with
/// zero heap allocation.
pub fn apply_dock_magnification(
    boxes: &mut [ComputedBox],
    model: &zenith_core::MagnificationModel,
    pointer_x: Option<f32>,
    anchor_bottom: bool,
) {
    apply_dock_magnification_with_tracker(boxes, model, None, pointer_x, 0.016, anchor_bottom);
}

/// Applies smooth in-place dock magnification using RK4 springs for smooth scale transition.
pub fn apply_dock_magnification_with_tracker(
    boxes: &mut [ComputedBox],
    model: &zenith_core::MagnificationModel,
    tracker: Option<&mut zenith_core::MagnificationSpringTracker>,
    pointer_x: Option<f32>,
    dt: f32,
    anchor_bottom: bool,
) -> bool {
    if boxes.is_empty() {
        return false;
    }

    let n = boxes.len();
    if n == 1 {
        if let Some(px) = pointer_x {
            let scale = model.compute_scale(px, boxes[0].center_x());
            boxes[0].apply_magnification_scale(scale, anchor_bottom);
        }
        return false;
    }

    // Detect if `boxes` is a hierarchical pre-order tree from LayoutEngine::compute
    // (where boxes[0] is the root DockBar container encompassing boxes[1..])
    let is_tree = n > 2
        && boxes[1].x >= boxes[0].x
        && (boxes[1].x + boxes[1].width) <= (boxes[0].x + boxes[0].width) + 1.0;

    if is_tree {
        // Identify top-level child subtrees [start_idx, end_idx) inside boxes[0]
        let mut subtrees: [(usize, usize); 64] = [(0, 0); 64];
        let mut count = 0usize;
        let mut idx = 1usize;
        while idx < n && count < 64 {
            let p_x1 = boxes[idx].x - 0.5;
            let p_y1 = boxes[idx].y - 0.5;
            let p_x2 = boxes[idx].x + boxes[idx].width + 0.5;
            let p_y2 = boxes[idx].y + boxes[idx].height + 0.5;
            let mut end = idx + 1;
            while end < n {
                let c = &boxes[end];
                if c.x >= p_x1 && c.y >= p_y1 && (c.x + c.width) <= p_x2 && (c.y + c.height) <= p_y2 {
                    end += 1;
                } else {
                    break;
                }
            }
            subtrees[count] = (idx, end);
            count += 1;
            idx = end;
        }

        if count == 0 {
            return false;
        }

        // Um único filho de topo (raiz → cápsula → ícones): a fileira de itens está um nível abaixo
        if count == 1 && subtrees[0].1 - subtrees[0].0 > 2 {
            let (start, end) = subtrees[0];
            return apply_dock_magnification_with_tracker(&mut boxes[start..end], model, tracker, pointer_x, dt, anchor_bottom);
        }

        let first_idx = subtrees[0].0;
        let last_idx = subtrees[count - 1].0;
        let orig_first_x = boxes[first_idx].x;
        let orig_last_end = boxes[last_idx].x + boxes[last_idx].width;
        let orig_center_x = (orig_first_x + orig_last_end) * 0.5;

        let mut target_scales = [1.0f32; 64];
        let mut gaps = [0.0f32; 63];
        let mut new_widths = [0.0f32; 64];
        let mut total_new_width = 0.0f32;

        for i in 0..count {
            let root_i = subtrees[i].0;
            if let Some(px) = pointer_x {
                // Only magnify interactive dock app icons (skip 1px separators and wide widgets/pills)
                if boxes[root_i].width > 4.0 && boxes[root_i].width <= 72.0 {
                    target_scales[i] = model.compute_scale(px, boxes[root_i].center_x());
                }
            }
        }

        let mut scales = target_scales;
        let mut is_animating = false;
        if let Some(t) = tracker {
            t.resize(count);
            let mut out = [1.0f32; 64];
            let active = t.update(&target_scales[..count], dt, &mut out[..count]);
            scales[..count].copy_from_slice(&out[..count]);
            is_animating = active;
        }

        for i in 0..count {
            let root_i = subtrees[i].0;
            if i + 1 < count {
                let next_i = subtrees[i + 1].0;
                gaps[i] = (boxes[next_i].x - (boxes[root_i].x + boxes[root_i].width)).max(0.0);
            }
            new_widths[i] = boxes[root_i].width * scales[i];
            total_new_width += new_widths[i];
            if i + 1 < count {
                total_new_width += gaps[i];
            }
        }

        // Ajusta o container raiz (boxes[0]) ao redor dos itens como uma pílula centralizada
        let dock_pad_x = 14.0f32;
        let pill_w = (total_new_width + dock_pad_x * 2.0).min(boxes[0].width);
        boxes[0].width = pill_w;
        boxes[0].x = orig_center_x - pill_w * 0.5;

        let mut cur_x = orig_center_x - (total_new_width * 0.5);
        for i in 0..count {
            let (start, end) = subtrees[i];
            let s = scales[i];
            let orig_px = boxes[start].x;
            let orig_py = boxes[start].y;
            let orig_ph = boxes[start].height;
            let new_ph = orig_ph * s;
            let new_py = if anchor_bottom {
                (orig_py + orig_ph) - new_ph
            } else {
                orig_py - (new_ph - orig_ph) * 0.5
            };

            boxes[start].x = cur_x;
            boxes[start].y = new_py;
            boxes[start].width = new_widths[i];
            boxes[start].height = new_ph;
            boxes[start].border_radius = (boxes[start].border_radius * s).min(new_ph * 0.5);

            // Transform all descendant boxes (inner background, icon glyph text, indicator dot)
            for child in &mut boxes[(start + 1)..end] {
                let rel_x = child.x - orig_px;
                let rel_y = child.y - orig_py;
                child.x = cur_x + rel_x * s;
                child.y = new_py + rel_y * s;
                child.width *= s;
                child.height *= s;
                child.border_radius = (child.border_radius * s).min(child.height * 0.5);
                if let Some((_, _, ref mut fsize)) = child.text {
                    *fsize *= s;
                }
            }

            if i + 1 < count {
                cur_x += new_widths[i] + gaps[i];
            }
        }
        return is_animating;
    }

    // Flat slice path (used by unit tests with standalone sibling boxes)
    let Some(px) = pointer_x else {
        return false;
    };
    let orig_first_x = boxes[0].x;
    let orig_last_end = boxes[n - 1].x + boxes[n - 1].width;
    let orig_center_x = (orig_first_x + orig_last_end) * 0.5;

    let mut scales = [1.0f32; 64];
    let count = n.min(64);
    for i in 0..count {
        scales[i] = model.compute_scale(px, boxes[i].center_x());
    }

    let mut gaps = [0.0f32; 63];
    for i in 0..count.saturating_sub(1) {
        let gap = boxes[i + 1].x - (boxes[i].x + boxes[i].width);
        gaps[i] = gap.max(0.0);
    }

    let mut new_widths = [0.0f32; 64];
    let mut total_new_width = 0.0f32;
    for i in 0..count {
        let nw = boxes[i].width * scales[i];
        new_widths[i] = nw;
        total_new_width += nw;
        if i < count - 1 {
            total_new_width += gaps[i];
        }
    }

    let mut cur_x = orig_center_x - (total_new_width * 0.5);
    for i in 0..count {
        let original_h = boxes[i].height;
        let new_h = original_h * scales[i];

        if anchor_bottom {
            let baseline = boxes[i].y + original_h;
            boxes[i].y = baseline - new_h;
        } else {
            boxes[i].y -= (new_h - original_h) * 0.5;
        }

        boxes[i].x = cur_x;
        boxes[i].width = new_widths[i];
        boxes[i].height = new_h;
        boxes[i].border_radius = (boxes[i].border_radius * scales[i]).min(new_h * 0.5);

        if i < count - 1 {
            cur_x += new_widths[i] + gaps[i];
        }
    }
    false
}

#[inline]
fn dim_to_len(dim: Option<Dimension>) -> Option<f32> {
    match dim?.expand() {
        ExpandedDimension::Length(val) => Some(val),
        _ => None,
    }
}

/// Computes the total content height of a node recursively for scroll bounding
pub fn compute_node_content_height(node: &UiNode) -> f32 {
    match node {
        UiNode::Box { style, children, .. } | UiNode::Window { style, children, .. } => {
            let pad_v = style.padding[0] + style.padding[2];
            let mar_v = style.margin[0] + style.margin[2];
            let is_row = style.flex_direction == FlexDirection::Row;
            let gap = style.gap;
            let mut total = 0.0f32;

            if is_row {
                for child in children.iter() {
                    let ch = compute_node_content_height(child);
                    if ch > total {
                        total = ch;
                    }
                }
            } else {
                for (idx, child) in children.iter().enumerate() {
                    if idx > 0 {
                        total += gap;
                    }
                    total += compute_node_content_height(child);
                }
            }
            let content_with_spacing = total + pad_v + mar_v;
            if let Some(l) = dim_to_len(style.height) {
                l.max(content_with_spacing)
            } else {
                content_with_spacing
            }
        }
        UiNode::Text { style, font_size, .. } => {
            dim_to_len(style.height).unwrap_or(*font_size * 1.3)
        }
        UiNode::TextInput { style, font_size, .. } => {
            dim_to_len(style.height).unwrap_or((*font_size * 1.8).max(34.0))
        }
        UiNode::Image { style, .. } => {
            dim_to_len(style.height).unwrap_or(32.0)
        }
        UiNode::Shader { style, .. } => {
            dim_to_len(style.height).unwrap_or(32.0)
        }
        UiNode::Slider { style, .. } => {
            dim_to_len(style.height).unwrap_or(24.0)
        }
        UiNode::Switch { style, .. } => {
            dim_to_len(style.height).unwrap_or(24.0)
        }
    }
}

/// Updates scroll_offset_y recursively in any UiNode with Overflow::Scroll, bounded by container vs content height
pub fn update_scroll_offset_in_tree(root: &mut UiNode, delta: f32) -> bool {
    match root {
        UiNode::Box { style, children, .. } | UiNode::Window { style, children, .. } => {
            if style.overflow == Overflow::Scroll {
                let container_h = dim_to_len(style.height).unwrap_or(584.0);
                let gap = style.gap;
                let mut content_h = 0.0f32;
                for (idx, child) in children.iter().enumerate() {
                    if idx > 0 {
                        content_h += gap;
                    }
                    content_h += compute_node_content_height(child);
                }
                let max_scroll = (content_h - container_h).max(0.0);
                style.scroll_offset_y = (style.scroll_offset_y + delta).clamp(0.0, max_scroll);
                return true;
            }
            for child in children {
                if update_scroll_offset_in_tree(child, delta) {
                    return true;
                }
            }
        }
        _ => {}
    }
    false
}

/// Sets scroll_offset_y recursively in any UiNode with Overflow::Scroll
pub fn set_scroll_offset_in_tree(root: &mut UiNode, offset: f32) -> bool {
    match root {
        UiNode::Box { style, children, .. } | UiNode::Window { style, children, .. } => {
            if style.overflow == Overflow::Scroll {
                style.scroll_offset_y = offset.max(0.0);
                return true;
            }
            for child in children {
                if set_scroll_offset_in_tree(child, offset) {
                    return true;
                }
            }
        }
        _ => {}
    }
    false
}


#[derive(Debug, Clone)]
struct LayoutNodeCache {
    node_id: NodeId,
    style: Style,
    children: Vec<LayoutNodeCache>,
}

/// Engine to calculate layout positions for an entire UI tree with incremental Taffy node recycling.
pub struct LayoutEngine {
    taffy: TaffyTree<()>,
    cached_root: Option<LayoutNodeCache>,
    measure_buffer: cosmic_text::Buffer,
}

impl Default for LayoutEngine {
    fn default() -> Self {
        Self::new()
    }
}

#[inline]
fn dim_to_lpa(dim: Dimension) -> LengthPercentageAuto {
    match dim.expand() {
        ExpandedDimension::Length(val) => LengthPercentageAuto::length(val),
        ExpandedDimension::Percent(val) => LengthPercentageAuto::percent(val),
        _ => LengthPercentageAuto::auto(),
    }
}

impl LayoutEngine {
    pub fn new() -> Self {
        Self {
            taffy: TaffyTree::new(),
            cached_root: None,
            measure_buffer: cosmic_text::Buffer::new_empty(cosmic_text::Metrics::new(14.0, 14.0 * 1.3)),
        }
    }

    /// Number of active nodes in the internal Taffy tree.
    pub fn node_count(&self) -> usize {
        self.taffy.total_node_count()
    }

    /// Root NodeId currently cached, if any.
    pub fn root_node_id(&self) -> Option<NodeId> {
        self.cached_root.as_ref().map(|c| c.node_id)
    }

    /// Clears cached layout tree and resets the Taffy tree.
    pub fn clear(&mut self) {
        self.cached_root = None;
        self.taffy.clear();
    }

    /// Compute absolute bounding boxes for a UI tree given available viewport bounds.
    /// Recycles existing Taffy nodes across incremental mutations instead of clearing the tree.
    pub fn compute(&mut self, root: &UiNode, viewport_width: f32, viewport_height: f32) -> Vec<ComputedBox> {
        let mut computed = Vec::with_capacity(32);
        self.compute_into(root, viewport_width, viewport_height, &mut computed, None);
        computed
    }

    /// Zero-allocation computation reusing an existing `Vec<ComputedBox>` buffer between frames.
    pub fn compute_into(
        &mut self,
        root: &UiNode,
        viewport_width: f32,
        viewport_height: f32,
        computed: &mut Vec<ComputedBox>,
        mut font_system: Option<&mut cosmic_text::FontSystem>,
    ) {
        computed.clear();
        let old_cache = self.cached_root.take();
        let mut root_cache = self.sync_node_with_font(root, old_cache, font_system.as_deref_mut());

        // Ensure root container expands to viewport bounds if not explicitly sized
        let mut root_style = root_cache.style.clone();
        let mut style_mutated = false;
        if root_style.size.width == auto() {
            root_style.size.width = length(viewport_width);
            style_mutated = true;
        }
        if root_style.size.height == auto() {
            root_style.size.height = length(viewport_height);
            style_mutated = true;
        }
        if style_mutated {
            let _ = self.taffy.set_style(root_cache.node_id, root_style.clone());
            root_cache.style = root_style;
        }

        let available_space = Size {
            width: AvailableSpace::Definite(viewport_width),
            height: AvailableSpace::Definite(viewport_height),
        };

        if let Err(e) = self.taffy.compute_layout(root_cache.node_id, available_space) {
            tracing::error!("Failed to compute Taffy layout: {:?}", e);
            self.cached_root = Some(root_cache);
            return;
        }
        // Texto com quebra: altura medida na largura resolvida e layout refeito uma vez
        if Self::fit_wrapped_text(&mut self.taffy, &mut self.measure_buffer, &mut font_system, root, &mut root_cache) {
            let _ = self.taffy.compute_layout(root_cache.node_id, available_space);
        }

        let mut transitions = 0u32;
        Self::collect_computed(
            &self.taffy,
            &mut self.measure_buffer,
            font_system,
            root,
            &root_cache,
            0.0,
            0.0,
            None,
            computed,
            Inherit::default(),
            &mut transitions,
        );
        self.cached_root = Some(root_cache);
    }

    fn remove_cache_tree(&mut self, cache: LayoutNodeCache) {
        for child in cache.children {
            self.remove_cache_tree(child);
        }
        let _ = self.taffy.remove(cache.node_id);
    }

    fn compute_taffy_style(
        node: &UiNode,
        buffer: &mut cosmic_text::Buffer,
        font_system: Option<&mut cosmic_text::FontSystem>,
    ) -> Style {
        match node {
            UiNode::Box { style, .. } | UiNode::Window { style, .. } => Self::convert_style(style),
            UiNode::Text { style, text, font_size, font_family, font_weight, .. } => {
                let mut taffy_style = Self::convert_style(style);
                if style.wrap && style.width.is_none() {
                    // Ocupa a largura do pai e encolhe com os irmãos; a altura vem do 2º passe
                    taffy_style.size.width = percent(1.0);
                    taffy_style.min_size.width = dim_to_lpa(length(0.0));
                    taffy_style.flex_shrink = 1.0;
                } else if style.width.is_none() {
                    let actual_width = Self::measure_text_substring_width(
                        buffer,
                        font_system,
                        text,
                        *font_size,
                        font_family.as_deref(),
                        *font_weight,
                    );
                    // ceil: o Taffy arredonda o layout para px inteiros; sem isso 57,6 vira 57 e o
                    // texto que cabia ganha "…" (truncate compara com a largura natural)
                    taffy_style.size.width = length(actual_width.ceil().max(*font_size * 0.7));
                }
                if style.truncate {
                    taffy_style.min_size.width = dim_to_lpa(length(0.0));
                    if style.max_width.is_none() {
                        taffy_style.max_size.width = dim_to_lpa(percent(1.0));
                    }
                }
                if style.height.is_none() {
                    taffy_style.size.height = length(if style.wrap { *font_size * 1.3 } else { *font_size * 1.2 });
                }
                taffy_style
            }
            UiNode::TextInput { style, text, placeholder, font_size, .. } => {
                let mut taffy_style = Self::convert_style(style);
                if style.width.is_none() {
                    let chars = text.chars().count().max(placeholder.chars().count()).max(10);
                    let approx_width = (chars as f32 * (*font_size * 0.62)).max(120.0);
                    taffy_style.size.width = length(approx_width);
                }
                if style.height.is_none() {
                    taffy_style.size.height = length((*font_size * 1.8).max(34.0));
                }
                taffy_style
            }
            UiNode::Image { style, .. } => {
                let mut taffy_style = Self::convert_style(style);
                if style.width.is_none() {
                    taffy_style.size.width = length(24.0);
                }
                if style.height.is_none() {
                    taffy_style.size.height = length(24.0);
                }
                taffy_style
            }
            UiNode::Shader { style, .. } => Self::convert_style(style),
            UiNode::Slider { style, .. } => {
                let mut taffy_style = Self::convert_style(style);
                let w_dim = style.width.unwrap_or_else(|| length(160.0));
                let h_dim = style.height.unwrap_or_else(|| length(24.0));
                taffy_style.size.width = w_dim;
                taffy_style.size.height = h_dim;
                taffy_style.min_size.width = dim_to_lpa(w_dim);
                taffy_style.min_size.height = dim_to_lpa(h_dim);
                taffy_style.flex_shrink = 0.0;
                taffy_style
            }
            UiNode::Switch { style, .. } => {
                let mut taffy_style = Self::convert_style(style);
                let w_dim = style.width.unwrap_or_else(|| length(44.0));
                let h_dim = style.height.unwrap_or_else(|| length(24.0));
                taffy_style.size.width = w_dim;
                taffy_style.size.height = h_dim;
                taffy_style.min_size.width = dim_to_lpa(w_dim);
                taffy_style.min_size.height = dim_to_lpa(h_dim);
                taffy_style.flex_shrink = 0.0;
                taffy_style
            }
        }
    }

    #[allow(dead_code)]
    fn sync_node(&mut self, node: &UiNode, cached: Option<LayoutNodeCache>) -> LayoutNodeCache {
        self.sync_node_with_font(node, cached, None)
    }

    fn sync_node_with_font(
        &mut self,
        node: &UiNode,
        cached: Option<LayoutNodeCache>,
        mut font_system: Option<&mut cosmic_text::FontSystem>,
    ) -> LayoutNodeCache {
        let desired_style = Self::compute_taffy_style(
            node,
            &mut self.measure_buffer,
            font_system.as_deref_mut(),
        );
        let ui_children = match node {
            UiNode::Box { children, .. } | UiNode::Window { children, .. } => children.as_slice(),
            _ => &[],
        };

        match cached {
            Some(mut cache) => {
                // Recycle existing NodeId! Update style only if changed.
                if cache.style != desired_style {
                    let _ = self.taffy.set_style(cache.node_id, desired_style.clone());
                    cache.style = desired_style;
                }

                let old_len = cache.children.len();
                let new_len = ui_children.len();

                if old_len == new_len {
                    let mut children_changed = false;
                    for (ui_child, child_cache) in ui_children.iter().zip(cache.children.iter_mut()) {
                        let old_id = child_cache.node_id;
                        let old_entry = std::mem::replace(child_cache, LayoutNodeCache {
                            node_id: old_id,
                            style: Style::default(),
                            children: Vec::new(),
                        });
                        let updated = self.sync_node_with_font(ui_child, Some(old_entry), font_system.as_deref_mut());
                        if old_id != updated.node_id {
                            children_changed = true;
                        }
                        *child_cache = updated;
                    }
                    if children_changed {
                        let new_child_ids: Vec<NodeId> = cache.children.iter().map(|c| c.node_id).collect();
                        let _ = self.taffy.set_children(cache.node_id, &new_child_ids);
                    }
                } else {
                    let mut new_children_caches = Vec::with_capacity(new_len);
                    let mut cached_children = cache.children;
                    let mut drain = cached_children.drain(..);

                    for ui_child in ui_children {
                        let old_child = drain.next();
                        let child_cache = self.sync_node_with_font(ui_child, old_child, font_system.as_deref_mut());
                        new_children_caches.push(child_cache);
                    }

                    // Remove leftover cached child nodes from Taffy
                    for leftover in drain {
                        self.remove_cache_tree(leftover);
                    }

                    let new_child_ids: Vec<NodeId> = new_children_caches.iter().map(|c| c.node_id).collect();
                    let _ = self.taffy.set_children(cache.node_id, &new_child_ids);
                    cache.children = new_children_caches;
                }

                cache
            }
            None => {
                if ui_children.is_empty() {
                    let node_id = self.taffy.new_leaf(desired_style.clone()).unwrap();
                    LayoutNodeCache {
                        node_id,
                        style: desired_style,
                        children: Vec::new(),
                    }
                } else {
                    let mut child_caches = Vec::with_capacity(ui_children.len());
                    for ui_child in ui_children {
                        child_caches.push(self.sync_node_with_font(ui_child, None, font_system.as_deref_mut()));
                    }
                    let child_ids: Vec<NodeId> = child_caches.iter().map(|c| c.node_id).collect();
                    let node_id = self.taffy.new_with_children(desired_style.clone(), &child_ids).unwrap();
                    LayoutNodeCache {
                        node_id,
                        style: desired_style,
                        children: child_caches,
                    }
                }
            }
        }
    }

    fn convert_style(style: &NodeStyle) -> Style {
        Style {
            size: Size {
                width: style.width.unwrap_or_else(auto),
                height: style.height.unwrap_or_else(auto),
            },
            min_size: Size {
                width: style.min_width.map(dim_to_lpa).unwrap_or_else(LengthPercentageAuto::auto),
                height: style.min_height.map(dim_to_lpa).unwrap_or_else(LengthPercentageAuto::auto),
            },
            max_size: Size {
                width: style.max_width.map(dim_to_lpa).unwrap_or_else(LengthPercentageAuto::auto),
                height: LengthPercentageAuto::auto(),
            },
            padding: Rect {
                top: length(style.padding[0]),
                right: length(style.padding[1]),
                bottom: length(style.padding[2]),
                left: length(style.padding[3]),
            },
            margin: Rect {
                top: length(style.margin[0]),
                right: length(style.margin[1]),
                bottom: length(style.margin[2]),
                left: length(style.margin[3]),
            },
            flex_direction: style.flex_direction,
            flex_wrap: style.flex_wrap,
            justify_content: style.justify_content,
            align_items: style.align_items,
            flex_grow: style.flex_grow,
            flex_shrink: style.flex_shrink,
            flex_basis: style.flex_basis.unwrap_or_else(auto),
            gap: Size {
                width: length(style.gap),
                height: length(style.gap),
            },
            // Container rolável não exige altura do conteúdo: com flex_grow ocupa o espaço que sobrar
            overflow: if style.overflow == Overflow::Scroll {
                taffy::geometry::Point { x: taffy::style::Overflow::Visible, y: taffy::style::Overflow::Scroll }
            } else {
                taffy::geometry::Point { x: taffy::style::Overflow::Visible, y: taffy::style::Overflow::Visible }
            },
            scrollbar_width: 0.0,
            ..Default::default()
        }
    }

    /// Maior prefixo de `text` que, com "…", cabe em `avail` px (busca binária sobre caracteres)
    #[allow(clippy::too_many_arguments)]
    fn ellipsize(
        buffer: &mut cosmic_text::Buffer,
        mut font_system: Option<&mut cosmic_text::FontSystem>,
        text: &str,
        avail: f32,
        font_size: f32,
        font_family: Option<&str>,
        font_weight: Option<u16>,
    ) -> String {
        let bounds: Vec<usize> = text.char_indices().map(|(b, _)| b).chain(std::iter::once(text.len())).collect();
        let candidate = |k: usize| format!("{}…", text[..bounds[k]].trim_end());
        let (mut lo, mut hi) = (0usize, bounds.len() - 1);
        while lo < hi {
            let mid = (lo + hi).div_ceil(2);
            let w = Self::measure_text_substring_width(buffer, font_system.as_deref_mut(), &candidate(mid), font_size, font_family, font_weight);
            if w <= avail {
                lo = mid;
            } else {
                hi = mid - 1;
            }
        }
        candidate(lo)
    }

    fn measure_text_substring_width(
        buffer: &mut cosmic_text::Buffer,
        mut font_system: Option<&mut cosmic_text::FontSystem>,
        text: &str,
        font_size: f32,
        font_family_opt: Option<&str>,
        font_weight_opt: Option<u16>,
    ) -> f32 {
        if text.is_empty() {
            return 0.0;
        }
        static ZENITH_FONT_ONCE: std::sync::OnceLock<String> = std::sync::OnceLock::new();
        let default_font = ZENITH_FONT_ONCE.get_or_init(|| {
            std::env::var("ZENITH_FONT").unwrap_or_else(|_| "JetBrainsMono Nerd Font".to_string())
        });
        let font_family = font_family_opt.unwrap_or(default_font.as_str());
        let font_weight = font_weight_opt.unwrap_or(400);

        if let Some(ref mut fs) = font_system {
            buffer.set_metrics(cosmic_text::Metrics::new(font_size, font_size * 1.3));
            let is_complex = text.chars().any(|c| (c as u32) > 0x0600);
            let shaping = if is_complex { cosmic_text::Shaping::Advanced } else { cosmic_text::Shaping::Basic };
            buffer.set_text(
                text,
                &cosmic_text::Attrs::new()
                    .family(cosmic_text::Family::Name(font_family))
                    .weight(cosmic_text::Weight(font_weight)),
                shaping,
                None,
            );
            buffer.shape_until_scroll(fs, false);
            // Largura intrínseca = linha mais larga (antes só a 1ª linha era medida).
            if let Some(w) = buffer
                .layout_runs()
                .map(|run| run.glyphs.iter().map(|g| g.w).sum::<f32>())
                .reduce(f32::max)
            {
                return w;
            }
        }
        let char_w = font_size * 0.62;
        text.chars().count() as f32 * char_w
    }

    #[allow(clippy::too_many_arguments)]
    fn collect_computed(
        taffy: &TaffyTree<()>,
        buffer: &mut cosmic_text::Buffer,
        mut font_system: Option<&mut cosmic_text::FontSystem>,
        node: &UiNode,
        cache: &LayoutNodeCache,
        parent_x: f32,
        parent_y: f32,
        active_clip: Option<[f32; 4]>,
        out: &mut Vec<ComputedBox>,
        inherit: Inherit,
        transitions: &mut u32,
    ) {
        let layout = taffy.layout(cache.node_id).unwrap();
        let abs_x = parent_x + layout.location.x;
        let abs_y = parent_y + layout.location.y;

        // Contexto herdado pela subárvore: opacidade acumulada e transição do ancestral mais próximo
        let node_style = node.style();
        let own = Inherit {
            opacity: inherit.opacity * node_style.opacity.unwrap_or(1.0).clamp(0.0, 1.0),
            transition: match &node_style.transition {
                Some((key, kind)) => {
                    *transitions += 1;
                    Some((*transitions, hash_str(key), *kind))
                }
                None => inherit.transition,
            },
        };
        let own_index = out.len();

        match node {
            UiNode::Box { style, children, .. }
            | UiNode::Window { style, children, .. } => {
                let (on_c, on_rc, on_mc, on_su, on_sd, tip) = match node {
                    UiNode::Box { on_click, on_right_click, on_middle_click, on_scroll_up, on_scroll_down, tooltip, .. } => (
                        on_click.clone(),
                        on_right_click.clone(),
                        on_middle_click.clone(),
                        on_scroll_up.clone(),
                        on_scroll_down.clone(),
                        tooltip.clone(),
                    ),
                    _ => (None, None, None, None, None, None),
                };

                let clamped_scroll_y = style.scroll_offset_y;

                out.push(ComputedBox {
                    x: abs_x,
                    y: abs_y,
                    width: layout.size.width,
                    height: layout.size.height,
                    background_color: style.background_color,
                    border_color: style.border_color,
                    border_width: style.border_width,
                    border_radius: style.border_radius,
                    shadow: style.shadow,
                    custom_shader: style.custom_shader.clone(),
                    text: None,
                    image: None,
                    text_input: None,
                    slider: None,
                    switch: None,
                    overflow: style.overflow,
                    scroll_offset_y: clamped_scroll_y,
                    clip_rect: active_clip,
                    on_click: on_c,
                    on_right_click: on_rc,
                    on_middle_click: on_mc,
                    on_scroll_up: on_su,
                    on_scroll_down: on_sd,
                    tooltip: tip,
                    tooltip_active: false,
                    hover_background: style.hover_background,
                    hover_border_color: style.hover_border_color,
                    hovered: false,
                    corner_radii: style.corner_radii,
                    font_family: None,
                    font_weight: None,
                    opacity: 1.0,
                    wrap: false,
                    scroll_max: 0.0,
                    scroll_id: None,
                    drag_id: None,
                    on_drop: None,
                    focused: false,
                    transition: None,
                    anim: None,
                });

                let my_clip = if style.overflow == Overflow::Scroll || style.overflow == Overflow::Hidden {
                    let cur = [abs_x, abs_y, layout.size.width, layout.size.height];
                    match active_clip {
                        Some([cx, cy, cw, ch]) => {
                            let x1 = abs_x.max(cx);
                            let y1 = abs_y.max(cy);
                            let x2 = (abs_x + layout.size.width).min(cx + cw);
                            let y2 = (abs_y + layout.size.height).min(cy + ch);
                            Some([x1, y1, (x2 - x1).max(0.0), (y2 - y1).max(0.0)])
                        }
                        None => Some(cur),
                    }
                } else {
                    active_clip
                };

                // Deslocamento máximo pelo layout real: fundo do conteúdo (+ padding) − altura visível
                let scroll_max = if style.overflow == Overflow::Scroll {
                    let content_bottom = cache
                        .children
                        .iter()
                        .filter_map(|c| taffy.layout(c.node_id).ok())
                        .map(|l| l.location.y + l.size.height)
                        .fold(0.0f32, f32::max)
                        + style.padding[2];
                    (content_bottom - layout.size.height).max(0.0)
                } else {
                    0.0
                };
                let scroll_y = if style.overflow == Overflow::Scroll {
                    style.scroll_offset_y.clamp(0.0, scroll_max)
                } else {
                    0.0
                };
                if let Some(b) = out.get_mut(own_index) {
                    b.scroll_max = scroll_max;
                    b.scroll_offset_y = scroll_y;
                    b.scroll_id = style.scroll_id.clone();
                }

                for (child_node, child_cache) in children.iter().zip(cache.children.iter()) {
                    Self::collect_computed(
                        taffy,
                        buffer,
                        font_system.as_deref_mut(),
                        child_node,
                        child_cache,
                        abs_x,
                        abs_y - scroll_y,
                        my_clip,
                        out,
                        own,
                        transitions,
                    );
                }
            }
            UiNode::Text { style, text, color, font_size, font_family, font_weight } => {
                // Texto que não coube: prefixo + "…" na largura real que o layout deu
                let shown: Arc<str> = if style.truncate {
                    let natural = Self::measure_text_substring_width(
                        buffer, font_system.as_deref_mut(), text, *font_size, font_family.as_deref(), *font_weight,
                    );
                    // Tolerância de 1 px: arredondamento das bordas pelo Taffy
                    if layout.size.width + 1.0 < natural {
                        Self::ellipsize(buffer, font_system.as_deref_mut(), text, layout.size.width, *font_size, font_family.as_deref(), *font_weight).into()
                    } else {
                        text.clone()
                    }
                } else {
                    text.clone()
                };
                out.push(ComputedBox {
                    x: abs_x,
                    y: abs_y,
                    width: layout.size.width,
                    height: layout.size.height,
                    background_color: style.background_color,
                    border_color: style.border_color,
                    border_width: style.border_width,
                    border_radius: style.border_radius,
                    shadow: style.shadow,
                    custom_shader: None,
                    text: Some((shown, *color, *font_size)),
                    image: None,
                    text_input: None,
                    slider: None,
                    switch: None,
                    overflow: style.overflow,
                    scroll_offset_y: 0.0,
                    clip_rect: active_clip,
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                    tooltip_active: false,
                    hover_background: None,
                    hover_border_color: None,
                    hovered: false,
                    corner_radii: None,
                    font_family: font_family.clone(),
                    font_weight: *font_weight,
                    opacity: 1.0,
                    wrap: false,
                    scroll_max: 0.0,
                    scroll_id: None,
                    drag_id: None,
                    on_drop: None,
                    focused: false,
                    transition: None,
                    anim: None,
                });
            }
            UiNode::TextInput {
                style,
                id,
                text,
                placeholder,
                font_size,
                color,
                placeholder_color,
                active,
                cursor_pos,
                selection_range,
                accent_color,
                secret,
                on_change,
                on_submit,
            } => {
                let line_h = font_size * 1.3;
                let cursor_sub = text.get(..*cursor_pos).unwrap_or(text.as_str());
                let cursor_offset_x = Self::measure_text_substring_width(
                    buffer,
                    font_system.as_deref_mut(),
                    cursor_sub,
                    *font_size,
                    None,
                    None,
                );

                let selection_rect = selection_range.as_ref().map(|&(s, e)| {
                    let s_sub = text.get(..s).unwrap_or("");
                    let e_sub = text.get(..e).unwrap_or(text.as_str());
                    let sel_x = Self::measure_text_substring_width(
                        buffer,
                        font_system.as_deref_mut(),
                        s_sub,
                        *font_size,
                        None,
                        None,
                    );
                    let end_x = Self::measure_text_substring_width(
                        buffer,
                        font_system,
                        e_sub,
                        *font_size,
                        None,
                        None,
                    );
                    let sel_w = (end_x - sel_x).max(2.0);
                    let sel_y = ((layout.size.height - line_h) * 0.5).max(0.0);
                    (sel_x, sel_y, sel_w, line_h)
                });

                out.push(ComputedBox {
                    x: abs_x,
                    y: abs_y,
                    width: layout.size.width,
                    height: layout.size.height,
                    background_color: style.background_color,
                    border_color: style.border_color,
                    border_width: style.border_width,
                    border_radius: style.border_radius,
                    shadow: style.shadow,
                    custom_shader: None,
                    text: None,
                    image: None,
                    text_input: Some(ComputedTextInput {
                        id: id.clone(),
                        text: text.clone(),
                        placeholder: placeholder.clone(),
                        font_size: *font_size,
                        color: *color,
                        placeholder_color: *placeholder_color,
                        active: *active,
                        cursor_pos: *cursor_pos,
                        selection_range: *selection_range,
                        cursor_offset_x,
                        selection_rect,
                        accent_color: *accent_color,
                        secret: *secret,
                        on_change: on_change.clone(),
                        on_submit: on_submit.clone(),
                    }),
                    slider: None,
                    switch: None,
                    overflow: style.overflow,
                    scroll_offset_y: 0.0,
                    clip_rect: active_clip,
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                    tooltip_active: false,
                    hover_background: None,
                    hover_border_color: None,
                    hovered: false,
                    corner_radii: None,
                    font_family: None,
                    font_weight: None,
                    opacity: 1.0,
                    wrap: false,
                    scroll_max: 0.0,
                    scroll_id: None,
                    drag_id: None,
                    on_drop: None,
                    focused: false,
                    transition: None,
                    anim: None,
                });
            }
            UiNode::Image { style, src } => {
                out.push(ComputedBox {
                    x: abs_x,
                    y: abs_y,
                    width: layout.size.width,
                    height: layout.size.height,
                    background_color: style.background_color,
                    border_color: style.border_color,
                    border_width: style.border_width,
                    border_radius: style.border_radius,
                    shadow: style.shadow,
                    custom_shader: None,
                    text: None,
                    image: Some(src.clone()),
                    text_input: None,
                    slider: None,
                    switch: None,
                    overflow: style.overflow,
                    scroll_offset_y: 0.0,
                    clip_rect: active_clip,
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                    tooltip_active: false,
                    hover_background: None,
                    hover_border_color: None,
                    hovered: false,
                    corner_radii: None,
                    font_family: None,
                    font_weight: None,
                    opacity: 1.0,
                    wrap: false,
                    scroll_max: 0.0,
                    scroll_id: None,
                    drag_id: None,
                    on_drop: None,
                    focused: false,
                    transition: None,
                    anim: None,
                });
            }
            UiNode::Shader { style, fragment, uniforms } => {
                out.push(ComputedBox {
                    x: abs_x,
                    y: abs_y,
                    width: layout.size.width,
                    height: layout.size.height,
                    background_color: style.background_color,
                    border_color: style.border_color,
                    border_width: style.border_width,
                    border_radius: style.border_radius,
                    shadow: style.shadow,
                    custom_shader: Some(CustomShaderStyle {
                        fragment: fragment.clone(),
                        uniforms: uniforms.clone(),
                    }),
                    text: None,
                    image: None,
                    text_input: None,
                    slider: None,
                    switch: None,
                    overflow: style.overflow,
                    scroll_offset_y: 0.0,
                    clip_rect: active_clip,
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                    tooltip_active: false,
                    hover_background: None,
                    hover_border_color: None,
                    hovered: false,
                    corner_radii: None,
                    font_family: None,
                    font_weight: None,
                    opacity: 1.0,
                    wrap: false,
                    scroll_max: 0.0,
                    scroll_id: None,
                    drag_id: None,
                    on_drop: None,
                    focused: false,
                    transition: None,
                    anim: None,
                });
            }
            UiNode::Slider {
                id,
                min,
                max,
                value,
                track_height,
                thumb_radius,
                track_color,
                active_track_color,
                thumb_color,
                style,
                on_change,
            } => {
                out.push(ComputedBox {
                    x: abs_x,
                    y: abs_y,
                    width: layout.size.width,
                    height: layout.size.height,
                    background_color: style.background_color,
                    border_color: style.border_color,
                    border_width: style.border_width,
                    border_radius: style.border_radius,
                    shadow: style.shadow,
                    custom_shader: None,
                    text: None,
                    image: None,
                    text_input: None,
                    slider: Some(ComputedSlider {
                        id: id.clone(),
                        min: *min,
                        max: *max,
                        value: *value,
                        track_height: *track_height,
                        thumb_radius: *thumb_radius,
                        track_color: *track_color,
                        active_track_color: *active_track_color,
                        thumb_color: *thumb_color,
                        on_change: on_change.clone(),
                    }),
                    switch: None,
                    overflow: style.overflow,
                    scroll_offset_y: 0.0,
                    clip_rect: active_clip,
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                    tooltip_active: false,
                    hover_background: None,
                    hover_border_color: None,
                    hovered: false,
                    corner_radii: None,
                    font_family: None,
                    font_weight: None,
                    opacity: 1.0,
                    wrap: false,
                    scroll_max: 0.0,
                    scroll_id: None,
                    drag_id: None,
                    on_drop: None,
                    focused: false,
                    transition: None,
                    anim: None,
                });
            }
            UiNode::Switch {
                id,
                checked,
                active_color,
                inactive_color,
                thumb_color,
                style,
                on_toggle,
            } => {
                out.push(ComputedBox {
                    x: abs_x,
                    y: abs_y,
                    width: layout.size.width,
                    height: layout.size.height,
                    background_color: style.background_color,
                    border_color: style.border_color,
                    border_width: style.border_width,
                    border_radius: style.border_radius,
                    shadow: style.shadow,
                    custom_shader: None,
                    text: None,
                    image: None,
                    text_input: None,
                    slider: None,
                    switch: Some(ComputedSwitch {
                        id: id.clone(),
                        checked: *checked,
                        active_color: *active_color,
                        inactive_color: *inactive_color,
                        thumb_color: *thumb_color,
                        on_toggle: on_toggle.clone(),
                    }),
                    overflow: style.overflow,
                    scroll_offset_y: 0.0,
                    clip_rect: active_clip,
                    on_click: on_toggle.clone(),
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                    tooltip_active: false,
                    hover_background: None,
                    hover_border_color: None,
                    hovered: false,
                    corner_radii: None,
                    font_family: None,
                    font_weight: None,
                    opacity: 1.0,
                    wrap: false,
                    scroll_max: 0.0,
                    scroll_id: None,
                    drag_id: None,
                    on_drop: None,
                    focused: false,
                    transition: None,
                    anim: None,
                });
            }
        }

        // Propriedades comuns a todo tipo de nó (a caixa do próprio nó é a primeira empurrada)
        let subtree_end = out.len() as u32;
        if let Some(b) = out.get_mut(own_index) {
            b.anim = node_style.animate.as_deref().map(|id| (hash_str(id), subtree_end));
            b.opacity = own.opacity;
            b.transition = own.transition;
            b.drag_id = node_style.drag_id.clone();
            b.on_drop = node_style.on_drop.clone();
            b.wrap = node_style.wrap && matches!(node, UiNode::Text { .. });
        }
    }

    /// 2º passe: Text com `wrap` recebe a altura das linhas na largura que o 1º passe deu.
    /// Retorna true se alguma altura mudou (o layout precisa ser recalculado).
    fn fit_wrapped_text(
        taffy: &mut TaffyTree<()>,
        buffer: &mut cosmic_text::Buffer,
        font_system: &mut Option<&mut cosmic_text::FontSystem>,
        node: &UiNode,
        cache: &mut LayoutNodeCache,
    ) -> bool {
        let mut changed = false;
        match node {
            UiNode::Text { style, text, font_size, font_family, font_weight, .. } if style.wrap && style.height.is_none() => {
                if let Ok(l) = taffy.layout(cache.node_id) {
                    let w = l.size.width;
                    let h = Self::measure_wrapped_height(buffer, font_system.as_deref_mut(), text, w, *font_size, font_family.as_deref(), *font_weight);
                    if (l.size.height - h).abs() > 0.5 {
                        cache.style.size.height = length(h);
                        let _ = taffy.set_style(cache.node_id, cache.style.clone());
                        changed = true;
                    }
                }
            }
            UiNode::Box { children, .. } | UiNode::Window { children, .. } => {
                for (child, child_cache) in children.iter().zip(cache.children.iter_mut()) {
                    changed |= Self::fit_wrapped_text(taffy, buffer, font_system, child, child_cache);
                }
            }
            _ => {}
        }
        changed
    }

    /// Altura de `text` quebrado em `width` px (linhas × 1,3 × fonte)
    pub fn measure_wrapped_height(
        buffer: &mut cosmic_text::Buffer,
        font_system: Option<&mut cosmic_text::FontSystem>,
        text: &str,
        width: f32,
        font_size: f32,
        font_family_opt: Option<&str>,
        font_weight_opt: Option<u16>,
    ) -> f32 {
        let line_h = font_size * 1.3;
        if text.is_empty() || width <= 1.0 {
            return line_h;
        }
        let Some(fs) = font_system else {
            // Sem fontes (testes): estimativa por caracteres
            let per_line = (width / (font_size * 0.62)).floor().max(1.0);
            return (text.chars().count() as f32 / per_line).ceil().max(1.0) * line_h;
        };
        static ZENITH_FONT_ONCE: std::sync::OnceLock<String> = std::sync::OnceLock::new();
        let default_font = ZENITH_FONT_ONCE.get_or_init(|| std::env::var("ZENITH_FONT").unwrap_or_else(|_| "JetBrainsMono Nerd Font".to_string()));
        buffer.set_metrics(cosmic_text::Metrics::new(font_size, line_h));
        buffer.set_size(Some(width), None);
        let shaping = if text.chars().any(|c| (c as u32) > 0x0600) { cosmic_text::Shaping::Advanced } else { cosmic_text::Shaping::Basic };
        buffer.set_text(
            text,
            &cosmic_text::Attrs::new()
                .family(cosmic_text::Family::Name(font_family_opt.unwrap_or(default_font.as_str())))
                .weight(cosmic_text::Weight(font_weight_opt.unwrap_or(400))),
            shaping,
            None,
        );
        buffer.shape_until_scroll(fs, false);
        let lines = buffer.layout_runs().count().max(1);
        // O buffer é compartilhado com as medições de linha única: volta a largura ilimitada
        buffer.set_size(None, None);
        lines as f32 * line_h
    }
}

/// Contexto herdado na coleta das caixas
#[derive(Debug, Clone, Copy)]
struct Inherit {
    opacity: f32,
    transition: Option<(u32, u64, TransitionKind)>,
}

impl Default for Inherit {
    fn default() -> Self {
        Self { opacity: 1.0, transition: None }
    }
}

fn hash_str(s: &str) -> u64 {
    use std::hash::{Hash, Hasher};
    let mut h = std::collections::hash_map::DefaultHasher::new();
    s.hash(&mut h);
    h.finish()
}

impl UiNode {
    /// Estilo do nó, qualquer que seja o tipo
    pub fn style(&self) -> &NodeStyle {
        match self {
            UiNode::Box { style, .. }
            | UiNode::Text { style, .. }
            | UiNode::TextInput { style, .. }
            | UiNode::Image { style, .. }
            | UiNode::Shader { style, .. }
            | UiNode::Slider { style, .. }
            | UiNode::Switch { style, .. }
            | UiNode::Window { style, .. } => style,
        }
    }
}

/// Container rolável é focável/endereçável pela ordem: k-ésima caixa com overflow Scroll
pub fn scroll_ordinal(boxes: &[ComputedBox], index: usize) -> Option<usize> {
    let b = boxes.get(index)?;
    (b.overflow == Overflow::Scroll).then(|| boxes[..index].iter().filter(|b| b.overflow == Overflow::Scroll).count())
}

/// Aplica `delta` ao k-ésimo container rolável da árvore, limitado a [0, max_scroll]. Retorna se mudou.
pub fn scroll_nth_in_tree(root: &mut UiNode, nth: usize, delta: f32, max_scroll: f32) -> bool {
    fn walk(node: &mut UiNode, nth: usize, seen: &mut usize, delta: f32, max_scroll: f32) -> Option<bool> {
        match node {
            UiNode::Box { style, children, .. } | UiNode::Window { style, children, .. } => {
                if style.overflow == Overflow::Scroll {
                    if *seen == nth {
                        let before = style.scroll_offset_y;
                        style.scroll_offset_y = (before.min(max_scroll) + delta).clamp(0.0, max_scroll);
                        return Some((style.scroll_offset_y - before).abs() > f32::EPSILON);
                    }
                    *seen += 1;
                }
                for c in children {
                    if let Some(r) = walk(c, nth, seen, delta, max_scroll) {
                        return Some(r);
                    }
                }
                None
            }
            _ => None,
        }
    }
    walk(root, nth, &mut 0, delta, max_scroll).unwrap_or(false)
}

/// Deslocamentos de todos os containers roláveis (chave = `scroll_id` ou "#ordem")
pub fn scroll_offsets(root: &UiNode) -> Vec<(String, f32)> {
    fn walk(node: &UiNode, seen: &mut usize, out: &mut Vec<(String, f32)>) {
        if let UiNode::Box { style, children, .. } | UiNode::Window { style, children, .. } = node {
            if style.overflow == Overflow::Scroll {
                let key = style.scroll_id.as_deref().map(String::from).unwrap_or_else(|| format!("#{}", seen));
                out.push((key, style.scroll_offset_y));
                *seen += 1;
            }
            for c in children {
                walk(c, seen, out);
            }
        }
    }
    let mut out = Vec::new();
    walk(root, &mut 0, &mut out);
    out
}

/// Restaura deslocamentos salvos por `scroll_offsets` (containers novos começam do topo)
pub fn restore_scroll_offsets(root: &mut UiNode, saved: &[(String, f32)]) {
    fn walk(node: &mut UiNode, seen: &mut usize, saved: &[(String, f32)]) {
        if let UiNode::Box { style, children, .. } | UiNode::Window { style, children, .. } = node {
            if style.overflow == Overflow::Scroll {
                let key = style.scroll_id.as_deref().map(String::from).unwrap_or_else(|| format!("#{}", seen));
                if let Some((_, off)) = saved.iter().find(|(k, _)| *k == key) {
                    style.scroll_offset_y = *off;
                }
                *seen += 1;
            }
            for c in children {
                walk(c, seen, saved);
            }
        }
    }
    walk(root, &mut 0, saved);
}

/// Escala uniforme pós-layout (overlay com `ui_scale`): o layout roda em px lógicos e as caixas
/// são ampliadas para a superfície; ponteiro, renderer e hit-test enxergam a mesma geometria.
pub fn scale_boxes(boxes: &mut [ComputedBox], s: f32) {
    if (s - 1.0).abs() < f32::EPSILON {
        return;
    }
    for b in boxes.iter_mut() {
        b.x *= s;
        b.y *= s;
        b.width *= s;
        b.height *= s;
        b.border_width *= s;
        b.border_radius *= s;
        b.scroll_offset_y *= s;
        b.scroll_max *= s;
        if let Some(ref mut r) = b.corner_radii {
            r.iter_mut().for_each(|v| *v *= s);
        }
        if let Some(ref mut c) = b.clip_rect {
            c.iter_mut().for_each(|v| *v *= s);
        }
        if let Some(ref mut sh) = b.shadow {
            sh.blur *= s;
            sh.offset_x *= s;
            sh.offset_y *= s;
        }
        if let Some((_, _, ref mut fs)) = b.text {
            *fs *= s;
        }
        if let Some(ref mut inp) = b.text_input {
            inp.font_size *= s;
            inp.cursor_offset_x *= s;
            if let Some((ref mut x, ref mut y, ref mut w, ref mut h)) = inp.selection_rect {
                *x *= s;
                *y *= s;
                *w *= s;
                *h *= s;
            }
        }
        if let Some(ref mut sl) = b.slider {
            sl.track_height *= s;
            sl.thumb_radius *= s;
        }
    }
}

/// Caixa alcançável pelo teclado: clicável, slider ou switch, e visível (fora do clip não conta)
pub fn is_focusable(b: &ComputedBox) -> bool {
    let interactive = b.on_click.is_some() || b.slider.is_some() || b.switch.is_some();
    let visible = b.width > 0.0 && b.height > 0.0 && b.clip_rect.is_none_or(|[cx, cy, cw, ch]| {
        b.x + b.width > cx && b.x < cx + cw && b.y + b.height > cy && b.y < cy + ch
    });
    interactive && visible && b.text_input.is_none()
}

/// Índices focáveis em ordem de tabulação (ordem do documento)
pub fn focusable_indices(boxes: &[ComputedBox]) -> Vec<usize> {
    boxes.iter().enumerate().filter(|(_, b)| is_focusable(b)).map(|(i, _)| i).collect()
}

/// Marca a caixa focada e desenha o anel: borda de 2 px na cor de foco
pub fn apply_focus(boxes: &mut [ComputedBox], index: Option<usize>, ring: Color) {
    for (i, b) in boxes.iter_mut().enumerate() {
        b.focused = Some(i) == index;
        if b.focused {
            b.border_color = ring;
            b.hover_border_color = Some(ring);
            b.border_width = b.border_width.max(2.0);
        }
    }
}

/// Estado de uma caixa com `animate = true`: retângulo de partida, alvo e início da mola
#[derive(Debug, Clone, Copy)]
pub struct LayoutAnim {
    pub from: [f32; 4],
    pub to: [f32; 4],
    pub start: std::time::Instant,
}

/// Anima caixas com `animate = true` entre layouts: quando o alvo (x, y, w, h) muda, parte do
/// retângulo exibido agora e segue `spring_progress`; a subárvore acompanha o deslocamento.
/// Em ordem reversa, para que uma caixa animada dentro de outra componha os dois deslocamentos.
/// Retorna true enquanto alguma mola não assentou (o chamador pede outro frame).
pub fn apply_layout_animations(
    boxes: &mut [ComputedBox],
    state: &mut std::collections::HashMap<u64, LayoutAnim>,
    now: std::time::Instant,
) -> bool {
    let settled = now - std::time::Duration::from_secs_f32(TRANSITION_SECS);
    let lerp = |a: [f32; 4], b: [f32; 4], p: f32| -> [f32; 4] {
        [a[0] + (b[0] - a[0]) * p, a[1] + (b[1] - a[1]) * p, a[2] + (b[2] - a[2]) * p, a[3] + (b[3] - a[3]) * p]
    };
    let mut seen: Vec<u64> = Vec::new();
    let mut animating = false;
    for i in (0..boxes.len()).rev() {
        let Some((key, end)) = boxes[i].anim else { continue };
        seen.push(key);
        let b = &boxes[i];
        let target = [b.x, b.y, b.width, b.height];
        let entry = state.entry(key).or_insert(LayoutAnim { from: target, to: target, start: settled });
        let changed = entry.to.iter().zip(target.iter()).any(|(a, b)| (a - b).abs() > 0.5);
        if changed {
            let p = spring_progress(now.duration_since(entry.start).as_secs_f32());
            entry.from = lerp(entry.from, entry.to, p);
            entry.to = target;
            entry.start = now;
        }
        let elapsed = now.duration_since(entry.start).as_secs_f32();
        if elapsed >= TRANSITION_SECS {
            continue;
        }
        let p = spring_progress(elapsed);
        animating = true;
        let shown = lerp(entry.from, entry.to, p);
        let (dx, dy) = (shown[0] - target[0], shown[1] - target[1]);
        let b = &mut boxes[i];
        (b.x, b.y, b.width, b.height) = (shown[0], shown[1], shown[2], shown[3]);
        let end = (end as usize).min(boxes.len());
        for c in boxes.iter_mut().take(end).skip(i + 1) {
            c.x += dx;
            c.y += dy;
        }
    }
    state.retain(|k, _| seen.contains(k));
    animating
}

/// Aplica as transições em curso: `progress(ordem, hash)` devolve o avanço da mola (1 = assentada)
pub fn apply_transitions(boxes: &mut [ComputedBox], progress: impl Fn(u32, u64) -> f32) {
    for b in boxes.iter_mut() {
        if let Some((ord, key, kind)) = b.transition {
            let p = progress(ord, key);
            if p < 1.0 {
                b.opacity *= p;
                if kind == TransitionKind::Slide {
                    b.y += (1.0 - p) * 10.0;
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_layout_animation_springs_box_and_carries_subtree() {
        use std::time::{Duration, Instant};
        let mk = |x: f32, w: f32, anim: Option<(u64, u32)>| ComputedBox { x, y: 0.0, width: w, height: 20.0, anim, ..Default::default() };
        let mut state = std::collections::HashMap::new();
        let t0 = Instant::now();
        // 1º layout: só registra (nada anima ao abrir)
        let mut boxes = vec![mk(100.0, 200.0, Some((7, 2))), mk(110.0, 50.0, None)];
        assert!(!apply_layout_animations(&mut boxes, &mut state, t0));
        assert_eq!(boxes[0].x, 100.0);
        // Alvo muda: no instante da troca a caixa ainda está no lugar antigo e o filho acompanha
        let mut boxes = vec![mk(50.0, 300.0, Some((7, 2))), mk(60.0, 50.0, None)];
        assert!(apply_layout_animations(&mut boxes, &mut state, t0 + Duration::from_millis(1)));
        assert!((boxes[0].x - 100.0).abs() < 1.0 && (boxes[0].width - 200.0).abs() < 2.0, "{:?}", (boxes[0].x, boxes[0].width));
        assert!((boxes[1].x - (60.0 + boxes[0].x - 50.0)).abs() < 0.01, "filho desloca junto");
        // Meio do caminho e depois assentado no alvo
        let mut mid = vec![mk(50.0, 300.0, Some((7, 2))), mk(60.0, 50.0, None)];
        apply_layout_animations(&mut mid, &mut state, t0 + Duration::from_millis(60));
        assert!(mid[0].x < 100.0 && mid[0].x > 50.0, "x={}", mid[0].x);
        let mut end = vec![mk(50.0, 300.0, Some((7, 2))), mk(60.0, 50.0, None)];
        assert!(!apply_layout_animations(&mut end, &mut state, t0 + Duration::from_secs(1)));
        assert_eq!((end[0].x, end[0].width, end[1].x), (50.0, 300.0, 60.0));
        // Caixa que sumiu do layout sai do estado
        apply_layout_animations(&mut [mk(0.0, 1.0, None)], &mut state, t0 + Duration::from_secs(2));
        assert!(state.is_empty());
    }

    #[test]
    fn test_secret_mask_maps_byte_indices_both_ways() {
        let real = "sẽnha"; // multibyte: índices de byte do real ≠ do mascarado
        assert_eq!(secret_mask(real), "•••••");
        let after_e = real.char_indices().nth(2).unwrap().0; // cursor depois de "sẽ"
        let shown = secret_to_display(real, after_e);
        assert_eq!(shown, 2 * '•'.len_utf8());
        assert_eq!(secret_to_real(real, shown), after_e);
        assert_eq!(secret_to_real(real, 99), real.len(), "além do fim prende no fim");

        let mut inp = ComputedTextInput {
            id: None, text: String::new(), placeholder: String::new(), font_size: 12.0,
            color: Color::rgb(255, 255, 255), placeholder_color: Color::rgb(255, 255, 255), active: true,
            cursor_pos: 0, selection_range: None, cursor_offset_x: 0.0, selection_rect: None,
            accent_color: None, secret: true, on_change: None, on_submit: None,
        };
        inp.sync_editor(real, real.len(), Some((0, after_e)));
        assert_eq!((inp.text.as_str(), inp.cursor_pos, inp.selection_range), ("•••••", 15, Some((0, 6))));
    }

    #[test]
    fn test_root_layout_width() {
        let mut engine = LayoutEngine::new();
        let root = UiNode::Box {
            style: NodeStyle {
                height: Some(length(44.0)),
                ..Default::default()
            },
            children: vec![
                UiNode::Box {
                    style: NodeStyle {
                        flex_grow: 1.0,
                        height: Some(length(36.0)),
                        ..Default::default()
                    },
                    children: vec![],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                }
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };
        let computed = engine.compute(&root, 1346.0, 44.0);
        println!("Computed boxes: {:?}", computed);
        assert_eq!(computed[0].width, 1346.0);
        assert_eq!(computed[1].width, 1346.0);
    }

    #[test]
    fn test_bar_clusters_distribution() {
        let mut engine = LayoutEngine::new();
        let root = UiNode::Box {
            style: NodeStyle {
                height: Some(length(44.0)),
                padding: [4.0, 12.0, 4.0, 12.0],
                ..Default::default()
            },
            children: vec![
                UiNode::Box {
                    style: NodeStyle {
                        flex_grow: 1.0,
                        height: Some(length(36.0)),
                        flex_direction: FlexDirection::Row,
                        ..Default::default()
                    },
                    children: vec![
                        UiNode::Box {
                            style: NodeStyle { width: Some(length(100.0)), height: Some(length(30.0)), ..Default::default() },
                            children: vec![],
                            on_click: None,
                            on_right_click: None,
                            on_middle_click: None,
                            on_scroll_up: None,
                            on_scroll_down: None,
                            tooltip: None,
                        },
                        UiNode::Box {
                            style: NodeStyle { flex_grow: 1.0, ..Default::default() },
                            children: vec![],
                            on_click: None,
                            on_right_click: None,
                            on_middle_click: None,
                            on_scroll_up: None,
                            on_scroll_down: None,
                            tooltip: None,
                        },
                        UiNode::Box {
                            style: NodeStyle { width: Some(length(80.0)), height: Some(length(30.0)), ..Default::default() },
                            children: vec![],
                            on_click: None,
                            on_right_click: None,
                            on_middle_click: None,
                            on_scroll_up: None,
                            on_scroll_down: None,
                            tooltip: None,
                        },
                        UiNode::Box {
                            style: NodeStyle { flex_grow: 1.0, ..Default::default() },
                            children: vec![],
                            on_click: None,
                            on_right_click: None,
                            on_middle_click: None,
                            on_scroll_up: None,
                            on_scroll_down: None,
                            tooltip: None,
                        },
                        UiNode::Box {
                            style: NodeStyle { width: Some(length(120.0)), height: Some(length(30.0)), ..Default::default() },
                            children: vec![],
                            on_click: None,
                            on_right_click: None,
                            on_middle_click: None,
                            on_scroll_up: None,
                            on_scroll_down: None,
                            tooltip: None,
                        },
                    ],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                }
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };
        let computed = engine.compute(&root, 1346.0, 44.0);
        assert_eq!(computed[0].width, 1346.0);
        // Container width = 1346 - 24 = 1322
        assert_eq!(computed[1].width, 1322.0);
        // Right cluster (last element in computed) should end near 1346 - 12 = 1334
        let right_cluster = &computed[computed.len() - 1];
        assert_eq!(right_cluster.x + right_cluster.width, 1334.0);
    }

    #[test]
    fn test_text_input_image_and_scroll_layout() {
        let mut engine = LayoutEngine::new();
        let root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(400.0)),
                height: Some(length(300.0)),
                overflow: Overflow::Scroll,
                scroll_offset_y: 50.0,
                flex_direction: FlexDirection::Column,
                ..Default::default()
            },
            children: vec![
                UiNode::TextInput {
                    id: Some("search_input".to_string()),
                    text: "hello".to_string(),
                    placeholder: "Search...".to_string(),
                    font_size: 14.0,
                    color: Color::rgb(255, 255, 255),
                    placeholder_color: Color::rgb(150, 150, 150),
                    active: true,
                    cursor_pos: 5,
                    selection_range: None,
                    accent_color: None,
                    secret: false,
                    style: NodeStyle {
                        width: Some(length(300.0)),
                        // Conteúdo (336 + 32) maior que a área visível (300): rola até 68 px
                        height: Some(length(336.0)),
                        flex_shrink: 0.0,
                        ..Default::default()
                    },
                    on_change: Some("change_cb".into()),
                    on_submit: Some("submit_cb".into()),
                },
                UiNode::Image {
                    src: "/tmp/icon.png".into(),
                    style: NodeStyle {
                        width: Some(length(32.0)),
                        height: Some(length(32.0)),
                        flex_shrink: 0.0,
                        ..Default::default()
                    },
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let computed = engine.compute(&root, 400.0, 300.0);
        assert_eq!(computed.len(), 3);
        assert_eq!(computed[0].overflow, Overflow::Scroll);
        assert_eq!(computed[0].scroll_offset_y, 50.0);
        assert_eq!(computed[0].scroll_max, 68.0, "scroll_max vem do layout real");

        let input_box = &computed[1];
        assert!(input_box.text_input.is_some());
        assert_eq!(input_box.text_input.as_ref().unwrap().text, "hello");
        // Due to scroll_offset_y: 50.0, children y should be offset by -50.0
        assert_eq!(input_box.y, -50.0);

        let img_box = &computed[2];
        assert_eq!(img_box.image.as_deref(), Some("/tmp/icon.png"));
    }

    fn text(t: &str, wrap: bool) -> UiNode {
        UiNode::Text {
            text: t.into(),
            font_size: 10.0,
            color: Color::rgb(255, 255, 255),
            font_family: None,
            font_weight: None,
            style: NodeStyle { wrap, ..Default::default() },
        }
    }

    fn column(style: NodeStyle, children: Vec<UiNode>) -> UiNode {
        UiNode::Box {
            style: NodeStyle { flex_direction: FlexDirection::Column, ..style },
            children,
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        }
    }

    #[test]
    fn test_scroll_offset_clamped_to_real_content_and_flex_grow_scroll() {
        let mut engine = LayoutEngine::new();
        // Offset além do conteúdo é limitado; container rolável com flex_grow encolhe ao espaço do pai
        let filler = |h: f32| column(NodeStyle { height: Some(length(h)), width: Some(length(10.0)), flex_shrink: 0.0, ..Default::default() }, vec![]);
        let root = column(
            NodeStyle { width: Some(length(100.0)), height: Some(length(200.0)), ..Default::default() },
            vec![
                filler(40.0),
                column(
                    NodeStyle { flex_grow: 1.0, flex_basis: Some(length(0.0)), overflow: Overflow::Scroll, scroll_offset_y: 9999.0, scroll_id: Some("pagina".into()), ..Default::default() },
                    vec![filler(300.0), filler(300.0)],
                ),
            ],
        );
        let computed = engine.compute(&root, 100.0, 200.0);
        let scroll = computed.iter().find(|b| b.overflow == Overflow::Scroll).unwrap();
        assert_eq!(scroll.height, 160.0, "flex_grow ocupa o resto (200 − 40), não a altura do conteúdo");
        assert_eq!(scroll.scroll_max, 440.0);
        assert_eq!(scroll.scroll_offset_y, 440.0, "offset limitado ao conteúdo");
        assert_eq!(scroll.scroll_id.as_deref(), Some("pagina"));
    }

    #[test]
    fn test_wrapped_text_grows_in_height_and_opacity_inherits() {
        let mut engine = LayoutEngine::new();
        let long = "palavra ".repeat(40);
        let root = column(
            NodeStyle { width: Some(length(120.0)), height: Some(length(400.0)), opacity: Some(0.5), ..Default::default() },
            vec![text(&long, true), text("curto", false)],
        );
        let computed = engine.compute(&root, 120.0, 400.0);
        let wrapped = &computed[1];
        assert!(wrapped.wrap);
        assert_eq!(wrapped.width, 120.0, "texto com quebra ocupa a largura do pai");
        assert!(wrapped.height > 10.0 * 1.3 * 5.0, "várias linhas: {}", wrapped.height);
        assert!(computed[2].y >= wrapped.y + wrapped.height, "irmão vem depois do bloco quebrado");
        assert!(computed.iter().all(|b| (b.opacity - 0.5).abs() < 1e-6), "opacidade herdada");
    }

    #[test]
    fn test_scroll_helpers_scale_focus_and_transitions() {
        let mut root = column(
            NodeStyle { overflow: Overflow::Scroll, height: Some(length(50.0)), ..Default::default() },
            vec![column(NodeStyle { overflow: Overflow::Scroll, scroll_id: Some("b".into()), ..Default::default() }, vec![])],
        );
        assert!(scroll_nth_in_tree(&mut root, 1, 30.0, 20.0), "2º container, limitado a 20");
        let saved = scroll_offsets(&root);
        assert_eq!(saved, vec![("#0".to_string(), 0.0), ("b".to_string(), 20.0)]);
        let mut fresh = root.clone();
        scroll_nth_in_tree(&mut fresh, 1, -20.0, 20.0);
        restore_scroll_offsets(&mut fresh, &saved);
        assert_eq!(scroll_offsets(&fresh), saved);

        let mut boxes = vec![
            ComputedBox { width: 10.0, height: 10.0, on_click: Some("a".into()), transition: Some((1, 7, TransitionKind::Slide)), ..Default::default() },
            ComputedBox { width: 10.0, height: 10.0, ..Default::default() },
            ComputedBox { y: 100.0, width: 10.0, height: 10.0, on_click: Some("b".into()), clip_rect: Some([0.0, 0.0, 50.0, 50.0]), ..Default::default() },
        ];
        assert_eq!(focusable_indices(&boxes), vec![0], "não clicável e fora do clip não recebem foco");
        apply_focus(&mut boxes, Some(0), Color::rgb(1, 2, 3));
        assert!(boxes[0].focused && boxes[0].border_width >= 2.0 && boxes[0].border_color == Color::rgb(1, 2, 3));
        apply_transitions(&mut boxes, |_, _| 0.5);
        assert!((boxes[0].opacity - 0.5).abs() < 1e-6 && (boxes[0].y - 5.0).abs() < 1e-6);
        scale_boxes(&mut boxes, 2.0);
        assert_eq!((boxes[0].width, boxes[0].y), (20.0, 10.0));
        assert!(spring_progress(0.0) == 0.0 && spring_progress(TRANSITION_SECS) > 0.999);
    }

    #[test]
    fn test_box_tooltip_property() {
        let mut engine = LayoutEngine::new();
        let root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(200.0)),
                height: Some(length(40.0)),
                ..Default::default()
            },
            children: vec![],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: Some("Click to toggle Wi-Fi".into()),
        };

        let computed = engine.compute(&root, 200.0, 40.0);
        assert_eq!(computed.len(), 1);
        assert_eq!(computed[0].tooltip.as_deref(), Some("Click to toggle Wi-Fi"));
        assert!(!computed[0].tooltip_active);
    }

    #[test]
    fn test_taffy_node_recycling_on_incremental_mutations() {
        let mut engine = LayoutEngine::new();

        // 1. Initial UI Tree: Root Box with 2 children (Text + Box with child Image)
        let initial_root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(500.0)),
                height: Some(length(300.0)),
                ..Default::default()
            },
            children: vec![
                UiNode::Text {
                    text: "Initial Title".into(),
                    font_size: 16.0,
                    color: Color::rgb(255, 255, 255),
                    font_family: None,
                    font_weight: None,
                    style: NodeStyle::default(),
                },
                UiNode::Box {
                    style: NodeStyle {
                        width: Some(length(200.0)),
                        height: Some(length(50.0)),
                        ..Default::default()
                    },
                    children: vec![
                        UiNode::Image {
                            src: "/path/to/icon.png".into(),
                            style: NodeStyle::default(),
                        }
                    ],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let boxes1 = engine.compute(&initial_root, 500.0, 300.0);
        assert_eq!(boxes1.len(), 4);
        let root_id_1 = engine.root_node_id().expect("root node exists");
        let initial_count = engine.node_count();
        assert_eq!(initial_count, 4);

        // 2. Incremental Mutation: change text and width of the child box (preserving topology)
        let mutated_root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(500.0)),
                height: Some(length(300.0)),
                ..Default::default()
            },
            children: vec![
                UiNode::Text {
                    text: "Updated Title".into(),
                    font_size: 16.0,
                    color: Color::rgb(200, 200, 200),
                    font_family: None,
                    font_weight: None,
                    style: NodeStyle::default(),
                },
                UiNode::Box {
                    style: NodeStyle {
                        width: Some(length(220.0)), // width mutated
                        height: Some(length(50.0)),
                        background_color: Color::rgb(10, 20, 30),
                        ..Default::default()
                    },
                    children: vec![
                        UiNode::Image {
                            src: "/path/to/icon.png".into(),
                            style: NodeStyle::default(),
                        }
                    ],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let boxes2 = engine.compute(&mutated_root, 500.0, 300.0);
        assert_eq!(boxes2.len(), 4);
        // Root NodeId must be recycled across frame computations!
        assert_eq!(engine.root_node_id(), Some(root_id_1));
        // Node count must remain identical (zero node allocations/leakages)
        assert_eq!(engine.node_count(), initial_count);
        // Mutated width must be reflected in computed box
        assert_eq!(boxes2[2].width, 220.0);

        // 3. Child addition: add an extra box
        let expanded_root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(500.0)),
                height: Some(length(300.0)),
                ..Default::default()
            },
            children: vec![
                UiNode::Text {
                    text: "Updated Title".into(),
                    font_size: 16.0,
                    color: Color::rgb(200, 200, 200),
                    font_family: None,
                    font_weight: None,
                    style: NodeStyle::default(),
                },
                UiNode::Box {
                    style: NodeStyle {
                        width: Some(length(220.0)),
                        height: Some(length(50.0)),
                        ..Default::default()
                    },
                    children: vec![
                        UiNode::Image {
                            src: "/path/to/icon.png".into(),
                            style: NodeStyle::default(),
                        }
                    ],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
                UiNode::Box {
                    style: NodeStyle {
                        width: Some(length(80.0)),
                        height: Some(length(40.0)),
                        ..Default::default()
                    },
                    children: vec![],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        let boxes3 = engine.compute(&expanded_root, 500.0, 300.0);
        assert_eq!(boxes3.len(), 5);
        assert_eq!(engine.root_node_id(), Some(root_id_1));
        assert_eq!(engine.node_count(), initial_count + 1);

        // 4. Child removal: remove the last child, shrinking back
        let shrunk_root = mutated_root;
        let boxes4 = engine.compute(&shrunk_root, 500.0, 300.0);
        assert_eq!(boxes4.len(), 4);
        assert_eq!(engine.root_node_id(), Some(root_id_1));
        assert_eq!(engine.node_count(), initial_count);
    }

    #[test]
    fn test_truncate_does_not_ellipsize_text_that_fits() {
        // Regressão: o Taffy arredondava a largura medida (57,6 → 57) e o texto ganhava "…" com folga
        let mut fs = cosmic_text::FontSystem::new();
        let words = ["Contínua", "Compacta", "Ilha Dinâmica", "Flutuante", "Segmentada", "Módulos Separados", "Configurações", "Notificações"];
        for size in [11.0, 12.0, 13.0, 14.0] {
            for weight in [400u16, 600, 700] {
                for w in words {
                    let t = UiNode::Text {
                        text: w.into(),
                        font_size: size,
                        color: Color::rgb(255, 255, 255),
                        font_family: None,
                        font_weight: Some(weight),
                        style: NodeStyle { truncate: true, ..Default::default() },
                    };
                    let root = column(NodeStyle { width: Some(length(400.0)), height: Some(length(40.0)), ..Default::default() }, vec![t]);
                    let mut engine = LayoutEngine::new();
                    let mut out = Vec::new();
                    engine.compute_into(&root, 400.0, 40.0, &mut out, Some(&mut fs));
                    let shown = out.iter().find_map(|b| b.text.as_ref().map(|t| t.0.to_string())).unwrap();
                    assert_eq!(shown, w, "size={} weight={}", size, weight);
                }
            }
        }
    }

    #[test]
    fn test_text_measurement_font_family_and_weight() {
        let mut buffer = cosmic_text::Buffer::new_empty(cosmic_text::Metrics::new(14.0, 18.0));
        let mut fs = cosmic_text::FontSystem::new();
        let w_normal = LayoutEngine::measure_text_substring_width(
            &mut buffer,
            Some(&mut fs),
            "Zenith Desktop Shell",
            14.0,
            Some("Inter"),
            Some(400),
        );
        let w_bold = LayoutEngine::measure_text_substring_width(
            &mut buffer,
            Some(&mut fs),
            "Zenith Desktop Shell",
            14.0,
            Some("Inter"),
            Some(700),
        );
        assert!(w_normal > 0.0);
        assert!(w_bold > 0.0);

        let w_nerd = LayoutEngine::measure_text_substring_width(
            &mut buffer,
            Some(&mut fs),
            "󰀻 WiFi Connected",
            14.0,
            None,
            None,
        );
        assert!(w_nerd > 0.0);
    }

    #[test]
    fn test_text_measurement_multiline_uses_widest_line() {
        let mut buffer = cosmic_text::Buffer::new_empty(cosmic_text::Metrics::new(14.0, 18.0));
        let mut fs = cosmic_text::FontSystem::new();
        let mut measure = |t: &str| {
            LayoutEngine::measure_text_substring_width(&mut buffer, Some(&mut fs), t, 14.0, None, None)
        };
        let w_long = measure("Zenith Desktop Shell");
        let w_multi = measure("ab\nZenith Desktop Shell");
        assert!(w_long > 0.0);
        assert!((w_multi - w_long).abs() < 0.5, "multi={} long={}", w_multi, w_long);
    }
    #[test]
    fn test_scroll_offset_bounded_by_content() {
        let mut root = UiNode::Box {
            style: NodeStyle {
                width: Some(length(400.0)),
                height: Some(length(200.0)),
                overflow: Overflow::Scroll,
                scroll_offset_y: 0.0,
                ..Default::default()
            },
            children: vec![
                UiNode::Box {
                    style: NodeStyle {
                        width: Some(length(400.0)),
                        height: Some(length(300.0)),
                        ..Default::default()
                    },
                    children: vec![],
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                },
            ],
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
        };

        // Scroll down past maximum content (300 - 200 = 100 max scroll)
        update_scroll_offset_in_tree(&mut root, 150.0);
        if let UiNode::Box { style, .. } = &root {
            assert_eq!(style.scroll_offset_y, 100.0, "scroll_offset_y must be clamped to max_scroll");
        }

        // Scroll up past 0
        update_scroll_offset_in_tree(&mut root, -200.0);
        if let UiNode::Box { style, .. } = &root {
            assert_eq!(style.scroll_offset_y, 0.0, "scroll_offset_y must be clamped to 0.0");
        }
    }

}
