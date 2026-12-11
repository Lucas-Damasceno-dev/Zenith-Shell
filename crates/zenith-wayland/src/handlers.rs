//! Handlers SCTK do WaylandApp: seat, compositor (frame/escala), saídas, SHM e layer-shell.

use super::*;

impl SeatHandler for WaylandApp {
    fn seat_state(&mut self) -> &mut SeatState {
        &mut self.seat_state
    }

    fn new_seat(&mut self, _conn: &Connection, qh: &QueueHandle<Self>, seat: wayland_client::protocol::wl_seat::WlSeat) {
        if self.clipboard_manager.data_device.is_none() {
            if let Some(ref mgr) = self.clipboard_manager.manager_state {
                self.clipboard_manager.data_device = Some(mgr.get_data_device(qh, &seat));
            }
        }
        self.idle_manager.register_seat(&seat, qh);
        if self.pointer.is_none() {
            if let Ok(ptr) = self.seat_state.get_pointer(qh, &seat) {
                info!("Acquired Wayland pointer from seat");
                if let Some(ref gestures) = self.gestures_manager.gestures_global {
                    if self.gestures_manager.swipe_gesture.is_none() {
                        self.gestures_manager.swipe_gesture = Some(gestures.get_swipe_gesture(&ptr, qh, ()));
                    }
                    if self.gestures_manager.pinch_gesture.is_none() {
                        self.gestures_manager.pinch_gesture = Some(gestures.get_pinch_gesture(&ptr, qh, ()));
                    }
                }
                if let Some(ref mgr) = self.cursor_shape_mgr {
                    let dev = mgr.get_pointer(&ptr, qh, ());
                    self.cursor_shape_device = Some(dev);
                }
                self.pointer = Some(ptr);
            }
        }
        if self.keyboard.is_none() {
            if let Ok(kbd) = self.seat_state.get_keyboard(qh, &seat, None) {
                info!("Acquired Wayland keyboard from seat");
                self.keyboard = Some(kbd);
            }
        }
    }

    fn new_capability(
        &mut self,
        _conn: &Connection,
        qh: &QueueHandle<Self>,
        seat: wayland_client::protocol::wl_seat::WlSeat,
        capability: Capability,
    ) {
        if capability == Capability::Pointer && self.pointer.is_none() {
            if let Ok(ptr) = self.seat_state.get_pointer(qh, &seat) {
                info!("Acquired Wayland pointer on capability");
                if let Some(ref gestures) = self.gestures_manager.gestures_global {
                    if self.gestures_manager.swipe_gesture.is_none() {
                        self.gestures_manager.swipe_gesture = Some(gestures.get_swipe_gesture(&ptr, qh, ()));
                    }
                    if self.gestures_manager.pinch_gesture.is_none() {
                        self.gestures_manager.pinch_gesture = Some(gestures.get_pinch_gesture(&ptr, qh, ()));
                    }
                }
                if let Some(ref mgr) = self.cursor_shape_mgr {
                    let dev = mgr.get_pointer(&ptr, qh, ());
                    self.cursor_shape_device = Some(dev);
                }
                self.pointer = Some(ptr);
            }
        }
        if capability == Capability::Keyboard && self.keyboard.is_none() {
            if let Ok(kbd) = self.seat_state.get_keyboard(qh, &seat, None) {
                info!("Acquired Wayland keyboard on capability");
                self.keyboard = Some(kbd);
            }
        }
    }

    fn remove_capability(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _seat: wayland_client::protocol::wl_seat::WlSeat,
        capability: Capability,
    ) {
        if capability == Capability::Pointer {
            self.pointer = None;
            self.cursor_shape_device = None;
            self.gestures_manager.swipe_gesture = None;
            self.gestures_manager.pinch_gesture = None;
        }
        if capability == Capability::Keyboard {
            self.keyboard = None;
        }
    }

    fn remove_seat(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        seat: wayland_client::protocol::wl_seat::WlSeat,
    ) {
        self.idle_manager.unregister_seat(&seat);
        self.pointer = None;
        self.cursor_shape_device = None;
        self.keyboard = None;
    }
}

