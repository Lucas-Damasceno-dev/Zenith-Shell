//! Full OpenGL ES 3.0 Rendering Engine for Zenith UI Nodes.

use std::collections::HashMap;
use std::sync::Arc;
use glow::HasContext;
use cosmic_text::{Buffer, FontSystem, Metrics, Shaping, SwashCache};
use zenith_layout::ComputedBox;

use super::atlas::GlyphAtlas;
use super::custom_shader::CustomShaderPipeline;
use super::image_cache::ImageCache;
use super::primitives::{SdfInstance, SdfRectShader};

/// (texto, família, peso, letter_spacing_bits, line_height_bits, layout moldado, último acesso) por (hash, tamanho).
type ShapedTextEntry = (String, String, u16, Option<u32>, Option<u32>, CachedTextLayout, u64);
/// Retângulo (x, y, largura, altura) ou cor RGBA em f32.
type Rect4 = (f32, f32, f32, f32);

#[inline]
fn color_to_norm(c: zenith_layout::Color) -> (f32, f32, f32, f32) {
    (
        c.r as f32 / 255.0,
        c.g as f32 / 255.0,
        c.b as f32 / 255.0,
        c.a as f32 / 255.0,
    )
}

const TEXT_VS: &str = r#"#version 300 es
precision highp float;

layout(location = 0) in vec2 a_pos;
layout(location = 1) in vec2 a_uv;
layout(location = 2) in float a_is_color;
layout(location = 3) in vec4 a_color;
layout(location = 4) in vec4 a_clip_rect;

uniform vec2 u_resolution;

out vec2 v_uv;
out vec2 v_pos;
out float v_is_color;
out vec4 v_color;
out vec4 v_clip_rect;

void main() {
    vec2 clip = (a_pos / u_resolution) * 2.0 - 1.0;
    clip.y = -clip.y;
    gl_Position = vec4(clip, 0.0, 1.0);
    v_uv = a_uv;
    v_pos = a_pos;
    v_is_color = a_is_color;
    v_color = a_color;
    v_clip_rect = a_clip_rect;
}
"#;

const TEXT_FS: &str = r#"#version 300 es
precision highp float;

in vec2 v_uv;
in vec2 v_pos;
in float v_is_color;
in vec4 v_color;
in vec4 v_clip_rect;
uniform sampler2D u_atlas;

out vec4 frag_color;

void main() {
    if (v_clip_rect.z > 0.0 && v_clip_rect.w > 0.0) {
        if (v_pos.x < v_clip_rect.x || v_pos.x > v_clip_rect.x + v_clip_rect.z ||
            v_pos.y < v_clip_rect.y || v_pos.y > v_clip_rect.y + v_clip_rect.w) {
            discard;
        }
    }
    vec4 tex = texture(u_atlas, v_uv);
    if (tex.a <= 0.001) {
        discard;
    }
    if (v_is_color > 0.5) {
        frag_color = vec4(tex.rgb, tex.a * v_color.a);
    } else {
        frag_color = vec4(v_color.rgb, v_color.a * tex.a);
    }
}
"#;

/// Resolve o nome padrão da família tipográfica a partir de `ZENITH_FONT`.
pub fn resolve_default_font(env_val: Option<&str>) -> &str {
    match env_val {
        Some(val) if !val.trim().is_empty() => val,
        _ => "Inter",
    }
}

#[inline]
fn current_font_family() -> &'static str {
    static FONT: std::sync::OnceLock<String> = std::sync::OnceLock::new();
    FONT.get_or_init(|| {
        let env_val = std::env::var("ZENITH_FONT").ok();
        resolve_default_font(env_val.as_deref()).to_string()
    })
}

#[inline]
fn shadow_quad_rect(
    inner: Rect4,
    shadow: Option<super::primitives::BoxShadow>,
    default_pad: f32,
) -> Rect4 {
    let pad = shadow.map(|(_, _, blur)| blur * 2.5).unwrap_or(default_pad);
    let (ox, oy) = shadow.map(|(_, off, _)| off).unwrap_or((0.0, 0.0));
    (
        inner.0 + ox.min(0.0) - pad,
        inner.1 + oy.min(0.0) - pad,
        inner.2 + ox.abs() + pad * 2.0,
        inner.3 + oy.abs() + pad * 2.0,
    )
}

#[inline]
fn apply_gradient_style(
    inst: SdfInstance,
    grad: Option<&zenith_layout::GradientStyle>,
) -> SdfInstance {
    match grad {
        Some(g) => match g.kind {
            zenith_layout::GradientKind::Linear => {
                inst.with_gradient(Some((color_to_norm(g.to), g.angle)))
            }
            zenith_layout::GradientKind::Radial => {
                inst.with_radial_gradient(color_to_norm(g.to), g.cx, g.cy, g.radius)
            }
        },
        None => inst,
    }
}

#[derive(Clone, Debug)]
pub struct PositionedGlyph {
    pub x: f32,
    pub y: f32,
    pub glyph: cosmic_text::LayoutGlyph,
}

/// Glifos moldados com o deslocamento a somar em `LayoutGlyph::physical((caixa_x + x, caixa_y + y))`.
/// `physical()` já soma glyph.x/glyph.y; aqui vai só a baseline da linha (com `line_top` o glifo
/// ficava acima da caixa, fora do recorte, e o texto sumia no GLES).
pub fn positioned_glyphs(buffer: &Buffer) -> Vec<PositionedGlyph> {
    let mut glyphs = Vec::new();
    for run in buffer.layout_runs() {
        for glyph in run.glyphs {
            glyphs.push(PositionedGlyph { x: 0.0, y: run.line_y, glyph: glyph.clone() });
        }
    }
    glyphs
}

#[cfg(test)]
mod glyph_position_tests {
    use super::*;

    #[test]
    fn test_gles_glyphs_sit_on_baseline_inside_box() {
        let mut fs = FontSystem::new();
        let mut buf = Buffer::new(&mut fs, Metrics::new(14.0, 18.0));
        buf.set_text("Ab", &cosmic_text::Attrs::new(), Shaping::Basic, None);
        buf.shape_until_scroll(&mut fs, false);
        let glyphs = positioned_glyphs(&buf);
        if glyphs.is_empty() {
            return; // sem fontes no ambiente de teste
        }
        let (box_x, box_y) = (100.0, 50.0);
        let first = &glyphs[0];
        let p0 = first.glyph.physical((box_x + first.x, box_y + first.y), 1.0);
        // x do 1º glifo = início da caixa (não dobrado); baseline dentro da linha, abaixo do topo
        assert!((p0.x as f32 - box_x).abs() <= 1.0, "x={} esperado ~{}", p0.x, box_x);
        assert!(p0.y as f32 > box_y && (p0.y as f32) <= box_y + 18.0, "baseline y={}", p0.y);
        let second = &glyphs[1];
        let p1 = second.glyph.physical((box_x + second.x, box_y + second.y), 1.0);
        assert!((p1.x as f32 - (box_x + second.glyph.x)).abs() <= 1.0);
    }
}

