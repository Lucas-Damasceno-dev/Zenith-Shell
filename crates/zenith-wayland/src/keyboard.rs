//! Wayland keyboard input handling, shortcut interception and text input dispatching.

use std::sync::Arc;
use smithay_client_toolkit::seat::keyboard::{KeyEvent, KeyboardHandler, Keysym, Modifiers};
use wayland_client::protocol::{wl_keyboard, wl_surface};
use wayland_client::{Connection, QueueHandle};

use crate::ime::ComposeResult;
use crate::WaylandApp;

/// Nome estável da tecla para a shell Luau: letras/dígitos em minúsculas ("z", "f", "1"),
/// teclas nomeadas em inglês ("Enter", "Escape", "Up", "PageDown"...); "" = tecla ignorada
pub(crate) fn key_name(keysym: Keysym) -> String {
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

/// Contexto estático de entrada de teclado para roteamento puro de teclas.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) struct KeyCtx {
    pub popup_id: String,
    pub has_popup: bool,
    pub locked: bool,
    pub is_lock_popup: bool,
    pub locked_out: bool,
    pub pam_pending: bool,
    pub has_focus_box: bool,
    pub has_text_inputs: bool,
    pub input_focused: bool,
    /// Há input focado e uma caixa com esse id (ou ativa): a tecla vai para a edição de texto
    pub text_input_target: bool,
    pub shift: bool,
    pub ctrl: bool,
    pub alt: bool,
    pub is_launcher: bool,
}

impl KeyCtx {
    #[inline]
    pub fn is_lock(&self) -> bool {
        self.locked || self.is_lock_popup
    }
}

/// Ações de teclado em foco de controle genérico de overlay.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum FocusAction {
    Activate,
    Left,
    Right,
    Up,
    Down,
    Clear,
}

/// Ações de navegação dedicadas do lançador de aplicativos.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum LauncherAction {
    Escape,
    Submit,
    Up,
    Down,
    PageUp,
    PageDown,
}

/// Ações de fallback para overlays e popups genéricos.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) enum PopupAction {
    Escape,
    Submit,
    Up,
    Down,
    Backspace,
    Text(String),
    None,
}

/// Rota pura decidida para uma tecla pressionada.
#[derive(Debug, Clone, PartialEq, Eq)]
pub(crate) enum KeyRoute {
    Ignore,
    LockSubmit,
    LockBackspace,
    LockClear,
    LockType(String),
    TabCycle { backward: bool },
    Focus(FocusAction),
    LauncherTabCycle { backward: bool },
    Launcher(LauncherAction),
    TextInput,
    Popup(PopupAction),
}

impl KeyRoute {
    #[inline]
    pub fn should_dispatch_luau(&self) -> bool {
        matches!(
            self,
            KeyRoute::TabCycle { .. }
                | KeyRoute::Focus(_)
                | KeyRoute::LauncherTabCycle { .. }
                | KeyRoute::Launcher(_)
                | KeyRoute::TextInput
                | KeyRoute::Popup(_)
        )
    }
}

