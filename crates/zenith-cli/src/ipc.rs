//! IPC Control Protocol & Socket Server/Client for Zenith-Shell.
//!
//! Provides sub-millisecond UNIX domain socket IPC communication for triggering
//! hot-reloads (`zenith-cli reload`), toggling overlays, evaluating Luau expressions,
//! and querying memory diagnostics (VmRSS & heap).

use std::fs;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;
use std::time::Duration;
use tracing::info;

/// High-level commands received over the Zenith UNIX domain socket.
#[derive(Debug, Clone)]
pub enum ShellCommand {
    Reload,
    Toggle(String),
    Open(String),
    Close,
    Lock,
    /// Executa uma action do engine (`audio:volume_step:5`, `screenshot:area`, `popup:toggle:X`...).
    Action(String),
    Inspect,
    ToggleInspect,
    Eval(String, std::sync::mpsc::Sender<String>),
    SettingsGet(String, std::sync::mpsc::Sender<String>),
    SettingsSet(String, String, std::sync::mpsc::Sender<String>),
    SettingsList(std::sync::mpsc::Sender<String>),
    SettingsSync(std::sync::mpsc::Sender<String>),
    SettingsReload(std::sync::mpsc::Sender<String>),
    SettingsResetDefaults(std::sync::mpsc::Sender<String>),
    /// `settings:profile <save|load|delete|list> [nome]`
    SettingsProfile(String, Option<String>, std::sync::mpsc::Sender<String>),
}

/// Resolves the UNIX domain socket path for Zenith IPC.
///
/// Precedence:
/// 1. `ZENITH_SOCKET_PATH` environment variable (ideal for isolated integration tests).
/// 2. `/run/user/<uid>/zenith-shell.sock` (standard POSIX runtime path).
/// 3. `$XDG_RUNTIME_DIR/zenith-shell.sock` (with legacy fallback).
/// 4. `~/.cache/zenith/run/zenith-shell.sock` (permission-restricted 0700 fallback).
pub fn resolve_socket_path() -> PathBuf {
    if let Ok(custom) = std::env::var("ZENITH_SOCKET_PATH") {
        if !custom.trim().is_empty() {
            return PathBuf::from(custom.trim());
        }
    }

    #[cfg(target_os = "linux")]
    {
        let uid = zenith_core::current_uid();
        let modern = PathBuf::from(format!("/run/user/{}/zenith-shell.sock", uid));
        let legacy = PathBuf::from(format!("/run/user/{}/zenith.sock", uid));
        if modern.exists() {
            return modern;
        }
        if legacy.exists() {
            return legacy;
        }
        if modern.parent().map(|p| p.exists()).unwrap_or(false) {
            return modern;
        }
    }

    if let Ok(dir) = std::env::var("XDG_RUNTIME_DIR") {
        let p = PathBuf::from(dir);
        let modern = p.join("zenith-shell.sock");
        let legacy = p.join("zenith.sock");
        if legacy.exists() && !modern.exists() {
            legacy
        } else {
            modern
        }
    } else {
        if let Ok(home) = std::env::var("HOME") {
            let safe_dir = PathBuf::from(home).join(".cache/zenith/run");
            let _ = fs::create_dir_all(&safe_dir);
            #[cfg(unix)]
            {
                use std::os::unix::fs::PermissionsExt;
                let _ = fs::set_permissions(&safe_dir, fs::Permissions::from_mode(0o700));
            }
            safe_dir.join("zenith-shell.sock")
        } else {
            PathBuf::from("/tmp/zenith-shell.sock")
        }
    }
}


fn parse_vmrss_kb_from_status(status: &str) -> Option<u64> {
    for line in status.lines() {
        if line.starts_with("VmRSS:") {
            let parts: Vec<&str> = line.split_whitespace().collect();
            if parts.len() >= 2 {
                return parts[1].parse::<u64>().ok();
            }
        }
    }
    None
}

fn parse_statm_heap_mb(statm: &str) -> Option<f64> {
    let parts: Vec<&str> = statm.split_whitespace().collect();
    if parts.len() >= 6 {
        if let Ok(pages) = parts[5].parse::<f64>() {
            return Some((pages * 4096.0) / (1024.0 * 1024.0));
        }
    }
    None
}

