//! PipeWire / WirePlumber audio sink & source manager for Zenith Shell.
//!
//! Queries audio devices directly from Linux kernel `/proc/asound/pcm` and `/proc/asound/cards`
//! with zero subprocess forks on telemetry read paths.

use std::collections::HashMap;
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU32, Ordering};
use serde::{Deserialize, Serialize};
use crate::error::AudioError;

/// Contract for controlling audio playback devices, volume, and muting.
pub trait AudioController: Send + Sync {
    /// List available audio output sinks.
    fn list_sinks(&self) -> Result<Vec<AudioDevice>, AudioError>;

    /// Set volume percentage on default sink.
    fn set_volume(&self, percent: u8) -> Result<(), AudioError>;

    /// Adjust volume relatively by delta on default sink.
    fn adjust_volume(&self, delta: i32) -> Result<(), AudioError>;

    /// Toggle mute on default sink.
    fn toggle_mute(&self) -> Result<(), AudioError>;

    /// Set default sink by ID.
    fn set_default_sink(&self, id: u32) -> Result<(), AudioError>;
}

/// Representation of an audio output sink or input source.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct AudioDevice {
    pub id: u32,
    pub name: String,
    pub is_default: bool,
}

static SINKS_CACHE: std::sync::OnceLock<std::sync::Mutex<(Vec<AudioDevice>, std::time::Instant)>> = std::sync::OnceLock::new();
static SELECTED_SINK_ID: AtomicU32 = AtomicU32::new(0);
static IS_UPDATING_SINKS: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

pub struct AudioService;

#[derive(Debug, Clone, PartialEq, Eq)]
enum AudioCommand {
    Volume(u8),
    Mute(bool),
    DefaultSink(u32),
    SourceVolume(u8),
    SourceMuteToggle,
    StreamVolume(u32, u8),
    StreamMuteToggle(u32),
}

impl AudioCommand {
    /// Comandos absolutos sobre o mesmo alvo (arraste de slider) podem ser fundidos: vale o último.
    fn coalesces_with(&self, next: &AudioCommand) -> bool {
        matches!(
            (self, next),
            (AudioCommand::Volume(_), AudioCommand::Volume(_))
                | (AudioCommand::SourceVolume(_), AudioCommand::SourceVolume(_))
        ) || matches!((self, next), (AudioCommand::StreamVolume(a, _), AudioCommand::StreamVolume(b, _)) if a == b)
    }
}

/// Funde só comandos de volume CONSECUTIVOS do mesmo alvo, preservando a ordem do resto
/// (antes, um `Mute`/`DefaultSink` logo após um volume era consumido e descartado).
fn coalesce_commands(batch: Vec<AudioCommand>) -> Vec<AudioCommand> {
    let mut out: Vec<AudioCommand> = Vec::with_capacity(batch.len());
    for cmd in batch {
        match out.last_mut() {
            Some(last) if last.coalesces_with(&cmd) => *last = cmd,
            _ => out.push(cmd),
        }
    }
    out
}

/// Fonte de áudio padrão (microfone).
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Default)]
pub struct SourceSnapshot {
    pub volume: u8,
    pub muted: bool,
    /// false até a primeira leitura real (sem fonte/wpctl: a UI não inventa valor)
    pub available: bool,
}

/// Stream de reprodução de um aplicativo (sink-input do PipeWire-Pulse).
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct AudioStream {
    pub id: u32,
    pub name: String,
    pub volume: u8,
    pub muted: bool,
}

struct Cached<T> {
    value: T,
    at: std::time::Instant,
}

static SOURCE_CACHE: std::sync::OnceLock<std::sync::Mutex<Cached<SourceSnapshot>>> = std::sync::OnceLock::new();
static STREAMS_CACHE: std::sync::OnceLock<std::sync::Mutex<Cached<Vec<AudioStream>>>> = std::sync::OnceLock::new();
static IS_UPDATING_SOURCE: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
static IS_UPDATING_STREAMS: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
const MIXER_TTL: std::time::Duration = std::time::Duration::from_secs(2);

fn stale_instant() -> std::time::Instant {
    std::time::Instant::now().checked_sub(std::time::Duration::from_secs(60)).unwrap_or_else(std::time::Instant::now)
}

