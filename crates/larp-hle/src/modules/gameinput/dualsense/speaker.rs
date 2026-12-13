//! The DualSense's speaker, as the PS5 build drives it.
//!
//! The PS5 build makes one more mix group than the Xbox build: `Pad`, mono,
//! made and registered just before `PadHaptics` (PS5 `0x2ddb4c0`, its
//! group kept at +0x3cd38 of the mix manager and its index at `0xe7a7dc6`).
//! A sound whose output selector is 6 goes there: the selector's group is
//! `Pad` (both of the routing's lookup tables, `0x9d47694` and `0x9d476c8`),
//! and its send is one mono send at twice the voice's gain, with no pan
//! (`0x1c5eb97`), before the haptics a flagged sound also gets. Each mixer
//! frame the output stage hands the group's 256 samples, clamped to -1..1,
//! to the pad's speaker port (`0x8388301`; the recording: mono, in the first
//! 256 floats of the port's buffer, the phone's sounds, a call, the police
//! radio). Where the pad has no speaker the routing puts selector 6 on
//! selector 2's group, the television's (PS5 and Xbox alike, `0x144de67b0`).
//!
//! The Xbox build makes no `Pad` group, and its routing always takes that
//! fallback; its selector-6 case keeps only the haptics. Here, while a
//! DualSense is open and its USB audio is playing:
//!
//! - `Pad` is made and registered before `PadHaptics`, as on the PS5 (the
//!   call to `PadHaptics`' maker in the audio set-up, `0x141d2dd9d`);
//! - the fallback leaves selector 6 alone (`0x144de69cf`);
//! - the selector's group lookup (`0x144de7250`, called at `0x144de6ab3`)
//!   gives `Pad` for selector 6;
//! - the selector-6 case (`0x144de6bc0`) makes the PS5's send with the
//!   title's own send (`0x144de7800`: group, gain, the voice's sends, the
//!   channel) before the haptics;
//! - the group's frame is taken at the mixer's output step (`haptics`) and
//!   played on the speaker: the pad's 4-channel USB audio, channel 2, with
//!   the pad's output path set to its speaker (`set_report`).
//!
//! The same voice also goes to the television as it goes there without
//! the speaker: the routing's send for its group (`0x144de7060`: the group
//! selector 2 looks up, the voice's gain, its pan from the routing's frame,
//! its sends), so the phone, calls and the police radio are heard from the
//! pad and the television at once. The television's send is never left
//! out: with the speaker off, not playing or not there, selector 6 goes to
//! the television alone, as on a PS5 whose pad has no speaker.
//! `LARP_DS_SPEAKER=0` turns off only the pad's speaker; the sounds stay on
//! the television.

use std::collections::VecDeque;
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, AtomicI32, AtomicU32, AtomicU64, AtomicUsize, Ordering};

use super::super::lock;
use super::haptics::{FRAME, GROUP_BUFFERS, GROUP_CHANNELS, GROUP_COUNT, GROUP_SIZE, GROUPS, MANAGER};

/// The call to `PadHaptics`' maker in the audio set-up.
const MAKERS_CALL: usize = 0x1d2_dd9d;
const MAKERS_CALL_BYTES: [u8; 5] = [0xe8, 0x2e, 0x52, 0xf8, 0x03];
const PAD_HAPTICS_MAKER: usize = 0x5cb_2fd0;
/// The mix manager's group maker and its registration.
const MAKE_GROUP: usize = 0x180_e380;
const REGISTER_GROUP: usize = 0x58f_baa0;
/// In the manager: the room for groups (u32, beside the count of groups
/// made), and the registered groups' count (of 18 places from +0x1240).
const GROUP_ROOM: usize = 0x10;
const REGISTERED: usize = 0x12d0;
const REGISTER_ROOM: u32 = 18;

