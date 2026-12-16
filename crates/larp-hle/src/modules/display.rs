//! The display and what the system shell does for a title: HDR mode, screen
//! timeout deferrals, launching URIs, screenshots.
#![allow(clippy::not_unsafe_ptr_arg_deref)]

use std::ffi::{c_char, c_void};

use super::xgameruntime::{
    Guid, HRESULT, Interface, Methods, NOT_SUPPORTED, Object, add_ref, missing, put, text,
};

/// HDR mode; asked for with this interface id since 2020.
pub const HDR_PROVIDER: Guid = Guid::new(
    0x03f0_fe74,
    0xfdd9,
    0x4e5c,
    [0xb6, 0x30, 0xf9, 0x33, 0x9c, 0x47, 0xac, 0xc5],
);
pub const HDR_IID: Guid = Guid::new(
    0x35f0_7670,
    0x706e,
    0x4bfb,
    [0x94, 0x76, 0x09, 0x07, 0x98, 0xc5, 0xeb, 0xf3],
);
/// Launching URIs and screen timeout deferrals; the interface id is the
/// provider's.
pub const SHELL: Guid = Guid::new(
    0x1b33_9674,
    0x328d,
    0x4283,
    [0xa2, 0x00, 0x31, 0x71, 0xf1, 0x8d, 0x36, 0x39],
);
/// Screenshots and clips.
pub const CAPTURE_PROVIDER: Guid = Guid::new(
    0xa4f1_aee2,
    0x4bf1,
    0x4485,
    [0xb0, 0x08, 0xa7, 0xc2, 0x6d, 0x52, 0xac, 0x27],
);
/// As the title (2026) asks for it; it calls 0x28 (take a
/// screenshot) with the public API's arguments.
pub const CAPTURE_IID_2026: Guid = Guid::new(
    0x22e6_72d7,
    0xb4e3,
    0x406c,
    [0xbd, 0x50, 0x8f, 0x0d, 0x25, 0x23, 0x6f, 0x9e],
);

pub static HDR_OBJECT: Object = Object::new("hdr", &HDR_VTABLE);
pub static SHELL_OBJECT: Object = Object::new("shell", &SHELL_VTABLE);
pub static CAPTURE_OBJECT: Object = Object::new("capture", &CAPTURE_VTABLE);

pub const INTERFACES: &[Interface] = &[
    (HDR_PROVIDER, HDR_IID, &HDR_OBJECT),
    (SHELL, SHELL, &SHELL_OBJECT),
    (CAPTURE_PROVIDER, CAPTURE_IID_2026, &CAPTURE_OBJECT),
];

type This = *const Object;

/// 1: enabled (HDR10 when `hdr = on` / `LARP_HDR=1` and the Windows display is in HDR),
/// 2: disabled (SDR).
extern "system" fn try_enable_hdr(_: This, preference: u32, info: *mut c_void) -> u32 {
    if let Some([min, max, max_full]) = larp_gpu::hdr::display_info() {
        if !info.is_null() {
            // XDisplayHdrModeInfo: { f32 minToneMapLuminance, maxToneMapLuminance, maxFullFrameToneMapLuminance }
            // SAFETY: title-provided out struct of 3 f32s.
            unsafe {
                info.cast::<[f32; 3]>().write([min, max, max_full]);
            }
        }
        tracing::info!(preference, min, max, max_full, "HDR mode: enabled (HDR10)");
        return 1;
    }
    tracing::debug!(preference, "HDR mode: disabled (SDR presentation)");
    2
}

/// Nothing launches URIs for the title: no store, browser or console app
/// exists here, and the console's are online services.
extern "system" fn launch_uri(_: This, _user: *const c_void, uri: *const c_char) -> HRESULT {
    tracing::debug!(uri = text(uri).unwrap_or_default(), "URI: not launched");
    NOT_SUPPORTED
}

/// A deferral keeps the host display on, as on the console, through a
/// power request; the handle is that request.
extern "system" fn acquire_deferral(_: This, out: *mut *mut c_void) -> HRESULT {
    use windows_sys::Win32::System::Power::{
        PowerCreateRequest, PowerRequestDisplayRequired, PowerSetRequest,
    };
    use windows_sys::Win32::System::Threading::{
        POWER_REQUEST_CONTEXT_SIMPLE_STRING, REASON_CONTEXT,
    };
    if out.is_null() {
        return super::xasync::E_INVALIDARG;
    }
    let mut reason: Vec<u16> = "Title display deferral\0".encode_utf16().collect();
    let mut context = REASON_CONTEXT {
        Flags: POWER_REQUEST_CONTEXT_SIMPLE_STRING,
        ..Default::default()
    };
    context.Reason.SimpleReasonString = reason.as_mut_ptr();
    // SAFETY: a valid context; the string is copied by the call.
    let request = unsafe { PowerCreateRequest(&context) };
    if request as isize == -1 {
        return last_error();
    }
    // SAFETY: the request we just created.
    if unsafe { PowerSetRequest(request, PowerRequestDisplayRequired) } == 0 {
        let hr = last_error();
        // SAFETY: as above; not handed out.
        unsafe { windows_sys::Win32::Foundation::CloseHandle(request) };
        return hr;
    }
    put(out, request)
}

