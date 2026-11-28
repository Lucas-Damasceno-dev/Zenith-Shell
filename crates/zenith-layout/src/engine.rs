use std::sync::Arc;
use taffy::prelude::*;
use taffy::style::{ExpandedDimension, LengthPercentageAuto, Style};
use taffy::TaffyTree;

use crate::types::*;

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
                    let mut font_system = font_system;
                    let actual_width = Self::measure_text_substring_width_with_spacing(
                        buffer,
                        font_system.as_deref_mut(),
                        text,
                        *font_size,
                        font_family.as_deref(),
                        *font_weight,
                        style.letter_spacing,
                    );
                    let mut actual_width = actual_width;
                    if let Some(ref template) = style.width_template {
                        let reserved = Self::measure_text_substring_width_with_spacing(
                            buffer,
                            font_system,
                            template,
                            *font_size,
                            font_family.as_deref(),
                            *font_weight,
                            style.letter_spacing,
                        );
                        actual_width = actual_width.max(reserved);
                    }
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
                    let h = match style.line_height {
                        Some(lh) if lh > 0.0 => resolve_line_height(*font_size, Some(lh)),
                        _ => if style.wrap { *font_size * 1.3 } else { *font_size * 1.2 },
                    };
                    taffy_style.size.height = length(h);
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
        letter_spacing: Option<f32>,
    ) -> String {
        let bounds: Vec<usize> = text.char_indices().map(|(b, _)| b).chain(std::iter::once(text.len())).collect();
        let candidate = |k: usize| format!("{}…", text[..bounds[k]].trim_end());
        let (mut lo, mut hi) = (0usize, bounds.len() - 1);
        while lo < hi {
            let mid = (lo + hi).div_ceil(2);
            let w = Self::measure_text_substring_width_with_spacing(
                buffer,
                font_system.as_deref_mut(),
                &candidate(mid),
                font_size,
                font_family,
                font_weight,
                letter_spacing,
            );
            if w <= avail {
                lo = mid;
            } else {
                hi = mid - 1;
            }
        }
        candidate(lo)
    }

    #[cfg(test)]
    pub(crate) fn measure_text_substring_width(
        buffer: &mut cosmic_text::Buffer,
        font_system: Option<&mut cosmic_text::FontSystem>,
        text: &str,
        font_size: f32,
        font_family_opt: Option<&str>,
        font_weight_opt: Option<u16>,
    ) -> f32 {
        Self::measure_text_substring_width_with_spacing(
            buffer,
            font_system,
            text,
            font_size,
            font_family_opt,
            font_weight_opt,
            None,
        )
    }

    pub(crate) fn measure_text_substring_width_with_spacing(
        buffer: &mut cosmic_text::Buffer,
        mut font_system: Option<&mut cosmic_text::FontSystem>,
        text: &str,
        font_size: f32,
        font_family_opt: Option<&str>,
        font_weight_opt: Option<u16>,
        letter_spacing: Option<f32>,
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
            // Memo da largura: o layout roda a cada frame de animação (cápsula `animate`) e cada medição
            // refazia o shaping — inclusive o fallback de fonte que falha ("Noto Sans Symbols2"): ~750
            // buscas/s e ~20% de CPU ociosa com `auto_width_center`. Texto igual = mesma largura.
            let key = (
                text.to_owned(),
                font_size.to_bits(),
                font_family.to_owned(),
                font_weight,
                letter_spacing.map(f32::to_bits),
            );
            if let Some(w) = TEXT_WIDTH_MEMO.with(|m| m.borrow().get(&key).copied()) {
                return w;
            }
            let w = Self::shape_width(buffer, fs, text, font_size, font_family, font_weight, letter_spacing);
            if let Some(w) = w {
                TEXT_WIDTH_MEMO.with(|m| {
                    let mut m = m.borrow_mut();
                    if m.len() >= TEXT_WIDTH_MEMO_MAX {
                        m.clear();
                    }
                    m.insert(key, w);
                });
                return w;
            }
        }
        let char_w = font_size * (0.62 + letter_spacing.unwrap_or(0.0)).max(0.1);
        text.chars().count() as f32 * char_w
    }

    /// Shaping real (cosmic-text): largura da linha mais larga, `None` sem glifos.
    fn shape_width(
        buffer: &mut cosmic_text::Buffer,
        fs: &mut cosmic_text::FontSystem,
        text: &str,
        font_size: f32,
        font_family: &str,
        font_weight: u16,
        letter_spacing: Option<f32>,
    ) -> Option<f32> {
        {
            buffer.set_metrics(cosmic_text::Metrics::new(font_size, font_size * 1.3));
            let is_complex = text.chars().any(|c| (c as u32) > 0x0600);
            let shaping = if is_complex { cosmic_text::Shaping::Advanced } else { cosmic_text::Shaping::Basic };
            let mut attrs = cosmic_text::Attrs::new()
                .family(cosmic_text::Family::Name(font_family))
                .weight(cosmic_text::Weight(font_weight));
            if let Some(ls) = letter_spacing {
                attrs = attrs.letter_spacing(ls);
            }
            buffer.set_text(text, &attrs, shaping, None);
            buffer.shape_until_scroll(fs, false);
            // Largura intrínseca = linha mais larga (antes só a 1ª linha era medida).
            buffer
                .layout_runs()
                .map(|run| run.glyphs.iter().map(|g| g.w).sum::<f32>())
                .reduce(f32::max)
        }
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
        ancestor_scroll_y: f32,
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
                    gradient: style.gradient,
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
                    pressed_background: style.pressed_background,
                    inner_highlight: style.inner_highlight,
                    image_fit: style.image_fit,
                    letter_spacing: style.letter_spacing,
                    line_height: style.line_height,
                    hovered: false,
                    hover_progress: 0.0,
                    pressed: false,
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
                        ancestor_scroll_y + scroll_y,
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
                    let natural = Self::measure_text_substring_width_with_spacing(
                        buffer, font_system.as_deref_mut(), text, *font_size, font_family.as_deref(), *font_weight, style.letter_spacing,
                    );
                    // Tolerância de 1 px: arredondamento das bordas pelo Taffy
                    if layout.size.width + 1.0 < natural {
                        Self::ellipsize(buffer, font_system.as_deref_mut(), text, layout.size.width, *font_size, font_family.as_deref(), *font_weight, style.letter_spacing).into()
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
                    gradient: style.gradient,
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
                    pressed_background: None,
                    inner_highlight: None,
                    image_fit: ImageFit::Fill,
                    letter_spacing: None,
                    line_height: None,
                    hovered: false,
                    hover_progress: 0.0,
                    pressed: false,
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
                let line_h = resolve_line_height(*font_size, style.line_height);
                let cursor_sub = text.get(..*cursor_pos).unwrap_or(text.as_str());
                let cursor_offset_x = Self::measure_text_substring_width_with_spacing(
                    buffer,
                    font_system.as_deref_mut(),
                    cursor_sub,
                    *font_size,
                    None,
                    None,
                    style.letter_spacing,
                );

                let selection_rect = selection_range.as_ref().map(|&(s, e)| {
                    let s_sub = text.get(..s).unwrap_or("");
                    let e_sub = text.get(..e).unwrap_or(text.as_str());
                    let sel_x = Self::measure_text_substring_width_with_spacing(
                        buffer,
                        font_system.as_deref_mut(),
                        s_sub,
                        *font_size,
                        None,
                        None,
                        style.letter_spacing,
                    );
                    let end_x = Self::measure_text_substring_width_with_spacing(
                        buffer,
                        font_system,
                        e_sub,
                        *font_size,
                        None,
                        None,
                        style.letter_spacing,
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
                    gradient: style.gradient,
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
                    gradient: style.gradient,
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
                    gradient: style.gradient,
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
                    gradient: style.gradient,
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
                    gradient: style.gradient,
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
                });
            }
        }

        // Propriedades comuns a todo tipo de nó (a caixa do próprio nó é a primeira empurrada)
        let subtree_end = out.len() as u32;
        if let Some(b) = out.get_mut(own_index) {
            b.anim = node_style.animate.as_deref().map(|id| (hash_str(id), subtree_end, ancestor_scroll_y));
            b.opacity = own.opacity;
            b.transition = own.transition;
            b.drag_id = node_style.drag_id.clone();
            b.on_drop = node_style.on_drop.clone();
            b.wrap = node_style.wrap && matches!(node, UiNode::Text { .. });
            b.inner_highlight = node_style.inner_highlight;
            b.image_fit = node_style.image_fit;
            b.letter_spacing = node_style.letter_spacing;
            b.line_height = node_style.line_height;
            b.pressed_background = node_style.pressed_background;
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
                    let h = Self::measure_wrapped_height_with_options(
                        buffer,
                        font_system.as_deref_mut(),
                        text,
                        w,
                        *font_size,
                        font_family.as_deref(),
                        *font_weight,
                        style.letter_spacing,
                        style.line_height,
                    );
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
        Self::measure_wrapped_height_with_options(
            buffer,
            font_system,
            text,
            width,
            font_size,
            font_family_opt,
            font_weight_opt,
            None,
            None,
        )
    }

    /// Altura de `text` quebrado em `width` px com `letter_spacing` e `line_height` opcionais.
    #[allow(clippy::too_many_arguments)]
    pub fn measure_wrapped_height_with_options(
        buffer: &mut cosmic_text::Buffer,
        font_system: Option<&mut cosmic_text::FontSystem>,
        text: &str,
        width: f32,
        font_size: f32,
        font_family_opt: Option<&str>,
        font_weight_opt: Option<u16>,
        letter_spacing: Option<f32>,
        line_height_opt: Option<f32>,
    ) -> f32 {
        let line_h = resolve_line_height(font_size, line_height_opt);
        if text.is_empty() || width <= 1.0 {
            return line_h;
        }
        let Some(fs) = font_system else {
            // Sem fontes (testes): estimativa por caracteres
            let char_w = font_size * (0.62 + letter_spacing.unwrap_or(0.0)).max(0.1);
            let per_line = (width / char_w).floor().max(1.0);
            return (text.chars().count() as f32 / per_line).ceil().max(1.0) * line_h;
        };
        static ZENITH_FONT_ONCE: std::sync::OnceLock<String> = std::sync::OnceLock::new();
        let default_font = ZENITH_FONT_ONCE.get_or_init(|| std::env::var("ZENITH_FONT").unwrap_or_else(|_| "JetBrainsMono Nerd Font".to_string()));
        buffer.set_metrics(cosmic_text::Metrics::new(font_size, line_h));
        buffer.set_size(Some(width), None);
        let shaping = if text.chars().any(|c| (c as u32) > 0x0600) { cosmic_text::Shaping::Advanced } else { cosmic_text::Shaping::Basic };
        let mut attrs = cosmic_text::Attrs::new()
            .family(cosmic_text::Family::Name(font_family_opt.unwrap_or(default_font.as_str())))
            .weight(cosmic_text::Weight(font_weight_opt.unwrap_or(400)));
        if let Some(ls) = letter_spacing {
            attrs = attrs.letter_spacing(ls);
        }
        buffer.set_text(text, &attrs, shaping, None);
        buffer.shape_until_scroll(fs, false);
        let lines = buffer.layout_runs().count().max(1);
        // O buffer é compartilhado com as medições de linha única: volta a largura ilimitada
        buffer.set_size(None, None);
        lines as f32 * line_h
    }
}

type TextWidthKey = (String, u32, String, u16, Option<u32>);
const TEXT_WIDTH_MEMO_MAX: usize = 2048;
thread_local! {
    /// (texto, tamanho em bits, família, peso) → largura medida. Por thread (o layout roda na do event loop).
    static TEXT_WIDTH_MEMO: std::cell::RefCell<std::collections::HashMap<TextWidthKey, f32>> =
        std::cell::RefCell::new(std::collections::HashMap::new());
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