impl CompositorHandler for WaylandApp {
    fn scale_factor_changed(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        surface: &wl_surface::WlSurface,
        new_scale: i32,
    ) {
        let factor = (new_scale.max(1)) as f32;
        for bar in &mut self.bars {
            if bar.surface.wl_surface() == surface {
                if let Some(ref mut tracker) = bar.scale_tracker {
                    if self.fractional_scale_mgr.manager.is_none() {
                        tracker.scale_factor = factor;
                    }
                }
                bar.computed_boxes.clear();
                bar.damage_ring.reset();
                self.needs_redraw_bars = true;
                let _ = self.request_redraw();
                return;
            }
        }
        if let Some(ref mut popup) = self.popup {
            if popup.surface.wl_surface() == surface {
                if let Some(ref mut tracker) = popup.scale_tracker {
                    if self.fractional_scale_mgr.manager.is_none() {
                        tracker.scale_factor = factor;
                    }
                }
                popup.computed_boxes.clear();
                popup.damage_ring.reset();
                self.needs_redraw_popup = true;
                let _ = self.request_redraw();
                return;
            }
        }
        if let Some(ref mut osd) = self.osd {
            if osd.surface.wl_surface() == surface {
                if let Some(ref mut tracker) = osd.scale_tracker {
                    if self.fractional_scale_mgr.manager.is_none() {
                        tracker.scale_factor = factor;
                    }
                }
                osd.computed_boxes.clear();
                osd.damage_ring.reset();
                self.needs_redraw_osd = true;
                let _ = self.request_redraw();
                return;
            }
        }
        if let Some(ref mut desktop) = self.desktop {
            if desktop.surface.wl_surface() == surface {
                if let Some(ref mut tracker) = desktop.scale_tracker {
                    if self.fractional_scale_mgr.manager.is_none() {
                        tracker.scale_factor = factor;
                    }
                }
                desktop.computed_boxes.clear();
                desktop.damage_ring.reset();
                self.needs_redraw_desktop = true;
                let _ = self.request_redraw();
                return;
            }
        }
        if let Some(ref mut dock) = self.dock {
            if dock.surface.wl_surface() == surface {
                if let Some(ref mut tracker) = dock.scale_tracker {
                    if self.fractional_scale_mgr.manager.is_none() {
                        tracker.scale_factor = factor;
                    }
                }
                dock.computed_boxes.clear();
                dock.damage_ring.reset();
                self.needs_redraw_dock = true;
                let _ = self.request_redraw();
            }
        }
    }

    fn transform_changed(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _surface: &wl_surface::WlSurface,
        _new_transform: wayland_client::protocol::wl_output::Transform,
    ) {}

