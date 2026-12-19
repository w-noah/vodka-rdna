//! AMD FSR frame generation: the second of [`crate::dlssfg`]'s two
//! generators, through AMD's runtime ([`crate::ffx`]), which runs the newest
//! version the card has (FSR 4's frame generation on the cards that have
//! it, else FSR 3.1's frame interpolation). It generates one frame to each
//! of the title's.
//!
//! It is driven by hand (`frame-interpolation-api.md`, "Dispatch frame
//! generation"): AMD's replacement swap chain is not made, since
//! [`crate::dlssfg`] shows and paces the pictures itself. The configuration
//! and the preparation name `FFX_FRAMEGENERATION_FLAG_NO_SWAPCHAIN_CONTEXT_NOTIFY`
//! (the generation has no flags), which keeps the
//! context off the swap chain, as AMD's sample does where it has no
//! replacement swap chain (`fsrapirendermodule.cpp`).
//!
//! A frame of the title's is given to it by three calls, in the order FSR 4
//! requires (`frame-interpolation-ml.md`, "Call order"), all recorded at the
//! title's present on [`crate::dlssfg`]'s list, on the graphics queue
//! (no asynchronous work): the configuration; the preparation, with the
//! frame's depth, motion vectors, jitter and camera, as the title gives
//! them to its own FidelityFX upscaler; and the generation, with the
//! title's picture in and the frame before it out. The three name one
//! frame number, one more than the last frame's: any other step, or a
//! reset, starts the generation anew.
//!
//! The context is not thread-safe (`frame-interpolation-api.md`, "Thread
//! safety"): [`crate::dlssfg`] serializes its use, including the proxy's
//! Present, which calls back into the context.
//!
//! **AMD's swap chain** (`LARP_FSR_FG_PROXY=1`, launcher `FSR_FG_PROXY=1`):
//! the layer's swap chain is wrapped by AMD's frame generation swap chain
//! ([`wrap`]) when it is made. The context is then configured onto it, with
//! a generation callback and without `NO_SWAPCHAIN_CONTEXT_NOTIFY`; a frame
//! is given by the configuration and the preparation only, and the title's
//! own picture is presented at once: AMD's swap chain generates the frame
//! before it and shows both, paced by its own thread, as on Windows.

use std::ffi::c_void;
use std::sync::{Arc, Mutex, OnceLock};
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering::Relaxed};

use windows::Win32::Graphics::Direct3D12::{D3D12_VIEWPORT, ID3D12GraphicsCommandList, ID3D12Resource};
use windows::Win32::Graphics::Dxgi::Common::{DXGI_FORMAT, DXGI_FORMAT_R16G16B16A16_FLOAT};
use windows::core::Interface;

use crate::ffx::{self, Header, OK, Resource};

/// `FfxApiCreateContextFramegenerationFlags`.
const MOTION_VECTORS_AT_OUTPUT: u32 = 1 << 1;
const MOTION_VECTORS_JITTERED: u32 = 1 << 2;
const DEPTH_INVERTED: u32 = 1 << 3;
const HIGH_DYNAMIC_RANGE: u32 = 1 << 5;

/// `FFX_FRAMEGENERATION_FLAG_NO_SWAPCHAIN_CONTEXT_NOTIFY`.
const NO_SWAP_CHAIN: u32 = 1 << 3;

/// `FFX_FRAMEGENERATION_FLAG_DRAW_DEBUG_RESET_INDICATORS` and
/// `FFX_FRAMEGENERATION_FLAG_DRAW_DEBUG_VIEW`.
const DEBUG_RESETS: u32 = 1 << 1;
const DEBUG_VIEW: u32 = 1 << 2;

/// The runtime's own debug drawing, asked for by `LARP_FSR_FG_DEBUG`: `1`
/// (or `view`) the debug view in place of the generated picture (its
/// inputs: the motion vectors, the optical flow, the disocclusion), `resets`
/// the marks of a reset only. For finding whether the inputs are wrong where
/// the generated frames are.
fn debug_flags() -> u32 {
    static FLAGS: OnceLock<u32> = OnceLock::new();
    *FLAGS.get_or_init(|| {
        let asked = std::env::var("LARP_FSR_FG_DEBUG").unwrap_or_default().trim().to_ascii_lowercase();
        let flags = match asked.as_str() {
            "1" | "on" | "true" | "view" => DEBUG_VIEW | DEBUG_RESETS,
            "resets" => DEBUG_RESETS,
            _ => 0,
        };
        if flags != 0 {
            tracing::info!(flags = format_args!("{flags:#x}"), "FSR frame generation: the runtime's debug drawing on (LARP_FSR_FG_DEBUG)");
        }
        flags
    })
}

/// `FFX_FRAMEGENERATION_VERSION`: the headers these descriptions are from
/// (4.0.2).
const HEADERS_VERSION: u32 = (4 << 22) | 2;

/// `FfxApiBackbufferTransferFunction`.
const TRANSFER_SRGB: u32 = 0;
const TRANSFER_SCRGB: u32 = 2;

