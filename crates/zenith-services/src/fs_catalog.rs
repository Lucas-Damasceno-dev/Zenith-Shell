//! Catálogo nativo em Rust para listagem de wallpapers, arquivos recentes (XBEL),
//! projetos Git e contagem da lixeira — elimina spawns de `python3 -c` nos overlays.

use std::collections::HashSet;
use std::fs;
use std::path::{Path, PathBuf};
use std::time::UNIX_EPOCH;

use serde::{Deserialize, Serialize};

const IMG_EXTS: &[&str] = &["jpg", "jpeg", "png", "webp", "bmp"];
const VID_EXTS: &[&str] = &["gif", "mp4", "webm", "mkv"];

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct WallpaperCatalogItem {
    pub path: String,
    pub thumb: String,
    pub title: String,
    pub name: String,
    pub favorite: bool,
    pub category: String,
    pub current: bool,
    pub is_video: bool,
    pub size: u64,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct WallpaperCatalog {
    pub current: String,
    pub count: usize,
    pub items: Vec<WallpaperCatalogItem>,
}

fn home_dir() -> PathBuf {
    std::env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/tmp"))
}

fn expand_tilde(raw: &str) -> PathBuf {
    if let Some(rest) = raw.strip_prefix("~/") {
        home_dir().join(rest)
    } else if raw == "~" {
        home_dir()
    } else {
        PathBuf::from(raw)
    }
}

fn mtime_secs(path: &Path) -> u64 {
    fs::metadata(path)
        .and_then(|m| m.modified())
        .ok()
        .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

fn clean_title(stem: &str) -> String {
    stem.replace(['_', '-'], " ").trim().to_string()
}

/// Varre o diretório de wallpapers e retorna catálogo ordenado por modificação mais recente.
pub fn scan_wallpapers(custom_dir: Option<&str>, limit: usize) -> WallpaperCatalog {
    let home = home_dir();
    let wp_dir = custom_dir
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(expand_tilde)
        .unwrap_or_else(|| home.join(".local/share/wallpapers"));

    let cache_dir = std::env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join(".cache"))
        .join("wallpaper");
    let current = fs::read_to_string(cache_dir.join("current"))
        .ok()
        .map(|s| s.trim().to_string())
        .unwrap_or_default();
    let thumbs_dir = cache_dir.join("thumbs");

    let mut raw_entries: Vec<(u64, WallpaperCatalogItem)> = Vec::new();
    let mut stack = vec![wp_dir.clone()];

    while let Some(dir) = stack.pop() {
        let Ok(rd) = fs::read_dir(&dir) else { continue };
        for entry in rd.flatten() {
            let path = entry.path();
            let fname = entry.file_name().to_string_lossy().to_string();
            if fname.starts_with('.') {
                continue;
            }
            let Ok(ft) = entry.file_type() else { continue };
            if ft.is_dir() {
                stack.push(path);
                continue;
            }
            if !ft.is_file() && !ft.is_symlink() {
                continue;
            }
            let ext = path
                .extension()
                .and_then(|e| e.to_str())
                .map(|e| e.to_ascii_lowercase())
                .unwrap_or_default();
            let is_img = IMG_EXTS.contains(&ext.as_str());
            let is_vid = VID_EXTS.contains(&ext.as_str());
            if !is_img && !is_vid {
                continue;
            }

            let meta = fs::metadata(&path).ok();
            let mtime = meta
                .as_ref()
                .and_then(|m| m.modified().ok())
                .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                .map(|d| d.as_secs())
                .unwrap_or(0);
            let size = meta.as_ref().map(|m| m.len()).unwrap_or(0);
            let path_str = path.to_string_lossy().to_string();
            let rel_lower = path
                .strip_prefix(&wp_dir)
                .unwrap_or(&path)
                .to_string_lossy()
                .to_ascii_lowercase();
            let favorite = rel_lower.contains("fav");
            let category = if is_vid {
                "live"
            } else if rel_lower.contains("bing") {
                "bing"
            } else if rel_lower.contains("anime") {
                "anime"
            } else {
                "general"
            }
            .to_string();

            let stem = path
                .file_stem()
                .and_then(|s| s.to_str())
                .unwrap_or(&fname);
            let thumb_candidate = thumbs_dir.join(format!("{fname}.png"));
            let thumb = if thumb_candidate.is_file() {
                thumb_candidate.to_string_lossy().to_string()
            } else {
                path_str.clone()
            };

            raw_entries.push((
                mtime,
                WallpaperCatalogItem {
                    current: !current.is_empty() && path_str == current,
                    path: path_str,
                    thumb,
                    title: clean_title(stem),
                    name: fname,
                    favorite,
                    category,
                    is_video: is_vid,
                    size,
                },
            ));
        }
    }

    raw_entries.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.name.cmp(&b.1.name)));
    let total = raw_entries.len();
    let max_items = if limit == 0 { total } else { limit.min(total) };
    let items = raw_entries.into_iter().take(max_items).map(|(_, item)| item).collect();

    WallpaperCatalog {
        current,
        count: total,
        items,
    }
}

/// Decodifica sequências `%XX` de URLs `file:///...` do XBEL.
pub fn percent_decode(input: &str) -> String {
    let bytes = input.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let (Some(hi), Some(lo)) = (
                (bytes[i + 1] as char).to_digit(16),
                (bytes[i + 2] as char).to_digit(16),
            ) {
                out.push(((hi << 4) | lo) as u8);
                i += 3;
                continue;
            }
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

fn extract_xml_attr<'a>(tag: &'a str, attr: &str) -> Option<&'a str> {
    let pat = format!("{attr}=\"");
    let start = tag.find(&pat)? + pat.len();
    let end = tag[start..].find('"')? + start;
    Some(&tag[start..end])
}

