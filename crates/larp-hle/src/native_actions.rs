//! Surgical native RAGE control-system bridge for retail `b99f876b` (build `1.0.2.1`).
//!
//! Keeps our proven pad-emulation layer (`gameinput::mnk`), 1:1 `look_pull` mouse
//! aiming (`mouselook`), Darner map/menu mouse, `VehicleAutoCenter`, and full
//! Xbox/PS5 controller coexistence completely intact, while hooking the game's
//! per-frame input update (`0x142232ff0`) for two targeted purposes:
//!
//! 1. **Instant (0 ms) read-only active-context minigame detection:** inspects
//!    active mappings (`+0x41 == 1`) under Right Stick sources (`0x3012`/`0x3013`)
//!    for lockpick/hotwire/fishing/rotate right-stick controls, replacing the
//!    250 ms idle heuristic with immediate frame-0 activation.
//! 2. **PC-only & conflict-free native actions** (when `NativeActions = 1`):
//!    subscribes the control system (`0x41c9310(0)`) to the KBM device
//!    (`0x9ab1bc0`) and wires only the surgical PC actions console pad emulation
//!    cannot express cleanly:
//!    - `WheelDown` / `WheelUp` on foot -> `INPUT_NEXT_WEAPON` / `INPUT_PREV_WEAPON`
//!      (PC-only created mappings via `0x1405630`, anchored to `INPUT_JUMP`)
//!    - `WheelDown` / `WheelUp` in Weapon Wheel -> `INPUT_HUD_QUICK_SELECT_NEXT/PREV_ITEM`
//!    - `Headlights` (`H`) -> `INPUT_VEH_HEADLIGHT_NEXT` (tap without ducking)
//!    - `QuickThrow` (`G`) -> `INPUT_QUICK_THROW_AIM`, `INPUT_DETONATE`, `INPUT_SCOPED_DETONATE`
//!    - `SwitchShoulder` (`X`) -> `INPUT_SWITCH_SHOULDER`
//!    - `Dive` (`Ctrl`) -> `INPUT_DIVE`
//!    - `VehicleAim` (`Mouse2`) -> `INPUT_VEH_CAR_AIM`, `INPUT_VEH_BOAT_AIM`
//!
//! Every mapping patch clones its own source set (and per-entry `states` array for
//! `CLASS_PLAIN`) via the game's allocator (`0x4d9c140`) without mutating shared
//! sets, without allocating unused `results` buffers, and without per-frame
//! `ReadProcessMemory` syscalls.

use std::collections::{HashMap, VecDeque};
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Mutex, OnceLock};
use std::time::Instant;

use larp_loader::callhook::{self, Regs};
use windows_sys::Win32::System::Threading::GetCurrentProcessId;
use windows_sys::Win32::UI::Input::KeyboardAndMouse::GetAsyncKeyState;
use windows_sys::Win32::UI::WindowsAndMessaging::{GetForegroundWindow, GetWindowThreadProcessId};

use crate::modules::gameinput::menumouse::UiMode;
use crate::modules::gameinput::mnk;

mod control_names;
mod dump;

/// The build these RVAs belong to (preferred base `0x140000000`).
pub const BUILD: &str = "b99f876b74d4a77f03af5f878223b27bd647b5c35a79d5decd9f716504239e93";

// ---------------------------------------------------------------------------
// Verified RVAs and function prologues for build 1.0.2.1
// ---------------------------------------------------------------------------

const INPUT_UPDATE: usize = 0x0223_2ff0;
const INPUT_UPDATE_PROLOGUE: [u8; 6] = [0x56, 0x57, 0x48, 0x83, 0xec, 0x48];

const SUBSCRIBE: usize = 0x041c_9310;
const SUBSCRIBE_PROLOGUE: [u8; 8] = [0x56, 0x57, 0x53, 0x48, 0x83, 0xec, 0x20, 0x80];

const LOCK_FN: usize = 0x0000_4b40;
const LOCK_FN_PROLOGUE: [u8; 6] = [0x41, 0x57, 0x41, 0x56, 0x56, 0x57];

const UNLOCK_FN: usize = 0x04d9_dab0;
const UNLOCK_FN_PROLOGUE: [u8; 6] = [0x48, 0x8b, 0x01, 0xff, 0x49, 0x10];

const GAME_ALLOC: usize = 0x04d9_c140;
const GAME_ALLOC_PROLOGUE: [u8; 6] = [0x48, 0x89, 0xc8, 0x48, 0x89, 0xd1];

const MAP_FIND_INSERT: usize = 0x0509_1ff0;
const MAP_FIND_INSERT_PROLOGUE: [u8; 6] = [0x41, 0x57, 0x41, 0x56, 0x41, 0x54];

const LIST_APPEND: usize = 0x001d_69d0;
const LIST_APPEND_PROLOGUE: [u8; 6] = [0x41, 0x57, 0x41, 0x56, 0x56, 0x57];

const MAPPING_CTOR: usize = 0x0140_5630;
const MAPPING_CTOR_PROLOGUE: [u8; 6] = [0x41, 0x56, 0x56, 0x57, 0x53, 0x48];

const MAPPING_SET_ACTIVE: usize = 0x001d_6990;
const MAPPING_SET_ACTIVE_PROLOGUE: [u8; 6] = [0x88, 0x51, 0x41, 0x8b, 0x41, 0x1c];

const KBM_SET_SOURCE: usize = 0x00a7_5a50;
const KBM_SET_SOURCE_PROLOGUE: [u8; 7] = [0x56, 0x57, 0x53, 0x48, 0x83, 0xec, 0x70];

/// Control system globals (RVAs from image base).
const SYSTEM_LOCK: usize = 0x0ab7_7b98;
const CONTROLS_COUNT: usize = 0x0ab7_7bd4;
const CONTROL_SIZE: usize = 0x160;
/// Offset of the per-frame control state flags byte inside each `0x160`-byte control entry.
/// Bit 1 (`0x02`) is set by `0x1401d66b0` (`or byte [rcx+0x158], 2`) when enabled and cleared
/// by `0x1401d6790` (`and byte [rcx+0x158], 0xfd`) when disabled (e.g. `DISABLE_CONTROL_ACTION`).
const CONTROL_FLAGS_OFFSET: u64 = 0x158;
const CONTROL_ENABLED_BIT: u8 = 0x02;
const SOURCES_CAP: usize = 0x0ab7_7e80;
const SUB_SLOTS: usize = 0x0ab7_a0c0;
const KBM_DEVICE: usize = 0x09ab_1bc0;

/// Mapping class vtable RVAs.
const CLASS_PLAIN: u64 = 0x065b_4c80;
const CLASS_STEPS: u64 = 0x065b_4e00;
const CLASS_THRESHOLD: u64 = 0x065b_4f20;

/// Sentinel for "no second source" in a 12-byte mapping source entry.
const NO_SOURCE: u32 = 0xf000;

/// Pad stick sources (`0x3010..=0x3013`).
const LEFT_X: u32 = 0x3010;
const LEFT_Y: u32 = 0x3011;
const RIGHT_X: u32 = 0x3012;
const RIGHT_Y: u32 = 0x3013;

/// Button copy sources (`0x1020..=0x1028`) and analog combo sources (`0x2200..=0x2208`).
/// Never overlaps `0x1040`/`0x1041` (cursor buttons).
const BUTTON_SRC_BASE: u32 = 0x1020;
const COMBO_SRC_BASE: u32 = 0x2200;

/// How often (in input-update frames, ~60 Hz) to scan for newly created context mappings.
const SCAN_CADENCE: u64 = 30;

// ---------------------------------------------------------------------------
// Control hashes (`joaat` of lowercase `INPUT_*` names)
// ---------------------------------------------------------------------------

const HASH_NEXT_WEAPON: u32 = 0xfd0f_0c2c;
const HASH_PREV_WEAPON: u32 = 0xcc10_75a7;
const HASH_JUMP: u32 = 0xd9d0_e1c0;
const HASH_HUD_QUICK_SELECT_NEXT_ITEM: u32 = 0x1dfc_62af;
const HASH_HUD_QUICK_SELECT_PREV_ITEM: u32 = 0x038a_c8cf;
const HASH_VEH_HEADLIGHT_NEXT: u32 = 0xde54_e22b;
const HASH_QUICK_THROW_AIM: u32 = 0x2bec_bdec;
const HASH_DETONATE: u32 = 0x7384_6677;
const HASH_SCOPED_DETONATE: u32 = 0xf2b5_002a;
const HASH_SWITCH_SHOULDER: u32 = 0x827e_9ee8;
const HASH_DIVE: u32 = 0x0605_2d11;
const HASH_VEH_CAR_AIM: u32 = 0x6777_b840;
const HASH_VEH_BOAT_AIM: u32 = 0x92f5_f01e;

