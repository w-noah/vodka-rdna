//! PC Setup: checks of the PC that the usual crashes and slowdowns come from
//! (pagefile, NVIDIA shader heap profile, GPU choice, hardware scheduling,
//! driver, game files, remappers and overlays, RAM and disk), each with its
//! fix where one can be applied from here, and the import of saves from a
//! LarpCity install.
//!
//! The graphics preset by VRAM is decided here ([`recommended_preset`]) but
//! applied by the frontend, which owns the launcher config and settings.ini.

use std::{
    fs,
    path::{Path, PathBuf},
    time::SystemTime,
};

use anyhow::{Context, Result, bail};
use serde::Serialize;

use crate::{config::Config, process::command};

include!(concat!(env!("OUT_DIR"), "/shipped_shaders.rs"));

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub enum Status {
    Ok,
    Warn,
    Bad,
    Info,
}

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Check {
    pub id: &'static str,
    pub title: &'static str,
    pub status: Status,
    pub detail: String,
    /// Label of the button that fixes it, when it can be fixed from here.
    pub fix: Option<&'static str>,
    /// The fix asks for administrator rights (one UAC prompt).
    pub admin: bool,
    /// The fix takes effect after a restart of Windows.
    pub reboot: bool,
}

impl Check {
    fn new(id: &'static str, title: &'static str, status: Status, detail: impl Into<String>) -> Self {
        Self { id, title, status, detail: detail.into(), fix: None, admin: false, reboot: false }
    }
    fn fix(mut self, label: &'static str, admin: bool, reboot: bool) -> Self {
        if self.status != Status::Ok {
            self.fix = Some(label);
            self.admin = admin;
            self.reboot = reboot;
        }
        self
    }
}

/// Recommended console profile and texture detail for a card with
/// `vram_gb` GB: Series S up to 10 GB, textures two levels down up to 6 GB,
/// Series X from 11 GB (its draw distance, shadows and GI; as ReVIve picks it)
/// (suggested, never forced: the Setup tab applies it on request).
pub fn recommended_preset(vram_gb: f64) -> Option<(&'static str, &'static str)> {
    if vram_gb <= 0.0 {
        None
    } else if vram_gb < 7.0 {
        Some(("series-s", "2 levels down"))
    } else if vram_gb < 11.0 {
        Some(("series-s", "default"))
    } else {
        Some(("series-x", "default"))
    }
}

// ---------------------------------------------------------------------------
// Small Windows readers, through the tools every Windows has (reg, tasklist).
// ---------------------------------------------------------------------------

fn run(program: &str, args: &[&str]) -> Option<String> {
    let out = command(program).args(args).output().ok()?;
    Some(String::from_utf8_lossy(&out.stdout).into_owned())
}

/// The data of value `name` under `key` as `reg query` prints it.
fn reg_value(key: &str, name: &str) -> Option<String> {
    let text = run("reg.exe", &["query", key, "/v", name])?;
    parse_reg_value(&text, name)
}

fn parse_reg_value(text: &str, name: &str) -> Option<String> {
    text.lines().find_map(|line| {
        let line = line.trim();
        let rest = line.strip_prefix(name)?;
        let rest = rest.trim_start();
        let (_kind, data) = rest.split_once(char::is_whitespace)?;
        Some(data.trim().to_owned())
    })
}

fn dword(data: &str) -> Option<u32> {
    u32::from_str_radix(data.trim().trim_start_matches("0x"), 16).ok()
}

/// Lower-case image names of the running processes.
fn processes() -> Vec<String> {
    run("tasklist.exe", &["/FO", "CSV", "/NH"])
        .unwrap_or_default()
        .lines()
        .filter_map(|l| l.trim().strip_prefix('"')?.split('"').next().map(str::to_ascii_lowercase))
        .collect()
}

/// Runs `script` in an elevated PowerShell (one UAC prompt) and waits for it.
fn elevated_powershell(script: &str) -> Result<()> {
    let inner = script.replace('\'', "''");
    let outer = format!(
        "$p = Start-Process powershell.exe -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ArgumentList '-NoProfile','-NonInteractive','-Command','{inner}'; exit $p.ExitCode"
    );
    let status = command("powershell.exe")
        .args(["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command", &outer])
        .status()
        .context("Starting PowerShell")?;
    if !status.success() {
        bail!("The change was not made (administrator approval canceled or failed).");
    }
    Ok(())
}

// ---------------------------------------------------------------------------
// Hardware facts
// ---------------------------------------------------------------------------

#[derive(Debug, Default)]
struct Facts {
    gpu: String,
    vendor: u32,
    vram_gb: f64,
    /// NVIDIA's driver version (e.g. 572.16), from the user-mode driver version.
    nvidia_driver: Option<(u32, u32)>,
    /// AMD Adrenalin driver version (e.g. "26.11.2"), from Windows registry.
    amd_driver: Option<String>,
    /// Hardware (non-software) adapters.
    adapters: usize,
    ram_gb: f64,
}

#[cfg(windows)]
fn facts() -> Facts {
    use windows::Win32::{
        Graphics::Dxgi::{CreateDXGIFactory1, DXGI_ADAPTER_FLAG_SOFTWARE, IDXGIAdapter1, IDXGIDevice, IDXGIFactory1, IDXGIFactory6, DXGI_GPU_PREFERENCE_HIGH_PERFORMANCE},
        System::SystemInformation::{GlobalMemoryStatusEx, MEMORYSTATUSEX},
    };
    use windows::core::Interface;
    let mut facts = Facts::default();
    // SAFETY: plain DXGI queries; the descriptors are filled by DXGI.
    unsafe {
        if let Ok(factory) = CreateDXGIFactory1::<IDXGIFactory1>() {
            let mut adapters: Vec<IDXGIAdapter1> = Vec::new();
            if let Ok(f6) = factory.cast::<IDXGIFactory6>() {
                let mut i = 0;
                while let Ok(a) = f6.EnumAdapterByGpuPreference::<IDXGIAdapter1>(i, DXGI_GPU_PREFERENCE_HIGH_PERFORMANCE) {
                    adapters.push(a);
                    i += 1;
                }
            } else {
                let mut i = 0;
                while let Ok(a) = factory.EnumAdapters1(i) {
                    adapters.push(a);
                    i += 1;
                }
            }
            let hardware: Vec<_> = adapters
                .into_iter()
                .filter_map(|a| a.GetDesc1().ok().map(|d| (a, d)))
                .filter(|(_, d)| d.Flags & DXGI_ADAPTER_FLAG_SOFTWARE.0 as u32 == 0)
                // Real GPUs only: virtual display adapters (Parsec, remote
                // desktop) have no video memory and are no choice for a game.
                .filter(|(_, d)| d.DedicatedVideoMemory > 0 || matches!(d.VendorId, 0x10de | 0x1002 | 0x8086))
                .collect();
            facts.adapters = hardware.len();
            if let Some((adapter, desc)) = hardware.first() {
                facts.gpu = String::from_utf16_lossy(&desc.Description).trim_end_matches('\0').to_owned();
                facts.vendor = desc.VendorId;
                facts.vram_gb = desc.DedicatedVideoMemory as f64 / (1u64 << 30) as f64;
                if desc.VendorId == 0x10de {
                    if let Ok(umd) = adapter.CheckInterfaceSupport(&IDXGIDevice::IID) {
                        facts.nvidia_driver = Some(nvidia_version(umd as u64));
                    }
                } else if desc.VendorId == 0x1002 {
                    facts.amd_driver = crate::hardware::detect_amd_driver(Some(&facts.gpu));
                }
            }
        }
        let mut memory = MEMORYSTATUSEX { dwLength: std::mem::size_of::<MEMORYSTATUSEX>() as u32, ..Default::default() };
        if GlobalMemoryStatusEx(&mut memory).is_ok() {
            facts.ram_gb = memory.ullTotalPhys as f64 / (1u64 << 30) as f64;
        }
    }
    facts
}

#[cfg(not(windows))]
fn facts() -> Facts {
    Facts::default()
}

/// NVIDIA's version from the user-mode driver version `a.b.c.d` (e.g.
/// 32.0.15.7216 → 572.16): the last digit of `c` and the four of `d`.
fn nvidia_version(umd: u64) -> (u32, u32) {
    let c = ((umd >> 16) & 0xffff) as u32;
    let d = (umd & 0xffff) as u32;
    let joined = (c % 10) * 10000 + d;
    (joined / 100, joined % 100)
}

