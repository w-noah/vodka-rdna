//! Intel XeSS super resolution in place of the title's FidelityFX upscaler:
//! the third answer of [`crate::dlss`], whose entry points pass a context
//! made for XeSS here. XeSS takes what DLSS takes (colour, depth, motion
//! vectors at the render size, the jitter in pixels, a reset), so a
//! dispatch is the title's FidelityFX description read as the DLSS path
//! reads it and recorded by Intel's runtime into the title's host list
//! where the dispatch stands.
//!
//! The runtime is Intel's `libxess.dll` (XeSS SDK, `xess.h`,
//! `xess_d3d12.h`), loaded by path from `xess\` beside `larp.exe`,
//! `larp.exe`'s own folder, or the folder `LARP_XESS_PATH` names. It runs
//! on any D3D12 card with shader model 6.4 (the DP4a path off Intel cards).
//!
//! What the SDK's guide (`xess_sr_developer_guide_english.md`) asks, and
//! how the title's description gives it:
//! - inputs in `NON_PIXEL_SHADER_RESOURCE`, the output in
//!   `UNORDERED_ACCESS`: the states the DLSS path puts them in
//!   ([`crate::dlss::input_resource`], [`crate::dlss::output_resource`]);
//!   the runtime records no barriers of its own on them.
//! - the jitter in pixels, in `[-0.5, 0.5]`, as applied to the projection
//!   (`[2][0] += Jx * 2 / W`, `[2][1] -= Jy * 2 / H`): FidelityFX's
//!   convention, passed as the title states it (`LARP_XESS_JITTER=negate`
//!   flips it, to look for a sign slip).
//! - motion vectors from the current frame to the last in pixels at the
//!   render size, scaled by `xessSetVelocityScale`: the description's
//!   motion vector scale.
//! - pre-exposed colour: the inverse of the pre-exposure as the exposure
//!   multiplier.
//! - the input size within the quality preset's range: the preset is
//!   picked from the title's largest render size against its output size
//!   ([`preset`]), and each dispatch passes its render size.
//!
//! The context is initialised at the first dispatch, when it is known
//! whether the title hands an exposure texture; its pipelines are built
//! (blocking) when the title makes its context, at its start or reset.

use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering::Relaxed};
use std::sync::{Arc, Mutex, OnceLock};

use windows::core::Interface;

use crate::object::This;

/// `xess_context_handle_t`.
type Handle = *mut c_void;

/// `xess_version_t`.
#[repr(C)]
#[derive(Default, Clone, Copy)]
struct Version {
    major: u16,
    minor: u16,
    patch: u16,
    reserved: u16,
}

/// `xess_d3d12_init_params_t` (packed to 8, as `repr(C)` lays it out).
#[repr(C)]
struct InitParams {
    output: [u32; 2],
    quality: i32,
    flags: u32,
    creation_node_mask: u32,
    visible_node_mask: u32,
    temp_buffer_heap: *mut c_void,
    buffer_heap_offset: u64,
    temp_texture_heap: *mut c_void,
    texture_heap_offset: u64,
    pipeline_library: *mut c_void,
}

/// `xess_d3d12_execute_params_t`.
#[repr(C)]
struct ExecuteParams {
    color: *mut c_void,
    velocity: *mut c_void,
    depth: *mut c_void,
    exposure_scale: *mut c_void,
    responsive_mask: *mut c_void,
    output: *mut c_void,
    jitter: [f32; 2],
    exposure: f32,
    reset_history: u32,
    input: [u32; 2],
    color_base: [u32; 2],
    velocity_base: [u32; 2],
    depth_base: [u32; 2],
    responsive_mask_base: [u32; 2],
    reserved0: [u32; 2],
    output_base: [u32; 2],
    descriptor_heap: *mut c_void,
    descriptor_heap_offset: u32,
}

const _: () = {
    assert!(std::mem::size_of::<InitParams>() == 64);
    assert!(std::mem::offset_of!(InitParams, temp_buffer_heap) == 24);
    assert!(std::mem::offset_of!(ExecuteParams, jitter) == 48);
    assert!(std::mem::offset_of!(ExecuteParams, input) == 64);
    assert!(std::mem::offset_of!(ExecuteParams, descriptor_heap) == 120);
    assert!(std::mem::size_of::<ExecuteParams>() == 136);
};

