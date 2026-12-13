//! The Adaptive Speed Limiter, as the PS5 build has it.
//!
//! Both builds' driving routine (PS5 `0x370cd00`, Xbox `0x14381fd30`) ends
//! the same way: the player's controls update (`0x370d2f0` / `0x142e16180`)
//! takes, while the "limit speed" control flag (0x20) is on, the road's
//! speed limit from the vehicle's route (capped at 60 m/s), keeps it as the
//! controls' target (+0xac) and has the title's speed controller (`0x64e920`
//! / `0x1454155c0`) set the gas below it and the brake above it (the PS5
//! recording: the target held at 20.2 m/s on the residential road, 38 m/s on
//! the highway, the gas modulated and the brake applied over it). What only
//! the PS5 has is the gate that turns the flag on (`0x370ce19`..`0x370cee1`);
//! at that point the Xbox build calls the gate's kill-switch lookup and drops
//! its answer, then stamps the re-arm time (+0x114) on every frame. The call
//! is redirected here ([`stub`]), and the gate runs as on the PS5:
//!
//! - the setting: the menu's Adaptive Speed Limiter (+0x27c of the PS5's
//!   settings); here a DualSense being open, unless
//!   `LARP_DS_SPEED_LIMITER=0` ([`super::limiter_setting`]; the notch
//!   follows it, as on the PS5);
//! - the vehicle's driving object (+8 of the state) has its script flag
//!   +0x14d set; accelerate below 0.88 and no brake; state +0x28 clear;
//!   the vehicle's slot-18 component without bit 0x10 of +0x12; and the
//!   re-arm time clear (the title clears it 1750 ms after it was set);
//! - the kill switch: on the PS5, while the system its lookup names is
//!   active, the gate also needs two globals to differ; the Xbox build has
//!   no counterpart of them (nothing there writes or compares them), so
//!   the lookup is called, as the Xbox code does, and not held against it.
//!
//! Three ways out, as the PS5's:
//!
//! - it passes: the flag goes on, the controls update runs, and the PS5's
//!   output block for a frame with the limiter on (`0x370cee9`.., `bl` = 1)
//!   sets the gas; the title then resumes at its target-speed cap
//!   (`0x14381ff77`);
//! - only the re-arm time stops it (`0x370cec7`): the PS5 leaves the time as
//!   it is (`0x370cf99`), so the limiter comes back 1750 ms after the last
//!   frame that failed (the recording: 1.77 s after each kickdown or brake).
//!   Here the Xbox code resumes past its stamp (`0x14381fef4`). 1.2 let the
//!   Xbox stamp it again on those frames too, so the time never ran out and
//!   the limiter did not come back once it had let go;
//! - anything else stops it: the Xbox code runs as it was (the stamp, as the
//!   PS5's `0x370cf88`, the controls update and the output block with
//!   `bl` = 0, which is the Xbox's own).

use std::sync::atomic::{AtomicBool, AtomicU8, AtomicU32, AtomicUsize, Ordering};

/// The kill-switch lookup's call in the Xbox driving routine, where the
/// routine reaches its target-speed cap, and its controls update call just
/// past the re-arm stamp.
const CALL_SITE: usize = 0x381_fee6;
const CALL: [u8; 5] = [0xe8, 0xa5, 0x75, 0x78, 0x01];
const RESUME: usize = 0x381_ff77;
const PAST_STAMP: usize = 0x381_fef4;
/// The bytes between the call and [`PAST_STAMP`]: `mov rcx, rdi` and the
/// stamp, `mov [rsi+0x114], ebp`.
const STAMP: [u8; 9] = [0x48, 0x89, 0xf9, 0x89, 0xae, 0x14, 0x01, 0x00, 0x00];
/// The title functions the PS5 gate and its output block call, in the Xbox
/// build (PS5 in brackets).
const KILL_SWITCH: usize = 0x4fa_7490; // 0x370dac0
const VEHICLE_SLOT_18: usize = 0x505_72a0; // 0x28bdb0
const SET_FLAG: usize = 0x1a7_b4d0; // 0x370ca00
const UPDATE_CONTROLS: usize = 0x2e1_6180; // 0x370d2f0
const DRIVER_CHECK: usize = 0x4fe_3840; // 0x73b180
const VEHICLE_CHECK: usize = 0x4eb_36c0; // 0xdf6560

type Plain = extern "system" fn() -> u8;
type Lookup = extern "system" fn(u32) -> usize;
type SetFlag = extern "system" fn(usize, u32, u8);
type Update = extern "system" fn(usize);
type Check = extern "system" fn(usize, u8) -> u8;
type CheckId = extern "system" fn(u32, u8) -> u8;

