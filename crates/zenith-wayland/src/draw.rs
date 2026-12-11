//! Pipeline de desenho: redraw, SHM/GPU, barra, popup, OSD, damage e subsuperfícies.

use super::*;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum PopupDrawAction {
    None,
    DrawOnly,
    ReloadAndDraw,
}

struct PreparedOverlayFrame {
    damage: Option<(i32, i32, i32, i32)>,
    is_animating: bool,
}

impl WaylandApp {
    /// Decide a próxima ação de desenho/reload para o popup levando em conta `frame_callback_pending`
    /// e preservando `popup_needs_reload` quando um redesenho puramente visual ocorre no meio de um frame.
    pub(crate) fn plan_popup_redraw(
        configured: bool,
        closing: bool,
        frame_callback_pending: &mut bool,
        needs_redraw_popup: &mut bool,
        popup_needs_reload: &mut bool,
        want_reload: bool,
    ) -> PopupDrawAction {
        if !configured {
            return PopupDrawAction::None;
        }
        if *frame_callback_pending {
            *needs_redraw_popup = true;
            if want_reload {
                *popup_needs_reload = true;
            }
            return PopupDrawAction::None;
        }
        *frame_callback_pending = true;
        let should_reload = (want_reload || *popup_needs_reload) && !closing;
        *needs_redraw_popup = false;
        *popup_needs_reload = false;
        if should_reload {
            PopupDrawAction::ReloadAndDraw
        } else {
            PopupDrawAction::DrawOnly
        }
    }

    /// Decide no callback `frame()` se o popup precisa recarregar Luau ou apenas redesenhar.
    pub(crate) fn plan_popup_frame_callback(
        should_draw: bool,
        closing: bool,
        needs_redraw_popup: &mut bool,
        popup_needs_reload: &mut bool,
    ) -> PopupDrawAction {
        if !should_draw {
            return PopupDrawAction::None;
        }
        let should_reload = *popup_needs_reload && !closing;
        *needs_redraw_popup = false;
        *popup_needs_reload = false;
        if should_reload {
            PopupDrawAction::ReloadAndDraw
        } else {
            PopupDrawAction::DrawOnly
        }
    }

    pub(crate) fn apply_active_tooltip(
        tooltip_hover: Option<((TooltipSurface, usize), std::time::Instant)>,
        surface: TooltipSurface,
        boxes: &mut [zenith_layout::ComputedBox],
    ) {
        if let Some(((surf, idx), start)) = tooltip_hover {
            if surf == surface && start.elapsed() >= std::time::Duration::from_millis(400) {
                if let Some(b) = boxes.get_mut(idx) {
                    if b.tooltip.is_some() {
                        b.tooltip_active = true;
                    }
                }
            }
        }
    }

    /// Solicita apenas redesenho visual do popup aberto (`draw_popup`), sem reavaliar Luau (`reload_popup`).
    pub fn request_redraw_popup_only(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if self.should_pause_animations() {
            return Ok(());
        }
        let action = match self.popup.as_mut() {
            Some(popup) => Self::plan_popup_redraw(
                popup.configured,
                popup.closing,
                &mut popup.frame_callback_pending,
                &mut self.needs_redraw_popup,
                &mut self.popup_needs_reload,
                false,
            ),
            None => PopupDrawAction::None,
        };
        match action {
            PopupDrawAction::ReloadAndDraw => {
                if let Some(id) = self.popup.as_ref().map(|p| p.id.clone()) {
                    let _ = self.reload_popup(&id);
                }
            }
            PopupDrawAction::DrawOnly => {
                let _ = self.draw_popup();
            }
            PopupDrawAction::None => {}
        }
        Ok(())
    }

    pub(crate) fn request_redraw_osd_only(&mut self) {
        if self.should_pause_animations() {
            return;
        }
        if let Some(ref mut osd) = self.osd {
            if osd.configured {
                if !osd.frame_callback_pending {
                    osd.frame_callback_pending = true;
                    let _ = self.draw_osd();
                } else {
                    self.needs_redraw_osd = true;
                }
            }
        }
    }

    pub(crate) fn request_redraw_desktop_only(&mut self) {
        if self.should_pause_animations() {
            return;
        }
        if let Some(ref mut desktop) = self.desktop {
            if desktop.configured {
                if !desktop.frame_callback_pending {
                    desktop.frame_callback_pending = true;
                    let _ = self.draw_desktop();
                } else {
                    self.needs_redraw_desktop = true;
                }
            }
        }
    }

    pub(crate) fn request_redraw_dock_only(&mut self) {
        if self.should_pause_animations() {
            return;
        }
        if let Some(ref mut dock) = self.dock {
            if dock.configured {
                if !dock.frame_callback_pending {
                    dock.frame_callback_pending = true;
                    let _ = self.draw_dock();
                } else {
                    self.needs_redraw_dock = true;
                }
            }
        }
    }

