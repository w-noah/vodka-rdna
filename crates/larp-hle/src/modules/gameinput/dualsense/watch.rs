//! `LARP_DS_LOG=1` only: how the title sets each haptic sound's level, to
//! find why the Xbox build sends the pad's vehicle sounds 12-14 dB weaker
//! at full throttle when the PS5 build does not. Read only; without
//! `LARP_DS_LOG` none of it is placed.
//!
//! The title's per-sound update (`0x14147e780`) makes the level a sound
//! sends the pad as `10^((h + combine(a, b, c)) / 20)` (its `[rbp+0x908]`,
//! which reaches the voice's +0x538 and from there the haptic send
//! `0x144de7140`): `combine` is `0x144dd2000`, called at `0x1414813ca` with
//! `a`, `b`, `c` in xmm0-2, while xmm12 holds `h` (the sound's category's
//! haptic offset; 0 for a sound of route type 7). That call is redirected
//! through [`hook`], which also hands over the sound (r12) and the update's
//! frame (rbp). The mixer's routing (`0x144de6a20`) and the haptic send say
//! which levels reach the pad. Four times a second the log lists the levels
//! sent and, for each, the updates that made it with their four terms and
//! the haptic level its request slot asks for; once a second a copy of the
//! strongest one's frame and sound object.
//!
//! The 3.0 run showed `c` carries the drop (-13.9 dB at rest, -25.9 dB at
//! full throttle). `c` adds up, over the sound's parents, each sound's own
//! haptic level and, where its request's apply bit is set, the level the
//! game asks there through the setter `0x1451e3e40`. Its twelve calls are
//! watched too: per line, which call asked which slot for what.

use std::cell::Cell;
use std::fmt::Write as _;
use std::sync::Mutex;
use std::sync::atomic::{AtomicU32, AtomicUsize, Ordering};

/// The call to `combine` in the per-sound update, and `combine`.
const COMBINE_CALL: usize = 0x148_13ca;
const COMBINE_CALL_BYTES: [u8; 5] = [0xe8, 0x31, 0x0c, 0x95, 0x03];
const COMBINE: usize = 0x4dd_2000;
static COMBINE_FN: AtomicUsize = AtomicUsize::new(0);

/// The mixer's routing (the sound fifth of its ten arguments) and the
/// haptic send (the level second).
const ROUTE: usize = 0x4de_6a20;
const ROUTE_ENTRY: [u8; 8] = [0x41, 0x57, 0x41, 0x56, 0x41, 0x55, 0x41, 0x54];
static ROUTE_ORIGINAL: AtomicUsize = AtomicUsize::new(0);
const SEND: usize = 0x4de_7140;
const SEND_ENTRY: [u8; 6] = [0x56, 0x57, 0x48, 0x83, 0xec, 0x58];
static SEND_ORIGINAL: AtomicUsize = AtomicUsize::new(0);

/// The title's haptic volume setter (`0x1451e3e40`: the request slot, the
/// level in dB, and whether to apply it regardless) and its twelve calls.
const SETTER: usize = 0x51e_3e40;
const SETTER_CALLS: [usize; 12] = [
    0x19_092b, 0x4a_7cd6, 0x83_a61c, 0x83_b985, 0x83_bce4, 0xc0_2bbe, 0xe8_a2a4, 0xf9_0e86, 0x171_4823, 0x178_cf04,
    0x51e_37ab, 0x51e_3830,
];
static SETTER_FN: AtomicUsize = AtomicUsize::new(0);
/// The sounds' request slots: `[[POOLS] + pool * 0x8ad0 + 0x8ac0] + index *
/// [SLOT_SIZE]`, the request in use `[CURRENT] * 0xa0 + 0x340` into the
/// slot; in it the haptic level (f16) at +0x78 and its "apply" bit at +0x98.
const POOLS: usize = 0xab7_3aa0;
const SLOT_SIZE: usize = 0xab7_3a8c;
const CURRENT: usize = 0x9e2_fecc;

/// The update's frame from rbp+0x900 (its terms and their parts, to
/// +0xac0) and the sound's object (its category at +0x226).
const FRAME_FROM: usize = 0x900;
const FRAME_BYTES: usize = 0x1c0;
const SOUND_BYTES: usize = 0x240;

thread_local! {
    /// The sound the routing is handling on this thread.
    static ROUTING: Cell<usize> = const { Cell::new(0) };
}