/// Minigame right-stick actions that require a steady positional 360-degree stick
/// (dual-stick and single-stick lockpicking, car slimjim/hotwire, safe cracking,
/// fishing reel, rotate-right-stick minigames).
const MINIGAME_RIGHT_STICK_HASHES: &[u32] = &[
    joaat("INPUT_LOCKPICK_RIGHT_LR"),
    joaat("INPUT_LOCKPICK_RIGHT_UD"),
    joaat("INPUT_LOCKPICK_LR"),
    joaat("INPUT_LOCKPICK_UD"),
    joaat("INPUT_LOCKPICK_X"),
    joaat("INPUT_LOCKPICK_Y"),
    joaat("INPUT_LOCKPICK_AXIS_X"),
    joaat("INPUT_LOCKPICK_AXIS_Y"),
    joaat("INPUT_LOCKPICK_ROTATE_X"),
    joaat("INPUT_LOCKPICK_ROTATE_Y"),
    joaat("INPUT_SLIMJIM_LR"),
    joaat("INPUT_SLIMJIM_UD"),
    joaat("INPUT_SLIMJIM_RIGHT_LR"),
    joaat("INPUT_SLIMJIM_RIGHT_UD"),
    joaat("INPUT_SLIMJIM_X"),
    joaat("INPUT_SLIMJIM_Y"),
    joaat("INPUT_VEH_LOCKPICK_LR"),
    joaat("INPUT_VEH_LOCKPICK_UD"),
    joaat("INPUT_VEH_LOCKPICK_RIGHT_LR"),
    joaat("INPUT_VEH_LOCKPICK_RIGHT_UD"),
    joaat("INPUT_VEH_SLIMJIM_LR"),
    joaat("INPUT_VEH_SLIMJIM_UD"),
    joaat("INPUT_VEH_HOTWIRE_LR"),
    joaat("INPUT_VEH_HOTWIRE_UD"),
    joaat("INPUT_VEH_HOTWIRE_RIGHT_LR"),
    joaat("INPUT_VEH_HOTWIRE_RIGHT_UD"),
    joaat("INPUT_VEHICLE_LOCKPICK_LR"),
    joaat("INPUT_VEHICLE_LOCKPICK_UD"),
    joaat("INPUT_CARJACK_LR"),
    joaat("INPUT_CARJACK_UD"),
    joaat("INPUT_HIJACK_LR"),
    joaat("INPUT_HIJACK_UD"),
    joaat("INPUT_DOOR_LOCKPICK_LR"),
    joaat("INPUT_DOOR_LOCKPICK_UD"),
    joaat("INPUT_HOTWIRE_RIGHT_LR"),
    joaat("INPUT_HOTWIRE_RIGHT_UD"),
    joaat("INPUT_HOTWIRE_LR"),
    joaat("INPUT_HOTWIRE_UD"),
    joaat("INPUT_SAFE_CRACK_LR"),
    joaat("INPUT_SAFE_CRACK_UD"),
    joaat("INPUT_SAFE_DIAL_LR"),
    joaat("INPUT_SAFE_DIAL_UD"),
    joaat("INPUT_MINIGAME_FISHING_RIGHT_AXIS_X"),
    joaat("INPUT_MINIGAME_FISHING_RIGHT_AXIS_Y"),
    joaat("INPUT_MINIGAME_ROTATE_RIGHT_STICK_X"),
    joaat("INPUT_MINIGAME_ROTATE_RIGHT_STICK_Y"),
    joaat("INPUT_MINIGAME_RIGHT_AXIS_X"),
    joaat("INPUT_MINIGAME_RIGHT_AXIS_Y"),
    joaat("INPUT_MINIGAME_RIGHT_LR"),
    joaat("INPUT_MINIGAME_RIGHT_UD"),
    joaat("INPUT_MINIGAME_RIGHT_STICK_X"),
    joaat("INPUT_MINIGAME_RIGHT_STICK_Y"),
    joaat("INPUT_MINIGAME_RIGHT_X"),
    joaat("INPUT_MINIGAME_RIGHT_Y"),
    joaat("INPUT_MINIGAME_STICK_LR"),
    joaat("INPUT_MINIGAME_STICK_UD"),
];

/// Normal world camera-look right-stick actions. When NONE of these are enabled
/// (`mapping + 0x41 == 1` AND `[control + 0x158] & 2 != 0`) while another right-stick
/// control IS enabled, the game has suppressed camera look (e.g. via `DISABLE_CONTROL_ACTION`
/// in clone-car-key / slimjim / single-stick minigames) and handed the right stick to a
/// minigame, so mouse routes automatically to the positional 360° right stick without holding Alt.
/// Frontend menus and the weapon wheel are already gated separately in `mnk.rs`.
const CAMERA_LOOK_RIGHT_STICK_HASHES: &[u32] = &[
    joaat("INPUT_LOOK_LR"),
    joaat("INPUT_LOOK_UD"),
    joaat("INPUT_LOOK_UP_ONLY"),
    joaat("INPUT_LOOK_DOWN_ONLY"),
    joaat("INPUT_LOOK_LEFT_ONLY"),
    joaat("INPUT_LOOK_RIGHT_ONLY"),
    joaat("INPUT_VEH_LOOK_LR"),
    joaat("INPUT_VEH_LOOK_UD"),
    joaat("INPUT_VEH_GUN_LR"),
    joaat("INPUT_VEH_GUN_UD"),
    joaat("INPUT_VEH_TURRET_LR"),
    joaat("INPUT_VEH_TURRET_UD"),
    joaat("INPUT_VEH_SUB_TURN_LR"),
    joaat("INPUT_VEH_SUB_PITCH_UD"),
    joaat("INPUT_AIM_LOOK_LR"),
    joaat("INPUT_AIM_LOOK_UD"),
];

/// Logical action slots.
const SLOT_WHEEL_NEXT_FOOT: usize = 0;
const SLOT_WHEEL_PREV_FOOT: usize = 1;
const SLOT_WHEEL_NEXT_HUD: usize = 2;
const SLOT_WHEEL_PREV_HUD: usize = 3;
const SLOT_HEADLIGHTS: usize = 4;
const SLOT_QUICK_THROW: usize = 5;
const SLOT_SWITCH_SHOULDER: usize = 6;
const SLOT_DIVE: usize = 7;
const SLOT_VEHICLE_AIM: usize = 8;
const SLOT_COUNT: usize = 9;

/// Existing-mapping actions to patch: `(control_hash, slot, label)`.
const PATCH_TARGETS: [(u32, usize, &str); 9] = [
    (HASH_HUD_QUICK_SELECT_NEXT_ITEM, SLOT_WHEEL_NEXT_HUD, "INPUT_HUD_QUICK_SELECT_NEXT_ITEM"),
    (HASH_HUD_QUICK_SELECT_PREV_ITEM, SLOT_WHEEL_PREV_HUD, "INPUT_HUD_QUICK_SELECT_PREV_ITEM"),
    (HASH_VEH_HEADLIGHT_NEXT, SLOT_HEADLIGHTS, "INPUT_VEH_HEADLIGHT_NEXT"),
    (HASH_QUICK_THROW_AIM, SLOT_QUICK_THROW, "INPUT_QUICK_THROW_AIM"),
    (HASH_DETONATE, SLOT_QUICK_THROW, "INPUT_DETONATE"),
    (HASH_SCOPED_DETONATE, SLOT_QUICK_THROW, "INPUT_SCOPED_DETONATE"),
    (HASH_SWITCH_SHOULDER, SLOT_SWITCH_SHOULDER, "INPUT_SWITCH_SHOULDER"),
    (HASH_DIVE, SLOT_DIVE, "INPUT_DIVE"),
    (HASH_VEH_CAR_AIM, SLOT_VEHICLE_AIM, "INPUT_VEH_CAR_AIM"),
];

/// Boat aim shares `SLOT_VEHICLE_AIM` with car aim.
const EXTRA_VEHICLE_AIM_HASH: u32 = HASH_VEH_BOAT_AIM;

/// PC-only controls with no console mapping: created via `MAPPING_CTOR` and kept
/// active alongside `INPUT_JUMP`.
const CREATED_TARGETS: [(u32, usize, &str); 2] = [
    (HASH_NEXT_WEAPON, SLOT_WHEEL_NEXT_FOOT, "INPUT_NEXT_WEAPON"),
    (HASH_PREV_WEAPON, SLOT_WHEEL_PREV_FOOT, "INPUT_PREV_WEAPON"),
];

/// Jenkins one-at-a-time hash (ASCII-lowercased).
pub const fn joaat(name: &str) -> u32 {
    let bytes = name.as_bytes();
    let mut h: u32 = 0;
    let mut i = 0;
    while i < bytes.len() {
        let mut b = bytes[i];
        if b >= b'A' && b <= b'Z' {
            b += 32;
        }
        h = h.wrapping_add(b as u32);
        h = h.wrapping_add(h << 10);
        h ^= h >> 6;
        i += 1;
    }
    h = h.wrapping_add(h << 3);
    h ^= h >> 11;
    h.wrapping_add(h << 15)
}

const fn button_src(slot: usize) -> u32 {
    BUTTON_SRC_BASE + slot as u32
}

const fn combo_src(slot: usize) -> u32 {
    COMBO_SRC_BASE + slot as u32
}

fn is_stick(src: u32) -> bool {
    matches!(src, LEFT_X | LEFT_Y | RIGHT_X | RIGHT_Y)
}

fn ptr_ok(at: u64) -> bool {
    at >= 0x1_0000 && (at >> 47) == 0 && (at & 3) == 0
}

fn slot_for_hash(hash: u32) -> Option<usize> {
    if hash == EXTRA_VEHICLE_AIM_HASH {
        return Some(SLOT_VEHICLE_AIM);
    }
    PATCH_TARGETS
        .iter()
        .find(|&&(h, _, _)| h == hash)
        .map(|&(_, slot, _)| slot)
}

fn label_for_hash(hash: u32) -> &'static str {
    if hash == EXTRA_VEHICLE_AIM_HASH {
        return "INPUT_VEH_BOAT_AIM";
    }
    PATCH_TARGETS
        .iter()
        .find(|&&(h, _, _)| h == hash)
        .map_or("INPUT_?", |&(_, _, lbl)| lbl)
}

// ---------------------------------------------------------------------------
// Scroll-wheel pulse timer (100 ms press + 60 ms release gap)
// ---------------------------------------------------------------------------