    fn frame(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        surface: &wl_surface::WlSurface,
        _time: u32,
    ) {
        // Session lock surfaces VSync sync
        if self.session_lock.locked {
            for surf in &mut self.session_lock.surfaces {
                if surf.wl_surface == *surface {
                    surf.frame_callback_pending = false;
                    let _ = self.draw_lock_surfaces();
                    return;
                }
            }
        }

        let reduced_motion = self.is_reduced_motion();
        let transition_secs = zenith_layout::transition_secs(reduced_motion);

        // Step active spring animations on popups
        if let Some(ref mut popup) = self.popup {
            if popup.surface.wl_surface() == surface {
                popup.frame_callback_pending = false;
                if reduced_motion && popup.closing {
                    self.destroy_popup_immediately();
                    return;
                }
                let mut should_draw = self.needs_redraw_popup;
                let now = std::time::Instant::now();
                let dt = popup.last_frame_instant.map(|prev| (now - prev).as_secs_f32()).unwrap_or(0.016).clamp(0.001, 0.05);
                popup.last_frame_instant = Some(now);

                if let Some(ref mut anim) = popup.spring {
                    if reduced_motion {
                        if !anim.is_settled() {
                            anim.reset(anim.target);
                            should_draw = true;
                        }
                    } else {
                        anim.step(dt);
                        should_draw = true;
                        if popup.closing && (anim.is_settled() || anim.current <= 0.04) {
                            self.destroy_popup_immediately();
                            return;
                        }
                    }
                }
                if !self.gestures_manager.is_scroll_settled() {
                    let new_scroll = self.gestures_manager.step_scroll(dt);
                    zenith_layout::set_scroll_offset_in_tree(&mut popup.root_ui, new_scroll);
                    should_draw = true;
                }
                if !reduced_motion
                    && (popup.hover_anims.is_animating(now)
                        || popup
                            .layout_anims
                            .values()
                            .any(|a| now.saturating_duration_since(a.start).as_secs_f32() < transition_secs))
                {
                    should_draw = true;
                }
                match Self::plan_popup_frame_callback(
                    should_draw,
                    popup.closing,
                    &mut self.needs_redraw_popup,
                    &mut self.popup_needs_reload,
                ) {
                    crate::draw::PopupDrawAction::ReloadAndDraw => {
                        let id = popup.id.clone();
                        let _ = self.reload_popup(&id);
                    }
                    crate::draw::PopupDrawAction::DrawOnly => {
                        let _ = self.draw_popup();
                    }
                    crate::draw::PopupDrawAction::None => {}
                }
                return;
            }
        }

        // Step active spring animations on independent OSD/Toast surface (`wl_callback::Event::Done`)
        if let Some(ref mut osd) = self.osd {
            if osd.surface.wl_surface() == surface {
                osd.frame_callback_pending = false;
                if reduced_motion && osd.closing {
                    self.destroy_osd_immediately();
                    return;
                }
                let mut should_draw = self.needs_redraw_osd;
                let now = std::time::Instant::now();
                let dt = osd.last_frame_instant.map(|prev| (now - prev).as_secs_f32()).unwrap_or(0.016).clamp(0.001, 0.05);
                osd.last_frame_instant = Some(now);

                if let Some(ref mut anim) = osd.spring {
                    if reduced_motion {
                        if !anim.is_settled() {
                            anim.reset(anim.target);
                            should_draw = true;
                        }
                    } else {
                        anim.step(dt);
                        should_draw = true;
                        if osd.closing && (anim.is_settled() || anim.current <= 0.04) {
                            self.destroy_osd_immediately();
                            return;
                        }
                    }
                }
                if !reduced_motion && osd.hover_anims.is_animating(now) {
                    should_draw = true;
                }
                if should_draw {
                    let needs_reload = self.needs_redraw_osd && !osd.closing;
                    self.needs_redraw_osd = false;
                    if needs_reload {
                        let _ = self.reload_osd();
                    } else {
                        let _ = self.draw_osd();
                    }
                }
                return;
            }
        }

        // Step active spring animations on persistent desktop surface (`wl_callback::Event::Done`)
        if let Some(ref mut desktop) = self.desktop {
            if desktop.surface.wl_surface() == surface {
                desktop.frame_callback_pending = false;
                if reduced_motion && desktop.closing {
                    self.destroy_desktop_immediately();
                    return;
                }
                let mut should_draw = self.needs_redraw_desktop;
                let now = std::time::Instant::now();
                let dt = desktop.last_frame_instant.map(|prev| (now - prev).as_secs_f32()).unwrap_or(0.016).clamp(0.001, 0.05);
                desktop.last_frame_instant = Some(now);

                if let Some(ref mut anim) = desktop.spring {
                    if reduced_motion {
                        if !anim.is_settled() {
                            anim.reset(anim.target);
                            should_draw = true;
                        }
                    } else {
                        anim.step(dt);
                        should_draw = true;
                        if desktop.closing && (anim.is_settled() || anim.current <= 0.04) {
                            self.destroy_desktop_immediately();
                            return;
                        }
                    }
                }
                if !reduced_motion
                    && (desktop.hover_anims.is_animating(now)
                        || desktop
                            .layout_anims
                            .values()
                            .any(|a| now.saturating_duration_since(a.start).as_secs_f32() < transition_secs))
                {
                    should_draw = true;
                }
                if should_draw {
                    let needs_reload = self.needs_redraw_desktop && !desktop.closing;
                    self.needs_redraw_desktop = false;
                    if needs_reload {
                        let _ = self.reload_desktop();
                    } else {
                        let _ = self.draw_desktop();
                    }
                }
                return;
            }
        }

        // Active dock VSync sync
        if let Some(ref mut dock) = self.dock {
            if dock.surface.wl_surface() == surface {
                dock.frame_callback_pending = false;
                let hover_anim = !reduced_motion && dock.hover_anims.is_animating(std::time::Instant::now());
                if self.needs_redraw_dock || hover_anim {
                    self.needs_redraw_dock = false;
                    let _ = self.update_dock_visibility();
                    let _ = self.draw_dock();
                }
                return;
            }
        }

        // Active bar VSync sync
        let now_bar = std::time::Instant::now();
        for bar in &mut self.bars {
            if bar.surface.wl_surface() == surface {
                bar.frame_callback_pending = false;
                if self.needs_redraw_bars || (!reduced_motion && bar.hover_anims.is_animating(now_bar)) {
                    self.needs_redraw_bars = false;
                    let _ = self.update_bar_visibility();
                    let _ = self.draw();
                }
                break;
            }
        }
    }