/// `xess_result_t`: success, and the warnings (above 0) that are not
/// failures.
const SUCCESS: i32 = 0;

/// `xess_init_flags_t`.
const HIGH_RES_MV: u32 = 1 << 0;
const INVERTED_DEPTH: u32 = 1 << 1;
const EXPOSURE_SCALE_TEXTURE: u32 = 1 << 2;
const LDR_INPUT_COLOR: u32 = 1 << 6;
const JITTERED_MV: u32 = 1 << 7;
const ENABLE_AUTOEXPOSURE: u32 = 1 << 8;

/// `FFX_UPSCALE_ENABLE_*` create flags of the title's description.
const FFX_HDR: u32 = 1 << 0;
const FFX_DISPLAY_RESOLUTION_MV: u32 = 1 << 1;
const FFX_MV_JITTERED: u32 = 1 << 2;
const FFX_DEPTH_INVERTED: u32 = 1 << 3;
const FFX_AUTO_EXPOSURE: u32 = 1 << 5;

/// `ffxReturnCode_t` values the title is answered with.
const FFX_OK: u32 = 0;
const FFX_ERROR: u32 = 1;

type GetVersion = unsafe extern "C" fn(*mut Version) -> i32;
type CreateContext = unsafe extern "C" fn(device: *mut c_void, context: *mut Handle) -> i32;
type BuildPipelines = unsafe extern "C" fn(Handle, library: *mut c_void, blocking: bool, flags: u32) -> i32;
type Init = unsafe extern "C" fn(Handle, *const InitParams) -> i32;
type Execute = unsafe extern "C" fn(Handle, list: *mut c_void, *const ExecuteParams) -> i32;
type DestroyContext = unsafe extern "C" fn(Handle) -> i32;
type SetPair = unsafe extern "C" fn(Handle, f32, f32) -> i32;
type SetOne = unsafe extern "C" fn(Handle, f32) -> i32;
type LogCallback = unsafe extern "C" fn(message: *const std::ffi::c_char, level: i32);
type SetLogging = unsafe extern "C" fn(Handle, level: i32, Option<LogCallback>) -> i32;

/// The runtime's exports.
struct Api {
    create: CreateContext,
    build: BuildPipelines,
    init: Init,
    execute: Execute,
    destroy: DestroyContext,
    velocity_scale: SetPair,
    exposure_multiplier: SetOne,
    logging: SetLogging,
}

static API: OnceLock<Api> = OnceLock::new();

/// The runtime's version, as `xessGetVersion` names it.
static VERSION: OnceLock<String> = OnceLock::new();

/// The version of the runtime [`prepare`] loaded, where it is ready.
pub fn version() -> Option<String> {
    if ready() { VERSION.get().cloned() } else { None }
}

/// Since the start: contexts made, refused, released; since the last
/// report: executions, failed ones, ones with nothing recorded.
static CREATED: AtomicU64 = AtomicU64::new(0);
static REFUSED: AtomicU64 = AtomicU64::new(0);
static DESTROYED: AtomicU64 = AtomicU64::new(0);
static EVALUATED: AtomicU64 = AtomicU64::new(0);
static FAILED: AtomicU64 = AtomicU64::new(0);
static SKIPPED: AtomicU64 = AtomicU64::new(0);

/// The library's file name.
const LIBRARY: &str = "libxess.dll";

/// The library to load: in the folder `LARP_XESS_PATH` names; without it,
/// the first of `xess\` beside `larp.exe` and `larp.exe`'s own folder that
/// holds one.
fn library_path() -> Result<String, String> {
    if let Some(folder) = std::env::var("LARP_XESS_PATH").ok().filter(|p| !p.trim().is_empty()) {
        return Ok(format!(r"{}\{LIBRARY}", folder.trim_end_matches(['\\', '/'])));
    }
    let program = std::env::current_exe().ok().and_then(|p| p.parent().map(|d| d.to_path_buf()));
    [program.as_ref().map(|p| p.join("xess")), program]
        .into_iter()
        .flatten()
        .map(|folder| folder.join(LIBRARY))
        .find(|file| file.is_file())
        .map(|file| file.display().to_string())
        .ok_or_else(|| format!("no {LIBRARY} in xess\\ beside larp.exe or beside larp.exe, and LARP_XESS_PATH unset"))
}

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(Some(0)).collect()
}

