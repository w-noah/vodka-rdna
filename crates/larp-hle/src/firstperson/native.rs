//! Native camera-menu prompt and view-state integration.
//! Based on larpcity/larp first-person by reqlay, via
//! 0xAuro/NativeFirstPerson (GPL-3.0-or-later).

use std::cell::RefCell;
use std::sync::atomic::{AtomicBool, AtomicU8, Ordering};
use std::sync::{Mutex, OnceLock};

use larp_game::hooks::FirstPersonPrompt;
use larp_loader::callhook::{self, Regs};

const PROMPT: u32 = 0x5596_A781;
const THIRD_PERSON: u32 = 0;
const FIRST_PERSON: u32 = 2;
const NO_CHANGE: u8 = 0;
const OFF: u8 = 1;
const ON: u8 = 2;

struct Runtime {
    base: usize,
    hook: FirstPersonPrompt,
    after: usize,
}

static RUNTIME: OnceLock<Runtime> = OnceLock::new();
static APPLIED: AtomicBool = AtomicBool::new(false);
static POSTFX_FIRST_PERSON: AtomicBool = AtomicBool::new(false);
static CHANGE: AtomicU8 = AtomicU8::new(NO_CHANGE);
static CHANGE_LOCK: Mutex<()> = Mutex::new(());

thread_local! {
    static CALLS: RefCell<Vec<(u64, u64)>> = const { RefCell::new(Vec::new()) };
}

pub struct InstallError {
    pub message: String,
    pub rolled_back: bool,
}

/// Take a native prompt change on the settings input thread.
pub fn take_change() -> Option<bool> {
    let _guard = CHANGE_LOCK
        .lock()
        .expect("first-person change lock poisoned");
    match CHANGE.swap(NO_CHANGE, Ordering::AcqRel) {
        OFF => Some(false),
        ON => Some(true),
        _ => None,
    }
}

pub(super) fn set_direct(on: bool) {
    let _guard = CHANGE_LOCK
        .lock()
        .expect("first-person change lock poisoned");
    CHANGE.store(NO_CHANGE, Ordering::Release);
    super::set_value(on);
}

pub(crate) fn toggle_direct() -> bool {
    let _guard = CHANGE_LOCK
        .lock()
        .expect("first-person change lock poisoned");
    let on = !super::on();
    CHANGE.store(NO_CHANGE, Ordering::Release);
    super::set_value(on);
    on
}

fn publish_change(on: bool) {
    let _guard = CHANGE_LOCK
        .lock()
        .expect("first-person change lock poisoned");
    super::set_value(on);
    CHANGE.store(if on { ON } else { OFF }, Ordering::Release);
}

fn valid_ptr(p: u64) -> bool {
    (0x10000..0x0000_7FFF_FFFF_0000).contains(&p)
}

fn native_choice(mode: u32, blocked: bool, director_override: bool) -> Option<bool> {
    if director_override || (mode == THIRD_PERSON && blocked) {
        None
    } else {
        Some(mode == THIRD_PERSON)
    }
}

fn gameplay_dominant(rt: &Runtime) -> bool {
    // SAFETY: these are globals in the hash-identified title image.
    unsafe {
        let dominant = ((rt.base + rt.hook.dominant_director) as *const u64).read_unaligned();
        let gameplay = ((rt.base + rt.hook.gameplay_director) as *const u64).read_unaligned();
        gameplay != 0 && dominant == gameplay
    }
}

fn prompt_pressed(rt: &Runtime) -> bool {
    // SAFETY: the manager and fired-list layout are for this title image.
    unsafe {
        let manager = ((rt.base + rt.hook.prompt_manager) as *const u64).read_unaligned();
        if !valid_ptr(manager) {
            return false;
        }
        let manager = manager as *const u8;
        let count = manager.add(0xE94).cast::<u32>().read_unaligned();
        let list = manager.add(0xE98).cast::<u64>().read_unaligned();
        if count == 0 || !valid_ptr(list) {
            return false;
        }
        let fired = std::mem::transmute::<usize, extern "C" fn(u32, u64, u32) -> u8>(
            rt.base + rt.hook.prompt_fired,
        );
        fired(count, list, PROMPT) != 0
    }
}