/// The routing's fallback, `mov edi, 2` (the voice's selector 6 made 2).
const FALLBACK: usize = 0x4de_69cf;
const FALLBACK_BYTES: [u8; 5] = [0xbf, 0x02, 0x00, 0x00, 0x00];
/// The selector's group lookup and its call in the routing.
const LOOKUP: usize = 0x4de_7250;
const LOOKUP_CALL: usize = 0x4de_6ab3;
const LOOKUP_CALL_BYTES: [u8; 5] = [0xe8, 0x98, 0x07, 0x00, 0x00];
/// The routing's `je` to its selector-6 case, and the case.
const SELECTOR_6: usize = 0x4de_6bc0;
const SELECTOR_6_BYTES: [u8; 6] = [0x0f, 0x84, 0xf6, 0x03, 0x00, 0x00];
const SELECTOR_6_CASE: usize = 0x4de_6fbc;
/// The title's single-channel send: group (ecx), gain (xmm1), the voice's
/// sends (r8), the channel (r9d); its first bytes.
const SEND: usize = 0x4de_7800;
const SEND_ENTRY: [u8; 8] = [0x48, 0x83, 0xec, 0x48, 0x83, 0xf9, 0xff, 0x74];

/// The routing's send to a group with the voice's pan: group (ecx), gain
/// (xmm1), the pan (r8: four vectors in the routing's frame at +0x50), the
/// voice's sends (r9); its first bytes.
const PAN_SEND: usize = 0x4de_7060;
const PAN_SEND_ENTRY: [u8; 8] = [0x83, 0xf9, 0xff, 0x74, 0x3d, 0xc4, 0xe2, 0x79];

/// The most samples kept waiting (50 ms).
const BACKLOG: usize = 2400;

/// The output report's audio fields (SDL's `DS5EffectsState_t`): the
/// enable bits for the speaker's volume (0x20) and the audio control
/// (0x80) in byte 0, the speaker's volume (byte 5), and the output path
/// (bits 4-5 of byte 7): 3, the right channel on the speaker.
const ENABLE_SPEAKER_VOLUME: u8 = 0x20;
const ENABLE_AUDIO_CONTROL: u8 = 0x80;
const SPEAKER_VOLUME: u8 = 0x64;
const PATH_SPEAKER: u8 = 0x30;

static BASE: AtomicUsize = AtomicUsize::new(0);
static INSTALLED: AtomicBool = AtomicBool::new(false);
/// `Pad`: the group and its index (-1 until made).
static GROUP: AtomicUsize = AtomicUsize::new(0);
static GROUP_ID: AtomicI32 = AtomicI32::new(-1);
/// Read by the fallback's stub: 1 while selector 6 goes to `Pad`; and
/// whether it ever did.
static ROUTED: AtomicU32 = AtomicU32::new(0);
static EVER: AtomicBool = AtomicBool::new(false);
/// The selector's group lookup in the image, for [`stub`].
static LOOKUP_AT: AtomicUsize = AtomicUsize::new(0);
static SEND_AT: AtomicUsize = AtomicUsize::new(0);
static PAN_SEND_AT: AtomicUsize = AtomicUsize::new(0);
/// The television's group for the voice being routed to `Pad` (-1: none),
/// set by [`group_for`] just before [`selector_6`] reads
/// it in the same routing call.
static TV_GROUP: AtomicI32 = AtomicI32::new(-1);
static CASE_AT: AtomicUsize = AtomicUsize::new(0);
/// The group's samples from the mixer to the player.
static RING: Mutex<VecDeque<f32>> = Mutex::new(VecDeque::new());

/// `LARP_DS_SPEAKER=0` leaves the speaker out.
fn enabled() -> bool {
    std::env::var("LARP_DS_SPEAKER").map_or(true, |v| v.trim() != "0")
}



