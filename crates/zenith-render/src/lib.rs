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
pub use primitives::SdfRectShader;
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