/// Synchronize just before the title handles the native prompt.
unsafe fn update_view(vs: *mut u8, rt: &Runtime) {
    // SAFETY: `vs` is the live view-state object on the title's update thread.
    unsafe {
        let mode = vs.add(0x98).cast::<u32>().read_unaligned();
        // Keep the effect through an exit until the next third-person update.
        if mode != FIRST_PERSON {
            POSTFX_FIRST_PERSON.store(false, Ordering::Release);
        }
        let override_target = vs.add(0xA8).cast::<i32>().read_unaligned();
        let blocked = vs.add(0xD3).read() != 0
            || vs.add(0xDE).read() != 0
            || (vs.add(0xD6).read() != 0 && override_target == THIRD_PERSON as i32);
        let director_override = vs.add(0xE9).read() != 0;

        if prompt_pressed(rt) {
            if let Some(on) = native_choice(mode, blocked, director_override) {
                publish_change(on);
                if on {
                    POSTFX_FIRST_PERSON.store(true, Ordering::Release);
                }
                APPLIED.store(on, Ordering::Relaxed);
            }
            return;
        }

        let owner = vs.add(0x30).cast::<u64>().read_unaligned();
        let flag = vs.add(0x38).cast::<u64>().read_unaligned();
        let externally_suppressed =
            owner != 0 && valid_ptr(flag) && (flag as *const u8).read_unaligned() != 0;
        let suppressed =
            blocked || vs.add(0xD4).read() != 0 || director_override || externally_suppressed;
        let dominant = gameplay_dominant(rt);
        let set_mode = std::mem::transmute::<usize, extern "C" fn(*mut u8, u32)>(
            rt.base + rt.hook.set_view_mode,
        );
        let update =
            std::mem::transmute::<usize, extern "C" fn(*mut u8)>(rt.base + rt.hook.update_presets);

        if super::on() {
            if dominant && !suppressed && (!APPLIED.load(Ordering::Relaxed) || mode == THIRD_PERSON)
            {
                POSTFX_FIRST_PERSON.store(true, Ordering::Release);
                set_mode(vs, FIRST_PERSON);
                vs.add(0xDF).write(1);
                vs.add(0xD8).write(0);
                update(vs);
                APPLIED.store(true, Ordering::Relaxed);
            }
        } else if APPLIED.load(Ordering::Relaxed) {
            vs.add(0xD4).write(0);
            if !dominant || director_override {
                return;
            }
            APPLIED.store(false, Ordering::Relaxed);
            set_mode(vs, THIRD_PERSON);
            if vs.add(0xE8).read() != 0 {
                let preferred = std::mem::transmute::<usize, extern "C" fn(*mut u8) -> u32>(
                    rt.base + rt.hook.preferred_distance,
                )(vs);
                let apply = std::mem::transmute::<usize, extern "C" fn(*mut u8, u32, u32)>(
                    rt.base + rt.hook.apply_distance,
                );
                apply(vs, if preferred == 0 { 2 } else { preferred }, 1);
            }
            vs.add(0xDF).write(1);
            vs.add(0xD8).write(1);
            update(vs);
        }
    }
}

unsafe extern "C" fn before_toggle(regs: *mut Regs) {
    // SAFETY: callhook supplies the saved register frame.
    let regs = unsafe { &mut *regs };
    let Some(rt) = RUNTIME.get() else { return };
    if valid_ptr(regs.rcx) {
        CALLS.with(|calls| calls.borrow_mut().push((regs.ret, regs.rcx)));
        regs.ret = rt.after as u64;
    }
}

unsafe extern "C" fn after_toggle(_result: u64, return_slot: *mut u64) {
    let Some((ret, vs)) = CALLS.with(|calls| calls.borrow_mut().pop()) else {
        std::process::abort();
    };
    // SAFETY: callhook supplies the return slot and saved view-state pointer.
    unsafe {
        *return_slot = ret;
        if let Some(rt) = RUNTIME.get() {
            update_view(vs as *mut u8, rt);
        }
    }
}

unsafe extern "C" fn register_prompt(regs: *mut Regs) {
    let Some(rt) = RUNTIME.get() else { return };
    // SAFETY: callhook supplies the saved register frame and title arguments.
    unsafe { inject_prompt(&*regs, rt.base + rt.hook.register_target) };
}