fn export(module: usize, name: &std::ffi::CStr) -> Result<usize, String> {
    use windows_sys::Win32::System::LibraryLoader::GetProcAddress;
    // SAFETY: a loaded module and a terminated name.
    match unsafe { GetProcAddress(module as _, name.as_ptr().cast()) } {
        Some(f) => Ok(f as usize),
        None => Err(format!("{LIBRARY} has no {}", name.to_string_lossy())),
    }
}

/// Loads the runtime once the host device is made and makes a context on
/// it to see that the card takes XeSS. Ok: the line to print; Err: why
/// XeSS is not used. Calling again returns the first answer.
pub fn prepare() -> Result<String, String> {
    static ANSWER: OnceLock<Result<String, String>> = OnceLock::new();
    // (asked before the host device is made: not answered for good, as
    // the next ask may come once it is)
    if ANSWER.get().is_none() && crate::host::host().is_none() {
        return Err("no host D3D12 device yet".to_owned());
    }
    ANSWER.get_or_init(load).clone()
}

/// XeSS can answer: [`prepare`] found the runtime and the card takes it.
/// The first call loads it (larp loads XeSS only once it is asked for, so
/// a run that never picks it never touches Intel's runtime).
pub fn ready() -> bool {
    prepare().is_ok()
}

/// The runtime is loaded (a [`prepare`] went well); never loads it.
pub fn loaded() -> bool {
    API.get().is_some()
}

fn load() -> Result<String, String> {
    use windows_sys::Win32::System::LibraryLoader::{LOAD_WITH_ALTERED_SEARCH_PATH, LoadLibraryExW};
    let host = crate::host::host().ok_or("no host D3D12 device")?;
    let path = library_path()?;
    let w = wide(&path);
    // SAFETY: a terminated path.
    let module = unsafe { LoadLibraryExW(w.as_ptr(), std::ptr::null_mut(), LOAD_WITH_ALTERED_SEARCH_PATH) };
    if module.is_null() {
        return Err(format!("{LIBRARY} at {path} did not load"));
    }
    let module = module as usize;
    let get_version = export(module, c"xessGetVersion")?;
    // SAFETY: the library's exports, of these signatures (`xess.h`,
    // `xess_d3d12.h`).
    let api = unsafe {
        Api {
            create: std::mem::transmute::<usize, CreateContext>(export(module, c"xessD3D12CreateContext")?),
            build: std::mem::transmute::<usize, BuildPipelines>(export(module, c"xessD3D12BuildPipelines")?),
            init: std::mem::transmute::<usize, Init>(export(module, c"xessD3D12Init")?),
            execute: std::mem::transmute::<usize, Execute>(export(module, c"xessD3D12Execute")?),
            destroy: std::mem::transmute::<usize, DestroyContext>(export(module, c"xessDestroyContext")?),
            velocity_scale: std::mem::transmute::<usize, SetPair>(export(module, c"xessSetVelocityScale")?),
            exposure_multiplier: std::mem::transmute::<usize, SetOne>(export(module, c"xessSetExposureMultiplier")?),
            logging: std::mem::transmute::<usize, SetLogging>(export(module, c"xessSetLoggingCallback")?),
        }
    };
    let mut version = Version::default();
    // SAFETY: the export, of this signature; it writes the version.
    let result = unsafe { std::mem::transmute::<usize, GetVersion>(get_version)(&mut version) };
    let version = if result == SUCCESS {
        format!("{}.{}.{}", version.major, version.minor, version.patch)
    } else {
        "?".to_owned()
    };
    // A context made and dropped: the runtime says here whether the card
    // takes XeSS (an unsupported device or driver is refused at once).
    let mut probe: Handle = std::ptr::null_mut();
    // SAFETY: the host device and an out pointer.
    let result = unsafe { (api.create)(host.device.as_raw(), &mut probe) };
    if result < SUCCESS || probe.is_null() {
        return Err(format!("XeSS {version} at {path} takes no context on this card ({})", result_name(result)));
    }
    // SAFETY: the context just made.
    unsafe { (api.destroy)(probe) };
    let _ = API.set(api);
    let _ = VERSION.set(version.clone());
    Ok(format!("XeSS {version} at {path}"))
}

