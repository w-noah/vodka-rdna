//! Mouse and keyboard as a pad, from `bindings.ini` (`LARP_MNK_BINDINGS`,
//! the file's path; unset or a file that does not read: off). Ported from
//! Darner's `mnk.rs` (v2026.12.04.01): keys and mouse buttons press the
//! pad's buttons, triggers and left stick as the file binds them; the
//! mouse's motion is the right stick (the cursor kept at the window's
//! centre and hidden while the game window has the focus); each wheel notch
//! is a short press of `WheelUp` or `WheelDown`.
//!
//! Keys are read from the keyboard state the poll already has, so the F10
//! menu, which takes the keys while open, takes these too; the mouse's look
//! rests while it is open.

use std::collections::VecDeque;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU8, AtomicU32, AtomicU64, Ordering::Acquire, Ordering::Relaxed, Ordering::Release};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock};
use std::time::{Duration, Instant};

use windows_sys::Win32::Foundation::{HWND, POINT, RECT};
use windows_sys::Win32::UI::Input::KeyboardAndMouse::GetAsyncKeyState;
use windows_sys::Win32::UI::WindowsAndMessaging as wm;

use super::menumouse::UiMode;
use super::{
    A, B, DOWN, KeyState, LEFT, LEFT_SHOULDER, LEFT_STICK, MENU, PadState, RIGHT, RIGHT_SHOULDER, RIGHT_STICK, UP,
    VIEW, X, Y,
};
use crate::vehicle::{AutoCenterMode, Seat};

/// The settings menu (F10) takes the input: the mouse rests and the cursor
/// is left free. Set by the poll (`menu_input`).
pub(super) static MENU_OPEN: AtomicBool = AtomicBool::new(false);
/// `F5` toggles Force On-Foot Mode live (disables vehicle/aircraft overrides).
static FORCE_ON_FOOT_MODE: AtomicBool = AtomicBool::new(false);
/// `F6` toggles manual cursor unlock so the player can free the mouse anytime.
static USER_UNLOCKED: AtomicBool = AtomicBool::new(false);
/// True while `F10 -> Controls` is listening for the next key or Mouse1..Mouse5 click.
static REBIND_CAPTURING: AtomicBool = AtomicBool::new(false);
/// Captures a Mouse1..Mouse5 click (VK 1, 2, 4, 5, 6) during `REBIND_CAPTURING`.
static REBIND_MOUSE_VK: AtomicU8 = AtomicU8::new(0);
/// Monotonic revision incremented on every live edit to `bindings.ini`.
static CONFIG_REV: AtomicU64 = AtomicU64::new(1);

pub(crate) fn set_capturing_rebind(on: bool) {
    REBIND_CAPTURING.store(on, Release);
    REBIND_MOUSE_VK.store(0, Relaxed);
}

pub(crate) fn take_rebind_mouse_vk() -> Option<u8> {
    match REBIND_MOUSE_VK.swap(0, Acquire) {
        0 => None,
        vk => Some(vk),
    }
}

/// Whether `vk` names a mouse button (`Mouse1`..`Mouse5` are the virtual
/// keys 1, 2, 4, 5 and 6).
fn is_mouse_button(vk: u8) -> bool {
    matches!(vk, 1..=6)
}

/// The mouse buttons the window's message loop has seen down, a bit per
/// virtual key: a press the 8 ms poll races with is still seen, and a
/// release is the real button-up.
static LATCHED: AtomicU32 = AtomicU32::new(0);

fn latched(vk: u8) -> bool {
    LATCHED.load(Relaxed) & (1 << vk) != 0
}

/// Forgets every button: the focus is gone, so no button-up is coming.
pub(crate) fn forget_buttons() {
    LATCHED.store(0, Relaxed);
}

/// A mouse message from the window's loop. Returns whether it was a button's.
pub(crate) fn note_button(message: u32, wparam: usize) -> bool {
    let (vk, held) = match message {
        wm::WM_LBUTTONDOWN => (1u8, true),
        wm::WM_LBUTTONUP => (1u8, false),
        wm::WM_RBUTTONDOWN => (2, true),
        wm::WM_RBUTTONUP => (2, false),
        wm::WM_MBUTTONDOWN => (4, true),
        wm::WM_MBUTTONUP => (4, false),
        // The high word of `wparam`: XBUTTON1 is Mouse4, XBUTTON2 Mouse5.
        wm::WM_XBUTTONDOWN | wm::WM_XBUTTONUP => {
            let which = ((wparam >> 16) & 0xffff) as u16;
            (if which == 2 { 6 } else { 5 }, message == wm::WM_XBUTTONDOWN)
        }
        _ => return false,
    };
    if held {
        LATCHED.fetch_or(1 << vk, Relaxed);
    } else {
        LATCHED.fetch_and(!(1 << vk), Relaxed);
    }
    true
}

const BUTTONS: &[(&str, u32)] = &[
    ("A", A),
    ("B", B),
    ("X", X),
    ("Y", Y),
    ("LB", LEFT_SHOULDER),
    ("RB", RIGHT_SHOULDER),
    ("LS", LEFT_STICK),
    ("RS", RIGHT_STICK),
    ("Menu", MENU),
    ("View", VIEW),
    ("DpadUp", UP),
    ("DpadDown", DOWN),
    ("DpadLeft", LEFT),
    ("DpadRight", RIGHT),
];
/// The triggers, the left stick's four ways and the right stick's (look,
/// beside the mouse).
const AXES: [&str; 10] =
    ["LT", "RT", "MoveLeft", "MoveRight", "MoveDown", "MoveUp", "LookLeft", "LookRight", "LookDown", "LookUp"];

/// The wheel as two pseudo virtual keys (0x0E and 0x0F are unassigned).
const WHEEL_UP: u8 = 0x0E;
const WHEEL_DOWN: u8 = 0x0F;
/// One notch, as `WM_MOUSEWHEEL` counts.
const WHEEL_DELTA: i32 = 120;
/// A notch presses its key this long, then lets go this long.
const WHEEL_PULSE_MS: u64 = 70;
const WHEEL_GAP_MS: u64 = 40;
/// Notches waiting, at most.
const WHEEL_QUEUE_MAX: usize = 16;

/// Wheel deltas as presses: each whole notch one short press, one after
/// another.
#[derive(Default)]
struct Wheel {
    /// Delta short of a whole notch.
    rest: i32,
    queue: VecDeque<u8>,
    /// The key being pressed, and until when (ms).
    now: Option<(u8, u64)>,
    /// No new press before this (ms).
    free_at: u64,
}

impl Wheel {
    /// A delta (positive: up); a turn the other way drops what was left.
    fn scroll(&mut self, delta: i32) {
        if delta != 0 && self.rest != 0 && (delta < 0) != (self.rest < 0) {
            self.rest = 0;
        }
        self.rest = self.rest.saturating_add(delta);
        let key = if self.rest > 0 { WHEEL_UP } else { WHEEL_DOWN };
        let n = (self.rest / WHEEL_DELTA).unsigned_abs() as usize;
        self.rest %= WHEEL_DELTA;
        for _ in 0..n {
            if self.queue.len() < WHEEL_QUEUE_MAX {
                self.queue.push_back(key);
            }
        }
    }

    /// The pseudo key pressed at `ms`, if any.
    fn poll(&mut self, ms: u64) -> Option<u8> {
        if let Some((key, until)) = self.now {
            if ms < until {
                return Some(key);
            }
            self.now = None;
            self.free_at = until + WHEEL_GAP_MS;
        }
        if ms >= self.free_at
            && let Some(key) = self.queue.pop_front()
        {
            self.now = Some((key, ms + WHEEL_PULSE_MS));
            return Some(key);
        }
        None
    }
}

fn wheel() -> MutexGuard<'static, Wheel> {
    static WHEEL: OnceLock<Mutex<Wheel>> = OnceLock::new();
    WHEEL.get_or_init(Default::default).lock().unwrap_or_else(|e| e.into_inner())
}

/// A `WM_MOUSEWHEEL` delta from the window procedure: counted while mouse
/// and keyboard is on, the window has the focus and F10 is closed.
pub(crate) fn wheel_scroll(hwnd: HWND, delta: i32) {
    if enabled() && !MENU_OPEN.load(Relaxed) && unsafe { wm::GetForegroundWindow() } == hwnd {
        wheel().scroll(delta);
        crate::native_actions::note_wheel(delta);
    }
}

/// True while mouse button `vk` (`1..=6`) is held in-world (combining `WM_*BUTTONDOWN`
/// latching with live `GetAsyncKeyState` while respecting `SWALLOWED` and UI focus).
pub(crate) fn mouse_button_held(vk: u8) -> bool {
    if !is_mouse_button(vk) || MENU_OPEN.load(Relaxed) || crate::mouselook::ui_mode() != UiMode::None {
        return false;
    }
    if SWALLOWED.load(Relaxed) & (1 << vk) != 0 {
        return false;
    }
    // SAFETY: plain Win32 query.
    latched(vk) || unsafe { GetAsyncKeyState(i32::from(vk)) } < 0
}

pub(crate) fn force_on_foot_mode() -> bool {
    FORCE_ON_FOOT_MODE.load(Relaxed)
}

pub(crate) fn user_unlocked() -> bool {
    USER_UNLOCKED.load(Relaxed)
}

pub(crate) fn menu_open() -> bool {
    MENU_OPEN.load(Relaxed)
}

/// The native look's settings (`crate::mouselook`): `NativeAim` (1, or 0
/// for the right stick only), `AimSensitivity` (radians per mouse count,
/// unset: 0.0015), `InvertY` (0 or 1) and `MenuMouse` (1, or 0 for the
/// pad's way on menus and the map).
#[derive(Clone, Copy, Debug)]
pub(crate) struct AimSettings {
    pub native: bool,
    pub sensitivity: Option<f32>,
    pub invert_y: bool,
    pub menus: bool,
}

impl Default for AimSettings {
    fn default() -> Self {
        Self { native: true, sensitivity: None, invert_y: false, menus: true }
    }
}

/// On-screen button prompt style (`Prompts` in `bindings.ini`, read at startup).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum PromptMode {
    /// Keyboard key caps while `bindings.ini` is active, stock Xbox icons otherwise.
    #[default]
    Auto,
    /// Force PC keyboard & mouse key caps matching `bindings.ini`.
    Keys,
    /// Keep stock Xbox icons.
    Xbox,
    /// PlayStation DualSense / DualShock symbols.
    PlayStation,
}

impl PromptMode {
    pub(crate) const ALL: [Self; 4] = [Self::Auto, Self::Keys, Self::Xbox, Self::PlayStation];

    pub const fn as_str(self) -> &'static str {
        match self {
            Self::Auto => "auto",
            Self::Keys => "keys",
            Self::Xbox => "xbox",
            Self::PlayStation => "playstation",
        }
    }

    fn parse(s: &str) -> Option<Self> {
        Some(match s.trim().to_ascii_lowercase().as_str() {
            "auto" => Self::Auto,
            "keys" | "keycaps" | "keyboard" | "kb" => Self::Keys,
            "xbox" => Self::Xbox,
            "playstation" | "ps" | "dualsense" => Self::PlayStation,
            _ => return None,
        })
    }
}

/// Vehicle controls settings (`crate::vehicle`), from `bindings.ini`:
/// `KeyboardDriving` (default 1) and `VehicleAutoCenter` (`auto` / `off` / `on`, default `auto`).
#[derive(Clone, Copy, Debug)]
pub(crate) struct VehicleSettings {
    pub keyboard_driving: bool,
    pub auto_center: AutoCenterMode,
}

impl Default for VehicleSettings {
    fn default() -> Self {
        Self { keyboard_driving: true, auto_center: AutoCenterMode::Auto }
    }
}

/// Surgical native RAGE action bridge settings (`crate::native_actions`), from `bindings.ini`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct NativeActionSettings {
    pub enabled: bool,
    pub wheel_weapon_switch: bool,
    pub headlights: u8,
    pub quick_throw: u8,
    pub switch_shoulder: u8,
    pub dive: u8,
    pub vehicle_aim: u8,
}

impl Default for NativeActionSettings {
    fn default() -> Self {
        Self {
            enabled: true,
            wheel_weapon_switch: true,
            headlights: b'H',
            quick_throw: b'G',
            switch_shoulder: b'X',
            dive: 0x11, // Ctrl
            vehicle_aim: 2, // Mouse2
        }
    }
}

/// Metadata for each live-rebindable control shown in `F10 -> Controls`.
#[derive(Clone, Copy)]
pub(crate) struct ControlMeta {
    pub key: &'static str,
    pub aliases: &'static [&'static str],
    pub label: &'static str,
    pub about: &'static str,
    pub default_text: &'static str,
}

