//! Native mods: every `.dll` and `.asi` in the `mods` folder beside
//! `vodka.exe` (and in `LARP_MODS_DIR`, when set) is loaded before the title
//! starts. Ported from LarpCity's `apps/larp/src/mods.rs` (the `mods\`
//! loader; its MFG Unlocker, `winmm.dll` and host-name parts are not part of
//! this port). `LARP_NO_MODS=1` turns it off.
//!
//! `LARP_ULTRAWIDE=1` (the launcher's Ultrawide toggle) starts the built-in
//! VI-Ultrawide by outcome (github.com/outcome/VI-Ultrawide, crate
//! `larp-ultrawide`), its options in `ultrawide\uw-options.ini`, at the
//! size they give (auto_res: the monitor's), which is then this run's
//! output. A 16:10 or ultrawide Resolution (`LARP_RESOLUTION=2560x1600`,
//! ...), which the title's own mode list lacks, starts its resolution,
//! aspect and UI patches alone, at that size (with the toggle, the ini's
//! other options too).
//!
//! The `.asi` files beside a plugin host ([`ASI_HOSTS`], ViceHook) are left
//! to that host, which loads them itself once it has loaded; if it fails to
//! load, they are loaded here as without it.

use std::collections::HashSet;
use std::path::{Path, PathBuf};

/// Plugin hosts that load the `.asi` files beside them themselves.
const ASI_HOSTS: &[&str] = &["vicehook.dll"];

/// What happened to one mod file in [`load_folders`].
#[derive(Debug, PartialEq, Eq)]
enum ModEvent {
    /// Loaded.
    Loaded(PathBuf),
    /// `LoadLibraryW` failed with this Windows error.
    Failed(PathBuf, u32),
    /// An `.asi` beside a plugin host that loaded: the host loads it. Loaded
    /// here as well, it would run twice, or fail with error 126 when it sorts
    /// before the host DLL it imports.
    LeftToHost { asi: PathBuf, host: PathBuf },
}

#[cfg(windows)]
fn load_library(path: &Path) -> Result<(), u32> {
    use std::os::windows::ffi::OsStrExt;
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn LoadLibraryW(name: *const u16) -> *mut std::ffi::c_void;
        fn GetLastError() -> u32;
    }
    let wide: Vec<u16> = path.as_os_str().encode_wide().chain(std::iter::once(0)).collect();
    // SAFETY: a NUL-terminated UTF-16 path; the module stays loaded for the process.
    let handle = unsafe { LoadLibraryW(wide.as_ptr()) };
    if handle.is_null() {
        // SAFETY: plain query of this thread's last error.
        Err(unsafe { GetLastError() })
    } else {
        Ok(())
    }
}

/// Loads a script hook DLL kept in its own folder with `LOAD_WITH_ALTERED_SEARCH_PATH`,
/// so sibling DLLs and plugins beside it resolve from its own directory first.
#[cfg(windows)]
fn load_script_hook_library(path: &Path) -> Result<(), u32> {
    use std::os::windows::ffi::OsStrExt;
    const LOAD_WITH_ALTERED_SEARCH_PATH: u32 = 0x0000_0008;
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn LoadLibraryExW(
            name: *const u16,
            file: *mut std::ffi::c_void,
            flags: u32,
        ) -> *mut std::ffi::c_void;
        fn GetLastError() -> u32;
    }
    let wide: Vec<u16> = path.as_os_str().encode_wide().chain(std::iter::once(0)).collect();
    // SAFETY: a NUL-terminated UTF-16 absolute path; handle stays loaded for the process.
    let handle = unsafe { LoadLibraryExW(wide.as_ptr(), std::ptr::null_mut(), LOAD_WITH_ALTERED_SEARCH_PATH) };
    if handle.is_null() {
        // SAFETY: plain query of this thread's last error.
        Err(unsafe { GetLastError() })
    } else {
        Ok(())
    }
}

#[cfg(not(windows))]
fn load_library(_path: &Path) -> Result<(), u32> {
    Err(0)
}

#[cfg(not(windows))]
fn load_script_hook_library(_path: &Path) -> Result<(), u32> {
    Err(0)
}

fn has_ext(path: &Path, ext: &str) -> bool {
    path.extension().is_some_and(|e| e.eq_ignore_ascii_case(ext))
}

fn file_stem(path: &Path) -> String {
    path.file_stem().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default()
}

