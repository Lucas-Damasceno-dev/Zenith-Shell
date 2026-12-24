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
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home_dir().join(".local/share"));
    fs::read_dir(data_home.join("Trash/files"))
        .map(|rd| rd.flatten().count())
        .unwrap_or(0)
}

/// Remove recursivamente o conteúdo de `trash_root/files` e `trash_root/info`, preservando ambos os diretórios.
/// Retorna a quantidade de itens removidos diretamente em `files/`.
pub fn empty_trash_at(trash_root: &Path) -> Result<usize, String> {
    if !trash_root.exists() {
        return Ok(0);
    }

    let mut removed_files = 0usize;
    for (subdir_name, count_entries) in [("files", true), ("info", false)] {
        let subdir = trash_root.join(subdir_name);
        if !subdir.is_dir() {
            continue;
        }
        let entries = fs::read_dir(&subdir)
            .map_err(|e| format!("Failed to read {}: {e}", subdir.display()))?;
        for entry in entries {
            let entry = entry
                .map_err(|e| format!("Failed to read entry in {}: {e}", subdir.display()))?;
            let path = entry.path();
            let ft = entry
                .file_type()
                .map_err(|e| format!("Failed to inspect {}: {e}", path.display()))?;
            // `DirEntry::file_type()` não segue symlinks: evita apagar alvos fora da lixeira.
            if ft.is_dir() {
                fs::remove_dir_all(&path)
                    .map_err(|e| format!("Failed to remove directory {}: {e}", path.display()))?;
            } else {
                fs::remove_file(&path)
                    .map_err(|e| format!("Failed to remove file {}: {e}", path.display()))?;
            }
            if count_entries {
                removed_files += 1;
            }
        }
    }

    Ok(removed_files)
}

/// Esvazia a lixeira freedesktop (`$XDG_DATA_HOME/Trash` ou `~/.local/share/Trash`) sem invocar `gio`.
pub fn empty_trash() -> Result<usize, String> {
    let data_home = std::env::var_os("XDG_DATA_HOME")
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home_dir().join(".local/share"));
    empty_trash_at(&data_home.join("Trash"))
}

const MAX_CALENDAR_EVENTS: usize = 100;

/// Evento de calendário lido dos arquivos JSON locais de estado.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CalendarEvent {
    pub title: String,
    pub date: String,
    pub hour: Option<String>,
}

fn normalize_calendar_event(mut ev: CalendarEvent) -> Option<CalendarEvent> {
    ev.title = ev.title.trim().to_string();
    ev.date = ev.date.trim().to_string();
    if ev.title.is_empty() || ev.date.is_empty() {
        return None;
    }
    ev.hour = ev.hour.map(|h| h.trim().to_string()).filter(|h| !h.is_empty());
    Some(ev)
}

/// Lê eventos de calendário a partir de uma lista de caminhos JSON (array ou NDJSON), limitado a 100 itens.
pub fn read_calendar_events_from(paths: &[PathBuf]) -> Vec<CalendarEvent> {
    let mut events = Vec::new();

    for path in paths {
        if events.len() >= MAX_CALENDAR_EVENTS {
            break;
        }
        let Ok(content) = fs::read_to_string(path) else {
            continue;
        };
        let trimmed = content.trim();
        if trimmed.is_empty() {
            continue;
        }

        if let Ok(value) = serde_json::from_str::<serde_json::Value>(trimmed) {
            match value {
                serde_json::Value::Array(items) => {
                    for item in items {
                        if events.len() >= MAX_CALENDAR_EVENTS {
                            break;
                        }
                        if let Some(ev) = serde_json::from_value::<CalendarEvent>(item)
                            .ok()
                            .and_then(normalize_calendar_event)
                        {
                            events.push(ev);
                        }
                    }
                    continue;
                }
                serde_json::Value::Object(_) => {
                    if let Some(ev) = serde_json::from_value::<CalendarEvent>(value)
                        .ok()
                        .and_then(normalize_calendar_event)
                    {
                        events.push(ev);
                    }
                    continue;
                }
                _ => continue,
            }
        }

        for line in trimmed.lines() {
            if events.len() >= MAX_CALENDAR_EVENTS {
                break;
            }
            let line = line.trim();
            if line.is_empty() {
                continue;
            }
            if let Some(ev) = serde_json::from_str::<CalendarEvent>(line)
                .ok()
                .and_then(normalize_calendar_event)
            {
                events.push(ev);
            }
        }
    }

    events
}

