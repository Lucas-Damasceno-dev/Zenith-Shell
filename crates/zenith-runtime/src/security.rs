//! Secure memory password buffer and anti-brute-force lockout manager.

/// Opaque password buffer with volatile zeroization on drop and clear.
#[derive(Default)]
pub struct SecurePasswordBuffer {
    bytes: Vec<u8>,
}

impl Drop for SecurePasswordBuffer {
    fn drop(&mut self) {
        self.zeroize();
    }
}

impl SecurePasswordBuffer {
    pub fn new() -> Self {
        Self { bytes: Vec::new() }
    }

    pub fn push_str(&mut self, s: &str) {
        self.bytes.extend_from_slice(s.as_bytes());
    }

    pub fn pop(&mut self) {
        if let Ok(s) = std::str::from_utf8(&self.bytes) {
            if let Some(ch) = s.chars().last() {
                let char_len = ch.len_utf8();
                let new_len = self.bytes.len().saturating_sub(char_len);
                for b in &mut self.bytes[new_len..] {
                    unsafe { std::ptr::write_volatile(b, 0) };
                }
                std::sync::atomic::compiler_fence(std::sync::atomic::Ordering::SeqCst);
                self.bytes.truncate(new_len);
            }
        }
    }

    pub fn zeroize(&mut self) {
        for b in &mut self.bytes {
            unsafe { std::ptr::write_volatile(b, 0) };
        }
        std::sync::atomic::compiler_fence(std::sync::atomic::Ordering::SeqCst);
    }

    pub fn clear(&mut self) {
        self.zeroize();
        self.bytes.clear();
    }

    pub fn len(&self) -> usize {
        std::str::from_utf8(&self.bytes).map(|s| s.chars().count()).unwrap_or(0)
    }

    pub fn is_empty(&self) -> bool {
        self.bytes.is_empty()
    }

    pub fn take_password(&mut self) -> String {
        let res = String::from_utf8_lossy(&self.bytes).to_string();
        self.clear();
        res
    }
}

/// Anti-brute-force rate limiter with exponential backoff lockout after 3 failed attempts.
#[derive(Default)]
pub struct LockoutManager {
    failed_attempts: usize,
    lockout_until: Option<std::time::Instant>,
}

impl LockoutManager {
    pub fn new() -> Self {
        Self {
            failed_attempts: 0,
            lockout_until: None,
        }
    }

    pub fn record_failure(&mut self) -> u64 {
        self.failed_attempts += 1;
        if self.failed_attempts >= 3 {
            let exponent = (self.failed_attempts - 3).min(5);
            let delay_secs = (2u64.pow(exponent as u32)).min(30);
            let until = std::time::Instant::now() + std::time::Duration::from_secs(delay_secs);
            self.lockout_until = Some(until);
            delay_secs
        } else {
            0
        }
    }

    pub fn record_success(&mut self) {
        self.failed_attempts = 0;
        self.lockout_until = None;
    }

    pub fn is_locked_out(&self) -> bool {
        if let Some(until) = self.lockout_until {
            std::time::Instant::now() < until
        } else {
            false
        }
    }

    pub fn remaining_lockout_secs(&self) -> u64 {
        if let Some(until) = self.lockout_until {
            let now = std::time::Instant::now();
            if until > now {
                return (until - now).as_secs() + 1;
            }
        }
        0
    }
}
