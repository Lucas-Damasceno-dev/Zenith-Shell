//! Dock layer-shell: borda, espessura, ampliação, auto-ocultar, abertura e desenho.

use super::*;

impl WaylandApp {
    /// Borda configurada do dock (`dock.position`: bottom | left | right)
    pub fn dock_edge(&self) -> DockEdge {
        DockEdge::parse(self.runtime.storage.get("dock.position").as_ref().and_then(|v| v.as_str()))
    }

    /// Saída do dock (`dock.monitor`): "" = escolha do compositor, "focused" = monitor focado, ou nome
    pub fn dock_target_output(&self) -> Option<String> {
        let mode = self.runtime.storage.get("dock.monitor").and_then(|v| v.as_str().map(str::to_string)).unwrap_or_default();
        match mode.as_str() {
            "" | "auto" => None,
            "focused" => zenith_services::HyprlandService::monitors().into_iter().find(|m| m.focused).map(|m| m.name),
            name => Some(name.to_string()),
        }
    }

    /// Ajusta a espessura do dock na borda dada (campo da superfície + tamanho pedido ao compositor)
    pub(crate) fn set_dock_thickness(dock: &mut PopupWindow, edge: DockEdge, t: u32) {
        if edge.is_vertical() {
            dock.width = t;
        } else {
            dock.height = t;
        }
        let (w, h) = edge.size(t);
        dock.surface.set_size(w, h);
    }

    pub(crate) fn dock_thickness(dock: &PopupWindow, edge: DockEdge) -> u32 {
        if edge.is_vertical() { dock.width } else { dock.height }
    }

    /// Returns the dock auto-hide delay duration from storage or default 350ms, clamped to 0..=3000ms.
    pub fn get_dock_autohide_delay(&self) -> std::time::Duration {
        let ms = self.runtime.storage.get("dock.autohide_delay_ms")
            .and_then(|v| {
                v.as_u64()
                    .or_else(|| v.as_f64().map(|f| f.round() as u64))
                    .or_else(|| v.as_str().and_then(|s| s.parse::<u64>().ok()))
            })
            .unwrap_or(350)
            .clamp(0, 3000);
        std::time::Duration::from_millis(ms)
    }

    /// Parses a hex color string (`#rrggbb` or `#rrggbbaa`) and sets alpha to `target_alpha`.
    /// Returns `None` if the input is malformed or invalid hex.
    pub fn parse_color_with_alpha(hex: &str, target_alpha: u8) -> Option<zenith_layout::Color> {
        let clean = hex.trim().trim_start_matches('#');
        if clean.len() == 6 || clean.len() == 8 {
            let r = u8::from_str_radix(&clean[0..2], 16).ok()?;
            let g = u8::from_str_radix(&clean[2..4], 16).ok()?;
            let b = u8::from_str_radix(&clean[4..6], 16).ok()?;
            if clean.len() == 8 {
                let _ = u8::from_str_radix(&clean[6..8], 16).ok()?;
            }
            Some(zenith_layout::Color::rgba(r, g, b, target_alpha))
        } else {
            None
        }
    }

    /// Returns the dock collapsed indicator color, using primary theme color with alpha 120,
    /// or fallback to rgba(130, 170, 255, 120).
    pub fn get_dock_indicator_color(&self) -> zenith_layout::Color {
        let fallback = zenith_layout::Color::rgba(130, 170, 255, 120);
        let raw = self.runtime.storage.get("ephemeral:theme.primary")
            .or_else(|| self.runtime.storage.get("ephemeral:theme.focus"));
        match raw {
            Some(serde_json::Value::String(ref s)) => {
                Self::parse_color_with_alpha(s, 120).unwrap_or(fallback)
            }
            _ => fallback,
        }
    }

    /// Synchronizes magnification configuration parameters (scale and radius) from storage.
    pub fn sync_dock_magnification(&mut self) {
        let default_config = zenith_core::MagnificationConfig::default();
        let scale = self.runtime.storage.get("dock.magnification_scale")
            .and_then(|v| {
                v.as_f64()
                    .or_else(|| v.as_u64().map(|n| n as f64))
                    .or_else(|| v.as_str().and_then(|s| s.parse::<f64>().ok()))
            })
            .map(|f| f as f32)
            .unwrap_or(default_config.max_scale);

        let radius = self.runtime.storage.get("dock.magnification_radius")
            .and_then(|v| {
                v.as_f64()
                    .or_else(|| v.as_u64().map(|n| n as f64))
                    .or_else(|| v.as_str().and_then(|s| s.parse::<f64>().ok()))
            })
            .map(|f| f as f32)
            .unwrap_or(default_config.influence_radius);

        self.dock_magnification.config.update_clamped(scale, radius);
    }