/// `ffxCreateContextDescFrameGeneration`.
#[repr(C)]
struct CreateDesc {
    header: Header,
    flags: u32,
    display: [u32; 2],
    max_render: [u32; 2],
    format: u32,
}

/// `ffxCreateContextDescFrameGenerationVersion`.
#[repr(C)]
struct CreateVersion {
    header: Header,
    version: u32,
}

/// `ffxOverrideVersion`.
#[repr(C)]
struct OverrideVersion {
    header: Header,
    id: u64,
}

/// The version id `LARP_FSR_FG_VERSION` asks for (`3.1`, `4.0`, `3.1.6`: the first version
/// the runtime offers whose name holds it), if it names one the card has. `None`: the
/// runtime picks the newest, as without the switch.
fn pinned_version() -> Option<(u64, String)> {
    static PINNED: std::sync::OnceLock<Option<(u64, String)>> = std::sync::OnceLock::new();
    PINNED
        .get_or_init(|| {
            let asked = std::env::var("LARP_FSR_FG_VERSION").ok().map(|v| v.trim().to_owned()).unwrap_or_default();
            let asked = if asked.is_empty() || asked.eq_ignore_ascii_case("default") {
                // Under AMD's swap chain, which takes 3.1 unless asked ([`wrap`]), the frame
                // generation of the same line: 4.0 on an RX 9070 XT took the card down there.
                if !proxy_asked() {
                    return None;
                }
                "3.1".to_owned()
            } else {
                asked
            };
            let offered = ffx::versions(ffx::CREATE_FRAMEGENERATION);
            let found = offered.iter().find(|(_, name)| name.contains(asked.as_str())).cloned();
            match &found {
                Some((_, name)) => tracing::info!(asked, version = %name, "FSR frame generation: version pinned by LARP_FSR_FG_VERSION"),
                None => tracing::warn!(
                    asked,
                    offered = ?offered.iter().map(|(_, n)| n.as_str()).collect::<Vec<_>>(),
                    "FSR frame generation: LARP_FSR_FG_VERSION names no version the card offers; the newest is taken"
                ),
            }
            found
        })
        .clone()
}

/// `ffxConfigureDescFrameGeneration`.
#[repr(C)]
struct Configure {
    header: Header,
    swap_chain: *mut c_void,
    present_callback: *const c_void,
    present_callback_context: *mut c_void,
    generation_callback: *const c_void,
    generation_callback_context: *mut c_void,
    enabled: bool,
    allow_async: bool,
    hudless: Resource,
    flags: u32,
    only_generated: bool,
    rect: [i32; 4],
    frame: u64,
}

/// `ffxDispatchDescFrameGenerationPrepareV2`.
#[repr(C)]
struct Prepare {
    header: Header,
    frame: u64,
    flags: u32,
    list: *mut c_void,
    render: [u32; 2],
    jitter: [f32; 2],
    vectors_scale: [f32; 2],
    frame_ms: f32,
    reset: bool,
    near: f32,
    far: f32,
    fov: f32,
    meters: f32,
    depth: Resource,
    vectors: Resource,
    position: [f32; 3],
    up: [f32; 3],
    right: [f32; 3],
    forward: [f32; 3],
}

/// `ffxDispatchDescFrameGeneration`.
#[repr(C)]
struct Generate {
    header: Header,
    list: *mut c_void,
    picture: Resource,
    outputs: [Resource; 4],
    count: u32,
    reset: bool,
    transfer: u32,
    luminance: [f32; 2],
    rect: [i32; 4],
    frame: u64,
}

/// `FfxApiEffectMemoryUsage` and `ffxQueryDescFrameGenerationGetGPUMemoryUsage`.
#[repr(C)]
#[derive(Default)]
struct MemoryUsage {
    total: u64,
    aliasable: u64,
}

#[repr(C)]
struct MemoryQuery {
    header: Header,
    usage: *mut MemoryUsage,
}

// The headers' layouts on x64.
const _: () = {
    assert!(std::mem::size_of::<Resource>() == 48);
    assert!(std::mem::size_of::<CreateDesc>() == 40);
    assert!(std::mem::size_of::<Configure>() == 144);
    assert!(std::mem::size_of::<Prepare>() == 232);
    assert!(std::mem::size_of::<Generate>() == 312);
};

/// The context's creation flags for these inputs and pictures; a context
/// is made again when they change.
pub(crate) fn flags(depth_inverted: bool, vectors_jittered: bool, vectors_at_output: bool, picture: DXGI_FORMAT) -> u32 {
    let mut flags = 0;
    for (on, flag) in [
        (depth_inverted, DEPTH_INVERTED),
        (vectors_jittered, MOTION_VECTORS_JITTERED),
        (vectors_at_output, MOTION_VECTORS_AT_OUTPUT),
        (hdr(picture), HIGH_DYNAMIC_RANGE),
    ] {
        if on {
            flags |= flag;
        }
    }
    flags
}