    pub(crate) fn request_redraw_bars_only(&mut self) {
        if self.should_pause_animations() {
            return;
        }
        if self.bars.iter().any(|b| b.frame_callback_pending) {
            self.needs_redraw_bars = true;
        } else if self.bars.iter().any(|b| b.configured) {
            for bar in &mut self.bars {
                bar.frame_callback_pending = bar.configured;
            }
            let _ = self.draw();
        }
    }

    pub fn request_redraw(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if self.should_pause_animations() {
            return Ok(());
        }

        if self.session_lock.locked {
            let mut need_draw = false;
            for surf in &mut self.session_lock.surfaces {
                if !surf.frame_callback_pending {
                    surf.frame_callback_pending = true;
                    need_draw = true;
                }
            }
            if need_draw {
                let _ = self.draw_lock_surfaces();
            }
            return Ok(());
        }

        let mut bars_need_draw = false;
        for bar in &mut self.bars {
            if !bar.configured {
                bar.frame_callback_pending = false;
                continue;
            }
            if !bar.frame_callback_pending {
                bar.frame_callback_pending = true;
                bars_need_draw = true;
            } else {
                self.needs_redraw_bars = true;
            }
        }
        if bars_need_draw {
            self.runtime.mark_tree_dirty("bar");
            self.needs_redraw_bars = false;
            let redrawn = self.update_bar_visibility().unwrap_or(false);
            if !redrawn {
                let _ = self.draw();
            }
        }

        let popup_action = match self.popup.as_mut() {
            Some(popup) => Self::plan_popup_redraw(
                popup.configured,
                popup.closing,
                &mut popup.frame_callback_pending,
                &mut self.needs_redraw_popup,
                &mut self.popup_needs_reload,
                true,
            ),
            None => PopupDrawAction::None,
        };
        match popup_action {
            PopupDrawAction::ReloadAndDraw => {
                if let Some(id) = self.popup.as_ref().map(|p| p.id.clone()) {
                    let _ = self.reload_popup(&id);
                }
            }
            PopupDrawAction::DrawOnly => {
                let _ = self.draw_popup();
            }
            PopupDrawAction::None => {}
        }

        if let Some(ref mut osd) = self.osd {
            if osd.configured {
                if !osd.frame_callback_pending {
                    osd.frame_callback_pending = true;
                    self.needs_redraw_osd = false;
                    if !osd.closing {
                        let _ = self.reload_osd();
                    } else {
                        let _ = self.draw_osd();
                    }
                } else {
                    self.needs_redraw_osd = true;
                }
            }
        }

        if let Some(ref mut desktop) = self.desktop {
            if desktop.configured {
                if !desktop.frame_callback_pending {
                    desktop.frame_callback_pending = true;
                    self.needs_redraw_desktop = false;
                    if !desktop.closing {
                        let _ = self.reload_desktop();
                    } else {
                        let _ = self.draw_desktop();
                    }
                } else {
                    self.needs_redraw_desktop = true;
                }
            }
        }

        if let Some(ref mut dock) = self.dock {
            if dock.configured {
                if !dock.frame_callback_pending {
                    dock.frame_callback_pending = true;
                    self.needs_redraw_dock = false;
                    let _ = self.update_dock_visibility();
                    let _ = self.draw_dock();
                } else {
                    self.needs_redraw_dock = true;
                }
            }
        }

        Ok(())
    }

    /// Forces an immediate synchronous redraw of bars, popup and dock (bypassing VSync frame callbacks).
    pub fn redraw_now(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if self.should_pause_animations() {
            return Ok(());
        }
        let _ = self.update_bar_visibility();
        self.draw()?;
        if let Some(ref p) = self.popup {
            let id = p.id.clone();
            let _ = self.reload_popup(&id);
            let _ = self.draw_popup();
        }
        if self.osd.is_some() {
            let _ = self.reload_osd();
            let _ = self.draw_osd();
        }
        if self.desktop.is_some() {
            let _ = self.reload_desktop();
            let _ = self.draw_desktop();
        }
        if self.dock.is_some() {
            let _ = self.update_dock_visibility();
            if !self.dock_hidden {
                let _ = self.reload_dock();
            }
        }
        self.needs_redraw_bars = false;
        self.needs_redraw_popup = false;
        self.popup_needs_reload = false;
        self.needs_redraw_osd = false;
        self.needs_redraw_desktop = false;
        self.needs_redraw_dock = false;
        Ok(())
    }