/// Loads the mods of `folders` (each one's `.dll` and `.asi` files, the
/// folders in search order) with `load`, by file name within a folder, a file
/// name already seen in an earlier folder skipped, and tells `event` what
/// happened to each. In a folder with a plugin host, the `.asi` files wait
/// for the host's result: left to the host once it has loaded, else loaded
/// after it, as without a host.
fn load_folders(folders: Vec<Vec<PathBuf>>, mut load: impl FnMut(&Path) -> Result<(), u32>, mut event: impl FnMut(ModEvent)) {
    let lower = |p: &Path| p.file_name().map(|n| n.to_string_lossy().to_ascii_lowercase());
    let mut seen: HashSet<String> = HashSet::new();
    let mut load_one = |path: PathBuf, event: &mut dyn FnMut(ModEvent)| -> bool {
        match load(&path) {
            Ok(()) => {
                event(ModEvent::Loaded(path));
                true
            }
            Err(code) => {
                event(ModEvent::Failed(path, code));
                false
            }
        }
    };
    for mut files in folders {
        files.sort();
        let host = files
            .iter()
            .find(|p| lower(p).is_some_and(|n| ASI_HOSTS.contains(&n.as_str()) && !seen.contains(&n)))
            .cloned();
        let mut waiting: Vec<PathBuf> = Vec::new();
        let mut host_loaded = false;
        for path in files {
            let Some(name) = lower(&path) else { continue };
            if !seen.insert(name) {
                continue;
            }
            if host.is_some() && has_ext(&path, "asi") {
                waiting.push(path);
            } else if host.as_ref() == Some(&path) {
                host_loaded = load_one(path, &mut event);
            } else {
                load_one(path, &mut event);
            }
        }
        for asi in waiting {
            match &host {
                Some(host) if host_loaded => event(ModEvent::LeftToHost { asi, host: host.clone() }),
                _ => {
                    load_one(asi, &mut event);
                }
            }
        }
    }
}

/// The folders mods are read from, in order: `LARP_MODS_DIR` when set, then
/// `mods` beside the executable.
fn mod_dirs() -> Vec<PathBuf> {
    let mut dirs = Vec::new();
    if let Some(dir) = std::env::var_os("LARP_MODS_DIR").filter(|v| !v.is_empty()) {
        dirs.push(PathBuf::from(dir));
    }
    if let Some(dir) = std::env::current_exe().ok().and_then(|exe| exe.parent().map(|d| d.join("mods"))) {
        if !dirs.contains(&dir) {
            dirs.push(dir);
        }
    }
    dirs
}

/// Starts the built-in VI-Ultrawide ([`larp_ultrawide`]) when
/// `LARP_ULTRAWIDE=1`, its options in `ultrawide\uw-options.ini` beside the
/// executable; or, for a Resolution the title does not list
/// ([`unlisted_resolution`], 16:10 and ultrawide), its resolution, aspect
/// and UI patches at that size, whatever the toggle says (with the toggle,
/// the ini's other options too). Either way it is hosted
/// ([`larp_ultrawide::start_hosted`]): the back-buffer block, heaps and
/// page pool stay this layer's (`hooks` capacities and
/// `backbuffer_budget`), sized from the output the patches give the title,
/// which is this run's output ([`run_output`]). Unhosted, its own sizes
/// for them went in first, this layer's stock-byte checks refused, and the
/// title broke at its back-buffer block's check (title+0x56a2afd), sized
/// for the Resolution option's 2560x1440 while it drew at the monitor's
/// 3440x1440. `game_dir` is the title's folder (its version check).
pub fn start_ultrawide(game_dir: Option<&Path>) {
    let toggled = std::env::var("LARP_ULTRAWIDE").is_ok_and(|v| v.trim() == "1");
    let custom = unlisted_resolution();
    if !toggled && custom.is_none() {
        return;
    }
    let Some(dir) = std::env::current_exe().ok().and_then(|exe| exe.parent().map(|d| d.join("ultrawide"))) else {
        return;
    };
    let started = larp_ultrawide::start_hosted(dir, game_dir.map(Path::to_path_buf), toggled, custom);
    if let Some((w, h)) = run_output(&started, custom) {
        larp_hle::settings::fix_output(w, h);
    }
    if started.patching
        && let Some(res) = started.res
    {
        // Asked at the title's first settings apply: whether the patches went
        // in, which the output size and the back-buffer budget follow.
        larp_hle::settings::any_size_patches(larp_ultrawide::settle);
        if let Some(ui) = started.ui {
            let _ = UI_PLANE.set((res, ui));
        }
    }
    let res = started.res.map_or("the title's own".to_string(), |(w, h)| format!("{w}x{h}"));
    tracing::info!(res = %res, patching = started.patching, toggled, custom = custom.is_some(), "ultrawide on");
    match custom {
        Some(_) if toggled => eprintln!(
            "Resolution {res} is not one the title lists: its any-resolution patches (VI-Ultrawide by outcome) are on at that size, with the other options in {}.",
            started.ini.display()
        ),
        Some(_) => eprintln!(
            "Resolution {res} is not one the title lists: its any-resolution patches (VI-Ultrawide by outcome) are on at that size."
        ),
        None => eprintln!(
            "Ultrawide on (VI-Ultrawide by outcome): {res} resolution (in place of the Resolution option's); options in {}.",
            started.ini.display()
        ),
    }
}