/// The swap chain's colour space is left at DXGI's default, which for a
/// half-float picture is linear scRGB: the one picture format of ours that
/// is high dynamic range.
fn hdr(picture: DXGI_FORMAT) -> bool {
    picture == DXGI_FORMAT_R16G16B16A16_FLOAT
}

/// The FSR input size and scene rectangle. With AMD's proxy the input is the
/// composited back buffer, which may be larger than the game's picture.
pub(crate) fn frame_geometry(
    picture: [u32; 2],
    proxy_display: Option<[u32; 2]>,
    viewport: Option<D3D12_VIEWPORT>,
) -> ([u32; 2], [i32; 4]) {
    let display = proxy_display.unwrap_or(picture);
    let [width, height] = display.map(|extent| extent as i32);
    let (Some(_), Some(vp)) = (proxy_display, viewport) else { return (display, [0, 0, width, height]) };
    let x = (vp.TopLeftX.round() as i32).clamp(0, width);
    let y = (vp.TopLeftY.round() as i32).clamp(0, height);
    let right = ((vp.TopLeftX + vp.Width).round() as i32).clamp(x, width);
    let bottom = ((vp.TopLeftY + vp.Height).round() as i32).clamp(y, height);
    (display, [x, y, right - x, bottom - y])
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn proxy_uses_composited_4k_buffer_for_1440p_scene() {
        let picture = [2560, 1440];
        let back_buffer = [3840, 2160];
        assert_eq!(frame_geometry(picture, Some(back_buffer), None), (back_buffer, [0, 0, 3840, 2160]));
        assert_eq!(frame_geometry(picture, None, None), (picture, [0, 0, 2560, 1440]));
    }

    #[test]
    fn proxy_rect_excludes_bars_from_the_composited_buffer() {
        let viewport = D3D12_VIEWPORT {
            TopLeftX: 491.5,
            TopLeftY: 0.0,
            Width: 2857.0,
            Height: 2160.0,
            MinDepth: 0.0,
            MaxDepth: 1.0,
        };
        assert_eq!(
            frame_geometry([2560, 1440], Some([3840, 2160]), Some(viewport)),
            ([3840, 2160], [492, 0, 2857, 2160])
        );
    }

    #[test]
    fn only_a_run_wide_off_keeps_amds_swap_chain_out() {
        assert!(generation_fixed_off(Some("off")));
        assert!(generation_fixed_off(Some(" OFF ")));
        assert!(generation_fixed_off(Some("0")));
        // Unset: the menu decides, and may turn it on later.
        assert!(!generation_fixed_off(None));
        for on in ["2x", "1", "2", "3", "4", ""] {
            assert!(!generation_fixed_off(Some(on)), "{on}");
        }
    }
}

/// `ffxCreateContextDescFrameGenerationSwapChainWrapDX12`.
#[repr(C)]
struct WrapDx12 {
    header: Header,
    swap_chain: *mut *mut c_void,
    queue: *mut c_void,
}

/// `ffxCreateContextDescFrameGenerationSwapChainVersionDX12`.
#[repr(C)]
struct SwapChainVersion {
    header: Header,
    version: u32,
}

/// `ffxDispatchDescFrameGenerationSwapChainWaitForPresentsDX12`.
#[repr(C)]
struct WaitForPresents {
    header: Header,
}

/// `FFX_FRAMEGENERATION_SWAPCHAIN_DX12_VERSION` (4.0.0).
const SWAP_CHAIN_VERSION: u32 = 4 << 22;

/// AMD's swap chain was asked for (`LARP_FSR_FG_PROXY`: `1`/`on` on, `0`/`off` off;
/// unset: on for AMD hosts so FSR FG presents and paces through AMD's native proxy, unless
/// frame generation is off for the whole run, [`generation_fixed_off`]).
pub(crate) fn proxy_asked() -> bool {
    static ASKED: OnceLock<Option<bool>> = OnceLock::new();
    let asked = *ASKED.get_or_init(|| match std::env::var("LARP_FSR_FG_PROXY").ok().as_deref().map(str::trim) {
        Some("1" | "on" | "true") => Some(true),
        Some("0" | "off" | "false") => Some(false),
        _ => None,
    });
    // Read once like LARP_FSR_FG_PROXY: the variable is fixed for the run.
    static FIXED_OFF: OnceLock<bool> = OnceLock::new();
    let fixed_off = || {
        *FIXED_OFF.get_or_init(|| {
            generation_fixed_off(std::env::var("LARP_FRAME_GENERATION").ok().as_deref())
        })
    };
    asked.unwrap_or_else(|| !fixed_off() && larp_shader::emit::host_is_amd())
}

/// `LARP_FRAME_GENERATION` (`var`) fixes frame generation off for the run (the launcher's safe
/// start sets `off`): the settings menu cannot turn it on, so AMD's swap chain would only stand
/// between the title and the screen with nothing to generate (#162). Any other value, or none,
/// leaves it to the menu, which may turn it on later.
fn generation_fixed_off(var: Option<&str>) -> bool {
    var.map(str::trim).is_some_and(|v| v == "0" || v.eq_ignore_ascii_case("off"))
}

