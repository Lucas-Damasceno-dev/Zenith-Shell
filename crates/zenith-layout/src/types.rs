use std::sync::Arc;
use taffy::prelude::*;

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

/// Image scaling/cropping mode inside its bounding box.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum ImageFit {
    #[default]
    Fill,
    Cover,
    Contain,
}

impl ImageFit {
    pub fn parse(s: &str) -> Option<Self> {
        match s.trim().to_ascii_lowercase().as_str() {
            "fill" => Some(Self::Fill),
            "cover" => Some(Self::Cover),
            "contain" => Some(Self::Contain),
            _ => None,
        }
    }
}

/// Resolve line height in pixels from `font_size` and optional `line_height`
/// (<= 4.0 treated as multiplier, > 4.0 treated as absolute pixels; None defaults to `font_size * 1.3`).
#[inline]
pub fn resolve_line_height(font_size: f32, line_height: Option<f32>) -> f32 {
    match line_height {
        Some(lh) if lh > 0.0 => {
            if lh <= 4.0 {
                font_size * lh
            } else {
                lh
            }
        }
        _ => font_size * 1.3,
    }
}

/// Gradient geometry kind.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum GradientKind {
    #[default]
    Linear,
    Radial,
}

impl GradientKind {
    pub fn parse(s: &str) -> Option<Self> {
        match s.trim().to_ascii_lowercase().as_str() {
            "linear" => Some(Self::Linear),
            "radial" => Some(Self::Radial),
            _ => None,
        }
    }
}

/// Gradiente linear ou radial de fundo: `from` → `to`.
/// Linear usa `angle` em graus (0 = esquerda→direita, 90 = cima→baixo).
/// Radial usa centro normalizado `(cx, cy)` (default 0.5, 0.5) e `radius` relativo à maior dimensão (default 0.75).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct GradientStyle {
    pub from: Color,
    pub to: Color,
    pub angle: f32,
    pub kind: GradientKind,
    pub cx: f32,
    pub cy: f32,
    pub radius: f32,
}

impl GradientStyle {
    pub const fn linear(from: Color, to: Color, angle: f32) -> Self {
        Self {
            from,
            to,
            angle,
            kind: GradientKind::Linear,
            cx: 0.5,
            cy: 0.5,
            radius: 0.75,
        }
    }

