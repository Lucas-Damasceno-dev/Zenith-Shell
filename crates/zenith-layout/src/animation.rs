use crate::types::*;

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

/// Estado de uma caixa com `animate = true`: retângulo e cor de partida, alvo e início da mola
#[derive(Debug, Clone, Copy)]
pub struct LayoutAnim {
    pub from: [f32; 4],
    pub to: [f32; 4],
    pub from_bg: Option<Color>,
    pub to_bg: Option<Color>,
    pub start: std::time::Instant,
}

#[inline]
fn lerp_opt_color(from: Option<Color>, to: Option<Color>, t: f32) -> Option<Color> {
    match (from, to) {
        (Some(a), Some(b)) => Some(lerp_color(a, b, t)),
        (_, to) => to,
    }
}

/// Anima caixas com `animate = true` entre layouts: quando o alvo (x, y, w, h) ou a cor de fundo
/// mudam, parte do estado exibido agora e segue `spring_progress`; a subárvore acompanha o deslocamento.
/// Em ordem reversa, para que uma caixa animada dentro de outra componha os dois deslocamentos.
/// Retorna true enquanto alguma mola não assentou (o chamador pede outro frame).
/// Mudança puramente geométrica de até `SNAP_PX` em x/y/largura/altura não anima (encaixa direto).
pub const SNAP_PX: f32 = 2.0;

/// Retorna a duração efetiva da transição (`0.0` quando `reduced_motion` está ativo).
#[inline]
pub const fn transition_secs(reduced_motion: bool) -> f32 {
    if reduced_motion {
        0.0
    } else {
        TRANSITION_SECS
    }
}

/// Progresso efetivo da mola (`1.0` imediato quando `reduced_motion` está ativo).
#[inline]
pub fn effective_spring_progress(elapsed: f32, reduced_motion: bool) -> f32 {
    if reduced_motion {
        1.0
    } else {
        spring_progress(elapsed)
    }
}

pub fn apply_layout_animations(
    boxes: &mut [ComputedBox],
    state: &mut std::collections::HashMap<u64, LayoutAnim>,
    now: std::time::Instant,
) -> bool {
    apply_layout_animations_with_reduced_motion(boxes, state, now, false)
}

/// Versão de `apply_layout_animations` com suporte a `reduced_motion`: quando `true`,
/// assenta todas as caixas imediatamente no estado alvo no primeiro frame e retorna `false`.
pub fn apply_layout_animations_with_reduced_motion(
    boxes: &mut [ComputedBox],
    state: &mut std::collections::HashMap<u64, LayoutAnim>,
    now: std::time::Instant,
    reduced_motion: bool,
) -> bool {
    if reduced_motion {
        let mut seen: Vec<u64> = Vec::new();
        for b in boxes.iter() {
            let Some((key, _, scroll_y)) = b.anim else { continue };
            seen.push(key);
            let target = [b.x, b.y + scroll_y, b.width, b.height];
            let target_bg = Some(b.background_color);
            state.insert(
                key,
                LayoutAnim {
                    from: target,
                    to: target,
                    from_bg: target_bg,
                    to_bg: target_bg,
                    start: now,
                },
            );
        }
        state.retain(|k, _| seen.contains(k));
        return false;
    }
    let settled = now - std::time::Duration::from_secs_f32(TRANSITION_SECS);
    let lerp = |a: [f32; 4], b: [f32; 4], p: f32| -> [f32; 4] {
        [a[0] + (b[0] - a[0]) * p, a[1] + (b[1] - a[1]) * p, a[2] + (b[2] - a[2]) * p, a[3] + (b[3] - a[3]) * p]
    };
    let mut seen: Vec<u64> = Vec::new();
    let mut animating = false;
    for i in (0..boxes.len()).rev() {
        let Some((key, end, scroll_y)) = boxes[i].anim else { continue };
        seen.push(key);
        let b = &boxes[i];
        let target = [b.x, b.y + scroll_y, b.width, b.height];
        let target_bg = Some(b.background_color);
        let entry = state.entry(key).or_insert(LayoutAnim {
            from: target,
            to: target,
            from_bg: target_bg,
            to_bg: target_bg,
            start: settled,
        });
        let changed = entry.to.iter().zip(target.iter()).any(|(a, b)| (a - b).abs() > 0.5);
        let bg_changed = entry.to_bg != target_bg;
        if changed || bg_changed {
            let jitter = !bg_changed && entry.to.iter().zip(target.iter()).all(|(a, b)| (a - b).abs() <= SNAP_PX);
            if jitter {
                // Ajuste de poucos px (texto dinâmico, arredondamento): encaixa sem mola. Antes cada
                // variação reiniciava 250 ms de animação e a barra redesenhava sem parar (~20% de CPU).
                *entry = LayoutAnim {
                    from: target,
                    to: target,
                    from_bg: target_bg,
                    to_bg: target_bg,
                    start: settled,
                };
            } else {
                let p = spring_progress(now.duration_since(entry.start).as_secs_f32());
                entry.from = lerp(entry.from, entry.to, p);
                entry.from_bg = lerp_opt_color(entry.from_bg, entry.to_bg, p);
                entry.to = target;
                entry.to_bg = target_bg;
                entry.start = now;
            }
        }
        let elapsed = now.duration_since(entry.start).as_secs_f32();
        if elapsed >= TRANSITION_SECS {
            continue;
        }
        let p = spring_progress(elapsed);
        animating = true;
        let shown = lerp(entry.from, entry.to, p);
        let shown_y = shown[1] - scroll_y;
        let (dx, dy) = (shown[0] - b.x, shown_y - b.y);
        let shown_bg = lerp_opt_color(entry.from_bg, entry.to_bg, p);
        let b = &mut boxes[i];
        (b.x, b.y, b.width, b.height) = (shown[0], shown_y, shown[2], shown[3]);
        if let Some(bg) = shown_bg {
            b.background_color = bg;
        }
        let end = (end as usize).min(boxes.len());
        let mut j = i + 1;
        while j < end {
            if let Some((_, child_end, _)) = boxes[j].anim {
                j = (child_end as usize).max(j + 1).min(end);
                continue;
            }
            boxes[j].x += dx;
            boxes[j].y += dy;
            j += 1;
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

/// Versão de `apply_transitions` com suporte a `reduced_motion`: quando `true`, pula a animação.
pub fn apply_transitions_with_reduced_motion(
    boxes: &mut [ComputedBox],
    reduced_motion: bool,
    progress: impl Fn(u32, u64) -> f32,
) {
    if reduced_motion {
        return;
    }
    apply_transitions(boxes, progress);
}