    /// Unified rendering pipeline for all Wayland surfaces (Bars, Dock, Popups, Lockscreen).
    /// Enforces correct EGL make_current ordering before buffer age query, and swizzles
    /// RGBA to Little-Endian Argb8888 (BGRA) for SHM fallback.
    #[allow(clippy::too_many_arguments)]
    pub fn render_surface_pipeline_helper(
        egl_context: &Option<std::sync::Arc<crate::egl::EglContext>>,
        gles_renderer: &mut Option<crate::render::gles::GlesRenderer>,
        font_system: &mut cosmic_text::FontSystem,
        swash_cache: &mut cosmic_text::SwashCache,
        pool: &mut smithay_client_toolkit::shm::slot::SlotPool,
        qh: &QueueHandle<WaylandApp>,
        wl_surface: &wl_surface::WlSurface,
        egl_surface: &mut Option<crate::egl::EglSurface>,
        damage_ring: &mut crate::render::damage::DamageRing<4>,
        canvas_cache: &mut Vec<u8>,
        render_boxes: &[zenith_layout::ComputedBox],
        damage: Option<(i32, i32, i32, i32)>,
        scale_factor: f32,
        width: u32,
        height: u32,
        scale_or_spring: f32,
        attach_frame_callback: bool,
    ) -> Result<(), Box<dyn std::error::Error>> {
        let phys_w = ((width as f32) * scale_factor).round().max(1.0) as u32;
        let phys_h = ((height as f32) * scale_factor).round().max(1.0) as u32;

        if let Some(ref egl_ctx) = egl_context {
            if let Some(ref mut egl_surf) = egl_surface {
                if egl_surf.width() != phys_w || egl_surf.height() != phys_h {
                    egl_surf.resize(phys_w, phys_h);
                    damage_ring.reset();
                }
            } else if let Ok(egl_surf) = egl_ctx.create_surface(wl_surface, phys_w, phys_h) {
                *egl_surface = Some(egl_surf);
                damage_ring.reset();
            }
        }

        let p_damage = damage.map(|(dx, dy, dw, dh)| {
            let p_dx = ((dx as f32) * scale_factor).round() as i32;
            let p_dy = ((dy as f32) * scale_factor).round() as i32;
            let p_dw = ((dw as f32) * scale_factor).round() as i32;
            let p_dh = ((dh as f32) * scale_factor).round() as i32;
            crate::render::DamageRect::new(p_dx, p_dy, p_dw, p_dh)
        });

        let mut drawn_egl = false;
        let mut dmg_rect = None;
        let mut p_dx = 0;
        let mut p_dy = 0;
        let mut p_dw = phys_w as i32;
        let mut p_dh = phys_h as i32;

        if let (Some(ref egl_ctx), Some(ref mut gles_rend)) = (egl_context, gles_renderer) {
            if let Some(ref egl_surf) = egl_surface {
                // Critical: egl_ctx.make_current MUST be called BEFORE querying EGL_BUFFER_AGE_EXT
                if egl_ctx.make_current(egl_surf).is_ok() {
                    let buffer_age = egl_surf.query_buffer_age();
                    let calculated_dmg = damage_ring.rotate_damage_with_age(p_damage, buffer_age, phys_w as i32, phys_h as i32);
                    dmg_rect = calculated_dmg;
                    let (dx, dy, dw, dh) = calculated_dmg
                        .map(|r| (r.x, r.y, r.width, r.height))
                        .unwrap_or((0, 0, phys_w as i32, phys_h as i32));
                    p_dx = dx;
                    p_dy = dy;
                    p_dw = dw;
                    p_dh = dh;

                    if gles_rend.render_boxes(
                        render_boxes,
                        phys_w,
                        phys_h,
                        scale_or_spring,
                        font_system,
                        swash_cache,
                        calculated_dmg,
                        scale_factor,
                    ).is_ok() {
                        let _ = egl_surf.swap_buffers_with_damage(calculated_dmg);
                        if attach_frame_callback {
                            wl_surface.frame(qh, wl_surface.clone());
                        }
                        wl_surface.damage_buffer(p_dx, p_dy, p_dw, p_dh);
                        wl_surface.commit();
                        drawn_egl = true;
                    }
                }
            }
        }

        if !drawn_egl {
            if dmg_rect.is_none() {
                dmg_rect = damage_ring.rotate_damage_with_age(p_damage, None, phys_w as i32, phys_h as i32);
                let (dx, dy, dw, dh) = dmg_rect
                    .map(|r| (r.x, r.y, r.width, r.height))
                    .unwrap_or((0, 0, phys_w as i32, phys_h as i32));
                p_dx = dx;
                p_dy = dy;
                p_dw = dw;
                p_dh = dh;
            }

            let shm_target_len = (phys_w * phys_h * 4) as usize;
            let shm_stride = phys_w * 4;
            if canvas_cache.len() != shm_target_len {
                *canvas_cache = vec![0u8; shm_target_len];
            } else if damage.is_some() {
                let cx1 = p_dx.max(0) as usize;
                let cy1 = p_dy.max(0) as usize;
                let cx2 = (p_dx + p_dw).max(0).min(phys_w as i32) as usize;
                let cy2 = (p_dy + p_dh).max(0).min(phys_h as i32) as usize;
                for row_y in cy1..cy2 {
                    let row_start = (row_y * phys_w as usize + cx1) * 4;
                    let row_end = (row_y * phys_w as usize + cx2) * 4;
                    if row_end <= canvas_cache.len() {
                        canvas_cache[row_start..row_end].fill(0);
                    }
                }
            } else {
                canvas_cache.fill(0);
            }

            Self::render_boxes_to_canvas(
                canvas_cache,
                render_boxes,
                phys_w,
                phys_h,
                scale_or_spring,
                font_system,
                swash_cache,
                dmg_rect,
                scale_factor,
            )?;

            let (buffer, canvas) = pool.create_buffer(
                phys_w as i32,
                phys_h as i32,
                shm_stride as i32,
                wl_shm::Format::Argb8888,
            )?;

            copy_rgba_to_argb8888_rect(
                canvas,
                canvas_cache,
                phys_w as usize,
                phys_h as usize,
                p_dx.max(0) as usize,
                p_dy.max(0) as usize,
                p_dw.max(0) as usize,
                p_dh.max(0) as usize,
            );

            buffer.attach_to(wl_surface)?;
            if attach_frame_callback {
                wl_surface.frame(qh, wl_surface.clone());
            }
            wl_surface.damage_buffer(p_dx, p_dy, p_dw, p_dh);
            wl_surface.commit();
        }

        Ok(())
    }

