//! Zenith Wayland - Protocol bindings and layer-shell integration.
pub mod clipboard;
pub mod egl;
pub mod fractional_scale;
pub mod gestures;
pub mod headless;
pub mod ime;
pub mod idle;
pub mod monitor;
pub use zenith_render as render;

pub use clipboard::ClipboardManager;
pub use gestures::{GesturePhase, PinchGestureEvent, PointerGesturesManager, SwipeGestureEvent};
pub use headless::HeadlessEngine;
pub use idle::{IdleEvent, IdleManager, IdleNotificationData, IdleStatus};
pub use ime::{ComposeResult, XkbComposeTracker};
pub use monitor::{MonitorLifecycleManager, MonitorState, OutputMode};

use smithay_client_toolkit::{
    compositor::{CompositorHandler, CompositorState},
    data_device_manager::{
        data_device::DataDeviceHandler,
        data_offer::DataOfferHandler,
        data_source::DataSourceHandler,
        DataDeviceManagerState,
    },
    delegate_compositor, delegate_data_device, delegate_keyboard, delegate_layer, delegate_output,
    delegate_pointer, delegate_registry, delegate_seat, delegate_shm, delegate_subcompositor,
    output::{OutputHandler, OutputState},
    registry::{ProvidesRegistryState, RegistryState},
    registry_handlers,
    seat::{
        keyboard::Modifiers,
        Capability, SeatHandler, SeatState,
    },
    shell::{
        wlr_layer::{
            Anchor, KeyboardInteractivity, Layer, LayerShell, LayerShellHandler, LayerSurface,
            LayerSurfaceConfigure,
        },
        WaylandSurface,
    },
    shm::{
        slot::SlotPool,
        Shm, ShmHandler,
    },
    subcompositor::SubcompositorState,
};
use tracing::{error, info, warn};
use wayland_client::{
    globals::registry_queue_init,
    protocol::{wl_output, wl_shm, wl_surface},
    Connection, Dispatch, Proxy, QueueHandle,
};
use wayland_protocols::wp::fractional_scale::v1::client::wp_fractional_scale_manager_v1::WpFractionalScaleManagerV1;
use wayland_protocols::wp::fractional_scale::v1::client::wp_fractional_scale_v1::WpFractionalScaleV1;
use wayland_protocols::wp::viewporter::client::wp_viewport::WpViewport;
use wayland_protocols::wp::viewporter::client::wp_viewporter::WpViewporter;
use wayland_protocols::wp::pointer_gestures::zv1::client::{
    zwp_pointer_gesture_pinch_v1::{self, ZwpPointerGesturePinchV1},
    zwp_pointer_gesture_swipe_v1::{self, ZwpPointerGestureSwipeV1},
    zwp_pointer_gestures_v1::ZwpPointerGesturesV1,
};
use wayland_protocols::wp::cursor_shape::v1::client::{
    wp_cursor_shape_device_v1::{Shape, WpCursorShapeDeviceV1},
    wp_cursor_shape_manager_v1::WpCursorShapeManagerV1,
};
use wayland_protocols::ext::idle_notify::v1::client::{
    ext_idle_notification_v1::{self, ExtIdleNotificationV1},
    ext_idle_notifier_v1::ExtIdleNotifierV1,
};
use wayland_protocols::wp::idle_inhibit::zv1::client::{
    zwp_idle_inhibit_manager_v1::ZwpIdleInhibitManagerV1,
    zwp_idle_inhibitor_v1::ZwpIdleInhibitorV1,
};
use wayland_protocols::ext::session_lock::v1::client::{
    ext_session_lock_manager_v1::ExtSessionLockManagerV1,
    ext_session_lock_v1::{self, ExtSessionLockV1},
    ext_session_lock_surface_v1::{self, ExtSessionLockSurfaceV1},
};

/// Busca inicial de um overlay ao abrir: zerada, exceto o Launcher com
/// `launcher.clear_on_close = false`, que retoma a última busca.
pub fn reopen_search_query(overlay: &str, clear_on_close: Option<bool>, last: &str) -> String {
    if overlay.eq_ignore_ascii_case("launcher") && clear_on_close == Some(false) {
        last.to_string()
    } else {
        String::new()
    }
}

pub struct SessionLockSurface {
    pub output: wl_output::WlOutput,
    pub lock_surface: ExtSessionLockSurfaceV1,
    pub wl_surface: wl_surface::WlSurface,
    pub width: u32,
    pub height: u32,
    pub configured: bool,
    pub computed_boxes: Vec<zenith_layout::ComputedBox>,
    pub scratch_boxes: Vec<zenith_layout::ComputedBox>,
    pub canvas_cache: Vec<u8>,
    pub egl_surface: Option<crate::egl::EglSurface>,
    pub damage_ring: crate::render::damage::DamageRing<4>,
    pub frame_callback_pending: bool,
    pub layout_engine: LayoutEngine,
}

/// Borda da tela onde o dock fica (`dock.position`): a espessura é o eixo perpendicular à borda.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DockEdge {
    Bottom,
    Left,
    Right,
}

impl DockEdge {
    pub fn parse(s: Option<&str>) -> Self {
        match s.map(|s| s.to_ascii_lowercase()).as_deref() {
            Some("left") => DockEdge::Left,
            Some("right") => DockEdge::Right,
            _ => DockEdge::Bottom,
        }
    }

    pub fn is_vertical(self) -> bool {
        self != DockEdge::Bottom
    }

    pub fn anchor(self) -> Anchor {
        match self {
            DockEdge::Bottom => Anchor::BOTTOM | Anchor::LEFT | Anchor::RIGHT,
            DockEdge::Left => Anchor::LEFT | Anchor::TOP | Anchor::BOTTOM,
            DockEdge::Right => Anchor::RIGHT | Anchor::TOP | Anchor::BOTTOM,
        }
    }

    /// (largura, altura) pedidas à layer surface para a espessura `t` (0 = estica no eixo livre)
    pub fn size(self, t: u32) -> (u32, u32) {
        if self.is_vertical() { (t, 0) } else { (0, t) }
    }

    /// Faixa sensível do dock recolhido (16 px): os 3 px colados à borda da tela
    pub fn reveal_strip(self, len: i32) -> (i32, i32, i32, i32) {
        match self {
            DockEdge::Bottom => (0, 13, len, 3),
            DockEdge::Left => (0, 0, 3, len),
            DockEdge::Right => (13, 0, 3, len),
        }
    }
}

/// Leva as caixas do dock lateral para o "espaço de fileira" do algoritmo de ampliação horizontal
/// (borda da tela = base): Right só troca x↔y; Left também espelha, para crescer para a direita.
/// `to_row = false` desfaz. `surface_w` = largura da superfície do dock.
pub fn dock_row_space(boxes: &mut [zenith_layout::ComputedBox], edge: DockEdge, surface_w: f32, to_row: bool) {
    let mirror = edge == DockEdge::Left;
    let map = |x: f32, y: f32, w: f32, h: f32| -> [f32; 4] {
        if to_row {
            [y, if mirror { surface_w - x - w } else { x }, h, w]
        } else {
            [if mirror { surface_w - y - h } else { y }, x, h, w]
        }
    };
    for b in boxes {
        let [x, y, w, h] = map(b.x, b.y, b.width, b.height);
        (b.x, b.y, b.width, b.height) = (x, y, w, h);
        if let Some([cx, cy, cw, ch]) = b.clip_rect {
            b.clip_rect = Some(map(cx, cy, cw, ch));
        }
    }
}

#[derive(Default)]
pub struct SessionLockState {
    pub manager: Option<ExtSessionLockManagerV1>,
    pub lock: Option<ExtSessionLockV1>,
    pub surfaces: Vec<SessionLockSurface>,
    pub locked: bool,
}

/// Swizzles a tiny-skia RGBA byte slice into Wayland Argb8888 memory layout (BGRA little-endian).
#[inline]
pub fn copy_rgba_to_argb8888(dst: &mut [u8], src: &[u8]) {
    let len = dst.len().min(src.len());
    let chunks = len / 4;
    for i in 0..chunks {
        let idx = i * 4;
        let r = src[idx];
        let g = src[idx + 1];
        let b = src[idx + 2];
        let a = src[idx + 3];
        dst[idx] = b;
        dst[idx + 1] = g;
        dst[idx + 2] = r;
        dst[idx + 3] = a;
    }
}

/// Swizzles a tiny-skia RGBA subregion into Wayland Argb8888 memory layout restricted to damage rect.
#[inline]
#[allow(clippy::too_many_arguments)]
pub fn copy_rgba_to_argb8888_rect(
    dst: &mut [u8],
    src: &[u8],
    width: usize,
    height: usize,
    rx: usize,
    ry: usize,
    rw: usize,
    rh: usize,
) {
    let row_bytes = width * 4;
    let end_y = (ry + rh).min(height);
    let end_x = (rx + rw).min(width);
    for y in ry..end_y {
        let row_start = y * row_bytes;
        for x in rx..end_x {
            let idx = row_start + x * 4;
            if idx + 3 < dst.len() && idx + 3 < src.len() {
                dst[idx] = src[idx + 2];
                dst[idx + 1] = src[idx + 1];
                dst[idx + 2] = src[idx];
                dst[idx + 3] = src[idx + 3];
            }
        }
    }
}

pub type FocusedInputState = (String, usize, Option<(usize, usize)>);

impl Dispatch<ExtSessionLockManagerV1, ()> for WaylandApp {
    fn event(
        _state: &mut Self,
        _proxy: &ExtSessionLockManagerV1,
        _event: <ExtSessionLockManagerV1 as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
    ) {}
}

impl Dispatch<ExtSessionLockV1, ()> for WaylandApp {
    fn event(
        state: &mut Self,
        proxy: &ExtSessionLockV1,
        event: ext_session_lock_v1::Event,
        _data: &(),
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
    ) {
        match event {
            ext_session_lock_v1::Event::Locked => {
                info!("ext-session-lock-v1: session successfully locked by compositor");
                state.session_lock.locked = true;
                let _ = state.draw_lock_surfaces();
            }
            ext_session_lock_v1::Event::Finished => {
                info!("ext-session-lock-v1: session lock finished");
                proxy.destroy();
                state.session_lock.lock = None;
                state.session_lock.locked = false;
                state.session_lock.surfaces.clear();
            }
            _ => {}
        }
    }
}

impl Dispatch<ExtSessionLockSurfaceV1, ()> for WaylandApp {
    fn event(
        state: &mut Self,
        proxy: &ExtSessionLockSurfaceV1,
        event: ext_session_lock_surface_v1::Event,
        _data: &(),
        _conn: &Connection,
        _qh: &QueueHandle<Self>,
    ) {
        if let ext_session_lock_surface_v1::Event::Configure { serial, width, height } = event {
            proxy.ack_configure(serial);
            for surf in &mut state.session_lock.surfaces {
                if &surf.lock_surface == proxy {
                    surf.width = width;
                    surf.height = height;
                    surf.configured = true;
                    break;
                }
            }
            let _ = state.draw_lock_surfaces();
        }
    }
}