    fn surface_enter(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _surface: &wl_surface::WlSurface,
        _output: &wl_output::WlOutput,
    ) {}

    fn surface_leave(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _surface: &wl_surface::WlSurface,
        _output: &wl_output::WlOutput,
    ) {}
}

impl OutputHandler for WaylandApp {
    fn output_state(&mut self) -> &mut OutputState {
        &mut self.output_state
    }

    fn new_output(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        output: wl_output::WlOutput,
    ) {
        let name = self.output_state.info(&output)
            .and_then(|i| i.name)
            .unwrap_or_else(|| format!("output-{}", self.bars.len()));
        info!("Wayland output added: name={:?}", name);

        let mut log_size = (1920, 1080);
        let mut scale = 1.0;
        let mut current_mode = None;

        if let Some(info) = self.output_state.info(&output) {
            scale = info.scale_factor as f64;
            if let Some((w, h)) = info.logical_size {
                if w > 0 && h > 0 {
                    self.screen_width = w as u32;
                    self.screen_height = h as u32;
                    log_size = (w as u32, h as u32);
                    self.runtime.set_current_output_geometry(&name, w as u32, h as u32);
                }
            }
            if let Some(m) = info.modes.iter().find(|m| m.current).or_else(|| info.modes.first()) {
                current_mode = Some(crate::monitor::OutputMode {
                    width: m.dimensions.0,
                    height: m.dimensions.1,
                    refresh_mhz: m.refresh_rate,
                });
            }
        }

        self.monitor_manager.register_output(&name, log_size, scale, current_mode);

        self.reconcile_bars(None);
    }

    fn update_output(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        output: wl_output::WlOutput,
    ) {
        if let Some(info) = self.output_state.info(&output) {
            info!("Wayland output updated: name={:?}, size={:?}", info.name, info.logical_size);
            let name = info.name.as_deref().unwrap_or("default");
            let mut log_size = (self.screen_width, self.screen_height);
            if let Some((w, h)) = info.logical_size {
                if w > 0 && h > 0 {
                    self.screen_width = w as u32;
                    self.screen_height = h as u32;
                    log_size = (w as u32, h as u32);
                    self.runtime.set_current_output_geometry(name, w as u32, h as u32);
                }
            }
            let mode = info.modes.iter().find(|m| m.current).map(|m| crate::monitor::OutputMode {
                width: m.dimensions.0,
                height: m.dimensions.1,
                refresh_mhz: m.refresh_rate,
            });
            if let Some(m) = mode {
                self.monitor_manager.update_mode(name, m.width, m.height, m.refresh_mhz);
            }
            self.monitor_manager.register_output(name, log_size, info.scale_factor as f64, mode);

            // Notify corresponding bar if resolution or geometry changed
            if let Some(bar) = self.bars.iter_mut().find(|b| b.output.as_ref() == Some(&output) || b.output_name == name) {
                if let Some((w, _)) = info.logical_size {
                    if w > 0 && bar.width != w as u32 {
                        bar.width = w as u32;
                        bar.damage_ring.reset();
                        bar.computed_boxes.clear();
                    }
                }
            }
        }
    }

