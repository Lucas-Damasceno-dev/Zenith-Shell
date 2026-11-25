//! OpenGL ES 3.0 Analytical SDF Shaders for Rounded Rectangles, Borders and Drop Shadows.

use std::sync::Arc;
use glow::HasContext;

const SDF_VERTEX_SHADER: &str = r#"#version 300 es
precision highp float;

layout(location = 0) in vec2 a_unit_pos;
layout(location = 1) in vec4 i_rect;
layout(location = 2) in vec4 i_box;
layout(location = 3) in vec4 i_radius_border_alpha;
layout(location = 4) in vec4 i_bg_color;
layout(location = 5) in vec4 i_border_color;
layout(location = 6) in vec4 i_shadow_color;
layout(location = 7) in vec4 i_shadow_geom;
layout(location = 8) in vec4 i_clip_rect;
layout(location = 9) in vec4 i_corner_radii;
layout(location = 10) in vec4 i_bg_color_to;
layout(location = 11) in vec4 i_gradient_geom;
layout(location = 12) in vec4 i_gradient_box;
layout(location = 13) in vec4 i_inner_highlight;

uniform vec2 u_resolution;

out vec2 v_local_pos;
out vec2 v_screen_pos;
out vec4 v_clip_rect;
out vec2 v_box_half_size;
out float v_border_radius;
out vec4 v_bg_color;
out vec4 v_bg_color_to;
out float v_has_gradient;
out float v_grad_angle;
out vec2 v_grad_radial;
out vec2 v_grad_local_pos;
out vec2 v_grad_half_size;
out vec4 v_border_color;
out float v_border_width;
out vec4 v_shadow_color;
out vec2 v_shadow_offset;
out float v_shadow_blur;
out float v_alpha_factor;
out vec4 v_corner_radii;
out vec4 v_inner_highlight;

void main() {
    vec2 screen_pos = i_rect.xy + (a_unit_pos * 0.5 + 0.5) * i_rect.zw;
    vec2 clip = (screen_pos / u_resolution) * 2.0 - 1.0;
    clip.y = -clip.y;
    gl_Position = vec4(clip, 0.0, 1.0);

    vec2 box_center = i_box.xy + i_box.zw * 0.5;
    v_local_pos = screen_pos - box_center;
    v_screen_pos = screen_pos;
    v_clip_rect = i_clip_rect;
    v_box_half_size = i_box.zw * 0.5;
    v_border_radius = i_radius_border_alpha.x;
    v_border_width = i_radius_border_alpha.y;
    v_alpha_factor = i_radius_border_alpha.z;
    v_bg_color = i_bg_color;
    v_bg_color_to = i_bg_color_to;
    v_has_gradient = i_gradient_geom.x;
    v_grad_angle = i_gradient_geom.y;
    v_grad_radial = i_gradient_geom.zw;
    vec4 grad_box = (i_gradient_box.z > 0.0 && i_gradient_box.w > 0.0) ? i_gradient_box : i_box;
    vec2 grad_center = grad_box.xy + grad_box.zw * 0.5;
    v_grad_local_pos = screen_pos - grad_center;
    v_grad_half_size = grad_box.zw * 0.5;
    v_border_color = i_border_color;
    v_shadow_color = i_shadow_color;
    v_shadow_offset = i_shadow_geom.xy;
    v_shadow_blur = i_shadow_geom.z;
    v_corner_radii = i_corner_radii;
    v_inner_highlight = i_inner_highlight;
}
"#;

const SDF_FRAGMENT_SHADER: &str = r#"#version 300 es
precision highp float;

in vec2 v_local_pos;
in vec2 v_screen_pos;
in vec4 v_clip_rect;
in vec2 v_box_half_size;
in float v_border_radius;
in vec4 v_bg_color;
in vec4 v_bg_color_to;
in float v_has_gradient;
in float v_grad_angle;
in vec2 v_grad_radial;
in vec2 v_grad_local_pos;
in vec2 v_grad_half_size;
in vec4 v_border_color;
in float v_border_width;
in vec4 v_shadow_color;
in vec2 v_shadow_offset;
in float v_shadow_blur;
in float v_alpha_factor;
in vec4 v_corner_radii;
in vec4 v_inner_highlight;