    /// Evaluates whether any window on the active workspace collides with the bottom dock area.
    pub fn has_dock_window_collision(&self) -> bool {
        let monitors = zenith_services::HyprlandService::monitors();
        let dock_mon = self.dock_placement.0.as_deref();
        let mon = dock_mon
            .and_then(|name| monitors.iter().find(|m| m.name == name))
            .or_else(|| monitors.iter().find(|m| m.focused))
            .or_else(|| monitors.first());
        let (mon_x, mon_y, mon_w, mon_h) = if let Some(m) = mon {
            (m.x, m.y, m.width as i32, m.height as i32)
        } else {
            (0, 0, self.screen_width as i32, self.screen_height as i32)
        };

        let ws = zenith_services::HyprlandService::workspaces_snapshot();
        let active_ws = mon
            .and_then(|m| ws.workspaces.iter().find(|w| (w.monitor == m.name || m.name.is_empty() || m.name == "default") && w.active).map(|w| w.id))
            .unwrap_or(ws.active);
        let clients = zenith_services::HyprlandService::clients_snapshot();

        let dock_h = self.get_dock_height() as i32;
        let gaps = zenith_services::HyprlandService::gaps_out() as i32;
        let edge = self.dock_edge();
        let reach = dock_h + gaps + 16;
        let dock_top = mon_h.saturating_sub(reach);

        for c in clients {
            if c.hidden || c.workspace_id < 0 || c.workspace_name.starts_with("special") {
                continue;
            }
            if c.workspace_id != active_ws {
                continue;
            }
            if c.fullscreen {
                return true;
            }
            let win_top = c.at.1 - mon_y;
            let win_bottom = win_top + c.size.1;
            let win_left = c.at.0 - mon_x;
            let win_right = win_left + c.size.0;
            let overlap_x = win_left < mon_w && win_right > 0;

            if !overlap_x {
                continue;
            }

            // Janelas em modo tile (!c.floating) no workspace ativo sempre ocupam a base quando a dock recolhe
            if !c.floating {
                return true;
            }

            let hits = match edge {
                DockEdge::Bottom => win_bottom >= dock_top && win_top < mon_h,
                DockEdge::Left => win_left < reach && win_bottom > 0 && win_top < mon_h,
                DockEdge::Right => win_right > mon_w - reach && win_bottom > 0 && win_top < mon_h,
            };
            if hits {
                return true;
            }
        }
        false
    }

    /// Pure evaluation function for whether dock should hide given its parameters.
    pub fn eval_should_dock_hide(
        dock_autohide: bool,
        dock_hovered: bool,
        dock_last_leave: Option<std::time::Instant>,
        delay: std::time::Duration,
        now: std::time::Instant,
        mode: &str,
        has_collision: bool,
    ) -> bool {
        if !dock_autohide {
            return false;
        }
        if dock_hovered {
            return false;
        }
        if let Some(leave_time) = dock_last_leave {
            if now.duration_since(leave_time) < delay {
                return false;
            }
        }
        if mode.eq_ignore_ascii_case("always") {
            true
        } else {
            has_collision
        }
    }

    /// Evaluates whether the dock should automatically hide based on overlapping windows or strict mode.
    pub fn should_dock_hide(&self) -> bool {
        let mode = self.runtime.storage.get("dock.autohide_mode")
            .and_then(|v| match v {
                serde_json::Value::String(ref s) => Some(s.clone()),
                _ => None,
            })
            .unwrap_or_else(|| "intellihide".to_string());

        Self::eval_should_dock_hide(
            self.dock_autohide,
            self.dock_hovered,
            self.dock_last_leave,
            self.get_dock_autohide_delay(),
            std::time::Instant::now(),
            &mode,
            self.has_dock_window_collision(),
        )
    }