/// The context of AMD's swap chain, once [`wrap`] made it (0: none). Kept
/// for the run: it owns the swap chain the layer presents to.
static SWAP_CONTEXT: AtomicUsize = AtomicUsize::new(0);

/// Whether the layer's swap chain is AMD's: FSR frame generation is then
/// given to it rather than generated and paced by the layer.
pub(crate) fn proxy() -> bool {
    SWAP_CONTEXT.load(Relaxed) != 0
}

/// Hands `swap_chain`, presenting on `queue`, to AMD's frame generation swap chain when it
/// was asked for and the runtime has one. AMD's runtime does not wrap: it releases the swap
/// chain it is given and makes a new one for the same window (FidelityFX SDK,
/// `ffxReplaceSwapchainForFrameinterpolationDX12`), which Windows allows only once no other
/// swap chain of the window lives. So the layer keeps no reference of its own: `Ok` is AMD's
/// swap chain; `Err(Some(_))` gives the layer's back untouched (not asked for, no runtime);
/// `Err(None)`: the runtime took it and failed, and the caller makes its own again.
pub(crate) fn wrap(
    swap_chain: windows::Win32::Graphics::Dxgi::IDXGISwapChain3,
    queue: &windows::Win32::Graphics::Direct3D12::ID3D12CommandQueue,
) -> Result<windows::Win32::Graphics::Dxgi::IDXGISwapChain3, Option<windows::Win32::Graphics::Dxgi::IDXGISwapChain3>> {
    use windows::Win32::Graphics::Dxgi::{IDXGISwapChain3, IDXGISwapChain4};
    if !proxy_asked() || proxy() {
        return Err(Some(swap_chain));
    }
    let Some(api) = ffx::api() else {
        tracing::warn!("FSR frame generation: AMD's swap chain was asked for, but there is no FidelityFX runtime");
        return Err(Some(swap_chain));
    };
    let Ok(four) = swap_chain.cast::<IDXGISwapChain4>() else { return Err(Some(swap_chain)) };
    drop(swap_chain);
    let offered = ffx::versions(ffx::CREATE_FGSWAPCHAIN_WRAP_DX12);
    let wanted = std::env::var("LARP_FSR_SWAPCHAIN_VERSION").ok().filter(|v| !v.trim().is_empty());
    let pick = match &wanted {
        Some(w) => offered.iter().find(|(_, name)| name.contains(w.trim())),
        // 3.1 unless asked: on an RX 9070 XT the 4.0 swap chain took the card down as its frame
        // generation context was made (a player's log, 4.5); 3.1.7 is the one tested.
        None => offered.iter().find(|(_, name)| name.starts_with('3')),
    };
    tracing::info!(
        offered = ?offered.iter().map(|(_, name)| name.as_str()).collect::<Vec<_>>(),
        picked = pick.map_or("the runtime's", |(_, name)| name.as_str()),
        "FSR frame generation: AMD's swap chain versions"
    );
    // The layer's only reference goes in; the runtime releases it, and on success leaves
    // its own swap chain there with one reference for us.
    let mut raw = four.into_raw();
    let mut version = SwapChainVersion {
        header: Header::new(ffx::CREATE_FGSWAPCHAIN_VERSION_DX12),
        version: SWAP_CHAIN_VERSION,
    };
    let mut override_version = OverrideVersion {
        header: Header { kind: ffx::OVERRIDE_VERSION, next: &mut version.header },
        id: pick.map_or(0, |(id, _)| *id),
    };
    let chained: *mut Header = if pick.is_some() { &mut override_version.header } else { &mut version.header };
    let mut desc = WrapDx12 {
        header: Header { kind: ffx::CREATE_FGSWAPCHAIN_WRAP_DX12, next: chained },
        swap_chain: &mut raw,
        queue: queue.as_raw(),
    };
    let mut handle: ffx::Context = std::ptr::null_mut();
    // SAFETY: descriptions that live until the call returns; a live swap chain and queue.
    let result = unsafe { (api.create)(&mut handle, &mut desc.header, std::ptr::null()) };
    if result != OK || handle.is_null() || raw.is_null() {
        // What `raw` holds now is not ours: the runtime released the layer's swap chain.
        tracing::warn!(result, "FSR frame generation: AMD's swap chain could not be made; the layer makes its own again");
        return Err(None);
    }
    // SAFETY: the one reference of ours, to the swap chain the call left there.
    let back = unsafe { IDXGISwapChain4::from_raw(raw) };
    SWAP_CONTEXT.store(handle as usize, Relaxed);
    let provider = ffx::provider(&mut handle).unwrap_or_else(|| "?".to_owned());
    tracing::info!(provider, "FSR frame generation: AMD's swap chain presents and paces the frames");
    back.cast::<IDXGISwapChain3>().map_err(|_| None)
}