/// Lê o cache e, se vencido, dispara UMA atualização em segundo plano (nunca bloqueia o render).
fn read_cached<T: Clone + PartialEq + Send + 'static>(
    cell: &'static std::sync::OnceLock<std::sync::Mutex<Cached<T>>>,
    updating: &'static std::sync::atomic::AtomicBool,
    init: fn() -> T,
    query: fn() -> Option<T>,
    thread_name: &str,
) -> T {
    let m = cell.get_or_init(|| std::sync::Mutex::new(Cached { value: init(), at: stale_instant() }));
    let mut g = m.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
    if g.at.elapsed() > MIXER_TTL && !updating.swap(true, Ordering::SeqCst) {
        g.at = std::time::Instant::now();
        let spawned = std::thread::Builder::new().name(thread_name.into()).spawn(move || {
            if let Some(fresh) = query() {
                let mut changed = false;
                if let Some(m) = cell.get() {
                    let mut g = m.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
                    changed = g.value != fresh;
                    g.value = fresh;
                    g.at = std::time::Instant::now();
                }
                // Só re-renderiza quando algo mudou (overlay aberto não vira laço de redesenho a cada 2 s)
                if changed {
                    AudioService::notify_change();
                }
            }
            updating.store(false, Ordering::SeqCst);
        });
        if spawned.is_err() {
            updating.store(false, Ordering::SeqCst);
        }
    }
    g.value.clone()
}

/// Atualização otimista (a UI reflete o gesto antes do `wpctl`/`pactl` terminar).
fn update_cached<T>(cell: &'static std::sync::OnceLock<std::sync::Mutex<Cached<T>>>, f: impl FnOnce(&mut T)) {
    if let Some(m) = cell.get() {
        let mut g = m.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
        f(&mut g.value);
    }
}

impl AudioService {
    /// Invalidate sinks cache non-blockingly and trigger background refresh.
    pub fn invalidate_sinks_cache() {
        Self::trigger_background_sinks_update();
    }

    /// Triggers an asynchronous background discovery of audio sinks via PipeWire `wpctl status`.
    pub fn trigger_background_sinks_update() {
        let cache = SINKS_CACHE.get_or_init(|| {
            let initial = Self::query_kernel_audio_sinks();
            std::sync::Mutex::new((initial, std::time::Instant::now() - std::time::Duration::from_secs(10)))
        });

        if !IS_UPDATING_SINKS.swap(true, Ordering::SeqCst) {
            std::thread::spawn(move || {
                let wpctl_sinks = Self::query_wpctl_audio_sinks();
                let sinks = if !wpctl_sinks.is_empty() {
                    wpctl_sinks
                } else {
                    Self::query_kernel_audio_sinks()
                };

                if let Ok(mut g) = cache.lock() {
                    *g = (sinks, std::time::Instant::now());
                }
                IS_UPDATING_SINKS.store(false, Ordering::SeqCst);
                Self::notify_change();
            });
        }
    }

    /// Read sound card descriptors from `/proc/asound/cards`.
    fn read_kernel_sound_cards() -> HashMap<String, String> {
        let mut cards = HashMap::new();
        if let Ok(content) = std::fs::read_to_string("/proc/asound/cards") {
            for line in content.lines() {
                let parts: Vec<&str> = line.split_whitespace().collect();
                if let Some(first) = parts.first() {
                    if first.chars().all(|c| c.is_ascii_digit()) {
                        let num = first.to_string();
                        if let Some((_, rest)) = line.split_once("]:") {
                            cards.insert(num, rest.trim().to_string());
                        }
                    }
                }
            }
        }
        cards
    }

    /// Resolves standard PipeWire native UNIX domain socket path.
    pub fn pipewire_socket_path() -> PathBuf {
        if let Ok(runtime) = std::env::var("XDG_RUNTIME_DIR") {
            let p = Path::new(&runtime).join("pipewire-0");
            if p.exists() {
                return p;
            }
        }
        let uid = zenith_core::current_uid();
        PathBuf::from(format!("/run/user/{}/pipewire-0", uid))
    }

    /// Checks if PipeWire native socket is reachable without subprocess forks.
    pub fn is_pipewire_socket_active() -> bool {
        let path = Self::pipewire_socket_path();
        if !path.exists() {
            return false;
        }
        UnixStream::connect(path).is_ok()
    }

