//! Wayland pointer input handling (motion, clicking, scrolling, cursor shapes and tooltips).

use std::sync::Arc;
use smithay_client_toolkit::seat::pointer::{BTN_LEFT, BTN_MIDDLE, BTN_RIGHT, PointerEvent, PointerEventKind, PointerHandler};
use smithay_client_toolkit::shell::WaylandSurface;
use wayland_client::{Connection, QueueHandle};
use wayland_protocols::wp::cursor_shape::v1::client::wp_cursor_shape_device_v1::Shape;

use crate::{FocusedInputState, TooltipSurface, WaylandApp};

/// Returns true iff `(px, py)` lies within `b`'s bounds and is not culled by `b.clip_rect`.
/// Mirrors `zenith_layout::interaction::hover_target` so scrolled-out items never hijack
/// clicks, cursor shapes, tooltips, drag-and-drop, or wheel actions.
#[inline]
pub(crate) fn box_contains_point(b: &zenith_layout::ComputedBox, px: f64, py: f64) -> bool {
    let fx = px as f32;
    let fy = py as f32;
    let clipped = b.clip_rect.is_some_and(|[cx, cy, cw, ch]| {
        fx < cx || fx > cx + cw || fy < cy || fy > cy + ch
    });
    !clipped
        && px >= b.x as f64
        && px <= (b.x + b.width) as f64
        && py >= b.y as f64
        && py <= (b.y + b.height) as f64
}

pub(crate) fn resolve_cursor_and_tooltip(
    boxes: &[zenith_layout::ComputedBox],
    px: f64,
    py: f64,
    surface: TooltipSurface,
) -> (Shape, Option<(TooltipSurface, usize)>) {
    let mut desired_shape = Shape::Default;
    let mut hovered_box_target: Option<(TooltipSurface, usize)> = None;
    for (idx, b) in boxes.iter().enumerate().rev() {
        if box_contains_point(b, px, py) {
            if desired_shape == Shape::Default {
                if let Some(ref inp) = b.text_input {
                    if inp.active {
                        desired_shape = Shape::Text;
                    }
                } else if b.on_click.is_some() || b.slider.is_some() || b.switch.is_some() {
                    desired_shape = Shape::Pointer;
                }
            }
            if hovered_box_target.is_none() && b.tooltip.is_some() {
                hovered_box_target = Some((surface, idx));
            }
            if desired_shape != Shape::Default && hovered_box_target.is_some() {
                break;
            }
        }
    }
    (desired_shape, hovered_box_target)
}

fn drag_slider_in_boxes(
    boxes: &mut [zenith_layout::ComputedBox],
    dragging_id: &str,
    px: f64,
) -> Option<(f32, Option<Arc<str>>)> {
    for b in boxes {
        if let Some(ref mut sl) = b.slider {
            let is_match = sl.id.as_deref() == Some(dragging_id)
                || (sl.id.is_none() && sl.on_change.as_deref() == Some(dragging_id));
            if is_match {
                let rel_x = (px - b.x as f64).clamp(0.0, b.width as f64) as f32;
                let fraction = if b.width > 0.0 { rel_x / b.width } else { 0.0 };
                let new_val = fraction * (sl.max - sl.min) + sl.min;
                sl.value = new_val;
                return Some((new_val, sl.on_change.clone()));
            }
        }
    }
    None
}

fn handle_overlay_axis(
    win: &mut crate::PopupWindow,
    px: f64,
    py: f64,
    is_up: bool,
    fallback_first_scroll: bool,
) -> (bool, Option<Arc<str>>) {
    let s = win.ui_scale.max(0.1);
    let delta = if is_up { -48.0 } else { 48.0 };
    let mut handled_scroll = false;
    let mut target_action: Option<Arc<str>> = None;

    for idx in (0..win.computed_boxes.len()).rev() {
        let b = &win.computed_boxes[idx];
        if box_contains_point(b, px, py) {
            if b.overflow == zenith_layout::Overflow::Scroll && b.scroll_max > 0.0 {
                if let Some(nth) = zenith_layout::scroll_ordinal(&win.computed_boxes, idx) {
                    let max = b.scroll_max / s;
                    zenith_layout::scroll_nth_in_tree(&mut win.root_ui, nth, delta, max);
                }
                handled_scroll = true;
                break;
            }
            let action_opt = if is_up { b.on_scroll_up.as_ref() } else { b.on_scroll_down.as_ref() };
            if let Some(action) = action_opt {
                target_action = Some(action.clone());
                break;
            }
        }
    }

    if fallback_first_scroll && !handled_scroll && target_action.is_none() {
        if let Some(idx) = win
            .computed_boxes
            .iter()
            .position(|b| b.overflow == zenith_layout::Overflow::Scroll && b.scroll_max > 0.0)
        {
            if let Some(nth) = zenith_layout::scroll_ordinal(&win.computed_boxes, idx) {
                let max = win.computed_boxes[idx].scroll_max / s;
                handled_scroll = zenith_layout::scroll_nth_in_tree(&mut win.root_ui, nth, delta, max);
            }
        }
    }

    if handled_scroll {
        win.computed_boxes.clear();
    }
    (handled_scroll, target_action)
}

