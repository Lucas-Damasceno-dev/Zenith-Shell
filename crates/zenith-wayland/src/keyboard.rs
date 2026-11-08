//! Wayland keyboard input handling, shortcut interception and text input dispatching.

use std::sync::Arc;
use smithay_client_toolkit::seat::keyboard::{KeyEvent, KeyboardHandler, Keysym, Modifiers};
use wayland_client::protocol::{wl_keyboard, wl_surface};
use wayland_client::{Connection, QueueHandle};

use crate::ime::ComposeResult;
use crate::WaylandApp;

/// Nome estável da tecla para a shell Luau: letras/dígitos em minúsculas ("z", "f", "1"),
/// teclas nomeadas em inglês ("Enter", "Escape", "Up", "PageDown"...); "" = tecla ignorada
fn key_name(keysym: Keysym) -> String {
    let raw = keysym.raw();
    if (0x21..0x7f).contains(&raw) {
        return (raw as u8 as char).to_ascii_lowercase().to_string();
    }
    match keysym {
        Keysym::Return | Keysym::KP_Enter => "Enter",
        Keysym::Escape => "Escape",
        Keysym::Tab | Keysym::ISO_Left_Tab => "Tab",
        Keysym::space => "Space",
        Keysym::Up => "Up",
        Keysym::Down => "Down",
        Keysym::Left => "Left",
        Keysym::Right => "Right",
        Keysym::Page_Up => "PageUp",
        Keysym::Page_Down => "PageDown",
        Keysym::Home => "Home",
        Keysym::End => "End",
        Keysym::BackSpace => "Backspace",
        Keysym::Delete => "Delete",
        _ => "",
    }
    .to_string()
}

impl KeyboardHandler for WaylandApp {
    fn enter(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _keyboard: &wl_keyboard::WlKeyboard,
        _surface: &wl_surface::WlSurface,
        _serial: u32,
        _raw: &[u32],
        _keysyms: &[Keysym],
    ) {}

    fn leave(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _keyboard: &wl_keyboard::WlKeyboard,
        _surface: &wl_surface::WlSurface,
        _serial: u32,
    ) {}