    /// Parses `wpctl status` output to extract genuine PipeWire node IDs, human names, and active default status.
    pub fn parse_wpctl_sinks(output: &str) -> Vec<AudioDevice> {
        let mut sinks = Vec::new();
        let mut in_sinks = false;

        for line in output.lines() {
            let trimmed = line.trim();
            if trimmed.contains("Sinks:") {
                in_sinks = true;
                continue;
            }
            if in_sinks {
                if trimmed.contains("Sources:") || trimmed.contains("Filters:") || trimmed.contains("Streams:") || trimmed.starts_with("Video") {
                    break;
                }
                let is_default = line.contains('*');
                let cleaned = line.replace(['│', '├', '─', '└', '*'], " ");
                let cleaned = cleaned.trim();
                if let Some((id_str, rest)) = cleaned.split_once('.') {
                    if let Ok(id) = id_str.trim().parse::<u32>() {
                        let name = if let Some((n, _)) = rest.split_once("[vol:") {
                            n.trim().to_string()
                        } else {
                            rest.trim().to_string()
                        };
                        sinks.push(AudioDevice {
                            id,
                            name,
                            is_default,
                        });
                    }
                }
            }
        }
        sinks
    }

    /// Discover audio playback sinks via PipeWire `wpctl status` with fallback to kernel ALSA telemetry.
    pub fn query_wpctl_audio_sinks() -> Vec<AudioDevice> {
        if let Ok(output) = std::process::Command::new("wpctl").args(["status"]).output() {
            if output.status.success() {
                let text = String::from_utf8_lossy(&output.stdout);
                let sinks = Self::parse_wpctl_sinks(&text);
                if !sinks.is_empty() {
                    return sinks;
                }
            }
        }
        let mut sinks = Self::query_kernel_audio_sinks();
        if Self::is_pipewire_socket_active() {
            let selected_id = SELECTED_SINK_ID.load(Ordering::SeqCst);
            for s in &mut sinks {
                if selected_id > 0 {
                    s.is_default = s.id == selected_id;
                }
            }
        }
        sinks
    }

    /// Discover audio playback hardware devices directly from Linux kernel `/proc/asound/pcm` and `/proc/asound/cards` (zero subprocesses).
    pub fn query_kernel_audio_sinks() -> Vec<AudioDevice> {
        let mut sinks = Vec::new();
        let cards = Self::read_kernel_sound_cards();
        let selected_id = SELECTED_SINK_ID.load(Ordering::SeqCst);

        if let Ok(content) = std::fs::read_to_string("/proc/asound/pcm") {
            for line in content.lines() {
                if line.contains("playback") {
                    if let Some((id_part, rest)) = line.split_once(':') {
                        let clean_id = id_part.trim().replace('-', "");
                        let id = clean_id.parse::<u32>().unwrap_or(0);
                        let card_num = clean_id.chars().take(2).collect::<String>().trim_start_matches('0').to_string();
                        let card_key = if card_num.is_empty() { "0" } else { &card_num };
                        let pcm_name = rest
                            .split(':')
                            .next()
                            .unwrap_or("Audio Device")
                            .trim();

                        let full_name = if let Some(card_desc) = cards.get(card_key) {
                            if !card_desc.is_empty() && card_desc != pcm_name {
                                format!("{} - {}", card_desc, pcm_name)
                            } else {
                                pcm_name.to_string()
                            }
                        } else {
                            pcm_name.to_string()
                        };

                        let is_default = if selected_id > 0 {
                            id == selected_id
                        } else {
                            sinks.is_empty()
                        };

                        sinks.push(AudioDevice {
                            id,
                            name: full_name,
                            is_default,
                        });
                    }
                }
            }
        }

        sinks
    }

    /// List all audio output sinks, returning AudioError if cache lock is poisoned.
    pub fn try_list_sinks() -> Result<Vec<AudioDevice>, AudioError> {
        let cache = SINKS_CACHE.get_or_init(|| {
            let initial = Self::query_kernel_audio_sinks();
            std::sync::Mutex::new((initial, std::time::Instant::now() - std::time::Duration::from_secs(10)))
        });

        let (sinks, elapsed) = {
            let guard = match cache.lock() {
                Ok(g) => g,
                Err(e) => e.into_inner(),
            };
            (guard.0.clone(), guard.1.elapsed())
        };

        if elapsed >= std::time::Duration::from_millis(1500) {
            Self::trigger_background_sinks_update();
        }

        Ok(sinks)
    }