    /// Updates the dock surface geometry and visibility based on intelligent auto-hide and dynamic window resizing.
    pub fn update_dock_visibility(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        let dock_enabled = self.runtime.storage.get("dock.enabled").and_then(|v| v.as_bool()).unwrap_or(false);
        if !dock_enabled {
            if self.dock.is_some() {
                self.destroy_dock();
            }
            return Ok(());
        } else if self.dock.is_none() {
            return self.open_dock();
        }
        let edge = self.dock_edge();
        if self.dock_placement != (self.dock_target_output(), edge) {
            self.destroy_dock();
            return self.open_dock();
        }

        self.sync_autohide_settings();
        let target_dock_h = self.get_dock_height();
        let should_hide = self.should_dock_hide();
        let autohide = self.dock_autohide;
        let is_hidden = self.dock_hidden;

        if !autohide {
            self.dock_last_leave = None;
            if is_hidden || self.dock.as_ref().is_some_and(|d| Self::dock_thickness(d, edge) != target_dock_h) {
                self.dock_hidden = false;
                if let Some(ref mut dock) = self.dock {
                    Self::set_dock_thickness(dock, edge, target_dock_h);
                    dock.computed_boxes.clear();
                    dock.damage_ring.reset();
                    dock.surface.set_margin(0, 0, 0, 0);
                    dock.surface.set_exclusive_zone(target_dock_h as i32);
                    dock.surface.wl_surface().set_input_region(None);
                    dock.surface.commit();
                }
                self.reload_dock()?;
            }
            return Ok(());
        }

        if should_hide && !is_hidden {
            self.dock_hidden = true;
            if let Some(ref mut dock) = self.dock {
                Self::set_dock_thickness(dock, edge, 16);
                dock.computed_boxes.clear();
                dock.damage_ring.reset();
                dock.surface.set_margin(0, 0, 0, 0);
                dock.surface.set_exclusive_zone(0);

                let region = self.compositor_state.wl_compositor().create_region(&self.qh, ());
                let len = dock.width.max(dock.height).max(self.screen_width).max(self.screen_height).max(1920) as i32;
                let (rx, ry, rw, rh) = edge.reveal_strip(len);
                region.add(rx, ry, rw, rh);
                dock.surface.wl_surface().set_input_region(Some(&region));
                region.destroy();
                dock.surface.commit();
            }
            self.draw_dock()?;
        } else if !should_hide && is_hidden {
            self.dock_hidden = false;
            if let Some(ref mut dock) = self.dock {
                Self::set_dock_thickness(dock, edge, target_dock_h);
                dock.computed_boxes.clear();
                dock.damage_ring.reset();
                dock.surface.set_margin(0, 0, 0, 0);
                // Reserva exclusive_zone dinamicamente para redimensionar as janelas tile ao revelar a dock
                dock.surface.set_exclusive_zone(target_dock_h as i32);
                dock.surface.wl_surface().set_input_region(None);
                dock.surface.commit();
            }
            self.draw_dock()?;
        } else if !should_hide && !is_hidden && self.dock.as_ref().is_some_and(|d| Self::dock_thickness(d, edge) != target_dock_h) {
            if let Some(ref mut dock) = self.dock {
                Self::set_dock_thickness(dock, edge, target_dock_h);
                dock.computed_boxes.clear();
                dock.damage_ring.reset();
                dock.surface.set_margin(0, 0, 0, 0);
                dock.surface.set_exclusive_zone(target_dock_h as i32);
                dock.surface.wl_surface().set_input_region(None);
                dock.surface.commit();
            }
            self.reload_dock()?;
        }

        Ok(())
    }