/// Lê eventos de calendário de `$XDG_STATE_HOME/zenith/calendar-events.json`
/// (fallback `~/.local/state/zenith/calendar-events.json`) e `~/.local/state/quickshell/calendar-events.json`.
pub fn read_calendar_events() -> Vec<CalendarEvent> {
    let home = home_dir();
    let state_home = std::env::var_os("XDG_STATE_HOME")
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| home.join(".local/state"));
    let paths = [
        state_home.join("zenith/calendar-events.json"),
        home.join(".local/state/quickshell/calendar-events.json"),
    ];
    read_calendar_events_from(&paths)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicU64, Ordering};

    static TEST_COUNTER: AtomicU64 = AtomicU64::new(0);

    struct TempDirGuard(PathBuf);
    impl Drop for TempDirGuard {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn make_temp_dir(prefix: &str) -> TempDirGuard {
        let count = TEST_COUNTER.fetch_add(1, Ordering::SeqCst);
        let dir = std::env::temp_dir().join(format!(
            "{prefix}_{}_{}_{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap_or_default()
                .as_nanos(),
            count
        ));
        fs::create_dir_all(&dir).unwrap();
        TempDirGuard(dir)
    }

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

    #[test]
    fn test_empty_trash_at_removes_contents_and_preserves_dirs() {
        let guard = make_temp_dir("zenith_trash_test");
        let missing = guard.0.join("does_not_exist");
        assert_eq!(empty_trash_at(&missing).unwrap(), 0);

        let trash = guard.0.join("Trash");
        let files = trash.join("files");
        let info = trash.join("info");
        let external = guard.0.join("external_keep");
        fs::create_dir_all(files.join("nested/dir")).unwrap();
        fs::create_dir_all(&info).unwrap();
        fs::create_dir_all(&external).unwrap();

        fs::write(files.join("a.txt"), b"hello").unwrap();
        fs::write(files.join(".hidden"), b"dot").unwrap();
        fs::write(files.join("nested/dir/deep.txt"), b"deep").unwrap();
        fs::write(info.join("a.txt.trashinfo"), b"[Trash Info]").unwrap();
        fs::write(external.join("keep.txt"), b"safe").unwrap();

        #[cfg(unix)]
        {
            std::os::unix::fs::symlink(&external, files.join("ext_link")).unwrap();
        }

        let expected = if cfg!(unix) { 4 } else { 3 };
        let removed = empty_trash_at(&trash).unwrap();
        assert_eq!(removed, expected);
        assert!(files.is_dir());
        assert!(info.is_dir());
        assert_eq!(fs::read_dir(&files).unwrap().count(), 0);
        assert_eq!(fs::read_dir(&info).unwrap().count(), 0);
        assert!(external.join("keep.txt").is_file());
    }

    #[test]
    fn test_read_calendar_events_from_various_formats() {
        let guard = make_temp_dir("zenith_cal_test");
        let array_path = guard.0.join("array.json");
        let ndjson_path = guard.0.join("ndjson.json");
        let invalid_path = guard.0.join("invalid.json");
        let missing_path = guard.0.join("missing.json");

        fs::write(
            &array_path,
            r#"[
                {"title": "Reunião", "date": "2026-12-24", "hour": "09:30"},
                {"title": "Sem hora", "date": "2026-12-25"},
                {"title": "   ", "date": "2026-12-26"},
                {"title": "Sem data", "date": ""},
                {"invalid": true},
                {"title": "Hora vazia", "date": "2026-12-27", "hour": "  "}
            ]"#,
        )
        .unwrap();

        fs::write(
            &ndjson_path,
            r#"{"title": "Deploy", "date": "2026-12-28", "hour": "18:00"}
not json at all
{"title": "", "date": "2026-12-29"}
{"title": "Demo", "date": "2026-12-30"}"#,
        )
        .unwrap();

        fs::write(&invalid_path, "{broken json").unwrap();

        let events = read_calendar_events_from(&[
            missing_path,
            invalid_path,
            array_path,
            ndjson_path,
        ]);

        assert_eq!(
            events,
            vec![
                CalendarEvent {
                    title: "Reunião".into(),
                    date: "2026-12-24".into(),
                    hour: Some("09:30".into()),
                },
                CalendarEvent {
                    title: "Sem hora".into(),
                    date: "2026-12-25".into(),
                    hour: None,
                },
                CalendarEvent {
                    title: "Hora vazia".into(),
                    date: "2026-12-27".into(),
                    hour: None,
                },
                CalendarEvent {
                    title: "Deploy".into(),
                    date: "2026-12-28".into(),
                    hour: Some("18:00".into()),
                },
                CalendarEvent {
                    title: "Demo".into(),
                    date: "2026-12-30".into(),
                    hour: None,
                },
            ]
        );

        let many_path = guard.0.join("many.json");
        let many: Vec<CalendarEvent> = (0..120)
            .map(|i| CalendarEvent {
                title: format!("Evento {i}"),
                date: "2026-12-31".into(),
                hour: None,
            })
            .collect();
        fs::write(&many_path, serde_json::to_string(&many).unwrap()).unwrap();
        let capped = read_calendar_events_from(&[many_path]);
        assert_eq!(capped.len(), 100);
        assert_eq!(capped[0].title, "Evento 0");
        assert_eq!(capped[99].title, "Evento 99");
    }
}