pub(crate) const CONTROLS: &[ControlMeta] = &[
    ControlMeta { key: "MoveUp", aliases: &[], label: "Move / Gas (LS Up)", about: "Move forward on foot, accelerate in vehicles when KeyboardDriving=1.", default_text: "W" },
    ControlMeta { key: "MoveDown", aliases: &[], label: "Back / Brake (LS Down)", about: "Move backward on foot, brake/reverse in vehicles when KeyboardDriving=1.", default_text: "S" },
    ControlMeta { key: "MoveLeft", aliases: &[], label: "Strafe / Steer Left", about: "Left stick left.", default_text: "A" },
    ControlMeta { key: "MoveRight", aliases: &[], label: "Strafe / Steer Right", about: "Left stick right.", default_text: "D" },
    ControlMeta { key: "Sprint", aliases: &[], label: "Auto-Sprint (Optional)", about: "Optional dedicated sprint key while moving (uses SprintMode: tap/holda/click/hold). Default none since A = Shift sprints on GTA V (Classic).", default_text: "none" },
    ControlMeta { key: "RT", aliases: &[], label: "Shoot / Right Trigger", about: "Right trigger (shoot on foot, throttle up in aircraft).", default_text: "Mouse1" },
    ControlMeta { key: "LT", aliases: &[], label: "Aim / Left Trigger", about: "Left trigger (aim on foot, throttle down in aircraft).", default_text: "Mouse2" },
    ControlMeta { key: "A", aliases: &[], label: "Sprint / Confirm (A)", about: "Xbox A button: sprint/run on GTA V (Classic), confirm in menus (Shift + Enter by default).", default_text: "Shift, Enter" },
    ControlMeta { key: "B", aliases: &[], label: "Reload / Cancel (B)", about: "Xbox B button: reload on GTA V (Classic), cancel/back in menus (R + Backspace by default).", default_text: "R, Backspace" },
    ControlMeta { key: "X", aliases: &[], label: "Jump / Melee (X)", about: "Xbox X button: jump/climb on GTA V (Classic), boat jump, Auto Drive, drive-by weapon switch (Space + X by default).", default_text: "Space, X" },
    ControlMeta { key: "Y", aliases: &[], label: "Enter / Exit Vehicle (Y)", about: "Xbox Y button.", default_text: "F" },
    ControlMeta { key: "LB", aliases: &[], label: "Weapon Wheel / Loadout (LB)", about: "Xbox Left Bumper.", default_text: "Tab" },
    ControlMeta { key: "RB", aliases: &[], label: "Cover / Car Fire (RB)", about: "Xbox Right Bumper.", default_text: "Q, Mouse5" },
    ControlMeta { key: "LS", aliases: &[], label: "Crouch / Horn (LS)", about: "Xbox Left Stick click (crouch on foot on GTA V / Classic, horn in vehicles, gear in aircraft; default Ctrl).", default_text: "Ctrl" },
    ControlMeta { key: "RS", aliases: &[], label: "Look Behind (RS)", about: "Xbox Right Stick click.", default_text: "C, Mouse3" },
    ControlMeta { key: "Focus", aliases: &[], label: "Focus / Special (LS+RS)", about: "1-button LS + RS press simultaneously.", default_text: "CapsLock, Mouse4" },
    ControlMeta { key: "Menu", aliases: &[], label: "Pause / Menu (Start)", about: "Open pause menu.", default_text: "Esc" },
    ControlMeta { key: "View", aliases: &[], label: "Camera / Map (View)", about: "Cycle camera distance or open map (V + M by default).", default_text: "V, M" },
    ControlMeta { key: "DpadUp", aliases: &[], label: "D-Pad Up (Phone)", about: "D-Pad Up / Cellphone.", default_text: "Up" },
    ControlMeta { key: "DpadDown", aliases: &[], label: "D-Pad Down", about: "D-Pad Down / Quick Navigation.", default_text: "Down" },
    ControlMeta { key: "DpadLeft", aliases: &[], label: "D-Pad Left", about: "D-Pad Left / Vehicle Menu.", default_text: "Left" },
    ControlMeta { key: "DpadRight", aliases: &[], label: "D-Pad Right / Interact", about: "D-Pad Right / Context Interact / Partner Menu.", default_text: "E, Right" },
    ControlMeta { key: "Handbrake", aliases: &[], label: "Driving Handbrake (A)", about: "Land-vehicle handbrake when KeyboardDriving=1 (boats keep Space as jump).", default_text: "Space" },
    ControlMeta { key: "AircraftYawLeft", aliases: &["aircraft_yaw_left", "YawLeft"], label: "Aircraft Yaw Left (X)", about: "Yaw left in aircraft when KeyboardDriving=1 (Space fires RB when Q is yaw).", default_text: "Q" },
    ControlMeta { key: "AircraftYawRight", aliases: &["aircraft_yaw_right", "YawRight"], label: "Aircraft Yaw Right (B)", about: "Yaw right in aircraft when KeyboardDriving=1 (default E; Delete disables).", default_text: "E" },
    ControlMeta { key: "Headlights", aliases: &["headlights"], label: "Vehicle Headlights (Native)", about: "Native PC headlights toggle in cars without ducking (requires NativeActions=1).", default_text: "H" },
    ControlMeta { key: "QuickThrow", aliases: &["quick_throw"], label: "Quick Throw / Detonate", about: "Native PC quick-throw while aiming and detonate explosives (requires NativeActions=1).", default_text: "G" },
    ControlMeta { key: "SwitchShoulder", aliases: &["switch_shoulder"], label: "Switch Shoulder (Aiming)", about: "Native PC camera shoulder swap while aiming on foot without jumping (requires NativeActions=1).", default_text: "X" },
    ControlMeta { key: "Dive", aliases: &["dive"], label: "Swim Dive (Native)", about: "Native PC underwater dive key while swimming (requires NativeActions=1).", default_text: "Ctrl" },
    ControlMeta { key: "VehicleAim", aliases: &["vehicle_aim"], label: "Vehicle Drive-By Aim", about: "Native PC car/boat drive-by aim without braking or opening Weapon Wheel (requires NativeActions=1).", default_text: "Mouse2" },
    ControlMeta { key: "RightStickMouse", aliases: &["right_stick_mouse"], label: "Mouse -> Right Stick", about: "Hold under NativeAim=1 for a steady 360-degree Right Stick with mouse (hotwiring/lockpicking/fishing).", default_text: "Alt" },
    ControlMeta { key: "LookUp", aliases: &[], label: "Right Stick Up (Minigame)", about: "Keyboard Right Stick up fallback (hotwiring/lockpicking; yields W/S back to Left Stick in vehicles).", default_text: "I" },
    ControlMeta { key: "LookDown", aliases: &[], label: "Right Stick Down (Minigame)", about: "Keyboard Right Stick down fallback (hotwiring/lockpicking).", default_text: "K" },
    ControlMeta { key: "LookLeft", aliases: &[], label: "Right Stick Left (Minigame)", about: "Keyboard Right Stick left fallback (hotwiring/lockpicking).", default_text: "J" },
    ControlMeta { key: "LookRight", aliases: &[], label: "Right Stick Right (Minigame)", about: "Keyboard Right Stick right fallback (hotwiring/lockpicking).", default_text: "L" },
];

const DEFAULT_BINDINGS_INI: &str = "\
# Edit while the game is closed, or live via F10 -> Controls.
# Default: GTA V style (Classic controller scheme: A = Sprint, X = Jump, LS = Crouch, B = Reload).
# Live hotkeys: F5 = on-foot mode, F6 = cursor lock, F8 = auto-center, [/] = AimSensitivity
Sensitivity = 0.135
NativeAim = 1
AimSensitivity = 0.0015
InvertY = 0
MenuMouse = 1
Prompts = auto
KeyboardDriving = 1
VehicleAutoCenter = auto
NativeActions = 1
WheelWeaponSwitch = 1
Headlights = H
QuickThrow = G
SwitchShoulder = X
Dive = Ctrl
VehicleAim = Mouse2
Handbrake = Space
AircraftYawLeft = Q
AircraftYawRight = E
Focus = CapsLock, Mouse4
RightStickMouse = Alt
MoveUp = W
MoveDown = S
MoveLeft = A
MoveRight = D
Sprint = none
SprintMode = tap
RT = Mouse1
LT = Mouse2
A = Shift, Enter
B = R, Backspace
X = Space, X
Y = F
LB = Tab
RB = Q, Mouse5
LS = Ctrl
RS = C, Mouse3
Menu = Esc
View = V, M
DpadUp = Up
DpadDown = Down
DpadLeft = Left
DpadRight = E, Right
LookUp = I
LookDown = K
LookLeft = J
LookRight = L
";

/// GTA VI Standard preset matching GTA VI's in-game Default controller scheme
/// (LS = Sprint, A = Jump, B = Crouch, X = Reload).
#[cfg(test)]
const STANDARD_BINDINGS_INI: &str = "\
# Edit while the game is closed, or live via F10 -> Controls.
# Matches GTA VI's Default (Standard) in-game controller scheme.
# Live hotkeys: F5 = on-foot mode, F6 = cursor lock, F8 = auto-center, [/] = AimSensitivity
Sensitivity = 0.135
NativeAim = 1
AimSensitivity = 0.0015
InvertY = 0
MenuMouse = 1
Prompts = auto
KeyboardDriving = 1
VehicleAutoCenter = auto
NativeActions = 1
WheelWeaponSwitch = 1
Headlights = H
QuickThrow = G
SwitchShoulder = X
Dive = Ctrl
VehicleAim = Mouse2
Handbrake = Space
AircraftYawLeft = Q
AircraftYawRight = E
Focus = CapsLock, Mouse4
RightStickMouse = Alt
MoveUp = W
MoveDown = S
MoveLeft = A
MoveRight = D
Sprint = none
SprintMode = hold
RT = Mouse1
LT = Mouse2
A = Space, Enter
B = Ctrl, Backspace
X = R, X
Y = F
LB = Tab
RB = Q, Mouse5
LS = Shift
RS = C, Mouse3
Menu = Esc
View = V, M
DpadUp = Up
DpadDown = Down
DpadLeft = Left
DpadRight = E, Right
LookUp = I
LookDown = K
LookLeft = J
LookRight = L
";

/// The native look's settings; `None` while mouse and keyboard is off.
pub(crate) fn aim_settings() -> Option<AimSettings> {
    load_bindings().map(|b| b.aim)
}

/// Vehicle driving and camera auto-center settings; `None` while mouse and keyboard is off.
pub(crate) fn vehicle_settings() -> Option<VehicleSettings> {
    load_bindings().map(|b| b.vehicle)
}

/// Surgical native-action bridge settings; `None` while mouse and keyboard is off.
pub(crate) fn native_action_settings() -> Option<NativeActionSettings> {
    load_bindings().map(|b| b.native_actions)
}

fn flag(input: &str) -> Option<bool> {
    match input.trim().to_ascii_lowercase().as_str() {
        "1" | "on" | "true" | "yes" => Some(true),
        "0" | "off" | "false" | "no" => Some(false),
        _ => None,
    }
}

fn is_unbound(input: &str) -> bool {
    matches!(input.trim().to_ascii_lowercase().as_str(), "" | "none" | "unbound" | "off")
}

struct Bindings {
    enabled: bool,
    buttons: Vec<(u8, u32)>,
    axes: [Vec<u8>; 10],
    sensitivity: f32,
    /// Keys that sprint: the left stick clicked as the player starts moving with one held.
    sprint: Vec<u8>,
    sprint_mode: SprintMode,
    aim: AimSettings,
    vehicle: VehicleSettings,
    native_actions: NativeActionSettings,
    prompts: PromptMode,
    /// 1-button Focus / Special (`LS + RS` simultaneously; default CapsLock).
    focus: Vec<u8>,
    /// Land-vehicle handbrake key (`Seat::Driver` -> `A`; default Space; yields to `X`
    /// on boats for boat-to-boat jump and in Cinematic Camera for Auto Drive).
    handbrake: u8,
    /// Aircraft yaw left / right keys (`Seat::AircraftPilot` -> `X` / `B`; default Q / E).
    aircraft_yaw_left: u8,
    aircraft_yaw_right: u8,
    /// Modifier held under `NativeAim = 1` to steer the analog Right Stick with the mouse
    /// (carjacking / lockpicking / fishing; default Alt).
    right_stick_mouse: u8,
}

fn key(name: &str) -> Option<u8> {
    let name = name.trim().to_ascii_uppercase();
    if name.len() == 1 && name.as_bytes()[0].is_ascii_alphanumeric() {
        return Some(name.as_bytes()[0]);
    }
    if let Some(hex) = name.strip_prefix("0X") {
        return u8::from_str_radix(hex, 16).ok().filter(|v| *v > 0 && *v < 255);
    }
    Some(match name.as_str() {
        "MOUSE1" | "LMB" | "LEFTMOUSE" => 1,
        "MOUSE2" | "RMB" | "RIGHTMOUSE" => 2,
        "MOUSE3" | "MMB" => 4,
        "MOUSE4" | "XBUTTON1" => 5,
        "MOUSE5" | "XBUTTON2" => 6,
        "WHEELUP" => WHEEL_UP,
        "WHEELDOWN" => WHEEL_DOWN,
        "BACKSPACE" | "BACK" => 8,
        "TAB" => 9,
        "ENTER" | "RETURN" => 13,
        "SHIFT" => 16,
        "LSHIFT" | "LEFT_SHIFT" | "LEFTSHIFT" => 0xA0,
        "RSHIFT" | "RIGHT_SHIFT" | "RIGHTSHIFT" => 0xA1,
        "CTRL" | "CONTROL" => 17,
        "LCTRL" | "LCONTROL" | "LEFT_CTRL" | "LEFTCTRL" => 0xA2,
        "RCTRL" | "RCONTROL" | "RIGHT_CTRL" | "RIGHTCTRL" => 0xA3,
        "ALT" | "MENU" => 18,
        "LALT" | "LMENU" | "LEFT_ALT" | "LEFTALT" => 0xA4,
        "RALT" | "RMENU" | "RIGHT_ALT" | "RIGHTALT" => 0xA5,
        "CAPSLOCK" | "CAPS" => 0x14,
        "ESC" | "ESCAPE" => 27,
        "SPACE" | "SPACEBAR" => 32,
        "PAGEUP" | "PGUP" => 0x21,
        "PAGEDOWN" | "PGDN" => 0x22,
        "END" => 0x23,
        "HOME" => 0x24,
        "LEFT" | "ARROW_LEFT" => 37,
        "UP" | "ARROW_UP" => 38,
        "RIGHT" | "ARROW_RIGHT" => 39,
        "DOWN" | "ARROW_DOWN" => 40,
        "INSERT" | "INS" => 0x2D,
        "DELETE" | "DEL" => 0x2E,
        "NUM0" | "NUMPAD0" => 0x60,
        "NUM1" | "NUMPAD1" => 0x61,
        "NUM2" | "NUMPAD2" => 0x62,
        "NUM3" | "NUMPAD3" => 0x63,
        "NUM4" | "NUMPAD4" => 0x64,
        "NUM5" | "NUMPAD5" => 0x65,
        "NUM6" | "NUMPAD6" => 0x66,
        "NUM7" | "NUMPAD7" => 0x67,
        "NUM8" | "NUMPAD8" => 0x68,
        "NUM9" | "NUMPAD9" => 0x69,
        "F1" => 0x70,
        "F2" => 0x71,
        "F3" => 0x72,
        "F4" => 0x73,
        "F5" => 0x74,
        "F6" => 0x75,
        "F7" => 0x76,
        "F8" => 0x77,
        "F9" => 0x78,
        "F10" => 0x79,
        "F11" => 0x7A,
        "F12" => 0x7B,
        "SEMICOLON" => 0xBA,
        "EQUALS" | "PLUS" => 0xBB,
        "COMMA" => 0xBC,
        "MINUS" => 0xBD,
        "PERIOD" | "DOT" => 0xBE,
        "SLASH" => 0xBF,
        "GRAVE" | "TILDE" => 0xC0,
        "LBRACKET" => 0xDB,
        "BACKSLASH" => 0xDC,
        "RBRACKET" => 0xDD,
        "QUOTE" | "APOSTROPHE" => 0xDE,
        _ => return None,
    })
}