    /// Opens the persistent dock layer surface.
    pub fn open_dock(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if self.dock.is_some() {
            return Ok(());
        }

        let script_content = zenith_core::paths::find_overlay_script("Dock").and_then(|p| std::fs::read_to_string(p).ok());

        let content = script_content.ok_or("Cannot find Dock.luau overlay script")?;
        let root_ui = self.runtime.eval_ui_for_tree("dock", &content)?;

        self.sync_dock_magnification();
        let thickness = self.get_dock_height();
        let margin_bottom = 0i32;

        let autohide = self.runtime.storage.get("dock.autoHide")
            .and_then(|v| v.as_bool())
            .unwrap_or(true);
        self.dock_autohide = autohide;
        self.dock_hovered = false;
        self.dock_hidden = false;
        self.dock_last_leave = None;

        let edge = self.dock_edge();
        let target = self.dock_target_output();
        let output = target.as_deref().and_then(|name| {
            self.output_state.outputs().find(|o| self.output_state.info(o).and_then(|i| i.name).as_deref() == Some(name))
        });
        // Registra o alvo pedido para evitar loop infinito destroy/open quando a saída ainda não foi anunciada
        self.dock_placement = (target, edge);

        let wl_surface = self.compositor_state.create_surface(&self.qh);
        let layer_surface = self.layer_shell.create_layer_surface(
            &self.qh,
            wl_surface,
            Layer::Top,
            Some("zenith-dock"),
            output.as_ref(),
        );

        layer_surface.set_anchor(edge.anchor());
        layer_surface.set_margin(0, 0, margin_bottom, 0);
        let (width, height) = edge.size(thickness);
        layer_surface.set_size(width, height);
        layer_surface.set_exclusive_zone(thickness as i32);
        layer_surface.set_keyboard_interactivity(KeyboardInteractivity::None);
        layer_surface.commit();

        layer_surface.wl_surface().frame(&self.qh, layer_surface.wl_surface().clone());
        layer_surface.commit();

        info!("Created dock layer surface ({}x{}, autohide={})", width, height, autohide);

        let scale_tracker = Some(self.fractional_scale_mgr.attach_surface(&self.qh, layer_surface.wl_surface()));

        self.dock = Some(PopupWindow {
            id: "dock".to_string(),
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
            spring: None,
            closing: false,
            damage_ring: crate::render::damage::DamageRing::new(),
            frame_callback_pending: false,
            layout_engine: LayoutEngine::new(),
            last_frame_instant: None,
            ui_scale: 1.0,
            focus_box: None,
            transitions: std::collections::HashMap::new(),
            layout_anims: std::collections::HashMap::new(),
            hover_anims: zenith_layout::HoverAnimState::new(),
            transitions_primed: false,
            drag: None,
        });

        let _ = self.update_dock_visibility();

        Ok(())
    }

    /// Renders the persistent dock layer surface into SHM buffer.
    pub fn draw_dock(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if self.monitor_manager.should_pause_rendering() {
            return Ok(());
        }
        let is_hidden = self.dock_hidden;
        // Lidos antes de emprestar `self.dock` (cor do tema e parâmetros da ampliação)
        let indicator_color = self.get_dock_indicator_color();
        let edge = self.dock_edge();
        self.sync_dock_magnification();
        let dock = match self.dock.as_mut() {
            Some(d) if d.configured => d,
            Some(d) => {
                d.frame_callback_pending = false;
                return Ok(());
            }
            _ => return Ok(()),
        };

        let width = dock.width.max(1);
        let height = dock.height.max(1);

        if is_hidden {
            // Traço de 2 px colado à borda da tela, centrado ao longo dela
            let (pill_x, pill_y, pill_w, pill_h) = match edge {
                DockEdge::Bottom => {
                    let len = (width as f32 * 0.18).clamp(80.0, 240.0);
                    ((width as f32 - len) * 0.5, (height as f32 - 2.0).max(0.0), len, 2.0f32)
                }
                DockEdge::Left | DockEdge::Right => {
                    let len = (height as f32 * 0.18).clamp(80.0, 240.0);
                    let x = if edge == DockEdge::Left { 0.0 } else { (width as f32 - 2.0).max(0.0) };
                    (x, (height as f32 - len) * 0.5, 2.0f32, len)
                }
            };
            dock.scratch_boxes.clear();
            dock.scratch_boxes.push(zenith_layout::ComputedBox {
                x: pill_x,
                y: pill_y,
                width: pill_w,
                height: pill_h,
                background_color: indicator_color,
                border_radius: 1.0,
                ..Default::default()
            });
            if dock.computed_boxes == dock.scratch_boxes {
                dock.frame_callback_pending = false;
                return Ok(());
            }
            std::mem::swap(&mut dock.computed_boxes, &mut dock.scratch_boxes);

            let scale_factor = dock.scale_tracker.as_ref().map(|t| t.scale_factor).unwrap_or(1.0);
            if let Some(ref tracker) = dock.scale_tracker {
                tracker.apply_destination(width as i32, height as i32);
            }

            let wl_surf = dock.surface.wl_surface().clone();
            let egl_surf = &mut dock.egl_surface;
            let damage_ring = &mut dock.damage_ring;
            let canvas_cache = &mut dock.canvas_cache;
            let attach_frame = dock.frame_callback_pending;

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
                &dock.computed_boxes,
                Some((0, 0, width as i32, height as i32)),
                scale_factor,
                width,
                height,
                1.0,
                attach_frame,
            )?;

            return Ok(());
        }