/// Places the hooks.
///
/// # Safety
/// The image of `crate::mouselook::BUILD` is mapped at `base` and no title
/// code runs yet.
pub(super) unsafe fn install(base: usize) -> Result<(), String> {
    if !enabled() {
        return Err("off (LARP_DS_SPEAKER=0); selector 6 stays on the television".into());
    }
    // All or none: every site is compared before any is written.
    let sites: [(usize, &[u8]); 6] = [
        (MAKERS_CALL, &MAKERS_CALL_BYTES),
        (FALLBACK, &FALLBACK_BYTES),
        (LOOKUP_CALL, &LOOKUP_CALL_BYTES),
        (SELECTOR_6, &SELECTOR_6_BYTES),
        (SEND, &SEND_ENTRY),
        (PAN_SEND, &PAN_SEND_ENTRY),
    ];
    for (rva, bytes) in sites {
        // SAFETY: the caller's; mapped code.
        if unsafe { std::slice::from_raw_parts((base + rva) as *const u8, bytes.len()) } != bytes {
            return Err(format!("title+{rva:#x} is not the expected code"));
        }
    }
    BASE.store(base, Ordering::Release);
    LOOKUP_AT.store(base + LOOKUP, Ordering::Release);
    SEND_AT.store(base + SEND, Ordering::Release);
    PAN_SEND_AT.store(base + PAN_SEND, Ordering::Release);
    CASE_AT.store(base + SELECTOR_6_CASE, Ordering::Release);
    lock(&RING).reserve(BACKLOG);
    // SAFETY: the caller's; each site was compared above.
    unsafe {
        larp_loader::call_site(base + MAKERS_CALL, &MAKERS_CALL_BYTES, make_groups as *const () as usize)
            .map_err(|e| format!("the group makers: {e}"))?;
        larp_loader::call_stub(base + FALLBACK, &FALLBACK_BYTES, &fallback_stub())
            .map_err(|e| format!("the routing's fallback: {e}"))?;
        larp_loader::call_site(base + LOOKUP_CALL, &LOOKUP_CALL_BYTES, group_for as *const () as usize)
            .map_err(|e| format!("the group lookup: {e}"))?;
        larp_loader::jump_site(base + SELECTOR_6, &SELECTOR_6_BYTES, selector_6 as *const () as usize)
            .map_err(|e| format!("the selector-6 case: {e}"))?;
    }
    INSTALLED.store(true, Ordering::Release);
    Ok(())
}

/// In place of `mov edi, 2`: 6 (the voice's own selector) while selector 6
/// goes to `Pad`, else 2; every other register and the flags as they were.
fn fallback_stub() -> Vec<u8> {
    let mut code = vec![0x50, 0x9c]; // push rax; pushfq
    code.extend_from_slice(&[0x48, 0xb8]); // mov rax, &ROUTED
    code.extend_from_slice(&(&ROUTED as *const AtomicU32 as u64).to_le_bytes());
    code.extend_from_slice(&[0x83, 0x38, 0x00]); // cmp dword [rax], 0
    code.extend_from_slice(&[0xbf, 0x02, 0x00, 0x00, 0x00]); // mov edi, 2
    code.extend_from_slice(&[0x74, 0x05]); // je +5
    code.extend_from_slice(&[0xbf, 0x06, 0x00, 0x00, 0x00]); // mov edi, 6
    code.extend_from_slice(&[0x9d, 0x58, 0xc3]); // popfq; pop rax; ret
    code
}

/// In place of the call to `PadHaptics`' maker: `Pad` first, as the PS5
/// makes it (`0x2ddb4c0`: one channel, then registered), then `PadHaptics`.
extern "system" fn make_groups() {
    let base = BASE.load(Ordering::Acquire);
    // SAFETY: the title's mix manager, during its audio set-up, on its
    // thread; its maker and registration with the PS5's arguments.
    unsafe {
        let manager = *((base + MANAGER) as *const usize);
        if manager != 0 {
            let room = *((manager + GROUP_ROOM) as *const u32);
            let made = *((manager + GROUP_COUNT) as *const u32);
            let registered = *((manager + REGISTERED) as *const u32);
            if made < room && registered < REGISTER_ROOM {
                let make: extern "system" fn(usize, *const u8, u32, u8, u8, i32) -> usize =
                    std::mem::transmute(base + MAKE_GROUP);
                let register: extern "system" fn(usize, usize) = std::mem::transmute(base + REGISTER_GROUP);
                let group = make(manager, c"Pad".as_ptr().cast(), 1, 1, 0, -1);
                let groups = *((manager + GROUPS) as *const usize);
                if let Some(id) = index(group, groups) {
                    register(manager, group);
                    GROUP.store(group, Ordering::Release);
                    GROUP_ID.store(id, Ordering::Release);
                    tracing::info!(group = id, "DualSense: speaker: the PS5's Pad group made");
                }
            } else {
                tracing::warn!(made, room, registered, "DualSense: speaker: no room for the Pad group; selector 6 stays on the television");
            }
        }
        let original: extern "system" fn() = std::mem::transmute(base + PAD_HAPTICS_MAKER);
        original();
    }
}