    #[allow(clippy::too_many_arguments)]
    pub fn render_surface_pipeline(
        &mut self,
        wl_surface: &wl_surface::WlSurface,
        egl_surface: &mut Option<crate::egl::EglSurface>,
        damage_ring: &mut crate::render::damage::DamageRing<4>,
        canvas_cache: &mut Vec<u8>,
        render_boxes: &[zenith_layout::ComputedBox],
        damage: Option<(i32, i32, i32, i32)>,
        scale_factor: f32,
        width: u32,
        height: u32,
        scale_or_spring: f32,
        attach_frame_callback: bool,
    ) -> Result<(), Box<dyn std::error::Error>> {
        Self::render_surface_pipeline_helper(
            &self.egl_context,
            &mut self.gles_renderer,
            &mut self.font_system,
            &mut self.swash_cache,
            &mut self.pool,
            &self.qh,
            wl_surface,
            egl_surface,
            damage_ring,
            canvas_cache,
            render_boxes,
            damage,
            scale_factor,
            width,
            height,
            scale_or_spring,
            attach_frame_callback,
        )
    }

    /// Draw the computed Luau layout into the SHM or EGL buffer for all active bar outputs.
    pub fn draw(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if self.monitor_manager.should_pause_rendering() {
            return Ok(());
        }
        let is_hidden = self.bar_hidden;
        let is_bottom = self.get_bar_anchor().contains(Anchor::BOTTOM);
        let hover_surface = self.pointer_surface.clone();
        let hover_pos = (self.pointer_pos.0 as f32, self.pointer_pos.1 as f32);
        let mut bars_animating = false;
        let tooltip_hover = self.tooltip_hover;
        let reduced_motion = self.is_reduced_motion();
        for (bar_idx, bar) in self.bars.iter_mut().enumerate() {
            if !bar.configured {
                bar.frame_callback_pending = false;
                continue;
            }

            let width = bar.width.max(1);
            let height = bar.height.max(1);

            if is_hidden {
                let line_w = (width as f32 * 0.25).clamp(80.0, 300.0);
                let line_h = 2.0f32;
                let line_x = (width as f32 - line_w) * 0.5;
                let line_y = if is_bottom { height as f32 - line_h } else { 0.0 };
                bar.scratch_boxes.clear();
                bar.scratch_boxes.push(zenith_layout::ComputedBox {
                    x: line_x,
                    y: line_y,
                    width: line_w,
                    height: line_h,
                    background_color: zenith_layout::Color::rgba(130, 170, 255, 100),
                    border_radius: 1.0,
                    ..Default::default()
                });
                if bar.computed_boxes == bar.scratch_boxes {
                    bar.frame_callback_pending = false;
                    continue;
                }
                std::mem::swap(&mut bar.computed_boxes, &mut bar.scratch_boxes);

                let scale_factor = bar.scale_tracker.as_ref().map(|t| t.scale_factor).unwrap_or(1.0);
                if let Some(ref tracker) = bar.scale_tracker {
                    tracker.apply_destination(width as i32, height as i32);
                }
                let wl_surf = bar.surface.wl_surface().clone();
                let egl_surf = &mut bar.egl_surface;
                let damage_ring = &mut bar.damage_ring;
                let canvas_cache = &mut bar.canvas_cache;
                let attach_frame = bar.frame_callback_pending;

                Self::render_surface_pipeline_helper(
                    &self.egl_context,
                    &mut self.gles_renderer,
                    &mut self.font_system,
                    &mut self.swash_cache,
                    &mut self.pool,
                    &self.qh,
                    &wl_surf,
                    egl_surf,
                    damage_ring,
                    canvas_cache,
                    &bar.computed_boxes,
                    Some((0, 0, width as i32, height as i32)),
                    scale_factor,
                    width,
                    height,
                    1.0,
                    attach_frame,
                )?;
                continue;
            }

            if let Some(m) = self.monitor_manager.monitors.get(&bar.output_name) {
                if !m.dpms_awake {
                    bar.frame_callback_pending = false;
                    continue;
                }
            }

            // Contextualize output and resolution geometry for responsive layout
            let (screen_w, screen_h) = if let Some(m) = self.monitor_manager.monitors.get(&bar.output_name) {
                (m.logical_size.0.max(1), m.logical_size.1.max(1))
            } else {
                (self.screen_width.max(1), self.screen_height.max(1))
            };
            self.runtime.set_current_output_geometry(&bar.output_name, screen_w, screen_h);

            // Compute Taffy layout on the Luau tree by reference without cloning
            let computed = self.runtime.reactive.with_tree(&bar.tree_id, |root_ui| {
                bar.layout_engine.compute_into(
                    root_ui,
                    width as f32,
                    height as f32,
                    &mut bar.scratch_boxes,
                    Some(&mut self.font_system),
                );
            });
            if computed.is_none() {
                bar.layout_engine.compute_into(
                    &self.root_ui,
                    width as f32,
                    height as f32,
                    &mut bar.scratch_boxes,
                    Some(&mut self.font_system),
                );
            }
            let pointer = (hover_surface.as_ref() == Some(bar.surface.wl_surface())).then_some(hover_pos);
            let now = std::time::Instant::now();
            let hover_animating = zenith_layout::apply_hover_with_reduced_motion(&mut bar.scratch_boxes, pointer, &mut bar.hover_anims, now, reduced_motion);
            zenith_layout::apply_pressed(&mut bar.scratch_boxes, pointer, self.pointer_pressed);
            let layout_animating = zenith_layout::apply_layout_animations_with_reduced_motion(&mut bar.scratch_boxes, &mut bar.layout_anims, now, reduced_motion) || hover_animating;
            Self::apply_active_tooltip(tooltip_hover, TooltipSurface::Bar(bar_idx), &mut bar.scratch_boxes);
            bars_animating |= layout_animating;
            let damage = if layout_animating {
                Some((0, 0, width as i32, height as i32))
            } else {
                Self::compute_damage_rect(&bar.computed_boxes, &bar.scratch_boxes, width, height)
            };

            // Frame-skip optimization: if nothing changed in the computed boxes, avoid redrawing and committing!
            if damage.is_none() && !bar.computed_boxes.is_empty() {
                bar.frame_callback_pending = false;
                continue;
            }

            std::mem::swap(&mut bar.computed_boxes, &mut bar.scratch_boxes);

            let scale_factor = bar.scale_tracker.as_ref().map(|t| t.scale_factor).unwrap_or(1.0);
            if let Some(ref tracker) = bar.scale_tracker {
                tracker.apply_destination(width as i32, height as i32);
            }

            let wl_surf = bar.surface.wl_surface().clone();
            let egl_surf = &mut bar.egl_surface;
            let damage_ring = &mut bar.damage_ring;
            let canvas_cache = &mut bar.canvas_cache;
            if layout_animating {
                bar.frame_callback_pending = true;
            }
            let attach_frame = bar.frame_callback_pending;

            Self::render_surface_pipeline_helper(
                &self.egl_context,
                &mut self.gles_renderer,
                &mut self.font_system,
                &mut self.swash_cache,
                &mut self.pool,
                &self.qh,
                &wl_surf,
                egl_surf,
                damage_ring,
                canvas_cache,
                &bar.computed_boxes,
                damage,
                scale_factor,
                width,
                height,
                1.0,
                attach_frame,
            )?;
        }

        self.runtime.mark_tree_clean("bar");
        // Mola de layout em curso: o próximo frame callback redesenha
        if bars_animating {
            self.needs_redraw_bars = true;
        }
        Ok(())
    }