impl Dispatch<WpCursorShapeManagerV1, ()> for WaylandApp {
    fn event(
        _state: &mut Self,
        _proxy: &WpCursorShapeManagerV1,
        _event: <WpCursorShapeManagerV1 as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {}
}

impl Dispatch<WpCursorShapeDeviceV1, ()> for WaylandApp {
    fn event(
        _state: &mut Self,
        _proxy: &WpCursorShapeDeviceV1,
        _event: <WpCursorShapeDeviceV1 as Proxy>::Event,
        _data: &(),
        _conn: &Connection,
        _qhandle: &QueueHandle<Self>,
    ) {}
}

use zenith_layout::{LayoutEngine, UiNode};
use zenith_runtime::LuauRuntime;

/// Default Luau script to configure the status bar interface.
pub const DEFAULT_LUAU_SCRIPT: &str = r##"
return Zenith.Box({
    direction = "row",
    height = 38,
    padding = { x = 12, y = 4 },
    gap = 12,
    background = Zenith.hex("#12131cF6"),
    border_color = Zenith.hex("#7c4dff"),
    border_width = 1,
    children = {
        Zenith.Box({
            padding = { x = 10, y = 4 },
            border_radius = 6,
            background = Zenith.hex("#7c4dff"),
            children = {
                Zenith.Text({ text = "ZENITH v2", font_size = 12, color = Zenith.hex("#FFFFFF") })
            }
        }),
        Zenith.Box({
            padding = { x = 20, y = 4 },
            border_radius = 6,
            background = Zenith.hex("#252839CC"),
            border_color = Zenith.hex("#3b3f58"),
            border_width = 1,
            children = {
                Zenith.Text({ text = "Rust + Luau + Smithay", font_size = 12, color = Zenith.hex("#e0e2ee") })
            }
        }),
        Zenith.Box({
            padding = { x = 12, y = 4 },
            border_radius = 6,
            background = Zenith.hex("#1f2130"),
            children = {
                Zenith.Text({ text = "100% | 144Hz", font_size = 12, color = Zenith.hex("#a6accd") })
            }
        })
    }
})
"##;

/// Contextual popup overlay window.
pub struct PopupWindow {
    pub id: String,
    pub script: String,
    pub surface: LayerSurface,
    pub width: u32,
    pub height: u32,
    pub configured: bool,
    pub root_ui: UiNode,
    pub computed_boxes: Vec<zenith_layout::ComputedBox>,
    pub scratch_boxes: Vec<zenith_layout::ComputedBox>,
    pub canvas_cache: Vec<u8>,
    pub egl_surface: Option<crate::egl::EglSurface>,
    pub scale_tracker: Option<crate::fractional_scale::SurfaceScaleTracker>,
    pub spring: Option<zenith_core::SpringAnimation>,
    pub closing: bool,
    pub damage_ring: crate::render::damage::DamageRing<4>,
    pub frame_callback_pending: bool,
    pub layout_engine: LayoutEngine,
    pub last_frame_instant: Option<std::time::Instant>,
    /// Escala de toda a interface do overlay (`Zenith.Window{ ui_scale }`); superfície já ampliada
    pub ui_scale: f32,
    /// Caixa com foco de teclado (índice em `computed_boxes`); None = navegação pelo mouse
    pub focus_box: Option<usize>,
    /// Transições de entrada: ordem do container → (hash da chave, início)
    pub transitions: std::collections::HashMap<u32, (u64, std::time::Instant)>,
    /// Caixas com `animate = true` em curso (zenith_layout::apply_layout_animations)
    pub layout_anims: std::collections::HashMap<u64, zenith_layout::LayoutAnim>,
    /// Primeiro layout já registrou as chaves (abrir o overlay não anima a página de novo)
    pub transitions_primed: bool,
    /// Arraste em curso (botão pressionado sobre caixa com `drag_id`)
    pub drag: Option<DragState>,
}

/// Arraste iniciado sobre uma caixa com `drag_id`; vira soltura após mover > 5 px
#[derive(Debug, Clone)]
pub struct DragState {
    pub id: std::sync::Arc<str>,
    pub source: usize,
    pub origin: (f64, f64),
    pub active: bool,
    /// Clique da caixa de origem: executado no release se não houve arraste
    pub click: Option<std::sync::Arc<str>>,
}

impl Drop for PopupWindow {
    fn drop(&mut self) {
        self.egl_surface = None;
        self.scale_tracker = None;
    }
}

/// Individual Layer Shell bar window instance attached to a Wayland output.
pub struct BarInstance {
    pub output: Option<wl_output::WlOutput>,
    pub output_name: String,
    pub surface: LayerSurface,
    pub width: u32,
    pub height: u32,
    pub applied_anchor: Anchor,
    pub applied_exclusive_zone: i32,
    pub configured: bool,
    pub is_hidden: bool,
    pub computed_boxes: Vec<zenith_layout::ComputedBox>,
    pub scratch_boxes: Vec<zenith_layout::ComputedBox>,
    pub canvas_cache: Vec<u8>,
    pub egl_surface: Option<crate::egl::EglSurface>,
    pub scale_tracker: Option<crate::fractional_scale::SurfaceScaleTracker>,
    pub damage_ring: crate::render::damage::DamageRing<4>,
    pub frame_callback_pending: bool,
    pub layout_engine: LayoutEngine,
    /// Árvore Luau desta barra: "bar" na primeira, "bar@<saída>" nas demais (cada uma avaliada com
    /// `Zenith.current_output()` da própria saída: workspaces por monitor)
    pub tree_id: String,
    /// Caixas com `animate = true` em curso (zenith_layout::apply_layout_animations)
    pub layout_anims: std::collections::HashMap<u64, zenith_layout::LayoutAnim>,
}

impl Drop for BarInstance {
    fn drop(&mut self) {
        self.egl_surface = None;
        self.scale_tracker = None;
    }
}

/// Main application state for Wayland event handling.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum TooltipSurface {
    Popup,
    Osd,
    Dock,
    Bar(usize),
}

pub struct WaylandApp {
    pub registry_state: RegistryState,
    pub output_state: OutputState,
    pub seat_state: SeatState,
    pub compositor_state: CompositorState,
    pub subcompositor_state: SubcompositorState,
    pub fractional_scale_mgr: crate::fractional_scale::FractionalScaleManager,
    pub shm: Shm,
    pub pool: SlotPool,
    pub egl_context: Option<std::sync::Arc<crate::egl::EglContext>>,
    pub gles_renderer: Option<crate::render::GlesRenderer>,
    pub layer_shell: LayerShell,
    pub bars: Vec<BarInstance>,
    /// Assinatura dos parâmetros que exigem recriar as superfícies da barra (camada, monitores).
    bar_surface_sig: String,
    pub popup: Option<PopupWindow>,
    pub osd: Option<PopupWindow>,
    pub dock: Option<PopupWindow>,
    pub dock_autohide: bool,
    pub dock_hovered: bool,
    pub dock_hidden: bool,
    pub dock_last_leave: Option<std::time::Instant>,
    /// Saída e borda com que a superfície atual do dock foi criada (mudou → recria)
    pub dock_placement: (Option<String>, DockEdge),
    pub bar_autohide: bool,
    pub bar_hovered: bool,
    pub bar_hidden: bool,
    pub bar_last_leave: Option<std::time::Instant>,
    pub pointer: Option<wayland_client::protocol::wl_pointer::WlPointer>,
    pub keyboard: Option<wayland_client::protocol::wl_keyboard::WlKeyboard>,
    pub pointer_pos: (f64, f64),
    /// Superfície sob o cursor (None após Leave): só ela recebe estado de hover
    pub pointer_surface: Option<wayland_client::protocol::wl_surface::WlSurface>,
    pub width: u32,
    pub height: u32,
    pub screen_width: u32,
    pub screen_height: u32,
    pub configured: bool,
    pub running: bool,
    pub runtime: LuauRuntime,
    pub root_ui: UiNode,
    pub bar_script: String,
    pub font_system: cosmic_text::FontSystem,
    pub cursor_measure_buffer: cosmic_text::Buffer,
    pub swash_cache: cosmic_text::SwashCache,
    pub overlay_path_cache: std::collections::HashMap<String, std::path::PathBuf>,
    pub qh: QueueHandle<Self>,
    pub inspect_mode: bool,
    pub modifiers: Modifiers,
    pub pointer_pressed: bool,
    pub clipboard_manager: ClipboardManager,
    pub compose_tracker: XkbComposeTracker,
    pub pam_auth_rx: Option<std::sync::mpsc::Receiver<bool>>,
    pub active_dragging_slider: Option<String>,
    pub monitor_manager: MonitorLifecycleManager,
    pub gestures_manager: PointerGesturesManager,
    pub idle_manager: crate::idle::IdleManager,
    pub cursor_shape_mgr: Option<WpCursorShapeManagerV1>,
    pub cursor_shape_device: Option<WpCursorShapeDeviceV1>,

    pub last_pointer_enter_serial: Option<u32>,
    pub current_cursor_shape: Option<Shape>,
    pub tooltip_hover: Option<((TooltipSurface, usize), std::time::Instant)>,
    /// Prazo de fechamento automático do popup atual (`auto_close_ms` do `Zenith.Window`).
    pub popup_deadline: Option<std::time::Instant>,
    /// Prazo de fechamento automático do slot independente de OSD/Toast.
    pub osd_deadline: Option<std::time::Instant>,
    pub session_lock: SessionLockState,
    pub needs_redraw_bars: bool,
    pub needs_redraw_popup: bool,
    pub needs_redraw_osd: bool,
    pub needs_redraw_dock: bool,
    pub dock_magnification: zenith_core::MagnificationModel,
    pub dock_spring_tracker: zenith_core::MagnificationSpringTracker,
    /// Última busca do Launcher ao fechar (reaberta com `launcher.clear_on_close = false`).
    pub launcher_last_query: String,
}