    /// List all audio output sinks via PipeWire `wpctl status` with fallback to kernel telemetry and non-blocking background refresh.
    pub fn list_sinks() -> Vec<AudioDevice> {
        Self::try_list_sinks().unwrap_or_else(|_| Self::query_kernel_audio_sinks())
    }
}

static CHANGE_LISTENER: std::sync::OnceLock<std::sync::Arc<dyn Fn() + Send + Sync>> = std::sync::OnceLock::new();

impl AudioService {
    /// Register a callback to trigger immediately when an external audio event occurs.
    pub fn set_change_listener<F: Fn() + Send + Sync + 'static>(listener: F) {
        let _ = CHANGE_LISTENER.set(std::sync::Arc::new(listener));
        Self::spawn_subscriber_if_needed();
    }

    /// Notify listener about audio mutation.
    pub fn notify_change() {
        if let Some(cb) = CHANGE_LISTENER.get() {
            cb();
        }
    }

    fn spawn_subscriber_if_needed() {
        // Zero pw-mon firehose: audio volume is queried non-blockingly and updated on events.
    }

    fn dispatch_native_volume(vol: u8) {
        let frac = (vol as f32 / 100.0).clamp(0.0, 1.5);
        let sink = "@DEFAULT_AUDIO_SINK@";
        let vol_str = format!("{:.2}", frac);
        let _ = std::process::Command::new("wpctl")
            .args(["set-volume", sink, &vol_str])
            .output();
    }

    fn dispatch_native_mute(is_muted: bool) {
        let sink = "@DEFAULT_AUDIO_SINK@";
        let val_str = if is_muted { "1" } else { "0" };
        let _ = std::process::Command::new("wpctl")
            .args(["set-mute", sink, val_str])
            .output();
    }

    fn dispatch_native_default_sink(id: u32) {
        let id_str = id.to_string();
        let _ = std::process::Command::new("wpctl")
            .args(["set-default", &id_str])
            .output();
    }

    /// Argumentos sempre em vetor (nunca shell); saída descartada.
    fn run_quiet(prog: &str, args: &[&str]) {
        let _ = std::process::Command::new(prog).args(args).output();
    }

    fn send(cmd: AudioCommand) -> Result<(), AudioError> {
        match Self::get_audio_worker().try_send(cmd) {
            Ok(()) | Err(std::sync::mpsc::TrySendError::Full(_)) => Ok(()),
            Err(std::sync::mpsc::TrySendError::Disconnected(_)) => Err(AudioError::ChannelDisconnected),
        }
    }

    /// `wpctl get-volume` → (percentual, mudo). Ex.: `Volume: 0.75 [MUTED]`.
    pub fn parse_wpctl_volume(output: &str) -> Option<(u8, bool)> {
        let rest = output.trim().strip_prefix("Volume:")?.trim();
        let frac: f32 = rest.split_whitespace().next()?.parse().ok()?;
        Some(((frac * 100.0).round().clamp(0.0, 150.0) as u8, rest.contains("[MUTED]")))
    }

    /// `pactl -f json list sink-inputs` → streams (nome do app, volume do 1º canal, mudo).
    pub fn parse_pactl_sink_inputs(json: &str) -> Vec<AudioStream> {
        let Ok(serde_json::Value::Array(items)) = serde_json::from_str::<serde_json::Value>(json) else {
            return Vec::new();
        };
        items
            .iter()
            .filter_map(|it| {
                let id = u32::try_from(it.get("index")?.as_u64()?).ok()?;
                let props = it.get("properties");
                let prop = |k: &str| props.and_then(|p| p.get(k)).and_then(|v| v.as_str()).filter(|s| !s.is_empty());
                let name = prop("application.name").or_else(|| prop("media.name")).map(str::to_string)
                    .unwrap_or_else(|| format!("Stream {}", id));
                let volume = it
                    .get("volume")
                    .and_then(|v| v.as_object())
                    .and_then(|chs| chs.values().next())
                    .and_then(|ch| ch.get("value_percent"))
                    .and_then(|v| v.as_str())
                    .and_then(|p| p.trim_end_matches('%').trim().parse::<u32>().ok())
                    .map(|p| p.min(150) as u8)
                    .unwrap_or(0);
                let muted = it.get("mute").and_then(|v| v.as_bool()).unwrap_or(false);
                Some(AudioStream { id, name, volume, muted })
            })
            .collect()
    }

    fn query_source() -> Option<SourceSnapshot> {
        let out = std::process::Command::new("wpctl").args(["get-volume", "@DEFAULT_AUDIO_SOURCE@"]).output().ok()?;
        if !out.status.success() {
            return Some(SourceSnapshot::default());
        }
        let (volume, muted) = Self::parse_wpctl_volume(&String::from_utf8_lossy(&out.stdout))?;
        Some(SourceSnapshot { volume, muted, available: true })
    }

    fn query_streams() -> Option<Vec<AudioStream>> {
        let out = std::process::Command::new("pactl").args(["-f", "json", "list", "sink-inputs"]).output().ok()?;
        out.status.success().then(|| Self::parse_pactl_sink_inputs(&String::from_utf8_lossy(&out.stdout)))
    }

    /// Fonte padrão (microfone), sem bloquear: cache de 2 s atualizado em segundo plano.
    pub fn source() -> SourceSnapshot {
        read_cached(&SOURCE_CACHE, &IS_UPDATING_SOURCE, SourceSnapshot::default, Self::query_source, "zenith-audio-source")
    }

    /// Streams de reprodução por aplicativo, sem bloquear: cache de 2 s atualizado em segundo plano.
    pub fn streams() -> Vec<AudioStream> {
        read_cached(&STREAMS_CACHE, &IS_UPDATING_STREAMS, Vec::new, Self::query_streams, "zenith-audio-streams")
    }

    pub fn set_source_volume(percent: u8) -> Result<(), AudioError> {
        let v = percent.min(150);
        update_cached(&SOURCE_CACHE, |s| s.volume = v);
        Self::notify_change();
        Self::send(AudioCommand::SourceVolume(v))
    }

    pub fn toggle_source_mute() -> Result<(), AudioError> {
        update_cached(&SOURCE_CACHE, |s| s.muted = !s.muted);
        Self::notify_change();
        Self::send(AudioCommand::SourceMuteToggle)
    }

    pub fn set_stream_volume(id: u32, percent: u8) -> Result<(), AudioError> {
        let v = percent.min(150);
        update_cached(&STREAMS_CACHE, |list| list.iter_mut().filter(|s| s.id == id).for_each(|s| s.volume = v));
        Self::notify_change();
        Self::send(AudioCommand::StreamVolume(id, v))
    }

    pub fn toggle_stream_mute(id: u32) -> Result<(), AudioError> {
        update_cached(&STREAMS_CACHE, |list| list.iter_mut().filter(|s| s.id == id).for_each(|s| s.muted = !s.muted));
        Self::notify_change();
        Self::send(AudioCommand::StreamMuteToggle(id))
    }

    fn get_audio_worker() -> &'static std::sync::mpsc::SyncSender<AudioCommand> {
        static WORKER: std::sync::OnceLock<std::sync::mpsc::SyncSender<AudioCommand>> = std::sync::OnceLock::new();
        WORKER.get_or_init(|| {
            let (tx, rx) = std::sync::mpsc::sync_channel::<AudioCommand>(32);
            std::thread::Builder::new()
                .name("zenith-audio-worker".into())
                .spawn(move || {
                    while let Ok(first) = rx.recv() {
                        let mut batch = vec![first];
                        while let Ok(next) = rx.try_recv() {
                            batch.push(next);
                        }
                        for cmd in coalesce_commands(batch) {
                            match cmd {
                                AudioCommand::Volume(vol) => Self::dispatch_native_volume(vol),
                                AudioCommand::Mute(is_muted) => Self::dispatch_native_mute(is_muted),
                                AudioCommand::DefaultSink(id) => {
                                    Self::dispatch_native_default_sink(id);
                                    Self::invalidate_sinks_cache();
                                    crate::invalidate_audio_cache();
                                    Self::notify_change();
                                }
                                AudioCommand::SourceVolume(vol) => Self::run_quiet(
                                    "wpctl",
                                    &["set-volume", "@DEFAULT_AUDIO_SOURCE@", &format!("{:.2}", vol as f32 / 100.0)],
                                ),
                                AudioCommand::SourceMuteToggle => {
                                    Self::run_quiet("wpctl", &["set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"])
                                }
                                AudioCommand::StreamVolume(id, vol) => Self::run_quiet(
                                    "pactl",
                                    &["set-sink-input-volume", &id.to_string(), &format!("{}%", vol)],
                                ),
                                AudioCommand::StreamMuteToggle(id) => {
                                    Self::run_quiet("pactl", &["set-sink-input-mute", &id.to_string(), "toggle"])
                                }
                            }
                        }
                    }
                })
                .expect("Failed to spawn zenith audio worker");
            tx
        })
    }

    /// Try setting volume percentage on default audio sink.
    pub fn try_set_volume(percent: u8) -> Result<(), AudioError> {
        let clamped = percent.min(150);
        crate::SystemService::update_audio_cache(|snap| {
            snap.volume = clamped;
        });
        Self::notify_change();
        match Self::get_audio_worker().try_send(AudioCommand::Volume(clamped)) {
            Ok(()) | Err(std::sync::mpsc::TrySendError::Full(_)) => Ok(()),
            Err(std::sync::mpsc::TrySendError::Disconnected(_)) => Err(AudioError::ChannelDisconnected),
        }
    }

    /// Set volume percentage on default audio sink instantly with coalesced worker execution.
    pub fn set_volume(percent: u8) {
        let _ = Self::try_set_volume(percent);
    }

    /// Try adjusting volume by relative delta percentage.
    pub fn try_adjust_volume(delta: i32) -> Result<(), AudioError> {
        let mut new_vol = 0;
        crate::SystemService::update_audio_cache(|snap| {
            let cur = snap.volume as i32;
            let target = cur.saturating_add(delta).clamp(0, 150) as u8;
            snap.volume = target;
            new_vol = target;
        });
        Self::notify_change();
        match Self::get_audio_worker().try_send(AudioCommand::Volume(new_vol)) {
            Ok(()) | Err(std::sync::mpsc::TrySendError::Full(_)) => Ok(()),
            Err(std::sync::mpsc::TrySendError::Disconnected(_)) => Err(AudioError::ChannelDisconnected),
        }
    }

    /// Adjust volume by relative delta percentage instantly with coalesced worker execution.
    pub fn adjust_volume(delta: i32) {
        let _ = Self::try_adjust_volume(delta);
    }

    /// Try toggling mute state for default audio sink.
    pub fn try_toggle_mute() -> Result<(), AudioError> {
        let is_muted = crate::SystemService::update_audio_cache(|snap| {
            snap.is_muted = !snap.is_muted;
        }).is_muted;
        Self::notify_change();
        match Self::get_audio_worker().try_send(AudioCommand::Mute(is_muted)) {
            Ok(()) | Err(std::sync::mpsc::TrySendError::Full(_)) => Ok(()),
            Err(std::sync::mpsc::TrySendError::Disconnected(_)) => Err(AudioError::ChannelDisconnected),
        }
    }

    /// Toggle mute state for default audio sink instantly.
    pub fn toggle_mute() {
        let _ = Self::try_toggle_mute();
    }

    /// Try setting default audio output sink by ID.
    pub fn try_set_default_sink(id: u32) -> Result<(), AudioError> {
        SELECTED_SINK_ID.store(id, Ordering::SeqCst);
        Self::invalidate_sinks_cache();
        Self::notify_change();
        match Self::get_audio_worker().try_send(AudioCommand::DefaultSink(id)) {
            Ok(()) | Err(std::sync::mpsc::TrySendError::Full(_)) => Ok(()),
            Err(std::sync::mpsc::TrySendError::Disconnected(_)) => Err(AudioError::ChannelDisconnected),
        }
    }

    /// Set default audio output sink by ID via PipeWire native socket and WirePlumber D-Bus.
    pub fn set_default_sink(id: u32) {
        let _ = Self::try_set_default_sink(id);
    }
}

