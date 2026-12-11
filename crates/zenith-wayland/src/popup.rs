//! Popups/overlays (zenith-popup-*): abrir, recarregar, prazo de auto-fechamento, toggle e fechamento.

use super::*;

impl WaylandApp {
    /// Checks auto-close deadlines for both `self.popup` and `self.osd` independently.
    pub fn check_popup_auto_close(&mut self, now: std::time::Instant) -> bool {
        let mut closed_any = false;
        self.hold_popup_deadline_while_hovered();
        if self.popup_deadline.is_some_and(|d| now >= d) {
            self.close_popup();
            closed_any = true;
        }
        self.hold_osd_deadline_while_hovered();
        if self.osd_deadline.is_some_and(|d| now >= d) {
            self.close_osd();
            closed_any = true;
        }
        closed_any
    }

    /// Opens or switches to a popup window by overlay id (routing `OSD`/`Toast` to `self.osd`).
    pub fn open_popup(&mut self, raw_id: &str) -> Result<(), Box<dyn std::error::Error>> {
        if raw_id.eq_ignore_ascii_case("dock") {
            return self.open_dock();
        }
        if Self::is_osd_overlay(raw_id) {
            return self.open_osd(raw_id);
        }
        if Self::is_desktop_overlay(raw_id) {
            return self.open_desktop(raw_id);
        }

        let canonical = zenith_core::paths::resolve_overlay_canonical_id(raw_id);
        let id = canonical.as_str();

        // Reabrir o overlay já aberto só reavalia o conteúdo e
        // renova o prazo de auto-fechamento — sem destruir/recriar a superfície (sem flicker).
        if let Some(p) = self.popup.as_ref().filter(|p| p.id.eq_ignore_ascii_case(id) && !p.closing) {
            let popup_id = p.id.clone();
            let auto_close = p.root_ui.window_meta().and_then(|m| m.auto_close_ms);
            self.reload_popup(&popup_id)?;
            self.popup_deadline = auto_close.map(|ms| std::time::Instant::now() + std::time::Duration::from_millis(ms as u64));
            return Ok(());
        }

        let t_start = std::time::Instant::now();
        self.destroy_popup_immediately();

        // Geometria, camada e teclado vêm do `Zenith.Window{...}` declarado pelo overlay Luau
        // (engine agnóstica de estética). Sem metadados: dropdown no canto superior direito.
        let script_name = match id.to_lowercase().as_str() {
            "lock" => "LockScreen",
            "frame" => "ScreenFrame",
            _ => id,
        };
        let is_lock = script_name.eq_ignore_ascii_case("lockscreen");
        let content = self.resolve_overlay_script(id, script_name)?;
        let tree_id = format!("popup_{}", id);

        let clear_on_close = self.runtime.storage.get("launcher.clear_on_close").and_then(|v| v.as_bool());
        let query = reopen_search_query(script_name, clear_on_close, &self.launcher_last_query);
        self.runtime.set_search_query(&query);
        self.runtime.set_selected_index(1);
        let t_read = t_start.elapsed();
        // Foco lembrado da última abertura: aplicado antes da avaliação (o 1º frame já sai focado)
        let cached_focus = self.overlay_focus_cache.get(id).cloned();
        if let Some(Some(ref input_id)) = cached_focus {
            self.runtime.set_input_text(input_id, "");
            self.runtime.set_focused_input(Some(input_id.clone()));
        }
        let mut root_ui = self.runtime.eval_ui_for_tree(&tree_id, &content)?;
        let t_eval = t_start.elapsed();

        let (mut width, mut height, mut ui_scale) = Self::compute_popup_surface_size(&root_ui);
        let mut anchor = Anchor::TOP | Anchor::RIGHT;
        let (mut margin_top, mut margin_right, mut margin_bottom, mut margin_left) = (48, 14, 0, 0);
        let mut layer_level = Layer::Overlay;
        let mut kb_mode = if is_lock { KeyboardInteractivity::Exclusive } else { KeyboardInteractivity::OnDemand };
        let mut exclusive = -1;
        let mut focus_input = None;
        let mut auto_close_ms = None;
        let anchor_box = self.popup_anchor_box.take();

        if let Some(meta) = root_ui.window_meta().cloned() {
            let mut dynamic_anchor = Anchor::empty();
            if meta.anchor_top { dynamic_anchor |= Anchor::TOP; }
            if meta.anchor_bottom { dynamic_anchor |= Anchor::BOTTOM; }
            if meta.anchor_left { dynamic_anchor |= Anchor::LEFT; }
            if meta.anchor_right { dynamic_anchor |= Anchor::RIGHT; }
            if !dynamic_anchor.is_empty() {
                anchor = dynamic_anchor;
            }

            margin_top = meta.margin_top;
            margin_right = meta.margin_right;
            margin_bottom = meta.margin_bottom;
            margin_left = meta.margin_left;

            if let Some(ref l) = meta.layer {
                layer_level = match l.to_lowercase().as_str() {
                    "top" => Layer::Top,
                    "bottom" => Layer::Bottom,
                    "background" => Layer::Background,
                    _ => Layer::Overlay,
                };
            }

            if let Some(ez) = meta.exclusive_zone {
                exclusive = ez;
            }

            if let Some(ref km) = meta.keyboard_mode {
                kb_mode = match km.to_lowercase().as_str() {
                    "exclusive" => KeyboardInteractivity::Exclusive,
                    "none" => KeyboardInteractivity::None,
                    _ => KeyboardInteractivity::OnDemand,
                };
            }
            focus_input = meta.focus;
            auto_close_ms = meta.auto_close_ms;
        }
        self.popup_deadline = auto_close_ms.map(|ms| std::time::Instant::now() + std::time::Duration::from_millis(ms as u64));

        // Ancorado nos 4 lados = overlay de tela cheia (moldura, lock): tamanho do output atual.
        let is_fullscreen = is_lock || anchor.contains(Anchor::TOP | Anchor::BOTTOM | Anchor::LEFT | Anchor::RIGHT);
        if is_fullscreen {
            width = self.screen_width.max(1366);
            height = self.screen_height.max(768);
            ui_scale = 1.0;
            self.runtime.set_current_output_geometry("default", width, height);
        }
        if let Some(ref input_id) = focus_input {
            self.runtime.set_input_text(input_id, "");
            self.runtime.set_focused_input(Some(input_id.clone()));
        }
        let focus_known = cached_focus.as_ref() == Some(&focus_input);
        self.overlay_focus_cache.insert(id.to_string(), focus_input.clone());
        if is_fullscreen || (focus_input.is_some() && !focus_known) {
            // Reavalia com geometria/foco atualizados (o primeiro frame já sai correto).
            root_ui = self.runtime.eval_ui_for_tree(&tree_id, &content)?;
            if !is_fullscreen {
                (width, height, ui_scale) = Self::compute_popup_surface_size(&root_ui);
            }
        }

        if is_lock {
            self.runtime.set_search_query("");
        }

        // Posiciona popups de barra imediatamente abaixo (ou acima) do widget clicado
        let is_modal_center = Self::is_modal_center_id(id);
        if !is_fullscreen && !is_modal_center {
            if let Some((wx, _wy, ww, _wh)) = anchor_box {
                let sw = self.screen_width.max(1366) as i32;
                let side_margin = 8i32;
                let center_x = wx + ww * 0.5;
                let max_left = (sw - width as i32 - side_margin).max(side_margin);
                let left = (center_x - (width as f32 * 0.5)).round() as i32;
                anchor = (anchor & (Anchor::TOP | Anchor::BOTTOM)) | Anchor::LEFT;
                if !anchor.intersects(Anchor::TOP | Anchor::BOTTOM) {
                    anchor |= Anchor::TOP;
                }
                margin_left = left.clamp(side_margin, max_left);
                margin_right = 0;
            }
        }

        let t_ready = t_start.elapsed();
        let wl_surface = self.compositor_state.create_surface(&self.qh);
        let layer_surface = self.layer_shell.create_layer_surface(
            &self.qh,
            wl_surface,
            layer_level,
            Some(&format!("zenith-popup-{}", id)),
            None,
        );

        layer_surface.set_anchor(anchor);
        layer_surface.set_margin(margin_top, margin_right, margin_bottom, margin_left);
        layer_surface.set_size(width, height);
        layer_surface.set_exclusive_zone(exclusive);
        layer_surface.set_keyboard_interactivity(kb_mode);
        layer_surface.commit();

        layer_surface.wl_surface().frame(&self.qh, layer_surface.wl_surface().clone());
        layer_surface.commit();

        info!("Created popup layer surface for '{}' ({}x{})", id, width, height);
        // Fases da abertura (RUST_LOG=zenith_wayland=debug): leitura do script, 1ª avaliação Luau,
        // reavaliação (foco/tela cheia) + metadados, criação da superfície
        debug!(
            "open_popup '{}': script {:?}, eval {:?}, reeval+meta {:?}, superfície {:?}",
            id,
            t_read,
            t_eval - t_read,
            t_ready - t_eval,
            t_start.elapsed() - t_ready
        );

        let spring = if is_fullscreen {
            None
        } else {
            Some(Self::build_entry_spring(self.is_reduced_motion()))
        };

        let scale_tracker = Some(self.fractional_scale_mgr.attach_surface(&self.qh, layer_surface.wl_surface()));

        self.popup = Some(PopupWindow {
            id: id.to_string(),
            script: content,
            surface: layer_surface,
            width,
            height,
            configured: false,
            root_ui,
            computed_boxes: Vec::new(),
            scratch_boxes: Vec::new(),
            canvas_cache: Vec::new(),
            egl_surface: None,
            scale_tracker,
            spring,
            closing: false,
            damage_ring: crate::render::damage::DamageRing::new(),
            frame_callback_pending: false,
            layout_engine: LayoutEngine::new(),
            last_frame_instant: None,
            ui_scale,
            focus_box: None,
            transitions: std::collections::HashMap::new(),
            layout_anims: std::collections::HashMap::new(),
            hover_anims: zenith_layout::HoverAnimState::new(),
            transitions_primed: false,
            drag: None,
        });

        Ok(())
    }