/// Lê `~/.local/share/recently-used.xbel` (com fallback para `~/Downloads`) sem Python.
pub fn recent_files(query: &str, limit: usize) -> Vec<String> {
    let home = home_dir();
    let xbel_path = home.join(".local/share/recently-used.xbel");
    let q = query.trim().to_ascii_lowercase();
    let cap = limit.max(1);
    let mut scored: Vec<(String, String)> = Vec::new();

    if let Ok(xml) = fs::read_to_string(&xbel_path) {
        for chunk in xml.split("<bookmark ") {
            let Some(end) = chunk.find('>') else { continue };
            let tag = &chunk[..end];
            let Some(href) = extract_xml_attr(tag, "href") else { continue };
            let Some(raw_path) = href.strip_prefix("file://") else { continue };
            let decoded = percent_decode(raw_path);
            let p = Path::new(&decoded);
            if !p.exists() {
                continue;
            }
            if !q.is_empty() {
                let base = p
                    .file_name()
                    .and_then(|n| n.to_str())
                    .unwrap_or("")
                    .to_ascii_lowercase();
                if !base.contains(&q) {
                    continue;
                }
            }
            let visited = extract_xml_attr(tag, "visited")
                .or_else(|| extract_xml_attr(tag, "modified"))
                .unwrap_or("")
                .to_string();
            scored.push((visited, decoded));
        }
        scored.sort_by(|a, b| b.0.cmp(&a.0));
    }

    if scored.is_empty() && q.is_empty() {
        let dl = home.join("Downloads");
        if let Ok(rd) = fs::read_dir(&dl) {
            let mut by_mtime: Vec<(u64, String)> = rd
                .flatten()
                .map(|e| e.path())
                .filter(|p| p.exists())
                .map(|p| (mtime_secs(&p), p.to_string_lossy().to_string()))
                .collect();
            by_mtime.sort_by_key(|b| std::cmp::Reverse(b.0));
            return by_mtime.into_iter().take(cap).map(|(_, p)| p).collect();
        }
    }

    let mut seen = HashSet::new();
    scored
        .into_iter()
        .filter_map(|(_, p)| if seen.insert(p.clone()) { Some(p) } else { None })
        .take(cap)
        .collect()
}

/// Descobre repositórios Git recentes em `~/Documents`, `/etc/nixos` e worktrees locais (profundidade <= 4).
pub fn recent_projects(query: &str, limit: usize) -> Vec<String> {
    let home = home_dir();
    let roots = [
        home.join("Documents"),
        PathBuf::from("/etc/nixos"),
        home.join(".local/state/agy-delegate/worktrees"),
    ];
    let q = query.trim().to_ascii_lowercase();
    let cap = limit.max(1);
    let mut seen = HashSet::new();
    let mut projs: Vec<(u64, String)> = Vec::new();

    for root in roots {
        if !root.is_dir() {
            continue;
        }
        let mut stack: Vec<(PathBuf, usize)> = vec![(root, 0)];
        while let Some((dir, depth)) = stack.pop() {
            if dir.join(".git").exists() {
                let s = dir.to_string_lossy().to_string();
                if seen.insert(s.clone()) && (q.is_empty() || s.to_ascii_lowercase().contains(&q)) {
                    projs.push((mtime_secs(&dir), s));
                }
                continue;
            }
            if depth >= 4 {
                continue;
            }
            let Ok(rd) = fs::read_dir(&dir) else { continue };
            for entry in rd.flatten() {
                let Ok(ft) = entry.file_type() else { continue };
                if !ft.is_dir() {
                    continue;
                }
                let name = entry.file_name();
                let name_str = name.to_string_lossy();
                if name_str.starts_with('.') || name_str == "node_modules" || name_str == "target" {
                    continue;
                }
                stack.push((entry.path(), depth + 1));
            }
        }
    }

    projs.sort_by_key(|b| std::cmp::Reverse(b.0));
    projs.into_iter().take(cap).map(|(_, p)| p).collect()
}

/// Conta entradas diretas em `~/.local/share/Trash/files` sem invocar `gio`.
pub fn trash_count() -> usize {
    let data_home = std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| home_dir().join(".local/share"));
    fs::read_dir(data_home.join("Trash/files"))
        .map(|rd| rd.flatten().count())
        .unwrap_or(0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_percent_decode_utf8_paths() {
        assert_eq!(
            percent_decode("/home/user/Papel%20de%20Parede/C%C3%A9u.png"),
            "/home/user/Papel de Parede/Céu.png"
        );
    }

    #[test]
    fn test_scan_wallpapers_counts_and_categorizes() {
        let dir = std::env::temp_dir().join(format!("zenith_wp_test_{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(dir.join("favorites")).unwrap();
        fs::create_dir_all(dir.join("anime")).unwrap();
        fs::write(dir.join("favorites/sunset_glow.png"), b"png").unwrap();
        fs::write(dir.join("anime/cyber.webp"), b"webp").unwrap();
        fs::write(dir.join("loop.mp4"), b"mp4").unwrap();
        fs::write(dir.join("notes.txt"), b"ignore").unwrap();

        let cat = scan_wallpapers(dir.to_str(), 10);
        let _ = fs::remove_dir_all(&dir);

        assert_eq!(cat.count, 3);
        assert_eq!(cat.items.len(), 3);
        assert!(cat.items.iter().any(|i| i.favorite && i.title == "sunset glow"));
        assert!(cat.items.iter().any(|i| i.category == "anime"));
        assert!(cat.items.iter().any(|i| i.is_video && i.category == "live"));
    }
}
