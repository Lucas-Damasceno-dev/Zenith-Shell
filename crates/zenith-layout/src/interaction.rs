use taffy::prelude::*;
use taffy::style::ExpandedDimension;

use crate::types::*;

/// Duração da transição suave de hover (100 ms ease-out cúbico).
pub const HOVER_TRANSITION_SECS: f32 = 0.10;

#[derive(Debug, Clone, Copy)]
struct HoverAnimEntry {
    from: f32,
    to: f32,
    start: std::time::Instant,
}

/// Estado persistente das transições de hover entre frames.
#[derive(Debug, Default, Clone)]
pub struct HoverAnimState {
    entries: std::collections::HashMap<u64, HoverAnimEntry>,
}

impl HoverAnimState {
    pub fn new() -> Self {
        Self::default()
    }

    pub fn clear(&mut self) {
        self.entries.clear();
    }

    /// Retorna `true` enquanto existir alguma transição de hover dentro de `HOVER_TRANSITION_SECS`.
    pub fn is_animating(&self, now: std::time::Instant) -> bool {
        self.entries.values().any(|e| {
            now.saturating_duration_since(e.start).as_secs_f32() < HOVER_TRANSITION_SECS
        })
    }
}

#[inline]
fn hover_box_key(index: usize, b: &ComputedBox) -> u64 {
    use std::hash::{Hash, Hasher};
    let mut h = std::collections::hash_map::DefaultHasher::new();
    index.hash(&mut h);
    (b.x.round() as i32).hash(&mut h);
    (b.y.round() as i32).hash(&mut h);
    (b.width.round() as i32).hash(&mut h);
    (b.height.round() as i32).hash(&mut h);
    h.finish()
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
        b.hover_progress = if b.hovered { 1.0 } else { 0.0 };
    }
    target
}

/// Atualiza `hovered` e interpola `hover_progress` (ease-out cúbico em `HOVER_TRANSITION_SECS`, 0→1 ao
/// entrar e 1→0 ao sair). Retorna `true` enquanto alguma caixa ainda estiver animando e `false`
/// assim que assentar.
pub fn apply_hover_animated(
    boxes: &mut [ComputedBox],
    pointer: Option<(f32, f32)>,
    state: &mut HoverAnimState,
    now: std::time::Instant,
) -> bool {
    let target = hover_target(boxes, pointer);
    if target.is_none() && state.entries.is_empty() {
        for b in boxes.iter_mut() {
            b.hovered = false;
            b.hover_progress = 0.0;
        }
        return false;
    }

    let mut animating = false;
    let mut seen: Vec<u64> = Vec::new();

    for (i, b) in boxes.iter_mut().enumerate() {
        if !b.has_hover_style() {
            b.hovered = false;
            b.hover_progress = 0.0;
            continue;
        }
        let is_hovered = Some(i) == target;
        b.hovered = is_hovered;
        let key = hover_box_key(i, b);
        let desired = if is_hovered { 1.0 } else { 0.0 };

        match state.entries.get_mut(&key) {
            None => {
                if is_hovered {
                    state.entries.insert(
                        key,
                        HoverAnimEntry {
                            from: 0.0,
                            to: 1.0,
                            start: now,
                        },
                    );
                    // Inicia em 0.0001 (não 0.0) no frame 0 para evitar que o fallback de
                    // retrocompatibilidade `hover_progress == 0.0 && hovered => 1.0` dê flash.
                    b.hover_progress = 0.0001;
                    animating = true;
                    seen.push(key);
                } else {
                    b.hover_progress = 0.0;
                }
            }
            Some(entry) => {
                let elapsed = now.saturating_duration_since(entry.start).as_secs_f32();
                let raw_p = (elapsed / HOVER_TRANSITION_SECS).clamp(0.0, 1.0);
                let eased = 1.0 - (1.0 - raw_p).powi(3);
                let cur_progress = (entry.from + (entry.to - entry.from) * eased).clamp(0.0, 1.0);

                if (entry.to - desired).abs() > 0.001 {
                    entry.from = cur_progress;
                    entry.to = desired;
                    entry.start = now;
                    b.hover_progress = cur_progress;
                    animating = true;
                    seen.push(key);
                } else if raw_p < 1.0 {
                    b.hover_progress = cur_progress;
                    animating = true;
                    seen.push(key);
                } else {
                    b.hover_progress = entry.to;
                    if entry.to > 0.0 {
                        seen.push(key);
                    }
                }
            }
        }
    }

    state.entries.retain(|k, _| seen.contains(k));
    animating
}

