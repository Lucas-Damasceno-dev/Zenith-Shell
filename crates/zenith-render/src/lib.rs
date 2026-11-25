//! Zenith Rendering Subsystem — Hardware-accelerated GLES 3.0 & Contingency SHM Fallback.

pub mod atlas;
pub mod blur;
pub mod custom_shader;
pub mod damage;
pub mod gles;
pub mod image_cache;
pub mod primitives;
pub mod shm;

pub use atlas::GlyphAtlas;
pub use blur::DualKawaseBlur;
pub use custom_shader::CustomShaderPipeline;
pub use damage::{box_visual_bounds, compute_damage_rect, DamageRect, DamageRing};
pub use gles::GlesRenderer;
pub use image_cache::ImageCache;
pub use primitives::{gradient_projection_t, SdfInstance, SdfRectShader};
pub use shm::ShmFallbackRenderer;

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_shm_rounded_rect_path() {
        let p1 = ShmFallbackRenderer::build_rounded_rect_path(0.0, 0.0, 100.0, 40.0, 8.0);
        assert!(p1.is_some());

        let p2 = ShmFallbackRenderer::build_rounded_rect_path(10.0, 10.0, 50.0, 50.0, 0.0);
        assert!(p2.is_some());
    }

    #[test]
    fn test_shm_render_boxes_empty() {
        let mut canvas = vec![0u8; 100 * 100 * 4];
        let mut font_system = cosmic_text::FontSystem::new();
        let mut swash_cache = cosmic_text::SwashCache::new();
        let res = ShmFallbackRenderer::render_boxes(
            &mut canvas,
            &[],
            100,
            100,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        );
        assert!(res.is_ok());
    }

    #[test]
    fn test_shm_render_slider_and_switch() {
        use zenith_layout::{Color, ComputedBox, ComputedSlider, ComputedSwitch};

        let mut canvas = vec![0u8; 200 * 100 * 4];
        let mut font_system = cosmic_text::FontSystem::new();
        let mut swash_cache = cosmic_text::SwashCache::new();

        let slider_box = ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 150.0,
            height: 20.0,
            background_color: Color::transparent(),
            border_color: Color::transparent(),
            border_width: 0.0,
            border_radius: 0.0,
            shadow: None,
            gradient: None,
            custom_shader: None,
            text: None,
            image: None,
            text_input: None,
            slider: Some(ComputedSlider {
                id: Some("slider_vol".to_string()),
                min: 0.0,
                max: 100.0,
                value: 65.0,
                track_height: 6.0,
                thumb_radius: 6.0,
                track_color: Color::rgba(255, 255, 255, 30),
                active_track_color: Color::rgb(100, 150, 250),
                thumb_color: Color::rgb(255, 255, 255),
                on_change: Some("vol_change".into()),
            }),
            switch: None,
            overflow: zenith_layout::Overflow::Visible,
            scroll_offset_y: 0.0,
            clip_rect: None,
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
            tooltip_active: false,
            hover_background: None,
            hover_border_color: None,
            hovered: false,
            corner_radii: None,
            font_family: None,
            font_weight: None,
            opacity: 1.0,
            wrap: false,
            scroll_max: 0.0,
            scroll_id: None,
            drag_id: None,
            on_drop: None,
            focused: false,
            transition: None,
            anim: None,
            ..Default::default()
        };

        let switch_box = ComputedBox {
            x: 10.0,
            y: 40.0,
            width: 42.0,
            height: 22.0,
            background_color: Color::transparent(),
            border_color: Color::transparent(),
            border_width: 0.0,
            border_radius: 11.0,
            shadow: None,
            gradient: None,
            custom_shader: None,
            text: None,
            image: None,
            text_input: None,
            slider: None,
            switch: Some(ComputedSwitch {
                id: Some("sw_wifi".to_string()),
                checked: true,
                active_color: Color::rgb(50, 120, 240),
                inactive_color: Color::rgba(255, 255, 255, 30),
                thumb_color: Color::rgb(255, 255, 255),
                on_toggle: Some("wifi_toggle".into()),
            }),
            overflow: zenith_layout::Overflow::Visible,
            scroll_offset_y: 0.0,
            clip_rect: None,
            on_click: None,
            on_right_click: None,
            on_middle_click: None,
            on_scroll_up: None,
            on_scroll_down: None,
            tooltip: None,
            tooltip_active: false,
            hover_background: None,
            hover_border_color: None,
            hovered: false,
            corner_radii: None,
            font_family: None,
            font_weight: None,
            opacity: 1.0,
            wrap: false,
            scroll_max: 0.0,
            scroll_id: None,
            drag_id: None,
            on_drop: None,
            focused: false,
            transition: None,
            anim: None,
            ..Default::default()
        };

        let res = ShmFallbackRenderer::render_boxes(
            &mut canvas,
            &[slider_box, switch_box],
            200,
            100,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        );
        assert!(res.is_ok());

        // Ensure canvas was drawn to (non-zero alpha / bytes)
        assert!(canvas.iter().any(|&b| b != 0));
    }

    #[test]
    fn test_sdf_instance_layout_and_gradient_builder() {
        let base = SdfInstance::new(
            (0.0, 0.0, 120.0, 40.0),
            (4.0, 4.0, 112.0, 32.0),
            8.0,
            (0.2, 0.4, 0.8, 1.0),
            (1.0, 1.0, 1.0, 0.2),
            1.0,
            None,
            1.0,
            None,
        );
        assert_eq!(std::mem::size_of::<SdfInstance>(), 52 * std::mem::size_of::<f32>());
        assert_eq!(std::mem::size_of::<SdfInstance>() % std::mem::align_of::<f32>(), 0);
        assert_eq!(base.gradient_geom, [0.0; 4]);
        assert_eq!(base.bg_color_to, [0.0; 4]);
        assert_eq!(base.gradient_box, [0.0; 4]);
        assert_eq!(base.inner_highlight, [0.0; 4]);

        let with_grad = base
            .with_corners(Some([4.0, 6.0, 8.0, 10.0]))
            .with_gradient(Some(((0.9, 0.3, 0.6, 0.85), 135.0)))
            .with_gradient_box(Some((10.0, 20.0, 200.0, 6.0)))
            .with_inner_highlight(Some((1.0, 1.0, 1.0, 0.3)));
        assert_eq!(with_grad.bg_color, [0.2, 0.4, 0.8, 1.0]);
        assert_eq!(with_grad.bg_color_to, [0.9, 0.3, 0.6, 0.85]);
        assert_eq!(with_grad.corner_radii, [4.0, 6.0, 8.0, 10.0]);
        assert_eq!(with_grad.gradient_geom[0], 1.0);
        assert!((with_grad.gradient_geom[1] - 135.0f32.to_radians()).abs() < 1e-6);
        assert_eq!(with_grad.gradient_box, [10.0, 20.0, 200.0, 6.0]);
        assert_eq!(with_grad.inner_highlight, [1.0, 1.0, 1.0, 0.3]);

        let with_radial = base.with_radial_gradient((0.1, 0.2, 0.3, 1.0), 0.25, 0.75, 0.9);
        assert_eq!(with_radial.gradient_geom, [2.0, 0.25, 0.75, 0.9]);
        assert_eq!(with_radial.bg_color_to, [0.1, 0.2, 0.3, 1.0]);

        let cleared = with_grad.with_gradient(None);
        assert_eq!(cleared.gradient_geom, [0.0; 4]);
        assert_eq!(cleared.bg_color_to, [0.0; 4]);
    }

    #[test]
    fn test_gradient_projection_matches_shm_axis() {
        let shm_t = |local_pos: (f32, f32), w: f32, h: f32, angle: f32| -> f32 {
            let (dx, dy) = crate::gradient_axis(angle, w, h);
            let denom = 2.0 * (dx * dx + dy * dy);
            if denom <= 1e-6 {
                return 0.5;
            }
            ((local_pos.0 * dx + local_pos.1 * dy) / denom + 0.5).clamp(0.0, 1.0)
        };

        let (w, h) = (200.0f32, 40.0f32);
        let half = (w * 0.5, h * 0.5);

        // 0°: esquerda -> direita
        assert!((gradient_projection_t((-half.0, 0.0), half, 0.0) - 0.0).abs() < 1e-5);
        assert!((gradient_projection_t((0.0, 0.0), half, 0.0) - 0.5).abs() < 1e-5);
        assert!((gradient_projection_t((half.0, 0.0), half, 0.0) - 1.0).abs() < 1e-5);

        // 90°: cima -> baixo
        assert!((gradient_projection_t((0.0, -half.1), half, 90.0) - 0.0).abs() < 1e-5);
        assert!((gradient_projection_t((0.0, 0.0), half, 90.0) - 0.5).abs() < 1e-5);
        assert!((gradient_projection_t((0.0, half.1), half, 90.0) - 1.0).abs() < 1e-5);

        // 180°: direita -> esquerda
        assert!((gradient_projection_t((-half.0, 0.0), half, 180.0) - 1.0).abs() < 1e-5);
        assert!((gradient_projection_t((0.0, 0.0), half, 180.0) - 0.5).abs() < 1e-5);
        assert!((gradient_projection_t((half.0, 0.0), half, 180.0) - 0.0).abs() < 1e-5);

        // Paridade exata com `shm.rs::gradient_axis` em todos os ângulos (inclusive 45° e 135°)
        for angle in [0.0, 45.0, 90.0, 135.0, 180.0, 270.0] {
            for &lx in &[-100.0, -50.0, 0.0, 50.0, 100.0] {
                for &ly in &[-20.0, 0.0, 20.0] {
                    let gles_t = gradient_projection_t((lx, ly), half, angle);
                    let expected_t = shm_t((lx, ly), w, h, angle);
                    assert!(
                        (gles_t - expected_t).abs() < 1e-5,
                        "divergência em angle={angle} pos=({lx},{ly}): gles={gles_t} shm={expected_t}"
                    );
                }
            }
        }
    }

    #[test]
    fn test_resolve_default_font() {
        assert_eq!(gles::resolve_default_font(None), "Inter");
        assert_eq!(gles::resolve_default_font(Some("")), "Inter");
        assert_eq!(gles::resolve_default_font(Some("   ")), "Inter");
        assert_eq!(gles::resolve_default_font(Some("Custom")), "Custom");
    }

    #[test]
    fn test_gles_collect_sdf_instances_gradient_slider_and_switch() {
        use zenith_layout::{Color, ComputedBox, ComputedSlider, ComputedSwitch, GradientStyle};

        let grad = GradientStyle::linear(Color::rgb(200, 100, 250), Color::rgb(250, 120, 180), 135.0);

        // 1. Caixa normal transparente apenas com gradiente -> visível e com gradiente
        let grad_box = ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 120.0,
            height: 40.0,
            background_color: Color::transparent(),
            gradient: Some(grad),
            ..Default::default()
        };
        let mut instances = Vec::new();
        gles::collect_sdf_instances(&mut instances, std::slice::from_ref(&grad_box), 400, 300, 1.0, None, 1.0, false);
        assert_eq!(instances.len(), 1);
        assert_eq!(instances[0].gradient_geom[0], 1.0);
        assert!((instances[0].gradient_geom[1] - 135.0f32.to_radians()).abs() < 1e-6);
        assert!((instances[0].bg_color[0] - 200.0 / 255.0).abs() < 1e-5);
        assert!((instances[0].bg_color_to[0] - 250.0 / 255.0).abs() < 1e-5);

        // Caixa normal em hover com hover_background usa cor sólida de hover e desliga gradiente
        let mut hovered_box = grad_box;
        hovered_box.hovered = true;
        hovered_box.hover_background = Some(Color::rgb(60, 70, 80));
        gles::collect_sdf_instances(&mut instances, &[hovered_box], 400, 300, 1.0, None, 1.0, false);
        assert_eq!(instances.len(), 1);
        assert_eq!(instances[0].gradient_geom[0], 0.0);
        assert!((instances[0].bg_color[0] - 60.0 / 255.0).abs() < 1e-5);

        // 2. Slider com gradiente -> 4 instâncias (trilha fundo, trilha ativa gradiente, thumb, núcleo)
        let slider_box = ComputedBox {
            x: 20.0,
            y: 20.0,
            width: 160.0,
            height: 24.0,
            background_color: Color::transparent(),
            gradient: Some(grad),
            slider: Some(ComputedSlider {
                id: Some("vol".into()),
                min: 0.0,
                max: 100.0,
                value: 50.0,
                track_height: 6.0,
                thumb_radius: 7.0,
                track_color: Color::rgba(255, 255, 255, 30),
                active_track_color: Color::rgb(100, 150, 250),
                thumb_color: Color::rgb(255, 255, 255),
                on_change: None,
            }),
            ..Default::default()
        };
        gles::collect_sdf_instances(&mut instances, &[slider_box], 400, 300, 1.0, None, 1.0, false);
        assert_eq!(instances.len(), 4);
        // Trilha ativa mapeada sobre a trilha inteira
        assert_eq!(instances[1].gradient_geom[0], 1.0);
        assert_eq!(instances[1].box_geom, [20.0, 29.0, 80.0, 6.0]);
        assert_eq!(instances[1].gradient_box, [20.0, 29.0, 160.0, 6.0]);
        // Thumb com sombra, borda sutil e quad expandido
        assert_eq!(instances[2].shadow_color, [0.0, 0.0, 0.0, 0.28]);
        assert_eq!(instances[2].shadow_geom, [0.0, 1.0, 2.5, 1.0]);
        assert!(instances[2].border_color[3] > 0.0 && instances[2].radius_border_alpha[1] > 0.0);
        assert!(instances[2].rect[0] < instances[2].box_geom[0]);
        // Núcleo de destaque usa active_track_color
        assert!((instances[3].bg_color[0] - 100.0 / 255.0).abs() < 1e-5);

        // 3. Switch checked=true com gradiente -> pílula com gradiente + knob à direita com sombra
        let switch_on = ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 44.0,
            height: 22.0,
            background_color: Color::transparent(),
            gradient: Some(grad),
            switch: Some(ComputedSwitch {
                id: Some("sw".into()),
                checked: true,
                active_color: Color::rgb(100, 150, 250),
                inactive_color: Color::rgb(60, 60, 70),
                thumb_color: Color::rgb(255, 255, 255),
                on_toggle: None,
            }),
            ..Default::default()
        };
        gles::collect_sdf_instances(&mut instances, std::slice::from_ref(&switch_on), 400, 300, 1.0, None, 1.0, false);
        assert_eq!(instances.len(), 2);
        assert_eq!(instances[0].gradient_geom[0], 1.0);
        assert!(instances[1].shadow_color[3] > 0.0);
        assert!(instances[1].box_geom[0] > 20.0, "knob checked deve ficar à direita");
        assert!(instances[1].rect[0] < instances[1].box_geom[0]);

        // Switch checked=false ignora gradiente na pílula e move knob para a esquerda
        let mut switch_off = switch_on;
        switch_off.switch.as_mut().unwrap().checked = false;
        gles::collect_sdf_instances(&mut instances, &[switch_off], 400, 300, 1.0, None, 1.0, false);
        assert_eq!(instances.len(), 2);
        assert_eq!(instances[0].gradient_geom[0], 0.0);
        assert_eq!(instances[1].box_geom[0], 12.0);

        // 4. Radial gradient + inner_highlight + pressed + interpolated hover
        let radial_box = ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 100.0,
            height: 40.0,
            background_color: Color::rgb(20, 20, 20),
            gradient: Some(GradientStyle::radial(Color::rgb(255, 0, 0), Color::rgb(0, 0, 255), 0.3, 0.7, 0.8)),
            inner_highlight: Some(Color::rgba(255, 255, 255, 80)),
            ..Default::default()
        };
        gles::collect_sdf_instances(&mut instances, &[radial_box], 400, 300, 1.0, None, 1.0, false);
        assert_eq!(instances.len(), 1);
        assert_eq!(instances[0].gradient_geom, [2.0, 0.3, 0.7, 0.8]);
        assert!((instances[0].inner_highlight[3] - 80.0 / 255.0).abs() < 1e-5);

        // Box with ONLY inner_highlight still emits SDF instance
        let hl_only = ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 100.0,
            height: 40.0,
            inner_highlight: Some(Color::rgba(255, 255, 255, 50)),
            ..Default::default()
        };
        gles::collect_sdf_instances(&mut instances, &[hl_only], 400, 300, 1.0, None, 1.0, false);
        assert_eq!(instances.len(), 1);

        // Pressed box uses pressed_background in SDF instance
        let pressed_box = ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 100.0,
            height: 40.0,
            background_color: Color::rgb(100, 100, 100),
            pressed_background: Some(Color::rgb(10, 20, 30)),
            pressed: true,
            on_click: Some("btn".into()),
            ..Default::default()
        };
        gles::collect_sdf_instances(&mut instances, &[pressed_box], 400, 300, 1.0, None, 1.0, false);
        assert_eq!(instances.len(), 1);
        assert!((instances[0].bg_color[0] - 10.0 / 255.0).abs() < 1e-5);
        assert!((instances[0].bg_color[2] - 30.0 / 255.0).abs() < 1e-5);
    }
}

