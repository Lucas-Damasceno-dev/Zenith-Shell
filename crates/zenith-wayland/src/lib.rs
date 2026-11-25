//! Zenith Wayland - Protocol bindings and layer-shell integration.
pub mod clipboard;
pub mod egl;
pub mod fractional_scale;
pub mod gestures;
pub mod headless;
pub mod ime;
pub mod idle;
pub mod monitor;
mod actions;
mod autohide;
mod bar;
mod dock;
mod draw;
mod focus;
mod handlers;
mod osd;
mod popup;
mod protocols;
mod session_lock;
pub use zenith_render as render;

pub use clipboard::ClipboardManager;
pub use gestures::{GesturePhase, PinchGestureEvent, PointerGesturesManager, SwipeGestureEvent};
pub use headless::HeadlessEngine;
pub use idle::{IdleEvent, IdleManager, IdleNotificationData, IdleStatus};
pub use ime::{ComposeResult, XkbComposeTracker};
pub use monitor::{MonitorLifecycleManager, MonitorState, OutputMode};
pub use session_lock::verify_pam_password;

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
use tracing::{debug, error, info, warn};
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
    /// Transições suaves de hover (100 ms ease-out via zenith_layout::apply_hover_animated)
    pub hover_anims: zenith_layout::HoverAnimState,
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
    /// Transições suaves de hover (100 ms ease-out via zenith_layout::apply_hover_animated)
    pub hover_anims: zenith_layout::HoverAnimState,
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
    /// Bounds `(x, y, w, h)` of the bar widget that triggered the next popup.
    pub popup_anchor_box: Option<(f32, f32, f32, f32)>,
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
    /// Campo focado declarado por overlay na última abertura (`Zenith.Window{ focus }`): aplicado
    /// ANTES da 1ª avaliação na próxima abertura, o que dispensa a reavaliação (~20 ms no Launcher)
    pub overlay_focus_cache: std::collections::HashMap<String, Option<String>>,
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

        // Pipeline padrão ("auto"): tenta EGL + OpenGL ES 3.0 em sessões Wayland com GPU real e cai
        // automaticamente para SHM tiny-skia em headless/pixman ou se EGL/GLES falhar.
        // ZENITH_RENDERER=shm força SHM; ZENITH_RENDERER=gpu força tentativa EGL/GLES.
        let renderer_env = std::env::var("ZENITH_RENDERER").ok();
        let wlr_backends = std::env::var("WLR_BACKENDS").ok();
        let wlr_renderer = std::env::var("WLR_RENDERER").ok();
        let use_gpu = Self::resolve_use_gpu(
            renderer_env.as_deref(),
            wlr_backends.as_deref(),
            wlr_renderer.as_deref(),
        );
        let (egl_context, gles_renderer) = if !use_gpu {
            info!("Renderer SHM tiny-skia ativo (ZENITH_RENDERER=gpu força EGL/GLES)");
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
            popup_anchor_box: None,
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
            overlay_focus_cache: std::collections::HashMap::new(),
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

    /// Polls completed background workers and triggers Promise resolution callbacks.
    pub fn poll_async_tasks(&mut self) -> Result<usize, Box<dyn std::error::Error>> {
        let mut count = self.runtime.poll_async_events()?;
        for requested in self.runtime.take_requested_actions() {
            self.execute_action(&requested);
            count += 1;
        }
        if self.runtime.check_close_requested() {
            self.close_popup();
            count += 1;
        }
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

    /// Decide se o pipeline EGL/GLES 3.0 deve ser inicializado.
    /// - `ZENITH_RENDERER=shm` → sempre SHM
    /// - `ZENITH_RENDERER=gpu` → tenta GPU (com fallback automático para SHM se EGL falhar)
    /// - ausente / `auto` → GPU em sessões Wayland reais; SHM em compositores headless/pixman
    pub fn resolve_use_gpu(
        zenith_renderer: Option<&str>,
        wlr_backends: Option<&str>,
        wlr_renderer: Option<&str>,
    ) -> bool {
        if let Some(val) = zenith_renderer.map(str::trim).filter(|s| !s.is_empty()) {
            if val.eq_ignore_ascii_case("shm") || val.eq_ignore_ascii_case("cpu") {
                return false;
            }
            if val.eq_ignore_ascii_case("gpu") || val.eq_ignore_ascii_case("gles") {
                return true;
            }
        }
        let is_headless = wlr_backends
            .is_some_and(|v| v.split(',').any(|p| p.trim().eq_ignore_ascii_case("headless")));
        let is_pixman = wlr_renderer.is_some_and(|v| v.trim().eq_ignore_ascii_case("pixman"));
        !(is_headless || is_pixman)
    }

    /// Atualiza o feedback visual de estado `pressed` na superfície sob o ponteiro ao pressionar/soltar.
    pub fn update_pressed(&mut self) {
        let pos = (self.pointer_pos.0 as f32, self.pointer_pos.1 as f32);
        let surf = self.pointer_surface.clone();
        let is_pressed = self.pointer_pressed;
        let changed = |boxes: &[zenith_layout::ComputedBox], s: &wayland_client::protocol::wl_surface::WlSurface| {
            let pointer = (surf.as_ref() == Some(s)).then_some(pos);
            let want = if is_pressed { zenith_layout::press_target(boxes, pointer) } else { None };
            want != boxes.iter().position(|b| b.pressed)
        };

        if self.bars.iter().any(|b| b.configured && changed(&b.computed_boxes, b.surface.wl_surface())) {
            if self.bars.iter().any(|b| b.frame_callback_pending) {
                self.needs_redraw_bars = true;
            } else {
                for bar in &mut self.bars {
                    bar.frame_callback_pending = bar.configured;
                }
                let _ = self.draw();
            }
        }
        if self.popup.as_ref().is_some_and(|p| p.configured && !p.closing && changed(&p.computed_boxes, p.surface.wl_surface())) {
            if let Some(ref mut popup) = self.popup {
                if popup.frame_callback_pending {
                    self.needs_redraw_popup = true;
                } else {
                    popup.frame_callback_pending = true;
                    let _ = self.draw_popup();
                }
            }
        }
        if self.osd.as_ref().is_some_and(|o| o.configured && !o.closing && changed(&o.computed_boxes, o.surface.wl_surface())) {
            if let Some(ref mut osd) = self.osd {
                if osd.frame_callback_pending {
                    self.needs_redraw_osd = true;
                } else {
                    osd.frame_callback_pending = true;
                    let _ = self.draw_osd();
                }
            }
        }
        if self.dock.as_ref().is_some_and(|d| changed(&d.computed_boxes, d.surface.wl_surface())) {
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

}

pub mod pointer;

pub mod keyboard;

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
