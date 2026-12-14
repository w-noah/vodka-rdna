//! Host pads through SDL3's gamepad API: XInput's pads, and those XInput
//! does not see, the DualShock 4 and the DualSense over USB and Bluetooth.
//! `SDL3.dll` is loaded at run time from the folder `LARP_SDL_PATH` names,
//! else from beside the executable; without it, or when SDL's gamepads do
//! not start, the pads come from XInput (`super::host`). The keyboard is
//! read as with XInput (`host::keys`).
//!
//! One thread owns SDL. It starts it, then every [`TICK`] updates the pads,
//! opens those that came and closes those that went, writes each slot's
//! state into a snapshot, and applies the motor speeds the title asked for
//! (to a DualSense in the PS5 build's reports, `dualsense`).
//! [`Sdl::pad`] reads the snapshot and never calls SDL. Pads take the lowest
//! free slot in the order SDL lists them (the order they connected); a slot
//! is free again when its pad goes. A pad beyond the slots gets one when
//! one is free.
//!
//! SDL has no packet number: the thread counts the changes of each pad's
//! state it sees, and that count stands in for XInput's in the counters and
//! the edge lines ([`super::Packets`]): it rises by more than one between
//! two polls when the pad changed more than once between them.
//!
//! SDL's video subsystem is not started, so SDL makes no window to show;
//! its joystick code makes message-only windows, which no enumeration of
//! windows lists.

use std::ffi::{CStr, CString, c_char, c_int, c_void};
use std::os::windows::ffi::OsStrExt;
use std::path::PathBuf;
use std::sync::mpsc::{RecvTimeoutError, SyncSender};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use windows_sys::Win32::System::LibraryLoader::{GetProcAddress, LoadLibraryW};
use windows_sys::Win32::UI::WindowsAndMessaging::{
    DispatchMessageW, MSG, PM_REMOVE, PeekMessageW, TranslateMessage,
};

use super::{
    A, B, DOWN, KeyState, LEFT, LEFT_SHOULDER, LEFT_STICK, MENU, PADS, Packets, PadState, RIGHT,
    RIGHT_SHOULDER, RIGHT_STICK, Rumbler, Source, UP, VIEW, X, Y, dualsense, host, lock,
    touchpad,
};

/// The thread's period. XInput is read at each poll (`super::POLL`, 8 ms);
/// a snapshot is at most this much older than SDL's state when a poll
/// reads it.
const TICK: Duration = Duration::from_millis(1);
/// How long the hub's start waits for SDL to start before it gives up on it.
const START_WAIT: Duration = Duration::from_secs(10);
/// SDL runs a rumble for a duration; the title, as XInput, sets a speed
/// that holds until the next. A speed is sent for this long and sent again
/// after [`RUMBLE_RESEND`] (SDL then only moves its end), so it holds until
/// the title changes it, and ends by itself should this thread stop.
const RUMBLE_HOLD_MS: u32 = 2000;
const RUMBLE_RESEND: Duration = Duration::from_secs(1);
/// A trigger at least this far down (of 32767) counts as down in the edge
/// lines: half way, as XInput's 128 of 255.
const TRIGGER_DOWN: i16 = 16384;

const SDL_INIT_GAMEPAD: u32 = 0x2000;
/// `SDL_JOYSTICK_CONNECTION_WIRELESS`.
const SDL_JOYSTICK_CONNECTION_WIRELESS: c_int = 2;