#[derive(Clone, Debug)]
pub struct CachedTextLayout {
    pub line_height: f32,
    pub glyphs: std::rc::Rc<[PositionedGlyph]>,
}

pub struct GlesRenderer {
    gl: Arc<glow::Context>,
    sdf_shader: SdfRectShader,
    sdf_instances: Vec<SdfInstance>,
    atlas: GlyphAtlas,
    image_cache: ImageCache,
    custom_shaders: CustomShaderPipeline,
    text_program: glow::NativeProgram,
    text_vao: glow::NativeVertexArray,
    text_vbo: glow::NativeBuffer,
    loc_text_resolution: glow::UniformLocation,
    loc_text_atlas: glow::UniformLocation,
    glyph_scratch: Vec<f32>,
    text_buffer: Buffer,
    pub text_vbo_capacity: usize,
    text_shaping_access_counter: u64,
    text_shaping_cache: HashMap<(u64, u32), ShapedTextEntry>,
    pub inspect_mode: bool,
    pub frame_counter: u32,
    pub last_fps_instant: std::time::Instant,
    pub current_fps: f32,
}

impl GlesRenderer {
    /// Initialize GLES renderer, compiling shaders and allocating vertex buffers.
    ///
    /// # Safety
    ///
    /// - The caller must ensure that an active OpenGL ES context associated with `gl` is current on the calling thread.
    /// - `gl` commands must remain valid throughout execution.
    pub unsafe fn new(gl: Arc<glow::Context>) -> Result<Self, Box<dyn std::error::Error>> {
        let sdf_shader = SdfRectShader::new(gl.clone())?;
        let atlas = GlyphAtlas::new(gl.clone())?;
        let image_cache = ImageCache::new(gl.clone())?;
        let custom_shaders = CustomShaderPipeline::new(gl.clone())?;

        let text_program = SdfRectShader::compile_program(&gl, TEXT_VS, TEXT_FS)?;
        let loc_text_resolution = gl.get_uniform_location(text_program, "u_resolution").ok_or("u_resolution")?;
        let loc_text_atlas = gl.get_uniform_location(text_program, "u_atlas").ok_or("u_atlas")?;

        let text_vao = gl.create_vertex_array()?;
        let text_vbo = gl.create_buffer()?;

        gl.bind_vertex_array(Some(text_vao));
        gl.bind_buffer(glow::ARRAY_BUFFER, Some(text_vbo));

        // Vertex layout: [pos_x, pos_y, uv_u, uv_v, is_color, r, g, b, a, clip_x, clip_y, clip_w, clip_h] (stride: 13 floats = 52 bytes)
        gl.enable_vertex_attrib_array(0);
        gl.vertex_attrib_pointer_f32(0, 2, glow::FLOAT, false, 13 * 4, 0);
        gl.enable_vertex_attrib_array(1);
        gl.vertex_attrib_pointer_f32(1, 2, glow::FLOAT, false, 13 * 4, 2 * 4);
        gl.enable_vertex_attrib_array(2);
        gl.vertex_attrib_pointer_f32(2, 1, glow::FLOAT, false, 13 * 4, 4 * 4);
        gl.enable_vertex_attrib_array(3);
        gl.vertex_attrib_pointer_f32(3, 4, glow::FLOAT, false, 13 * 4, 5 * 4);
        gl.enable_vertex_attrib_array(4);
        gl.vertex_attrib_pointer_f32(4, 4, glow::FLOAT, false, 13 * 4, 9 * 4);

        gl.bind_vertex_array(None);
        gl.bind_buffer(glow::ARRAY_BUFFER, None);

        let text_buffer = Buffer::new_empty(Metrics::new(14.0, 18.0));

        Ok(Self {
            gl: gl.clone(),
            sdf_shader,
            sdf_instances: Vec::with_capacity(128),
            atlas,
            image_cache,
            custom_shaders,
            text_program,
            text_vao,
            text_vbo,
            loc_text_resolution,
            loc_text_atlas,
            glyph_scratch: Vec::with_capacity(512),
            text_buffer,
            text_vbo_capacity: 0,
            text_shaping_access_counter: 0,
            text_shaping_cache: HashMap::new(),
            inspect_mode: false,
            frame_counter: 0,
            last_fps_instant: std::time::Instant::now(),
            current_fps: 60.0,
        })
    }

    ///
    /// # Safety
    /// Exige o contexto GL (EGL/GLES 3.0) desta instância corrente na thread chamadora; os handles
    /// GL recebidos devem pertencer a esse contexto e continuar vivos durante a chamada.
    pub unsafe fn flush_glyphs(&mut self, res: (f32, f32)) {
        if self.glyph_scratch.is_empty() {
            return;
        }
        self.gl.use_program(Some(self.text_program));
        self.gl.bind_vertex_array(Some(self.text_vao));

        self.gl.uniform_2_f32(Some(&self.loc_text_resolution), res.0, res.1);

        self.gl.active_texture(glow::TEXTURE0);
        self.gl.bind_texture(glow::TEXTURE_2D, Some(self.atlas.texture()));
        self.gl.uniform_1_i32(Some(&self.loc_text_atlas), 0);

        self.gl.bind_buffer(glow::ARRAY_BUFFER, Some(self.text_vbo));
        let needed_bytes = self.glyph_scratch.len() * std::mem::size_of::<f32>();
        let slice = std::slice::from_raw_parts(
            self.glyph_scratch.as_ptr() as *const u8,
            needed_bytes,
        );
        if needed_bytes <= self.text_vbo_capacity {
            self.gl.buffer_sub_data_u8_slice(glow::ARRAY_BUFFER, 0, slice);
        } else {
            let new_cap = needed_bytes.next_power_of_two().max(1024);
            self.gl.buffer_data_size(glow::ARRAY_BUFFER, new_cap as i32, glow::DYNAMIC_DRAW);
            self.gl.buffer_sub_data_u8_slice(glow::ARRAY_BUFFER, 0, slice);
            self.text_vbo_capacity = new_cap;
        }

        let vertex_count = (self.glyph_scratch.len() / 13) as i32;
        self.gl.draw_arrays(glow::TRIANGLES, 0, vertex_count);

        self.gl.bind_texture(glow::TEXTURE_2D, None);
        self.gl.bind_vertex_array(None);
        self.gl.use_program(None);
        self.glyph_scratch.clear();
    }

