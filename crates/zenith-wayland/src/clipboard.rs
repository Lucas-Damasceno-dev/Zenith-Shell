//! Native Zero-Fork Wayland Clipboard Subsystem for Zenith Base v3.
//!
//! Replaces external `wl-copy` and `wl-paste` subprocess forks with native
//! SCTK `wl_data_device_manager` data offers and data sources, with in-process
//! fallback to thread-safe memory storage.

use std::sync::{Arc, Mutex};
use std::os::unix::io::AsRawFd;
use wayland_client::protocol::wl_data_source::WlDataSource;
use wayland_client::QueueHandle;
use smithay_client_toolkit::data_device_manager::{
    DataDeviceManagerState,
    data_device::DataDevice,
    data_source::CopyPasteSource,
    WritePipe,
};

/// Format MIME types supported by the Zenith native clipboard.
pub const TEXT_MIME_TYPES: [&str; 2] = [
    "text/plain;charset=utf-8",
    "text/plain",
];

/// Native clipboard manager maintaining Wayland data device state and RAM fallback.
pub struct ClipboardManager {
    pub manager_state: Option<DataDeviceManagerState>,
    pub data_device: Option<DataDevice>,
    pub copy_source: Option<CopyPasteSource>,
    pub ram_buffer: Arc<Mutex<String>>,
    pub last_serial: u32,
    pub is_locked: bool,
}

impl std::fmt::Debug for ClipboardManager {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("ClipboardManager")
            .field("has_data_device", &self.data_device.is_some())
            .field("last_serial", &self.last_serial)
            .field("is_locked", &self.is_locked)
            .finish()
    }
}

impl Default for ClipboardManager {
    fn default() -> Self {
        Self::new()
    }
}

impl ClipboardManager {
    /// Creates a new `ClipboardManager` with thread-safe memory buffer.
    pub fn new() -> Self {
        Self {
            manager_state: None,
            data_device: None,
            copy_source: None,
            ram_buffer: Arc::new(Mutex::new(String::new())),
            last_serial: 0,
            is_locked: false,
        }
    }

    /// Sets session lock state to prevent clipboard exfiltration during screen lock.
    pub fn set_locked(&mut self, locked: bool) {
        self.is_locked = locked;
        if locked {
            // Scrub in-process RAM buffer when entering lock state
            if let Ok(mut lock) = self.ram_buffer.lock() {
                lock.clear();
            }
        }
    }

    /// Returns whether the clipboard is currently locked down.
    pub fn is_locked(&self) -> bool {
        self.is_locked
    }

    /// Stores text into in-process clipboard buffer without spawning external processes.
    pub fn copy(&mut self, text: &str) {
        if self.is_locked {
            return;
        }
        if let Ok(mut lock) = self.ram_buffer.lock() {
            *lock = text.to_string();
        }
    }

    /// Offers text to system clipboard via native Wayland DataDevice.
    pub fn copy_with_wayland<D>(&mut self, qh: &QueueHandle<D>, text: &str, serial: u32)
    where
        D: wayland_client::Dispatch<WlDataSource, smithay_client_toolkit::data_device_manager::data_source::DataSourceData> + 'static,
    {
        if self.is_locked {
            return;
        }
        self.copy(text);
        self.last_serial = serial;

        if let (Some(ref mgr), Some(ref device)) = (&self.manager_state, &self.data_device) {
            let source = mgr.create_copy_paste_source(qh, TEXT_MIME_TYPES);
            source.set_selection(device, serial);
            self.copy_source = Some(source);
        }
    }

    /// Reads text from active system clipboard or RAM fallback without deadlocks, optionally flushing connection.
    pub fn paste_with_conn(&self, conn: Option<&wayland_client::Connection>) -> String {
        // Lockdown: Never return clipboard data while session is locked
        if self.is_locked {
            return String::new();
        }

        // Fast-path O(1): If ram_buffer is not empty, return immediately without blocking main thread
        if let Ok(lock) = self.ram_buffer.lock() {
            if !lock.is_empty() {
                return lock.clone();
            }
        }

        // Fallback reading from native Wayland selection offer only if ram_buffer is empty
        if let Some(ref device) = self.data_device {
            if let Some(offer) = device.data().selection_offer() {
                let mime_match = offer.with_mime_types(|types| {
                    TEXT_MIME_TYPES.iter().find(|m| types.iter().any(|t| t == *m)).copied()
                });

                if let Some(mime) = mime_match {
                    if let Ok(read_pipe) = offer.receive(mime.to_string()) {
                        if let Some(c) = conn {
                            let _ = c.flush();
                        }
                        if let Ok(raw) = read_pipe_with_timeout(read_pipe, std::time::Duration::from_millis(20), 4 * 1024 * 1024) {
                            let content = String::from_utf8_lossy(&raw).to_string();
                            if !content.is_empty() {
                                if let Ok(mut lock) = self.ram_buffer.lock() {
                                    *lock = content.clone();
                                }
                                return content;
                            }
                        }
                    }
                }
            }
        }

        // Fallback to in-process memory buffer
        self.ram_buffer.lock().map(|g| g.clone()).unwrap_or_default()
    }

