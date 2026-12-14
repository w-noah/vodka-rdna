use serde::Serialize;

use crate::presets::{self, MIN_AMD_DRIVER_STR};

#[derive(Clone, Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Hardware {
    pub gpu: Option<String>,
    pub vendor_id: Option<u32>,
    pub vram_bytes: Option<usize>,
    pub ram_bytes: Option<u64>,
    pub amd_driver: Option<String>,
    pub amd_driver_ok: bool,
    pub min_amd_driver: &'static str,
    pub max_preset: &'static str,
    pub logical_cores: usize,
    pub os: String,
}

#[cfg(windows)]
fn query_reg_output(args: &[&str]) -> Option<String> {
    let out = crate::process::command("reg.exe").args(args).output().ok()?;
    if !out.status.success() {
        return None;
    }
    Some(String::from_utf8_lossy(&out.stdout).into_owned())
}

#[cfg(windows)]
fn extract_reg_value(section: &str, name: &str) -> Option<String> {
    section.lines().find_map(|line| {
        let line = line.trim();
        let rest = line.strip_prefix(name)?;
        if !rest.starts_with(char::is_whitespace) {
            return None;
        }
        let rest = rest.trim_start();
        let (_kind, data) = rest.split_once(char::is_whitespace)?;
        let val = data.trim();
        (!val.is_empty()).then(|| val.to_owned())
    })
}

/// Reads the installed AMD Adrenalin software version (e.g. `"26.11.2"`) from Windows registry.
/// Prefers the display adapter subkey matching `gpu_name`, then any AMD display adapter subkey
/// (highest version), then `HKLM\SOFTWARE\AMD\CN`.
#[cfg(windows)]
pub fn detect_amd_driver(gpu_name: Option<&str>) -> Option<String> {
    const DISPLAY_CLASS: &str =
        r"HKLM\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}";

    let mut matched: Option<String> = None;
    let mut best_any: Option<((u32, u32, u32), String)> = None;

    if let Some(output) = query_reg_output(&["query", DISPLAY_CLASS, "/s", "/v", "RadeonSoftwareVersion"]) {
        let mut current_key = String::new();
        for line in output.lines() {
            let trimmed = line.trim();
            if trimmed.starts_with("HKEY_") {
                current_key = trimmed.to_owned();
                continue;
            }
            if let Some(ver) = extract_reg_value(trimmed, "RadeonSoftwareVersion") {
                if let Some(parsed) = presets::parse_amd_driver_version(&ver) {
                    if let Some(target_gpu) = gpu_name
                        && !current_key.is_empty()
                        && let Some(desc_out) =
                            query_reg_output(&["query", &current_key, "/v", "DriverDesc"])
                        && let Some(desc) = extract_reg_value(&desc_out, "DriverDesc")
                        && desc.eq_ignore_ascii_case(target_gpu)
                    {
                        matched = Some(ver.clone());
                    }
                    if best_any.as_ref().is_none_or(|(prev, _)| parsed > *prev) {
                        best_any = Some((parsed, ver));
                    }
                }
            }
        }
    }

    if matched.is_some() {
        return matched;
    }
    if let Some((_, ver)) = best_any {
        return Some(ver);
    }

    query_reg_output(&["query", r"HKLM\SOFTWARE\AMD\CN", "/v", "RadeonSoftwareVersion"])
        .and_then(|out| extract_reg_value(&out, "RadeonSoftwareVersion"))
}

#[cfg(not(windows))]
pub fn detect_amd_driver(_gpu_name: Option<&str>) -> Option<String> {
    None
}