/// A group's index among the manager's groups (`0x144eef150`).
fn index(group: usize, groups: usize) -> Option<i32> {
    let offset = group.checked_sub(groups).filter(|_| groups != 0)?;
    (offset % GROUP_SIZE == 0).then(|| i32::try_from(offset / GROUP_SIZE).ok()).flatten()
}

/// In place of the routing's call to the selector's group lookup: `Pad` for
/// selector 6 while it is routed there, as the PS5's tables give it.
extern "system" fn group_for(engine: usize, selector: u32, flag: u8) -> i32 {
    // SAFETY: the lookup as it was, with its arguments.
    let original: extern "system" fn(usize, u32, u8) -> i32 =
        unsafe { std::mem::transmute(LOOKUP_AT.load(Ordering::Relaxed)) };
    let id = GROUP_ID.load(Ordering::Relaxed);
    if selector == 6 && id >= 0 && ROUTED.load(Ordering::Relaxed) != 0 {
        // The television's group as the voice would have it without the
        // speaker (selector 2, the fallback's), for its second send.
        TV_GROUP.store(original(engine, 2, flag), Ordering::Relaxed);
        return id;
    }
    original(engine, selector, flag)
}

/// The routing's selector-6 case, entered from its `je`: when the voice's
/// group (r15d) is `Pad`, the PS5's send, `0x144de7800(Pad, 2 x gain
/// (xmm6), the voice's sends (rdi), channel 0)`, and the television's, the
/// routing's own send for selector 2's group, `0x144de7060(TV, gain (xmm6),
/// the voice's pan (the routing's frame +0x50), the voice's sends (rdi))`,
/// as the voice gets without the speaker; then the case as it was (the
/// haptics of a flagged sound). The sends use only registers the case sets
/// before it reads them (callee-saved: r14, r15, rbx, rdi, xmm6); the stack
/// stays 16-aligned for the calls.
#[unsafe(naked)]
extern "system" fn selector_6() {
    core::arch::naked_asm!(
        "cmp r15d, dword ptr [rip + {id}]",
        "jne 2f",
        "sub rsp, 0x20",
        "mov ecx, r15d",
        "vaddss xmm1, xmm6, xmm6",
        "mov r8, rdi",
        "xor r9d, r9d",
        "call qword ptr [rip + {send}]",
        "mov ecx, dword ptr [rip + {tv}]",
        "cmp ecx, -1",
        "je 3f",
        "vmovaps xmm1, xmm6",
        "lea r8, [rsp + 0x70]",
        "mov r9, rdi",
        "call qword ptr [rip + {pan_send}]",
        "3:",
        "add rsp, 0x20",
        "2:",
        "jmp qword ptr [rip + {case}]",
        id = sym GROUP_ID,
        send = sym SEND_AT,
        tv = sym TV_GROUP,
        pan_send = sym PAN_SEND_AT,
        case = sym CASE_AT,
    )
}

/// Whether selector 6 goes to `Pad` now, and the report's audio fields: set
/// by the player while it plays the pad's USB audio (the speaker's
/// channel), cleared when it stops.
pub(super) fn route(on: bool) {
    let on = on && INSTALLED.load(Ordering::Acquire) && GROUP_ID.load(Ordering::Acquire) >= 0;
    if ROUTED.swap(u32::from(on), Ordering::AcqRel) != u32::from(on) {
        if on {
            EVER.store(true, Ordering::Relaxed);
            tracing::info!("DualSense: speaker: selector 6 (phone, calls, radio) on the pad's speaker and the television, as on the PS5");
        } else {
            lock(&RING).clear();
        }
    }
}