    #[inline]
    fn resolve_overlay_spring(win: &mut PopupWindow, reduced_motion: bool) -> (f32, bool) {
        if let Some(ref mut s) = win.spring {
            if reduced_motion && !s.is_settled() {
                s.reset(s.target);
            }
            (s.current, !s.is_settled())
        } else {
            (1.0, false)
        }
    }

    #[allow(clippy::too_many_arguments)]
    fn prepare_overlay_frame(
        win: &mut PopupWindow,
        surface_kind: TooltipSurface,
        font_system: &mut cosmic_text::FontSystem,
        pointer: Option<(f32, f32)>,
        pointer_pressed: bool,
        tooltip_hover: Option<((TooltipSurface, usize), std::time::Instant)>,
        focus_ring_color: Option<zenith_layout::Color>,
        is_spring_animating: bool,
        is_scroll_animating: bool,
        reduced_motion: bool,
    ) -> Option<PreparedOverlayFrame> {
        let width = win.width.max(1);
        let height = win.height.max(1);

        if is_spring_animating && !is_scroll_animating && !win.computed_boxes.is_empty() {
            return Some(PreparedOverlayFrame {
                damage: Some((0, 0, width as i32, height as i32)),
                is_animating: true,
            });
        }

        let s = win.ui_scale.max(0.1);
        win.layout_engine.compute_into(
            &win.root_ui,
            width as f32 / s,
            height as f32 / s,
            &mut win.scratch_boxes,
            Some(font_system),
        );
        zenith_layout::scale_boxes(&mut win.scratch_boxes, s);

        let now = std::time::Instant::now();
        let transition_secs = zenith_layout::transition_secs(reduced_motion);
        let settled = now - std::time::Duration::from_secs_f32(transition_secs);
        for b in win.scratch_boxes.iter() {
            if let Some((ord, key, _)) = b.transition {
                match win.transitions.get(&ord) {
                    Some((k, _)) if *k == key => {}
                    _ => {
                        win.transitions.insert(
                            ord,
                            (key, if win.transitions_primed && !reduced_motion { now } else { settled }),
                        );
                    }
                }
            }
        }
        win.transitions_primed = true;
        let transitions = &win.transitions;
        zenith_layout::apply_transitions_with_reduced_motion(&mut win.scratch_boxes, reduced_motion, |ord, key| {
            match transitions.get(&ord) {
                Some((k, start)) if *k == key => {
                    zenith_layout::effective_spring_progress(start.elapsed().as_secs_f32(), reduced_motion)
                }
                _ => 1.0,
            }
        });
        let mut transition_animating = !reduced_motion
            && win
                .transitions
                .values()
                .any(|(_, start)| start.elapsed().as_secs_f32() < transition_secs);

        if let Some(ring) = focus_ring_color {
            let focus = win
                .focus_box
                .filter(|i| win.scratch_boxes.get(*i).is_some_and(zenith_layout::is_focusable));
            win.focus_box = focus;
            zenith_layout::apply_focus(&mut win.scratch_boxes, focus, ring);
            if let Some(ref d) = win.drag {
                if d.active {
                    if let Some(b) = win.scratch_boxes.get_mut(d.source) {
                        b.opacity *= 0.45;
                    }
                }
            }
        }

        let hover_animating = zenith_layout::apply_hover_with_reduced_motion(
            &mut win.scratch_boxes,
            pointer,
            &mut win.hover_anims,
            now,
            reduced_motion,
        );
        zenith_layout::apply_pressed(&mut win.scratch_boxes, pointer, pointer_pressed);
        transition_animating |= hover_animating
            | zenith_layout::apply_layout_animations_with_reduced_motion(
                &mut win.scratch_boxes,
                &mut win.layout_anims,
                now,
                reduced_motion,
            );
        Self::apply_active_tooltip(tooltip_hover, surface_kind, &mut win.scratch_boxes);
        let is_animating = is_spring_animating || is_scroll_animating || transition_animating;
        let damage = if is_animating {
            Some((0, 0, width as i32, height as i32))
        } else {
            Self::compute_damage_rect(&win.computed_boxes, &win.scratch_boxes, width, height)
        };
        if !is_animating && damage.is_none() && !win.computed_boxes.is_empty() {
            win.frame_callback_pending = false;
            return None;
        }
        std::mem::swap(&mut win.computed_boxes, &mut win.scratch_boxes);
        Some(PreparedOverlayFrame { damage, is_animating })
    }

