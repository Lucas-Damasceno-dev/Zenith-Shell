//! Zenith Services - Native raster (PNG) and vector (SVG) image decoding with caching.

use std::collections::HashMap;
use std::fs::File;
use std::io::BufReader;
use std::path::Path;
use std::sync::{Arc, OnceLock, RwLock};
use std::time::Instant;

use crate::SystemService;

/// Decoded RGBA image data buffer ready for blitting.
#[derive(Debug, Clone)]
pub struct DecodedImage {
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
}

type ImageCache = Arc<RwLock<HashMap<String, (DecodedImage, Instant)>>>;
static IMAGE_CACHE: OnceLock<ImageCache> = OnceLock::new();

/// Limites do cache de imagens decodificadas: quantidade E bytes (antes só quantidade: 128 capturas
/// de tela em resolução cheia = ~1 GB; o Clipboard sozinho somava +68 MB ao RSS).
const IMAGE_CACHE_MAX_ENTRIES: usize = 96;
const IMAGE_CACHE_MAX_BYTES: usize = 16 * 1024 * 1024;

#[inline]
fn fnv1a_64(bytes: &[u8]) -> u64 {
    let mut hash: u64 = 0xcbf2_9ce4_8422_2325;
    for &b in bytes {
        hash ^= b as u64;
        hash = hash.wrapping_mul(0x0100_0000_01b3);
    }
    hash
}

pub struct ImageService;

impl ImageService {
    /// Invalidate in-memory image cache.
    pub fn invalidate_cache() {
        if let Some(cache) = IMAGE_CACHE.get() {
            if let Ok(mut guard) = cache.write() {
                guard.clear();
            }
        }
    }

    fn cache_key(src: &str, target_width: Option<u32>, target_height: Option<u32>) -> String {
        if src.trim_start().starts_with("<svg") {
            let hash = fnv1a_64(src.as_bytes());
            format!("svg:{hash:016x}:{}:{target_width:?}:{target_height:?}", src.len())
        } else {
            format!("{src}_{target_width:?}_{target_height:?}")
        }
    }

    /// Load or retrieve cached RGBA image from disk path or inline SVG data.
    pub fn load_image(src: &str, target_width: Option<u32>, target_height: Option<u32>) -> Result<DecodedImage, Box<dyn std::error::Error>> {
        let cache = IMAGE_CACHE.get_or_init(|| Arc::new(RwLock::new(HashMap::new())));
        let key = Self::cache_key(src, target_width, target_height);

        if let Ok(mut guard) = cache.write() {
            if let Some((img, last_used)) = guard.get_mut(&key) {
                *last_used = Instant::now(); // LRU por acesso, não por inserção
                return Ok(img.clone());
            }
        }

        let decoded = if src.trim_start().starts_with("<svg") {
            // Inline SVG
            let w = target_width.unwrap_or(32);
            let h = target_height.unwrap_or(32);
            let rgba = SystemService::render_svg(src, w, h)?;
            DecodedImage { width: w, height: h, rgba }
        } else if src.ends_with(".svg") {
            // SVG file
            let p = Path::new(src);
            let w = target_width.unwrap_or(32);
            let h = target_height.unwrap_or(32);
            let rgba = SystemService::render_svg_file(p, w, h)?;
            DecodedImage { width: w, height: h, rgba }
        } else if src.ends_with(".png") || Path::new(src).exists() {
            // PNG or raster file: reduzido ao tamanho da caixa (o renderer já estica para ela)
            Self::fit_to_target(Self::decode_png_file(Path::new(src))?, target_width, target_height)
        } else if let Some(icon_path) = crate::icon::XdgIconResolver::resolve(src, target_width.unwrap_or(32)) {
            let path_str = icon_path.to_string_lossy();
            if path_str.ends_with(".svg") {
                let w = target_width.unwrap_or(32);
                let h = target_height.unwrap_or(32);
                let rgba = SystemService::render_svg_file(&icon_path, w, h)?;
                DecodedImage { width: w, height: h, rgba }
            } else {
                Self::fit_to_target(Self::decode_png_file(&icon_path)?, target_width, target_height)
            }
        } else {
            return Err(format!("Unsupported or non-existent image source: {}", src).into());
        };

        if let Ok(mut guard) = cache.write() {
            guard.insert(key, (decoded.clone(), Instant::now()));
            Self::evict_to_budget(&mut guard, IMAGE_CACHE_MAX_ENTRIES, IMAGE_CACHE_MAX_BYTES);
        }

        Ok(decoded)
    }