fn result_name(result: i32) -> String {
    let name = match result {
        1 => "warning: nonexisting folder",
        2 => "warning: old driver",
        0 => "success",
        -1 => "unsupported device",
        -2 => "unsupported driver",
        -3 => "uninitialized",
        -4 => "invalid argument",
        -5 => "device out of memory",
        -6 => "device error",
        -7 => "not implemented",
        -8 => "invalid context",
        -9 => "operation in progress",
        -10 => "unsupported",
        -11 => "cannot load library",
        -12 => "wrong call order",
        _ => "unknown",
    };
    format!("{result}, {name}")
}

/// The runtime's messages, warnings and errors, into the log.
unsafe extern "C" fn log(message: *const std::ffi::c_char, level: i32) {
    if message.is_null() {
        return;
    }
    // SAFETY: a terminated string the runtime passes for the call.
    let text = unsafe { std::ffi::CStr::from_ptr(message) }.to_string_lossy();
    if level >= 3 {
        tracing::error!("XeSS: {text}");
    } else {
        tracing::warn!("XeSS: {text}");
    }
}

/// `xess_quality_settings_t` for a ratio of output to render size: the
/// preset whose range of input sizes (`xess_sr_developer_guide`, "Dynamic
/// Input Resolution", XeSS 1.3 and later) holds it, the tightest first.
fn preset(ratio: f32) -> (i32, &'static str) {
    match ratio {
        r if r <= 1.01 => (106, "native anti-aliasing"),
        r if r <= 1.35 => (105, "ultra quality plus"),
        r if r <= 1.51 => (104, "ultra quality"),
        r if r <= 1.71 => (103, "quality"),
        r if r <= 2.01 => (102, "balanced"),
        r if r <= 2.31 => (101, "performance"),
        _ => (100, "ultra performance"),
    }
}

/// A context of the runtime's, destroyed when the last list that recorded
/// with it has run (each holds a share).
struct Runtime {
    handle: Handle,
    /// What the context runs with, once initialised: its init flags, and
    /// the last velocity scale and exposure multiplier set.
    state: Mutex<State>,
}

#[derive(Default)]
struct State {
    initialised: Option<u32>,
    velocity_scale: [f32; 2],
    exposure_multiplier: f32,
    /// A dispatch since the context was initialised: the first resets the
    /// history.
    evaluated: bool,
}

// SAFETY: the runtime's context is used under `state`'s lock alone.
unsafe impl Send for Runtime {}
unsafe impl Sync for Runtime {}

impl Drop for Runtime {
    fn drop(&mut self) {
        if let Some(api) = API.get() {
            // SAFETY: a context the runtime made; no list that recorded
            // with it is still to run (each held a share).
            unsafe { (api.destroy)(self.handle) };
            DESTROYED.fetch_add(1, Relaxed);
        }
    }
}

/// The XeSS side of a context the title made: none where the runtime
/// refused it.
pub(crate) struct Context {
    runtime: Option<Arc<Runtime>>,
    /// The title's create flags, largest render size and output size.
    flags: u32,
    max_render: [u32; 2],
    output: [u32; 2],
    quality: i32,
}

/// The init flags for the title's create flags, with or without the
/// title's exposure texture.
fn init_flags(ffx_flags: u32, exposure_texture: bool) -> u32 {
    let mut flags = 0;
    if ffx_flags & FFX_HDR == 0 {
        flags |= LDR_INPUT_COLOR;
    }
    if ffx_flags & FFX_DISPLAY_RESOLUTION_MV != 0 {
        flags |= HIGH_RES_MV;
    }
    if ffx_flags & FFX_MV_JITTERED != 0 {
        flags |= JITTERED_MV;
    }
    if ffx_flags & FFX_DEPTH_INVERTED != 0 {
        flags |= INVERTED_DEPTH;
    }
    if exposure_texture && ffx_flags & FFX_AUTO_EXPOSURE == 0 {
        flags |= EXPOSURE_SCALE_TEXTURE;
    } else {
        flags |= ENABLE_AUTOEXPOSURE;
    }
    flags
}