/// Reads current process memory metrics from Linux `/proc/self/status` and `/proc/self/statm`.
///
/// Returns `(vmrss_mb, heap_mb)`.
pub fn read_self_memory() -> (f64, f64) {
    let mut vmrss_mb = 0.0;
    if let Ok(status) = fs::read_to_string("/proc/self/status") {
        if let Some(kb) = parse_vmrss_kb_from_status(&status) {
            vmrss_mb = kb as f64 / 1024.0;
        }
    }

    let mut heap_mb = 0.0;
    if let Ok(statm) = fs::read_to_string("/proc/self/statm") {
        if let Some(heap) = parse_statm_heap_mb(&statm) {
            heap_mb = heap;
        }
    }

    (vmrss_mb, heap_mb)
}

/// Reads current VmRSS in kilobytes directly from `/proc/self/status`.
pub fn read_vmrss_kb() -> Option<u64> {
    let status = fs::read_to_string("/proc/self/status").ok()?;
    parse_vmrss_kb_from_status(&status)
}

#[cfg(target_os = "linux")]
fn verify_peer_credentials(stream: &UnixStream) -> bool {
    use std::os::unix::io::AsRawFd;
    let fd = stream.as_raw_fd();
    let mut ucred = libc::ucred {
        pid: 0,
        uid: 0,
        gid: 0,
    };
    let mut len = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
    let ret = unsafe {
        libc::getsockopt(
            fd,
            libc::SOL_SOCKET,
            libc::SO_PEERCRED,
            &mut ucred as *mut _ as *mut libc::c_void,
            &mut len,
        )
    };
    if ret == 0 {
        let current_uid = zenith_core::current_uid();
        ucred.uid == current_uid
    } else {
        false
    }
}

#[cfg(not(target_os = "linux"))]
fn verify_peer_credentials(_stream: &UnixStream) -> bool {
    true
}

/// Sends a single command to the Zenith IPC socket at a custom path and returns the response string.
pub fn send_socket_command_to(
    sock_path: &Path,
    cmd: &str,
) -> Result<String, Box<dyn std::error::Error + Send + Sync>> {
    if !sock_path.exists() {
        return Err(format!(
            "Zenith daemon is not running (socket not found at {}).",
            sock_path.display()
        )
        .into());
    }

    let mut stream = UnixStream::connect(sock_path)?;
    stream.set_read_timeout(Some(Duration::from_millis(1000)))?;
    stream.set_write_timeout(Some(Duration::from_millis(1000)))?;

    stream.write_all(format!("{}\n", cmd.trim()).as_bytes())?;
    stream.flush()?;

    let mut reader = BufReader::new(stream);
    let mut response = String::new();
    reader.read_line(&mut response)?;

    Ok(response.trim().to_string())
}

/// Sends a command to the default resolved Zenith IPC socket.
pub fn send_socket_command(cmd: &str) -> Result<String, Box<dyn std::error::Error + Send + Sync>> {
    let sock_path = resolve_socket_path();
    send_socket_command_to(&sock_path, cmd)
}

/// Handle for a running background IPC server.
pub struct IpcServerHandle {
    sock_path: PathBuf,
    running: Arc<AtomicBool>,
    thread: Option<std::thread::JoinHandle<()>>,
}

impl IpcServerHandle {
    /// Returns the socket path this server is bound to.
    pub fn socket_path(&self) -> &Path {
        &self.sock_path
    }

    /// Stops the IPC server thread and cleans up the socket file.
    pub fn stop(&mut self) {
        if self.running.swap(false, Ordering::SeqCst) {
            // Wake up blocking accept() by making a dummy connection
            let _ = UnixStream::connect(&self.sock_path);
            if let Some(handle) = self.thread.take() {
                let _ = handle.join();
            }
            if self.sock_path.exists() {
                let _ = fs::remove_file(&self.sock_path);
            }
        }
    }
}

