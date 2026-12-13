//! The R2 throttle notch in vehicles, as the PS5 build adds it.
//!
//! Both builds run a vehicle trigger producer each frame (Xbox
//! `0x140d1b510`) that drives the trigger effect sources by name. On the
//! PS5 (`sub_5B32C20`, 0x5b34543..0x5b35a0e) the source 1937662562 gives R2
//! the "notch" profile the chooser picks for the car: one bump at 70% of
//! the pull. The Xbox build has the source and its data, but its producer
//! only turns the source off. The producer's one call is redirected here:
//! the producer runs, then, while a DualSense is open, the PS5 block:
//!
//! - only for vehicle classes other than 8, with the producer's gate
//!   (`0x140d1bab0`) and the vehicle's component-12 byte +0x14d (a flag
//!   scripts set; no component counts as set). The PS5 also asks its
//!   Adaptive Speed Limiter setting (+0x27c of its settings object), which
//!   the Xbox build has no counterpart of: `super::limiter_setting` stands
//!   for it, as for the limiter itself;
//! - classes 9 to 11 take the profile as it is;
//! - otherwise the profile holds while the vehicle's component 17 has both
//!   words at +0x5d0/+0x5d8 set, recording the throttle each frame; without
//!   them it holds only while the throttle stays within 0.1 of the recorded
//!   value, and is dropped (the record reset to -1) once it moves further.
//!
//! The PS5 reads the throttle as its accelerate action's value; here it is
//! the pad's right trigger after its dead zone (pad +0x4c), the trigger the
//! notch is on.

use std::sync::atomic::{AtomicBool, AtomicI32, AtomicU32, AtomicUsize, Ordering};

/// The producer's call in `0x140d1ab40`, and the producer.
const CALL_SITE: usize = 0xd1_ab6a;
const CALL: [u8; 5] = [0xe8, 0xa1, 0x09, 0x00, 0x00];
const PRODUCER: usize = 0xd1_b510;
/// The title functions the PS5 block calls, in the Xbox build.
const PLAYER_VEHICLE: usize = 0x4dd_7540;
const CONTROL_MODE: usize = 0x74_f3b0;
const PROFILE_CHOOSER: usize = 0xd1_bc90;
const PRODUCER_GATE: usize = 0xd1_bab0;
const SOURCE_FIND: usize = 0xd1_b0b0;
const SOURCE_GET: usize = 0xd1_b010;
const COMPONENT_12: usize = 0x4ec_2d10;
const COMPONENT_17: usize = 0x4e2_4670;

/// The notch source's name, and the type its object answers to.
const NOTCH_SOURCE: u32 = 1_937_662_562;
const SOURCE_TYPE: u32 = 3_185_043_843;

type Producer = extern "system" fn(usize, usize) -> u8;
type Lookup = extern "system" fn(u32) -> usize;
type Mode = extern "system" fn(usize) -> u32;
type Chooser = extern "system" fn(usize, *mut u32, *mut u32, u8) -> u64;
type Gate = extern "system" fn(u32, u64, u8) -> u8;
type Find = extern "system" fn(usize, *mut [u8; 4], u32) -> u64;
type Get = extern "system" fn(usize, *mut [usize; 2], *const [u8; 4]) -> u64;
type IsType = extern "system" fn(usize, u32) -> u8;
type SetKey = extern "system" fn(usize, u32);

static BASE: AtomicUsize = AtomicUsize::new(0);
/// The PS5's recorded throttle (its global 0xA97B390), f32 bits; -1 at start.
static RECORDED: AtomicU32 = AtomicU32::new(0xbf80_0000);
/// The pad object the title hands its apply, for its right trigger.
static PAD: AtomicUsize = AtomicUsize::new(0);
/// The last frame's decision, for `LARP_DS_LOG`.
static APPLIED: AtomicBool = AtomicBool::new(false);

/// Redirects the producer's call.
///
/// # Safety
/// The image of `crate::mouselook::BUILD` is mapped at `base` and no title
/// code runs yet.
pub(super) unsafe fn install(base: usize) -> Result<(), String> {
    BASE.store(base, Ordering::Release);
    // SAFETY: the caller's; the call is compared first.
    unsafe { larp_loader::call_site(base + CALL_SITE, &CALL, producer as *const () as usize) }
        .map_err(|e| e.to_string())
}

/// Records the pad object the title hands its effect apply.
pub(super) fn set_pad(pad: usize) {
    PAD.store(pad, Ordering::Relaxed);
}

/// The right trigger now (-1 without a pad) and whether the notch held in
/// the last vehicle frame.
pub(super) fn state() -> (f32, bool) {
    (throttle(), APPLIED.load(Ordering::Relaxed))
}

/// What the PS5 block decides for one frame: whether the notch profile is
/// applied. `recorded` is its stored throttle.
fn decide(class: u8, gated: bool, geared: bool, throttle: f32, recorded: &mut f32) -> bool {
    if !gated {
        return false;
    }
    if (9..=11).contains(&class) {
        return true;
    }
    if geared {
        *recorded = throttle;
        return true;
    }
    // As compared there: on while recorded + 0.1 > throttle > recorded - 0.1.
    if *recorded + 0.1 > throttle && throttle > *recorded - 0.1 {
        return true;
    }
    *recorded = -1.0;
    false
}