fn measure_text_cursor_idx(
    buffer: &mut cosmic_text::Buffer,
    font_system: &mut cosmic_text::FontSystem,
    text: &str,
    font_size: f32,
    rel_x: f32,
) -> usize {
    if text.is_empty() || rel_x <= 0.0 {
        return 0;
    }
    static ZENITH_FONT: std::sync::OnceLock<String> = std::sync::OnceLock::new();
    let font_family = ZENITH_FONT.get_or_init(|| {
        std::env::var("ZENITH_FONT").unwrap_or_else(|_| "JetBrainsMono Nerd Font".to_string())
    });
    buffer.set_metrics(cosmic_text::Metrics::new(font_size, font_size * 1.3));
    buffer.set_text(
        text,
        &cosmic_text::Attrs::new().family(cosmic_text::Family::Name(font_family)),
        cosmic_text::Shaping::Basic,
        None,
    );
    buffer.shape_until_scroll(font_system, false);

    // Retorna offset em BYTES (contrato de TextEditorEngine::handle_click/drag), não índice de glifo.
    // TextInput é single-line: só a primeira linha importa.
    if let Some(run) = buffer.layout_runs().next() {
        let mut total_w = 0.0f32;
        for glyph in run.glyphs.iter() {
            if rel_x < total_w + glyph.w * 0.5 {
                return glyph.start;
            }
            total_w += glyph.w;
        }
        return run.glyphs.last().map_or(0, |g| g.end);
    }

    let char_w = (font_size * 0.62).max(1.0);
    let chars = (rel_x / char_w).round() as usize;
    text.char_indices().nth(chars).map_or(text.len(), |(b, _)| b)
}