    /// Draw the computed Luau layout for the open popup into the SHM or EGL buffer.
    pub fn draw_popup(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if self.monitor_manager.should_pause_rendering() {
            return Ok(());
        }
        let reduced_motion = self.is_reduced_motion();
        if reduced_motion && self.popup.as_ref().is_some_and(|p| p.closing) {
            self.destroy_popup_immediately();
            return Ok(());
        }
        let ring = self
            .runtime
            .storage
            .get("ephemeral:theme.focus")
            .and_then(|v| v.as_str().map(LuauRuntime::parse_color_str))
            .unwrap_or(zenith_layout::Color::rgb(137, 180, 250));
        let pointer_surf = self.pointer_surface.clone();
        let pointer_pos = (self.pointer_pos.0 as f32, self.pointer_pos.1 as f32);
        let pointer_pressed = self.pointer_pressed;
        let tooltip_hover = self.tooltip_hover;
        let is_scroll_animating = !self.gestures_manager.is_scroll_settled();
        let popup = match self.popup.as_mut() {
            Some(p) if p.configured => p,
            Some(p) => {
                p.frame_callback_pending = false;
                return Ok(());
            }
            _ => return Ok(()),
        };

        let width = popup.width.max(1);
        let height = popup.height.max(1);
        let (spring_val, is_spring_animating) = Self::resolve_overlay_spring(popup, reduced_motion);

        if popup.closing && (spring_val <= 0.04 || !is_spring_animating) {
            self.destroy_popup_immediately();
            return Ok(());
        }

        let pointer = (pointer_surf.as_ref() == Some(popup.surface.wl_surface())).then_some(pointer_pos);
        let Some(PreparedOverlayFrame { damage, is_animating }) = Self::prepare_overlay_frame(
            popup,
            TooltipSurface::Popup,
            &mut self.font_system,
            pointer,
            pointer_pressed,
            tooltip_hover,
            Some(ring),
            is_spring_animating,
            is_scroll_animating,
            reduced_motion,
        ) else {
            return Ok(());
        };

        let scale_factor = popup.scale_tracker.as_ref().map(|t| t.scale_factor).unwrap_or(1.0);
        if let Some(ref tracker) = popup.scale_tracker {
            tracker.apply_destination(width as i32, height as i32);
        }

        let wl_surf = popup.surface.wl_surface().clone();
        let egl_surf = &mut popup.egl_surface;
        let damage_ring = &mut popup.damage_ring;
        let canvas_cache = &mut popup.canvas_cache;
        let attach_frame = is_animating || popup.frame_callback_pending;

        Self::render_surface_pipeline_helper(
            &self.egl_context,
            &mut self.gles_renderer,
            &mut self.font_system,
            &mut self.swash_cache,
            &mut self.pool,
            &self.qh,
            &wl_surf,
            egl_surf,
            damage_ring,
            canvas_cache,
            &popup.computed_boxes,
            damage,
            scale_factor,
            width,
            height,
            spring_val,
            attach_frame,
        )?;

        if is_animating {
            popup.frame_callback_pending = true;
        }

        Ok(())
    }