/// The right trigger, 0..1 after the pad's dead zone, or -1 (the PS5's
/// value when it cannot read the control) without a pad.
fn throttle() -> f32 {
    let pad = PAD.load(Ordering::Relaxed);
    if pad == 0 {
        return -1.0;
    }
    // SAFETY: the pad object the title passed its apply; it outlives play.
    let v = unsafe { std::ptr::read_volatile((pad + 0x4c) as *const f32) };
    if v.is_finite() { v.clamp(-1.0, 1.0) } else { -1.0 }
}

fn at<T>(offset: usize) -> T {
    let address = BASE.load(Ordering::Acquire) + offset;
    // SAFETY: `T` is the type of the title function at `offset` (above).
    unsafe { std::mem::transmute_copy(&address) }
}

extern "system" fn producer(owner: usize, player: usize) -> u8 {
    let result = at::<Producer>(PRODUCER)(owner, player);
    if super::limiter_setting() {
        // SAFETY: where the title calls its producer, with its arguments.
        unsafe { notch(owner, player) };
    }
    result
}

/// The PS5 block for the notch source, after the producer.
///
/// # Safety
/// `owner` and `player` are what the title passes its vehicle producer.
unsafe fn notch(owner: usize, player: usize) {
    if owner == 0 || player == 0 {
        return;
    }
    // SAFETY (whole block): the reads follow the producer's own; the calls
    // are the title functions it and the PS5 block call, on the title's
    // thread, with the arguments they get there.
    unsafe {
        let player_id = *((player + 156) as *const u32);
        let holder = at::<Lookup>(PLAYER_VEHICLE)(player_id);
        if holder == 0 || *((holder + 16) as *const u8) & 0x20 == 0 {
            return;
        }
        let vehicle = *((holder + 2200) as *const usize);
        if vehicle == 0 {
            return;
        }
        let class = *((vehicle + 250) as *const u8);
        if class == 8 {
            return;
        }
        let vehicle_id = *((vehicle + 156) as *const u32);
        let mode = at::<Mode>(CONTROL_MODE)(player);
        let simple = (mode & !2) == 0 || mode == 3;
        let (mut key, mut other) = (0u32, 0u32);
        at::<Chooser>(PROFILE_CHOOSER)(vehicle, &mut key, &mut other, u8::from(simple));
        let gate = at::<Gate>(PRODUCER_GATE)(player_id, u64::from(vehicle_id), class) != 0;
        let flagged = match at::<Lookup>(COMPONENT_12)(vehicle_id) {
            0 => true,
            c => *((c + 0x14d) as *const u8) != 0,
        };
        let geared = match at::<Lookup>(COMPONENT_17)(vehicle_id) {
            0 => false,
            c => *((c + 0x5d0) as *const u16) != 0xffff && *((c + 0x5d8) as *const u16) != 0xffff,
        };
        let mut recorded = f32::from_bits(RECORDED.load(Ordering::Relaxed));
        let apply = decide(class, gate && flagged, geared, throttle(), &mut recorded);
        RECORDED.store(recorded.to_bits(), Ordering::Relaxed);
        APPLIED.store(apply, Ordering::Relaxed);

        let registry = owner + 704;
        let mut handle = [0u8; 4];
        at::<Find>(SOURCE_FIND)(registry, &mut handle, NOTCH_SOURCE);
        if handle[2] == 0 || u16::from_le_bytes([handle[0], handle[1]]) == 0 {
            return;
        }
        let key_handle = [handle[0], handle[1], handle[2], 0];
        let mut got = [0usize; 2];
        at::<Get>(SOURCE_GET)(registry, &mut got, &key_handle);
        let (refs, source) = (got[0], got[1]);
        if source == 0 {
            return;
        }
        let table = *(source as *const *const usize);
        let is_type: IsType = std::mem::transmute(*table);
        let busy = &*((owner + 744) as *const AtomicI32);
        if is_type(source, SOURCE_TYPE) != 0 {
            busy.fetch_add(1, Ordering::SeqCst);
            (*(refs as *const AtomicI32)).fetch_sub(1, Ordering::SeqCst);
            if apply {
                let set_key: SetKey = std::mem::transmute(*table.add(10));
                set_key(source, key);
            } else {
                *((source + 24) as *mut u8) = 0;
            }
            busy.fetch_sub(1, Ordering::SeqCst);
        } else {
            (*(refs as *const AtomicI32)).fetch_sub(1, Ordering::SeqCst);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decisions() {
        let mut r = -1.0;
        // Gate off: nothing applied, record kept.
        assert!(!decide(0, false, true, 0.5, &mut r));
        assert_eq!(r, -1.0);
        // Classes 9..11 take the profile as it is.
        assert!(decide(10, true, false, 0.9, &mut r));
        assert_eq!(r, -1.0);
        // Geared: applied, throttle recorded.
        assert!(decide(0, true, true, 0.4, &mut r));
        assert_eq!(r, 0.4);
        // Not geared: holds within 0.1 of the record...
        assert!(decide(0, true, false, 0.45, &mut r));
        assert!(decide(0, true, false, 0.35, &mut r));
        // ...and drops (record reset) once further.
        assert!(!decide(0, true, false, 0.55, &mut r));
        assert_eq!(r, -1.0);
        assert!(!decide(0, true, false, 0.0, &mut r));
        // At rest with a reset record: -1 is within reach only of -1.
        assert!(decide(0, true, false, -1.0, &mut r));
    }
}