impl PointerHandler for WaylandApp {
    fn pointer_frame(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _pointer: &wayland_client::protocol::wl_pointer::WlPointer,
        events: &[PointerEvent],
    ) {
        for event in events {
            match event.kind {
                PointerEventKind::Enter { .. } | PointerEventKind::Motion { .. } => {
                    if let PointerEventKind::Enter { serial } = event.kind {
                        self.last_pointer_enter_serial = Some(serial);
                        self.current_cursor_shape = None;
                    }
                    self.pointer_pos = event.position;
                    let is_dock = self.dock.as_ref().is_some_and(|d| event.surface == *d.surface.wl_surface());
                    let is_popup = self.popup.as_ref().is_some_and(|p| event.surface == *p.surface.wl_surface());
                    let is_osd = self.osd.as_ref().is_some_and(|o| event.surface == *o.surface.wl_surface());
                    let is_desktop = self.desktop.as_ref().is_some_and(|d| event.surface == *d.surface.wl_surface());
                    let is_bar = self.bars.iter().any(|b| event.surface == *b.surface.wl_surface());

                    if is_dock {
                        self.dock_hovered = true;
                        self.dock_last_leave = None;
                        if self.dock_hidden {
                            let _ = self.update_dock_visibility();
                        } else {
                            self.needs_redraw_dock = true;
                            if let Some(ref mut dock) = self.dock {
                                if !dock.frame_callback_pending {
                                    dock.frame_callback_pending = true;
                                    let _ = self.draw_dock();
                                }
                            }
                        }
                    }
                    if is_bar {
                        self.bar_hovered = true;
                        self.bar_last_leave = None;
                        if self.bar_hidden {
                            let _ = self.update_bar_visibility();
                            let _ = _conn.flush();
                        }
                    }

                    // 1. Dynamic Cursor Shape (wp_cursor_shape_v1) & Tooltip Hover Detection
                    let (px, py) = self.pointer_pos;
                    let mut desired_shape = Shape::Default;
                    let mut hovered_box_target: Option<(TooltipSurface, usize)> = None;

                    if is_popup {
                        if let Some(ref popup) = self.popup {
                            (desired_shape, hovered_box_target) =
                                resolve_cursor_and_tooltip(&popup.computed_boxes, px, py, TooltipSurface::Popup);
                        }
                    } else if is_osd {
                        if let Some(ref osd) = self.osd {
                            (desired_shape, hovered_box_target) =
                                resolve_cursor_and_tooltip(&osd.computed_boxes, px, py, TooltipSurface::Osd);
                        }
                    } else if is_desktop {
                        if let Some(ref desktop) = self.desktop {
                            (desired_shape, hovered_box_target) =
                                resolve_cursor_and_tooltip(&desktop.computed_boxes, px, py, TooltipSurface::Desktop);
                        }
                    } else if is_dock {
                        if let Some(ref dock) = self.dock {
                            (desired_shape, hovered_box_target) =
                                resolve_cursor_and_tooltip(&dock.computed_boxes, px, py, TooltipSurface::Dock);
                        }
                    } else if is_bar {
                        for (bar_idx, bar) in self.bars.iter().enumerate() {
                            if event.surface == *bar.surface.wl_surface() {
                                (desired_shape, hovered_box_target) = resolve_cursor_and_tooltip(
                                    &bar.computed_boxes,
                                    px,
                                    py,
                                    TooltipSurface::Bar(bar_idx),
                                );
                                break;
                            }
                        }
                    }

                    self.set_cursor_shape(desired_shape);

                    // Hover: estado visual sob o cursor, sem reavaliar Luau
                    self.pointer_surface = Some(event.surface.clone());
                    self.update_hover();

                    // 2. Tooltip Hover Timer (>400ms)
                    let now = std::time::Instant::now();
                    let is_tooltip_active = match (&self.tooltip_hover, &hovered_box_target) {
                        (Some((prev_target, start)), Some(curr_target)) if prev_target == curr_target => {
                            start.elapsed() >= std::time::Duration::from_millis(400)
                        }
                        (_, Some(curr_target)) => {
                            self.tooltip_hover = Some((*curr_target, now));
                            false
                        }
                        _ => {
                            self.tooltip_hover = None;
                            false
                        }
                    };

                    let mut tooltip_popup = false;
                    let mut tooltip_osd = false;
                    let mut tooltip_desktop = false;
                    let mut tooltip_dock = false;
                    let mut tooltip_bars = false;
                    if let Some(ref popup) = self.popup {
                        for (idx, b) in popup.computed_boxes.iter().enumerate() {
                            let should_be = is_tooltip_active && b.tooltip.is_some() && hovered_box_target == Some((TooltipSurface::Popup, idx));
                            if b.tooltip_active != should_be {
                                tooltip_popup = true;
                                break;
                            }
                        }
                    }
                    if let Some(ref osd) = self.osd {
                        for (idx, b) in osd.computed_boxes.iter().enumerate() {
                            let should_be = is_tooltip_active && b.tooltip.is_some() && hovered_box_target == Some((TooltipSurface::Osd, idx));
                            if b.tooltip_active != should_be {
                                tooltip_osd = true;
                                break;
                            }
                        }
                    }
                    if let Some(ref desktop) = self.desktop {
                        for (idx, b) in desktop.computed_boxes.iter().enumerate() {
                            let should_be = is_tooltip_active && b.tooltip.is_some() && hovered_box_target == Some((TooltipSurface::Desktop, idx));
                            if b.tooltip_active != should_be {
                                tooltip_desktop = true;
                                break;
                            }
                        }
                    }
                    if let Some(ref dock) = self.dock {
                        for (idx, b) in dock.computed_boxes.iter().enumerate() {
                            let should_be = is_tooltip_active && b.tooltip.is_some() && hovered_box_target == Some((TooltipSurface::Dock, idx));
                            if b.tooltip_active != should_be {
                                tooltip_dock = true;
                                break;
                            }
                        }
                    }
                    for (bar_idx, bar) in self.bars.iter().enumerate() {
                        for (idx, b) in bar.computed_boxes.iter().enumerate() {
                            let should_be = is_tooltip_active && b.tooltip.is_some() && hovered_box_target == Some((TooltipSurface::Bar(bar_idx), idx));
                            if b.tooltip_active != should_be {
                                tooltip_bars = true;
                                break;
                            }
                        }
                        if tooltip_bars {
                            break;
                        }
                    }

                    if tooltip_popup {
                        let _ = self.request_redraw_popup_only();
                    }
                    if tooltip_osd {
                        self.request_redraw_osd_only();
                    }
                    if tooltip_desktop {
                        self.request_redraw_desktop_only();
                    }
                    if tooltip_dock {
                        self.request_redraw_dock_only();
                    }
                    if tooltip_bars {
                        self.request_redraw_bars_only();
                    }

                    // Arraste: passa de 5 px → ativo (cursor de agarrar, origem esmaecida)
                    if self.pointer_pressed && is_popup {
                        let (px, py) = self.pointer_pos;
                        let mut activated = false;
                        if let Some(ref mut popup) = self.popup {
                            if let Some(ref mut d) = popup.drag {
                                if !d.active && ((px - d.origin.0).powi(2) + (py - d.origin.1).powi(2)).sqrt() > 5.0 {
                                    d.active = true;
                                    activated = true;
                                }
                                if d.active {
                                    popup.computed_boxes.clear();
                                }
                            }
                        }
                        if self.popup.as_ref().is_some_and(|p| p.drag.as_ref().is_some_and(|d| d.active)) {
                            self.set_cursor_shape(Shape::Grabbing);
                            if activated || self.popup.as_ref().is_some_and(|p| !p.frame_callback_pending) {
                                let _ = self.draw_popup();
                            }
                        }
                    }

                    // Drag selection in active focused TextInput
                    if self.pointer_pressed {
                        if let Some(ref input_id) = self.runtime.get_focused_input() {
                            let mut target_info = None;
                            if let Some(ref popup) = self.popup {
                                for b in &popup.computed_boxes {
                                    if let Some(ref inp) = b.text_input {
                                        if inp.id.as_deref().unwrap_or("text_input") == input_id {
                                            target_info = Some((b.x, inp.text.clone(), inp.font_size, inp.secret));
                                            break;
                                        }
                                    }
                                }
                            }
                            if let Some((bx, text, font_size, secret)) = target_info {
                                let (px, _) = self.pointer_pos;
                                let rel_x = (px - bx as f64).max(0.0) as f32;
                                let char_idx = measure_text_cursor_idx(&mut self.cursor_measure_buffer, &mut self.font_system, &text, font_size, rel_x);
                                let real = self.runtime.get_input_text(input_id);
                                let real_idx = if secret { zenith_layout::secret_to_real(&real, char_idx) } else { char_idx };
                                self.runtime.editor_drag(input_id, real_idx);
                                let (cur, sel) = self.runtime.get_editor_state(input_id);
                                if let Some(ref mut popup) = self.popup {
                                    zenith_layout::sync_text_inputs_in_tree(&mut popup.root_ui, Some(input_id), &|_| {
                                        (real.clone(), cur, sel)
                                    });
                                    if popup.spring.as_ref().is_some_and(|s| !s.is_settled()) {
                                        popup.computed_boxes.clear();
                                    }
                                }
                                let _ = self.request_redraw_popup_only();
                            }
                        }

                        // Drag active slider if one is being dragged
                        if let Some(ref dragging_id) = self.active_dragging_slider {
                            let (px, _) = self.pointer_pos;
                            let mut hit = self
                                .popup
                                .as_mut()
                                .and_then(|p| drag_slider_in_boxes(&mut p.computed_boxes, dragging_id, px));
                            if hit.is_none() {
                                hit = self
                                    .desktop
                                    .as_mut()
                                    .and_then(|d| drag_slider_in_boxes(&mut d.computed_boxes, dragging_id, px));
                            }
                            if hit.is_none() {
                                for bar in &mut self.bars {
                                    hit = drag_slider_in_boxes(&mut bar.computed_boxes, dragging_id, px);
                                    if hit.is_some() {
                                        break;
                                    }
                                }
                            }

                            if let Some((val, change_cb)) = hit {
                                if let Some(cb) = change_cb {
                                    let _ = self.runtime.trigger_callback_with_arg(&cb, &val.to_string());
                                }
                                let _ = self.reload_bar();
                                let _ = self.update_bar_visibility();
                                let _ = self.update_dock_visibility();
                                if let Some(ref p) = self.popup {
                                    let id = p.id.clone();
                                    let _ = self.reload_popup(&id);
                                    let _ = self.draw_popup();
                                }
                                if self.desktop.is_some() {
                                    let _ = self.reload_desktop();
                                }
                                let _ = self.draw();
                                let _ = self.request_redraw();
                            }
                        }
                    }
                }
                PointerEventKind::Release { .. } => {
                    self.pointer_pressed = false;
                    self.update_pressed();
                    let drag = self.popup.as_mut().and_then(|p| p.drag.take());
                    if let Some(drag) = drag {
                        let (px, py) = self.pointer_pos;
                        if drag.active {
                            // Alvo = caixa mais ao topo sob o cursor com on_drop
                            let target = self.popup.as_ref().and_then(|p| {
                                p.computed_boxes.iter().rev().find(|b| {
                                    b.on_drop.is_some() && box_contains_point(b, px, py)
                                }).and_then(|b| b.on_drop.clone())
                            });
                            if let Some(cb) = target {
                                let _ = self.runtime.trigger_callback_with_arg(&cb, &drag.id);
                                let _ = self.reload_bar();
                                let _ = self.update_bar_visibility();
                            }
                            if let Some(ref p) = self.popup {
                                let id = p.id.clone();
                                let _ = self.reload_popup(&id);
                            }
                            let _ = self.draw();
                            let _ = self.request_redraw();
                        } else if let Some(action) = drag.click {
                            self.execute_action(&action);
                            let _ = self.update_bar_visibility();
                            let _ = self.update_dock_visibility();
                            let _ = self.request_redraw();
                        }
                        continue;
                    }
                    if self.active_dragging_slider.is_some() {
                        self.active_dragging_slider = None;
                        let _ = self.reload_bar();
                        let _ = self.update_bar_visibility();
                        let _ = self.update_dock_visibility();
                        if let Some(ref p) = self.popup {
                            let id = p.id.clone();
                            let _ = self.reload_popup(&id);
                            let _ = self.draw_popup();
                        }
                        if self.desktop.is_some() {
                            let _ = self.reload_desktop();
                        }
                        let _ = self.draw();
                        let _ = self.request_redraw();
                    }
                }
                PointerEventKind::Leave { .. } => {
                    self.current_cursor_shape = None;
                    if self.pointer_surface.as_ref() == Some(&event.surface) {
                        self.pointer_surface = None;
                        self.update_hover();
                    }
                    self.tooltip_hover = None;
                    let cleared_popup = self.popup.as_ref().is_some_and(|p| p.computed_boxes.iter().any(|b| b.tooltip_active));
                    let cleared_osd = self.osd.as_ref().is_some_and(|o| o.computed_boxes.iter().any(|b| b.tooltip_active));
                    let cleared_desktop = self.desktop.as_ref().is_some_and(|d| d.computed_boxes.iter().any(|b| b.tooltip_active));
                    let cleared_dock = self.dock.as_ref().is_some_and(|d| d.computed_boxes.iter().any(|b| b.tooltip_active));
                    let cleared_bars = self.bars.iter().any(|bar| bar.computed_boxes.iter().any(|b| b.tooltip_active));
                    if cleared_popup {
                        let _ = self.request_redraw_popup_only();
                    }
                    if cleared_osd {
                        self.request_redraw_osd_only();
                    }
                    if cleared_desktop {
                        self.request_redraw_desktop_only();
                    }
                    if cleared_dock {
                        self.request_redraw_dock_only();
                    }
                    if cleared_bars {
                        self.request_redraw_bars_only();
                    }
                    let is_dock = self.dock.as_ref().is_some_and(|d| event.surface == *d.surface.wl_surface());
                    if is_dock {
                        self.dock_hovered = false;
                        self.dock_last_leave = Some(std::time::Instant::now());
                        if !self.dock_hidden {
                            self.needs_redraw_dock = true;
                            if let Some(ref mut dock) = self.dock {
                                if !dock.frame_callback_pending {
                                    dock.frame_callback_pending = true;
                                    let _ = self.draw_dock();
                                }
                            }
                        }
                    }
                    let is_bar = self.bars.iter().any(|b| event.surface == *b.surface.wl_surface());
                    if is_bar {
                        self.bar_hovered = false;
                        self.bar_last_leave = Some(std::time::Instant::now());
                        let _ = _conn.flush();
                    }
                }
                PointerEventKind::Press { button, .. } if button == BTN_LEFT || button == BTN_RIGHT || button == BTN_MIDDLE => {
                    self.pointer_pressed = true;
                    self.update_pressed();
                    let is_right = button == BTN_RIGHT;
                    let is_middle = button == BTN_MIDDLE;
                    let (px, py) = self.pointer_pos;
                    let mut target_action: Option<Arc<str>> = None;

                    // Check if click was on ext-session-lock surface
                    if self.session_lock.locked {
                        for s in &mut self.session_lock.surfaces {
                            if event.surface == s.wl_surface {
                                for b in s.computed_boxes.iter().rev() {
                                    if box_contains_point(b, px, py) {
                                        let action_opt = if is_middle { b.on_middle_click.as_ref() } else if is_right { b.on_right_click.as_ref() } else { b.on_click.as_ref() };
                                        if let Some(action) = action_opt {
                                            target_action = Some(action.clone());
                                            break;
                                        }
                                    }
                                }
                                if let Some(action) = target_action {
                                    self.execute_action(&action);
                                    let _ = self.draw_lock_surfaces();
                                }
                                return;
                            }
                        }
                    }

                    // Check if click was on dock
                    if let Some(ref dock) = self.dock {
                        if event.surface == *dock.surface.wl_surface() {
                            if self.dock_hidden {
                                self.dock_hovered = true;
                                self.dock_last_leave = None;
                                let _ = self.update_dock_visibility();
                                return;
                            }
                            for b in dock.computed_boxes.iter().rev() {
                                if box_contains_point(b, px, py) {
                                    let action_opt = if is_middle { b.on_middle_click.as_ref() } else if is_right { b.on_right_click.as_ref() } else { b.on_click.as_ref() };
                                    if let Some(action) = action_opt {
                                        target_action = Some(action.clone());
                                        break;
                                    }
                                }
                            }

                            if let Some(action) = target_action {
                                self.execute_action(&action);
                            }
                            return;
                        }
                    }

                    // Check if click was on independent OSD/Toast surface (never dismisses self.popup)
                    if let Some(ref osd) = self.osd {
                        if event.surface == *osd.surface.wl_surface() {
                            for b in osd.computed_boxes.iter().rev() {
                                if box_contains_point(b, px, py) {
                                    let action_opt = if is_middle {
                                        b.on_middle_click.as_ref()
                                    } else if is_right {
                                        b.on_right_click.as_ref()
                                    } else {
                                        b.on_click.as_ref()
                                    };
                                    if let Some(action) = action_opt {
                                        target_action = Some(action.clone());
                                        break;
                                    }
                                }
                            }
                            if let Some(action) = target_action {
                                if action.as_ref() == "popup:close" || action.as_ref() == "close" || action.as_ref() == "action:close" {
                                    self.close_osd();
                                } else {
                                    let _ = self.runtime.trigger_click(&action);
                                    if self.runtime.check_close_requested() {
                                        self.close_osd();
                                    } else {
                                        let _ = self.reload_osd();
                                    }
                                    let _ = self.request_redraw();
                                }
                            }
                            return;
                        }
                    }

                    // Check if click was on popup window
                    let is_popup_surface = self.popup.as_ref().is_some_and(|p| event.surface == *p.surface.wl_surface());
                    if is_popup_surface {
                        // Clique devolve a navegação ao mouse (some o anel de foco)
                        if let Some(ref mut popup) = self.popup {
                            popup.focus_box = None;
                        }
                        let mut _clicked_box = false;
                        let mut drag_candidate: Option<crate::DragState> = None;
                        let mut focused_new_input: Option<FocusedInputState> = None;
                        let mut toggled_switch: Option<(bool, Option<Arc<str>>)> = None;
                        let mut clicked_slider: Option<(f32, Option<String>, Option<Arc<str>>)> = None;

                        if let Some(ref mut popup) = self.popup {
                            for b in popup.computed_boxes.iter_mut().rev() {
                                if box_contains_point(b, px, py) {
                                    _clicked_box = true;
                                    if let Some(ref input) = b.text_input {
                                        let id = input.id.clone().unwrap_or_else(|| "text_input".to_string());
                                        let rel_x = (px - b.x as f64).max(0.0) as f32;
                                        let char_idx = measure_text_cursor_idx(&mut self.cursor_measure_buffer, &mut self.font_system, &input.text, input.font_size, rel_x);
                                        let char_idx = input.display_to_real(&self.runtime.get_input_text(&id), char_idx);
                                        self.runtime.editor_click(&id, char_idx, self.modifiers.shift, std::time::Instant::now());
                                        let (cur, sel) = self.runtime.get_editor_state(&id);
                                        focused_new_input = Some((id, cur, sel));
                                        break;
                                    }

                                    if let Some(ref mut sw) = b.switch {
                                        sw.checked = !sw.checked;
                                        toggled_switch = Some((sw.checked, sw.on_toggle.clone()));
                                        break;
                                    }

                                    if let Some(ref mut sl) = b.slider {
                                        let rel_x = (px - b.x as f64).clamp(0.0, b.width as f64) as f32;
                                        let fraction = if b.width > 0.0 { rel_x / b.width } else { 0.0 };
                                        let new_val = fraction * (sl.max - sl.min) + sl.min;
                                        sl.value = new_val;
                                        clicked_slider = Some((new_val, sl.id.clone(), sl.on_change.clone()));
                                        break;
                                    }

                                    // Caixa arrastável: o clique fica para o release (vira soltura se mover)
                                    if !is_right && !is_middle {
                                        if let Some(ref drag_id) = b.drag_id {
                                            drag_candidate = Some(crate::DragState {
                                                id: drag_id.clone(),
                                                source: 0,
                                                origin: (px, py),
                                                active: false,
                                                click: b.on_click.clone(),
                                            });
                                            break;
                                        }
                                    }

                                    let action_opt = if is_middle { b.on_middle_click.as_ref() } else if is_right { b.on_right_click.as_ref() } else { b.on_click.as_ref() };
                                    if let Some(action) = action_opt {
                                        target_action = Some(action.clone());
                                        break;
                                    }
                                }
                            }
                        }

                        if let Some(mut drag) = drag_candidate {
                            if let Some(ref mut popup) = self.popup {
                                drag.source = popup.computed_boxes.iter().rposition(|b| {
                                    b.drag_id.as_ref() == Some(&drag.id) && box_contains_point(b, px, py)
                                }).unwrap_or(0);
                                popup.drag = Some(drag);
                            }
                            return;
                        }

                        if let Some((checked, cb_opt)) = toggled_switch {
                            if let Some(cb) = cb_opt {
                                let _ = self.runtime.trigger_callback_with_arg(&cb, if checked { "true" } else { "false" });
                            }
                            let _ = self.reload_bar();
                            if let Some(ref p) = self.popup {
                                let id = p.id.clone();
                                let _ = self.reload_popup(&id);
                                let _ = self.draw_popup();
                            }
                            let _ = self.update_bar_visibility();
                            let _ = self.update_dock_visibility();
                            let _ = self.draw();
                            let _ = self.request_redraw();
                            return;
                        }

                        if let Some((new_val, id_opt, cb_opt)) = clicked_slider {
                            let slider_id = id_opt.or_else(|| cb_opt.as_ref().map(|s| s.to_string())).unwrap_or_else(|| "slider".to_string());
                            self.active_dragging_slider = Some(slider_id);
                            if let Some(cb) = cb_opt {
                                let _ = self.runtime.trigger_callback_with_arg(&cb, &new_val.to_string());
                            }
                            let _ = self.reload_bar();
                            if let Some(ref p) = self.popup {
                                let id = p.id.clone();
                                let _ = self.reload_popup(&id);
                                let _ = self.draw_popup();
                            }
                            let _ = self.update_bar_visibility();
                            let _ = self.update_dock_visibility();
                            let _ = self.draw();
                            let _ = self.request_redraw();
                            return;
                        }

                        if let Some((input_id, cursor_pos, selection_range)) = focused_new_input {
                            self.runtime.set_focused_input(Some(input_id.clone()));
                            let real = self.runtime.get_input_text(&input_id);
                            if let Some(ref mut p) = self.popup {
                                zenith_layout::sync_text_inputs_in_tree(&mut p.root_ui, Some(&input_id), &|_| {
                                    (real.clone(), cursor_pos, selection_range)
                                });
                                if p.spring.as_ref().is_some_and(|s| !s.is_settled()) {
                                    p.computed_boxes.clear();
                                }
                            }
                            let _ = self.request_redraw_popup_only();
                            return;
                        }

                        if let Some(action) = target_action {
                            self.execute_action(&action);
                            let _ = self.update_bar_visibility();
                            let _ = self.update_dock_visibility();
                            let _ = self.request_redraw();
                        }
                        return;
                    } else if let Some(ref popup) = self.popup {
                        if !popup.id.eq_ignore_ascii_case("lock") && !popup.id.eq_ignore_ascii_case("lockscreen") && popup.id != "dock" && !popup.id.eq_ignore_ascii_case("screenframe") && !popup.id.eq_ignore_ascii_case("frame") {
                            // Click was OUTSIDE the popup surface - close the popup!
                            self.close_popup();
                        }
                    }

                    // Check if click was on persistent desktop surface (stays open across popup toggles)
                    if self.desktop.as_ref().is_some_and(|d| event.surface == *d.surface.wl_surface()) {
                        let mut toggled_switch: Option<(bool, Option<Arc<str>>)> = None;
                        let mut clicked_slider: Option<(f32, Option<String>, Option<Arc<str>>)> = None;
                        if let Some(ref mut desktop) = self.desktop {
                            for b in desktop.computed_boxes.iter_mut().rev() {
                                if box_contains_point(b, px, py) {
                                    if let Some(ref mut sw) = b.switch {
                                        sw.checked = !sw.checked;
                                        toggled_switch = Some((sw.checked, sw.on_toggle.clone()));
                                        break;
                                    }
                                    if let Some(ref mut sl) = b.slider {
                                        let rel_x = (px - b.x as f64).clamp(0.0, b.width as f64) as f32;
                                        let fraction = if b.width > 0.0 { rel_x / b.width } else { 0.0 };
                                        let new_val = fraction * (sl.max - sl.min) + sl.min;
                                        sl.value = new_val;
                                        clicked_slider = Some((new_val, sl.id.clone(), sl.on_change.clone()));
                                        break;
                                    }
                                    let action_opt = if is_middle {
                                        b.on_middle_click.as_ref()
                                    } else if is_right {
                                        b.on_right_click.as_ref()
                                    } else {
                                        b.on_click.as_ref()
                                    };
                                    if let Some(action) = action_opt {
                                        target_action = Some(action.clone());
                                        break;
                                    }
                                }
                            }
                        }

                        if let Some((checked, cb_opt)) = toggled_switch {
                            if let Some(cb) = cb_opt {
                                let _ = self.runtime.trigger_callback_with_arg(&cb, if checked { "true" } else { "false" });
                            }
                            let _ = self.reload_bar();
                            let _ = self.reload_desktop();
                            let _ = self.update_bar_visibility();
                            let _ = self.update_dock_visibility();
                            let _ = self.draw();
                            let _ = self.request_redraw();
                            return;
                        }

                        if let Some((new_val, id_opt, cb_opt)) = clicked_slider {
                            let slider_id = id_opt.or_else(|| cb_opt.as_ref().map(|s| s.to_string())).unwrap_or_else(|| "slider".to_string());
                            self.active_dragging_slider = Some(slider_id);
                            if let Some(cb) = cb_opt {
                                let _ = self.runtime.trigger_callback_with_arg(&cb, &new_val.to_string());
                            }
                            let _ = self.reload_bar();
                            let _ = self.reload_desktop();
                            let _ = self.update_bar_visibility();
                            let _ = self.update_dock_visibility();
                            let _ = self.draw();
                            let _ = self.request_redraw();
                            return;
                        }

                        if let Some(action) = target_action {
                            if action.as_ref() == "popup:close" || action.as_ref() == "close" || action.as_ref() == "action:close" {
                                self.close_desktop();
                            } else {
                                self.execute_action(&action);
                                let _ = self.update_bar_visibility();
                                let _ = self.update_dock_visibility();
                                let _ = self.request_redraw();
                            }
                        }
                        return;
                    }

                    // Check if click was on any status bar
                    for bar in &mut self.bars {
                        if event.surface == *bar.surface.wl_surface() {
                            if self.bar_hidden {
                                self.bar_hovered = true;
                                self.bar_last_leave = None;
                                let _ = self.update_bar_visibility();
                                return;
                            }
                            let mut bar_toggled_switch: Option<(bool, Option<Arc<str>>)> = None;
                            let mut bar_clicked_slider: Option<(f32, Option<String>, Option<Arc<str>>)> = None;
                            let mut bar_target_bounds: Option<(f32, f32, f32, f32)> = None;

                            for b in bar.computed_boxes.iter_mut().rev() {
                                if box_contains_point(b, px, py) {
                                    if let Some(ref mut sw) = b.switch {
                                        sw.checked = !sw.checked;
                                        bar_toggled_switch = Some((sw.checked, sw.on_toggle.clone()));
                                        break;
                                    }

                                    if let Some(ref mut sl) = b.slider {
                                        let rel_x = (px - b.x as f64).clamp(0.0, b.width as f64) as f32;
                                        let fraction = if b.width > 0.0 { rel_x / b.width } else { 0.0 };
                                        let new_val = fraction * (sl.max - sl.min) + sl.min;
                                        sl.value = new_val;
                                        bar_clicked_slider = Some((new_val, sl.id.clone(), sl.on_change.clone()));
                                        break;
                                    }

                                    let action_opt = if is_middle { b.on_middle_click.as_ref() } else if is_right { b.on_right_click.as_ref() } else { b.on_click.as_ref() };
                                    if let Some(action) = action_opt {
                                        target_action = Some(action.clone());
                                        bar_target_bounds = Some((b.x, b.y, b.width, b.height));
                                        break;
                                    }
                                }
                            }

                            if let Some((checked, cb_opt)) = bar_toggled_switch {
                                if let Some(cb) = cb_opt {
                                    let _ = self.runtime.trigger_callback_with_arg(&cb, if checked { "true" } else { "false" });
                                }
                                let _ = self.request_redraw();
                                return;
                            }

                            if let Some((new_val, id_opt, cb_opt)) = bar_clicked_slider {
                                let slider_id = id_opt.or_else(|| cb_opt.as_ref().map(|s| s.to_string())).unwrap_or_else(|| "slider".to_string());
                                self.active_dragging_slider = Some(slider_id);
                                if let Some(cb) = cb_opt {
                                    let _ = self.runtime.trigger_callback_with_arg(&cb, &new_val.to_string());
                                }
                                let _ = self.update_bar_visibility();
                                let _ = self.update_dock_visibility();
                                let _ = self.request_redraw();
                                return;
                            }

                            if let Some(action) = target_action {
                                if let Some(ref p) = self.popup {
                                    let toggle_needle = format!("popup:toggle:{}", p.id.to_lowercase());
                                    if !action.to_lowercase().contains(&toggle_needle)
                                        && !action.to_lowercase().contains(&p.id.to_lowercase())
                                        && p.id != "dock"
                                        && !p.id.eq_ignore_ascii_case("lock")
                                        && !p.id.eq_ignore_ascii_case("lockscreen")
                                    {
                                        self.close_popup();
                                    }
                                }
                                self.popup_anchor_box = bar_target_bounds;
                                self.execute_action(&action);
                            } else if self.popup.is_some()
                                && !is_right
                                && self.popup.as_ref().is_some_and(|p| p.id != "dock" && !p.id.eq_ignore_ascii_case("lock") && !p.id.eq_ignore_ascii_case("lockscreen"))
                            {
                                self.close_popup();
                            }
                            return;
                        }
                    }
                }
                PointerEventKind::Axis { vertical, .. } => {
                    let is_up = vertical.absolute < 0.0 || vertical.discrete < 0;
                    let is_down = vertical.absolute > 0.0 || vertical.discrete > 0;
                    if !is_up && !is_down {
                        continue;
                    }

                    let (px, py) = self.pointer_pos;
                    let mut target_action: Option<Arc<str>> = None;

                    // Check popup window first
                    if let Some(ref mut popup) = self.popup {
                        if event.surface == *popup.surface.wl_surface() {
                            let (handled_scroll, act) = handle_overlay_axis(popup, px, py, is_up, true);
                            if handled_scroll {
                                let _ = self.draw_popup();
                            } else if let Some(action) = act {
                                self.execute_action(&action);
                            }
                            return;
                        }
                    }

                    // Check persistent desktop surface
                    if let Some(ref mut desktop) = self.desktop {
                        if event.surface == *desktop.surface.wl_surface() {
                            let (handled_scroll, act) = handle_overlay_axis(desktop, px, py, is_up, false);
                            if handled_scroll {
                                let _ = self.draw_desktop();
                            } else if let Some(action) = act {
                                self.execute_action(&action);
                            }
                            return;
                        }
                    }

                    // Check status bars
                    for bar in &self.bars {
                        if event.surface == *bar.surface.wl_surface() {
                            for b in bar.computed_boxes.iter().rev() {
                                if box_contains_point(b, px, py) {
                                    let action_opt = if is_up {
                                        b.on_scroll_up.as_ref()
                                    } else {
                                        b.on_scroll_down.as_ref()
                                    };
                                    if let Some(action) = action_opt {
                                        target_action = Some(action.clone());
                                        break;
                                    }
                                }
                            }

                            if let Some(action) = target_action {
                                self.execute_action(&action);
                            }
                            return;
                        }
                    }
                }
                _ => {}
            }
        }
    }
}