const WHEEL_DELTA: i32 = 120;
const WHEEL_HOLD_MS: u64 = 100;
const WHEEL_GAP_MS: u64 = 60;
const WHEEL_QUEUE_MAX: usize = 8;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum WheelDir {
    Up,
    Down,
}

#[derive(Default)]
struct WheelPulse {
    rest: i32,
    queue: VecDeque<WheelDir>,
    active: Option<(WheelDir, u64)>,
    free_at: u64,
}

impl WheelPulse {
    fn scroll(&mut self, delta: i32) {
        if delta == 0 {
            return;
        }
        // Reversing scroll direction drops fractional remainder and opposite-direction backlog.
        if self.rest != 0 && (delta < 0) != (self.rest < 0) {
            self.rest = 0;
        }
        let dir = if delta > 0 { WheelDir::Up } else { WheelDir::Down };
        if self.queue.front().is_some_and(|&queued| queued != dir) {
            self.queue.clear();
        }
        self.rest = self.rest.saturating_add(delta);
        let notches = (self.rest / WHEEL_DELTA).unsigned_abs() as usize;
        self.rest %= WHEEL_DELTA;
        for _ in 0..notches {
            if self.queue.len() < WHEEL_QUEUE_MAX {
                self.queue.push_back(dir);
            }
        }
    }

    fn clear(&mut self) {
        self.rest = 0;
        self.queue.clear();
        self.active = None;
        self.free_at = 0;
    }

    fn poll(&mut self, now_ms: u64) -> Option<WheelDir> {
        if let Some((dir, until)) = self.active {
            if now_ms < until {
                return Some(dir);
            }
            self.active = None;
            self.free_at = until + WHEEL_GAP_MS;
        }
        if now_ms >= self.free_at
            && let Some(dir) = self.queue.pop_front()
        {
            self.active = Some((dir, now_ms + WHEEL_HOLD_MS));
            return Some(dir);
        }
        None
    }
}

fn wheel_pulse() -> std::sync::MutexGuard<'static, WheelPulse> {
    static PULSE: OnceLock<Mutex<WheelPulse>> = OnceLock::new();
    PULSE
        .get_or_init(Default::default)
        .lock()
        .unwrap_or_else(|e| e.into_inner())
}

fn now_ms() -> u64 {
    static START: OnceLock<Instant> = OnceLock::new();
    START.get_or_init(Instant::now).elapsed().as_millis() as u64
}

/// Records an in-world `WM_MOUSEWHEEL` delta for native weapon / Weapon Wheel cycling.
pub(crate) fn note_wheel(delta: i32) {
    if BASE.load(Ordering::Acquire) == 0 || delta == 0 {
        return;
    }
    if mnk::native_action_settings().is_some_and(|cfg| cfg.enabled && cfg.wheel_weapon_switch) {
        wheel_pulse().scroll(delta);
    }
}

/// Clears any pending native wheel pulses (called on UI transition, F10 open, or focus loss).
pub(crate) fn clear_wheel() {
    if BASE.load(Ordering::Acquire) != 0 {
        wheel_pulse().clear();
    }
}

// ---------------------------------------------------------------------------
// Runtime state
// ---------------------------------------------------------------------------

static BASE: AtomicUsize = AtomicUsize::new(0);
static KBM_SUBSCRIBED: AtomicBool = AtomicBool::new(false);
static MINIGAME_RIGHT_STICK_ACTIVE: AtomicBool = AtomicBool::new(false);
static FRAME_COUNT: AtomicU64 = AtomicU64::new(0);
static FORCE_RESCAN: AtomicBool = AtomicBool::new(false);
static SLOT_USES_BUTTON: [AtomicBool; SLOT_COUNT] = [const { AtomicBool::new(false) }; SLOT_COUNT];
static SLOT_USES_COMBO: [AtomicBool; SLOT_COUNT] = [const { AtomicBool::new(false) }; SLOT_COUNT];
static SLOT_BTN_STATE: [AtomicU32; SLOT_COUNT] = [const { AtomicU32::new(0) }; SLOT_COUNT];
static SLOT_COMBO_STATE: [AtomicU32; SLOT_COUNT] = [const { AtomicU32::new(0) }; SLOT_COUNT];

/// Created PC-only mapping entry `(control_hash, slot, mapping_ptr)`.
struct CreatedMap {
    hash: u32,
    slot: usize,
    mapping: u64,
    label: &'static str,
}

/// Mutable state owned exclusively by the `input_update` thread (guarded by `Mutex`
/// for Rust soundness, never contended in practice).
#[derive(Default)]
struct EngineState {
    /// Cached control indices populated once controls exist.
    controls_len: usize,
    minigame_ctls: Vec<u16>,
    camera_look_ctls: Vec<u16>,
    jump_ctl: Option<u16>,
    /// Mapping address -> our patched `new_set` pointer, so each mapping is patched once
    /// and a recycled heap address with a fresh game set is safely detected and re-patched.
    patched: HashMap<u64, u64>,
    /// Actions we've already logged once on first patch.
    logged_hashes: Vec<u32>,
    /// Active `RIGHT_X`/`RIGHT_Y` control hashes already logged once this run (diagnostic).
    seen_right_stick_hashes: Vec<u32>,
    /// Created PC-only mappings (`INPUT_NEXT_WEAPON`, `INPUT_PREV_WEAPON`).
    created: Vec<CreatedMap>,
    /// Whether all KBM source records (`0x1020..`, `0x2200..`) have been pre-registered.
    sources_registered: bool,
}

fn engine_state() -> std::sync::MutexGuard<'static, EngineState> {
    static STATE: OnceLock<Mutex<EngineState>> = OnceLock::new();
    STATE
        .get_or_init(Default::default)
        .lock()
        .unwrap_or_else(|e| e.into_inner())
}

/// True while the game has any tracked lockpick / hotwire / fishing / rotate
/// right-stick minigame mapping actively running (`+0x41 == 1`).
pub(crate) fn minigame_right_stick_active() -> bool {
    MINIGAME_RIGHT_STICK_ACTIVE.load(Ordering::Acquire)
}

/// Installs the surgical native-action and active-context hook when `mnk` is active
/// and the loaded image matches retail build `1.0.2.1` (`b99f876b`). Call before the
/// title starts running.
pub fn install_for(blake3_hex: &str, base: usize) {
    let Some(cfg) = mnk::native_action_settings() else {
        return;
    };
    if !blake3_hex.eq_ignore_ascii_case(BUILD) {
        tracing::info!("native actions: off (no hooks for this build)");
        return;
    }
    // SAFETY: mapped image of `BUILD` before any title thread runs.
    let checks: &[(&str, usize, &[u8])] = &[
        ("INPUT_UPDATE", INPUT_UPDATE, &INPUT_UPDATE_PROLOGUE),
        ("SUBSCRIBE", SUBSCRIBE, &SUBSCRIBE_PROLOGUE),
        ("LOCK_FN", LOCK_FN, &LOCK_FN_PROLOGUE),
        ("UNLOCK_FN", UNLOCK_FN, &UNLOCK_FN_PROLOGUE),
        ("GAME_ALLOC", GAME_ALLOC, &GAME_ALLOC_PROLOGUE),
        ("MAP_FIND_INSERT", MAP_FIND_INSERT, &MAP_FIND_INSERT_PROLOGUE),
        ("LIST_APPEND", LIST_APPEND, &LIST_APPEND_PROLOGUE),
        ("MAPPING_CTOR", MAPPING_CTOR, &MAPPING_CTOR_PROLOGUE),
        ("MAPPING_SET_ACTIVE", MAPPING_SET_ACTIVE, &MAPPING_SET_ACTIVE_PROLOGUE),
        ("KBM_SET_SOURCE", KBM_SET_SOURCE, &KBM_SET_SOURCE_PROLOGUE),
    ];
    for &(name, rva, expected) in checks {
        let actual = unsafe { std::slice::from_raw_parts((base + rva) as *const u8, expected.len()) };
        if actual != expected {
            tracing::warn!(
                func = name,
                rva = format_args!("{rva:#x}"),
                "native actions: prologue mismatch; not installed"
            );
            return;
        }
    }
    BASE.store(base, Ordering::Release);
    // SAFETY: prologue verified above; `INPUT_UPDATE` runs on the title's input-update thread.
    match unsafe { callhook::hook_entry(base + INPUT_UPDATE, &INPUT_UPDATE_PROLOGUE, input_update) } {
        Ok(()) => {
            tracing::info!(
                native_actions = cfg.enabled,
                wheel_weapon_switch = cfg.wheel_weapon_switch,
                "native actions: hooked input update (instant minigame context + surgical PC actions)"
            );
        }
        Err(e) => {
            BASE.store(0, Ordering::Release);
            tracing::warn!(error = %e, "native actions: failed to hook input update; off");
        }
    }
}

// ---------------------------------------------------------------------------
// Input-update hook (runs on the game's own input-update thread)
// ---------------------------------------------------------------------------

