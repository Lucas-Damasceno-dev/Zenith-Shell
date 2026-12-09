//! Auto-ocultar da barra e utilitários compartilhados com a dock: colisão com janelas, hover e visibilidade.

use super::*;

/// Borda da tela usada para calcular colisão de auto-ocultar (barra ou dock).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum AutoHideEdge {
    Top,
    Bottom,
    Left,
    Right,
}

impl From<DockEdge> for AutoHideEdge {
    fn from(edge: DockEdge) -> Self {
        match edge {
            DockEdge::Bottom => Self::Bottom,
            DockEdge::Left => Self::Left,
            DockEdge::Right => Self::Right,
        }
    }
}

impl AutoHideEdge {
    /// Mapeia a âncora da barra para a borda correspondente.
    pub fn from_bar_anchor(anchor: Anchor) -> Self {
        if anchor.contains(Anchor::BOTTOM) && !anchor.contains(Anchor::TOP) {
            Self::Bottom
        } else if anchor.contains(Anchor::LEFT) && !anchor.contains(Anchor::RIGHT) {
            Self::Left
        } else if anchor.contains(Anchor::RIGHT) && !anchor.contains(Anchor::LEFT) {
            Self::Right
        } else {
            Self::Top
        }
    }
}

/// Resolve o workspace ativo/visível de um monitor a partir do snapshot do compositor.
pub(crate) fn resolve_active_ws(ws: &zenith_services::WorkspacesSnapshot, mon_name: &str) -> i32 {
    ws.visible_by_monitor
        .get(mon_name)
        .copied()
        .or_else(|| {
            ws.workspaces
                .iter()
                .find(|w| (w.monitor == mon_name || mon_name.is_empty() || mon_name == "default") && w.active)
                .map(|w| w.id)
        })
        .unwrap_or(ws.active)
}

/// Lê e normaliza o delay de auto-hide em milissegundos (0..=3000 ms).
pub(crate) fn read_autohide_delay_ms(
    storage: &zenith_runtime::storage::StorageEngine,
    key: &str,
    default_ms: u64,
) -> std::time::Duration {
    let ms = storage
        .get(key)
        .and_then(|v| {
            v.as_u64()
                .or_else(|| v.as_f64().map(|f| f.round().max(0.0) as u64))
                .or_else(|| v.as_str().and_then(|s| s.parse::<u64>().ok()))
        })
        .unwrap_or(default_ms)
        .clamp(0, 3000);
    std::time::Duration::from_millis(ms)
}

/// Avalia de forma pura se alguma janela em `clients` colide com a borda `edge` no monitor `(mon_x, mon_y, mon_w, mon_h)`.
pub fn eval_edge_window_collision(
    clients: &[zenith_services::ClientItem],
    active_ws: i32,
    monitor: (i32, i32, i32, i32),
    edge: AutoHideEdge,
    thickness: i32,
    gaps: i32,
) -> bool {
    let (mon_x, mon_y, mon_w, mon_h) = monitor;
    let reach = thickness + gaps + 16;

    for c in clients {
        if c.hidden || c.workspace_id < 0 || c.workspace_name.starts_with("special") || c.workspace_id != active_ws {
            continue;
        }
        if c.fullscreen {
            return true;
        }
        let win_left = c.at.0 - mon_x;
        let win_right = win_left + c.size.0;
        let win_top = c.at.1 - mon_y;
        let win_bottom = win_top + c.size.1;
        if !(win_left < mon_w && win_right > 0 && win_top < mon_h && win_bottom > 0) {
            continue;
        }
        if !c.floating {
            return true;
        }
        let hits = match edge {
            AutoHideEdge::Top => win_top < reach && win_bottom > 0,
            AutoHideEdge::Bottom => win_bottom > mon_h - reach && win_top < mon_h,
            AutoHideEdge::Left => win_left < reach && win_right > 0,
            AutoHideEdge::Right => win_right > mon_w - reach && win_left < mon_w,
        };
        if hits {
            return true;
        }
    }
    false
}

