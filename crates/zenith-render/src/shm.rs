//! Fallback CPU Tiny-Skia / SHM Renderer for headless tests or legacy hardware.

use cosmic_text::{Buffer, FontSystem, Metrics, Shaping, SwashCache};
use zenith_layout::ComputedBox;

/// (retângulo em bits f32, largura, altura, máscara) do último clip usado
type CachedClipMask = ([u32; 4], u32, u32, tiny_skia::Mask);

thread_local! {
    static SHM_TEXT_BUFFER: std::cell::RefCell<Buffer> = std::cell::RefCell::new(Buffer::new_empty(Metrics::new(14.0, 18.0)));
    static SHM_IMAGE_CACHE: std::cell::RefCell<std::collections::HashMap<(String, u32, u32), Option<tiny_skia::Pixmap>>> = std::cell::RefCell::new(std::collections::HashMap::new());
}

pub struct ShmFallbackRenderer;

impl ShmFallbackRenderer {
    /// Retângulo arredondado com raio por canto (sup-esq, sup-dir, inf-dir, inf-esq): 4 coordenadas + 4 raios.
    #[allow(clippy::too_many_arguments)]
    pub fn build_rect_path_radii(x: f32, y: f32, w: f32, h: f32, rtl: f32, rtr: f32, rbr: f32, rbl: f32) -> Option<tiny_skia::Path> {
        let mut pb = tiny_skia::PathBuilder::new();
        let max_r = (w * 0.5).min(h * 0.5).max(0.0);
        let rtl = rtl.clamp(0.0, max_r);
        let rtr = rtr.clamp(0.0, max_r);
        let rbr = rbr.clamp(0.0, max_r);
        let rbl = rbl.clamp(0.0, max_r);

        if rtl <= 0.0 && rtr <= 0.0 && rbr <= 0.0 && rbl <= 0.0 {
            pb.move_to(x, y);
            pb.line_to(x + w, y);
            pb.line_to(x + w, y + h);
            pb.line_to(x, y + h);
            pb.close();
            return pb.finish();
        }

        pb.move_to(x + rtl, y);
        pb.line_to(x + w - rtr, y);
        if rtr > 0.0 {
            pb.quad_to(x + w, y, x + w, y + rtr);
        } else {
            pb.line_to(x + w, y);
        }
        pb.line_to(x + w, y + h - rbr);
        if rbr > 0.0 {
            pb.quad_to(x + w, y + h, x + w - rbr, y + h);
        } else {
            pb.line_to(x + w, y + h);
        }
        pb.line_to(x + rbl, y + h);
        if rbl > 0.0 {
            pb.quad_to(x, y + h, x, y + h - rbl);
        } else {
            pb.line_to(x, y + h);
        }
        pb.line_to(x, y + rtl);
        if rtl > 0.0 {
            pb.quad_to(x, y, x + rtl, y);
        } else {
            pb.line_to(x, y);
        }
        pb.close();
        pb.finish()
    }

    pub fn build_rounded_rect_path(x: f32, y: f32, w: f32, h: f32, radius: f32) -> Option<tiny_skia::Path> {
        Self::build_rect_path_radii(x, y, w, h, radius, radius, radius, radius)
    }

    /// Máscara retangular do clip de um container rolável (reaproveitada entre caixas do mesmo clip).
    fn clip_mask(rect: [f32; 4], width: u32, height: u32) -> Option<tiny_skia::Mask> {
        thread_local! {
            static LAST: std::cell::RefCell<Option<CachedClipMask>> = const { std::cell::RefCell::new(None) };
        }
        let key = rect.map(f32::to_bits);
        LAST.with(|cell| {
            let mut last = cell.borrow_mut();
            if let Some((k, w, h, mask)) = last.as_ref() {
                if *k == key && *w == width && *h == height {
                    return Some(mask.clone());
                }
            }
            let mut mask = tiny_skia::Mask::new(width, height)?;
            let r = tiny_skia::Rect::from_xywh(rect[0], rect[1], rect[2].max(0.0), rect[3].max(0.0))?;
            mask.fill_path(&tiny_skia::PathBuilder::from_rect(r), tiny_skia::FillRule::Winding, false, tiny_skia::Transform::identity());
            *last = Some((key, width, height, mask.clone()));
            Some(mask)
        })
    }