pub(crate) fn vk_name(vk: u8) -> String {
    if vk.is_ascii_uppercase() || vk.is_ascii_digit() {
        return (vk as char).to_string();
    }
    match vk {
        1 => "Mouse1".to_owned(),
        2 => "Mouse2".to_owned(),
        4 => "Mouse3".to_owned(),
        5 => "Mouse4".to_owned(),
        6 => "Mouse5".to_owned(),
        WHEEL_UP => "WheelUp".to_owned(),
        WHEEL_DOWN => "WheelDown".to_owned(),
        8 => "Backspace".to_owned(),
        9 => "Tab".to_owned(),
        13 => "Enter".to_owned(),
        16 => "Shift".to_owned(),
        0xA0 => "LShift".to_owned(),
        0xA1 => "RShift".to_owned(),
        17 => "Ctrl".to_owned(),
        0xA2 => "LCtrl".to_owned(),
        0xA3 => "RCtrl".to_owned(),
        18 => "Alt".to_owned(),
        0xA4 => "LAlt".to_owned(),
        0xA5 => "RAlt".to_owned(),
        0x14 => "CapsLock".to_owned(),
        27 => "Esc".to_owned(),
        32 => "Space".to_owned(),
        0x21 => "PageUp".to_owned(),
        0x22 => "PageDown".to_owned(),
        0x23 => "End".to_owned(),
        0x24 => "Home".to_owned(),
        37 => "Left".to_owned(),
        38 => "Up".to_owned(),
        39 => "Right".to_owned(),
        40 => "Down".to_owned(),
        0x2D => "Insert".to_owned(),
        0x2E => "Delete".to_owned(),
        0x60..=0x69 => format!("Num{}", vk - 0x60),
        0x70..=0x7B => format!("F{}", vk - 0x6F),
        0xBA => "Semicolon".to_owned(),
        0xBB => "Equals".to_owned(),
        0xBC => "Comma".to_owned(),
        0xBD => "Minus".to_owned(),
        0xBE => "Period".to_owned(),
        0xBF => "Slash".to_owned(),
        0xC0 => "Grave".to_owned(),
        0xDB => "LBracket".to_owned(),
        0xDC => "Backslash".to_owned(),
        0xDD => "RBracket".to_owned(),
        0xDE => "Quote".to_owned(),
        _ => format!("0x{vk:02X}"),
    }
}

fn upsert_ini_key(text: &str, key_name: &str, aliases: &[&str], value: &str) -> String {
    let matches_target = |k: &str| {
        k.eq_ignore_ascii_case(key_name) || aliases.iter().any(|a| k.eq_ignore_ascii_case(a))
    };
    let eol = if text.contains("\r\n") { "\r\n" } else { "\n" };
    let mut out_lines: Vec<String> = Vec::new();
    let mut replaced = false;
    for raw_line in text.trim_start_matches('\u{FEFF}').lines() {
        let code = raw_line.split('#').next().unwrap_or("").trim();
        if !code.is_empty()
            && let Some((lhs, _)) = code.split_once('=')
            && matches_target(lhs.trim())
        {
            if !replaced {
                out_lines.push(format!("{key_name} = {value}"));
                replaced = true;
            }
            continue;
        }
        out_lines.push(raw_line.to_owned());
    }
    if !replaced {
        out_lines.push(format!("{key_name} = {value}"));
    }
    let mut joined = out_lines.join(eol);
    joined.push_str(eol);
    joined
}

fn save_atomic(path: &Path, text: &str) -> std::io::Result<()> {
    if let Some(parent) = path.parent()
        && !parent.as_os_str().is_empty()
    {
        std::fs::create_dir_all(parent)?;
    }
    let tmp = path.with_extension("ini.new");
    std::fs::write(&tmp, text)?;
    std::fs::rename(&tmp, path)
}

fn parse(file: &str) -> Result<Bindings, String> {
    let mut b = Bindings {
        enabled: true,
        buttons: Vec::new(),
        axes: Default::default(),
        sensitivity: 0.045,
        sprint: Vec::new(),
        sprint_mode: SprintMode::default(),
        aim: AimSettings::default(),
        vehicle: VehicleSettings::default(),
        native_actions: NativeActionSettings::default(),
        prompts: PromptMode::default(),
        focus: vec![0x14],
        handbrake: 0x20,
        aircraft_yaw_left: b'Q',
        aircraft_yaw_right: b'E',
        right_stick_mouse: 0x12,
    };
    let mut focus_explicit = false;
    for (i, line) in file.trim_start_matches('\u{FEFF}').lines().enumerate() {
        let line = line.split('#').next().unwrap_or("").trim();
        if line.is_empty() || (line.starts_with('[') && line.ends_with(']')) {
            continue;
        }
        let err = || format!("line {}: {}", i + 1, line);
        let (out, input) = line.split_once('=').ok_or_else(err)?;
        let out = out.trim();
        if out.eq_ignore_ascii_case("Enabled") {
            b.enabled = flag(input).ok_or_else(err)?;
            continue;
        }
        if out.eq_ignore_ascii_case("Sensitivity") {
            b.sensitivity =
                input.trim().parse::<f32>().ok().filter(|s| s.is_finite() && *s > 0.0).ok_or_else(err)?;
            continue;
        }
        if out.eq_ignore_ascii_case("AimSensitivity") || out.eq_ignore_ascii_case("MouseSensitivity") {
            b.aim.sensitivity = Some(
                input.trim().parse::<f32>().ok().filter(|s| s.is_finite() && *s > 0.0).ok_or_else(err)?,
            );
            continue;
        }
        if out.eq_ignore_ascii_case("NativeAim") {
            b.aim.native = flag(input).ok_or_else(err)?;
            continue;
        }
        if out.eq_ignore_ascii_case("MenuMouse") {
            b.aim.menus = flag(input).ok_or_else(err)?;
            continue;
        }
        if out.eq_ignore_ascii_case("SprintMode") {
            b.sprint_mode = SprintMode::parse(input).ok_or_else(err)?;
            continue;
        }
        if out.eq_ignore_ascii_case("InvertY") {
            b.aim.invert_y = flag(input).ok_or_else(err)?;
            continue;
        }
        if out.eq_ignore_ascii_case("Prompts") {
            b.prompts = PromptMode::parse(input).ok_or_else(err)?;
            continue;
        }
        if out.eq_ignore_ascii_case("KeyboardDriving") || out.eq_ignore_ascii_case("keyboard_driving") {
            b.vehicle.keyboard_driving = flag(input).ok_or_else(err)?;
            continue;
        }
        if out.eq_ignore_ascii_case("VehicleAutoCenter") || out.eq_ignore_ascii_case("vehicle_auto_center") {
            b.vehicle.auto_center = AutoCenterMode::parse(input).ok_or_else(err)?;
            continue;
        }
        if out.eq_ignore_ascii_case("NativeActions") || out.eq_ignore_ascii_case("native_actions") {
            b.native_actions.enabled = flag(input).ok_or_else(err)?;
            continue;
        }
        if out.eq_ignore_ascii_case("WheelWeaponSwitch") || out.eq_ignore_ascii_case("wheel_weapon_switch") {
            b.native_actions.wheel_weapon_switch = flag(input).ok_or_else(err)?;
            continue;
        }
        let parse_single_key = |input: &str| -> Result<u8, String> {
            if is_unbound(input) {
                return Ok(0);
            }
            for part in input.split(',') {
                if is_unbound(part) {
                    continue;
                }
                return key(part).ok_or_else(err);
            }
            Ok(0)
        };
        if out.eq_ignore_ascii_case("Headlights") || out.eq_ignore_ascii_case("headlights") {
            b.native_actions.headlights = parse_single_key(input)?;
            continue;
        }
        if out.eq_ignore_ascii_case("QuickThrow") || out.eq_ignore_ascii_case("quick_throw") {
            b.native_actions.quick_throw = parse_single_key(input)?;
            continue;
        }
        if out.eq_ignore_ascii_case("SwitchShoulder") || out.eq_ignore_ascii_case("switch_shoulder") {
            b.native_actions.switch_shoulder = parse_single_key(input)?;
            continue;
        }
        if out.eq_ignore_ascii_case("Dive") || out.eq_ignore_ascii_case("dive") {
            b.native_actions.dive = parse_single_key(input)?;
            continue;
        }
        if out.eq_ignore_ascii_case("VehicleAim") || out.eq_ignore_ascii_case("vehicle_aim") {
            b.native_actions.vehicle_aim = parse_single_key(input)?;
            continue;
        }
        if out.eq_ignore_ascii_case("Focus") {
            if !focus_explicit {
                b.focus.clear();
                focus_explicit = true;
            }
            if !is_unbound(input) {
                let keys = input.split(',').map(|k| key(k).ok_or_else(err)).collect::<Result<Vec<_>, _>>()?;
                b.focus.extend(keys);
            }
            continue;
        }
        if out.eq_ignore_ascii_case("Handbrake") {
            b.handbrake = parse_single_key(input)?;
            continue;
        }
        if out.eq_ignore_ascii_case("AircraftYawLeft")
            || out.eq_ignore_ascii_case("aircraft_yaw_left")
            || out.eq_ignore_ascii_case("YawLeft")
        {
            b.aircraft_yaw_left = parse_single_key(input)?;
            continue;
        }
        if out.eq_ignore_ascii_case("AircraftYawRight")
            || out.eq_ignore_ascii_case("aircraft_yaw_right")
            || out.eq_ignore_ascii_case("YawRight")
        {
            b.aircraft_yaw_right = parse_single_key(input)?;
            continue;
        }
        if out.eq_ignore_ascii_case("RightStickMouse") || out.eq_ignore_ascii_case("right_stick_mouse") {
            b.right_stick_mouse = parse_single_key(input)?;
            continue;
        }
        let target_is_sprint = out.eq_ignore_ascii_case("Sprint");
        let target_btn = BUTTONS.iter().find(|(name, _)| name.eq_ignore_ascii_case(out)).map(|(_, bit)| *bit);
        let target_axis = AXES.iter().position(|s| s.eq_ignore_ascii_case(out));
        if !target_is_sprint && target_btn.is_none() && target_axis.is_none() {
            tracing::warn!(line = i + 1, key = out, "bindings.ini: ignoring unknown key");
            continue;
        }
        let keys = if is_unbound(input) {
            Vec::new()
        } else {
            input.split(',').map(|k| key(k).ok_or_else(err)).collect::<Result<Vec<_>, _>>()?
        };
        if target_is_sprint {
            b.sprint.extend(keys);
        } else if let Some(bit) = target_btn {
            b.buttons.extend(keys.into_iter().map(|k| (k, bit)));
        } else if let Some(index) = target_axis {
            b.axes[index].extend(keys);
        }
    }
    Ok(b)
}

struct LiveStore {
    path: PathBuf,
    raw_text: String,
    bindings: Arc<Bindings>,
}