    /// Remove as entradas de acesso mais antigo até caber em `max_entries` e `max_bytes`
    /// (a mais recente sempre fica, mesmo sozinha acima do orçamento).
    fn evict_to_budget(cache: &mut HashMap<String, (DecodedImage, Instant)>, max_entries: usize, max_bytes: usize) {
        let mut bytes: usize = cache.values().map(|(img, _)| img.rgba.len()).sum();
        while cache.len() > 1 && (cache.len() > max_entries || bytes > max_bytes) {
            let Some(oldest) = cache.iter().min_by_key(|(_, (_, t))| *t).map(|(k, _)| k.clone()) else { break };
            if let Some((img, _)) = cache.remove(&oldest) {
                bytes -= img.rgba.len();
            }
        }
    }

    /// Reduz (nunca amplia) para `target_w×target_h` com média por área — o renderer desenha a
    /// imagem esticada para a caixa, então o resultado visual é o mesmo com uma fração da memória
    /// (captura 1920×1080 numa miniatura de 120×68: 8,3 MB → 32 KB) e sem o serrilhado do bilinear.
    pub fn fit_to_target(img: DecodedImage, target_w: Option<u32>, target_h: Option<u32>) -> DecodedImage {
        let (Some(tw), Some(th)) = (target_w, target_h) else { return img };
        let (sw, sh) = (img.width, img.height);
        if tw == 0 || th == 0 || (tw >= sw && th >= sh) || img.rgba.len() < (sw * sh * 4) as usize {
            return img;
        }
        let (tw, th) = (tw.min(sw), th.min(sh));
        let mut out = vec![0u8; (tw * th * 4) as usize];
        for ty in 0..th {
            let y0 = (ty as u64 * sh as u64 / th as u64) as u32;
            let y1 = (((ty + 1) as u64 * sh as u64).div_ceil(th as u64) as u32).clamp(y0 + 1, sh);
            for tx in 0..tw {
                let x0 = (tx as u64 * sw as u64 / tw as u64) as u32;
                let x1 = (((tx + 1) as u64 * sw as u64).div_ceil(tw as u64) as u32).clamp(x0 + 1, sw);
                let mut acc = [0u64; 4];
                for y in y0..y1 {
                    let row = (y * sw * 4) as usize;
                    for x in x0..x1 {
                        let i = row + (x * 4) as usize;
                        // cor ponderada pelo alfa: bordas transparentes não escurecem
                        let a = img.rgba[i + 3] as u64;
                        acc[0] += img.rgba[i] as u64 * a;
                        acc[1] += img.rgba[i + 1] as u64 * a;
                        acc[2] += img.rgba[i + 2] as u64 * a;
                        acc[3] += a;
                    }
                }
                let n = ((y1 - y0) * (x1 - x0)) as u64;
                let o = ((ty * tw + tx) * 4) as usize;
                for c in 0..3 {
                    // totalmente transparente (alfa 0): cor 0
                    out[o + c] = acc[c].checked_div(acc[3]).unwrap_or(0).min(255) as u8;
                }
                out[o + 3] = (acc[3] / n).min(255) as u8;
            }
        }
        DecodedImage { width: tw, height: th, rgba: out }
    }

    /// Decode PNG file bytes into RGBA pixel buffer using the native `png` crate.
    pub fn decode_png_file(path: &Path) -> Result<DecodedImage, Box<dyn std::error::Error>> {
        let file = File::open(path)?;
        let reader = BufReader::new(file);
        Self::decode_png_reader(reader)
    }