/// `SDL_GamepadButton` by position (south: Xbox A, PlayStation cross), and
/// our bit for it. Not given to the title: guide, touchpad, paddles, misc
/// (on a DualSense, see [`DUALSENSE_VIEW`]).
const BUTTONS: [(c_int, u32); 14] = [
    (0, A), // south
    (1, B), // east
    (2, X), // west
    (3, Y), // north
    (BACK, VIEW),
    (6, MENU), // start
    (7, LEFT_STICK),
    (8, RIGHT_STICK),
    (9, LEFT_SHOULDER),
    (10, RIGHT_SHOULDER),
    (11, UP),
    (12, DOWN),
    (13, LEFT),
    (14, RIGHT),
];
/// `SDL_GAMEPAD_BUTTON_BACK`: Xbox View, a DualSense's Create.
const BACK: c_int = 4;
/// `SDL_GAMEPAD_BUTTON_TOUCHPAD`: the button View is read from on a
/// DualSense, as GTA VI on a PS5 reads the touchpad click where the Xbox
/// build reads View (the map). Create is the console's own there, never
/// the game's, so it is given to the title as nothing.
const DUALSENSE_VIEW: c_int = 20;
/// `SDL_GamepadAxis`: left x and y, right x and y, left and right trigger.
const AXES: usize = 6;

/// `SDL_EVENT_GAMEPAD_TOUCHPAD_DOWN`, `_MOTION`, `_UP` (`SDL_events.h`, SDL
/// 3.2): a finger put on the touchpad, moved on it, lifted off it.
const TOUCHPAD_DOWN: u32 = 0x656;
const TOUCHPAD_MOTION: u32 = 0x657;
const TOUCHPAD_UP: u32 = 0x658;

/// `SDL_Event`: 56 bytes up to SDL 3.4, 128 after; the room is the larger
/// one, and SDL writes its own layout into it.
#[repr(C, align(8))]
struct Event([u8; 128]);

impl Event {
    /// The union's first field, `type`.
    fn kind(&self) -> u32 {
        u32::from_ne_bytes(self.0[..4].try_into().unwrap_or_default())
    }

    /// `SDL_GamepadTouchpadEvent`'s `which`: the pad's instance id.
    fn which(&self) -> u32 {
        u32::from_ne_bytes(self.0[16..20].try_into().unwrap_or_default())
    }

    /// Its `finger`, 0 or 1 on a DualSense's one touchpad.
    fn finger(&self) -> usize {
        usize::try_from(u32::from_ne_bytes(self.0[24..28].try_into().unwrap_or_default()))
            .unwrap_or(0)
            .min(1)
    }

    /// Its `x` and `y`, normalized: right and down.
    fn position(&self) -> (f32, f32) {
        (
            f32::from_ne_bytes(self.0[28..32].try_into().unwrap_or_default()),
            f32::from_ne_bytes(self.0[32..36].try_into().unwrap_or_default()),
        )
    }
}

/// The fingers SDL last gave on a slot's touchpad, normalized.
#[derive(Clone, Copy, Default)]
struct TouchState {
    points: [Option<(f32, f32)>; 2],
}

/// A pad's touchpad as SDL last gave it, and a count of its changes.
#[derive(Clone, Copy, Default)]
struct Touch {
    frame: touchpad::TouchFrame,
    clicked: bool,
    seq: u32,
}

/// SDL's hints for a process that is not SDL's app, set before it starts
/// (`SDL_hints.h`).
const HINTS: [(&CStr, &CStr); 3] = [
    // SDL would set the system timer to 1 ms for the process: the title's
    // timing would then differ with SDL3.dll there or not.
    (c"SDL_TIMER_RESOLUTION", c"0"),
    // SDL would turn SIGINT and SIGTERM into a quit event nobody here reads
    // (documented for POSIX; set wherever).
    (c"SDL_NO_SIGNAL_HANDLERS", c"1"),
    // The pads are read whatever window has focus, as XInput reads them;
    // focus is the layer's to judge (the keyboard's).
    (c"SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS", c"1"),
];

type Gamepad = *mut c_void;
type Export = unsafe extern "system" fn() -> isize;

/// The SDL functions used, with their signatures from SDL 3.4's headers.
macro_rules! api {
    ($($field:ident: $name:literal => $ty:ty,)*) => {
        struct Api {
            $($field: $ty,)*
        }

        impl Api {
            fn bind(find: impl Fn(&CStr) -> Result<Export, String>) -> Result<Api, String> {
                Ok(Api {
                    $($field: {
                        let f = find($name)?;
                        // SAFETY: SDL's export of that name, of that signature.
                        unsafe { std::mem::transmute::<Export, $ty>(f) }
                    },)*
                })
            }
        }
    };
}