/// The oldest NVIDIA driver the Setup tab is happy with.
const MIN_NVIDIA_DRIVER: (u32, u32) = (572, 16);

// ---------------------------------------------------------------------------
// Checks
// ---------------------------------------------------------------------------

const MEMORY_KEY: &str = r"HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management";
const GRAPHICS_KEY: &str = r"HKLM\SYSTEM\CurrentControlSet\Control\GraphicsDrivers";
const GPU_PREFS_KEY: &str = r"HKCU\Software\Microsoft\DirectX\UserGpuPreferences";

/// How the pagefile is set, from the `PagingFiles` value.
#[derive(Debug, PartialEq)]
enum Pagefile {
    None,
    /// System managed (on some drive, or on all of them).
    Managed,
    /// Fixed sizes: the largest maximum in MB.
    Custom(u64),
}

fn parse_pagefile(data: &str) -> Pagefile {
    let entries: Vec<&str> = data.split("\\0").map(str::trim).filter(|e| !e.is_empty()).collect();
    if entries.is_empty() {
        return Pagefile::None;
    }
    let mut largest = 0;
    for entry in entries {
        let parts: Vec<&str> = entry.split_whitespace().collect();
        let sizes: Vec<u64> = parts.iter().skip(1).filter_map(|p| p.parse().ok()).collect();
        if entry.starts_with('?') || sizes.is_empty() || sizes.iter().all(|&s| s == 0) {
            return Pagefile::Managed;
        }
        largest = largest.max(*sizes.last().unwrap_or(&0));
    }
    Pagefile::Custom(largest)
}