/// The output size [`start_ultrawide`] fixes for this run
/// ([`larp_hle::settings::fix_output`]): the size VI-Ultrawide patches the
/// title's output to (its `output_code`, whatever the title's settings
/// say), when it was started from the toggle with a size of its own
/// (auto_res, the monitor's, or res_x/res_y). With a Resolution the title
/// does not list (`custom`) that is the size already, and with none the
/// Resolution option's stays.
fn run_output(started: &larp_ultrawide::Started, custom: Option<(u32, u32)>) -> Option<(u32, u32)> {
    started.res.filter(|_| started.patching && custom.is_none())
}

/// VI-Ultrawide's output and the UI size it lays the UI out at there (its
/// hud_scale), which its patches size the Series S UI plane's target to.
static UI_PLANE: std::sync::OnceLock<((u32, u32), (u32, u32))> = std::sync::OnceLock::new();

/// The UI plane VI-Ultrawide makes for a `w` x `h` output, when it was
/// started at that size: for `hooks` `backbuffer_budget`, which otherwise
/// takes the default hud_scale's (`larp_game::settings::ui_plane`).
pub fn ultrawide_ui_plane(w: u32, h: u32) -> Option<(u32, u32)> {
    UI_PLANE.get().filter(|(res, _)| *res == (w, h)).map(|&(_, ui)| ui)
}

/// The Resolution option's size (`LARP_RESOLUTION`) when the title's own
/// mode list does not have it (the 16:10 sizes): those need
/// [`larp_ultrawide`]'s any-resolution patches, which this then starts
/// with that size whatever the Ultrawide toggle says.
fn unlisted_resolution() -> Option<(u32, u32)> {
    let text = std::env::var("LARP_RESOLUTION").ok()?;
    let (w, h) = larp_game::settings::output_choice(&text)?;
    (!larp_game::settings::title_lists(w, h)).then_some((w, h))
}

/// Script hook DLLs configured via `LARP_SCRIPT_HOOKS` (OS path-list, kept in
/// their own folders and loaded with `LOAD_WITH_ALTERED_SEARCH_PATH`).
fn parse_script_hooks(raw: &std::ffi::OsStr) -> Vec<PathBuf> {
    let mut seen = HashSet::new();
    let mut hooks = Vec::new();
    for path in std::env::split_paths(raw) {
        if path.as_os_str().is_empty() || !has_ext(&path, "dll") {
            continue;
        }
        let key = path.to_string_lossy().to_ascii_lowercase();
        if seen.insert(key) {
            hooks.push(path);
        }
    }
    hooks
}