api! {
    get_version: c"SDL_GetVersion" => unsafe extern "C" fn() -> c_int,
    set_main_ready: c"SDL_SetMainReady" => unsafe extern "C" fn(),
    set_hint: c"SDL_SetHint" => unsafe extern "C" fn(*const c_char, *const c_char) -> bool,
    init: c"SDL_Init" => unsafe extern "C" fn(u32) -> bool,
    quit: c"SDL_Quit" => unsafe extern "C" fn(),
    get_error: c"SDL_GetError" => unsafe extern "C" fn() -> *const c_char,
    free: c"SDL_free" => unsafe extern "C" fn(*mut c_void),
    set_joystick_events_enabled: c"SDL_SetJoystickEventsEnabled" => unsafe extern "C" fn(bool),
    set_gamepad_events_enabled: c"SDL_SetGamepadEventsEnabled" => unsafe extern "C" fn(bool),
    poll_event: c"SDL_PollEvent" => unsafe extern "C" fn(*mut Event) -> bool,
    update_gamepads: c"SDL_UpdateGamepads" => unsafe extern "C" fn(),
    get_gamepads: c"SDL_GetGamepads" => unsafe extern "C" fn(*mut c_int) -> *mut u32,
    open_gamepad: c"SDL_OpenGamepad" => unsafe extern "C" fn(u32) -> Gamepad,
    close_gamepad: c"SDL_CloseGamepad" => unsafe extern "C" fn(Gamepad),
    gamepad_connected: c"SDL_GamepadConnected" => unsafe extern "C" fn(Gamepad) -> bool,
    get_gamepad_name: c"SDL_GetGamepadName" => unsafe extern "C" fn(Gamepad) -> *const c_char,
    get_gamepad_button: c"SDL_GetGamepadButton" => unsafe extern "C" fn(Gamepad, c_int) -> bool,
    get_gamepad_axis: c"SDL_GetGamepadAxis" => unsafe extern "C" fn(Gamepad, c_int) -> i16,
    rumble_gamepad: c"SDL_RumbleGamepad" => unsafe extern "C" fn(Gamepad, u16, u16, u32) -> bool,
    get_real_gamepad_type: c"SDL_GetRealGamepadType" => unsafe extern "C" fn(Gamepad) -> c_int,
    get_gamepad_path: c"SDL_GetGamepadPath" => unsafe extern "C" fn(Gamepad) -> *const c_char,
    get_gamepad_connection_state: c"SDL_GetGamepadConnectionState" => unsafe extern "C" fn(Gamepad) -> c_int,
    send_gamepad_effect: c"SDL_SendGamepadEffect" => unsafe extern "C" fn(Gamepad, *const c_void, c_int) -> bool,
    hid_open_path: c"SDL_hid_open_path" => unsafe extern "C" fn(*const c_char) -> *mut c_void,
    hid_write: c"SDL_hid_write" => unsafe extern "C" fn(*mut c_void, *const u8, usize) -> c_int,
    hid_close: c"SDL_hid_close" => unsafe extern "C" fn(*mut c_void) -> c_int,
}

impl Api {
    /// `SDL3.dll` from `LARP_SDL_PATH`'s folder or the executable's, and its
    /// path.
    fn load() -> Result<(Api, PathBuf), String> {
        let folder = match std::env::var_os("LARP_SDL_PATH").filter(|p| !p.is_empty()) {
            Some(folder) => PathBuf::from(folder),
            None => std::env::current_exe()
                .map_err(|e| format!("no SDL3.dll: the executable's folder is not known ({e})"))?
                .parent()
                .map(PathBuf::from)
                .unwrap_or_default(),
        };
        let path = folder.join("SDL3.dll");
        let wide: Vec<u16> = path.as_os_str().encode_wide().chain([0]).collect();
        // SAFETY: a terminated path.
        let module = unsafe { LoadLibraryW(wide.as_ptr()) };
        if module.is_null() {
            return Err(format!(
                "SDL3.dll not loaded from {} ({}; LARP_SDL_PATH names its folder)",
                path.display(),
                std::io::Error::last_os_error()
            ));
        }
        let api = Api::bind(|name| {
            // SAFETY: a loaded module and a terminated name.
            unsafe { GetProcAddress(module, name.as_ptr().cast()) }
                .ok_or_else(|| format!("{} has no {}", path.display(), name.to_string_lossy()))
        })?;
        Ok((api, path))
    }