#[cfg(test)]
mod cursor_idx_tests {
    use super::measure_text_cursor_idx;

    #[test]
    fn test_cursor_idx_is_byte_offset_on_char_boundary() {
        let mut fs = cosmic_text::FontSystem::new();
        let mut buffer = cosmic_text::Buffer::new_empty(cosmic_text::Metrics::new(14.0, 18.0));
        let text = "ação çã";
        for x in [0.5f32, 5.0, 12.0, 20.0, 33.0, 47.0, 400.0] {
            let idx = measure_text_cursor_idx(&mut buffer, &mut fs, text, 14.0, x);
            assert!(idx <= text.len(), "idx {} fora do texto em x={}", idx, x);
            assert!(text.is_char_boundary(idx), "idx {} não é char boundary em x={}", idx, x);
        }
        assert_eq!(measure_text_cursor_idx(&mut buffer, &mut fs, text, 14.0, 400.0), text.len());
    }

    #[test]
    fn test_scrolled_out_box_outside_clip_rect_never_steals_click_cursor_or_tooltip() {
        use std::sync::Arc;
        use wayland_protocols::wp::cursor_shape::v1::client::wp_cursor_shape_device_v1::Shape;
        use zenith_layout::ComputedBox;
        use crate::TooltipSurface;
        use super::{box_contains_point, resolve_cursor_and_tooltip};

        // Header button at y = 10..40 (unclipped)
        let header_btn = ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 120.0,
            height: 30.0,
            on_click: Some(Arc::from("click_header")),
            tooltip: Some(Arc::from("Header Action")),
            clip_rect: None,
            ..Default::default()
        };

