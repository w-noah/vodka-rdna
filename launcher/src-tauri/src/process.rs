use std::{
    fs::{self, File, OpenOptions},
    io::{BufRead, BufReader, Read, Write},
    path::{Path, PathBuf},
    process::{Child, Command, ExitStatus, Stdio},
    sync::{Arc, Mutex, mpsc},
    thread,
    time::{Duration, Instant},
};

use anyhow::{Context, Result, ensure};
use serde::{Deserialize, Serialize};
use tauri::{AppHandle, Emitter, Manager};

use crate::{
    config::{self, Config},
    settings::{self, DEFAULT, SETTINGS, Values},
};

#[derive(Clone, Copy, Debug, Deserialize, PartialEq, Serialize)]
#[serde(rename_all = "camelCase")]
pub enum Kind {
    Play,
    Shaders,
    Profile,
}

impl Kind {
    fn label(self) -> &'static str {
        match self {
            Self::Play => "Play",
            Self::Shaders => "Prepare Shaders",
            Self::Profile => "NVIDIA Shader Profile",
        }
    }
}

#[derive(Clone, Serialize)]
#[serde(rename_all = "camelCase")]
struct Status {
    kind: Kind,
    active: bool,
    message: String,
    done: Option<u64>,
    total: Option<u64>,
    failed: bool,
}

#[derive(Serialize, Clone)]
pub struct Line {
    pub source: &'static str,
    pub text: String,
}

#[derive(Default)]
struct Active {
    kind: Option<Kind>,
    child: Option<Child>,
    cancelled: bool,
}

#[derive(Clone, Default)]
pub struct Runner {
    active: Arc<Mutex<Active>>,
}

pub fn command(path: impl AsRef<std::ffi::OsStr>) -> Command {
    let mut command = Command::new(path);
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        command.creation_flags(0x0800_0000); // CREATE_NO_WINDOW
    }
    command
}

fn ps_single_quote(text: &str) -> String {
    format!("'{}'", text.replace('\'', "''"))
}

#[cfg(windows)]
pub(crate) fn run_nvprofile_elevated(exe: &Path, root: &Path) -> bool {
    let script = format!(
        "$p = Start-Process -FilePath {} -ArgumentList 'nvprofile' -WorkingDirectory {} -Verb RunAs -Wait -PassThru; exit $p.ExitCode",
        ps_single_quote(&exe.to_string_lossy()),
        ps_single_quote(&root.to_string_lossy()),
    );
    command("powershell.exe")
        .args(["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command", &script])
        .status()
        .is_ok_and(|s| s.success() || s.code() == Some(3))
}

#[cfg(not(windows))]
pub(crate) fn run_nvprofile_elevated(_exe: &Path, _root: &Path) -> bool {
    false
}

/// Pulls the latest replacement shaders from OG VODKA (`skuza-oss/vodka`) into
/// `root/shader-replace/` before Play or Prepare Shaders (unless the user configured
/// a custom `shader_replace` path). Falls back to existing local shaders if offline.
fn sync_latest_og_shaders(config: &Config, root: &Path, output: &mut Output) -> Result<()> {
    if !config.paths.shader_replace.as_os_str().is_empty() {
        return Ok(());
    }
    output.message("Checking latest OG VODKA shaders…");
    match crate::runtimes::sync_latest_shaders(root, |message, bytes, total| {
        if let Some(total) = total.filter(|&t| t > 0) {
            let pct = (bytes.saturating_mul(100) / total).min(100);
            output.message(format!("{message} ({pct}%)"));
        } else {
            output.message(message);
        }
    }) {
        Ok(crate::runtimes::ShaderSyncOutcome::UpToDate { tag, count }) => {
            output.note(format!(
                "OG VODKA replacement shaders are up to date ({tag}, {count} files)."
            ));
            Ok(())
        }
        Ok(crate::runtimes::ShaderSyncOutcome::Updated {
            previous_tag,
            tag,
            count,
            removed,
        }) => {
            let detail = match previous_tag {
                Some(prev) if prev != tag => format!("{prev} -> {tag}"),
                _ => tag,
            };
            let pruned = if removed > 0 {
                format!(", {removed} retired removed")
            } else {
                String::new()
            };
            output.note(format!(
                "Updated OG VODKA replacement shaders ({detail}, {count} files{pruned})."
            ));
            Ok(())
        }
        Err(error) => {
            let dir = root.join("shader-replace");
            if crate::runtimes::has_local_shaders(&dir) {
                output.note(format!(
                    "Warning: could not check latest OG VODKA shaders ({error:#}); continuing with existing local shader-replace/."
                ));
                Ok(())
            } else {
                anyhow::bail!(
                    "Missing 'shader-replace' folder next to vodka.exe ({}) and could not download latest OG VODKA shaders: {error:#}",
                    dir.display()
                );
            }
        }
    }
}

/// Warns in the launcher console before Play / Prepare Shaders when foreign
/// files (such as Victory or LarpCity shader packs) are mixed into
/// VODKA's `shader-replace/` folder.
fn warn_foreign_shaders(config: &Config, root: &Path, output: &mut Output) {
    let Some(dir) = crate::pcsetup::resolve_shader_replace_dir(config, root) else {
        return;
    };
    let audit = crate::pcsetup::audit_shader_replace(&dir);
    if audit.foreign_files.is_empty() {
        return;
    }
    let marker = if audit.has_victory_marker {
        " (Victory shader pack detected)"
    } else {
        ""
    };
    output.note(&format!(
        "Warning: found {} foreign file(s) in shader-replace{marker} — foreign shader packs can cause missing pipelines or a black 3D world. Open PC Setup -> Remove foreign shaders to clean it.",
        audit.foreign_files.len(),
    ));
}

/// Silently ensures the NVIDIA driver shader-heap profile is registered for
/// `vodka.exe` before launching Play; prompts UAC once only when exit code 2
/// indicates the profile needs administrator privileges to be created/updated.
fn ensure_nvprofile(exe: &Path, root: &Path, output: &mut Output) {
    let is_nvidia = crate::hardware::detect()
        .gpu
        .is_some_and(|gpu| gpu.to_ascii_lowercase().contains("nvidia"));
    if !is_nvidia || !exe.is_file() {
        return;
    }
    let Ok(status) = command(exe).current_dir(root).arg("nvprofile").status() else {
        return;
    };
    if status.code() == Some(2) {
        output.message("Applying NVIDIA driver shader profile (UAC prompt)…");
        output.note("NVIDIA driver shader heap profile needs one-time administrator approval.");
        if run_nvprofile_elevated(exe, root) {
            output.note("NVIDIA driver shader heap profile applied.");
        } else {
            output.note("Skipped NVIDIA driver shader heap profile (elevation canceled or failed); continuing launch.");
        }
    }
}

pub fn runtime_dir(exe: &Path) -> Result<PathBuf> {
    config::validate_path("larpExe", exe)?;
    Ok(exe
        .parent()
        .context("The LARP executable needs a parent directory")?
        .to_owned())
}

/// Whether Intel's XeSS frame generation is the generator for this launch:
/// asked for by name, or the generator left on Auto where there is no DLSS
/// frame generation (no Streamline, or not an NVIDIA card) and Intel's frame
/// generation and latency libraries are in `xess_dir`. FSR's frame generation trails the shadow and
/// rear of a driven vehicle where XeSS's does not.
fn xess_generates(generator: Option<&str>, dlss_can_generate: bool, xess_dir: &Path) -> bool {
    match generator {
        Some("xess") => true,
        None | Some("default") | Some("") => {
            !dlss_can_generate && xess_dir.join("libxess_fg.dll").is_file() && xess_dir.join("libxell.dll").is_file()
        }
        _ => false,
    }
}

fn resolve_runtime_dir(root: &Path, game_dir: &Path, subdir: &str, marker: &str) -> Option<PathBuf> {
    [root.join(subdir), game_dir.join("bin").join(subdir)]
        .into_iter()
        .find(|dir| dir.join(marker).is_file())
}

fn resolve_mfg_unlocker(
    root: &Path,
    game_dir: &Path,
    launch: &config::LaunchOptions,
    streamline_present: bool,
) -> Result<Option<PathBuf>> {
    if !launch.use_mfg_unlocker || !streamline_present {
        return Ok(None);
    }
    if !launch.mfg_unlocker.as_os_str().is_empty() {
        config::validate_path("mfgUnlocker", &launch.mfg_unlocker)?;
        return Ok(Some(launch.mfg_unlocker.clone()));
    }
    Ok([
        root.join("mfg").join("MFGUnlocker.dll"),
        game_dir.join("bin").join("mfg").join("MFGUnlocker.dll"),
    ]
    .into_iter()
    .find(|file| file.is_file()))
}

/// The MFG Unlocker's overlay settings, beside the working directory.
const MFG_UI_INI: &str = "RTX40MFG-UI.ini";

/// `text` (an `RTX40MFG-UI.ini`) with `[Overlay] FirstLaunchMenuShown=1`, so
/// the unlocker does not open its menu over the game on the first start, or
/// `None` when it already says so. Users still open it with its hotkey.
fn mfg_menu_marked_seen(text: &str) -> Option<String> {
    let mut lines: Vec<String> = text.lines().map(str::to_owned).collect();
    let mut section = String::new();
    let mut overlay_end = None;
    for (i, line) in lines.iter_mut().enumerate() {
        let trimmed = line.trim();
        if trimmed.starts_with('[') {
            section = trimmed.to_ascii_lowercase();
            continue;
        }
        if section == "[overlay]" {
            overlay_end = Some(i + 1);
            if let Some((key, value)) = trimmed.split_once('=') {
                if key.trim().eq_ignore_ascii_case("FirstLaunchMenuShown") {
                    if value.trim() == "1" {
                        return None;
                    }
                    *line = "FirstLaunchMenuShown=1".to_owned();
                    return Some(lines.join("\r\n") + "\r\n");
                }
            }
        }
    }
    match overlay_end.or_else(|| lines.iter().position(|l| l.trim().eq_ignore_ascii_case("[overlay]")).map(|i| i + 1)) {
        Some(at) => lines.insert(at, "FirstLaunchMenuShown=1".to_owned()),
        None => {
            if lines.last().is_some_and(|l| !l.trim().is_empty()) {
                lines.push(String::new());
            }
            lines.push("[Overlay]".to_owned());
            lines.push("FirstLaunchMenuShown=1".to_owned());
        }
    }
    Some(lines.join("\r\n") + "\r\n")
}

fn overlay_theme_env(theme: &config::Theme) -> String {
    let mut parts = Vec::with_capacity(1 + theme.colors.len());
    parts.push(theme.preset.clone());
    for (key, value) in &theme.colors {
        parts.push(format!("{key}={value}"));
    }
    parts.join(";")
}