    pub fn get_or_shape_text(
        &mut self,
        text: &str,
        font_size: f32,
        font_family_opt: Option<&str>,
        font_weight_opt: Option<u16>,
        font_system: &mut FontSystem,
    ) -> CachedTextLayout {
        self.get_or_shape_text_styled(text, font_size, font_family_opt, font_weight_opt, None, None, None, font_system)
    }

    /// Como `get_or_shape_text`, quebrando linhas em `wrap_width` px físicos quando informado
    pub fn get_or_shape_text_wrapped(
        &mut self,
        text: &str,
        font_size: f32,
        font_family_opt: Option<&str>,
        font_weight_opt: Option<u16>,
        wrap_width: Option<f32>,
        font_system: &mut FontSystem,
    ) -> CachedTextLayout {
        self.get_or_shape_text_styled(text, font_size, font_family_opt, font_weight_opt, wrap_width, None, None, font_system)
    }

    /// Como `get_or_shape_text_wrapped`, aplicando `letter_spacing` (em) e `line_height`.
    #[allow(clippy::too_many_arguments)]
    pub fn get_or_shape_text_styled(
        &mut self,
        text: &str,
        font_size: f32,
        font_family_opt: Option<&str>,
        font_weight_opt: Option<u16>,
        wrap_width: Option<f32>,
        letter_spacing: Option<f32>,
        line_height_opt: Option<f32>,
        font_system: &mut FontSystem,
    ) -> CachedTextLayout {
        use std::hash::{Hash, Hasher};
        self.text_shaping_access_counter = self.text_shaping_access_counter.wrapping_add(1);
        let current_access = self.text_shaping_access_counter;

        let default_family = current_font_family();
        let font_family = font_family_opt.unwrap_or(default_family);
        let font_weight = font_weight_opt.unwrap_or(400);
        let ls_bits = letter_spacing.map(f32::to_bits);
        let lh_bits = line_height_opt.map(f32::to_bits);

        let mut hasher = std::collections::hash_map::DefaultHasher::new();
        text.hash(&mut hasher);
        font_family.hash(&mut hasher);
        font_weight.hash(&mut hasher);
        wrap_width.map(|w| w.round() as i32).hash(&mut hasher);
        ls_bits.hash(&mut hasher);
        lh_bits.hash(&mut hasher);
        let key = (hasher.finish(), font_size.to_bits());

        if let Some((cached_text, cached_family, cached_weight, cached_ls, cached_lh, layout, last_used)) = self.text_shaping_cache.get_mut(&key) {
            if cached_text == text
                && cached_family == font_family
                && *cached_weight == font_weight
                && *cached_ls == ls_bits
                && *cached_lh == lh_bits
                && wrap_width.is_none()
            {
                *last_used = current_access;
                return layout.clone();
            }
        }

        if self.text_shaping_cache.len() >= 1024 {
            let mut entries: Vec<((u64, u32), u64)> = self.text_shaping_cache.iter()
                .map(|(k, (_, _, _, _, _, _, lu))| (*k, *lu))
                .collect();
            entries.sort_unstable_by_key(|(_, lu)| *lu);
            for (k, _) in entries.into_iter().take(256) {
                self.text_shaping_cache.remove(&k);
            }
        }

        let line_height = zenith_layout::resolve_line_height(font_size, line_height_opt);
        let metrics = Metrics::new(font_size, line_height);
        self.text_buffer.set_metrics(metrics);
        self.text_buffer.set_size(wrap_width, None);
        let is_complex = text.chars().any(|c| (c as u32) > 0x0600);
        let shaping = if is_complex { Shaping::Advanced } else { Shaping::Basic };
        let mut attrs = cosmic_text::Attrs::new()
            .family(cosmic_text::Family::Name(font_family))
            .weight(cosmic_text::Weight(font_weight));
        if let Some(ls) = letter_spacing {
            attrs = attrs.letter_spacing(ls);
        }
        self.text_buffer.set_text(text, &attrs, shaping, None);
        self.text_buffer.shape_until_scroll(font_system, false);

        let layout = CachedTextLayout {
            line_height,
            glyphs: positioned_glyphs(&self.text_buffer).into(),
        };
        self.text_shaping_cache.insert(
            key,
            (text.to_string(), font_family.to_string(), font_weight, ls_bits, lh_bits, layout.clone(), current_access),
        );
        layout
    }