impl WaylandApp {
    /// Avalia colisão de janela contra uma borda específica de um monitor (compartilhado entre barra e dock).
    pub(crate) fn has_edge_window_collision(
        &self,
        mon: Option<&zenith_services::MonitorItem>,
        fallback_name: &str,
        edge: AutoHideEdge,
        thickness: i32,
    ) -> bool {
        let (mon_x, mon_y, mon_w, mon_h, mon_name) = if let Some(m) = mon {
            (m.x, m.y, m.width as i32, m.height as i32, m.name.as_str())
        } else {
            (0, 0, self.screen_width as i32, self.screen_height as i32, fallback_name)
        };
        let ws = zenith_services::HyprlandService::workspaces_snapshot();
        let active_ws = resolve_active_ws(&ws, mon_name);
        let clients = zenith_services::HyprlandService::clients_snapshot();
        let gaps = zenith_services::HyprlandService::gaps_out() as i32;

        eval_edge_window_collision(
            &clients,
            active_ws,
            (mon_x, mon_y, mon_w, mon_h),
            edge,
            thickness,
            gaps,
        )
    }

    /// Evaluates whether any window on a specific output collides with the bar area.
    pub fn has_bar_window_collision_for_output(&self, output_name: &str) -> bool {
        let monitors = zenith_services::HyprlandService::monitors();
        let mon = monitors
            .iter()
            .find(|m| m.name == output_name)
            .or_else(|| {
                (output_name.is_empty() || output_name == "default")
                    .then(|| monitors.iter().find(|m| m.focused).or_else(|| monitors.first()))
                    .flatten()
            });
        let edge = AutoHideEdge::from_bar_anchor(self.get_bar_anchor());
        self.has_edge_window_collision(mon, output_name, edge, self.get_bar_height() as i32)
    }

    /// Evaluates whether any window on the active workspace collides with the bar area.
    pub fn has_bar_window_collision(&self) -> bool {
        if self.bars.is_empty() {
            return self.has_bar_window_collision_for_output("");
        }
        self.bars.iter().any(|b| self.has_bar_window_collision_for_output(&b.output_name))
    }

    /// Returns the auto-hide delay duration from storage or default 450ms.
    pub fn get_autohide_delay(&self) -> std::time::Duration {
        read_autohide_delay_ms(&self.runtime.storage, "bar.autoHideDelayMs", 450)
    }

    /// Avaliação pura compartilhada entre barra e dock: decide se a superfície deve ocultar.
    pub fn eval_should_autohide(
        autohide_enabled: bool,
        hovered: bool,
        last_leave: Option<std::time::Instant>,
        delay: std::time::Duration,
        now: std::time::Instant,
        mode: &str,
        has_collision: bool,
    ) -> bool {
        if !autohide_enabled || hovered {
            return false;
        }
        if let Some(leave_time) = last_leave {
            if now.duration_since(leave_time) < delay {
                return false;
            }
        }
        if mode.trim().eq_ignore_ascii_case("always") {
            true
        } else {
            has_collision
        }
    }

    /// Evaluates whether the bar should automatically hide based on overlapping windows or strict mode.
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

        let mode = self.runtime.storage.get("bar.autohide_mode")
            .and_then(|v| v.as_str().map(str::to_string))
            .unwrap_or_else(|| "smart".to_string());

        Self::eval_should_autohide(
            self.bar_autohide,
            self.bar_hovered,
            self.bar_last_leave,
            self.get_autohide_delay(),
            std::time::Instant::now(),
            &mode,
            self.has_bar_window_collision(),
        )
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
        let visible_ez = Self::eval_effective_exclusive_zone(autohide, false, exclusive_setting, target_bar_h);

        if !autohide {
            self.bar_last_leave = None;
            if is_hidden || self.bars.iter().any(|b| b.is_hidden || b.height != target_bar_h || b.applied_exclusive_zone != visible_ez) {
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
                region.add(0, reg_y, bar.width.max(self.screen_width).max(3840) as i32, trigger_h);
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
                // Reserva exclusive_zone na revelação para redimensionar as janelas dinamicamente
                bar.surface.set_exclusive_zone(visible_ez);
                bar.surface.wl_surface().set_input_region(None);
                bar.surface.commit();
            }
            self.draw()?;
            return Ok(true);
        } else if !should_hide && !is_hidden && self.bars.iter().any(|b| b.is_hidden || b.height != target_bar_h || b.applied_exclusive_zone != visible_ez) {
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

        Ok(false)
    }
}
