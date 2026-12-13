//! The motor levels as the PS5 build makes them.
//!
//! Both builds compute the title's rumble the same way up to three small
//! functions, which split a strength between the two motors for the pad of
//! their platform. Each is replaced at its entry by one that splits as the
//! PS5 build does while a DualSense is open, and as the Xbox build does
//! otherwise:
//!
//! - the curve `0x1443a2ba0` (two callers: the single-strength rumble
//!   emitter `0x1441c5e30`, and the scripts' pad shake `0x142233d50`, whose
//!   strength is the script's 0..256 / 256). Strength `v`, clamped to 0..1:
//!   - PS5 (`sub_8B31570`): below 0.1 only the light motor, at
//!     `5.8333 v + 0.41667`; from 0.1 the heavy motor at `0.925 v + 0.075`,
//!     and from 0.9 the light one at full as well;
//!   - Xbox: the light motor at `0.996 v + 0.004`; from 0.5 the heavy one
//!     at `0.8 v + 0.2`; above 0.9 the light one at the function's 250;
//! - the pad-shake helper `0x14112d920` (28 callers: vehicles, weapons,
//!   impacts), duration, intensity and delay, levels of 256:
//!   - PS5 (`0x270f220`): both motors at `254 v + 1`;
//!   - Xbox: below 0.2 the light motor only, at `249 v + 1`; from 0.2 the
//!     heavy one at `160 v + 40`; above 0.9 the light one at 250;
//! - its copy `0x142234860`, with no delay, whose only caller (`0x140538ba0`)
//!   plays the Xbox build's rumble tracks: envelopes some sounds carry for
//!   its motors (engine, driving, burnout). The PS5 build reads none of
//!   them for its motors (its control update has no such call; its pad
//!   plays the sounds' haptics instead), so with a DualSense they are
//!   dropped.
//!
//! The helpers hand their levels to the title's two-motor submit
//! (`0x14112d9d0`) as the originals do.

use std::sync::atomic::{AtomicU32, AtomicUsize, Ordering};

const CURVE: usize = 0x43a_2ba0;
/// `vmovss xmm0, [rip+..]; vxorps xmm2, xmm2, xmm2; vminss xmm0, xmm0, xmm1`.
const CURVE_ENTRY: [u8; 16] = [
    0xc5, 0xfa, 0x10, 0x05, 0x30, 0x43, 0xc2, 0x01, 0xc5, 0xe8, 0x57, 0xd2, 0xc5, 0xfa, 0x5d, 0xc1,
];
const SHAKE: usize = 0x112_d920;
/// `sub rsp, 0x38; vmulss xmm0, xmm1, [rip+..]`.
const SHAKE_ENTRY: [u8; 12] = [0x48, 0x83, 0xec, 0x38, 0xc5, 0xf2, 0x59, 0x05, 0x64, 0xa8, 0x71, 0x05];
const TRACKS: usize = 0x223_4860;
const TRACKS_ENTRY: [u8; 12] = [0x48, 0x83, 0xec, 0x38, 0xc5, 0xf2, 0x59, 0x05, 0x24, 0x39, 0x61, 0x04];
/// The two-motor submit and the pad-shake manager the helpers hand it.
const SUBMIT: usize = 0x112_d9d0;
const MANAGER: usize = 0xab7_78d0;

static BASE: AtomicUsize = AtomicUsize::new(0);
/// Rumble-track calls dropped since the last [`tracks_dropped`], and the
/// strongest of them (f32 bits).
static DROPPED: AtomicU32 = AtomicU32::new(0);
static DROPPED_MAX: AtomicU32 = AtomicU32::new(0);

/// Puts the three functions in place.
///
/// # Safety
/// The image of `crate::mouselook::BUILD` is mapped at `base` and no title
/// code runs yet.
pub(super) unsafe fn install(base: usize) -> Result<(), String> {
    BASE.store(base, Ordering::Release);
    let functions = [
        (CURVE, &CURVE_ENTRY[..], curve as *const () as usize),
        (SHAKE, &SHAKE_ENTRY[..], shake as *const () as usize),
        (TRACKS, &TRACKS_ENTRY[..], tracks as *const () as usize),
    ];
    // All or none: each entry is compared before any is written.
    // SAFETY: the caller's; mapped code.
    if let Some(&(rva, ..)) = functions
        .iter()
        .find(|(rva, entry, _)| unsafe { std::slice::from_raw_parts((base + rva) as *const u8, entry.len()) } != *entry)
    {
        return Err(format!("title+{rva:#x} is not the expected code"));
    }
    for (rva, entry, hook) in functions {
        // SAFETY: the caller's; the entry was compared above.
        unsafe { larp_loader::replace(base + rva, entry, hook) }
            .map_err(|e| format!("title+{rva:#x}: {e}"))?;
    }
    Ok(())
}

/// The PS5's split of strength `x`: (heavy, light).
fn ps5_split(x: f32) -> (f32, f32) {
    let v = if x.is_nan() || x < 0.0 { 0.0 } else { x.min(1.0) };
    if v == 0.0 {
        (0.0, 0.0)
    } else if v < 0.1 {
        (0.0, v * 5.833_333_5 + 0.416_666_7)
    } else if v < 0.9 {
        (v * 0.925 + 0.075, 0.0)
    } else {
        (v * 0.925 + 0.075, 1.0)
    }
}