/// The `LARP_*` variables `prepare_command` sets (or leaves unset on purpose) from the
/// launcher's settings. The settings page's own launch keys (`SETTINGS` entries with an `env`,
/// such as `LARP_RESOLUTION`) are managed too, through [`is_managed_larp_env`].
const MANAGED_LARP_ENV_KEYS: &[&str] = &[
    "LARP_LOG",
    "LARP_DIAGNOSTIC",
    "LARP_CRASH_LOG",
    "LARP_CRASH_DUMP_DIR",
    "LARP_D3D12_DRED",
    "LARP_D3D12_DEBUG",
    "LARP_STALL_S",
    "LARP_GAME_DIR",
    "LARP_CACHE_DIR",
    "LARP_SHADER_REPLACE",
    "LARP_DATA_DIR",
    "LARP_DLSS_PATH",
    "LARP_FSR_PATH",
    "LARP_XESS_PATH",
    "LARP_STREAMLINE_DIR",
    "LARP_MNK_BINDINGS",
    "LARP_OVERLAY_THEME",
    "LARP_OVERLAY_LANG",
    "LARP_XESS_FG",
    "LARP_MFG_UNLOCKER",
    "LARP_DLSS_PRESET",
    "LARP_DLSS_INT8",
    "LARP_DLSS_INT8_DIR",
    "LARP_OWNED",
    "LARP_RT",
    "LARP_SUBRENDER_WORKERS",
    "LARP_PIPELINE_WORKERS",
    "LARP_LAZY_PIPELINES",
    "LARP_PERF_OVERLAY",
    "LARP_HIDE_PIPELINE_BANNER",
    "LARP_GAME_LANGUAGE",
    "LARP_ULTRAWIDE",
    "LARP_NO_TEARING",
    "LARP_VSYNC",
    "LARP_ASYNC_COMPUTE",
    "LARP_WEATHER_FIX",
    "LARP_DS_TRIGGERS",
    "LARP_DS_HAPTICS",
    "LARP_DS_TRIGGER_STRENGTH",
    "LARP_DS_LIGHTBAR",
    "LARP_MIP_BIAS",
    "LARP_KEPT_MIPS_MB",
    "LARP_DSTORAGE_CACHE_GB",
    "LARP_SKIP_INTRO",
    "LARP_NO_MODS",
    "LARP_SCRIPT_HOOKS",
];

/// A `LARP_*` variable (its name in upper case) the launcher owns: cleared before each launch
/// so a value from an earlier run or the launcher's own environment cannot leak into this one.
/// Any other `LARP_*` variable is a user's diagnostic or tuning override and passes through.
fn is_managed_larp_env(upper_name: &str) -> bool {
    MANAGED_LARP_ENV_KEYS.contains(&upper_name)
        || SETTINGS
            .iter()
            .filter_map(|def| def.env)
            .any(|key| key.eq_ignore_ascii_case(upper_name))
}

fn prepare_command(config: &Config, root: &Path, kind: Kind) -> Result<Command> {
    let paths = &config.paths;
    ensure!(
        !config::is_launcher_exe(&paths.larp_exe),
        "VODKA Executable is set to vodka-launcher.exe (the launcher itself). Select vodka.exe in Settings -> Game & Paths."
    );
    // (the Zen 5 build when this CPU runs it: shaders are prepared and the
    // game plays with the same program, whose hash names the pipeline cache)
    let mut child = command(&crate::cpu::game_exe(&paths.larp_exe, config.launch.cpu_optimized));
    child.current_dir(root);
    child
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());

    // Clear only the launcher's own `LARP_*` keys: user overrides such as
    // `LARP_PIPELINE_WORKERS` or `LARP_RT_FAST_TRACE` reach the game (#57, #66).
    for (key, _) in std::env::vars_os() {
        let name = key.to_string_lossy().to_ascii_uppercase();
        if is_managed_larp_env(&name) {
            child.env_remove(key);
        }
    }
    let diag = config.launch.diagnostic_mode;
    child
        .env("LARP_LOG", if diag { "info,larp=debug" } else { "info" })
        .env("NO_COLOR", "1")
        .env("RUST_BACKTRACE", if diag { "full" } else { "1" });
    if diag {
        child
            .env("LARP_DIAGNOSTIC", "1")
            .env("LARP_D3D12_DRED", "1")
            .env("LARP_D3D12_DEBUG", "1")
            .env("LARP_STALL_S", "10");
    }
    if let Ok(data) = config::data_dir(&paths.data_dir) {
        child.env("LARP_CRASH_LOG", data.join("7952987A").join("crashes.log"));
    }
    if kind == Kind::Profile {
        return Ok(child);
    }

    config::validate_path("gameDir", &paths.game_dir)?;
    config::validate_path("cacheDir", &paths.cache_dir)?;
    config::validate_path("shaderReplace", &paths.shader_replace)?;

    fs::create_dir_all(&paths.cache_dir).context("Creating the shader cache directory")?;
    child
        .env("LARP_GAME_DIR", &paths.game_dir)
        .env("LARP_CACHE_DIR", &paths.cache_dir);
    let shader_replace = if !paths.shader_replace.as_os_str().is_empty() {
        if !paths.shader_replace.is_dir() {
            anyhow::bail!(
                "The configured shader-replace folder does not exist: {}. Install the replacement shaders on the Runtimes page or fix Shader Replacements in Settings -> Advanced.",
                paths.shader_replace.display()
            );
        }
        paths.shader_replace.clone()
    } else {
        // Automatic bundled `shader-replace/` is synced from OG VODKA on launch.
        root.join("shader-replace")
    };
    child.env("LARP_SHADER_REPLACE", shader_replace);
    if let Some(workers) = config.launch.pipeline_workers {
        child.env("LARP_PIPELINE_WORKERS", workers.to_string());
    }
    // A bindings.ini path kept in the config whose file is gone (a fresh install over the same
    // folder, or the file deleted) gets the default bindings written back, or else the
    // automatic location below, rather than refusing to start (#66). A path that names an
    // existing file of another kind is still refused.
    let configured_bindings = if paths.bindings.as_os_str().is_empty() {
        None
    } else {
        let is_ini = paths
            .bindings
            .extension()
            .is_some_and(|ext| ext.eq_ignore_ascii_case("ini"));
        if is_ini && !paths.bindings.exists() && kind == Kind::Play {
            match crate::bindings::save(&paths.bindings, crate::bindings::Bindings::default()) {
                Ok(_) => eprintln!(
                    "bindings.ini was missing at {}: wrote the default bindings there",
                    paths.bindings.display()
                ),
                Err(error) => eprintln!(
                    "bindings.ini was missing at {} and could not be written ({error:#}): using the automatic location",
                    paths.bindings.display()
                ),
            }
        }
        if paths.bindings.exists() {
            config::validate_path("bindings", &paths.bindings)?;
            Some(paths.bindings.clone())
        } else if is_ini && kind == Kind::Shaders {
            Some(paths.bindings.clone())
        } else {
            None
        }
    };
    // Preparing shaders only reads the saved settings: an unusable data folder
    // must not stop it (it then prepares without them), though it stops Play.
    match config::data_dir(&paths.data_dir) {
        Ok(data) => {
            child.env("LARP_DATA_DIR", data);
        }
        Err(error) if kind == Kind::Shaders => {
            eprintln!("data folder unavailable, preparing without saved settings: {error:#}");
        }
        Err(error) => return Err(error),
    }
    let dlss_dir = resolve_runtime_dir(root, &paths.game_dir, "dlss", "nvngx_dlss.dll")
        .unwrap_or_else(|| root.join("dlss"));
    let fsr_dir = resolve_runtime_dir(
        root,
        &paths.game_dir,
        "fsr",
        "amd_fidelityfx_loader_dx12.dll",
    )
    .unwrap_or_else(|| root.join("fsr"));
    let xess_dir = resolve_runtime_dir(root, &paths.game_dir, "xess", "libxess.dll")
        .or_else(|| resolve_runtime_dir(root, &paths.game_dir, "xess", "libxess_fg.dll"))
        .unwrap_or_else(|| root.join("xess"));
    let streamline_dir =
        resolve_runtime_dir(root, &paths.game_dir, "streamline", "sl.interposer.dll");
    child
        .env("LARP_DLSS_PATH", dlss_dir)
        .env("LARP_FSR_PATH", fsr_dir)
        .env("LARP_XESS_PATH", &xess_dir);
    if let Some(ref dir) = streamline_dir {
        child.env("LARP_STREAMLINE_DIR", dir);
    }
    let bindings_file = if let Some(configured) = configured_bindings {
        Some(configured)
    } else {
        let candidate = paths.game_dir.join("bindings.ini");
        if candidate.is_file() || kind == Kind::Shaders {
            Some(candidate)
        } else if crate::bindings::save(&candidate, crate::bindings::Bindings::default()).is_ok() {
            Some(candidate)
        } else {
            let fallback = paths.data_dir.join("bindings.ini");
            if fallback.is_file()
                || crate::bindings::save(&fallback, crate::bindings::Bindings::default()).is_ok()
            {
                Some(fallback)
            } else {
                None
            }
        }
    };
    if let Some(bindings) = bindings_file {
        child.env("LARP_MNK_BINDINGS", bindings);
    }
    child.env("LARP_OVERLAY_THEME", overlay_theme_env(&config.theme));
    if !config.launch.overlay_language.is_empty() && config.launch.overlay_language != "auto" {
        child.env("LARP_OVERLAY_LANG", &config.launch.overlay_language);
    } else if config.language.len() >= 2 && config.language[..2].eq_ignore_ascii_case("zh") {
        child.env("LARP_OVERLAY_LANG", &config.language);
    }

    let launch = &config.launch;
    let saved_settings = crate::settings::load(&paths.data_dir).unwrap_or_default();
    // Auto: XeSS where its files are and DLSS frame generation cannot run (no Streamline, or not an
    // NVIDIA card), as `larp_gpu::dlssfg` picks it.
    let hardware = crate::hardware::detect();
    let nvidia = hardware.vendor_id == Some(0x10de)
        || hardware.gpu.as_deref().is_some_and(|gpu| gpu.to_ascii_lowercase().contains("nvidia"));
    let xess_fg_mult = if xess_generates(
        saved_settings.get("frame_generator").map(String::as_str),
        streamline_dir.is_some() && nvidia,
        &xess_dir,
    ) {
        match saved_settings.get("frame_generation").map(String::as_str) {
            Some("2x") => Some("2"),
            Some("3x") => Some("3"),
            Some("4x") => Some("4"),
            _ => None,
        }
    } else {
        None
    };
    if let Some(mult) = xess_fg_mult {
        child.env("LARP_XESS_FG", mult);
    } else if let Some(mfg) =
        match resolve_mfg_unlocker(root, &paths.game_dir, launch, streamline_dir.is_some()) {
            Ok(mfg) => mfg,
            // A stale unlocker path stops Play, not shader preparation.
            Err(error) if kind == Kind::Shaders => {
                eprintln!("MFG unlocker ignored while preparing shaders: {error:#}");
                None
            }
            Err(error) => return Err(error),
        }
    {
        child.env("LARP_MFG_UNLOCKER", mfg);
        // VODKA already configures the unlocker: keep its first-launch menu closed.
        if kind == Kind::Play {
            let ini = root.join(MFG_UI_INI);
            let text = fs::read_to_string(&ini).unwrap_or_default();
            if let Some(seen) = mfg_menu_marked_seen(&text) {
                if let Err(error) = fs::write(&ini, seen) {
                    eprintln!("could not write {}: {error}", ini.display());
                }
            }
        }
    }
    if launch.resolution != DEFAULT {
        let resolution = SETTINGS.iter().find(|def| def.key == "resolution").unwrap();
        child.env(resolution.env.unwrap(), &launch.resolution);
    }
    if launch.dlss_preset != DEFAULT {
        child.env("LARP_DLSS_PRESET", &launch.dlss_preset);
    }
    if launch.dlss_int8 != "off" {
        let dir = resolve_runtime_dir(root, &paths.game_dir, "dlss-int8", "dlssg_sm86.dll")
            .unwrap_or_else(|| root.join("dlss-int8"));
        child
            .env("LARP_DLSS_INT8", &launch.dlss_int8)
            .env("LARP_DLSS_INT8_DIR", dir);
    }
    let owned = [
        (launch.ultimate_edition, "9PN4LLBR8RCH"),
        (launch.add_on_pack, "9PLVSSH8849X"),
    ]
    .into_iter()
    .filter_map(|(owned, id)| owned.then_some(id))
    .collect::<Vec<_>>();
    if !owned.is_empty() {
        child.env("LARP_OWNED", owned.join(","));
    }

    child
        .env("LARP_RT", "hardware")
        .env(
            "LARP_SUBRENDER_WORKERS",
            launch.subrender_workers.to_string(),
        )
        .env(
            "LARP_LAZY_PIPELINES",
            if launch.lazy_pipelines { "1" } else { "0" },
        )
        .env(
            "LARP_PERF_OVERLAY",
            if launch.perf_overlay { "1" } else { "0" },
        )
        .env("LARP_ULTRAWIDE", if launch.ultrawide { "1" } else { "0" });
    if launch.hide_pipeline_banner {
        child.env("LARP_HIDE_PIPELINE_BANNER", "1");
    }
    if !launch.game_language.is_empty() && launch.game_language != "auto" {
        child.env("LARP_GAME_LANGUAGE", &launch.game_language);
    }
    if !launch.allow_tearing {
        child.env("LARP_NO_TEARING", "1");
    }
    if launch.vsync {
        child.env("LARP_VSYNC", "1");
    }
    if !launch.async_compute {
        child.env("LARP_ASYNC_COMPUTE", "0");
    }
    if launch.weather_fix {
        child.env("LARP_WEATHER_FIX", "1");
    }
    // DualSense: left unset when on, so they turn on only while a PlayStation
    // pad is connected (`1` would force the PS5 rumble curve on Xbox pads too).
    if !launch.ds_triggers {
        child.env("LARP_DS_TRIGGERS", "0");
    }
    if !launch.ds_haptics {
        child.env("LARP_DS_HAPTICS", "0");
    }
    if matches!(launch.ds_trigger_strength.as_str(), "strong" | "medium" | "weak" | "off") {
        child.env("LARP_DS_TRIGGER_STRENGTH", &launch.ds_trigger_strength);
    }
    if launch.ds_lightbar != "dynamic" && !launch.ds_lightbar.is_empty() {
        child.env("LARP_DS_LIGHTBAR", &launch.ds_lightbar);
    }
    if let Some(bias) = launch.mip_bias {
        child.env("LARP_MIP_BIAS", bias.to_string());
    }
    if let Some(mb) = launch.kept_mips_mb {
        child.env("LARP_KEPT_MIPS_MB", mb.to_string());
    }
    if let Some(cap) = launch.dstorage_cache_gb {
        child.env("LARP_DSTORAGE_CACHE_GB", cap.to_string());
    }
    if !config.mods.enabled {
        child.env("LARP_NO_MODS", "1");
    } else {
        let active_hooks: Vec<&Path> = config
            .mods
            .script_hooks
            .iter()
            .filter(|h| h.enabled && h.path.is_file())
            .map(|h| h.path.as_path())
            .collect();
        if !active_hooks.is_empty()
            && let Ok(joined) = std::env::join_paths(&active_hooks)
        {
            child.env("LARP_SCRIPT_HOOKS", joined);
        }
    }

    if launch.skip_intro {
        child.env("LARP_SKIP_INTRO", "1");
    }
    // RX 9000 (RDNA 4): the memory tuning on by default (`hardware::RDNA4_MEMORY_ENV`).
    // A value in the player's own environment is left as it is, and the
    // custom environment variables below come after, so either wins.
    if crate::hardware::detect().rdna4 {
        for (key, value) in rdna4_defaults(|key| std::env::var_os(key).is_some()) {
            child.env(key, value);
        }
    }
    for (key, value) in &launch.custom_env {
        child.env(key, value);
    }
    if kind == Kind::Shaders {
        return Ok(child);
    }
    child
        .arg("run")
        .arg(config::title_exe(&paths.game_dir).with_context(|| {
            format!("No executable named by {} in the game folder", config::MANIFEST)
        })?)
        .arg("--execute")
        .args(["--console", &launch.console]);
    for (flag, value) in [
        ("--stream-budget", launch.stream_budget),
        ("--card-budget", launch.card_budget),
    ] {
        if let Some(value) = value {
            child.arg(flag).arg(value.to_string());
        }
    }
    child.arg("--");
    if launch.skip_intro {
        // -skipToIIS passes the startup logos; LARP_SKIP_INTRO also skips the
        // intro movie (MiniXS's Bink skipper, GPL-3.0).
        child.arg("-skipToIIS");
    }
    Ok(child)
}