/// Whether the speaker is playing (the report then carries its fields).
pub(super) fn routed() -> bool {
    ROUTED.load(Ordering::Relaxed) != 0
}

/// What the report says of the pad's audio.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub(super) enum Audio {
    /// Nothing: the pad's audio as it is.
    Untouched,
    /// The speaker's volume, and the output path to the speaker.
    Speaker,
    /// The output path back to the pad's own (headphones), once the speaker
    /// is done with.
    Restored,
}

/// The report's audio for now, after `before`: the speaker while it plays,
/// its path given back once when it stops (or on the way out, `ending`, if
/// it ever played), and otherwise nothing.
pub(super) fn audio(before: Audio, ending: bool) -> Audio {
    if !ending && routed() {
        Audio::Speaker
    } else if before == Audio::Speaker || ending && EVER.load(Ordering::Relaxed) {
        Audio::Restored
    } else {
        Audio::Untouched
    }
}

/// The report's audio fields for `audio`.
pub(super) fn set_report(e: &mut [u8], audio: Audio) {
    match audio {
        Audio::Untouched => {}
        Audio::Speaker => {
            e[0] |= ENABLE_AUDIO_CONTROL | ENABLE_SPEAKER_VOLUME;
            e[5] = SPEAKER_VOLUME;
            e[7] = (e[7] & !0x30) | PATH_SPEAKER;
        }
        Audio::Restored => {
            e[0] |= ENABLE_AUDIO_CONTROL;
            e[7] &= !0x30;
        }
    }
}

/// At the mixer's output step: whether `group` is `Pad`.
pub(super) fn is_pad(group: usize) -> bool {
    group != 0 && GROUP.load(Ordering::Relaxed) == group
}

/// Copies `Pad`'s frame (channel 1, clamped as the PS5 clamps it) into the
/// ring, while routed.
///
/// # Safety
/// `group` is `Pad`, in its output step.
pub(super) unsafe fn take(group: usize) {
    if !routed() {
        return;
    }
    // SAFETY: the group's first channel buffer, of FRAME floats.
    unsafe {
        if *((group + GROUP_CHANNELS) as *const u32) == 0 {
            return;
        }
        let samples = *((group + GROUP_BUFFERS) as *const *const f32);
        if samples.is_null() {
            return;
        }
        let samples = std::slice::from_raw_parts(samples, FRAME);
        let mut ring = lock(&RING);
        if ring.is_empty() && samples.iter().all(|&s| s == 0.0) {
            return;
        }
        if super::logging() {
            stats::input(samples);
        }
        ring.extend(samples.iter().map(|&s| if s.is_finite() { s.clamp(-1.0, 1.0) } else { 0.0 }));
        let over = ring.len().saturating_sub(BACKLOG);
        if over > 0 {
            ring.drain(..over);
            stats::DROPPED.fetch_add(over as u64, Ordering::Relaxed);
        }
    }
}

/// Fills `out` from the oldest samples, as far as there are: how many.
pub(super) fn drain_into(out: &mut [f32]) -> usize {
    let mut ring = lock(&RING);
    let n = out.len().min(ring.len());
    for (slot, s) in out.iter_mut().zip(ring.drain(..n)) {
        *slot = s;
    }
    n
}

/// Samples waiting.
pub(super) fn queued() -> usize {
    lock(&RING).len()
}

/// Drops the oldest `n` samples (the mixer's clock ahead of the pad's).
pub(super) fn drop_oldest(n: usize) {
    let mut ring = lock(&RING);
    let n = n.min(ring.len());
    ring.drain(..n);
    stats::DROPPED.fetch_add(n as u64, Ordering::Relaxed);
}

/// `LARP_DS_LOG`: what went to the speaker.
pub(super) mod stats {
    use super::{AtomicU32, AtomicU64, Ordering};