/// `ffxCreateContext` for XeSS: a runtime context for the title's flags and
/// sizes (`ffxCreateContextDescUpscale`: flags at 0x10, the largest render
/// size at 0x14, the output size at 0x1C), its pipelines built now.
pub(crate) fn create(desc: *const u8) -> (Context, u32) {
    let read = |offset: usize| -> u32 {
        // SAFETY: a field of the title's description.
        unsafe { desc.add(offset).cast::<u32>().read_unaligned() }
    };
    let flags = read(0x10);
    let max_render = [read(0x14), read(0x18)];
    let output = [read(0x1C), read(0x20)];
    let ratio = (output[0] as f32 / max_render[0].max(1) as f32).max(output[1] as f32 / max_render[1].max(1) as f32);
    let (quality, quality_name) = preset(ratio);
    let mut ctx = Context { runtime: None, flags, max_render, output, quality };
    let refused = |why: String| {
        REFUSED.fetch_add(1, Relaxed);
        tracing::error!("XeSS: the title's upscaler context was not made: {why}; its dispatches record nothing");
    };
    let (Some(api), Some(host)) = (API.get(), crate::host::host()) else {
        refused("no XeSS runtime or host device".to_owned());
        return (ctx, FFX_ERROR);
    };
    let mut handle: Handle = std::ptr::null_mut();
    // SAFETY: the host device and an out pointer.
    let result = unsafe { (api.create)(host.device.as_raw(), &mut handle) };
    if result < SUCCESS || handle.is_null() {
        refused(format!("the runtime refused it ({})", result_name(result)));
        return (ctx, FFX_ERROR);
    }
    // SAFETY: the context just made; a callback that lives for the program.
    unsafe { (api.logging)(handle, 2, Some(log)) };
    let runtime = Arc::new(Runtime { handle, state: Mutex::new(State::default()) });
    CREATED.fetch_add(1, Relaxed);
    // The pipelines for the flags the first dispatch most likely asks (no
    // exposure texture where the title asks for auto exposure), built
    // before the title's first frame needs them.
    let predicted = init_flags(flags, flags & FFX_AUTO_EXPOSURE == 0);
    let started = std::time::Instant::now();
    // SAFETY: a context the runtime made, no pipeline library.
    let built = unsafe { (api.build)(handle, std::ptr::null_mut(), true, predicted) };
    tracing::info!(
        flags = format_args!("{flags:#x}"),
        max_render = format_args!("{}x{}", max_render[0], max_render[1]),
        output = format_args!("{}x{}", output[0], output[1]),
        preset = quality_name,
        pipelines = %result_name(built),
        build_ms = started.elapsed().as_millis() as u64,
        "XeSS: the title's upscaler context made"
    );
    ctx.runtime = Some(runtime);
    (ctx, FFX_OK)
}

fn once_failed(what: &str, result: i32) {
    FAILED.fetch_add(1, Relaxed);
    static SAID: AtomicBool = AtomicBool::new(false);
    if !SAID.swap(true, Relaxed) {
        tracing::error!(
            what,
            result = %result_name(result),
            "XeSS: a call failed; the title's upscaled picture is not written (said once; counted)"
        );
    }
}

/// What a dispatch hands XeSS, read from the title's description by
/// [`crate::dlss::dispatch`].
pub(crate) struct Dispatch {
    pub color: This,
    pub depth: This,
    pub vectors: This,
    pub exposure: This,
    /// The legacy state the title states it in, as [`Dispatch::output_state`].
    pub exposure_state: u32,
    pub reactive: This,
    pub output: This,
    pub output_state: u32,
    pub jitter: [f32; 2],
    pub vectors_scale: [f32; 2],
    pub render: [u32; 2],
    pub upscale: [u32; 2],
    pub pre_exposure: f32,
    pub reset: bool,
}