    fn output_destroyed(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        output: wl_output::WlOutput,
    ) {
        info!("Wayland output destroyed");
        let mut destroyed_name = None;
        if let Some(bar) = self.bars.iter().find(|b| b.output.as_ref() == Some(&output)) {
            destroyed_name = Some(bar.output_name.clone());
        } else if let Some(info) = self.output_state.info(&output) {
            destroyed_name = info.name;
        }
        if let Some(name) = destroyed_name {
            self.monitor_manager.unregister_output(&name);
        }
        let mut i = 0;
        while i < self.bars.len() {
            if self.bars[i].output.as_ref() == Some(&output) {
                let mut bar = self.bars.remove(i);
                self.release_egl_surface(&mut bar.egl_surface);
            } else {
                i += 1;
            }
        }
        // Modo "primary": se o monitor primário saiu, a barra migra para o novo primário.
        self.reconcile_bars(Some(&output));
    }
}

impl ShmHandler for WaylandApp {
    fn shm_state(&mut self) -> &mut Shm {
        &mut self.shm
    }
}

impl LayerShellHandler for WaylandApp {
    fn closed(&mut self, _conn: &Connection, _qh: &QueueHandle<Self>, layer: &LayerSurface) {
        if let Some(pos) = self.bars.iter().position(|b| b.surface.wl_surface() == layer.wl_surface()) {
            let mut bar = self.bars.remove(pos);
            self.release_egl_surface(&mut bar.egl_surface);
            let output_name = bar.output_name.clone();
            let output = bar.output.clone();
            info!("Layer surface closed by compositor on output '{}'", output_name);
            drop(bar);
            info!("Bar removed. Active bars remaining: {}", self.bars.len());

            // If the output is still connected in output_state, recreate resiliently
            if let Some(out) = output {
                if let Some(info) = self.output_state.info(&out) {
                    let name = info.name.as_deref().unwrap_or(&output_name);
                    info!("Output '{}' is still active; recreating layer surface", name);
                    let _ = self.create_bar_for_output(Some(&out), name);
                }
            }
            return;
        }

        if self.popup.as_ref().is_some_and(|p| p.surface.wl_surface() == layer.wl_surface()) {
            if let Some(mut popup) = self.popup.take() {
                info!("Layer surface closed by compositor: popup '{}'", popup.id);
                self.release_egl_surface(&mut popup.egl_surface);
                let closed_id = popup.id.clone();
                drop(popup);
                self.runtime.unmount_tree(&format!("popup_{}", closed_id));
            }
            return;
        }

        if self.osd.as_ref().is_some_and(|o| o.surface.wl_surface() == layer.wl_surface()) {
            if let Some(mut osd) = self.osd.take() {
                info!("Layer surface closed by compositor: OSD '{}'", osd.id);
                self.release_egl_surface(&mut osd.egl_surface);
                drop(osd);
                self.runtime.unmount_tree("osd");
            }
            return;
        }

        if self.desktop.as_ref().is_some_and(|d| d.surface.wl_surface() == layer.wl_surface()) {
            if let Some(mut desktop) = self.desktop.take() {
                info!("Layer surface closed by compositor: desktop '{}'", desktop.id);
                self.release_egl_surface(&mut desktop.egl_surface);
                drop(desktop);
                self.runtime.unmount_tree("desktop");
            }
            return;
        }

        if self.dock.as_ref().is_some_and(|d| d.surface.wl_surface() == layer.wl_surface()) {
            if let Some(mut dock) = self.dock.take() {
                info!("Layer surface closed by compositor: dock");
                self.release_egl_surface(&mut dock.egl_surface);
                drop(dock);
                self.runtime.unmount_tree("dock");
            }
        }
    }