impl Drop for IpcServerHandle {
    fn drop(&mut self) {
        self.stop();
    }
}

/// Spawns an IPC server on the specified socket path with a custom command dispatcher.
pub fn start_ipc_server<F>(
    sock_path: PathBuf,
    cmd_handler: F,
) -> Result<IpcServerHandle, Box<dyn std::error::Error + Send + Sync>>
where
    F: Fn(ShellCommand) -> Option<String> + Send + Sync + 'static,
{
    if sock_path.exists() {
        let _ = fs::remove_file(&sock_path);
    }

    let listener = UnixListener::bind(&sock_path)?;

    // Security Hardening: Enforce strict 0600 POSIX permissions immediately after bind
    #[cfg(unix)]
    {
        use std::os::unix::fs::PermissionsExt;
        let _ = fs::set_permissions(&sock_path, fs::Permissions::from_mode(0o600));
    }

    info!("IPC control socket listening at: {}", sock_path.display());

    let running = Arc::new(AtomicBool::new(true));
    let running_thread = running.clone();
    let thread_sock_path = sock_path.clone();
    let handler = Arc::new(cmd_handler);

    let thread = std::thread::spawn(move || {
        while running_thread.load(Ordering::SeqCst) {
            let (mut stream, _) = match listener.accept() {
                Ok(conn) => conn,
                Err(_) => {
                    if !running_thread.load(Ordering::SeqCst) {
                        break;
                    }
                    continue;
                }
            };

            if !running_thread.load(Ordering::SeqCst) {
                break;
            }

            // Security Hardening: Strict I/O timeouts (1.0s) to prevent Slowloris / thread exhaustion
            let _ = stream.set_read_timeout(Some(Duration::from_millis(1000)));
            let _ = stream.set_write_timeout(Some(Duration::from_millis(1000)));

            // Security Hardening: Enforce kernel-level SO_PEERCRED check (uid == getuid())
            if !verify_peer_credentials(&stream) {
                tracing::warn!("Unauthorized IPC connection attempt rejected by SO_PEERCRED check");
                let _ = stream.write_all(b"ERR: unauthorized peer credentials\n");
                continue;
            }

            let handler_ref = handler.clone();
            let inspect_path = thread_sock_path.clone();

            // Security Hardening: Strict 64KB payload buffer limit to prevent memory exhaustion DoS
            use std::io::Read;
            let mut limited_reader = BufReader::new(&stream).take(65536);
            let mut line = String::new();
            if limited_reader.read_line(&mut line).is_err() {
                continue;
            }

            if line.len() >= 65536 && !line.ends_with('\n') {
                tracing::warn!("IPC payload exceeded 64KB limit, rejecting stream");
                let _ = stream.write_all(b"ERR: payload exceeds 64KB limit\n");
                continue;
            }

            let trimmed = line.trim();
            if trimmed.is_empty() {
                continue;
            }

            if trimmed == "reload" {
                let _ = handler_ref(ShellCommand::Reload);
                let _ = stream.write_all(b"OK: reload scheduled\n");
            } else if let Some(stripped) = trimmed.strip_prefix("toggle ") {
                let id = stripped.trim().to_string();
                let _ = handler_ref(ShellCommand::Toggle(id));
                let _ = stream.write_all(b"OK: toggle dispatched\n");
            } else if let Some(stripped) = trimmed.strip_prefix("open ") {
                let id = stripped.trim().to_string();
                let _ = handler_ref(ShellCommand::Open(id));
                let _ = stream.write_all(b"OK: open dispatched\n");
            } else if trimmed == "close" {
                let _ = handler_ref(ShellCommand::Close);
                let _ = stream.write_all(b"OK: close dispatched\n");
            } else if let Some(stripped) = trimmed.strip_prefix("action ") {
                let _ = handler_ref(ShellCommand::Action(stripped.trim().to_string()));
                let _ = stream.write_all(b"OK: action dispatched\n");
            } else if trimmed == "lock" {
                let _ = handler_ref(ShellCommand::Lock);
                let _ = stream.write_all(b"OK: native lock screen activated\n");
            } else if trimmed == "inspect" {
                let (vmrss_mb, heap_mb) = read_self_memory();
                let resp = format!(
                    "{{\"status\":\"running\",\"vmrss_mb\":{:.2},\"heap_mb\":{:.2},\"socket\":\"{}\"}}\n",
                    vmrss_mb, heap_mb, inspect_path.display()
                );
                let _ = stream.write_all(resp.as_bytes());
            } else if trimmed == "inspect:toggle" || trimmed == "inspect-toggle" {
                let _ = handler_ref(ShellCommand::ToggleInspect);
                let _ = stream.write_all(b"OK: inspect mode toggled\n");
            } else if let Some(stripped) = trimmed.strip_prefix("eval ") {
                let (tx, rx) = std::sync::mpsc::channel();
                let _ = handler_ref(ShellCommand::Eval(stripped.to_string(), tx));
                match rx.recv_timeout(Duration::from_secs(5)) {
                    Ok(resp) => {
                        let _ = stream.write_all(resp.as_bytes());
                    }
                    Err(_) => {
                        let _ = stream.write_all(b"ERR: eval timeout\n");
                    }
                }
            } else if let Some(stripped) = trimmed.strip_prefix("settings:get ") {
                let key = stripped.trim().to_string();
                let (tx, rx) = std::sync::mpsc::channel();
                let _ = handler_ref(ShellCommand::SettingsGet(key, tx));
                match rx.recv_timeout(Duration::from_secs(5)) {
                    Ok(resp) => {
                        let _ = stream.write_all(resp.as_bytes());
                    }
                    Err(_) => {
                        let _ = stream.write_all(b"ERR: settings get timeout\n");
                    }
                }
            } else if let Some(stripped) = trimmed.strip_prefix("settings:set ") {
                let parts: Vec<&str> = stripped.trim().splitn(2, ' ').collect();
                if parts.len() == 2 {
                    let key = parts[0].to_string();
                    let val = parts[1].to_string();
                    let (tx, rx) = std::sync::mpsc::channel();
                    let _ = handler_ref(ShellCommand::SettingsSet(key, val, tx));
                    match rx.recv_timeout(Duration::from_secs(5)) {
                        Ok(resp) => {
                            let _ = stream.write_all(resp.as_bytes());
                        }
                        Err(_) => {
                            let _ = stream.write_all(b"ERR: settings set timeout\n");
                        }
                    }
                } else {
                    let _ = stream.write_all(b"ERR: invalid settings:set format (expected: settings:set <key> <val>)\n");
                }
            } else if trimmed == "settings:list" || trimmed == "settings:all" {
                let (tx, rx) = std::sync::mpsc::channel();
                let _ = handler_ref(ShellCommand::SettingsList(tx));
                match rx.recv_timeout(Duration::from_secs(5)) {
                    Ok(resp) => {
                        let _ = stream.write_all(resp.as_bytes());
                    }
                    Err(_) => {
                        let _ = stream.write_all(b"ERR: settings list timeout\n");
                    }
                }
            } else if trimmed == "settings:sync" {
                let (tx, rx) = std::sync::mpsc::channel();
                let _ = handler_ref(ShellCommand::SettingsSync(tx));
                match rx.recv_timeout(Duration::from_secs(5)) {
                    Ok(resp) => {
                        let _ = stream.write_all(resp.as_bytes());
                    }
                    Err(_) => {
                        let _ = stream.write_all(b"ERR: settings sync timeout\n");
                    }
                }
            } else if trimmed == "settings:reload" {
                let (tx, rx) = std::sync::mpsc::channel();
                let _ = handler_ref(ShellCommand::SettingsReload(tx));
                match rx.recv_timeout(Duration::from_secs(5)) {
                    Ok(resp) => {
                        let _ = stream.write_all(resp.as_bytes());
                    }
                    Err(_) => {
                        let _ = stream.write_all(b"ERR: settings reload timeout\n");
                    }
                }
            } else if trimmed == "settings:reset_defaults" || trimmed == "settings:reset-defaults" {
                let (tx, rx) = std::sync::mpsc::channel();
                let _ = handler_ref(ShellCommand::SettingsResetDefaults(tx));
                match rx.recv_timeout(Duration::from_secs(5)) {
                    Ok(resp) => {
                        let _ = stream.write_all(resp.as_bytes());
                    }
                    Err(_) => {
                        let _ = stream.write_all(b"ERR: settings reset_defaults timeout\n");
                    }
                }
            } else if let Some(stripped) = trimmed.strip_prefix("settings:profile ") {
                let mut parts = stripped.trim().splitn(2, ' ');
                let op = parts.next().unwrap_or("").to_string();
                let name = parts.next().map(|n| n.trim().to_string()).filter(|n| !n.is_empty());
                let (tx, rx) = std::sync::mpsc::channel();
                let _ = handler_ref(ShellCommand::SettingsProfile(op, name, tx));
                match rx.recv_timeout(Duration::from_secs(5)) {
                    Ok(resp) => {
                        let _ = stream.write_all(resp.as_bytes());
                    }
                    Err(_) => {
                        let _ = stream.write_all(b"ERR: settings profile timeout\n");
                    }
                }
            } else {
                let _ = stream.write_all(b"ERR: unknown command\n");
            }
        }
    });

    Ok(IpcServerHandle {
        sock_path,
        running,
        thread: Some(thread),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicU64, Ordering};
    use std::sync::mpsc;
    use std::sync::Mutex;
    use std::time::Duration;

    static ENV_MUTEX: Mutex<()> = Mutex::new(());

    struct EnvGuard {
        key: &'static str,
        original: Option<String>,
    }

    impl EnvGuard {
        fn set(key: &'static str, val: &str) -> Self {
            let original = std::env::var(key).ok();
            std::env::set_var(key, val);
            Self { key, original }
        }
    }

    impl Drop for EnvGuard {
        fn drop(&mut self) {
            match &self.original {
                Some(v) => std::env::set_var(self.key, v),
                None => std::env::remove_var(self.key),
            }
        }
    }

    fn unique_test_socket_path() -> PathBuf {
        static COUNTER: AtomicU64 = AtomicU64::new(0);
        let count = COUNTER.fetch_add(1, Ordering::SeqCst);
        let pid = std::process::id();
        std::env::temp_dir().join(format!("zenith_test_{}_{}.sock", pid, count))
    }

    #[test]
    fn test_ipc_server_stop_and_drop_cleanup() {
        let sock_path1 = unique_test_socket_path();
        let mut server1 = start_ipc_server(sock_path1.clone(), |_| None).unwrap();
        assert_eq!(server1.socket_path(), &sock_path1);
        assert!(sock_path1.exists());
        server1.stop();
        assert!(!sock_path1.exists());
        // Second stop call must be idempotent and safe
        server1.stop();
        assert!(!sock_path1.exists());

        let sock_path2 = unique_test_socket_path();
        {
            let _server2 = start_ipc_server(sock_path2.clone(), |_| None).unwrap();
            assert!(sock_path2.exists());
        }
        assert!(!sock_path2.exists());

        // Stale socket cleanup on bind
        let sock_path3 = unique_test_socket_path();
        fs::write(&sock_path3, b"stale socket").unwrap();
        assert!(sock_path3.exists());
        let mut server3 = start_ipc_server(sock_path3.clone(), |_| None).unwrap();
        assert!(sock_path3.exists());
        server3.stop();
        assert!(!sock_path3.exists());
    }

    #[cfg(unix)]
    #[test]
    fn test_ipc_socket_file_permissions() {
        use std::os::unix::fs::PermissionsExt;
        let sock_path = unique_test_socket_path();
        let mut server = start_ipc_server(sock_path.clone(), |_| None).unwrap();
        let meta = fs::metadata(&sock_path).unwrap();
        let mode = meta.permissions().mode() & 0o777;
        assert_eq!(mode, 0o600, "socket permissions must be 0600");
        server.stop();
    }

    #[test]
    fn test_ipc_roundtrip_all_commands() {
        let sock_path = unique_test_socket_path();
        let (tx_cmd, rx_cmd) = mpsc::channel();

        let mut server = start_ipc_server(sock_path.clone(), move |cmd| {
            match &cmd {
                ShellCommand::Eval(expr, tx) => {
                    let _ = tx.send(format!("EVAL: {}\n", expr));
                }
                ShellCommand::SettingsGet(key, tx) => {
                    let _ = tx.send(format!("GET: {}\n", key));
                }
                ShellCommand::SettingsSet(key, val, tx) => {
                    let _ = tx.send(format!("SET: {}={}\n", key, val));
                }
                ShellCommand::SettingsList(tx) => {
                    let _ = tx.send("LIST: ok\n".to_string());
                }
                ShellCommand::SettingsSync(tx) => {
                    let _ = tx.send("SYNC: ok\n".to_string());
                }
                ShellCommand::SettingsReload(tx) => {
                    let _ = tx.send("RELOAD: ok\n".to_string());
                }
                ShellCommand::SettingsResetDefaults(tx) => {
                    let _ = tx.send("RESET: ok\n".to_string());
                }
                ShellCommand::SettingsProfile(op, name, tx) => {
                    let _ = tx.send(format!("PROFILE: {}:{:?}\n", op, name));
                }
                _ => {}
            }
            let _ = tx_cmd.send(cmd);
            None
        })
        .unwrap();

        let timeout = Duration::from_millis(500);

        // 1. reload
        let resp = send_socket_command_to(&sock_path, "reload").unwrap();
        assert_eq!(resp, "OK: reload scheduled");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::Reload));

        // 2. toggle
        let resp = send_socket_command_to(&sock_path, "toggle my_overlay").unwrap();
        assert_eq!(resp, "OK: toggle dispatched");
        match rx_cmd.recv_timeout(timeout).unwrap() {
            ShellCommand::Toggle(id) => assert_eq!(id, "my_overlay"),
            other => panic!("expected Toggle, got {:?}", other),
        }

        // 3. open
        let resp = send_socket_command_to(&sock_path, "open launcher").unwrap();
        assert_eq!(resp, "OK: open dispatched");
        match rx_cmd.recv_timeout(timeout).unwrap() {
            ShellCommand::Open(id) => assert_eq!(id, "launcher"),
            other => panic!("expected Open, got {:?}", other),
        }

        // 4. close
        let resp = send_socket_command_to(&sock_path, "close").unwrap();
        assert_eq!(resp, "OK: close dispatched");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::Close));

        // 5. lock
        let resp = send_socket_command_to(&sock_path, "lock").unwrap();
        assert_eq!(resp, "OK: native lock screen activated");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::Lock));

        // 6. action
        let resp = send_socket_command_to(&sock_path, "action popup:toggle:audio").unwrap();
        assert_eq!(resp, "OK: action dispatched");
        match rx_cmd.recv_timeout(timeout).unwrap() {
            ShellCommand::Action(act) => assert_eq!(act, "popup:toggle:audio"),
            other => panic!("expected Action, got {:?}", other),
        }

        // 7. inspect:toggle
        let resp = send_socket_command_to(&sock_path, "inspect:toggle").unwrap();
        assert_eq!(resp, "OK: inspect mode toggled");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::ToggleInspect));

        // 8. inspect-toggle (alias)
        let resp = send_socket_command_to(&sock_path, "inspect-toggle").unwrap();
        assert_eq!(resp, "OK: inspect mode toggled");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::ToggleInspect));

        // 9. eval
        let resp = send_socket_command_to(&sock_path, "eval 40 + 2").unwrap();
        assert_eq!(resp, "EVAL: 40 + 2");
        match rx_cmd.recv_timeout(timeout).unwrap() {
            ShellCommand::Eval(expr, _) => assert_eq!(expr, "40 + 2"),
            other => panic!("expected Eval, got {:?}", other),
        }

        // 10. settings:get
        let resp = send_socket_command_to(&sock_path, "settings:get appearance.dark_mode").unwrap();
        assert_eq!(resp, "GET: appearance.dark_mode");
        match rx_cmd.recv_timeout(timeout).unwrap() {
            ShellCommand::SettingsGet(key, _) => assert_eq!(key, "appearance.dark_mode"),
            other => panic!("expected SettingsGet, got {:?}", other),
        }

        // 11. settings:set
        let resp = send_socket_command_to(&sock_path, "settings:set appearance.dark_mode true").unwrap();
        assert_eq!(resp, "SET: appearance.dark_mode=true");
        match rx_cmd.recv_timeout(timeout).unwrap() {
            ShellCommand::SettingsSet(key, val, _) => {
                assert_eq!(key, "appearance.dark_mode");
                assert_eq!(val, "true");
            }
            other => panic!("expected SettingsSet, got {:?}", other),
        }

        // 12. settings:list
        let resp = send_socket_command_to(&sock_path, "settings:list").unwrap();
        assert_eq!(resp, "LIST: ok");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::SettingsList(_)));

        // 13. settings:all (alias)
        let resp = send_socket_command_to(&sock_path, "settings:all").unwrap();
        assert_eq!(resp, "LIST: ok");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::SettingsList(_)));

        // 14. settings:sync
        let resp = send_socket_command_to(&sock_path, "settings:sync").unwrap();
        assert_eq!(resp, "SYNC: ok");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::SettingsSync(_)));

        // 15. settings:reload
        let resp = send_socket_command_to(&sock_path, "settings:reload").unwrap();
        assert_eq!(resp, "RELOAD: ok");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::SettingsReload(_)));

        // 16. settings:reset_defaults
        let resp = send_socket_command_to(&sock_path, "settings:reset_defaults").unwrap();
        assert_eq!(resp, "RESET: ok");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::SettingsResetDefaults(_)));

        // 17. settings:reset-defaults (alias)
        let resp = send_socket_command_to(&sock_path, "settings:reset-defaults").unwrap();
        assert_eq!(resp, "RESET: ok");
        assert!(matches!(rx_cmd.recv_timeout(timeout).unwrap(), ShellCommand::SettingsResetDefaults(_)));

        // 18. settings:profile with name
        let resp = send_socket_command_to(&sock_path, "settings:profile save work").unwrap();
        assert_eq!(resp, "PROFILE: save:Some(\"work\")");
        match rx_cmd.recv_timeout(timeout).unwrap() {
            ShellCommand::SettingsProfile(op, name, _) => {
                assert_eq!(op, "save");
                assert_eq!(name, Some("work".to_string()));
            }
            other => panic!("expected SettingsProfile, got {:?}", other),
        }

        // 19. settings:profile without name
        let resp = send_socket_command_to(&sock_path, "settings:profile list").unwrap();
        assert_eq!(resp, "PROFILE: list:None");
        match rx_cmd.recv_timeout(timeout).unwrap() {
            ShellCommand::SettingsProfile(op, name, _) => {
                assert_eq!(op, "list");
                assert_eq!(name, None);
            }
            other => panic!("expected SettingsProfile, got {:?}", other),
        }

        server.stop();
    }

    #[test]
    fn test_ipc_inspect_command() {
        let sock_path = unique_test_socket_path();
        let (tx_cmd, rx_cmd) = mpsc::channel();
        let mut server = start_ipc_server(sock_path.clone(), move |cmd| {
            let _ = tx_cmd.send(cmd);
            None
        })
        .unwrap();

        let resp = send_socket_command_to(&sock_path, "inspect").unwrap();
        assert!(resp.starts_with('{') && resp.ends_with('}'));
        assert!(resp.contains("\"status\":\"running\""));
        assert!(resp.contains("\"vmrss_mb\":"));
        assert!(resp.contains("\"heap_mb\":"));
        assert!(resp.contains(&format!("\"socket\":\"{}\"", sock_path.display())));

        // Inspect does not dispatch to ShellCommand handler
        assert!(rx_cmd.recv_timeout(Duration::from_millis(50)).is_err());

        server.stop();
    }

    #[test]
    fn test_ipc_unknown_and_malformed_commands() {
        let sock_path = unique_test_socket_path();
        let mut server = start_ipc_server(sock_path.clone(), |_| None).unwrap();

        // 1. Unknown command
        let resp = send_socket_command_to(&sock_path, "unknown_action").unwrap();
        assert_eq!(resp, "ERR: unknown command");

        // 2. Malformed settings:set (missing value)
        let resp = send_socket_command_to(&sock_path, "settings:set missing_val").unwrap();
        assert_eq!(
            resp,
            "ERR: invalid settings:set format (expected: settings:set <key> <val>)"
        );

        // 3. Payload exceeding 64KB limit
        let oversized = "a".repeat(70000);
        let resp = send_socket_command_to(&sock_path, &oversized).unwrap();
        assert_eq!(resp, "ERR: payload exceeds 64KB limit");

        // 4. Nonexistent socket path returns friendly error
        let bad_path = std::env::temp_dir().join(format!("zenith_nonexistent_{}.sock", std::process::id()));
        let _ = fs::remove_file(&bad_path);
        let result = send_socket_command_to(&bad_path, "reload");
        assert!(result.is_err());
        let err_msg = result.unwrap_err().to_string();
        assert!(err_msg.contains("Zenith daemon is not running"));

        server.stop();
    }

    #[test]
    fn test_proc_status_and_statm_parsing() {
        let status_sample = "Name:\tzenith\nState:\tS (sleeping)\nVmRSS:\t   16384 kB\nThreads:\t8\n";
        assert_eq!(parse_vmrss_kb_from_status(status_sample), Some(16384));

        let status_no_vmrss = "Name:\tzenith\nState:\tS (sleeping)\nThreads:\t8\n";
        assert_eq!(parse_vmrss_kb_from_status(status_no_vmrss), None);

        let status_malformed = "VmRSS:\ninvalid\nkB\n";
        assert_eq!(parse_vmrss_kb_from_status(status_malformed), None);

        assert_eq!(parse_vmrss_kb_from_status(""), None);

        let statm_sample = "1000 500 200 100 0 256 0\n";
        assert_eq!(parse_statm_heap_mb(statm_sample), Some(1.0));

        let statm_truncated = "1000 500 200\n";
        assert_eq!(parse_statm_heap_mb(statm_truncated), None);

        let statm_malformed = "1000 500 200 100 0 not_a_number 0\n";
        assert_eq!(parse_statm_heap_mb(statm_malformed), None);

        assert_eq!(parse_statm_heap_mb(""), None);
    }

    #[cfg(target_os = "linux")]
    #[test]
    fn test_linux_read_self_memory_and_vmrss() {
        let vmrss = read_vmrss_kb();
        assert!(vmrss.is_some(), "read_vmrss_kb must return Some on Linux");
        assert!(vmrss.unwrap() > 0, "VmRSS must be greater than 0");

        let (vmrss_mb, heap_mb) = read_self_memory();
        assert!(vmrss_mb > 0.0, "vmrss_mb must be positive on Linux");
        assert!(heap_mb >= 0.0, "heap_mb must be non-negative on Linux");
    }

    #[test]
    fn test_resolve_socket_path_and_send_default() {
        let _lock = ENV_MUTEX.lock().unwrap();

        // 1. Explicit ZENITH_SOCKET_PATH takes absolute precedence
        let custom_path = unique_test_socket_path();
        {
            let _guard = EnvGuard::set("ZENITH_SOCKET_PATH", custom_path.to_str().unwrap());
            assert_eq!(resolve_socket_path(), custom_path);

            // Verify send_socket_command resolves this path and connects successfully
            let mut server = start_ipc_server(custom_path.clone(), |_| None).unwrap();
            let resp = send_socket_command("reload").unwrap();
            assert_eq!(resp, "OK: reload scheduled");
            server.stop();
        }

        // 2. Whitespace in ZENITH_SOCKET_PATH is ignored and falls back
        {
            let _guard = EnvGuard::set("ZENITH_SOCKET_PATH", "   ");
            let fallback = resolve_socket_path();
            assert_ne!(fallback, PathBuf::from("   "));
            assert!(fallback.to_string_lossy().ends_with(".sock"));
        }
    }
}
