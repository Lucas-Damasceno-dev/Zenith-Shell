//! Foco de teclado nos overlays: campos de texto, Tab/Shift+Tab, ativação e sliders.

use super::*;

impl WaylandApp {
    /// Foca o `TextInput` `input_id` do overlay (desliga o foco de controle)
    pub fn focus_text_input(&mut self, input_id: &str) {
        self.runtime.set_focused_input(Some(input_id.to_string()));
        if let Some(ref mut popup) = self.popup {
            popup.focus_box = None;
            for pb in popup.computed_boxes.iter_mut() {
                if let Some(ref mut inp) = pb.text_input {
                    inp.active = inp.id.as_deref() == Some(input_id);
                }
            }
        }
        let _ = self.draw_popup();
        let _ = self.request_redraw();
    }

    /// Tab/Shift+Tab/setas: percorre controles e campos de texto na ordem do documento.
    /// `dir` = +1/−1. Campo de texto recebe o foco de edição; controle recebe o anel.
    pub fn move_keyboard_focus(&mut self, dir: i32) {
        let Some(popup) = self.popup.as_ref() else { return };
        let order: Vec<usize> = popup
            .computed_boxes
            .iter()
            .enumerate()
            .filter(|(_, b)| zenith_layout::is_focusable(b) || b.text_input.as_ref().is_some_and(|i| i.id.is_some()))
            .map(|(i, _)| i)
            .collect();
        if order.is_empty() {
            return;
        }
        let focused_input = self.runtime.get_focused_input();
        let current = popup
            .computed_boxes
            .iter()
            .position(|b| b.text_input.as_ref().is_some_and(|i| i.active && i.id.is_some() && i.id == focused_input))
            .or(popup.focus_box);
        let pos = current.and_then(|c| order.iter().position(|&i| i == c));
        let next = match pos {
            Some(p) => order[(p as i32 + dir).rem_euclid(order.len() as i32) as usize],
            None => if dir >= 0 { order[0] } else { order[order.len() - 1] },
        };
        let input_id = popup.computed_boxes[next].text_input.as_ref().and_then(|i| i.id.clone());
        if let Some(id) = input_id {
            self.focus_text_input(&id);
        } else {
            self.runtime.set_focused_input(None);
            if let Some(ref mut popup) = self.popup {
                for pb in popup.computed_boxes.iter_mut() {
                    if let Some(ref mut inp) = pb.text_input {
                        inp.active = false;
                    }
                }
                popup.focus_box = Some(next);
            }
        }
        self.scroll_focus_into_view(next);
        let _ = self.draw_popup();
        let _ = self.request_redraw();
    }

    /// Rola o container que contém a caixa `index` até ela ficar visível (margem de 8 px)
    pub(crate) fn scroll_focus_into_view(&mut self, index: usize) {
        let Some(popup) = self.popup.as_mut() else { return };
        let Some(b) = popup.computed_boxes.get(index).cloned() else { return };
        let s = popup.ui_scale.max(0.1);
        // Container rolável ancestral mais próximo: o último antes da caixa que a contém na horizontal
        // e cuja faixa de conteúdo (visível + rolável) cobre a posição dela
        let container = (0..index).rev().find(|&j| {
            let c = &popup.computed_boxes[j];
            c.overflow == zenith_layout::Overflow::Scroll
                && b.x >= c.x - 0.5
                && b.x + b.width <= c.x + c.width + 0.5
                && b.y + c.scroll_offset_y >= c.y - 0.5
                && b.y + c.scroll_offset_y <= c.y + c.height + c.scroll_max + 0.5
        });
        let Some(j) = container else { return };
        let c = popup.computed_boxes[j].clone();
        let delta = if b.y < c.y + 8.0 {
            b.y - c.y - 8.0
        } else if b.y + b.height > c.y + c.height - 8.0 {
            (b.y + b.height) - (c.y + c.height) + 8.0
        } else {
            return;
        };
        if let Some(nth) = zenith_layout::scroll_ordinal(&popup.computed_boxes, j) {
            zenith_layout::scroll_nth_in_tree(&mut popup.root_ui, nth, delta / s, c.scroll_max / s);
            popup.computed_boxes.clear();
        }
    }

    /// Enter/Espaço no controle focado: mesmo efeito do clique
    pub fn activate_keyboard_focus(&mut self) -> bool {
        let Some(popup) = self.popup.as_mut() else { return false };
        let Some(idx) = popup.focus_box else { return false };
        let Some(b) = popup.computed_boxes.get_mut(idx) else { return false };
        if let Some(ref mut sw) = b.switch {
            sw.checked = !sw.checked;
            let (checked, cb) = (sw.checked, sw.on_toggle.clone());
            if let Some(cb) = cb {
                let _ = self.runtime.trigger_callback_with_arg(&cb, if checked { "true" } else { "false" });
            }
            self.refresh_after_luau();
            return true;
        }
        if let Some(action) = b.on_click.clone() {
            self.execute_action(&action);
            let _ = self.request_redraw();
            return true;
        }
        false
    }

    /// ←/→ no slider focado: ±5% da faixa
    pub fn step_focused_slider(&mut self, dir: f32) -> bool {
        let Some(popup) = self.popup.as_mut() else { return false };
        let Some(idx) = popup.focus_box else { return false };
        let Some(sl) = popup.computed_boxes.get_mut(idx).and_then(|b| b.slider.as_mut()) else { return false };
        let step = (sl.max - sl.min) / 20.0;
        sl.value = (sl.value + dir * step).clamp(sl.min, sl.max);
        let (val, cb) = (sl.value, sl.on_change.clone());
        if let Some(cb) = cb {
            let _ = self.runtime.trigger_callback_with_arg(&cb, &val.to_string());
        }
        self.refresh_after_luau();
        true
    }
}