    /// Calcula o tamanho da superfície layer-shell (com margem de sombra e `ui_scale`) a partir do `UiNode` raiz.
    pub(crate) fn compute_popup_surface_size(root_ui: &UiNode) -> (u32, u32, f32) {
        let (mut width, mut height) = (340u32, 380u32);
        let mut ui_scale = 1.0f32;
        if let Some(meta) = root_ui.window_meta() {
            if let Some(w) = meta.width {
                width = w;
            }
            if let Some(h) = meta.height {
                height = h;
            }
            ui_scale = meta.ui_scale.unwrap_or(1.0);
        }
        match root_ui {
            UiNode::Box { style, .. } | UiNode::Window { style, .. } => {
                if let Some(dim) = style.width {
                    if let zenith_layout::ExpandedDimension::Length(w) = dim.expand() {
                        width = width.max(w.ceil() as u32 + 24);
                    }
                }
                if let Some(dim) = style.height {
                    if let zenith_layout::ExpandedDimension::Length(h) = dim.expand() {
                        height = height.max(h.ceil() as u32 + 30);
                    }
                }
            }
            _ => {}
        }
        if (ui_scale - 1.0).abs() > f32::EPSILON {
            width = (width as f32 * ui_scale).ceil() as u32;
            height = (height as f32 * ui_scale).ceil() as u32;
        }
        (width, height, ui_scale)
    }

