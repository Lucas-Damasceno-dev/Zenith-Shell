//! Despacho dos protocolos Wayland (delegates SCTK, data device, escala fracionária, viewporter,
//! gestos, idle-notify/inhibit e cursor).

use super::*;

// SCTK Delegate implementations
delegate_compositor!(WaylandApp);
delegate_subcompositor!(WaylandApp);
delegate_output!(WaylandApp);
delegate_shm!(WaylandApp);
delegate_layer!(WaylandApp);
delegate_seat!(WaylandApp);
delegate_pointer!(WaylandApp);
delegate_keyboard!(WaylandApp);
delegate_registry!(WaylandApp);
delegate_data_device!(WaylandApp);
wayland_client::delegate_noop!(WaylandApp: ignore wayland_client::protocol::wl_region::WlRegion);

impl AsMut<DataDeviceManagerState> for WaylandApp {
    fn as_mut(&mut self) -> &mut DataDeviceManagerState {
        self.clipboard_manager
            .manager_state
            .as_mut()
            .expect("DataDeviceManagerState not initialized")
    }
}

impl DataDeviceHandler for WaylandApp {
    fn enter(&mut self, _conn: &Connection, _qh: &QueueHandle<Self>, _data_device: &wayland_client::protocol::wl_data_device::WlDataDevice, _x: f64, _y: f64, _surface: &wayland_client::protocol::wl_surface::WlSurface) {}
    fn leave(&mut self, _conn: &Connection, _qh: &QueueHandle<Self>, _data_device: &wayland_client::protocol::wl_data_device::WlDataDevice) {}
    fn motion(&mut self, _conn: &Connection, _qh: &QueueHandle<Self>, _data_device: &wayland_client::protocol::wl_data_device::WlDataDevice, _x: f64, _y: f64) {}
    fn selection(&mut self, _conn: &Connection, _qh: &QueueHandle<Self>, _data_device: &wayland_client::protocol::wl_data_device::WlDataDevice) {
        if self.clipboard_manager.copy_source.is_none() {
            if let Ok(mut lock) = self.clipboard_manager.ram_buffer.lock() {
                lock.clear();
            }
        }
    }
    fn drop_performed(&mut self, _conn: &Connection, _qh: &QueueHandle<Self>, _data_device: &wayland_client::protocol::wl_data_device::WlDataDevice) {}
}

impl DataOfferHandler for WaylandApp {
    fn source_actions(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _offer: &mut smithay_client_toolkit::data_device_manager::data_offer::DragOffer,
        _actions: wayland_client::protocol::wl_data_device_manager::DndAction,
    ) {}
    fn selected_action(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _offer: &mut smithay_client_toolkit::data_device_manager::data_offer::DragOffer,
        _actions: wayland_client::protocol::wl_data_device_manager::DndAction,
    ) {}
}

impl DataSourceHandler for WaylandApp {
    fn accept_mime(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _source: &wayland_client::protocol::wl_data_source::WlDataSource,
        _mime: Option<String>,
    ) {}
    fn send_request(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _source: &wayland_client::protocol::wl_data_source::WlDataSource,
        mime: String,
        write_pipe: smithay_client_toolkit::data_device_manager::WritePipe,
    ) {
        self.clipboard_manager.handle_send_request(&mime, write_pipe);
    }
    fn cancelled(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _source: &wayland_client::protocol::wl_data_source::WlDataSource,
    ) {
        self.clipboard_manager.copy_source = None;
    }
    fn dnd_dropped(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _source: &wayland_client::protocol::wl_data_source::WlDataSource,
    ) {}
    fn dnd_finished(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _source: &wayland_client::protocol::wl_data_source::WlDataSource,
    ) {}
    fn action(
        &mut self,
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
        _source: &wayland_client::protocol::wl_data_source::WlDataSource,
        _action: wayland_client::protocol::wl_data_device_manager::DndAction,
    ) {}
}

impl AsMut<SubcompositorState> for WaylandApp {
    fn as_mut(&mut self) -> &mut SubcompositorState {
        &mut self.subcompositor_state
    }
}

