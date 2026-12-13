//! DualSense haptics (`LARP_DS_HAPTICS`, default on when a PlayStation
//! controller is detected; `0` disables): the PS5 build's haptic sounds,
//! played on the controller's actuators. Ported from lobomfz/VIctory-xmem#273
//! (`crates/victory-loader/src/haptics.rs`, f9b5585), Windows only.
//!
//! Sounds meant for the pad's actuators carry effect route 7, which both
//! builds' mixers send to the `PadHaptics` mix group. A mix group is one of
//! the title's software submixes: per channel, a buffer of 256 floats each
//! mixer frame (pointers at group+0x670, channel count at group+0x7d0). The
//! PS5 build hands that stereo submix to its pad's haptics port; the Xbox
//! build makes the same group but gives it no output (no sends, nothing at
//! group+0x7b0), so it reaches no speaker.
//!
//! A hook in front of the mixer's per-group output step (`0x144e59960`, run
//! on the title's mixer thread once per frame for each live group) copies
//! that group's two channels into a ring; a thread of ours plays the ring on
//! channels 3 and 4 (the actuators) of the controller's 4-channel USB audio
//! endpoint, "Speakers (DualSense Wireless Controller)", through WASAPI in
//! shared mode. Channels 1 and 2 (the pad's speaker) stay silent. When the
//! group has nothing to play the title skips it, and the endpoint plays
//! silence.
//!
//! Gain: the title's audio settings give haptics +14 dB on PC with a PS5
//! controller (`Haptics_PC_With_PS5_Controller_Gain`, our case: Windows
//! audio to the controller) and +20 dB on the PS5 (`Haptics_PS5_Gain`); the
//! Xbox build applies neither. The default is +8 dB: in play the group peaks
//! around -5 dBFS, so +14 clips the loudest events, and +8 felt right on a
//! wired pad. `LARP_HAPTICS_GAIN_DB` overrides it. `LARP_HAPTICS_LOG=1`
//! logs the group's state once and the levels and frame counts every few
//! seconds.

use std::sync::atomic::{AtomicBool, AtomicU32, AtomicUsize, Ordering};
#[cfg(windows)]
use std::sync::Condvar;
use std::sync::LazyLock;
use std::sync::Mutex;

/// The mixer's per-group output step (title offset) and its first 17 bytes
/// (`push rsi; push rdi; push rbx; sub rsp, 0xa0; mov rsi, [rcx+0x7b0]`, all
/// position independent).
const OUTPUT_STEP: usize = 0x4e5_9960;
const OUTPUT_PROLOGUE: [u8; 17] = [
    0x56, 0x57, 0x53, 0x48, 0x81, 0xec, 0xa0, 0x00, 0x00, 0x00, 0x48, 0x8b, 0xb1, 0xb0, 0x07, 0x00,
    0x00,
];
/// The mix group manager (a pointer, title offset) and the `PadHaptics`
/// group's index (u16, a field of the audio engine object at 0x14aa31d00).
const MANAGER: usize = 0xa92_4088;
const PAD_HAPTICS_ID: usize = 0xaa3_6944;
/// `mov edx, joaat("Haptics_XBOX_Gain")` in the audio settings' registration
/// (the Xbox build asks the group for 0 dB) and the same instruction with the
/// PS5 build's `Haptics_PS5_Gain` (+20 dB). The read is pointed at the PS5's,
/// so the title adds the gain itself, as on a PS5.
const GAIN_NAME: usize = 0x5ad_0dd4;
const XBOX_GAIN: [u8; 5] = [0xba, 0x1b, 0x18, 0x13, 0xf6];
const PS5_GAIN: [u8; 5] = [0xba, 0x79, 0xf1, 0x2a, 0xe4];
/// In the manager: group count (u32) and the groups (pointer).
const GROUP_COUNT: usize = 0x14;
const GROUPS: usize = 0x18;
const GROUP_SIZE: usize = 0x820;
/// In a group: channel buffer pointers, channel count, output object,
/// output (send) count.
const GROUP_BUFFERS: usize = 0x670;
const GROUP_CHANNELS: usize = 0x7d0;
const GROUP_OUTPUT: usize = 0x7b0;
const GROUP_SENDS: usize = 0x7cc;

/// Samples per channel in a mixer frame.
const FRAME: usize = 256;
/// The mixer's and the controller's rate.
const RATE: u32 = 48_000;
/// Ring capacity in stereo frames (~85 ms); older audio is dropped beyond it.
const RING: usize = 4096;
/// Most frames kept waiting for the player (~43 ms).
const BACKLOG: usize = 2048;
const DEFAULT_GAIN_DB: f32 = 0.0;

static IMAGE: AtomicUsize = AtomicUsize::new(0);
static TRAMPOLINE: AtomicUsize = AtomicUsize::new(0);
static HOOKED: AtomicBool = AtomicBool::new(false);
static PLAYER_STARTED: AtomicBool = AtomicBool::new(false);
static ACTIVE: AtomicBool = AtomicBool::new(false);
static LIVE_DISABLED: AtomicBool = AtomicBool::new(false);
static STOPPING: AtomicBool = AtomicBool::new(false);
static LOG: AtomicBool = AtomicBool::new(false);
static DESCRIBED: AtomicBool = AtomicBool::new(false);
/// Linear gain, as f32 bits.
static GAIN: AtomicU32 = AtomicU32::new(0);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum HapticsSetting {
    Off,
    Auto,
    ForceOn,
}

fn parse_haptics_setting(raw: Option<&str>) -> HapticsSetting {
    let Some(val) = raw.map(str::trim) else {
        return HapticsSetting::Auto;
    };
    if val.is_empty() {
        return HapticsSetting::Auto;
    }
    if val == "0"
        || val.eq_ignore_ascii_case("off")
        || val.eq_ignore_ascii_case("false")
        || val.eq_ignore_ascii_case("no")
    {
        return HapticsSetting::Off;
    }
    if val == "1"
        || val.eq_ignore_ascii_case("on")
        || val.eq_ignore_ascii_case("true")
        || val.eq_ignore_ascii_case("yes")
    {
        return HapticsSetting::ForceOn;
    }
    HapticsSetting::Auto
}

