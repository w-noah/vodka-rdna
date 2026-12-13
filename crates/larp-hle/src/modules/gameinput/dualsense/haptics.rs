//! The title's haptic sounds on the DualSense's actuators, as the PS5
//! sends them.
//!
//! Sounds meant for the pad's actuators go to the title's `PadHaptics` mix
//! group: a software submix with, per channel, 256 floats each mixer frame
//! (buffer pointers at group+0x670, channel count at group+0x7d0). The PS5
//! build hands that stereo submix, clamped to -1..1, to its pad's vibration
//! port. The Xbox build makes the same group but gives it no output.
//!
//! - The gain: the title's audio settings give the group `Haptics_PS5_Gain`
//!   (+20 dB) on the PS5 and `Haptics_XBOX_Gain` (0 dB) on the Xbox; the
//!   read of the Xbox name is pointed at the PS5's.
//! - The samples: a hook in front of the mixer's per-group output step
//!   (`0x144e59960`, on the title's mixer thread) copies the group's two
//!   channels each frame; a thread of ours plays them on channels 3 and 4
//!   (the actuators) of the pad's 4-channel USB audio endpoint through
//!   WASAPI. The same step gives the PS5's `Pad` group to the speaker
//!   (`speaker`), played on channel 2 of the same endpoint; channel 1 stays
//!   silent.
//! - What the actuators get: the DualSense runs its actuators from 3 kHz
//!   samples and takes every 16th sample of the 48 kHz USB stream without
//!   filtering it first (DS5Dongle's measurement: tones above 1.5 kHz fold
//!   back below it). The PS5 sends the pad 3 kHz samples, which hold
//!   nothing above 1.5 kHz. So each channel is clamped and low-passed below
//!   1.5 kHz ([`Band`]), at full resolution: nothing folds into what the pad
//!   plays, and the quietest texture (road surfaces) is kept whole.

use std::collections::VecDeque;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicUsize, Ordering};
use std::sync::{LazyLock, Mutex};

use super::super::lock;

/// The mixer's per-group output step, and its first instructions (`push
/// rsi; push rdi; push rbx; sub rsp, 0xa0; mov rsi, [rcx+0x7b0]`).
const OUTPUT_STEP: usize = 0x4e5_9960;
const OUTPUT_ENTRY: [u8; 17] = [
    0x56, 0x57, 0x53, 0x48, 0x81, 0xec, 0xa0, 0x00, 0x00, 0x00, 0x48, 0x8b, 0xb1, 0xb0, 0x07, 0x00, 0x00,
];
/// The mix group manager (a pointer) and the `PadHaptics` group's index (a
/// u16 of the audio engine object at 0x14aa31d00).
pub(super) const MANAGER: usize = 0xa92_4088;
const PAD_HAPTICS: usize = 0xaa3_6944;
/// In the manager: the group count (u32) and the groups (a pointer).
pub(super) const GROUP_COUNT: usize = 0x14;
pub(super) const GROUPS: usize = 0x18;
pub(super) const GROUP_SIZE: usize = 0x820;
/// In a group: the channel buffers and the channel count.
pub(super) const GROUP_BUFFERS: usize = 0x670;
pub(super) const GROUP_CHANNELS: usize = 0x7d0;
/// Samples per channel in a mixer frame.
pub(super) const FRAME: usize = 256;

/// `mov edx, joaat("Haptics_XBOX_Gain")` in the audio settings'
/// registration (`0x145ad0dd4`), and the same with the PS5 build's
/// `Haptics_PS5_Gain`.
const GAIN_NAME: usize = 0x5ad_0dd4;
const XBOX_GAIN: [u8; 5] = [0xba, 0x1b, 0x18, 0x13, 0xf6];
const PS5_GAIN: [u8; 5] = [0xba, 0x79, 0xf1, 0x2a, 0xe4];

static BASE: AtomicUsize = AtomicUsize::new(0);
static ORIGINAL: AtomicUsize = AtomicUsize::new(0);
static HOOKED: AtomicBool = AtomicBool::new(false);

/// Stereo frames from the mixer to the player.
static RING: Mutex<VecDeque<[f32; 2]>> = Mutex::new(VecDeque::new());
/// The most frames kept waiting (50 ms); older ones are dropped.
const BACKLOG: usize = 2400;