        // Scrollable list item scrolled UP so its layout box sits at y = 12..42 (overlapping header!),
        // clipped to scroll viewport y = 50..250.
        let scrolled_out_item = ComputedBox {
            x: 10.0,
            y: 12.0,
            width: 120.0,
            height: 30.0,
            on_click: Some(Arc::from("click_scrolled_out")),
            tooltip: Some(Arc::from("Stale Scrolled Tooltip")),
            clip_rect: Some([0.0, 50.0, 200.0, 200.0]),
            ..Default::default()
        };

        // Visible list item inside clip_rect at y = 60..90
        let visible_item = ComputedBox {
            x: 10.0,
            y: 60.0,
            width: 120.0,
            height: 30.0,
            on_click: Some(Arc::from("click_visible_item")),
            tooltip: Some(Arc::from("Visible Item Tooltip")),
            clip_rect: Some([0.0, 50.0, 200.0, 200.0]),
            ..Default::default()
        };

        let boxes = vec![header_btn, scrolled_out_item, visible_item];

        // 1. Point (30, 20) overlaps scrolled_out_item's raw (x,y,w,h), but is outside its clip_rect!
        assert!(!box_contains_point(&boxes[1], 30.0, 20.0));
        assert!(box_contains_point(&boxes[0], 30.0, 20.0));