impl WaylandApp {
    /// Initialize the Wayland connection, registries, Luau runtime, and layer shell bar.
    pub fn init() -> Result<(Self, Connection, wayland_client::EventQueue<Self>), Box<dyn std::error::Error>> {
        let conn = Connection::connect_to_env()?;
        let (globals, event_queue) = registry_queue_init(&conn)?;
        let qh = event_queue.handle();

        let compositor_state = CompositorState::bind(&globals, &qh)?;
        let subcompositor_state = SubcompositorState::bind(compositor_state.wl_compositor().clone(), &globals, &qh)?;
        let layer_shell = LayerShell::bind(&globals, &qh)?;
        let shm = Shm::bind(&globals, &qh)?;
        let pool = SlotPool::new(1920 * 600 * 4, &shm)?;

        let mut fractional_scale_mgr = crate::fractional_scale::FractionalScaleManager::new();
        if let Ok(mgr) = globals.bind::<WpFractionalScaleManagerV1, _, _>(&qh, 1..=1, ()) {
            fractional_scale_mgr.manager = Some(mgr);
        }
        if let Ok(vp) = globals.bind::<WpViewporter, _, _>(&qh, 1..=1, ()) {
            fractional_scale_mgr.viewporter = Some(vp);
        }

        let seat_state = SeatState::new(&globals, &qh);
        let runtime = LuauRuntime::new()?;
        let root_ui = runtime.eval_ui_for_tree("bar", DEFAULT_LUAU_SCRIPT)?;

        let mut gestures_manager = PointerGesturesManager::new();
        if let Ok(gestures) = globals.bind::<ZwpPointerGesturesV1, _, _>(&qh, 1..=3, ()) {
            gestures_manager.gestures_global = Some(gestures);
        }
        let monitor_manager = MonitorLifecycleManager::new();

        let mut idle_manager = crate::idle::IdleManager::new();
        if let Ok(notifier) = globals.bind::<ExtIdleNotifierV1, _, _>(&qh, 1..=1, ()) {
            info!("Bound ext_idle_notifier_v1 protocol for idle power-saving");
            idle_manager.notifier = Some(notifier);
        }
        if let Ok(inhibit_mgr) = globals.bind::<ZwpIdleInhibitManagerV1, _, _>(&qh, 1..=1, ()) {
            info!("Bound zwp_idle_inhibit_manager_v1 protocol for idle inhibition");
            idle_manager.inhibit_manager = Some(inhibit_mgr);
        }
        for seat in seat_state.seats() {
            idle_manager.register_seat(&seat, &qh);
        }

        let mut cursor_shape_mgr = None;
        if let Ok(mgr) = globals.bind::<WpCursorShapeManagerV1, _, _>(&qh, 1..=1, ()) {
            cursor_shape_mgr = Some(mgr);
        }

        // GPU é opt-in (ZENITH_RENDERER=gpu): o caminho GLES ainda não desenha texto (2026-11-10);
        // padrão = SHM tiny-skia, que é o pipeline validado no desktop.
        let use_gpu = std::env::var("ZENITH_RENDERER").is_ok_and(|v| v.eq_ignore_ascii_case("gpu"));
        let (egl_context, gles_renderer) = if !use_gpu {
            info!("Renderer SHM tiny-skia (ZENITH_RENDERER=gpu ativa o pipeline EGL/GLES experimental)");
            (None, None)
        } else { unsafe {
            let display_ptr = conn.backend().display_ptr() as *mut std::ffi::c_void;
            match crate::egl::EglContext::new(display_ptr) {
                Ok(ctx) => {
                    let ctx = std::sync::Arc::new(ctx);
                    match crate::render::GlesRenderer::new(ctx.gl.clone()) {
                        Ok(renderer) => {
                            info!("Wayland EGL + OpenGL ES 3.0 hardware acceleration initialized successfully");
                            (Some(ctx), Some(renderer))
                        }
                        Err(e) => {
                            tracing::warn!("Failed to initialize GLES 3.0 renderer, falling back to SHM tiny-skia: {}", e);
                            (None, None)
                        }
                    }
                }
                Err(e) => {
                    tracing::warn!("Failed to initialize Wayland EGL context, falling back to SHM tiny-skia: {}", e);
                    (None, None)
                }
            }
        } };

        let mut clipboard_manager = ClipboardManager::new();
        if let Ok(ddm) = DataDeviceManagerState::bind(&globals, &qh) {
            if let Some(first_seat) = seat_state.seats().next() {
                clipboard_manager.data_device = Some(ddm.get_data_device(&qh, &first_seat));
            }
            clipboard_manager.manager_state = Some(ddm);
        }

        let mut session_lock = SessionLockState::default();
        if let Ok(lock_mgr) = globals.bind::<ExtSessionLockManagerV1, _, _>(&qh, 1..=1, ()) {
            info!("Bound ext_session_lock_manager_v1 protocol for secure Wayland session locking");
            session_lock.manager = Some(lock_mgr);
        }

        let mut app = Self {
            registry_state: RegistryState::new(&globals),
            output_state: OutputState::new(&globals, &qh),
            seat_state,
            compositor_state,
            subcompositor_state,
            fractional_scale_mgr,
            shm,
            pool,
            egl_context,
            gles_renderer,
            layer_shell,
            bars: Vec::new(),
            bar_surface_sig: String::new(),
            popup: None,
            osd: None,
            dock: None,
            dock_autohide: false,
            dock_hovered: false,
            dock_hidden: false,
            dock_last_leave: None,
            dock_placement: (None, DockEdge::Bottom),
            bar_autohide: false,
            bar_hovered: false,
            bar_hidden: false,
            bar_last_leave: None,
            pointer: None,
            keyboard: None,
            pointer_pos: (0.0, 0.0),
            pointer_surface: None,
            width: 1920,
            height: 42,
            screen_width: 1366,
            screen_height: 768,
            configured: false,
            running: true,
            runtime,
            root_ui,
            bar_script: DEFAULT_LUAU_SCRIPT.to_string(),
            font_system: cosmic_text::FontSystem::new(),
            cursor_measure_buffer: cosmic_text::Buffer::new_empty(cosmic_text::Metrics::new(14.0, 14.0 * 1.3)),
            swash_cache: cosmic_text::SwashCache::new(),
            overlay_path_cache: std::collections::HashMap::new(),
            qh: qh.clone(),
            inspect_mode: false,
            modifiers: Modifiers::default(),
            pointer_pressed: false,
            clipboard_manager,
            compose_tracker: XkbComposeTracker::new(),
            pam_auth_rx: None,
            active_dragging_slider: None,
            monitor_manager,
            gestures_manager,
            idle_manager,
            cursor_shape_mgr,
            cursor_shape_device: None,
            last_pointer_enter_serial: None,
            current_cursor_shape: None,
            tooltip_hover: None,
            popup_deadline: None,
            osd_deadline: None,
            session_lock,
            needs_redraw_bars: false,
            needs_redraw_popup: false,
            needs_redraw_osd: false,
            needs_redraw_dock: false,
            dock_magnification: zenith_core::MagnificationModel::new(zenith_core::MagnificationConfig::default()),
            dock_spring_tracker: zenith_core::MagnificationSpringTracker::new(16),
            launcher_last_query: String::new(),
        };

        app.sync_dock_magnification();
        app.height = app.get_bar_height();
        app.create_bar(&qh)?;

        Ok((app, conn, event_queue))
    }

    /// Returns the target bar height from runtime storage schema (supporting compact mode and geometry tokens).
    /// Computes the active Wayland exclusive zone based on auto-hide, window collision, and user preference.
    pub fn compute_effective_exclusive_zone(&self) -> i32 {
        let exclusive_setting = self.runtime.storage.get("bar.exclusive_zone")
            .and_then(|v| v.as_bool())
            .unwrap_or(true);

        if !exclusive_setting {
            return 0;
        }

        let target_bar_h = self.get_bar_height() as i32;

        // In auto-hide, when the bar is hidden, release exclusive zone (0) so windows expand to 100% screen
        if self.bar_hidden {
            return 0;
        }

        // When the bar is visible (at rest or revealed via hover), reserve exclusive zone dynamically
        target_bar_h
    }

    pub fn get_bar_height(&self) -> u32 {
        let num = |key: &str, default: u32| -> u32 {
            self.runtime.storage.get(key)
                .and_then(|v| v.as_u64().map(|n| n as u32).or_else(|| v.as_f64().map(|f| f.round().max(0.0) as u32)))
                .unwrap_or(default)
        };
        // Superfície = altura da barra + margens externa/interna (o Luau espelha as margens no rodapé).
        num("bar.geometry.height", 36) + num("bar.geometry.margin_top", 0) + num("bar.geometry.margin_bottom", 0)
    }

    /// Returns the target dock height from runtime storage schema.
    /// Returns the target bar anchor from runtime storage schema (supporting top vs bottom position).
    pub fn get_bar_anchor(&self) -> Anchor {
        let is_bottom = self.runtime.storage.get("bar.position")
            .map(|v| match v {
                serde_json::Value::String(ref s) => s.eq_ignore_ascii_case("bottom"),
                _ => false,
            })
            .unwrap_or(false);

        if is_bottom {
            Anchor::BOTTOM | Anchor::LEFT | Anchor::RIGHT
        } else {
            Anchor::TOP | Anchor::LEFT | Anchor::RIGHT
        }
    }

    pub fn get_dock_height(&self) -> u32 {
        let val_to_u32 = |v: &serde_json::Value| -> Option<u32> {
            v.as_u64().map(|n| n as u32).or_else(|| v.as_f64().map(|f| f.round() as u32))
        };
        self.runtime.storage.get("dock.height").as_ref().and_then(val_to_u32).unwrap_or(58)
    }

    /// Securely locks the Wayland desktop session via `ext-session-lock-v1` if supported,
    /// falling back to exclusive overlay popup.
    pub fn lock_session(&mut self) {
        self.clipboard_manager.set_locked(true);
        self.set_lock_auth_state(false, true);
        self.runtime.set_focused_input(None);
        self.destroy_popup_immediately();

        if let Some(ref mgr) = self.session_lock.manager {
            if self.session_lock.lock.is_none() {
                info!("Requesting compositor session lock via ext-session-lock-v1");
                let lock = mgr.lock(&self.qh, ());
                self.session_lock.surfaces.clear();
                for out in self.output_state.outputs() {
                    let wl_surface = self.compositor_state.create_surface(&self.qh);
                    let lock_surf = lock.get_lock_surface(&wl_surface, &out, &self.qh, ());
                    self.session_lock.surfaces.push(SessionLockSurface {
                        output: out,
                        lock_surface: lock_surf,
                        wl_surface,
                        width: 0,
                        height: 0,
                        configured: false,
                        computed_boxes: Vec::new(),
                        scratch_boxes: Vec::new(),
                        canvas_cache: Vec::new(),
                        egl_surface: None,
                        damage_ring: crate::render::damage::DamageRing::new(),
                        frame_callback_pending: false,
                        layout_engine: LayoutEngine::new(),
                    });
                }
                self.session_lock.lock = Some(lock);
                return;
            }
        }
        // Sem ext-session-lock-v1: overlay LockScreen.luau, se existir. Se não houver overlay, nunca
        // falha aberto em silêncio — delega ao locker da sessão (logind → hypridle/hyprlock).
        if let Err(e) = self.open_popup("LockScreen") {
            warn!("Lock sem ext-session-lock e sem overlay LockScreen ({}); delegando a `loginctl lock-session`", e);
            self.clipboard_manager.set_locked(false);
            match std::process::Command::new("loginctl").arg("lock-session").spawn() {
                Ok(child) => zenith_core::process::reap_child(child),
                Err(e) => error!("Falha ao bloquear a sessão via loginctl: {}", e),
            }
        }
    }

    /// Unlocks the session, destroying compositor lock and dismissing lockscreen.
    pub fn unlock_session(&mut self) {
        self.clipboard_manager.set_locked(false);
        if let Some(lock) = self.session_lock.lock.take() {
            info!("Unlocking and destroying ext-session-lock-v1 session");
            lock.unlock_and_destroy();
            self.session_lock.locked = false;
            self.session_lock.surfaces.clear();
        }
        let _ = zenith_services::HyprlandService::dispatch("submap", "reset");
        self.close_popup();
    }

    /// Creates a layer surface bar for a specific Wayland output (or default if None).
    pub fn create_bar_for_output(
        &mut self,
        output: Option<&wl_output::WlOutput>,
        output_name: &str,
    ) -> Result<(), Box<dyn std::error::Error>> {
        let autohide = self.runtime.storage.get("bar.autoHide").and_then(|v| v.as_bool()).unwrap_or(false);
        self.bar_autohide = autohide;
        self.height = self.get_bar_height();
        self.bar_hovered = false;
        self.bar_hidden = false;
        self.bar_last_leave = None;

        let wl_surface = self.compositor_state.create_surface(&self.qh);
        let layer_str = self.runtime.storage.get("bar.layer")
            .and_then(|v| match v {
                serde_json::Value::String(s) => Some(s),
                _ => None,
            })
            .unwrap_or_else(|| "top".to_string());
        let target_layer = match layer_str.to_lowercase().as_str() {
            "bottom" => Layer::Bottom,
            "overlay" => Layer::Overlay,
            _ => Layer::Top,
        };
        let layer_surface = self.layer_shell.create_layer_surface(
            &self.qh,
            wl_surface,
            target_layer,
            Some("zenith-bar"),
            output,
        );

        let initial_anchor = self.get_bar_anchor();
        let initial_ez = self.height as i32;
        layer_surface.set_anchor(initial_anchor);
        layer_surface.set_size(0, self.height);
        layer_surface.set_exclusive_zone(initial_ez);
        layer_surface.set_keyboard_interactivity(KeyboardInteractivity::None);

        // Bar spans the full screen width (edge-to-edge status bar)
        layer_surface.set_margin(0, 0, 0, 0);

        layer_surface.commit();
        info!("Layer surface created for zenith-bar on output '{}' (height={}, autohide={})", output_name, self.height, autohide);

        let scale_tracker = Some(self.fractional_scale_mgr.attach_surface(&self.qh, layer_surface.wl_surface()));

        let tree_id = if self.bars.is_empty() { "bar".to_string() } else { format!("bar@{}", output_name) };
        self.bars.push(BarInstance {
            tree_id,
            layout_anims: std::collections::HashMap::new(),
            output: output.cloned(),
            output_name: output_name.to_string(),
            surface: layer_surface,
            width: self.width,
            height: self.height,
            applied_anchor: initial_anchor,
            applied_exclusive_zone: initial_ez,
            configured: false,
            is_hidden: false,
            computed_boxes: Vec::new(),
            scratch_boxes: Vec::new(),
            canvas_cache: Vec::new(),
            egl_surface: None,
            scale_tracker,
            damage_ring: crate::render::damage::DamageRing::new(),
            frame_callback_pending: false,
            layout_engine: LayoutEngine::new(),
        });

        let _ = self.update_bar_visibility();

        Ok(())
    }