unsafe extern "C" fn input_update(_regs: *mut Regs) {
    let base = BASE.load(Ordering::Acquire);
    if base == 0 {
        return;
    }
    let _ = std::panic::catch_unwind(|| {
        let cfg = mnk::native_action_settings().unwrap_or_default();
        let frame = FRAME_COUNT.fetch_add(1, Ordering::Relaxed);

        if cfg.enabled {
            // SAFETY: verified RVAs for this build on the title's input-update thread.
            unsafe { subscribe_keyboard(base) };
        }

        let subscribed = KBM_SUBSCRIBED.load(Ordering::Acquire);
        let due_scan = FORCE_RESCAN.swap(false, Ordering::AcqRel) || frame % SCAN_CADENCE == 0;

        // Read-only control-table dump (`LARP_DUMP_CONTROLS=1`): snapshot under the lock,
        // format & write after it is released.
        let mut dump_snap: Option<(&'static str, dump::Snapshot)> = None;

        // SAFETY: acquires the control system's own lock around control/source-map reads & patches.
        unsafe {
            let lock: extern "win64" fn(usize) = std::mem::transmute(base + LOCK_FN);
            let unlock: extern "win64" fn(usize) = std::mem::transmute(base + UNLOCK_FN);
            lock(base + SYSTEM_LOCK);
            let mut st = engine_state();
            update_control_indices(base as u64, &mut st);
            if dump::enabled()
                && let Some(reason) = dump::due(frame, st.controls_len > 0, our_window_in_front())
            {
                dump_snap = Some((reason, dump::take(base as u64)));
            }
            let (mg, matched_ctl) =
                scan_minigame_active(base as u64, &st.minigame_ctls, &st.camera_look_ctls);
            if due_scan {
                log_new_right_stick_controls(base as u64, &mut st.seen_right_stick_hashes);
            }
            let was_mg = MINIGAME_RIGHT_STICK_ACTIVE.swap(mg, Ordering::Release);
            if mg != was_mg {
                let matched_hash = matched_ctl.and_then(|ctl| {
                    controls_header(base as u64).and_then(|(count, cptr)| {
                        (usize::from(ctl) < count).then(|| control_hash(cptr, usize::from(ctl)))
                    })
                });
                tracing::info!(
                    active = mg,
                    control_hash = format_args!("{:#010x}", matched_hash.unwrap_or(0)),
                    "native actions: right-stick minigame context switched"
                );
            }
            if cfg.enabled && subscribed {
                if due_scan {
                    bind_actions(base, &mut st);
                }
                sync_created_mappings(base, &st);
            }
            drop(st);
            unlock(base + SYSTEM_LOCK);
        }

        if let Some((reason, snap)) = dump_snap {
            dump::write(&snap, reason, frame, subscribed);
        }

        if subscribed {
            // SAFETY: verified `KBM_SET_SOURCE` & `KBM_DEVICE` on input-update thread.
            unsafe { feed_slots(base, cfg) };
        }
    });
}

/// Subscribes the game's control system to KBM device index `0` once a pad (`1..0x20`)
/// is present in one of the 8 subscription slots.
unsafe fn subscribe_keyboard(base: usize) {
    let slots: [u8; 8] = std::array::from_fn(|n| unsafe {
        ((base + SUB_SLOTS + n * 0x30 + 0x28) as *const u8).read_volatile()
    });
    let pad = slots.iter().any(|s| (1..0x20).contains(s));
    if pad && slots.contains(&0) {
        if !KBM_SUBSCRIBED.swap(true, Ordering::AcqRel) {
            FORCE_RESCAN.store(true, Ordering::Release);
            tracing::info!(slots = ?slots, "native actions: KBM device subscribed to control system");
        }
        return;
    }
    if KBM_SUBSCRIBED.swap(false, Ordering::AcqRel) {
        reset_slot_states();
        tracing::info!(slots = ?slots, "native actions: KBM subscription reset by game; re-subscribing");
    }
    if !pad {
        return;
    }
    // SAFETY: verified `SUBSCRIBE` prologue; idempotent in the engine.
    let sub: extern "win64" fn(u8) = unsafe { std::mem::transmute(base + SUBSCRIBE) };
    sub(0);
}

fn reset_slot_states() {
    for s in &SLOT_BTN_STATE {
        s.store(0, Ordering::Relaxed);
    }
    for s in &SLOT_COMBO_STATE {
        s.store(0, Ordering::Relaxed);
    }
}

// ---------------------------------------------------------------------------
// Read-only control-index cache & instant minigame context reader
// ---------------------------------------------------------------------------

/// Reads `(count, ptr)` of the title's controls array (`CONTROLS_COUNT`).
unsafe fn controls_header(base: u64) -> Option<(usize, u64)> {
    let hdr = (base as usize + CONTROLS_COUNT) as *const u8;
    let count = unsafe { hdr.cast::<u32>().read_unaligned() } as usize;
    let cptr = unsafe { hdr.add(4).cast::<u64>().read_unaligned() };
    if count == 0 || count >= 100_000 || !ptr_ok(cptr) {
        return None;
    }
    Some((count, cptr))
}

unsafe fn control_hash(cptr: u64, idx: usize) -> u32 {
    unsafe { ((cptr + (idx * CONTROL_SIZE) as u64 + 0x128) as *const u32).read_unaligned() }
}

unsafe fn control_enabled(cptr: u64, count: usize, ctl: u16) -> bool {
    if cptr == 0 || usize::from(ctl) >= count {
        return true;
    }
    let flags = unsafe {
        ((cptr + (usize::from(ctl) * CONTROL_SIZE) as u64 + CONTROL_FLAGS_OFFSET) as *const u8)
            .read()
    };
    (flags & CONTROL_ENABLED_BIT) != 0
}

/// Refreshes the cached minigame right-stick and `INPUT_JUMP` control indices
/// whenever the controls array length changes (normally runs once at startup).
unsafe fn update_control_indices(base: u64, st: &mut EngineState) {
    let Some((count, cptr)) = (unsafe { controls_header(base) }) else {
        return;
    };
    if st.controls_len == count {
        return;
    }
    st.controls_len = count;
    st.minigame_ctls.clear();
    st.camera_look_ctls.clear();
    st.jump_ctl = None;
    for i in 0..count {
        let h = unsafe { control_hash(cptr, i) };
        if h == HASH_JUMP {
            st.jump_ctl = u16::try_from(i).ok();
        }
        if MINIGAME_RIGHT_STICK_HASHES.contains(&h)
            && let Ok(idx) = u16::try_from(i)
        {
            st.minigame_ctls.push(idx);
        }
        if CAMERA_LOOK_RIGHT_STICK_HASHES.contains(&h)
            && let Ok(idx) = u16::try_from(i)
        {
            st.camera_look_ctls.push(idx);
        }
    }
}

/// Read-only check: returns `(true, Some(ctl))` when either:
/// 1. Any active mapping (`+0x41 == 1`) under `RIGHT_X` (`0x3012`) or `RIGHT_Y` (`0x3013`)
///    belongs to `minigame_ctls`, OR
/// 2. At least one right-stick mapping is active while NO normal camera/look/frontend
///    mapping (`camera_look_ctls`) is active — catching single-right-stick minigames
///    (e.g. car door slimjim/lockpick) even when their `INPUT_*` name is unknown.
///
/// Split into a pure slice/pointer helper [`scan_minigame_active_in_map`] so unit tests
/// can validate the exact source-map and mapping offsets against a synthetic arena.
unsafe fn scan_minigame_active(
    base: u64,
    minigame_ctls: &[u16],
    camera_look_ctls: &[u16],
) -> (bool, Option<u16>) {
    if minigame_ctls.is_empty() && camera_look_ctls.is_empty() {
        return (false, None);
    }
    let (controls_count, controls_ptr) = unsafe { controls_header(base) }.unwrap_or((0, 0));
    let hdr = (base as usize + SOURCES_CAP) as *const u8;
    let groups = (unsafe { hdr.cast::<u32>().read_unaligned() } & 0x0fff_ffff) as usize;
    let gptr = unsafe { hdr.add(8).cast::<u64>().read_unaligned() };
    unsafe {
        scan_minigame_active_in_map(
            groups,
            gptr,
            controls_count,
            controls_ptr,
            minigame_ctls,
            camera_look_ctls,
        )
    }
}

unsafe fn scan_minigame_active_in_map(
    groups: usize,
    gptr: u64,
    controls_count: usize,
    controls_ptr: u64,
    minigame_ctls: &[u16],
    camera_look_ctls: &[u16],
) -> (bool, Option<u16>) {
    if groups == 0 || groups >= 4096 || !ptr_ok(gptr) || (minigame_ctls.is_empty() && camera_look_ctls.is_empty()) {
        return (false, None);
    }
    let mut any_camera_look = false;
    let mut first_active_non_camera: Option<u16> = None;
    for g in 0..groups {
        let blk = gptr + (g * 0x790) as u64;
        for j in 0..16u64 {
            let ctrl = unsafe { ((blk + j) as *const u8).read() };
            if ctrl >= 0x80 {
                continue;
            }
            let rec = blk + 0x10 + j * 0x78;
            let key = unsafe { (rec as *const u32).read_unaligned() };
            if key != RIGHT_X && key != RIGHT_Y {
                continue;
            }
            for (cnt_off, ptr_off) in [(0x0cu64, 0x10u64), (0x1cu64, 0x20u64)] {
                let n = unsafe { ((rec + cnt_off) as *const u32).read_unaligned() } as usize;
                let p = unsafe { ((rec + ptr_off) as *const u64).read_unaligned() };
                if n == 0 || n > 256 || !ptr_ok(p) {
                    continue;
                }
                for q in 0..n {
                    let m = unsafe { ((p + (q * 8) as u64) as *const u64).read_unaligned() };
                    if !ptr_ok(m) {
                        continue;
                    }
                    let ctl = unsafe { ((m + 0x18) as *const u16).read_unaligned() };
                    let active = unsafe { ((m + 0x41) as *const u8).read() };
                    if active != 1 {
                        continue;
                    }
                    if !unsafe { control_enabled(controls_ptr, controls_count, ctl) } {
                        continue;
                    }
                    if minigame_ctls.contains(&ctl) {
                        return (true, Some(ctl));
                    }
                    if camera_look_ctls.contains(&ctl) {
                        any_camera_look = true;
                    } else if first_active_non_camera.is_none() {
                        first_active_non_camera = Some(ctl);
                    }
                }
            }
        }
    }
    if !camera_look_ctls.is_empty() && !any_camera_look && first_active_non_camera.is_some() {
        return (true, first_active_non_camera);
    }
    (false, None)
}

/// Logs each distinct active (`+0x41 == 1`) control hash bound to `RIGHT_X`/`RIGHT_Y`
/// once per session so any new minigame right-stick control is immediately identifiable
/// in `launcher.log`.
unsafe fn log_new_right_stick_controls(base: u64, seen: &mut Vec<u32>) {
    if seen.len() >= 64 {
        return;
    }
    let Some((count, cptr)) = (unsafe { controls_header(base) }) else {
        return;
    };
    let hdr = (base as usize + SOURCES_CAP) as *const u8;
    let groups = (unsafe { hdr.cast::<u32>().read_unaligned() } & 0x0fff_ffff) as usize;
    let gptr = unsafe { hdr.add(8).cast::<u64>().read_unaligned() };
    if groups == 0 || groups >= 4096 || !ptr_ok(gptr) {
        return;
    }
    for g in 0..groups {
        let blk = gptr + (g * 0x790) as u64;
        for j in 0..16u64 {
            let ctrl = unsafe { ((blk + j) as *const u8).read() };
            if ctrl >= 0x80 {
                continue;
            }
            let rec = blk + 0x10 + j * 0x78;
            let key = unsafe { (rec as *const u32).read_unaligned() };
            if key != RIGHT_X && key != RIGHT_Y {
                continue;
            }
            for (cnt_off, ptr_off) in [(0x0cu64, 0x10u64), (0x1cu64, 0x20u64)] {
                let n = unsafe { ((rec + cnt_off) as *const u32).read_unaligned() } as usize;
                let p = unsafe { ((rec + ptr_off) as *const u64).read_unaligned() };
                if n == 0 || n > 256 || !ptr_ok(p) {
                    continue;
                }
                for q in 0..n {
                    let m = unsafe { ((p + (q * 8) as u64) as *const u64).read_unaligned() };
                    if !ptr_ok(m) {
                        continue;
                    }
                    let active = unsafe { ((m + 0x41) as *const u8).read() };
                    if active != 1 {
                        continue;
                    }
                    let ctl = usize::from(unsafe { ((m + 0x18) as *const u16).read_unaligned() });
                    if ctl >= count {
                        continue;
                    }
                    let h = unsafe { control_hash(cptr, ctl) };
                    if !seen.contains(&h) {
                        seen.push(h);
                        tracing::debug!(
                            axis = if key == RIGHT_X { "RIGHT_X" } else { "RIGHT_Y" },
                            ctl,
                            hash = format_args!("{h:#010x}"),
                            "native actions: observed active right-stick control"
                        );
                        if seen.len() >= 64 {
                            return;
                        }
                    }
                }
            }
        }
    }
}

// ---------------------------------------------------------------------------
// Surgical mapping patcher & PC-only created mappings (held under SYSTEM_LOCK)
// ---------------------------------------------------------------------------

unsafe fn record_value(
    find_insert: extern "win64" fn(usize, *mut u8, *const u32) -> usize,
    base: usize,
    key: u32,
) -> Option<u64> {
    let mut out = [0u8; 0x40];
    find_insert(base + SOURCES_CAP, out.as_mut_ptr(), &key);
    let gbase = u64::from_le_bytes(out[0..8].try_into().ok()?);
    let idx = u64::from(u32::from_le_bytes(out[0xc..0x10].try_into().ok()?));
    if !ptr_ok(gbase) {
        return None;
    }
    let val = gbase + (idx >> 4) * 0x790 + (idx & 0xf) * 0x78 + 0x18;
    if !ptr_ok(val - 8) {
        return None;
    }
    let stored = unsafe { ((val - 8) as *const u32).read_unaligned() };
    (stored == key).then_some(val)
}

unsafe fn list_has(list: u64, m: u64) -> bool {
    if !ptr_ok(list) {
        return true; // unreadable: never append
    }
    let n = unsafe { ((list + 4) as *const u32).read_unaligned() } as usize;
    let p = unsafe { ((list + 8) as *const u64).read_unaligned() };
    if n == 0 {
        return false;
    }
    if n > 4096 || !ptr_ok(p) {
        return true;
    }
    for q in 0..n {
        if unsafe { ((p + (q * 8) as u64) as *const u64).read_unaligned() } == m {
            return true;
        }
    }
    false
}

/// Collects candidate mapping pointers from target controls' own lists AND from
/// active pad-source records (`0x3000..=0x3013`), plus `INPUT_JUMP` mappings.
unsafe fn collect_target_mappings(base: u64, count: usize, cptr: u64, jump_ctl: Option<u16>) -> Vec<u64> {
    let mut out: Vec<u64> = Vec::with_capacity(64);
    let mut push_unique = |m: u64| {
        if ptr_ok(m) && !out.contains(&m) {
            out.push(m);
        }
    };

    // 1. Direct control lists for our ~10 target controls + INPUT_JUMP.
    for i in 0..count {
        let h = unsafe { control_hash(cptr, i) };
        if slot_for_hash(h).is_none() && h != HASH_JUMP {
            continue;
        }
        let obj = cptr + (i * CONTROL_SIZE) as u64;
        let n = unsafe { ((obj + 4) as *const u32).read_unaligned() } as usize;
        let mptr = unsafe { ((obj + 8) as *const u64).read_unaligned() };
        if n == 0 || n > 16 || !ptr_ok(mptr) {
            continue;
        }
        for k in 0..n {
            push_unique(unsafe { ((mptr + (k * 8) as u64) as *const u64).read_unaligned() });
        }
    }

    // 2. Context mappings listed under pad sources (0x3000..=0x3013).
    let hdr = (base as usize + SOURCES_CAP) as *const u8;
    let groups = (unsafe { hdr.cast::<u32>().read_unaligned() } & 0x0fff_ffff) as usize;
    let gptr = unsafe { hdr.add(8).cast::<u64>().read_unaligned() };
    if groups > 0 && groups < 4096 && ptr_ok(gptr) {
        for g in 0..groups {
            let blk = gptr + (g * 0x790) as u64;
            for j in 0..16u64 {
                let ctrl = unsafe { ((blk + j) as *const u8).read() };
                if ctrl >= 0x80 {
                    continue;
                }
                let rec = blk + 0x10 + j * 0x78;
                let key = unsafe { (rec as *const u32).read_unaligned() };
                if !(0x3000..=0x3013).contains(&key) {
                    continue;
                }
                for (cnt_off, ptr_off) in [(0x0cu64, 0x10u64), (0x1cu64, 0x20u64)] {
                    let n = unsafe { ((rec + cnt_off) as *const u32).read_unaligned() } as usize;
                    let p = unsafe { ((rec + ptr_off) as *const u64).read_unaligned() };
                    if n == 0 || n > 256 || !ptr_ok(p) {
                        continue;
                    }
                    for q in 0..n {
                        let m = unsafe { ((p + (q * 8) as u64) as *const u64).read_unaligned() };
                        if !ptr_ok(m) {
                            continue;
                        }
                        let ctl = unsafe { ((m + 0x18) as *const u16).read_unaligned() };
                        let idx = usize::from(ctl);
                        if idx >= count {
                            continue;
                        }
                        if jump_ctl == Some(ctl) || slot_for_hash(unsafe { control_hash(cptr, idx) }).is_some() {
                            push_unique(m);
                        }
                    }
                }
            }
        }
    }
    out
}

/// Mirrors an already-active mapping `m` (`+0x41 == 1`) onto `new_src`'s record list A/B
/// wherever `m` is currently listed under any of its original pad sources (`0x3000..=0x3013`).
unsafe fn mirror_active_listing(
    find_insert: extern "win64" fn(usize, *mut u8, *const u32) -> usize,
    append: extern "win64" fn(usize, usize, usize),
    base: usize,
    m: u64,
    orig_entries: &[(u32, u32, u32)],
    new_src: u32,
) {
    let Some(kval) = (unsafe { record_value(find_insert, base, new_src) }) else {
        return;
    };
    for &(pad_src, _, _) in orig_entries {
        if !(0x3000..=0x3013).contains(&pad_src) {
            continue;
        }
        let Some(pval) = (unsafe { record_value(find_insert, base, pad_src) }) else {
            continue;
        };
        for which in 0..2u64 {
            let p_list = pval + which * 0x10;
            let k_list = kval + which * 0x10;
            if unsafe { list_has(p_list, m) && !list_has(k_list, m) } {
                append(kval as usize, k_list as usize, m as usize);
            }
        }
    }
}

/// Patches existing mappings for our surgical PC actions and creates mappings for the
/// two PC-only weapon-cycle controls (`INPUT_NEXT_WEAPON` / `INPUT_PREV_WEAPON`).
unsafe fn bind_actions(base: usize, st: &mut EngineState) {
    let alloc: extern "win64" fn(usize, usize) -> usize = unsafe { std::mem::transmute(base + GAME_ALLOC) };
    let find_insert: extern "win64" fn(usize, *mut u8, *const u32) -> usize =
        unsafe { std::mem::transmute(base + MAP_FIND_INSERT) };
    let append: extern "win64" fn(usize, usize, usize) = unsafe { std::mem::transmute(base + LIST_APPEND) };

    // Pre-register every KBM source record BEFORE patching or walking any mapping so
    // the engine's source map never reallocates mid-walk.
    if !st.sources_registered {
        for slot in 0..SLOT_COUNT {
            for key in [button_src(slot), combo_src(slot)] {
                let mut out = [0u8; 0x40];
                find_insert(base + SOURCES_CAP, out.as_mut_ptr(), &key);
            }
        }
        st.sources_registered = true;
    }

    let Some((count, cptr)) = (unsafe { controls_header(base as u64) }) else {
        return;
    };
    let cands = unsafe { collect_target_mappings(base as u64, count, cptr, st.jump_ctl) };

    // 1. Patch existing mappings for our dedicated PC actions.
    let mut newly_patched = 0u32;
    for &m in &cands {
        let ctl = usize::from(unsafe { ((m + 0x18) as *const u16).read_unaligned() });
        if ctl >= count {
            continue;
        }
        let hash = unsafe { control_hash(cptr, ctl) };
        let Some(slot) = slot_for_hash(hash) else {
            continue;
        };
        let cur_set = unsafe { ((m + 0x10) as *const u64).read_unaligned() };
        if !ptr_ok(cur_set) {
            continue;
        }
        if st.patched.get(&m) == Some(&cur_set) {
            continue;
        }

        let cap = unsafe { (cur_set as *const u32).read_unaligned() } as usize;
        let cnt = unsafe { ((cur_set + 4) as *const u32).read_unaligned() } as usize;
        let eptr = unsafe { ((cur_set + 8) as *const u64).read_unaligned() };
        if cnt == 0 || cnt > 32 || cap < cnt || !ptr_ok(eptr) {
            continue;
        }
        let mut entries: Vec<(u32, u32, u32)> = Vec::with_capacity(cnt);
        for j in 0..cnt {
            let at = eptr + (j * 12) as u64;
            let a = unsafe { (at as *const u32).read_unaligned() };
            let b = unsafe { ((at + 4) as *const u32).read_unaligned() };
            let c = unsafe { ((at + 8) as *const u32).read_unaligned() };
            entries.push((a, b, c));
        }

        let vt = unsafe { (m as *const u64).read_unaligned() }.wrapping_sub(base as u64);
        let active = unsafe { ((m + 0x41) as *const u8).read() } == 1;

        match vt {
            CLASS_PLAIN => {
                let bsrc = button_src(slot);
                if entries.iter().any(|e| e.0 == bsrc || e.1 == bsrc) {
                    st.patched.insert(m, cur_set);
                    SLOT_USES_BUTTON[slot].store(true, Ordering::Release);
                    continue;
                }
                let st_cnt = unsafe { ((m + 0x4c) as *const u32).read_unaligned() } as usize;
                let st_ptr = unsafe { ((m + 0x50) as *const u64).read_unaligned() };
                let rs_cnt = unsafe { ((m + 0x2c) as *const u32).read_unaligned() } as usize;
                let owner = unsafe { ((m + 0x08) as *const u64).read_unaligned() };
                if st_cnt != cnt || st_cnt > 32 || rs_cnt != cnt || !ptr_ok(st_ptr) || !ptr_ok(owner) {
                    continue;
                }
                let fresh = u64::from(unsafe { ((owner + 0x10) as *const u32).read_unaligned() });
                let total = cnt + 1;
                let pad_mode = entries
                    .iter()
                    .find(|e| e.0 >= 0x3000 && !is_stick(e.0))
                    .map_or(0, |e| e.2);

                let states = alloc(8, total * 8);
                let new_set = alloc(8, 0x10 + total * 12);
                if states == 0 || new_set == 0 {
                    continue;
                }
                // SAFETY: fresh game-heap allocations; written under SYSTEM_LOCK on the
                // input-update thread. State array updated with Release fence before set ptr
                // so entry count never exceeds state array length. Result array (+0x28) is
                // intentionally left untouched (no leak, no broken button state).
                unsafe {
                    std::ptr::copy_nonoverlapping(st_ptr as *const u8, states as *mut u8, st_cnt * 8);
                    ((states + st_cnt * 8) as *mut u64).write_unaligned(fresh);

                    let hdr = new_set as *mut u32;
                    hdr.write_unaligned(total as u32);
                    hdr.add(1).write_unaligned(total as u32);
                    ((new_set + 8) as *mut u64).write_unaligned((new_set + 0x10) as u64);
                    let ents = new_set + 0x10;
                    std::ptr::copy_nonoverlapping(eptr as *const u8, ents as *mut u8, cnt * 12);
                    let extra = (ents + cnt * 12) as *mut u32;
                    extra.write_unaligned(bsrc);
                    extra.add(1).write_unaligned(NO_SOURCE);
                    extra.add(2).write_unaligned(pad_mode);

                    std::sync::atomic::fence(Ordering::Release);
                    ((m + 0x50) as *mut u64).write_volatile(states as u64);
                    ((m + 0x48) as *mut u32).write_volatile(total as u32);
                    ((m + 0x4c) as *mut u32).write_volatile(total as u32);
                    std::sync::atomic::fence(Ordering::Release);
                    ((m + 0x10) as *mut u64).write_volatile(new_set as u64);
                }
                if active {
                    unsafe { mirror_active_listing(find_insert, append, base, m, &entries, bsrc) };
                }
                SLOT_USES_BUTTON[slot].store(true, Ordering::Release);
                st.patched.insert(m, new_set as u64);
                newly_patched += 1;
                if !st.logged_hashes.contains(&hash) {
                    st.logged_hashes.push(hash);
                    tracing::info!(
                        action = label_for_hash(hash),
                        source = format_args!("{bsrc:#x}"),
                        kind = "plain",
                        active,
                        "native actions: bound action"
                    );
                }
            }
            CLASS_STEPS | CLASS_THRESHOLD => {
                let csrc = combo_src(slot);
                if entries.iter().any(|e| e.1 == csrc) {
                    st.patched.insert(m, cur_set);
                    SLOT_USES_COMBO[slot].store(true, Ordering::Release);
                    continue;
                }
                let mut changed = false;
                let mut new_entries = entries.clone();
                for entry in &mut new_entries {
                    if entry.1 == NO_SOURCE && entry.0 >= 0x3000 && !is_stick(entry.0) {
                        entry.1 = csrc;
                        changed = true;
                    }
                }
                if !changed {
                    continue;
                }
                let new_set = alloc(8, 0x10 + cnt * 12);
                if new_set == 0 {
                    continue;
                }
                // SAFETY: same entry count so mapping's internal stage/threshold arrays stay valid.
                unsafe {
                    let hdr = new_set as *mut u32;
                    hdr.write_unaligned(cnt as u32);
                    hdr.add(1).write_unaligned(cnt as u32);
                    ((new_set + 8) as *mut u64).write_unaligned((new_set + 0x10) as u64);
                    for (j, &(a, b, c)) in new_entries.iter().enumerate() {
                        let at = (new_set + 0x10 + j * 12) as *mut u32;
                        at.write_unaligned(a);
                        at.add(1).write_unaligned(b);
                        at.add(2).write_unaligned(c);
                    }
                    std::sync::atomic::fence(Ordering::Release);
                    ((m + 0x10) as *mut u64).write_volatile(new_set as u64);
                }
                if active {
                    unsafe { mirror_active_listing(find_insert, append, base, m, &entries, csrc) };
                }
                SLOT_USES_COMBO[slot].store(true, Ordering::Release);
                st.patched.insert(m, new_set as u64);
                newly_patched += 1;
                if !st.logged_hashes.contains(&hash) {
                    st.logged_hashes.push(hash);
                    tracing::info!(
                        action = label_for_hash(hash),
                        source = format_args!("{csrc:#x}"),
                        kind = if vt == CLASS_STEPS { "steps" } else { "threshold" },
                        active,
                        "native actions: bound action"
                    );
                }
            }
            _ => {}
        }
    }

    // 2. Create mappings once for PC-only controls (`INPUT_NEXT_WEAPON` / `INPUT_PREV_WEAPON`)
    //    anchored to `INPUT_JUMP`'s context.
    if st.created.len() < CREATED_TARGETS.len()
        && let Some(jump_ctl) = st.jump_ctl
    {
        let mut anchor: Option<(u64, u8)> = None;
        for &m in &cands {
            let ctl = unsafe { ((m + 0x18) as *const u16).read_unaligned() };
            if ctl != jump_ctl {
                continue;
            }
            let owner = unsafe { ((m + 0x08) as *const u64).read_unaligned() };
            let stamp = unsafe { ((m + 0x1a) as *const u8).read() };
            let active = unsafe { ((m + 0x41) as *const u8).read() } == 1;
            if ptr_ok(owner) && (anchor.is_none() || active) {
                anchor = Some((owner, stamp));
                if active {
                    break;
                }
            }
        }
        if let Some((ctx, stamp)) = anchor {
            let ctor: extern "win64" fn(usize, usize, *const u8) -> usize =
                unsafe { std::mem::transmute(base + MAPPING_CTOR) };
            for &(hash, slot, label) in &CREATED_TARGETS {
                if st.created.iter().any(|c| c.hash == hash) {
                    continue;
                }
                let Some(ctl) = (0..count).find(|&i| unsafe { control_hash(cptr, i) } == hash) else {
                    continue;
                };
                // Only create when the console build left the control without mappings.
                let existing = unsafe { ((cptr + (ctl * CONTROL_SIZE) as u64 + 4) as *const u32).read_unaligned() };
                if existing != 0 {
                    continue;
                }
                let src = button_src(slot);
                let set = alloc(8, 0x10 + 12);
                if set == 0 {
                    continue;
                }
                unsafe {
                    let h = set as *mut u32;
                    h.write_unaligned(1);
                    h.add(1).write_unaligned(1);
                    ((set + 8) as *mut u64).write_unaligned((set + 0x10) as u64);
                    let e = (set + 0x10) as *mut u32;
                    e.write_unaligned(src);
                    e.add(1).write_unaligned(NO_SOURCE);
                    e.add(2).write_unaligned(0);
                }
                let id = [ctl as u8, (ctl >> 8) as u8, stamp, 0];
                let m = ctor(ctx as usize, set, id.as_ptr()) as u64;
                if ptr_ok(m) {
                    SLOT_USES_BUTTON[slot].store(true, Ordering::Release);
                    st.created.push(CreatedMap {
                        hash,
                        slot,
                        mapping: m,
                        label,
                    });
                    tracing::info!(
                        action = label,
                        ctl = format_args!("{ctl:#x}"),
                        source = format_args!("{src:#x}"),
                        mapping = format_args!("{m:#x}"),
                        "native actions: created PC-only mapping anchored to INPUT_JUMP"
                    );
                }
            }
        }
    }

    if newly_patched > 0 {
        tracing::debug!(newly_patched, total = st.patched.len(), "native actions: mapping scan updated");
    }
}

/// Keeps created PC-only mappings (`INPUT_NEXT_WEAPON` / `INPUT_PREV_WEAPON`) active
/// whenever `INPUT_JUMP` is active, and listed under their button source while active.
unsafe fn sync_created_mappings(base: usize, st: &EngineState) {
    if st.created.is_empty() {
        return;
    }
    let Some(jump_ctl) = st.jump_ctl else {
        return;
    };
    let Some((count, cptr)) = (unsafe { controls_header(base as u64) }) else {
        return;
    };
    let jump_idx = usize::from(jump_ctl);
    if jump_idx >= count {
        return;
    }

    // Check INPUT_JUMP's own mapping list first (fast path); if none there is active,
    // also inspect active pad-source records in case an active context mapping lives only there.
    let mut jump_active = false;
    let obj = cptr + (jump_idx * CONTROL_SIZE) as u64;
    let n = unsafe { ((obj + 4) as *const u32).read_unaligned() } as usize;
    let mptr = unsafe { ((obj + 8) as *const u64).read_unaligned() };
    if n > 0 && n <= 16 && ptr_ok(mptr) {
        for k in 0..n {
            let m = unsafe { ((mptr + (k * 8) as u64) as *const u64).read_unaligned() };
            if ptr_ok(m) && unsafe { ((m + 0x41) as *const u8).read() } == 1 {
                jump_active = true;
                break;
            }
        }
    }
    if !jump_active {
        let hdr = (base + SOURCES_CAP) as *const u8;
        let groups = (unsafe { hdr.cast::<u32>().read_unaligned() } & 0x0fff_ffff) as usize;
        let gptr = unsafe { hdr.add(8).cast::<u64>().read_unaligned() };
        if groups > 0 && groups < 4096 && ptr_ok(gptr) {
            'outer: for g in 0..groups {
                let blk = gptr + (g * 0x790) as u64;
                for j in 0..16u64 {
                    if unsafe { ((blk + j) as *const u8).read() } >= 0x80 {
                        continue;
                    }
                    let rec = blk + 0x10 + j * 0x78;
                    let key = unsafe { (rec as *const u32).read_unaligned() };
                    if !(0x3000..=0x3013).contains(&key) {
                        continue;
                    }
                    for (cnt_off, ptr_off) in [(0x0cu64, 0x10u64), (0x1cu64, 0x20u64)] {
                        let ln = unsafe { ((rec + cnt_off) as *const u32).read_unaligned() } as usize;
                        let lp = unsafe { ((rec + ptr_off) as *const u64).read_unaligned() };
                        if ln == 0 || ln > 256 || !ptr_ok(lp) {
                            continue;
                        }
                        for q in 0..ln {
                            let m = unsafe { ((lp + (q * 8) as u64) as *const u64).read_unaligned() };
                            if ptr_ok(m)
                                && unsafe { ((m + 0x18) as *const u16).read_unaligned() } == jump_ctl
                                && unsafe { ((m + 0x41) as *const u8).read() } == 1
                            {
                                jump_active = true;
                                break 'outer;
                            }
                        }
                    }
                }
            }
        }
    }

    let set_active: extern "win64" fn(usize, u8) = unsafe { std::mem::transmute(base + MAPPING_SET_ACTIVE) };
    let find_insert: extern "win64" fn(usize, *mut u8, *const u32) -> usize =
        unsafe { std::mem::transmute(base + MAP_FIND_INSERT) };
    let append: extern "win64" fn(usize, usize, usize) = unsafe { std::mem::transmute(base + LIST_APPEND) };

    for cm in &st.created {
        if !ptr_ok(cm.mapping) {
            continue;
        }
        let active = unsafe { ((cm.mapping + 0x41) as *const u8).read() } == 1;
        if active != jump_active {
            set_active(cm.mapping as usize, u8::from(jump_active));
            tracing::trace!(action = cm.label, active = jump_active, "native actions: synced created mapping");
        }
        if jump_active {
            let src = button_src(cm.slot);
            if let Some(val) = unsafe { record_value(find_insert, base, src) }
                && unsafe { !list_has(val, cm.mapping) }
            {
                append(val as usize, val as usize, cm.mapping as usize);
            }
        }
    }
}