    /// Draw the computed Luau layout for the independent OSD/Toast surface into SHM or EGL buffer.
    pub fn draw_osd(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if self.monitor_manager.should_pause_rendering() {
            return Ok(());
        }
        let reduced_motion = self.is_reduced_motion();
        if reduced_motion && self.osd.as_ref().is_some_and(|o| o.closing) {
            self.destroy_osd_immediately();
            return Ok(());
        }
        let pointer_surf = self.pointer_surface.clone();
        let pointer_pos = (self.pointer_pos.0 as f32, self.pointer_pos.1 as f32);
        let pointer_pressed = self.pointer_pressed;
        let tooltip_hover = self.tooltip_hover;
        let osd = match self.osd.as_mut() {
            Some(o) if o.configured => o,
            Some(o) => {
                o.frame_callback_pending = false;
                return Ok(());
            }
            _ => return Ok(()),
        };

        let width = osd.width.max(1);
        let height = osd.height.max(1);
        let (spring_val, is_spring_animating) = Self::resolve_overlay_spring(osd, reduced_motion);

        if osd.closing && (spring_val <= 0.04 || !is_spring_animating) {
            self.destroy_osd_immediately();
            return Ok(());
        }

        let pointer = (pointer_surf.as_ref() == Some(osd.surface.wl_surface())).then_some(pointer_pos);
        let Some(PreparedOverlayFrame { damage, is_animating }) = Self::prepare_overlay_frame(
            osd,
            TooltipSurface::Osd,
            &mut self.font_system,
            pointer,
            pointer_pressed,
            tooltip_hover,
            None,
            is_spring_animating,
            false,
            reduced_motion,
        ) else {
            return Ok(());
        };

        let scale_factor = osd.scale_tracker.as_ref().map(|t| t.scale_factor).unwrap_or(1.0);
        if let Some(ref tracker) = osd.scale_tracker {
            tracker.apply_destination(width as i32, height as i32);
        }

        let wl_surf = osd.surface.wl_surface().clone();
        let egl_surf = &mut osd.egl_surface;
        let damage_ring = &mut osd.damage_ring;
        let canvas_cache = &mut osd.canvas_cache;
        let attach_frame = is_animating || osd.frame_callback_pending;

        Self::render_surface_pipeline_helper(
            &self.egl_context,
            &mut self.gles_renderer,
            &mut self.font_system,
            &mut self.swash_cache,
            &mut self.pool,
            &self.qh,
            &wl_surf,
            egl_surf,
            damage_ring,
            canvas_cache,
            &osd.computed_boxes,
            damage,
            scale_factor,
            width,
            height,
            spring_val,
            attach_frame,
        )?;

        if is_animating {
            osd.frame_callback_pending = true;
        }

        Ok(())
    }