static BASE: AtomicUsize = AtomicUsize::new(0);
/// `RESUME` and `PAST_STAMP` in the image, for [`stub`].
static RESUME_AT: AtomicUsize = AtomicUsize::new(0);
static PAST_STAMP_AT: AtomicUsize = AtomicUsize::new(0);
/// For `LARP_DS_LOG`, the last driving frame: what the gate did
/// ([`Gate`] as u8), the controls' target speed (f32 bits), and the kill
/// switch's answer; and the frames the re-arm time held it off since the
/// last trace.
static GATE: AtomicU8 = AtomicU8::new(0);
static TARGET: AtomicU32 = AtomicU32::new(0);
static KILL: AtomicBool = AtomicBool::new(false);
static REARMING: AtomicU32 = AtomicU32::new(0);

/// What the gate did with a driving frame.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
#[repr(u8)]
pub(super) enum Gate {
    /// It failed: the Xbox code runs as it was, the re-arm stamp included.
    Failed = 0,
    /// It held: the frame is done up to the target-speed cap.
    Held = 1,
    /// Only the re-arm time stopped it: past the stamp.
    Rearming = 2,
}

/// What the driving routine holds where it is redirected, as [`stub`]
/// passes it.
#[repr(C)]
struct Frame {
    gas: *mut f32,
    brake: *mut f32,
    out: *mut f32,
    accelerate: f32,
    braking: f32,
}

/// Redirects the kill-switch call.
///
/// # Safety
/// The image of `crate::mouselook::BUILD` is mapped at `base` and no title
/// code runs yet.
pub(super) unsafe fn install(base: usize) -> Result<(), String> {
    // SAFETY: the caller's; mapped code.
    if unsafe { std::slice::from_raw_parts((base + CALL_SITE + CALL.len()) as *const u8, STAMP.len()) } != STAMP {
        return Err(format!("title+{:#x} is not the expected code", CALL_SITE + CALL.len()));
    }
    BASE.store(base, Ordering::Release);
    RESUME_AT.store(base + RESUME, Ordering::Release);
    PAST_STAMP_AT.store(base + PAST_STAMP, Ordering::Release);
    // SAFETY: the caller's; the call is compared first.
    unsafe { larp_loader::call_site(base + CALL_SITE, &CALL, stub as *const () as usize) }.map_err(|e| e.to_string())
}

/// For `LARP_DS_LOG`: whether the limiter held in the last driving frame,
/// the controls' target speed then in m/s (`None` while there is none), the
/// kill switch, and the frames the re-arm time held it off since the last
/// call.
pub(super) fn state() -> (bool, Option<f32>, bool, u32) {
    let target = f32::from_bits(TARGET.load(Ordering::Relaxed));
    (
        GATE.load(Ordering::Relaxed) == Gate::Held as u8,
        (0.0..60.5).contains(&target).then_some(target).filter(|&t| t > 0.0),
        KILL.load(Ordering::Relaxed),
        REARMING.swap(0, Ordering::Relaxed),
    )
}

fn at<T>(offset: usize) -> T {
    let address = BASE.load(Ordering::Acquire) + offset;
    // SAFETY: `T` is the type of the title function at `offset` (above).
    unsafe { std::mem::transmute_copy(&address) }
}

/// At the call: the state (rsi), the controls (rdi), the gas, brake and
/// output slots (r15, r14, rbx) and the accelerate and brake values (xmm7,
/// xmm6) go to [`gate`]. A frame that failed returns to the routine, as the
/// call would; a frame it held leaves for the target-speed cap; a frame the
/// re-arm time stopped goes on past the stamp, with the controls in rcx as
/// the routine's `mov rcx, rdi` leaves them.
#[unsafe(naked)]
extern "system" fn stub() {
    core::arch::naked_asm!(
        "sub rsp, 0x48",
        "mov [rsp + 0x20], r15",
        "mov [rsp + 0x28], r14",
        "mov [rsp + 0x30], rbx",
        "movss [rsp + 0x38], xmm7",
        "movss [rsp + 0x3c], xmm6",
        "mov rcx, rsi",
        "mov rdx, rdi",
        "lea r8, [rsp + 0x20]",
        "call {gate}",
        "add rsp, 0x48",
        "cmp al, 1",
        "je 2f",
        "ja 3f",
        "ret",
        "2:",
        "add rsp, 8",
        "jmp qword ptr [rip + {resume}]",
        "3:",
        "add rsp, 8",
        "mov rcx, rdi",
        "jmp qword ptr [rip + {past_stamp}]",
        gate = sym gate,
        resume = sym RESUME_AT,
        past_stamp = sym PAST_STAMP_AT,
    )
}

/// The PS5 gate for one driving frame ([`Gate`] as u8).
extern "system" fn gate(state: usize, controls: usize, frame: *const Frame) -> u8 {
    // The call the Xbox code makes here, made as it was.
    let kill = at::<Plain>(KILL_SWITCH)() != 0;
    KILL.store(kill, Ordering::Relaxed);
    // SAFETY: the routine's own state, controls and slots, live for the
    // frame; the calls are the title's, on its thread, with the arguments
    // the PS5 code gives them.
    let gate = if super::limiter_setting() { unsafe { holds(state, &*frame) } } else { Gate::Failed };
    GATE.store(gate as u8, Ordering::Relaxed);
    match gate {
        Gate::Failed => {}
        Gate::Rearming => {
            REARMING.fetch_add(1, Ordering::Relaxed);
        }
        // SAFETY: as above.
        Gate::Held => unsafe {
            at::<SetFlag>(SET_FLAG)(controls, 0x20, 1);
            at::<Update>(UPDATE_CONTROLS)(controls);
            output(state, controls, &*frame);
            TARGET.store((*((controls + 0xac) as *const f32)).to_bits(), Ordering::Relaxed);
        },
    }
    gate as u8
}