    /// Índices (em `boxes`) das linhas executáveis do Launcher (`launch:`/`cmd:`/`focus:`/`copy:`/`open:`), na ordem de
    /// `selected_index` (Enter, setas e rolagem até a seleção usam a mesma contagem)
    pub(crate) fn actionable_indices(boxes: &[zenith_layout::ComputedBox]) -> Vec<usize> {
        boxes
            .iter()
            .enumerate()
            .filter(|(_, b)| b.on_click.as_deref().is_some_and(|a| ["launch:", "cmd:", "focus:", "copy:", "open:"].iter().any(|p| a.starts_with(p))))
            .map(|(i, _)| i)
            .collect()
    }

    /// Re-evaluates open popup Luau script with current reactive state and redraws.
    pub fn reload_popup(&mut self, id: &str) -> Result<(), Box<dyn std::error::Error>> {
        let script = match self.popup.as_ref() {
            Some(p) => p.script.clone(),
            None => return Ok(()),
        };

        // Launcher: linha selecionada no layout anterior (a seleção não muda a geometria), revelada
        // depois de trocar a árvore — sem replicar no Rust as medidas do Launcher.luau
        let reveal = if id.eq_ignore_ascii_case("launcher") {
            let selected = self.runtime.get_selected_index().max(1);
            self.popup.as_ref().and_then(|p| Self::actionable_indices(&p.computed_boxes).get(selected - 1).copied())
        } else {
            None
        };

        let saved_offsets = self.popup.as_ref().map(|p| zenith_layout::scroll_offsets(&p.root_ui)).unwrap_or_default();
        let mut root_ui = self.runtime.eval_ui_for_tree(&format!("popup_{}", id), &script)?;
        // Cada container rolável mantém o próprio deslocamento (por scroll_id ou pela ordem)
        zenith_layout::restore_scroll_offsets(&mut root_ui, &saved_offsets);
        let is_fullscreen = id.eq_ignore_ascii_case("lock")
            || id.eq_ignore_ascii_case("lockscreen")
            || root_ui.window_meta().is_some_and(|m| {
                m.anchor_top && m.anchor_bottom && m.anchor_left && m.anchor_right
            });
        let (target_w, target_h, new_scale) = if is_fullscreen {
            let cur = self.popup.as_ref().map(|p| (p.width, p.height)).unwrap_or((0, 0));
            (cur.0, cur.1, 1.0)
        } else {
            Self::compute_popup_surface_size(&root_ui)
        };

        if let Some(ref mut popup) = self.popup {
            // Escala ou dimensões da janela mudaram (ex.: Launcher expandindo ao digitar na busca)
            let scale_changed = (new_scale - popup.ui_scale).abs() > f32::EPSILON;
            let size_changed = !is_fullscreen && (target_w != popup.width || target_h != popup.height);
            if scale_changed || size_changed {
                popup.ui_scale = new_scale;
                popup.computed_boxes.clear();
                popup.damage_ring.reset();
                popup.surface.set_size(target_w, target_h);
                popup.surface.commit();
            }
            popup.root_ui = root_ui;
        }
        if let Some(index) = reveal {
            self.scroll_focus_into_view(index);
        }
        if let Some(ref mut popup) = self.popup {
            if popup.spring.as_ref().is_some_and(|s| !s.is_settled()) {
                popup.computed_boxes.clear();
            }
            let _ = self.draw_popup();
        }

        Ok(())
    }