/// Stereo frames from the mixer to the player.
struct Ring {
    data: Box<[[f32; 2]]>,
    start: usize,
    len: usize,
    /// For the log: mixer frames seen, frames dropped, peak before gain.
    frames: u64,
    dropped: u64,
    peak: f32,
}

impl Ring {
    fn new(capacity: usize) -> Self {
        Self {
            data: vec![[0.0; 2]; capacity].into_boxed_slice(),
            start: 0,
            len: 0,
            frames: 0,
            dropped: 0,
            peak: 0.0,
        }
    }

    fn push(&mut self, left: &[f32], right: &[f32]) {
        let cap = self.data.len();
        for (&l, &r) in left.iter().zip(right) {
            if self.len == cap {
                self.start = (self.start + 1) % cap;
                self.len -= 1;
                self.dropped += 1;
            }
            self.data[(self.start + self.len) % cap] = [l, r];
            self.len += 1;
            self.peak = self.peak.max(l.abs()).max(r.abs());
        }
        self.frames += 1;
    }

    /// Takes up to `out.len()` frames; returns how many.
    fn pop_into(&mut self, out: &mut [[f32; 2]]) -> usize {
        let n = out.len().min(self.len);
        let cap = self.data.len();
        for (i, o) in out[..n].iter_mut().enumerate() {
            *o = self.data[(self.start + i) % cap];
        }
        self.start = (self.start + n) % cap;
        self.len -= n;
        n
    }

    /// Drops the oldest frames beyond `max`, so latency stays bounded when
    /// the mixer runs a little faster than the controller.
    fn trim(&mut self, max: usize) {
        if self.len > max {
            let extra = self.len - max;
            self.start = (self.start + extra) % self.data.len();
            self.len = max;
            self.dropped += extra as u64;
        }
    }

    fn clear(&mut self) {
        self.start = 0;
        self.len = 0;
    }
}

static RING_STATE: Mutex<Option<Ring>> = Mutex::new(None);

fn lock() -> std::sync::MutexGuard<'static, Option<Ring>> {
    RING_STATE.lock().unwrap_or_else(|e| e.into_inner())
}

/// Writes `frames` (stereo, before gain) into `out`, an interleaved buffer of
/// `channels` channels, on channels 3 and 4, and `spoken` (the pad's speaker,
/// mono) on channel 2; every other channel is zero.
fn interleave(frames: &[[f32; 2]], spoken: &[f32], gain: f32, channels: usize, out: &mut [f32]) {
    out.fill(0.0);
    if channels < 4 {
        return;
    }
    for (i, o) in out.chunks_exact_mut(channels).enumerate() {
        o[1] = spoken.get(i).copied().unwrap_or(0.0).clamp(-1.0, 1.0);
        let Some(frame) = frames.get(i) else {
            continue;
        };
        o[2] = (frame[0] * gain).clamp(-1.0, 1.0);
        o[3] = (frame[1] * gain).clamp(-1.0, 1.0);
    }
}

/// Filter length: a Kaiser-windowed sinc (beta 5) cut at 1.3 kHz, 385 taps
/// at 48 kHz (4 ms delay). Flat to 1.1 kHz (-1.2 dB at 1.2 kHz), and at least
/// 53 dB down from 1.5 kHz on, where the pad's 3 kHz sampling would fold it.
const TAPS: usize = 385;
const CUTOFF_HZ: f64 = 1300.0;
const BETA: f64 = 5.0;

static FILTER: LazyLock<[f32; TAPS]> = LazyLock::new(|| {
    // The zeroth-order modified Bessel function of the first kind.
    let i0 = |x: f64| {
        let (mut sum, mut term, mut k) = (1.0, 1.0, 1.0);
        while term > 1e-12 * sum {
            term *= (x / (2.0 * k)).powi(2);
            sum += term;
            k += 1.0;
        }
        sum
    };
    let middle = (TAPS - 1) as f64 / 2.0;
    let cut = 2.0 * CUTOFF_HZ / f64::from(RATE);
    let taps: Vec<f64> = (0..TAPS)
        .map(|n| {
            let m = n as f64 - middle;
            let sinc = if m == 0.0 {
                1.0
            } else {
                (std::f64::consts::PI * cut * m).sin() / (std::f64::consts::PI * cut * m)
            };
            let r = m / middle;
            sinc * i0(BETA * (1.0 - r * r).sqrt()) / i0(BETA)
        })
        .collect();
    let sum: f64 = taps.iter().sum();
    std::array::from_fn(|n| (taps[n] / sum) as f32)
});

/// One stream's way to the pad: per channel, clamped to -1..1 and low-passed
/// below what the pad's 3 kHz sampling can hold. Without this, everything
/// above 1.5 kHz folds back into the actuators and the pad buzzes on content
/// that should not rumble at all.
struct Band {
    /// Each channel's last [`TAPS`] samples, twice over (a window is then one
    /// slice, oldest first).
    history: Box<[[f32; 2 * TAPS]; 2]>,
    at: usize,
}

impl Band {
    fn new() -> Band {
        Band {
            history: Box::new([[0.0; 2 * TAPS]; 2]),
            at: 0,
        }
    }

    /// The pad's sample for the next stream frame.
    fn push(&mut self, frame: [f32; 2]) -> [f32; 2] {
        for (history, x) in self.history.iter_mut().zip(frame) {
            let x = if x.is_finite() { x.clamp(-1.0, 1.0) } else { 0.0 };
            history[self.at] = x;
            history[self.at + TAPS] = x;
        }
        self.at = (self.at + 1) % TAPS;
        let at = self.at;
        self.history
            .each_ref()
            .map(|history| dot(&history[at..at + TAPS], &FILTER[..]).clamp(-1.0, 1.0))
    }
}

