//! Barras por saída: geometria (altura, âncora, zona exclusiva), criação e reconciliação com as saídas.

use super::*;

impl WaylandApp {
    /// Calcula a exclusive_zone efetiva de forma pura: 0 quando oculto ou desativado;
    /// reserva `target_height` quando visível (inclusive ao revelar via mouse em auto-hide)
    /// para redimensionar as janelas dinamicamente.
    pub fn eval_effective_exclusive_zone(
        _autohide: bool,
        is_hidden: bool,
        exclusive_setting: bool,
        target_height: u32,
    ) -> i32 {
        if is_hidden || !exclusive_setting {
            0
        } else {
            target_height as i32
        }
    }

    /// Computes the active Wayland exclusive zone based on auto-hide and user preference.
    pub fn compute_effective_exclusive_zone(&self) -> i32 {
        let exclusive_setting = self.runtime.storage.get("bar.exclusive_zone")
            .and_then(|v| v.as_bool())
            .unwrap_or(true);

        Self::eval_effective_exclusive_zone(
            self.bar_autohide,
            self.bar_hidden,
            exclusive_setting,
            self.get_bar_height(),
        )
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
        let initial_ez = self.compute_effective_exclusive_zone();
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
            hover_anims: zenith_layout::HoverAnimState::new(),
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
        let mut i = 0;
        while i < self.bars.len() {
            let keep = self.bars[i].output.as_ref().is_some_and(|o| wanted.iter().any(|(w, _)| w == o));
            if !keep {
                let mut bar = self.bars.remove(i);
                self.release_egl_surface(&mut bar.egl_surface);
            } else {
                i += 1;
            }
        }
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
    pub(crate) fn sync_bar_surfaces(&mut self) {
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
            let old_bars = std::mem::take(&mut self.bars);
            for mut bar in old_bars {
                self.release_egl_surface(&mut bar.egl_surface);
            }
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
}