impl Dispatch<WpFractionalScaleManagerV1, ()> for WaylandApp {
    fn event(
        _state: &mut Self,
        _proxy: &WpFractionalScaleManagerV1,
        _event: <WpFractionalScaleManagerV1 as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<WpFractionalScaleV1, crate::fractional_scale::SurfaceData> for WaylandApp {
    fn event(
        state: &mut Self,
        _proxy: &WpFractionalScaleV1,
        event: <WpFractionalScaleV1 as Proxy>::Event,
        data: &crate::fractional_scale::SurfaceData,
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
        if let wayland_protocols::wp::fractional_scale::v1::client::wp_fractional_scale_v1::Event::PreferredScale { scale } = event {
            let factor = scale as f32 / 120.0;
            let surf_id = data.surface_id;
            for bar in &mut state.bars {
                if let Some(ref mut tracker) = bar.scale_tracker {
                    if tracker.surface_id == surf_id {
                        tracker.scale_factor = factor;
                        info!("Bar on output '{}' fractional scale updated to {:.2}x", bar.output_name, factor);
                    }
                }
            }
            if let Some(ref mut popup) = state.popup {
                if let Some(ref mut tracker) = popup.scale_tracker {
                    if tracker.surface_id == surf_id {
                        tracker.scale_factor = factor;
                        info!("Popup '{}' fractional scale updated to {:.2}x", popup.id, factor);
                    }
                }
            }
            if let Some(ref mut osd) = state.osd {
                if let Some(ref mut tracker) = osd.scale_tracker {
                    if tracker.surface_id == surf_id {
                        tracker.scale_factor = factor;
                        info!("OSD '{}' fractional scale updated to {:.2}x", osd.id, factor);
                    }
                }
            }
            if let Some(ref mut desktop) = state.desktop {
                if let Some(ref mut tracker) = desktop.scale_tracker {
                    if tracker.surface_id == surf_id {
                        tracker.scale_factor = factor;
                        info!("Desktop '{}' fractional scale updated to {:.2}x", desktop.id, factor);
                    }
                }
            }
            if let Some(ref mut dock) = state.dock {
                if let Some(ref mut tracker) = dock.scale_tracker {
                    if tracker.surface_id == surf_id {
                        tracker.scale_factor = factor;
                        info!("Dock fractional scale updated to {:.2}x", factor);
                    }
                }
            }
        }
    }
}

impl Dispatch<WpViewporter, ()> for WaylandApp {
    fn event(
        _state: &mut Self,
        _proxy: &WpViewporter,
        _event: <WpViewporter as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<WpViewport, ()> for WaylandApp {
    fn event(
        _state: &mut Self,
        _proxy: &WpViewport,
        _event: <WpViewport as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<ZwpPointerGesturesV1, ()> for WaylandApp {
    fn event(
        _state: &mut Self,
        _proxy: &ZwpPointerGesturesV1,
        _event: <ZwpPointerGesturesV1 as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<ZwpPointerGestureSwipeV1, ()> for WaylandApp {
    fn event(
        state: &mut Self,
        _proxy: &ZwpPointerGestureSwipeV1,
        event: <ZwpPointerGestureSwipeV1 as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
        match event {
            zwp_pointer_gesture_swipe_v1::Event::Begin { fingers, .. } => {
                state.gestures_manager.active_swipe = Some(crate::gestures::SwipeGestureEvent {
                    fingers,
                    dx: 0.0,
                    dy: 0.0,
                    phase: crate::gestures::GesturePhase::Begin,
                });
            }
            zwp_pointer_gesture_swipe_v1::Event::Update { dx, dy, .. } => {
                let fingers = state.gestures_manager.active_swipe.as_ref().map(|s| s.fingers).unwrap_or(2);
                let _evt = state.gestures_manager.handle_swipe_update(fingers, dx, dy);
                let new_scroll = state.gestures_manager.kinetic_scroll.offset();
                if let Some(ref mut popup) = state.popup {
                    zenith_layout::set_scroll_offset_in_tree(&mut popup.root_ui, new_scroll);
                    for b in &mut popup.computed_boxes {
                        if b.overflow == zenith_layout::Overflow::Scroll {
                            b.scroll_offset_y = new_scroll;
                        }
                    }
                }
                let _ = state.request_redraw();
            }
            zwp_pointer_gesture_swipe_v1::Event::End { cancelled, .. } => {
                let _evt = state.gestures_manager.handle_swipe_end(cancelled != 0);
                let _ = state.request_redraw();
            }
            _ => {}
        }
    }
}

impl Dispatch<ZwpPointerGesturePinchV1, ()> for WaylandApp {
    fn event(
        state: &mut Self,
        _proxy: &ZwpPointerGesturePinchV1,
        event: <ZwpPointerGesturePinchV1 as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
        match event {
            zwp_pointer_gesture_pinch_v1::Event::Begin { fingers, .. } => {
                state.gestures_manager.active_pinch = Some(crate::gestures::PinchGestureEvent {
                    fingers,
                    dx: 0.0,
                    dy: 0.0,
                    scale: 1.0,
                    rotation: 0.0,
                    phase: crate::gestures::GesturePhase::Begin,
                });
            }
            zwp_pointer_gesture_pinch_v1::Event::Update { dx, dy, scale, rotation, .. } => {
                let fingers = state.gestures_manager.active_pinch.as_ref().map(|p| p.fingers).unwrap_or(2);
                let evt = state.gestures_manager.handle_pinch_update(fingers, dx, dy, scale, rotation);
                let payload = format!("{{\"scale\":{},\"rotation\":{},\"dx\":{},\"dy\":{}}}", evt.scale, evt.rotation, evt.dx, evt.dy);
                let _ = state.runtime.trigger_callback_with_arg("on_pinch_gesture", &payload);
                let _ = state.request_redraw();
            }
            zwp_pointer_gesture_pinch_v1::Event::End { .. } => {
                state.gestures_manager.active_pinch = None;
                let _ = state.request_redraw();
            }
            _ => {}
        }
    }
}

impl Dispatch<ExtIdleNotifierV1, ()> for WaylandApp {
    fn event(
        _state: &mut Self,
        _proxy: &ExtIdleNotifierV1,
        _event: <ExtIdleNotifierV1 as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<ExtIdleNotificationV1, crate::idle::IdleNotificationData> for WaylandApp {
    fn event(
        state: &mut Self,
        _proxy: &ExtIdleNotificationV1,
        event: ext_idle_notification_v1::Event,
        data: &crate::idle::IdleNotificationData,
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
        match event {
            ext_idle_notification_v1::Event::Idled => {
                info!("Wayland compositor reported idle state on seat {} (timeout: {}ms)", data.seat_id, data.timeout_ms);
                let _ = state.idle_manager.on_idled(data.seat_id);
                state.runtime.set_idle(true);
                let _ = state.runtime.trigger_callback_with_arg("on_idle_state", "true");
            }
            ext_idle_notification_v1::Event::Resumed => {
                info!("Wayland compositor reported activity resumed on seat {}", data.seat_id);
                let _ = state.idle_manager.on_resumed(data.seat_id);
                state.runtime.set_idle(false);
                let _ = state.runtime.trigger_callback_with_arg("on_idle_state", "false");
                let _ = state.request_redraw();
            }
            _ => {}
        }
    }
}

impl Dispatch<ZwpIdleInhibitManagerV1, ()> for WaylandApp {
    fn event(
        _state: &mut Self,
        _proxy: &ZwpIdleInhibitManagerV1,
        _event: <ZwpIdleInhibitManagerV1 as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
    }
}

impl Dispatch<ZwpIdleInhibitorV1, ()> for WaylandApp {
    fn event(
        _state: &mut Self,
        _proxy: &ZwpIdleInhibitorV1,
        _event: <ZwpIdleInhibitorV1 as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {
    }
}

impl ProvidesRegistryState for WaylandApp {
    fn registry(&mut self) -> &mut RegistryState {
        &mut self.registry_state
    }
    registry_handlers![OutputState, SeatState];
}