/// `a . b`, in eight lanes (vectorised).
fn dot(a: &[f32], b: &[f32]) -> f32 {
    let mut lanes = [0f32; 8];
    let (a8, b8) = (a.chunks_exact(8), b.chunks_exact(8));
    let tail: f32 = a8.remainder().iter().zip(b8.remainder()).map(|(x, y)| x * y).sum();
    for (x, y) in a8.zip(b8) {
        for i in 0..8 {
            lanes[i] += x[i] * y[i];
        }
    }
    lanes.iter().sum::<f32>() + tail
}

/// The actuator gain's range in dB, for the variable and the F10 row alike.
const GAIN_DB_RANGE: std::ops::RangeInclusive<f32> = -24.0..=24.0;

/// The linear actuator gain for `db`, clamped to [`GAIN_DB_RANGE`]; `None`
/// for NaN or an infinity.
fn linear_gain(db: f32) -> Option<f32> {
    db.is_finite().then(|| 10f32.powf(db.clamp(*GAIN_DB_RANGE.start(), *GAIN_DB_RANGE.end()) / 20.0))
}

/// The start gain from `LARP_HAPTICS_GAIN_DB`'s text: [`DEFAULT_GAIN_DB`]
/// when it is unset or not a number, and clamped like the F10 row, so a
/// value such as `40` cannot turn every effect into a clipped full-strength
/// buzz.
fn gain_from_text(text: Option<&str>) -> f32 {
    let db = text.and_then(|v| v.trim().parse::<f32>().ok()).filter(|db| db.is_finite());
    if let Some(db) = db.filter(|db| !GAIN_DB_RANGE.contains(db)) {
        tracing::warn!(db, "LARP_HAPTICS_GAIN_DB is outside -24..+24 dB; clamped");
    }
    db.and_then(linear_gain).unwrap_or_else(|| 10f32.powf(DEFAULT_GAIN_DB / 20.0))
}

fn gain_from_env() -> f32 {
    gain_from_text(std::env::var("LARP_HAPTICS_GAIN_DB").ok().as_deref())
}

/// The `PadHaptics` group, once the title has made it.
///
/// # Safety
/// The title's image is mapped at `base`.
unsafe fn pad_haptics_group(base: usize) -> Option<usize> {
    // SAFETY: globals of the mapped image; the manager and its groups are the
    // title's, alive while its mixer runs.
    unsafe {
        let manager = std::ptr::read_volatile((base + MANAGER) as *const usize);
        if manager == 0 {
            return None;
        }
        let id = std::ptr::read_volatile((base + PAD_HAPTICS_ID) as *const u16);
        let count = std::ptr::read_volatile((manager + GROUP_COUNT) as *const u32);
        let groups = std::ptr::read_volatile((manager + GROUPS) as *const usize);
        (id != 0xffff && u32::from(id) < count && groups != 0)
            .then(|| groups + usize::from(id) * GROUP_SIZE)
    }
}

/// In front of the mixer's per-group output step.
unsafe extern "system" fn output_step(group: usize) -> usize {
    if ACTIVE.load(Ordering::Relaxed) {
        let base = IMAGE.load(Ordering::Relaxed);
        // SAFETY: the title's group, on its mixer thread, after the frame's mix and effects.
        unsafe {
            if pad_haptics_group(base) == Some(group) {
                take(group);
            } else if super::speaker::is_pad(group) {
                super::speaker::take(group);
            }
        }
    }
    let original = TRAMPOLINE.load(Ordering::Relaxed);
    // SAFETY: our trampoline executes the displaced prologue and jumps back.
    unsafe { std::mem::transmute::<usize, unsafe extern "system" fn(usize) -> usize>(original)(group) }
}

/// Copies the group's frame into the ring.
///
/// # Safety
/// `group` is the title's `PadHaptics` group, during its output step.
unsafe fn take(group: usize) {
    // SAFETY: fields of the title's group; its buffers hold FRAME floats each.
    unsafe {
        let channels = std::ptr::read_volatile((group + GROUP_CHANNELS) as *const u32) as usize;
        let buffers = (group + GROUP_BUFFERS) as *const *const f32;
        if LOG.load(Ordering::Relaxed) && !DESCRIBED.swap(true, Ordering::Relaxed) {
            tracing::info!(
                group = format_args!("{group:#x}"),
                channels,
                output = format_args!(
                    "{:#x}",
                    std::ptr::read_volatile((group + GROUP_OUTPUT) as *const usize)
                ),
                sends = std::ptr::read_volatile((group + GROUP_SENDS) as *const u32),
                "haptics: first PadHaptics frame"
            );
        }
        if channels == 0 {
            return;
        }
        let left = *buffers;
        let right = if channels >= 2 { *buffers.add(1) } else { left };
        if left.is_null() || right.is_null() {
            return;
        }
        let left = std::slice::from_raw_parts(left, FRAME);
        let right = std::slice::from_raw_parts(right, FRAME);
        if let Some(ring) = lock().as_mut() {
            ring.push(left, right);
        }
    }
}

/// Starts the WASAPI player thread and enables ring capture once (at startup
/// when a PlayStation pad is present or `LARP_DS_HAPTICS=1`, or later when a
/// PlayStation pad connects after launch).
#[cfg(windows)]
fn start_player() {
    if STOPPING.load(Ordering::Acquire) || PLAYER_STARTED.swap(true, Ordering::AcqRel) {
        return;
    }
    *lock() = Some(Ring::new(RING));
    ACTIVE.store(true, Ordering::Release);
    if let Err(e) = std::thread::Builder::new()
        .name("larp-haptics".into())
        .spawn(player::run)
    {
        ACTIVE.store(false, Ordering::Release);
        PLAYER_STARTED.store(false, Ordering::Release);
        tracing::warn!(error = %e, "haptics: the player thread did not start");
        return;
    }
    tracing::info!(
        gain_db = format_args!(
            "{:.1}",
            20.0 * f32::from_bits(GAIN.load(Ordering::Relaxed)).log10()
        ),
        log = LOG.load(Ordering::Relaxed),
        "haptics: the PadHaptics submix goes to the DualSense's actuators (LARP_DS_HAPTICS, LARP_HAPTICS_GAIN_DB, LARP_HAPTICS_LOG)"
    );
}