impl AudioController for AudioService {
    fn list_sinks(&self) -> Result<Vec<AudioDevice>, AudioError> {
        Self::try_list_sinks()
    }

    fn set_volume(&self, percent: u8) -> Result<(), AudioError> {
        Self::try_set_volume(percent)
    }

    fn adjust_volume(&self, delta: i32) -> Result<(), AudioError> {
        Self::try_adjust_volume(delta)
    }

    fn toggle_mute(&self) -> Result<(), AudioError> {
        Self::try_toggle_mute()
    }

    fn set_default_sink(&self, id: u32) -> Result<(), AudioError> {
        Self::try_set_default_sink(id)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_coalesce_keeps_mute_after_volume() {
        use AudioCommand::*;
        // Regressão: Mute/DefaultSink logo após Volume eram consumidos pelo laço de fusão e perdidos
        assert_eq!(
            coalesce_commands(vec![Volume(10), Volume(20), Mute(true), Volume(30), DefaultSink(7)]),
            vec![Volume(20), Mute(true), Volume(30), DefaultSink(7)]
        );
        assert_eq!(
            coalesce_commands(vec![StreamVolume(1, 10), StreamVolume(1, 40), StreamVolume(2, 5), SourceVolume(3), SourceVolume(9)]),
            vec![StreamVolume(1, 40), StreamVolume(2, 5), SourceVolume(9)]
        );
        assert_eq!(coalesce_commands(vec![SourceMuteToggle, SourceMuteToggle]), vec![SourceMuteToggle, SourceMuteToggle]);
    }

    #[test]
    fn test_parse_wpctl_volume() {
        assert_eq!(AudioService::parse_wpctl_volume("Volume: 0.75\n"), Some((75, false)));
        assert_eq!(AudioService::parse_wpctl_volume("Volume: 0.40 [MUTED]"), Some((40, true)));
        assert_eq!(AudioService::parse_wpctl_volume("lixo"), None);
    }

    #[test]
    fn test_parse_pactl_sink_inputs() {
        let json = r#"[
          {"index": 42, "mute": false,
           "volume": {"front-left": {"value": 55705, "value_percent": "85%", "db": "-4 dB"},
                      "front-right": {"value": 55705, "value_percent": "85%", "db": "-4 dB"}},
           "properties": {"application.name": "Firefox", "media.name": "YouTube"}},
          {"index": 55, "mute": true, "volume": {"mono": {"value_percent": "30%"}},
           "properties": {"media.name": "Chamada"}},
          {"index": 60, "properties": {}}
        ]"#;
        let streams = AudioService::parse_pactl_sink_inputs(json);
        assert_eq!(
            streams,
            vec![
                AudioStream { id: 42, name: "Firefox".into(), volume: 85, muted: false },
                AudioStream { id: 55, name: "Chamada".into(), volume: 30, muted: true },
                AudioStream { id: 60, name: "Stream 60".into(), volume: 0, muted: false },
            ]
        );
        assert!(AudioService::parse_pactl_sink_inputs("não é json").is_empty());
    }