    /// SDL's message for the last error on this thread.
    fn error(&self) -> String {
        // SAFETY: SDL's own string, valid until its next call on this thread.
        unsafe { text((self.get_error)()) }
    }

    /// The pads SDL lists now, in the order they connected; `None` when SDL
    /// fails to say.
    fn gamepads(&self) -> Option<Vec<u32>> {
        let mut count = 0;
        // SAFETY: room for the count.
        let list = unsafe { (self.get_gamepads)(&mut count) };
        if list.is_null() {
            return None;
        }
        // SAFETY: SDL's array of `count` ids, freed with SDL_free.
        let ids = unsafe { std::slice::from_raw_parts(list, count.max(0) as usize) }.to_vec();
        // SAFETY: as above.
        unsafe { (self.free)(list.cast()) };
        Some(ids)
    }
}

/// A C string of SDL's, or "" for none.
///
/// # Safety
/// `s` is null or a terminated string.
unsafe fn text(s: *const c_char) -> String {
    if s.is_null() {
        String::new()
    } else {
        // SAFETY: the caller's.
        unsafe { CStr::from_ptr(s) }.to_string_lossy().into_owned()
    }
}

/// A slot's pad as the poll reads it.
#[derive(Clone, Copy)]
struct Snapshot {
    state: PadState,
    /// What is down, in [`Packets`]' layout.
    down: u32,
    /// The changes of the slot's state the thread has seen.
    changes: u32,
    /// SDL has it as a DualSense (PS5), which `dualsense` drives.
    ps5: bool,
}

/// Between the thread and the source.
struct Shared {
    pads: Mutex<[Option<Snapshot>; PADS]>,
    /// The motor speeds the title asked for last per slot (low, high) that
    /// the thread has not sent yet.
    rumble: Mutex<[Option<(u16, u16)>; PADS]>,
    /// Per slot, the touchpad as SDL last gave it.
    touch: Mutex<[Option<Touch>; PADS]>,
}

/// The source: SDL's pads, the keyboard as with XInput.
pub(super) struct Sdl {
    shared: Arc<Shared>,
    packets: Packets,
    /// Per slot, the touch change last taken.
    touch_seq: [u32; PADS],
}

impl Source for Sdl {
    fn pad(&mut self, slot: usize) -> Option<PadState> {
        let Some(pad) = lock(&self.shared.pads)[slot] else {
            self.packets.gone(slot);
            return None;
        };
        self.packets.read(slot, pad.changes, pad.down, &pad.state);
        Some(pad.state)
    }

    /// A DualSense SDL has open as PS5: VODKA's HID fallback stands aside for
    /// it (the parity hooks own the pad's reports).
    fn pad_is_playstation(&self, slot: usize) -> bool {
        lock(&self.shared.pads)[slot].as_ref().is_some_and(|pad| pad.ps5)
    }

    /// The pad's touchpad since the last call: the fingers' points, and
    /// whether its click is down.
    fn touchpad(&mut self, slot: usize) -> Option<(touchpad::TouchFrame, bool)> {
        let touch = (*lock(&self.shared.touch))[slot]?;
        if touch.seq == self.touch_seq[slot] {
            return None;
        }
        self.touch_seq[slot] = touch.seq;
        Some((touch.frame, touch.clicked))
    }

    fn keys(&mut self) -> Vec<KeyState> {
        host::keys()
    }

    /// Leaves the speeds for the thread, which owns SDL.
    fn rumbler(&self) -> Rumbler {
        let shared = self.shared.clone();
        Box::new(move |slot, low, high| lock(&shared.rumble)[slot] = Some((low, high)))
    }
}