/// Retângulo de uma caixa durante a mola de abertura/fechamento do popup: UMA transformação em torno
/// de `anchor` (centro horizontal e topo da raiz), igual para todas as caixas. Antes cada caixa escalava
/// em torno do próprio centro: o cartão do Launcher encolhia ~40 px enquanto o texto (caixas pequenas)
/// quase não se movia, e o rodapé "vazava" da moldura durante a abertura. Mola = 1 → identidade.
#[inline]
pub fn spring_rect(bx: f32, by: f32, bw: f32, bh: f32, anchor: (f32, f32), scale_x: f32, scale_y: f32) -> (f32, f32, f32, f32) {
    (anchor.0 + (bx - anchor.0) * scale_x, anchor.1 + (by - anchor.1) * scale_y, bw * scale_x, bh * scale_y)
}

#[cfg(test)]
mod spring_rect_tests {
    use super::spring_rect;

    #[test]
    fn test_spring_rect_keeps_children_inside_parent() {
        let anchor = (500.0, 0.0);
        let (sx, sy) = (0.95, 0.88);
        // cartão 0..580 e rodapé 546..558 dentro dele
        let card = spring_rect(180.0, 0.0, 640.0, 580.0, anchor, sx, sy);
        let footer = spring_rect(200.0, 546.0, 144.0, 12.0, anchor, sx, sy);
        assert!(footer.1 >= card.1 && footer.1 + footer.3 <= card.1 + card.3, "rodapé dentro do cartão: {footer:?} em {card:?}");
        assert!(footer.0 >= card.0 && footer.0 + footer.2 <= card.0 + card.2);
        // mola assentada = identidade
        assert_eq!(spring_rect(10.0, 20.0, 30.0, 40.0, anchor, 1.0, 1.0), (10.0, 20.0, 30.0, 40.0));
    }
}