/// Points the gain's read at the PS5's name and hooks the output step.
///
/// # Safety
/// The image of `crate::mouselook::BUILD` is mapped at `base` and no title
/// code runs yet.
pub(super) unsafe fn install(base: usize) -> Result<(), String> {
    // SAFETY: the caller's; mapped code.
    let name = unsafe { std::ptr::read_unaligned((base + GAIN_NAME) as *const [u8; 5]) };
    if name != PS5_GAIN {
        // SAFETY: the caller's; compared first.
        unsafe { larp_loader::patch(base + GAIN_NAME, &XBOX_GAIN, &PS5_GAIN) }
            .map_err(|e| format!("the PS5 gain: {e}"))?;
    }
    BASE.store(base, Ordering::Release);
    // SAFETY: the caller's; the entry is whole, position-independent
    // instructions, compared first.
    unsafe {
        larp_loader::detour(
            base + OUTPUT_STEP,
            &OUTPUT_ENTRY,
            &[],
            output_step as *const () as usize,
            &ORIGINAL,
        )
    }
    .map_err(|e| format!("the mixer's output step: {e}"))?;
    HOOKED.store(true, Ordering::Release);
    Ok(())
}

/// The `PadHaptics` group, once the title has made it.
///
/// # Safety
/// The title image is mapped at `base`.
unsafe fn pad_haptics(base: usize) -> Option<usize> {
    // SAFETY: the image's globals; the manager and its groups live while
    // its mixer runs.
    unsafe {
        let manager = std::ptr::read_volatile((base + MANAGER) as *const usize);
        if manager == 0 {
            return None;
        }
        let id = std::ptr::read_volatile((base + PAD_HAPTICS) as *const u16);
        let count = std::ptr::read_volatile((manager + GROUP_COUNT) as *const u32);
        let groups = std::ptr::read_volatile((manager + GROUPS) as *const usize);
        (id != 0xffff && u32::from(id) < count && groups != 0).then(|| groups + usize::from(id) * GROUP_SIZE)
    }
}

/// In front of the output step: the `PadHaptics` group's frame into the
/// ring, and the `Pad` group's into the speaker's, then the step as it was.
extern "system" fn output_step(group: usize) -> usize {
    if super::active() && PLAYING.load(Ordering::Relaxed) {
        // SAFETY: the title's group, on its mixer thread, after its mix.
        unsafe {
            if pad_haptics(BASE.load(Ordering::Relaxed)) == Some(group) {
                take(group);
            } else if super::speaker::is_pad(group) {
                super::speaker::take(group);
            }
        }
    }
    // SAFETY: the step as it was, with its argument.
    let original: extern "system" fn(usize) -> usize =
        unsafe { std::mem::transmute(ORIGINAL.load(Ordering::Acquire)) };
    original(group)
}

/// Copies the group's frame (its first two channels; one is played on
/// both) into the ring.
///
/// # Safety
/// `group` is the `PadHaptics` group, in its output step.
unsafe fn take(group: usize) {
    // SAFETY: the group's fields; each buffer holds FRAME floats.
    unsafe {
        let channels = std::ptr::read_volatile((group + GROUP_CHANNELS) as *const u32);
        if channels == 0 {
            return;
        }
        let buffers = (group + GROUP_BUFFERS) as *const *const f32;
        let left = *buffers;
        let right = if channels >= 2 { *buffers.add(1) } else { left };
        if left.is_null() || right.is_null() {
            return;
        }
        let left = std::slice::from_raw_parts(left, FRAME);
        let right = std::slice::from_raw_parts(right, FRAME);
        if super::logging() {
            stats::input(left, right);
        }
        let mut ring = lock(&RING);
        ring.extend(left.iter().zip(right).map(|(&l, &r)| [l, r]));
        let over = ring.len().saturating_sub(BACKLOG);
        if over > 0 {
            ring.drain(..over);
            stats::DROPPED.fetch_add(over as u64, Ordering::Relaxed);
        }
    }
}

/// Filter length: a Kaiser-windowed sinc (beta 5) cut at 1.3 kHz, 385 taps
/// at 48 kHz (4 ms delay). Flat to 1.1 kHz (-1.2 dB at 1.2 kHz), and at
/// least 53 dB down from 1.5 kHz on, where the pad's 3 kHz would fold it.
const TAPS: usize = 385;
const CUTOFF_HZ: f64 = 1300.0;
const BETA: f64 = 5.0;
/// 48 kHz to the pad's 3 kHz.
#[cfg(test)]
const STEP: usize = 16;
const RATE: u32 = 48_000;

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
            let sinc = if m == 0.0 { 1.0 } else { (std::f64::consts::PI * cut * m).sin() / (std::f64::consts::PI * cut * m) };
            let r = m / middle;
            sinc * i0(BETA * (1.0 - r * r).sqrt()) / i0(BETA)
        })
        .collect();
    let sum: f64 = taps.iter().sum();
    std::array::from_fn(|n| (taps[n] / sum) as f32)
});