/// Resolves an existing `bindings.ini` (env override -> package root -> exe dir ->
/// `%LOCALAPPDATA%\larp`), or picks where to auto-create one when none exists.
fn resolve_bindings_path(
    env_path: Option<PathBuf>,
    exe_dir: Option<&Path>,
    local_app_data: Option<&Path>,
) -> (PathBuf, bool) {
    if let Some(p) = env_path
        && !p.as_os_str().is_empty()
    {
        let exists = p.is_file();
        return (p, exists);
    }
    let in_bin_dir = exe_dir
        .and_then(|d| d.file_name())
        .is_some_and(|n| n.eq_ignore_ascii_case("bin"));
    let parent_root = if in_bin_dir { exe_dir.and_then(|d| d.parent()) } else { None };
    let mut candidates: Vec<PathBuf> = Vec::with_capacity(4);
    if let Some(root) = parent_root {
        candidates.push(root.join("bindings.ini"));
    }
    if let Some(dir) = exe_dir {
        candidates.push(dir.join("bindings.ini"));
    }
    if let Some(lad) = local_app_data {
        candidates.push(lad.join("larp").join("bindings.ini"));
    }
    for cand in &candidates {
        if cand.is_file() {
            return (cand.clone(), true);
        }
    }
    // None exist yet: prefer package root if `larp.exe` lives in `bin\` beside
    // `options.ini` or `series-x.cmd`, else beside `larp.exe`, else `%LOCALAPPDATA%\larp`.
    if let Some(root) = parent_root
        && (root.join("options.ini").is_file() || root.join("series-x.cmd").is_file())
    {
        return (root.join("bindings.ini"), false);
    }
    if let Some(dir) = exe_dir {
        return (dir.join("bindings.ini"), false);
    }
    if let Some(lad) = local_app_data {
        return (lad.join("larp").join("bindings.ini"), false);
    }
    (PathBuf::from("bindings.ini"), false)
}

fn store() -> Option<&'static Mutex<LiveStore>> {
    static STORE: OnceLock<Option<Mutex<LiveStore>>> = OnceLock::new();
    STORE
        .get_or_init(|| {
            if std::env::var("LARP_MNK")
                .ok()
                .and_then(|v| flag(&v))
                == Some(false)
            {
                tracing::info!("mouse and keyboard: off (LARP_MNK=0)");
                return None;
            }
            let env_path = std::env::var_os("LARP_MNK_BINDINGS").map(PathBuf::from);
            let exe_dir = std::env::current_exe().ok().and_then(|p| p.parent().map(Path::to_path_buf));
            let fallback_base = std::env::var_os("LARP_DATA_DIR")
                .map(PathBuf::from)
                .or_else(|| std::env::var_os("LOCALAPPDATA").map(PathBuf::from));
            let (mut path, exists) = resolve_bindings_path(
                env_path,
                exe_dir.as_deref(),
                fallback_base.as_deref(),
            );
            let raw_text = if exists {
                match std::fs::read_to_string(&path) {
                    Ok(s) => s,
                    Err(e) => {
                        tracing::warn!(file = %path.display(), "mouse and keyboard: off, bindings.ini does not read: {e}");
                        return None;
                    }
                }
            } else {
                // Auto-create default bindings.ini so MnK works out of the box even
                // without a pre-copied bindings.ini.
                if let Err(e) = save_atomic(&path, DEFAULT_BINDINGS_INI) {
                    if let Some(base) = fallback_base.as_deref() {
                        let fallback = base.join("larp").join("bindings.ini");
                        if save_atomic(&fallback, DEFAULT_BINDINGS_INI).is_ok() {
                            path = fallback;
                            tracing::info!(file = %path.display(), "mouse and keyboard: created default bindings.ini");
                        } else {
                            tracing::warn!(file = %path.display(), "mouse and keyboard: could not create bindings.ini ({e}); using built-in defaults in memory");
                        }
                    } else {
                        tracing::warn!(file = %path.display(), "mouse and keyboard: could not create bindings.ini ({e}); using built-in defaults in memory");
                    }
                } else {
                    tracing::info!(file = %path.display(), "mouse and keyboard: created default bindings.ini");
                }
                DEFAULT_BINDINGS_INI.to_owned()
            };
            match parse(&raw_text) {
                Ok(b) if !b.enabled => {
                    tracing::info!(file = %path.display(), "mouse and keyboard: off (Enabled = 0 in bindings.ini)");
                    None
                }
                Ok(b) => {
                    tracing::info!(
                        file = %path.display(),
                        buttons = b.buttons.len(),
                        sensitivity = b.sensitivity,
                        sprint = ?b.sprint_mode,
                        "mouse and keyboard: on, as bindings.ini binds them"
                    );
                    Some(Mutex::new(LiveStore {
                        path,
                        raw_text,
                        bindings: Arc::new(b),
                    }))
                }
                Err(e) => {
                    tracing::warn!(file = %path.display(), "mouse and keyboard: off, bindings.ini failed to parse: {e}");
                    None
                }
            }
        })
        .as_ref()
}

/// Thread-local cached bindings snapshot (never locks `store()` on the 8 ms poll
/// unless settings were edited via `F10 -> Controls`, `[`/`]`, or `F8`).
fn load_bindings() -> Option<Arc<Bindings>> {
    let lock = store()?;
    thread_local! {
        static CACHE: std::cell::RefCell<Option<(u64, Arc<Bindings>)>> = const { std::cell::RefCell::new(None) };
    }
    let rev = CONFIG_REV.load(Acquire);
    CACHE.with(|cell| {
        if let Some((cached_rev, ref b)) = *cell.borrow()
            && cached_rev == rev
        {
            return Some(Arc::clone(b));
        }
        let guard = lock.lock().unwrap_or_else(|e| e.into_inner());
        let b = Arc::clone(&guard.bindings);
        let cur_rev = CONFIG_REV.load(Acquire);
        drop(guard);
        *cell.borrow_mut() = Some((cur_rev, Arc::clone(&b)));
        Some(b)
    })
}

fn sync_live(b: &Bindings) {
    if let Some(s) = b.aim.sensitivity {
        let _ = crate::mouselook::set_sensitivity(s);
    }
    crate::mouselook::set_invert_y(b.aim.invert_y);
    crate::vehicle::set_keyboard_driving(b.vehicle.keyboard_driving);
    crate::vehicle::set_auto_center_mode(b.vehicle.auto_center);
    CONFIG_REV.fetch_add(1, Release);
}

fn mutate_key(key_name: &str, aliases: &[&str], value: &str) -> Result<PathBuf, String> {
    let Some(lock) = store() else {
        return Err("bindings.ini not active".to_owned());
    };
    let (path, text) = {
        let mut guard = lock.lock().unwrap_or_else(|e| e.into_inner());
        let next_text = upsert_ini_key(&guard.raw_text, key_name, aliases, value);
        let next_bindings = parse(&next_text)?;
        sync_live(&next_bindings);
        guard.raw_text = next_text.clone();
        guard.bindings = Arc::new(next_bindings);
        (guard.path.clone(), next_text)
    };
    save_atomic(&path, &text).map(|()| path).map_err(|e| e.to_string())
}

pub fn enabled() -> bool {
    store().is_some()
}

pub fn prompt_mode() -> PromptMode {
    load_bindings().map_or(PromptMode::Auto, |b| b.prompts)
}

pub(crate) fn set_prompt_mode(mode: PromptMode) -> Result<PathBuf, String> {
    mutate_key("Prompts", &[], mode.as_str())
}

/// Maps `bindings.ini` bindings to `PadControl` (first choice first) for
/// `larp_game::prompts::use_bound_keys`. Right-stick directions are omitted
/// so camera-look prompts keep the stick/mouse picture.
pub fn bound_keys() -> Vec<(larp_core::pad::PadControl, Vec<u8>)> {
    let Some(b) = load_bindings() else {
        return Vec::new();
    };
    bound_keys_of(&b)
}

fn bound_keys_of(b: &Bindings) -> Vec<(larp_core::pad::PadControl, Vec<u8>)> {
    use larp_core::pad::PadControl as C;
    let dedup = |iter: Vec<u8>| -> Vec<u8> {
        let mut out = Vec::new();
        for vk in iter {
            if vk != 0 && vk != WHEEL_UP && vk != WHEEL_DOWN && !out.contains(&vk) {
                out.push(vk);
            }
        }
        out
    };
    let btn = |bit: u32| -> Vec<u8> {
        dedup(
            b.buttons
                .iter()
                .filter(|&&(_, bt)| bt == bit)
                .map(|&(vk, _)| vk)
                .collect(),
        )
    };
    let axis = |idx: usize| -> Vec<u8> { dedup(b.axes[idx].clone()) };
    let a_keys = if !b.sprint.is_empty() && matches!(b.sprint_mode, SprintMode::TapA | SprintMode::HoldA) {
        let mut combined = b.sprint.clone();
        combined.extend(btn(A));
        dedup(combined)
    } else {
        btn(A)
    };
    vec![
        (C::Menu, btn(MENU)),
        (C::View, btn(VIEW)),
        (C::A, a_keys),
        (C::B, btn(B)),
        (C::X, btn(X)),
        (C::Y, btn(Y)),
        (C::Up, btn(UP)),
        (C::Down, btn(DOWN)),
        (C::Left, btn(LEFT)),
        (C::Right, btn(RIGHT)),
        (C::LeftShoulder, btn(LEFT_SHOULDER)),
        (C::RightShoulder, btn(RIGHT_SHOULDER)),
        (C::LeftStick, btn(LEFT_STICK)),
        (C::RightStick, btn(RIGHT_STICK)),
        (C::LeftTrigger, axis(0)),
        (C::RightTrigger, axis(1)),
        (C::LeftStickLeft, axis(2)),
        (C::LeftStickRight, axis(3)),
        (C::LeftStickDown, axis(4)),
        (C::LeftStickUp, axis(5)),
    ]
}

pub(crate) fn bindings_path() -> Option<PathBuf> {
    store().map(|l| l.lock().unwrap_or_else(|e| e.into_inner()).path.clone())
}

pub(crate) fn aim_sensitivity() -> f32 {
    load_bindings()
        .and_then(|b| b.aim.sensitivity)
        .unwrap_or_else(crate::mouselook::sensitivity)
}

pub(crate) fn set_aim_sensitivity(rad: f32) -> Result<PathBuf, String> {
    let clamped = crate::mouselook::set_sensitivity(rad);
    mutate_key("AimSensitivity", &["MouseSensitivity"], &format!("{clamped:.4}"))
}

pub(crate) fn stick_sensitivity() -> f32 {
    load_bindings().map_or(0.135, |b| b.sensitivity)
}

pub(crate) fn set_stick_sensitivity(sens: f32) -> Result<PathBuf, String> {
    let clamped = if sens.is_finite() { sens } else { 0.135 }.clamp(0.02, 0.50);
    mutate_key("Sensitivity", &[], &format!("{clamped:.3}"))
}

pub(crate) fn invert_y() -> bool {
    load_bindings().is_some_and(|b| b.aim.invert_y)
}

pub(crate) fn set_invert_y(on: bool) -> Result<PathBuf, String> {
    mutate_key("InvertY", &[], if on { "1" } else { "0" })
}

pub(crate) fn sprint_mode() -> SprintMode {
    load_bindings().map_or_else(SprintMode::default, |b| b.sprint_mode)
}

pub(crate) fn set_sprint_mode(mode: SprintMode) -> Result<PathBuf, String> {
    mutate_key("SprintMode", &[], mode.as_str())
}

pub(crate) fn keyboard_driving_setting() -> bool {
    load_bindings().is_some_and(|b| b.vehicle.keyboard_driving)
}

pub(crate) fn set_keyboard_driving(on: bool) -> Result<PathBuf, String> {
    mutate_key("KeyboardDriving", &["keyboard_driving"], if on { "1" } else { "0" })
}

pub(crate) fn vehicle_auto_center_mode() -> AutoCenterMode {
    load_bindings().map_or_else(AutoCenterMode::default, |b| b.vehicle.auto_center)
}

pub(crate) fn set_vehicle_auto_center_mode(mode: AutoCenterMode) -> Result<PathBuf, String> {
    mutate_key("VehicleAutoCenter", &["vehicle_auto_center"], mode.as_str())
}

pub(crate) fn native_actions_enabled() -> bool {
    load_bindings().is_some_and(|b| b.native_actions.enabled)
}

pub(crate) fn set_native_actions_enabled(on: bool) -> Result<PathBuf, String> {
    mutate_key("NativeActions", &["native_actions"], if on { "1" } else { "0" })
}

pub(crate) fn wheel_weapon_switch_enabled() -> bool {
    load_bindings().is_some_and(|b| b.native_actions.wheel_weapon_switch)
}

pub(crate) fn set_wheel_weapon_switch_enabled(on: bool) -> Result<PathBuf, String> {
    mutate_key("WheelWeaponSwitch", &["wheel_weapon_switch"], if on { "1" } else { "0" })
}

pub(crate) fn format_binding(control_key: &str) -> String {
    let Some(b) = load_bindings() else {
        return "(off)".to_owned();
    };
    let fmt_list = |vks: &[u8]| -> String {
        if vks.is_empty() {
            "(unbound)".to_owned()
        } else {
            vks.iter().copied().map(vk_name).collect::<Vec<_>>().join(", ")
        }
    };
    let fmt_one = |vk: u8| -> String {
        if vk == 0 { "(unbound)".to_owned() } else { vk_name(vk) }
    };
    if control_key.eq_ignore_ascii_case("Sprint") {
        return fmt_list(&b.sprint);
    }
    if control_key.eq_ignore_ascii_case("Focus") {
        return fmt_list(&b.focus);
    }
    if control_key.eq_ignore_ascii_case("Handbrake") {
        return fmt_one(b.handbrake);
    }
    if control_key.eq_ignore_ascii_case("AircraftYawLeft") {
        return fmt_one(b.aircraft_yaw_left);
    }
    if control_key.eq_ignore_ascii_case("AircraftYawRight") {
        return fmt_one(b.aircraft_yaw_right);
    }
    if control_key.eq_ignore_ascii_case("Headlights") {
        return fmt_one(b.native_actions.headlights);
    }
    if control_key.eq_ignore_ascii_case("QuickThrow") {
        return fmt_one(b.native_actions.quick_throw);
    }
    if control_key.eq_ignore_ascii_case("SwitchShoulder") {
        return fmt_one(b.native_actions.switch_shoulder);
    }
    if control_key.eq_ignore_ascii_case("Dive") {
        return fmt_one(b.native_actions.dive);
    }
    if control_key.eq_ignore_ascii_case("VehicleAim") {
        return fmt_one(b.native_actions.vehicle_aim);
    }
    if control_key.eq_ignore_ascii_case("RightStickMouse") {
        return fmt_one(b.right_stick_mouse);
    }
    if let Some((_, bit)) = BUTTONS.iter().find(|(n, _)| n.eq_ignore_ascii_case(control_key)) {
        let vks: Vec<u8> = b.buttons.iter().filter(|&&(_, bt)| bt == *bit).map(|&(vk, _)| vk).collect();
        return fmt_list(&vks);
    }
    if let Some(idx) = AXES.iter().position(|n| n.eq_ignore_ascii_case(control_key)) {
        return fmt_list(&b.axes[idx]);
    }
    "(unknown)".to_owned()
}