out vec4 frag_color;

float sd_round_box(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// Raio do canto do quadrante de p (y cresce para baixo): radii = (tl, tr, br, bl)
float corner_radius(vec2 p, vec4 radii, vec2 half_size) {
    float r = (p.x < 0.0) ? ((p.y < 0.0) ? radii.x : radii.w) : ((p.y < 0.0) ? radii.y : radii.z);
    return clamp(r, 0.0, min(half_size.x, half_size.y));
}

void main() {
    if (v_clip_rect.z > 0.0 && v_clip_rect.w > 0.0) {
        if (v_screen_pos.x < v_clip_rect.x || v_screen_pos.x > v_clip_rect.x + v_clip_rect.z ||
            v_screen_pos.y < v_clip_rect.y || v_screen_pos.y > v_clip_rect.y + v_clip_rect.w) {
            discard;
        }
    }

    float r = corner_radius(v_local_pos, v_corner_radii, v_box_half_size);
    float d = sd_round_box(v_local_pos, v_box_half_size, r);

    vec4 bg = v_bg_color;
    if (v_has_gradient > 1.5) {
        vec2 grad_size = 2.0 * v_grad_half_size;
        vec2 center_local = (vec2(v_grad_angle, v_grad_radial.x) - vec2(0.5)) * grad_size;
        float radius_px = max(v_grad_radial.y * max(grad_size.x, grad_size.y), 1.0);
        float t = clamp(length(v_grad_local_pos - center_local) / radius_px, 0.0, 1.0);
        bg = mix(v_bg_color, v_bg_color_to, t);
    } else if (v_has_gradient > 0.5) {
        vec2 g_dir = vec2(cos(v_grad_angle), sin(v_grad_angle));
        float span = 2.0 * dot(v_grad_half_size, abs(g_dir));
        float t = (span > 0.0001)
            ? clamp(dot(v_grad_local_pos, g_dir) / span + 0.5, 0.0, 1.0)
            : 0.5;
        bg = mix(v_bg_color, v_bg_color_to, t);
    }

    // Box fill anti-aliasing (smoothstep 1 pixel width) with premultiplied alpha
    float fill_a = clamp(0.5 - d, 0.0, 1.0) * bg.a;
    vec4 col = vec4(bg.rgb * fill_a, fill_a);

    vec2 normal = vec2(0.0, -1.0);
    bool need_normal = (v_border_width > 0.0 && v_border_color.a > 0.0 && d <= 1.0 && d >= -v_border_width - 1.5)
        || (v_inner_highlight.a > 0.001 && d <= 0.5 && d >= -v_border_width - 2.0);
    if (need_normal) {
        // Analytical 2D gradient / surface normal: n = normalize(grad(sd_round_box))
        vec2 q = abs(v_local_pos) - (v_box_half_size - vec2(r));
        vec2 grad;
        if (max(q.x, q.y) > 0.0) {
            grad = sign(v_local_pos) * max(q, vec2(0.0));
        } else {
            grad = (q.x > q.y) ? vec2(sign(v_local_pos.x), 0.0) : vec2(0.0, sign(v_local_pos.y));
        }
        float grad_len = length(grad);
        normal = (grad_len > 0.001) ? (grad / grad_len) : vec2(0.0, -1.0);
    }

    // Top inner specular highlight (1px inside border along upper edge)
    if (v_inner_highlight.a > 0.001 && d <= 0.5 && d >= -v_border_width - 2.0 && normal.y < -0.25) {
        float hl_dist = abs(d + v_border_width + 0.5) - 0.5;
        float hl_band = clamp(0.5 - hl_dist, 0.0, 1.0) * clamp(0.5 - d, 0.0, 1.0);
        float top_hl = smoothstep(0.25, 0.85, -normal.y);
        float hl_a = hl_band * top_hl * v_inner_highlight.a;
        vec4 hl = vec4(v_inner_highlight.rgb * hl_a, hl_a);
        col = hl + col * (1.0 - hl.a);
    }

    // Stroke border with analytical physical micro-bevel & Fresnel lighting
    if (v_border_width > 0.0 && v_border_color.a > 0.0 && d <= 1.0 && d >= -v_border_width - 1.5) {
        float b_dist = abs(d + v_border_width * 0.5) - v_border_width * 0.5;
        float border_a = clamp(0.5 - b_dist, 0.0, 1.0) * v_border_color.a;

        // Directional key light from top: L = (0.0, -1.0)
        // Upper edge (normal.y < 0) catches physical highlight; lower edge receives ambient occlusion
        float light_factor = -normal.y; // 1.0 at top, -1.0 at bottom
        vec3 border_rgb = v_border_color.rgb;
        if (light_factor > 0.0) {
            // Specular Fresnel / Top light highlight (tactile acrylic glass micro-edge)
            float specular = pow(light_factor, 1.8);
            border_rgb = mix(border_rgb, vec3(1.0), specular * 0.35);
        } else {
            // Ambient occlusion attenuation at bottom edge
            border_rgb *= (1.0 + light_factor * 0.22);
        }

        // Inner micro-chamfer bevel reflection when within the inner stroke boundary
        if (d <= 0.0 && d >= -v_border_width - 1.0 && light_factor > 0.2) {
            float inner_bevel = smoothstep(-v_border_width - 1.0, -v_border_width, d) * light_factor * 0.15;
            col.rgb += vec3(inner_bevel * col.a);
        }

        vec4 border = vec4(border_rgb * border_a, border_a);
        col = border + col * (1.0 - border.a);
    }

    // Analytical drop shadow behind the box with premultiplied alpha
    if (v_shadow_blur > 0.0 && v_shadow_color.a > 0.0) {
        vec2 shadow_p = v_local_pos - v_shadow_offset;
        float d_shadow = sd_round_box(shadow_p, v_box_half_size, corner_radius(shadow_p, v_corner_radii, v_box_half_size));
        float sigma = max(v_shadow_blur * 0.5, 0.5);
        float shadow_factor = exp(-max(0.0, d_shadow) / sigma);
        if (d_shadow <= 0.0) {
            shadow_factor = 1.0;
        }
        float shadow_a = shadow_factor * v_shadow_color.a * clamp(d + 1.0, 0.0, 1.0);
        vec4 shadow = vec4(v_shadow_color.rgb * shadow_a, shadow_a);
        col = col + shadow * (1.0 - col.a);
    }

    col *= v_alpha_factor;
    if (col.a <= 0.001) {
        discard;
    }
    frag_color = col;
}
"#;

#[repr(C)]
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct SdfInstance {
    pub rect: [f32; 4],
    pub box_geom: [f32; 4],
    pub radius_border_alpha: [f32; 4],
    pub bg_color: [f32; 4],
    pub border_color: [f32; 4],
    pub shadow_color: [f32; 4],
    pub shadow_geom: [f32; 4],
    pub clip_rect: [f32; 4],
    /// Raio por canto (tl, tr, br, bl); `new` replica o raio uniforme nos quatro
    pub corner_radii: [f32; 4],
    /// Cor final do gradiente linear (usada quando `gradient_geom[0] > 0.5`)
    pub bg_color_to: [f32; 4],
    /// `[mode (0.0=none, 1.0=linear, 2.0=radial), angle_rad_or_cx, cy, radius]`
    pub gradient_geom: [f32; 4],
    /// Caixa de referência `(x, y, w, h)` para mapear o gradiente; `[0.0; 4]` usa `box_geom`
    pub gradient_box: [f32; 4],
    /// Risco specular interno superior (RGBA normalizado; `a == 0` desativa)
    pub inner_highlight: [f32; 4],
}

pub type BoxShadow = ((f32, f32, f32, f32), (f32, f32), f32);

/// Projeção normalizada `t` (0.0..=1.0) do gradiente linear em `angle_deg` (0° = esq→dir,
/// 90° = cima→baixo) para um ponto `local_pos` relativo ao centro de uma caixa de meia-largura
/// `half_size`. Espelha exatamente `SDF_FRAGMENT_SHADER` e `crate::gradient_axis` (SHM).
#[inline]
pub fn gradient_projection_t(local_pos: (f32, f32), half_size: (f32, f32), angle_deg: f32) -> f32 {
    let rad = angle_deg.to_radians();
    let (ux, uy) = (rad.cos(), rad.sin());
    let span = 2.0 * (half_size.0 * ux.abs() + half_size.1 * uy.abs());
    if span <= 1e-4 {
        return 0.5;
    }
    ((local_pos.0 * ux + local_pos.1 * uy) / span + 0.5).clamp(0.0, 1.0)
}

impl SdfInstance {
    #[allow(clippy::too_many_arguments)]
    pub fn new(
        rect: (f32, f32, f32, f32),
        inner_box: (f32, f32, f32, f32),
        border_radius: f32,
        bg_color: (f32, f32, f32, f32),
        border_color: (f32, f32, f32, f32),
        border_width: f32,
        shadow: Option<BoxShadow>,
        alpha_factor: f32,
        clip_rect: Option<[f32; 4]>,
    ) -> Self {
        let (s_col, s_geom) = if let Some((s_c, s_off, s_blur)) = shadow {
            (
                [s_c.0, s_c.1, s_c.2, s_c.3],
                [s_off.0, s_off.1, s_blur, 1.0],
            )
        } else {
            ([0.0; 4], [0.0; 4])
        };

        Self {
            rect: [rect.0, rect.1, rect.2, rect.3],
            box_geom: [inner_box.0, inner_box.1, inner_box.2, inner_box.3],
            radius_border_alpha: [border_radius, border_width, alpha_factor, 0.0],
            bg_color: [bg_color.0, bg_color.1, bg_color.2, bg_color.3],
            border_color: [border_color.0, border_color.1, border_color.2, border_color.3],
            shadow_color: s_col,
            shadow_geom: s_geom,
            clip_rect: clip_rect.unwrap_or([0.0, 0.0, 0.0, 0.0]),
            corner_radii: [border_radius; 4],
            bg_color_to: [0.0; 4],
            gradient_geom: [0.0; 4],
            gradient_box: [0.0; 4],
            inner_highlight: [0.0; 4],
        }
    }

    /// Raios por canto (tl, tr, br, bl), já na escala física; None mantém o raio uniforme
    pub fn with_corners(mut self, corners: Option<[f32; 4]>) -> Self {
        if let Some(c) = corners {
            self.corner_radii = c;
        }
        self
    }

    /// Gradiente linear opcional: `Some((to_color_rgba, angle_deg))` (0° = esquerda→direita,
    /// 90° = cima→baixo); `None` desativa o gradiente e usa apenas `bg_color`.
    pub fn with_gradient(mut self, to_color: Option<((f32, f32, f32, f32), f32)>) -> Self {
        match to_color {
            Some(((r, g, b, a), angle_deg)) => {
                self.bg_color_to = [r, g, b, a];
                self.gradient_geom = [1.0, angle_deg.to_radians(), 0.0, 0.0];
            }
            None => {
                self.bg_color_to = [0.0; 4];
                self.gradient_geom = [0.0; 4];
            }
        }
        self
    }

    /// Gradiente radial: centro normalizado `(cx, cy)` e `radius` relativo à maior dimensão.
    pub fn with_radial_gradient(
        mut self,
        to_color: (f32, f32, f32, f32),
        cx: f32,
        cy: f32,
        radius: f32,
    ) -> Self {
        self.bg_color_to = [to_color.0, to_color.1, to_color.2, to_color.3];
        self.gradient_geom = [2.0, cx, cy, radius];
        self
    }

    /// Brilho specular interno superior de 1 px (vidro físico).
    pub fn with_inner_highlight(mut self, color: Option<(f32, f32, f32, f32)>) -> Self {
        self.inner_highlight = match color {
            Some((r, g, b, a)) => [r, g, b, a],
            None => [0.0; 4],
        };
        self
    }

    /// Caixa de referência `(x, y, w, h)` para o eixo do gradiente (ex.: trilha inteira do
    /// slider); `None` usa o próprio `box_geom` da instância.
    pub fn with_gradient_box(mut self, grad_box: Option<(f32, f32, f32, f32)>) -> Self {
        self.gradient_box = match grad_box {
            Some((x, y, w, h)) => [x, y, w, h],
            None => [0.0; 4],
        };
        self
    }
}

pub struct SdfRectShader {
    gl: Arc<glow::Context>,
    program: glow::NativeProgram,
    vao: glow::NativeVertexArray,
    quad_vbo: glow::NativeBuffer,
    instance_vbo: glow::NativeBuffer,
    pub instance_vbo_capacity: std::cell::Cell<usize>,
    loc_resolution: glow::UniformLocation,
}

impl SdfRectShader {
    /// Creates a new SDF rounded rect rendering shader pipeline with hardware instancing support.
    ///
    /// # Safety
    ///
    /// - The caller must ensure that an active OpenGL ES context associated with `gl` is current on the calling thread.
    /// - `gl` commands must remain valid throughout execution.
    pub unsafe fn new(gl: Arc<glow::Context>) -> Result<Self, Box<dyn std::error::Error>> {
        let program = Self::compile_program(&gl, SDF_VERTEX_SHADER, SDF_FRAGMENT_SHADER)?;
        let loc_resolution = gl.get_uniform_location(program, "u_resolution").ok_or("u_resolution")?;

        let vao = gl.create_vertex_array()?;
        let quad_vbo = gl.create_buffer()?;
        let instance_vbo = gl.create_buffer()?;

        gl.bind_vertex_array(Some(vao));

        // 1. Static unit quad [-1, -1] to [1, 1]
        gl.bind_buffer(glow::ARRAY_BUFFER, Some(quad_vbo));
        let unit_quad: [f32; 12] = [
            -1.0, -1.0,
             1.0, -1.0,
            -1.0,  1.0,
            -1.0,  1.0,
             1.0, -1.0,
              1.0,  1.0,
        ];
        gl.buffer_data_u8_slice(glow::ARRAY_BUFFER, bytemuck_slice(&unit_quad), glow::STATIC_DRAW);
        gl.enable_vertex_attrib_array(0);
        gl.vertex_attrib_pointer_f32(0, 2, glow::FLOAT, false, 2 * 4, 0);

        // 2. Instanced attributes buffer
        gl.bind_buffer(glow::ARRAY_BUFFER, Some(instance_vbo));
        let stride = std::mem::size_of::<SdfInstance>() as i32;

        for (loc, offset_floats) in [
            (1, 0),
            (2, 4),
            (3, 8),
            (4, 12),
            (5, 16),
            (6, 20),
            (7, 24),
            (8, 28),
            (9, 32),
            (10, 36),
            (11, 40),
            (12, 44),
            (13, 48),
        ] {
            gl.enable_vertex_attrib_array(loc);
            gl.vertex_attrib_pointer_f32(loc, 4, glow::FLOAT, false, stride, offset_floats * 4);
            gl.vertex_attrib_divisor(loc, 1);
        }

        gl.bind_vertex_array(None);
        gl.bind_buffer(glow::ARRAY_BUFFER, None);

        Ok(Self {
            gl,
            program,
            vao,
            quad_vbo,
            instance_vbo,
            instance_vbo_capacity: std::cell::Cell::new(0),
            loc_resolution,
        })
    }

    /// Dispatches an entire batch of SDF rounded boxes in a single instanced draw call.
    ///
    /// # Safety
    ///
    /// - Context must be active.
    pub unsafe fn draw_batch(&self, resolution: (f32, f32), instances: &[SdfInstance]) {
        if instances.is_empty() {
            return;
        }

        self.gl.use_program(Some(self.program));
        self.gl.bind_vertex_array(Some(self.vao));
        self.gl.blend_func(glow::ONE, glow::ONE_MINUS_SRC_ALPHA);
        self.gl.uniform_2_f32(Some(&self.loc_resolution), resolution.0, resolution.1);

        self.gl.bind_buffer(glow::ARRAY_BUFFER, Some(self.instance_vbo));
        let needed_bytes = std::mem::size_of_val(instances);
        let slice = std::slice::from_raw_parts(
            instances.as_ptr() as *const u8,
            needed_bytes,
        );
        let cur_cap = self.instance_vbo_capacity.get();
        if needed_bytes <= cur_cap {
            self.gl.buffer_sub_data_u8_slice(glow::ARRAY_BUFFER, 0, slice);
        } else {
            let new_cap = needed_bytes.next_power_of_two().max(1024);
            self.gl.buffer_data_size(glow::ARRAY_BUFFER, new_cap as i32, glow::DYNAMIC_DRAW);
            self.gl.buffer_sub_data_u8_slice(glow::ARRAY_BUFFER, 0, slice);
            self.instance_vbo_capacity.set(new_cap);
        }

        self.gl.draw_arrays_instanced(glow::TRIANGLES, 0, 6, instances.len() as i32);

        self.gl.bind_buffer(glow::ARRAY_BUFFER, None);
        self.gl.bind_vertex_array(None);
        self.gl.use_program(None);

        // Restore standard straight alpha blend mode used across other rendering passes
        self.gl.blend_func_separate(
            glow::SRC_ALPHA,
            glow::ONE_MINUS_SRC_ALPHA,
            glow::ONE,
            glow::ONE_MINUS_SRC_ALPHA,
        );
    }

    /// Convenience draw call for a single rounded rectangle box.
    #[allow(clippy::too_many_arguments)]
    ///
    /// # Safety
    /// Exige o contexto GL (EGL/GLES 3.0) desta instância corrente na thread chamadora; os handles
    /// GL recebidos devem pertencer a esse contexto e continuar vivos durante a chamada.
    pub unsafe fn draw(
        &self,
        resolution: (f32, f32),
        rect: (f32, f32, f32, f32),
        inner_box: (f32, f32, f32, f32),
        border_radius: f32,
        bg_color: (f32, f32, f32, f32),
        border_color: (f32, f32, f32, f32),
        border_width: f32,
        shadow: Option<BoxShadow>,
        alpha_factor: f32,
    ) {
        let inst = SdfInstance::new(
            rect,
            inner_box,
            border_radius,
            bg_color,
            border_color,
            border_width,
            shadow,
            alpha_factor,
            None,
        );

        self.draw_batch(resolution, &[inst]);
    }

    /// Compiles and links an OpenGL shader program from vertex and fragment GLSL source.
    ///
    /// # Safety
    /// Exige o contexto GL (EGL/GLES 3.0) desta instância corrente na thread chamadora; os handles
    /// GL recebidos devem pertencer a esse contexto e continuar vivos durante a chamada.
    pub unsafe fn compile_program(
        gl: &glow::Context,
        vs_src: &str,
        fs_src: &str,
    ) -> Result<glow::NativeProgram, Box<dyn std::error::Error>> {
        let vs = gl.create_shader(glow::VERTEX_SHADER)?;
        gl.shader_source(vs, vs_src);
        gl.compile_shader(vs);
        if !gl.get_shader_compile_status(vs) {
            let info = gl.get_shader_info_log(vs);
            return Err(format!("Vertex shader compile error: {}", info).into());
        }

        let fs = gl.create_shader(glow::FRAGMENT_SHADER)?;
        gl.shader_source(fs, fs_src);
        gl.compile_shader(fs);
        if !gl.get_shader_compile_status(fs) {
            let info = gl.get_shader_info_log(fs);
            return Err(format!("Fragment shader compile error: {}", info).into());
        }

        let program = gl.create_program()?;
        gl.attach_shader(program, vs);
        gl.attach_shader(program, fs);
        gl.link_program(program);

        gl.delete_shader(vs);
        gl.delete_shader(fs);

        if !gl.get_program_link_status(program) {
            let info = gl.get_program_info_log(program);
            return Err(format!("Program link error: {}", info).into());
        }

        Ok(program)
    }
}

impl Drop for SdfRectShader {
    fn drop(&mut self) {
        unsafe {
            self.gl.delete_program(self.program);
            self.gl.delete_vertex_array(self.vao);
            self.gl.delete_buffer(self.quad_vbo);
            self.gl.delete_buffer(self.instance_vbo);
        }
    }
}

fn bytemuck_slice(slice: &[f32]) -> &[u8] {
    unsafe {
        std::slice::from_raw_parts(
            slice.as_ptr() as *const u8,
            std::mem::size_of_val(slice),
        )
    }
}