/// The RDNA 4 memory defaults that `already_set` (the launcher's own
/// environment) does not set.
fn rdna4_defaults(already_set: impl Fn(&str) -> bool) -> Vec<(&'static str, &'static str)> {
    crate::hardware::RDNA4_MEMORY_ENV
        .iter()
        .copied()
        .filter(|(key, _)| !already_set(key))
        .collect()
}

fn progress(text: &str) -> Option<(u64, u64)> {
    let text = text.trim();
    if let Some(rest) = text.strip_prefix("PROGRESS ") {
        let (done, total) = rest.split_whitespace().next()?.split_once('/')?;
        let (done, total): (u64, u64) = (done.parse().ok()?, total.parse().ok()?);
        return (total > 0).then_some((done.min(total), total));
    }
    if let Some(rest) = text.strip_prefix("programs ") {
        let (done, total) = rest.trim().split_once(" translated of ")?;
        let (done, total): (u64, u64) = (
            done.parse().ok()?,
            total.split_whitespace().next()?.parse().ok()?,
        );
        return (total > 0).then_some((done.min(total), total));
    }
    None
}

fn pipeline_unavailable(text: &str) -> Option<String> {
    let reason = text.trim().strip_prefix("PIPELINE_UNAVAILABLE ")?;
    Some(match reason {
        "missing-list" => "no recorded pipeline list is available".into(),
        "missing-settings" => "game settings are not available".into(),
        "missing-containers" => "some recorded pipelines refer to missing shader containers".into(),
        "process-specific-samplers" => "some pipeline samplers cannot be reused between launches".into(),
        "no-eligible-pipelines" => "no recorded pipelines were eligible for preparation".into(),
        _ => format!("recorded pipeline preparation is unavailable ({reason})"),
    })
}

fn pipeline_complete(text: &str) -> bool {
    let Some(count) = text.trim().strip_prefix("PIPELINE_COMPLETE ") else {
        return false;
    };
    let Some((done, total)) = count.split_once('/') else {
        return false;
    };
    matches!((done.parse::<u64>(), total.parse::<u64>()), (Ok(done), Ok(total)) if total > 0 && done == total)
}

fn read_lines(stream: impl Read, source: &'static str, output: mpsc::Sender<Line>) {
    let mut reader = BufReader::new(stream);
    let mut bytes = Vec::new();
    loop {
        bytes.clear();
        match reader.read_until(b'\n', &mut bytes) {
            Ok(0) => break,
            Ok(_) => {
                let text = String::from_utf8_lossy(&bytes)
                    .trim_end_matches(['\n', '\r'])
                    .to_owned();
                if output.send(Line { source, text }).is_err() {
                    break;
                }
            }
            Err(error) => {
                let _ = output.send(Line {
                    source,
                    text: format!("Reading process output: {error}"),
                });
                break;
            }
        }
    }
}

struct RunReport {
    exit: ExitStatus,
    unknown_prepare: bool,
    compatibility_mode: bool,
    pipeline_unavailable: Option<String>,
    pipeline_complete: bool,
    /// The first Rust panic VODKA printed (`panicked at <file>:<line>`), if any.
    panic: Option<String>,
    /// VODKA's own crash report lines (`larp: unhandled exception …` and the
    /// `title said:` lines after it), when the run ended on a fault.
    fault: Vec<String>,
}

struct Output {
    app: AppHandle,
    log: File,
    started_at: Instant,
    status: Status,
}

impl Output {
    fn message(&mut self, message: impl Into<String>) {
        self.status.message = message.into();
        let _ = self.app.emit("process-status", &self.status);
    }

    fn lines(&mut self, lines: &[Line]) {
        let elapsed = self.started_at.elapsed().as_secs_f64();
        for line in lines {
            let _ = writeln!(self.log, "[+{elapsed:08.3}s] [{}] {}", line.source, line.text);
        }
        let _ = self.log.flush();
        let _ = self.app.emit("process-log", lines);
    }

    fn log_only(&mut self, text: &str) {
        let elapsed = self.started_at.elapsed().as_secs_f64();
        for line in text.lines() {
            let _ = writeln!(self.log, "[+{elapsed:08.3}s] [launcher] {line}");
        }
        let _ = self.log.flush();
    }

    fn note(&mut self, text: impl Into<String>) {
        self.lines(&[Line {
            source: "launcher",
            text: text.into(),
        }]);
    }
}

impl Runner {
    pub fn busy(&self) -> bool {
        self.active.lock().unwrap().kind.is_some()
    }

    pub fn stop(&self) -> Result<()> {
        let mut active = self.active.lock().unwrap();
        if active.kind.is_some() {
            active.cancelled = true;
            if let Some(child) = active.child.as_mut()
                && child.try_wait()?.is_none()
            {
                child.kill().context("Stopping vodka.exe")?;
            }
        }
        Ok(())
    }