pub(crate) fn set_binding(control_key: &str, vk: Option<u8>) -> Result<PathBuf, String> {
    let aliases = CONTROLS
        .iter()
        .find(|m| m.key.eq_ignore_ascii_case(control_key))
        .map_or(&[][..], |m| m.aliases);
    let val = vk.map_or_else(|| "none".to_owned(), vk_name);
    mutate_key(control_key, aliases, &val)
}

pub(crate) fn reset_defaults() -> Result<PathBuf, String> {
    let Some(lock) = store() else {
        return Err("bindings.ini not active".to_owned());
    };
    let (path, text) = {
        let mut guard = lock.lock().unwrap_or_else(|e| e.into_inner());
        let next_text = DEFAULT_BINDINGS_INI.to_owned();
        let next_bindings = parse(&next_text)?;
        sync_live(&next_bindings);
        guard.raw_text = next_text.clone();
        guard.bindings = Arc::new(next_bindings);
        (guard.path.clone(), next_text)
    };
    save_atomic(&path, &text).map(|()| path).map_err(|e| e.to_string())
}

/// Switches only the on-foot layout keys (`A`, `B`, `X`, `LS`, `View`, `Sprint`,
/// `SprintMode`) to match either GTA VI's Default (Standard) or Classic scheme,
/// preserving sensitivity, toggles, and all other custom bindings.
fn apply_layout_preset_to_text(raw: &str, classic: bool) -> String {
    let pairs: &[(&str, &str)] = if classic {
        &[
            ("A", "Shift, Enter"),
            ("B", "R, Backspace"),
            ("X", "Space, X"),
            ("LS", "Ctrl"),
            ("View", "V, M"),
            ("Sprint", "none"),
            ("SprintMode", "tap"),
        ]
    } else {
        &[
            ("A", "Space, Enter"),
            ("B", "Ctrl, Backspace"),
            ("X", "R, X"),
            ("LS", "Shift"),
            ("View", "V, M"),
            ("Sprint", "none"),
            ("SprintMode", "hold"),
        ]
    };
    let mut text = raw.to_owned();
    for &(k, v) in pairs {
        text = upsert_ini_key(&text, k, &[], v);
    }
    text
}

pub(crate) fn apply_layout_preset(classic: bool) -> Result<PathBuf, String> {
    let Some(lock) = store() else {
        return Err("bindings.ini not active".to_owned());
    };
    let (path, text) = {
        let mut guard = lock.lock().unwrap_or_else(|e| e.into_inner());
        let next_text = apply_layout_preset_to_text(&guard.raw_text, classic);
        let next_bindings = parse(&next_text)?;
        sync_live(&next_bindings);
        guard.raw_text = next_text.clone();
        guard.bindings = Arc::new(next_bindings);
        (guard.path.clone(), next_text)
    };
    save_atomic(&path, &text).map(|()| path).map_err(|e| e.to_string())
}

/// The cursor is hidden: mouse and keyboard on, F10 closed, not unlocked via F6,
/// and the cursor held at the window's centre for the look.
pub(crate) fn hides_cursor() -> bool {
    enabled()
        && !MENU_OPEN.load(Relaxed)
        && !USER_UNLOCKED.load(Relaxed)
        && (crate::mouselook::captured() || mouse().centered)
}

#[derive(Default)]
struct Mouse {
    window: usize,
    velocity: [f32; 2],
    stick: [f32; 2],
    /// Positional 360-degree virtual stick for Weapon Wheel (`Tab`), `Alt`
    /// (`RightStickMouse`), and locked-camera minigames (hotwiring/lockpicking):
    /// stays rock-steady at its exact angle when the mouse stops moving.
    pos_stick: [f32; 2],
    /// 0 = inactive, 1 = radial wheel, 2 = Alt right-stick, 3 = locked-camera minigame.
    pos_mode: u8,
    /// Last instant a keyboard Right-Stick key (`I/J/K/L`) was held (1.5 s grace
    /// window in vehicles so alternating `WASD` + `IJKL` keeps `W`/`S` on Left Stick).
    last_look_key: Option<Instant>,
    last: Option<Instant>,
    last_motion: Option<Instant>,
    centered: bool,
}

fn mouse() -> MutexGuard<'static, Mouse> {
    static STATE: OnceLock<Mutex<Mouse>> = OnceLock::new();
    STATE.get_or_init(Default::default).lock().unwrap_or_else(|e| e.into_inner())
}

/// The cursor's displacement from the client area's centre, and the cursor
/// put back there; `None` without the focus, or with the cursor outside
/// the client area before the look has it.
fn recenter(hwnd: HWND, centered: bool) -> Option<[i32; 2]> {
    let mut rect = RECT { left: 0, top: 0, right: 0, bottom: 0 };
    let mut cursor = POINT { x: 0, y: 0 };
    // SAFETY: plain Win32 queries on a window of this process.
    unsafe {
        if wm::GetClientRect(hwnd, &mut rect) == 0 || rect.right <= 0 || rect.bottom <= 0 {
            return None;
        }
        let mut top_left = POINT { x: 0, y: 0 };
        let mut bottom_right = POINT { x: rect.right, y: rect.bottom };
        if windows_sys::Win32::Graphics::Gdi::ClientToScreen(hwnd, &mut top_left) == 0
            || windows_sys::Win32::Graphics::Gdi::ClientToScreen(hwnd, &mut bottom_right) == 0
            || wm::GetCursorPos(&mut cursor) == 0
            || wm::GetForegroundWindow() != hwnd
        {
            return None;
        }
        // Not pulled from the title bar or outside before the look has it.
        if !centered
            && (cursor.x < top_left.x || cursor.x >= bottom_right.x || cursor.y < top_left.y || cursor.y >= bottom_right.y)
        {
            return None;
        }
        let center = POINT {
            x: top_left.x + (bottom_right.x - top_left.x) / 2,
            y: top_left.y + (bottom_right.y - top_left.y) / 2,
        };
        let delta = [cursor.x - center.x, cursor.y - center.y];
        if delta != [0, 0] && wm::SetCursorPos(center.x, center.y) == 0 {
            return None;
        }
        Some(delta)
    }
}

impl Mouse {
    fn update_look(&mut self, delta: [i32; 2], now: Instant, elapsed: Duration, sensitivity: f32) {
        if delta != [0, 0] {
            self.last_motion = Some(now);
            crate::vehicle::note_mouse_motion();
        }
        if self.last_motion.is_none_or(|t| now.duration_since(t) >= Duration::from_millis(40)) {
            self.velocity = [0.0; 2];
            self.stick = [0.0; 2];
            return;
        }
        let seconds = elapsed.as_secs_f32().max(0.001);
        let weight = 1.0 - (-seconds / 0.020).exp();
        // Velocity filtered before it is limited: clamping bursts first
        // loses motion at low frame rates.
        for (v, d) in self.velocity.iter_mut().zip([delta[0] as f32, -(delta[1] as f32)]) {
            let target = d * sensitivity * 0.008 / seconds;
            *v += weight * (target - *v);
        }
        let length = self.velocity[0].hypot(self.velocity[1]);
        if length <= 0.001 {
            self.stick = [0.0; 2];
        } else {
            // Small movements past the controller's dead zone, direction kept.
            let gain = (0.24 + 0.76 * length.min(1.0)) / length;
            self.stick = self.velocity.map(|v| v * gain);
        }
    }

    /// Positional 360-degree virtual thumbstick: integrates mouse counts inside the
    /// unit circle and holds exact angle & deflection steady when the mouse stops.
    fn update_positional_stick(&mut self, delta: [i32; 2], sensitivity: f32) {
        let scale = sensitivity * 0.06;
        let mut x = self.pos_stick[0] + (delta[0] as f32) * scale;
        let mut y = self.pos_stick[1] - (delta[1] as f32) * scale;
        let r = x.hypot(y);
        if r > 1.0 {
            x /= r;
            y /= r;
        }
        self.pos_stick = [x, y];
        self.stick = [x, y];
    }
}

fn normalize_unit_circle(x: f32, y: f32) -> (f32, f32) {
    let len = x.hypot(y);
    if len > 1.0 { (x / len, y / len) } else { (x, y) }
}

/// Evaluates the virtual gamepad state for the current seat, UI mode, and held keys.
#[allow(clippy::too_many_arguments)]
fn eval_pad(
    b: &Bindings,
    held: impl Fn(u8) -> bool,
    keys: &[KeyState],
    seat: Seat,
    cinematic: bool,
    radial_wheel: bool,
    ui: UiMode,
    ui_pad: PadState,
    sprint_buttons: u32,
    mouse_stick: [f32; 2],
) -> PadState {
    let in_world = ui == UiMode::None;
    // Holding D-Pad Down opens GTA VI's Quick Navigation / Camera overlay
    // (`CINEMATIC [Esc]`, `MARKERS [Tab][Q]`, `CAMERA 1/2/3 [Space]`); yield
    // Space handbrake and aircraft yaw/shoot overrides so overlay buttons work
    // natively in cars and aircraft while keeping W/S/A/D driving intact.
    let quick_nav_held = in_world
        && b.buttons
            .iter()
            .any(|&(vk, bit)| bit == DOWN && vk != 0 && held(vk));
    let driving = in_world && matches!(seat, Seat::Driver | Seat::BoatDriver);
    let handbrake_active =
        in_world && seat == Seat::Driver && !cinematic && !quick_nav_held && b.handbrake != 0;
    let piloting = in_world && seat == Seat::AircraftPilot && !quick_nav_held;
    let yaw_left_vk = if piloting { b.aircraft_yaw_left } else { 0 };
    let yaw_right_vk = if piloting { b.aircraft_yaw_right } else { 0 };
    let yaw_stole_rb = piloting
        && b.buttons.iter().any(|&(vk, bit)| {
            bit == RIGHT_SHOULDER && vk != 0 && (vk == yaw_left_vk || vk == yaw_right_vk)
        });
    let space_is_jump = b.buttons.iter().any(|&(vk, bit)| vk == 0x20 && (bit == X || bit == A))
        && !b.buttons.iter().any(|&(vk, bit)| vk == 0x20 && bit != X && bit != A);
    let shoot_fallback_vk =
        if yaw_stole_rb && space_is_jump && yaw_left_vk != 0x20 && yaw_right_vk != 0x20 {
            0x20
        } else {
            0
        };
    let lean_key = |vk: u8| matches!(vk, 0x10 | 0x11 | 0xA0..=0xA3);
    // While aiming on foot with `NativeActions = 1`, suppress the `SwitchShoulder` key
    // (default `X`) from pressing Xbox pad buttons (e.g. `X = Space, X`) so it only fires
    // native `INPUT_SWITCH_SHOULDER` without jumping/rolling/reloading.
    let aiming_on_foot = in_world
        && seat == Seat::None
        && !radial_wheel
        && b.axes[0].iter().copied().any(&held);
    let suppress_shoulder_vk = if aiming_on_foot
        && b.native_actions.enabled
        && b.native_actions.switch_shoulder != 0
    {
        b.native_actions.switch_shoulder
    } else {
        0
    };

    let mut buttons = b
        .buttons
        .iter()
        .filter(|&&(vk, _)| {
            !(driving && lean_key(vk))
                && !(handbrake_active && vk == b.handbrake)
                && !(yaw_left_vk != 0 && vk == yaw_left_vk)
                && !(yaw_right_vk != 0 && vk == yaw_right_vk)
                && !(shoot_fallback_vk != 0 && vk == shoot_fallback_vk)
                && !(suppress_shoulder_vk != 0 && vk == suppress_shoulder_vk)
                && held(vk)
        })
        .fold(ui_pad.buttons, |v, &(_, bit)| v | bit)
        | sprint_buttons;

    if handbrake_active && held(b.handbrake) {
        buttons |= A;
    }
    if yaw_left_vk != 0 && held(yaw_left_vk) {
        buttons |= X;
    }
    if yaw_right_vk != 0 && held(yaw_right_vk) {
        buttons |= B;
    }
    if shoot_fallback_vk != 0 && held(shoot_fallback_vk) {
        buttons |= RIGHT_SHOULDER;
    }
    if in_world && b.focus.iter().copied().any(&held) {
        buttons |= LEFT_STICK | RIGHT_STICK;
    }

    let axis_any = |vks: &[u8], skip_vk: &[u8]| -> f32 {
        u8::from(vks.iter().copied().any(|vk| !skip_vk.contains(&vk) && held(vk))) as f32
    };
    let yaw_skip = [yaw_left_vk, yaw_right_vk];
    let lt_base = axis_any(&b.axes[0], if piloting { &yaw_skip } else { &[] });
    let rt_base = axis_any(&b.axes[1], if piloting { &yaw_skip } else { &[] });
    let move_left = axis_any(&b.axes[2], &[]);
    let move_right = axis_any(&b.axes[3], &[]);
    let move_down = axis_any(&b.axes[4], &[]);
    let move_up = axis_any(&b.axes[5], &[]);
    let look_left = axis_any(&b.axes[6], &[]);
    let look_right = axis_any(&b.axes[7], &[]);
    let look_down = axis_any(&b.axes[8], &[]);
    let look_up = axis_any(&b.axes[9], &[]);

    let mut left_trigger = lt_base.max(ui_pad.left_trigger);
    let mut right_trigger = rt_base.max(ui_pad.right_trigger);
    let mut left_y = move_up - move_down;

    if driving {
        // W / S are gas / brake, Shift / Ctrl lean (left stick Y), and Handbrake
        // sends A (land vehicles only). In normal driving, LMB fires RB without
        // RMB braking or strobing LB; in Cinematic Camera, RMB / LMB stay LT / RT
        // so `SPEED 1 / 2 / 3 [RMB] [LMB]` prompts work alongside W / S.
        if cinematic {
            left_trigger = left_trigger.max(move_down);
            right_trigger = right_trigger.max(move_up);
        } else {
            let lt_kb = axis_any(&b.axes[0], &[2]);
            let rt_kb = axis_any(&b.axes[1], &[1]);
            left_trigger = lt_kb.max(move_down).max(ui_pad.left_trigger);
            right_trigger = rt_kb.max(move_up).max(ui_pad.right_trigger);
            if !radial_wheel && held(1) {
                buttons |= RIGHT_SHOULDER;
            }
        }
        let lean_fwd = u8::from(key_held(keys, 0x10)) as f32;
        let lean_back = u8::from(key_held(keys, 0x11)) as f32;
        let lean = lean_fwd - lean_back;
        // In Cinematic / scripted vehicle cameras, let W/S also drive left_y when
        // Shift/Ctrl are not held so scripted vehicle minigames keep W/S on Left Stick.
        left_y = if cinematic && lean == 0.0 {
            move_up - move_down
        } else {
            lean
        };
    }

    let (left_x, left_y) = normalize_unit_circle(move_right - move_left, left_y);
    let (look_x, look_y) = normalize_unit_circle(look_right - look_left, look_up - look_down);
    PadState {
        buttons,
        left_trigger,
        right_trigger,
        left_x,
        left_y,
        // Keyboard look keys override the mouse while held; normalized to unit circle.
        right_x: if look_x != 0.0 || look_y != 0.0 { look_x } else { mouse_stick[0] },
        right_y: if look_x != 0.0 || look_y != 0.0 { look_y } else { mouse_stick[1] },
    }
}