/// Decisão pura de roteamento de teclas (sem efeitos colaterais nem I/O).
pub(crate) fn route_key(ctx: &KeyCtx, keysym: Keysym, utf8: Option<&str>) -> KeyRoute {
    if !ctx.has_popup && !ctx.locked {
        return KeyRoute::Ignore;
    }

    if ctx.is_lock() {
        return match keysym {
            Keysym::Return => {
                if !ctx.locked_out && !ctx.pam_pending {
                    KeyRoute::LockSubmit
                } else {
                    KeyRoute::Ignore
                }
            }
            Keysym::BackSpace => KeyRoute::LockBackspace,
            Keysym::Escape => KeyRoute::LockClear,
            _ => {
                if !ctx.locked_out && !ctx.pam_pending {
                    if let Some(text) = utf8 {
                        let text = text.trim_matches(|c: char| c.is_control());
                        if !text.is_empty() {
                            KeyRoute::LockType(text.to_string())
                        } else {
                            KeyRoute::Ignore
                        }
                    } else {
                        KeyRoute::Ignore
                    }
                } else {
                    KeyRoute::Ignore
                }
            }
        };
    }

    if !ctx.is_launcher {
        // Tab / Shift+Tab: controles e campos de texto numa única ordem
        if keysym == Keysym::Tab || keysym == Keysym::ISO_Left_Tab {
            let backward = ctx.shift || keysym == Keysym::ISO_Left_Tab;
            return KeyRoute::TabCycle { backward };
        }

        // Com um controle focado (sem campo de texto em edição): ativar, setas e slider
        if ctx.has_focus_box && !ctx.input_focused {
            match keysym {
                Keysym::Return | Keysym::KP_Enter | Keysym::space => {
                    return KeyRoute::Focus(FocusAction::Activate);
                }
                Keysym::Left => return KeyRoute::Focus(FocusAction::Left),
                Keysym::Right => return KeyRoute::Focus(FocusAction::Right),
                Keysym::Up => return KeyRoute::Focus(FocusAction::Up),
                Keysym::Down => return KeyRoute::Focus(FocusAction::Down),
                Keysym::Escape => return KeyRoute::Focus(FocusAction::Clear),
                _ => {}
            }
        }
    }

    // Tab / Shift+Tab keyboard focus cycling across TextInputs (Launcher)
    if (keysym == Keysym::Tab || keysym == Keysym::ISO_Left_Tab) && ctx.has_text_inputs {
        let backward = ctx.shift || keysym == Keysym::ISO_Left_Tab;
        return KeyRoute::LauncherTabCycle { backward };
    }

    if ctx.is_launcher {
        match keysym {
            Keysym::Escape => return KeyRoute::Launcher(LauncherAction::Escape),
            Keysym::Return => return KeyRoute::Launcher(LauncherAction::Submit),
            Keysym::Up => return KeyRoute::Launcher(LauncherAction::Up),
            Keysym::Down => return KeyRoute::Launcher(LauncherAction::Down),
            Keysym::Page_Up => return KeyRoute::Launcher(LauncherAction::PageUp),
            Keysym::Page_Down => return KeyRoute::Launcher(LauncherAction::PageDown),
            _ => {}
        }
    }

    if ctx.text_input_target {
        return KeyRoute::TextInput;
    }

    if !ctx.has_popup {
        return KeyRoute::Ignore;
    }

    match keysym {
        Keysym::Escape => KeyRoute::Popup(PopupAction::Escape),
        Keysym::Return => KeyRoute::Popup(PopupAction::Submit),
        Keysym::Up => KeyRoute::Popup(PopupAction::Up),
        Keysym::Down => KeyRoute::Popup(PopupAction::Down),
        Keysym::BackSpace => KeyRoute::Popup(PopupAction::Backspace),
        _ => {
            if let Some(text) = utf8 {
                let text = text.trim_matches(|c: char| c.is_control());
                if !text.is_empty() {
                    return KeyRoute::Popup(PopupAction::Text(text.to_string()));
                }
            }
            if !key_name(keysym).is_empty() {
                KeyRoute::Popup(PopupAction::None)
            } else {
                KeyRoute::Ignore
            }
        }
    }
}

impl WaylandApp {
    fn build_key_ctx(&self) -> KeyCtx {
        let is_lock_popup = self
            .popup
            .as_ref()
            .map(|p| p.id.eq_ignore_ascii_case("lock") || p.id.eq_ignore_ascii_case("lockscreen"))
            .unwrap_or(false);

        let popup_id = self.popup.as_ref().map(|p| p.id.clone()).unwrap_or_default();
        let is_launcher = popup_id.eq_ignore_ascii_case("launcher");
        let focused_input_id = self.runtime.get_focused_input();

        let input_focused = self.popup.as_ref().is_some_and(|p| {
            p.computed_boxes.iter().any(|b| {
                b.text_input.as_ref().is_some_and(|i| i.active && i.id.is_some() && i.id == focused_input_id)
            })
        });

        let text_input_target = focused_input_id.is_some()
            && self.popup.as_ref().is_some_and(|p| {
                p.computed_boxes.iter().any(|b| {
                    b.text_input.as_ref().is_some_and(|i| i.active || i.id.as_deref() == focused_input_id.as_deref())
                })
            });

        let has_focus_box = self.popup.as_ref().is_some_and(|p| p.focus_box.is_some());

        let has_text_inputs = self.popup.as_ref().is_some_and(|p| {
            p.computed_boxes
                .iter()
                .any(|b| b.text_input.as_ref().and_then(|inp| inp.id.as_ref()).is_some())
        });

        KeyCtx {
            popup_id,
            has_popup: self.popup.is_some(),
            locked: self.session_lock.locked,
            is_lock_popup,
            locked_out: self.runtime.is_locked_out(),
            pam_pending: self.pam_auth_rx.is_some(),
            has_focus_box,
            has_text_inputs,
            input_focused,
            text_input_target,
            shift: self.modifiers.shift,
            ctrl: self.modifiers.ctrl,
            alt: self.modifiers.alt,
            is_launcher,
        }
    }