    /// Decode PNG stream into RGBA pixel buffer.
    pub fn decode_png_reader<R: std::io::BufRead + std::io::Seek>(reader: R) -> Result<DecodedImage, Box<dyn std::error::Error>> {
        let mut decoder = png::Decoder::new(reader);
        // Paleta (comum em ícones) → RGB(A) e 16 bits → 8: antes indexado falhava e 16 bits era lido errado
        decoder.set_transformations(png::Transformations::normalize_to_color8());
        let mut reader = decoder.read_info()?;
        let buf_size = reader.output_buffer_size().unwrap_or((reader.info().width * reader.info().height * 4) as usize);
        let mut buf = vec![0; buf_size];
        let info = reader.next_frame(&mut buf)?;

        let bytes = &buf[..info.buffer_size()];
        let width = info.width;
        let height = info.height;

        let rgba = match info.color_type {
            png::ColorType::Rgba => bytes.to_vec(),
            png::ColorType::Rgb => {
                let mut rgba = Vec::with_capacity((width * height * 4) as usize);
                for chunk in bytes.chunks_exact(3) {
                    rgba.extend_from_slice(&[chunk[0], chunk[1], chunk[2], 255]);
                }
                rgba
            }
            png::ColorType::Grayscale => {
                let mut rgba = Vec::with_capacity((width * height * 4) as usize);
                for &gray in bytes {
                    rgba.extend_from_slice(&[gray, gray, gray, 255]);
                }
                rgba
            }
            png::ColorType::GrayscaleAlpha => {
                let mut rgba = Vec::with_capacity((width * height * 4) as usize);
                for chunk in bytes.chunks_exact(2) {
                    rgba.extend_from_slice(&[chunk[0], chunk[0], chunk[0], chunk[1]]);
                }
                rgba
            }
            png::ColorType::Indexed => {
                // Inalcançável com normalize_to_color8 (paleta já expandida)
                return Err("Indexed PNG colors not expanded".into());
            }
        };

        Ok(DecodedImage { width, height, rgba })
    }

    /// Extrai uma cor de destaque vibrante (`#rrggbb`) de uma imagem local (PNG/SVG ou `file://`)
    /// sem invocar Python/ImageMagick externos.
    pub fn dominant_color_hex(src: &str) -> Option<String> {
        let clean = src.strip_prefix("file://").unwrap_or(src).trim();
        if clean.is_empty() || clean.starts_with("http://") || clean.starts_with("https://") {
            return None;
        }
        let decoded = Self::load_image(clean, Some(24), Some(24)).ok()?;
        Self::dominant_color_from_rgba(&decoded.rgba)
    }