/// The pad mouse and keyboard make now, `keys` the keyboard's held keys as
/// the poll has them; `None` while off.
pub(super) fn sample(keys: &[KeyState]) -> Option<PadState> {
    let b = load_bindings()?;
    let b = b.as_ref();
    let mut m = mouse();
    // SAFETY: plain Win32 queries.
    let hwnd = unsafe { wm::GetForegroundWindow() };
    let mut pid = 0;
    unsafe { wm::GetWindowThreadProcessId(hwnd, &mut pid) };
    if MENU_OPEN.load(Relaxed) || hwnd.is_null() || pid != std::process::id() {
        crate::mouselook::set_captured(hwnd, false);
        crate::mouselook::set_right_stick_override(false);
        crate::mouselook::set_stick_routed(false);
        *m = Mouse::default();
        *wheel() = Wheel::default();
        crate::native_actions::clear_wheel();
        return Some(PadState::default());
    }
    if m.window != hwnd as usize {
        *m = Mouse { window: hwnd as usize, ..Default::default() };
    }
    // The mouse buttons held now, a bit per virtual key.
    // SAFETY: plain Win32 queries.
    let physical = [1u8, 2, 4, 5, 6]
        .into_iter()
        .filter(|vk| unsafe { GetAsyncKeyState((*vk).into()) } < 0)
        .fold(0u32, |v, vk| v | 1 << vk);
    // On the title's menus and map the mouse is theirs (`menumouse`): its
    // buttons and wheel are not the bindings'. Back in the world, a button
    // still held from a menu's click does nothing until let go.
    let ui = crate::mouselook::ui_mode();
    let was_ui = UI_WAS_ON.swap(ui != UiMode::None, Relaxed);
    if ui != UiMode::None && !was_ui {
        forget_buttons();
        *wheel() = Wheel::default();
        crate::native_actions::clear_wheel();
    } else if ui == UiMode::None && was_ui {
        SWALLOWED.store(physical, Relaxed);
        forget_buttons();
    }
    let swallowed = SWALLOWED.fetch_and(physical, Relaxed) & physical;
    let ui_pad = super::menumouse::pad(ui, physical);
    let now = Instant::now();
    static START: OnceLock<Instant> = OnceLock::new();
    let ms = now.duration_since(*START.get_or_init(|| now)).as_millis() as u64;
    let wheel_key = wheel().poll(ms);
    let held = |vk: u8| match vk {
        _ if ui != UiMode::None && (is_mouse_button(vk) || vk == WHEEL_UP || vk == WHEEL_DOWN) => false,
        WHEEL_UP | WHEEL_DOWN => wheel_key == Some(vk),
        _ if is_mouse_button(vk) => swallowed & (1 << vk) == 0 && (latched(vk) || physical & (1 << vk) != 0),
        _ => key_held(keys, vk),
    };

    // Hold `RightStickMouse` (default Alt) under `NativeAim = 1` to temporarily
    // pause 1:1 camera look and steer the 360-degree Right Stick with the mouse
    // (carjacking, lockpicking, fishing; ignores Alt+Enter / Alt+Tab).
    let unlocked = USER_UNLOCKED.load(Relaxed);
    let rs_mouse_held = ui == UiMode::None
        && !unlocked
        && b.right_stick_mouse != 0
        && held(b.right_stick_mouse)
        && !key_held(keys, 0x0D)
        && !key_held(keys, 0x09);

    // The title's look takes the mouse 1:1 in the world; on its menus (or when
    // unlocked with F6) the cursor is free. On the weapon wheel (`Tab`), while
    // holding `RightStickMouse` (`Alt`), or during a locked-camera minigame
    // (hotwiring / lockpicking / fishing), the mouse drives a positional 360°
    // virtual right stick that holds its exact angle steady when you stop moving.
    let native_eligible = crate::mouselook::installed()
        && crate::mouselook::menu_or_paused().is_none()
        && !unlocked;
    crate::mouselook::set_captured(hwnd, native_eligible);
    let radial_wheel = crate::mouselook::radial_wheel_active();
    let rs_mouse = native_eligible && rs_mouse_held;
    crate::mouselook::set_right_stick_override(rs_mouse);
    let true_cinematic = crate::vehicle::is_true_cinematic_camera_active();
    let native_minigame =
        ui == UiMode::None && !unlocked && !radial_wheel && crate::native_actions::minigame_right_stick_active();
    let camera_locked = native_minigame
        || (native_eligible
            && !radial_wheel
            && !true_cinematic
            && crate::mouselook::camera_locked_for_minigame());
    let pos_mode: u8 = if radial_wheel && (native_eligible || (!crate::mouselook::installed() && !unlocked && ui == UiMode::None)) {
        1
    } else if rs_mouse || (!crate::mouselook::installed() && !unlocked && rs_mouse_held) {
        2
    } else if camera_locked {
        3
    } else {
        0
    };
    let positional_stick = pos_mode != 0;
    crate::mouselook::set_stick_routed(native_eligible && positional_stick);
    let native = native_eligible && !positional_stick;
    let elapsed = m.last.map_or(Duration::from_millis(8), |last| now.duration_since(last));
    if native {
        m.velocity = [0.0; 2];
        m.stick = [0.0; 2];
        m.pos_stick = [0.0; 2];
        m.pos_mode = 0;
        m.centered = false;
        m.last = Some(now);
    } else if positional_stick {
        if m.pos_mode != pos_mode {
            m.pos_stick = [0.0; 2];
            m.stick = [0.0; 2];
            m.pos_mode = pos_mode;
            if crate::mouselook::installed() {
                let _ = crate::mouselook::take_stick_delta();
            }
        }
        let delta = if crate::mouselook::installed() {
            crate::mouselook::take_stick_delta()
        } else if elapsed >= Duration::from_millis(8) {
            let displacement = recenter(hwnd, m.centered);
            let d = if m.centered { displacement.unwrap_or_default() } else { [0, 0] };
            m.centered = displacement.is_some();
            m.last = Some(now);
            d
        } else {
            [0, 0]
        };
        m.update_positional_stick(delta, b.sensitivity);
    } else if unlocked || (crate::mouselook::installed() && !crate::mouselook::captured()) {
        // A menu or F6 unlock: the cursor is the title's and the player's, not the look's.
        *m = Mouse { window: hwnd as usize, last_look_key: m.last_look_key, ..Default::default() };
    } else if elapsed >= Duration::from_millis(8) {
        m.pos_stick = [0.0; 2];
        m.pos_mode = 0;
        let displacement = recenter(hwnd, m.centered);
        let delta = if m.centered { displacement.unwrap_or_default() } else { [0, 0] };
        m.centered = displacement.is_some();
        m.update_look(delta, now, elapsed, b.sensitivity);
        m.last = Some(now);
    }

    // In vehicles, yield driving remaps back to pure 360° WASD Left Stick while
    // actively in a two-stick minigame (holding Alt, using I/J/K/L within 1.5 s,
    // or when the gameplay camera is locked outside Cinematic/scripted driving —
    // scripted/cinematic vehicle cameras already pass W/S to left_y in eval_pad).
    let look_keys_held = ui == UiMode::None
        && b.axes[6..10].iter().any(|vks| vks.iter().copied().any(&held));
    if look_keys_held {
        m.last_look_key = Some(now);
    }
    let look_keys_recent = look_keys_held
        || m.last_look_key
            .is_some_and(|t| now.duration_since(t) < Duration::from_millis(1500));
    let any_cinematic = crate::vehicle::is_cinematic_camera_active();
    let minigame_override =
        rs_mouse_held || look_keys_recent || native_minigame || (camera_locked && !any_cinematic);

    let seat = if ui == UiMode::None
        && !FORCE_ON_FOOT_MODE.load(Relaxed)
        && !minigame_override
        && crate::vehicle::keyboard_driving()
    {
        crate::vehicle::seat()
    } else {
        Seat::None
    };
    let driving = matches!(seat, Seat::Driver | Seat::BoatDriver);
    let cinematic = driving && crate::vehicle::is_cinematic_camera_active();
    let moving = b.axes[2..6].iter().any(|vks| vks.iter().copied().any(&held));
    let sprint_wanted = ui == UiMode::None && !driving && moving && b.sprint.iter().copied().any(&held);
    let sprint_buttons = lock_sprint().step(sprint_wanted, now, b.sprint_mode);

    Some(eval_pad(
        b,
        held,
        keys,
        seat,
        cinematic,
        radial_wheel,
        ui,
        ui_pad,
        sprint_buttons,
        m.stick,
    ))
}


/// Whether `vk` is held in `keys`. The poll reports Shift, Ctrl and Alt by
/// side only (`0xA0`..=`0xA5`, as devices do), so their generic keys
/// (`0x10`..=`0x12`, the names Shift, Ctrl and Alt) are either side's.
fn key_held(keys: &[KeyState], vk: u8) -> bool {
    let sides = match vk {
        0x10 => [0xA0, 0xA1],
        0x11 => [0xA2, 0xA3],
        0x12 => [0xA4, 0xA5],
        _ => [vk, vk],
    };
    keys.iter().any(|k| sides.contains(&k.virtual_key))
}

/// A sprint click starts this long after the player starts moving (the
/// stick already pushed when the game sees it in), and holds this long.
const SPRINT_DELAY: Duration = Duration::from_millis(60);
const SPRINT_CLICK: Duration = Duration::from_millis(120);
/// `tap`: A pressed this long, then let go this long, over and over.
const SPRINT_TAP_ON: Duration = Duration::from_millis(70);
const SPRINT_TAP_OFF: Duration = Duration::from_millis(90);

/// How the optional dedicated `Sprint` key behaves while moving (`SprintMode` in bindings.ini).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) enum SprintMode {
    /// A tapped over and over while moving (GTA Standard layout full sprint).
    #[default]
    TapA,
    /// A held while moving (GTA Standard layout jog / Hold-to-Sprint).
    HoldA,
    /// Left stick clicked once as the player starts moving (Standard FPS preset; crouches on default layout).
    Click,
    /// Left stick held in while moving (Standard FPS preset).
    HoldLs,
}

impl SprintMode {
    pub(crate) const ALL: [Self; 4] = [Self::TapA, Self::HoldA, Self::Click, Self::HoldLs];

    pub(crate) const fn as_str(self) -> &'static str {
        match self {
            Self::Click => "click",
            Self::HoldLs => "hold",
            Self::TapA => "tap",
            Self::HoldA => "holda",
        }
    }

    fn parse(s: &str) -> Option<Self> {
        Some(match s.trim().to_ascii_lowercase().as_str() {
            "click" => Self::Click,
            "hold" | "holdls" => Self::HoldLs,
            "tap" | "tapa" => Self::TapA,
            "holda" => Self::HoldA,
            _ => return None,
        })
    }
}