/// AMD's swap chain calls this during Present to record frame generation
/// (`FfxApiFrameGenerationDispatchFunc`). The handle is the user context.
unsafe extern "C" fn generation_callback(params: *mut Header, context: *mut c_void) -> u32 {
    let Some(api) = ffx::api() else { return ffx::ERROR };
    let mut handle: ffx::Context = context;
    // SAFETY: the runtime's description and a live context of ours (the
    // swap chain is told to stop calling before it is destroyed).
    unsafe { (api.dispatch)(&mut handle, params) }
}

/// The title's UI planes and the layer's panels for one pair of presents.
pub(crate) struct PresentUi {
    pub planes: Vec<(ID3D12Resource, DXGI_FORMAT)>,
    pub panels: Option<crate::overlay::PreparedPanels>,
    pub size: [u32; 2],
    pub format: DXGI_FORMAT,
    pub viewport: Option<D3D12_VIEWPORT>,
}

static INTERFACE: Mutex<Option<Arc<PresentUi>>> = Mutex::new(None);

/// The interface drawn over AMD's swap chain's pictures from now on (none:
/// the pictures as they are).
pub(crate) fn set_interface(interface: Option<PresentUi>) {
    let interface = interface.filter(|ui| !ui.planes.is_empty() || ui.panels.is_some());
    *INTERFACE.lock().unwrap_or_else(|e| e.into_inner()) = interface.map(Arc::new);
}

fn wait_for_presents() -> Result<(), u32> {
    let mut swap = SWAP_CONTEXT.load(Relaxed) as ffx::Context;
    let Some(api) = ffx::api() else { return Err(ffx::ERROR) };
    let wait = WaitForPresents { header: Header::new(ffx::DISPATCH_FGSWAPCHAIN_WAIT_FOR_PRESENTS_DX12) };
    // SAFETY: the swap chain context is kept for the run.
    let result = unsafe { (api.dispatch)(&mut swap, &wait.header) };
    if result == OK { Ok(()) } else { Err(result) }
}

/// Finish outstanding reads before rewriting the title's planes or replacing
/// a panel snapshot. Unchanged panels can keep using the same immutable uploads.
pub(crate) fn finish_interface(panels: Option<&crate::overlay::PreparedPanels>) -> Result<(), u32> {
    let in_use = INTERFACE
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .as_ref()
        .is_some_and(|ui| !ui.planes.is_empty() || ui.panels.as_ref() != panels);
    if in_use {
        wait_for_presents()?;
        set_interface(None);
    }
    Ok(())
}

/// `ffxCallbackDescFrameGenerationPresent`.
#[repr(C)]
struct PresentParams {
    header: Header,
    device: *mut c_void,
    command_list: *mut c_void,
    current: Resource,
    current_ui: Resource,
    output: Resource,
    generated: bool,
    frame: u64,
}

const _: () = assert!(std::mem::size_of::<PresentParams>() == 192);

/// A D3D12 state for an `FfxApiResourceState`.
fn d3d12_state(state: u32) -> windows::Win32::Graphics::Direct3D12::D3D12_RESOURCE_STATES {
    use windows::Win32::Graphics::Direct3D12::*;
    let mut out = D3D12_RESOURCE_STATE_COMMON.0;
    for (bit, d3d) in [
        (1 << 1, D3D12_RESOURCE_STATE_UNORDERED_ACCESS),
        (1 << 2, D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE),
        (1 << 3, D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE),
        (1 << 4, D3D12_RESOURCE_STATE_COPY_SOURCE),
        (1 << 5, D3D12_RESOURCE_STATE_COPY_DEST),
        (1 << 6, D3D12_RESOURCE_STATE_INDIRECT_ARGUMENT),
        (1 << 8, D3D12_RESOURCE_STATE_RENDER_TARGET),
    ] {
        if state & bit != 0 {
            out |= d3d.0;
        }
    }
    D3D12_RESOURCE_STATES(out)
}

/// Render target views of our own for the present callback, which runs on
/// AMD's swap chain's thread and must not share the host's: a ring.
struct Views {
    heap: windows::Win32::Graphics::Direct3D12::ID3D12DescriptorHeap,
    start: usize,
    step: usize,
    next: AtomicUsize,
}

const VIEW_RING: usize = 16;

fn views(host: &crate::host::Host) -> Option<&'static Views> {
    use windows::Win32::Graphics::Direct3D12::*;
    static VIEWS: OnceLock<Option<Views>> = OnceLock::new();
    VIEWS
        .get_or_init(|| {
            let desc = D3D12_DESCRIPTOR_HEAP_DESC {
                Type: D3D12_DESCRIPTOR_HEAP_TYPE_RTV,
                NumDescriptors: VIEW_RING as u32,
                Flags: D3D12_DESCRIPTOR_HEAP_FLAG_NONE,
                NodeMask: 0,
            };
            // SAFETY: plain object creation on the host device.
            let heap: ID3D12DescriptorHeap = unsafe { host.device.CreateDescriptorHeap(&desc) }.ok()?;
            // SAFETY: as above.
            let start = unsafe { heap.GetCPUDescriptorHandleForHeapStart() }.ptr;
            let step = unsafe { host.device.GetDescriptorHandleIncrementSize(D3D12_DESCRIPTOR_HEAP_TYPE_RTV) } as usize;
            Some(Views { heap, start, step, next: AtomicUsize::new(0) })
        })
        .as_ref()
}