    pub fn start(
        &self,
        app: AppHandle,
        base: &Path,
        mut config: Config,
        kind: Kind,
        changes: Values,
    ) -> Result<()> {
        let mut active = self.active.lock().unwrap();
        ensure!(active.kind.is_none(), "An operation is already running");
        config.validate()?;
        if matches!(kind, Kind::Play | Kind::Shaders) {
            let hw = crate::hardware::detect();
            if hw.vendor_id == Some(0x1002) && !hw.amd_driver_ok {
                let detected = hw
                    .amd_driver
                    .as_deref()
                    .map(|v| format!("Adrenalin {v}"))
                    .unwrap_or_else(|| "unknown version".to_owned());
                anyhow::bail!(
                    "AMD Adrenalin {} or newer is required to launch (detected: {detected}). Please update your AMD graphics driver first.",
                    hw.min_amd_driver
                );
            }
            if kind == Kind::Play && !config.launch.graphics_override {
                let max_tier = crate::presets::Tier::from_id(hw.max_preset)
                    .unwrap_or(crate::presets::Tier::Low);
                let tier = crate::presets::resolve_tier(
                    &config.launch.graphics_preset,
                    max_tier,
                    false,
                );
                crate::presets::apply_to_launch(tier, &mut config.launch);
                let enforced = crate::presets::enforced_settings(tier);
                settings::save(&config.paths.data_dir, &enforced)?;
            } else if kind == Kind::Play {
                settings::save(&config.paths.data_dir, &changes)?;
            }
        }
        let root = runtime_dir(&config.paths.larp_exe)?;
        let mut first = prepare_command(&config, &root, kind)?;
        let safe_marker = base.join(SAFE_START_MARKER);
        let safe_start = kind == Kind::Play && take_safe_start(&safe_marker);
        if safe_start {
            apply_safe_start(&mut first);
        }
        let logs = base.join("logs");
        fs::create_dir_all(&logs)?;
        first.env("LARP_CRASH_DUMP_DIR", &logs);
        let log = OpenOptions::new()
            .create(true)
            .append(true)
            .open(logs.join("launcher.log"))?;
        let mut output = Output {
            app,
            log,
            started_at: Instant::now(),
            status: Status {
                kind,
                active: true,
                message: String::new(),
                done: None,
                total: None,
                failed: false,
            },
        };
        *active = Active {
            kind: Some(kind),
            child: None,
            cancelled: false,
        };
        drop(active);
        let runner = self.clone();
        output.message(format!("Starting {}", kind.label()));
        thread::spawn(move || {
            let unix_now = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map_or(0, |d| d.as_secs());
            let hw = crate::hardware::detect();
            let vram = hw
                .vram_bytes
                .map(|b| format!("{:.1} GB", b as f64 / (1024.0 * 1024.0 * 1024.0)))
                .unwrap_or_else(|| "?".into());
            output.log_only(&format!(
                "==================== SESSION START (unix={unix_now}) ====================\n\
                 launcher: {} (build {})\n\
                 hardware: gpu={} (VRAM {}) | cores={} | cpu={} ({}, {}P+{}E, compute {:.1}, {}) | os={}\n\
                 options: console={} res={} diag={} async_compute={} lazy_pipelines={} workers={} weather_fix={} mfg={}",
                env!("CARGO_PKG_VERSION"),
                env!("VODKA_BUILD_ID"),
                hw.gpu.as_deref().unwrap_or("unknown"),
                vram,
                hw.logical_cores,
                hw.cpu.name.as_deref().unwrap_or("unknown"),
                hw.cpu.arch,
                hw.cpu.p_cores,
                hw.cpu.e_cores,
                hw.cpu.compute,
                hw.cpu.tier,
                hw.os,
                config.launch.console,
                config.launch.resolution,
                config.launch.diagnostic_mode,
                config.launch.async_compute,
                config.launch.lazy_pipelines,
                config.launch.subrender_workers,
                config.launch.weather_fix,
                config.launch.use_mfg_unlocker,
            ));
            output.note(format!(
                "{} • {}",
                kind.label(),
                // (the program prepare_command starts: the Zen 5 build when it runs here)
                crate::cpu::game_exe(&config.paths.larp_exe, config.launch.cpu_optimized).display()
            ));
            if let Some(why) = crate::cpu::zen5_fallback(&config.paths.larp_exe, config.launch.cpu_optimized) {
                output.note(why);
            }
            if config.launch.diagnostic_mode {
                output.note("Diagnostic Mode ON: LARP_LOG=info,larp=debug, LARP_D3D12_DRED=1, LARP_D3D12_DEBUG=1, LARP_STALL_S=10, RUST_BACKTRACE=full, minidumps enabled (expect lower FPS).");
            }
            if !config.launch.custom_env.is_empty() {
                let pairs = config
                    .launch
                    .custom_env
                    .iter()
                    .map(|(k, v)| {
                        let upper = k.to_ascii_uppercase();
                        if upper.starts_with("LARP_") {
                            if MANAGED_LARP_ENV_KEYS.contains(&upper.as_str()) {
                                format!("{k}={v} (overrides launcher setting)")
                            } else {
                                format!("{k}={v}")
                            }
                        } else {
                            format!("{k}=<redacted>")
                        }
                    })
                    .collect::<Vec<_>>()
                    .join(" ");
                output.note(format!("Custom env: {pairs}"));
            }
            if safe_start {
                output.note("Safe start runs once with frame generation and Anti-Lag off. GPU crash diagnostics use automatic breadcrumbs and page faults unless overridden. Your saved settings are unchanged.");
            }
            let result = runner.run(first, &config, &root, &mut output);
            let mut safe_next = false;
            if !runner.active.lock().unwrap().cancelled {
                if let Ok(report) = &result {
                    if kind == Kind::Play
                        && !report.exit.success()
                        && report.panic.is_none()
                        && device_lost(report.exit.code())
                    {
                        safe_next = fs::write(&safe_marker, b"gpu device reset\n").is_ok();
                    }
                }
            }
            if kind == Kind::Play && config.launch.auto_minimize {
                if let Some(window) = output.app.get_webview_window("main") {
                    let _ = window.unminimize();
                    let _ = window.set_focus();
                }
            }
            let mut active = runner.active.lock().unwrap();
            output.status.active = false;
            let message = if active.cancelled {
                if kind == Kind::Play {
                    "Game stopped".into()
                } else {
                    "Operation canceled".into()
                }
            } else {
                match result {
                    Ok(report) if report.exit.success() => match report.pipeline_unavailable {
                        Some(reason) => format!("Shaders prepared; pipelines not prepared: {reason}. Run Prepare Shaders again when this is resolved."),
                        None if report.compatibility_mode => {
                            "Shader translation finished in compatibility mode".into()
                        }
                        None if kind == Kind::Shaders && !report.pipeline_complete => {
                            "Shaders prepared; recorded pipeline preparation was not confirmed".into()
                        }
                        None => format!("{} finished", kind.label()),
                    },
                    Ok(report) if kind == Kind::Profile && report.exit.code() == Some(3) => {
                        "NVIDIA shader profile needs no changes".into()
                    }
                    Ok(report) => {
                        output.status.failed = true;
                        let exit_summary = match report.exit.code() {
                            Some(raw) => format!("exit code {raw} ({:#010x})", raw as u32),
                            None => "terminated without exit code".into(),
                        };
                        output.log_only(&format!(
                            "process failed: {exit_summary}, elapsed={:.1}s, panic={:?}, fault_lines={}",
                            output.started_at.elapsed().as_secs_f64(),
                            report.panic,
                            report.fault.len(),
                        ));
                        let crash_tail = read_recent_crash_tail(&root, &config.paths.data_dir);
                        if !crash_tail.is_empty() {
                            output.log_only("--- recent crashes.log tail ---");
                            output.log_only(&crash_tail);
                            output.log_only("--- end crashes.log tail ---");
                        }
                        if kind == Kind::Profile && report.exit.code() == Some(2) {
                            "NVIDIA shader profile requires administrator rights".into()
                        } else {
                            diagnose_exit(kind, &report, &root, &config.paths.data_dir)
                        }
                    }
                    Err(error) => {
                        output.status.failed = true;
                        format!("{error:#}")
                    }
                }
            };
            let message = if safe_next {
                format!("{message} The next Play requests GPU crash data and turns off frame generation and Anti-Lag for one run.")
            } else {
                message
            };
            output.note(&message);
            output.message(message);
            *active = Active::default();
        });
        Ok(())
    }

    fn run(
        &self,
        mut first: Command,
        config: &Config,
        root: &Path,
        output: &mut Output,
    ) -> Result<RunReport> {
        let kind = output.status.kind;
        match kind {
            Kind::Play => {
                sync_latest_og_shaders(config, root, output)?;
                ensure!(!self.active.lock().unwrap().cancelled, "Operation canceled");
                warn_foreign_shaders(config, root, output);
                ensure_nvprofile(&crate::cpu::game_exe(&config.paths.larp_exe, config.launch.cpu_optimized), root, output);
                if first_start_prepare(root, &config.paths.cache_dir) {
                    self.prepare_before_play(config, root, output)?;
                }
            }
            Kind::Shaders => {
                sync_latest_og_shaders(config, root, output)?;
                ensure!(!self.active.lock().unwrap().cancelled, "Operation canceled");
                warn_foreign_shaders(config, root, output);
                first
                    .arg("prepare-shaders")
                    .arg(&config.paths.game_dir)
                    .arg("--pipelines");
                if let Some(workers) = config.launch.pipeline_workers {
                    first.arg("--jobs").arg(workers.to_string());
                }
            }
            Kind::Profile => {
                first.arg("nvprofile");
            }
        };
        let report = self.execute(first, output, kind == Kind::Play && config.launch.auto_minimize)?;
        if kind == Kind::Profile
            && report.exit.code() == Some(2)
            && !self.active.lock().unwrap().cancelled
        {
            output.message("Applying NVIDIA shader profile (UAC prompt)…");
            if run_nvprofile_elevated(&crate::cpu::game_exe(&config.paths.larp_exe, config.launch.cpu_optimized), root) {
                let mut recheck = prepare_command(config, root, kind)?;
                recheck.arg("nvprofile");
                return self.execute(recheck, output, false);
            }
        }
        if kind == Kind::Shaders
            && !report.exit.success()
            && report.unknown_prepare
            && !self.active.lock().unwrap().cancelled
        {
            output.status.done = None;
            output.status.total = None;
            output.message("Translating shaders in compatibility mode");
            output.note("This LARP build uses translate --pipelines. Compatibility mode reports shader and pipeline results, and may leave the gameplay cache unchanged.");
            let mut fallback = prepare_command(config, root, kind)?;
            fallback
                .arg("translate")
                .arg(&config.paths.game_dir)
                .arg("--pipelines");
            if let Some(workers) = config.launch.pipeline_workers {
                fallback.arg("--jobs").arg(workers.to_string());
            }
            let mut report = self.execute(fallback, output, false)?;
            report.compatibility_mode = true;
            return Ok(report);
        }
        Ok(report)
    }