    /// `bar.monitor_mode`: "all" (uma barra por monitor) ou "primary" (só no primário).
    pub fn bar_monitor_mode(&self) -> String {
        self.runtime.storage.get("bar.monitor_mode")
            .and_then(|v| v.as_str().map(str::to_lowercase))
            .filter(|m| m == "primary")
            .unwrap_or_else(|| "all".to_string())
    }

    /// Monitor primário: id 0 no Hyprland; fora dele (ou sem correspondência), o primeiro output.
    pub fn primary_output_name(output_names: &[String]) -> Option<String> {
        let hypr_primary = zenith_services::HyprlandService::monitors()
            .into_iter()
            .find(|m| m.id == 0)
            .map(|m| m.name)
            .filter(|n| output_names.contains(n));
        hypr_primary.or_else(|| output_names.first().cloned())
    }

    /// Garante exatamente as barras desejadas para os outputs conectados (sem "adotar" a barra
    /// padrão criada antes dos outputs serem conhecidos: o compositor pode tê-la posto em outro monitor).
    pub fn reconcile_bars(&mut self, removed: Option<&wl_output::WlOutput>) {
        let outputs: Vec<(wl_output::WlOutput, String)> = self
            .output_state
            .outputs()
            .filter(|o| Some(o) != removed)
            .filter_map(|o| {
                let name = self.output_state.info(&o)?.name?;
                Some((o, name))
            })
            .collect();
        if outputs.is_empty() {
            if self.bars.is_empty() {
                let _ = self.create_bar_for_output(None, "default");
            }
            return;
        }
        let wanted: Vec<(wl_output::WlOutput, String)> = if self.bar_monitor_mode() == "primary" {
            let names: Vec<String> = outputs.iter().map(|(_, n)| n.clone()).collect();
            let primary = Self::primary_output_name(&names);
            outputs.into_iter().filter(|(_, n)| Some(n) == primary.as_ref()).collect()
        } else {
            outputs
        };
        self.bars.retain(|b| b.output.as_ref().is_some_and(|o| wanted.iter().any(|(w, _)| w == o)));
        for (output, name) in wanted {
            if !self.bars.iter().any(|b| b.output.as_ref() == Some(&output)) {
                if let Err(e) = self.create_bar_for_output(Some(&output), &name) {
                    error!("Failed to create bar for output '{}': {}", name, e);
                }
            }
        }
    }

    /// Recria as barras quando camada (`bar.layer`) ou `bar.monitor_mode` mudam em runtime
    /// (a camada de uma layer surface é fixada na criação).
    fn sync_bar_surfaces(&mut self) {
        let layer = self.runtime.storage.get("bar.layer")
            .and_then(|v| v.as_str().map(str::to_lowercase))
            .unwrap_or_else(|| "top".to_string());
        let sig = format!("{}|{}", layer, self.bar_monitor_mode());
        if self.bar_surface_sig.is_empty() {
            self.bar_surface_sig = sig;
            return;
        }
        if sig != self.bar_surface_sig {
            info!("Configuração de superfície da barra mudou ({} → {}); recriando barras", self.bar_surface_sig, sig);
            self.bar_surface_sig = sig;
            self.bars.clear();
            self.reconcile_bars(None);
        }
    }

    /// Creates the top status bar layer surface.
    pub fn create_bar(&mut self, _qh: &QueueHandle<Self>) -> Result<(), Box<dyn std::error::Error>> {
        self.create_bar_for_output(None, "default")
    }

    /// Dynamically syncs margins with current Hyprland gaps_out setting across all active bars.
    pub fn sync_gaps(&mut self) {
        // Status bar stays edge-to-edge (no side margins)
        for bar in &self.bars {
            bar.surface.set_margin(0, 0, 0, 0);
            bar.surface.commit();
        }
    }

    /// Polls completed background workers and triggers Promise resolution callbacks.
    pub fn poll_async_tasks(&mut self) -> Result<usize, Box<dyn std::error::Error>> {
        let mut count = self.runtime.poll_async_events()?;
        if let Some(ref rx) = self.pam_auth_rx {
            if let Ok(success) = rx.try_recv() {
                self.pam_auth_rx = None;
                self.set_lock_auth_state(false, success);
                if success {
                    self.runtime.record_lock_success();
                    self.runtime.clear_lock_password();
                    self.runtime.set_search_query("");
                    self.unlock_session();
                } else {
                    self.runtime.record_lock_failure();
                    self.runtime.clear_lock_password();
                    self.runtime.set_search_query("");
                    if self.session_lock.locked {
                        let _ = self.draw_lock_surfaces();
                    } else if let Some(ref p) = self.popup {
                        let id = p.id.clone();
                        let _ = self.reload_popup(&id);
                    }
                }
                count += 1;
            }
        }
        Ok(count)
    }

    /// Dispatches an asynchronous PAM authentication check in a background worker thread.
    pub fn start_pam_auth(&mut self, password: &str) {
        let mut pwd = password.as_bytes().to_vec();
        let (tx, rx) = std::sync::mpsc::channel();
        self.pam_auth_rx = Some(rx);
        self.set_lock_auth_state(true, false);
        if self.session_lock.locked {
            let _ = self.draw_lock_surfaces();
        }
        std::thread::spawn(move || {
            let pwd_str = String::from_utf8_lossy(&pwd);
            let res = verify_pam_password_sync(&pwd_str);
            pwd.fill(0);
            let _ = tx.send(res);
        });
    }

    /// Estado da autenticação para a LockScreen.luau: `ephemeral:lock.authenticating` (PAM em
    /// andamento) e `ephemeral:lock.failures` (falhas seguidas; zera no sucesso e a cada bloqueio).
    pub fn set_lock_auth_state(&mut self, authenticating: bool, success: bool) {
        let s = &self.runtime.storage;
        let _ = s.set("ephemeral:lock.authenticating", serde_json::Value::Bool(authenticating));
        if !authenticating {
            let failures = if success {
                0
            } else {
                s.get("ephemeral:lock.failures").and_then(|v| v.as_u64()).unwrap_or(0) + 1
            };
            let _ = s.set("ephemeral:lock.failures", serde_json::Value::from(failures));
        }
    }

    /// Evaluates arbitrary Luau code via the embedded runtime (used by REPL).
    pub fn eval_code(&self, code: &str) -> Result<String, Box<dyn std::error::Error>> {
        let res = self.runtime.eval_code(code)?;
        Ok(res)
    }

    /// Toggles or sets visual inspection mode (displaying Taffy bounding boxes & telemetry).
    pub fn set_inspect_mode(&mut self, enabled: bool) {
        self.inspect_mode = enabled;
        if let Some(ref mut gles) = self.gles_renderer {
            gles.inspect_mode = enabled;
        }
    }

    /// Inhibit idle when media is playing or fullscreen presentation is active.
    pub fn inhibit_idle(&mut self, reason: &str) -> bool {
        let surface = if let Some(bar) = self.bars.first() {
            Some(bar.surface.wl_surface().clone())
        } else if let Some(ref popup) = self.popup {
            Some(popup.surface.wl_surface().clone())
        } else {
            self.dock.as_ref().map(|dock| dock.surface.wl_surface().clone())
        };

        let ok = if let Some(surf) = surface {
            self.idle_manager.inhibit_idle(&surf, &self.qh, reason)
        } else {
            self.idle_manager.active_inhibitors.insert(reason.to_string());
            false
        };
        self.publish_idle_inhibitors();
        ok
    }

    /// Release idle inhibition for a given reason tag.
    pub fn uninhibit_idle(&mut self, reason: &str) -> bool {
        let removed = self.idle_manager.uninhibit_idle(reason);
        self.publish_idle_inhibitors();
        removed
    }

    /// Espelha os motivos de inibição ativos em `ephemeral:idle_inhibitors` (widget caffeine).
    fn publish_idle_inhibitors(&self) {
        let mut reasons: Vec<&String> = self.idle_manager.active_inhibitors.iter().collect();
        reasons.sort();
        let val = serde_json::Value::Array(reasons.into_iter().map(|r| serde_json::Value::String(r.clone())).collect());
        let _ = self.runtime.storage.set("ephemeral:idle_inhibitors", val);
    }

    /// Check if session is currently idle.
    #[inline]
    pub fn is_idle(&self) -> bool {
        self.idle_manager.is_idle()
    }

    /// Check if idle inhibition is active.
    #[inline]
    pub fn is_idle_inhibited(&self) -> bool {
        self.idle_manager.is_inhibited()
    }

    /// Checks if animations or periodic rendering should be paused to conserve CPU/GPU energy.
    #[inline]
    pub fn should_pause_animations(&self) -> bool {
        self.idle_manager.should_pause_animations() || self.monitor_manager.should_pause_rendering()
    }