/// What neural rendering ([`crate::nr`]) is given of a dispatch, for the
/// title's create flags and the host's resources.
fn network_inputs(
    ffx_flags: u32,
    d: &Dispatch,
    output: *mut c_void,
    depth: *mut c_void,
    vectors: *mut c_void,
    exposure: *mut c_void,
) -> crate::nr::Inputs {
    crate::nr::Inputs {
        output,
        depth,
        vectors,
        exposure,
        render: d.render,
        upscale: d.upscale,
        vectors_scale: d.vectors_scale,
        pre_exposure: d.pre_exposure,
        reset: d.reset,
        hdr: ffx_flags & FFX_HDR != 0,
        auto_exposure: ffx_flags & FFX_AUTO_EXPOSURE != 0,
        depth_inverted: ffx_flags & FFX_DEPTH_INVERTED != 0,
        vectors_at_output: ffx_flags & FFX_DISPLAY_RESOLUTION_MV != 0,
    }
}

/// The jitter as passed: the title's, or flipped (`LARP_XESS_JITTER=negate`).
fn negate_jitter() -> bool {
    static NEGATE: OnceLock<bool> = OnceLock::new();
    *NEGATE.get_or_init(|| std::env::var("LARP_XESS_JITTER").as_deref() == Ok("negate"))
}

