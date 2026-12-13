//! The car's engine haptics settings, picked as the PS5 build picks them.
//!
//! Both builds set the level of the engine's haptic sounds from one
//! function (Xbox `0x14083c580`, PS5 `0x15b37e0`; same code, same
//! constants). Its curve comes from a settings object of the audio data,
//! looked up by the vehicle's class (1, 2, 3 or 5) through a key table:
//! Xbox `0x14083ca10` with its table at `0x1465fc344`, PS5 `0x494df50`
//! with its table at `0x9d75368` (also inlined there at `0x15b3858` and
//! `0x15c4708`). The two tables hold different keys, so the Xbox build
//! loads its own settings: with them the haptic level falls with the car's
//! revs and speed (-13.9 dB at rest, -25.9 dB floored, down to -62 dB
//! accelerating hard; 3.0.1 log), while on the PS5 a floored car is its
//! strongest (the PS5 recording).
//!
//! This puts the PS5's keys in while a DualSense is open. Should the data
//! hold no object under a PS5 key, that class keeps the Xbox one (logged).

use std::sync::atomic::{AtomicU8, AtomicUsize, Ordering};

/// The Xbox lookup: `dec ecx; cmp ecx, 4; ja`.
const LOOKUP: usize = 0x83_ca10;
const LOOKUP_ENTRY: [u8; 7] = [0xff, 0xc9, 0x83, 0xf9, 0x04, 0x77, 0x1b];
/// What it then calls with the key in ecx (the settings store's find).
const FIND: usize = 0x83_ca40;

/// Per class 1 to 5 (bit `class - 1` of `CLASSES`): the keys.
const CLASSES: u32 = 0x17;
const XBOX: [u32; 5] = [0x4e02_24c1, 0xe585_9c7d, 0x27f0_c939, 0x4e02_24c1, 0xfcd1_a8e2];
const PS5: [u32; 5] = [0xb021_20b1, 0x95e6_2057, 0x9fee_c5bd, 0, 0x8097_c4c8];

static FIND_FN: AtomicUsize = AtomicUsize::new(0);
/// Per class, logged once: bit 0 the PS5's object found, bit 1 not.
static NOTED: [AtomicU8; 5] = [const { AtomicU8::new(0) }; 5];

/// Puts the lookup in place.
///
/// # Safety
/// The image of `crate::mouselook::BUILD` is mapped at `base` and no title
/// code runs yet.
pub(super) unsafe fn install(base: usize) -> Result<(), String> {
    FIND_FN.store(base + FIND, Ordering::Release);
    // SAFETY: the caller's; the entry's bytes are compared first, and
    // [`lookup`] does all the original did.
    unsafe { larp_loader::replace(base + LOOKUP, &LOOKUP_ENTRY, lookup as *const () as usize) }.map_err(|e| e.to_string())
}

/// The vehicle class's settings object (0 for none), by the PS5's key while
/// a DualSense is open.
extern "system" fn lookup(class: u32) -> usize {
    let Some(index) = class.checked_sub(1).filter(|&i| i <= 4 && CLASSES & (1 << i) != 0) else {
        return 0;
    };
    let index = index as usize;
    // SAFETY: the title's find, as the original calls it.
    let find: extern "system" fn(u32) -> usize = unsafe { std::mem::transmute(FIND_FN.load(Ordering::Acquire)) };
    if super::active() {
        let found = find(PS5[index]);
        note(index, found != 0);
        if found != 0 {
            return found;
        }
    }
    find(XBOX[index])
}

fn note(index: usize, found: bool) {
    let bit = if found { 1 } else { 2 };
    if NOTED[index].fetch_or(bit, Ordering::Relaxed) & bit == 0 {
        if found {
            tracing::info!(
                "DualSense: engine haptics: vehicle class {} uses the PS5's settings ({:#010x})",
                index + 1,
                PS5[index]
            );
        } else {
            tracing::warn!(
                "DualSense: engine haptics: the game data has no PS5 settings ({:#010x}) for vehicle class {}; it keeps the Xbox ones",
                PS5[index],
                index + 1
            );
        }
    }
}