    /// Requests an optimized redraw of the active bar, popup and dock surfaces via VSync frame callbacks.
    /// Redesenha só as superfícies cuja caixa sob o cursor (com estilo de hover) mudou. Relayout do
    /// root_ui já avaliado (sem reavaliar Luau); o hover em si é aplicado nos caminhos de draw.
    pub fn update_hover(&mut self) {
        let pos = (self.pointer_pos.0 as f32, self.pointer_pos.1 as f32);
        let surf = self.pointer_surface.clone();
        let changed = |boxes: &[zenith_layout::ComputedBox], s: &wayland_client::protocol::wl_surface::WlSurface| {
            let pointer = (surf.as_ref() == Some(s)).then_some(pos);
            zenith_layout::hover_target(boxes, pointer) != boxes.iter().position(|b| b.hovered)
        };
        let bars_changed = self.bars.iter().any(|b| b.configured && changed(&b.computed_boxes, b.surface.wl_surface()));
        let popup_changed = self.popup.as_ref().is_some_and(|p| p.configured && !p.closing && changed(&p.computed_boxes, p.surface.wl_surface()));
        let osd_changed = self.osd.as_ref().is_some_and(|o| o.configured && !o.closing && changed(&o.computed_boxes, o.surface.wl_surface()));
        let dock_changed = self.dock.as_ref().is_some_and(|d| changed(&d.computed_boxes, d.surface.wl_surface()));

        if bars_changed {
            if self.bars.iter().any(|b| b.frame_callback_pending) {
                self.needs_redraw_bars = true;
            } else {
                for bar in &mut self.bars {
                    bar.frame_callback_pending = bar.configured;
                }
                let _ = self.draw();
            }
        }
        if popup_changed {
            if let Some(ref mut popup) = self.popup {
                if popup.frame_callback_pending {
                    self.needs_redraw_popup = true;
                } else {
                    popup.frame_callback_pending = true;
                    let _ = self.draw_popup();
                }
            }
        }
        if osd_changed {
            if let Some(ref mut osd) = self.osd {
                if osd.frame_callback_pending {
                    self.needs_redraw_osd = true;
                } else {
                    osd.frame_callback_pending = true;
                    let _ = self.draw_osd();
                }
            }
        }
        if dock_changed {
            if let Some(ref mut dock) = self.dock {
                if dock.frame_callback_pending {
                    self.needs_redraw_dock = true;
                } else {
                    dock.frame_callback_pending = true;
                    let _ = self.draw_dock();
                }
            }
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

        if let Some(ref mut popup) = self.popup {
            if popup.configured {
                if !popup.frame_callback_pending {
                    popup.frame_callback_pending = true;
                    self.needs_redraw_popup = false;
                    if !popup.closing {
                        let id = popup.id.clone();
                        let _ = self.reload_popup(&id);
                    } else {
                        let _ = self.draw_popup();
                    }
                } else {
                    self.needs_redraw_popup = true;
                }
            }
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
        if self.dock.is_some() {
            let _ = self.update_dock_visibility();
            if !self.dock_hidden {
                let _ = self.reload_dock();
            }
        }
        self.needs_redraw_bars = false;
        self.needs_redraw_popup = false;
        self.needs_redraw_osd = false;
        self.needs_redraw_dock = false;
        Ok(())
    }

    /// Sets the device cursor shape via wp_cursor_shape_v1.
    pub fn set_cursor_shape(&mut self, shape: Shape) {
        if self.current_cursor_shape == Some(shape) {
            return;
        }
        if let (Some(ref dev), Some(serial)) = (&self.cursor_shape_device, self.last_pointer_enter_serial) {
            dev.set_shape(serial, shape);
            self.current_cursor_shape = Some(shape);
        }
    }

    /// Checks if a pending tooltip hover has exceeded 400ms and activates the tooltip box.
    pub fn check_tooltip_timer(&mut self) -> bool {
        let mut activated = false;
        if let Some(((surface, box_idx), start)) = self.tooltip_hover {
            if start.elapsed() >= std::time::Duration::from_millis(400) {
                match surface {
                    TooltipSurface::Popup => {
                        if let Some(ref mut popup) = self.popup {
                            if let Some(b) = popup.computed_boxes.get_mut(box_idx) {
                                if b.tooltip.is_some() && !b.tooltip_active {
                                    b.tooltip_active = true;
                                    activated = true;
                                }
                            }
                        }
                    }
                    TooltipSurface::Osd => {
                        if let Some(ref mut osd) = self.osd {
                            if let Some(b) = osd.computed_boxes.get_mut(box_idx) {
                                if b.tooltip.is_some() && !b.tooltip_active {
                                    b.tooltip_active = true;
                                    activated = true;
                                }
                            }
                        }
                    }
                    TooltipSurface::Dock => {
                        if let Some(ref mut dock) = self.dock {
                            if let Some(b) = dock.computed_boxes.get_mut(box_idx) {
                                if b.tooltip.is_some() && !b.tooltip_active {
                                    b.tooltip_active = true;
                                    activated = true;
                                }
                            }
                        }
                    }
                    TooltipSurface::Bar(bar_idx) => {
                        if let Some(bar) = self.bars.get_mut(bar_idx) {
                            if let Some(b) = bar.computed_boxes.get_mut(box_idx) {
                                if b.tooltip.is_some() && !b.tooltip_active {
                                    b.tooltip_active = true;
                                    activated = true;
                                }
                            }
                        }
                    }
                }
            }
        }
        if activated {
            let _ = self.request_redraw();
        }
        activated
    }

    /// Incrementally re-evaluates the bar Luau UI tree using warm `__zenith_modules` and `script_cache`,
    /// preserving `computed_boxes` and `DamageRing` unless surface geometry (`anchor`, `height`, `exclusive_zone`) changed.
    pub fn refresh_bar(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        let script = self.bar_script.clone();
        if script.is_empty() {
            return Ok(());
        }
        // Uma avaliação por barra, com a saída dela em Zenith.current_output() (a 1ª alimenta root_ui)
        let targets: Vec<(String, String)> = if self.bars.is_empty() {
            vec![("bar".to_string(), self.runtime.get_current_output())]
        } else {
            self.bars.iter().map(|b| (b.tree_id.clone(), b.output_name.clone())).collect()
        };
        for (i, (tree_id, output_name)) in targets.iter().enumerate() {
            let (sw, sh) = self
                .monitor_manager
                .monitors
                .get(output_name)
                .map(|m| (m.logical_size.0.max(1), m.logical_size.1.max(1)))
                .unwrap_or((self.screen_width.max(1), self.screen_height.max(1)));
            self.runtime.set_current_output_geometry(output_name, sw, sh);
            match self.runtime.eval_ui_for_tree(tree_id, &script) {
                Ok(ui) => {
                    if i == 0 {
                        self.root_ui = ui;
                    }
                }
                Err(e) => {
                    tracing::warn!("Failed to re-evaluate bar script ({}): {}", tree_id, e);
                    if i == 0 {
                        return Err(Box::new(e));
                    }
                }
            }
        }
        let target_anchor = self.get_bar_anchor();
        let target_height = self.get_bar_height();
        let ez = self.compute_effective_exclusive_zone();

        for bar in &mut self.bars {
            let (expected_h, expected_ez) = if bar.is_hidden {
                (12, 0)
            } else {
                (target_height, ez)
            };
            if bar.applied_anchor != target_anchor
                || bar.height != expected_h
                || bar.applied_exclusive_zone != expected_ez
            {
                bar.applied_anchor = target_anchor;
                bar.height = expected_h;
                bar.applied_exclusive_zone = expected_ez;
                bar.surface.set_anchor(target_anchor);
                bar.surface.set_size(0, expected_h);
                bar.surface.set_exclusive_zone(expected_ez);
                bar.surface.commit();
                bar.computed_boxes.clear();
                bar.damage_ring.reset();
            }
        }
        self.runtime.mark_tree_dirty("bar");
        Ok(())
    }

    /// Re-evaluates the bar Luau script and updates the root UI tree immediately.
    pub fn reload_bar(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        let _ = self.refresh_bar();
        Ok(())
    }

    /// Incremental state refresh for `StateChanged` (`state_dirty`) events:
    /// updates bar, open popup, and visible dock from warm in-memory scripts without clearing
    /// `__zenith_modules`, without reading `.luau` files from disk, and without resetting `DamageRing`.
    pub fn refresh_state(&mut self) {
        let _ = self.refresh_bar();
        self.sync_autohide_settings();
        if self.bar_last_leave.is_none() {
            let _ = self.update_bar_visibility();
        }
        if self.dock_last_leave.is_none() {
            let _ = self.update_dock_visibility();
        }
        if !self.dock_hidden {
            if let Some(script) = self.dock.as_ref().map(|d| d.script.clone()) {
                if let Ok(root_ui) = self.runtime.eval_ui_for_tree("dock", &script) {
                    if let Some(ref mut dock) = self.dock {
                        dock.root_ui = root_ui;
                    }
                }
            }
        }
        let _ = self.request_redraw();
    }

    /// Reloads Luau active component trees after file modifications.
    /// Depois de um callback Luau (atalho, soltura): recarrega barra e overlay com o Store novo
    pub fn refresh_after_luau(&mut self) {
        if self.runtime.check_close_requested() {
            self.close_popup();
        }
        self.sync_autohide_settings();
        let _ = self.reload_bar();
        let _ = self.update_bar_visibility();
        let _ = self.update_dock_visibility();
        if let Some(ref p) = self.popup {
            let id = p.id.clone();
            let _ = self.reload_popup(&id);
        }
        self.runtime.mark_tree_dirty("bar");
        let _ = self.draw();
        let _ = self.request_redraw();
    }

    /// Foca o `TextInput` `input_id` do overlay (desliga o foco de controle)
    pub fn focus_text_input(&mut self, input_id: &str) {
        self.runtime.set_focused_input(Some(input_id.to_string()));
        if let Some(ref mut popup) = self.popup {
            popup.focus_box = None;
            for pb in popup.computed_boxes.iter_mut() {
                if let Some(ref mut inp) = pb.text_input {
                    inp.active = inp.id.as_deref() == Some(input_id);
                }
            }
        }
        let _ = self.draw_popup();
        let _ = self.request_redraw();
    }

    /// Tab/Shift+Tab/setas: percorre controles e campos de texto na ordem do documento.
    /// `dir` = +1/−1. Campo de texto recebe o foco de edição; controle recebe o anel.
    pub fn move_keyboard_focus(&mut self, dir: i32) {
        let Some(popup) = self.popup.as_ref() else { return };
        let order: Vec<usize> = popup
            .computed_boxes
            .iter()
            .enumerate()
            .filter(|(_, b)| zenith_layout::is_focusable(b) || b.text_input.as_ref().is_some_and(|i| i.id.is_some()))
            .map(|(i, _)| i)
            .collect();
        if order.is_empty() {
            return;
        }
        let focused_input = self.runtime.get_focused_input();
        let current = popup
            .computed_boxes
            .iter()
            .position(|b| b.text_input.as_ref().is_some_and(|i| i.active && i.id.is_some() && i.id == focused_input))
            .or(popup.focus_box);
        let pos = current.and_then(|c| order.iter().position(|&i| i == c));
        let next = match pos {
            Some(p) => order[(p as i32 + dir).rem_euclid(order.len() as i32) as usize],
            None => if dir >= 0 { order[0] } else { order[order.len() - 1] },
        };
        let input_id = popup.computed_boxes[next].text_input.as_ref().and_then(|i| i.id.clone());
        if let Some(id) = input_id {
            self.focus_text_input(&id);
        } else {
            self.runtime.set_focused_input(None);
            if let Some(ref mut popup) = self.popup {
                for pb in popup.computed_boxes.iter_mut() {
                    if let Some(ref mut inp) = pb.text_input {
                        inp.active = false;
                    }
                }
                popup.focus_box = Some(next);
            }
        }
        self.scroll_focus_into_view(next);
        let _ = self.draw_popup();
        let _ = self.request_redraw();
    }

    /// Rola o container que contém a caixa `index` até ela ficar visível (margem de 8 px)
    fn scroll_focus_into_view(&mut self, index: usize) {
        let Some(popup) = self.popup.as_mut() else { return };
        let Some(b) = popup.computed_boxes.get(index).cloned() else { return };
        let s = popup.ui_scale.max(0.1);
        // Container rolável ancestral mais próximo: o último antes da caixa que a contém na horizontal
        // e cuja faixa de conteúdo (visível + rolável) cobre a posição dela
        let container = (0..index).rev().find(|&j| {
            let c = &popup.computed_boxes[j];
            c.overflow == zenith_layout::Overflow::Scroll
                && b.x >= c.x - 0.5
                && b.x + b.width <= c.x + c.width + 0.5
                && b.y + c.scroll_offset_y >= c.y - 0.5
                && b.y + c.scroll_offset_y <= c.y + c.height + c.scroll_max + 0.5
        });
        let Some(j) = container else { return };
        let c = popup.computed_boxes[j].clone();
        let delta = if b.y < c.y + 8.0 {
            b.y - c.y - 8.0
        } else if b.y + b.height > c.y + c.height - 8.0 {
            (b.y + b.height) - (c.y + c.height) + 8.0
        } else {
            return;
        };
        if let Some(nth) = zenith_layout::scroll_ordinal(&popup.computed_boxes, j) {
            zenith_layout::scroll_nth_in_tree(&mut popup.root_ui, nth, delta / s, c.scroll_max / s);
            popup.computed_boxes.clear();
        }
    }

    /// Enter/Espaço no controle focado: mesmo efeito do clique
    pub fn activate_keyboard_focus(&mut self) -> bool {
        let Some(popup) = self.popup.as_mut() else { return false };
        let Some(idx) = popup.focus_box else { return false };
        let Some(b) = popup.computed_boxes.get_mut(idx) else { return false };
        if let Some(ref mut sw) = b.switch {
            sw.checked = !sw.checked;
            let (checked, cb) = (sw.checked, sw.on_toggle.clone());
            if let Some(cb) = cb {
                let _ = self.runtime.trigger_callback_with_arg(&cb, if checked { "true" } else { "false" });
            }
            self.refresh_after_luau();
            return true;
        }
        if let Some(action) = b.on_click.clone() {
            self.execute_action(&action);
            let _ = self.request_redraw();
            return true;
        }
        false
    }

    /// ←/→ no slider focado: ±5% da faixa
    pub fn step_focused_slider(&mut self, dir: f32) -> bool {
        let Some(popup) = self.popup.as_mut() else { return false };
        let Some(idx) = popup.focus_box else { return false };
        let Some(sl) = popup.computed_boxes.get_mut(idx).and_then(|b| b.slider.as_mut()) else { return false };
        let step = (sl.max - sl.min) / 20.0;
        sl.value = (sl.value + dir * step).clamp(sl.min, sl.max);
        let (val, cb) = (sl.value, sl.on_change.clone());
        if let Some(cb) = cb {
            let _ = self.runtime.trigger_callback_with_arg(&cb, &val.to_string());
        }
        self.refresh_after_luau();
        true
    }

    pub fn reload_active_trees(&mut self) {
        self.runtime.clear_module_cache();
        let _ = self.reload_bar();

        // Reload open popup if active
        if let Some(ref popup) = self.popup {
            let popup_id = popup.id.clone();
            if let Some(cached_path) = self.overlay_path_cache.get(&popup_id) {
                if let Ok(new_content) = std::fs::read_to_string(cached_path) {
                    if let Some(ref mut p) = self.popup {
                        p.script = new_content;
                    }
                }
            }
            let _ = self.reload_popup(&popup_id);
        }

        // Reload OSD/Toast if active
        if let Some(ref osd) = self.osd {
            let osd_id = osd.id.clone();
            if let Some(cached_path) = self.overlay_path_cache.get(&osd_id) {
                if let Ok(new_content) = std::fs::read_to_string(cached_path) {
                    if let Some(ref mut o) = self.osd {
                        o.script = new_content;
                    }
                }
            }
            let _ = self.reload_osd();
        }

        // Reload dock if active
        if self.dock.is_some() {
            if let Some(cached_path) = self.overlay_path_cache.get("dock") {
                if let Ok(new_content) = std::fs::read_to_string(cached_path) {
                    if let Some(ref mut d) = self.dock {
                        d.script = new_content;
                    }
                }
            }
            let _ = self.reload_dock();
        }

        let _ = self.request_redraw();
    }

    /// Re-evaluates Luau script and updates the UI tree on real file-watcher / `zenith reload` hot-reload.
    /// Preserves the last rendered frame if syntax or evaluation error occurs (Error Boundary).
    pub fn reload_script(&mut self, script: &str) -> Result<(), Box<dyn std::error::Error>> {
        let prev_script = self.bar_script.clone();
        self.runtime.clear_module_cache();
        self.bar_script = script.to_string();
        if let Err(e) = self.refresh_bar() {
            self.bar_script = prev_script;
            return Err(e);
        }

        if let Some(ref popup) = self.popup {
            let popup_id = popup.id.clone();
            if let Some(cached_path) = self.overlay_path_cache.get(&popup_id) {
                if let Ok(new_content) = std::fs::read_to_string(cached_path) {
                    if let Some(ref mut p) = self.popup {
                        p.script = new_content;
                    }
                }
            }
            let _ = self.reload_popup(&popup_id);
        }

        if let Some(ref osd) = self.osd {
            let osd_id = osd.id.clone();
            if let Some(cached_path) = self.overlay_path_cache.get(&osd_id) {
                if let Ok(new_content) = std::fs::read_to_string(cached_path) {
                    if let Some(ref mut o) = self.osd {
                        o.script = new_content;
                    }
                }
            }
            let _ = self.reload_osd();
        }

        if self.dock.is_some() {
            if let Some(cached_path) = self.overlay_path_cache.get("dock") {
                if let Ok(new_content) = std::fs::read_to_string(cached_path) {
                    if let Some(ref mut d) = self.dock {
                        d.script = new_content;
                    }
                }
            }
            let _ = self.reload_dock();
        }

        let _ = self.request_redraw();
        Ok(())
    }

    /// Resolves and caches the file content for an overlay script.
    pub fn resolve_overlay_script(&mut self, id: &str, script_name: &str) -> Result<String, String> {
        if let Some(cached_path) = self.overlay_path_cache.get(id) {
            if let Ok(content) = std::fs::read_to_string(cached_path) {
                return Ok(content);
            }
        }
        let path = zenith_core::paths::find_overlay_script(script_name)
            .or_else(|| zenith_core::paths::find_overlay_script(id))
            .ok_or_else(|| format!("Cannot find overlay script for popup '{}'", id))?;
        let content = std::fs::read_to_string(&path).map_err(|e| format!("{}: {}", path.display(), e))?;
        self.overlay_path_cache.insert(id.to_string(), path);
        Ok(content)
    }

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
        if let Some(osd) = self.osd.take() {
            self.runtime.unmount_tree("osd");
            info!("Destroyed OSD immediately: {}", osd.id);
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
        let mut root_ui = self.runtime.eval_ui_for_tree(&tree_id, &content)?;

        let mut anchor = Anchor::TOP | Anchor::RIGHT;
        let (mut width, mut height) = (340u32, 380u32);
        let (mut margin_top, mut margin_right, mut margin_bottom, mut margin_left) = (48, 14, 0, 0);
        let mut layer_level = Layer::Overlay;
        let mut kb_mode = if is_lock { KeyboardInteractivity::Exclusive } else { KeyboardInteractivity::OnDemand };
        let mut exclusive = 0;
        let mut focus_input = None;
        let mut auto_close_ms = None;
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
            ui_scale = meta.ui_scale.unwrap_or(1.0);
        }
        self.popup_deadline = auto_close_ms.map(|ms| std::time::Instant::now() + std::time::Duration::from_millis(ms as u64));

        // Ancorado nos 4 lados = overlay de tela cheia (moldura, lock): tamanho do output atual.
        let is_fullscreen = is_lock || anchor.contains(Anchor::TOP | Anchor::BOTTOM | Anchor::LEFT | Anchor::RIGHT);
        if is_fullscreen {
            width = self.screen_width.max(1366);
            height = self.screen_height.max(768);
            self.runtime.set_current_output_geometry("default", width, height);
        }
        if let Some(ref input_id) = focus_input {
            self.runtime.set_input_text(input_id, "");
            self.runtime.set_focused_input(Some(input_id.clone()));
        }
        if is_fullscreen || focus_input.is_some() {
            // Reavalia com geometria/foco atualizados (o primeiro frame já sai correto).
            root_ui = self.runtime.eval_ui_for_tree(&tree_id, &content)?;
        }

        // Ensure layer surface is large enough to contain root window + drop shadows
        if !is_fullscreen {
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
        }

        if is_lock {
            self.runtime.set_search_query("");
        }
        // Escala de UI: a superfície cresce; o layout continua em px lógicos (caixas escaladas no draw)
        if is_fullscreen {
            ui_scale = 1.0;
        } else if (ui_scale - 1.0).abs() > f32::EPSILON {
            width = (width as f32 * ui_scale).ceil() as u32;
            height = (height as f32 * ui_scale).ceil() as u32;
        }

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

        let spring = if is_fullscreen {
            None
        } else {
            let mut anim = zenith_core::SpringAnimation::new(0.0, 1.0);
            anim.config.stiffness = 580.0;
            anim.config.damping = 36.0;
            anim.config.precision = 0.005;
            Some(anim)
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
            transitions_primed: false,
            drag: None,
        });

        Ok(())
    }