/// Shader de gradiente linear ou radial do tiny-skia para uma caixa.
/// Linear: eixo pelo centro no `angle` (graus; 0 = esquerda→direita, 90 = cima→baixo).
/// Radial: centro `(x + cx * w, y + cy * h)` e raio `max(radius * max(w, h), 1.0)`.
/// `alpha` multiplica as paradas. `None` se a caixa for degenerada.
pub fn gradient_shader(
    g: &zenith_layout::GradientStyle,
    x: f32,
    y: f32,
    w: f32,
    h: f32,
    alpha: f32,
) -> Option<tiny_skia::Shader<'static>> {
    if w <= 0.0 || h <= 0.0 {
        return None;
    }
    let stop = |c: zenith_layout::Color, pos: f32| {
        let a = (c.a as f32 * alpha.clamp(0.0, 1.0)) as u8;
        tiny_skia::GradientStop::new(pos, tiny_skia::Color::from_rgba8(c.r, c.g, c.b, a))
    };
    let stops = vec![stop(g.from, 0.0), stop(g.to, 1.0)];
    match g.kind {
        zenith_layout::GradientKind::Linear => {
            let (dx, dy) = gradient_axis(g.angle, w, h);
            let (cx, cy) = (x + w * 0.5, y + h * 0.5);
            tiny_skia::LinearGradient::new(
                tiny_skia::Point::from_xy(cx - dx, cy - dy),
                tiny_skia::Point::from_xy(cx + dx, cy + dy),
                stops,
                tiny_skia::SpreadMode::Pad,
                tiny_skia::Transform::identity(),
            )
        }
        zenith_layout::GradientKind::Radial => {
            let center = tiny_skia::Point::from_xy(x + g.cx * w, y + g.cy * h);
            let r = (g.radius * w.max(h)).max(1.0);
            tiny_skia::RadialGradient::new(
                center,
                0.0,
                center,
                r,
                stops,
                tiny_skia::SpreadMode::Pad,
                tiny_skia::Transform::identity(),
            )
        }
    }
}