/// Starts SDL on a thread of its own and, once its gamepads run and the pads
/// there are open, the source over them; why not, when it does not start.
pub(super) fn start() -> Result<Box<dyn Source>, String> {
    let shared = Arc::new(Shared {
        pads: Mutex::new([None; PADS]),
        rumble: Mutex::new([None; PADS]),
        touch: Mutex::new([None; PADS]),
    });
    // Unbuffered: a thread that starts after the wait gave up finds no one
    // to tell, and stops SDL.
    let (ready, started) = std::sync::mpsc::sync_channel(0);
    let theirs = shared.clone();
    std::thread::spawn(move || {
        larp_tracy::thread_name("gameinput: sdl");
        run(ready, &theirs);
    });
    match started.recv_timeout(START_WAIT) {
        Ok(Ok(what)) => {
            tracing::info!("host pads: from {what}");
            Ok(Box::new(Sdl {
                shared,
                packets: Packets::default(),
                touch_seq: [0; PADS],
            }))
        }
        Ok(Err(why)) => Err(why),
        Err(RecvTimeoutError::Timeout) => Err(format!(
            "SDL's gamepads did not start within {} s",
            START_WAIT.as_secs()
        )),
        Err(RecvTimeoutError::Disconnected) => Err("SDL's thread ended before SDL started".into()),
    }
}

/// SDL loaded, its hints set and its gamepads started.
fn sdl() -> Result<(Api, String), String> {
    let (api, path) = Api::load()?;
    // SAFETY: SDL's functions, called on the one thread that calls SDL, with
    // terminated strings.
    unsafe {
        // SDL_Init refuses a process whose entry point is not SDL's without it.
        (api.set_main_ready)();
        for (name, value) in HINTS {
            (api.set_hint)(name.as_ptr(), value.as_ptr());
        }
        if !(api.init)(SDL_INIT_GAMEPAD) {
            let why = api.error();
            (api.quit)();
            return Err(format!("SDL's gamepads did not start: {why}"));
        }
        // The pads' state is polled; touchpad points come only as events.
        (api.set_joystick_events_enabled)(false);
        (api.set_gamepad_events_enabled)(true);
    }
    // SAFETY: as above.
    let version = unsafe { (api.get_version)() };
    let what = format!(
        "SDL {}.{}.{} ({})",
        version / 1_000_000,
        version / 1000 % 1000,
        version % 1000,
        path.display()
    );
    Ok((api, what))
}

/// A pad SDL opened, in a slot.
struct Pad {
    id: u32,
    gamepad: Gamepad,
    name: String,
    raw: Raw,
    /// The speeds being held, and when they were last sent.
    rumble: Option<((u16, u16), Instant)>,
    /// A DualSense's reports, which carry its motors (`dualsense`).
    dualsense: Option<DualSense>,
}

/// A DualSense's motor levels as the title asked last, its reports, and its
/// HID path.
struct DualSense {
    motors: (u16, u16),
    output: dualsense::Output,
    path: Option<CString>,
}

/// A pad's state as SDL gives it: our button bits, the axes.
#[derive(Clone, Copy, Default, PartialEq)]
struct Raw {
    buttons: u32,
    axes: [i16; AXES],
    /// A DualSense's touchpad click (`SDL_GAMEPAD_BUTTON_TOUCHPAD`).
    click: bool,
}

impl Raw {
    /// `dualsense`: a DualSense the PS5 build's behaviour is given to.
    fn read(api: &Api, gamepad: Gamepad, dualsense: bool) -> Raw {
        let button = |button| {
            if dualsense && button == BACK {
                DUALSENSE_VIEW
            } else {
                button
            }
        };
        // SAFETY: an open gamepad and SDL's button and axis numbers.
        unsafe {
            Raw {
                buttons: BUTTONS
                    .iter()
                    .filter(|&&(b, _)| (api.get_gamepad_button)(gamepad, button(b)))
                    .fold(0, |all, (_, bit)| all | bit),
                axes: std::array::from_fn(|axis| (api.get_gamepad_axis)(gamepad, axis as c_int)),
                click: dualsense && (api.get_gamepad_button)(gamepad, DUALSENSE_VIEW),
            }
        }
    }