    /// Renders the computed layout boxes directly onto the bound EGL surface framebuffer.
    #[allow(clippy::too_many_arguments)]
    pub fn render_boxes(
        &mut self,
        boxes: &[ComputedBox],
        width: u32,
        height: u32,
        spring_val: f32,
        font_system: &mut FontSystem,
        swash_cache: &mut SwashCache,
        damage_rect: Option<crate::damage::DamageRect>,
        scale_factor: f32,
    ) -> Result<(), Box<dyn std::error::Error>> {
        self.frame_counter += 1;
        if self.last_fps_instant.elapsed() >= std::time::Duration::from_millis(500) {
            let elapsed_sec = self.last_fps_instant.elapsed().as_secs_f32();
            self.current_fps = (self.frame_counter as f32 / elapsed_sec).round();
            self.frame_counter = 0;
            self.last_fps_instant = std::time::Instant::now();
        }

        let surface_alpha = spring_val.clamp(0.0, 1.0);
        let alpha_factor = surface_alpha;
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

        let res = (width as f32, height as f32);
        let damage_scissor = damage_rect.and_then(|rect| rect.to_gl_scissor_valid(width as i32, height as i32));

        unsafe {
            self.gl.viewport(0, 0, width as i32, height as i32);
            if let Some((sx, sy, sw, sh)) = damage_scissor {
                self.gl.enable(glow::SCISSOR_TEST);
                self.gl.scissor(sx, sy, sw, sh);
            } else {
                self.gl.disable(glow::SCISSOR_TEST);
            }

            self.gl.clear_color(0.0, 0.0, 0.0, 0.0);
            self.gl.clear(glow::COLOR_BUFFER_BIT);

            self.gl.enable(glow::BLEND);
            self.gl.blend_func_separate(
                glow::SRC_ALPHA,
                glow::ONE_MINUS_SRC_ALPHA,
                glow::ONE,
                glow::ONE_MINUS_SRC_ALPHA,
            );

            // Pass 1: Analytical SDF Geometries & Drop Shadows (Single Batched Instanced Draw Call)
            collect_sdf_instances(
                &mut self.sdf_instances,
                boxes,
                width,
                height,
                spring_val,
                damage_rect,
                scale_factor,
                self.inspect_mode,
            );
            self.sdf_shader.draw_batch(res, &self.sdf_instances);
            self.sdf_instances.clear();

            self.gl.blend_func_separate(
                glow::SRC_ALPHA,
                glow::ONE_MINUS_SRC_ALPHA,
                glow::ONE,
                glow::ONE_MINUS_SRC_ALPHA,
            );

            // Pass 2: Raster/SVG Images & Active Tooltip Floating Balloons
            for (i, b) in boxes.iter().enumerate() {
                let alpha_factor = surface_alpha * b.opacity;
                if let Some(ref src) = b.image {
                    let bx = b.x * scale_factor;
                    let by = b.y * scale_factor;
                    let bw = b.width * scale_factor;
                    let bh = b.height * scale_factor;

                    if i > 0 && by >= root_max_y - 2.0 * scale_factor {
                        continue;
                    }
                    if let Some(rect) = damage_rect {
                        if !rect.intersects_rect(
                            (bx - 2.0 * scale_factor) as i32,
                            (by - 2.0 * scale_factor) as i32,
                            (bw + 4.0 * scale_factor) as i32,
                            (bh + 4.0 * scale_factor) as i32,
                        ) {
                            continue;
                        }
                    }
                    let clip_rect = b.clip_rect.map(|[cx, cy, cw, ch]| {
                        [cx * scale_factor, cy * scale_factor, cw * scale_factor, ch * scale_factor]
                    });
                    if let Some([cx, cy, cw, ch]) = clip_rect {
                        if by + bh <= cy || by >= cy + ch || bx + bw <= cx || bx >= cx + cw {
                            continue;
                        }
                    }
                    // Mola do popup: uma transformação em torno da raiz (texto acompanha as molduras)
                    let (box_x, box_y, box_w, box_h) = crate::spring_rect(bx, by, bw, bh, spring_anchor, scale_x, scale_y);

                    // Decodifica no tamanho FINAL da caixa (sem a mola): durante a abertura o tamanho
                    // escalado muda a cada frame e re-rasterizava todo ícone SVG por frame (abertura em
                    // câmera lenta). A transformação abaixo estica para `box_w × box_h`.
                    let target_w = (bw.round() as u32).max(1);
                    let target_h = (bh.round() as u32).max(1);

                    let has_scissor = clip_rect.is_some();
                    if let Some([cx, cy, cw, ch]) = clip_rect {
                        let clip_x = cx.max(0.0) as i32;
                        let clip_y = (res.1 - (cy + ch)).max(0.0) as i32;
                        let clip_w = cw.max(1.0) as i32;
                        let clip_h = ch.max(1.0) as i32;

                        if let Some((sx, sy, sw, sh)) = damage_scissor {
                            let ix1 = clip_x.max(sx);
                            let iy1 = clip_y.max(sy);
                            let ix2 = (clip_x + clip_w).min(sx + sw);
                            let iy2 = (clip_y + clip_h).min(sy + sh);
                            let iw = (ix2 - ix1).max(0);
                            let ih = (iy2 - iy1).max(0);
                            self.gl.scissor(ix1, iy1, iw, ih);
                        } else {
                            self.gl.enable(glow::SCISSOR_TEST);
                            self.gl.scissor(clip_x, clip_y, clip_w, clip_h);
                        }
                    }

                    if let Some((tex, tex_w, tex_h)) = self.image_cache.get_or_load_with_fit(src, target_w, target_h, b.image_fit) {
                        self.image_cache.draw(
                            tex,
                            res,
                            (box_x, box_y, box_w, box_h),
                            (tex_w, tex_h),
                            b.image_fit,
                            alpha_factor,
                            b.border_radius * scale_factor,
                            b.corner_radii.map(|c| c.map(|r| r * scale_factor)),
                            clip_rect,
                        );
                    }

                    if has_scissor {
                        if let Some((sx, sy, sw, sh)) = damage_scissor {
                            self.gl.scissor(sx, sy, sw, sh);
                        } else {
                            self.gl.disable(glow::SCISSOR_TEST);
                        }
                    }
                }
            }

            for b in boxes {

                let alpha_factor = surface_alpha * b.opacity;
                if b.tooltip_active {
                    if let Some(ref tip_text) = b.tooltip {
                        let bx = b.x * scale_factor;
                        let by = b.y * scale_factor;
                        let bw = b.width * scale_factor;
                        let bh = b.height * scale_factor;

                        let font_sz = 12.0f32 * scale_factor;
                        let line_count = tip_text.lines().count().max(1);
                        let max_line_chars = tip_text.lines().map(|l| l.chars().count()).max().unwrap_or(0);
                        let tip_w = (max_line_chars as f32 * font_sz * 0.62 + 20.0 * scale_factor).max(48.0 * scale_factor);
                        let tip_h = (line_count as f32 * (font_sz * 1.35) + 12.0 * scale_factor).max(26.0 * scale_factor);
                        let tip_x = (bx + bw * 0.5 - tip_w * 0.5).clamp(8.0 * scale_factor, (width as f32 - tip_w - 8.0 * scale_factor).max(8.0 * scale_factor));
                        let tip_y = if by >= tip_h + 10.0 * scale_factor {
                            by - tip_h - 8.0 * scale_factor
                        } else {
                            by + bh + 8.0 * scale_factor
                        };

                        let pad = 20.0f32 * scale_factor;
                        if let Some(rect) = damage_rect {
                            if !rect.intersects_rect(
                                (tip_x - pad) as i32,
                                (tip_y - pad) as i32,
                                (tip_w + pad * 2.0) as i32,
                                (tip_h + pad * 2.0) as i32,
                            ) {
                                continue;
                            }
                        }

                        let shadow_spec = Some((
                            (0.0f32, 0.0f32, 0.0f32, 0.75f32),
                            (0.0f32, 3.0f32 * scale_factor),
                            8.0f32 * scale_factor,
                        ));
                        let quad_rect = (
                            tip_x - pad,
                            tip_y - pad,
                            tip_w + pad * 2.0,
                            tip_h + pad * 2.0,
                        );
                        let bg_color = (0.10f32, 0.10f32, 0.14f32, 0.96f32);
                        let border_color = (0.45f32, 0.35f32, 0.75f32, 0.85f32);
                        let border_width = 1.0f32 * scale_factor;
                        let border_radius = 6.0f32 * scale_factor;

                        self.sdf_shader.draw(
                            res,
                            quad_rect,
                            (tip_x, tip_y, tip_w, tip_h),
                            border_radius,
                            bg_color,
                            border_color,
                            border_width,
                            shadow_spec,
                            alpha_factor,
                        );
                    }
                }
            }

            // Pass 3: Custom GLSL ES 3.0 Fragment Shaders
            for (i, b) in boxes.iter().enumerate() {
                if let Some(ref shader) = b.custom_shader {
                    let bx = b.x * scale_factor;
                    let by = b.y * scale_factor;
                    let bw = b.width * scale_factor;
                    let bh = b.height * scale_factor;

                    if i > 0 && by >= root_max_y - 2.0 * scale_factor {
                        continue;
                    }
                    if let Some(rect) = damage_rect {
                        if !rect.intersects_rect(
                            (bx - 2.0 * scale_factor) as i32,
                            (by - 2.0 * scale_factor) as i32,
                            (bw + 4.0 * scale_factor) as i32,
                            (bh + 4.0 * scale_factor) as i32,
                        ) {
                            continue;
                        }
                    }
                    // Mola do popup: uma transformação em torno da raiz (texto acompanha as molduras)
                    let (box_x, box_y, box_w, box_h) = crate::spring_rect(bx, by, bw, bh, spring_anchor, scale_x, scale_y);

                    let clip_rect = b.clip_rect.map(|[cx, cy, cw, ch]| {
                        [cx * scale_factor, cy * scale_factor, cw * scale_factor, ch * scale_factor]
                    });
                    if let Some([cx, cy, cw, ch]) = clip_rect {
                        if by + bh <= cy || by >= cy + ch || bx + bw <= cx || bx >= cx + cw {
                            continue;
                        }
                    }

                    let has_scissor = clip_rect.is_some();
                    if let Some([cx, cy, cw, ch]) = clip_rect {
                        let clip_x = cx.max(0.0) as i32;
                        let clip_y = (height as f32 - (cy + ch)).max(0.0) as i32;
                        let clip_w = cw.max(1.0) as i32;
                        let clip_h = ch.max(1.0) as i32;

                        if let Some((sx, sy, sw, sh)) = damage_scissor {
                            let ix1 = clip_x.max(sx);
                            let iy1 = clip_y.max(sy);
                            let ix2 = (clip_x + clip_w).min(sx + sw);
                            let iy2 = (clip_y + clip_h).min(sy + sh);
                            let iw = (ix2 - ix1).max(0);
                            let ih = (iy2 - iy1).max(0);
                            self.gl.scissor(ix1, iy1, iw, ih);
                        } else {
                            self.gl.enable(glow::SCISSOR_TEST);
                            self.gl.scissor(clip_x, clip_y, clip_w, clip_h);
                        }
                    }

                    let _ = self.custom_shaders.render(
                        shader,
                        box_x,
                        box_y,
                        box_w,
                        box_h,
                        width,
                        height,
                    );

                    if has_scissor {
                        if let Some((sx, sy, sw, sh)) = damage_scissor {
                            self.gl.scissor(sx, sy, sw, sh);
                        } else {
                            self.gl.disable(glow::SCISSOR_TEST);
                        }
                    }
                }
            }

            // Pass 4: Shaped Typography with VRAM Texture Atlas (Batched into 1 draw call)
            self.glyph_scratch.clear();
            let mut active_cursor: Option<(Rect4, Rect4)> = None;

            for b in boxes {

                let alpha_factor = surface_alpha * b.opacity;
                let bx = b.x * scale_factor;
                let by = b.y * scale_factor;
                let bw = b.width * scale_factor;
                let bh = b.height * scale_factor;

                if by >= root_max_y - 2.0 * scale_factor {
                    continue;
                }
                if let Some(rect) = damage_rect {
                    if !rect.intersects_rect(
                        (bx - 4.0 * scale_factor) as i32,
                        (by - 4.0 * scale_factor) as i32,
                        (bw + 8.0 * scale_factor) as i32,
                        (bh + 8.0 * scale_factor) as i32,
                    ) {
                        continue;
                    }
                }
                let clip_rect = b.clip_rect.map(|[cx, cy, cw, ch]| {
                    [cx * scale_factor, cy * scale_factor, cw * scale_factor, ch * scale_factor]
                });
                if let Some([cx, cy, cw, ch]) = clip_rect {
                    if by + bh <= cy || by >= cy + ch || bx + bw <= cx || bx >= cx + cw {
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
                    let wrap_w = b.wrap.then_some(b.width * scale_factor);
                    let scaled_lh = b.line_height.map(|lh| if lh > 4.0 { lh * scale_factor } else { lh });
                    let layout = self.get_or_shape_text_styled(
                        &text,
                        font_size,
                        b.font_family.as_deref(),
                        b.font_weight,
                        wrap_w,
                        b.letter_spacing,
                        scaled_lh,
                        font_system,
                    );
                    let line_height = layout.line_height;

                    // Mola do popup: uma transformação em torno da raiz (texto acompanha as molduras)
                    let (box_x, box_y, box_w, box_h) = crate::spring_rect(bx, by, bw, bh, spring_anchor, scale_x, scale_y);

                    let text_offset_y = ((box_h - line_height) / 2.0).max(0.0);
                    let base_y = box_y + text_offset_y;

                    let cr = color.r as f32 / 255.0;
                    let cg = color.g as f32 / 255.0;
                    let cb = color.b as f32 / 255.0;
                    let ca = (color.a as f32 / 255.0) * alpha_factor;

                    // If no explicit clip_rect is set on the text node itself, clip to its box bounds to prevent text spilling over cards
                    let [cl_x, cl_y, cl_w, cl_h] = clip_rect.unwrap_or([box_x, box_y, box_w, box_h]);

                    for pos_glyph in layout.glyphs.iter() {
                        let physical = pos_glyph.glyph.physical((box_x + pos_glyph.x, base_y + pos_glyph.y), 1.0);

                        let mut cached_opt = self.atlas.get_or_insert(font_system, swash_cache, physical.cache_key);
                        if cached_opt.is_none() && self.atlas.needs_flush {
                            self.flush_glyphs(res);
                            self.atlas.reset();
                            cached_opt = self.atlas.get_or_insert(font_system, swash_cache, physical.cache_key);
                        }

                        if let Some(cached) = cached_opt {
                            let gx = (physical.x + cached.offset_x) as f32;
                            let gy = (physical.y - cached.offset_y) as f32;
                            let gw = cached.width as f32;
                            let gh = cached.height as f32;

                            let gx1 = gx + gw;
                            let gy1 = gy + gh;
                            let is_col = if cached.is_color { 1.0f32 } else { 0.0f32 };

                            self.glyph_scratch.extend_from_slice(&[
                                gx,  gy,  cached.u0, cached.v0, is_col, cr, cg, cb, ca, cl_x, cl_y, cl_w, cl_h,
                                gx1, gy,  cached.u1, cached.v0, is_col, cr, cg, cb, ca, cl_x, cl_y, cl_w, cl_h,
                                gx,  gy1, cached.u0, cached.v1, is_col, cr, cg, cb, ca, cl_x, cl_y, cl_w, cl_h,

                                gx,  gy1, cached.u0, cached.v1, is_col, cr, cg, cb, ca, cl_x, cl_y, cl_w, cl_h,
                                gx1, gy,  cached.u1, cached.v0, is_col, cr, cg, cb, ca, cl_x, cl_y, cl_w, cl_h,
                                gx1, gy1, cached.u1, cached.v1, is_col, cr, cg, cb, ca, cl_x, cl_y, cl_w, cl_h,
                            ]);
                        }
                    }

                    // Render smooth pulsing spring cursor when TextInput is active
                    if let Some(ref input) = b.text_input {
                        if input.active {
                            let cur_x = box_x + (input.cursor_offset_x * scale_factor).clamp(0.0, (box_w - 4.0 * scale_factor).max(0.0));
                            let cur_y = base_y;
                            let cur_w = 2.0f32 * scale_factor;
                            let cur_h = line_height;
                            let elapsed = self.custom_shaders.start_time.elapsed().as_secs_f32();
                            let pulse = ((elapsed * 4.0).sin() * 0.35 + 0.65).clamp(0.0, 1.0);
                            let cur_col = (
                                input.color.r as f32 / 255.0,
                                input.color.g as f32 / 255.0,
                                input.color.b as f32 / 255.0,
                                pulse * alpha_factor,
                            );
                            active_cursor = Some(((cur_x, cur_y, cur_w, cur_h), cur_col));
                        }
                    }
                }
            }

            // Pass 4b: Tooltip typography on top of floating balloon
            for b in boxes {
                let alpha_factor = surface_alpha * b.opacity;
                if b.tooltip_active {
                    if let Some(ref tip_text) = b.tooltip {
                        let bx = b.x * scale_factor;
                        let by = b.y * scale_factor;
                        let bw = b.width * scale_factor;
                        let bh = b.height * scale_factor;

                        let font_sz = 12.0f32 * scale_factor;
                        let line_count = tip_text.lines().count().max(1);
                        let max_line_chars = tip_text.lines().map(|l| l.chars().count()).max().unwrap_or(0);
                        let tip_w = (max_line_chars as f32 * font_sz * 0.62 + 20.0 * scale_factor).max(48.0 * scale_factor);
                        let tip_h = (line_count as f32 * (font_sz * 1.35) + 12.0 * scale_factor).max(26.0 * scale_factor);
                        let tip_x = (bx + bw * 0.5 - tip_w * 0.5).clamp(8.0 * scale_factor, (width as f32 - tip_w - 8.0 * scale_factor).max(8.0 * scale_factor));
                        let tip_y = if by >= tip_h + 10.0 * scale_factor {
                            by - tip_h - 8.0 * scale_factor
                        } else {
                            by + bh + 8.0 * scale_factor
                        };

                        let pad = 20.0f32 * scale_factor;
                        if let Some(rect) = damage_rect {
                            if !rect.intersects_rect(
                                (tip_x - pad) as i32,
                                (tip_y - pad) as i32,
                                (tip_w + pad * 2.0) as i32,
                                (tip_h + pad * 2.0) as i32,
                            ) {
                                continue;
                            }
                        }

                        let layout = self.get_or_shape_text(tip_text, font_sz, None, None, font_system);
                        let line_height = layout.line_height;

                        let text_offset_y = ((tip_h - line_height * line_count as f32) / 2.0).max(4.0 * scale_factor);
                        let base_y = tip_y + text_offset_y;
                        let base_x = tip_x + 10.0 * scale_factor;

                        let cr = 0.95f32;
                        let cg = 0.95f32;
                        let cb = 0.98f32;
                        let ca = alpha_factor;

                        for pos_glyph in layout.glyphs.iter() {
                            let physical = pos_glyph.glyph.physical((base_x + pos_glyph.x, base_y + pos_glyph.y), 1.0);

                            let mut cached_opt = self.atlas.get_or_insert(font_system, swash_cache, physical.cache_key);
                            if cached_opt.is_none() && self.atlas.needs_flush {
                                self.flush_glyphs(res);
                                self.atlas.reset();
                                cached_opt = self.atlas.get_or_insert(font_system, swash_cache, physical.cache_key);
                            }

                            if let Some(cached) = cached_opt {
                                let gx = (physical.x + cached.offset_x) as f32;
                                let gy = (physical.y - cached.offset_y) as f32;
                                let gw = cached.width as f32;
                                let gh = cached.height as f32;

                                let gx1 = gx + gw;
                                let gy1 = gy + gh;
                                let is_col = if cached.is_color { 1.0f32 } else { 0.0f32 };

                                self.glyph_scratch.extend_from_slice(&[
                                    gx,  gy,  cached.u0, cached.v0, is_col, cr, cg, cb, ca, 0.0, 0.0, 0.0, 0.0,
                                    gx1, gy,  cached.u1, cached.v0, is_col, cr, cg, cb, ca, 0.0, 0.0, 0.0, 0.0,
                                    gx,  gy1, cached.u0, cached.v1, is_col, cr, cg, cb, ca, 0.0, 0.0, 0.0, 0.0,

                                    gx,  gy1, cached.u0, cached.v1, is_col, cr, cg, cb, ca, 0.0, 0.0, 0.0, 0.0,
                                    gx1, gy,  cached.u1, cached.v0, is_col, cr, cg, cb, ca, 0.0, 0.0, 0.0, 0.0,
                                    gx1, gy1, cached.u1, cached.v1, is_col, cr, cg, cb, ca, 0.0, 0.0, 0.0, 0.0,
                                ]);
                            }
                        }
                    }
                }
            }

            // Single Batched Draw Call for all text and tooltips
            if !self.glyph_scratch.is_empty() {
                self.flush_glyphs(res);
            }

            if let Some(((cur_x, cur_y, cur_w, cur_h), cur_col)) = active_cursor {
                self.sdf_shader.draw(
                    res,
                    (cur_x, cur_y, cur_w, cur_h),
                    (cur_x, cur_y, cur_w, cur_h),
                    1.0,
                    cur_col,
                    (0.0, 0.0, 0.0, 0.0),
                    0.0,
                    None,
                    alpha_factor,
                );
            }

            self.gl.disable(glow::SCISSOR_TEST);
        }

        Ok(())
    }
}

impl Drop for GlesRenderer {
    fn drop(&mut self) {
        unsafe {
            self.gl.delete_program(self.text_program);
            self.gl.delete_vertex_array(self.text_vao);
            self.gl.delete_buffer(self.text_vbo);
        }
    }
}

/// Constrói o lote de instâncias SDF da passagem 1 (caixas, focos, sliders e switches),
/// mantendo paridade visual com o pipeline SHM (`ShmFallbackRenderer`).
#[allow(clippy::too_many_arguments)]
pub fn collect_sdf_instances(
    out: &mut Vec<SdfInstance>,
    boxes: &[ComputedBox],
    width: u32,
    height: u32,
    spring_val: f32,
    damage_rect: Option<crate::damage::DamageRect>,
    scale_factor: f32,
    inspect_mode: bool,
) {
    out.clear();
    let surface_alpha = spring_val.clamp(0.0, 1.0);
    let scale_y = (0.88 + 0.12 * spring_val.clamp(0.0, 1.15)).max(0.0);
    let scale_x = (0.95 + 0.05 * spring_val.clamp(0.0, 1.15)).max(0.0);
    let spring_anchor = boxes
        .first()
        .map(|r| ((r.x + r.width * 0.5) * scale_factor, r.y * scale_factor))
        .unwrap_or((width as f32 * 0.5, 0.0));
    let root_max_y = if !boxes.is_empty() {
        (boxes[0].y + boxes[0].height) * scale_factor
    } else {
        height as f32
    };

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
        let border_width_orig = b.border_width * scale_factor;

        let clip_rect = b.clip_rect.map(|[cx, cy, cw, ch]| {
            [cx * scale_factor, cy * scale_factor, cw * scale_factor, ch * scale_factor]
        });
        if let Some([cx, cy, cw, ch]) = clip_rect {
            if by + bh <= cy || by >= cy + ch || bx + bw <= cx || bx >= cx + cw {
                continue;
            }
        }
        if i > 0 && by >= root_max_y - 2.0 * scale_factor {
            continue;
        }

        // Mola do popup: uma transformação em torno da raiz (texto acompanha as molduras)
        let (box_x, box_y, box_w, mut box_h) = crate::spring_rect(bx, by, bw, bh, spring_anchor, scale_x, scale_y);
        if i > 0 && box_y + box_h > root_max_y {
            box_h = (root_max_y - box_y).max(0.0);
            if box_h <= 1.0 {
                continue;
            }
        }

        let shadow_spec = b.shadow.as_ref().and_then(|s| {
            if s.color.a > 0 && s.blur > 0.0 {
                Some((
                    color_to_norm(s.color),
                    (s.offset_x * scale_factor, s.offset_y * scale_factor),
                    s.blur * scale_factor,
                ))
            } else {
                None
            }
        });

        let pad = shadow_spec.map(|(_, _, blur)| blur * 2.5).unwrap_or(2.0 * scale_factor);
        if let Some(rect) = damage_rect {
            if !rect.intersects_rect(
                (bx - pad) as i32,
                (by - pad) as i32,
                (bw + pad * 2.0) as i32,
                (bh + pad * 2.0) as i32,
            ) {
                continue;
            }
        }
        if box_x + box_w <= 0.0 || box_x >= width as f32 || box_y + box_h <= 0.0 || box_y >= height as f32 {
            continue;
        }
        let quad_rect = shadow_quad_rect((box_x, box_y, box_w, box_h), shadow_spec, 2.0 * scale_factor);

        // Cores efetivas: interpola hover/pressed
        let bg_color = b.effective_background();
        let border_color = b.effective_border();
        // Slider e Switch: o gradiente pertence à trilha ativa/pílula, não ao container externo
        let box_gradient = if b.slider.is_none() && b.switch.is_none() {
            b.effective_gradient()
        } else {
            None
        };
        let bg = match box_gradient {
            Some(ref g) => color_to_norm(g.from),
            None => color_to_norm(bg_color),
        };
        let inner_hl = b.inner_highlight.filter(|c| c.a > 0).map(color_to_norm);

        let (border, border_width) = if inspect_mode {
            ((0.0f32, 0.95f32, 1.0f32, 0.65f32), (1.0f32 * scale_factor).max(border_width_orig))
        } else {
            (color_to_norm(border_color), border_width_orig)
        };

        let has_visible_geometry = bg_color.a > 0
            || box_gradient.is_some()
            || inner_hl.is_some()
            || (border.3 > 0.0 && border_width > 0.0)
            || shadow_spec.is_some()
            || inspect_mode;

        if has_visible_geometry {
            let inst = SdfInstance::new(
                quad_rect,
                (box_x, box_y, box_w, box_h),
                border_radius,
                bg,
                border,
                border_width,
                shadow_spec,
                alpha_factor,
                clip_rect,
            )
            .with_corners(b.corner_radii.map(|c| c.map(|r| r * scale_factor)))
            .with_inner_highlight(inner_hl);
            out.push(apply_gradient_style(inst, box_gradient.as_ref()));
        }

        // Focus outline for active TextInput
        if let Some(ref input) = b.text_input {
            if input.active {
                // Destaque do tema (accent_color) ou o violeta histórico do engine
                let accent = input.accent_color.unwrap_or(zenith_layout::Color::rgb(124, 77, 255));
                let (ar, ag, ab) = (accent.r as f32 / 255.0, accent.g as f32 / 255.0, accent.b as f32 / 255.0);
                // Alfa do destaque controla só o anel (0 = container já sinaliza o foco)
                let focus_col = (ar, ag, ab, 0.86 * accent.a as f32 / 255.0);
                let pad2 = 2.0 * scale_factor;
                out.push(SdfInstance::new(
                    (box_x - pad2, box_y - pad2, box_w + pad2 * 2.0, box_h + pad2 * 2.0),
                    (box_x, box_y, box_w, box_h),
                    border_radius,
                    (0.0, 0.0, 0.0, 0.0),
                    focus_col,
                    pad2,
                    None,
                    alpha_factor,
                    clip_rect,
                ));

                // Quad de seleção com cor de destaque (theme.primary_container)
                if let Some((sel_rx, sel_ry, sel_rw, sel_rh)) = input.selection_rect {
                    let sel_quad = (
                        box_x + sel_rx * scale_factor,
                        box_y + sel_ry * scale_factor,
                        sel_rw * scale_factor,
                        sel_rh * scale_factor,
                    );
                    let sel_bg = (ar, ag, ab, 0.40 * alpha_factor);
                    out.push(SdfInstance::new(
                        sel_quad,
                        sel_quad,
                        2.0 * scale_factor,
                        sel_bg,
                        (0.0, 0.0, 0.0, 0.0),
                        0.0,
                        None,
                        alpha_factor,
                        clip_rect,
                    ));
                }
            }
        }

        // Render Zenith.Slider
        if let Some(ref sl) = b.slider {
            let track_h = (sl.track_height * scale_factor).max(2.0 * scale_factor);
            let track_y = box_y + (box_h - track_h) * 0.5;
            let track_col = color_to_norm(sl.track_color);
            let active_track_col = color_to_norm(sl.active_track_color);
            let thumb_col = color_to_norm(sl.thumb_color);
            let norm = ((sl.value - sl.min) / (sl.max - sl.min).max(0.001)).clamp(0.0, 1.0);

            // Background track
            out.push(SdfInstance::new(
                (box_x, track_y, box_w, track_h),
                (box_x, track_y, box_w, track_h),
                track_h * 0.5,
                track_col,
                (0.0, 0.0, 0.0, 0.0),
                0.0,
                None,
                alpha_factor,
                clip_rect,
            ));

            // Active filled track (gradiente mapeado na trilha inteira, igual ao SHM)
            let active_w = box_w * norm;
            if active_w > 1.0 {
                let active_bg = match b.gradient {
                    Some(ref g) => color_to_norm(g.from),
                    None => active_track_col,
                };
                let inst = SdfInstance::new(
                    (box_x, track_y, active_w, track_h),
                    (box_x, track_y, active_w, track_h),
                    track_h * 0.5,
                    active_bg,
                    (0.0, 0.0, 0.0, 0.0),
                    0.0,
                    None,
                    alpha_factor,
                    clip_rect,
                )
                .with_gradient_box(b.gradient.map(|_| (box_x, track_y, box_w, track_h)));
                out.push(apply_gradient_style(inst, b.gradient.as_ref()));
            }

            // Thumb com sombra suave, borda sutil de 1px e ponto central de destaque
            let thumb_d = sl.thumb_radius * 2.0 * scale_factor;
            let thumb_max_x = (box_x + box_w - thumb_d).max(box_x);
            let thumb_x = (box_x + norm * (box_w - thumb_d)).clamp(box_x, thumb_max_x);
            let thumb_y = box_y + (box_h - thumb_d) * 0.5;
            let thumb_box = (thumb_x, thumb_y, thumb_d, thumb_d);
            let thumb_shadow = Some(((0.0, 0.0, 0.0, 0.28), (0.0, 1.0 * scale_factor), 2.5 * scale_factor));
            let thumb_border_w = if thumb_d > 1.0 * scale_factor { 1.0 * scale_factor } else { 0.0 };
            let thumb_border_col = (0.0, 0.0, 0.0, 42.0 / 255.0);
            out.push(SdfInstance::new(
                shadow_quad_rect(thumb_box, thumb_shadow, 0.0),
                thumb_box,
                sl.thumb_radius * scale_factor,
                thumb_col,
                thumb_border_col,
                thumb_border_w,
                thumb_shadow,
                alpha_factor,
                clip_rect,
            ));

            if thumb_d >= 8.0 * scale_factor {
                let core_d = (thumb_d * 0.36).max(3.0 * scale_factor);
                let core_r = core_d * 0.5;
                let core_x = thumb_x + (thumb_d - core_d) * 0.5;
                let core_y = thumb_y + (thumb_d - core_d) * 0.5;
                out.push(SdfInstance::new(
                    (core_x, core_y, core_d, core_d),
                    (core_x, core_y, core_d, core_d),
                    core_r,
                    active_track_col,
                    (0.0, 0.0, 0.0, 0.0),
                    0.0,
                    None,
                    alpha_factor,
                    clip_rect,
                ));
            }
        }

        // Render Zenith.Switch
        if let Some(ref sw) = b.switch {
            let pill_radius = box_h * 0.5;
            let pill_grad = if sw.checked { b.gradient.as_ref() } else { None };
            let pill_bg = if sw.checked {
                match pill_grad {
                    Some(g) => color_to_norm(g.from),
                    None => color_to_norm(sw.active_color),
                }
            } else {
                color_to_norm(sw.inactive_color)
            };
            let (pill_border_col, pill_border_w) = if box_w > 1.0 * scale_factor && box_h > 1.0 * scale_factor {
                let c = if sw.checked {
                    (0.0, 0.0, 0.0, 24.0 / 255.0)
                } else {
                    (1.0, 1.0, 1.0, 30.0 / 255.0)
                };
                (c, 1.0 * scale_factor)
            } else {
                ((0.0, 0.0, 0.0, 0.0), 0.0)
            };
            let thumb_color = color_to_norm(sw.thumb_color);

            // Pill body
            let pill_inst = SdfInstance::new(
                (box_x, box_y, box_w, box_h),
                (box_x, box_y, box_w, box_h),
                pill_radius,
                pill_bg,
                pill_border_col,
                pill_border_w,
                None,
                alpha_factor,
                clip_rect,
            );
            out.push(apply_gradient_style(pill_inst, pill_grad));

            // Sliding thumb com sombra suave (checked à direita, desmarcado à esquerda)
            let thumb_d = (box_h - 4.0 * scale_factor).max(4.0 * scale_factor);
            let thumb_r = thumb_d * 0.5;
            let thumb_y = box_y + 2.0 * scale_factor;
            let thumb_x = if sw.checked {
                box_x + box_w - thumb_d - 2.0 * scale_factor
            } else {
                box_x + 2.0 * scale_factor
            };
            let knob_box = (thumb_x, thumb_y, thumb_d, thumb_d);
            let knob_shadow = Some(((0.0, 0.0, 0.0, 0.25), (0.0, 1.0 * scale_factor), 2.5 * scale_factor));
            out.push(SdfInstance::new(
                shadow_quad_rect(knob_box, knob_shadow, 0.0),
                knob_box,
                thumb_r,
                thumb_color,
                (0.0, 0.0, 0.0, 0.0),
                0.0,
                knob_shadow,
                alpha_factor,
                clip_rect,
            ));
        }
    }
}