/// Sprint as the pad does it, while the player moves with a sprint key held
/// (never standing still, where the stick's click is another action).
#[derive(Default)]
struct Sprint {
    /// Since when sprint has been wanted.
    since: Option<Instant>,
}

impl Sprint {
    /// The pad buttons sprint presses now.
    fn step(&mut self, wanted: bool, now: Instant, mode: SprintMode) -> u32 {
        if !wanted {
            self.since = None;
            return 0;
        }
        let since = *self.since.get_or_insert(now);
        let t = now.duration_since(since);
        match mode {
            SprintMode::Click => {
                if t >= SPRINT_DELAY && t < SPRINT_DELAY + SPRINT_CLICK {
                    LEFT_STICK
                } else {
                    0
                }
            }
            SprintMode::HoldLs => LEFT_STICK,
            SprintMode::HoldA => A,
            SprintMode::TapA => {
                let period = (SPRINT_TAP_ON + SPRINT_TAP_OFF).as_micros();
                if t.as_micros() % period < SPRINT_TAP_ON.as_micros() { A } else { 0 }
            }
        }
    }
}

fn lock_sprint() -> MutexGuard<'static, Sprint> {
    static SPRINT: OnceLock<Mutex<Sprint>> = OnceLock::new();
    SPRINT.get_or_init(Default::default).lock().unwrap_or_else(|e| e.into_inner())
}

/// The mouse was the menus' at the last poll.
static UI_WAS_ON: AtomicBool = AtomicBool::new(false);
/// Mouse buttons held since a menu let the mouse go: ignored until let go.
static SWALLOWED: AtomicU32 = AtomicU32::new(0);