/// The Xbox build's split, exactly as `0x1443a2ba0` makes it: (heavy,
/// light). Above 0.9 the light level is its own 250 (full once clamped).
fn xbox_split(x: f32) -> (f32, f32) {
    let v = if x.is_nan() || x < 0.0 { 0.0 } else { x.min(1.0) };
    if v == 0.0 {
        (0.0, 0.0)
    } else if v < 0.5 {
        (0.0, v.mul_add(0.996, 0.004))
    } else if v > 0.9 {
        (v.mul_add(0.8, 0.2), 250.0)
    } else {
        (v.mul_add(0.8, 0.2), v.mul_add(0.996, 0.004))
    }
}

/// In place of the curve: the two-motor object in `rcx`, the strength in
/// `xmm1`; light level at +0x10, heavy at +0x14, as the original writes
/// them (it writes nothing else and uses no other register).
extern "system" fn curve(object: *mut u8, strength: f32) {
    let (heavy, light) = if super::active() { ps5_split(strength) } else { xbox_split(strength) };
    // SAFETY: the title's two-motor object.
    unsafe {
        std::ptr::write_unaligned(object.add(0x10).cast::<f32>(), light);
        std::ptr::write_unaligned(object.add(0x14).cast::<f32>(), heavy);
    }
}

/// The PS5's pad-shake levels for intensity `v`: (heavy, light) of 256,
/// `min(v, 1) * 254 + 1` (a negative intensity as 0).
fn ps5_shake(v: f32) -> (i32, i32) {
    let level = if v.is_nan() || v < 0.0 { 1 } else { v.min(1.0).mul_add(254.0, 1.0) as i32 };
    (level, level)
}

/// The Xbox build's, exactly as `0x14112d920` makes them.
fn xbox_shake(v: f32) -> (i32, i32) {
    let v = if v.is_nan() || v < 0.0 { 0.0 } else { v.min(1.0) };
    if v == 0.0 {
        return (0, 0);
    }
    let light = v.mul_add(249.0, 1.0) as i32;
    if v < 0.2 {
        (0, light)
    } else if v > 0.9 {
        (v.mul_add(160.0, 40.0) as i32, 250)
    } else {
        (v.mul_add(160.0, 40.0) as i32, light)
    }
}

/// The title's submit: manager; heavy motor's duration and level; light
/// motor's; delay.
fn submit(duration: i32, (heavy, light): (i32, i32), delay: i32) -> usize {
    let base = BASE.load(Ordering::Acquire);
    // SAFETY: the title's function, called as the helpers call it.
    let submit: extern "system" fn(usize, i32, i32, i32, i32, i32) -> usize =
        unsafe { std::mem::transmute(base + SUBMIT) };
    submit(base + MANAGER, duration, heavy, duration, light, delay)
}

/// In place of the pad-shake helper: duration (ms), intensity, delay.
extern "system" fn shake(duration: i32, intensity: f32, delay: i32) -> usize {
    let levels = if super::active() { ps5_shake(intensity) } else { xbox_shake(intensity) };
    submit(duration, levels, delay)
}

/// In place of its copy, the rumble tracks' way to the motors.
extern "system" fn tracks(duration: i32, intensity: f32) -> usize {
    if super::active() {
        DROPPED.fetch_add(1, Ordering::Relaxed);
        if intensity > 0.0 {
            DROPPED_MAX.fetch_max(intensity.to_bits(), Ordering::Relaxed);
        }
        return 0;
    }
    submit(duration, xbox_shake(intensity), 0)
}

/// Rumble-track calls dropped since the last call, and the strongest
/// (for `LARP_DS_LOG`).
pub(super) fn tracks_dropped() -> (u32, f32) {
    (DROPPED.swap(0, Ordering::Relaxed), f32::from_bits(DROPPED_MAX.swap(0, Ordering::Relaxed)))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn shake_levels() {
        assert_eq!(xbox_shake(0.0), (0, 0));
        assert_eq!(xbox_shake(0.02), (0, 5));
        assert_eq!(xbox_shake(0.5), (120, 125));
        assert_eq!(xbox_shake(0.95), (192, 250));
        assert_eq!(xbox_shake(-1.0), (0, 0));
        assert_eq!(ps5_shake(0.02), (6, 6));
        assert_eq!(ps5_shake(0.5), (128, 128));
        assert_eq!(ps5_shake(2.0), (255, 255));
        assert_eq!(ps5_shake(0.0), (1, 1));
        assert_eq!(ps5_shake(-1.0), (1, 1));
    }

    #[test]
    fn splits() {
        // A script's pad shake of 2 (of 256): ~1% of the light motor on the
        // Xbox curve, ~46% on the PS5's.
        let v = 2.0 / 256.0;
        let (h, l) = xbox_split(v);
        assert_eq!(h, 0.0);
        assert!((l - 0.01178).abs() < 1e-4);
        let (h, l) = ps5_split(v);
        assert_eq!(h, 0.0);
        assert!((l - 0.4622).abs() < 1e-3);
        assert_eq!(xbox_split(0.95), (0.95f32.mul_add(0.8, 0.2), 250.0));
        assert_eq!(xbox_split(f32::NAN), (0.0, 0.0));
        assert_eq!(ps5_split(0.0), (0.0, 0.0));
        let (h, l) = ps5_split(0.5);
        assert!((h - 0.5375).abs() < 1e-6);
        assert_eq!(l, 0.0);
        let (h, l) = ps5_split(2.0);
        assert!((h - 1.0).abs() < 1e-6);
        assert_eq!(l, 1.0);
    }
}