    /// A failed first preparation leaves the game to compile on demand.
    /// Cancellation still stops Play.
    fn prepare_before_play(&self, config: &Config, root: &Path, output: &mut Output) -> Result<()> {
        output.note("First start: preparing shaders from your game files (once; later starts skip this)");
        output.status.kind = Kind::Shaders;
        output.message("First start: preparing shaders");
        let mut prepare = prepare_command(config, root, Kind::Shaders)?;
        prepare
            .arg("prepare-shaders")
            .arg(&config.paths.game_dir)
            .arg("--pipelines");
        if let Some(workers) = config.launch.pipeline_workers {
            prepare.arg("--jobs").arg(workers.to_string());
        }
        let report = self.execute(prepare, output, false);
        output.status.kind = Kind::Play;
        output.status.done = None;
        output.status.total = None;
        ensure!(!self.active.lock().unwrap().cancelled, "Operation canceled");
        match report {
            Ok(report) if report.exit.success() => {
                if let Some(reason) = &report.pipeline_unavailable {
                    output.note(format!("First start: shaders prepared; pipelines not prepared: {reason}. Run Prepare Shaders again when this is resolved."));
                } else if !report.pipeline_complete {
                    output.note("First start: shaders prepared; recorded pipeline preparation was not confirmed");
                } else {
                    output.note("First start: shaders prepared");
                }
            }
            Ok(_) => output.note("First start: shader preparation failed; the game compiles its pipelines itself"),
            Err(error) => output.note(format!(
                "First start: shader preparation failed ({error:#}); the game compiles its pipelines itself"
            )),
        }
        Ok(())
    }

    fn execute(&self, mut command: Command, output: &mut Output, minimize_window: bool) -> Result<RunReport> {
        let mut active = self.active.lock().unwrap();
        ensure!(!active.cancelled, "Operation canceled");
        let mut child = command.spawn().context("Starting vodka.exe")?;
        let stdout = child.stdout.take().unwrap();
        let stderr = child.stderr.take().unwrap();
        active.child = Some(child);
        drop(active);

        if output.status.kind == Kind::Play {
            output.message("Game running");
            if minimize_window {
                if let Some(window) = output.app.get_webview_window("main") {
                    let _ = window.minimize();
                }
            }
        } else if output.status.kind == Kind::Profile {
            output.message("Applying NVIDIA shader profile");
        } else if !output.status.message.starts_with("Translating") {
            output.message("Preparing shaders");
        }
        let (send, receive) = mpsc::channel();
        let error_send = send.clone();
        thread::spawn(move || read_lines(stdout, "stdout", send));
        thread::spawn(move || read_lines(stderr, "stderr", error_send));
        let mut unknown_prepare = false;
        let mut unavailable: Option<String> = None;
        let mut pipelines_complete = false;
        let mut panic: Option<String> = None;
        let mut fault: Vec<String> = Vec::new();
        let mut exit = None;
        let mut disconnected = false;
        let mut exited_at = None;
        while exit.is_none() || !disconnected {
            let mut lines = Vec::new();
            match receive.recv_timeout(Duration::from_millis(60)) {
                Ok(line) => lines.push(line),
                Err(mpsc::RecvTimeoutError::Disconnected) => disconnected = true,
                Err(mpsc::RecvTimeoutError::Timeout) => {}
            }
            for _ in 0..255 {
                match receive.try_recv() {
                    Ok(line) => lines.push(line),
                    Err(mpsc::TryRecvError::Disconnected) => {
                        disconnected = true;
                        break;
                    }
                    Err(mpsc::TryRecvError::Empty) => break,
                }
            }
            let mut update = None;
            for line in &lines {
                let lower = line.text.to_ascii_lowercase();
                if panic.is_none()
                    && let Some(at) = lower.find("panicked at ")
                {
                    panic = Some(line.text[at..].trim().to_owned());
                }
                if (fault.is_empty() && lower.contains("larp: unhandled exception"))
                    || (!fault.is_empty() && fault.len() < 4 && lower.trim_start().starts_with("title said:"))
                {
                    fault.push(line.text.trim().trim_start_matches("larp: ").to_owned());
                }
                unknown_prepare |= lower.contains("prepare-shaders")
                    && (lower.contains("unrecognized subcommand")
                        || lower.contains("unknown command")
                        || lower.contains("unexpected argument")
                        || lower.contains("unknown subcommand"));
                if output.status.kind == Kind::Shaders
                    && let Some(reason) = pipeline_unavailable(&line.text)
                {
                    if let Some(existing) = &mut unavailable {
                        existing.push_str("; ");
                        existing.push_str(&reason);
                    } else {
                        unavailable = Some(reason);
                    }
                }
                if output.status.kind == Kind::Shaders && pipeline_complete(&line.text) {
                    pipelines_complete = true;
                }
                if output.status.kind == Kind::Shaders {
                    if let Some((done, total)) = progress(&line.text) {
                        output.status.done = Some(done);
                        output.status.total = Some(total);
                        update = Some(line.text.clone());
                    } else if lower.starts_with("containers ") || lower.starts_with("programs ") {
                        update = Some(line.text.clone());
                    }
                }
            }
            if !lines.is_empty() {
                output.lines(&lines);
            }
            if let Some(message) = update {
                output.message(message);
            }
            if exit.is_none() {
                exit = self
                    .active
                    .lock()
                    .unwrap()
                    .child
                    .as_mut()
                    .unwrap()
                    .try_wait()?;
                if exit.is_some() {
                    exited_at = Some(Instant::now());
                }
            }
            if exited_at.is_some_and(|time| time.elapsed() > Duration::from_secs(1)) {
                break;
            }
            if disconnected && exit.is_none() {
                thread::sleep(Duration::from_millis(60));
            }
        }
        self.active.lock().unwrap().child = None;
        Ok(RunReport {
            exit: exit.unwrap(),
            unknown_prepare,
            compatibility_mode: false,
            pipeline_unavailable: unavailable,
            pipeline_complete: pipelines_complete,
            panic,
            fault,
        })
    }
}

/// Prepare a fresh cache or import a shipped pipeline list once. A launcher
/// version cannot tell which shaders changed. The runtime keys translations
/// by translator inputs and per-program rules, and blobs by host description.
fn first_start_prepare(root: &Path, cache_dir: &Path) -> bool {
    let shipped_dir = root.join("pipelines-list");
    let cache_pipelines = cache_dir.join("pipelines");
    let fresh = !cache_dir.join("shaders").is_dir()
        && !cache_pipelines.join("attempted-created-pipelines.bin").is_file();
    let list = shipped_file_changed(
        &shipped_dir.join("created-pipelines.bin"),
        &cache_pipelines.join("attempted-created-pipelines.bin"),
    );
    let quads = shipped_file_changed(
        &shipped_dir.join("quad-pipelines.txt"),
        &cache_pipelines.join("attempted-quad-pipelines.txt"),
    );
    fresh || list || quads
}

fn shipped_file_changed(shipped: &Path, attempted: &Path) -> bool {
    if !shipped.is_file() {
        return false;
    }
    let shipped_bytes = match fs::read(shipped) {
        Ok(bytes) => bytes,
        Err(error) => {
            eprintln!("Cannot read shipped pipeline list {}: {error}", shipped.display());
            return false;
        }
    };
    match fs::read(attempted) {
        Ok(attempted_bytes) => shipped_bytes != attempted_bytes,
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => true,
        Err(error) => {
            eprintln!("Cannot read attempted pipeline list {}: {error}", attempted.display());
            false
        }
    }
}

/// In the launcher's logs folder after a Play that ended with a GPU device
/// reset, so the next Play is a safe start ([`apply_safe_start`]). That Play
/// takes it ([`take_safe_start`]), however it ends; the saved settings are
/// never changed.
const SAFE_START_MARKER: &str = "logs/safe-next-start";

/// Whether this Play is a safe start: the marker is there. It is removed as
/// it is read, so the safe start is one start only. It used to be removed
/// only by a Play that exited cleanly, and a safe start stopped from the
/// launcher, or ended by anything other than a device reset, kept it: frame
/// generation then stayed off on every later start, at half the shown FPS.
fn take_safe_start(marker: &Path) -> bool {
    if !marker.is_file() {
        return false;
    }
    let _ = fs::remove_file(marker);
    true
}

/// DXGI_ERROR_DEVICE_REMOVED (0x887A0005), DEVICE_HUNG (0x887A0006) and
/// DRIVER_INTERNAL_ERROR (0x887A0020): the exits a safe start answers.
fn device_lost(code: Option<i32>) -> bool {
    matches!(code.map(|raw| raw as u32), Some(0x887A_0005 | 0x887A_0006 | 0x887A_0020))
}

/// One start with frame generation and Anti-Lag off, by their variables
/// (which win over settings.ini), so the saved settings stay as they are.
/// Crash-adaptive start after port-gellhorn's idea (624ae4b).
fn apply_safe_start(child: &mut Command) {
    // Preserve Diagnostic Mode and custom DRED settings. The launcher may
    // have explicitly removed an inherited variable in prepare_command.
    if !child.get_envs().any(|(key, value)| key.to_string_lossy().eq_ignore_ascii_case("LARP_D3D12_DRED") && value.is_some()) {
        child.env("LARP_D3D12_DRED", "auto");
    }
    child
        .env_remove("LARP_XESS_FG")
        .env_remove("LARP_MFG_UNLOCKER")
        .env("LARP_FRAME_GENERATION", "off")
        .env("LARP_ANTI_LAG", "off");
}

fn read_recent_crash_tail(root: &Path, data_dir: &Path) -> String {
    let mut candidates = Vec::new();
    if !data_dir.as_os_str().is_empty() {
        candidates.push(data_dir.join("7952987A").join("crashes.log"));
    }
    if let Ok(default_dir) = config::data_dir(root) {
        candidates.push(default_dir.join("7952987A").join("crashes.log"));
    }
    let Some(path) = candidates.into_iter().find(|p| p.is_file()) else {
        return String::new();
    };
    let Ok(meta) = fs::metadata(&path) else {
        return String::new();
    };
    if let Ok(modified) = meta.modified()
        && modified.elapsed().is_ok_and(|age| age > Duration::from_secs(120))
    {
        return String::new();
    }
    let Ok(text) = fs::read_to_string(&path) else {
        return String::new();
    };
    let lines: Vec<&str> = text.lines().collect();
    let start = lines.len().saturating_sub(24);
    lines[start..].join("\n")
}

fn diagnose_exit(kind: Kind, report: &RunReport, root: &Path, data_dir: &Path) -> String {
    if let Some(panic) = &report.panic {
        return diagnose_panic(kind, report.exit.code(), panic);
    }
    let mut tail = read_recent_crash_tail(root, data_dir);
    for line in &report.fault {
        tail.push('\n');
        tail.push_str(line);
    }
    diagnose_exit_code(kind, report.exit.code(), &tail)
}

