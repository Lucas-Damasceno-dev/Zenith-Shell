//! Headless Rendering Pipeline & Off-screen Buffer Verification.

use cosmic_text::{FontSystem, SwashCache};
use zenith_layout::{Color, ComputedBox};
use zenith_render::{
    box_visual_bounds, compute_damage_rect, DamageRect, DamageRing, ShmFallbackRenderer,
};

#[test]
fn test_shm_offscreen_render_pipeline() {
    let width = 800;
    let height = 60;
    let mut canvas = vec![0u8; (width * height * 4) as usize];
    let mut font_system = FontSystem::new();
    let mut swash_cache = SwashCache::new();

    let boxes = vec![
        ComputedBox {
            x: 0.0,
            y: 0.0,
            width: 800.0,
            height: 60.0,
            background_color: Color::rgb(30, 30, 46),
            border_color: Color::rgb(203, 166, 247),
            border_width: 2.0,
            border_radius: 12.0,
            ..Default::default()
        },
        ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 120.0,
            height: 40.0,
            background_color: Color::rgba(49, 50, 68, 220),
            border_radius: 8.0,
            ..Default::default()
        },
        ComputedBox {
            x: 700.0,
            y: 15.0,
            width: 80.0,
            height: 30.0,
            text: Some((std::sync::Arc::from("12:00"), Color::rgb(205, 214, 244), 14.0)),
            ..Default::default()
        },
    ];

    let rendered = ShmFallbackRenderer::render_boxes(
        &mut canvas,
        &boxes,
        width,
        height,
        1.0,
        &mut font_system,
        &mut swash_cache,
        None,
        1.0,
    );

    assert!(rendered.is_ok(), "ShmFallbackRenderer should render boxes successfully");

    // Ensure non-empty pixel data in the canvas
    let non_zero_pixels = canvas.chunks_exact(4).filter(|p| p[3] > 0).count();
    assert!(
        non_zero_pixels > 1000,
        "Rendered canvas must contain non-transparent pixels (found {})",
        non_zero_pixels
    );
}

#[test]
fn test_damage_ring_quadruple_buffering_lifecycle() {
    let mut ring: DamageRing<4> = DamageRing::new();

    let rect1 = DamageRect::new(0, 0, 100, 40);
    let rect2 = DamageRect::new(700, 0, 100, 40);
    let (dmg1, dmg2) = (Some(rect1), Some(rect2));

    // Frame 0: cold start
    let r0 = ring.rotate_damage_with_age(dmg1, Some(0), 800, 60);
    assert_eq!(r0, Some(DamageRect::new(0, 0, 800, 60)));

    // Frame 1: age 1 (preceding frame)
    let r1 = ring.rotate_damage_with_age(dmg2, Some(1), 800, 60);
    assert_eq!(r1, dmg2);

    // Frame 2: age 2 (union with preceding frame)
    let r2 = ring.rotate_damage_with_age(dmg1, Some(2), 800, 60);
    assert_eq!(r2, Some(rect1.union(&rect2)));
}

#[test]
fn test_box_visual_bounds_with_padding() {
    let b = ComputedBox {
        x: 100.0,
        y: 50.0,
        width: 200.0,
        height: 80.0,
        background_color: Color::rgb(255, 0, 0),
        border_width: 2.0,
        ..Default::default()
    };

    let (x, y, w, h) = box_visual_bounds(&b, 1920.0);
    assert!(x <= 100.0, "Visual bounds x should contain origin");
    assert!(y <= 50.0, "Visual bounds y should contain origin");
    assert!(w >= 200.0, "Visual bounds width should cover box");
    assert!(h >= 80.0, "Visual bounds height should cover box");
}

#[test]
fn test_damage_rect_mutation_difference() {
    let b1 = ComputedBox {
        x: 10.0,
        y: 10.0,
        width: 50.0,
        height: 50.0,
        background_color: Color::rgb(0, 0, 0),
        ..Default::default()
    };
    let mut b2 = b1.clone();
    b2.background_color = Color::rgb(255, 255, 255);

    let dmg = compute_damage_rect(&[b1], &[b2], 800, 600);
    assert!(dmg.is_some(), "Damage rect must be detected on box change");
    let d = dmg.unwrap();
    assert!(d.x <= 10 && d.y <= 10, "Damage rect includes safety padding for anti-aliasing");
    assert!(d.width >= 50 && d.height >= 50, "Damage rect covers mutated box");
}