fn extract_drive(entry: &str) -> Option<String> {
    let trimmed = entry.trim().trim_start_matches(r"\??\");
    let bytes = trimmed.as_bytes();
    if bytes.len() >= 2 && bytes[0].is_ascii_alphabetic() && bytes[1] == b':' {
        Some(format!("{}:", (bytes[0] as char).to_ascii_uppercase()))
    } else {
        None
    }
}

/// Drives that have a system-managed pagefile according to `PagingFiles` (and
/// `ExistingPageFiles` when `PagingFiles` uses `?:\pagefile.sys`), falling back
/// to `sys_drive` when no explicit drive letter is present (#236).
fn managed_pagefile_drives(paging_files: &str, existing: Option<&str>, sys_drive: &str) -> Vec<String> {
    let mut drives = Vec::new();
    let mut saw_auto = false;
    for entry in paging_files.split("\\0").map(str::trim).filter(|e| !e.is_empty()) {
        let parts: Vec<&str> = entry.split_whitespace().collect();
        let sizes: Vec<u64> = parts.iter().skip(1).filter_map(|p| p.parse().ok()).collect();
        let is_managed = entry.starts_with('?') || sizes.is_empty() || sizes.iter().all(|&s| s == 0);
        if !is_managed {
            continue;
        }
        if entry.starts_with('?') {
            saw_auto = true;
        } else if let Some(d) = extract_drive(entry)
            && !drives.contains(&d)
        {
            drives.push(d);
        }
    }
    if saw_auto
        && let Some(existing) = existing
    {
        for entry in existing.split("\\0").map(str::trim).filter(|e| !e.is_empty()) {
            if let Some(d) = extract_drive(entry)
                && !drives.contains(&d)
            {
                drives.push(d);
            }
        }
    }
    if drives.is_empty() {
        drives.push(extract_drive(sys_drive).unwrap_or_else(|| "C:".to_owned()));
    }
    drives
}

fn check_pagefile(facts: &Facts) -> Check {
    let title = "Windows pagefile";
    let raw = reg_value(MEMORY_KEY, "PagingFiles");
    let state = raw.as_deref().map(parse_pagefile);
    let ram_mb = (facts.ram_gb.max(0.0) * 1024.0) as u64;
    let min_commit_mb: u64 = 36 * 1024;
    let wanted_mb = min_commit_mb.saturating_sub(ram_mb).max(16 * 1024);
    let sys_drive = std::env::var("SystemDrive").unwrap_or_else(|_| "C:".into());
    match state {
        Some(Pagefile::Managed) => {
            let existing = reg_value(MEMORY_KEY, "ExistingPageFiles");
            let drives = managed_pagefile_drives(raw.as_deref().unwrap_or(""), existing.as_deref(), &sys_drive);
            let best = drives
                .iter()
                .filter_map(|d| free_gb(Path::new(&format!("{d}\\"))).map(|free| (d.as_str(), free)))
                .max_by(|a, b| a.1.total_cmp(&b.1));
            if let Some((drive, free)) = best
                && free < 20.0
            {
                Check::new(
                    "pagefile",
                    title,
                    Status::Warn,
                    format!(
                        "System managed, but only {free:.1} GB free on {drive} — Windows needs ~20 GB free to grow the pagefile or the game can crash with os error 1455."
                    ),
                )
            } else {
                Check::new("pagefile", title, Status::Ok, "System managed: Windows grows it when the game needs more memory.")
            }
        }
        Some(Pagefile::Custom(mb)) if mb >= wanted_mb => {
            Check::new("pagefile", title, Status::Ok, format!("Custom, up to {} GB.", mb / 1024))
        }
        Some(Pagefile::Custom(mb)) => Check::new(
            "pagefile",
            title,
            Status::Bad,
            format!(
                "Custom and small (up to {} GB; commit limit ~{} GB). The game and shader compiler can crash with os error 1455 / 0xC0000409 when commit runs out.",
                mb / 1024,
                (ram_mb + mb) / 1024
            ),
        )
        .fix("Set to System Managed", true, true),
        Some(Pagefile::None) => Check::new("pagefile", title, Status::Bad, "Turned off. The game needs one: crashes with os error 1455 are likely.")
            .fix("Set to System Managed", true, true),
        None => Check::new("pagefile", title, Status::Info, "Could not be read."),
    }
}

fn check_gpu(facts: &Facts) -> Check {
    let title = "Graphics card";
    if facts.gpu.is_empty() {
        return Check::new("gpu", title, Status::Info, "Could not be read.");
    }
    let vram = format!("{} · {:.0} GB VRAM", facts.gpu, facts.vram_gb);
    match facts.vendor {
        0x1002 => Check::new("gpu", title, Status::Ok, format!("{vram}. vodka-rdna is made for AMD Radeon cards (tested on an RX 7900 XTX).")),
        0x10de => Check::new("gpu", title, Status::Info, format!("{vram}. On NVIDIA, VODKA itself (skuza-oss/vodka) is the build to use.")),
        _ => Check::new("gpu", title, Status::Warn, format!("{vram}. vodka-rdna is tested on AMD Radeon only.")),
    }
}

/// The game's memory tuning on an RX 9000 (RDNA 4) card
/// (`hardware::RDNA4_MEMORY_ENV`): on by default there, unless the player
/// set one of its variables off (custom environment variables first, then
/// the launcher's own environment). Other AMD cards: off, said as info.
fn check_memory_tuning(facts: &Facts, custom_env: &std::collections::BTreeMap<String, String>) -> Option<Check> {
    memory_tuning(facts.vendor, crate::hardware::is_rdna4(Some(facts.vendor), Some(&facts.gpu)), |key| {
        custom_env
            .iter()
            .find(|(k, _)| k.eq_ignore_ascii_case(key))
            .map(|(_, v)| v.clone())
            .or_else(|| std::env::var(key).ok())
    })
}

fn memory_tuning(vendor: u32, rdna4: bool, set: impl Fn(&str) -> Option<String>) -> Option<Check> {
    let title = "Memory tuning (RX 9000)";
    if vendor != 0x1002 {
        return None;
    }
    if !rdna4 {
        return Some(Check::new(
            "memtuning",
            title,
            Status::Info,
            "Off: it is on by default for RX 9000 (RDNA 4) cards only. To try it, add LARP_SMART_TRIM=1 and LARP_VIEW_RESIDENCY=1 to the custom environment variables.",
        ));
    }
    let on = |v: &str| matches!(v.trim().to_ascii_lowercase().as_str(), "1" | "on" | "true");
    let off = crate::hardware::RDNA4_MEMORY_ENV.iter().any(|(key, _)| set(key).is_some_and(|v| !on(&v)));
    Some(if !off {
        Check::new(
            "memtuning",
            title,
            Status::Ok,
            "On: kept textures are trimmed in steps with small ones kept last, and textures unseen for a second are dropped early (LARP_SMART_TRIM, LARP_VIEW_RESIDENCY).",
        )
    } else {
        Check::new(
            "memtuning",
            title,
            Status::Info,
            "Turned off in your environment variables (LARP_SMART_TRIM or LARP_VIEW_RESIDENCY set to 0). Remove that to use the RX 9000 default.",
        )
    })
}

fn check_driver(facts: &Facts) -> Option<Check> {
    if facts.vendor == 0x1002 {
        let title = "AMD Adrenalin driver";
        let min = crate::presets::MIN_AMD_DRIVER_STR;
        return Some(match facts.amd_driver.as_deref() {
            Some(ver) if crate::presets::amd_driver_meets_minimum(ver) => {
                Check::new("driver", title, Status::Ok, format!("Adrenalin {ver} (meets required {min}+)."))
            }
            Some(ver) => Check::new(
                "driver",
                title,
                Status::Bad,
                format!("Adrenalin {ver} is older than required {min}. Update to the latest AMD Adrenalin driver to launch the game."),
            )
            .fix("Get latest AMD driver", false, false),
            None => Check::new(
                "driver",
                title,
                Status::Bad,
                format!("Could not verify AMD Adrenalin driver version (required: {min}+). Install the latest AMD Adrenalin driver to launch the game."),
            )
            .fix("Get latest AMD driver", false, false),
        });
    }
    let (major, minor) = facts.nvidia_driver?;
    let title = "NVIDIA driver";
    let detail = format!("Version {major}.{minor:02}.");
    Some(if (major, minor) >= MIN_NVIDIA_DRIVER {
        Check::new("driver", title, Status::Ok, detail)
    } else {
        Check::new(
            "driver",
            title,
            Status::Warn,
            format!("{detail} Older than {}.{:02}: update for DLSS 4 / Frame Generation and fewer driver resets.", MIN_NVIDIA_DRIVER.0, MIN_NVIDIA_DRIVER.1),
        )
        .fix("Get the latest driver", false, false)
    })
}

fn check_preset(facts: &Facts, console: &str, texture: &str) -> Option<Check> {
    let (want_console, want_texture) = recommended_preset(facts.vram_gb)?;
    let title = "Settings for your VRAM";
    let ok = console == want_console && (want_texture == "default" || texture == want_texture);
    let wanted = if want_console == "series-x" {
        "Series X (its draw distance, shadows and lighting; the clearest picture)".to_owned()
    } else if want_texture == "default" {
        "Series S".to_owned()
    } else {
        "Series S and Texture Detail −2 levels (fixes textures staying black or blurry on 6 GB cards)".to_owned()
    };
    Some(if ok {
        Check::new("preset", title, Status::Ok, format!("Matches the recommendation for {:.0} GB: {wanted}.", facts.vram_gb))
    } else {
        Check::new("preset", title, Status::Warn, format!("Recommended for {:.0} GB: {wanted}.", facts.vram_gb))
            .fix("Apply recommended", false, false)
    })
}

fn check_nvprofile(facts: &Facts, exe: &Path, root: &Path) -> Option<Check> {
    if facts.vendor != 0x10de || !exe.is_file() {
        return None;
    }
    let title = "NVIDIA shader cache profile";
    let code = command(exe).current_dir(root).arg("nvprofile").status().ok()?.code();
    Some(match code {
        Some(0) => Check::new("nvprofile", title, Status::Ok, "The driver's shader heap is raised for vodka.exe (fewer 0x887A0005 device resets)."),
        Some(2) => Check::new("nvprofile", title, Status::Warn, "The driver's shader heap is at its default 512 MB: 8 GB cards can hit 0x887A0005 device resets.")
            .fix("Apply NVIDIA profile", true, false),
        _ => Check::new("nvprofile", title, Status::Info, "Could not be checked."),
    })
}

fn gpu_pref_value(exe: &Path) -> Option<String> {
    reg_value(GPU_PREFS_KEY, &exe.to_string_lossy())
}

fn check_gpu_preference(facts: &Facts, exe: &Path) -> Option<Check> {
    if facts.adapters < 2 || !exe.is_file() {
        return None;
    }
    let zen5 = exe.file_name().is_some_and(|n| n.eq_ignore_ascii_case(crate::cpu::ZEN5));
    let title = if zen5 { "GPU used by vodka-znver5.exe" } else { "GPU used by vodka.exe" };
    Some(if gpu_pref_value(exe).is_some_and(|v| v.contains("GpuPreference=2")) {
        Check::new("gpupref", title, Status::Ok, "Set to High performance.")
    } else {
        Check::new(
            "gpupref",
            title,
            Status::Warn,
            "This PC has more than one GPU. Windows may run the game on the integrated one (very slow, or 0xC0000409 crashes).",
        )
        .fix("Use High performance GPU", false, false)
    })
}

fn check_hags(facts: &Facts) -> Option<Check> {
    if facts.vendor != 0x10de {
        return None;
    }
    let title = "Hardware-accelerated GPU scheduling";
    let mode = reg_value(GRAPHICS_KEY, "HwSchMode").and_then(|d| dword(&d));
    Some(match mode {
        Some(2) => Check::new("hags", title, Status::Ok, "On (needed for DLSS Frame Generation)."),
        _ => Check::new("hags", title, Status::Warn, "Off: DLSS Frame Generation cannot run without it.").fix("Turn on", true, true),
    })
}

/// Files of the game dump whose absence the title asserts on.
const GAME_FILES: &[(&str, &str)] = &[
    ("appdata0.rpf", "appdata0.rpf next to the game executable"),
    (r"data\ttdb\graphics\ttdb_graphics.ttpf", r"data\ttdb\graphics\ttdb_graphics.ttpf"),
];

fn check_game_files(game_dir: &Path) -> Check {
    let title = "Game files";
    if game_dir.as_os_str().is_empty() {
        return Check::new("gamefiles", title, Status::Info, "Choose the game folder in Settings → Game & Paths first.");
    }
    let missing: Vec<&str> = GAME_FILES.iter().filter(|(p, _)| !game_dir.join(p).is_file()).map(|(_, l)| *l).collect();
    if missing.is_empty() {
        Check::new("gamefiles", title, Status::Ok, "The files the game checks at start are there.")
    } else {
        Check::new("gamefiles", title, Status::Bad, format!("Missing: {}. Re-copy your game dump.", missing.join(", ")))
    }
}

/// Summary of files inside `shader-replace/` compared against VODKA's own shipped list.
#[derive(Debug, Default)]
pub struct ShaderPackAudit {
    pub vodka_files: usize,
    pub foreign_files: Vec<PathBuf>,
    pub foreign_dxil: usize,
    pub has_victory_marker: bool,
    pub is_source_tree: bool,
    /// Expected files (shader-pack-manifest.json's, else scripts/shader-pack.sha256's) not in the folder.
    pub missing_files: Vec<String>,
    /// How many files that expected list has.
    pub expected_files: usize,
    /// The expected list came from the synced pack's manifest, not the built-in list.
    pub expected_from_manifest: bool,
}

/// Resolves the active `shader-replace` directory the same way `process.rs` does.
pub fn resolve_shader_replace_dir(config: &Config, root: &Path) -> Option<PathBuf> {
    if !config.paths.shader_replace.as_os_str().is_empty() {
        return config.paths.shader_replace.is_dir().then(|| config.paths.shader_replace.clone());
    }
    let dir = root.join("shader-replace");
    dir.is_dir().then_some(dir)
}

/// Audits `dir` for foreign shader-pack files (e.g. Victory or LarpCity packs
/// mixed into VODKA's `shader-replace/`).
pub fn audit_shader_replace(dir: &Path) -> ShaderPackAudit {
    let mut audit = ShaderPackAudit::default();
    let Ok(entries) = fs::read_dir(dir) else {
        return audit;
    };
    let files: Vec<PathBuf> = entries
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.is_file())
        .collect();
    // Dev checkouts pointing directly at `shaders/replace` contain `.hlsl` sources.
    if files.iter().any(|p| p.extension().is_some_and(|e| e.eq_ignore_ascii_case("hlsl"))) {
        audit.is_source_tree = true;
        audit.vodka_files = files.len();
        return audit;
    }
    // When the launcher synced shaders from OG VODKA (`shader-pack-manifest.json`
    // beside `shader-replace/`), treat that manifest's files as the official set so
    // newer OG VODKA releases are never misclassified as foreign shaders.
    let manifest_known: Option<std::collections::HashSet<String>> = dir
        .parent()
        .and_then(crate::runtimes::read_shader_manifest)
        .map(|m| m.files.keys().map(|name| name.to_ascii_lowercase()).collect());
    let mut present = std::collections::HashSet::new();
    for path in files {
        let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
            continue;
        };
        let lower = name.to_ascii_lowercase();
        present.insert(lower.clone());
        let known = match &manifest_known {
            Some(set) => set.contains(&lower),
            None => SHIPPED_SHADERS.binary_search(&lower.as_str()).is_ok(),
        };
        if known {
            audit.vodka_files += 1;
        } else {
            if lower == ".shader-pack-version" {
                audit.has_victory_marker = true;
            }
            if lower.ends_with(".dxil") {
                audit.foreign_dxil += 1;
            }
            audit.foreign_files.push(path);
        }
    }
    audit.foreign_files.sort();
    // An incomplete pack (an interrupted copy or extract, files removed by an
    // antivirus) loads what is there and leaves the rest of the RT passes
    // without their replacements: broken reflections and mirrors (#158, #170).
    audit.missing_files = match &manifest_known {
        Some(set) => set.iter().filter(|n| !present.contains(*n)).cloned().collect(),
        None => SHIPPED_SHADERS.iter().filter(|n| !present.contains(**n)).map(|n| (*n).to_owned()).collect(),
    };
    audit.missing_files.sort();
    audit.expected_files = manifest_known.as_ref().map_or(SHIPPED_SHADERS.len(), |set| set.len());
    audit.expected_from_manifest = manifest_known.is_some();
    audit
}

