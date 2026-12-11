//! Superfície persistente de área de trabalho (`self.desktop` / `DesktopCanvas`): abrir, recarregar, toggle e fechar.

use super::*;

impl WaylandApp {
    /// Returns true if `name` targets the persistent desktop canvas surface (`self.desktop`).
    #[inline]
    pub fn is_desktop_overlay(name: &str) -> bool {
        name.eq_ignore_ascii_case("desktopcanvas") || name.eq_ignore_ascii_case("desktop_canvas")
    }

    /// Resolves the Wayland layer for a desktop surface, defaulting safely to `Layer::Bottom`.
    #[inline]
    pub fn resolve_desktop_layer(layer: Option<&str>) -> Layer {
        match layer.map(|s| s.to_ascii_lowercase()).as_deref() {
            Some("overlay") => Layer::Overlay,
            Some("top") => Layer::Top,
            Some("background") => Layer::Background,
            Some("bottom") | None | Some(_) => Layer::Bottom,
        }
    }

    /// Resolves keyboard interactivity for a desktop surface, defaulting safely to `KeyboardInteractivity::None`.
    #[inline]
    pub fn resolve_desktop_keyboard(keyboard_mode: Option<&str>) -> KeyboardInteractivity {
        match keyboard_mode.map(|s| s.to_ascii_lowercase()).as_deref() {
            Some("exclusive") => KeyboardInteractivity::Exclusive,
            Some("on_demand") | Some("ondemand") => KeyboardInteractivity::OnDemand,
            Some("none") | None | Some(_) => KeyboardInteractivity::None,
        }
    }

    pub(crate) fn desktop_canonical_id(raw_id: &str) -> String {
        if Self::is_desktop_overlay(raw_id) {
            zenith_core::paths::resolve_overlay_canonical_id("DesktopCanvas")
        } else {
            zenith_core::paths::resolve_overlay_canonical_id(raw_id)
        }
    }

    /// Opens or refreshes the persistent desktop overlay in `self.desktop` without touching `self.popup`.
    pub fn open_desktop(&mut self, raw_id: &str) -> Result<(), Box<dyn std::error::Error>> {
        let canonical = Self::desktop_canonical_id(raw_id);
        let id = canonical.as_str();

        if let Some(d) = self.desktop.as_ref().filter(|d| d.id.eq_ignore_ascii_case(id) && !d.closing) {
            let _ = d;
            self.reload_desktop()?;
            return Ok(());
        }

        self.destroy_desktop_immediately();

        let content = self.resolve_overlay_script(id, id)?;
        let mut root_ui = self.runtime.eval_ui_for_tree("desktop", &content)?;

        let (mut width, mut height, mut ui_scale) = Self::compute_popup_surface_size(&root_ui);
        let mut anchor = Anchor::empty();
        let (mut margin_top, mut margin_right, mut margin_bottom, mut margin_left) = (0, 0, 0, 0);
        let mut layer_level = Layer::Bottom;
        let mut kb_mode = KeyboardInteractivity::None;
        let mut exclusive = 0;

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
            layer_level = Self::resolve_desktop_layer(meta.layer.as_deref());
            if let Some(ez) = meta.exclusive_zone {
                exclusive = ez;
            }
            kb_mode = Self::resolve_desktop_keyboard(meta.keyboard_mode.as_deref());
        }

        let is_fullscreen = anchor.contains(Anchor::TOP | Anchor::BOTTOM | Anchor::LEFT | Anchor::RIGHT);
        if is_fullscreen {
            width = self.screen_width.max(1366);
            height = self.screen_height.max(768);
            ui_scale = 1.0;
            self.runtime.set_current_output_geometry("default", width, height);
            root_ui = self.runtime.eval_ui_for_tree("desktop", &content)?;
        }