    /// Índices (em `boxes`) das linhas executáveis do Launcher (`launch:`/`cmd:`/`focus:`), na ordem de
    /// `selected_index` (Enter, setas e rolagem até a seleção usam a mesma contagem)
    pub(crate) fn actionable_indices(boxes: &[zenith_layout::ComputedBox]) -> Vec<usize> {
        boxes
            .iter()
            .enumerate()
            .filter(|(_, b)| b.on_click.as_deref().is_some_and(|a| a.starts_with("launch:") || a.starts_with("cmd:") || a.starts_with("focus:")))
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
        let new_scale = root_ui.window_meta().and_then(|m| m.ui_scale).unwrap_or(1.0);
        let new_size = root_ui.window_meta().and_then(|m| Some((m.width?, m.height?)));

        if let Some(ref mut popup) = self.popup {
            // Escala de UI mudou com o overlay aberto: a superfície acompanha (configure atualiza o tamanho)
            if (new_scale - popup.ui_scale).abs() > f32::EPSILON {
                popup.ui_scale = new_scale;
                popup.computed_boxes.clear();
                popup.damage_ring.reset();
                if let Some((w, h)) = new_size {
                    popup.surface.set_size((w as f32 * new_scale).ceil() as u32, (h as f32 * new_scale).ceil() as u32);
                    popup.surface.commit();
                }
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

    /// Immediately destroys the active popup window without animation.
    pub fn destroy_popup_immediately(&mut self) {
        self.remember_launcher_query();
        self.popup_deadline = None;
        if let Some(popup) = self.popup.take() {
            self.runtime.unmount_tree(&format!("popup_{}", popup.id));
            if popup.id.eq_ignore_ascii_case("lock") || popup.id.eq_ignore_ascii_case("lockscreen") {
                let _ = zenith_services::HyprlandService::dispatch("submap", "reset");
            }
            info!("Destroyed popup immediately: {}", popup.id);
        }
    }

    /// Guarda a busca do Launcher aberto (antes de outro overlay zerá-la).
    fn remember_launcher_query(&mut self) {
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

    /// Closes the currently active popup window with smooth spring exit physics.
    pub fn close_popup(&mut self) {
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
            if let Some(ref mut anim) = popup.spring {
                anim.target = 0.0;
                anim.config.stiffness = 700.0;
                anim.config.damping = 40.0;
                anim.config.precision = 0.01;
            } else {
                let mut anim = zenith_core::SpringAnimation::new(1.0, 0.0);
                anim.config.stiffness = 700.0;
                anim.config.damping = 40.0;
                anim.config.precision = 0.01;
                popup.spring = Some(anim);
            }
            popup.surface.wl_surface().frame(&self.qh, popup.surface.wl_surface().clone());
            let _ = self.draw_popup();
        }
    }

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
    fn set_dock_thickness(dock: &mut PopupWindow, edge: DockEdge, t: u32) {
        if edge.is_vertical() {
            dock.width = t;
        } else {
            dock.height = t;
        }
        let (w, h) = edge.size(t);
        dock.surface.set_size(w, h);
    }

    fn dock_thickness(dock: &PopupWindow, edge: DockEdge) -> u32 {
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
        // Saída pedida e ainda não anunciada: fica na do compositor e tenta de novo na próxima atualização
        self.dock_placement = (if output.is_some() { target } else { None }, edge);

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
            transitions_primed: false,
            drag: None,
        });

        let _ = self.update_dock_visibility();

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

    /// Renders the LockScreen UI tree directly to all active ExtSessionLockSurfaceV1 Wayland surfaces.
    pub fn draw_lock_surfaces(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if !self.session_lock.locked {
            return Ok(());
        }

        let script = self.resolve_overlay_script("lockscreen", "LockScreen").unwrap_or_else(|_| {
            r##"
            return Zenith.Box {
                direction = "column",
                width = "100%",
                height = "100%",
                align_items = "center",
                justify_content = "center",
                background = "#101216",
                children = {
                    Zenith.Text { text = "Zenith Desktop Locked", font_size = 28, color = "#FFFFFF" },
                    Zenith.TextInput { id = "password", placeholder = "Enter password to unlock...", active = true }
                }
            }
            "##.to_string()
        });

        for i in 0..self.session_lock.surfaces.len() {
            let surf = &self.session_lock.surfaces[i];
            if !surf.configured || surf.width == 0 || surf.height == 0 {
                continue;
            }
            let width = surf.width;
            let height = surf.height;

            self.runtime.set_current_output_geometry("lock", width, height);
            let root_ui = match self.runtime.eval_ui_for_tree("lockscreen", &script) {
                Ok(ui) => ui,
                Err(e) => {
                    tracing::error!("Failed to evaluate LockScreen UI: {}", e);
                    continue;
                }
            };

            let surf = &mut self.session_lock.surfaces[i];
            surf.layout_engine.compute_into(
                &root_ui,
                width as f32,
                height as f32,
                &mut surf.scratch_boxes,
                Some(&mut self.font_system),
            );
            let damage = Self::compute_damage_rect(&surf.computed_boxes, &surf.scratch_boxes, width, height);
            std::mem::swap(&mut surf.computed_boxes, &mut surf.scratch_boxes);

            let render_boxes = std::borrow::Cow::Borrowed(&surf.computed_boxes);
            let wl_surf = surf.wl_surface.clone();
            let egl_surf = &mut surf.egl_surface;
            let damage_ring = &mut surf.damage_ring;
            let canvas_cache = &mut surf.canvas_cache;
            let attach_frame = surf.frame_callback_pending;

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
                &render_boxes,
                damage,
                1.0,
                width,
                height,
                1.0,
                attach_frame,
            )?;
        }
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
        zenith_layout::apply_hover(&mut dock.scratch_boxes, pointer);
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
        );
        if edge.is_vertical() {
            dock_row_space(&mut dock.scratch_boxes, edge, width as f32, false);
        }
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
        if let Some(_dock) = self.dock.take() {
            self.runtime.unmount_tree("dock");
            info!("Destroyed persistent dock layer surface");
        }
    }

