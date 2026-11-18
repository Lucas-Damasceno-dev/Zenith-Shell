//! Zenith Services - Decoupled, non-blocking Clipboard History service.
//!
//! Provides cached access to cliphist clipboard history without blocking the UI thread,
//! and sanitized command execution without intermediate shell interpreters.

use std::sync::{Arc, Mutex, OnceLock};
use std::time::{Duration, Instant};

/// Cached clipboard item metadata.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ClipboardItem {
    pub id: String,
    pub text: String,
    pub is_image: bool,
}

struct ClipboardCache {
    items: Vec<ClipboardItem>,
    last_fetch: Instant,
    is_fetching: bool,
}

static CACHE: OnceLock<Arc<Mutex<ClipboardCache>>> = OnceLock::new();

pub struct ClipboardService;

impl ClipboardService {
    fn cache() -> &'static Arc<Mutex<ClipboardCache>> {
        CACHE.get_or_init(|| {
            Arc::new(Mutex::new(ClipboardCache {
                items: Vec::new(),
                last_fetch: Instant::now() - Duration::from_secs(60),
                is_fetching: false,
            }))
        })
    }

    /// Retrieve clipboard history items non-blockingly with in-memory caching.
    pub fn get_history() -> Vec<ClipboardItem> {
        let cache_arc = Self::cache();
        let mut guard = cache_arc.lock().unwrap_or_else(std::sync::PoisonError::into_inner);

        // Refresh cache if stale (> 2 seconds) and not already fetching
        if guard.last_fetch.elapsed() > Duration::from_secs(2) && !guard.is_fetching {
            guard.is_fetching = true;
            let c_clone = cache_arc.clone();
            std::thread::Builder::new()
                .name("cliphist-fetch".into())
                .spawn(move || {
                    let items = Self::fetch_history_native();
                    let mut g = c_clone.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
                    g.items = items;
                    g.last_fetch = Instant::now();
                    g.is_fetching = false;
                })
                .ok();
        }

        guard.items.clone()
    }

    /// Invalidate the clipboard cache immediately.
    pub fn invalidate() {
        let cache_arc = Self::cache();
        if let Ok(mut guard) = cache_arc.lock() {
            guard.last_fetch = Instant::now() - Duration::from_secs(60);
        }
    }

    pub(crate) fn parse_cliphist_output(out_str: &str) -> Vec<ClipboardItem> {
        let mut items = Vec::new();
        for line in out_str.lines().take(50) {
            if let Some((id, text)) = line.split_once('\t') {
                items.push(ClipboardItem {
                    id: id.to_string(),
                    text: text.to_string(),
                    is_image: text.starts_with("[[ binary data"),
                });
            }
        }
        items
    }

    fn fetch_history_native() -> Vec<ClipboardItem> {
        if let Ok(output) = std::process::Command::new("cliphist").arg("list").output() {
            if output.status.success() {
                let out_str = String::from_utf8_lossy(&output.stdout);
                return Self::parse_cliphist_output(&out_str);
            }
        }
        Vec::new()
    }

    /// Safely decodes and copies an item by id directly via cliphist and wl-copy
    /// without intermediate shell invocation or command injection vulnerabilities.
    pub fn copy(id: &str) -> std::io::Result<()> {
        let mut decode_proc = std::process::Command::new("cliphist")
            .arg("decode")
            .arg(id)
            .stdout(std::process::Stdio::piped())
            .spawn()?;

        if let Some(stdout) = decode_proc.stdout.take() {
            let mut copy_proc = std::process::Command::new("wl-copy")
                .stdin(stdout)
                .spawn()?;

            std::thread::Builder::new()
                .name("clip-copy-reaper".into())
                .spawn(move || {
                    let _ = copy_proc.wait();
                    let _ = decode_proc.wait();
                })
                .ok();
        }

        Ok(())
    }

    /// Safely deletes a clipboard item by id directly via cliphist delete
    /// without intermediate shell invocation.
    pub fn delete(id: &str) -> std::io::Result<()> {
        let cache_arc = Self::cache();
        let payload = {
            let mut guard = cache_arc.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
            let payload = if let Some(item) = guard.items.iter().find(|i| i.id == id) {
                format!("{}\t{}\n", item.id, item.text)
            } else {
                format!("{}\t\n", id)
            };
            guard.items.retain(|i| i.id != id);
            payload
        };

        let mut child = match std::process::Command::new("cliphist")
            .arg("delete")
            .stdin(std::process::Stdio::piped())
            .stdout(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .spawn() {
                Ok(c) => c,
                Err(e) => {
                    Self::invalidate();
                    return Err(e);
                }
            };

        if let Some(mut stdin) = child.stdin.take() {
            use std::io::Write;
            let _ = stdin.write_all(payload.as_bytes());
        }

        std::thread::Builder::new()
            .name("clip-del-reaper".into())
            .spawn(move || {
                let _ = child.wait();
            })
            .ok();

        Self::invalidate();
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_clipboard_parse_and_cache_retention() {
        let raw = "104\tcargo test --workspace\n103\t[[ binary data 48 KiB png 1920x1080 ]]\ninvalid_line_without_tab\n";
        let parsed = ClipboardService::parse_cliphist_output(raw);
        assert_eq!(parsed.len(), 2);
        assert_eq!(parsed[0].id, "104");
        assert_eq!(parsed[0].text, "cargo test --workspace");
        assert!(!parsed[0].is_image);
        assert_eq!(parsed[1].id, "103");
        assert!(parsed[1].is_image);

        let cache_arc = ClipboardService::cache();
        let prev = {
            let mut guard = cache_arc.lock().unwrap();
            let prev_items = guard.items.clone();
            guard.items = parsed.clone();
            guard.last_fetch = Instant::now();
            prev_items
        };
        assert_eq!(ClipboardService::get_history(), parsed);
        cache_arc.lock().unwrap().items = prev;
    }

    #[test]
    fn test_clipboard_delete_retains_cache_instantly() {
        let cache_arc = ClipboardService::cache();
        {
            let mut guard = cache_arc.lock().unwrap();
            guard.items.push(ClipboardItem {
                id: "99999".into(),
                text: "test entry".into(),
                is_image: false,
            });
        }
        let _ = ClipboardService::delete("99999");
        let guard = cache_arc.lock().unwrap();
        assert!(!guard.items.iter().any(|i| i.id == "99999"));
    }
}