unsafe fn inject_prompt(regs: &Regs, target: usize) {
    if valid_ptr(regs.rcx) && valid_ptr(regs.r8) && regs.rdx as u32 != PROMPT {
        // SAFETY: the title's prompt registration function and arguments.
        unsafe {
            let register =
                std::mem::transmute::<usize, extern "C" fn(u64, u32, u64) -> u64>(target);
            register(regs.rcx, PROMPT, regs.r8);
        }
    }
}

unsafe extern "C" fn postfx(regs: *mut Regs) {
    if !POSTFX_FIRST_PERSON.load(Ordering::Acquire) {
        return;
    }
    let Some(rt) = RUNTIME.get() else { return };
    // SAFETY: callhook supplies the saved registers and the globals belong to this title.
    unsafe {
        let regs = &mut *regs;
        if regs.rdx as u32 != 0x11 || !gameplay_dominant(rt) {
            return;
        }
        let gameplay = ((rt.base + rt.hook.gameplay_director) as *const u64).read_unaligned();
        if !valid_ptr(gameplay) {
            return;
        }
        let gameplay = gameplay as *const u8;
        let meta = gameplay.add(0x270).cast::<u64>().read_unaligned();
        if !valid_ptr(meta) {
            return;
        }
        let blink = (meta as *const u8)
            .add(0x190)
            .cast::<u32>()
            .read_unaligned();
        if blink != 0
            && regs.rcx as u32 == blink
            && gameplay.add(0xBEC).read() != 0
            && gameplay.add(0xBF1).read() == 0
            && gameplay.add(0xBF2).read() == 0
        {
            regs.rcx = 0;
        }
    }
}