/// VODKA stopped on an internal error of its own (a Rust panic). Those also
/// end with 0xC0000409 (a panic on a thread that cannot unwind) or exit code
/// 101, which must not be reported as a VRAM, pagefile or GPU problem.
fn diagnose_panic(kind: Kind, code: Option<i32>, panic: &str) -> String {
    let code = code.map(|raw| format!(" ({:#010x})", raw as u32)).unwrap_or_default();
    let mut at: String = panic.chars().take(160).collect();
    if at.len() < panic.len() {
        at.push('…');
    }
    format!(
        "{} stopped on an internal VODKA error{code}: {at}. Update VODKA to the latest version; if it still happens, report it on GitHub with your logs (Console → Open Logs Folder).",
        kind.label()
    )
}

fn diagnose_exit_code(kind: Kind, code: Option<i32>, crash_tail: &str) -> String {
    let Some(raw) = code else {
        return format!("{} ended unexpectedly", kind.label());
    };
    let hex = raw as u32;
    // crashes.log can include unrelated errors from earlier processes.
    if device_lost(code) {
        let recovery = match hex {
            0x887A_0005 | 0x887A_0006 => {
                "Try turning frame generation off, update the AMD driver, and on 8 GB cards use Series S and close browsers or overlays."
            }
            _ => "Restart the game and check for GPU driver updates.",
        };
        return format!(
            "GPU device failure (0x{hex:08X}). {recovery} Check launcher.log for the device removal reason and any GPU breadcrumbs. Include it and crashes.log in your report. Compiled shaders are kept."
        );
    }
    let lower = crash_tail.to_ascii_lowercase();
    if lower.contains("os error 1455")
        || lower.contains("paging file is too small")
        || lower.contains("llvm error: out of memory")
    {
        return "Windows ran out of virtual memory / pagefile (os error 1455): Your Windows commit limit was exhausted. Set Windows pagefile to System Managed in PC Setup (with 20+ GB free on your Windows drive), close heavy background apps, and restart Windows.".into();
    }
    match hex {
        0xC000_0005 if kind == Kind::Shaders => {
            "Shader preparation crashed (0xC0000005). Click Prepare Shaders again: finished shaders are kept, so it continues where it stopped. If it keeps crashing, update your GPU driver, set your Windows pagefile to System Managed, and close other heavy apps.".into()
        }
        0xC000_0005 => {
            if lower.contains("+0x2215c35") || lower.contains("+0x23cf683") {
                "30-Second Hang Watchdog (0xC0000005): A game frame or shader/pipeline compile stalled for over 30s. Click Play again — compiled shaders are already saved. If it happens mid-game, close heavy background apps and check crashes.log.".into()
            } else if lower.contains("amdxc64.dll") {
                "Crash (0xC0000005 in AMD shader compiler): Update your AMD Radeon driver, delete the cache folder, and try Series S.".into()
            } else if lower.contains("nvwgf2umx.dll") || lower.contains("sl.interposer") || lower.contains("mfgunlocker") {
                "Crash (0xC0000005 in NVIDIA / Frame Gen driver): Try turning off Built-in MFG-Unlocker or Frame Generation, and update your NVIDIA driver.".into()
            } else if lower.contains("larp-image-") {
                "Crash (0xC0000005 inside game code): Check that your Windows pagefile is System Managed (at least 2x RAM) and verify your game .rpf files are not corrupted.".into()
            } else {
                "Crash (0xC0000005 access violation): Try disabling Built-in MFG-Unlocker in Settings -> Upscaling, ensure Windows pagefile is System Managed, and check crashes.log in Open Logs Folder.".into()
            }
        }
        0xC000_0409 => {
            "Out of VRAM / Pagefile or Integrated GPU selected (0xC0000409): Set vodka.exe to High Performance GPU in Windows Graphics Settings, use Series S, and ensure Windows Virtual Memory (pagefile) is System Managed.".into()
        }
        0x8000_0003 => {
            if lower.contains("+0x3e42541") {
                "Game Assertion (0x80000003): Missing data\\ttdb\\graphics\\ttdb_graphics.ttpf in your game folder. Re-verify your game dump.".into()
            } else if lower.contains("+0x2237178") || lower.contains("+0x2237320") {
                "Game Assertion (0x80000003): Missing or corrupted appdata0.rpf. Ensure the game executable is in the same folder as your .rpf files.".into()
            } else if lower.contains("+0x2219650") {
                "Game Assertion (0x80000003): Series S does not support Native/DLAA upscaler mode. Set Upscaler Mode to Quality or Performance.".into()
            } else if lower.contains("+0x1ce6e13") || lower.contains("+0x29defb1") {
                "Game Assertion (0x80000003): Corrupted or truncated .rpf archive in your game folder. Re-copy your game files.".into()
            } else if lower.contains("+0x2215c35") || lower.contains("+0x23cf683") {
                "30-Second Hang Watchdog (0x80000003): First-time shader/pipeline compile took over 30s. Simply click Play again — compiled shaders are already saved!".into()
            } else {
                "Game Assertion / Breakpoint (0x80000003): Check data\\7952987A\\crashes.log for the +0x offset, or verify your game files.".into()
            }
        }
        0xE06D_7363 => diagnose_cpp_exception(kind, crash_tail),
        78 => {
            "Unsupported GPU (exit 78): Your GPU does not support DirectX 12 Hardware Ray Tracing (DXR), which the game requires (RTX 20-series / RX 6000-series or newer).".into()
        }
        _ => format!("{} ended with exit code {raw} ({hex:#010x})", kind.label()),
    }
}