/// One stream's way to the pad: per channel, clamped to -1..1 and
/// low-passed.
pub(super) struct Band {
    /// Each channel's last [`TAPS`] samples, twice over (a window is then
    /// one slice, oldest first).
    history: Box<[[f32; 2 * TAPS]; 2]>,
    at: usize,
}

impl Band {
    pub(super) fn new() -> Band {
        Band {
            history: Box::new([[0.0; 2 * TAPS]; 2]),
            at: 0,
        }
    }

    /// The pad's sample for the next stream frame.
    pub(super) fn push(&mut self, frame: [f32; 2]) -> [f32; 2] {
        for (history, x) in self.history.iter_mut().zip(frame) {
            let x = if x.is_finite() { x.clamp(-1.0, 1.0) } else { 0.0 };
            history[self.at] = x;
            history[self.at + TAPS] = x;
        }
        self.at = (self.at + 1) % TAPS;
        let at = self.at;
        self.history.each_ref().map(|history| dot(&history[at..at + TAPS], &FILTER[..]).clamp(-1.0, 1.0))
    }

    pub(super) fn reset(&mut self) {
        *self = Band::new();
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

/// Whether the player has the pad's endpoint open: the mixer hook only
/// copies frames then.
static PLAYING: AtomicBool = AtomicBool::new(false);
static STARTED: AtomicBool = AtomicBool::new(false);

/// Starts the player, once, if the hook is in.
pub(super) fn start() {
    if !HOOKED.load(Ordering::Acquire) || STARTED.swap(true, Ordering::AcqRel) {
        return;
    }
    if let Err(e) = std::thread::Builder::new().name("dualsense haptics".into()).spawn(player::run) {
        tracing::warn!("DualSense: haptics: the player did not start: {e}");
    }
}

/// `LARP_DS_LOG`: the haptics stream's numbers.
mod stats {
    use super::{AtomicU32, AtomicU64, Ordering};

    pub(super) static IN_FRAMES: AtomicU64 = AtomicU64::new(0);
    pub(super) static CLIPPED: AtomicU64 = AtomicU64::new(0);
    /// The input's peak, as f32 bits (positive floats order as their bits).
    pub(super) static PEAK: AtomicU32 = AtomicU32::new(0);
    pub(super) static DROPPED: AtomicU64 = AtomicU64::new(0);
    pub(super) static PLAYED: AtomicU64 = AtomicU64::new(0);
    pub(super) static STARTS: AtomicU64 = AtomicU64::new(0);
    /// The input's sum of squares (of both channels), as f64 bits.
    pub(super) static SQUARES: AtomicU64 = AtomicU64::new(0);
    /// Frames written to the recording so far (`LARP_DS_RECORD`).
    pub(super) static RECORDED: AtomicU64 = AtomicU64::new(0);

    /// A mixer frame's two channels.
    pub(super) fn input(left: &[f32], right: &[f32]) {
        let (mut peak, mut clipped, mut squares) = (0f32, 0u64, 0f64);
        for (l, r) in left.iter().zip(right) {
            squares += f64::from(l * l + r * r) / 2.0;
            let p = l.abs().max(r.abs());
            clipped += u64::from(p > 1.0);
            if p.is_finite() {
                peak = peak.max(p);
            }
        }
        IN_FRAMES.fetch_add(left.len() as u64, Ordering::Relaxed);
        CLIPPED.fetch_add(clipped, Ordering::Relaxed);
        PEAK.fetch_max(peak.to_bits(), Ordering::Relaxed);
        let _ = SQUARES.fetch_update(Ordering::Relaxed, Ordering::Relaxed, |s| Some((f64::from_bits(s) + squares).to_bits()));
    }
}

/// `LARP_DS_LOG=1`: four times a second, while anything goes to the pad,
/// what went: the throttle (R2), whether the PS5's notch and speed limiter
/// held, the limiter's target speed then (with its kill switch) and the
/// frames its re-arm time held it off, the triggers and the light bar the
/// title last asked for, the haptics before the clamp, the speaker (whether
/// selector 6 plays there, what came from `Pad` and what was played), the
/// motor bytes and reports, and the Xbox rumble tracks dropped (with their
/// strongest level).
pub(super) fn trace() {
    let (reports, heavy, light) = super::stats::take();
    let frames = stats::IN_FRAMES.swap(0, Ordering::Relaxed);
    let clipped = stats::CLIPPED.swap(0, Ordering::Relaxed);
    let peak = f32::from_bits(stats::PEAK.swap(0, Ordering::Relaxed));
    let squares = f64::from_bits(stats::SQUARES.swap(0, Ordering::Relaxed));
    let (tracks, track_max) = super::rumble::tracks_dropped();
    let (played, dropped) = (stats::PLAYED.swap(0, Ordering::Relaxed), stats::DROPPED.swap(0, Ordering::Relaxed));
    let sounds = stats::STARTS.swap(0, Ordering::Relaxed);
    let (spoken, spoken_peak, said, unsaid) = super::speaker::stats::take();
    if frames == 0 && reports == 0 && tracks == 0 && spoken == 0 {
        return;
    }
    let db = |v: f64| format!("{:.1}", 10.0 * v.max(1e-12).log10());
    let hex = |bytes: &[u8]| bytes.iter().map(|b| format!("{b:02x}")).collect::<String>();
    let (throttle, notch) = super::notch::state();
    let (limiter, target, kill_switch, rearming) = super::limiter::state();
    let title = *lock(&super::TITLE);
    tracing::info!(
        r2 = format_args!("{throttle:.2}"),
        notch,
        limiter,
        target_mps = %target.map_or("none".into(), |t| format!("{t:.1}")),
        kill_switch,
        rearm_frames = rearming,
        l2_effect = %hex(&title.left),
        r2_effect = %hex(&title.right),
        lightbar = %title.lightbar.map_or("off".into(), |c| hex(&c)),
        haptics_rms_db = %db(squares / frames.max(1) as f64),
        haptics_peak_db = %db(f64::from(peak * peak)),
        clipped_percent = format_args!("{:.1}", 100.0 * clipped as f64 / frames.max(1) as f64),
        speaker = super::speaker::routed(),
        speaker_in = spoken,
        speaker_peak_db = %db(f64::from(spoken_peak * spoken_peak)),
        speaker_played = said,
        speaker_dropped = unsaid,
        reports,
        heavy,
        light,
        tracks_dropped = tracks,
        track_max = format_args!("{track_max:.3}"),
        played,
        sounds,
        dropped,
        recorded = stats::RECORDED.load(Ordering::Relaxed),
        "DualSense trace"
    );
    super::watch::trace();
}

/// `LARP_DS_RECORD=1`: the first six minutes of haptics, from the first
/// sound, to `dualsense_haptics.wav` in the working folder (48 kHz, 32-bit
/// float): channels 1-2 what the actuators get, 3-4 the title's samples
/// clamped, before [`Band`]. Every mixer frame is kept, silent ones too, so
/// the file's time runs with the game's; the trace's `recorded` places each
/// trace line in it.
struct Recorder {
    file: std::io::BufWriter<std::fs::File>,
    left: u32,
}

impl Recorder {
    const FRAMES: u32 = 360 * RATE;
    const NAME: &str = "dualsense_haptics.wav";

    fn create() -> Option<Recorder> {
        use std::io::Write;
        if !std::env::var("LARP_DS_RECORD").is_ok_and(|v| v.trim() == "1") {
            return None;
        }
        let data = Self::FRAMES * 16;
        let mut header = Vec::with_capacity(44);
        header.extend_from_slice(b"RIFF");
        header.extend_from_slice(&(36 + data).to_le_bytes());
        header.extend_from_slice(b"WAVEfmt ");
        header.extend_from_slice(&16u32.to_le_bytes());
        header.extend_from_slice(&3u16.to_le_bytes()); // IEEE float
        header.extend_from_slice(&4u16.to_le_bytes());
        header.extend_from_slice(&RATE.to_le_bytes());
        header.extend_from_slice(&(RATE * 16).to_le_bytes());
        header.extend_from_slice(&16u16.to_le_bytes());
        header.extend_from_slice(&32u16.to_le_bytes());
        header.extend_from_slice(b"data");
        header.extend_from_slice(&data.to_le_bytes());
        let made = std::fs::File::create(Self::NAME).and_then(|file| {
            let mut file = std::io::BufWriter::new(file);
            file.write_all(&header)?;
            Ok(file)
        });
        match made {
            Ok(file) => {
                tracing::info!("DualSense: haptics: recording the first six minutes of haptics to {}", Self::NAME);
                Some(Recorder { file, left: Self::FRAMES })
            }
            Err(e) => {
                tracing::warn!("DualSense: haptics: no recording ({}: {e})", Self::NAME);
                None
            }
        }
    }

    /// Adds a frame; false once the minute is done.
    fn push(&mut self, sent: [f32; 2], clamped: [f32; 2]) -> bool {
        use std::io::Write;
        if self.left == 0 {
            return false;
        }
        self.left -= 1;
        stats::RECORDED.fetch_add(1, Ordering::Relaxed);
        let mut bytes = [0u8; 16];
        for (chunk, v) in bytes.chunks_exact_mut(4).zip([sent[0], sent[1], clamped[0], clamped[1]]) {
            chunk.copy_from_slice(&v.to_le_bytes());
        }
        if self.file.write_all(&bytes).is_err() {
            self.left = 0;
        }
        if self.left == 0 {
            let _ = self.file.flush();
            tracing::info!("DualSense: haptics: recording done ({})", Self::NAME);
        }
        self.left > 0
    }
}

/// Plays the ring on the pad's audio endpoint.
mod player {
    use std::sync::atomic::Ordering;
    use std::time::{Duration, Instant};

    use windows::Win32::Foundation::PROPERTYKEY;
    use windows::Win32::Media::Audio::Endpoints::IAudioEndpointVolume;
    use windows::Win32::Media::Audio::{
        AUDCLNT_SHAREMODE_SHARED, DEVICE_STATE_ACTIVE, IAudioClient, IAudioRenderClient, IMMDevice,
        IMMDeviceEnumerator, MMDeviceEnumerator, eRender,
    };
    use windows::Win32::System::Com::StructuredStorage::PropVariantClear;
    use windows::Win32::System::Com::{CLSCTX_ALL, COINIT_MULTITHREADED, CoCreateInstance, CoInitializeEx, CoTaskMemFree, STGM_READ};
    use windows::Win32::System::Variant::{VT_LPWSTR, VT_UI4};
    use windows::core::GUID;

    use super::super::super::lock;
    use super::super::speaker;
    use super::{Band, PLAYING, RATE, RING, Recorder, stats};

    /// `PKEY_Device_FriendlyName`.
    const FRIENDLY_NAME: PROPERTYKEY = PROPERTYKEY {
        fmtid: GUID::from_u128(0xa45c254e_df1c_4efd_8020_67d146a850e0),
        pid: 14,
    };
    /// `PKEY_AudioEndpoint_Disable_SysFx`: 0 when Windows' audio
    /// enhancements are on for the device.
    const DISABLE_SYSFX: PROPERTYKEY = PROPERTYKEY {
        fmtid: GUID::from_u128(0x1da5d803_d492_4edd_8c23_e0c0ffee7f0e),
        pid: 5,
    };
    /// The buffer asked of WASAPI (100 ns units).
    const BUFFER_HNS: i64 = 400_000;
    /// A sound starts playing once this much of it is queued (16 ms; the
    /// mixer's frames come in bursts, and the endpoint's queue rides them
    /// out), or its first frame has waited as long (a shorter sound).
    const START: usize = 768;
    const START_WAIT: Duration = Duration::from_millis(16);
    /// The endpoint is kept at most this full (24 ms).
    const TARGET: u32 = 1152;
    /// More than this queued in all (60 ms: the mixer's clock well ahead of
    /// the pad's) goes back to [`START`], the oldest frames dropped.
    const MOST: usize = 2880;
    /// Once the queue is empty, the endpoint is kept from running dry with
    /// silence (above 3 ms, topped up by 2 ms), which also plays out the
    /// filter's tail...
    const LOW: u32 = 144;
    const TOP_UP: u32 = 96;
    /// ...until this much silence (50 ms): the sound is over.
    const QUIET: usize = 2400;
    /// `WAVE_FORMAT_IEEE_FLOAT`, `WAVE_FORMAT_EXTENSIBLE`,
    /// `KSDATAFORMAT_SUBTYPE_IEEE_FLOAT`.
    const FLOAT_TAG: u16 = 3;
    const EXTENSIBLE_TAG: u16 = 0xfffe;
    const FLOAT_SUBTYPE: GUID = GUID::from_u128(0x00000003_0000_0010_8000_00aa00389b71);

    /// One stream's way to the endpoint: a sound starts once [`START`] of it
    /// is queued (or its first frame has waited [`START_WAIT`]) and ends after
    /// [`QUIET`] frames with nothing from it.
    #[derive(Default)]
    pub(super) struct Stream {
        pub(super) playing: bool,
        waiting: Option<Instant>,
        quiet: usize,
    }

    impl Stream {
        /// Whether to take its frames now, with `queued` of them waiting.
        pub(super) fn ready(&mut self, queued: usize) -> bool {
            if self.playing {
                return true;
            }
            if queued == 0 {
                self.waiting = None;
                return false;
            }
            let since = *self.waiting.get_or_insert_with(Instant::now);
            if queued < START && since.elapsed() < START_WAIT {
                return false;
            }
            *self = Stream { playing: true, waiting: None, quiet: 0 };
            true
        }

        /// After `n` frames went out, `real` of them its own: false once the
        /// sound is over.
        pub(super) fn played(&mut self, n: usize, real: usize) -> bool {
            self.quiet = if real > 0 { 0 } else { self.quiet + n };
            if self.quiet >= QUIET {
                self.playing = false;
            }
            self.playing
        }
    }

    /// The oldest frames to drop from `queued` when it and the endpoint's
    /// `padding` together pass [`MOST`] (the mixer's clock ahead of the
    /// pad's): back to [`START`].
    pub(super) fn excess(queued: usize, padding: u32) -> usize {
        let total = queued + padding as usize;
        if total > MOST { (total - START).min(queued) } else { 0 }
    }

    pub(super) fn run() {
        // SAFETY: COM on this thread of ours.
        if let Err(e) = unsafe { CoInitializeEx(None, COINIT_MULTITHREADED) }.ok() {
            tracing::warn!("DualSense: haptics: no COM ({e}); not played");
            return;
        }
        let mut told = false;
        loop {
            if super::super::RELEASING.load(Ordering::Acquire) {
                return;
            }
            if super::super::active() {
                // SAFETY: COM calls with what is built here.
                match unsafe { find() } {
                    Ok(Some((device, name))) => {
                        told = false;
                        // SAFETY: as above.
                        let played = unsafe { play(&device, &name) };
                        speaker::route(false);
                        PLAYING.store(false, Ordering::Release);
                        lock(&RING).clear();
                        match played {
                            Ok(true) => {}
                            // Not a format it can play: it will not become one.
                            Ok(false) => return,
                            Err(e) => tracing::warn!("DualSense: haptics: stopped ({e}); looking for the pad's audio again"),
                        }
                    }
                    Ok(None) if !told => {
                        tracing::warn!("DualSense: haptics: no 4-channel DualSense audio device (haptics need USB); looking every few seconds");
                        told = true;
                    }
                    Ok(None) => {}
                    Err(e) => tracing::warn!("DualSense: haptics: the audio devices could not be listed: {e}"),
                }
            }
            std::thread::sleep(Duration::from_secs(3));
        }
    }

    /// The pad's endpoint: a render endpoint of its name with 4 channels.
    unsafe fn find() -> windows::core::Result<Option<(IMMDevice, String)>> {
        // SAFETY: COM calls with what is built here; the property and the
        // mix format are freed after reading.
        unsafe {
            let devices: IMMDeviceEnumerator = CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)?;
            let list = devices.EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE)?;
            for i in 0..list.GetCount()? {
                let device = list.Item(i)?;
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
                if !(name.contains("DualSense") || name.contains("Wireless Controller")) {
                    continue;
                }
                let client: IAudioClient = device.Activate(CLSCTX_ALL, None)?;
                let format = client.GetMixFormat()?;
                let channels = (*format).nChannels;
                CoTaskMemFree(Some(format as *const _));
                if channels == 4 {
                    return Ok(Some((device, name)));
                }
            }
            Ok(None)
        }
    }