    pub const fn radial(from: Color, to: Color, cx: f32, cy: f32, radius: f32) -> Self {
        Self {
            from,
            to,
            angle: 90.0,
            kind: GradientKind::Radial,
            cx,
            cy,
            radius,
        }
    }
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
    pub pressed_background: Option<Color>,
    pub inner_highlight: Option<Color>,
    pub image_fit: ImageFit,
    pub letter_spacing: Option<f32>,
    pub line_height: Option<f32>,
    /// `border_radius = { top_left, top_right, bottom_right, bottom_left }` (ou top/bottom/left/right)
    pub corner_radii: Option<[f32; 4]>,
    /// Text: pode encolher até 0 no flex (e no máximo 100% do pai); o excedente vira "…" medido com a fonte
    pub truncate: bool,
    pub shadow: Option<ShadowStyle>,
    pub gradient: Option<GradientStyle>,
    pub custom_shader: Option<CustomShaderStyle>,
    pub overflow: Overflow,
    pub scroll_offset_y: f32,
    pub opacity: Option<f32>,
    pub scale: Option<f32>,
    /// Text: quebra linhas na largura disponível (altura medida num 2º passe de layout)
    pub wrap: bool,
    /// Container rolável: o deslocamento é preservado entre recargas por esta chave (senão pela ordem)
    /// Text: largura mínima = largura medida deste modelo (ex.: "100%", "00:00"). Números que mudam
    /// (telemetria, bateria, relógio) não empurram o layout a cada tick nem disparam animações.
    pub width_template: Option<Arc<str>>,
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
            pressed_background: None,
            inner_highlight: None,
            image_fit: ImageFit::Fill,
            letter_spacing: None,
            line_height: None,
            corner_radii: None,
            truncate: false,
            shadow: None,
            gradient: None,
            custom_shader: None,
            overflow: Overflow::Visible,
            scroll_offset_y: 0.0,
            opacity: None,
            scale: None,
            wrap: false,
            width_template: None,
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
    pub gradient: Option<GradientStyle>,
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
    pub pressed_background: Option<Color>,
    pub inner_highlight: Option<Color>,
    pub image_fit: ImageFit,
    pub letter_spacing: Option<f32>,
    pub line_height: Option<f32>,
    pub hovered: bool,
    pub hover_progress: f32,
    pub pressed: bool,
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
    /// Animação de layout: (hash do id, índice final exclusivo da subárvore em `boxes`, scroll_y acumulado dos ancestrais)
    pub anim: Option<(u64, u32, f32)>,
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

#[inline]
pub(crate) fn lerp_color(a: Color, b: Color, t: f32) -> Color {
    let t = t.clamp(0.0, 1.0);
    if t <= 0.0 {
        return a;
    }
    if t >= 1.0 {
        return b;
    }
    let mix = |x: u8, y: u8| -> u8 {
        (x as f32 + (y as f32 - x as f32) * t).round().clamp(0.0, 255.0) as u8
    };
    Color::rgba(mix(a.r, b.r), mix(a.g, b.g), mix(a.b, b.b), mix(a.a, b.a))
}

#[inline]
fn tint_pressed(base: Color) -> Color {
    if base.a == 0 {
        return Color::rgba(255, 255, 255, 28);
    }
    let lum = 0.2126 * base.r as f32 + 0.7152 * base.g as f32 + 0.0722 * base.b as f32;
    let target = if lum > 64.0 {
        Color::rgba(0, 0, 0, base.a)
    } else {
        Color::rgba(255, 255, 255, base.a)
    };
    lerp_color(base, target, 0.12)
}

impl ComputedBox {
    #[inline]
    fn hover_t(&self) -> f32 {
        if self.hover_progress > 0.0 {
            self.hover_progress.clamp(0.0, 1.0)
        } else if self.hovered {
            1.0
        } else {
            0.0
        }
    }

    #[inline]
    fn is_interactive(&self) -> bool {
        self.on_click.is_some() || self.slider.is_some() || self.switch.is_some()
    }

    /// Fundo efetivo (interpola para `hover_background` e aplica estado `pressed`)
    pub fn effective_background(&self) -> Color {
        let t = self.hover_t();
        let base = match self.hover_background {
            Some(hc) if t > 0.0 => lerp_color(self.background_color, hc, t),
            _ => self.background_color,
        };
        if self.pressed {
            if let Some(pc) = self.pressed_background {
                return pc;
            }
            if self.is_interactive() {
                return tint_pressed(base);
            }
        }
        base
    }

    /// Borda efetiva (interpola para `hover_border_color`)
    pub fn effective_border(&self) -> Color {
        let t = self.hover_t();
        match self.hover_border_color {
            Some(hc) if t > 0.0 => lerp_color(self.border_color, hc, t),
            _ => self.border_color,
        }
    }

    /// Alias para `effective_border`.
    #[inline]
    pub fn effective_border_color(&self) -> Color {
        self.effective_border()
    }

    /// Gradiente efetivo da caixa, levando em conta `hover_progress`/`hover_background` e `pressed`.
    pub fn effective_gradient(&self) -> Option<GradientStyle> {
        let mut g = self.gradient?;
        if let Some(hc) = self.hover_background {
            let t = self.hover_t();
            if t >= 0.999 || (self.hovered && self.hover_progress == 0.0) {
                return None;
            }
            if t > 0.0 {
                g.from = lerp_color(g.from, hc, t);
                g.to = lerp_color(g.to, hc, t);
            }
        }
        if self.pressed {
            if self.pressed_background.is_some() {
                return None;
            }
            if self.is_interactive() {
                g.from = tint_pressed(g.from);
                g.to = tint_pressed(g.to);
            }
        }
        Some(g)
    }

    pub(crate) fn has_hover_style(&self) -> bool {
        self.hover_background.is_some() || self.hover_border_color.is_some()
    }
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
            gradient: None,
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
            pressed_background: None,
            inner_highlight: None,
            image_fit: ImageFit::Fill,
            letter_spacing: None,
            line_height: None,
            hovered: false,
            hover_progress: 0.0,
            pressed: false,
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