/// Records XeSS into the title's host list where its dispatch stands. Ok:
/// recorded (the list then holds the context's share); the caller does the
/// rest a recorded upscale is followed by.
pub(crate) fn dispatch(
    ctx: &Context,
    list: &crate::host::HostList,
    state: &mut crate::draw::State,
    d: &Dispatch,
) -> Result<(), ()> {
    let _zone = larp_tracy::zone!("upscaler: XeSS execute");
    let (Some(api), Some(runtime)) = (API.get(), ctx.runtime.as_ref()) else {
        SKIPPED.fetch_add(1, Relaxed);
        return Err(());
    };
    if d.upscale != ctx.output || d.render[0] > ctx.max_render[0] || d.render[1] > ctx.max_render[1] {
        SKIPPED.fetch_add(1, Relaxed);
        static SAID: AtomicBool = AtomicBool::new(false);
        if !SAID.swap(true, Relaxed) {
            tracing::warn!(
                render = format_args!("{}x{}", d.render[0], d.render[1]),
                upscale = format_args!("{}x{}", d.upscale[0], d.upscale[1]),
                made_for = format_args!(
                    "{}x{} to {}x{}",
                    ctx.max_render[0], ctx.max_render[1], ctx.output[0], ctx.output[1]
                ),
                "XeSS: a dispatch asks sizes the context was not made for; nothing recorded (said once; counted)"
            );
        }
        return Err(());
    }
    let found = (
        crate::dlss::input_resource(list, d.color),
        crate::dlss::input_resource(list, d.depth),
        crate::dlss::input_resource(list, d.vectors),
        crate::dlss::output_resource(list, d.output),
    );
    let (Some(color), Some(depth), Some(vectors), Some(output)) = found else {
        SKIPPED.fetch_add(1, Relaxed);
        static SAID: AtomicBool = AtomicBool::new(false);
        if !SAID.swap(true, Relaxed) {
            tracing::warn!(
                colour = found.0.is_some(),
                depth = found.1.is_some(),
                motion_vectors = found.2.is_some(),
                output = found.3.is_some(),
                "XeSS: a dispatch recorded nothing; a resource the title named has no host copy (false), and the \
                 output keeps what it had (said once; counted)"
            );
        }
        return Err(());
    };
    let exposure = crate::dlss::input_resource(list, d.exposure);
    let reactive = crate::dlss::input_resource(list, d.reactive);
    let hdr = ctx.flags & FFX_HDR != 0;
    let sharpen_src = crate::sharpen::prepare_dlss_target(output.as_raw(), hdr);
    let xess_out = sharpen_src.as_ref().map_or(output.as_raw(), |(r, _, _)| {
        list.keep(r);
        r.as_raw()
    });
    let mut s = runtime.state.lock().unwrap_or_else(|e| e.into_inner());
    let flags = match s.initialised {
        Some(flags) => flags,
        None => {
            let flags = init_flags(ctx.flags, exposure.is_some());
            let params = InitParams {
                output: ctx.output,
                quality: ctx.quality,
                flags,
                creation_node_mask: 1,
                visible_node_mask: 1,
                temp_buffer_heap: std::ptr::null_mut(),
                buffer_heap_offset: 0,
                temp_texture_heap: std::ptr::null_mut(),
                texture_heap_offset: 0,
                pipeline_library: std::ptr::null_mut(),
            };
            let memory = |when| {
                if let Some(host) = crate::host::host() {
                    host.log_video_memory(when);
                }
            };
            memory("right before the XeSS context is initialised");
            // SAFETY: a context the runtime made and parameters alive for
            // the call.
            let result = unsafe { (api.init)(runtime.handle, &params) };
            memory("right after the XeSS context is initialised");
            if result < SUCCESS {
                once_failed("initialising", result);
                return Err(());
            }
            tracing::info!(
                init_flags = format_args!("{flags:#x}"),
                exposure_texture = flags & EXPOSURE_SCALE_TEXTURE != 0,
                auto_exposure = flags & ENABLE_AUTOEXPOSURE != 0,
                result = %result_name(result),
                "XeSS: context initialised"
            );
            s.initialised = Some(flags);
            flags
        }
    };
    let scale = [
        if d.vectors_scale[0] == 0.0 { 1.0 } else { d.vectors_scale[0] },
        if d.vectors_scale[1] == 0.0 { 1.0 } else { d.vectors_scale[1] },
    ];
    if s.velocity_scale != scale {
        // SAFETY: an initialised context.
        unsafe { (api.velocity_scale)(runtime.handle, scale[0], scale[1]) };
        s.velocity_scale = scale;
    }
    let multiplier =
        if d.pre_exposure.is_finite() && d.pre_exposure > 0.0 { 1.0 / d.pre_exposure } else { 1.0 };
    if s.exposure_multiplier != multiplier {
        // SAFETY: an initialised context.
        unsafe { (api.exposure_multiplier)(runtime.handle, multiplier) };
        s.exposure_multiplier = multiplier;
    }
    let jitter = if negate_jitter() { [-d.jitter[0], -d.jitter[1]] } else { d.jitter };
    let exposure_texture = if flags & EXPOSURE_SCALE_TEXTURE != 0 {
        match exposure {
            Some(e) => e.as_raw(),
            None => {
                SKIPPED.fetch_add(1, Relaxed);
                static SAID: AtomicBool = AtomicBool::new(false);
                if !SAID.swap(true, Relaxed) {
                    tracing::warn!(
                        "XeSS: a dispatch without the exposure texture the context was initialised for recorded \
                         nothing (said once; counted)"
                    );
                }
                return Err(());
            }
        }
    } else {
        std::ptr::null_mut()
    };
    let params = ExecuteParams {
        color: color.as_raw(),
        velocity: vectors.as_raw(),
        depth: depth.as_raw(),
        exposure_scale: exposure_texture,
        responsive_mask: reactive.map_or(std::ptr::null_mut(), Interface::as_raw),
        output: xess_out,
        jitter,
        exposure: 1.0,
        reset_history: u32::from(d.reset || !s.evaluated),
        input: d.render,
        color_base: [0, 0],
        velocity_base: [0, 0],
        depth_base: [0, 0],
        responsive_mask_base: [0, 0],
        reserved0: [0, 0],
        output_base: [0, 0],
        descriptor_heap: std::ptr::null_mut(),
        descriptor_heap_offset: 0,
    };
    crate::cardzones::own(list, "layer: upscaler (XeSS)");
    // SAFETY: an initialised context, an open host list and live host
    // resources in the states the runtime asks.
    let result = unsafe { (api.execute)(runtime.handle, list.list.as_raw(), &params) };
    drop(s);
    // The runtime set its own heaps, root signature and pipeline.
    state.after_foreign(list);
    // The list's run needs the context: destroyed only after it.
    list.hold(Box::new(runtime.clone()));
    if result < SUCCESS {
        once_failed("executing", result);
        return Err(());
    }
    if let Some((src, strength, mode)) = sharpen_src {
        crate::sharpen::record_from(list, state, &src, output.as_raw(), hdr, strength, mode);
    }
    // On the sharpened picture, as after FSR, which sharpens its own.
    let recorded = crate::nr::after_upscaler(
        list,
        crate::nr::Named { resource: d.output, state: d.output_state },
        crate::nr::Named { resource: d.exposure, state: d.exposure_state },
        network_inputs(
            ctx.flags,
            d,
            output.as_raw(),
            depth.as_raw(),
            vectors.as_raw(),
            exposure.map_or(std::ptr::null_mut(), Interface::as_raw),
        ),
    );
    if recorded {
        state.after_foreign(list);
    }
    runtime.state.lock().unwrap_or_else(|e| e.into_inner()).evaluated = true;
    EVALUATED.fetch_add(1, Relaxed);
    Ok(())
}

