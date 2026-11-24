//! Process management utilities and zombie prevention for Zenith-Shell.

use std::process::Child;

/// Spawns a background thread to wait on a child process and reap it when finished,
/// preventing defunct / zombie processes without blocking the calling thread.
pub fn reap_child(mut child: Child) {
    let _ = std::thread::Builder::new()
        .name("proc-reaper".into())
        .spawn(move || {
            let _ = child.wait();
        });
}

/// Returns the real user ID (UID) of the calling process without scattering `unsafe` blocks.
#[inline]
pub fn current_uid() -> u32 {
    #[cfg(unix)]
    {
        extern "C" {
            fn getuid() -> u32;
        }
        // SAFETY: `getuid()` is a thread-safe POSIX syscall with no preconditions or failure modes.
        unsafe { getuid() }
    }
    #[cfg(not(unix))]
    {
        0
    }
}

/// Checks whether an executable binary exists in `$PATH` (or as a direct path) without spawning `which`.
pub fn command_in_path(bin: &str) -> bool {
    use std::path::Path;

    if bin.is_empty() {
        return false;
    }

    let is_exec = |p: &Path| -> bool {
        let Ok(meta) = std::fs::metadata(p) else {
            return false;
        };
        if !meta.is_file() {
            return false;
        }
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            meta.permissions().mode() & 0o111 != 0
        }
        #[cfg(not(unix))]
        {
            true
        }
    };

    let candidate = Path::new(bin);
    if candidate.components().count() > 1 {
        return is_exec(candidate);
    }

    let Some(paths) = std::env::var_os("PATH") else {
        return false;
    };
    std::env::split_paths(&paths).any(|dir| is_exec(&dir.join(bin)))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::process::Command;

    #[test]
    fn test_reap_child_terminates_cleanly() {
        if let Ok(child) = Command::new("true").spawn() {
            reap_child(child);
            // Give thread a moment to reap
            std::thread::sleep(std::time::Duration::from_millis(50));
        }
    }

    #[test]
    fn test_current_uid_and_command_in_path() {
        let _uid = current_uid();
        assert!(!command_in_path(""));
        assert!(!command_in_path("__zenith_nonexistent_binary_xyz__"));
        assert!(command_in_path("sh") || command_in_path("/bin/sh"));
    }
}