/// Every picture AMD's swap chain shows, real and generated alike (its present callback):
/// a line every 5 s with how many a second, the one count of the generated pictures there
/// is under it (the layer presents only the title's own).
fn count_shown() {
    static SINCE: std::sync::Mutex<Option<(std::time::Instant, u32)>> = std::sync::Mutex::new(None);
    let now = std::time::Instant::now();
    let mut held = SINCE.lock().unwrap_or_else(|e| e.into_inner());
    let (start, n) = held.get_or_insert((now, 0));
    *n += 1;
    let seconds = now.duration_since(*start).as_secs_f64();
    if seconds >= 5.0 {
        tracing::info!(
            "FSR frame generation: AMD's swap chain showed {:.1} pictures a second (real and generated)",
            f64::from(*n) / seconds
        );
        *held = Some((now, 0));
    }
}

/// AMD's swap chain calls this for every picture it shows, real or
/// generated (`FfxApiPresentCallbackFunc`), to put it into the buffer that
/// is presented: copied, with the interface drawn over it. Without it the
/// swap chain copies the picture as it is.
unsafe extern "C" fn present_callback(params: *mut PresentParams, _context: *mut c_void) -> u32 {
    use windows::Win32::Graphics::Direct3D12::*;
    count_shown();
    let Some(host) = crate::host::host() else { return ffx::ERROR };
    // SAFETY: the runtime's description, live through the call.
    let p = unsafe { &*params };
    // SAFETY: borrowed pointers the runtime gives for the call.
    let (Some(list), Some(current), Some(output)) = (unsafe {
        (
            ID3D12GraphicsCommandList::from_raw_borrowed(&p.command_list),
            ID3D12Resource::from_raw_borrowed(&p.current.resource),
            ID3D12Resource::from_raw_borrowed(&p.output.resource),
        )
    }) else {
        return ffx::ERROR;
    };
    let (current_state, output_state) = (d3d12_state(p.current.state), d3d12_state(p.output.state));
    let interface = INTERFACE.lock().unwrap_or_else(|e| e.into_inner()).clone();
    let out_size = [p.output.description.width, p.output.description.height];
    let interface = interface.filter(|i| i.size == out_size);
    let to = |resource: &ID3D12Resource, from: D3D12_RESOURCE_STATES, to: D3D12_RESOURCE_STATES| {
        if from != to {
            // SAFETY: an open list the runtime gave and its resources.
            unsafe { list.ResourceBarrier(&[crate::host::transition(resource, from, to)]) };
        }
    };
    to(current, current_state, D3D12_RESOURCE_STATE_COPY_SOURCE);
    to(output, output_state, D3D12_RESOURCE_STATE_COPY_DEST);
    // SAFETY: as above.
    unsafe { list.CopyResource(output, current) };
    let mut last = D3D12_RESOURCE_STATE_COPY_DEST;
    if let Some(interface) = interface.as_deref()
        && !interface.planes.is_empty()
        && let Some(views) = views(host)
    {
        to(output, last, D3D12_RESOURCE_STATE_RENDER_TARGET);
        last = D3D12_RESOURCE_STATE_RENDER_TARGET;
        let slot = views.next.fetch_add(1, Relaxed) % VIEW_RING;
        let target = D3D12_CPU_DESCRIPTOR_HANDLE { ptr: views.start + slot * views.step };
        // SAFETY: a slot of our own heap and the runtime's live buffer.
        unsafe { host.device.CreateRenderTargetView(output, None, target) };
        let _ = &views.heap;
        for (plane, viewed) in &interface.planes {
            crate::planes::record_to(host, list, target, interface.size, interface.format, plane, *viewed, true, interface.viewport);
        }
    }
    if let Some(panels) = interface.as_deref().and_then(|ui| ui.panels.as_ref()) {
        to(output, last, D3D12_RESOURCE_STATE_COPY_DEST);
        last = D3D12_RESOURCE_STATE_COPY_DEST;
        panels.record(list, output);
    }
    to(output, last, output_state);
    to(current, D3D12_RESOURCE_STATE_COPY_SOURCE, current_state);
    OK
}

/// A frame generation context of the runtime's.
pub(crate) struct Context {
    handle: ffx::Context,
    /// The swap chain it was configured onto under AMD's swap chain (0: none).
    configured_onto: AtomicUsize,
    /// The number of the next frame given to it.
    next: AtomicU64,
    /// The version the runtime runs for it, as it names it.
    pub(crate) provider: String,
    /// The card memory it took, in bytes (0: not said).
    pub(crate) memory: u64,
}

// SAFETY: the runtime's handle, used under [`crate::dlssfg`]'s lock.
unsafe impl Send for Context {}
// SAFETY: as above.
unsafe impl Sync for Context {}