/// The XeSS part of the upscaler's report line (diagnostics builds).
#[cfg(feature = "diagnostics")]
pub(crate) fn report(frames: f64) -> String {
    let per = |v: &AtomicU64| v.swap(0, Relaxed) as f64 / frames;
    format!(
        "XeSS {:.2} executed, {:.2} failed, {:.2} with nothing recorded; since the start {} contexts made, {} \
         destroyed, {} refused",
        per(&EVALUATED),
        per(&FAILED),
        per(&SKIPPED),
        CREATED.load(Relaxed),
        DESTROYED.load(Relaxed),
        REFUSED.load(Relaxed),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn presets_hold_the_title_ratios() {
        assert_eq!(preset(1.0).0, 106);
        assert_eq!(preset(1.0 / 0.77).0, 105); // ultra quality (0.77 -> 1.30x)
        assert_eq!(preset(1.5).0, 104); // quality, 2/3
        assert_eq!(preset(1.0 / 0.58).0, 102); // balanced
        assert_eq!(preset(2.0).0, 102); // performance, 1/2
        assert_eq!(preset(3.0).0, 100); // ultra performance, 1/3
    }

    #[test]
    fn flags_follow_the_title() {
        // The title's 0x29: HDR, inverted depth, auto exposure.
        assert_eq!(init_flags(0x29, false), INVERTED_DEPTH | ENABLE_AUTOEXPOSURE);
        assert_eq!(init_flags(0x29, true), INVERTED_DEPTH | ENABLE_AUTOEXPOSURE);
        assert_eq!(init_flags(FFX_DEPTH_INVERTED, true), LDR_INPUT_COLOR | INVERTED_DEPTH | EXPOSURE_SCALE_TEXTURE);
    }

    #[test]
    fn the_network_is_told_what_the_title_states() {
        let at = |n: usize| n as *mut c_void;
        let title = |n: usize| n as This;
        let d = Dispatch {
            color: title(1),
            depth: title(2),
            vectors: title(3),
            exposure: title(4),
            exposure_state: 0x40,
            reactive: title(5),
            output: title(6),
            output_state: 0x8,
            jitter: [0.25, -0.25],
            vectors_scale: [1280.0, 720.0],
            render: [1280, 720],
            upscale: [1920, 1080],
            pre_exposure: 2.0,
            reset: true,
        };
        // The title's 0x29: HDR, inverted depth, auto exposure.
        let i = network_inputs(0x29, &d, at(60), at(20), at(30), at(40));
        assert_eq!((i.output, i.depth, i.vectors, i.exposure), (at(60), at(20), at(30), at(40)), "the host's");
        assert_eq!((i.render, i.upscale), ([1280, 720], [1920, 1080]));
        assert_eq!((i.vectors_scale, i.pre_exposure, i.reset), ([1280.0, 720.0], 2.0, true));
        assert_eq!((i.hdr, i.depth_inverted, i.auto_exposure, i.vectors_at_output), (true, true, true, false));
        let i = network_inputs(FFX_DISPLAY_RESOLUTION_MV, &d, at(60), at(20), at(30), at(40));
        assert_eq!((i.hdr, i.depth_inverted, i.auto_exposure, i.vectors_at_output), (false, false, false, true));
    }
}