    /// Toggles a popup window by id (routing `OSD`/`Toast` to `self.osd` and resolving `*Popup`/`*Menu` aliases).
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
            if let Some(ref mut osd) = self.osd {
                if osd.id.eq_ignore_ascii_case(&canonical) {
                    if osd.closing {
                        osd.closing = false;
                        if let Some(ref mut anim) = osd.spring {
                            anim.target = 1.0;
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

        let canonical = zenith_core::paths::resolve_overlay_canonical_id(raw_id);
        let id = canonical.as_str();

        if let Some(ref mut popup) = self.popup {
            if popup.id.eq_ignore_ascii_case(id) {
                if popup.closing {
                    popup.closing = false;
                    if let Some(ref mut anim) = popup.spring {
                        anim.target = 1.0;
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

    /// Execute an action string (e.g. popup:toggle:audio, dispatch:workspace:1, cmd:...)
    pub fn execute_action(&mut self, action: &str) {
        info!("Executing click action: {}", action);
        if let Some(id) = action.strip_prefix("popup:toggle:") {
            self.toggle_popup(id);
        } else if action == "popup:close" || action == "close" || action == "action:close" {
            self.close_popup();
        } else if action == "lock" || action == "system:lock" {
            self.lock_session();
        } else if action == "lock:unlock" {
            if !self.runtime.is_locked_out() && self.pam_auth_rx.is_none() {
                let pwd = self.runtime.take_lock_password();
                self.start_pam_auth(&pwd);
            }
        } else if action == "bar:toggle_autohide" {
            let next = !self.bar_autohide;
            let _ = self.runtime.storage.set("bar.autoHide", serde_json::Value::Bool(next));
            self.bar_autohide = next;
            let _ = self.update_bar_visibility();
            let _ = self.request_redraw();
        } else if action == "dock:toggle_autohide" {
            let next = !self.dock_autohide;
            let _ = self.runtime.storage.set("dock.autoHide", serde_json::Value::Bool(next));
            self.dock_autohide = next;
            let _ = self.update_dock_visibility();
            let _ = self.request_redraw();
        } else if action == "bar:toggle_compact" {
            let cur = self.runtime.storage.get("bar.styling_scope.compact_mode").and_then(|v| v.as_bool()).unwrap_or(false);
            let _ = self.runtime.storage.set("bar.styling_scope.compact_mode", serde_json::Value::Bool(!cur));
            let _ = self.update_bar_visibility();
            let _ = self.request_redraw();
        } else if let Some(id) = action.strip_prefix("popup:open:") {
            let _ = self.open_popup(id);
        } else if action == "search:clear" {
            self.runtime.set_search_query("");
            self.runtime.set_selected_index(1);
            self.runtime.set_input_text("launcher_search_input", "");
            if let Some(ref p) = self.popup {
                let id = p.id.clone();
                let _ = self.reload_popup(&id);
                let _ = self.draw_popup();
            }
        } else if action == "settings:sync" {
            let _ = self.runtime.storage.sync_to_config();
            self.reload_active_trees();
        } else if action == "reload" {
            self.reload_active_trees();
        } else if action == "settings:reset_defaults" {
            let _ = self.runtime.storage.clear();
            let _ = self.runtime.storage.sync_to_config();
            let _ = self.runtime.storage.reload_from_config();
            self.reload_active_trees();
        } else if let Some(reason) = action.strip_prefix("idle:inhibit:") {
            let _ = self.inhibit_idle(reason);
        } else if action == "idle:inhibit" {
            let _ = self.inhibit_idle("manual");
        } else if let Some(reason) = action.strip_prefix("idle:uninhibit:") {
            let _ = self.uninhibit_idle(reason);
        } else if action == "idle:uninhibit" {
            let _ = self.uninhibit_idle("manual");
        } else if let Some(reason) = action.strip_prefix("idle:toggle_inhibit:") {
            if self.idle_manager.active_inhibitors.contains(reason) {
                let _ = self.uninhibit_idle(reason);
            } else {
                let _ = self.inhibit_idle(reason);
            }
        } else {
            // Dismiss popup on outside actions, except audio tweaks, media controls, dock, settings, and notification actions
            if self.popup.is_some()
                && self.popup.as_ref().map(|p| !p.id.eq_ignore_ascii_case("lock") && !p.id.eq_ignore_ascii_case("lockscreen") && p.id != "dock" && !p.id.eq_ignore_ascii_case("settings") && !p.id.eq_ignore_ascii_case("screenframe") && !p.id.eq_ignore_ascii_case("frame")).unwrap_or(true)
                && !action.starts_with("cmd:wpctl")
                && !action.starts_with("media:")
                && !action.starts_with("notification:")
                && !action.starts_with("clipboard:delete:")
                && !action.starts_with("audio:")
                && !action.starts_with("settings:")
                && !action.starts_with("storage:")
                && !action.starts_with("idle:")
                && !action.starts_with("window:toggle_minimize:")
                && !action.starts_with("expose:")
                && !action.starts_with("bluetooth:")
                && !action.starts_with("wifi:")
                && !action.starts_with("power:profile:")
                && !action.starts_with("brightness:")
                && !action.starts_with("dispatch:closewindow:")
            {
                self.close_popup();
            }
            if let Err(e) = self.runtime.trigger_click(action) {
                error!("Error executing on_click action: {}", e);
            }
            // Ações pedidas pelo callback via `Zenith.action` (ex.: abrir o DockMenu a partir do Dock)
            for requested in self.runtime.take_requested_actions() {
                self.execute_action(&requested);
            }
            if self.runtime.check_close_requested() {
                self.close_popup();
            }
            self.sync_autohide_settings();
            let _ = self.reload_bar();
            let _ = self.update_bar_visibility();
            let _ = self.update_dock_visibility();
            if let Some(ref p) = self.popup {
                let id = p.id.clone();
                let _ = self.reload_popup(&id);
                let _ = self.draw_popup();
            }
            if self.dock.is_some() {
                let _ = self.reload_dock();
            }
            self.runtime.mark_tree_dirty("bar");
            let _ = self.draw();
            let _ = self.request_redraw();
        }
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
        for bar in &mut self.bars {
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
            zenith_layout::apply_hover(&mut bar.scratch_boxes, pointer);
            let layout_animating = zenith_layout::apply_layout_animations(&mut bar.scratch_boxes, &mut bar.layout_anims, std::time::Instant::now());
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

    /// Draw the computed Luau layout for the open popup into the SHM or EGL buffer.
    pub fn draw_popup(&mut self) -> Result<(), Box<dyn std::error::Error>> {
        if self.monitor_manager.should_pause_rendering() {
            return Ok(());
        }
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

        let (spring_val, is_spring_animating) = if let Some(ref s) = popup.spring {
            (s.current, !s.is_settled())
        } else {
            (1.0, false)
        };
        let is_scroll_animating = !self.gestures_manager.is_scroll_settled();
        let is_animating = is_spring_animating || is_scroll_animating;

        if popup.closing && (spring_val <= 0.04 || !is_animating) {
            let closed_id = popup.id.clone();
            self.popup = None;
            self.runtime.unmount_tree(&format!("popup_{}", closed_id));
            return Ok(());
        }

        let mut transition_animating = false;
        let damage = if is_spring_animating && !is_scroll_animating && !popup.computed_boxes.is_empty() {
            Some((0, 0, width as i32, height as i32))
        } else {
            let s = popup.ui_scale.max(0.1);
            popup.layout_engine.compute_into(
                &popup.root_ui,
                width as f32 / s,
                height as f32 / s,
                &mut popup.scratch_boxes,
                Some(&mut self.font_system),
            );
            zenith_layout::scale_boxes(&mut popup.scratch_boxes, s);

            // Transições: chave nova num container → mola de entrada; o 1º layout só registra
            let now = std::time::Instant::now();
            let settled = now - std::time::Duration::from_secs_f32(zenith_layout::TRANSITION_SECS);
            for b in popup.scratch_boxes.iter() {
                if let Some((ord, key, _)) = b.transition {
                    match popup.transitions.get(&ord) {
                        Some((k, _)) if *k == key => {}
                        _ => {
                            popup.transitions.insert(ord, (key, if popup.transitions_primed { now } else { settled }));
                        }
                    }
                }
            }
            popup.transitions_primed = true;
            let transitions = &popup.transitions;
            zenith_layout::apply_transitions(&mut popup.scratch_boxes, |ord, key| match transitions.get(&ord) {
                Some((k, start)) if *k == key => zenith_layout::spring_progress(start.elapsed().as_secs_f32()),
                _ => 1.0,
            });
            transition_animating = popup.transitions.values().any(|(_, start)| start.elapsed().as_secs_f32() < zenith_layout::TRANSITION_SECS);

            // Foco de teclado (anel na cor de destaque publicada pelo tema) e origem do arraste esmaecida
            let focus = popup.focus_box.filter(|i| popup.scratch_boxes.get(*i).is_some_and(zenith_layout::is_focusable));
            popup.focus_box = focus;
            let ring = self
                .runtime
                .storage
                .get("ephemeral:theme.focus")
                .and_then(|v| v.as_str().map(LuauRuntime::parse_color_str))
                .unwrap_or(zenith_layout::Color::rgb(137, 180, 250));
            zenith_layout::apply_focus(&mut popup.scratch_boxes, focus, ring);
            if let Some(ref d) = popup.drag {
                if d.active {
                    if let Some(b) = popup.scratch_boxes.get_mut(d.source) {
                        b.opacity *= 0.45;
                    }
                }
            }

            let pointer = (self.pointer_surface.as_ref() == Some(popup.surface.wl_surface()))
                .then_some((self.pointer_pos.0 as f32, self.pointer_pos.1 as f32));
            zenith_layout::apply_hover(&mut popup.scratch_boxes, pointer);
            transition_animating |= zenith_layout::apply_layout_animations(&mut popup.scratch_boxes, &mut popup.layout_anims, now);
            let is_animating = is_animating || transition_animating;
            let d = if is_animating {
                Some((0, 0, width as i32, height as i32))
            } else {
                Self::compute_damage_rect(&popup.computed_boxes, &popup.scratch_boxes, width, height)
            };
            if !is_animating && d.is_none() && !popup.computed_boxes.is_empty() {
                popup.frame_callback_pending = false;
                return Ok(());
            }
            std::mem::swap(&mut popup.computed_boxes, &mut popup.scratch_boxes);
            d
        };

        let scale_factor = popup.scale_tracker.as_ref().map(|t| t.scale_factor).unwrap_or(1.0);
        if let Some(ref tracker) = popup.scale_tracker {
            tracker.apply_destination(width as i32, height as i32);
        }

        let is_animating = is_animating || transition_animating;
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

        let (spring_val, is_spring_animating) = if let Some(ref s) = osd.spring {
            (s.current, !s.is_settled())
        } else {
            (1.0, false)
        };

        if osd.closing && (spring_val <= 0.04 || !is_spring_animating) {
            self.osd = None;
            self.runtime.unmount_tree("osd");
            return Ok(());
        }

        let mut transition_animating = false;
        let damage = if is_spring_animating && !osd.computed_boxes.is_empty() {
            Some((0, 0, width as i32, height as i32))
        } else {
            let s = osd.ui_scale.max(0.1);
            osd.layout_engine.compute_into(
                &osd.root_ui,
                width as f32 / s,
                height as f32 / s,
                &mut osd.scratch_boxes,
                Some(&mut self.font_system),
            );
            zenith_layout::scale_boxes(&mut osd.scratch_boxes, s);

            let now = std::time::Instant::now();
            let settled = now - std::time::Duration::from_secs_f32(zenith_layout::TRANSITION_SECS);
            for b in osd.scratch_boxes.iter() {
                if let Some((ord, key, _)) = b.transition {
                    match osd.transitions.get(&ord) {
                        Some((k, _)) if *k == key => {}
                        _ => {
                            osd.transitions.insert(ord, (key, if osd.transitions_primed { now } else { settled }));
                        }
                    }
                }
            }
            osd.transitions_primed = true;
            let transitions = &osd.transitions;
            zenith_layout::apply_transitions(&mut osd.scratch_boxes, |ord, key| match transitions.get(&ord) {
                Some((k, start)) if *k == key => zenith_layout::spring_progress(start.elapsed().as_secs_f32()),
                _ => 1.0,
            });
            transition_animating = osd.transitions.values().any(|(_, start)| start.elapsed().as_secs_f32() < zenith_layout::TRANSITION_SECS);

            let pointer = (self.pointer_surface.as_ref() == Some(osd.surface.wl_surface()))
                .then_some((self.pointer_pos.0 as f32, self.pointer_pos.1 as f32));
            zenith_layout::apply_hover(&mut osd.scratch_boxes, pointer);
            transition_animating |= zenith_layout::apply_layout_animations(&mut osd.scratch_boxes, &mut osd.layout_anims, now);
            let is_animating = is_spring_animating || transition_animating;
            let d = if is_animating {
                Some((0, 0, width as i32, height as i32))
            } else {
                Self::compute_damage_rect(&osd.computed_boxes, &osd.scratch_boxes, width, height)
            };
            if !is_animating && d.is_none() && !osd.computed_boxes.is_empty() {
                osd.frame_callback_pending = false;
                return Ok(());
            }
            std::mem::swap(&mut osd.computed_boxes, &mut osd.scratch_boxes);
            d
        };

        let scale_factor = osd.scale_tracker.as_ref().map(|t| t.scale_factor).unwrap_or(1.0);
        if let Some(ref tracker) = osd.scale_tracker {
            tracker.apply_destination(width as i32, height as i32);
        }

        let is_animating = is_spring_animating || transition_animating;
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

    fn compute_damage_rect(
        old_boxes: &[zenith_layout::ComputedBox],
        new_boxes: &[zenith_layout::ComputedBox],
        width: u32,
        height: u32,
    ) -> Option<(i32, i32, i32, i32)> {
        crate::render::damage::compute_damage_rect(old_boxes, new_boxes, width, height)
            .map(|d| (d.x, d.y, d.width, d.height))
    }



    #[allow(clippy::too_many_arguments)]
    fn render_boxes_to_canvas(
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

pub mod pointer;

pub mod keyboard;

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

        // Step active spring animations on popups
        if let Some(ref mut popup) = self.popup {
            if popup.surface.wl_surface() == surface {
                popup.frame_callback_pending = false;
                let mut should_draw = self.needs_redraw_popup;
                let now = std::time::Instant::now();
                let dt = popup.last_frame_instant.map(|prev| (now - prev).as_secs_f32()).unwrap_or(0.016).clamp(0.001, 0.05);
                popup.last_frame_instant = Some(now);

                if let Some(ref mut anim) = popup.spring {
                    anim.step(dt);
                    should_draw = true;
                    if popup.closing && (anim.is_settled() || anim.current <= 0.04) {
                        self.popup = None;
                        return;
                    }
                }
                if !self.gestures_manager.is_scroll_settled() {
                    let new_scroll = self.gestures_manager.step_scroll(dt);
                    zenith_layout::set_scroll_offset_in_tree(&mut popup.root_ui, new_scroll);
                    should_draw = true;
                }
                if should_draw {
                    let needs_reload = self.needs_redraw_popup && !popup.closing;
                    self.needs_redraw_popup = false;
                    if needs_reload {
                        let id = popup.id.clone();
                        let _ = self.reload_popup(&id);
                    } else {
                        let _ = self.draw_popup();
                    }
                }
                return;
            }
        }

        // Step active spring animations on independent OSD/Toast surface (`wl_callback::Event::Done`)
        if let Some(ref mut osd) = self.osd {
            if osd.surface.wl_surface() == surface {
                osd.frame_callback_pending = false;
                let mut should_draw = self.needs_redraw_osd;
                let now = std::time::Instant::now();
                let dt = osd.last_frame_instant.map(|prev| (now - prev).as_secs_f32()).unwrap_or(0.016).clamp(0.001, 0.05);
                osd.last_frame_instant = Some(now);

                if let Some(ref mut anim) = osd.spring {
                    anim.step(dt);
                    should_draw = true;
                    if osd.closing && (anim.is_settled() || anim.current <= 0.04) {
                        self.osd = None;
                        self.runtime.unmount_tree("osd");
                        return;
                    }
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

        // Active dock VSync sync
        if let Some(ref mut dock) = self.dock {
            if dock.surface.wl_surface() == surface {
                dock.frame_callback_pending = false;
                if self.needs_redraw_dock {
                    self.needs_redraw_dock = false;
                    let _ = self.update_dock_visibility();
                    let _ = self.draw_dock();
                }
                return;
            }
        }

        // Active bar VSync sync
        for bar in &mut self.bars {
            if bar.surface.wl_surface() == surface {
                bar.frame_callback_pending = false;
                if self.needs_redraw_bars {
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
        self.bars.retain(|b| b.output.as_ref() != Some(&output));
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
            let output_name = self.bars[pos].output_name.clone();
            let output = self.bars[pos].output.clone();
            info!("Layer surface closed by compositor on output '{}'", output_name);
            self.bars.remove(pos);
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

        if let Some(ref popup) = self.popup {
            if popup.surface.wl_surface() == layer.wl_surface() {
                info!("Layer surface closed by compositor: popup '{}'", popup.id);
                let closed_id = popup.id.clone();
                self.popup = None;
                self.runtime.unmount_tree(&format!("popup_{}", closed_id));
                return;
            }
        }

        if let Some(ref osd) = self.osd {
            if osd.surface.wl_surface() == layer.wl_surface() {
                info!("Layer surface closed by compositor: OSD '{}'", osd.id);
                self.osd = None;
                self.runtime.unmount_tree("osd");
                return;
            }
        }

        if let Some(ref dock) = self.dock {
            if dock.surface.wl_surface() == layer.wl_surface() {
                info!("Layer surface closed by compositor: dock");
                self.dock = None;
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

/// Verifies user authentication password using system unix_chkpwd helper.
fn get_current_username() -> Option<String> {
    std::env::var("USER")
        .or_else(|_| std::env::var("LOGNAME"))
        .ok()
        .filter(|u| !u.is_empty())
        .or_else(|| {
            std::process::Command::new("id")
                .arg("-un")
                .output()
                .ok()
                .and_then(|out| {
                    if out.status.success() {
                        String::from_utf8(out.stdout).ok().map(|s| s.trim().to_string())
                    } else {
                        None
                    }
                })
        })
}

/// Verifies user authentication password using system unix_chkpwd helper.
/// Runs in a worker thread with timeout to prevent main event loop deadlocks.
pub fn verify_pam_password(password: &str) -> bool {
    let pwd = password.to_string();
    let (tx, rx) = std::sync::mpsc::channel();
    std::thread::spawn(move || {
        let res = verify_pam_password_sync(&pwd);
        let _ = tx.send(res);
    });

    rx.recv_timeout(std::time::Duration::from_secs(3)).unwrap_or(false)
}

fn verify_pam_password_sync(password: &str) -> bool {
    let user = match get_current_username() {
        Some(u) => u,
        None => {
            tracing::error!("Could not resolve active username for PAM authentication");
            return false;
        }
    };

    let chkpwd_paths = [
        "/run/wrappers/bin/unix_chkpwd",
        "/usr/sbin/unix_chkpwd",
        "/sbin/unix_chkpwd",
        "unix_chkpwd",
    ];

    for path in &chkpwd_paths {
        if let Ok(mut child) = std::process::Command::new(path)
            .arg(&user)
            .stdin(std::process::Stdio::piped())
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .spawn()
        {
            if let Some(mut stdin) = child.stdin.take() {
                use std::io::Write;
                let _ = stdin.write_all(password.as_bytes());
                let _ = stdin.write_all(b"\0");
                let _ = stdin.flush();
            }
            if let Ok(status) = child.wait() {
                return status.success();
            }
        }
    }

    false
}

/// Novo prazo do popup transitório quando o ponteiro está sobre ele (reinicia `auto_close_ms`);
/// `None` = manter o prazo atual (sem prazo, sem ponteiro ou popup sem `auto_close_ms`).
pub(crate) fn held_popup_deadline(
    deadline: Option<std::time::Instant>,
    hovered: bool,
    auto_close_ms: Option<u32>,
    now: std::time::Instant,
) -> Option<std::time::Instant> {
    if deadline.is_none() || !hovered {
        return None;
    }
    auto_close_ms.map(|ms| now + std::time::Duration::from_millis(ms as u64))
}

#[cfg(test)]
mod tests;