        // Reverse click resolution must hit header_btn ("click_header"), NEVER scrolled_out_item
        let clicked = boxes
            .iter()
            .rev()
            .find(|b| box_contains_point(b, 30.0, 20.0))
            .and_then(|b| b.on_click.as_deref());
        assert_eq!(clicked, Some("click_header"));

        // Cursor & tooltip at (30, 20) must target header_btn (idx 0), NOT scrolled_out_item (idx 1)
        let (shape, tip) = resolve_cursor_and_tooltip(&boxes, 30.0, 20.0, TooltipSurface::Popup);
        assert_eq!(shape, Shape::Pointer);
        assert_eq!(tip, Some((TooltipSurface::Popup, 0)));

        // 2. Point (30, 45) where scrolled_out_item would spill if unclipped and no header is underneath
        let (empty_shape, empty_tip) = resolve_cursor_and_tooltip(&boxes[1..], 30.0, 20.0, TooltipSurface::Popup);
        assert_eq!(empty_shape, Shape::Default);
        assert_eq!(empty_tip, None);

        // 3. Point (30, 75) inside clip_rect hits visible_item (idx 2)
        let (vis_shape, vis_tip) = resolve_cursor_and_tooltip(&boxes, 30.0, 75.0, TooltipSurface::Popup);
        assert_eq!(vis_shape, Shape::Pointer);
        assert_eq!(vis_tip, Some((TooltipSurface::Popup, 2)));
    }
}