#[cfg(windows)]
pub fn detect() -> Hardware {
    use windows::{
        Wdk::System::SystemServices::RtlGetVersion,
        Win32::{
            Graphics::Dxgi::{
                CreateDXGIFactory1, DXGI_ADAPTER_FLAG_SOFTWARE,
                DXGI_GPU_PREFERENCE_HIGH_PERFORMANCE, IDXGIAdapter1, IDXGIFactory1, IDXGIFactory6,
            },
            System::SystemInformation::{GlobalMemoryStatusEx, MEMORYSTATUSEX, OSVERSIONINFOW},
        },
        core::Interface,
    };

    let mut version = OSVERSIONINFOW {
        dwOSVersionInfoSize: std::mem::size_of::<OSVERSIONINFOW>() as u32,
        ..Default::default()
    };
    // DXGI fills the adapter descriptor and ntdll fills the sized version structure.
    let adapter = unsafe {
        CreateDXGIFactory1::<IDXGIFactory1>()
            .ok()
            .and_then(|factory| {
                let preferred = factory.cast::<IDXGIFactory6>().ok();
                (0..)
                    .map_while(|index| {
                        preferred
                            .as_ref()
                            .map_or_else(
                                || factory.EnumAdapters1(index),
                                |factory| {
                                    factory.EnumAdapterByGpuPreference::<IDXGIAdapter1>(
                                        index,
                                        DXGI_GPU_PREFERENCE_HIGH_PERFORMANCE,
                                    )
                                },
                            )
                            .ok()
                    })
                    .filter_map(|adapter| adapter.GetDesc1().ok())
                    .find(|desc| desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE.0 as u32 == 0)
            })
    };
    let ram_bytes = unsafe {
        let mut memory = MEMORYSTATUSEX {
            dwLength: std::mem::size_of::<MEMORYSTATUSEX>() as u32,
            ..Default::default()
        };
        GlobalMemoryStatusEx(&mut memory)
            .ok()
            .map(|()| memory.ullTotalPhys)
    };
    let os = if unsafe { RtlGetVersion(&mut version) }.is_ok() {
        let name = if version.dwBuildNumber >= 22000 {
            "Windows 11"
        } else {
            "Windows"
        };
        format!(
            "{name} · {}.{}.{}",
            version.dwMajorVersion, version.dwMinorVersion, version.dwBuildNumber
        )
    } else {
        "Windows".into()
    };
    let gpu = adapter.as_ref().map(|desc| {
        String::from_utf16_lossy(&desc.Description)
            .trim_end_matches('\0')
            .to_owned()
    });
    let vendor_id = adapter.as_ref().map(|desc| desc.VendorId);
    let vram_bytes = adapter.map(|desc| desc.DedicatedVideoMemory);
    let amd_driver = if vendor_id == Some(0x1002) {
        detect_amd_driver(gpu.as_deref())
    } else {
        None
    };
    let amd_driver_ok = if vendor_id == Some(0x1002) {
        amd_driver
            .as_deref()
            .is_some_and(presets::amd_driver_meets_minimum)
    } else {
        true
    };
    let vram_gb = vram_bytes.unwrap_or(0) as f64 / (1u64 << 30) as f64;
    let ram_gb = ram_bytes.unwrap_or(0) as f64 / (1u64 << 30) as f64;
    let max_preset = presets::max_unlocked_tier(vram_gb, ram_gb).id();

    Hardware {
        gpu,
        vendor_id,
        vram_bytes,
        ram_bytes,
        amd_driver,
        amd_driver_ok,
        min_amd_driver: MIN_AMD_DRIVER_STR,
        max_preset,
        logical_cores: std::thread::available_parallelism().map_or(1, usize::from),
        os,
    }
}

#[cfg(not(windows))]
pub fn detect() -> Hardware {
    Hardware {
        gpu: None,
        vendor_id: None,
        vram_bytes: None,
        ram_bytes: None,
        amd_driver: None,
        amd_driver_ok: true,
        min_amd_driver: MIN_AMD_DRIVER_STR,
        max_preset: presets::Tier::Low.id(),
        logical_cores: std::thread::available_parallelism().map_or(1, usize::from),
        os: std::env::consts::OS.to_owned(),
    }
}