    /// Warns of what Windows may do to the samples on the way: a volume
    /// below 100% or mute (the PS5 has none), or audio enhancements.
    unsafe fn check_endpoint(device: &IMMDevice, name: &str) {
        // SAFETY: COM calls on the endpoint; the property is freed after.
        unsafe {
            if let Ok(volume) = device.Activate::<IAudioEndpointVolume>(CLSCTX_ALL, None) {
                let level = volume.GetMasterVolumeLevelScalar().unwrap_or(1.0);
                let muted = volume.GetMute().is_ok_and(|m| m.as_bool());
                if level < 0.995 || muted {
                    tracing::warn!(
                        "DualSense: haptics: Windows has \"{name}\" at {}%{}; Windows may scale the haptics and the speaker with it (the PS5 has no such volume for them): set it to 100% and unmuted (Sound settings)",
                        (level * 100.0).round(),
                        if muted { " and muted" } else { "" }
                    );
                }
            }
            let enhanced = device.OpenPropertyStore(STGM_READ).ok().and_then(|store| {
                let mut value = store.GetValue(&DISABLE_SYSFX).ok()?;
                let inner = &value.Anonymous.Anonymous;
                let on = (inner.vt == VT_UI4).then(|| inner.Anonymous.ulVal == 0);
                let _ = PropVariantClear(&mut value);
                on
            });
            if enhanced == Some(true) {
                tracing::warn!("DualSense: haptics: Windows audio enhancements are on for \"{name}\" and may reshape the haptics: turn them off (Sound settings)");
            }
        }
    }