    fn handle_lock_submit(&mut self) {
        if !self.runtime.is_locked_out() && self.pam_auth_rx.is_none() {
            let pwd = self.runtime.take_lock_password();
            self.start_pam_auth(&pwd);
        }
    }

    fn handle_lock_backspace(&mut self) {
        self.runtime.pop_lock_password();
        if self.session_lock.locked {
            let _ = self.draw_lock_surfaces();
        } else if let Some(ref p) = self.popup {
            let id = p.id.clone();
            let _ = self.reload_popup(&id);
            let _ = self.draw_popup();
        }
    }

    fn handle_lock_clear(&mut self) {
        self.runtime.clear_lock_password();
        if self.session_lock.locked {
            let _ = self.draw_lock_surfaces();
        } else if let Some(ref p) = self.popup {
            let id = p.id.clone();
            let _ = self.reload_popup(&id);
            let _ = self.draw_popup();
        }
    }

    fn handle_lock_type(&mut self, text: &str) {
        if !self.runtime.is_locked_out() && self.pam_auth_rx.is_none() {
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

    fn handle_focus_action(&mut self, action: FocusAction) {
        match action {
            FocusAction::Activate => {
                self.activate_keyboard_focus();
            }
            FocusAction::Left => {
                if !self.step_focused_slider(-1.0) {
                    self.move_keyboard_focus(-1);
                }
            }
            FocusAction::Right => {
                if !self.step_focused_slider(1.0) {
                    self.move_keyboard_focus(1);
                }
            }
            FocusAction::Up => {
                self.move_keyboard_focus(-1);
            }
            FocusAction::Down => {
                self.move_keyboard_focus(1);
            }
            FocusAction::Clear => {
                if let Some(ref mut p) = self.popup {
                    p.focus_box = None;
                }
                let _ = self.draw_popup();
                let _ = self.request_redraw();
            }
        }
    }

    fn handle_launcher_tab_cycle(&mut self, backward: bool) {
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
                        if backward {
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
            }
        }
    }

    fn handle_launcher_action(&mut self, action: LauncherAction) {
        match action {
            LauncherAction::Escape => {
                if let Some(ref p) = self.popup {
                    if p.closing {
                        self.destroy_popup_immediately();
                    } else {
                        self.close_popup();
                    }
                }
            }
            LauncherAction::Submit => {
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
            LauncherAction::Up => {
                let current = self.runtime.get_selected_index();
                if current > 1 {
                    self.runtime.set_selected_index(current - 1);
                    let _ = self.reload_popup("launcher");
                    let _ = self.draw_popup();
                }
            }
            LauncherAction::Down => {
                let current = self.runtime.get_selected_index();
                let max_count = if let Some(ref popup) = self.popup {
                    let count = Self::actionable_indices(&popup.computed_boxes).len();
                    if count > 0 {
                        count
                    } else {
                        30
                    }
                } else {
                    30
                };
                if current < max_count {
                    self.runtime.set_selected_index(current + 1);
                    let _ = self.reload_popup("launcher");
                    let _ = self.draw_popup();
                }
            }
            LauncherAction::PageUp => {
                let current = self.runtime.get_selected_index();
                let next = current.saturating_sub(5).max(1);
                if next != current {
                    self.runtime.set_selected_index(next);
                    let _ = self.reload_popup("launcher");
                    let _ = self.draw_popup();
                }
            }
            LauncherAction::PageDown => {
                let current = self.runtime.get_selected_index();
                let max_count = if let Some(ref popup) = self.popup {
                    let count = Self::actionable_indices(&popup.computed_boxes).len();
                    if count > 0 {
                        count
                    } else {
                        30
                    }
                } else {
                    30
                };
                let next = (current + 5).min(max_count);
                if next != current && max_count > 0 {
                    self.runtime.set_selected_index(next);
                    let _ = self.reload_popup("launcher");
                    let _ = self.draw_popup();
                }
            }
        }
    }

    fn handle_text_input(&mut self, conn: &Connection, serial: u32, event: &KeyEvent) {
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
                            self.clipboard_manager.copy_with_wayland(&self.qh, &text, serial);
                        }
                        return;
                    }
                    // Ctrl+X: Cut (Zero-Fork Native Wayland Clipboard + RAM Buffer)
                    Keysym::x | Keysym::X if is_ctrl => {
                        if let Some(text) = self.runtime.editor_cut(input_id) {
                            self.clipboard_manager.copy_with_wayland(&self.qh, &text, serial);
                        }
                    }
                    // Ctrl+V: Paste (Zero-Fork Native Wayland Clipboard Offer + RAM Buffer)
                    Keysym::v | Keysym::V if is_ctrl => {
                        let paste_text = self.clipboard_manager.paste_with_conn(Some(conn));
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

                let is_launcher = self.popup.as_ref().map(|p| p.id.eq_ignore_ascii_case("launcher")).unwrap_or(false);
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
            }
        }
    }

    fn handle_popup_action(&mut self, action: PopupAction) {
        let popup_id = match self.popup.as_ref() {
            Some(p) => p.id.clone(),
            None => return,
        };

        match action {
            PopupAction::Escape => {
                if let Some(ref p) = self.popup {
                    if p.closing {
                        self.destroy_popup_immediately();
                    } else {
                        self.close_popup();
                    }
                }
            }
            PopupAction::Submit => {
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
            PopupAction::Up => {
                let current = self.runtime.get_selected_index();
                if current > 1 {
                    self.runtime.set_selected_index(current - 1);
                    let _ = self.reload_popup(&popup_id);
                    let _ = self.draw_popup();
                }
            }
            PopupAction::Down => {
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
            PopupAction::Backspace => {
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
            PopupAction::Text(text) => {
                let mut q = self.runtime.get_search_query();
                q.push_str(&text);
                self.runtime.set_search_query(&q);
                self.runtime.set_selected_index(1);
                self.runtime.set_input_text("launcher_search_input", &q);
                let _ = self.reload_popup(&popup_id);
                let _ = self.draw_popup();
            }
            PopupAction::None => {}
        }
    }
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
        conn: &Connection,
        _qh: &QueueHandle<Self>,
        _keyboard: &wl_keyboard::WlKeyboard,
        serial: u32,
        event: KeyEvent,
    ) {
        let ctx = self.build_key_ctx();
        let route = route_key(&ctx, event.keysym, event.utf8.as_deref());

        if route.should_dispatch_luau() {
            let name = key_name(event.keysym);
            if !name.is_empty() {
                if let Some(res) = self.runtime.dispatch_key(
                    &ctx.popup_id,
                    &name,
                    ctx.ctrl,
                    ctx.shift,
                    ctx.alt,
                    ctx.input_focused,
                ) {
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
        }

        match route {
            KeyRoute::Ignore => {}
            KeyRoute::LockSubmit => self.handle_lock_submit(),
            KeyRoute::LockBackspace => self.handle_lock_backspace(),
            KeyRoute::LockClear => self.handle_lock_clear(),
            KeyRoute::LockType(text) => self.handle_lock_type(&text),
            KeyRoute::TabCycle { backward } => {
                self.move_keyboard_focus(if backward { -1 } else { 1 });
            }
            KeyRoute::Focus(action) => self.handle_focus_action(action),
            KeyRoute::LauncherTabCycle { backward } => {
                self.handle_launcher_tab_cycle(backward);
            }
            KeyRoute::Launcher(action) => self.handle_launcher_action(action),
            KeyRoute::TextInput => self.handle_text_input(conn, serial, &event),
            KeyRoute::Popup(action) => self.handle_popup_action(action),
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

#[cfg(test)]
mod tests {
    use super::*;

    fn sample_key_ctx() -> KeyCtx {
        KeyCtx {
            popup_id: "settings".to_string(),
            has_popup: true,
            locked: false,
            is_lock_popup: false,
            locked_out: false,
            pam_pending: false,
            has_focus_box: false,
            has_text_inputs: false,
            input_focused: false,
            text_input_target: false,
            shift: false,
            ctrl: false,
            alt: false,
            is_launcher: false,
        }
    }

    #[test]
    fn test_key_name_ascii_letters_and_digits() {
        assert_eq!(key_name(Keysym::a), "a");
        assert_eq!(key_name(Keysym::z), "z");
        assert_eq!(key_name(Keysym::A), "a");
        assert_eq!(key_name(Keysym::Z), "z");
        assert_eq!(key_name(Keysym::_0), "0");
        assert_eq!(key_name(Keysym::_1), "1");
        assert_eq!(key_name(Keysym::_9), "9");
    }

    #[test]
    fn test_key_name_named_keys() {
        assert_eq!(key_name(Keysym::Return), "Enter");
        assert_eq!(key_name(Keysym::KP_Enter), "Enter");
        assert_eq!(key_name(Keysym::Escape), "Escape");
        assert_eq!(key_name(Keysym::Tab), "Tab");
        assert_eq!(key_name(Keysym::ISO_Left_Tab), "Tab");
        assert_eq!(key_name(Keysym::space), "Space");
        assert_eq!(key_name(Keysym::Up), "Up");
        assert_eq!(key_name(Keysym::Down), "Down");
        assert_eq!(key_name(Keysym::Left), "Left");
        assert_eq!(key_name(Keysym::Right), "Right");
        assert_eq!(key_name(Keysym::Page_Up), "PageUp");
        assert_eq!(key_name(Keysym::Page_Down), "PageDown");
        assert_eq!(key_name(Keysym::Home), "Home");
        assert_eq!(key_name(Keysym::End), "End");
        assert_eq!(key_name(Keysym::BackSpace), "Backspace");
        assert_eq!(key_name(Keysym::Delete), "Delete");
    }

    #[test]
    fn test_key_name_ignored() {
        assert_eq!(key_name(Keysym::Shift_L), "");
        assert_eq!(key_name(Keysym::Control_L), "");
        assert_eq!(key_name(Keysym::Alt_L), "");
        assert_eq!(key_name(Keysym::F1), "");
        assert_eq!(key_name(Keysym::F12), "");
        assert_eq!(key_name(Keysym::Caps_Lock), "");
    }

    #[test]
    fn test_route_key_no_popup_and_no_lock_ignores() {
        let mut ctx = sample_key_ctx();
        ctx.has_popup = false;
        ctx.locked = false;
        assert_eq!(route_key(&ctx, Keysym::Return, None), KeyRoute::Ignore);
        assert_eq!(route_key(&ctx, Keysym::Escape, None), KeyRoute::Ignore);
        assert_eq!(route_key(&ctx, Keysym::a, Some("a")), KeyRoute::Ignore);
    }

    #[test]
    fn test_route_key_lock_screen_branches_and_edge_cases() {
        let mut ctx = sample_key_ctx();
        ctx.locked = true;

        // Return: normal submit
        assert_eq!(route_key(&ctx, Keysym::Return, None), KeyRoute::LockSubmit);

        // Return: PAM pendente ignora Return
        ctx.pam_pending = true;
        assert_eq!(route_key(&ctx, Keysym::Return, None), KeyRoute::Ignore);
        ctx.pam_pending = false;

        // Return: locked_out ignora Return
        ctx.locked_out = true;
        assert_eq!(route_key(&ctx, Keysym::Return, None), KeyRoute::Ignore);
        ctx.locked_out = false;

        // BackSpace
        assert_eq!(route_key(&ctx, Keysym::BackSpace, None), KeyRoute::LockBackspace);

        // Escape
        assert_eq!(route_key(&ctx, Keysym::Escape, None), KeyRoute::LockClear);

        // Digitação válida
        assert_eq!(
            route_key(&ctx, Keysym::a, Some("password")),
            KeyRoute::LockType("password".to_string())
        );

        // Lock com locked_out ignora digitação
        ctx.locked_out = true;
        assert_eq!(route_key(&ctx, Keysym::a, Some("password")), KeyRoute::Ignore);
        ctx.locked_out = false;

        // Lock com PAM pendente ignora digitação
        ctx.pam_pending = true;
        assert_eq!(route_key(&ctx, Keysym::a, Some("password")), KeyRoute::Ignore);
        ctx.pam_pending = false;

        // Texto só com caracteres de controle é ignorado
        assert_eq!(route_key(&ctx, Keysym::a, Some("\x00\x08\r\n\t")), KeyRoute::Ignore);

        // Sem utf8 é ignorado
        assert_eq!(route_key(&ctx, Keysym::a, None), KeyRoute::Ignore);

        // is_lock_popup se comporta identicamente ao session_lock.locked
        ctx.locked = false;
        ctx.is_lock_popup = true;
        assert_eq!(route_key(&ctx, Keysym::Return, None), KeyRoute::LockSubmit);
        assert_eq!(route_key(&ctx, Keysym::BackSpace, None), KeyRoute::LockBackspace);
        assert_eq!(route_key(&ctx, Keysym::Escape, None), KeyRoute::LockClear);
        assert_eq!(
            route_key(&ctx, Keysym::a, Some("pin")),
            KeyRoute::LockType("pin".to_string())
        );
    }

    #[test]
    fn test_route_key_tab_cycle() {
        let mut ctx = sample_key_ctx();
        ctx.is_launcher = false;

        // Tab normal -> forward
        ctx.shift = false;
        assert_eq!(route_key(&ctx, Keysym::Tab, None), KeyRoute::TabCycle { backward: false });

        // Shift+Tab -> backward
        ctx.shift = true;
        assert_eq!(route_key(&ctx, Keysym::Tab, None), KeyRoute::TabCycle { backward: true });

        // ISO_Left_Tab -> backward mesmo sem flag shift
        ctx.shift = false;
        assert_eq!(route_key(&ctx, Keysym::ISO_Left_Tab, None), KeyRoute::TabCycle { backward: true });
    }

    #[test]
    fn test_route_key_focus_navigation() {
        let mut ctx = sample_key_ctx();
        ctx.is_launcher = false;
        ctx.has_focus_box = true;
        ctx.input_focused = false;

        assert_eq!(route_key(&ctx, Keysym::Return, None), KeyRoute::Focus(FocusAction::Activate));
        assert_eq!(route_key(&ctx, Keysym::KP_Enter, None), KeyRoute::Focus(FocusAction::Activate));
        assert_eq!(route_key(&ctx, Keysym::space, None), KeyRoute::Focus(FocusAction::Activate));
        assert_eq!(route_key(&ctx, Keysym::Left, None), KeyRoute::Focus(FocusAction::Left));
        assert_eq!(route_key(&ctx, Keysym::Right, None), KeyRoute::Focus(FocusAction::Right));
        assert_eq!(route_key(&ctx, Keysym::Up, None), KeyRoute::Focus(FocusAction::Up));
        assert_eq!(route_key(&ctx, Keysym::Down, None), KeyRoute::Focus(FocusAction::Down));
        assert_eq!(route_key(&ctx, Keysym::Escape, None), KeyRoute::Focus(FocusAction::Clear));

        // Se input_focused for true, não cai em Focus(...)
        ctx.input_focused = true;
        ctx.text_input_target = true; // input ativo e focado implica alvo de edição
        assert_eq!(route_key(&ctx, Keysym::Return, None), KeyRoute::TextInput);
    }

    #[test]
    fn test_route_key_launcher_tab_cycle() {
        let mut ctx = sample_key_ctx();
        ctx.popup_id = "launcher".to_string();
        ctx.is_launcher = true;
        ctx.has_text_inputs = true;

        assert_eq!(
            route_key(&ctx, Keysym::Tab, None),
            KeyRoute::LauncherTabCycle { backward: false }
        );
        ctx.shift = true;
        assert_eq!(
            route_key(&ctx, Keysym::Tab, None),
            KeyRoute::LauncherTabCycle { backward: true }
        );
        assert_eq!(
            route_key(&ctx, Keysym::ISO_Left_Tab, None),
            KeyRoute::LauncherTabCycle { backward: true }
        );
    }

    #[test]
    fn test_route_key_launcher_navigation() {
        let mut ctx = sample_key_ctx();
        ctx.popup_id = "launcher".to_string();
        ctx.is_launcher = true;

        assert_eq!(route_key(&ctx, Keysym::Escape, None), KeyRoute::Launcher(LauncherAction::Escape));
        assert_eq!(route_key(&ctx, Keysym::Return, None), KeyRoute::Launcher(LauncherAction::Submit));
        assert_eq!(route_key(&ctx, Keysym::Up, None), KeyRoute::Launcher(LauncherAction::Up));
        assert_eq!(route_key(&ctx, Keysym::Down, None), KeyRoute::Launcher(LauncherAction::Down));
        assert_eq!(route_key(&ctx, Keysym::Page_Up, None), KeyRoute::Launcher(LauncherAction::PageUp));
        assert_eq!(route_key(&ctx, Keysym::Page_Down, None), KeyRoute::Launcher(LauncherAction::PageDown));
    }

    #[test]
    fn test_route_key_text_input() {
        let mut ctx = sample_key_ctx();
        ctx.input_focused = true;
        ctx.text_input_target = true;

        assert_eq!(route_key(&ctx, Keysym::a, Some("a")), KeyRoute::TextInput);
        assert_eq!(route_key(&ctx, Keysym::Return, None), KeyRoute::TextInput);
        assert_eq!(route_key(&ctx, Keysym::BackSpace, None), KeyRoute::TextInput);
        assert_eq!(route_key(&ctx, Keysym::Escape, None), KeyRoute::TextInput);

        // Input focado mas inativo (input_focused estrito = false) ainda recebe a digitação
        ctx.input_focused = false;
        assert_eq!(route_key(&ctx, Keysym::a, Some("a")), KeyRoute::TextInput);

        // input_focused sem alvo de edição não desvia para TextInput
        ctx.input_focused = true;
        ctx.text_input_target = false;
        assert_eq!(route_key(&ctx, Keysym::a, Some("a")), KeyRoute::Popup(PopupAction::Text("a".into())));
    }

    #[test]
    fn test_route_key_popup_fallback() {
        let mut ctx = sample_key_ctx();
        ctx.has_popup = true;
        ctx.has_focus_box = false;
        ctx.input_focused = false;
        ctx.is_launcher = false;

        assert_eq!(route_key(&ctx, Keysym::Escape, None), KeyRoute::Popup(PopupAction::Escape));
        assert_eq!(route_key(&ctx, Keysym::Return, None), KeyRoute::Popup(PopupAction::Submit));
        assert_eq!(route_key(&ctx, Keysym::Up, None), KeyRoute::Popup(PopupAction::Up));
        assert_eq!(route_key(&ctx, Keysym::Down, None), KeyRoute::Popup(PopupAction::Down));
        assert_eq!(route_key(&ctx, Keysym::BackSpace, None), KeyRoute::Popup(PopupAction::Backspace));
        assert_eq!(
            route_key(&ctx, Keysym::a, Some("search")),
            KeyRoute::Popup(PopupAction::Text("search".to_string()))
        );
        // Tecla com key_name mas sem ação de engine cai em PopupAction::None para permitir dispatch_key
        assert_eq!(route_key(&ctx, Keysym::Delete, None), KeyRoute::Popup(PopupAction::None));
        // Tecla desconhecida e sem utf8 válido cai em Ignore
        assert_eq!(route_key(&ctx, Keysym::F12, None), KeyRoute::Ignore);
        // Texto só com caracteres de controle cai em Ignore se não tiver key_name
        assert_eq!(route_key(&ctx, Keysym::F12, Some("\x00\x1f")), KeyRoute::Ignore);
    }

    #[test]
    fn test_should_dispatch_luau() {
        assert!(!KeyRoute::Ignore.should_dispatch_luau());
        assert!(!KeyRoute::LockSubmit.should_dispatch_luau());
        assert!(!KeyRoute::LockBackspace.should_dispatch_luau());
        assert!(!KeyRoute::LockClear.should_dispatch_luau());
        assert!(!KeyRoute::LockType("test".into()).should_dispatch_luau());

        assert!(KeyRoute::TabCycle { backward: false }.should_dispatch_luau());
        assert!(KeyRoute::Focus(FocusAction::Activate).should_dispatch_luau());
        assert!(KeyRoute::LauncherTabCycle { backward: false }.should_dispatch_luau());
        assert!(KeyRoute::Launcher(LauncherAction::Escape).should_dispatch_luau());
        assert!(KeyRoute::TextInput.should_dispatch_luau());
        assert!(KeyRoute::Popup(PopupAction::Escape).should_dispatch_luau());
        assert!(KeyRoute::Popup(PopupAction::None).should_dispatch_luau());
    }
}