/// The windows' message handler (`larp_gpu::on_window_input`): mouse
/// buttons and the wheel noted, the buttons forgotten with the focus, and
/// the cursor hidden over the client area while the look holds it. Every
/// message but a hidden cursor's goes on to the window as before.
pub(crate) fn window_message(hwnd: *mut std::ffi::c_void, message: u32, wparam: usize, lparam: isize) -> Option<isize> {
    if !enabled() {
        return None;
    }
    // Capture Mouse1..Mouse5 clicks while `F10 -> Controls` is listening for a rebind.
    if REBIND_CAPTURING.load(Acquire) {
        let mvk = match message {
            wm::WM_LBUTTONDOWN => Some(1u8),
            wm::WM_RBUTTONDOWN => Some(2u8),
            wm::WM_MBUTTONDOWN => Some(4u8),
            wm::WM_XBUTTONDOWN => Some(if ((wparam >> 16) & 0xffff) == 2 { 6u8 } else { 5u8 }),
            _ => None,
        };
        if let Some(vk) = mvk {
            REBIND_MOUSE_VK.store(vk, Release);
            return Some(0);
        }
    }
    crate::mouselook::window_message(hwnd, message, lparam);
    if !MENU_OPEN.load(Relaxed)
        && matches!(
            message,
            wm::WM_LBUTTONDOWN
                | wm::WM_RBUTTONDOWN
                | wm::WM_MBUTTONDOWN
                | wm::WM_XBUTTONDOWN
                | wm::WM_MOUSEWHEEL
        )
    {
        super::note_input(super::LastInput::KeyboardMouse);
    }
    // The title's menus and map: the cursor shows and is theirs.
    let ui = crate::mouselook::ui_mode();
    if ui != UiMode::None {
        match message {
            wm::WM_SETCURSOR if (lparam & 0xFFFF) as u32 == wm::HTCLIENT => {
                // SAFETY: plain Win32 calls on the window's thread; a system cursor.
                unsafe { wm::SetCursor(wm::LoadCursorW(std::ptr::null_mut(), wm::IDC_ARROW)) };
                return Some(1);
            }
            wm::WM_KILLFOCUS => forget_buttons(),
            _ => {
                super::menumouse::window_message(ui, hwnd, message, wparam, lparam);
            }
        }
        return None;
    }
    match message {
        wm::WM_KEYDOWN => {
            let is_repeat = (lparam & (1 << 30)) != 0;
            if !is_repeat && !MENU_OPEN.load(Relaxed) {
                match wparam {
                    0x74 /* VK_F5 */ => {
                        let next = !FORCE_ON_FOOT_MODE.fetch_xor(true, std::sync::atomic::Ordering::SeqCst);
                        tracing::info!(active = next, "mouse and keyboard: force on-foot mode toggled (F5)");
                    }
                    0x75 /* VK_F6 */ => {
                        let unlocked = !USER_UNLOCKED.fetch_xor(true, std::sync::atomic::Ordering::SeqCst);
                        if unlocked {
                            crate::mouselook::set_captured(hwnd, false);
                            // Show the arrow immediately without waiting for the next WM_SETCURSOR.
                            // SAFETY: plain Win32 call on the window's thread; a system cursor.
                            unsafe { wm::SetCursor(wm::LoadCursorW(std::ptr::null_mut(), wm::IDC_ARROW)) };
                        }
                        tracing::info!(unlocked, "mouse and keyboard: cursor lock toggled (F6)");
                    }
                    0x77 /* VK_F8 */ if crate::vehicle::auto_center_hook_active() => {
                        let next = crate::vehicle::cycle_auto_center();
                        let _ = set_vehicle_auto_center_mode(next);
                    }
                    0xDB /* '[' */ if crate::mouselook::captured() => {
                        let sens = crate::mouselook::adjust_sensitivity(1.0 / 1.15);
                        let _ = set_aim_sensitivity(sens);
                        tracing::info!(aim_sensitivity = sens, "mouse and keyboard: AimSensitivity decreased ([)");
                    }
                    0xDD /* ']' */ if crate::mouselook::captured() => {
                        let sens = crate::mouselook::adjust_sensitivity(1.15);
                        let _ = set_aim_sensitivity(sens);
                        tracing::info!(aim_sensitivity = sens, "mouse and keyboard: AimSensitivity increased (])");
                    }
                    _ => {}
                }
            }
        }
        wm::WM_MOUSEWHEEL => wheel_scroll(hwnd, i32::from((wparam >> 16) as u16 as i16)),
        wm::WM_KILLFOCUS => {
            forget_buttons();
            crate::mouselook::clear_motion();
            crate::native_actions::clear_wheel();
        }
        wm::WM_SETCURSOR if (lparam & 0xFFFF) as u32 == wm::HTCLIENT && hides_cursor() => {
            // SAFETY: a plain Win32 call on the window's thread.
            unsafe { wm::SetCursor(std::ptr::null_mut()) };
            return Some(1);
        }
        _ => {
            note_button(message, wparam);
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    fn ks(vk: u8) -> KeyState {
        KeyState { virtual_key: vk, ..Default::default() }
    }

    fn stock_bindings() -> Bindings {
        parse(
            "NativeAim = 1\n\
             MoveUp = W\nMoveDown = S\nMoveLeft = A\nMoveRight = D\n\
             Sprint = none\nSprintMode = tap\n\
             RT = Mouse1\nLT = Mouse2\n\
             A = Shift, Enter\nB = R, Backspace\nX = Space, X\nY = F\n\
             LB = Tab\nRB = Q\nLS = Ctrl\nRS = C, Mouse3\n\
             DpadDown = Down\nDpadRight = E, Right\n\
             Focus = CapsLock, Mouse4\n",
        )
        .expect("stock bindings parse")
    }

    #[test]
    fn parse_supports_extended_keys_and_vehicle_options() {
        let b = parse(
            "KeyboardDriving = 0\n\
             VehicleAutoCenter = off\n\
             Focus = CapsLock, Mouse4\n\
             Handbrake = none\n\
             AircraftYawLeft = Mouse4\n\
             AircraftYawRight = Mouse5\n\
             RightStickMouse = LAlt\n",
        )
        .expect("extended bindings parse");
        assert!(!b.vehicle.keyboard_driving);
        assert_eq!(b.vehicle.auto_center, AutoCenterMode::Off);
        assert_eq!(b.focus, vec![0x14, 5]);
        assert_eq!(b.handbrake, 0);
        assert_eq!(b.aircraft_yaw_left, 5);
        assert_eq!(b.aircraft_yaw_right, 6);
        assert_eq!(b.right_stick_mouse, 0xA4);
    }

    #[test]
    fn driving_remaps_gas_brake_lean_handbrake_and_cinematic_auto_drive() {
        let b = stock_bindings();
        let keys = [ks(b'W'), ks(0xA0), ks(0x20)];
        let held = |vk: u8| key_held(&keys, vk);
        let pad = eval_pad(&b, held, &keys, Seat::Driver, false, false, UiMode::None, PadState::default(), 0, [0.0; 2]);
        assert_eq!(pad.right_trigger, 1.0);
        assert_eq!(pad.left_trigger, 0.0);
        assert_eq!(pad.left_y, 1.0);
        assert_eq!(pad.buttons, A, "Space sends A handbrake and suppresses X");

        // Driving with Shift alone (A = Shift, Enter) leans forward without pressing A handbrake.
        let lean_only = eval_pad(
            &b,
            |vk| key_held(&[ks(0xA0)], vk),
            &[ks(0xA0)],
            Seat::Driver,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(lean_only.left_y, 1.0);
        assert_eq!(lean_only.buttons, 0, "Shift leans while driving without triggering A handbrake");

        // Normal driving: LMB fires RB, RMB does not brake or press LB.
        let lmb = eval_pad(&b, |vk| vk == 1, &[], Seat::Driver, false, false, UiMode::None, PadState::default(), 0, [0.0; 2]);
        assert_eq!(lmb.buttons, RIGHT_SHOULDER);
        assert_eq!(lmb.right_trigger, 0.0);
        let rmb = eval_pad(&b, |vk| vk == 2, &[], Seat::Driver, false, false, UiMode::None, PadState::default(), 0, [0.0; 2]);
        assert_eq!(rmb.buttons, 0);
        assert_eq!(rmb.left_trigger, 0.0);

        // Radial wheel suppresses LMB -> RB.
        let wheel = eval_pad(&b, |vk| vk == 1, &[], Seat::Driver, false, true, UiMode::None, PadState::default(), 0, [0.0; 2]);
        assert_eq!(wheel.buttons, 0);

        // Cinematic Camera: Space yields back to X (Auto Drive), LMB/RMB stay RT/LT.
        let cin = eval_pad(
            &b,
            |vk| vk == 0x20 || vk == 1 || vk == 2,
            &[ks(0x20)],
            Seat::Driver,
            true,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(cin.buttons, X);
        assert_eq!((cin.left_trigger, cin.right_trigger), (1.0, 1.0));

        // Hold D-Pad Down (Quick Nav / Camera overlay) in a car yields Space -> X
        // (`CAMERA 1 / 2 / 3 [Space]`) while keeping W accelerating.
        let qnav_keys = [ks(b'W'), ks(40), ks(0x20)];
        let qnav = eval_pad(
            &b,
            |vk| key_held(&qnav_keys, vk),
            &qnav_keys,
            Seat::Driver,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(qnav.right_trigger, 1.0);
        assert_eq!(qnav.buttons, DOWN | X, "Hold Down + Space sends X for CAMERA 1/2/3, not A handbrake");

        // Literal X key in a car always sends Xbox X without triggering Handbrake.
        let lit_x = eval_pad(
            &b,
            |vk| vk == b'X',
            &[ks(b'X')],
            Seat::Driver,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(lit_x.buttons, X);
    }

    #[test]
    fn boat_driver_keeps_space_as_x_jump_with_ws_throttle() {
        let b = stock_bindings();
        let keys = [ks(b'W'), ks(0x20)];
        let held = |vk: u8| key_held(&keys, vk);
        let pad = eval_pad(&b, held, &keys, Seat::BoatDriver, false, false, UiMode::None, PadState::default(), 0, [0.0; 2]);
        assert_eq!(pad.right_trigger, 1.0);
        assert_eq!(pad.buttons, X, "Boats keep Space as X for boat-to-boat jump");
    }

    #[test]
    fn aircraft_pilot_maps_q_e_to_x_b_yaw_and_space_to_shoot_and_focus() {
        let b = stock_bindings();
        let q = eval_pad(&b, |vk| vk == b'Q', &[ks(b'Q')], Seat::AircraftPilot, false, false, UiMode::None, PadState::default(), 0, [0.0; 2]);
        assert_eq!(q.buttons, X);
        let e = eval_pad(&b, |vk| vk == b'E', &[ks(b'E')], Seat::AircraftPilot, false, false, UiMode::None, PadState::default(), 0, [0.0; 2]);
        assert_eq!(e.buttons, B);
        let right = eval_pad(&b, |vk| vk == 39, &[ks(39)], Seat::AircraftPilot, false, false, UiMode::None, PadState::default(), 0, [0.0; 2]);
        assert_eq!(right.buttons, RIGHT);
        let space = eval_pad(&b, |vk| vk == 0x20, &[ks(0x20)], Seat::AircraftPilot, false, false, UiMode::None, PadState::default(), 0, [0.0; 2]);
        assert_eq!(space.buttons, RIGHT_SHOULDER);
        let focus = eval_pad(&b, |vk| vk == 0x14, &[ks(0x14)], Seat::None, false, false, UiMode::None, PadState::default(), 0, [0.0; 2]);
        assert_eq!(focus.buttons, LEFT_STICK | RIGHT_STICK);

        // Hold D-Pad Down in aircraft yields Space -> X (CAMERA 1/2/3) and Q -> RB (MARKERS).
        let air_qnav = eval_pad(
            &b,
            |vk| vk == 40 || vk == 0x20 || vk == b'Q',
            &[ks(40), ks(0x20), ks(b'Q')],
            Seat::AircraftPilot,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(air_qnav.buttons, DOWN | X | RIGHT_SHOULDER);
    }

    #[test]
    fn vk_name_round_trips_and_default_bindings_and_upsert_work() {
        for vk in [1u8, 2, 4, 5, 6, 8, 9, 13, 16, 17, 18, 0x14, 27, 32, 37, 38, 39, 40, b'A', b'Z', b'0', b'9', 0x60, 0x69, 0x70, 0x7B, 0xA0, 0xA5, 0xDB, 0xDD] {
            let name = vk_name(vk);
            assert_eq!(key(&name), Some(vk), "round-trip failed for {vk:#x} ({name})");
        }
        let parsed = parse(DEFAULT_BINDINGS_INI).expect("DEFAULT_BINDINGS_INI must parse");
        assert!(parsed.vehicle.keyboard_driving);
        assert_eq!(parsed.vehicle.auto_center, AutoCenterMode::Auto);
        assert_eq!(parsed.sprint_mode, SprintMode::TapA);
        assert!(parsed.sprint.is_empty());
        assert_eq!(parsed.focus, vec![0x14, 5]);
        assert_eq!(parsed.aircraft_yaw_left, b'Q');
        assert_eq!(parsed.aircraft_yaw_right, b'E');

        let updated = upsert_ini_key("# keep comment\nYawLeft = Q\nInvertY = 0\n", "AircraftYawLeft", &["YawLeft"], "Z");
        assert!(updated.contains("# keep comment"));
        assert!(updated.contains("AircraftYawLeft = Z"));
        assert!(!updated.contains("YawLeft = Q"));
        let cleared = parse("X = none\nRT = unbound\n").expect("unbound buttons/axes parse");
        assert!(!cleared.buttons.iter().any(|&(_, bit)| bit == X));
        assert!(cleared.axes[1].is_empty());

        use larp_core::pad::PadControl as C;
        let bound = bound_keys_of(&parsed);
        let keys_of = |c: C| bound.iter().find(|(k, _)| *k == c).map(|(_, v)| v.clone()).unwrap_or_default();
        assert_eq!(keys_of(C::A), vec![16, 13], "A prompts show Shift first, then Enter");
        assert_eq!(keys_of(C::B), vec![b'R', 8], "B prompts show R first, then Backspace");
        assert_eq!(keys_of(C::X), vec![32, b'X']);
        assert_eq!(keys_of(C::Y), vec![b'F']);
        assert_eq!(keys_of(C::LeftStick), vec![17], "LS prompts show Ctrl for GTA V crouch");
        assert_eq!(keys_of(C::View), vec![b'V', b'M'], "View prompts include both V and M");
        assert_eq!(keys_of(C::RightTrigger), vec![1]);
        assert_eq!(keys_of(C::LeftTrigger), vec![2]);
        assert_eq!(keys_of(C::LeftStickUp), vec![b'W']);
        assert_eq!(keys_of(C::Right), vec![b'E', 39]);
        assert!(keys_of(C::RightStickUp).is_empty());

        // GTA VI Standard preset also parses cleanly with Standard mappings + View = V, M.
        let standard = parse(STANDARD_BINDINGS_INI).expect("standard preset parses");
        let standard_bound = bound_keys_of(&standard);
        let standard_of = |c: C| standard_bound.iter().find(|(k, _)| *k == c).map(|(_, v)| v.clone()).unwrap_or_default();
        assert_eq!(standard_of(C::A), vec![32, 13]);
        assert_eq!(standard_of(C::X), vec![b'R', b'X']);
        assert_eq!(standard_of(C::LeftStick), vec![16]);
        assert_eq!(standard_of(C::View), vec![b'V', b'M']);

        // Dedicated Sprint key in tap/holda mode also surfaces Shift on A prompts; click/hold (LS) does not.
        let tap_sprint = parse("Sprint = Shift\nSprintMode = tap\nA = Enter\n").expect("tap sprint parses");
        let tap_bound = bound_keys_of(&tap_sprint);
        assert_eq!(
            tap_bound.iter().find(|(k, _)| *k == C::A).map(|(_, v)| v.clone()).unwrap_or_default(),
            vec![16, 13]
        );
        let click_sprint = parse("Sprint = Shift\nSprintMode = click\nA = Enter\n").expect("click sprint parses");
        assert_eq!(
            click_sprint_keys(&click_sprint),
            vec![13]
        );

        // Legacy v2026.12.05 bindings.ini (Enabled, MouseSensitivity, unknown keys, [section]) parses cleanly.
        let legacy = parse(
            "[Controls]\n\
             Enabled = on\n\
             MouseSensitivity = 0.0020\n\
             InvertY = off\n\
             VehicleAutoCenter = on\n\
             MenuMouse = on\n\
             Prompts = auto\n\
             UnknownLegacyKey = 123\n\
             A = Shift, Enter\n\
             LookUp = I\n",
        )
        .expect("legacy v2026.12.05 bindings.ini parses");
        assert!(legacy.enabled);
        assert_eq!(legacy.aim.sensitivity, Some(0.0020));
        assert_eq!(legacy.vehicle.auto_center, AutoCenterMode::On);
        assert_eq!(legacy.axes[9], vec![b'I']);

        let disabled = parse("Enabled = off\nA = Shift\n").expect("Enabled=off parses");
        assert!(!disabled.enabled);

        // Fallback path resolution checks package root, exe dir, and auto-create target.
        let tmp = std::env::temp_dir().join(format!("larp-mnk-resolve-{}", std::process::id()));
        let bin = tmp.join("bin");
        let lad = tmp.join("lad");
        let _ = std::fs::remove_dir_all(&tmp);
        std::fs::create_dir_all(&bin).unwrap();
        std::fs::write(tmp.join("options.ini"), "frame_rate = 60\n").unwrap();
        // No bindings.ini anywhere -> chooses package root beside options.ini to auto-create.
        assert_eq!(
            resolve_bindings_path(None, Some(&bin), Some(&lad)),
            (tmp.join("bindings.ini"), false)
        );
        // Dropping bindings.ini beside bin\larp.exe (old v2026.12.05 habit) is found automatically.
        std::fs::write(bin.join("bindings.ini"), "A = Shift\n").unwrap();
        assert_eq!(
            resolve_bindings_path(None, Some(&bin), Some(&lad)),
            (bin.join("bindings.ini"), true)
        );
        // Package root bindings.ini takes precedence over bin\bindings.ini.
        std::fs::write(tmp.join("bindings.ini"), "A = Shift\n").unwrap();
        assert_eq!(
            resolve_bindings_path(None, Some(&bin), Some(&lad)),
            (tmp.join("bindings.ini"), true)
        );
        // Default bindings include IJKL right-stick minigame fallback without polluting R-stick prompts.
        assert_eq!(parsed.axes[6], vec![b'J']);
        assert_eq!(parsed.axes[7], vec![b'L']);
        assert_eq!(parsed.axes[8], vec![b'K']);
        assert_eq!(parsed.axes[9], vec![b'I']);

        // Positional 360-degree virtual stick holds exact angle steady when mouse stops,
        // clamps radially to the unit circle, and slides smoothly around the perimeter.
        let mut ms = Mouse::default();
        ms.update_positional_stick([200, 0], 0.135);
        assert!((ms.stick[0] - 1.0).abs() < 1e-5 && ms.stick[1].abs() < 1e-5);
        // Zero mouse movement must keep the exact held position (never snap back to 0).
        ms.update_positional_stick([0, 0], 0.135);
        assert!((ms.stick[0] - 1.0).abs() < 1e-5 && ms.stick[1].abs() < 1e-5);
        // Moving diagonally up-left pulls cleanly inside/along the unit circle.
        ms.update_positional_stick([-100, -100], 0.135);
        assert!(ms.stick[0].hypot(ms.stick[1]) <= 1.0 + 1e-5);
        assert!(ms.stick[1] > 0.0);

        // Diagonal WASD left stick normalizes cleanly to unit circle (radius 1.0, not sqrt(2)).
        let diag = eval_pad(
            &parsed,
            |vk| vk == b'W' || vk == b'D',
            &[ks(b'W'), ks(b'D')],
            Seat::None,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert!((diag.left_x.hypot(diag.left_y) - 1.0).abs() < 1e-4);

        // Scripted/cinematic vehicle camera keeps W/S on left_y when Shift/Ctrl are not held.
        let cin_ws = eval_pad(
            &parsed,
            |vk| vk == b'W',
            &[ks(b'W')],
            Seat::Driver,
            true,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(cin_ws.right_trigger, 1.0);
        assert_eq!(cin_ws.left_y, 1.0);

        let _ = std::fs::remove_dir_all(&tmp);
    }

    #[test]
    fn switch_shoulder_suppresses_x_only_while_aiming_on_foot_and_native_actions_parse() {
        let b = parse(DEFAULT_BINDINGS_INI).expect("default bindings parse");
        assert!(b.native_actions.enabled);
        assert!(b.native_actions.wheel_weapon_switch);
        assert_eq!(b.native_actions.headlights, b'H');
        assert_eq!(b.native_actions.quick_throw, b'G');
        assert_eq!(b.native_actions.switch_shoulder, b'X');
        assert_eq!(b.native_actions.dive, 0x11);
        assert_eq!(b.native_actions.vehicle_aim, 2);

        // Aiming on foot (Mouse2 + X): X is suppressed from Xbox X so only native shoulder swap fires.
        let aim_x = eval_pad(
            &b,
            |vk| vk == 2 || vk == b'X',
            &[ks(b'X')],
            Seat::None,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(aim_x.left_trigger, 1.0);
        assert_eq!(aim_x.buttons & X, 0, "X must not send Xbox X while aiming on foot");

        // Aiming on foot (Mouse2 + Space): Space still sends Xbox X (combat roll / jump on GTA V default).
        let aim_space = eval_pad(
            &b,
            |vk| vk == 2 || vk == 0x20,
            &[ks(0x20)],
            Seat::None,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(aim_space.buttons & X, X);

        // Walking without aiming (X alone): X still sends Xbox X normally.
        let walk_x = eval_pad(
            &b,
            |vk| vk == b'X',
            &[ks(b'X')],
            Seat::None,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(walk_x.buttons & X, X);

        // When NativeActions = 0, aiming + X keeps Xbox X untouched.
        let off = parse("NativeActions = 0\nWheelWeaponSwitch = 0\nLT = Mouse2\nX = Space, X\n")
            .expect("native actions off parses");
        assert!(!off.native_actions.enabled);
        assert!(!off.native_actions.wheel_weapon_switch);
        let off_aim_x = eval_pad(
            &off,
            |vk| vk == 2 || vk == b'X',
            &[ks(b'X')],
            Seat::None,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(off_aim_x.buttons & X, X);
    }

    fn click_sprint_keys(b: &Bindings) -> Vec<u8> {
        bound_keys_of(b)
            .into_iter()
            .find(|(k, _)| *k == larp_core::pad::PadControl::A)
            .map(|(_, v)| v)
            .unwrap_or_default()
    }

    #[test]
    fn apply_layout_preset_preserves_custom_settings() {
        let custom = "AimSensitivity = 0.0042\nInvertY = 1\nY = G\nA = Shift, Enter\nLS = Ctrl\n";
        let standard = apply_layout_preset_to_text(custom, false);
        let parsed_std = parse(&standard).expect("standard preset parses");
        assert_eq!(parsed_std.aim.sensitivity, Some(0.0042));
        assert!(parsed_std.aim.invert_y);
        assert!(parsed_std.buttons.contains(&(b'G', Y)));
        assert!(parsed_std.buttons.contains(&(0x20, A)));
        assert!(parsed_std.buttons.contains(&(0x10, LEFT_STICK)));
        assert!(parsed_std.buttons.contains(&(b'M', VIEW)));

        let classic = apply_layout_preset_to_text(&standard, true);
        let parsed_cls = parse(&classic).expect("classic preset parses");
        assert_eq!(parsed_cls.aim.sensitivity, Some(0.0042));
        assert!(parsed_cls.aim.invert_y);
        assert!(parsed_cls.buttons.contains(&(b'G', Y)));
        assert!(parsed_cls.buttons.contains(&(0x10, A)));
        assert!(parsed_cls.buttons.contains(&(0x20, X)));
        assert!(parsed_cls.buttons.contains(&(0x11, LEFT_STICK)));
    }

    #[test]
    fn default_bindings_vehicle_boat_and_aircraft_fallbacks() {
        let b = parse(DEFAULT_BINDINGS_INI).expect("default bindings parse");
        // Car driver: Space -> Handbrake (A), Shift/Ctrl -> lean (not LS/B).
        let car_hb = eval_pad(
            &b,
            |vk| vk == 0x20,
            &[ks(0x20)],
            Seat::Driver,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(car_hb.buttons & A, A);

        // Boat driver: Space sends X (jump on GTA V / Classic scheme).
        let boat_jump = eval_pad(
            &b,
            |vk| vk == 0x20,
            &[ks(0x20)],
            Seat::BoatDriver,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(boat_jump.buttons & X, X);

        // Aircraft pilot: Q steals RB for yaw, so Space falls back to RB even though Space is on A.
        let air_shoot = eval_pad(
            &b,
            |vk| vk == 0x20,
            &[ks(0x20)],
            Seat::AircraftPilot,
            false,
            false,
            UiMode::None,
            PadState::default(),
            0,
            [0.0; 2],
        );
        assert_eq!(air_shoot.buttons & RIGHT_SHOULDER, RIGHT_SHOULDER);
        assert_eq!(air_shoot.buttons & A, 0);
    }
}