static TICKS: AtomicU32 = AtomicU32::new(0);

/// A sound's terms as its update made them last.
#[derive(Clone, Copy)]
struct Terms {
    sound: usize,
    /// `[a, b, c, h, combine(a, b, c)]`, dB.
    terms: [f32; 5],
    /// `10^((h + combine) / 20)`: the level the update gives it.
    level: f32,
    /// Its request slot, the haptic level asked there (dB) and the apply bit.
    slot: usize,
    asked: f32,
    apply: bool,
    frame: [u8; FRAME_BYTES],
    object: [u8; SOUND_BYTES],
}

const EMPTY: Terms = Terms {
    sound: 0,
    terms: [0.0; 5],
    level: 0.0,
    slot: 0,
    asked: 0.0,
    apply: false,
    frame: [0; FRAME_BYTES],
    object: [0; SOUND_BYTES],
};

/// The updates' sounds (those with a level), the newest replacing the
/// oldest.
static UPDATED: Mutex<([Terms; UPDATES], usize)> = Mutex::new(([EMPTY; UPDATES], 0));
const UPDATES: usize = 96;

/// What the haptic send got since the last line: (routing's sound, level),
/// each sound's largest.
static SENT: Mutex<Vec<(usize, f32)>> = Mutex::new(Vec::new());

/// What the setter was asked since the last line: (slot, call, lowest dB,
/// highest dB, calls).
static SET: Mutex<Vec<(usize, usize, f32, f32, u32)>> = Mutex::new(Vec::new());
static BASE: AtomicUsize = AtomicUsize::new(0);

/// Places the watchers; one that does not go in is logged and the
/// others stay.
///
/// # Safety
/// The image of `crate::mouselook::BUILD` is mapped at `base` and no title
/// code runs yet.
pub(super) unsafe fn install(base: usize) {
    BASE.store(base, Ordering::Release);
    COMBINE_FN.store(base + COMBINE, Ordering::Release);
    SETTER_FN.store(base + SETTER, Ordering::Release);
    let setters: [usize; 12] = [
        setter::<0> as *const () as usize,
        setter::<1> as *const () as usize,
        setter::<2> as *const () as usize,
        setter::<3> as *const () as usize,
        setter::<4> as *const () as usize,
        setter::<5> as *const () as usize,
        setter::<6> as *const () as usize,
        setter::<7> as *const () as usize,
        setter::<8> as *const () as usize,
        setter::<9> as *const () as usize,
        setter::<10> as *const () as usize,
        setter::<11> as *const () as usize,
    ];
    for (&rva, hook) in SETTER_CALLS.iter().zip(setters) {
        // SAFETY: the caller's; the call's bytes are compared first.
        let result = unsafe {
            let call = std::ptr::read_unaligned((base + rva) as *const [u8; 5]);
            if call[0] == 0xe8 && (base + rva + 5).wrapping_add_signed(i32::from_le_bytes([call[1], call[2], call[3], call[4]]) as isize) == base + SETTER {
                larp_loader::call_site(base + rva, &call, hook).map_err(|e| e.to_string())
            } else {
                Err("not the expected call".to_string())
            }
        };
        if let Err(e) = result {
            tracing::warn!("DualSense: watch: the setter call at title+{rva:#x} is not watched: {e}");
        }
    }
    // SAFETY: the caller's; the call's bytes are compared first.
    if let Err(e) = unsafe { larp_loader::call_site(base + COMBINE_CALL, &COMBINE_CALL_BYTES, hook as *const () as usize) } {
        tracing::warn!("DualSense: watch: the level terms are not watched: {e}");
    }
    let watchers: [(&str, usize, &[u8], usize, &AtomicUsize); 2] = [
        ("routing", ROUTE, &ROUTE_ENTRY, route as *const () as usize, &ROUTE_ORIGINAL),
        ("send", SEND, &SEND_ENTRY, send as *const () as usize, &SEND_ORIGINAL),
    ];
    for (name, rva, entry, hook, original) in watchers {
        // SAFETY: the caller's; whole instructions (pushes and a sub),
        // compared first.
        if let Err(e) = unsafe { larp_loader::detour(base + rva, entry, &[], hook, original) } {
            tracing::warn!("DualSense: watch: the {name} watcher is not in: {e}");
        }
    }
}

