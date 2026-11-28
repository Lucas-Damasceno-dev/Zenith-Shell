//! Bloqueio de sessão (ext-session-lock): superfícies por saída, autenticação PAM e desenho.

use super::*;

impl WaylandApp {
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
            let old_surfaces = std::mem::take(&mut self.session_lock.surfaces);
            for mut surf in old_surfaces {
                self.release_egl_surface(&mut surf.egl_surface);
            }
        }
        let _ = zenith_services::HyprlandService::dispatch("submap", "reset");
        self.close_popup();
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
}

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

/// Verifies user authentication password using system unix_chkpwd helper.
pub(crate) fn get_current_username() -> Option<String> {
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

pub(crate) fn verify_pam_password_sync(password: &str) -> bool {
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
