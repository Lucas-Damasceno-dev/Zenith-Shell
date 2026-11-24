//! Audio Spectrum / CAVA visualizer service for Zenith Shell.
//!
//! Reads real-time frequency band levels from `/tmp/cava.fifo` or simulates
//! dynamic reactive audio waveforms when MPRIS media is playing.

use std::io::Read;
use std::os::unix::fs::{FileTypeExt, MetadataExt, OpenOptionsExt};
use std::path::{Path, PathBuf};
use std::sync::OnceLock;
use std::time::Instant;

static START: OnceLock<Instant> = OnceLock::new();
static FIFO_HANDLE: OnceLock<std::sync::Mutex<Option<std::fs::File>>> = OnceLock::new();

pub struct CavaService;

impl CavaService {
    /// Retrieve normalized spectrum bars levels between 0.0 and 1.0.
    pub fn spectrum(bar_count: usize) -> Vec<f32> {
        let count = bar_count.clamp(4, 32);

        // 1. Try reading real FIFO using persistent file descriptor
        let fifo_lock = FIFO_HANDLE.get_or_init(|| std::sync::Mutex::new(None));
        if let Ok(mut guard) = fifo_lock.lock() {
            if guard.is_none() {
                if let Some(fifo_path) = find_fifo() {
                    if let Some(file) = open_fifo_safely(&fifo_path) {
                        *guard = Some(file);
                    }
                }
            }

            if let Some(ref mut file) = *guard {
                let mut buf = [0u8; 256];
                match file.read(&mut buf) {
                    Ok(n) if n > 0 => {
                        let text = String::from_utf8_lossy(&buf[..n]);
                        if let Some(last_line) = text.lines().last() {
                            let mut parsed = Vec::new();
                            for token in last_line.split(';') {
                                if let Ok(val) = token.trim().parse::<f32>() {
                                    parsed.push((val / 100.0).clamp(0.0, 1.0));
                                }
                            }
                            if !parsed.is_empty() {
                                parsed.resize(count, 0.0);
                                return parsed;
                            }
                        }
                    }
                    Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {
                        // Non-blocking read had no new data: continue gracefully
                    }
                    _ => {
                        // Broken pipe or EOF from closed cava; reset descriptor to retry later
                        *guard = None;
                    }
                }
            }
        }

        // 2. Dynamic reactive audio simulation synced with MPRIS media
        let mpris = crate::mpris::MprisService::snapshot();
        let start = START.get_or_init(Instant::now);

        if mpris.is_available && mpris.status == "Playing" {
            let t = start.elapsed().as_secs_f32() * 6.0;
            (0..count)
                .map(|i| {
                    let phase = i as f32 * 0.75;
                    let v = (t * 1.8 + phase).sin().abs() * 0.55
                        + (t * 3.2 + phase * 1.6).cos().abs() * 0.35
                        + 0.1;
                    v.clamp(0.08, 1.0)
                })
                .collect()
        } else {
            vec![0.04; count]
        }
    }
}

/// Safely opens a FIFO with O_NONBLOCK and O_NOFOLLOW, verifying file type and UID
/// on the opened file descriptor to prevent symlink and TOCTOU attacks.
pub fn open_fifo_safely(path: &Path) -> Option<std::fs::File> {
    let file = std::fs::OpenOptions::new()
        .read(true)
        .custom_flags(libc::O_NONBLOCK | libc::O_NOFOLLOW)
        .open(path)
        .ok()?;

    let meta = file.metadata().ok()?;
    let uid = zenith_core::current_uid();

    if !meta.file_type().is_fifo() {
        return None;
    }

    if meta.uid() != uid {
        return None;
    }

    Some(file)
}

fn find_fifo() -> Option<PathBuf> {
    let uid = zenith_core::current_uid();
    let candidates = [
        PathBuf::from(format!("/run/user/{}/cava.fifo", uid)),
        PathBuf::from("/tmp/cava.fifo"),
        PathBuf::from("/tmp/mpd.fifo"),
    ];

    for c in &candidates {
        if c.exists() {
            return Some(c.clone());
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_spectrum_generation() {
        let bars = CavaService::spectrum(8);
        assert_eq!(bars.len(), 8);
        for b in bars {
            assert!((0.0..=1.0).contains(&b));
        }
    }

    #[test]
    fn test_open_fifo_safely_rejects_regular_file() {
        let temp_dir = std::env::temp_dir();
        let file_path = temp_dir.join(format!("zenith_test_reg_{}.txt", std::process::id()));
        std::fs::write(&file_path, "not a fifo").unwrap();

        let opened = open_fifo_safely(&file_path);
        let _ = std::fs::remove_file(&file_path);

        assert!(opened.is_none(), "Regular file must be rejected as FIFO");
    }

    #[test]
    fn test_open_fifo_safely_rejects_symlink() {
        let temp_dir = std::env::temp_dir();
        let target_path = temp_dir.join(format!("zenith_test_target_{}.txt", std::process::id()));
        let link_path = temp_dir.join(format!("zenith_test_symlink_{}.fifo", std::process::id()));

        std::fs::write(&target_path, "target").unwrap();
        let _ = std::os::unix::fs::symlink(&target_path, &link_path);

        let opened = open_fifo_safely(&link_path);

        let _ = std::fs::remove_file(&link_path);
        let _ = std::fs::remove_file(&target_path);

        assert!(opened.is_none(), "Symlink must be rejected by O_NOFOLLOW");
    }

    #[test]
    fn test_open_fifo_safely_accepts_valid_fifo() {
        let temp_dir = std::env::temp_dir();
        let fifo_path = temp_dir.join(format!("zenith_test_valid_{}.fifo", std::process::id()));
        let c_path = std::ffi::CString::new(fifo_path.to_str().unwrap()).unwrap();

        let res = unsafe { libc::mkfifo(c_path.as_ptr(), 0o600) };
        if res == 0 {
            let opened = open_fifo_safely(&fifo_path);
            let _ = std::fs::remove_file(&fifo_path);
            assert!(opened.is_some(), "Valid user-owned FIFO should open successfully in non-blocking mode");
        }
    }
}