    /// Raw values, no dead zone, as XInput's (`host::convert`): sticks -1
    /// to 1 with up positive (SDL's y is positive down), triggers 0 to 1.
    fn state(&self) -> PadState {
        let [
            left_x,
            left_y,
            right_x,
            right_y,
            left_trigger,
            right_trigger,
        ] = self.axes.map(f32::from);
        let stick = |v: f32| (v / 32767.0).clamp(-1.0, 1.0);
        let trigger = |v: f32| (v / 32767.0).clamp(0.0, 1.0);
        PadState {
            buttons: self.buttons,
            left_trigger: trigger(left_trigger),
            right_trigger: trigger(right_trigger),
            left_x: stick(left_x),
            left_y: stick(-left_y),
            right_x: stick(right_x),
            right_y: stick(-right_y),
        }
    }

    /// What is down, in [`Packets`]' layout: XInput's button bits, the
    /// triggers past half way above them.
    fn down(&self) -> u32 {
        u32::from(host::xinput_buttons(self.buttons))
            | u32::from(self.axes[4] >= TRIGGER_DOWN) << 16
            | u32::from(self.axes[5] >= TRIGGER_DOWN) << 17
    }
}

/// What the thread keeps across ticks.
struct Thread<'a> {
    api: Api,
    shared: &'a Shared,
    pads: [Option<Pad>; PADS],
    /// Per slot, the changes of its state seen, a pad coming counting as
    /// one: it only rises, whichever pad is in the slot.
    changes: [u32; PADS],
    /// Pads SDL did not open, not tried again while it lists them.
    refused: Vec<u32>,
    /// SDL refused a rumble (said once).
    rumble_refused: bool,
    /// SDL refused a DualSense report (said once).
    effect_refused: bool,
    /// Per slot, the fingers last given on its touchpad.
    touch: [TouchState; PADS],
}

/// The thread that owns SDL: starts it, tells `ready` how it went, then
/// ticks for as long as the process runs.
fn run(ready: SyncSender<Result<String, String>>, shared: &Shared) {
    let (api, what) = match sdl() {
        Ok(started) => started,
        Err(why) => {
            let _ = ready.send(Err(why));
            return;
        }
    };
    let mut thread = Thread {
        api,
        shared,
        pads: [const { None }; PADS],
        changes: [0; PADS],
        refused: Vec::new(),
        rumble_refused: false,
        effect_refused: false,
        touch: [TouchState::default(); PADS],
    };
    // The first poll sees the pads there are.
    thread.tick();
    if ready.send(Ok(what)).is_err() {
        thread.stop();
        return;
    }
    loop {
        std::thread::sleep(TICK);
        thread.tick();
    }
}