#[cfg(windows)]
static WAKE_SEQ: Mutex<u64> = Mutex::new(0);
#[cfg(windows)]
static WAKE: Condvar = Condvar::new();

#[cfg(windows)]
fn wake_seq() -> u64 {
    *WAKE_SEQ
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner)
}

#[cfg(windows)]
fn wake_player() {
    let mut seq = WAKE_SEQ
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner);
    *seq = seq.wrapping_add(1);
    WAKE.notify_all();
}

#[cfg(windows)]
fn wait_for_retry(since_seq: u64, timeout: std::time::Duration) {
    let guard = WAKE_SEQ
        .lock()
        .unwrap_or_else(std::sync::PoisonError::into_inner);
    let _ = WAKE.wait_timeout_while(guard, timeout, |seq| {
        *seq == since_seq && !STOPPING.load(Ordering::Acquire)
    });
}

/// Called by [`super::playstation`] when a PlayStation pad connects after
/// launch so USB PadHaptics starts automatically even if the pad was asleep or
/// unplugged at startup, and wakes an already-running player thread immediately
/// on USB replug instead of waiting out the 3-second retry sleep.
#[cfg(windows)]
pub(super) fn on_playstation_connected() {
    if HOOKED.load(Ordering::Acquire)
        && !STOPPING.load(Ordering::Acquire)
        && !LIVE_DISABLED.load(Ordering::Acquire)
    {
        start_player();
        wake_player();
    }
}

/// Updates the USB actuator gain live in dB (clamped to `-24..=24` dB).
pub(crate) fn set_gain_db(db: f32) {
    if let Some(linear) = linear_gain(db) {
        GAIN.store(linear.to_bits(), Ordering::Relaxed);
    }
}

/// The actuators' gain the player is using, as the F10 row's line.
pub(crate) fn gain_status() -> String {
    if !PLAYER_STARTED.load(Ordering::Acquire) {
        return String::new();
    }
    let linear = f32::from_bits(GAIN.load(Ordering::Relaxed));
    if linear <= 0.0 {
        return "silent (haptics off)".to_string();
    }
    format!("{:+.0} dB", 20.0 * linear.log10())
}

/// Whether the PadHaptics mixer hook is installed (so live toggling is available).
#[cfg(windows)]
#[allow(dead_code)] // live F10 setting in LarpCity; VODKA sets it at start
pub(super) fn is_hooked() -> bool {
    HOOKED.load(Ordering::Acquire)
}

/// Applies a live USB PadHaptics mode (`"0"`, `"1"`, or `"auto"`) from the F10
/// menu. Returns `true` if applied immediately, or `false` if the mixer hook
/// was disabled at startup (requires restart).
#[cfg(windows)]
#[allow(dead_code)] // live F10 setting in LarpCity; VODKA sets it at start
pub(super) fn set_live_mode(mode: &str) -> bool {
    if !HOOKED.load(Ordering::Acquire) || STOPPING.load(Ordering::Acquire) {
        return false;
    }
    match parse_haptics_setting(Some(mode)) {
        HapticsSetting::Off => {
            LIVE_DISABLED.store(true, Ordering::Release);
            ACTIVE.store(false, Ordering::Release);
            if let Some(ring) = lock().as_mut() {
                ring.clear();
            }
        }
        HapticsSetting::ForceOn => {
            LIVE_DISABLED.store(false, Ordering::Release);
            if PLAYER_STARTED.load(Ordering::Acquire) {
                ACTIVE.store(true, Ordering::Release);
            } else {
                start_player();
            }
        }
        HapticsSetting::Auto => {
            LIVE_DISABLED.store(false, Ordering::Release);
            if super::playstation::present() {
                if PLAYER_STARTED.load(Ordering::Acquire) {
                    ACTIVE.store(true, Ordering::Release);
                } else {
                    start_player();
                }
            } else {
                ACTIVE.store(false, Ordering::Release);
                if let Some(ring) = lock().as_mut() {
                    ring.clear();
                }
            }
        }
    }
    true
}

/// Stops ring capture and signals the WASAPI player thread to stop on exit.
/// Safe and idempotent when called repeatedly or when haptics was never started.
#[cfg(windows)]
pub(super) fn stop() {
    STOPPING.store(true, Ordering::Release);
    ACTIVE.store(false, Ordering::Release);
    if let Some(ring) = lock().as_mut() {
        ring.clear();
    }
    wake_player();
}

#[cfg(all(windows, test))]
pub(super) fn player_started_for_test() -> bool {
    PLAYER_STARTED.load(Ordering::Acquire)
}

#[cfg(all(windows, test))]
pub(super) fn reset_for_test() {
    STOPPING.store(false, Ordering::Release);
    ACTIVE.store(false, Ordering::Release);
    LIVE_DISABLED.store(false, Ordering::Release);
}