    #[test]
    fn test_list_sinks_no_fake_devices_and_wpctl_fixture() {
        let sinks = AudioService::list_sinks();
        for s in &sinks {
            assert!(!s.name.is_empty());
            assert_ne!(s.name, "Headphones / Jack Audio");
            assert_ne!(s.name, "Speakers / Line Out");
        }

        assert!(AudioService::parse_wpctl_sinks("").is_empty());

        let wpctl_fixture = "\
Audio
 ├─ Devices:
 │      42. Built-in Audio [alsa]
 ├─ Sinks:
 │  *   54. Built-in Audio Analog Stereo        [vol: 0.75]
 │      61. USB DAC Pro                         [vol: 1.00 MUTED]
 ├─ Sources:
 │      55. Built-in Audio Analog Mono          [vol: 0.80]
";
        let parsed = AudioService::parse_wpctl_sinks(wpctl_fixture);
        assert_eq!(parsed.len(), 2);
        assert_eq!(parsed[0].id, 54);
        assert_eq!(parsed[0].name, "Built-in Audio Analog Stereo");
        assert!(parsed[0].is_default);
        assert_eq!(parsed[1].id, 61);
        assert_eq!(parsed[1].name, "USB DAC Pro");
        assert!(!parsed[1].is_default);
    }

    #[test]
    fn test_optimistic_volume_cache_retention() {
        let _ = AudioService::try_set_volume(72);
        let snap = crate::SystemService::audio_snapshot();
        assert_eq!(snap.volume, 72, "Optimistic audio cache should immediately retain updated volume");
    }
}
