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

fn normalize_path_dir(dir: &str) -> &str {
    if dir == "/" {
        "/"
    } else {
        dir.trim_end_matches('/')
    }
}

/// Builds an enriched `PATH` string starting from `current_path` (preserving order without
/// duplicates) and appending standard NixOS/user/system binary directories not yet present.
pub fn build_enriched_path(current_path: Option<&str>, home: Option<&str>, user: Option<&str>) -> String {
    let mut dirs: Vec<String> = Vec::new();
    let mut seen = std::collections::HashSet::new();

    let mut push_unique = |entry: &str| {
        if entry.trim().is_empty() {
            return;
        }
        let norm = normalize_path_dir(entry);
        if norm.is_empty() {
            return;
        }
        if seen.insert(norm.to_string()) {
            dirs.push(entry.to_string());
        }
    };

    if let Some(current) = current_path {
        for entry in current.split(':') {
            push_unique(entry);
        }
    }

    let clean_home = home
        .map(str::trim)
        .map(normalize_path_dir)
        .filter(|h| !h.is_empty() && *h != "/");
    let clean_user = user
        .map(str::trim)
        .filter(|u| !u.is_empty() && !u.contains('/'));

    let mut defaults = Vec::with_capacity(7);
    if let Some(h) = clean_home {
        defaults.push(format!("{h}/.nix-profile/bin"));
    }
    if let Some(u) = clean_user {
        defaults.push(format!("/etc/profiles/per-user/{u}/bin"));
    }
    defaults.push("/run/current-system/sw/bin".to_string());
    if let Some(h) = clean_home {
        defaults.push(format!("{h}/.local/bin"));
    }
    defaults.push("/usr/local/bin".to_string());
    defaults.push("/usr/bin".to_string());
    defaults.push("/bin".to_string());

    for dir in &defaults {
        push_unique(dir);
    }

    dirs.join(":")
}

/// Computes the enriched `PATH` from the current process environment (`PATH`, `HOME`, `USER`).
pub fn enriched_path() -> String {
    let current = std::env::var("PATH").ok();
    let home = std::env::var("HOME").ok();
    let user = std::env::var("USER").ok();
    build_enriched_path(current.as_deref(), home.as_deref(), user.as_deref())
}

/// Updates the process `PATH` with `enriched_path()`.
/// Must be called early during daemon startup before worker threads are spawned.
pub fn ensure_runtime_path() {
    std::env::set_var("PATH", enriched_path());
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

    #[test]
    fn test_build_enriched_path_minimal_nixos() {
        let minimal = "/nix/store/abc-coreutils/bin:/nix/store/def-bash/bin";
        let result = build_enriched_path(Some(minimal), Some("/home/alice"), Some("alice"));
        let entries: Vec<&str> = result.split(':').collect();
        assert_eq!(
            entries,
            vec![
                "/nix/store/abc-coreutils/bin",
                "/nix/store/def-bash/bin",
                "/home/alice/.nix-profile/bin",
                "/etc/profiles/per-user/alice/bin",
                "/run/current-system/sw/bin",
                "/home/alice/.local/bin",
                "/usr/local/bin",
                "/usr/bin",
                "/bin",
            ]
        );
    }

    #[test]
    fn test_build_enriched_path_preserves_order_and_deduplicates() {
        let current = "/custom/first:/run/current-system/sw/bin:/home/alice/.nix-profile/bin:/custom/first:/usr/bin/";
        let result = build_enriched_path(Some(current), Some("/home/alice/"), Some("alice"));
        let entries: Vec<&str> = result.split(':').collect();
        assert_eq!(
            entries,
            vec![
                "/custom/first",
                "/run/current-system/sw/bin",
                "/home/alice/.nix-profile/bin",
                "/usr/bin/",
                "/etc/profiles/per-user/alice/bin",
                "/home/alice/.local/bin",
                "/usr/local/bin",
                "/bin",
            ]
        );
    }

    #[test]
    fn test_build_enriched_path_without_home_and_user() {
        let result = build_enriched_path(Some("/nix/store/x/bin"), None, None);
        let entries: Vec<&str> = result.split(':').collect();
        assert_eq!(
            entries,
            vec![
                "/nix/store/x/bin",
                "/run/current-system/sw/bin",
                "/usr/local/bin",
                "/usr/bin",
                "/bin",
            ]
        );
        assert!(!result.contains("/.nix-profile/bin"));
        assert!(!result.contains("/etc/profiles/per-user//bin"));
        assert!(!result.contains("/.local/bin"));

        let empty_inputs = build_enriched_path(None, Some(""), Some("  "));
        assert_eq!(
            empty_inputs,
            "/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin"
        );
    }
}
