//! Auto-ocultar da barra: colisão com janelas, hover e visibilidade.

use super::*;

impl WaylandApp {
    /// Evaluates whether any window on a specific output collides with the top bar area.
    pub fn has_bar_window_collision_for_output(&self, output_name: &str) -> bool {
        let monitors = zenith_services::HyprlandService::monitors();
        let mon = monitors.iter().find(|m| m.name == output_name || output_name.is_empty() || output_name == "default");
        let (mon_x, mon_y, mon_w) = if let Some(m) = mon {
            (m.x, m.y, m.width as i32)
        } else {
            (0, 0, self.screen_width as i32)
        };

        let ws = zenith_services::HyprlandService::workspaces_snapshot();
        let active_ws = ws
            .workspaces
            .iter()
            .find(|w| (w.monitor == output_name || output_name == "default") && w.active)
            .map(|w| w.id)
            .unwrap_or(ws.active);
        let clients = zenith_services::HyprlandService::clients_snapshot();
        let bar_height = self.get_bar_height() as i32;
        let gaps = zenith_services::HyprlandService::gaps_out() as i32;
        let bar_threshold_top = bar_height + gaps + 16;
        let mon_h = mon.map(|m| m.height as i32).unwrap_or(self.screen_height as i32);
        let is_bottom = self.get_bar_anchor().contains(Anchor::BOTTOM);
        let bar_threshold_bottom = mon_h - (bar_height + gaps + 16);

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

            if is_bottom {
                if win_bottom > bar_threshold_bottom && win_top < mon_h {
                    return true;
                }
            } else {
                if win_top < bar_threshold_top && win_bottom > 0 {
                    return true;
                }
            }
        }
        false
    }

    /// Evaluates whether any window on the active workspace collides with the top bar area.
    pub fn has_bar_window_collision(&self) -> bool {
        if self.bars.is_empty() {
            return self.has_bar_window_collision_for_output("");
        }
        self.bars.iter().any(|b| self.has_bar_window_collision_for_output(&b.output_name))
    }

    /// Returns the auto-hide delay duration from storage or default 450ms.
    pub fn get_autohide_delay(&self) -> std::time::Duration {
        let ms = self.runtime.storage.get("bar.autoHideDelayMs")
            .and_then(|v| v.as_u64())
            .unwrap_or(450);
        std::time::Duration::from_millis(ms)
    }

    /// Evaluates whether the top bar should automatically hide based on overlapping windows or strict mode.
    pub fn should_bar_hide(&self) -> bool {
        if !self.bar_autohide {
            return false;
        }
        if self.bar_hovered {
            let block_fullscreen = self.runtime.storage.get("bar.autohide_block_fullscreen")
                .and_then(|v| v.as_bool())
                .unwrap_or(false);

            if block_fullscreen {
                let clients = zenith_services::HyprlandService::clients_snapshot();
                if clients.iter().any(|c| !c.hidden && c.fullscreen) {
                    return true;
                }
            }
            return false;
        }
        if let Some(ref p) = self.popup {
            if !p.closing && !p.id.eq_ignore_ascii_case("desktopcanvas") && !p.id.eq_ignore_ascii_case("canvas") && !p.id.eq_ignore_ascii_case("osd") && !p.id.eq_ignore_ascii_case("screenframe") && !p.id.eq_ignore_ascii_case("frame") {
                return false;
            }
        }
        if let Some(leave_time) = self.bar_last_leave {
            if leave_time.elapsed() < self.get_autohide_delay() {
                return false;
            }
        }

        let mode = self.runtime.storage.get("bar.autohide_mode")
            .and_then(|v| match v {
                serde_json::Value::String(ref s) => Some(s.clone()),
                _ => None,
            })
            .unwrap_or_else(|| "smart".to_string());

        if mode.eq_ignore_ascii_case("always") {
            true
        } else {
            self.has_bar_window_collision()
        }
    }

    /// Helper to reset hover tracking state and arm leave timestamps.
    pub fn reset_hover_tracker(
        bar_hovered: &mut bool,
        dock_hovered: &mut bool,
        bar_last_leave: &mut Option<std::time::Instant>,
        dock_last_leave: &mut Option<std::time::Instant>,
    ) {
        if *bar_hovered {
            *bar_hovered = false;
            if bar_last_leave.is_none() {
                *bar_last_leave = Some(std::time::Instant::now());
            }
        }
        if *dock_hovered {
            *dock_hovered = false;
            if dock_last_leave.is_none() {
                *dock_last_leave = Some(std::time::Instant::now());
            }
        }
    }

    /// Resets cursor hover flags when focus shifts away from the shell.
    pub fn reset_hover_states(&mut self) {
        Self::reset_hover_tracker(
            &mut self.bar_hovered,
            &mut self.dock_hovered,
            &mut self.bar_last_leave,
            &mut self.dock_last_leave,
        );
    }

    /// Synchronizes internal auto-hide state with StorageEngine.
    pub fn sync_autohide_settings(&mut self) {
        self.sync_bar_surfaces();
        if let Some(val) = self.runtime.storage.get("bar.autoHide").and_then(|v| v.as_bool()) {
            self.bar_autohide = val;
        }
        if let Some(val) = self.runtime.storage.get("dock.autoHide").and_then(|v| v.as_bool()) {
            self.dock_autohide = val;
        }
        self.sync_dock_magnification();
    }

    /// Updates the bar surface geometry and visibility based on intelligent auto-hide and dynamic window resizing.
    pub fn update_bar_visibility(&mut self) -> Result<bool, Box<dyn std::error::Error>> {
        self.sync_autohide_settings();
        let target_bar_h = self.get_bar_height();
        self.height = target_bar_h;
        let should_hide = self.should_bar_hide();
        let autohide = self.bar_autohide;
        let is_hidden = self.bar_hidden;

        let exclusive_setting = self.runtime.storage.get("bar.exclusive_zone")
            .and_then(|v| v.as_bool())
            .unwrap_or(true);
        let visible_ez = if exclusive_setting { target_bar_h as i32 } else { 0 };

        if !autohide {
            self.bar_last_leave = None;
            if is_hidden || self.bars.iter().any(|b| b.height != target_bar_h || b.applied_exclusive_zone != visible_ez) {
                self.bar_hidden = false;
                for bar in &mut self.bars {
                    bar.is_hidden = false;
                    bar.height = target_bar_h;
                    bar.applied_exclusive_zone = visible_ez;
                    bar.computed_boxes.clear();
                    bar.damage_ring.reset();
                    bar.surface.set_size(0, target_bar_h);
                    bar.surface.set_exclusive_zone(visible_ez);
                    bar.surface.wl_surface().set_input_region(None);
                    bar.surface.commit();
                }
                self.draw()?;
                return Ok(true);
            }
            return Ok(false);
        }

        let trigger_h = self.runtime.storage.get("bar.trigger_height")
            .and_then(|v| v.as_u64().map(|n| n as i32).or_else(|| v.as_f64().map(|f| f.round() as i32)))
            .unwrap_or(3)
            .clamp(2, 12);

        if should_hide && !is_hidden {
            self.bar_hidden = true;
            let is_bottom = self.get_bar_anchor().contains(Anchor::BOTTOM);
            for bar in &mut self.bars {
                bar.is_hidden = true;
                bar.height = 12;
                bar.applied_exclusive_zone = 0;
                bar.computed_boxes.clear();
                bar.damage_ring.reset();
                bar.surface.set_size(0, 12);
                bar.surface.set_exclusive_zone(0);

                let region = self.compositor_state.wl_compositor().create_region(&self.qh, ());
                let reg_y = if is_bottom { 12 - trigger_h } else { 0 };
                region.add(0, reg_y, bar.width.max(self.screen_width).max(1920) as i32, trigger_h);
                bar.surface.wl_surface().set_input_region(Some(&region));
                region.destroy();
                bar.surface.commit();
            }
            self.draw()?;
            return Ok(true);
        } else if !should_hide && is_hidden {
            self.bar_hidden = false;
            for bar in &mut self.bars {
                bar.is_hidden = false;
                bar.height = target_bar_h;
                bar.applied_exclusive_zone = visible_ez;
                bar.computed_boxes.clear();
                bar.damage_ring.reset();
                bar.surface.set_size(0, target_bar_h);
                // Reserva exclusive_zone imediatamente na revelação para sincronizar o redimensionamento da janela com a barra
                bar.surface.set_exclusive_zone(visible_ez);
                bar.surface.wl_surface().set_input_region(None);
                bar.surface.commit();
            }
            self.draw()?;
            return Ok(true);
        } else if !should_hide && !is_hidden && self.bars.iter().any(|b| b.height != target_bar_h || b.applied_exclusive_zone != visible_ez) {
            for bar in &mut self.bars {
                bar.height = target_bar_h;
                bar.applied_exclusive_zone = visible_ez;
                bar.computed_boxes.clear();
                bar.damage_ring.reset();
                bar.surface.set_size(0, target_bar_h);
                bar.surface.set_exclusive_zone(visible_ez);
                bar.surface.wl_surface().set_input_region(None);
                bar.surface.commit();
            }
            self.draw()?;
            return Ok(true);
        }

        Ok(false)
    }
}