fn check_shader_replace(config: &Config, root: &Path) -> Check {
    let title = "Shader replacements";
    let Some(dir) = resolve_shader_replace_dir(config, root) else {
        return Check::new(
            "shaders",
            title,
            Status::Bad,
            "VODKA's replacement shaders are not installed. Install them on the Runtimes page (they download from VODKA's own release).",
        );
    };
    let audit = audit_shader_replace(&dir);
    if !audit.foreign_files.is_empty() {
        let n = audit.foreign_files.len();
        let detail = if audit.has_victory_marker {
            format!(
                "Found {n} foreign file(s) in shader-replace (Victory shader pack detected via .shader-pack-version). Foreign shader packs use a different layout and cause missing pipelines / a black 3D world."
            )
        } else if audit.foreign_dxil > 0 {
            format!(
                "Found {n} unrecognized file(s) in shader-replace ({} foreign .dxil). Mixing shader packs from other forks (Victory, LarpCity, etc.) causes missing pipelines and a black 3D world.",
                audit.foreign_dxil
            )
        } else {
            format!(
                "Found {n} unrecognized extra file(s) in shader-replace. Clean them so only VODKA's shipped shaders remain."
            )
        };
        let status = if audit.has_victory_marker || audit.foreign_dxil > 0 {
            Status::Bad
        } else {
            Status::Warn
        };
        return Check::new("shaders", title, status, detail).fix("Remove foreign shaders", false, false);
    }
    if audit.vodka_files == 0 && !audit.is_source_tree {
        return Check::new(
            "shaders",
            title,
            Status::Bad,
            "The shader-replace folder has no VODKA shader files. Install VODKA's replacement shaders on the Runtimes page.",
        );
    }
    if !audit.missing_files.is_empty() && !audit.is_source_tree {
        let missing = &audit.missing_files;
        let dxil = missing.iter().filter(|n| n.ends_with(".dxil")).count();
        let shown = missing.iter().take(3).map(String::as_str).collect::<Vec<_>>().join(", ");
        let more = if missing.len() > 3 { ", …" } else { "" };
        // Without the synced pack's manifest the built-in list may name another
        // pack version's files, so only warn then.
        let status = if audit.expected_from_manifest { Status::Bad } else { Status::Warn };
        return Check::new(
            "shaders",
            title,
            status,
            format!(
                "Incomplete: {} of {} VODKA shader files are missing ({dxil} .dxil; {shown}{more}). Ray-traced reflections and mirrors break without them. Reinstall VODKA's replacement shaders on the Runtimes page.",
                missing.len(),
                audit.expected_files
            ),
        );
    }
    Check::new(
        "shaders",
        title,
        Status::Ok,
        format!("Clean ({} VODKA shader files, no foreign shader packs).", audit.vodka_files),
    )
}

/// Programs that remap controllers (and can swap or double buttons) and
/// overlays that hook the game's presentation.
const REMAPPERS: &[(&str, &str)] = &[
    ("ds4windows.exe", "DS4Windows"),
    ("dsx.exe", "DSX"),
    ("rewasd.exe", "reWASD"),
    ("rewasdengine.exe", "reWASD"),
    ("x360ce.exe", "x360ce"),
    ("joytokey.exe", "JoyToKey"),
    ("antimicrox.exe", "AntiMicroX"),
];
const OVERLAYS: &[(&str, &str)] = &[("rtss.exe", "RivaTuner Statistics Server"), ("msiafterburner.exe", "MSI Afterburner")];