/// Loads the `.dll` and `.asi` mods ([`mod_dirs`], [`load_folders`]) and any
/// script hooks in `LARP_SCRIPT_HOOKS`, unless `LARP_NO_MODS=1`.
pub fn load_mods() {
    if std::env::var("LARP_NO_MODS").is_ok_and(|v| v.trim() == "1") {
        tracing::info!("mods: off (LARP_NO_MODS=1)");
        return;
    }
    let folders: Vec<Vec<PathBuf>> = mod_dirs()
        .iter()
        .filter_map(|dir| std::fs::read_dir(dir).ok())
        .map(|entries| {
            entries
                .flatten()
                .map(|e| e.path())
                .filter(|p| p.is_file() && (has_ext(p, "dll") || has_ext(p, "asi")))
                .collect()
        })
        .collect();
    load_folders(folders, load_library, |event| match event {
        ModEvent::Loaded(dll) => {
            let name = file_stem(&dll);
            tracing::info!(mod_name = %name, path = %dll.display(), "mod loaded");
            eprintln!("Mod {name} loaded ({}).", dll.display());
        }
        ModEvent::Failed(dll, code) => {
            let name = file_stem(&dll);
            tracing::warn!(mod_name = %name, path = %dll.display(), error = code, "mod failed to load");
            eprintln!("Mod {name} did not load (Windows error {code}): running without it.");
        }
        ModEvent::LeftToHost { asi, host } => {
            let name = file_stem(&asi);
            let host_file = host.file_name().unwrap_or_default().to_string_lossy();
            tracing::info!(mod_name = %name, path = %asi.display(), host = %host.display(), "mod left to its plugin host");
            eprintln!("Mod {name}: left to {host_file}, which loads the .asi files beside it.");
        }
    });
    if let Some(raw) = std::env::var_os("LARP_SCRIPT_HOOKS").filter(|v| !v.is_empty()) {
        for hook in parse_script_hooks(&raw) {
            if !hook.is_file() {
                tracing::warn!(path = %hook.display(), "script hook missing");
                eprintln!("Script hook {} not found: skipping.", hook.display());
                continue;
            }
            let name = file_stem(&hook);
            match load_script_hook_library(&hook) {
                Ok(()) => {
                    tracing::info!(hook_name = %name, path = %hook.display(), "script hook loaded");
                    eprintln!("Script hook {name} loaded ({}).", hook.display());
                }
                Err(code) => {
                    tracing::warn!(hook_name = %name, path = %hook.display(), error = code, "script hook failed to load");
                    eprintln!("Script hook {name} did not load (Windows error {code}): running without it.");
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{ModEvent, load_folders, run_output};
    use std::path::PathBuf;

    #[test]
    fn the_toggles_size_is_the_runs_output() {
        let started = |res: Option<(u32, u32)>| larp_ultrawide::Started {
            res,
            patching: res.is_some(),
            ui: None,
            ini: PathBuf::from("uw-options.ini"),
        };
        // The toggle, auto_res at a 3440x1440 monitor: that, whatever the
        // Resolution option (2560x1440 in the log) asked.
        assert_eq!(run_output(&started(Some((3440, 1440))), None), Some((3440, 1440)));
        // The toggle without a size: the Resolution option's stays.
        assert_eq!(run_output(&started(None), None), None);
        // A Resolution the title does not list: already the run's.
        assert_eq!(run_output(&started(Some((2560, 1600))), Some((2560, 1600))), None);
    }

    fn run(folders: Vec<Vec<&str>>, fail: &[&str]) -> Vec<ModEvent> {
        let folders = folders.into_iter().map(|f| f.into_iter().map(PathBuf::from).collect()).collect();
        let mut events = Vec::new();
        load_folders(
            folders,
            |p| if fail.iter().any(|f| p.ends_with(f)) { Err(126) } else { Ok(()) },
            |e| events.push(e),
        );
        events
    }

    #[test]
    fn loads_dlls_and_asis_and_skips_duplicate_names() {
        let events = run(vec![vec!["a/menu.dll", "a/trainer.asi"], vec!["b/MENU.dll", "b/other.dll"]], &[]);
        assert_eq!(
            events,
            vec![
                ModEvent::Loaded("a/menu.dll".into()),
                ModEvent::Loaded("a/trainer.asi".into()),
                ModEvent::Loaded("b/other.dll".into()),
            ]
        );
    }

    #[test]
    fn asis_beside_vicehook_are_left_to_it_unless_it_fails() {
        let events = run(vec![vec!["m/x.asi", "m/ViceHook.dll"]], &[]);
        assert_eq!(
            events,
            vec![
                ModEvent::Loaded("m/ViceHook.dll".into()),
                ModEvent::LeftToHost { asi: "m/x.asi".into(), host: "m/ViceHook.dll".into() },
            ]
        );
        let events = run(vec![vec!["m/x.asi", "m/ViceHook.dll"]], &["ViceHook.dll"]);
        assert_eq!(
            events,
            vec![ModEvent::Failed("m/ViceHook.dll".into(), 126), ModEvent::Loaded("m/x.asi".into())]
        );
    }

    #[test]
    fn parse_script_hooks_dedups_and_keeps_only_dlls() {
        let joined = std::env::join_paths(["C:/hooks/ViceHook.dll", "C:/hooks/vicehook.dll", "C:/hooks/readme.txt", "D:/other/loader.DLL"]).unwrap();
        let hooks = super::parse_script_hooks(&joined);
        assert_eq!(hooks, vec![PathBuf::from("C:/hooks/ViceHook.dll"), PathBuf::from("D:/other/loader.DLL")]);
    }
}