        dock.layout_engine.compute_into(
            &dock.root_ui,
            width as f32,
            height as f32,
            &mut dock.scratch_boxes,
            Some(&mut self.font_system),
        );
        let mag_enabled = self.runtime.storage.get("dock.magnification").and_then(|v| v.as_bool()).unwrap_or(true);
        // Dock lateral: a ampliação corre ao longo de y (caixas transpostas durante o cálculo)
        let pointer_x = if self.dock_hovered && mag_enabled {
            Some(if edge.is_vertical() { self.pointer_pos.1 } else { self.pointer_pos.0 } as f32)
        } else {
            None
        };
        let now = std::time::Instant::now();
        let dt = dock.last_frame_instant.map(|prev| (now - prev).as_secs_f32()).unwrap_or(0.016).clamp(0.001, 0.05);
        dock.last_frame_instant = Some(now);

        let pointer = (self.pointer_surface.as_ref() == Some(dock.surface.wl_surface()))
            .then_some((self.pointer_pos.0 as f32, self.pointer_pos.1 as f32));
        let hover_animating = zenith_layout::apply_hover_animated(&mut dock.scratch_boxes, pointer, &mut dock.hover_anims, now);
        zenith_layout::apply_pressed(&mut dock.scratch_boxes, pointer, self.pointer_pressed);
        if edge.is_vertical() {
            dock_row_space(&mut dock.scratch_boxes, edge, width as f32, true);
        }
        let is_mag_animating = zenith_layout::apply_dock_magnification_with_tracker(
            &mut dock.scratch_boxes,
            &self.dock_magnification,
            Some(&mut self.dock_spring_tracker),
            pointer_x,
            dt,
            true,
        ) || hover_animating;
        if edge.is_vertical() {
            dock_row_space(&mut dock.scratch_boxes, edge, width as f32, false);
        }
        Self::apply_active_tooltip(self.tooltip_hover, TooltipSurface::Dock, &mut dock.scratch_boxes);
        let damage = if is_mag_animating {
            Some((0, 0, width as i32, height as i32))
        } else {
            Self::compute_damage_rect(&dock.computed_boxes, &dock.scratch_boxes, width, height)
        };

        if !is_mag_animating && damage.is_none() && !dock.computed_boxes.is_empty() {
            dock.frame_callback_pending = false;
            return Ok(());
        }

        std::mem::swap(&mut dock.computed_boxes, &mut dock.scratch_boxes);

        let scale_factor = dock.scale_tracker.as_ref().map(|t| t.scale_factor).unwrap_or(1.0);
        if let Some(ref tracker) = dock.scale_tracker {
            tracker.apply_destination(width as i32, height as i32);
        }

        let wl_surf = dock.surface.wl_surface().clone();
        let egl_surf = &mut dock.egl_surface;
        let damage_ring = &mut dock.damage_ring;
        let canvas_cache = &mut dock.canvas_cache;
        let attach_frame = is_mag_animating || dock.frame_callback_pending;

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
            &dock.computed_boxes,
            damage,
            scale_factor,
            width,
            height,
            1.0,
            attach_frame,
        )?;

        if attach_frame {
            dock.frame_callback_pending = true;
        }
        if is_mag_animating {
            self.needs_redraw_dock = true;
        }

        Ok(())
    }

    /// Re-evaluates Dock.luau with latest state (e.g. clients) and redraws.
    pub fn reload_dock(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        let script = match self.dock.as_ref() {
            Some(d) => d.script.clone(),
            None => return Ok(()),
        };

        let root_ui = self.runtime.eval_ui_for_tree("dock", &script)?;
        if let Some(ref mut dock) = self.dock {
            dock.root_ui = root_ui;
        }
        self.draw_dock()?;
        Ok(())
    }

    /// Destroys the persistent dock layer surface.
    pub fn destroy_dock(&mut self) {
        if let Some(mut dock) = self.dock.take() {
            self.release_egl_surface(&mut dock.egl_surface);
            drop(dock);
            self.runtime.unmount_tree("dock");
            info!("Destroyed persistent dock layer surface");
        }
    }
}