    pub(crate) fn is_modal_center_id(id: &str) -> bool {
        matches!(
            id.to_ascii_lowercase().as_str(),
            "launcher"
                | "settings"
                | "wallpaper"
                | "cheatsheet"
                | "displayidentifier"
                | "windowlayout"
                | "desktopcanvas"
                | "workspaceswitcher"
                | "lock"
                | "lockscreen"
                | "screenframe"
                | "frame"
        )
    }

    /// Immediately destroys the active popup window without animation.
    pub fn destroy_popup_immediately(&mut self) {
        self.remember_launcher_query();
        self.popup_deadline = None;
        if let Some(mut popup) = self.popup.take() {
            self.release_egl_surface(&mut popup.egl_surface);
            let closed_id = popup.id.clone();
            drop(popup);
            self.runtime.unmount_tree(&format!("popup_{}", closed_id));
            if closed_id.eq_ignore_ascii_case("lock") || closed_id.eq_ignore_ascii_case("lockscreen") {
                let _ = zenith_services::HyprlandService::dispatch("submap", "reset");
            }
            info!("Destroyed popup immediately: {}", closed_id);
        }
    }

    /// Guarda a busca do Launcher aberto (antes de outro overlay zerá-la).
    pub(crate) fn remember_launcher_query(&mut self) {
        if self.popup.as_ref().is_some_and(|p| p.id.eq_ignore_ascii_case("launcher") && !p.closing) {
            self.launcher_last_query = self.runtime.get_search_query();
        }
    }