/// An unhandled C++ exception (0xE06D7363): thrown by the game or by a graphics
/// component (driver, Streamline, frame generation). VODKA's crash line names
/// what was thrown; it is shown, with a hint for the causes it points to.
fn diagnose_cpp_exception(kind: Kind, crash_tail: &str) -> String {
    let lower = crash_tail.to_ascii_lowercase();
    let thrown = crash_tail
        .lines()
        .find(|l| l.contains("0xe06d7363") || l.contains("0xE06D7363"))
        .and_then(|l| l.split_once("(C++ "))
        .map(|(_, rest)| rest.trim_end_matches(')').trim_end_matches(" thrown").to_owned());
    let said = crash_tail
        .lines()
        .filter_map(|l| l.trim().strip_prefix("title said:"))
        .map(str::trim)
        .find(|l| !l.is_empty());
    let mut message = format!(
        "{} stopped on an error the game or a graphics component did not handle (0xE06D7363)",
        kind.label()
    );
    if let Some(said) = said {
        let said: String = said.chars().take(140).collect();
        message.push_str(&format!(": the game said \"{said}\""));
    } else if let Some(thrown) = thrown {
        message.push_str(&format!(" ({thrown})"));
    }
    message.push_str(". ");
    let hint = if lower.contains("887a0005") || lower.contains("887a0006") || lower.contains("887a0007") {
        "The GPU driver reset: start the game again (compiled shaders are kept), keep frame generation off, update the AMD driver, use Series S on 8 GB cards, and close browsers and overlays."
    } else if lower.contains("d3d12 xdxr error") || lower.contains("887e0003") {
        "Direct3D 12 could not start: the D3D12 folder beside vodka.exe holds another version of the Agility SDK (0x887E0003). Open Runtimes, select Direct3D 12 Agility SDK and reinstall it (or delete the D3D12 folder and press Install All). Also set vodka.exe to the high-performance GPU in Windows Graphics Settings and close overlays (RivaTuner/MSI Afterburner)."
    } else if lower.contains("8007000e") || lower.contains("bad_alloc") || lower.contains("out of memory") {
        "Windows ran out of memory: set your pagefile to System Managed and close other heavy apps."
    } else if lower.contains("sl.") || lower.contains("mfgunlocker") || lower.contains("nvngx") {
        "It came from frame generation: turn Frame Generation off and update your GPU driver."
    } else {
        "Update your AMD driver, try with Frame Generation off, and click Play again. If it keeps happening, report it on GitHub with your logs (Console -> Open Logs Folder)."
    };
    message.push_str(hint);
    message
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn auto_generator_is_xess_where_its_files_are_and_dlss_cannot_generate() {
        let dir = std::env::temp_dir().join(format!("larp-xess-auto-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        assert!(xess_generates(Some("xess"), true, &dir));
        assert!(!xess_generates(None, false, &dir), "no XeSS files");
        fs::write(dir.join("libxess_fg.dll"), b"").unwrap();
        fs::write(dir.join("libxell.dll"), b"").unwrap();
        assert!(xess_generates(None, false, &dir));
        assert!(xess_generates(Some("default"), false, &dir));
        assert!(!xess_generates(None, true, &dir), "DLSS frame generation can run: DLSS");
        assert!(!xess_generates(Some("fsr"), false, &dir));
        assert!(!xess_generates(Some("dlss"), false, &dir));
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn cpp_exceptions_show_what_was_thrown() {
        let tail = "unhandled exception 0xe06d7363 at KERNELBASE.dll+0xc569a (C++ .J = 0x887e0003 thrown)\ntitle said: D3D12 XDXR Error:";
        let message = diagnose_exit_code(Kind::Play, Some(0xE06D_7363_u32 as i32), tail);
        assert!(message.contains("0xE06D7363"), "{message}");
        assert!(message.contains("reinstall it"), "{message}");
        assert!(message.contains("D3D12 XDXR Error:"), "{message}");
        let message = diagnose_exit_code(Kind::Play, Some(0xE06D_7363_u32 as i32), "");
        assert!(message.contains("Update your AMD driver"), "{message}");
        assert!(!message.contains("exit code"), "{message}");
    }

    #[test]
    fn safe_start_requests_only_gpu_diagnostics_and_honors_overrides() {
        for (setting, expected) in [(None, "auto"), (Some("hw"), "hw"), (Some("1"), "1")] {
            let mut child = Command::new("vodka.exe");
            child.env_remove("LARP_D3D12_DRED");
            if let Some(value) = setting {
                child.env("LARP_D3D12_DRED", value);
            }
            apply_safe_start(&mut child);
            let value = |key: &str| child.get_envs().find(|(k, _)| *k == key)
                .and_then(|(_, v)| v).and_then(|s| s.to_str());
            assert_eq!(value("LARP_D3D12_DRED"), Some(expected));
            assert_eq!(value("LARP_D3D12_DEBUG"), None);
            assert_eq!(value("LARP_DIAGNOSTIC"), None);
            assert_eq!(value("LARP_FRAME_GENERATION"), Some("off"));
            assert_eq!(value("LARP_ANTI_LAG"), Some("off"));
        }
        let mut child = Command::new("vodka.exe");
        child.env_remove("LARP_D3D12_DRED");
        child.env("LARP_D3D12_DRED", "off");
        apply_safe_start(&mut child);
        assert_eq!(
            child
                .get_envs()
                .find(|(key, _)| *key == "LARP_D3D12_DRED")
                .and_then(|(_, value)| value)
                .and_then(|value| value.to_str()),
            Some("off")
        );
    }

    #[test]
    fn device_reset_message_keeps_common_recovery_guidance() {
        let message = diagnose_exit_code(Kind::Play, Some(0x887A_0006u32 as i32), "");
        assert!(message.contains("frame generation off"), "{message}");
        assert!(message.contains("AMD driver"), "{message}");
        assert!(message.contains("GPU breadcrumbs"), "{message}");
        assert!(message.contains("crashes.log"), "{message}");
    }

    #[test]
    fn gpu_exit_takes_priority_over_previous_crash_text() {
        for code in [0x887A_0005u32, 0x887A_0006, 0x887A_0020] {
            let message = diagnose_exit_code(Kind::Play, Some(code as i32), "old failure: os error 1455");
            assert!(message.contains(&format!("0x{code:08X}")), "{message}");
        }
    }

    #[test]
    fn only_device_resets_ask_for_a_safe_start() {
        for code in [0x887A_0005u32, 0x887A_0006, 0x887A_0020] {
            assert!(device_lost(Some(code as i32)), "{code:#x}");
        }
        for code in [0u32, 1, 0xC000_0005, 0x887A_0007, 0xC000_0409] {
            assert!(!device_lost(Some(code as i32)), "{code:#x}");
        }
        assert!(!device_lost(None));
    }

    #[test]
    fn a_safe_start_is_one_start_however_it_ends() {
        let temp = tempfile::tempdir().unwrap();
        let marker = temp.path().join(SAFE_START_MARKER);
        assert!(!take_safe_start(&marker), "no marker, no safe start");
        fs::create_dir_all(marker.parent().unwrap()).unwrap();
        fs::write(&marker, b"gpu device reset\n").unwrap();
        assert!(take_safe_start(&marker));
        assert!(!marker.exists(), "taken as it is read, before the run ends");
        assert!(!take_safe_start(&marker), "the start after it uses the settings again");
    }

    #[test]
    fn shader_prepare_crashes_get_their_own_advice() {
        let message = diagnose_exit_code(Kind::Shaders, Some(0xC000_0005_u32 as i32), "");
        assert!(message.contains("Prepare Shaders again"), "{message}");
        assert!(!message.contains("MFG"), "{message}");
    }

    #[test]
    fn panics_are_not_reported_as_vram_problems() {
        let text = diagnose_panic(
            Kind::Shaders,
            Some(101),
            "panicked at crates\\larp-shader\\src\\emit\\bitcode\\opt.rs:4211:27:",
        );
        assert!(text.contains("internal VODKA error (0x00000065)"));
        assert!(text.contains("opt.rs:4211"));
        assert!(!text.contains("VRAM"));
    }

    #[test]
    fn the_first_play_with_a_shipped_list_prepares_once() {
        let root = std::env::temp_dir().join(format!("vodka-first-start-{}", std::process::id()));
        let _ = fs::remove_dir_all(&root);
        let (exe_dir, cache) = (root.join("vodka"), root.join("cache"));
        fs::create_dir_all(exe_dir.join("pipelines-list")).unwrap();
        assert!(first_start_prepare(&exe_dir, &cache), "a fresh install prepares");
        fs::create_dir_all(cache.join("shaders")).unwrap();
        assert!(!first_start_prepare(&exe_dir, &cache), "no shipped list, shaders there");
        fs::write(exe_dir.join("pipelines-list").join("created-pipelines.bin"), b"VICPSOS1").unwrap();
        assert!(first_start_prepare(&exe_dir, &cache));
        fs::create_dir_all(cache.join("pipelines")).unwrap();
        fs::write(cache.join("pipelines").join("created-pipelines.bin"), b"VICPSOS1").unwrap();
        fs::write(cache.join("pipelines").join("attempted-created-pipelines.bin"), b"VICPSOS1").unwrap();
        fs::write(exe_dir.join("pipelines-list").join("quad-pipelines.txt"), b"quad-v1\n").unwrap();
        fs::write(cache.join("pipelines").join("attempted-quad-pipelines.txt"), b"quad-v1\n").unwrap();
        assert!(!first_start_prepare(&exe_dir, &cache), "the failed first prepare is not repeated");
        fs::create_dir_all(cache.join("shaders")).unwrap();
        assert!(!first_start_prepare(&exe_dir, &cache), "the cache took the list");
        fs::write(exe_dir.join("pipelines-list").join("created-pipelines.bin"), b"changed").unwrap();
        assert!(first_start_prepare(&exe_dir, &cache), "a changed shipped list is prepared");
        fs::write(exe_dir.join("pipelines-list").join("created-pipelines.bin"), b"VICPSOS1").unwrap();
        assert!(!first_start_prepare(&exe_dir, &cache), "the shipped list is unchanged");
        fs::write(exe_dir.join("pipelines-list").join("quad-pipelines.txt"), b"quad-v2\n").unwrap();
        assert!(first_start_prepare(&exe_dir, &cache), "changed shipped quad keys are prepared");
        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn shader_progress_accepts_both_cli_formats() {
        assert_eq!(progress("PROGRESS 4/12 compiling"), Some((4, 12)));
        assert_eq!(
            progress("programs     59 translated of 60 (600 IR instructions)"),
            Some((59, 60))
        );
        assert_eq!(progress("PROGRESS 0/0"), None);
        assert_eq!(progress("containers   10 (1 duplicates skipped)"), None);
    }

    #[test]
    fn unavailable_pipeline_replay_is_reported() {
        assert_eq!(
            pipeline_unavailable("PIPELINE_UNAVAILABLE missing-list").as_deref(),
            Some("no recorded pipeline list is available")
        );
        assert_eq!(
            pipeline_unavailable("PIPELINE_UNAVAILABLE missing-settings").as_deref(),
            Some("game settings are not available")
        );
        assert_eq!(
            pipeline_unavailable("PIPELINE_UNAVAILABLE missing-containers").as_deref(),
            Some("some recorded pipelines refer to missing shader containers")
        );
        assert_eq!(pipeline_unavailable("PIPELINE_COMPLETE 2/2"), None);
        assert!(pipeline_complete("PIPELINE_COMPLETE 2/2"));
        assert!(!pipeline_complete("PIPELINE_COMPLETE 1/2"));
        assert!(!pipeline_complete("PIPELINE_COMPLETE 0/0"));
    }

    #[test]
    fn play_sets_dlss_int8_environment_only_when_enabled() {
        let temp = tempfile::tempdir().unwrap();
        let root = temp.path().join("launcher");
        let game = temp.path().join("game");
        let runtime = game.join("bin").join("dlss-int8");
        fs::create_dir_all(&runtime).unwrap();
        fs::write(runtime.join("dlssg_sm86.dll"), b"marker").unwrap();
        config::write_test_title(&game, b"exe");
        let mut config = Config {
            paths: config::Paths {
                game_dir: game,
                larp_exe: root.join("vodka.exe"),
                data_dir: temp.path().join("data"),
                cache_dir: temp.path().join("cache"),
                ..Default::default()
            },
            ..Default::default()
        };

        fs::create_dir_all(root.join("shader-replace")).unwrap();

        let child = prepare_command(&config, &root, Kind::Play).unwrap();
        assert!(child.get_envs().all(|(key, value)| {
            !key.to_string_lossy().starts_with("LARP_DLSS_INT8") || value.is_none()
        }));

        config.launch.dlss_int8 = "m-int8".into();
        fs::create_dir_all(root.join("shader-replace")).unwrap();
        let child = prepare_command(&config, &root, Kind::Play).unwrap();
        let env: std::collections::HashMap<_, _> = child.get_envs().collect();
        assert_eq!(
            env[std::ffi::OsStr::new("LARP_DLSS_INT8")],
            Some(std::ffi::OsStr::new("m-int8"))
        );
        assert_eq!(
            env[std::ffi::OsStr::new("LARP_DLSS_INT8_DIR")],
            Some(runtime.as_os_str())
        );
    }

    #[test]
    fn mfg_first_launch_menu_is_marked_seen() {
        assert_eq!(mfg_menu_marked_seen("").unwrap(), "[Overlay]\r\nFirstLaunchMenuShown=1\r\n");
        assert_eq!(
            mfg_menu_marked_seen("[Overlay]\nLayoutScale=1.5\n[Diagnostics]\nLogging=0\n").unwrap(),
            "[Overlay]\r\nLayoutScale=1.5\r\nFirstLaunchMenuShown=1\r\n[Diagnostics]\r\nLogging=0\r\n"
        );
        assert_eq!(
            mfg_menu_marked_seen("[Overlay]\r\nFirstLaunchMenuShown=0\r\n").unwrap(),
            "[Overlay]\r\nFirstLaunchMenuShown=1\r\n"
        );
        assert_eq!(mfg_menu_marked_seen("[overlay]\nFirstLaunchMenuShown = 1\n"), None);
        assert_eq!(
            mfg_menu_marked_seen("[Diagnostics]\nLogging=0").unwrap(),
            "[Diagnostics]\r\nLogging=0\r\n\r\n[Overlay]\r\nFirstLaunchMenuShown=1\r\n"
        );
    }

    #[test]
    fn mfg_unlocker_auto_resolves_and_requires_streamline() {
        let temp = tempfile::tempdir().unwrap();
        let root = temp.path().join("bin");
        let game = temp.path().join("game");
        let mfg = root.join("mfg").join("MFGUnlocker.dll");
        fs::create_dir_all(mfg.parent().unwrap()).unwrap();
        fs::write(&mfg, b"dll").unwrap();

        let mut launch = config::LaunchOptions::default();
        // Off by default on vodka-rdna (AMD); the rest of the test turns it on.
        assert!(!launch.use_mfg_unlocker);
        launch.use_mfg_unlocker = true;
        assert_eq!(
            resolve_mfg_unlocker(&root, &game, &launch, false).unwrap(),
            None
        );
        assert_eq!(
            resolve_mfg_unlocker(&root, &game, &launch, true).unwrap(),
            Some(mfg.clone())
        );

        launch.use_mfg_unlocker = false;
        assert_eq!(
            resolve_mfg_unlocker(&root, &game, &launch, true).unwrap(),
            None
        );
    }

    /// Every `"LARP_*"` key literal in `prepare_command`'s source, so a key added there later
    /// without adding it to [`MANAGED_LARP_ENV_KEYS`] fails this test.
    fn prepare_command_literal_keys() -> Vec<String> {
        let source = include_str!("process.rs");
        let start = source.find("fn prepare_command(").expect("prepare_command in process.rs");
        // (up to its closing brace, the first line that is only `}`, whatever the line endings)
        let mut keys = Vec::new();
        let mut closed = false;
        for line in source[start..].lines() {
            if line.trim_end() == "}" {
                closed = true;
                break;
            }
            let mut rest = line;
            while let Some(at) = rest.find("\"LARP_") {
                let tail = &rest[at + 1..];
                let end = tail.find('"').expect("closing quote");
                keys.push(tail[..end].to_owned());
                rest = &tail[end + 1..];
            }
        }
        assert!(closed, "end of prepare_command");
        keys
    }

    #[test]
    fn every_key_prepare_command_sets_is_managed() {
        let literals = prepare_command_literal_keys();
        // (a sanity check that the scan found the body: these are set on every launch)
        for key in ["LARP_LOG", "LARP_GAME_DIR", "LARP_RT", "LARP_NO_TEARING", "LARP_XESS_FG", "LARP_XESS_PATH"] {
            assert!(literals.iter().any(|k| k == key), "{key} not found in prepare_command");
        }
        for key in &literals {
            assert!(is_managed_larp_env(key), "{key} is set by prepare_command but not managed");
        }
        for def in SETTINGS {
            if let Some(key) = def.env {
                assert!(is_managed_larp_env(&key.to_ascii_uppercase()), "SETTINGS env key {key} not managed");
            }
        }

        // And what a launch with every optional key turned on really sets.
        let temp = tempfile::tempdir().unwrap();
        let root = temp.path().join("launcher");
        let game = temp.path().join("game");
        let runtime = game.join("bin").join("dlss-int8");
        fs::create_dir_all(&runtime).unwrap();
        fs::write(runtime.join("dlssg_sm86.dll"), b"marker").unwrap();
        config::write_test_title(&game, b"exe");
        let mut config = Config {
            paths: config::Paths {
                game_dir: game,
                larp_exe: root.join("vodka.exe"),
                data_dir: temp.path().join("data"),
                cache_dir: temp.path().join("cache"),
                ..Default::default()
            },
            ..Default::default()
        };
        let launch = &mut config.launch;
        launch.resolution = "1920x1080".into();
        launch.dlss_preset = "k".into();
        launch.dlss_int8 = "m-int8".into();
        launch.ultimate_edition = true;
        launch.allow_tearing = false;
        launch.ds_triggers = false;
        launch.ds_haptics = false;
        launch.ds_trigger_strength = "weak".into();
        launch.ds_lightbar = "off".into();
        launch.mip_bias = Some(-0.5);
        launch.kept_mips_mb = Some(1024);
        launch.dstorage_cache_gb = Some(4);
        launch.pipeline_workers = Some(12);
        fs::create_dir_all(root.join("shader-replace")).unwrap();
        let child = prepare_command(&config, &root, Kind::Play).unwrap();
        let set: Vec<String> = child
            .get_envs()
            .filter(|(_, value)| value.is_some())
            .map(|(key, _)| key.to_string_lossy().to_ascii_uppercase())
            .filter(|key| key.starts_with("LARP_"))
            .collect();
        for key in [
            "LARP_RESOLUTION",
            "LARP_NO_TEARING",
            "LARP_MIP_BIAS",
            "LARP_KEPT_MIPS_MB",
            "LARP_DSTORAGE_CACHE_GB",
            "LARP_PIPELINE_WORKERS",
        ] {
            assert!(set.iter().any(|k| k == key), "{key} not set by the test launch");
        }
        for key in &set {
            assert!(is_managed_larp_env(key), "{key} is set by prepare_command but not managed");
        }
    }

    #[test]
    fn unmanaged_larp_overrides_pass_through() {
        for key in [
            "LARP_SL_BUFFERS",
            "LARP_RT_FAST_TRACE",
            "LARP_SLFG_NO_CAMERA",
            "LARP_SHADER_OPT",
            "LARP_MODS_DIR",
        ] {
            assert!(!is_managed_larp_env(key), "{key} is a user override and must not be cleared");
        }
        // (a managed key matches whatever case the variable was set in)
        assert!(is_managed_larp_env("LARP_RESOLUTION"));
        assert!(is_managed_larp_env("LARP_CACHE_DIR"));
        assert!(is_managed_larp_env("LARP_PIPELINE_WORKERS"));
        assert!(is_managed_larp_env("LARP_NO_MODS"));
        assert!(is_managed_larp_env("LARP_SCRIPT_HOOKS"));
    }

    #[test]
    fn launcher_updates_keep_learned_pipelines_and_partial_shader_progress() {
        let temp = tempfile::tempdir().unwrap();
        let root = temp.path();
        let cache = root.join("custom-cache");
        for dir in ["logs", "pipelines-list", "custom-cache/shaders", "custom-cache/pipelines"] {
            fs::create_dir_all(root.join(dir)).unwrap();
        }
        // Older launchers wrote both markers when an update interrupted preparation.
        fs::write(root.join("logs/last-launcher-version"), b"1.3.5").unwrap();
        fs::write(root.join("logs/recompile-after-update"), b"1.3.5").unwrap();
        let shipped = b"shipped";
        fs::write(root.join("pipelines-list/created-pipelines.bin"), shipped).unwrap();
        fs::write(cache.join("pipelines/attempted-created-pipelines.bin"), shipped).unwrap();
        let learned = cache.join("pipelines/created-pipelines.bin");
        let partial = cache.join("shaders/partial.bin");
        fs::write(&learned, b"learned").unwrap();
        fs::write(&partial, b"partial").unwrap();

        assert!(!first_start_prepare(root, &cache));
        assert_eq!(fs::read(learned).unwrap(), b"learned");
        assert_eq!(fs::read(partial).unwrap(), b"partial");
        fs::write(root.join("pipelines-list/created-pipelines.bin"), b"updated shipped list").unwrap();
        assert!(first_start_prepare(root, &cache));
    }

    #[test]
    fn rdna4_defaults_leave_what_the_player_set() {
        assert_eq!(
            super::rdna4_defaults(|_| false),
            vec![("LARP_SMART_TRIM", "1"), ("LARP_VIEW_RESIDENCY", "1")]
        );
        assert_eq!(
            super::rdna4_defaults(|key| key == "LARP_SMART_TRIM"),
            vec![("LARP_VIEW_RESIDENCY", "1")]
        );
        assert!(super::rdna4_defaults(|_| true).is_empty());
    }

    #[test]
    fn custom_env_is_passed_to_command_and_overrides_defaults() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().join("bin");
        let game = dir.path().join("game");
        fs::create_dir_all(root.join("shader-replace")).unwrap();
        fs::write(root.join("shader-replace").join("dummy.dxil"), b"dxil").unwrap();
        fs::create_dir_all(&game).unwrap();
        let exe = root.join("vodka.exe");
        fs::write(&exe, b"").unwrap();
        config::write_test_title(&game, b"");

        let mut config = Config::initial(dir.path());
        config.paths.game_dir = game;
        config.paths.larp_exe = exe;
        config
            .launch
            .custom_env
            .insert("LARP_D3D12_DRED".into(), "1".into());
        config
            .launch
            .custom_env
            .insert("LARP_PERF_OVERLAY".into(), "1".into());

        let child = prepare_command(&config, &root, Kind::Play).unwrap();
        let envs: std::collections::HashMap<_, _> = child
            .get_envs()
            .filter_map(|(k, v)| Some((k.to_string_lossy().into_owned(), v?.to_string_lossy().into_owned())))
            .collect();
        assert_eq!(envs.get("LARP_D3D12_DRED").map(String::as_str), Some("1"));
        assert_eq!(envs.get("LARP_PERF_OVERLAY").map(String::as_str), Some("1"));
    }

    #[test]
    fn shader_preparation_uses_game_pipeline_environment() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().join("bin");
        let game = dir.path().join("game");
        fs::create_dir_all(root.join("shader-replace")).unwrap();
        fs::create_dir_all(&game).unwrap();
        let exe = root.join("vodka.exe");
        fs::write(&exe, b"").unwrap();
        config::write_test_title(&game, b"");

        let mut config = Config::initial(dir.path());
        config.paths.game_dir = game;
        config.paths.larp_exe = exe;
        config.launch.pipeline_workers = Some(3);
        config.launch.lazy_pipelines = true;
        config.launch.custom_env.insert("LARP_DEPTH_OF_FIELD".into(), "0".into());

        let prepare = prepare_command(&config, &root, Kind::Shaders).unwrap();
        assert!(!config.paths.game_dir.join("bindings.ini").exists());
        let play = prepare_command(&config, &root, Kind::Play).unwrap();
        let envs = |command: &Command| {
            command
                .get_envs()
                .filter_map(|(key, value)| Some((key.to_os_string(), value?.to_os_string())))
                .collect::<std::collections::HashMap<_, _>>()
        };
        let play = envs(&play);
        let prepare = envs(&prepare);
        assert_eq!(prepare, play, "preparation and gameplay environments differ");

        config.paths.bindings = dir.path().join("custom-bindings.ini");
        let prepare = prepare_command(&config, &root, Kind::Shaders).unwrap();
        assert!(!config.paths.bindings.exists());
        let play = prepare_command(&config, &root, Kind::Play).unwrap();
        assert_eq!(envs(&prepare), envs(&play), "custom bindings environments differ");
    }

    #[test]
    fn diagnostic_mode_sets_verbose_env_only_when_enabled() {
        let dir = tempfile::tempdir().unwrap();
        let root = dir.path().join("bin");
        let game = dir.path().join("game");
        fs::create_dir_all(root.join("shader-replace")).unwrap();
        fs::write(root.join("shader-replace").join("dummy.dxil"), b"dxil").unwrap();
        fs::create_dir_all(&game).unwrap();
        let exe = root.join("vodka.exe");
        fs::write(&exe, b"").unwrap();
        config::write_test_title(&game, b"");

        let mut config = Config::initial(dir.path());
        config.paths.game_dir = game;
        config.paths.larp_exe = exe;

        let normal = prepare_command(&config, &root, Kind::Play).unwrap();
        let normal_envs: std::collections::HashMap<_, _> = normal
            .get_envs()
            .filter_map(|(k, v)| Some((k.to_string_lossy().into_owned(), v?.to_string_lossy().into_owned())))
            .collect();
        assert_eq!(normal_envs.get("LARP_LOG").map(String::as_str), Some("info"));
        assert_eq!(normal_envs.get("RUST_BACKTRACE").map(String::as_str), Some("1"));
        assert!(!normal_envs.contains_key("LARP_DIAGNOSTIC"));
        assert!(!normal_envs.contains_key("LARP_D3D12_DRED"));
        assert!(!normal_envs.contains_key("LARP_D3D12_DEBUG"));

        config.launch.diagnostic_mode = true;
        let diag = prepare_command(&config, &root, Kind::Play).unwrap();
        let diag_envs: std::collections::HashMap<_, _> = diag
            .get_envs()
            .filter_map(|(k, v)| Some((k.to_string_lossy().into_owned(), v?.to_string_lossy().into_owned())))
            .collect();
        assert_eq!(diag_envs.get("LARP_DIAGNOSTIC").map(String::as_str), Some("1"));
        assert_eq!(diag_envs.get("LARP_LOG").map(String::as_str), Some("info,larp=debug"));
        assert_eq!(diag_envs.get("LARP_D3D12_DRED").map(String::as_str), Some("1"));
        assert_eq!(diag_envs.get("LARP_D3D12_DEBUG").map(String::as_str), Some("1"));
        assert_eq!(diag_envs.get("LARP_STALL_S").map(String::as_str), Some("10"));
        assert_eq!(diag_envs.get("RUST_BACKTRACE").map(String::as_str), Some("full"));
        assert!(diag_envs.contains_key("LARP_CRASH_LOG"));
    }
}