    /// Reads text from active system clipboard or RAM fallback without subprocesses.
    pub fn paste(&self) -> String {
        self.paste_with_conn(None)
    }

    /// Handles a paste request from an external Wayland client writing into pipe.
    pub fn handle_send_request(&self, mime: &str, mut pipe: WritePipe) {
        if self.is_locked {
            return;
        }
        if TEXT_MIME_TYPES.contains(&mime) {
            use std::io::Write;
            if let Ok(lock) = self.ram_buffer.lock() {
                let _ = pipe.write_all(lock.as_bytes());
            }
        }
    }
}

/// Reads data from a pipe file descriptor using non-blocking poll with a strict deadline,
/// avoiding orphaned threads or blocking when the peer writer stalls or never closes.
pub fn read_pipe_with_timeout<R: std::io::Read + AsRawFd>(
    mut pipe: R,
    timeout: std::time::Duration,
    max_bytes: usize,
) -> std::io::Result<Vec<u8>> {
    let fd = pipe.as_raw_fd();
    unsafe {
        let fl = libc::fcntl(fd, libc::F_GETFL);
        if fl >= 0 {
            libc::fcntl(fd, libc::F_SETFL, fl | libc::O_NONBLOCK);
        }
    }

    let start = std::time::Instant::now();
    let mut bytes = Vec::new();
    let mut buf = [0u8; 4096];

    while bytes.len() < max_bytes {
        let elapsed = start.elapsed();
        if elapsed >= timeout {
            break;
        }
        let remaining_ms = (timeout - elapsed).as_millis() as i32;
        let mut pfd = libc::pollfd {
            fd,
            events: libc::POLLIN | libc::POLLHUP,
            revents: 0,
        };
        let ret = unsafe { libc::poll(&mut pfd, 1, remaining_ms.max(1)) };
        if ret < 0 {
            let err = std::io::Error::last_os_error();
            if err.kind() == std::io::ErrorKind::Interrupted {
                continue;
            }
            return Err(err);
        }
        if ret == 0 {
            break;
        }

        if (pfd.revents & (libc::POLLIN | libc::POLLHUP)) != 0 {
            let mut drained_something = false;
            loop {
                let to_read = (max_bytes - bytes.len()).min(buf.len());
                if to_read == 0 {
                    break;
                }
                match pipe.read(&mut buf[..to_read]) {
                    Ok(0) => {
                        return Ok(bytes);
                    }
                    Ok(n) => {
                        bytes.extend_from_slice(&buf[..n]);
                        drained_something = true;
                    }
                    Err(ref e) if e.kind() == std::io::ErrorKind::WouldBlock => {
                        break;
                    }
                    Err(ref e) if e.kind() == std::io::ErrorKind::Interrupted => {
                        continue;
                    }
                    Err(e) => return Err(e),
                }
            }

            if !drained_something && (pfd.revents & libc::POLLHUP) != 0 {
                break;
            }
        }
    }

    Ok(bytes)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::io::FromRawFd;

    #[test]
    fn test_ram_clipboard_fallback() {
        let mgr = ClipboardManager::new();
        assert_eq!(mgr.paste(), "");

        *mgr.ram_buffer.lock().unwrap() = "zenith_zero_fork".to_string();
        assert_eq!(mgr.paste(), "zenith_zero_fork");
    }

    #[test]
    fn test_clipboard_lockdown() {
        let mut mgr = ClipboardManager::new();
        mgr.copy("secret_token_123");
        assert_eq!(mgr.paste(), "secret_token_123");

        mgr.set_locked(true);
        assert!(mgr.is_locked());
        assert_eq!(mgr.paste(), "");

        mgr.copy("another_attempt");
        assert_eq!(mgr.paste(), "");

        mgr.set_locked(false);
        assert_eq!(mgr.paste(), ""); // Ram buffer was scrubbed
    }

    #[test]
    fn test_read_pipe_timeout_does_not_block_or_leak() {
        // Create an unclosed pipe where the writer never sends data
        let mut fds = [0i32; 2];
        let res = unsafe { libc::pipe(fds.as_mut_ptr()) };
        assert_eq!(res, 0);

        let reader = unsafe { std::fs::File::from_raw_fd(fds[0]) };
        let _writer = unsafe { std::fs::File::from_raw_fd(fds[1]) };

        let start = std::time::Instant::now();
        let timeout = std::time::Duration::from_millis(25);
        let res = read_pipe_with_timeout(reader, timeout, 1024);

        assert!(res.is_ok());
        let read_bytes = res.unwrap();
        assert!(read_bytes.is_empty());
        // Must return near timeout budget without hanging or spawning runaway threads
        assert!(start.elapsed() < std::time::Duration::from_millis(200));
    }
}