fn running(list: &[(&str, &'static str)], procs: &[String]) -> Vec<&'static str> {
    let mut found: Vec<&'static str> = list.iter().filter(|(exe, _)| procs.iter().any(|p| p == exe)).map(|(_, n)| *n).collect();
    found.dedup();
    found
}

fn check_controllers(procs: &[String]) -> Check {
    let title = "Controller remappers";
    let found = running(REMAPPERS, procs);
    if found.is_empty() {
        Check::new(
            "remappers",
            title,
            Status::Ok,
            "None running. If buttons still feel swapped, turn off Steam Input for VODKA (when added to Steam) and the controller's own remap app (e.g. SCUF).",
        )
    } else {
        Check::new(
            "remappers",
            title,
            Status::Warn,
            format!(
                "{} running: it can swap triggers and bumpers or send each button twice. Close it while playing (VODKA reads Xbox, PlayStation and most pads directly).",
                found.join(", ")
            ),
        )
    }
}

fn check_overlays(procs: &[String]) -> Option<Check> {
    let found = running(OVERLAYS, procs);
    (!found.is_empty()).then(|| {
        Check::new(
            "overlays",
            "Overlays",
            Status::Warn,
            format!("{} running: its overlay can crash Frame Generation or cost frames. Close it if you have problems.", found.join(", ")),
        )
    })
}

#[cfg(windows)]
fn free_gb(path: &Path) -> Option<f64> {
    let drive = path.components().next()?.as_os_str().to_string_lossy().into_owned();
    let text = run("powershell.exe", &["-NoProfile", "-NonInteractive", "-Command", &format!("(Get-PSDrive '{}').Free", drive.trim_end_matches(':'))])?;
    text.trim().parse::<f64>().ok().map(|b| b / (1u64 << 30) as f64)
}

#[cfg(not(windows))]
fn free_gb(_path: &Path) -> Option<f64> {
    None
}

fn check_memory(facts: &Facts, cache_dir: &Path) -> Check {
    let title = "Memory and disk";
    let mut notes = Vec::new();
    let mut status = Status::Ok;
    if facts.ram_gb > 0.0 {
        if facts.ram_gb < 15.0 {
            status = Status::Warn;
            notes.push(format!("{:.0} GB RAM: 16 GB or more is needed; keep the pagefile System Managed and close other apps.", facts.ram_gb));
        } else {
            notes.push(format!("{:.0} GB RAM.", facts.ram_gb));
        }
    }
    if let Some(free) = (!cache_dir.as_os_str().is_empty()).then(|| free_gb(cache_dir)).flatten() {
        if free < 20.0 {
            status = Status::Warn;
            notes.push(format!("Only {free:.0} GB free on the shader cache drive: keep at least 20 GB free."));
        } else {
            notes.push(format!("{free:.0} GB free on the shader cache drive."));
        }
    }
    Check::new("memory", title, status, notes.join(" "))
}

// ---------------------------------------------------------------------------
// Shader cache speed: Windows Defender exclusions + NVMe SSD storage
// ---------------------------------------------------------------------------

const DEFENDER_STAMP_FILE: &str = "defender-exclusions.txt";

fn normalize_win_path(path: &str) -> String {
    let mut s = path.trim().replace('/', "\\");
    while s.len() > 3 && s.ends_with('\\') {
        s.pop();
    }
    s.to_ascii_lowercase()
}

fn path_is_excluded(target: &str, exclusions: &[String]) -> bool {
    let target = normalize_win_path(target);
    if target.is_empty() {
        return false;
    }
    exclusions.iter().any(|raw| {
        let ex = normalize_win_path(raw);
        if ex.is_empty() {
            return false;
        }
        if target == ex {
            return true;
        }
        if ex.ends_with('\\') {
            target.starts_with(&ex)
        } else {
            target.starts_with(&ex) && target.as_bytes().get(ex.len()) == Some(&b'\\')
        }
    })
}

fn defender_target_paths(cache_dir: &Path, is_amd: bool) -> Vec<PathBuf> {
    let mut targets = Vec::new();
    if !cache_dir.as_os_str().is_empty() {
        targets.push(cache_dir.to_owned());
    }
    if let Some(local) = std::env::var_os("LOCALAPPDATA").map(PathBuf::from) {
        let amd_cache = local.join("AMD").join("DxCache");
        if is_amd || amd_cache.is_dir() {
            targets.push(amd_cache);
        }
    }
    let mut seen = std::collections::HashSet::new();
    targets.retain(|p| seen.insert(normalize_win_path(&p.to_string_lossy())));
    targets
}

#[derive(Debug, PartialEq, Eq)]
enum DefenderState {
    Unavailable,
    Off,
    AdminRequired,
    Exclusions(Vec<String>),
}

fn parse_defender_output(text: &str) -> DefenderState {
    let mut on = false;
    let mut exclusions = Vec::new();
    for line in text.lines().map(str::trim).filter(|l| !l.is_empty()) {
        if line == "STATE=UNAVAILABLE" {
            return DefenderState::Unavailable;
        }
        if line == "STATE=OFF" {
            return DefenderState::Off;
        }
        if line == "STATE=ON" {
            on = true;
            continue;
        }
        if line == "ADMIN_REQUIRED" {
            return DefenderState::AdminRequired;
        }
        if let Some(path) = line.strip_prefix("EXCL=") {
            if !path.is_empty() {
                exclusions.push(path.to_owned());
            }
        }
    }
    if on {
        DefenderState::Exclusions(exclusions)
    } else {
        DefenderState::Unavailable
    }
}

#[cfg(windows)]
fn query_defender_state() -> DefenderState {
    let script = "$ErrorActionPreference='SilentlyContinue'; \
        $s = Get-MpComputerStatus; \
        if ($null -eq $s) { Write-Output 'STATE=UNAVAILABLE'; exit 0 }; \
        if (-not $s.RealTimeProtectionEnabled) { Write-Output 'STATE=OFF'; exit 0 }; \
        Write-Output 'STATE=ON'; \
        $p = Get-MpPreference; \
        if ($null -ne $p -and $null -ne $p.ExclusionPath) { \
          foreach ($e in $p.ExclusionPath) { \
            if ($e -like 'N/A:*') { Write-Output 'ADMIN_REQUIRED'; break }; \
            if ($e) { Write-Output ('EXCL=' + $e) } \
          } \
        }";
    match run("powershell.exe", &["-NoProfile", "-NonInteractive", "-Command", script]) {
        Some(text) => parse_defender_output(&text),
        None => DefenderState::Unavailable,
    }
}

#[cfg(not(windows))]
fn query_defender_state() -> DefenderState {
    DefenderState::Unavailable
}

fn read_defender_stamp(base: &Path) -> Vec<String> {
    fs::read_to_string(base.join(DEFENDER_STAMP_FILE))
        .unwrap_or_default()
        .lines()
        .map(str::trim)
        .filter(|l| !l.is_empty())
        .map(str::to_owned)
        .collect()
}

fn record_defender_stamp(base: &Path, paths: &[PathBuf]) {
    let mut existing = read_defender_stamp(base);
    for p in paths {
        let text = p.to_string_lossy().into_owned();
        if !path_is_excluded(&text, &existing) {
            existing.push(text);
        }
    }
    let _ = fs::create_dir_all(base);
    let _ = fs::write(base.join(DEFENDER_STAMP_FILE), existing.join("\n") + "\n");
}

fn check_defender(facts: &Facts, cache_dir: &Path, base: &Path) -> Check {
    let title = "Windows Defender cache exclusion";
    let targets = defender_target_paths(cache_dir, facts.vendor == 0x1002);
    if targets.is_empty() {
        return Check::new(
            "defender",
            title,
            Status::Info,
            "Choose the shader cache folder in Settings → Game & Paths first.",
        );
    }
    let list_text = |paths: &[PathBuf]| -> String {
        paths.iter().map(|p| p.display().to_string()).collect::<Vec<_>>().join(", ")
    };
    match query_defender_state() {
        DefenderState::Unavailable => Check::new(
            "defender",
            title,
            Status::Info,
            "Windows Defender was not detected.",
        ),
        DefenderState::Off => Check::new(
            "defender",
            title,
            Status::Ok,
            "Windows Defender real-time protection is off.",
        ),
        DefenderState::Exclusions(exclusions) => {
            let missing: Vec<PathBuf> = targets
                .iter()
                .filter(|p| !path_is_excluded(&p.to_string_lossy(), &exclusions))
                .cloned()
                .collect();
            if missing.is_empty() {
                record_defender_stamp(base, &targets);
                Check::new(
                    "defender",
                    title,
                    Status::Ok,
                    format!("Excluded from real-time scanning: {}.", list_text(&targets)),
                )
            } else {
                Check::new(
                    "defender",
                    title,
                    Status::Warn,
                    format!(
                        "Real-time scanning of ~84,000 cache files slows shader compilation. Not excluded yet: {}.",
                        list_text(&missing)
                    ),
                )
                .fix("Add Defender exclusions", true, false)
            }
        }
        DefenderState::AdminRequired => {
            let stamped = read_defender_stamp(base);
            let missing: Vec<PathBuf> = targets
                .iter()
                .filter(|p| !path_is_excluded(&p.to_string_lossy(), &stamped))
                .cloned()
                .collect();
            if missing.is_empty() {
                Check::new(
                    "defender",
                    title,
                    Status::Ok,
                    format!("Excluded via VODKA launcher: {}.", list_text(&targets)),
                )
            } else {
                Check::new(
                    "defender",
                    title,
                    Status::Warn,
                    format!(
                        "Real-time scanning of ~84,000 cache files slows shader compilation. Add exclusions for: {}.",
                        list_text(&missing)
                    ),
                )
                .fix("Add Defender exclusions", true, false)
            }
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
struct DriveStorage {
    drive: String,
    bus_type: String,
    media_type: String,
    model: String,
}

fn parse_drive_storage(text: &str) -> Vec<DriveStorage> {
    let mut out = Vec::new();
    for line in text.lines().map(str::trim).filter(|l| !l.is_empty()) {
        let mut parts = line.splitn(4, '|');
        let Some(letter) = parts.next().map(str::trim).filter(|s| s.len() == 1) else {
            continue;
        };
        let bus_type = parts.next().unwrap_or("").trim().to_owned();
        let media_type = parts.next().unwrap_or("").trim().to_owned();
        let model = parts.next().unwrap_or("").trim().to_owned();
        let drive = format!("{}:", letter.to_ascii_uppercase());
        if !out.iter().any(|d: &DriveStorage| d.drive == drive) {
            out.push(DriveStorage { drive, bus_type, media_type, model });
        }
    }
    out
}

#[cfg(windows)]
fn query_drive_storage() -> Vec<DriveStorage> {
    let script = "$ErrorActionPreference='SilentlyContinue'; \
        Get-Partition | Where-Object DriveLetter | ForEach-Object { \
          $d = Get-Disk -Number $_.DiskNumber; \
          $pd = Get-PhysicalDisk | Where-Object DeviceId -eq ([string]$_.DiskNumber) | Select-Object -First 1; \
          Write-Output ($_.DriveLetter + '|' + $d.BusType + '|' + $pd.MediaType + '|' + $d.FriendlyName) \
        }";
    run("powershell.exe", &["-NoProfile", "-NonInteractive", "-Command", script])
        .map(|text| parse_drive_storage(&text))
        .unwrap_or_default()
}

#[cfg(not(windows))]
fn query_drive_storage() -> Vec<DriveStorage> {
    Vec::new()
}

fn check_cache_drive_with(cache_dir: &Path, drives: &[DriveStorage]) -> Check {
    let title = "Shader cache drive (NVMe SSD)";
    if cache_dir.as_os_str().is_empty() {
        return Check::new(
            "cachedrive",
            title,
            Status::Info,
            "Choose the shader cache folder in Settings → Game & Paths first.",
        );
    }
    let Some(drive) = extract_drive(&cache_dir.to_string_lossy()) else {
        return Check::new(
            "cachedrive",
            title,
            Status::Info,
            "Could not identify the shader cache drive. Place the shader cache on an NVMe SSD for fastest compilation.",
        );
    };
    let nvme_drives: Vec<&str> = drives
        .iter()
        .filter(|d| d.bus_type.eq_ignore_ascii_case("nvme"))
        .map(|d| d.drive.as_str())
        .collect();
    let Some(info) = drives.iter().find(|d| d.drive == drive) else {
        return Check::new(
            "cachedrive",
            title,
            Status::Info,
            format!("Could not detect storage type for {drive}. Place the shader cache on an NVMe SSD for fastest compilation."),
        );
    };
    let label = if info.model.is_empty() {
        drive.clone()
    } else {
        format!("{drive} · {}", info.model)
    };
    if info.bus_type.eq_ignore_ascii_case("nvme") {
        Check::new(
            "cachedrive",
            title,
            Status::Ok,
            format!("{label} is an NVMe SSD — ideal for compiling and loading ~84,000 shader cache files."),
        )
    } else if info.media_type.eq_ignore_ascii_case("hdd") {
        let hint = if nvme_drives.is_empty() {
            "Move the shader cache to an SSD or NVMe SSD.".to_owned()
        } else {
            format!("Move the shader cache to an NVMe SSD ({}).", nvme_drives.join(", "))
        };
        Check::new(
            "cachedrive",
            title,
            Status::Bad,
            format!("{label} is a mechanical HDD, which makes shader compilation very slow. {hint}"),
        )
        .fix("Choose NVMe cache folder", false, false)
    } else if info.media_type.eq_ignore_ascii_case("ssd") {
        if nvme_drives.is_empty() {
            Check::new(
                "cachedrive",
                title,
                Status::Ok,
                format!("{label} is an SSD (no NVMe SSD detected on this PC)."),
            )
        } else {
            let bus = if info.bus_type.is_empty() { "SATA" } else { info.bus_type.as_str() };
            Check::new(
                "cachedrive",
                title,
                Status::Warn,
                format!(
                    "{label} is a {bus} SSD. Moving the shader cache to an NVMe SSD ({}) speeds up compiling ~84,000 cache files.",
                    nvme_drives.join(", ")
                ),
            )
            .fix("Choose NVMe cache folder", false, false)
        }
    } else {
        Check::new(
            "cachedrive",
            title,
            Status::Info,
            format!("{label} (bus: {}, media: {}). Place the shader cache on an NVMe SSD for fastest compilation.", info.bus_type, info.media_type),
        )
    }
}

fn check_cache_drive(cache_dir: &Path) -> Check {
    let drives = query_drive_storage();
    check_cache_drive_with(cache_dir, &drives)
}

/// Every check, for the launcher's config and the settings it read.
pub fn run_checks(config: &Config, root: &Path, base: &Path, console: &str, texture: &str) -> Vec<Check> {
    let facts = facts();
    let procs = processes();
    // (the program Play starts: the Zen 5 build when this CPU runs it)
    let exe = &crate::cpu::game_exe(&config.paths.larp_exe, config.launch.cpu_optimized);
    let mut checks = vec![check_gpu(&facts)];
    checks.extend(check_driver(&facts));
    checks.extend(check_memory_tuning(&facts, &config.launch.custom_env));
    checks.extend(check_preset(&facts, console, texture));
    checks.push(check_pagefile(&facts));
    checks.extend(check_nvprofile(&facts, exe, root));
    checks.extend(check_gpu_preference(&facts, exe));
    checks.extend(check_hags(&facts));
    checks.push(check_defender(&facts, &config.paths.cache_dir, base));
    checks.push(check_cache_drive(&config.paths.cache_dir));
    checks.push(check_game_files(&config.paths.game_dir));
    checks.push(check_shader_replace(config, root));
    checks.push(check_controllers(&procs));
    checks.extend(check_overlays(&procs));
    checks.push(check_memory(&facts, &config.paths.cache_dir));
    checks
}

/// Applies the system fix of check `id` (the preset is the frontend's).
pub fn apply(id: &str, config: &Config, root: &Path, base: &Path) -> Result<String> {
    let exe = &crate::cpu::game_exe(&config.paths.larp_exe, config.launch.cpu_optimized);
    match id {
        "pagefile" => {
            let drive = std::env::var("SystemDrive").unwrap_or_else(|_| "C:".into());
            elevated_powershell(&format!(
                "Set-ItemProperty -Path 'HKLM:\\SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Memory Management' -Name PagingFiles -Type MultiString -Value '{drive}\\pagefile.sys 0 0'"
            ))?;
            Ok("Pagefile set to System Managed. Restart Windows to apply it.".into())
        }
        "hags" => {
            elevated_powershell(
                "Set-ItemProperty -Path 'HKLM:\\SYSTEM\\CurrentControlSet\\Control\\GraphicsDrivers' -Name HwSchMode -Type DWord -Value 2",
            )?;
            Ok("Hardware-accelerated GPU scheduling turned on. Restart Windows to apply it.".into())
        }
        "nvprofile" => {
            if crate::process::run_nvprofile_elevated(exe, root) {
                Ok("NVIDIA shader cache profile applied.".into())
            } else {
                bail!("The NVIDIA profile was not applied (administrator approval canceled or failed).")
            }
        }
        "gpupref" => {
            // Both builds, so turning the Zen 5 build off or on keeps the preference.
            let zen5 = config.paths.larp_exe.with_file_name(crate::cpu::ZEN5);
            let mut programs = vec![config.paths.larp_exe.clone()];
            if zen5.is_file() {
                programs.push(zen5);
            }
            let both = programs.len() > 1;
            for program in programs {
                let status = command("reg.exe")
                    .args(["add", GPU_PREFS_KEY, "/v", &program.to_string_lossy(), "/t", "REG_SZ", "/d", "GpuPreference=2;", "/f"])
                    .status()?;
                if !status.success() {
                    bail!("Windows refused the GPU preference.");
                }
            }
            Ok(if both {
                "vodka.exe and vodka-znver5.exe now run on the High performance GPU."
            } else {
                "vodka.exe now runs on the High performance GPU."
            }
            .into())
        }
        "defender" => {
            let targets = defender_target_paths(&config.paths.cache_dir, facts().vendor == 0x1002);
            if targets.is_empty() {
                bail!("Choose the shader cache folder in Settings → Game & Paths first.");
            }
            if !config.paths.cache_dir.as_os_str().is_empty() {
                let _ = fs::create_dir_all(&config.paths.cache_dir);
            }
            let mut cmds = vec!["$ErrorActionPreference='Stop'".to_owned()];
            for p in &targets {
                let quoted = p.to_string_lossy().replace('\'', "''");
                cmds.push(format!("Add-MpPreference -ExclusionPath '{quoted}'"));
            }
            elevated_powershell(&cmds.join("; "))?;
            record_defender_stamp(base, &targets);
            let joined = targets.iter().map(|p| p.display().to_string()).collect::<Vec<_>>().join(", ");
            Ok(format!("Added Windows Defender exclusions for: {joined}."))
        }
        "shaders" => {
            let dir = resolve_shader_replace_dir(config, root)
                .context("Could not find the shader-replace folder to clean.")?;
            let audit = audit_shader_replace(&dir);
            let mut removed = 0usize;
            for file in &audit.foreign_files {
                fs::remove_file(file)
                    .with_context(|| format!("Removing foreign shader file {}", file.display()))?;
                removed += 1;
            }
            if removed == 0 {
                Ok("shader-replace is already clean.".into())
            } else {
                Ok(format!(
                    "Removed {removed} foreign file(s) from shader-replace. Run Prepare Shaders once if needed."
                ))
            }
        }
        other => bail!("Nothing to apply for {other}"),
    }
}

// ---------------------------------------------------------------------------
// Saves from LarpCity
// ---------------------------------------------------------------------------

const TITLE: &str = "7952987A";

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SaveSource {
    /// The `data` folder holding `7952987A\saves`.
    pub data_dir: PathBuf,
    pub label: String,
    /// Story save slots (`SARC*`).
    pub slots: usize,
    /// Newest save, seconds since 1970.
    pub newest: u64,
}

fn story_slots(saves: &Path) -> (usize, u64) {
    let mut slots = 0;
    let mut newest = 0;
    let Ok(profiles) = fs::read_dir(saves) else { return (0, 0) };
    for profile in profiles.flatten() {
        let Ok(titles) = fs::read_dir(profile.path()) else { continue };
        for title in titles.flatten() {
            let Ok(items) = fs::read_dir(title.path()) else { continue };
            for item in items.flatten() {
                if item.file_name().to_string_lossy().starts_with("SARC") {
                    slots += 1;
                    let time = item
                        .metadata()
                        .and_then(|m| m.modified())
                        .ok()
                        .and_then(|t| t.duration_since(SystemTime::UNIX_EPOCH).ok())
                        .map_or(0, |d| d.as_secs());
                    newest = newest.max(time);
                }
            }
        }
    }
    (slots, newest)
}

/// LarpCity's data folders: `%LOCALAPPDATA%\larp\data`, the folders its
/// launchers keep beside `larp.exe` under `%LOCALAPPDATA%` (two levels), and
/// `extra` (a folder the user picked). VODKA's own `current` is left out.
pub fn find_saves(current: &Path, extra: Option<&Path>) -> Vec<SaveSource> {
    let mut candidates: Vec<(PathBuf, String)> = Vec::new();
    if let Some(local) = std::env::var_os("LOCALAPPDATA").map(PathBuf::from) {
        candidates.push((local.join("larp").join("data"), "LarpCity (AppData)".into()));
        for entry in fs::read_dir(&local).into_iter().flatten().flatten() {
            let name = entry.file_name().to_string_lossy().to_ascii_lowercase();
            if !(name.contains("larp") || name.contains("americas")) {
                continue;
            }
            for sub in fs::read_dir(entry.path()).into_iter().flatten().flatten() {
                candidates.push((sub.path().join("data"), entry.file_name().to_string_lossy().into_owned()));
                for deeper in fs::read_dir(sub.path()).into_iter().flatten().flatten() {
                    candidates.push((deeper.path().join("data"), entry.file_name().to_string_lossy().into_owned()));
                }
            }
        }
    }
    if let Some(extra) = extra {
        let label = "Chosen folder".to_owned();
        candidates.push((extra.to_owned(), label.clone()));
        candidates.push((extra.join("data"), label));
    }
    let current = fs::canonicalize(current).unwrap_or_else(|_| current.to_owned());
    let mut found: Vec<SaveSource> = Vec::new();
    for (dir, label) in candidates {
        let saves = dir.join(TITLE).join("saves");
        if !saves.is_dir() {
            continue;
        }
        let canonical = fs::canonicalize(&dir).unwrap_or_else(|_| dir.clone());
        if canonical == current || found.iter().any(|f| fs::canonicalize(&f.data_dir).ok().as_ref() == Some(&canonical)) {
            continue;
        }
        let (slots, newest) = story_slots(&saves);
        if slots > 0 {
            found.push(SaveSource { data_dir: dir, label, slots, newest });
        }
    }
    found.sort_by(|a, b| b.newest.cmp(&a.newest));
    found
}

fn copy_tree(from: &Path, to: &Path) -> Result<u64> {
    fs::create_dir_all(to)?;
    let mut copied = 0;
    for entry in fs::read_dir(from)? {
        let entry = entry?;
        let target = to.join(entry.file_name());
        if entry.file_type()?.is_dir() {
            copied += copy_tree(&entry.path(), &target)?;
        } else {
            fs::copy(entry.path(), &target)?;
            copied += 1;
        }
    }
    Ok(copied)
}

/// Copies the saves of `source` (a `data` folder) into VODKA's `data_dir`,
/// after moving VODKA's own saves to `saves-backup-<time>` beside them.
pub fn import_saves(source: &Path, data_dir: &Path) -> Result<String> {
    let from = source.join(TITLE).join("saves");
    if !from.is_dir() {
        bail!("No saves in {}", source.display());
    }
    let title = data_dir.join(TITLE);
    fs::create_dir_all(&title)?;
    let to = title.join("saves");
    let mut note = String::new();
    if to.exists() {
        let stamp = SystemTime::now().duration_since(SystemTime::UNIX_EPOCH).map_or(0, |d| d.as_secs());
        let backup = title.join(format!("saves-backup-{stamp}"));
        fs::rename(&to, &backup).with_context(|| format!("Backing up {}", to.display()))?;
        note = format!(" Your previous VODKA saves were kept in {}.", backup.display());
    }
    let copied = copy_tree(&from, &to).context("Copying the saves")?;
    Ok(format!("Imported {copied} save files.{note}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn memory_tuning_is_on_for_rdna4_unless_set_off() {
        assert!(memory_tuning(0x10de, false, |_| None).is_none());
        let other = memory_tuning(0x1002, false, |_| None).unwrap();
        assert_eq!(other.status, Status::Info);
        let on = memory_tuning(0x1002, true, |_| None).unwrap();
        assert_eq!((on.id, on.status), ("memtuning", Status::Ok));
        let on = memory_tuning(0x1002, true, |_| Some("1".into())).unwrap();
        assert_eq!(on.status, Status::Ok);
        let off = memory_tuning(0x1002, true, |k| (k == "LARP_VIEW_RESIDENCY").then(|| "0".into())).unwrap();
        assert_eq!(off.status, Status::Info);
    }

    #[test]
    fn presets_follow_vram() {
        assert_eq!(recommended_preset(5.9), Some(("series-s", "2 levels down")));
        assert_eq!(recommended_preset(8.0), Some(("series-s", "default")));
        assert_eq!(recommended_preset(10.0), Some(("series-s", "default")));
        assert_eq!(recommended_preset(12.0), Some(("series-x", "default")));
        assert_eq!(recommended_preset(0.0), None);
    }

    #[test]
    fn pagefile_values_are_read() {
        assert_eq!(parse_pagefile(r"?:\pagefile.sys"), Pagefile::Managed);
        assert_eq!(parse_pagefile(r"C:\pagefile.sys 0 0"), Pagefile::Managed);
        assert_eq!(parse_pagefile(r"C:\pagefile.sys 16 4096"), Pagefile::Custom(4096));
        assert_eq!(parse_pagefile(r"C:\pagefile.sys 1024 2048\0D:\pagefile.sys 8192 32768"), Pagefile::Custom(32768));
        assert_eq!(parse_pagefile(""), Pagefile::None);
        // Issue #236: configured non-C: managed pagefile drive is respected instead of assuming C:.
        assert_eq!(managed_pagefile_drives(r"g:\pagefile.sys 0 0", None, "C:"), vec!["G:"]);
        assert_eq!(
            managed_pagefile_drives(r"C:\pagefile.sys 1024 2048\0G:\pagefile.sys 0 0", None, "C:"),
            vec!["G:"]
        );
        assert_eq!(
            managed_pagefile_drives(r"?:\pagefile.sys", Some(r"\??\G:\pagefile.sys"), "C:"),
            vec!["G:"]
        );
        assert_eq!(managed_pagefile_drives(r"?:\pagefile.sys", None, "C:"), vec!["C:"]);
    }

    #[test]
    fn reg_query_output_is_parsed() {
        let text = "\r\nHKEY_LOCAL_MACHINE\\SYSTEM\\...\\GraphicsDrivers\r\n    HwSchMode    REG_DWORD    0x2\r\n\r\n";
        assert_eq!(parse_reg_value(text, "HwSchMode").as_deref(), Some("0x2"));
        assert_eq!(dword("0x2"), Some(2));
        let text = "    F:\\Games\\vodka.exe    REG_SZ    GpuPreference=2;\r\n";
        assert_eq!(parse_reg_value(text, "F:\\Games\\vodka.exe").as_deref(), Some("GpuPreference=2;"));
    }

    #[test]
    fn nvidia_versions_come_from_the_umd_version() {
        // 32.0.15.7216
        let umd = (32u64 << 48) | (15 << 16) | 7216;
        assert_eq!(nvidia_version(umd), (572, 16));
        // 32.0.16.2147 → 621.47
        assert_eq!(nvidia_version((32u64 << 48) | (16 << 16) | 2147), (621, 47));
    }

    #[test]
    fn saves_import_keeps_a_backup() {
        let temp = tempfile::tempdir().unwrap();
        let larp = temp.path().join("larp").join("data");
        let slot = larp.join(TITLE).join("saves").join("0009000000000001").join("t").join("SARC0001~x").join("v1");
        fs::create_dir_all(&slot).unwrap();
        fs::write(slot.join("0"), b"save").unwrap();
        let vodka = temp.path().join("vodka");
        let own = vodka.join(TITLE).join("saves").join("old");
        fs::create_dir_all(&own).unwrap();

        // find_saves also looks in this machine's own AppData: keep only the one made here.
        let found: Vec<_> = find_saves(&vodka, Some(&larp)).into_iter().filter(|s| s.data_dir == larp).collect();
        assert_eq!(found.len(), 1);
        assert_eq!(found[0].slots, 1);

        let message = import_saves(&larp, &vodka).unwrap();
        assert!(message.contains("Imported 1"), "{message}");
        assert!(vodka.join(TITLE).join("saves").join("0009000000000001").is_dir());
        let backups = fs::read_dir(vodka.join(TITLE)).unwrap().flatten().filter(|e| e.file_name().to_string_lossy().starts_with("saves-backup-")).count();
        assert_eq!(backups, 1);
    }

    #[test]
    fn shader_replace_audit_flags_and_removes_foreign_packs() {
        assert!(!SHIPPED_SHADERS.is_empty(), "build.rs should populate SHIPPED_SHADERS");
        let temp = tempfile::tempdir().unwrap();
        let dir = temp.path().join("shader-replace");
        fs::create_dir_all(&dir).unwrap();
        let shipped = SHIPPED_SHADERS[0];
        for name in SHIPPED_SHADERS {
            fs::write(dir.join(name), b"vodka").unwrap();
        }

        let mut cfg = Config::default();
        cfg.paths.shader_replace = dir.clone();
        let clean = check_shader_replace(&cfg, temp.path());
        assert_eq!(clean.status, Status::Ok);
        assert!(clean.fix.is_none());

        fs::write(dir.join(".shader-pack-version"), b"1").unwrap();
        fs::write(dir.join("a53a7977fe762268.compute.dxil"), b"foreign").unwrap();
        let dirty = check_shader_replace(&cfg, temp.path());
        assert_eq!(dirty.status, Status::Bad);
        assert_eq!(dirty.fix, Some("Remove foreign shaders"));
        assert!(dirty.detail.contains("Victory"), "{}", dirty.detail);

        let msg = apply("shaders", &cfg, temp.path(), temp.path()).unwrap();
        assert!(msg.contains("Removed 2"), "{msg}");
        assert!(dir.join(shipped).is_file(), "VODKA's shipped file must remain");
        assert!(!dir.join(".shader-pack-version").exists());
        assert!(!dir.join("a53a7977fe762268.compute.dxil").exists());

        let after = check_shader_replace(&cfg, temp.path());
        assert_eq!(after.status, Status::Ok);
    }

    #[test]
    fn shader_replace_audit_flags_an_incomplete_pack() {
        let temp = tempfile::tempdir().unwrap();
        let dir = temp.path().join("shader-replace");
        fs::create_dir_all(&dir).unwrap();
        let gone = SHIPPED_SHADERS.iter().copied().find(|n| n.ends_with(".dxil")).unwrap();
        for name in SHIPPED_SHADERS.iter().filter(|n| **n != gone) {
            fs::write(dir.join(name), b"vodka").unwrap();
        }
        let mut cfg = Config::default();
        cfg.paths.shader_replace = dir.clone();

        let audit = audit_shader_replace(&dir);
        assert_eq!(audit.missing_files, vec![gone.to_owned()]);
        assert_eq!(audit.expected_files, SHIPPED_SHADERS.len());
        let incomplete = check_shader_replace(&cfg, temp.path());
        // No manifest beside the folder: the built-in list only warns.
        assert_eq!(incomplete.status, Status::Warn);
        assert!(incomplete.detail.contains("Incomplete: 1 of"), "{}", incomplete.detail);
        assert!(incomplete.detail.contains(gone), "{}", incomplete.detail);
        assert!(incomplete.fix.is_none());

        fs::write(dir.join(gone.to_ascii_uppercase()), b"vodka").unwrap();
        assert_eq!(check_shader_replace(&cfg, temp.path()).status, Status::Ok);
    }

    #[test]
    fn shader_replace_audit_uses_the_synced_manifest_for_an_incomplete_pack() {
        let temp = tempfile::tempdir().unwrap();
        let dir = temp.path().join("shader-replace");
        fs::create_dir_all(&dir).unwrap();
        let manifest = crate::runtimes::ShaderManifest {
            tag: "v-test".into(),
            archive_sha256: "00".into(),
            files: ["Alpha.dxil", "beta.dxil", "gamma.dxil"]
                .into_iter()
                .map(|n| (n.to_owned(), "00".to_owned()))
                .collect(),
        };
        fs::write(
            temp.path().join(crate::runtimes::SHADER_MANIFEST_NAME),
            serde_json::to_string(&manifest).unwrap(),
        )
        .unwrap();
        // Case differs from the manifest on purpose; gamma.dxil is missing.
        fs::write(dir.join("ALPHA.DXIL"), b"vodka").unwrap();
        fs::write(dir.join("beta.dxil"), b"vodka").unwrap();
        let mut cfg = Config::default();
        cfg.paths.shader_replace = dir.clone();

        let audit = audit_shader_replace(&dir);
        assert!(audit.expected_from_manifest);
        assert!(audit.foreign_files.is_empty(), "{:?}", audit.foreign_files);
        assert_eq!(audit.missing_files, vec!["gamma.dxil".to_owned()]);
        assert_eq!(audit.expected_files, 3);
        let incomplete = check_shader_replace(&cfg, temp.path());
        // The synced pack's own list is authoritative: an incomplete pack is Bad.
        assert_eq!(incomplete.status, Status::Bad);
        assert!(incomplete.detail.contains("Incomplete: 1 of 3"), "{}", incomplete.detail);
        assert!(incomplete.detail.contains("gamma.dxil"), "{}", incomplete.detail);

        fs::write(dir.join("gamma.dxil"), b"vodka").unwrap();
        assert_eq!(check_shader_replace(&cfg, temp.path()).status, Status::Ok);
    }

    #[test]
    fn defender_exclusion_matching_and_parsing_work() {
        let excl = vec![
            r"C:\Users\Alice\AppData\Roaming\app.vglalala.vodka-rdna\".to_owned(),
            r"D:\".to_owned(),
        ];
        assert!(path_is_excluded(r"c:\users\alice\appdata\roaming\app.vglalala.vodka-rdna\cache", &excl));
        assert!(path_is_excluded(r"C:/Users/Alice/AppData/Roaming/app.vglalala.vodka-rdna", &excl));
        assert!(path_is_excluded(r"D:\Games\cache", &excl));
        assert!(!path_is_excluded(r"C:\Users\Alice\AppData\Roaming\app.vglalala.vodka-rdna-other", &excl));
        assert!(!path_is_excluded(r"E:\cache", &excl));

        assert_eq!(parse_defender_output("STATE=OFF\n"), DefenderState::Off);
        assert_eq!(parse_defender_output("STATE=ON\nADMIN_REQUIRED\n"), DefenderState::AdminRequired);
        assert_eq!(
            parse_defender_output("STATE=ON\nEXCL=C:\\Cache\nEXCL=D:\\AMD\\DxCache\n"),
            DefenderState::Exclusions(vec!["C:\\Cache".into(), "D:\\AMD\\DxCache".into()])
        );
    }

    #[test]
    fn cache_drive_detects_nvme_sata_and_hdd() {
        let drives = parse_drive_storage(
            "C|NVMe|SSD|Lexar SSD ARES 2TB\n\
             E|SATA|SSD|Samsung 870 EVO\n\
             F|SATA|HDD|WDC WD40EZAZ\n",
        );
        assert_eq!(drives.len(), 3);

        let nvme = check_cache_drive_with(Path::new(r"C:\vodka\cache"), &drives);
        assert_eq!(nvme.status, Status::Ok);
        assert!(nvme.fix.is_none());

        let sata = check_cache_drive_with(Path::new(r"E:\vodka\cache"), &drives);
        assert_eq!(sata.status, Status::Warn);
        assert_eq!(sata.fix, Some("Choose NVMe cache folder"));
        assert!(sata.detail.contains("C:"));

        let hdd = check_cache_drive_with(Path::new(r"F:\vodka\cache"), &drives);
        assert_eq!(hdd.status, Status::Bad);
        assert_eq!(hdd.fix, Some("Choose NVMe cache folder"));
    }
}