    fn press_key(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _keyboard: &wl_keyboard::WlKeyboard,
        _serial: u32,
        event: KeyEvent,
    ) {
        if self.popup.is_none() && !self.session_lock.locked {
            return;
        }

        let is_lock = self.session_lock.locked
            || self.popup.as_ref().map(|p| p.id.eq_ignore_ascii_case("lock") || p.id.eq_ignore_ascii_case("lockscreen")).unwrap_or(false);

        if is_lock {
            match event.keysym {
                Keysym::Return => {
                    if !self.runtime.is_locked_out() && self.pam_auth_rx.is_none() {
                        let pwd = self.runtime.take_lock_password();
                        self.start_pam_auth(&pwd);
                    }
                }
                Keysym::BackSpace => {
                    self.runtime.pop_lock_password();
                    if self.session_lock.locked {
                        let _ = self.draw_lock_surfaces();
                    } else if let Some(ref p) = self.popup {
                        let id = p.id.clone();
                        let _ = self.reload_popup(&id);
                        let _ = self.draw_popup();
                    }
                }
                Keysym::Escape => {
                    self.runtime.clear_lock_password();
                    if self.session_lock.locked {
                        let _ = self.draw_lock_surfaces();
                    } else if let Some(ref p) = self.popup {
                        let id = p.id.clone();
                        let _ = self.reload_popup(&id);
                        let _ = self.draw_popup();
                    }
                }
                _ => {
                    if !self.runtime.is_locked_out() && self.pam_auth_rx.is_none() {
                        if let Some(text) = event.utf8 {
                            let text = text.trim_matches(|c: char| c.is_control());
                            if !text.is_empty() {
                                self.runtime.push_lock_password(text);
                                if self.session_lock.locked {
                                    let _ = self.draw_lock_surfaces();
                                } else if let Some(ref p) = self.popup {
                                    let id = p.id.clone();
                                    let _ = self.reload_popup(&id);
                                    let _ = self.draw_popup();
                                }
                            }
                        }
                    }
                }
            }
            return;
        }

        let is_shift = self.modifiers.shift;
        let popup_id = self.popup.as_ref().map(|p| p.id.clone()).unwrap_or_default();
        let is_launcher_popup = popup_id.eq_ignore_ascii_case("launcher");
        let focused_input_id = self.runtime.get_focused_input();
        let input_focused = self.popup.as_ref().is_some_and(|p| {
            p.computed_boxes.iter().any(|b| b.text_input.as_ref().is_some_and(|i| i.active && i.id.is_some() && i.id == focused_input_id))
        });

        // 1. Atalhos da shell Luau (__zenith_on_key) em todo overlay, Launcher incluso (Tab/Alt+N
        //    trocam categoria): Ctrl+Z, Ctrl+F, Ctrl+↑/↓ nas Configurações... Handler que devolve
        //    nil deixa a tecla seguir para o engine.
        let name = key_name(event.keysym);
        if !name.is_empty() {
            if let Some(res) = self.runtime.dispatch_key(&popup_id, &name, self.modifiers.ctrl, is_shift, self.modifiers.alt, input_focused) {
                if let Some(input) = res.strip_prefix("focus:") {
                    self.focus_text_input(input);
                } else if res == "close" {
                    self.close_popup();
                } else {
                    self.refresh_after_luau();
                }
                return;
            }
        }

        if !is_launcher_popup {
            // 2. Tab / Shift+Tab: controles e campos de texto numa única ordem
            if event.keysym == Keysym::Tab || event.keysym == Keysym::ISO_Left_Tab {
                let back = is_shift || event.keysym == Keysym::ISO_Left_Tab;
                self.move_keyboard_focus(if back { -1 } else { 1 });
                return;
            }

            // 3. Com um controle focado (sem campo de texto em edição): ativar, setas e slider
            let has_focus = self.popup.as_ref().is_some_and(|p| p.focus_box.is_some());
            if has_focus && !input_focused {
                match event.keysym {
                    Keysym::Return | Keysym::KP_Enter | Keysym::space => {
                        self.activate_keyboard_focus();
                        return;
                    }
                    Keysym::Left => {
                        if !self.step_focused_slider(-1.0) {
                            self.move_keyboard_focus(-1);
                        }
                        return;
                    }
                    Keysym::Right => {
                        if !self.step_focused_slider(1.0) {
                            self.move_keyboard_focus(1);
                        }
                        return;
                    }
                    Keysym::Up => {
                        self.move_keyboard_focus(-1);
                        return;
                    }
                    Keysym::Down => {
                        self.move_keyboard_focus(1);
                        return;
                    }
                    Keysym::Escape => {
                        // 1º Esc só tira o foco do teclado; o 2º fecha
                        if let Some(ref mut p) = self.popup {
                            p.focus_box = None;
                        }
                        let _ = self.draw_popup();
                        let _ = self.request_redraw();
                        return;
                    }
                    _ => {}
                }
            }
        }

        // Tab / Shift+Tab keyboard focus cycling across TextInputs (Launcher)
        if event.keysym == Keysym::Tab || event.keysym == Keysym::ISO_Left_Tab {
            if let Some(ref popup) = self.popup {
                let input_ids: Vec<String> = popup
                    .computed_boxes
                    .iter()
                    .filter_map(|b| b.text_input.as_ref().and_then(|inp| inp.id.clone()))
                    .collect();
                if !input_ids.is_empty() {
                    let focused_input = self.runtime.get_focused_input();
                    let cur_idx = focused_input
                        .as_ref()
                        .and_then(|fid| input_ids.iter().position(|id| id == fid));
                    let next_idx = match cur_idx {
                        Some(idx) => {
                            if is_shift || event.keysym == Keysym::ISO_Left_Tab {
                                if idx == 0 {
                                    input_ids.len() - 1
                                } else {
                                    idx - 1
                                }
                            } else {
                                (idx + 1) % input_ids.len()
                            }
                        }
                        None => 0,
                    };
                    let next_id = input_ids[next_idx].clone();
                    self.runtime.set_focused_input(Some(next_id.clone()));
                    if let Some(ref mut popup) = self.popup {
                        for pb in popup.computed_boxes.iter_mut() {
                            if let Some(ref mut pb_inp) = pb.text_input {
                                pb_inp.active = pb_inp.id.as_deref() == Some(&next_id);
                            }
                        }
                    }
                    let _ = self.request_redraw();
                    return;
                }
            }
        }

        let is_launcher = self.popup.as_ref().map(|p| p.id.eq_ignore_ascii_case("launcher")).unwrap_or(false);

        if is_launcher {
            match event.keysym {
                Keysym::Escape => {
                    if let Some(ref p) = self.popup {
                        if p.closing {
                            self.destroy_popup_immediately();
                        } else {
                            self.close_popup();
                        }
                    }
                    return;
                }
                Keysym::Return => {
                    let selected_idx = self.runtime.get_selected_index();
                    if let Some(ref popup) = self.popup {
                        let actionables: Vec<Arc<str>> = Self::actionable_indices(&popup.computed_boxes)
                            .into_iter()
                            .filter_map(|i| popup.computed_boxes[i].on_click.clone())
                            .collect();
                        if !actionables.is_empty() {
                            let target = if selected_idx > 0 && selected_idx <= actionables.len() {
                                Some(actionables[selected_idx - 1].clone())
                            } else {
                                actionables.first().cloned()
                            };
                            if let Some(act) = target {
                                self.execute_action(&act);
                            }
                        }
                    }
                    return;
                }
                Keysym::Up => {
                    let current = self.runtime.get_selected_index();
                    if current > 1 {
                        self.runtime.set_selected_index(current - 1);
                        let _ = self.reload_popup("launcher");
                        let _ = self.draw_popup();
                    }
                    return;
                }
                Keysym::Down => {
                    let current = self.runtime.get_selected_index();
                    let max_count = if let Some(ref popup) = self.popup {
                        let count = Self::actionable_indices(&popup.computed_boxes).len();
                        if count > 0 { count } else { 30 }
                    } else {
                        30
                    };
                    if current < max_count {
                        self.runtime.set_selected_index(current + 1);
                        let _ = self.reload_popup("launcher");
                        let _ = self.draw_popup();
                    }
                    return;
                }
                Keysym::Page_Up => {
                    let current = self.runtime.get_selected_index();
                    let next = current.saturating_sub(5).max(1);
                    if next != current {
                        self.runtime.set_selected_index(next);
                        let _ = self.reload_popup("launcher");
                        let _ = self.draw_popup();
                    }
                    return;
                }
                Keysym::Page_Down => {
                    let current = self.runtime.get_selected_index();
                    let max_count = if let Some(ref popup) = self.popup {
                        let count = Self::actionable_indices(&popup.computed_boxes).len();
                        if count > 0 { count } else { 30 }
                    } else {
                        30
                    };
                    let next = (current + 5).min(max_count);
                    if next != current && max_count > 0 {
                        self.runtime.set_selected_index(next);
                        let _ = self.reload_popup("launcher");
                        let _ = self.draw_popup();
                    }
                    return;
                }
                _ => {}
            }
        }

        // Handle generic focused TextInput typing if active
        let focused_input = self.runtime.get_focused_input();
        if let Some(ref input_id) = focused_input {
            let mut matched_input = None;
            if let Some(ref popup) = self.popup {
                for b in &popup.computed_boxes {
                    if let Some(ref inp) = b.text_input {
                        if inp.id.as_deref() == Some(input_id) || inp.active {
                            matched_input = Some(inp.clone());
                            break;
                        }
                    }
                }
            }

            if let Some(inp) = matched_input {
                let is_ctrl = self.modifiers.ctrl;
                let is_shift = self.modifiers.shift;

                if !is_ctrl {
                    match self.compose_tracker.feed(event.keysym) {
                        ComposeResult::Composed(text) => {
                            self.runtime.editor_insert(input_id, &text);
                            let cur_txt = self.runtime.get_input_text(input_id);
                            let (cursor_pos, selection_range) = self.runtime.get_editor_state(input_id);
                            if let Some(ref cb) = inp.on_change {
                                let _ = self.runtime.trigger_callback_with_arg(cb, &cur_txt);
                            }
                            if let Some(ref mut popup) = self.popup {
                                for pb in popup.computed_boxes.iter_mut() {
                                    if let Some(ref mut pb_inp) = pb.text_input {
                                        if pb_inp.id.as_deref() == Some(input_id) {
                                            pb_inp.sync_editor(&cur_txt, cursor_pos, selection_range);
                                        }
                                    }
                                }
                            }
                            if let Some(ref p) = self.popup {
                                let id = p.id.clone();
                                let _ = self.reload_popup(&id);
                            }
                            let _ = self.request_redraw();
                            return;
                        }
                        ComposeResult::Composing => {
                            return;
                        }
                        ComposeResult::Cancelled => {
                            return;
                        }
                        ComposeResult::Nothing => {}
                    }
                }

                match event.keysym {
                    Keysym::Escape => {
                        self.runtime.set_focused_input(None);
                        if let Some(ref mut popup) = self.popup {
                            for pb in popup.computed_boxes.iter_mut() {
                                if let Some(ref mut pb_inp) = pb.text_input {
                                    pb_inp.active = false;
                                }
                            }
                        }
                        let _ = self.request_redraw();
                        return;
                    }
                    Keysym::Return => {
                        let cur_txt = self.runtime.get_input_text(input_id);
                        if let Some(ref cb) = inp.on_submit {
                            let _ = self.runtime.trigger_callback_with_arg(cb, &cur_txt);
                        }
                        return;
                    }
                    // Ctrl+A: Select All
                    Keysym::a | Keysym::A if is_ctrl => {
                        self.runtime.editor_select_all(input_id);
                    }
                    // Campo de senha: copiar/recortar não levam o texto ao clipboard (nem ao cliphist)
                    Keysym::c | Keysym::C | Keysym::x | Keysym::X if is_ctrl && inp.secret => {
                        return;
                    }
                    // Ctrl+C: Copy (Zero-Fork Native Wayland Clipboard + RAM Buffer)
                    Keysym::c | Keysym::C if is_ctrl => {
                        if let Some(text) = self.runtime.editor_copy(input_id) {
                            self.clipboard_manager.copy_with_wayland(&self.qh, &text, _serial);
                        }
                        return;
                    }
                    // Ctrl+X: Cut (Zero-Fork Native Wayland Clipboard + RAM Buffer)
                    Keysym::x | Keysym::X if is_ctrl => {
                        if let Some(text) = self.runtime.editor_cut(input_id) {
                            self.clipboard_manager.copy_with_wayland(&self.qh, &text, _serial);
                        }
                    }
                    // Ctrl+V: Paste (Zero-Fork Native Wayland Clipboard Offer + RAM Buffer)
                    Keysym::v | Keysym::V if is_ctrl => {
                        let paste_text = self.clipboard_manager.paste_with_conn(Some(_conn));
                        if !paste_text.is_empty() {
                            self.runtime.editor_paste(input_id, &paste_text);
                        }
                    }
                    // Ctrl+Z (Undo) / Ctrl+Shift+Z (Redo)
                    Keysym::z | Keysym::Z if is_ctrl => {
                        if is_shift {
                            self.runtime.editor_redo(input_id);
                        } else {
                            self.runtime.editor_undo(input_id);
                        }
                    }
                    // Ctrl+Y: Redo
                    Keysym::y | Keysym::Y if is_ctrl => {
                        self.runtime.editor_redo(input_id);
                    }
                    // Arrow Keys with optional Shift
                    Keysym::Left => {
                        self.runtime.editor_move_cursor(input_id, zenith_layout::CursorDirection::Left, is_shift);
                    }
                    Keysym::Right => {
                        self.runtime.editor_move_cursor(input_id, zenith_layout::CursorDirection::Right, is_shift);
                    }
                    Keysym::Home => {
                        self.runtime.editor_move_cursor(input_id, zenith_layout::CursorDirection::Home, is_shift);
                    }
                    Keysym::End => {
                        self.runtime.editor_move_cursor(input_id, zenith_layout::CursorDirection::End, is_shift);
                    }
                    Keysym::BackSpace => {
                        self.runtime.editor_backspace(input_id);
                    }
                    Keysym::Delete => {
                        self.runtime.editor_delete(input_id);
                    }
                    _ => {
                        if !is_ctrl {
                            if let Some(ref text) = event.utf8 {
                                let text = text.trim_matches(|c: char| c.is_control());
                                if !text.is_empty() {
                                    self.runtime.editor_insert(input_id, text);
                                }
                            }
                        }
                    }
                }

                let cur_txt = self.runtime.get_input_text(input_id);
                let (cursor_pos, selection_range) = self.runtime.get_editor_state(input_id);

                if is_launcher {
                    self.runtime.set_search_query(&cur_txt);
                    self.runtime.set_selected_index(1);
                }

                if let Some(ref cb) = inp.on_change {
                    let _ = self.runtime.trigger_callback_with_arg(cb, &cur_txt);
                }

                if let Some(ref mut popup) = self.popup {
                    for pb in popup.computed_boxes.iter_mut() {
                        if let Some(ref mut pb_inp) = pb.text_input {
                            if pb_inp.id.as_deref() == Some(input_id) {
                                pb_inp.sync_editor(&cur_txt, cursor_pos, selection_range);
                            }
                        }
                    }
                }

                if let Some(ref p) = self.popup {
                    let id = p.id.clone();
                    let _ = self.reload_popup(&id);
                }

                let _ = self.request_redraw();
                return;
            }
        }

        if self.popup.is_none() {
            return;
        }
        let popup_id = self.popup.as_ref().unwrap().id.clone();

        match event.keysym {
            Keysym::Escape => {
                if let Some(ref p) = self.popup {
                    if p.closing {
                        self.destroy_popup_immediately();
                    } else {
                        self.close_popup();
                    }
                }
            }
            Keysym::Return => {
                let selected_idx = self.runtime.get_selected_index();
                if let Some(ref popup) = self.popup {
                    let actionables: Vec<Arc<str>> = Self::actionable_indices(&popup.computed_boxes)
                        .into_iter()
                        .filter_map(|i| popup.computed_boxes[i].on_click.clone())
                        .collect();
                    if !actionables.is_empty() {
                        let target = if selected_idx > 0 && selected_idx <= actionables.len() {
                            Some(actionables[selected_idx - 1].clone())
                        } else {
                            actionables.first().cloned()
                        };
                        if let Some(act) = target {
                            self.execute_action(&act);
                        }
                    }
                }
            }
            Keysym::Up => {
                let current = self.runtime.get_selected_index();
                if current > 1 {
                    self.runtime.set_selected_index(current - 1);
                    let _ = self.reload_popup(&popup_id);
                    let _ = self.draw_popup();
                }
            }
            Keysym::Down => {
                let current = self.runtime.get_selected_index();
                let max_count = if popup_id.eq_ignore_ascii_case("launcher") {
                    if let Some(ref popup) = self.popup {
                        Self::actionable_indices(&popup.computed_boxes).len()
                    } else {
                        24
                    }
                } else {
                    50
                };
                if max_count > 0 && current < max_count {
                    self.runtime.set_selected_index(current + 1);
                    let _ = self.reload_popup(&popup_id);
                    let _ = self.draw_popup();
                }
            }
            Keysym::BackSpace => {
                let mut q = self.runtime.get_search_query();
                if !q.is_empty() {
                    q.pop();
                    self.runtime.set_search_query(&q);
                    self.runtime.set_selected_index(1);
                    self.runtime.set_input_text("launcher_search_input", &q);
                    let _ = self.reload_popup(&popup_id);
                    let _ = self.draw_popup();
                }
            }
            _ => {
                if let Some(text) = event.utf8 {
                    let text = text.trim_matches(|c: char| c.is_control());
                    if !text.is_empty() {
                        let mut q = self.runtime.get_search_query();
                        q.push_str(text);
                        self.runtime.set_search_query(&q);
                        self.runtime.set_selected_index(1);
                        self.runtime.set_input_text("launcher_search_input", &q);
                        let _ = self.reload_popup(&popup_id);
                        let _ = self.draw_popup();
                    }
                }
            }
        }
    }

    fn release_key(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _keyboard: &wl_keyboard::WlKeyboard,
        _serial: u32,
        _event: KeyEvent,
    ) {}

    fn update_modifiers(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _keyboard: &wl_keyboard::WlKeyboard,
        _serial: u32,
        modifiers: Modifiers,
        _layout: u32,
    ) {
        self.modifiers = modifiers;
    }
}

