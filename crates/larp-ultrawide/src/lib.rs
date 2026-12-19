//! Ultrawide and any-resolution support, built into VODKA.
//!
//! This is VI-Ultrawide v0.1.11 by outcome (<https://github.com/outcome/VI-Ultrawide>,
//! commit b97f616), ported as a library instead of a drop-in `dxgi.dll`.
//! VODKA supplies the options folder ([`sys::dll_dir`] returns the folder
//! given to [`start`]), owns hosted memory capacities, and skips its own image
//! in the patcher; [`start_hosted`] also takes VODKA's Ultrawide toggle and
//! Resolution option. The upstream `dxgi.dll` proxy, Wine check and test pad
//! are left out. Thanks to outcome for the mod.
//!
//! [`start`] reads (or creates) `uw-options.ini` in the given folder and
//! starts the in-memory patcher, which waits for the title image to be mapped.
#![allow(unsafe_code, clippy::all)]
mod options;
mod patches;
mod sys;
mod tiles;
mod window;

use std::path::PathBuf;

use sys::{SetEnvironmentVariableW, wide};

fn set_env(k: &str, v: &str) {
    unsafe { SetEnvironmentVariableW(wide(k).as_ptr(), wide(v).as_ptr()) };
}

/// What [`start`] did.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Started {
    /// The resolution the title is patched for, when one is set (res_x/res_y or auto_res).
    pub res: Option<(u32, u32)>,
    /// True when any memory patch was asked for (and the patcher thread started).
    pub patching: bool,
    /// VODKA: the size the UI is laid out at for `res` (with the ini's hud_scale), which the Series S UI plane's
    /// target is sized to (see [`ui_size`]).
    pub ui: Option<(u32, u32)>,
    /// The options file.
    pub ini: PathBuf,
}

/// Reads `uw-options.ini` in `dir` (created there on first start) and starts
/// the patcher and the borderless watcher it asks for. `game_dir` is the
/// title's folder, for the version check (its `MicrosoftGame.Config`).
/// Call once, before the title is mapped.
pub fn start(dir: PathBuf, game_dir: Option<PathBuf>) -> Started {
    start_with(dir, game_dir, None)
}

/// [`start`], hosted by VODKA (its change to the vendored code): the
/// back-buffer block, the render-target heaps and the page pool are left to
/// VODKA, which sizes them from the output at sites it checks against the
/// stock bytes ([`options::Options::hosted`]); patched here first, those
/// checks failed and the title broke on a block sized for another output.
/// `ini` (VODKA's Ultrawide toggle): `uw-options.ini` is read (or made) for
/// the rest (fov, hud_scale, auto_res, ...); else only the resolution,
/// aspect and UI patches are made. `res` (VODKA's Resolution option asking
/// for a size the title does not list): that size, in place of the ini's
/// res_x/res_y and auto_res.
pub fn start_hosted(dir: PathBuf, game_dir: Option<PathBuf>, ini: bool, res: Option<(u32, u32)>) -> Started {
    start_with(dir, game_dir, Some((ini, res)))
}

/// [`start`] (`hosted` `None`) or [`start_hosted`] (`Some((ini, res))`).
fn start_with(dir: PathBuf, game_dir: Option<PathBuf>, hosted: Option<(bool, Option<(u32, u32)>)>) -> Started {
    let _ = std::fs::create_dir_all(&dir);
    let _ = sys::DIR.set(dir.clone());
    if let Some(game) = game_dir
        && std::env::var_os("VICTORY_GAME_DIR").is_none()
    {
        set_env("VICTORY_GAME_DIR", &game.to_string_lossy());
    }
    patches::restore_exe();
    let o = match hosted {
        Some((ini, res)) => options::hosted(ini.then(|| options::options_for_hosted(res.is_none())), res),
        None => options::options(),
    };
    if o.disable_upscaling != options::DisableUpscaling::Off {
        set_env("VICTORY_RENDER_SCALE", "1");
    }
    let patching = patches::wanted(&o);
    if patching {
        let o2 = o.clone();
        std::thread::Builder::new()
            .name("ultrawide-patcher".into())
            .spawn(move || patches::memory_patcher(o2))
            .ok();
    }
    if o.borderless != options::Borderless::Off {
        let (mode, res) = (o.borderless, o.res);
        std::thread::Builder::new()
            .name("ultrawide-window".into())
            .spawn(move || window::borderless_watcher(mode, res))
            .ok();
    }
    Started { res: o.res, patching, ui: patches::ui_size(&o), ini: dir.join("uw-options.ini") }
}

/// VODKA: whether the patches [`start_hosted`] asked for are in the game, for
/// sizing memory from them: true once every patch of its list is written
/// (waiting while they are being written); otherwise false, and the
/// patcher then writes none for the rest of the run (no late patch to a
/// size the host has already gone without). Call once the game image is
/// loaded, before what depends on the answer.
pub fn settle() -> bool {
    patches::GATE.settle()
}

/// The size the UI is laid out at for a `res` output with the default
/// `hud_scale` (4K proportions: at least 3840x2160 in both directions, so
/// 3840x2400 at 16:10, and 1% more where a size off 16:9 is that big already),
/// which the Series S UI plane's target is sized to:
/// VODKA's back-buffer budget for a [`start_hosted`] run makes room for it.
pub fn ui_size(res: (u32, u32)) -> (u32, u32) {
    let o = options::Options {
        res: Some(res),
        ..Default::default()
    };
    patches::ui_size(&o).unwrap_or(res)
}