impl Context {
    /// Detaches this context before presenting without prepared inputs or
    /// configuring another context on the same swap chain.
    pub(crate) fn pause_proxy(&self) {
        let onto = self.configured_onto.load(Relaxed);
        if onto == 0 {
            return;
        }
        let Some(api) = ffx::api() else { return };
        let off = Configure {
            header: Header::new(ffx::CONFIGURE_FRAMEGENERATION),
            swap_chain: onto as *mut c_void,
            present_callback: std::ptr::null(),
            present_callback_context: std::ptr::null_mut(),
            generation_callback: std::ptr::null(),
            generation_callback_context: std::ptr::null_mut(),
            enabled: false,
            allow_async: false,
            hudless: Resource::NONE,
            flags: 0,
            only_generated: false,
            rect: [0; 4],
            frame: self.next.load(Relaxed),
        };
        let mut handle = self.handle;
        // SAFETY: a live context and its swap chain, serialized with Present.
        let result = unsafe { (api.configure)(&mut handle, &off.header) };
        if result == OK {
            self.configured_onto.store(0, Relaxed);
        } else {
            tracing::warn!(result, "FSR frame generation: AMD's swap chain could not be disabled");
        }
        match wait_for_presents() {
            Ok(()) => set_interface(None),
            Err(result) => tracing::warn!(result, "FSR frame generation: AMD's presents could not be drained"),
        }
    }
}

impl Drop for Context {
    fn drop(&mut self) {
        self.pause_proxy();
        let Some(api) = ffx::api() else { return };
        // Every list of ours that named the context has run.
        // SAFETY: a context the runtime made.
        let result = unsafe { (api.destroy)(&mut self.handle, std::ptr::null()) };
        if result != OK {
            tracing::warn!(result, "FSR frame generation: the context could not be destroyed");
        }
    }
}

/// What one generation is given.
pub(crate) struct Frame<'a> {
    /// The swap chain the pictures are shown on.
    pub swap_chain: *mut c_void,
    /// Our copies of the frame's depth and motion vectors, in the state of
    /// a shader's read outside the pixel stage.
    pub depth: &'a ID3D12Resource,
    pub vectors: &'a ID3D12Resource,
    /// The title's picture, in the same state.
    pub picture: &'a ID3D12Resource,
    /// The generated picture in unordered access state. AMD's swap chain
    /// supplies its own output.
    pub output: Option<&'a ID3D12Resource>,
    /// The scene's rectangle within the input colour, in display pixels.
    pub rect: [i32; 4],
    pub format: DXGI_FORMAT,
    pub render: [u32; 2],
    /// As the title gives them to its upscaler: jitter in render pixels,
    /// the motion vectors' scale to pixels, the two plane distances in its
    /// order and the vertical field of view in radians.
    pub jitter: [f32; 2],
    pub vectors_scale: [f32; 2],
    pub planes: [f32; 2],
    pub fov: f32,
    pub frame_ms: f32,
    pub reset: bool,
    /// The camera in the world: its position and its unit axes.
    pub position: [f32; 3],
    pub up: [f32; 3],
    pub right: [f32; 3],
    pub forward: [f32; 3],
    /// The colour without the interface (`crate::hudless`), read by the
    /// configuration; none: the input stays empty.
    pub hudless: Option<&'a ID3D12Resource>,
}

impl Context {
    /// A context for pictures of `size` and `format`, from inputs of
    /// `render` at most, with creation `flags` ([`flags`]).
    pub(crate) fn make(size: [u32; 2], format: DXGI_FORMAT, render: [u32; 2], flags: u32) -> Result<Context, String> {
        let api = ffx::api().ok_or("no FidelityFX runtime")?;
        // One creation, with the chain made anew for it: the version of the headers, the
        // pinned version if any (`LARP_FSR_FG_VERSION`), the backend.
        let create = |pin: Option<u64>| -> Result<(u32, ffx::Context), String> {
            let mut backend = ffx::backend().ok_or("no host device")?;
            let mut over = OverrideVersion { header: Header { kind: ffx::OVERRIDE_VERSION, next: &mut backend.header }, id: pin.unwrap_or(0) };
            let after: *mut Header = if pin.is_some() { &mut over.header } else { &mut backend.header };
            let mut version = CreateVersion { header: Header { kind: ffx::CREATE_FRAMEGENERATION_VERSION, next: after }, version: HEADERS_VERSION };
            let mut desc = CreateDesc {
                header: Header { kind: ffx::CREATE_FRAMEGENERATION, next: &mut version.header },
                flags,
                display: size,
                max_render: render,
                format: ffx::surface_format(format),
            };
            let mut handle: ffx::Context = std::ptr::null_mut();
            // SAFETY: a chain of descriptions that live until the call returns;
            // no allocation callbacks.
            let result = unsafe { (api.create)(&mut handle, &mut desc.header, std::ptr::null()) };
            Ok((result, handle))
        };
        let pinned = pinned_version();
        let (mut result, mut handle) = create(pinned.as_ref().map(|(id, _)| *id))?;
        if pinned.is_some() && (result != OK || handle.is_null()) {
            // The pin refused: the runtime's own pick, as without the switch.
            tracing::warn!(result, "FSR frame generation: the pinned version was refused; made with the newest instead");
            (result, handle) = create(None)?;
        }
        if result != OK || handle.is_null() {
            return Err(format!("the context could not be made (FidelityFX {result})"));
        }
        let provider = ffx::provider(&mut handle).unwrap_or_else(|| "?".to_owned());
        let mut usage = MemoryUsage::default();
        let mut query = MemoryQuery { header: Header::new(ffx::QUERY_FRAMEGENERATION_GPU_MEMORY_USAGE), usage: &mut usage };
        // SAFETY: a context the runtime made; it writes the usage.
        let memory = if unsafe { (api.query)(&mut handle, &mut query.header) } == OK { usage.total } else { 0 };
        Ok(Context { handle, configured_onto: AtomicUsize::new(0), next: AtomicU64::new(0), provider, memory })
    }