    /// Calcula a cor dominante com ponderação por saturação e luminância equilibrada para UI.
    pub fn dominant_color_from_rgba(rgba: &[u8]) -> Option<String> {
        if rgba.len() < 4 {
            return None;
        }
        let mut sum_r = 0.0f64;
        let mut sum_g = 0.0f64;
        let mut sum_b = 0.0f64;
        let mut total_w = 0.0f64;

        for px in rgba.chunks_exact(4) {
            let a = px[3] as f64 / 255.0;
            if a < 0.2 {
                continue;
            }
            let (r, g, b) = (px[0] as f64, px[1] as f64, px[2] as f64);
            let max_c = r.max(g).max(b);
            let min_c = r.min(g).min(b);
            let chroma = (max_c - min_c) / 255.0;
            // Prioriza pixels cromáticos sobre cinzas/pretos de fundo de capa
            let w = a * (0.15 + chroma * 2.5);
            sum_r += r * w;
            sum_g += g * w;
            sum_b += b * w;
            total_w += w;
        }

        if total_w <= 0.0 {
            return None;
        }

        let mut r = (sum_r / total_w) / 255.0;
        let mut g = (sum_g / total_w) / 255.0;
        let mut b = (sum_b / total_w) / 255.0;
        // Garante legibilidade mínima sobre superfícies escuras
        let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        if lum < 0.35 && lum > 0.001 {
            let boost = (0.42 / lum).min(2.2);
            r = (r * boost).min(1.0);
            g = (g * boost).min(1.0);
            b = (b * boost).min(1.0);
        }
        Some(format!(
            "#{:02x}{:02x}{:02x}",
            (r * 255.0).round() as u8,
            (g * 255.0).round() as u8,
            (b * 255.0).round() as u8
        ))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_svg_image_decode() {
        let svg = r#"<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><rect width="16" height="16" fill="blue"/></svg>"#;
        let img = ImageService::load_image(svg, Some(16), Some(16)).expect("Failed to load SVG");
        assert_eq!(img.width, 16);
        assert_eq!(img.height, 16);
        assert_eq!(img.rgba.len(), 16 * 16 * 4);
    }

    fn solid(w: u32, h: u32, px: [u8; 4]) -> DecodedImage {
        DecodedImage { width: w, height: h, rgba: px.iter().copied().cycle().take((w * h * 4) as usize).collect() }
    }

    #[test]
    fn test_fit_to_target_downscales_only() {
        // Captura de tela numa miniatura: 1920×1080 → 120×68 (8,3 MB → 32 KB)
        let big = ImageService::fit_to_target(solid(1920, 1080, [10, 20, 30, 255]), Some(120), Some(68));
        assert_eq!((big.width, big.height, big.rgba.len()), (120, 68, 120 * 68 * 4));
        assert_eq!(&big.rgba[..4], &[10, 20, 30, 255]);
        // Nunca amplia; sem alvo, intacta
        let small = ImageService::fit_to_target(solid(16, 16, [1, 2, 3, 255]), Some(64), Some(64));
        assert_eq!((small.width, small.height), (16, 16));
        let same = ImageService::fit_to_target(solid(40, 40, [0; 4]), None, Some(8));
        assert_eq!(same.width, 40);
    }

    #[test]
    fn test_fit_to_target_alpha_weighted_average() {
        // Metade opaca vermelha + metade transparente preta → 1 px vermelho com alfa 50%
        let mut img = solid(2, 1, [255, 0, 0, 255]);
        img.rgba[4..8].copy_from_slice(&[0, 0, 0, 0]);
        let out = ImageService::fit_to_target(img, Some(1), Some(1));
        assert_eq!(out.rgba, vec![255, 0, 0, 127]);
    }

    #[test]
    fn test_evict_to_budget_bounds_bytes_and_count() {
        let mut cache = HashMap::new();
        let t0 = Instant::now();
        for i in 0..5u64 {
            cache.insert(format!("img{i}"), (solid(512, 512, [0; 4]), t0 + std::time::Duration::from_millis(i)));
        }
        // 5 × 1 MB num orçamento de 2,5 MB: ficam as 2 mais recentes
        ImageService::evict_to_budget(&mut cache, 128, 2_600_000);
        let mut keys: Vec<_> = cache.keys().cloned().collect();
        keys.sort();
        assert_eq!(keys, vec!["img3", "img4"]);
        ImageService::evict_to_budget(&mut cache, 1, usize::MAX);
        assert_eq!(cache.keys().collect::<Vec<_>>(), vec!["img4"]);
    }

    #[test]
    fn test_svg_cache_key_is_compact_and_deterministic() {
        let svg_a = r#"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M12 2L2 22h20L12 2z" fill="none" stroke="currentColor" stroke-width="2"/></svg>"#;
        let svg_b = r#"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M12 2L2 22h20L12 2z" fill="none" stroke="currentColor" stroke-width="3"/></svg>"#;

        let ka1 = ImageService::cache_key(svg_a, Some(24), Some(24));
        let ka2 = ImageService::cache_key(svg_a, Some(24), Some(24));
        let kb = ImageService::cache_key(svg_b, Some(24), Some(24));
        let k_dims = ImageService::cache_key(svg_a, Some(32), Some(24));

        assert_eq!(ka1, ka2);
        assert_ne!(ka1, kb);
        assert_ne!(ka1, k_dims);
        assert!(ka1.starts_with("svg:"));
        assert!(ka1.len() < 64, "compact SVG key should stay < 64 bytes, got {} ({ka1})", ka1.len());
    }

    #[test]
    fn test_image_cache_lru_eviction() {
        // Fill cache past IMAGE_CACHE_MAX_ENTRIES (96) and ensure it evicts without crashing or clearing everything
        for i in 0..140 {
            let svg = format!(r#"<svg xmlns="http://www.w3.org/2000/svg" width="{}" height="8"><rect width="4" height="8" fill="red"/></svg>"#, i + 1);
            let _ = ImageService::load_image(&svg, Some(8), Some(8));
        }
        if let Some(cache_arc) = IMAGE_CACHE.get() {
            let cache = cache_arc.read().unwrap();
            assert!(cache.len() <= IMAGE_CACHE_MAX_ENTRIES);
            assert!(cache.len() > 80);
        }
    }
}