    #[allow(clippy::too_many_arguments)]
    pub fn render_boxes(
        canvas: &mut [u8],
        boxes: &[ComputedBox],
        width: u32,
        height: u32,
        spring_val: f32,
        font_system: &mut FontSystem,
        swash_cache: &mut SwashCache,
        damage_rect: Option<crate::damage::DamageRect>,
        scale_factor: f32,
    ) -> Result<(), Box<dyn std::error::Error>> {
        let surface_alpha = spring_val.clamp(0.0, 1.0);
        let scale_y = (0.88 + 0.12 * spring_val.clamp(0.0, 1.15)).max(0.0);
        let scale_x = (0.95 + 0.05 * spring_val.clamp(0.0, 1.15)).max(0.0);

        let root_max_y = if !boxes.is_empty() {
            (boxes[0].y + boxes[0].height) * scale_factor
        } else {
            height as f32
        };

        // Pass 1: Vector painting via tiny-skia on top of SHM canvas
        {
            let mut pixmap = tiny_skia::PixmapMut::from_bytes(canvas, width, height)
                .ok_or("Failed to wrap SHM canvas with tiny-skia PixmapMut")?;

            for (i, b) in boxes.iter().enumerate() {

                let alpha_factor = surface_alpha * b.opacity;
                if b.width <= 0.0 || b.height <= 0.0 {
                    continue;
                }

                let bx = b.x * scale_factor;
                let by = b.y * scale_factor;
                let bw = b.width * scale_factor;
                let bh = b.height * scale_factor;
                let border_radius = b.border_radius * scale_factor;
                let border_width = b.border_width * scale_factor;

                if i > 0 && by >= root_max_y - 2.0 * scale_factor {
                    continue;
                }

                let shadow_blur = b.shadow.as_ref().map(|s| s.blur * scale_factor).unwrap_or(0.0);
                let shadow_pad = if shadow_blur > 0.0 { shadow_blur * 2.5 } else { 2.0 * scale_factor };
                if let Some(rect) = damage_rect {
                    if !rect.intersects_rect(
                        (bx - shadow_pad) as i32,
                        (by - shadow_pad) as i32,
                        (bw + shadow_pad * 2.0) as i32,
                        (bh + shadow_pad * 2.0) as i32,
                    ) {
                        continue;
                    }
                }

                let cx = bx + bw * 0.5;
                let cy = by;
                let box_w = bw * scale_x;
                let mut box_h = bh * scale_y;
                if i > 0 && cy + box_h > root_max_y {
                    box_h = (root_max_y - cy).max(0.0);
                    if box_h <= 1.0 {
                        continue;
                    }
                }
                let box_x = cx - box_w * 0.5;
                let box_y = cy;

                if box_x + box_w <= 0.0 || box_x >= width as f32 || box_y + box_h <= 0.0 || box_y >= height as f32 {
                    continue;
                }

                // Containers com overflow scroll/hidden (clip_rect): fora do retângulo não pinta nada;
                // na interseção, fundo/borda/sombra passam por uma máscara (paridade com o shader GLES)
                let clip = b.clip_rect.map(|[cx, cy, cw, ch]| [cx * scale_factor, cy * scale_factor, cw * scale_factor, ch * scale_factor]);
                if let Some([cx, cy, cw, ch]) = clip {
                    if box_x >= cx + cw || box_x + box_w <= cx || box_y >= cy + ch || box_y + box_h <= cy {
                        continue;
                    }
                }
                let clip_mask = clip
                    .filter(|[cx, cy, cw, ch]| box_x < *cx || box_y < *cy || box_x + box_w > cx + cw || box_y + box_h > cy + ch)
                    .and_then(|rect| Self::clip_mask(rect, width, height));

                // Multi-pass drop shadow
                if let Some(ref shadow) = b.shadow {
                    if shadow.color.a > 0 && shadow.blur > 0.0 {
                        let blur = shadow.blur * scale_factor;
                        let offset_x = shadow.offset_x * scale_factor;
                        let offset_y = shadow.offset_y * scale_factor;
                        let steps = ((blur / 2.0).ceil() as usize).clamp(2, 5);
                        let base_alpha = shadow.color.a as f32 / (steps as f32 * 1.5);
                        for i in 1..=steps {
                            let spread = (i as f32 / steps as f32) * blur;
                            let sx = box_x + offset_x - spread * 0.5;
                            let sy = box_y + offset_y - spread * 0.5;
                            let sw = box_w + spread;
                            let sh = box_h + spread;
                            let sr = (border_radius + spread * 0.5).max(0.0);
                            if let Some(spath) = Self::build_rounded_rect_path(sx, sy, sw, sh, sr) {
                                let mut spaint = tiny_skia::Paint {
                                    anti_alias: true,
                                    ..Default::default()
                                };
                                let step_alpha = ((base_alpha * (1.0 - (i as f32 - 1.0) / steps as f32)).clamp(1.0, 255.0) * alpha_factor) as u8;
                                spaint.set_color_rgba8(shadow.color.r, shadow.color.g, shadow.color.b, step_alpha);
                                pixmap.fill_path(
                                    &spath,
                                    &spaint,
                                    tiny_skia::FillRule::Winding,
                                    tiny_skia::Transform::identity(),
                                    clip_mask.as_ref(),
                                );
                            }
                        }
                    }
                }

                // Raio por canto declarado (border_radius em tabela); senão, uniforme
                let path = if let Some([tl, tr, br, bl]) = b.corner_radii {
                    let s = scale_factor;
                    match Self::build_rect_path_radii(box_x, box_y, box_w, box_h, tl * s, tr * s, br * s, bl * s) {
                        Some(p) => p,
                        None => continue,
                    }
                } else {
                    match Self::build_rounded_rect_path(box_x, box_y, box_w, box_h, border_radius) {
                        Some(p) => p,
                        None => continue,
                    }
                };

                // Cores efetivas: troca pelas de hover quando a caixa está sob o cursor
                let bg_color = b.effective_background();
                let border_color = b.effective_border();

                // Fill background
                if bg_color.a > 0 {
                    let mut fill_paint = tiny_skia::Paint {
                        anti_alias: true,
                        ..Default::default()
                    };
                    fill_paint.set_color_rgba8(
                        bg_color.r,
                        bg_color.g,
                        bg_color.b,
                        (bg_color.a as f32 * alpha_factor) as u8,
                    );
                    pixmap.fill_path(&path, &fill_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), clip_mask.as_ref());
                }

                // Stroke border
                if border_width > 0.0 && border_color.a > 0 {
                    let mut stroke_paint = tiny_skia::Paint {
                        anti_alias: true,
                        ..Default::default()
                    };
                    stroke_paint.set_color_rgba8(
                        border_color.r,
                        border_color.g,
                        border_color.b,
                        (border_color.a as f32 * alpha_factor) as u8,
                    );
                    let stroke = tiny_skia::Stroke {
                        width: border_width,
                        ..Default::default()
                    };
                    pixmap.stroke_path(&path, &stroke_paint, &stroke, tiny_skia::Transform::identity(), clip_mask.as_ref());
                }

                // Images
                if let Some(ref src) = b.image {
                    let target_w = (box_w.round() as u32).max(1);
                    let target_h = (box_h.round() as u32).max(1);
                    SHM_IMAGE_CACHE.with(|cache_cell| {
                        let mut cache = cache_cell.borrow_mut();
                        if cache.len() >= 128 {
                            cache.clear();
                        }
                        let key = (src.to_string(), target_w, target_h);
                        let cached_opt = cache.entry(key).or_insert_with(|| {
                            if let Ok(decoded) = zenith_services::ImageService::load_image(src, Some(target_w), Some(target_h)) {
                                if let Some(size) = tiny_skia::IntSize::from_wh(decoded.width, decoded.height) {
                                    return tiny_skia::Pixmap::from_vec(decoded.rgba, size);
                                }
                            }
                            None
                        });
                        if let Some(ref src_pixmap) = cached_opt {
                            let scale_img_x = box_w / src_pixmap.width() as f32;
                            let scale_img_y = box_h / src_pixmap.height() as f32;
                            let transform = tiny_skia::Transform::from_translate(box_x, box_y).pre_scale(scale_img_x, scale_img_y);
                            let paint = tiny_skia::PixmapPaint {
                                opacity: alpha_factor,
                                blend_mode: tiny_skia::BlendMode::SourceOver,
                                quality: tiny_skia::FilterQuality::Bilinear,
                            };
                            pixmap.draw_pixmap(0, 0, src_pixmap.as_ref(), &paint, transform, None);
                        }
                    });
                }

                // TextInput focus outline
                if let Some(ref input) = b.text_input {
                    if input.active {
                        let mut focus_paint = tiny_skia::Paint {
                            anti_alias: true,
                            ..Default::default()
                        };
                        let accent = input.accent_color.unwrap_or(zenith_layout::Color::rgb(124, 77, 255));
                        // Alfa do destaque controla só o anel (0 = container já sinaliza o foco)
                        focus_paint.set_color_rgba8(accent.r, accent.g, accent.b, (accent.a as f32 * 0.86 * alpha_factor) as u8);
                        let focus_stroke = tiny_skia::Stroke {
                            width: 2.0,
                            ..Default::default()
                        };
                        pixmap.stroke_path(&path, &focus_paint, &focus_stroke, tiny_skia::Transform::identity(), None);
                    }
                }

                // Render Zenith.Slider
                if let Some(ref sl) = b.slider {
                    let track_h = (sl.track_height * scale_factor).max(2.0 * scale_factor);
                    let track_y = box_y + (box_h - track_h) * 0.5;
                    let norm = ((sl.value - sl.min) / (sl.max - sl.min).max(0.001)).clamp(0.0, 1.0);

                    // Background track
                    if let Some(track_path) = Self::build_rounded_rect_path(box_x, track_y, box_w, track_h, track_h * 0.5) {
                        let mut track_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                        track_paint.set_color_rgba8(
                            sl.track_color.r,
                            sl.track_color.g,
                            sl.track_color.b,
                            (sl.track_color.a as f32 * alpha_factor) as u8,
                        );
                        pixmap.fill_path(&track_path, &track_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), None);
                    }

                    // Active filled track
                    let active_w = box_w * norm;
                    if active_w > 1.0 {
                        if let Some(active_path) = Self::build_rounded_rect_path(box_x, track_y, active_w, track_h, track_h * 0.5) {
                            let mut active_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                            active_paint.set_color_rgba8(
                                sl.active_track_color.r,
                                sl.active_track_color.g,
                                sl.active_track_color.b,
                                (sl.active_track_color.a as f32 * alpha_factor) as u8,
                            );
                            pixmap.fill_path(&active_path, &active_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), None);
                        }
                    }

                    // Thumb
                    let thumb_d = sl.thumb_radius * 2.0 * scale_factor;
                    let thumb_x = (box_x + norm * (box_w - thumb_d)).clamp(box_x, box_x + box_w - thumb_d);
                    let thumb_y = box_y + (box_h - thumb_d) * 0.5;
                    if let Some(thumb_path) = Self::build_rounded_rect_path(thumb_x, thumb_y, thumb_d, thumb_d, sl.thumb_radius * scale_factor) {
                        let mut thumb_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                        thumb_paint.set_color_rgba8(
                            sl.thumb_color.r,
                            sl.thumb_color.g,
                            sl.thumb_color.b,
                            (sl.thumb_color.a as f32 * alpha_factor) as u8,
                        );
                        pixmap.fill_path(&thumb_path, &thumb_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), None);
                    }
                }

                // Render Zenith.Switch
                if let Some(ref sw) = b.switch {
                    let pill_radius = box_h * 0.5;
                    let bg_color = if sw.checked { sw.active_color } else { sw.inactive_color };
                    if let Some(pill_path) = Self::build_rounded_rect_path(box_x, box_y, box_w, box_h, pill_radius) {
                        let mut pill_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                        pill_paint.set_color_rgba8(
                            bg_color.r,
                            bg_color.g,
                            bg_color.b,
                            (bg_color.a as f32 * alpha_factor) as u8,
                        );
                        pixmap.fill_path(&pill_path, &pill_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), None);
                    }

                    // Sliding thumb
                    let thumb_d = (box_h - 4.0 * scale_factor).max(4.0 * scale_factor);
                    let thumb_r = thumb_d * 0.5;
                    let thumb_y = box_y + 2.0 * scale_factor;
                    let thumb_x = if sw.checked {
                        box_x + box_w - thumb_d - 2.0 * scale_factor
                    } else {
                        box_x + 2.0 * scale_factor
                    };
                    if let Some(thumb_path) = Self::build_rounded_rect_path(thumb_x, thumb_y, thumb_d, thumb_d, thumb_r) {
                        let mut thumb_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                        thumb_paint.set_color_rgba8(
                            sw.thumb_color.r,
                            sw.thumb_color.g,
                            sw.thumb_color.b,
                            (sw.thumb_color.a as f32 * alpha_factor) as u8,
                        );
                        pixmap.fill_path(&thumb_path, &thumb_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), None);
                    }
                }
            }
        }

        // Pass 2: cosmic-text glyphs (reusing thread-local Buffer)
        SHM_TEXT_BUFFER.with(|buf_cell| {
            let mut buffer = buf_cell.borrow_mut();
            for b in boxes {
                let alpha_factor = surface_alpha * b.opacity;
                let bx_orig = b.x * scale_factor;
                let by_orig = b.y * scale_factor;
                let bw_orig = b.width * scale_factor;
                let bh_orig = b.height * scale_factor;

                if by_orig >= root_max_y - 2.0 * scale_factor {
                    continue;
                }
                if let Some(rect) = damage_rect {
                    if !rect.intersects_rect(
                        (bx_orig - 4.0 * scale_factor) as i32,
                        (by_orig - 4.0 * scale_factor) as i32,
                        (bw_orig + 8.0 * scale_factor) as i32,
                        (bh_orig + 8.0 * scale_factor) as i32,
                    ) {
                        continue;
                    }
                }

                let text_to_draw: Option<(std::borrow::Cow<'_, str>, zenith_layout::Color, f32)> = if let Some((ref text, color, font_size)) = b.text {
                    Some((std::borrow::Cow::Borrowed(text.as_ref()), color, font_size * scale_factor))
                } else if let Some(ref input) = b.text_input {
                    let (txt, col) = if input.text.is_empty() {
                        (std::borrow::Cow::Borrowed(input.placeholder.as_str()), input.placeholder_color)
                    } else if input.active {
                        (std::borrow::Cow::Owned(format!("{}|", input.text)), input.color)
                    } else {
                        (std::borrow::Cow::Borrowed(input.text.as_str()), input.color)
                    };
                    Some((txt, col, input.font_size * scale_factor))
                } else {
                    None
                };

                if let Some((text, color, font_size)) = text_to_draw {
                    let line_height = font_size * 1.3;
                    let metrics = Metrics::new(font_size, line_height);
                    buffer.set_metrics(metrics);
                    // Texto com quebra usa a largura da caixa; o resto, linha única
                    buffer.set_size(if b.wrap { Some(bw_orig) } else { None }, None);
                    let is_complex = text.chars().any(|c| c as u32 > 0x0600);
                    let shaping = if is_complex { Shaping::Advanced } else { Shaping::Basic };
                    static FONT: std::sync::OnceLock<String> = std::sync::OnceLock::new();
                    let default_font = FONT.get_or_init(|| std::env::var("ZENITH_FONT").unwrap_or_else(|_| "JetBrainsMono Nerd Font".to_string()));
                    let font_family = b.font_family.as_deref().unwrap_or(default_font);
                    let font_weight = b.font_weight.unwrap_or(400);
                    buffer.set_text(
                        &text,
                        &cosmic_text::Attrs::new()
                            .family(cosmic_text::Family::Name(font_family))
                            .weight(cosmic_text::Weight(font_weight)),
                        shaping,
                        None,
                    );
                    buffer.shape_until_scroll(font_system, false);

                    let cosmic_color = cosmic_text::Color::rgba(
                        color.r,
                        color.g,
                        color.b,
                        (color.a as f32 * alpha_factor) as u8,
                    );
                    let cx = bx_orig + bw_orig * 0.5;
                    let cy = by_orig;
                    let box_w = bw_orig * scale_x;
                    let box_h = bh_orig * scale_y;
                    let box_x = cx - box_w * 0.5;
                    let box_y = cy;

                let bx = box_x as i32;
                let text_offset_y = ((box_h - line_height) / 2.0).max(0.0) as i32;
                let by = box_y as i32 + text_offset_y;

                let clip_rect = b.clip_rect.map(|[cx, cy, cw, ch]| {
                    [cx * scale_factor, cy * scale_factor, cw * scale_factor, ch * scale_factor]
                }).or(Some([box_x, box_y, box_w, box_h]));
                buffer.draw(
                    font_system,
                    swash_cache,
                    cosmic_color,
                    |gx, gy, _gw, _gh, glyph_color| {
                        let px = bx + gx;
                        let py = by + gy;
                        if let Some([cx, cy, cw, ch]) = clip_rect {
                            let pxf = px as f32;
                            let pyf = py as f32;
                            if pxf < cx || pxf > cx + cw || pyf < cy || pyf > cy + ch {
                                return;
                            }
                        }
                        if px >= 0 && px < width as i32 && py >= 0 && (py as f32) < root_max_y {
                            if let Some(rect) = damage_rect {
                                if !rect.contains_point(px, py) {
                                    return;
                                }
                            }
                            let idx = (py as usize * width as usize + px as usize) * 4;
                            let alpha = glyph_color.a() as u32;
                            if alpha > 0 && idx + 3 < canvas.len() {
                                // tiny-skia SHM canvas stores premultiplied RGBA in memory:
                                let bg_r = canvas[idx] as u32;
                                let bg_g = canvas[idx + 1] as u32;
                                let bg_b = canvas[idx + 2] as u32;
                                let bg_a = canvas[idx + 3] as u32;

                                let fg_r = glyph_color.r() as u32;
                                let fg_g = glyph_color.g() as u32;
                                let fg_b = glyph_color.b() as u32;
                                let inv_a = 255 - alpha;

                                let out_r = (((fg_r * alpha + bg_r * inv_a + 128) * 257) >> 16) as u8;
                                let out_g = (((fg_g * alpha + bg_g * inv_a + 128) * 257) >> 16) as u8;
                                let out_b = (((fg_b * alpha + bg_b * inv_a + 128) * 257) >> 16) as u8;
                                let out_a = (((alpha * 255 + bg_a * inv_a + 128) * 257) >> 16) as u8;

                                canvas[idx] = out_r;
                                canvas[idx + 1] = out_g;
                                canvas[idx + 2] = out_b;
                                canvas[idx + 3] = out_a;
                            }
                        }
                    },
                );
            }
        }
        });

        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::damage::DamageRect;
    use cosmic_text::{FontSystem, SwashCache};
    use zenith_layout::{Color, ComputedBox};

    fn make_test_context() -> (FontSystem, SwashCache) {
        (FontSystem::new(), SwashCache::new())
    }

    #[test]
    fn test_path_geometry_valid_and_bounds() {
        // Uniform rounded rect path
        let path = ShmFallbackRenderer::build_rounded_rect_path(10.0, 20.0, 100.0, 50.0, 8.0);
        assert!(path.is_some(), "Path with valid dimensions should return Some");
        let bounds = path.unwrap().bounds();
        assert!((bounds.x() - 10.0).abs() < 1e-3);
        assert!((bounds.y() - 20.0).abs() < 1e-3);
        assert!((bounds.width() - 100.0).abs() < 1e-3);
        assert!((bounds.height() - 50.0).abs() < 1e-3);

        // Path with zero radius (sharp rectangle)
        let path_sharp = ShmFallbackRenderer::build_rounded_rect_path(5.0, 15.0, 60.0, 40.0, 0.0);
        assert!(path_sharp.is_some());
        let bounds_sharp = path_sharp.unwrap().bounds();
        assert!((bounds_sharp.x() - 5.0).abs() < 1e-3);
        assert!((bounds_sharp.y() - 15.0).abs() < 1e-3);
        assert!((bounds_sharp.width() - 60.0).abs() < 1e-3);
        assert!((bounds_sharp.height() - 40.0).abs() < 1e-3);

        // Specific corner radii
        let path_radii = ShmFallbackRenderer::build_rect_path_radii(0.0, 0.0, 80.0, 40.0, 2.0, 4.0, 6.0, 8.0);
        assert!(path_radii.is_some());
        let bounds_radii = path_radii.unwrap().bounds();
        assert!((bounds_radii.x() - 0.0).abs() < 1e-3);
        assert!((bounds_radii.y() - 0.0).abs() < 1e-3);
        assert!((bounds_radii.width() - 80.0).abs() < 1e-3);
        assert!((bounds_radii.height() - 40.0).abs() < 1e-3);
    }

    #[test]
    fn test_path_radii_larger_than_half_dimension_no_panic() {
        // Radii larger than half dimensions are clamped to max_r without panicking
        let path_oversized = ShmFallbackRenderer::build_rounded_rect_path(10.0, 10.0, 40.0, 20.0, 100.0);
        assert!(path_oversized.is_some());
        let bounds = path_oversized.unwrap().bounds();
        assert!((bounds.x() - 10.0).abs() < 1e-3);
        assert!((bounds.y() - 10.0).abs() < 1e-3);
        assert!((bounds.width() - 40.0).abs() < 1e-3);
        assert!((bounds.height() - 20.0).abs() < 1e-3);

        // Per-corner oversized radii
        let path_oversized_corners = ShmFallbackRenderer::build_rect_path_radii(
            0.0, 0.0, 50.0, 30.0, 999.0, 500.0, 200.0, 1000.0,
        );
        assert!(path_oversized_corners.is_some());
        let bounds_corners = path_oversized_corners.unwrap().bounds();
        assert!((bounds_corners.x() - 0.0).abs() < 1e-3);
        assert!((bounds_corners.y() - 0.0).abs() < 1e-3);
        assert!((bounds_corners.width() - 50.0).abs() < 1e-3);
        assert!((bounds_corners.height() - 30.0).abs() < 1e-3);
    }

    #[test]
    fn test_path_zero_or_negative_dimensions_no_panic() {
        // Zero or negative width / height must not panic
        let _ = ShmFallbackRenderer::build_rounded_rect_path(0.0, 0.0, 0.0, 40.0, 5.0);
        let _ = ShmFallbackRenderer::build_rounded_rect_path(0.0, 0.0, 40.0, 0.0, 5.0);
        let _ = ShmFallbackRenderer::build_rounded_rect_path(0.0, 0.0, -10.0, 40.0, 5.0);
        let _ = ShmFallbackRenderer::build_rounded_rect_path(0.0, 0.0, 40.0, -20.0, 5.0);
        let _ = ShmFallbackRenderer::build_rect_path_radii(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
        let _ = ShmFallbackRenderer::build_rect_path_radii(0.0, 0.0, -50.0, -50.0, 10.0, 10.0, 10.0, 10.0);
    }

    #[test]
    fn test_render_boxes_solid_opaque_box_pixels() {
        let width = 100;
        let height = 100;
        let mut canvas = vec![0u8; (width * height * 4) as usize];
        let (mut font_system, mut swash_cache) = make_test_context();

        let boxes = vec![ComputedBox {
            x: 20.0,
            y: 20.0,
            width: 40.0,
            height: 40.0,
            background_color: Color::rgba(210, 115, 65, 255),
            opacity: 1.0,
            ..Default::default()
        }];

        let res = ShmFallbackRenderer::render_boxes(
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
        assert!(res.is_ok());

        // Center pixel at (40, 40): inside the box
        let center_idx = ((40 * width + 40) * 4) as usize;
        assert_eq!(canvas[center_idx], 210, "Red channel at center");
        assert_eq!(canvas[center_idx + 1], 115, "Green channel at center");
        assert_eq!(canvas[center_idx + 2], 65, "Blue channel at center");
        assert_eq!(canvas[center_idx + 3], 255, "Alpha channel at center");

        // Pixels outside the box: (5, 5) and (80, 80)
        let out_idx_1 = ((5 * width + 5) * 4) as usize;
        assert_eq!(&canvas[out_idx_1..out_idx_1 + 4], &[0, 0, 0, 0], "Pixel (5,5) should be untouched");

        let out_idx_2 = ((80 * width + 80) * 4) as usize;
        assert_eq!(&canvas[out_idx_2..out_idx_2 + 4], &[0, 0, 0, 0], "Pixel (80,80) should be untouched");
    }

    #[test]
    fn test_render_boxes_zero_opacity_or_invalid_dimensions() {
        let width = 60;
        let height = 60;
        let mut canvas = vec![0u8; (width * height * 4) as usize];
        let (mut font_system, mut swash_cache) = make_test_context();

        // Opacity 0 should not paint anything
        let boxes_zero_opacity = vec![ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 40.0,
            height: 40.0,
            background_color: Color::rgb(255, 0, 0),
            opacity: 0.0,
            ..Default::default()
        }];

        let res = ShmFallbackRenderer::render_boxes(
            &mut canvas,
            &boxes_zero_opacity,
            width,
            height,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        );
        assert!(res.is_ok());
        assert!(canvas.iter().all(|&b| b == 0), "Zero opacity must not paint any pixels");

        // Width <= 0 or Height <= 0 should not paint anything
        let boxes_zero_dim = vec![
            ComputedBox {
                x: 10.0,
                y: 10.0,
                width: 0.0,
                height: 40.0,
                background_color: Color::rgb(0, 255, 0),
                opacity: 1.0,
                ..Default::default()
            },
            ComputedBox {
                x: 10.0,
                y: 10.0,
                width: -20.0,
                height: 40.0,
                background_color: Color::rgb(0, 0, 255),
                opacity: 1.0,
                ..Default::default()
            },
            ComputedBox {
                x: 10.0,
                y: 10.0,
                width: 40.0,
                height: 0.0,
                background_color: Color::rgb(255, 255, 0),
                opacity: 1.0,
                ..Default::default()
            },
            ComputedBox {
                x: 10.0,
                y: 10.0,
                width: 40.0,
                height: -15.0,
                background_color: Color::rgb(255, 0, 255),
                opacity: 1.0,
                ..Default::default()
            },
        ];

        let res = ShmFallbackRenderer::render_boxes(
            &mut canvas,
            &boxes_zero_dim,
            width,
            height,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        );
        assert!(res.is_ok());
        assert!(canvas.iter().all(|&b| b == 0), "Non-positive width/height must not paint any pixels");
    }

    #[test]
    fn test_render_boxes_scale_factor() {
        let width = 100;
        let height = 100;
        let mut canvas = vec![0u8; (width * height * 4) as usize];
        let (mut font_system, mut swash_cache) = make_test_context();

        // Box: x=10, y=10, w=20, h=20.
        // At scale_factor = 2.0:
        // Scaled bounds: x=20, y=20, w=40, h=40 (spans [20..60, 20..60]).
        let boxes = vec![ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 20.0,
            height: 20.0,
            background_color: Color::rgba(180, 90, 45, 255),
            opacity: 1.0,
            ..Default::default()
        }];

        let res = ShmFallbackRenderer::render_boxes(
            &mut canvas,
            &boxes,
            width,
            height,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            2.0,
        );
        assert!(res.is_ok());

        // Under 2x scale, original center (20, 20) scales to (40, 40): inside!
        let center_idx = ((40 * width + 40) * 4) as usize;
        assert_eq!(canvas[center_idx], 180, "Red channel at scaled center (2x, 2y)");
        assert_eq!(canvas[center_idx + 3], 255, "Alpha at scaled center (2x, 2y)");

        // Pixel at (24, 24) = (2*12, 2*12): inside the scaled box
        let inner_idx = ((24 * width + 24) * 4) as usize;
        assert_eq!(canvas[inner_idx], 180);
        assert_eq!(canvas[inner_idx + 3], 255);

        // Pixel at (56, 56) = (2*28, 2*28): inside the scaled box [20..60]
        let inner_far_idx = ((56 * width + 56) * 4) as usize;
        assert_eq!(canvas[inner_far_idx], 180);
        assert_eq!(canvas[inner_far_idx + 3], 255);

        // Pixel at (10, 10): was in unscaled box, but outside scaled box [20..60]
        let out_idx = ((10 * width + 10) * 4) as usize;
        assert_eq!(&canvas[out_idx..out_idx + 4], &[0, 0, 0, 0], "Pixel (10,10) is outside the 2x scaled bounds");
    }

    #[test]
    fn test_render_boxes_damage_rect_culling() {
        let width = 100;
        let height = 100;
        let (mut font_system, mut swash_cache) = make_test_context();

        let boxes = vec![ComputedBox {
            x: 20.0,
            y: 20.0,
            width: 30.0,
            height: 30.0,
            background_color: Color::rgb(100, 150, 200),
            opacity: 1.0,
            ..Default::default()
        }];

        // Case 1: Damage rect does NOT intersect the box
        let mut canvas_culled = vec![0u8; (width * height * 4) as usize];
        let non_intersecting_damage = Some(DamageRect::new(80, 80, 15, 15));
        let res = ShmFallbackRenderer::render_boxes(
            &mut canvas_culled,
            &boxes,
            width,
            height,
            1.0,
            &mut font_system,
            &mut swash_cache,
            non_intersecting_damage,
            1.0,
        );
        assert!(res.is_ok());
        assert!(canvas_culled.iter().all(|&b| b == 0), "Box outside damage rect must not be rendered");

        // Case 2: Damage rect DOES intersect the box
        let mut canvas_damaged = vec![0u8; (width * height * 4) as usize];
        let intersecting_damage = Some(DamageRect::new(25, 25, 15, 15));
        let res = ShmFallbackRenderer::render_boxes(
            &mut canvas_damaged,
            &boxes,
            width,
            height,
            1.0,
            &mut font_system,
            &mut swash_cache,
            intersecting_damage,
            1.0,
        );
        assert!(res.is_ok());

        // Center pixel at (35, 35) must be painted
        let center_idx = ((35 * width + 35) * 4) as usize;
        assert_eq!(canvas_damaged[center_idx], 100, "Red channel of damaged box");
        assert_eq!(canvas_damaged[center_idx + 1], 150, "Green channel of damaged box");
        assert_eq!(canvas_damaged[center_idx + 2], 200, "Blue channel of damaged box");
        assert_eq!(canvas_damaged[center_idx + 3], 255, "Alpha channel of damaged box");
    }

    #[test]
    fn test_render_boxes_rounded_corners_pixel_transparency() {
        let width = 100;
        let height = 100;
        let mut canvas = vec![0u8; (width * height * 4) as usize];
        let (mut font_system, mut swash_cache) = make_test_context();

        // 80x80 box at (10, 10) with large border_radius = 35.0
        let boxes = vec![ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 80.0,
            height: 80.0,
            background_color: Color::rgba(255, 0, 0, 255),
            border_radius: 35.0,
            opacity: 1.0,
            ..Default::default()
        }];

        let res = ShmFallbackRenderer::render_boxes(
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
        assert!(res.is_ok());

        // Center at (50, 50): fully interior, full opacity
        let center_idx = ((50 * width + 50) * 4) as usize;
        let center_alpha = canvas[center_idx + 3];
        assert_eq!(center_alpha, 255, "Center of rounded box must be fully opaque");

        // Extreme top-left corner of bounding box at (10, 10):
        // Distance to arc center (45, 45) is sqrt(35^2 + 35^2) = 49.5 > 35,
        // so it must be outside the curved corner.
        let corner_idx = ((10 * width + 10) * 4) as usize;
        let corner_alpha = canvas[corner_idx + 3];
        assert!(corner_alpha < center_alpha, "Extreme corner must be less opaque than center");
        assert_eq!(corner_alpha, 0, "Extreme corner must remain completely transparent");
    }

    #[test]
    fn test_render_boxes_per_corner_radii() {
        let width = 80;
        let height = 80;
        let mut canvas = vec![0u8; (width * height * 4) as usize];
        let (mut font_system, mut swash_cache) = make_test_context();

        let boxes = vec![ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 60.0,
            height: 60.0,
            background_color: Color::rgb(50, 150, 250),
            corner_radii: Some([20.0, 0.0, 20.0, 0.0]),
            opacity: 1.0,
            ..Default::default()
        }];

        let res = ShmFallbackRenderer::render_boxes(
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
        assert!(res.is_ok());

        // Center must be painted
        let center_idx = ((40 * width + 40) * 4) as usize;
        assert_eq!(canvas[center_idx + 3], 255);

        // Top-left (with radius 20) corner at (10, 10): outside curve
        let tl_idx = ((10 * width + 10) * 4) as usize;
        assert_eq!(canvas[tl_idx + 3], 0);

        // Top-right (with radius 0) corner at (69, 10): inside square corner
        let tr_idx = ((10 * width + 69) * 4) as usize;
        assert_eq!(canvas[tr_idx + 3], 255);
    }

    #[test]
    fn test_render_boxes_invalid_buffer_size_returns_error_without_panic() {
        let (mut font_system, mut swash_cache) = make_test_context();
        let boxes = vec![ComputedBox {
            x: 0.0,
            y: 0.0,
            width: 50.0,
            height: 50.0,
            background_color: Color::rgb(255, 255, 255),
            ..Default::default()
        }];

        // Expected buffer size: 100 * 100 * 4 = 40000
        // Undersized buffer
        let mut undersized = vec![0u8; 100];
        let res_under = ShmFallbackRenderer::render_boxes(
            &mut undersized,
            &boxes,
            100,
            100,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        );
        assert!(res_under.is_err(), "Undersized canvas buffer must return Err");

        // Zero-length buffer
        let mut empty_canvas = vec![0u8; 0];
        let res_empty = ShmFallbackRenderer::render_boxes(
            &mut empty_canvas,
            &boxes,
            100,
            100,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        );
        assert!(res_empty.is_err(), "Zero-sized canvas buffer must return Err");

        // Near-boundary undersized buffer (40000 - 1)
        let mut boundary_undersized = vec![0u8; 39999];
        let res_boundary = ShmFallbackRenderer::render_boxes(
            &mut boundary_undersized,
            &boxes,
            100,
            100,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        );
        assert!(res_boundary.is_err(), "Buffer with (width * height * 4 - 1) bytes must return Err");

        // Zero width or zero height with arbitrary buffer
        let mut any_canvas = vec![0u8; 400];
        let res_zero_w = ShmFallbackRenderer::render_boxes(
            &mut any_canvas,
            &boxes,
            0,
            100,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        );
        assert!(res_zero_w.is_err(), "Zero width must return Err");

        let res_zero_h = ShmFallbackRenderer::render_boxes(
            &mut any_canvas,
            &boxes,
            100,
            0,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        );
        assert!(res_zero_h.is_err(), "Zero height must return Err");
    }
}

