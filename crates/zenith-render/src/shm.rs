//! Fallback CPU Tiny-Skia / SHM Renderer for headless tests or legacy hardware.

use cosmic_text::{Buffer, FontSystem, Metrics, Shaping, SwashCache};
use zenith_layout::ComputedBox;

/// (retângulo em bits f32, largura, altura, máscara) do último clip usado
type CachedClipMask = ([u32; 4], u32, u32, tiny_skia::Mask);
const SHM_IMAGE_CACHE_MAX_ENTRIES: usize = 64;
const SHM_IMAGE_CACHE_MAX_BYTES: usize = 8 * 1024 * 1024;

#[inline]
fn fnv1a_64(bytes: &[u8]) -> u64 {
    let mut hash: u64 = 0xcbf2_9ce4_8422_2325;
    for &b in bytes {
        hash ^= b as u64;
        hash = hash.wrapping_mul(0x0100_0000_01b3);
    }
    hash
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
struct ShmImageCacheKey {
    src_hash: u64,
    src_len: usize,
    width: u32,
    height: u32,
    fit: u8,
}

struct ShmImageCacheEntry {
    pixmap: Option<tiny_skia::Pixmap>,
    bytes: usize,
    last_used: u64,
}

struct ShmImageCache {
    entries: std::collections::HashMap<ShmImageCacheKey, ShmImageCacheEntry>,
    total_bytes: usize,
    clock: u64,
}

impl ShmImageCache {
    fn new() -> Self {
        Self {
            entries: std::collections::HashMap::new(),
            total_bytes: 0,
            clock: 0,
        }
    }

    fn key_for(src: &str, width: u32, height: u32, fit: u8) -> ShmImageCacheKey {
        ShmImageCacheKey {
            src_hash: fnv1a_64(src.as_bytes()),
            src_len: src.len(),
            width,
            height,
            fit,
        }
    }

    fn next_tick(&mut self) -> u64 {
        self.clock = self.clock.wrapping_add(1);
        self.clock
    }

    fn get(&mut self, key: &ShmImageCacheKey) -> Option<&Option<tiny_skia::Pixmap>> {
        let tick = self.next_tick();
        let entry = self.entries.get_mut(key)?;
        entry.last_used = tick;
        Some(&entry.pixmap)
    }

    fn insert(
        &mut self,
        key: ShmImageCacheKey,
        pixmap: Option<tiny_skia::Pixmap>,
        max_entries: usize,
        max_bytes: usize,
    ) {
        let bytes = pixmap.as_ref().map(|p| p.data().len()).unwrap_or(0);
        let tick = self.next_tick();
        if let Some(prev) = self.entries.insert(key, ShmImageCacheEntry { pixmap, bytes, last_used: tick }) {
            self.total_bytes = self.total_bytes.saturating_sub(prev.bytes);
        }
        self.total_bytes = self.total_bytes.saturating_add(bytes);
        self.evict_to_budget(max_entries, max_bytes);
    }

    fn evict_to_budget(&mut self, max_entries: usize, max_bytes: usize) {
        while self.entries.len() > 1 && (self.entries.len() > max_entries || self.total_bytes > max_bytes) {
            let Some(oldest) = self
                .entries
                .iter()
                .min_by_key(|(_, entry)| entry.last_used)
                .map(|(k, _)| *k)
            else {
                break;
            };
            if let Some(removed) = self.entries.remove(&oldest) {
                self.total_bytes = self.total_bytes.saturating_sub(removed.bytes);
            }
        }
    }
}

thread_local! {
    static SHM_TEXT_BUFFER: std::cell::RefCell<Buffer> = std::cell::RefCell::new(Buffer::new_empty(Metrics::new(14.0, 18.0)));
    static SHM_IMAGE_CACHE: std::cell::RefCell<ShmImageCache> = std::cell::RefCell::new(ShmImageCache::new());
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

        #[allow(clippy::excessive_precision)]
        const KAPPA: f32 = 0.55228475;
        let inv = 1.0 - KAPPA;

        pb.move_to(x + rtl, y);
        pb.line_to(x + w - rtr, y);
        if rtr > 0.0 {
            pb.cubic_to(x + w - rtr * inv, y, x + w, y + rtr * inv, x + w, y + rtr);
        } else {
            pb.line_to(x + w, y);
        }
        pb.line_to(x + w, y + h - rbr);
        if rbr > 0.0 {
            pb.cubic_to(x + w, y + h - rbr * inv, x + w - rbr * inv, y + h, x + w - rbr, y + h);
        } else {
            pb.line_to(x + w, y + h);
        }
        pb.line_to(x + rbl, y + h);
        if rbl > 0.0 {
            pb.cubic_to(x + rbl * inv, y + h, x, y + h - rbl * inv, x, y + h - rbl);
        } else {
            pb.line_to(x, y + h);
        }
        pb.line_to(x, y + rtl);
        if rtl > 0.0 {
            pb.cubic_to(x, y + rtl * inv, x + rtl * inv, y, x + rtl, y);
        } else {
            pb.line_to(x, y);
        }
        pb.close();
        pb.finish()
    }

    pub fn build_rounded_rect_path(x: f32, y: f32, w: f32, h: f32, radius: f32) -> Option<tiny_skia::Path> {
        Self::build_rect_path_radii(x, y, w, h, radius, radius, radius, radius)
    }

    /// Returns a guaranteed valid UTF-8 prefix slice up to `cursor_pos` bytes without panicking
    /// even if `cursor_pos` falls inside a multi-byte UTF-8 codepoint or exceeds `text.len()`.
    #[inline]
    pub fn safe_utf8_prefix(text: &str, cursor_pos: usize) -> &str {
        let mut idx = cursor_pos.min(text.len());
        while idx > 0 && !text.is_char_boundary(idx) {
            idx -= 1;
        }
        &text[..idx]
    }

    /// Measures single-line prefix pixel width via `cosmic-text`, falling back to character-width
    /// estimation only when no system font glyphs are available.
    #[allow(clippy::too_many_arguments)]
    fn measure_prefix_width(
        buffer: &mut Buffer,
        font_system: &mut FontSystem,
        prefix: &str,
        font_size: f32,
        line_height: f32,
        font_family: &str,
        font_weight: u16,
        letter_spacing: Option<f32>,
    ) -> f32 {
        if prefix.is_empty() {
            return 0.0;
        }
        buffer.set_metrics(Metrics::new(font_size, line_height));
        buffer.set_size(None, None);
        let shaping = if !prefix.is_ascii() {
            Shaping::Advanced
        } else {
            Shaping::Basic
        };
        let mut attrs = cosmic_text::Attrs::new()
            .family(cosmic_text::Family::Name(font_family))
            .weight(cosmic_text::Weight(font_weight));
        if let Some(ls) = letter_spacing {
            attrs = attrs.letter_spacing(ls);
        }
        buffer.set_text(prefix, &attrs, shaping, None);
        buffer.shape_until_scroll(font_system, false);
        let shaped_w = buffer.layout_runs().next().map(|r| r.line_w).unwrap_or(0.0);
        if shaped_w > 0.0 {
            shaped_w
        } else {
            let char_w = font_size * (0.60 + letter_spacing.unwrap_or(0.0)).max(0.1);
            prefix.chars().count() as f32 * char_w
        }
    }

    #[inline]
    fn blend_premultiplied_pixel(canvas: &mut [u8], idx: usize, r: u8, g: u8, b: u8, alpha: u8) {
        let a = alpha as u32;
        if a == 0 || idx + 3 >= canvas.len() {
            return;
        }
        let bg_r = canvas[idx] as u32;
        let bg_g = canvas[idx + 1] as u32;
        let bg_b = canvas[idx + 2] as u32;
        let bg_a = canvas[idx + 3] as u32;
        let inv_a = 255 - a;

        canvas[idx] = ((((r as u32) * a + bg_r * inv_a + 128) * 257) >> 16) as u8;
        canvas[idx + 1] = ((((g as u32) * a + bg_g * inv_a + 128) * 257) >> 16) as u8;
        canvas[idx + 2] = ((((b as u32) * a + bg_b * inv_a + 128) * 257) >> 16) as u8;
        canvas[idx + 3] = (((a * 255 + bg_a * inv_a + 128) * 257) >> 16) as u8;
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
        // Centro horizontal e topo da raiz: origem da escala de abertura/fechamento
        let spring_anchor = boxes
            .first()
            .map(|r| ((r.x + r.width * 0.5) * scale_factor, r.y * scale_factor))
            .unwrap_or((width as f32 * 0.5, 0.0));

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

                // Mola do popup: uma transformação em torno da raiz (texto acompanha as molduras)
                let (box_x, box_y, box_w, mut box_h) = crate::spring_rect(bx, by, bw, bh, spring_anchor, scale_x, scale_y);
                if i > 0 && box_y + box_h > root_max_y {
                    box_h = (root_max_y - box_y).max(0.0);
                    if box_h <= 1.0 {
                        continue;
                    }
                }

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
                        let steps = ((blur / 1.5).ceil() as usize).clamp(3, 8);
                        let sum_decay: f32 = (1..=steps)
                            .map(|i| {
                                let t = (i as f32 - 1.0) / steps as f32;
                                (1.0 - t) * (1.0 - t)
                            })
                            .sum();
                        let base_alpha = shadow.color.a as f32 * 0.85 / sum_decay.max(0.001);
                        for i in 1..=steps {
                            let t = (i as f32 - 1.0) / steps as f32;
                            let decay = (1.0 - t) * (1.0 - t);
                            let spread = (i as f32 / steps as f32) * blur;
                            let sx = box_x + offset_x - spread * 0.5;
                            let sy = box_y + offset_y - spread * 0.5;
                            let sw = box_w + spread;
                            let sh = box_h + spread;
                            let spath = if let Some([tl, tr, br, bl]) = b.corner_radii {
                                let s = scale_factor;
                                let exp_r = |r: f32| if r > 0.0 { (r * s + spread * 0.5).max(0.0) } else { 0.0 };
                                Self::build_rect_path_radii(sx, sy, sw, sh, exp_r(tl), exp_r(tr), exp_r(br), exp_r(bl))
                            } else {
                                Self::build_rounded_rect_path(sx, sy, sw, sh, (border_radius + spread * 0.5).max(0.0))
                            };
                            if let Some(spath) = spath {
                                let mut spaint = tiny_skia::Paint {
                                    anti_alias: true,
                                    ..Default::default()
                                };
                                let step_alpha = ((base_alpha * decay).clamp(1.0, 255.0) * alpha_factor) as u8;
                                if step_alpha > 0 {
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

                // Cores efetivas: interpola hover/pressed
                let bg_color = b.effective_background();
                let border_color = b.effective_border();

                // Fill background: gradiente efetivo (quando declarado) ou cor sólida
                // Slider e Switch: o gradiente é da trilha ativa/pílula (abaixo), não do fundo da caixa
                let box_gradient = if b.slider.is_none() && b.switch.is_none() {
                    b.effective_gradient()
                } else {
                    None
                };
                let gradient_shader = box_gradient
                    .as_ref()
                    .and_then(|g| crate::gradient_shader(g, box_x, box_y, box_w, box_h, alpha_factor));
                if let Some(shader) = gradient_shader {
                    let fill_paint = tiny_skia::Paint { anti_alias: true, shader, ..Default::default() };
                    pixmap.fill_path(&path, &fill_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), clip_mask.as_ref());
                } else if bg_color.a > 0 {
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

                // Stroke border com recuo de meio pixel (inset stroke)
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
                    let stroke_path = if box_w > border_width && box_h > border_width {
                        let half = border_width * 0.5;
                        let ix = box_x + half;
                        let iy = box_y + half;
                        let iw = box_w - border_width;
                        let ih = box_h - border_width;
                        if let Some([tl, tr, br, bl]) = b.corner_radii {
                            let s = scale_factor;
                            Self::build_rect_path_radii(
                                ix,
                                iy,
                                iw,
                                ih,
                                (tl * s - half).max(0.0),
                                (tr * s - half).max(0.0),
                                (br * s - half).max(0.0),
                                (bl * s - half).max(0.0),
                            )
                        } else {
                            Self::build_rounded_rect_path(ix, iy, iw, ih, (border_radius - half).max(0.0))
                        }
                    } else {
                        None
                    };
                    let target_path = stroke_path.as_ref().unwrap_or(&path);
                    pixmap.stroke_path(target_path, &stroke_paint, &stroke, tiny_skia::Transform::identity(), clip_mask.as_ref());
                }

                // Vidro físico: risco interno specular de 1 px na borda superior
                if let Some(hl) = b.inner_highlight {
                    if hl.a > 0 {
                        let stroke_w = (1.0 * scale_factor).max(1.0);
                        let inset = border_width + stroke_w * 0.5;
                        if box_w > inset * 2.0 + 0.5 && box_h > inset * 2.0 + 0.5 {
                            let ix = box_x + inset;
                            let iy = box_y + inset;
                            let iw = box_w - inset * 2.0;
                            let ih = box_h - inset * 2.0;
                            let (rtl, rtr) = match b.corner_radii {
                                Some([tl, tr, _, _]) => (tl * scale_factor, tr * scale_factor),
                                None => (border_radius, border_radius),
                            };
                            let max_r = (box_w * 0.5).min(box_h * 0.5).max(0.0);
                            let rtl = rtl.clamp(0.0, max_r);
                            let rtr = rtr.clamp(0.0, max_r);
                            let max_in_r = (iw * 0.5).min(ih * 0.5).max(0.0);
                            let rtl_in = (rtl - inset).clamp(0.0, max_in_r);
                            let rtr_in = (rtr - inset).clamp(0.0, max_in_r);

                            #[allow(clippy::excessive_precision)]
                            const KAPPA: f32 = 0.55228475;
                            let inv = 1.0 - KAPPA;
                            let mut pb = tiny_skia::PathBuilder::new();
                            pb.move_to(ix, iy + rtl_in);
                            if rtl_in > 0.0 {
                                pb.cubic_to(
                                    ix,
                                    iy + rtl_in * inv,
                                    ix + rtl_in * inv,
                                    iy,
                                    ix + rtl_in,
                                    iy,
                                );
                            }
                            pb.line_to(ix + iw - rtr_in, iy);
                            if rtr_in > 0.0 {
                                pb.cubic_to(
                                    ix + iw - rtr_in * inv,
                                    iy,
                                    ix + iw,
                                    iy + rtr_in * inv,
                                    ix + iw,
                                    iy + rtr_in,
                                );
                            }
                            if let Some(hl_path) = pb.finish() {
                                let hl_alpha = (hl.a as f32 * alpha_factor).clamp(0.0, 255.0) as u8;
                                if hl_alpha > 0 {
                                    let fade_h = rtl.max(rtr).max(3.0 * scale_factor).min(box_h * 0.5).max(1.0);
                                    let mut hl_paint = tiny_skia::Paint {
                                        anti_alias: true,
                                        ..Default::default()
                                    };
                                    if let Some(shader) = tiny_skia::LinearGradient::new(
                                        tiny_skia::Point::from_xy(ix, iy),
                                        tiny_skia::Point::from_xy(ix, iy + fade_h),
                                        vec![
                                            tiny_skia::GradientStop::new(0.0, tiny_skia::Color::from_rgba8(hl.r, hl.g, hl.b, hl_alpha)),
                                            tiny_skia::GradientStop::new(1.0, tiny_skia::Color::from_rgba8(hl.r, hl.g, hl.b, 0)),
                                        ],
                                        tiny_skia::SpreadMode::Pad,
                                        tiny_skia::Transform::identity(),
                                    ) {
                                        hl_paint.shader = shader;
                                    } else {
                                        hl_paint.set_color_rgba8(hl.r, hl.g, hl.b, hl_alpha);
                                    }
                                    let hl_stroke = tiny_skia::Stroke {
                                        width: stroke_w,
                                        ..Default::default()
                                    };
                                    pixmap.stroke_path(
                                        &hl_path,
                                        &hl_paint,
                                        &hl_stroke,
                                        tiny_skia::Transform::identity(),
                                        clip_mask.as_ref(),
                                    );
                                }
                            }
                        }
                    }
                }

                // Images
                if let Some(ref src) = b.image {
                    // Decodifica no tamanho FINAL da caixa (sem a mola): durante a abertura o tamanho
                    // escalado muda a cada frame e re-rasterizava todo ícone SVG por frame (abertura em
                    // câmera lenta). A transformação abaixo estica/ajusta para `box_w × box_h`.
                    let target_w = (bw.round() as u32).max(1);
                    let target_h = (bh.round() as u32).max(1);
                    let fit = b.image_fit;
                    let has_rounding = b.corner_radii.is_some_and(|r| r.iter().any(|&v| v > 0.0)) || border_radius > 0.0;
                    let needs_box_mask = has_rounding || fit == zenith_layout::ImageFit::Cover;
                    let combined_mask = if needs_box_mask {
                        tiny_skia::Mask::new(width, height).map(|mut mask| {
                            mask.fill_path(&path, tiny_skia::FillRule::Winding, true, tiny_skia::Transform::identity());
                            if let Some(ref cm) = clip_mask {
                                for (m, &c) in mask.data_mut().iter_mut().zip(cm.data().iter()) {
                                    *m = ((*m as u16 * c as u16 + 127) / 255) as u8;
                                }
                            }
                            mask
                        })
                    } else {
                        None
                    };
                    let active_mask = combined_mask.as_ref().or(clip_mask.as_ref());

                    SHM_IMAGE_CACHE.with(|cache_cell| {
                        let mut cache = cache_cell.borrow_mut();
                        let key = ShmImageCache::key_for(src, target_w, target_h, fit as u8);
                        if !cache.entries.contains_key(&key) {
                            let decoded_pixmap = crate::image_cache::load_decoded_image(src, target_w, target_h, fit).and_then(|decoded| {
                                tiny_skia::IntSize::from_wh(decoded.width, decoded.height)
                                    .and_then(|size| tiny_skia::Pixmap::from_vec(decoded.rgba, size))
                            });
                            cache.insert(key, decoded_pixmap, SHM_IMAGE_CACHE_MAX_ENTRIES, SHM_IMAGE_CACHE_MAX_BYTES);
                        }
                        if let Some(Some(ref src_pixmap)) = cache.get(&key) {
                            let img_w = src_pixmap.width() as f32;
                            let img_h = src_pixmap.height() as f32;
                            let (tx, ty, sx, sy) = match fit {
                                zenith_layout::ImageFit::Fill => (box_x, box_y, box_w / img_w, box_h / img_h),
                                zenith_layout::ImageFit::Cover => {
                                    let s = (box_w / img_w).max(box_h / img_h);
                                    (
                                        box_x + (box_w - img_w * s) * 0.5,
                                        box_y + (box_h - img_h * s) * 0.5,
                                        s,
                                        s,
                                    )
                                }
                                zenith_layout::ImageFit::Contain => {
                                    let s = (box_w / img_w).min(box_h / img_h);
                                    (
                                        box_x + (box_w - img_w * s) * 0.5,
                                        box_y + (box_h - img_h * s) * 0.5,
                                        s,
                                        s,
                                    )
                                }
                            };
                            let transform = tiny_skia::Transform::from_translate(tx, ty).pre_scale(sx, sy);
                            let paint = tiny_skia::PixmapPaint {
                                opacity: alpha_factor,
                                blend_mode: tiny_skia::BlendMode::SourceOver,
                                quality: tiny_skia::FilterQuality::Bilinear,
                            };
                            pixmap.draw_pixmap(0, 0, src_pixmap.as_ref(), &paint, transform, active_mask);
                        }
                    });
                }

                // TextInput focus outline & semi-transparent selection rectangle (drawn before glyphs)
                if let Some(ref input) = b.text_input {
                    let accent = input.accent_color.unwrap_or(zenith_layout::Color::rgb(124, 77, 255));
                    if input.active {
                        let mut focus_paint = tiny_skia::Paint {
                            anti_alias: true,
                            ..Default::default()
                        };
                        // Alfa do destaque controla só o anel (0 = container já sinaliza o foco)
                        focus_paint.set_color_rgba8(accent.r, accent.g, accent.b, (accent.a as f32 * 0.86 * alpha_factor) as u8);
                        let focus_stroke = tiny_skia::Stroke {
                            width: 2.0,
                            ..Default::default()
                        };
                        pixmap.stroke_path(&path, &focus_paint, &focus_stroke, tiny_skia::Transform::identity(), None);
                    }
                    if let Some((sel_rx, sel_ry, sel_rw, sel_rh)) = input.selection_rect {
                        if sel_rw > 0.0 && sel_rh > 0.0 {
                            let sx = box_x + sel_rx * scale_factor * scale_x;
                            let sy = box_y + sel_ry * scale_factor * scale_y;
                            let sw = sel_rw * scale_factor * scale_x;
                            let sh = sel_rh * scale_factor * scale_y;
                            if let Some(sel_path) = Self::build_rounded_rect_path(sx, sy, sw, sh, 2.0 * scale_factor) {
                                let mut sel_paint = tiny_skia::Paint {
                                    anti_alias: true,
                                    ..Default::default()
                                };
                                let sel_alpha = ((102.0 * alpha_factor).clamp(0.0, 255.0)) as u8;
                                sel_paint.set_color_rgba8(accent.r, accent.g, accent.b, sel_alpha);
                                pixmap.fill_path(
                                    &sel_path,
                                    &sel_paint,
                                    tiny_skia::FillRule::Winding,
                                    tiny_skia::Transform::identity(),
                                    clip_mask.as_ref(),
                                );
                            }
                        }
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
                        pixmap.fill_path(&track_path, &track_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), clip_mask.as_ref());
                    }

                    // Active filled track
                    let active_w = box_w * norm;
                    if active_w > 1.0 {
                        if let Some(active_path) = Self::build_rounded_rect_path(box_x, track_y, active_w, track_h, track_h * 0.5) {
                            // Gradiente mapeado na trilha INTEIRA: o aurora se revela conforme o valor sobe
                            let shader = b.gradient.and_then(|g| crate::gradient_shader(&g, box_x, track_y, box_w, track_h, alpha_factor));
                            let mut active_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                            if let Some(shader) = shader {
                                active_paint.shader = shader;
                            } else {
                                active_paint.set_color_rgba8(
                                    sl.active_track_color.r,
                                    sl.active_track_color.g,
                                    sl.active_track_color.b,
                                    (sl.active_track_color.a as f32 * alpha_factor) as u8,
                                );
                            }
                            pixmap.fill_path(&active_path, &active_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), clip_mask.as_ref());
                        }
                    }

                    // Thumb
                    let thumb_d = sl.thumb_radius * 2.0 * scale_factor;
                    let thumb_r = sl.thumb_radius * scale_factor;
                    let thumb_x = (box_x + norm * (box_w - thumb_d)).clamp(box_x, box_x + box_w - thumb_d);
                    let thumb_y = box_y + (box_h - thumb_d) * 0.5;

                    // Sombra sutil de 2 passos sob o thumb
                    let thumb_shadow_offset_y = 1.0 * scale_factor;
                    let thumb_shadow_blur = 3.0 * scale_factor;
                    for step in 1..=2 {
                        let spread = (step as f32 / 2.0) * thumb_shadow_blur;
                        let ts_x = thumb_x - spread * 0.5;
                        let ts_y = thumb_y + thumb_shadow_offset_y - spread * 0.5;
                        let ts_d = thumb_d + spread;
                        let ts_r = ts_d * 0.5;
                        if let Some(sh_path) = Self::build_rounded_rect_path(ts_x, ts_y, ts_d, ts_d, ts_r) {
                            let mut sh_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                            let a = if step == 1 { 45.0 } else { 22.0 };
                            let sh_alpha = (a * alpha_factor).clamp(0.0, 255.0) as u8;
                            if sh_alpha > 0 {
                                sh_paint.set_color_rgba8(0, 0, 0, sh_alpha);
                                pixmap.fill_path(&sh_path, &sh_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), clip_mask.as_ref());
                            }
                        }
                    }

                    // Thumb
                    if let Some(thumb_path) = Self::build_rounded_rect_path(thumb_x, thumb_y, thumb_d, thumb_d, thumb_r) {
                        let mut thumb_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                        thumb_paint.set_color_rgba8(
                            sl.thumb_color.r,
                            sl.thumb_color.g,
                            sl.thumb_color.b,
                            (sl.thumb_color.a as f32 * alpha_factor) as u8,
                        );
                        pixmap.fill_path(&thumb_path, &thumb_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), clip_mask.as_ref());
                    }

                    // Contorno sutil de 1px (inset 0.5 * scale_factor)
                    if thumb_d > 1.0 * scale_factor {
                        let stroke_w = 1.0 * scale_factor;
                        let inset = 0.5 * scale_factor;
                        if let Some(ring_path) = Self::build_rounded_rect_path(
                            thumb_x + inset,
                            thumb_y + inset,
                            thumb_d - stroke_w,
                            thumb_d - stroke_w,
                            (thumb_r - inset).max(0.0),
                        ) {
                            let mut ring_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                            let ring_alpha = (42.0 * alpha_factor).clamp(0.0, 255.0) as u8;
                            if ring_alpha > 0 {
                                ring_paint.set_color_rgba8(0, 0, 0, ring_alpha);
                                let stroke = tiny_skia::Stroke {
                                    width: stroke_w,
                                    ..Default::default()
                                };
                                pixmap.stroke_path(&ring_path, &ring_paint, &stroke, tiny_skia::Transform::identity(), clip_mask.as_ref());
                            }
                        }
                    }

                    // Ponto central de destaque (quando thumb_d >= 8.0 * scale_factor)
                    if thumb_d >= 8.0 * scale_factor {
                        let core_d = (thumb_d * 0.36).max(3.0 * scale_factor);
                        let core_r = core_d * 0.5;
                        let core_x = thumb_x + (thumb_d - core_d) * 0.5;
                        let core_y = thumb_y + (thumb_d - core_d) * 0.5;
                        if let Some(core_path) = Self::build_rounded_rect_path(core_x, core_y, core_d, core_d, core_r) {
                            let mut core_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                            core_paint.set_color_rgba8(
                                sl.active_track_color.r,
                                sl.active_track_color.g,
                                sl.active_track_color.b,
                                (sl.active_track_color.a as f32 * alpha_factor) as u8,
                            );
                            pixmap.fill_path(&core_path, &core_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), clip_mask.as_ref());
                        }
                    }
                }

                // Render Zenith.Switch
                if let Some(ref sw) = b.switch {
                    let pill_radius = box_h * 0.5;
                    if let Some(pill_path) = Self::build_rounded_rect_path(box_x, box_y, box_w, box_h, pill_radius) {
                        let mut pill_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                        let gradient_shader = if sw.checked {
                            b.gradient.as_ref().and_then(|g| crate::gradient_shader(g, box_x, box_y, box_w, box_h, alpha_factor))
                        } else {
                            None
                        };
                        if let Some(shader) = gradient_shader {
                            pill_paint.shader = shader;
                        } else {
                            let bg_color = if sw.checked { sw.active_color } else { sw.inactive_color };
                            pill_paint.set_color_rgba8(
                                bg_color.r,
                                bg_color.g,
                                bg_color.b,
                                (bg_color.a as f32 * alpha_factor) as u8,
                            );
                        }
                        pixmap.fill_path(&pill_path, &pill_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), clip_mask.as_ref());

                        // Contorno interno sutil (1.0 * scale_factor, inset 0.5 * scale_factor)
                        if box_w > 1.0 * scale_factor && box_h > 1.0 * scale_factor {
                            let stroke_w = 1.0 * scale_factor;
                            let inset = 0.5 * scale_factor;
                            if let Some(inner_stroke_path) = Self::build_rounded_rect_path(
                                box_x + inset,
                                box_y + inset,
                                box_w - stroke_w,
                                box_h - stroke_w,
                                (pill_radius - inset).max(0.0),
                            ) {
                                let mut stroke_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                                let (sr, sg, sb, base_a) = if sw.checked {
                                    (0, 0, 0, 24.0)
                                } else {
                                    (255, 255, 255, 30.0)
                                };
                                let s_alpha = (base_a * alpha_factor).clamp(0.0, 255.0) as u8;
                                if s_alpha > 0 {
                                    stroke_paint.set_color_rgba8(sr, sg, sb, s_alpha);
                                    let stroke = tiny_skia::Stroke {
                                        width: stroke_w,
                                        ..Default::default()
                                    };
                                    pixmap.stroke_path(&inner_stroke_path, &stroke_paint, &stroke, tiny_skia::Transform::identity(), clip_mask.as_ref());
                                }
                            }
                        }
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

                    // Sombra sutil de 2 passos sob o knob deslizante (offset_y = 1.0 * scale_factor, cor preta alfa <= 50 * alpha_factor)
                    let knob_shadow_offset_y = 1.0 * scale_factor;
                    let knob_shadow_blur = 2.5 * scale_factor;
                    for step in 1..=2 {
                        let spread = (step as f32 / 2.0) * knob_shadow_blur;
                        let ks_x = thumb_x - spread * 0.5;
                        let ks_y = thumb_y + knob_shadow_offset_y - spread * 0.5;
                        let ks_d = thumb_d + spread;
                        let ks_r = ks_d * 0.5;
                        if let Some(ksh_path) = Self::build_rounded_rect_path(ks_x, ks_y, ks_d, ks_d, ks_r) {
                            let mut ksh_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                            let a = if step == 1 { 42.0 } else { 20.0 };
                            let ksh_alpha = (a * alpha_factor).clamp(0.0, 255.0) as u8;
                            if ksh_alpha > 0 {
                                ksh_paint.set_color_rgba8(0, 0, 0, ksh_alpha);
                                pixmap.fill_path(&ksh_path, &ksh_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), clip_mask.as_ref());
                            }
                        }
                    }

                    if let Some(thumb_path) = Self::build_rounded_rect_path(thumb_x, thumb_y, thumb_d, thumb_d, thumb_r) {
                        let mut thumb_paint = tiny_skia::Paint { anti_alias: true, ..Default::default() };
                        thumb_paint.set_color_rgba8(
                            sw.thumb_color.r,
                            sw.thumb_color.g,
                            sw.thumb_color.b,
                            (sw.thumb_color.a as f32 * alpha_factor) as u8,
                        );
                        pixmap.fill_path(&thumb_path, &thumb_paint, tiny_skia::FillRule::Winding, tiny_skia::Transform::identity(), clip_mask.as_ref());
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
                    } else {
                        (std::borrow::Cow::Borrowed(input.text.as_str()), input.color)
                    };
                    Some((txt, col, input.font_size * scale_factor))
                } else {
                    None
                };

                if let Some((text, color, font_size)) = text_to_draw {
                    let scaled_lh = b.line_height.map(|lh| if lh > 4.0 { lh * scale_factor } else { lh });
                    let line_height = zenith_layout::resolve_line_height(font_size, scaled_lh);
                    let metrics = Metrics::new(font_size, line_height);
                    buffer.set_metrics(metrics);
                    // Texto com quebra usa a largura da caixa; o resto, linha única
                    buffer.set_size(if b.wrap { Some(bw_orig) } else { None }, None);
                    let is_complex = !text.is_ascii();
                    let shaping = if is_complex { Shaping::Advanced } else { Shaping::Basic };
                    static FONT: std::sync::OnceLock<String> = std::sync::OnceLock::new();
                    let default_font = FONT.get_or_init(|| std::env::var("ZENITH_FONT").unwrap_or_else(|_| "JetBrainsMono Nerd Font".to_string()));
                    let font_family = b.font_family.as_deref().unwrap_or(default_font);
                    let font_weight = b.font_weight.unwrap_or(400);
                    // Mola do popup: uma transformação em torno da raiz (texto acompanha as molduras)
                    let (box_x, box_y, box_w, box_h) = crate::spring_rect(bx_orig, by_orig, bw_orig, bh_orig, spring_anchor, scale_x, scale_y);

                    let bx = box_x as i32;
                    let text_offset_y = ((box_h - line_height) / 2.0).max(0.0) as i32;
                    let by = box_y as i32 + text_offset_y;

                    let clip_rect = b.clip_rect.map(|[cx, cy, cw, ch]| {
                        [cx * scale_factor, cy * scale_factor, cw * scale_factor, ch * scale_factor]
                    }).or(Some([box_x, box_y, box_w, box_h]));

                    if !text.is_empty() {
                        let mut attrs = cosmic_text::Attrs::new()
                            .family(cosmic_text::Family::Name(font_family))
                            .weight(cosmic_text::Weight(font_weight));
                        if let Some(ls) = b.letter_spacing {
                            attrs = attrs.letter_spacing(ls);
                        }
                        buffer.set_text(&text, &attrs, shaping, None);
                        buffer.shape_until_scroll(font_system, false);

                        let cosmic_color = cosmic_text::Color::rgba(
                            color.r,
                            color.g,
                            color.b,
                            (color.a as f32 * alpha_factor) as u8,
                        );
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
                                    Self::blend_premultiplied_pixel(
                                        canvas,
                                        idx,
                                        glyph_color.r(),
                                        glyph_color.g(),
                                        glyph_color.b(),
                                        glyph_color.a(),
                                    );
                                }
                            },
                        );
                    }

                    // Draw exact 2px vertical cursor bar at `input.cursor_pos` when TextInput is active
                    if let Some(ref input) = b.text_input {
                        if input.active && alpha_factor > 0.0 && box_w > 0.0 && box_h > 0.0 {
                            let prefix = Self::safe_utf8_prefix(&input.text, input.cursor_pos);
                            let prefix_w = Self::measure_prefix_width(
                                &mut buffer,
                                font_system,
                                prefix,
                                font_size,
                                line_height,
                                font_family,
                                font_weight,
                                b.letter_spacing,
                            ) * scale_x;
                            let cur_w = (2.0 * scale_factor).round().max(2.0) as i32;
                            let cur_h = (line_height.round() as i32).max(2);
                            let max_cur_x = ((box_x + box_w).floor() as i32 - cur_w).max(bx);
                            let cur_x = (box_x + prefix_w).round() as i32;
                            let cur_x = cur_x.clamp(bx, max_cur_x);
                            let cur_alpha = ((input.color.a.max(220) as f32 * alpha_factor).clamp(0.0, 255.0)) as u8;

                            for dy in 0..cur_h {
                                let py = by + dy;
                                if py < 0 || py >= height as i32 || (py as f32) >= root_max_y {
                                    continue;
                                }
                                for dx in 0..cur_w {
                                    let px = cur_x + dx;
                                    if px < 0 || px >= width as i32 {
                                        continue;
                                    }
                                    if let Some([cx, cy, cw, ch]) = clip_rect {
                                        let pxf = px as f32;
                                        let pyf = py as f32;
                                        if pxf < cx || pxf > cx + cw || pyf < cy || pyf > cy + ch {
                                            continue;
                                        }
                                    }
                                    if let Some(rect) = damage_rect {
                                        if !rect.contains_point(px, py) {
                                            continue;
                                        }
                                    }
                                    let idx = (py as usize * width as usize + px as usize) * 4;
                                    Self::blend_premultiplied_pixel(
                                        canvas,
                                        idx,
                                        input.color.r,
                                        input.color.g,
                                        input.color.b,
                                        cur_alpha,
                                    );
                                }
                            }
                        }
                    }
                }
            }
        });

        // Pass 3 (Tooltip overlay pass): floating dark rounded pill + subtle border + readable text
        // clamped strictly within `0..width` and `0..height`.
        if boxes.iter().any(|b| b.tooltip_active && b.tooltip.as_deref().is_some_and(|t| !t.is_empty())) {
            SHM_TEXT_BUFFER.with(|buf_cell| {
                let mut buffer = buf_cell.borrow_mut();
                static FONT: std::sync::OnceLock<String> = std::sync::OnceLock::new();
                let default_font = FONT.get_or_init(|| {
                    std::env::var("ZENITH_FONT").unwrap_or_else(|_| "JetBrainsMono Nerd Font".to_string())
                });

                for b in boxes {
                    if !b.tooltip_active || b.opacity <= 0.0 {
                        continue;
                    }
                    let Some(ref tip_text) = b.tooltip else { continue };
                    if tip_text.is_empty() {
                        continue;
                    }
                    let alpha_factor = (surface_alpha * b.opacity).clamp(0.0, 1.0);
                    if alpha_factor <= 0.0 {
                        continue;
                    }

                    let font_sz = (12.0 * scale_factor).max(8.0);
                    let line_h = font_sz * 1.35;
                    buffer.set_metrics(Metrics::new(font_sz, line_h));
                    buffer.set_size(None, None);
                    let shaping = if !tip_text.is_ascii() {
                        Shaping::Advanced
                    } else {
                        Shaping::Basic
                    };
                    buffer.set_text(
                        tip_text,
                        &cosmic_text::Attrs::new()
                            .family(cosmic_text::Family::Name(default_font))
                            .weight(cosmic_text::Weight(500)),
                        shaping,
                        None,
                    );
                    buffer.shape_until_scroll(font_system, false);

                    let line_count = tip_text.lines().count().max(1);
                    let shaped_max_w = buffer
                        .layout_runs()
                        .map(|r| r.line_w)
                        .fold(0.0f32, f32::max);
                    let est_w = tip_text.lines().map(|l| l.chars().count()).max().unwrap_or(1) as f32 * font_sz * 0.62;
                    let text_w = if shaped_max_w > 0.0 { shaped_max_w } else { est_w };

                    let pad_x = 10.0 * scale_factor;
                    let pad_y = 6.0 * scale_factor;
                    let tip_w = (text_w + pad_x * 2.0)
                        .max(36.0 * scale_factor)
                        .min(width as f32);
                    let tip_h = (line_count as f32 * line_h + pad_y * 2.0)
                        .max(22.0 * scale_factor)
                        .min(height as f32);

                    let bx = b.x * scale_factor;
                    let by = b.y * scale_factor;
                    let bw = b.width * scale_factor;
                    let bh = b.height * scale_factor;

                    let raw_x = bx + bw * 0.5 - tip_w * 0.5;
                    let raw_y = if by >= tip_h + 6.0 * scale_factor {
                        by - tip_h - 6.0 * scale_factor
                    } else {
                        by + bh + 6.0 * scale_factor
                    };
                    let tip_x = raw_x.clamp(0.0, (width as f32 - tip_w).max(0.0));
                    let tip_y = raw_y.clamp(0.0, (height as f32 - tip_h).max(0.0));

                    if let Some(rect) = damage_rect {
                        let shadow_pad = 8.0 * scale_factor;
                        if !rect.intersects_rect(
                            (tip_x - shadow_pad).floor() as i32,
                            (tip_y - shadow_pad).floor() as i32,
                            (tip_w + shadow_pad * 2.0).ceil() as i32,
                            (tip_h + shadow_pad * 2.0).ceil() as i32,
                        ) {
                            continue;
                        }
                    }

                    let pill_r = 8.0 * scale_factor;
                    if let Some(mut pixmap) = tiny_skia::PixmapMut::from_bytes(canvas, width, height) {
                        // Sombra suave de 3 passos sob a pílula do tooltip
                        let tip_shadow_offset_y = 2.0 * scale_factor;
                        let tip_shadow_blur = 6.0 * scale_factor;
                        for step in 1..=3 {
                            let spread = (step as f32 / 3.0) * tip_shadow_blur;
                            let sx = tip_x - spread * 0.5;
                            let sy = tip_y + tip_shadow_offset_y - spread * 0.5;
                            let sw = tip_w + spread;
                            let sh = tip_h + spread;
                            let sr = pill_r + spread * 0.5;
                            if let Some(spath) = Self::build_rounded_rect_path(sx, sy, sw, sh, sr) {
                                let mut spaint = tiny_skia::Paint {
                                    anti_alias: true,
                                    ..Default::default()
                                };
                                let a = match step {
                                    1 => 38.0,
                                    2 => 20.0,
                                    _ => 9.0,
                                };
                                let s_alpha = (a * alpha_factor).clamp(0.0, 255.0) as u8;
                                if s_alpha > 0 {
                                    spaint.set_color_rgba8(0, 0, 0, s_alpha);
                                    pixmap.fill_path(
                                        &spath,
                                        &spaint,
                                        tiny_skia::FillRule::Winding,
                                        tiny_skia::Transform::identity(),
                                        None,
                                    );
                                }
                            }
                        }

                        if let Some(pill_path) = Self::build_rounded_rect_path(tip_x, tip_y, tip_w, tip_h, pill_r) {
                            let mut bg_paint = tiny_skia::Paint {
                                anti_alias: true,
                                ..Default::default()
                            };
                            bg_paint.set_color_rgba8(24, 24, 34, ((245.0 * alpha_factor).clamp(0.0, 255.0)) as u8);
                            pixmap.fill_path(
                                &pill_path,
                                &bg_paint,
                                tiny_skia::FillRule::Winding,
                                tiny_skia::Transform::identity(),
                                None,
                            );

                            let stroke_w = (1.0 * scale_factor).max(1.0);
                            let inset = 0.5 * scale_factor;
                            if tip_w > stroke_w && tip_h > stroke_w {
                                if let Some(border_path) = Self::build_rounded_rect_path(
                                    tip_x + inset,
                                    tip_y + inset,
                                    tip_w - stroke_w,
                                    tip_h - stroke_w,
                                    (pill_r - inset).max(0.0),
                                ) {
                                    let mut border_paint = tiny_skia::Paint {
                                        anti_alias: true,
                                        ..Default::default()
                                    };
                                    border_paint.set_color_rgba8(255, 255, 255, ((42.0 * alpha_factor).clamp(0.0, 255.0)) as u8);
                                    let stroke = tiny_skia::Stroke {
                                        width: stroke_w,
                                        ..Default::default()
                                    };
                                    pixmap.stroke_path(
                                        &border_path,
                                        &border_paint,
                                        &stroke,
                                        tiny_skia::Transform::identity(),
                                        None,
                                    );
                                }
                            }
                        }
                    }

                    let text_x = (tip_x + pad_x).round() as i32;
                    let text_y = (tip_y + pad_y).round() as i32;
                    let tip_max_x = (tip_x + tip_w).ceil() as i32;
                    let tip_max_y = (tip_y + tip_h).ceil() as i32;
                    let tip_fg = cosmic_text::Color::rgba(
                        242,
                        244,
                        250,
                        ((255.0 * alpha_factor).clamp(0.0, 255.0)) as u8,
                    );
                    buffer.draw(
                        font_system,
                        swash_cache,
                        tip_fg,
                        |gx, gy, _gw, _gh, glyph_color| {
                            let px = text_x + gx;
                            let py = text_y + gy;
                            if px >= 0
                                && px < width as i32
                                && px < tip_max_x
                                && py >= 0
                                && py < height as i32
                                && py < tip_max_y
                            {
                                if let Some(rect) = damage_rect {
                                    if !rect.contains_point(px, py) {
                                        return;
                                    }
                                }
                                let idx = (py as usize * width as usize + px as usize) * 4;
                                Self::blend_premultiplied_pixel(
                                    canvas,
                                    idx,
                                    glyph_color.r(),
                                    glyph_color.g(),
                                    glyph_color.b(),
                                    glyph_color.a(),
                                );
                            }
                        },
                    );
                }
            });
        }

        Ok(())
    }

    /// Convenience alias for `render_boxes`.
    #[allow(clippy::too_many_arguments)]
    pub fn render(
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
        Self::render_boxes(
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

    #[test]
    fn test_text_input_utf8_cursor_mid_string_and_boundary_safety() {
        let s = "Olá 🦀 mundo";
        // Mid-emoji byte index must safely clamp back to char boundary without panicking
        let mid_emoji_pos = "Olá ".len() + 2;
        assert_eq!(ShmFallbackRenderer::safe_utf8_prefix(s, mid_emoji_pos), "Olá ");
        assert_eq!(ShmFallbackRenderer::safe_utf8_prefix(s, usize::MAX), s);
        assert_eq!(ShmFallbackRenderer::safe_utf8_prefix(s, 0), "");

        let width = 240u32;
        let height = 60u32;
        let (mut font_system, mut swash_cache) = make_test_context();

        // Render active TextInput with bright red cursor/text color at cursor_pos = 0 vs after "Olá 🦀"
        // Use distinct cursor color so we can pinpoint the exact 2px vertical cursor bar.
        let mk_boxes = |cursor_pos: usize| {
            vec![ComputedBox {
                x: 10.0,
                y: 10.0,
                width: 220.0,
                height: 36.0,
                background_color: Color::rgba(20, 20, 28, 255),
                opacity: 1.0,
                text_input: Some(zenith_layout::ComputedTextInput {
                    id: Some("search".to_string()),
                    text: s.to_string(),
                    placeholder: String::new(),
                    font_size: 14.0,
                    color: Color::rgba(255, 40, 60, 255),
                    placeholder_color: Color::rgba(120, 120, 120, 255),
                    active: true,
                    cursor_pos,
                    selection_range: None,
                    cursor_offset_x: 0.0,
                    selection_rect: None,
                    accent_color: Some(Color::rgba(80, 120, 255, 0)),
                    secret: false,
                    on_change: None,
                    on_submit: None,
                }),
                ..Default::default()
            }]
        };

        let mut canvas_start = vec![0u8; (width * height * 4) as usize];
        let mut canvas_mid = vec![0u8; (width * height * 4) as usize];
        let mut canvas_end = vec![0u8; (width * height * 4) as usize];
        let mut canvas_invalid_utf8 = vec![0u8; (width * height * 4) as usize];

        let mid_boundary = "Olá 🦀".len();
        ShmFallbackRenderer::render(&mut canvas_start, &mk_boxes(0), width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();
        ShmFallbackRenderer::render(&mut canvas_mid, &mk_boxes(mid_boundary), width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();
        ShmFallbackRenderer::render(&mut canvas_end, &mk_boxes(s.len()), width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();
        // Must never panic on non-char-boundary cursor_pos
        ShmFallbackRenderer::render(&mut canvas_invalid_utf8, &mk_boxes(mid_emoji_pos), width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();

        assert_ne!(canvas_start, canvas_mid, "Cursor at 0 vs mid UTF-8 string must render at different X positions");
        assert_ne!(canvas_mid, canvas_end, "Cursor at mid UTF-8 string must not be stuck at end of text");

        // Verify the diff between `canvas_start` and `canvas_mid` is exclusively the 2px cursor bar moving right
        let find_cursor_x = |a: &[u8], b: &[u8]| -> Option<u32> {
            (10..230).find(|&px| {
                let col_diff: i32 = (18..36)
                    .map(|py| {
                        let idx = ((py * width + px) * 4) as usize;
                        (a[idx] as i32) - (b[idx] as i32)
                    })
                    .sum();
                col_diff > 800
            })
        };
        let x0 = find_cursor_x(&canvas_start, &canvas_mid).expect("cursor bar at pos 0");
        let xm = find_cursor_x(&canvas_mid, &canvas_start).expect("cursor bar at mid UTF-8 pos");
        let xe = find_cursor_x(&canvas_end, &canvas_mid).expect("cursor bar at end pos");
        assert_eq!(x0, 10, "cursor at byte 0 starts at box left edge");
        assert!(xm > x0 + 15, "mid UTF-8 cursor xm={} must be right of x0={}", xm, x0);
        assert!(xe > xm + 15, "end cursor xe={} must be right of mid xm={}", xe, xm);
    }

    #[test]
    fn test_text_input_selection_rect_rendered_semi_transparent() {
        let width = 200u32;
        let height = 60u32;
        let mut canvas = vec![0u8; (width * height * 4) as usize];
        let (mut font_system, mut swash_cache) = make_test_context();

        let boxes = vec![ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 180.0,
            height: 36.0,
            background_color: Color::rgba(20, 20, 20, 255),
            opacity: 1.0,
            text_input: Some(zenith_layout::ComputedTextInput {
                id: Some("inp".to_string()),
                text: String::new(),
                placeholder: String::new(),
                font_size: 14.0,
                color: Color::rgba(255, 255, 255, 255),
                placeholder_color: Color::rgba(120, 120, 120, 255),
                active: false,
                cursor_pos: 0,
                selection_range: Some((0, 5)),
                cursor_offset_x: 0.0,
                selection_rect: Some((20.0, 6.0, 50.0, 20.0)),
                accent_color: Some(Color::rgba(60, 160, 255, 255)),
                secret: false,
                on_change: None,
                on_submit: None,
            }),
            ..Default::default()
        }];

        ShmFallbackRenderer::render(&mut canvas, &boxes, width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();

        // Inside selection_rect: (10 + 20 + 25, 10 + 6 + 10) = (55, 26)
        let sel_idx = ((26 * width + 55) * 4) as usize;
        // Outside selection_rect (still inside input box): (10 + 120, 26) = (130, 26)
        let bg_idx = ((26 * width + 130) * 4) as usize;

        assert_eq!(&canvas[bg_idx..bg_idx + 4], &[20, 20, 20, 255]);
        assert!(canvas[sel_idx + 2] > 90, "Blue channel inside selection_rect must reflect semi-transparent accent blend: {}", canvas[sel_idx + 2]);
        assert!(canvas[sel_idx + 2] < 255, "Selection must be semi-transparent over dark background, not opaque");
    }

    #[test]
    fn test_tooltip_active_renders_dark_pill_and_clamps_to_surface() {
        let width = 160u32;
        let height = 80u32;
        let mut canvas = vec![0u8; (width * height * 4) as usize];
        let (mut font_system, mut swash_cache) = make_test_context();

        // Root bar box (only 32px tall) with an item near right/top edge having `tooltip_active = true`
        let boxes = vec![
            ComputedBox {
                x: 0.0,
                y: 0.0,
                width: 160.0,
                height: 32.0,
                background_color: Color::rgba(10, 10, 12, 255),
                opacity: 1.0,
                ..Default::default()
            },
            ComputedBox {
                x: 135.0,
                y: 2.0,
                width: 24.0,
                height: 28.0,
                background_color: Color::rgba(40, 40, 50, 255),
                opacity: 1.0,
                tooltip: Some("Volume: 85% (PipeWire)".into()),
                tooltip_active: true,
                ..Default::default()
            },
        ];

        ShmFallbackRenderer::render(&mut canvas, &boxes, width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();

        // Tooltip cannot fit above y=2.0, so it renders below y=30+6=36, clamped within 0..width (160) and 0..height (80)!
        let mut tooltip_pixels = 0usize;
        for py in 34..height {
            for px in 0..width {
                let idx = ((py * width + px) * 4) as usize;
                if canvas[idx + 3] > 0 {
                    tooltip_pixels += 1;
                }
            }
        }
        assert!(tooltip_pixels > 400, "Active tooltip must paint clamped pill below bar inside surface bounds (painted {} px)", tooltip_pixels);
    }

    #[test]
    fn test_rounded_rect_uses_cubic_circular_arcs() {
        let path = ShmFallbackRenderer::build_rect_path_radii(0.0, 0.0, 100.0, 100.0, 20.0, 20.0, 20.0, 20.0)
            .expect("Path must be generated");

        let mut cubic_count = 0;
        let mut quad_count = 0;
        let mut last_pt = tiny_skia::Point::from_xy(0.0, 0.0);
        let mut tr_midpoint_dist = 0.0f32;

        for seg in path.segments() {
            match seg {
                tiny_skia::PathSegment::MoveTo(p) => last_pt = p,
                tiny_skia::PathSegment::LineTo(p) => last_pt = p,
                tiny_skia::PathSegment::QuadTo(_, p) => {
                    quad_count += 1;
                    last_pt = p;
                }
                tiny_skia::PathSegment::CubicTo(p1, p2, p3) => {
                    cubic_count += 1;
                    // Top-right corner arc begins at (80, 0) and ends at (100, 20) with center at (80, 20)
                    if (last_pt.x - 80.0).abs() < 1e-3 && (last_pt.y - 0.0).abs() < 1e-3 {
                        let p0 = last_pt;
                        let mid_x = 0.125 * p0.x + 0.375 * p1.x + 0.375 * p2.x + 0.125 * p3.x;
                        let mid_y = 0.125 * p0.y + 0.375 * p1.y + 0.375 * p2.y + 0.125 * p3.y;
                        let center_x = 80.0f32;
                        let center_y = 20.0f32;
                        tr_midpoint_dist = ((mid_x - center_x).powi(2) + (mid_y - center_y).powi(2)).sqrt();
                    }
                    last_pt = p3;
                }
                tiny_skia::PathSegment::Close => {}
            }
        }

        assert_eq!(quad_count, 0, "Rounded rect path must not use any QuadTo segments");
        assert_eq!(cubic_count, 4, "Rounded rect path must use 4 CubicTo segments for circular arcs");
        assert!(
            (tr_midpoint_dist - 20.0).abs() < 0.1,
            "Midpoint distance of corner arc must be r ± 0.1 (got {})",
            tr_midpoint_dist
        );
    }

    #[test]
    fn test_inset_border_at_origin_stays_inside_canvas() {
        let width = 40u32;
        let height = 40u32;
        let mut canvas = vec![0u8; (width * height * 4) as usize];
        let (mut font_system, mut swash_cache) = make_test_context();

        let boxes = vec![ComputedBox {
            x: 0.0,
            y: 0.0,
            width: 40.0,
            height: 40.0,
            background_color: Color::transparent(),
            border_color: Color::rgba(255, 0, 0, 255),
            border_width: 2.0,
            border_radius: 0.0,
            opacity: 1.0,
            ..Default::default()
        }];

        ShmFallbackRenderer::render(
            &mut canvas,
            &boxes,
            width,
            height,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        )
        .unwrap();

        // With inset stroke, a 2px border on a 40x40 box at (0, 0) is drawn with stroke centered at y=1.0,
        // spanning [0.0..2.0], so both line y=0 and line y=1 receive border pixels without clipping.
        for px in 5..35 {
            let idx0 = (px * 4) as usize;
            let idx1 = ((width + px) * 4) as usize;
            assert!(
                canvas[idx0 + 3] > 200,
                "pixel at ({px}, 0) must be drawn inside canvas (alpha: {})",
                canvas[idx0 + 3]
            );
            assert!(
                canvas[idx1 + 3] > 200,
                "pixel at ({px}, 1) must be drawn inside canvas (alpha: {})",
                canvas[idx1 + 3]
            );
            assert_eq!(canvas[idx0], 255, "Red channel at ({px}, 0) must be 255");
            assert_eq!(canvas[idx1], 255, "Red channel at ({px}, 1) must be 255");
        }
    }

    #[test]
    fn test_slider_and_switch_respect_clip_mask_and_switch_gradient() {
        use zenith_layout::{ComputedSlider, ComputedSwitch, GradientStyle};

        let width = 200u32;
        let height = 120u32;
        let mut canvas = vec![0u8; (width * height * 4) as usize];
        let (mut font_system, mut swash_cache) = make_test_context();

        let boxes = vec![
            // Root window box spanning the full canvas
            ComputedBox {
                x: 0.0,
                y: 0.0,
                width: 200.0,
                height: 120.0,
                background_color: Color::transparent(),
                opacity: 1.0,
                ..Default::default()
            },
            // 1. Slider with clip_rect starting at x=30.0 (box starts at x=10.0)
            ComputedBox {
                x: 10.0,
                y: 10.0,
                width: 150.0,
                height: 24.0,
                clip_rect: Some([30.0, 10.0, 120.0, 24.0]),
                background_color: Color::transparent(),
                slider: Some(ComputedSlider {
                    id: Some("clip_slider".to_string()),
                    min: 0.0,
                    max: 100.0,
                    value: 60.0,
                    track_height: 6.0,
                    thumb_radius: 6.0,
                    track_color: Color::rgba(200, 200, 200, 255),
                    active_track_color: Color::rgba(100, 150, 250, 255),
                    thumb_color: Color::rgba(255, 255, 255, 255),
                    on_change: None,
                }),
                opacity: 1.0,
                ..Default::default()
            },
            // 2. Switch with clip_rect starting at x=30.0 (box starts at x=10.0)
            ComputedBox {
                x: 10.0,
                y: 45.0,
                width: 60.0,
                height: 24.0,
                clip_rect: Some([30.0, 45.0, 40.0, 24.0]),
                background_color: Color::transparent(),
                switch: Some(ComputedSwitch {
                    id: Some("clip_switch".to_string()),
                    checked: false,
                    active_color: Color::rgba(50, 120, 240, 255),
                    inactive_color: Color::rgba(180, 180, 180, 255),
                    thumb_color: Color::rgba(255, 255, 255, 255),
                    on_toggle: None,
                }),
                opacity: 1.0,
                ..Default::default()
            },
            // 3. Switch checked=true with horizontal gradient from Red to Blue
            ComputedBox {
                x: 10.0,
                y: 80.0,
                width: 60.0,
                height: 24.0,
                background_color: Color::transparent(),
                gradient: Some(GradientStyle::linear(
                    Color::rgb(255, 0, 0),
                    Color::rgb(0, 0, 255),
                    0.0,
                )),
                switch: Some(ComputedSwitch {
                    id: Some("grad_switch".to_string()),
                    checked: true,
                    active_color: Color::rgb(0, 255, 0),
                    inactive_color: Color::rgba(100, 100, 100, 255),
                    thumb_color: Color::rgb(255, 255, 255),
                    on_toggle: None,
                }),
                opacity: 1.0,
                ..Default::default()
            },
        ];

        ShmFallbackRenderer::render(
            &mut canvas,
            &boxes,
            width,
            height,
            1.0,
            &mut font_system,
            &mut swash_cache,
            None,
            1.0,
        )
        .unwrap();

        // Verify Slider respects clip_rect: pixels at x < 30 in slider row (y in 19..25) must be 0
        for px in 10..29 {
            for py in 20..24 {
                let idx = ((py * width + px) * 4) as usize;
                assert_eq!(
                    canvas[idx + 3],
                    0,
                    "Slider must not paint pixels outside clip_rect at ({px}, {py})"
                );
            }
        }
        // Verify Slider paints inside clip_rect:
        let inside_slider_idx = ((22 * width + 50) * 4) as usize;
        assert!(canvas[inside_slider_idx + 3] > 0, "Slider must paint inside clip_rect");

        // Verify Switch respects clip_rect: pixels at x < 30 in switch row (y in 50..60) must be 0
        for px in 10..29 {
            for py in 52..58 {
                let idx = ((py * width + px) * 4) as usize;
                assert_eq!(
                    canvas[idx + 3],
                    0,
                    "Switch must not paint pixels outside clip_rect at ({px}, {py})"
                );
            }
        }
        // Verify Switch paints inside clip_rect:
        let inside_switch_idx = ((55 * width + 45) * 4) as usize;
        assert!(canvas[inside_switch_idx + 3] > 0, "Switch must paint inside clip_rect");

        // Verify Switch with gradient:
        // Pill is at y=80..104, x=10..70.
        // Center line is y=92.
        // Left region of pill at x=20 (outside knob which is on the right for checked=true)
        let left_pill_idx = ((92 * width + 20) * 4) as usize;
        let red_val = canvas[left_pill_idx];
        let blue_val = canvas[left_pill_idx + 2];
        let alpha_val = canvas[left_pill_idx + 3];
        assert!(alpha_val > 0, "Switch pill with gradient must be painted");
        assert!(
            red_val > 150 && blue_val < 100,
            "Left half of gradient switch pill must be predominantly red, got R={} B={}",
            red_val,
            blue_val
        );

        // Towards the right before the knob, e.g. x=35, blue should increase
        let mid_pill_idx = ((92 * width + 35) * 4) as usize;
        let mid_blue = canvas[mid_pill_idx + 2];
        assert!(
            mid_blue > blue_val + 20,
            "Switch gradient must have chromatic variation between left and right (blue at x=20: {}, blue at x=35: {})",
            blue_val,
            mid_blue
        );
    }

    fn encode_test_png(w: u32, h: u32, r: u8, g: u8, b: u8, a: u8) -> Vec<u8> {
        fn crc32(data: &[u8]) -> u32 {
            let mut crc = 0xFFFF_FFFFu32;
            for &byte in data {
                crc ^= byte as u32;
                for _ in 0..8 {
                    let mask = (crc & 1).wrapping_neg();
                    crc = (crc >> 1) ^ (0xEDB8_8320 & mask);
                }
            }
            !crc
        }
        fn push_chunk(out: &mut Vec<u8>, tag: &[u8; 4], data: &[u8]) {
            out.extend_from_slice(&(data.len() as u32).to_be_bytes());
            out.extend_from_slice(tag);
            out.extend_from_slice(data);
            let mut crc_in = Vec::with_capacity(4 + data.len());
            crc_in.extend_from_slice(tag);
            crc_in.extend_from_slice(data);
            out.extend_from_slice(&crc32(&crc_in).to_be_bytes());
        }

        let mut raw = Vec::with_capacity(((w * 4 + 1) * h) as usize);
        let mut row = Vec::with_capacity((w * 4 + 1) as usize);
        row.push(0); // filter None
        for _ in 0..w {
            row.extend_from_slice(&[r, g, b, a]);
        }
        for _ in 0..h {
            raw.extend_from_slice(&row);
        }
        assert!(raw.len() <= u16::MAX as usize);
        let len = raw.len() as u16;
        let mut zlib = Vec::with_capacity(raw.len() + 11);
        zlib.extend_from_slice(&[0x78, 0x01, 0x01]);
        zlib.extend_from_slice(&len.to_le_bytes());
        zlib.extend_from_slice(&(!len).to_le_bytes());
        zlib.extend_from_slice(&raw);
        let (mut s1, mut s2) = (1u32, 0u32);
        for &byte in &raw {
            s1 = (s1 + byte as u32) % 65521;
            s2 = (s2 + s1) % 65521;
        }
        zlib.extend_from_slice(&((s2 << 16) | s1).to_be_bytes());

        let mut ihdr = Vec::with_capacity(13);
        ihdr.extend_from_slice(&w.to_be_bytes());
        ihdr.extend_from_slice(&h.to_be_bytes());
        ihdr.extend_from_slice(&[8, 6, 0, 0, 0]);

        let mut png = vec![137, 80, 78, 71, 13, 10, 26, 10];
        push_chunk(&mut png, b"IHDR", &ihdr);
        push_chunk(&mut png, b"IDAT", &zlib);
        push_chunk(&mut png, b"IEND", &[]);
        png
    }

    #[test]
    fn test_shm_image_rounded_clip_and_object_fit() {
        let png_path = std::env::temp_dir().join(format!("zenith_shm_fit_{}.png", std::process::id()));
        std::fs::write(&png_path, encode_test_png(80, 40, 255, 60, 40, 255)).unwrap();
        let src: std::sync::Arc<str> = png_path.to_string_lossy().as_ref().into();

        let (width, height) = (100u32, 100u32);
        let (mut font_system, mut swash_cache) = make_test_context();

        // 1. Rounded corner + clip_rect
        let mut canvas = vec![0u8; (width * height * 4) as usize];
        let boxes = vec![
            ComputedBox {
                x: 0.0,
                y: 0.0,
                width: 100.0,
                height: 100.0,
                ..Default::default()
            },
            ComputedBox {
                x: 0.0,
                y: 0.0,
                width: 60.0,
                height: 60.0,
                border_radius: 20.0,
                clip_rect: Some([0.0, 0.0, 45.0, 60.0]),
                image: Some(src.clone()),
                image_fit: zenith_layout::ImageFit::Cover,
                opacity: 1.0,
                ..Default::default()
            },
        ];
        ShmFallbackRenderer::render(&mut canvas, &boxes, width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();

        // Corner (0, 0) outside border_radius=20 must stay transparent
        assert_eq!(canvas[3], 0, "pixel at rounded corner (0,0) must stay transparent");
        // Center (25, 30) inside box & clip must be painted red
        let center = ((30 * width + 25) * 4) as usize;
        assert!(canvas[center] > 200 && canvas[center + 3] == 255, "center should be opaque red");
        // Pixel (50, 30) inside box [0..60] but outside clip_rect [0..45] must remain transparent
        let clipped = ((30 * width + 50) * 4) as usize;
        assert_eq!(canvas[clipped + 3], 0, "pixel outside clip_rect must stay transparent");

        // 2. Contain: 80x40 (2:1) image inside 40x40 square at (20, 20) -> occupies y=[30..50], leaves top/bottom transparent
        let mut canvas_contain = vec![0u8; (width * height * 4) as usize];
        let contain_boxes = vec![
            ComputedBox {
                x: 0.0,
                y: 0.0,
                width: 100.0,
                height: 100.0,
                ..Default::default()
            },
            ComputedBox {
                x: 20.0,
                y: 20.0,
                width: 40.0,
                height: 40.0,
                image: Some(src),
                image_fit: zenith_layout::ImageFit::Contain,
                opacity: 1.0,
                ..Default::default()
            },
        ];
        ShmFallbackRenderer::render(&mut canvas_contain, &contain_boxes, width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();

        // Top letterbox bar at (40, 22) must stay transparent
        let top_bar = ((22 * width + 40) * 4) as usize;
        assert_eq!(canvas_contain[top_bar + 3], 0, "Contain top letterbox must stay transparent");
        // Centered image band at (40, 40) must be opaque red
        let mid_band = ((40 * width + 40) * 4) as usize;
        assert!(canvas_contain[mid_band] > 200 && canvas_contain[mid_band + 3] == 255);

        let _ = std::fs::remove_file(&png_path);
    }

    #[test]
    fn test_shm_inner_highlight_and_radial_gradient() {
        let (width, height) = (100u32, 80u32);
        let (mut font_system, mut swash_cache) = make_test_context();

        // 1. inner_highlight paints top inner edge brighter than interior
        let mut canvas_hl = vec![0u8; (width * height * 4) as usize];
        let hl_boxes = vec![ComputedBox {
            x: 10.0,
            y: 10.0,
            width: 80.0,
            height: 40.0,
            background_color: Color::rgb(20, 20, 30),
            border_radius: 10.0,
            inner_highlight: Some(Color::rgba(255, 255, 255, 160)),
            opacity: 1.0,
            ..Default::default()
        }];
        ShmFallbackRenderer::render(&mut canvas_hl, &hl_boxes, width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();

        let top_px = ((10 * width + 50) * 4) as usize;
        let body_px = ((30 * width + 50) * 4) as usize;
        assert!(
            canvas_hl[top_px] > canvas_hl[body_px] + 50,
            "top inner_highlight pixel ({}) must be brighter than body ({})",
            canvas_hl[top_px],
            canvas_hl[body_px]
        );

        // 2. Radial gradient paints `from` at center and `to` near outer edge
        let mut canvas_rad = vec![0u8; (width * height * 4) as usize];
        let rad_boxes = vec![ComputedBox {
            x: 0.0,
            y: 0.0,
            width: 100.0,
            height: 80.0,
            gradient: Some(zenith_layout::GradientStyle::radial(
                Color::rgb(255, 0, 0),
                Color::rgb(0, 0, 255),
                0.5,
                0.5,
                0.5,
            )),
            opacity: 1.0,
            ..Default::default()
        }];
        ShmFallbackRenderer::render(&mut canvas_rad, &rad_boxes, width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();

        let center_px = ((40 * width + 50) * 4) as usize;
        let edge_px = ((40 * width + 98) * 4) as usize;
        assert!(canvas_rad[center_px] > 230 && canvas_rad[center_px + 2] < 30, "center should be `from` red");
        assert!(canvas_rad[edge_px + 2] > 220 && canvas_rad[edge_px] < 35, "outer edge should be `to` blue");
    }

    #[test]
    fn test_shm_text_letter_spacing_widens_rendered_glyphs() {
        let (width, height) = (260u32, 48u32);
        let (mut font_system, mut swash_cache) = make_test_context();

        let mk = |ls: Option<f32>| {
            vec![ComputedBox {
                x: 8.0,
                y: 8.0,
                width: 240.0,
                height: 32.0,
                text: Some(("ABCD".into(), Color::rgb(255, 255, 255), 16.0)),
                letter_spacing: ls,
                line_height: Some(1.4),
                opacity: 1.0,
                ..Default::default()
            }]
        };

        let mut c_normal = vec![0u8; (width * height * 4) as usize];
        let mut c_wide = vec![0u8; (width * height * 4) as usize];
        ShmFallbackRenderer::render(&mut c_normal, &mk(None), width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();
        ShmFallbackRenderer::render(&mut c_wide, &mk(Some(0.6)), width, height, 1.0, &mut font_system, &mut swash_cache, None, 1.0).unwrap();

        let max_x = |canvas: &[u8]| -> Option<u32> {
            (0..width).rev().find(|&x| (0..height).any(|y| canvas[((y * width + x) * 4 + 3) as usize] > 16))
        };
        if let (Some(x_norm), Some(x_wide)) = (max_x(&c_normal), max_x(&c_wide)) {
            assert!(x_wide > x_norm + 10, "letter_spacing=0.6em must extend rendered width: {x_norm} -> {x_wide}");
        }
    }

    #[test]
    fn test_shm_image_cache_compact_key_and_lru_budget() {
        let svg_a = r#"<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"><circle cx="12" cy="12" r="10" fill="red"/></svg>"#;
        let svg_b = r#"<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24"><circle cx="12" cy="12" r="10" fill="blue"/></svg>"#;

        let ka = ShmImageCache::key_for(svg_a, 24, 24, 0);
        assert_eq!(ka, ShmImageCache::key_for(svg_a, 24, 24, 0));
        assert_ne!(ka, ShmImageCache::key_for(svg_b, 24, 24, 0));
        assert_ne!(ka, ShmImageCache::key_for(svg_a, 32, 24, 0));
        assert_ne!(ka, ShmImageCache::key_for(svg_a, 24, 32, 0));
        assert_ne!(ka, ShmImageCache::key_for(svg_a, 24, 24, 1));
        assert!(std::mem::size_of::<ShmImageCacheKey>() <= 32);

        let mut cache = ShmImageCache::new();
        let make_pm = |w: u32, h: u32| tiny_skia::Pixmap::new(w, h).unwrap(); // w*h*4 bytes
        let keys: Vec<_> = (0..4)
            .map(|i| ShmImageCache::key_for(&format!("img-{i}"), 100, 100, 0))
            .collect();
        for &k in &keys {
            cache.insert(k, Some(make_pm(100, 100)), 64, 8 * 1024 * 1024);
        }
        assert_eq!(cache.entries.len(), 4);
        assert_eq!(cache.total_bytes, 4 * 40_000);

        // Overwriting an existing entry must not double-count bytes
        cache.insert(keys[0], Some(make_pm(50, 50)), 64, 8 * 1024 * 1024);
        assert_eq!(cache.entries.len(), 4);
        assert_eq!(cache.total_bytes, 10_000 + 3 * 40_000);

        // Touch keys[1] so keys[2] becomes the oldest, then evict by entry count
        assert!(cache.get(&keys[1]).is_some());
        cache.evict_to_budget(2, 8 * 1024 * 1024);
        assert_eq!(cache.entries.len(), 2);
        assert!(cache.entries.contains_key(&keys[0]));
        assert!(cache.entries.contains_key(&keys[1]));
        assert!(!cache.entries.contains_key(&keys[2]));
        assert!(!cache.entries.contains_key(&keys[3]));
        assert_eq!(cache.total_bytes, 10_000 + 40_000);

        // Evict by byte budget (keep newest even if it exceeds budget alone)
        cache.insert(keys[2], Some(make_pm(100, 100)), 64, 20_000);
        assert_eq!(cache.entries.len(), 1);
        assert!(cache.entries.contains_key(&keys[2]));
        assert_eq!(cache.total_bytes, 40_000);

        // Negative cache entry (None) consumes 0 bytes and stays bounded by entry count
        cache.insert(keys[3], None, 1, 8 * 1024 * 1024);
        assert_eq!(cache.entries.len(), 1);
        assert!(cache.entries.contains_key(&keys[3]));
        assert_eq!(cache.total_bytes, 0);
    }
}