/// Puts the hook in front of the mixer's output step and starts the player
/// when enabled (on by default when a PlayStation controller is detected or
/// connects later; `LARP_DS_HAPTICS=0` disables it).
///
/// # Safety
/// The image of `size` bytes at `base` stays mapped and nothing of it runs yet.
#[cfg(windows)]
pub(super) unsafe fn apply_asked(base: usize, size: usize) {
    use windows_sys::Win32::System::Memory::{
        MEM_COMMIT, MEM_RESERVE, PAGE_EXECUTE_READWRITE, VirtualAlloc, VirtualProtect,
    };
    let setting = parse_haptics_setting(std::env::var("LARP_DS_HAPTICS").ok().as_deref());
    // The pad's speaker plays through this same player (its audio goes on the
    // endpoint's channel 2), so with haptics off the player still runs for it
    // and the actuators are held at silence by a zero gain.
    let mut actuators = true;
    match setting {
        HapticsSetting::Off => {
            if !super::speaker::enabled() {
                tracing::debug!("haptics: disabled by LARP_DS_HAPTICS=0");
                return;
            }
            actuators = false;
            tracing::info!(
                "DualSense: 触觉反馈关着（LARP_DS_HAPTICS=0），只跑手柄扬声器，马达不出声"
            );
        }
        HapticsSetting::Auto if super::playstation::mode() == super::playstation::Mode::Off => {
            tracing::debug!("haptics: skipped because LARP_DUALSENSE=0");
            return;
        }
        HapticsSetting::Auto | HapticsSetting::ForceOn => {}
    }
    LOG.store(super::playstation::env_flag("LARP_HAPTICS_LOG"), Ordering::Relaxed);
    if OUTPUT_STEP + OUTPUT_PROLOGUE.len() > size {
        return;
    }
    let at = base + OUTPUT_STEP;
    // SAFETY: inside the mapped image (checked above); nothing runs yet.
    let found = unsafe { std::slice::from_raw_parts(at as *const u8, OUTPUT_PROLOGUE.len()) };
    if found != OUTPUT_PROLOGUE {
        tracing::warn!(
            "haptics: not hooked, the mixer's output step is not the expected code (another build?)"
        );
        return;
    }
    let jump = |to: usize| -> [u8; 14] {
        let mut j = [0xff, 0x25, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
        j[6..].copy_from_slice(&(to as u64).to_le_bytes());
        j
    };
    // SAFETY: a fresh page of our own for the trampoline.
    let trampoline = unsafe {
        VirtualAlloc(
            std::ptr::null(),
            64,
            MEM_COMMIT | MEM_RESERVE,
            PAGE_EXECUTE_READWRITE,
        )
    }
    .cast::<u8>();
    if trampoline.is_null() {
        return;
    }
    // SAFETY: our page: the displaced prologue, then a jump back after it.
    unsafe {
        std::ptr::copy_nonoverlapping(OUTPUT_PROLOGUE.as_ptr(), trampoline, OUTPUT_PROLOGUE.len());
        let back = jump(at + OUTPUT_PROLOGUE.len());
        std::ptr::copy_nonoverlapping(
            back.as_ptr(),
            trampoline.add(OUTPUT_PROLOGUE.len()),
            back.len(),
        );
    }
    let gain = if actuators {
        gain_from_env()
    } else {
        0.0
    };
    GAIN.store(gain.to_bits(), Ordering::Relaxed);
    TRAMPOLINE.store(trampoline as usize, Ordering::Relaxed);
    IMAGE.store(base, Ordering::Relaxed);
    let mut patch = [0x90u8; OUTPUT_PROLOGUE.len()];
    patch[..14].copy_from_slice(&jump(
        output_step as unsafe extern "system" fn(usize) -> usize as usize,
    ));
    let mut old = 0;
    // SAFETY: the title's function head (checked above), made writable for the write and put back.
    unsafe {
        if VirtualProtect(
            at as *const _,
            patch.len(),
            PAGE_EXECUTE_READWRITE,
            &mut old,
        ) == 0
        {
            tracing::warn!("haptics: not hooked, the mixer's code would not become writable");
            return;
        }
        std::ptr::copy_nonoverlapping(patch.as_ptr(), at as *mut u8, patch.len());
        VirtualProtect(at as *const _, patch.len(), old, &mut old);
    }
    HOOKED.store(true, Ordering::Release);
    // The group's gain, as on a PS5: the title's own audio setting adds +20 dB
    // (`Haptics_PS5_Gain`) where the Xbox build adds 0 dB (`Haptics_XBOX_Gain`).
    // SAFETY: the title's audio-settings registration, before the title runs.
    match unsafe { larp_loader::patch(base + GAIN_NAME, &XBOX_GAIN, &PS5_GAIN) } {
        Ok(()) => tracing::info!(
            "DualSense: 触觉增益按 PS5 的做法由游戏侧自己加 +20 dB（Haptics_PS5_Gain）"
        ),
        Err(e) => tracing::warn!(
            error = %e,
            "DualSense: 游戏侧 +20 dB 增益没改上，触觉会比 PS5 轻（这份构建不是预期的？）"
        ),
    }
    // SAFETY: the same image, before the title runs; the speaker's own sites are compared inside.
    match unsafe { super::speaker::install(base) } {
        Ok(()) => tracing::info!(
            "DualSense: 扬声器：手机、通话、电台会同时从手柄扬声器和电视出来（LARP_DS_SPEAKER=0 关掉）"
        ),
        Err(reason) => tracing::info!(reason, "DualSense: 扬声器没接上，声音留在电视上"),
    }
    if setting == HapticsSetting::ForceOn || super::playstation::present() {
        start_player();
    } else {
        tracing::info!(
            "haptics: mixer hook ready in standby (will start automatically when a PlayStation pad connects; LARP_DS_HAPTICS=0 disables)"
        );
    }
}

/// Plays the ring on the controller's audio endpoint.
#[cfg(windows)]
mod player {
    use super::{BACKLOG, Band, GAIN, LOG, RATE, STOPPING, interleave, lock};
    use std::sync::atomic::Ordering;
    use std::time::{Duration, Instant};

    use windows::Win32::Foundation::PROPERTYKEY;
    use windows::Win32::Media::Audio::{
        AUDCLNT_SHAREMODE_SHARED, DEVICE_STATE_ACTIVE, IAudioClient, IAudioRenderClient, IMMDevice,
        IMMDeviceEnumerator, MMDeviceEnumerator, eRender,
    };
    use windows::Win32::System::Com::StructuredStorage::PropVariantClear;
    use windows::Win32::System::Com::{
        CLSCTX_ALL, COINIT_MULTITHREADED, CoCreateInstance, CoInitializeEx, CoTaskMemFree,
        STGM_READ,
    };
    use windows::Win32::System::Variant::VT_LPWSTR;
    use windows::core::GUID;

    /// `PKEY_Device_FriendlyName`.
    const FRIENDLY_NAME: PROPERTYKEY = PROPERTYKEY {
        fmtid: GUID::from_u128(0xa45c254e_df1c_4efd_8020_67d146a850e0),
        pid: 14,
    };
    /// Buffer asked of WASAPI and how full we keep it (100 ns units / frames).
    const BUFFER_HNS: i64 = 400_000;
    const TARGET_FRAMES: u32 = RATE / 1000 * 25;
    /// `WAVE_FORMAT_IEEE_FLOAT` and `WAVE_FORMAT_EXTENSIBLE`.
    const FLOAT_TAG: u16 = 3;
    const EXTENSIBLE_TAG: u16 = 0xfffe;
    /// `KSDATAFORMAT_SUBTYPE_IEEE_FLOAT`.
    const FLOAT_SUBTYPE: GUID = GUID::from_u128(0x00000003_0000_0010_8000_00aa00389b71);

    pub fn run() {
        // SAFETY: COM on this thread of ours.
        if let Err(e) = unsafe { CoInitializeEx(None, COINIT_MULTITHREADED) }.ok() {
            tracing::warn!(error = %e, "haptics: no COM; not played");
            return;
        }
        let mut announced = false;
        while !STOPPING.load(Ordering::Acquire) {
            let before_probe = super::wake_seq();
            // SAFETY: COM calls with parameters built here.
            match unsafe { find() } {
                Ok(Some((device, name))) => {
                    announced = false;
                    // SAFETY: as above.
                    if let Err(e) = unsafe { play(&device, &name) } {
                        if !STOPPING.load(Ordering::Acquire) {
                            tracing::warn!(error = %e, "haptics: playback stopped; looking for the controller again");
                        }
                    }
                }
                Ok(None) if !announced => {
                    tracing::warn!(
                        "haptics: no 4-channel DualSense audio endpoint (connect it by USB); looking again every few seconds"
                    );
                    announced = true;
                }
                Ok(None) => {}
                Err(e) => tracing::warn!(error = %e, "haptics: could not list audio endpoints"),
            }
            if let Some(ring) = lock().as_mut() {
                ring.clear();
            }
            if STOPPING.load(Ordering::Acquire) {
                break;
            }
            super::wait_for_retry(before_probe, Duration::from_secs(3));
        }
    }

    /// Whether an endpoint name is the controller's.
    pub(super) fn is_dualsense(name: &str) -> bool {
        name.contains("DualSense") || name.contains("Wireless Controller")
    }

    /// Picks the first matching DualSense candidate whose probed channel count
    /// is 4, skipping non-DualSense endpoints and any candidate whose probe
    /// fails (e.g. a stale or asleep Bluetooth "Wireless Controller" endpoint).
    pub(super) fn select_endpoint<D, E, I, F>(candidates: I, mut probe_channels: F) -> Option<(D, String)>
    where
        I: IntoIterator<Item = (D, String)>,
        F: FnMut(&D, &str) -> Result<u16, E>,
        E: std::fmt::Display,
    {
        for (device, name) in candidates {
            if !is_dualsense(&name) {
                continue;
            }
            match probe_channels(&device, &name) {
                Ok(4) => return Some((device, name)),
                Ok(channels) => {
                    tracing::debug!(name, channels, "haptics: skipping non-4-channel controller endpoint");
                }
                Err(error) => {
                    tracing::debug!(name, %error, "haptics: skipping unavailable controller endpoint");
                }
            }
        }
        None
    }

    /// The controller's endpoint: a render endpoint by its name, with 4 channels.
    unsafe fn find() -> windows::core::Result<Option<(IMMDevice, String)>> {
        // SAFETY: COM calls with parameters built here; the property and the
        // mix format are read, then freed.
        unsafe {
            let devices: IMMDeviceEnumerator =
                CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)?;
            let list = devices.EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE)?;
            let count = list.GetCount()?;
            let mut candidates = Vec::with_capacity(count as usize);
            for i in 0..count {
                let Ok(device) = list.Item(i) else {
                    continue;
                };
                let Ok(store) = device.OpenPropertyStore(STGM_READ) else {
                    continue;
                };
                let Ok(mut value) = store.GetValue(&FRIENDLY_NAME) else {
                    continue;
                };
                let inner = &value.Anonymous.Anonymous;
                let name = if inner.vt == VT_LPWSTR && !inner.Anonymous.pwszVal.is_null() {
                    inner.Anonymous.pwszVal.to_string().unwrap_or_default()
                } else {
                    String::new()
                };
                let _ = PropVariantClear(&mut value);
                candidates.push((device, name));
            }
            Ok(select_endpoint(candidates, |device, _| {
                let client: IAudioClient = device.Activate(CLSCTX_ALL, None)?;
                let format = client.GetMixFormat()?;
                if format.is_null() {
                    return Ok(0);
                }
                let channels = (*format).nChannels;
                CoTaskMemFree(Some(format as *const _));
                Ok::<u16, windows::core::Error>(channels)
            }))
        }
    }

    unsafe fn play(device: &IMMDevice, name: &str) -> windows::core::Result<()> {
        // SAFETY: COM calls with parameters built here; the render buffer is
        // written only between `GetBuffer` and `ReleaseBuffer`.
        unsafe {
            let client: IAudioClient = device.Activate(CLSCTX_ALL, None)?;
            let format = client.GetMixFormat()?;
            if format.is_null() {
                tracing::warn!(name, "haptics: controller returned null mix format; retrying");
                return Ok(());
            }
            let f = *format;
            let float = f.wFormatTag == FLOAT_TAG
                || (f.wFormatTag == EXTENSIBLE_TAG && f.cbSize >= 22 && {
                    // WAVEFORMATEXTENSIBLE: SubFormat after the 18-byte header and 6 more bytes.
                    let sub = (format as *const u8)
                        .add(24)
                        .cast::<GUID>()
                        .read_unaligned();
                    sub == FLOAT_SUBTYPE
                });
            let channels = usize::from(f.nChannels);
            let rate = f.nSamplesPerSec;
            let bits = f.wBitsPerSample;
            let result =
                client.Initialize(AUDCLNT_SHAREMODE_SHARED, 0, BUFFER_HNS, 0, format, None);
            CoTaskMemFree(Some(format as *const _));
            result?;
            if !(float && bits == 32 || !float && bits == 16) {
                tracing::warn!(
                    bits,
                    float,
                    "haptics: the controller's mix format is not 32-bit float or 16-bit; not played"
                );
                return Ok(());
            }
            if rate != RATE {
                tracing::warn!(
                    rate,
                    "haptics: the controller's rate is not 48 kHz; haptics will play off pitch"
                );
            }
            let size = client.GetBufferSize()?;
            let render: IAudioRenderClient = client.GetService()?;
            client.Start()?;
            tracing::info!(
                name,
                channels,
                rate,
                bits,
                buffer = size,
                "haptics: playing on the controller's channels 3 and 4 (the pad's speaker, channel 2, when it has one)"
            );
            super::super::speaker::route(true);
            let target = TARGET_FRAMES.min(size);
            let mut frames = vec![[0f32; 2]; size as usize];
            let mut band = Band::new();
            let mut spoken = vec![0f32; size as usize];
            let mut mixed = vec![0f32; size as usize * channels];
            let mut logged = Instant::now();
            let (mut played, mut starved, mut spoken_played) = (0u64, 0u64, 0u64);
            while !STOPPING.load(Ordering::Acquire) {
                std::thread::sleep(Duration::from_millis(3));
                if STOPPING.load(Ordering::Acquire) {
                    break;
                }
                let padding = client.GetCurrentPadding()?;
                if padding >= target {
                    continue;
                }
                let want = (target - padding) as usize;
                let (got, stats) = {
                    let mut guard = lock();
                    let Some(ring) = guard.as_mut() else {
                        return Ok(());
                    };
                    ring.trim(BACKLOG);
                    let got = ring.pop_into(&mut frames[..want]);
                    for frame in &mut frames[..got] {
                        *frame = band.push(*frame);
                    }
                    let stats = (ring.frames, ring.dropped, ring.peak);
                    if LOG.load(Ordering::Relaxed) && logged.elapsed() >= Duration::from_secs(5) {
                        ring.frames = 0;
                        ring.dropped = 0;
                        ring.peak = 0.0;
                    }
                    (got, stats)
                };
                // Nothing to play: let the endpoint run dry (it plays silence)
                // rather than add latency ahead of the next haptic sound.
                if got > 0 {
                    let data = render.GetBuffer(got as u32)?;
                    let gain = f32::from_bits(GAIN.load(Ordering::Relaxed));
                    let said = super::super::speaker::fill(&mut spoken[..got]);
                    let out = &mut mixed[..got * channels];
                    interleave(&frames[..got], &spoken[..got], gain, channels, out);
                    if float {
                        std::ptr::copy_nonoverlapping(out.as_ptr(), data.cast::<f32>(), out.len());
                    } else {
                        let data = std::slice::from_raw_parts_mut(data.cast::<i16>(), out.len());
                        for (d, &s) in data.iter_mut().zip(out.iter()) {
                            *d = (s * 32767.0) as i16;
                        }
                    }
                    render.ReleaseBuffer(got as u32, 0)?;
                    played += got as u64;
                    spoken_played += said as u64;
                } else if padding == 0 {
                    starved += 1;
                    // Silence, written rather than left out: an endpoint that
                    // runs dry makes the pad hold its last actuator value,
                    // which buzzes on until the next burst of haptics.
                    let silence = render.GetBuffer(want as u32)?;
                    let out = &mut mixed[..want * channels];
                    out.fill(0.0);
                    if float {
                        std::ptr::copy_nonoverlapping(out.as_ptr(), silence.cast::<f32>(), out.len());
                    } else {
                        let data = std::slice::from_raw_parts_mut(silence.cast::<i16>(), out.len());
                        data.fill(0);
                    }
                    render.ReleaseBuffer(want as u32, 0)?;
                }
                if LOG.load(Ordering::Relaxed) && logged.elapsed() >= Duration::from_secs(5) {
                    let secs = logged.elapsed().as_secs_f32();
                    tracing::info!(
                        mixer_frames_per_s = stats.0 as f32 / secs,
                        dropped = stats.1,
                        peak_db = 20.0 * stats.2.max(1e-9).log10(),
                        played_per_s = played as f32 / secs,
                        starved,
                        speaker_queued = super::super::speaker::queued(),
                        speaker_taken = super::super::speaker::taken(),
                        speaker_played_per_s = spoken_played as f32 / secs,
                        "haptics: levels"
                    );
                    logged = Instant::now();
                    played = 0;
                    starved = 0;
                    spoken_played = 0;
                }
            }
            let _ = client.Stop();
            super::super::speaker::route(false);
            Ok(())
        }
    }
}