    fn configure(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        layer: &LayerSurface,
        configure: LayerSurfaceConfigure,
        _serial: u32,
    ) {
        let (new_width, new_height) = configure.new_size;

        for bar in &mut self.bars {
            if bar.surface.wl_surface() == layer.wl_surface() {
                if new_width > 0 {
                    bar.width = new_width;
                }
                if new_height > 0 {
                    bar.height = new_height;
                }
                if let Some(ref mut egl_surf) = bar.egl_surface {
                    egl_surf.resize(bar.width, bar.height);
                }
                bar.configured = true;
                bar.computed_boxes.clear();
                bar.damage_ring.reset();
                info!("Bar surface configured on '{}': {}x{}", bar.output_name, bar.width, bar.height);
                if let Err(e) = self.draw() {
                    error!("Failed to render bar buffer on configure: {}", e);
                }
                return;
            }
        }

        if let Some(ref mut popup) = self.popup {
            if popup.surface.wl_surface() == layer.wl_surface() {
                if new_width > 0 {
                    popup.width = new_width;
                }
                if new_height > 0 {
                    popup.height = new_height;
                }
                if let Some(ref mut egl_surf) = popup.egl_surface {
                    egl_surf.resize(popup.width, popup.height);
                }
                popup.configured = true;
                popup.computed_boxes.clear();
                popup.damage_ring.reset();
                info!("Popup surface configured '{}': {}x{}", popup.id, popup.width, popup.height);
                if let Err(e) = self.draw_popup() {
                    error!("Failed to render popup buffer on configure: {}", e);
                }
                return;
            }
        }

        if let Some(ref mut osd) = self.osd {
            if osd.surface.wl_surface() == layer.wl_surface() {
                if new_width > 0 {
                    osd.width = new_width;
                }
                if new_height > 0 {
                    osd.height = new_height;
                }
                if let Some(ref mut egl_surf) = osd.egl_surface {
                    egl_surf.resize(osd.width, osd.height);
                }
                osd.configured = true;
                osd.computed_boxes.clear();
                osd.damage_ring.reset();
                info!("OSD surface configured '{}': {}x{}", osd.id, osd.width, osd.height);
                if let Err(e) = self.draw_osd() {
                    error!("Failed to render OSD buffer on configure: {}", e);
                }
                return;
            }
        }

        if let Some(ref mut desktop) = self.desktop {
            if desktop.surface.wl_surface() == layer.wl_surface() {
                if new_width > 0 {
                    desktop.width = new_width;
                }
                if new_height > 0 {
                    desktop.height = new_height;
                }
                if let Some(ref mut egl_surf) = desktop.egl_surface {
                    egl_surf.resize(desktop.width, desktop.height);
                }
                desktop.configured = true;
                desktop.computed_boxes.clear();
                desktop.damage_ring.reset();
                info!("Desktop surface configured '{}': {}x{}", desktop.id, desktop.width, desktop.height);
                if let Err(e) = self.draw_desktop() {
                    error!("Failed to render desktop buffer on configure: {}", e);
                }
                return;
            }
        }

        if let Some(ref mut dock) = self.dock {
            if dock.surface.wl_surface() == layer.wl_surface() {
                if new_width > 0 {
                    dock.width = new_width;
                }
                if new_height > 0 {
                    dock.height = new_height;
                }
                if let Some(ref mut egl_surf) = dock.egl_surface {
                    egl_surf.resize(dock.width, dock.height);
                }
                dock.configured = true;
                dock.computed_boxes.clear();
                dock.damage_ring.reset();
                info!("Dock surface configured: {}x{}", dock.width, dock.height);
                if !self.dock_hidden {
                    let _ = self.reload_dock();
                } else if let Err(e) = self.draw_dock() {
                    error!("Failed to render dock buffer on configure: {}", e);
                }
            }
        }
    }
}