/// At the call to `combine`: `a`, `b`, `c` stay in xmm0-2; `h` (xmm12)
/// goes to xmm3, the sound (r12) and the frame (rbp) to the stack, for
/// [`terms`], whose result is `combine`'s.
#[unsafe(naked)]
extern "system" fn hook() {
    core::arch::naked_asm!(
        "sub rsp, 0x38",
        "movaps xmm3, xmm12",
        "mov [rsp + 0x20], r12",
        "mov [rsp + 0x28], rbp",
        "call {terms}",
        "add rsp, 0x38",
        "ret",
        terms = sym terms,
    )
}

/// In place of the setter at call `I`: noted, then the setter.
extern "system" fn setter<const I: usize>(slot: usize, db: f32, apply: u8) {
    if let Ok(mut set) = SET.try_lock() {
        if let Some(e) = set.iter_mut().find(|e| e.0 == slot && e.1 == I) {
            e.2 = e.2.min(db);
            e.3 = e.3.max(db);
            e.4 += 1;
        } else if set.len() < 64 {
            set.push((slot, I, db, db, 1));
        }
    }
    // SAFETY: the title's setter, with the arguments it was called with.
    let original: extern "system" fn(usize, f32, u8) = unsafe { std::mem::transmute(SETTER_FN.load(Ordering::Acquire)) };
    original(slot, db, apply);
}

/// The request slot of `sound` and what it asks for the haptics: (slot,
/// level in dB, apply bit).
///
/// # Safety
/// `sound` is a live sound of the title's.
unsafe fn request(sound: usize) -> (usize, f32, bool) {
    let base = BASE.load(Ordering::Relaxed);
    // SAFETY: the title's globals and the sound, read as the per-sound
    // update reads them.
    unsafe {
        let pools = std::ptr::read_volatile((base + POOLS) as *const usize);
        if pools == 0 {
            return (0, 0.0, false);
        }
        let pool = usize::from(std::ptr::read_volatile((sound + 0x7e) as *const u8));
        let slots = std::ptr::read_volatile((pools + pool * 0x8ad0 + 0x8ac0) as *const usize);
        let index = usize::from(std::ptr::read_volatile((sound + 0xd6) as *const u16));
        let size = std::ptr::read_volatile((base + SLOT_SIZE) as *const u32) as usize;
        if slots == 0 || index == 0xffff {
            return (0, 0.0, false);
        }
        let slot = slots + index * size;
        let current = std::ptr::read_volatile((base + CURRENT) as *const u32) as usize;
        let request = slot + current * 0xa0 + 0x340;
        let half = std::ptr::read_volatile((request + 0x78) as *const u16);
        let apply = std::ptr::read_volatile((request + 0x98) as *const u8) & 1 != 0;
        (slot, f16(half), apply)
    }
}

/// An IEEE half as f32.
fn f16(h: u16) -> f32 {
    let sign = if h & 0x8000 != 0 { -1.0 } else { 1.0 };
    let exponent = i32::from((h >> 10) & 0x1f);
    let fraction = f32::from(h & 0x3ff);
    sign * match exponent {
        0 => fraction * 2f32.powi(-24),
        31 => f32::INFINITY,
        e => (1.0 + fraction / 1024.0) * 2f32.powi(e - 15),
    }
}

extern "system" fn terms(a: f32, b: f32, c: f32, h: f32, sound: usize, frame: usize) -> f32 {
    let combine: extern "system" fn(f32, f32, f32) -> f32 =
        // SAFETY: the title's `combine`, with the arguments it was called with.
        unsafe { std::mem::transmute(COMBINE_FN.load(Ordering::Acquire)) };
    let combined = combine(a, b, c);
    let level = 10f32.powf((h + combined) / 20.0);
    if sound != 0 && level > 1e-3 && level.is_finite() && let Ok(mut updated) = UPDATED.try_lock() {
        let (table, next) = &mut *updated;
        let slot = table.iter().position(|t| t.sound == sound).unwrap_or_else(|| {
            let slot = *next;
            *next = (slot + 1) % UPDATES;
            slot
        });
        let t = &mut table[slot];
        t.sound = sound;
        t.terms = [a, b, c, h, combined];
        t.level = level;
        // SAFETY: the sound being updated.
        (t.slot, t.asked, t.apply) = unsafe { request(sound) };
        // SAFETY: the update's own frame and the sound it is updating, both
        // live during the call.
        unsafe {
            std::ptr::copy_nonoverlapping((frame + FRAME_FROM) as *const u8, t.frame.as_mut_ptr(), FRAME_BYTES);
            std::ptr::copy_nonoverlapping(sound as *const u8, t.object.as_mut_ptr(), SOUND_BYTES);
        }
    }
    combined
}