/// Atualiza `hovered` e `hover_progress`; quando `reduced_motion` está ativo, assenta
/// imediatamente (`0.0` ou `1.0`) no primeiro frame e retorna `false`.
pub fn apply_hover_with_reduced_motion(
    boxes: &mut [ComputedBox],
    pointer: Option<(f32, f32)>,
    state: &mut HoverAnimState,
    now: std::time::Instant,
    reduced_motion: bool,
) -> bool {
    if reduced_motion {
        state.clear();
        apply_hover(boxes, pointer);
        return false;
    }
    apply_hover_animated(boxes, pointer, state, now)
}

/// Índice da caixa clicável mais ao topo sob `pointer` (respeitando `clip_rect`).
pub fn press_target(boxes: &[ComputedBox], pointer: Option<(f32, f32)>) -> Option<usize> {
    let (px, py) = pointer?;
    boxes.iter().enumerate().rev().find_map(|(i, b)| {
        let clickable = b.on_click.is_some() || b.slider.is_some() || b.switch.is_some();
        let inside = px >= b.x && px <= b.x + b.width && py >= b.y && py <= b.y + b.height;
        let clipped = b.clip_rect.is_some_and(|[cx, cy, cw, ch]| px < cx || px > cx + cw || py < cy || py > cy + ch);
        (clickable && inside && !clipped).then_some(i)
    })
}

/// Marca como `pressed` apenas a caixa clicável mais ao topo sob `pointer` quando `is_pressed == true`
/// (respeitando `clip_rect`) e desmarca as demais. Retorna o índice marcado.
pub fn apply_pressed(boxes: &mut [ComputedBox], pointer: Option<(f32, f32)>, is_pressed: bool) -> Option<usize> {
    let target = if is_pressed { press_target(boxes, pointer) } else { None };
    for (i, b) in boxes.iter_mut().enumerate() {
        b.pressed = Some(i) == target;
    }
    target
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
        if let Some((_, _, ref mut scroll_y)) = b.anim {
            *scroll_y *= s;
        }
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
        if let Some(ref mut lh) = b.line_height {
            if *lh > 4.0 {
                *lh *= s;
            }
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

/// Sincroniza `active`, `text`, `cursor_pos` e `selection_range` dos nós `UiNode::TextInput`
/// da árvore sem reavaliar o script Luau (preserva foco/seleção ao redesenhar via `draw_popup`).
pub fn sync_text_inputs_in_tree(
    root: &mut UiNode,
    focused_id: Option<&str>,
    get_editor: &impl Fn(&str) -> (String, usize, Option<(usize, usize)>),
) {
    match root {
        UiNode::Box { children, .. } | UiNode::Window { children, .. } => {
            for child in children {
                sync_text_inputs_in_tree(child, focused_id, get_editor);
            }
        }
        UiNode::TextInput {
            id,
            text,
            active,
            cursor_pos,
            selection_range,
            secret,
            ..
        } => {
            let input_id = id.as_deref().unwrap_or("text_input");
            let is_focused = focused_id == Some(input_id);
            *active = is_focused;
            if is_focused {
                let (real, cur, sel) = get_editor(input_id);
                if *secret {
                    *text = secret_mask(&real);
                    *cursor_pos = secret_to_display(&real, cur);
                    *selection_range = sel.map(|(a, b)| (secret_to_display(&real, a), secret_to_display(&real, b)));
                } else {
                    *text = real;
                    *cursor_pos = cur;
                    *selection_range = sel;
                }
            } else {
                *selection_range = None;
            }
        }
        _ => {}
    }
}