/// Hooks the mixer when `LARP_DS_HAPTICS` is on (default on when a PlayStation
/// controller is detected; `0` disables), once, in the main image.
#[cfg(windows)]
pub(super) fn install() {
    static INSTALLED: AtomicBool = AtomicBool::new(false);
    if INSTALLED.swap(true, Ordering::AcqRel) {
        return;
    }
    let Some(base) = crate::runtime::main_image() else {
        return;
    };
    // SAFETY: called while the HLE modules are set up, before the title runs.
    unsafe { apply_asked(base, crate::runtime::image_size(base)) };
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ring_keeps_order_and_drops_oldest() {
        let mut r = Ring::new(4);
        r.push(&[1.0, 2.0, 3.0], &[-1.0, -2.0, -3.0]);
        r.push(&[4.0, 5.0], &[-4.0, -5.0]);
        assert_eq!(r.dropped, 1);
        assert_eq!(r.frames, 2);
        assert_eq!(r.peak, 5.0);
        let mut out = [[0.0; 2]; 8];
        assert_eq!(r.pop_into(&mut out), 4);
        assert_eq!(
            out[..4],
            [[2.0, -2.0], [3.0, -3.0], [4.0, -4.0], [5.0, -5.0]]
        );
        assert_eq!(r.pop_into(&mut out), 0);
        r.push(&[1.0, 2.0, 3.0], &[0.0; 3]);
        r.trim(1);
        assert_eq!(r.pop_into(&mut out), 1);
        assert_eq!(out[0], [3.0, 0.0]);
    }

    #[test]
    fn interleaves_on_channels_3_and_4() {
        let mut out = [9.0f32; 8];
        interleave(&[[0.1, -0.2], [0.5, 0.9]], &[0.25, -0.5], 2.0, 4, &mut out);
        assert_eq!(out, [0.0, 0.25, 0.2, -0.4, 0.0, -0.5, 1.0, 1.0]);
        // Fewer than 4 channels: nothing is played.
        let mut out = [9.0f32; 4];
        interleave(&[[0.1, 0.2], [0.3, 0.4]], &[0.5, 0.5], 1.0, 2, &mut out);
        assert_eq!(out, [0.0; 4]);
    }

    #[cfg(windows)]
    #[test]
    fn endpoint_names() {
        assert!(player::is_dualsense(
            "Speakers (DualSense Wireless Controller)"
        ));
        assert!(player::is_dualsense("Speakers (Wireless Controller)"));
        assert!(!player::is_dualsense("Speakers (Realtek(R) Audio)"));
    }

    #[cfg(windows)]
    #[test]
    fn endpoint_selection_skips_failing_and_stereo_endpoints_to_reach_usb_4ch() {
        let candidates = vec![
            (0u32, "Speakers (Realtek(R) Audio)".to_owned()),
            (1u32, "Speakers (Wireless Controller)".to_owned()),
            (2u32, "Headset (Wireless Controller)".to_owned()),
            (3u32, "Speakers (DualSense Wireless Controller)".to_owned()),
        ];
        let picked = player::select_endpoint(candidates, |&id, _| match id {
            1 => Err("AUDCLNT_E_DEVICE_INVALIDATED"),
            2 => Ok(2),
            3 => Ok(4),
            other => panic!("non-DualSense endpoint {other} should not be probed"),
        });
        assert_eq!(
            picked,
            Some((3u32, "Speakers (DualSense Wireless Controller)".to_owned()))
        );

        // When every matching candidate fails or is non-4-channel, returns None cleanly.
        let none = player::select_endpoint(
            vec![
                (10u32, "Speakers (Wireless Controller)".to_owned()),
                (11u32, "Headset (DualSense Wireless Controller)".to_owned()),
            ],
            |&id, _| if id == 10 { Err("unavailable") } else { Ok(2) },
        );
        assert_eq!(none, None);
    }

    #[cfg(windows)]
    #[test]
    fn wake_player_interrupts_reconnect_wait_promptly() {
        use std::time::{Duration, Instant};

        let seq = wake_seq();
        let waker = std::thread::spawn(|| {
            std::thread::sleep(Duration::from_millis(20));
            wake_player();
        });
        let started = Instant::now();
        wait_for_retry(seq, Duration::from_secs(3));
        assert!(
            started.elapsed() < Duration::from_millis(500),
            "retry wait should wake promptly on USB reconnect or shutdown"
        );
        waker.join().unwrap();
    }

    #[test]
    fn haptics_env_parser_trims_whitespace() {
        assert_eq!(parse_haptics_setting(None), HapticsSetting::Auto);
        assert_eq!(parse_haptics_setting(Some("")), HapticsSetting::Auto);
        assert_eq!(parse_haptics_setting(Some("   ")), HapticsSetting::Auto);
        assert_eq!(parse_haptics_setting(Some("0")), HapticsSetting::Off);
        // Windows cmd `set LARP_DS_HAPTICS=0 && ...` leaves a trailing space.
        assert_eq!(parse_haptics_setting(Some("0 ")), HapticsSetting::Off);
        assert_eq!(parse_haptics_setting(Some(" off ")), HapticsSetting::Off);
        assert_eq!(parse_haptics_setting(Some("FALSE")), HapticsSetting::Off);
        assert_eq!(parse_haptics_setting(Some("1")), HapticsSetting::ForceOn);
        assert_eq!(parse_haptics_setting(Some("1 ")), HapticsSetting::ForceOn);
        assert_eq!(parse_haptics_setting(Some(" true ")), HapticsSetting::ForceOn);
    }

    #[test]
    fn live_gain_updates_linear_scale_and_clamps() {
        set_gain_db(0.0);
        assert!((f32::from_bits(GAIN.load(Ordering::Relaxed)) - 1.0).abs() < 1e-5);
        set_gain_db(6.0);
        assert!((f32::from_bits(GAIN.load(Ordering::Relaxed)) - 1.995_262).abs() < 1e-4);
        set_gain_db(100.0);
        let max_scale = 10f32.powf(24.0 / 20.0);
        assert!((f32::from_bits(GAIN.load(Ordering::Relaxed)) - max_scale).abs() < 1e-4);
        set_gain_db(-100.0);
        let min_scale = 10f32.powf(-24.0 / 20.0);
        assert!((f32::from_bits(GAIN.load(Ordering::Relaxed)) - min_scale).abs() < 1e-5);
        set_gain_db(f32::NAN);
        set_gain_db(f32::INFINITY);
        assert!((f32::from_bits(GAIN.load(Ordering::Relaxed)) - min_scale).abs() < 1e-5);
    }

    #[test]
    fn the_start_gain_is_clamped_like_the_live_one() {
        let db = |db: f32| 10f32.powf(db / 20.0);
        let close = |a: f32, b: f32| (a - b).abs() < 1e-4;
        assert!(close(gain_from_text(Some("40")), db(24.0)));
        assert!(close(gain_from_text(Some("-100")), db(-24.0)));
        assert!(close(gain_from_text(Some(" 8 ")), db(8.0)));
        assert!(close(gain_from_text(Some("0")), 1.0));
        for junk in [None, Some(""), Some("x"), Some("NaN"), Some("inf")] {
            assert!(close(gain_from_text(junk), db(DEFAULT_GAIN_DB)), "{junk:?}");
        }
    }
}