// ---------------------------------------------------------------------------
// Per-frame source feeder (sends KBM events ONLY on state changes)
// ---------------------------------------------------------------------------

fn our_window_in_front() -> bool {
    // SAFETY: plain Win32 queries.
    unsafe {
        let hwnd = GetForegroundWindow();
        if hwnd.is_null() {
            return false;
        }
        let mut pid = 0u32;
        GetWindowThreadProcessId(hwnd, &mut pid);
        pid == GetCurrentProcessId()
    }
}

fn vk_down(vk: u8) -> bool {
    match vk {
        0 => false,
        1..=6 => mnk::mouse_button_held(vk),
        // Generic Shift / Ctrl / Alt match either left or right side.
        0x10 => unsafe { GetAsyncKeyState(0xA0) < 0 || GetAsyncKeyState(0xA1) < 0 },
        0x11 => unsafe { GetAsyncKeyState(0xA2) < 0 || GetAsyncKeyState(0xA3) < 0 },
        0x12 => unsafe { GetAsyncKeyState(0xA4) < 0 || GetAsyncKeyState(0xA5) < 0 },
        _ => unsafe { GetAsyncKeyState(i32::from(vk)) < 0 },
    }
}

unsafe fn feed_slots(base: usize, cfg: mnk::NativeActionSettings) {
    let in_world = cfg.enabled
        && our_window_in_front()
        && !mnk::menu_open()
        && crate::mouselook::ui_mode() == UiMode::None;
    let unlocked = mnk::user_unlocked();
    let radial = in_world && crate::mouselook::radial_wheel_active();
    let cinematic = in_world && crate::vehicle::is_cinematic_camera_active();

    let wheel_dir = if in_world && cfg.wheel_weapon_switch && !unlocked {
        wheel_pulse().poll(now_ms())
    } else {
        wheel_pulse().clear();
        None
    };
    if larp_tracy::ON {
        static LAST_WHEEL: Mutex<Option<WheelDir>> = Mutex::new(None);
        let mut last = LAST_WHEEL.lock().unwrap_or_else(|e| e.into_inner());
        if *last != wheel_dir {
            if let Some(dir) = wheel_dir {
                larp_tracy::message!("input: weapon wheel {:?} (radial={radial})", dir);
            }
            *last = wheel_dir;
        }
    }

    let vehicle_aim_allowed = in_world
        && !unlocked
        && !radial
        && !cinematic
        && !mnk::force_on_foot_mode()
        && crate::vehicle::keyboard_driving();

    let desired: [bool; SLOT_COUNT] = [
        wheel_dir == Some(WheelDir::Down) && !radial, // SLOT_WHEEL_NEXT_FOOT
        wheel_dir == Some(WheelDir::Up) && !radial,   // SLOT_WHEEL_PREV_FOOT
        wheel_dir == Some(WheelDir::Down) && radial,  // SLOT_WHEEL_NEXT_HUD
        wheel_dir == Some(WheelDir::Up) && radial,    // SLOT_WHEEL_PREV_HUD
        in_world && vk_down(cfg.headlights),          // SLOT_HEADLIGHTS
        in_world && vk_down(cfg.quick_throw),         // SLOT_QUICK_THROW
        in_world && vk_down(cfg.switch_shoulder),     // SLOT_SWITCH_SHOULDER
        in_world && vk_down(cfg.dive),                // SLOT_DIVE
        vehicle_aim_allowed && vk_down(cfg.vehicle_aim), // SLOT_VEHICLE_AIM
    ];

    // SAFETY: verified `KBM_SET_SOURCE` prologue and `KBM_DEVICE` address.
    let set: extern "win64" fn(usize, *mut f32, u32, *const u32, f32) =
        unsafe { std::mem::transmute(base + KBM_SET_SOURCE) };

    for (slot, &down) in desired.iter().enumerate() {
        let value = if down { 1.0f32 } else { 0.0f32 };

        if SLOT_USES_BUTTON[slot].load(Ordering::Acquire) {
            let mut state = f32::from_bits(SLOT_BTN_STATE[slot].load(Ordering::Relaxed));
            if state != value {
                let flags: u32 = if down { 7 } else { 0xb };
                set(base + KBM_DEVICE, &mut state, button_src(slot), &flags, value);
                SLOT_BTN_STATE[slot].store(value.to_bits(), Ordering::Relaxed);
            }
        }
        if SLOT_USES_COMBO[slot].load(Ordering::Acquire) {
            let mut state = f32::from_bits(SLOT_COMBO_STATE[slot].load(Ordering::Relaxed));
            if state != value {
                let flags: u32 = 3;
                set(base + KBM_DEVICE, &mut state, combo_src(slot), &flags, value);
                SLOT_COMBO_STATE[slot].store(value.to_bits(), Ordering::Relaxed);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn joaat_matches_known_controls() {
        assert_eq!(joaat("INPUT_NEXT_WEAPON"), HASH_NEXT_WEAPON);
        assert_eq!(joaat("INPUT_PREV_WEAPON"), HASH_PREV_WEAPON);
        assert_eq!(joaat("INPUT_JUMP"), HASH_JUMP);
        assert_eq!(joaat("INPUT_HUD_QUICK_SELECT_NEXT_ITEM"), HASH_HUD_QUICK_SELECT_NEXT_ITEM);
        assert_eq!(joaat("INPUT_HUD_QUICK_SELECT_PREV_ITEM"), HASH_HUD_QUICK_SELECT_PREV_ITEM);
        assert_eq!(joaat("INPUT_VEH_HEADLIGHT_NEXT"), HASH_VEH_HEADLIGHT_NEXT);
        assert_eq!(joaat("INPUT_QUICK_THROW_AIM"), HASH_QUICK_THROW_AIM);
        assert_eq!(joaat("INPUT_DETONATE"), HASH_DETONATE);
        assert_eq!(joaat("INPUT_SCOPED_DETONATE"), HASH_SCOPED_DETONATE);
        assert_eq!(joaat("INPUT_SWITCH_SHOULDER"), HASH_SWITCH_SHOULDER);
        assert_eq!(joaat("INPUT_DIVE"), HASH_DIVE);
        assert_eq!(joaat("INPUT_VEH_CAR_AIM"), HASH_VEH_CAR_AIM);
        assert_eq!(joaat("INPUT_VEH_BOAT_AIM"), HASH_VEH_BOAT_AIM);
        assert!(MINIGAME_RIGHT_STICK_HASHES.contains(&0xbd20_44f6)); // INPUT_LOCKPICK_RIGHT_LR
        assert!(MINIGAME_RIGHT_STICK_HASHES.contains(&0x1aaa_e62a)); // INPUT_LOCKPICK_RIGHT_UD
        assert!(MINIGAME_RIGHT_STICK_HASHES.contains(&0x4fd4_e558)); // INPUT_MINIGAME_FISHING_RIGHT_AXIS_X
        assert!(MINIGAME_RIGHT_STICK_HASHES.contains(&0x95f2_f193)); // INPUT_MINIGAME_FISHING_RIGHT_AXIS_Y
        assert!(MINIGAME_RIGHT_STICK_HASHES.contains(&0x39ce_21f8)); // INPUT_MINIGAME_ROTATE_RIGHT_STICK_X
        assert!(MINIGAME_RIGHT_STICK_HASHES.contains(&0x4b91_c57f)); // INPUT_MINIGAME_ROTATE_RIGHT_STICK_Y
        // Case-insensitive parity.
        assert_eq!(joaat("input_next_weapon"), joaat("INPUT_NEXT_WEAPON"));
    }

    #[test]
    fn wheel_pulse_holds_100ms_with_60ms_gap() {
        let mut p = WheelPulse::default();
        // Two downward notches queued.
        p.scroll(-240);
        assert_eq!(p.poll(1000), Some(WheelDir::Down));
        assert_eq!(p.poll(1050), Some(WheelDir::Down));
        assert_eq!(p.poll(1099), Some(WheelDir::Down));
        // Released at 1100 ms; stays in 60 ms gap until 1160 ms.
        assert_eq!(p.poll(1100), None);
        assert_eq!(p.poll(1159), None);
        // Second notch starts at 1160 ms and holds for 100 ms.
        assert_eq!(p.poll(1160), Some(WheelDir::Down));
        assert_eq!(p.poll(1259), Some(WheelDir::Down));
        assert_eq!(p.poll(1260), None);

        // Direction reversal clears opposite-direction backlog.
        p.scroll(-360);
        p.scroll(120);
        assert_eq!(p.poll(1400), Some(WheelDir::Up));
        assert_eq!(p.poll(1600), None);
    }

    #[test]
    fn active_context_reader_detects_lockpick_mapping() {
        #[repr(C, align(8))]
        struct FakeMapping {
            bytes: [u8; 0x60],
        }
        #[repr(C, align(8))]
        struct FakeGroup {
            bytes: [u8; 0x790],
        }

        let mut mapping = FakeMapping { bytes: [0; 0x60] };
        let lockpick_ctl: u16 = 0x003d;
        mapping.bytes[0x18..0x1a].copy_from_slice(&lockpick_ctl.to_le_bytes());
        mapping.bytes[0x41] = 0; // initially inactive

        let list_entries: [u64; 1] = [std::ptr::addr_of!(mapping) as u64];

        let mut group = FakeGroup { bytes: [0xff; 0x790] };
        // Slot 2 occupied (< 0x80) with key = RIGHT_X (0x3012), list A pointing at `list_entries`.
        group.bytes[2] = 0x01;
        let rec_off = 0x10 + 2 * 0x78;
        group.bytes[rec_off..rec_off + 4].copy_from_slice(&RIGHT_X.to_le_bytes());
        group.bytes[rec_off + 0x0c..rec_off + 0x10].copy_from_slice(&1u32.to_le_bytes());
        group.bytes[rec_off + 0x10..rec_off + 0x18]
            .copy_from_slice(&(list_entries.as_ptr() as u64).to_le_bytes());
        group.bytes[rec_off + 0x1c..rec_off + 0x20].copy_from_slice(&0u32.to_le_bytes());

        let gptr = std::ptr::addr_of!(group) as u64;
        let minigame_ctls = [lockpick_ctl, 0x01a5];
        let camera_ctls = [0x0007u16];

        // Inactive mapping -> false.
        assert!(!unsafe { scan_minigame_active_in_map(1, gptr, 0, 0, &minigame_ctls, &camera_ctls) }.0);

        // Activate known minigame mapping (+0x41 = 1) -> detected immediately.
        mapping.bytes[0x41] = 1;
        assert_eq!(
            unsafe { scan_minigame_active_in_map(1, gptr, 0, 0, &minigame_ctls, &camera_ctls) },
            (true, Some(lockpick_ctl))
        );

        // Normal camera look control active -> false (normal gameplay).
        let camera_ctl: u16 = 0x0007;
        mapping.bytes[0x18..0x1a].copy_from_slice(&camera_ctl.to_le_bytes());
        assert!(!unsafe { scan_minigame_active_in_map(1, gptr, 0, 0, &minigame_ctls, &camera_ctls) }.0);

        // Unknown single-stick minigame active while camera look is inactive -> detected!
        let single_stick_ctl: u16 = 0x02bb;
        mapping.bytes[0x18..0x1a].copy_from_slice(&single_stick_ctl.to_le_bytes());
        assert_eq!(
            unsafe { scan_minigame_active_in_map(1, gptr, 0, 0, &minigame_ctls, &camera_ctls) },
            (true, Some(single_stick_ctl))
        );

        // Camera look mapping stays active (+0x41 == 1), but script disables it via
        // `DISABLE_CONTROL_ACTION` (clearing bit 1 of `[control + 0x158]`) while a
        // script right-stick control remains enabled -> detected immediately!
        #[derive(Clone)]
        #[repr(C, align(8))]
        struct FakeControl {
            bytes: [u8; CONTROL_SIZE],
        }
        let mut controls = vec![FakeControl { bytes: [0; CONTROL_SIZE] }; 16];
        let cam_ctl: u16 = 3;
        let script_rs_ctl: u16 = 5;
        controls[usize::from(cam_ctl)].bytes[CONTROL_FLAGS_OFFSET as usize] = CONTROL_ENABLED_BIT;
        controls[usize::from(script_rs_ctl)].bytes[CONTROL_FLAGS_OFFSET as usize] = CONTROL_ENABLED_BIT;

        let mut cam_map = FakeMapping { bytes: [0; 0x60] };
        cam_map.bytes[0x18..0x1a].copy_from_slice(&cam_ctl.to_le_bytes());
        cam_map.bytes[0x41] = 1;
        let mut script_map = FakeMapping { bytes: [0; 0x60] };
        script_map.bytes[0x18..0x1a].copy_from_slice(&script_rs_ctl.to_le_bytes());
        script_map.bytes[0x41] = 1;

        let both_entries: [u64; 2] = [
            std::ptr::addr_of!(cam_map) as u64,
            std::ptr::addr_of!(script_map) as u64,
        ];
        group.bytes[rec_off + 0x0c..rec_off + 0x10].copy_from_slice(&2u32.to_le_bytes());
        group.bytes[rec_off + 0x10..rec_off + 0x18]
            .copy_from_slice(&(both_entries.as_ptr() as u64).to_le_bytes());

        let cptr = controls.as_ptr() as u64;
        // Both enabled -> normal camera look (not minigame).
        assert!(
            !unsafe {
                scan_minigame_active_in_map(1, gptr, controls.len(), cptr, &minigame_ctls, &[cam_ctl])
            }
            .0
        );
        // Script disables camera look (`[control + 0x158] &= ~2`) -> minigame activates immediately!
        controls[usize::from(cam_ctl)].bytes[CONTROL_FLAGS_OFFSET as usize] = 0;
        assert_eq!(
            unsafe {
                scan_minigame_active_in_map(1, gptr, controls.len(), cptr, &minigame_ctls, &[cam_ctl])
            },
            (true, Some(script_rs_ctl))
        );
    }
}