    /// Draw the computed Luau layout for the persistent desktop surface into SHM or EGL buffer.
    pub fn draw_desktop(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if self.monitor_manager.should_pause_rendering() {
            return Ok(());
        }
        let reduced_motion = self.is_reduced_motion();
        if reduced_motion && self.desktop.as_ref().is_some_and(|d| d.closing) {
            self.destroy_desktop_immediately();
            return Ok(());
        }
        let pointer_surf = self.pointer_surface.clone();
        let pointer_pos = (self.pointer_pos.0 as f32, self.pointer_pos.1 as f32);
        let pointer_pressed = self.pointer_pressed;
        let tooltip_hover = self.tooltip_hover;
        let desktop = match self.desktop.as_mut() {
            Some(d) if d.configured => d,
            Some(d) => {
                d.frame_callback_pending = false;
                return Ok(());
            }
            _ => return Ok(()),
        };

        let width = desktop.width.max(1);
        let height = desktop.height.max(1);
        let (spring_val, is_spring_animating) = Self::resolve_overlay_spring(desktop, reduced_motion);

        if desktop.closing && (spring_val <= 0.04 || !is_spring_animating) {
            self.destroy_desktop_immediately();
            return Ok(());
        }

        let pointer = (pointer_surf.as_ref() == Some(desktop.surface.wl_surface())).then_some(pointer_pos);
        let Some(PreparedOverlayFrame { damage, is_animating }) = Self::prepare_overlay_frame(
            desktop,
            TooltipSurface::Desktop,
            &mut self.font_system,
            pointer,
            pointer_pressed,
            tooltip_hover,
            None,
            is_spring_animating,
            false,
            reduced_motion,
        ) else {
            return Ok(());
        };

        let scale_factor = desktop.scale_tracker.as_ref().map(|t| t.scale_factor).unwrap_or(1.0);
        if let Some(ref tracker) = desktop.scale_tracker {
            tracker.apply_destination(width as i32, height as i32);
        }

        let wl_surf = desktop.surface.wl_surface().clone();
        let egl_surf = &mut desktop.egl_surface;
        let damage_ring = &mut desktop.damage_ring;
        let canvas_cache = &mut desktop.canvas_cache;
        let attach_frame = is_animating || desktop.frame_callback_pending;

        Self::render_surface_pipeline_helper(
            &self.egl_context,
            &mut self.gles_renderer,
            &mut self.font_system,
            &mut self.swash_cache,
            &mut self.pool,
            &self.qh,
            &wl_surf,
            egl_surf,
            damage_ring,
            canvas_cache,
            &desktop.computed_boxes,
            damage,
            scale_factor,
            width,
            height,
            spring_val,
            attach_frame,
        )?;

        if is_animating {
            desktop.frame_callback_pending = true;
        }

        Ok(())
    }

    pub(crate) fn compute_damage_rect(
        old_boxes: &[zenith_layout::ComputedBox],
        new_boxes: &[zenith_layout::ComputedBox],
        width: u32,
        height: u32,
    ) -> Option<(i32, i32, i32, i32)> {
        crate::render::damage::compute_damage_rect(old_boxes, new_boxes, width, height)
            .map(|d| (d.x, d.y, d.width, d.height))
    }

    #[allow(clippy::too_many_arguments)]
    pub(crate) fn render_boxes_to_canvas(
        canvas: &mut [u8],
        boxes: &[zenith_layout::ComputedBox],
        width: u32,
        height: u32,
        spring_val: f32,
        font_system: &mut cosmic_text::FontSystem,
        swash_cache: &mut cosmic_text::SwashCache,
        damage_rect: Option<crate::render::damage::DamageRect>,
        scale_factor: f32,
    ) -> Result<(), Box<dyn std::error::Error>> {
        crate::render::ShmFallbackRenderer::render_boxes(
            canvas,
            boxes,
            width,
            height,
            spring_val,
            font_system,
            swash_cache,
            damage_rect,
            scale_factor,
        )
    }

    /// Creates a Wayland subsurface attached to a parent surface at the given coordinates.
    pub fn create_subsurface(
        &mut self,
        parent: &wl_surface::WlSurface,
        x: i32,
        y: i32,
    ) -> (wayland_client::protocol::wl_subsurface::WlSubsurface, wl_surface::WlSurface) {
        let (subsurface, surface) = self.subcompositor_state.create_subsurface(parent.clone(), &self.qh);
        subsurface.set_position(x, y);
        subsurface.set_desync();
        (subsurface, surface)
    }
}