        let wl_surface = self.compositor_state.create_surface(&self.qh);
        let layer_surface = self.layer_shell.create_layer_surface(
            &self.qh,
            wl_surface,
            layer_level,
            Some(&format!("zenith-desktop-{}", id)),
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

        info!(
            "Created persistent desktop layer surface for '{}' ({}x{}, layer={:?})",
            id, width, height, layer_level
        );

        let spring = if is_fullscreen {
            None
        } else {
            Some(Self::build_entry_spring(self.is_reduced_motion()))
        };

        let scale_tracker = Some(self.fractional_scale_mgr.attach_surface(&self.qh, layer_surface.wl_surface()));

        self.desktop = Some(PopupWindow {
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

    /// Re-evaluates open desktop Luau script in `tree_id = "desktop"` and redraws.
    pub fn reload_desktop(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        let script = match self.desktop.as_ref() {
            Some(d) => d.script.clone(),
            None => return Ok(()),
        };
        let saved_offsets = self
            .desktop
            .as_ref()
            .map(|d| zenith_layout::scroll_offsets(&d.root_ui))
            .unwrap_or_default();
        let mut root_ui = self.runtime.eval_ui_for_tree("desktop", &script)?;
        zenith_layout::restore_scroll_offsets(&mut root_ui, &saved_offsets);
        let is_fullscreen = root_ui
            .window_meta()
            .is_some_and(|m| m.anchor_top && m.anchor_bottom && m.anchor_left && m.anchor_right);
        let (target_w, target_h, new_scale) = if is_fullscreen {
            let cur = self.desktop.as_ref().map(|d| (d.width, d.height)).unwrap_or((0, 0));
            (cur.0, cur.1, 1.0)
        } else {
            Self::compute_popup_surface_size(&root_ui)
        };

        if let Some(ref mut desktop) = self.desktop {
            let scale_changed = (new_scale - desktop.ui_scale).abs() > f32::EPSILON;
            let size_changed = !is_fullscreen && (target_w != desktop.width || target_h != desktop.height);
            if scale_changed || size_changed {
                desktop.ui_scale = new_scale;
                desktop.computed_boxes.clear();
                desktop.damage_ring.reset();
                desktop.surface.set_size(target_w, target_h);
                desktop.surface.commit();
            }
            desktop.root_ui = root_ui;
            if desktop.spring.as_ref().is_some_and(|s| !s.is_settled()) {
                desktop.computed_boxes.clear();
            }
            let _ = self.draw_desktop();
        }
        Ok(())
    }

    /// Immediately destroys the persistent desktop surface without touching `self.popup`.
    pub fn destroy_desktop_immediately(&mut self) {
        if let Some(mut desktop) = self.desktop.take() {
            self.release_egl_surface(&mut desktop.egl_surface);
            let closed_id = desktop.id.clone();
            drop(desktop);
            self.runtime.unmount_tree("desktop");
            info!("Destroyed desktop surface immediately: {}", closed_id);
        }
    }

    /// Closes the persistent desktop surface (immediately when `is_reduced_motion()` is active).
    pub fn close_desktop(&mut self) {
        if self.is_reduced_motion() {
            self.destroy_desktop_immediately();
            return;
        }
        if let Some(ref mut desktop) = self.desktop {
            if desktop.closing {
                return;
            }
            desktop.closing = true;
            Self::configure_exit_spring(&mut desktop.spring);
            desktop.surface.wl_surface().frame(&self.qh, desktop.surface.wl_surface().clone());
            let _ = self.draw_desktop();
        }
    }

    /// Toggles the persistent desktop overlay without affecting `self.popup`.
    pub fn toggle_desktop(&mut self, raw_id: &str) {
        let reduced_motion = self.is_reduced_motion();
        if let Some(ref mut desktop) = self.desktop {
            if desktop.closing {
                desktop.closing = false;
                if let Some(ref mut anim) = desktop.spring {
                    anim.target = 1.0;
                    if reduced_motion {
                        anim.reset(1.0);
                    }
                }
                desktop.surface.wl_surface().frame(&self.qh, desktop.surface.wl_surface().clone());
                let _ = self.draw_desktop();
            } else {
                self.close_desktop();
            }
            return;
        }
        if let Err(e) = self.open_desktop(raw_id) {
            error!("Failed to open desktop overlay '{}': {}", raw_id, e);
        }
    }
}