/// Install all native-prompt hooks before any title thread runs.
///
/// # Safety
/// `base` must be the mapped, hash-identified title image; no title thread may be running.
pub unsafe fn install(base: usize, hook: &FirstPersonPrompt) -> Result<(), InstallError> {
    let after = callhook::after_stub(after_toggle).map_err(|e| InstallError {
        message: e.to_string(),
        rolled_back: true,
    })?;
    RUNTIME
        .set(Runtime {
            base,
            hook: *hook,
            after,
        })
        .map_err(|_| InstallError {
            message: "native prompt already initialized".into(),
            rolled_back: true,
        })?;

    let redirects = [
        (
            hook.pre_toggle_call,
            hook.pre_toggle_target,
            before_toggle as callhook::Before,
        ),
        (
            hook.register_call,
            hook.register_target,
            register_prompt as callhook::Before,
        ),
        (
            hook.postfx_call,
            hook.postfx_target,
            postfx as callhook::Before,
        ),
    ];
    let old_patch = [0xB8, 0x98, 0x01, 0, 0];
    let new_patch = [0xB8, 0x01, 0, 0, 0];
    // SAFETY: the caller guarantees these addresses are in the mapped image.
    unsafe {
        for &(site, target, _) in &redirects {
            let bytes = std::slice::from_raw_parts((base + site) as *const u8, 5);
            if !callhook::is_call_to(bytes, base + site, base + target) {
                return Err(InstallError {
                    message: format!("unexpected call at title+{site:#x}"),
                    rolled_back: true,
                });
            }
        }
        if std::slice::from_raw_parts((base + hook.allow_patch) as *const u8, 5) != old_patch {
            return Err(InstallError {
                message: format!("unexpected prompt bytes at title+{:#x}", hook.allow_patch),
                rolled_back: true,
            });
        }

        let mut changed: Vec<(usize, Vec<u8>, Vec<u8>)> = Vec::new();
        let result = (|| -> Result<(), String> {
            for &(site, target, callback) in &redirects {
                let at = base + site;
                let original = std::slice::from_raw_parts(at as *const u8, 5).to_vec();
                callhook::redirect_call(at, base + target, callback).map_err(|e| e.to_string())?;
                let patched = std::slice::from_raw_parts(at as *const u8, 5).to_vec();
                changed.push((at, original, patched));
            }
            callhook::patch_bytes(base + hook.allow_patch, &old_patch, &new_patch)
                .map_err(|e| e.to_string())?;
            Ok(())
        })();
        if let Err(error) = result {
            let mut rollback_errors = Vec::new();
            for (at, original, patched) in changed.iter().rev() {
                if let Err(e) = callhook::patch_bytes(*at, patched, original) {
                    rollback_errors.push(e.to_string());
                }
            }
            let rolled_back = rollback_errors.is_empty();
            return Err(InstallError {
                message: format!(
                    "{error}; rollback: {}",
                    if rolled_back {
                        "ok".into()
                    } else {
                        rollback_errors.join(", ")
                    }
                ),
                rolled_back,
            });
        }
    }
    tracing::info!("first-person: native camera-menu prompt installed");
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::atomic::{AtomicU64, AtomicUsize};

    static MANAGER: AtomicU64 = AtomicU64::new(0);
    static DIRECTOR: AtomicU64 = AtomicU64::new(0);
    static FIRED: AtomicBool = AtomicBool::new(false);
    static PRESETS: AtomicUsize = AtomicUsize::new(0);
    static REGISTERED: AtomicUsize = AtomicUsize::new(0);

    extern "C" fn register(manager: u64, hash: u32, context: u64) -> u64 {
        if manager == 0x10000 && hash == PROMPT && context == 0x20000 {
            REGISTERED.fetch_add(1, Ordering::Relaxed);
        }
        0
    }

    extern "C" fn fired(_count: u32, _list: u64, hash: u32) -> u8 {
        u8::from(hash == PROMPT && FIRED.load(Ordering::Relaxed))
    }

    extern "C" fn set_mode(vs: *mut u8, mode: u32) {
        // SAFETY: the test passes its own view-state buffer.
        unsafe { vs.add(0x98).cast::<u32>().write_unaligned(mode) };
    }

    extern "C" fn update(_vs: *mut u8) {
        PRESETS.fetch_add(1, Ordering::Relaxed);
    }

    extern "C" fn preferred(_vs: *mut u8) -> u32 {
        0
    }

    extern "C" fn apply_distance(_vs: *mut u8, distance: u32, _fallback: u32) {
        assert_eq!(distance, 2);
    }

    fn runtime() -> Runtime {
        Runtime {
            base: 0,
            after: 0,
            hook: FirstPersonPrompt {
                pre_toggle_call: 0,
                pre_toggle_target: 0,
                register_call: 0,
                register_target: 0,
                allow_patch: 0,
                postfx_call: 0,
                postfx_target: 0,
                prompt_manager: &MANAGER as *const _ as usize,
                prompt_fired: fired as *const () as usize,
                dominant_director: &DIRECTOR as *const _ as usize,
                gameplay_director: &DIRECTOR as *const _ as usize,
                set_view_mode: set_mode as *const () as usize,
                preferred_distance: preferred as *const () as usize,
                apply_distance: apply_distance as *const () as usize,
                update_presets: update as *const () as usize,
            },
        }
    }

    #[test]
    fn prompt_toggle_respects_entry_and_director_guards() {
        assert_eq!(native_choice(THIRD_PERSON, false, false), Some(true));
        assert_eq!(native_choice(FIRST_PERSON, false, false), Some(false));
        assert_eq!(native_choice(THIRD_PERSON, true, false), None);
        assert_eq!(native_choice(FIRST_PERSON, true, false), Some(false));
        assert_eq!(native_choice(THIRD_PERSON, false, true), None);
        assert_eq!(native_choice(FIRST_PERSON, false, true), None);
    }

    #[test]
    fn camera_menu_registers_the_native_prompt_once() {
        REGISTERED.store(0, Ordering::Relaxed);
        let mut regs = Regs {
            r11: 0,
            r10: 0,
            r9: 0,
            r8: 0x20000,
            rdx: 7,
            rcx: 0x10000,
            rax: 0,
            flags: 0,
            ret: 0,
        };
        // SAFETY: the test function does not dereference its mock arguments.
        unsafe { inject_prompt(&regs, register as *const () as usize) };
        assert_eq!(REGISTERED.load(Ordering::Relaxed), 1);
        regs.rdx = u64::from(PROMPT);
        unsafe { inject_prompt(&regs, register as *const () as usize) };
        regs.rdx = 7;
        regs.r8 = 0;
        unsafe { inject_prompt(&regs, register as *const () as usize) };
        assert_eq!(REGISTERED.load(Ordering::Relaxed), 1);
    }

    #[test]
    fn postfx_follows_applied_view_and_transitions() {
        let _lock = super::super::TEST_LOCK.lock().unwrap();
        let mut gameplay = vec![0u8; 0xBF3];
        let mut meta = vec![0u8; 0x194];
        let mut vs = vec![0u8; 0x100];
        let mut manager = vec![0u8; 0xEA0];
        let list = [1u8];
        let blink = 0x1234_u32;
        // SAFETY: the title offsets are inside the test buffers.
        unsafe {
            gameplay
                .as_mut_ptr()
                .add(0x270)
                .cast::<u64>()
                .write_unaligned(meta.as_ptr() as u64);
            gameplay[0xBEC] = 1;
            meta.as_mut_ptr()
                .add(0x190)
                .cast::<u32>()
                .write_unaligned(blink);
            manager
                .as_mut_ptr()
                .add(0xE94)
                .cast::<u32>()
                .write_unaligned(1);
            manager
                .as_mut_ptr()
                .add(0xE98)
                .cast::<u64>()
                .write_unaligned(list.as_ptr() as u64);
        }
        DIRECTOR.store(gameplay.as_ptr() as u64, Ordering::Relaxed);
        MANAGER.store(manager.as_ptr() as u64, Ordering::Relaxed);
        FIRED.store(false, Ordering::Relaxed);
        assert!(RUNTIME.set(runtime()).is_ok());
        let rt = RUNTIME.get().unwrap();
        let mut regs = Regs {
            r11: 0,
            r10: 0,
            r9: 0,
            r8: 0,
            rdx: 0x11,
            rcx: u64::from(blink),
            rax: 0,
            flags: 0,
            ret: 0,
        };
        super::super::set(false);
        APPLIED.store(false, Ordering::Relaxed);
        POSTFX_FIRST_PERSON.store(false, Ordering::Release);
        // SAFETY: the registers and runtime globals point to the test buffers.
        unsafe { postfx(&mut regs) };
        assert_eq!(regs.rcx, u64::from(blink));

        // A first-person request blocked by the game is still third person.
        super::super::set(true);
        vs[0xDE] = 1;
        unsafe { update_view(vs.as_mut_ptr(), rt) };
        unsafe { postfx(&mut regs) };
        assert_eq!(regs.rcx, u64::from(blink));

        // Enter through F7/settings and suppress the matching effect.
        vs[0xDE] = 0;
        unsafe { update_view(vs.as_mut_ptr(), rt) };
        unsafe { postfx(&mut regs) };
        assert_eq!(regs.rcx, 0);

        // The title's own transition guard still takes precedence.
        gameplay[0xBF1] = 1;
        regs.rcx = u64::from(blink);
        unsafe { postfx(&mut regs) };
        assert_eq!(regs.rcx, u64::from(blink));
        gameplay[0xBF1] = 0;

        // The direct exit retains suppression until the next view update.
        super::super::set(false);
        unsafe { update_view(vs.as_mut_ptr(), rt) };
        unsafe { postfx(&mut regs) };
        assert_eq!(regs.rcx, 0);
        unsafe { update_view(vs.as_mut_ptr(), rt) };
        regs.rcx = u64::from(blink);
        unsafe { postfx(&mut regs) };
        assert_eq!(regs.rcx, u64::from(blink));

        // Native entry and exit use the same transition window.
        FIRED.store(true, Ordering::Relaxed);
        unsafe { update_view(vs.as_mut_ptr(), rt) };
        unsafe { postfx(&mut regs) };
        assert_eq!(regs.rcx, 0);
        unsafe {
            vs.as_mut_ptr()
                .add(0x98)
                .cast::<u32>()
                .write_unaligned(FIRST_PERSON)
        };
        unsafe { update_view(vs.as_mut_ptr(), rt) };
        regs.rcx = u64::from(blink);
        unsafe { postfx(&mut regs) };
        assert_eq!(regs.rcx, 0);
        FIRED.store(false, Ordering::Relaxed);
        unsafe {
            vs.as_mut_ptr()
                .add(0x98)
                .cast::<u32>()
                .write_unaligned(THIRD_PERSON)
        };
        unsafe { update_view(vs.as_mut_ptr(), rt) };
        regs.rcx = u64::from(blink);
        unsafe { postfx(&mut regs) };
        assert_eq!(regs.rcx, u64::from(blink));

        APPLIED.store(false, Ordering::Relaxed);
        POSTFX_FIRST_PERSON.store(false, Ordering::Release);
        DIRECTOR.store(0, Ordering::Relaxed);
        MANAGER.store(0, Ordering::Relaxed);
    }

    #[test]
    fn native_and_setting_changes_share_camera_state() {
        let _lock = super::super::TEST_LOCK.lock().unwrap();
        let mut manager = vec![0u8; 0xEA0];
        let list = [1u8];
        let mut vs = vec![0u8; 0x100];
        // SAFETY: these offsets are inside the test buffers.
        unsafe {
            manager
                .as_mut_ptr()
                .add(0xE94)
                .cast::<u32>()
                .write_unaligned(1);
            manager
                .as_mut_ptr()
                .add(0xE98)
                .cast::<u64>()
                .write_unaligned(list.as_ptr() as u64);
        }
        MANAGER.store(manager.as_ptr() as u64, Ordering::Relaxed);
        DIRECTOR.store(vs.as_ptr() as u64, Ordering::Relaxed);
        FIRED.store(false, Ordering::Relaxed);
        APPLIED.store(false, Ordering::Relaxed);
        POSTFX_FIRST_PERSON.store(false, Ordering::Release);
        CHANGE.store(NO_CHANGE, Ordering::Relaxed);
        PRESETS.store(0, Ordering::Relaxed);
        super::super::set(false);
        let rt = runtime();

        // The F7/settings path applies the game's first-person mode.
        super::super::set(true);
        unsafe { update_view(vs.as_mut_ptr(), &rt) };
        assert_eq!(
            unsafe { vs.as_ptr().add(0x98).cast::<u32>().read_unaligned() },
            FIRST_PERSON
        );
        assert_eq!(PRESETS.load(Ordering::Relaxed), 1);

        // The game's prompt turns it off and queues the settings update.
        FIRED.store(true, Ordering::Relaxed);
        unsafe { update_view(vs.as_mut_ptr(), &rt) };
        assert!(!super::super::on());
        assert_eq!(take_change(), Some(false));
        assert_eq!(take_change(), None);

        // The title handles the press immediately after our hook.
        unsafe {
            vs.as_mut_ptr()
                .add(0x98)
                .cast::<u32>()
                .write_unaligned(THIRD_PERSON)
        };
        unsafe { update_view(vs.as_mut_ptr(), &rt) };
        assert!(super::super::on());
        assert_eq!(take_change(), Some(true));

        // A blocked entry does not change the setting or queue a change.
        super::super::set(false);
        unsafe { vs.as_mut_ptr().add(0xDE).write(1) };
        unsafe { update_view(vs.as_mut_ptr(), &rt) };
        assert!(!super::super::on());
        assert_eq!(take_change(), None);

        // Turning off through settings restores third-person preferences.
        FIRED.store(false, Ordering::Relaxed);
        APPLIED.store(true, Ordering::Relaxed);
        unsafe {
            vs.as_mut_ptr()
                .add(0x98)
                .cast::<u32>()
                .write_unaligned(FIRST_PERSON);
            vs.as_mut_ptr().add(0xE8).write(1);
            update_view(vs.as_mut_ptr(), &rt);
        }
        assert_eq!(
            unsafe { vs.as_ptr().add(0x98).cast::<u32>().read_unaligned() },
            THIRD_PERSON
        );
        assert_eq!(vs[0xD8], 1);
        assert_eq!(PRESETS.load(Ordering::Relaxed), 2);

        // A later direct setting supersedes a queued native prompt.
        publish_change(true);
        super::super::set(false);
        assert!(!super::super::on());
        assert_eq!(take_change(), None);

        // F7 operates on the most recent native choice, even before it is saved.
        publish_change(true);
        assert!(!toggle_direct());
        assert!(!super::super::on());
        assert_eq!(take_change(), None);
    }
}