    pub(in super::super) static FRAMES: AtomicU64 = AtomicU64::new(0);
    pub(in super::super) static PEAK: AtomicU32 = AtomicU32::new(0);
    pub(in super::super) static PLAYED: AtomicU64 = AtomicU64::new(0);
    pub(in super::super) static DROPPED: AtomicU64 = AtomicU64::new(0);

    pub(super) fn input(samples: &[f32]) {
        let peak = samples.iter().filter(|s| s.is_finite()).fold(0f32, |m, s| m.max(s.abs()));
        FRAMES.fetch_add(samples.len() as u64, Ordering::Relaxed);
        PEAK.fetch_max(peak.to_bits(), Ordering::Relaxed);
    }

    /// Since the last call: the samples taken from `Pad`, their peak, the
    /// samples played and dropped.
    pub(in super::super) fn take() -> (u64, f32, u64, u64) {
        (
            FRAMES.swap(0, Ordering::Relaxed),
            f32::from_bits(PEAK.swap(0, Ordering::Relaxed)),
            PLAYED.swap(0, Ordering::Relaxed),
            DROPPED.swap(0, Ordering::Relaxed),
        )
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_sites_line_up() {
        // The pan send starts `cmp ecx, -1; je` (no group, no send).
        assert_eq!(PAN_SEND_ENTRY[..4], [0x83, 0xf9, 0xff, 0x74]);
        // The calls' displacements name the functions they call.
        let target = |site: usize, bytes: &[u8]| {
            (site + 5).wrapping_add_signed(i32::from_le_bytes(bytes[1..5].try_into().unwrap()) as isize)
        };
        assert_eq!(target(MAKERS_CALL, &MAKERS_CALL_BYTES), PAD_HAPTICS_MAKER);
        assert_eq!(target(LOOKUP_CALL, &LOOKUP_CALL_BYTES), LOOKUP);
        let je = (SELECTOR_6 + 6).wrapping_add_signed(i32::from_le_bytes(SELECTOR_6_BYTES[2..].try_into().unwrap()) as isize);
        assert_eq!(je, SELECTOR_6_CASE);
    }

    #[test]
    fn group_indices_as_the_title_counts_them() {
        assert_eq!(index(0x1000 + 3 * GROUP_SIZE, 0x1000), Some(3));
        assert_eq!(index(0x1000, 0x1000), Some(0));
        assert_eq!(index(0x1001, 0x1000), None);
        assert_eq!(index(0x800, 0x1000), None);
        assert_eq!(index(0x1000, 0), None);
    }

    #[test]
    fn the_fallback_stub_fits_a_slot_and_picks_the_selector() {
        let code = fallback_stub();
        assert!(code.len() <= 48);
        assert_eq!(code[..2], [0x50, 0x9c]);
        assert_eq!(code[code.len() - 3..], [0x9d, 0x58, 0xc3]);
        // `je` skips exactly the `mov edi, 6`.
        let je = code.iter().position(|&b| b == 0x74).unwrap();
        assert_eq!(code[je + 1], 5);
        assert_eq!(code[je + 2..je + 7], [0xbf, 0x06, 0, 0, 0]);
    }

    #[test]
    fn report_fields() {
        let mut e = [0u8; 47];
        e[0] = 0x0d;
        e[10] = 0x21;
        set_report(&mut e, Audio::Speaker);
        assert_eq!((e[0], e[5], e[7], e[10]), (0x0d | 0xa0, 0x64, 0x30, 0x21));
        set_report(&mut e, Audio::Restored);
        assert_eq!(e[7] & 0x30, 0);
        assert_eq!(e[0] & 0x80, 0x80);
        // Untouched: the pad's audio as SDL and the pad have it.
        let mut e = [0u8; 47];
        set_report(&mut e, Audio::Untouched);
        assert!(e.iter().all(|&b| b == 0));
    }

    #[test]
    fn the_path_is_given_back_once() {
        // Not routed (no test routes it): untouched, unless the speaker
        // played in the last report.
        assert_eq!(audio(Audio::Untouched, false), Audio::Untouched);
        assert_eq!(audio(Audio::Speaker, false), Audio::Restored);
        assert_eq!(audio(Audio::Restored, false), Audio::Untouched);
    }
}
