//! Deterministic debouncer/coalescer for filesystem hot-reload bursts.

use std::time::{Duration, Instant};

/// Default quiet period after the last filesystem event before triggering a reload.
pub const DEFAULT_QUIET_WINDOW: Duration = Duration::from_millis(60);

/// Default upper bound from the first pending event to prevent starvation during continuous writes.
pub const DEFAULT_MAX_WAIT: Duration = Duration::from_millis(250);

/// Coalesces bursts of hot-reload events (e.g. `git pull`, Syncthing, `matugen`) into a single reload.
///
/// A pending reload fires at `min(last_seen + quiet_window, first_seen + max_wait)`.
#[derive(Debug, Clone, Copy)]
pub struct ReloadCoalescer {
    quiet_window: Duration,
    max_wait: Duration,
    first_seen: Option<Instant>,
    last_seen: Option<Instant>,
}

impl ReloadCoalescer {
    /// Creates a new coalescer with explicit quiet window and maximum wait cap.
    pub fn new(quiet_window: Duration, max_wait: Duration) -> Self {
        Self {
            quiet_window,
            max_wait,
            first_seen: None,
            last_seen: None,
        }
    }

    /// Creates a coalescer tuned for filesystem watchers (`60ms` quiet window, `250ms` max wait).
    pub fn default_fs() -> Self {
        Self::new(DEFAULT_QUIET_WINDOW, DEFAULT_MAX_WAIT)
    }

    /// Records a file modification event at `now`, keeping `first_seen` anchored for `max_wait`.
    pub fn mark_at(&mut self, now: Instant) {
        self.first_seen.get_or_insert(now);
        self.last_seen = Some(now);
    }

    /// Returns `true` when at least one unconsumed event is pending.
    pub fn is_pending(&self) -> bool {
        self.first_seen.is_some()
    }

    /// Returns the remaining duration until the pending reload should fire, or `None` when idle.
    pub fn time_until_fire(&self, now: Instant) -> Option<Duration> {
        let (first, last) = (self.first_seen?, self.last_seen?);
        let quiet_target = last.checked_add(self.quiet_window);
        let max_target = first.checked_add(self.max_wait);
        let target = match (quiet_target, max_target) {
            (Some(q), Some(m)) => q.min(m),
            (Some(q), None) => q,
            (None, Some(m)) => m,
            (None, None) => return Some(Duration::MAX),
        };
        Some(target.saturating_duration_since(now))
    }

    /// Consumes the pending state and returns `true` once the coalescer deadline has elapsed.
    pub fn take_ready(&mut self, now: Instant) -> bool {
        if self.time_until_fire(now) == Some(Duration::ZERO) {
            self.cancel();
            true
        } else {
            false
        }
    }

    /// Clears any pending reload without firing (e.g. after a full script or config reload succeeded).
    pub fn cancel(&mut self) {
        self.first_seen = None;
        self.last_seen = None;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_idle_returns_none_and_false() {
        let mut c = ReloadCoalescer::default_fs();
        let now = Instant::now();

        assert!(!c.is_pending());
        assert_eq!(c.time_until_fire(now), None);
        assert!(!c.take_ready(now));
        assert!(!c.take_ready(now + Duration::from_secs(10)));
    }

    #[test]
    fn test_single_event_fires_after_quiet_window() {
        let mut c = ReloadCoalescer::default_fs();
        let t0 = Instant::now();

        c.mark_at(t0);
        assert!(c.is_pending());
        assert_eq!(c.time_until_fire(t0), Some(Duration::from_millis(60)));
        assert!(!c.take_ready(t0 + Duration::from_millis(59)));
        assert_eq!(
            c.time_until_fire(t0 + Duration::from_millis(59)),
            Some(Duration::from_millis(1))
        );
        assert!(c.take_ready(t0 + Duration::from_millis(60)));
        assert!(!c.is_pending());
        assert_eq!(c.time_until_fire(t0 + Duration::from_millis(60)), None);
        assert!(!c.take_ready(t0 + Duration::from_millis(60)));
    }

    #[test]
    fn test_burst_of_25_events_coalesces_into_single_reload() {
        let mut c = ReloadCoalescer::default_fs();
        let t0 = Instant::now();
        let mut fires = 0usize;

        for i in 0..25u32 {
            let t = t0 + Duration::from_millis(5 * u64::from(i));
            c.mark_at(t);
            if c.take_ready(t) {
                fires += 1;
            }
        }

        let t_last = t0 + Duration::from_millis(5 * 24);
        assert_eq!(fires, 0);
        assert!(c.is_pending());
        assert_eq!(
            c.time_until_fire(t_last + Duration::from_millis(59)),
            Some(Duration::from_millis(1))
        );
        assert!(!c.take_ready(t_last + Duration::from_millis(59)));

        if c.take_ready(t_last + Duration::from_millis(60)) {
            fires += 1;
        }
        assert_eq!(fires, 1);
        assert!(!c.is_pending());
        assert!(!c.take_ready(t_last + Duration::from_millis(500)));
    }

    #[test]
    fn test_continuous_stream_capped_by_max_wait() {
        let mut c = ReloadCoalescer::default_fs();
        let t0 = Instant::now();

        for step in 0..=6u64 {
            let t = t0 + Duration::from_millis(step * 40);
            c.mark_at(t);
            assert!(!c.take_ready(t), "should not fire before max_wait at {step}");
        }

        // Last event was at 240ms, so quiet_window would wait until 300ms; max_wait caps at 250ms.
        let t_last = t0 + Duration::from_millis(240);
        assert_eq!(c.time_until_fire(t_last), Some(Duration::from_millis(10)));
        assert!(!c.take_ready(t0 + Duration::from_millis(249)));
        assert_eq!(
            c.time_until_fire(t0 + Duration::from_millis(250)),
            Some(Duration::ZERO)
        );
        assert!(c.take_ready(t0 + Duration::from_millis(250)));
        assert!(!c.is_pending());

        // Subsequent event opens a fresh window anchored at its own timestamp.
        let t_next = t0 + Duration::from_millis(260);
        c.mark_at(t_next);
        assert_eq!(c.time_until_fire(t_next), Some(Duration::from_millis(60)));
    }

    #[test]
    fn test_cancel_clears_pending_state() {
        let mut c = ReloadCoalescer::default_fs();
        let t0 = Instant::now();

        c.mark_at(t0);
        assert!(c.is_pending());
        assert_eq!(c.time_until_fire(t0), Some(Duration::from_millis(60)));

        c.cancel();
        assert!(!c.is_pending());
        assert_eq!(c.time_until_fire(t0 + Duration::from_millis(100)), None);
        assert!(!c.take_ready(t0 + Duration::from_millis(100)));
    }
}