impl Thread<'_> {
    fn tick(&mut self) {
        pump();
        self.touchpad_events();
        // SAFETY: SDL's call, on its thread.
        unsafe { (self.api.update_gamepads)() };
        self.plug();
        self.read();
        self.rumble();
    }

    /// Takes SDL's touchpad events: each finger's point on its pad's
    /// touchpad, into the slot the pad is in, and hands the frame on.
    fn touchpad_events(&mut self) {
        loop {
            // SAFETY: room for a message, and SDL's call on its own thread;
            // an event taken is read and dropped.
            let mut event = Event([0; 128]);
            if !unsafe { (self.api.poll_event)(&mut event) } {
                return;
            }
            let kind = event.kind();
            if !matches!(kind, TOUCHPAD_DOWN | TOUCHPAD_MOTION | TOUCHPAD_UP) {
                continue;
            }
            let which = event.which();
            let Some(slot) = self
                .pads
                .iter()
                .position(|pad| pad.as_ref().is_some_and(|pad| pad.id == which))
            else {
                continue;
            };
            let finger = event.finger();
            match kind {
                TOUCHPAD_UP => self.touch[slot].points[finger] = None,
                _ => self.touch[slot].points[finger] = Some(event.position()),
            }
            self.publish_touch(slot);
        }
    }

    /// The slot's fingers as a frame, for the hub to read.
    fn publish_touch(&mut self, slot: usize) {
        let clicked = self.pads[slot]
            .as_ref()
            .is_some_and(|pad| pad.raw.click);
        let frame = touchpad::frame_from_sdl(self.touch[slot].points);
        let mut touch = lock(&self.shared.touch);
        let seq = touch[slot].map_or(1, |touch| touch.seq.wrapping_add(1));
        touch[slot] = Some(Touch { frame, clicked, seq });
    }

    /// Closes the pads that went, opens those that came.
    fn plug(&mut self) {
        let Some(listed) = self.api.gamepads() else {
            return;
        };
        for slot in 0..PADS {
            let Some(pad) = &self.pads[slot] else {
                continue;
            };
            // SAFETY: an open gamepad.
            if listed.contains(&pad.id) && unsafe { (self.api.gamepad_connected)(pad.gamepad) } {
                continue;
            }
            tracing::info!(slot, "host pads: disconnected: {}", pad.name);
            if let Some(ds) = &pad.dualsense {
                dualsense::closed(ds.path.as_ref());
            }
            // SAFETY: an open gamepad, closed once.
            unsafe { (self.api.close_gamepad)(pad.gamepad) };
            self.pads[slot] = None;
            self.touch[slot] = TouchState::default();
            lock(&self.shared.touch)[slot] = None;
            lock(&self.shared.pads)[slot] = None;
        }
        self.refused.retain(|id| listed.contains(id));
        for id in listed {
            if self.refused.contains(&id) || self.pads.iter().flatten().any(|p| p.id == id) {
                continue;
            }
            let Some(slot) = self.pads.iter().position(Option::is_none) else {
                return;
            };
            // SAFETY: an id SDL listed.
            let gamepad = unsafe { (self.api.open_gamepad)(id) };
            if gamepad.is_null() {
                tracing::warn!(
                    id,
                    "host pads: SDL did not open a pad, it is left out: {}",
                    self.api.error()
                );
                self.refused.push(id);
                continue;
            }
            // SAFETY: an open gamepad; its name or null.
            let name = unsafe { text((self.api.get_gamepad_name)(gamepad)) };
            tracing::info!(slot, "host pads: connected: {name}");
            let dualsense = self.dualsense(gamepad);
            let raw = Raw::read(&self.api, gamepad, dualsense.is_some());
            self.pads[slot] = Some(Pad {
                id,
                gamepad,
                name,
                raw,
                rumble: None,
                dualsense,
            });
            self.changes[slot] = self.changes[slot].wrapping_add(1);
            self.publish_touch(slot);
            lock(&self.shared.pads)[slot] = Some(Snapshot {
                state: raw.state(),
                down: raw.down(),
                changes: self.changes[slot],
                ps5: self.pads[slot].as_ref().is_some_and(|p| p.dualsense.is_some()),
            });
        }
    }

    /// The open pads' states into the snapshot.
    fn read(&mut self) {
        let mut changed = [None; PADS];
        for (slot, pad) in self.pads.iter_mut().enumerate() {
            let Some(pad) = pad else {
                continue;
            };
            let raw = Raw::read(&self.api, pad.gamepad, pad.dualsense.is_some());
            if raw != pad.raw {
                pad.raw = raw;
                self.changes[slot] = self.changes[slot].wrapping_add(1);
                changed[slot] = Some(Snapshot {
                    state: raw.state(),
                    down: raw.down(),
                    changes: self.changes[slot],
                    ps5: pad.dualsense.is_some(),
                });
            }
        }
        if changed.iter().any(Option::is_some) {
            let mut snapshot = lock(&self.shared.pads);
            for (slot, pad) in changed.into_iter().enumerate() {
                if pad.is_some() {
                    snapshot[slot] = pad;
                }
            }
        }
    }

    /// A DualSense's reports, for a pad SDL just opened that is one.
    fn dualsense(&self, gamepad: Gamepad) -> Option<DualSense> {
        // SAFETY: an open gamepad.
        if !dualsense::reports() || unsafe { (self.api.get_real_gamepad_type)(gamepad) } != dualsense::SDL_PS5 {
            return None;
        }
        // SAFETY: as above; SDL's string or null, copied at once.
        let path = unsafe {
            let path = (self.api.get_gamepad_path)(gamepad);
            (!path.is_null()).then(|| CStr::from_ptr(path).to_owned())
        };
        // SAFETY: as above.
        let bluetooth = unsafe { (self.api.get_gamepad_connection_state)(gamepad) } == SDL_JOYSTICK_CONNECTION_WIRELESS;
        let hid = dualsense::Hid {
            open: self.api.hid_open_path,
            write: self.api.hid_write,
            close: self.api.hid_close,
        };
        dualsense::opened(hid, path.clone(), bluetooth);
        Some(DualSense {
            motors: (0, 0),
            output: dualsense::Output::default(),
            path,
        })
    }

    /// Sends the speeds the title asked for, and again those held (a request
    /// for an empty slot is dropped, as XInput's fails); 0, 0 stops. A
    /// DualSense gets a report when its motors, triggers or light bar change.
    fn rumble(&mut self) {
        let asked = std::mem::take(&mut *lock(&self.shared.rumble));
        for (slot, pad) in self.pads.iter_mut().enumerate() {
            let Some(pad) = pad else {
                continue;
            };
            if let Some(ds) = &mut pad.dualsense {
                if let Some(motors) = asked[slot] {
                    ds.motors = motors;
                }
                let Some(report) = ds.output.next(ds.motors) else {
                    continue;
                };
                // SAFETY: an open gamepad and our report.
                if unsafe { (self.api.send_gamepad_effect)(pad.gamepad, report.as_ptr().cast(), report.len() as c_int) } {
                    ds.output.delivered();
                } else {
                    ds.output.refused();
                    if !self.effect_refused {
                        self.effect_refused = true;
                        tracing::warn!(slot, "DualSense: SDL refused a report: {}", self.api.error());
                    }
                }
                continue;
            }
            let held = pad
                .rumble
                .filter(|(_, sent)| sent.elapsed() >= RUMBLE_RESEND)
                .map(|(speeds, _)| speeds);
            let Some(speeds @ (low, high)) = asked[slot].or(held) else {
                continue;
            };
            let stop = speeds == (0, 0);
            // SAFETY: an open gamepad.
            let sent = unsafe {
                (self.api.rumble_gamepad)(
                    pad.gamepad,
                    low,
                    high,
                    if stop { 0 } else { RUMBLE_HOLD_MS },
                )
            };
            if !sent && !self.rumble_refused {
                self.rumble_refused = true;
                tracing::warn!(
                    slot,
                    "host pads: SDL refused a rumble, the pad stays still: {}",
                    self.api.error()
                );
            }
            pad.rumble = (!stop).then(|| (speeds, Instant::now()));
        }
    }

    /// Closes the pads and stops SDL.
    fn stop(&mut self) {
        for pad in self.pads.iter_mut().filter_map(Option::take) {
            if let Some(ds) = &pad.dualsense {
                dualsense::closed(ds.path.as_ref());
            }
            // SAFETY: an open gamepad, closed once.
            unsafe { (self.api.close_gamepad)(pad.gamepad) };
        }
        // SAFETY: SDL's call, on the thread that started it.
        unsafe { (self.api.quit)() };
    }
}

/// The messages of this thread's windows: any window SDL made on it gets
/// them here, as an app's event loop would give them.
fn pump() {
    // SAFETY: room for a message; a message taken is handed on as is.
    unsafe {
        let mut message: MSG = std::mem::zeroed();
        while PeekMessageW(&mut message, std::ptr::null_mut(), 0, 0, PM_REMOVE) != 0 {
            TranslateMessage(&message);
            DispatchMessageW(&message);
        }
    }
}
