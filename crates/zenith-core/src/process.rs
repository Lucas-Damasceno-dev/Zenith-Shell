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
}