/// Meio-eixo do gradiente (do centro até a borda) no ângulo dado, projetado para cobrir a caixa.
pub fn gradient_axis(angle_deg: f32, w: f32, h: f32) -> (f32, f32) {
    let r = angle_deg.to_radians();
    let (ux, uy) = (r.cos(), r.sin());
    // Comprimento que leva o eixo até o canto mais distante na direção (u): |w·ux| + |h·uy|
    let half = (w * ux.abs() + h * uy.abs()) * 0.5;
    (ux * half, uy * half)
}

#[cfg(test)]
mod gradient_tests {
    use super::gradient_axis;

    #[test]
    fn test_gradient_axis_covers_box() {
        // 90° (cima→baixo) numa caixa 200×40: eixo vertical de meia altura
        let (dx, dy) = gradient_axis(90.0, 200.0, 40.0);
        assert!(dx.abs() < 1e-3 && (dy - 20.0).abs() < 1e-3, "{dx} {dy}");
        // 0° (esquerda→direita): meia largura
        let (dx, dy) = gradient_axis(0.0, 200.0, 40.0);
        assert!((dx - 100.0).abs() < 1e-3 && dy.abs() < 1e-3);
        // 45°: projeção alcança o canto
        let (dx, dy) = gradient_axis(45.0, 100.0, 100.0);
        assert!((dx - 50.0).abs() < 1e-2 && (dy - 50.0).abs() < 1e-2, "{dx} {dy}");
    }
}