    /// Records the generation of the frame before `f`'s picture on `list`;
    /// Err: the call that failed and its code.
    pub(crate) fn generate(&self, list: &ID3D12GraphicsCommandList, f: &Frame) -> Result<(), String> {
        let api = ffx::api().ok_or("no FidelityFX runtime")?;
        let frame = self.next.fetch_add(1, Relaxed);
        let mut handle = self.handle;
        // Under AMD's swap chain it generates and shows the frame itself:
        // the context goes onto it, with the callback that records the
        // generation, and only the configuration and preparation are ours.
        let onto = proxy();
        let own_flags = if onto { 0 } else { NO_SWAP_CHAIN } | debug_flags();
        let configure = Configure {
            header: Header::new(ffx::CONFIGURE_FRAMEGENERATION),
            swap_chain: f.swap_chain,
            // Under AMD's swap chain: the interface drawn over every
            // picture it shows, real or generated.
            present_callback: if onto { present_callback as *const c_void } else { std::ptr::null() },
            present_callback_context: std::ptr::null_mut(),
            generation_callback: if onto { generation_callback as *const c_void } else { std::ptr::null() },
            generation_callback_context: if onto { self.handle } else { std::ptr::null_mut() },
            enabled: true,
            allow_async: false,
            hudless: f.hudless.map_or(Resource::NONE, |t| ffx::resource(t, ffx::STATE_COMPUTE_READ)),
            flags: own_flags,
            only_generated: false,
            rect: f.rect,
            frame,
        };
        if onto {
            self.configured_onto.store(f.swap_chain as usize, Relaxed);
        }
        // SAFETY: a context the runtime made and a description that lives
        // until the call returns.
        let result = unsafe { (api.configure)(&mut handle, &configure.header) };
        if result != OK {
            return Err(format!("configuring returned FidelityFX {result}"));
        }
        let prepare = Prepare {
            header: Header::new(ffx::DISPATCH_FRAMEGENERATION_PREPARE_V2),
            frame,
            flags: own_flags,
            list: list.as_raw(),
            render: f.render,
            jitter: f.jitter,
            vectors_scale: f.vectors_scale.map(|v| if v == 0.0 { 1.0 } else { v }),
            frame_ms: f.frame_ms,
            reset: f.reset,
            near: f.planes[0],
            far: f.planes[1],
            fov: f.fov,
            // As AMD's sample: the runtime's own unit.
            meters: 0.0,
            depth: ffx::resource(f.depth, ffx::STATE_COMPUTE_READ),
            vectors: ffx::resource(f.vectors, ffx::STATE_COMPUTE_READ),
            position: f.position,
            up: f.up,
            right: f.right,
            forward: f.forward,
        };
        // SAFETY: as above; an open list of ours and live textures.
        let result = unsafe { (api.dispatch)(&mut handle, &prepare.header) };
        if result != OK {
            return Err(format!("the preparation returned FidelityFX {result}"));
        }
        if onto {
            return Ok(());
        }
        let output = f.output.ok_or("no output texture")?;
        let mut outputs = [Resource::NONE; 4];
        outputs[0] = ffx::resource(output, ffx::STATE_UNORDERED_ACCESS);
        let hdr = hdr(f.format);
        let generate = Generate {
            header: Header::new(ffx::DISPATCH_FRAMEGENERATION),
            list: list.as_raw(),
            picture: ffx::resource(f.picture, ffx::STATE_COMPUTE_READ),
            outputs,
            count: 1,
            reset: f.reset,
            // scRGB's 1.0 is 80 nits: a range of 0 to 80 leaves its values
            // as they are in the runtime's linear colour.
            transfer: if hdr { TRANSFER_SCRGB } else { TRANSFER_SRGB },
            luminance: if hdr { [0.0, 80.0] } else { [0.0, 0.0] },
            rect: f.rect,
            frame,
        };
        // SAFETY: as above.
        let result = unsafe { (api.dispatch)(&mut handle, &generate.header) };
        if result != OK {
            return Err(format!("the generation returned FidelityFX {result}"));
        }
        Ok(())
    }
}