#[allow(clippy::too_many_arguments)]
extern "system" fn route(
    a: usize,
    voice: usize,
    c: usize,
    d: usize,
    sound: usize,
    f: usize,
    g: usize,
    h: usize,
    i: usize,
    j: usize,
) -> usize {
    type Route = extern "system" fn(usize, usize, usize, usize, usize, usize, usize, usize, usize, usize) -> usize;
    // SAFETY: the routing as it was; every argument passed on.
    let original: Route = unsafe { std::mem::transmute(ROUTE_ORIGINAL.load(Ordering::Acquire)) };
    ROUTING.set(sound);
    let result = original(a, voice, c, d, sound, f, g, h, i, j);
    ROUTING.set(0);
    result
}

extern "system" fn send(engine: usize, level: f32, matrix: usize, list: usize) -> usize {
    if level > 0.0 && level.is_finite() && let Ok(mut sent) = SENT.try_lock() {
        let sound = ROUTING.get();
        if let Some((_, most)) = sent.iter_mut().find(|(s, _)| *s == sound) {
            *most = most.max(level);
        } else if sent.len() < 32 {
            sent.push((sound, level));
        }
    }
    // SAFETY: the send as it was, same arguments.
    let original: extern "system" fn(usize, f32, usize, usize) -> usize =
        unsafe { std::mem::transmute(SEND_ORIGINAL.load(Ordering::Acquire)) };
    original(engine, level, matrix, list)
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().fold(String::with_capacity(bytes.len() * 2), |mut out, b| {
        let _ = write!(out, "{b:02x}");
        out
    })
}

/// With each trace line: per level the haptic send got (strongest first,
/// up to eight), the sound updates that made that level (the same sound, or
/// the same value) with their terms `a b c h combine` (dB) and category;
/// once a second the strongest one's frame and object.
pub(super) fn trace() {
    let mut sent = std::mem::take(&mut *super::super::lock(&SENT));
    if sent.is_empty() {
        return;
    }
    sent.sort_by(|a, b| b.1.total_cmp(&a.1));
    sent.truncate(8);
    let updated = super::super::lock(&UPDATED).0;
    let mut list = String::new();
    let mut strongest = None;
    for &(sound, level) in &sent {
        let _ = write!(list, "{sound:#x}={level:.4}");
        let made = updated.iter().filter(|t| {
            t.sound != 0 && (t.sound == sound || (t.level - level).abs() <= 1e-4 * level.max(1e-3))
        });
        for t in made {
            let category = i16::from_le_bytes([t.object[0x226], t.object[0x227]]);
            let [a, b, c, h, k] = t.terms;
            let _ = write!(
                list,
                "[{:#x} cat{category} {a:.2} {b:.2} {c:.2} {h:.2} {k:.2} ={:.4} slot {:#x} asked {:.2}{}]",
                t.sound,
                t.level,
                t.slot,
                t.asked,
                if t.apply { "" } else { " (off)" }
            );
            strongest.get_or_insert(*t);
        }
        list.push(' ');
    }
    let (throttle, _) = super::notch::state();
    tracing::info!(r2 = format_args!("{throttle:.2}"), sends = %list.trim_end(), "DualSense levels");
    let set = std::mem::take(&mut *super::super::lock(&SET));
    if !set.is_empty() {
        let mut calls = String::new();
        for (slot, call, low, high, n) in set {
            let _ = write!(calls, "{slot:#x}@{:#x}:{low:.2}..{high:.2}x{n} ", SETTER_CALLS[call]);
        }
        tracing::info!(r2 = format_args!("{throttle:.2}"), calls = %calls.trim_end(), "DualSense haptic requests");
    }
    if TICKS.fetch_add(1, Ordering::Relaxed) % 4 == 3
        && let Some(t) = strongest
    {
        tracing::info!(
            r2 = format_args!("{throttle:.2}"),
            sound = format_args!("{:#x}", t.sound),
            frame = %hex(&t.frame),
            object = %hex(&t.object),
            "DualSense level parts"
        );
    }
}