extern "system" fn close_deferral(_: This, handle: *mut c_void) {
    use windows_sys::Win32::Foundation::CloseHandle;
    use windows_sys::Win32::System::Power::{PowerClearRequest, PowerRequestDisplayRequired};
    if !handle.is_null() {
        // SAFETY: a request from `acquire_deferral`.
        unsafe {
            PowerClearRequest(handle, PowerRequestDisplayRequired);
            CloseHandle(handle);
        }
    }
}

fn last_error() -> HRESULT {
    // SAFETY: no preconditions.
    let code = unsafe { windows_sys::Win32::Foundation::GetLastError() };
    (0x8007_0000 | (code & 0xffff)) as i32
}

/// `XAppCaptureTakeScreenshotResult`; 250 is the header's
/// `APPCAPTURE_MAX_LOCALID_LENGTH`.
#[repr(C)]
struct Screenshot {
    local_id: [u8; 250],
    /// `XAppCaptureScreenshotFormatFlag`: 1 SDR, 2 HDR.
    formats: u16,
}
const _: () = assert!(size_of::<Screenshot>() == 252);

impl Screenshot {
    fn new(id: &str) -> Self {
        let mut local_id = [0; 250];
        let n = id.len().min(local_id.len() - 1);
        local_id[..n].copy_from_slice(&id.as_bytes()[..n]);
        Self {
            local_id,
            formats: 1,
        }
    }
}

/// `Grand Theft Auto VI` in the user's pictures folder.
fn screenshots_folder() -> Option<std::path::PathBuf> {
    use windows::Win32::System::Com::CoTaskMemFree;
    use windows::Win32::UI::Shell::{FOLDERID_Pictures, KF_FLAG_DEFAULT, SHGetKnownFolderPath};
    // SAFETY: a plain query; the string is ours to free.
    let pictures = unsafe {
        let path = SHGetKnownFolderPath(&FOLDERID_Pictures, KF_FLAG_DEFAULT, None).ok()?;
        let text = path.to_string();
        CoTaskMemFree(Some(path.0.cast()));
        text.ok()?
    };
    let folder = std::path::Path::new(&pictures).join("Grand Theft Auto VI");
    std::fs::create_dir_all(&folder).ok()?;
    Some(folder)
}

/// The next presented frame, saved in [`screenshots_folder`].
// shortcut: the title is told yes before the file is written, and cannot
// read the picture back (the screenshot streams are `missing`); needed if
// the log names one of those slots. 8-bit frames only: with HDR on, the
// layer warns and saves nothing.
extern "system" fn take_screenshot(_: This, _user: *const c_void, result: *mut c_void) -> HRESULT {
    if result.is_null() {
        return super::xasync::E_INVALIDARG;
    }
    let Some(folder) = screenshots_folder() else {
        tracing::warn!("screenshot: not taken; no pictures folder");
        return NOT_SUPPORTED;
    };
    let mut t = windows_sys::Win32::Foundation::SYSTEMTIME::default();
    // SAFETY: a plain query into a structure of ours.
    unsafe { windows_sys::Win32::System::SystemInformation::GetLocalTime(&mut t) };
    let id = format!(
        "{:04}-{:02}-{:02}_{:02}-{:02}-{:02}-{:03}",
        t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond, t.wMilliseconds
    );
    let path = folder.join(format!("{id}.png"));
    tracing::info!(path = %path.display(), "screenshot: the next frame is saved");
    larp_gpu::capture::shoot(path);
    put(result.cast(), Screenshot::new(&id))
}

static HDR_VTABLE: Methods<5> = Methods([
    missing::<0> as *const (),
    add_ref as *const (),
    add_ref as *const (),
    missing::<3> as *const (),
    try_enable_hdr as *const (), // 0x20
]);

static SHELL_VTABLE: Methods<6> = Methods([
    missing::<0> as *const (),
    add_ref as *const (),
    add_ref as *const (),
    launch_uri as *const (),       // 0x18
    acquire_deferral as *const (), // 0x20
    close_deferral as *const (),   // 0x28
]);

static CAPTURE_VTABLE: Methods<14> = Methods([
    missing::<0> as *const (),
    add_ref as *const (),
    add_ref as *const (),
    missing::<3> as *const (),    // 0x18 diagnostic screenshot
    missing::<4> as *const (),    // 0x20 diagnostic clip
    take_screenshot as *const (), // 0x28
    // Named in the log if the title calls on after a screenshot.
    missing::<6> as *const (),
    missing::<7> as *const (),
    missing::<8> as *const (),
    missing::<9> as *const (),
    missing::<10> as *const (),
    missing::<11> as *const (),
    missing::<12> as *const (),
    missing::<13> as *const (),
]);

#[cfg(test)]
mod tests {
    use super::Screenshot;

    #[test]
    fn a_screenshots_id_is_cut_and_ends_in_nul() {
        assert_eq!(&Screenshot::new("abc").local_id[..4], b"abc\0");
        let long = Screenshot::new(&"x".repeat(400));
        assert_eq!(
            (long.local_id[248], long.local_id[249], long.formats),
            (b'x', 0, 1)
        );
    }
}