    /// Plays until the pad goes or the process ends; false when the
    /// endpoint's format is not one it plays.
    unsafe fn play(device: &IMMDevice, name: &str) -> windows::core::Result<bool> {
        // SAFETY: COM calls with what is built here; the render buffer is
        // written between `GetBuffer` and `ReleaseBuffer` only.
        unsafe {
            let client: IAudioClient = device.Activate(CLSCTX_ALL, None)?;
            let format = client.GetMixFormat()?;
            let f = *format;
            let float = f.wFormatTag == FLOAT_TAG
                || (f.wFormatTag == EXTENSIBLE_TAG
                    && f.cbSize >= 22
                    && (format as *const u8).add(24).cast::<GUID>().read_unaligned() == FLOAT_SUBTYPE);
            let channels = usize::from(f.nChannels);
            let (rate, bits) = (f.nSamplesPerSec, f.wBitsPerSample);
            let result = client.Initialize(AUDCLNT_SHAREMODE_SHARED, 0, BUFFER_HNS, 0, format, None);
            CoTaskMemFree(Some(format as *const _));
            result?;
            if !(float && bits == 32 || !float && bits == 16) || rate != RATE || channels < 4 {
                tracing::warn!(rate, bits, channels, "DualSense: haptics: \"{name}\" is not 48 kHz 4-channel float or 16-bit; not played");
                return Ok(false);
            }
            check_endpoint(device, name);
            let size = client.GetBufferSize()?;
            let render: IAudioRenderClient = client.GetService()?;
            client.Start()?;
            PLAYING.store(true, Ordering::Release);
            tracing::info!("DualSense: haptics: playing on \"{name}\" channels 3 and 4, nothing above 1.5 kHz (as the PS5 sends them)");
            let mut band = Band::new();
            let mut recorder = Recorder::create();
            let (mut haptics, mut voice) = (Stream::default(), Stream::default());
            let mut input = vec![[0f32; 2]; size as usize];
            let mut spoken = vec![0f32; size as usize];
            let mut out = vec![0f32; size as usize * channels];
            loop {
                std::thread::sleep(Duration::from_millis(2));
                if super::super::RELEASING.load(Ordering::Acquire) || !super::super::active() {
                    break;
                }
                // The Pad group may be made after the endpoint opened.
                speaker::route(true);
                let padding = client.GetCurrentPadding()?;
                let room = TARGET.min(size).saturating_sub(padding) as usize;
                let haptic_frames = {
                    let mut ring = lock(&RING);
                    let was = haptics.playing;
                    if !haptics.ready(ring.len()) {
                        0
                    } else {
                        if !was {
                            stats::STARTS.fetch_add(1, Ordering::Relaxed);
                        }
                        let over = excess(ring.len(), padding);
                        ring.drain(..over);
                        stats::DROPPED.fetch_add(over as u64, Ordering::Relaxed);
                        ring.len()
                    }
                };
                let speaker_frames = if voice.ready(speaker::queued()) {
                    speaker::drop_oldest(excess(speaker::queued(), padding));
                    speaker::queued()
                } else {
                    0
                };
                // Both streams come from the same mixer frames: taken
                // together, and one alone only while the other has none.
                let n = match (haptic_frames, speaker_frames) {
                    (0, s) => s,
                    (h, 0) => h,
                    (h, s) => h.min(s),
                }
                .min(room);
                let n = if n > 0 {
                    n
                } else if (haptics.playing || voice.playing) && padding < LOW {
                    // Nothing came: silence through the filter, keeping the
                    // endpoint from running dry and playing out the tail.
                    ((LOW + TOP_UP - padding) as usize).min(room)
                } else {
                    continue;
                };
                let real = if haptics.playing {
                    let mut ring = lock(&RING);
                    let real = n.min(ring.len());
                    for (slot, frame) in input.iter_mut().zip(ring.drain(..real)) {
                        *slot = frame;
                    }
                    real
                } else {
                    0
                };
                input[real..n].fill([0.0; 2]);
                let said = if voice.playing { speaker::drain_into(&mut spoken[..n]) } else { 0 };
                spoken[said..n].fill(0.0);
                out[..n * channels].fill(0.0);
                for (i, o) in out.chunks_exact_mut(channels).take(n).enumerate() {
                    o[1] = spoken[i];
                    if !haptics.playing {
                        continue;
                    }
                    let frame = input[i];
                    let sent = band.push(frame);
                    o[2] = sent[0];
                    o[3] = sent[1];
                    if let Some(r) = recorder.as_mut()
                        && i < real
                        && !r.push(sent, frame.map(|x| x.clamp(-1.0, 1.0)))
                    {
                        recorder = None;
                    }
                }
                let data = render.GetBuffer(n as u32)?;
                if float {
                    std::ptr::copy_nonoverlapping(out.as_ptr(), data.cast::<f32>(), n * channels);
                } else {
                    let data = std::slice::from_raw_parts_mut(data.cast::<i16>(), n * channels);
                    for (d, &s) in data.iter_mut().zip(&out[..n * channels]) {
                        *d = (s * 32767.0).round() as i16;
                    }
                }
                render.ReleaseBuffer(n as u32, 0)?;
                stats::PLAYED.fetch_add(n as u64, Ordering::Relaxed);
                speaker::stats::PLAYED.fetch_add(said as u64, Ordering::Relaxed);
                if haptics.playing && !haptics.played(n, real) {
                    band.reset();
                }
                if voice.playing {
                    voice.played(n, said);
                }
            }
            let _ = client.Stop();
            Ok(true)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// The gain at `hz` of what [`Band`] gives the pad, read the way the
    /// pad reads it (every 16th sample), against the input's.
    fn gain_db(hz: f64) -> f64 {
        let mut band = Band::new();
        let n = 48_000;
        let tone = |i: usize| 0.5 * (2.0 * std::f64::consts::PI * hz * i as f64 / 48_000.0).sin();
        let picked: Vec<f64> = (0..n).map(|i| f64::from(band.push([tone(i) as f32; 2])[0])).step_by(STEP).collect();
        // After the filter's start, the 3 kHz samples' power against the
        // tone's (0.125 for 0.5 amplitude).
        let tail = &picked[picked.len() / 2..];
        let power = tail.iter().map(|x| x * x).sum::<f64>() / tail.len() as f64;
        10.0 * (power / 0.125).log10()
    }

    #[test]
    fn passes_the_band_and_folds_nothing_back() {
        for hz in [30.0, 100.0, 250.0, 500.0, 1000.0] {
            let db = gain_db(hz);
            assert!(db.abs() < 0.3, "{hz} Hz: {db:.2} dB");
        }
        // Above 1.5 kHz the pad would read a tone folded below it.
        for hz in [1600.0, 2000.0, 2700.0, 3100.0, 4500.0, 9000.0] {
            let db = gain_db(hz);
            assert!(db < -38.0, "{hz} Hz folds back at {db:.1} dB");
        }
    }

    #[test]
    fn streams_start_and_end_together() {
        use player::{Stream, excess};
        let mut s = Stream::default();
        assert!(!s.ready(0));
        // A whole start's worth queued: it starts at once, and keeps going
        // while frames come.
        assert!(s.ready(768));
        assert!(s.played(256, 256));
        assert!(s.played(2000, 0));
        // 2400 frames with nothing from it: the sound is over.
        assert!(!s.played(400, 0));
        assert!(!s.playing);
        // The mixer ahead of the pad: back to a start's worth in all.
        assert_eq!(excess(100, 1000), 0);
        assert_eq!(excess(2500, 500), 2500 + 500 - 768);
        assert_eq!(excess(2000, 1000), 2000);
    }

    #[test]
    fn clamped_and_unity_at_rest() {
        // Clamped input never leaves -1..1.
        let mut band = Band::new();
        assert!((0..2000).map(|_| band.push([50.0, -50.0])).all(|s| s[0] <= 1.0 && s[1] >= -1.0));
        // A constant passes as it is, at full resolution (no 8-bit steps).
        let mut band = Band::new();
        let last = (0..2000).map(|_| band.push([0.003, -0.25])).last().unwrap();
        assert!((last[0] - 0.003).abs() < 1e-5 && (last[1] + 0.25).abs() < 1e-5, "{last:?}");
        // Quiet texture is kept: a -50 dB tone comes out, not rounded to 0.
        let mut band = Band::new();
        let tone = |i: usize| 0.003 * (2.0 * std::f32::consts::PI * 150.0 * i as f32 / 48_000.0).sin();
        let out: Vec<f32> = (0..9600).map(|i| band.push([tone(i); 2])[0]).collect();
        let peak = out[4800..].iter().fold(0f32, |m, x| m.max(x.abs()));
        assert!((peak - 0.003).abs() < 2e-4, "{peak}");
    }

}