/// The gate's conditions (PS5 `0x370ce19`..`0x370cecd`), in its order: the
/// re-arm time is asked last, and alone it does not stamp.
///
/// # Safety
/// As [`gate`].
unsafe fn holds(state: usize, frame: &Frame) -> Gate {
    // SAFETY: the caller's.
    unsafe {
        let driving = *((state + 8) as *const usize);
        if driving == 0 {
            return Gate::Failed;
        }
        let vehicle = *((driving + 8) as *const usize) & !0xf;
        if vehicle == 0 {
            return Gate::Failed;
        }
        let slot = at::<Lookup>(VEHICLE_SLOT_18)(*((vehicle + 0x9c) as *const u32));
        let passes = *((driving + 0x14d) as *const u8) == 1
            && pedals(frame.accelerate, frame.braking)
            && *((state + 0x28) as *const u8) == 0
            && (slot == 0 || *((slot + 0x12) as *const u8) & 0x10 == 0);
        verdict(passes, *((state + 0x114) as *const u32))
    }
}

/// The gate's answer once its other conditions are known, and the re-arm
/// time (0 when clear).
fn verdict(passes: bool, rearm: u32) -> Gate {
    match (passes, rearm) {
        (false, _) => Gate::Failed,
        (true, 0) => Gate::Held,
        (true, _) => Gate::Rearming,
    }
}

/// As compared there: brake at or below 0 and accelerate below 0.88 (a NaN
/// fails both).
fn pedals(accelerate: f32, braking: f32) -> bool {
    0.0 >= braking && 0.88 > accelerate
}

/// The PS5's output block for a frame with the limiter on (`0x370cee9`,
/// `bl` = 1): only while the controls hold a pedal state (+0x44), the gas
/// takes the controls' (bounded by the accelerate value where the driver
/// checks pass) and the brake is left as it is.
///
/// # Safety
/// As [`gate`].
unsafe fn output(state: usize, controls: usize, frame: &Frame) {
    // SAFETY: the caller's.
    unsafe {
        if *((controls + 0x44) as *const u8) != 1 {
            return;
        }
        let pedal = *((controls + 0x38) as *const f32);
        let flags = *((controls + 0x204) as *const u32);
        let gas = if flags & 0x20004 != 0 {
            pedal
        } else {
            let link = *((*((state + 8) as *const usize) + 8) as *const usize);
            let vehicle = link & !0xf;
            let bounded = at::<Check>(DRIVER_CHECK)(vehicle, 0) == 0
                || at::<CheckId>(VEHICLE_CHECK)(*((vehicle + 0x9c) as *const u32), 0) != 0;
            if bounded { lesser(frame.accelerate, pedal) } else { pedal }
        };
        *frame.gas = gas;
        *frame.out = *frame.brake;
    }
}

/// `vminss a, b`: `a` when below `b`, else `b` (also when either is NaN).
fn lesser(a: f32, b: f32) -> f32 {
    if a < b { a } else { b }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pedals_as_compared() {
        assert!(pedals(0.7, 0.0));
        assert!(pedals(0.0, -0.1));
        assert!(!pedals(0.88, 0.0));
        assert!(!pedals(0.5, 0.01));
        assert!(!pedals(f32::NAN, 0.0));
        assert!(!pedals(0.5, f32::NAN));
    }

    #[test]
    fn the_rearm_time_alone_does_not_stamp() {
        assert_eq!(verdict(true, 0), Gate::Held);
        assert_eq!(verdict(true, 0x1234), Gate::Rearming);
        assert_eq!(verdict(false, 0), Gate::Failed);
        assert_eq!(verdict(false, 0x1234), Gate::Failed);
    }

    #[test]
    fn past_the_stamp_is_the_controls_update() {
        // `call` at PAST_STAMP, right after the 9 bytes of `mov rcx, rdi` and
        // the stamp that follow the kill-switch call.
        assert_eq!(CALL_SITE + CALL.len() + STAMP.len(), PAST_STAMP);
    }

    #[test]
    fn lesser_is_vminss() {
        assert_eq!(lesser(0.3, 0.6), 0.3);
        assert_eq!(lesser(0.6, 0.3), 0.3);
        assert_eq!(lesser(f32::NAN, 0.3), 0.3);
        assert!(lesser(0.3, f32::NAN).is_nan());
    }

    #[test]
    fn call_reaches_the_kill_switch() {
        let rel = i32::from_le_bytes(CALL[1..].try_into().unwrap());
        assert_eq!((CALL_SITE + 5).wrapping_add_signed(rel as isize), KILL_SWITCH);
    }
}