    /// Popup transitório (`auto_close_ms`) com o ponteiro em cima: o prazo recomeça do zero, então
    /// o Toast/OSD não fecha enquanto é lido e fecha `auto_close_ms` depois que o ponteiro sai.
    pub fn hold_popup_deadline_while_hovered(&mut self) -> bool {
        let Some(popup) = self.popup.as_ref() else { return false };
        let hovered = self.pointer_surface.as_ref() == Some(popup.surface.wl_surface());
        let auto_close_ms = popup.root_ui.window_meta().and_then(|m| m.auto_close_ms);
        match held_popup_deadline(self.popup_deadline, hovered, auto_close_ms, std::time::Instant::now()) {
            Some(d) => {
                self.popup_deadline = Some(d);
                true
            }
            None => false,
        }
    }

    /// Closes the currently active popup window with smooth spring exit physics
    /// (or immediately when `is_reduced_motion()` is active).
    pub fn close_popup(&mut self) {
        if self.is_reduced_motion() {
            self.destroy_popup_immediately();
            return;
        }
        self.remember_launcher_query();
        self.popup_deadline = None;
        if let Some(ref mut popup) = self.popup {
            if popup.id.eq_ignore_ascii_case("lock") || popup.id.eq_ignore_ascii_case("lockscreen") {
                let _ = zenith_services::HyprlandService::dispatch("submap", "reset");
            }
            if popup.closing {
                return;
            }
            popup.closing = true;
            Self::configure_exit_spring(&mut popup.spring);
            popup.surface.wl_surface().frame(&self.qh, popup.surface.wl_surface().clone());
            let _ = self.draw_popup();
        }
    }

    /// Toggles a popup window by id (routing `OSD`/`Toast` to `self.osd`, `DesktopCanvas` to `self.desktop`,
    /// and resolving `*Popup`/`*Menu` aliases).
    pub fn toggle_popup(&mut self, raw_id: &str) {
        if raw_id.eq_ignore_ascii_case("dock") {
            if self.dock.is_some() {
                self.destroy_dock();
            } else {
                let _ = self.open_dock();
            }
            return;
        }

        if Self::is_osd_overlay(raw_id) {
            let canonical = zenith_core::paths::resolve_overlay_canonical_id(raw_id);
            let reduced_motion = self.is_reduced_motion();
            if let Some(ref mut osd) = self.osd {
                if osd.id.eq_ignore_ascii_case(&canonical) {
                    if osd.closing {
                        osd.closing = false;
                        if let Some(ref mut anim) = osd.spring {
                            anim.target = 1.0;
                            if reduced_motion {
                                anim.reset(1.0);
                            }
                        }
                        let auto_close = osd.root_ui.window_meta().and_then(|m| m.auto_close_ms).unwrap_or(2500);
                        self.osd_deadline = Some(std::time::Instant::now() + std::time::Duration::from_millis(auto_close as u64));
                        osd.surface.wl_surface().frame(&self.qh, osd.surface.wl_surface().clone());
                        let _ = self.draw_osd();
                    } else {
                        self.close_osd();
                    }
                    return;
                }
            }
            if let Err(e) = self.open_osd(&canonical) {
                error!("Failed to open OSD '{}': {}", canonical, e);
            }
            return;
        }

        if Self::is_desktop_overlay(raw_id) {
            self.toggle_desktop(raw_id);
            return;
        }

        let canonical = zenith_core::paths::resolve_overlay_canonical_id(raw_id);
        let id = canonical.as_str();
        if self.desktop.as_ref().is_some_and(|d| d.id.eq_ignore_ascii_case(id)) {
            self.toggle_desktop(id);
            return;
        }

        let reduced_motion = self.is_reduced_motion();
        if let Some(ref mut popup) = self.popup {
            if popup.id.eq_ignore_ascii_case(id) {
                if popup.closing {
                    popup.closing = false;
                    if let Some(ref mut anim) = popup.spring {
                        anim.target = 1.0;
                        if reduced_motion {
                            anim.reset(1.0);
                        }
                    }
                    popup.surface.wl_surface().frame(&self.qh, popup.surface.wl_surface().clone());
                    let _ = self.draw_popup();
                } else {
                    self.close_popup();
                }
                return;
            }
        }
        if let Err(e) = self.open_popup(id) {
            error!("Failed to open popup '{}': {}", id, e);
        }
    }
}
