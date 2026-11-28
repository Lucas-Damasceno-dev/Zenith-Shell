//! Superfície OSD independente (zenith-osd): abrir, recarregar, prazo e fechamento.

use super::*;

impl WaylandApp {
    /// Returns true if `name` is a non-interactive transient surface routed to `self.osd`.
    #[inline]
    pub fn is_osd_overlay(name: &str) -> bool {
        name.eq_ignore_ascii_case("OSD") || name.eq_ignore_ascii_case("Toast")
    }

    /// Opens or refreshes a transient non-interactive OSD/Toast surface in `self.osd`
    /// without closing, unmounting, or stealing focus from `self.popup`.
    pub fn open_osd(&mut self, raw_id: &str) -> Result<(), Box<dyn std::error::Error>> {
        let canonical = zenith_core::paths::resolve_overlay_canonical_id(raw_id);
        let id = canonical.as_str();
        // OSD aberto por tecla de volume/brilho: o valor mudou fora da shell (wpctl/brightnessctl no
        // bind). Lê o estado real antes de avaliar o Luau para o 1º frame já mostrar o número certo.
        if id.eq_ignore_ascii_case("osd") {
            zenith_services::SystemService::refresh_audio_now();
            zenith_services::BrightnessService::invalidate_cache();
        }

        if let Some(o) = self.osd.as_ref().filter(|o| o.id.eq_ignore_ascii_case(id) && !o.closing) {
            let auto_close = o.root_ui.window_meta().and_then(|m| m.auto_close_ms).unwrap_or(2500);
            self.reload_osd()?;
            self.osd_deadline = Some(std::time::Instant::now() + std::time::Duration::from_millis(auto_close as u64));
            return Ok(());
        }

        self.destroy_osd_immediately();

        let content = self.resolve_overlay_script(id, id)?;
        let root_ui = self.runtime.eval_ui_for_tree("osd", &content)?;

        let mut anchor = Anchor::TOP | Anchor::RIGHT;
        let (mut width, mut height) = (320u32, 84u32);
        let (mut margin_top, mut margin_right, mut margin_bottom, mut margin_left) = (48, 14, 0, 0);
        let mut exclusive = 0;
        let mut auto_close_ms = 2500u32;
        let mut ui_scale = 1.0f32;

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
            if let Some(w) = meta.width { width = w; }
            if let Some(h) = meta.height { height = h; }
            if let Some(ez) = meta.exclusive_zone { exclusive = ez; }
            if let Some(ms) = meta.auto_close_ms { auto_close_ms = ms; }
            ui_scale = meta.ui_scale.unwrap_or(1.0);
        }

        self.osd_deadline = Some(std::time::Instant::now() + std::time::Duration::from_millis(auto_close_ms as u64));

        match &root_ui {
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

        let wl_surface = self.compositor_state.create_surface(&self.qh);
        let layer_surface = self.layer_shell.create_layer_surface(
            &self.qh,
            wl_surface,
            Layer::Overlay,
            Some("zenith-osd"),
            None,
        );

        layer_surface.set_anchor(anchor);
        layer_surface.set_margin(margin_top, margin_right, margin_bottom, margin_left);
        layer_surface.set_size(width, height);
        layer_surface.set_exclusive_zone(exclusive);
        layer_surface.set_keyboard_interactivity(KeyboardInteractivity::None);
        layer_surface.commit();

        layer_surface.wl_surface().frame(&self.qh, layer_surface.wl_surface().clone());
        layer_surface.commit();

        info!("Created independent OSD layer surface for '{}' ({}x{})", id, width, height);

        let mut anim = zenith_core::SpringAnimation::new(0.0, 1.0);
        anim.config.stiffness = 580.0;
        anim.config.damping = 36.0;
        anim.config.precision = 0.005;

        let scale_tracker = Some(self.fractional_scale_mgr.attach_surface(&self.qh, layer_surface.wl_surface()));

        self.osd = Some(PopupWindow {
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
            spring: Some(anim),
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

    /// Re-evaluates open OSD/Toast Luau script in `tree_id = "osd"` and redraws.
    pub fn reload_osd(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        let script = match self.osd.as_ref() {
            Some(o) => o.script.clone(),
            None => return Ok(()),
        };
        let root_ui = self.runtime.eval_ui_for_tree("osd", &script)?;
        let new_scale = root_ui.window_meta().and_then(|m| m.ui_scale).unwrap_or(1.0);
        let new_size = root_ui.window_meta().and_then(|m| Some((m.width?, m.height?)));

        if let Some(ref mut osd) = self.osd {
            if (new_scale - osd.ui_scale).abs() > f32::EPSILON {
                osd.ui_scale = new_scale;
                osd.computed_boxes.clear();
                osd.damage_ring.reset();
                if let Some((w, h)) = new_size {
                    osd.surface.set_size((w as f32 * new_scale).ceil() as u32, (h as f32 * new_scale).ceil() as u32);
                    osd.surface.commit();
                }
            }
            osd.root_ui = root_ui;
            if osd.spring.as_ref().is_some_and(|s| !s.is_settled()) {
                osd.computed_boxes.clear();
            }
            let _ = self.draw_osd();
        }
        Ok(())
    }

    /// Immediately destroys the active OSD/Toast surface without touching `self.popup`.
    pub fn destroy_osd_immediately(&mut self) {
        self.osd_deadline = None;
        if let Some(mut osd) = self.osd.take() {
            self.release_egl_surface(&mut osd.egl_surface);
            let closed_id = osd.id.clone();
            drop(osd);
            self.runtime.unmount_tree("osd");
            info!("Destroyed OSD immediately: {}", closed_id);
        }
    }

    /// Closes the active OSD/Toast surface with smooth spring exit physics.
    pub fn close_osd(&mut self) {
        self.osd_deadline = None;
        if let Some(ref mut osd) = self.osd {
            if osd.closing {
                return;
            }
            osd.closing = true;
            if let Some(ref mut anim) = osd.spring {
                anim.target = 0.0;
                anim.config.stiffness = 700.0;
                anim.config.damping = 40.0;
                anim.config.precision = 0.01;
            } else {
                let mut anim = zenith_core::SpringAnimation::new(1.0, 0.0);
                anim.config.stiffness = 700.0;
                anim.config.damping = 40.0;
                anim.config.precision = 0.01;
                osd.spring = Some(anim);
            }
            osd.surface.wl_surface().frame(&self.qh, osd.surface.wl_surface().clone());
            let _ = self.draw_osd();
        }
    }

    /// Holds OSD/Toast auto-close deadline while hovered by pointer.
    pub fn hold_osd_deadline_while_hovered(&mut self) -> bool {
        let Some(osd) = self.osd.as_ref() else { return false };
        let hovered = self.pointer_surface.as_ref() == Some(osd.surface.wl_surface());
        let auto_close_ms = osd.root_ui.window_meta().and_then(|m| m.auto_close_ms).or(Some(2500));
        match held_popup_deadline(self.osd_deadline, hovered, auto_close_ms, std::time::Instant::now()) {
            Some(d) => {
                self.osd_deadline = Some(d);
                true
            }
            None => false,
        }
    }
}
