//! uw-options.ini: created once next to the dll, never overwritten. Empty or missing entries mean "off".
use crate::sys::dll_dir;

const INI_NAME: &str = "uw-options.ini";
pub const SAFEZONE_VANILLA_MIN: f64 = 0.93;
const HEADER: &str = "// Ultrawide options for VIctory. Edit, save, then start the game again.
// Anything left empty (or missing) is ignored, except safezone_min_x, which defaults to 0.5.
// This file is created once; updates only add options that are missing, they never change your values.
";

/// (first key, text): one block per option, so an older file can be topped up with the ones it lacks.
const BLOCKS: [(&str, &str); 11] = [
    ("auto_res", "
// Automatic resolution: true = while res_x and res_y below are empty, use the monitor's own resolution (the HUD
// and menus scale to it). false or empty = off (the game keeps its own resolution).
auto_res = true
"),
    ("res_x", "
// Output resolution in pixels (640-7680 x 360-4320). Set both, or leave both empty (auto_res above decides then).
res_x =
res_y =
"),
    ("borderless_fullscreen", "
// A borderless window on the monitor. true = fit the picture to the monitor keeping its shape (black bars when
// the shapes differ), stretch = fill the monitor even if that distorts, false or empty = off.
borderless_fullscreen =
"),
    ("scale_to_fit", "
// Scale the game window to fit the monitor keeping its aspect ratio (black bars if shapes differ), whether the
// game's resolution is smaller or larger than the screen. true or false. Empty = off.
scale_to_fit =
"),
    ("stretch_to_fit", "
// Stretch the game window to fill the monitor (even if that distorts the aspect ratio), whether smaller or larger
// than the screen. true or false. Empty = off.
stretch_to_fit =
"),
    ("fov_scale", "
// Field of view multiplier: 1.2 = 20% wider, 0.8 = 20% narrower (0.5 - 2). Empty = unchanged.
fov_scale =
"),
    ("hud_scale", "
// HUD and menu size. Empty or 1 = 4K proportions (the UI laid out as if the screen were 2160 tall, which is what
// it is designed for), 0.8 = 20% smaller, 2 = twice as large (0.8 - 2). Needs a resolution (auto_res or res_x/res_y).
hud_scale =
"),
    ("safezone_min_x", "
// Safe zone slider minimums (0.1 - 0.93). Lowers the in-game Settings -> Display -> Safe Zone floor from 0.93
// independently per axis (e.g. safezone_min_x = 0.5 allows centering the HUD to 16:9 on 32:9, 0.25 on 64:9).
// Horizontal: empty or missing defaults to 0.5; set 0.93 to keep the game's floor.
// Vertical: empty or missing keeps the game's 0.93 floor.
safezone_min_x = 0.5
safezone_min_y =
"),
    ("loading_art", "
// Loading screen artwork on screens that are not 16:9. fit = the whole picture with black bars at the sides,
// fill = the game's own way (zoomed to fill the screen, top and bottom cut off). Empty = fit.
loading_art = fit
"),
    ("disable_upscaling", "
// Turn off upscaling so the game renders at full native resolution (sharper, heavier on the GPU):
// full = disable all game and VIctory upscaling (FSR, DLSS, etc.; leaves external mods alone),
// game = disable only the game's own built-in upscaling, off or empty = unchanged.
disable_upscaling = off
"),
    ("ignore_gamever", "
// Patch any game version: true = also patch a game version this mod was not made for (it still checks every byte it
// changes and patches nothing if they differ). false or empty = only supported versions are patched.
ignore_gamever = false
"),
];

fn has_key(text: &str, key: &str) -> bool {
    text.lines().any(|l| l.split(['/', ';', '#']).next().and_then(|l| l.split_once('=')).is_some_and(|(k, _)| k.trim().eq_ignore_ascii_case(key)))
}

/// The blocks of `BLOCKS` that `existing` has no line for (all of them, with the header, for a new file).
fn missing(existing: Option<&str>) -> String {
    match existing {
        None => HEADER.to_string() + &BLOCKS.iter().map(|b| b.1).collect::<String>(),
        Some(t) => BLOCKS.iter().filter(|b| !has_key(t, b.0)).map(|b| b.1).collect(),
    }
}

/// `existing` with every missing block put where it belongs: above the comment of the next option it already has
/// (in `BLOCKS` order), or at the end.
fn top_up(existing: &str) -> String {
    let mut lines: Vec<String> = existing.lines().map(String::from).collect();
    for (i, (key, block)) in BLOCKS.iter().enumerate().rev() {
        let text = lines.join("\n");
        if has_key(&text, key) { continue; }
        let at = BLOCKS[i + 1..].iter().find_map(|(next, _)| {
            let mut at = lines.iter().position(|l| has_key(l, next))?;
            while at > 0 && lines[at - 1].trim_start().starts_with("//") { at -= 1; }
            Some(at)
        });
        let new: Vec<String> = block.trim_start_matches('\n').lines().map(String::from).collect();
        match at {
            Some(at) => { lines.splice(at..at, new.into_iter().chain([String::new()])); }
            None => { lines.push(String::new()); lines.extend(new); }
        }
    }
    lines.join("\n") + "\n"
}

/// Replace `disable_fsr` (and its preceding `//` description) with `disable_upscaling` and its description, keeping
/// whatever value/comment the user had after `=`.
fn migrate_disable_fsr(existing: &str) -> Option<String> {
    if !has_key(existing, "disable_fsr") || has_key(existing, "disable_upscaling") {
        return None;
    }
    let mut lines: Vec<String> = existing.lines().map(String::from).collect();
    let idx = lines.iter().position(|l| has_key(l, "disable_fsr"))?;
    let raw_after = lines[idx].split_once('=')?.1;
    let new_line = if raw_after.is_empty() {
        "disable_upscaling =".to_string()
    } else {
        format!("disable_upscaling ={raw_after}")
    };
    let mut start = idx;
    while start > 0 && lines[start - 1].trim_start().starts_with("//") {
        start -= 1;
    }
    let desc: Vec<String> = BLOCKS
        .iter()
        .find(|(k, _)| *k == "disable_upscaling")?
        .1
        .trim_start_matches('\n')
        .lines()
        .filter(|l| l.trim_start().starts_with("//"))
        .map(String::from)
        .collect();
    let mut replacement = desc;
    replacement.push(new_line);
    lines.splice(start..=idx, replacement);
    Some(lines.join("\n") + "\n")
}

#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub enum Borderless {
    #[default]
    Off,
    Fit,
    Stretch,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub enum DisableUpscaling {
    #[default]
    Off,
    Game,
    Full,
}

#[derive(Debug, Clone, Default)]
pub struct Options {
    pub res: Option<(u32, u32)>,
    pub auto_res: bool,
    pub fov: Option<f64>,
    pub hud_scale: Option<f64>,
    pub safezone_min_x: Option<f64>,
    pub safezone_min_y: Option<f64>,
    pub disable_upscaling: DisableUpscaling,
    pub ignore_gamever: bool,
    pub borderless: Borderless,
    /// Loading screen art zoomed to fill the screen (the game's own way) instead of fitted with bars.
    pub loading_fill: bool,
    /// VODKA: started by VODKA (its Ultrawide toggle, or its Resolution option asking for a size the title does not
    /// list). VODKA sizes the back-buffer block, the render-target heaps and the page pool itself (from the output, at
    /// stock-byte-checked sites), so those are left alone here; every other patch is made as asked.
    pub hosted: bool,
}

/// `key = value` lines; `//`, `;` and `#` start a comment. Unknown keys are ignored.
fn value(text: &str, key: &str) -> Option<String> {
    text.lines().find_map(|l| {
        let l = l.split("//").next()?.split([';', '#']).next()?;
        let (k, v) = l.split_once('=')?;
        let v = v.trim();
        (k.trim().eq_ignore_ascii_case(key) && !v.is_empty()).then(|| v.to_string())
    })
}

fn number(text: &str, key: &str, lo: f64, hi: f64) -> Option<f64> {
    let raw = value(text, key)?;
    match raw.parse::<f64>() {
        Ok(v) if (lo..=hi).contains(&v) => Some(v),
        _ => {
            eprintln!("uw: {key} = {raw} is not a number from {lo} to {hi}; ignored");
            None
        }
    }
}

pub fn options() -> Options {
    options_with(true)
}

/// VODKA: [`options`], auto_res left out unless `auto` (a size given in its place, [`hosted`]).
pub fn options_with(auto: bool) -> Options {
    options_with_mode(auto, true)
}

/// VODKA: reads options for [`hosted`] so it can resolve LarpCity's own output setting together with its supplied size.
pub fn options_for_hosted(auto: bool) -> Options {
    options_with_mode(auto && larp_own_resolution().is_none(), false)
}

fn options_with_mode(auto: bool, standalone: bool) -> Options {
    let path = dll_dir().join(INI_NAME);
    let mut text = std::fs::read_to_string(&path).ok();
    if let Some(migrated) = text.as_deref().and_then(migrate_disable_fsr) {
        match std::fs::write(&path, &migrated) {
            Ok(()) => eprintln!("uw: migrated disable_fsr to disable_upscaling in {}", path.display()),
            Err(e) => eprintln!("uw: cannot write {}: {e}", path.display()),
        }
        text = Some(migrated);
    }
    if !missing(text.as_deref()).is_empty() {
        let out = match &text { None => missing(None), Some(t) => top_up(t) };
        match std::fs::write(&path, &out) {
            Ok(()) => eprintln!("uw: {} {}", if text.is_none() { "created" } else { "added missing options to" }, path.display()),
            Err(e) => eprintln!("uw: cannot write {}: {e}", path.display()),
        }
        text = Some(out);
    }
    let mut o = parse(&text.unwrap_or_default());
    if standalone && let Some(own_res) = larp_own_resolution() {
        eprintln!("uw: larp's own resolution is set ({own_res}): VI-Ultrawide leaves the resolution, HUD and menus to larp. \
            Set resolution = default in larp's settings.ini to use VI-Ultrawide's instead.");
        leave_resolution_to_larp(&mut o);
    }
    if auto && o.res.is_none() && o.auto_res {
        o.res = screen_size();
        match o.res {
            Some((w, h)) => eprintln!("uw: auto_res: using the monitor's {w}x{h}"),
            None => eprintln!("uw: auto_res: monitor size unknown or out of range; resolution left alone"),
        }
    }
    if standalone {
        fit_larpcity_series_s(&mut o);
    }
    o
}

/// VODKA: the options of a hosted start (`crate::start_hosted`): the ini's (`ini`, read with the Ultrawide toggle)
/// or none, `res` (VODKA's Resolution option, a size the title does not list) in place of the ini's own size unless
/// larp's own resolution is set, and `hosted` set, so VODKA's capacities are not patched here.
pub fn hosted(ini: Option<Options>, res: Option<(u32, u32)>) -> Options {
    let mut o = ini.unwrap_or_default();
    if let Some(own_res) = larp_own_resolution() {
        eprintln!("uw: larp's own resolution is set ({own_res}): VI-Ultrawide leaves the resolution, HUD and menus to larp. \
            Set resolution = default in larp's settings.ini to use VI-Ultrawide's instead.");
        leave_resolution_to_larp(&mut o);
    } else if res.is_some() {
        o.res = res;
    }
    fit_larpcity_series_s(&mut o);
    o.hosted = true;
    o
}

fn leave_resolution_to_larp(o: &mut Options) {
    o.res = None;
    o.auto_res = false;
}

fn fit_larpcity_series_s(o: &mut Options) {
    if let Some(res) = o.res.filter(|_| larpcity_series_s()) {
        let fit = fit_1080(res);
        if fit != res {
            eprintln!("uw: LarpCity on Series S keeps its window at most 1920x1080, so {}x{} becomes {}x{} (same shape)", res.0, res.1, fit.0, fit.1);
            o.res = Some(fit);
        }
    }
}

/// LarpCity (its larp.exe has the "unexpected SDR mode" check upstream larp lacks) started with `--console series-s`:
/// with its resolution at default it caps the swap chain at 1920x1080, which squeezed a wider output into 16:9.
fn larpcity_series_s() -> bool {
    std::env::args().any(|a| a.eq_ignore_ascii_case("series-s"))
        && std::env::current_exe().and_then(std::fs::read).is_ok_and(|b| b.windows(19).any(|w| w == b"unexpected SDR mode"))
}

/// The largest even size of the same shape inside 1920x1080.
fn fit_1080((w, h): (u32, u32)) -> (u32, u32) {
    let k = (1920.0 / w as f64).min(1080.0 / h as f64).min(1.0);
    let even = |v: u32| (v as f64 * k / 2.0).round() as u32 * 2;
    if k < 1.0 { (even(w), even(h)) } else { (w, h) }
}

/// larp's `resolution` (LARP_RESOLUTION, else `data/7952987A/settings.ini` beside `bin`) when it is set.
fn larp_own_resolution() -> Option<String> {
    let exe = std::env::current_exe().ok()?;
    let v = std::env::var("LARP_RESOLUTION").ok().or_else(|| {
        let ini = std::fs::read_to_string(exe.parent()?.parent()?.join("data").join("7952987A").join("settings.ini")).ok()?;
        value(&ini, "resolution")
    })?;
    larp_sets_output(&v).then_some(v)
}

fn larp_sets_output(v: &str) -> bool {
    !matches!(v.trim().to_ascii_lowercase().as_str(), "" | "default")
}

/// The primary monitor's size in pixels, if it is inside the range res_x/res_y accept.
///
/// VODKA: asked per-monitor DPI aware. vodka.exe is not DPI aware at startup, so Windows answered with the size
/// divided by the display scale (5120x2160 at 150% came back as 3413x1440) and the game was patched to that, then
/// stretched to the monitor: HUD and text drawn at two thirds of the monitor's resolution.
fn screen_size() -> Option<(u32, u32)> {
    use crate::sys::{GetSystemMetrics, SetThreadDpiAwarenessContext};
    const PER_MONITOR_AWARE_V2: isize = -4;
    let (w, h) = unsafe {
        let was = SetThreadDpiAwarenessContext(PER_MONITOR_AWARE_V2);
        let size = (GetSystemMetrics(0), GetSystemMetrics(1)); // SM_CX/CYSCREEN
        if was != 0 {
            SetThreadDpiAwarenessContext(was);
        }
        size
    };
    ((640..=7680).contains(&w) && (360..=4320).contains(&h)).then_some((w as u32, h as u32))
}

fn parse(text: &str) -> Options {
    let res = match (number(text, "res_x", 640.0, 7680.0), number(text, "res_y", 360.0, 4320.0)) {
        (Some(x), Some(y)) => Some((x as u32, y as u32)),
        (None, None) => None,
        _ => {
            eprintln!("uw: res_x and res_y must both be set; resolution ignored");
            None
        }
    };
    let on = |k: &str| value(text, k).is_some_and(|v| matches!(v.to_ascii_lowercase().as_str(), "true" | "1" | "yes" | "on"));
    let mut borderless = match value(text, "borderless_fullscreen").map(|v| v.to_ascii_lowercase()).as_deref() {
        Some("true" | "1" | "yes" | "on" | "fit") => Borderless::Fit,
        Some("stretch" | "fill") => Borderless::Stretch,
        _ => Borderless::Off,
    };
    if on("stretch_to_fit") {
        borderless = Borderless::Stretch;
    } else if on("scale_to_fit") {
        borderless = Borderless::Fit;
    }
    let fov = number(text, "fov_scale", 0.5, 2.0).filter(|f| (f - 1.0).abs() > 1e-6);
    // below 0.8 menu panels shrink but their text doesn't (pause labels get cut off)
    let hud_scale = number(text, "hud_scale", 0.8, 2.0);
    let safezone_min_x = match value(text, "safezone_min_x") {
        None => Some(0.5),
        Some(_) => number(text, "safezone_min_x", 0.1, SAFEZONE_VANILLA_MIN)
            .filter(|v| (v - SAFEZONE_VANILLA_MIN).abs() > 1e-6),
    };
    let safezone_min_y = number(text, "safezone_min_y", 0.1, SAFEZONE_VANILLA_MIN)
        .filter(|v| (v - SAFEZONE_VANILLA_MIN).abs() > 1e-6);
    let (auto_res, ignore_gamever) = (on("auto_res"), on("ignore_gamever"));
    let disable_upscaling = match value(text, if has_key(text, "disable_upscaling") { "disable_upscaling" } else { "disable_fsr" })
        .map(|v| v.to_ascii_lowercase())
        .as_deref()
    {
        Some("full" | "true" | "1" | "yes" | "on") => DisableUpscaling::Full,
        Some("game") => DisableUpscaling::Game,
        _ => DisableUpscaling::Off,
    };
    let loading_fill = match value(text, "loading_art").map(|v| v.to_ascii_lowercase()) {
        None => false,
        Some(v) if v == "fit" => false,
        Some(v) if v == "fill" => true,
        Some(v) => {
            eprintln!("uw: loading_art = {v} is not fit or fill; fit used");
            false
        }
    };
    Options { res, auto_res, fov, hud_scale, safezone_min_x, safezone_min_y, disable_upscaling, ignore_gamever, borderless, loading_fill, hosted: false }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn v011_safezone_minimums_are_independent_and_vanilla_values_stay_off() {
        let defaults = parse(&missing(None));
        assert_eq!(defaults.safezone_min_x, Some(0.5));
        assert!(defaults.safezone_min_y.is_none());
        let o = parse("safezone_min_x = 0.5\nsafezone_min_y = 0.8\n");
        assert_eq!(o.safezone_min_x, Some(0.5));
        assert_eq!(o.safezone_min_y, Some(0.8));
        assert!(parse("safezone_min_x = 0.93\n").safezone_min_x.is_none());
        assert!(parse("safezone_min_x = 0.09\nsafezone_min_y = 0.94\n").safezone_min_x.is_none());
        assert!(parse("safezone_min_x = 0.09\nsafezone_min_y = 0.94\n").safezone_min_y.is_none());
    }

    #[test]
    fn horizontal_safezone_defaults_apply_to_existing_blank_files() {
        for text in ["", "safezone_min_x =\n", "safezone_min_x = // default\n"] {
            let o = parse(text);
            assert_eq!(o.safezone_min_x, Some(0.5));
            assert!(o.safezone_min_y.is_none());
        }
        assert_eq!(parse("safezone_min_x = 0.7\n").safezone_min_x, Some(0.7));
        assert!(parse("safezone_min_x = invalid\n").safezone_min_x.is_none());
        let old = "auto_res = true\nsafezone_min_x = 0.7\n";
        assert_eq!(parse(&top_up(old)).safezone_min_x, Some(0.7));
    }

    #[test]
    fn v010_series_s_fit_preserves_shape_and_resolution_floor() {
        assert_eq!(fit_1080((3440, 1440)), (1920, 804));
        assert_eq!(fit_1080((3840, 1080)), (1920, 540));
        assert_eq!(fit_1080((1920, 810)), (1920, 810));
    }

    #[test]
    fn v010_larp_own_resolution_is_only_set_when_not_default() {
        for value in ["auto", "3440x1440", "5120x1440", "1920x1080"] {
            assert!(larp_sets_output(value), "{value}");
        }
        for value in ["default", " Default ", ""] {
            assert!(!larp_sets_output(value), "{value}");
        }
    }

    #[test]
    fn v010_larp_own_resolution_leaves_other_options_intact() {
        let mut o = parse("auto_res = true\nres_x = 3440\nres_y = 1440\nfov_scale = 1.2\nsafezone_min_x = 0.5\n");
        leave_resolution_to_larp(&mut o);
        assert!(o.res.is_none() && !o.auto_res);
        assert_eq!(o.fov, Some(1.2));
        assert_eq!(o.safezone_min_x, Some(0.5));
    }

    #[test]
    fn screen_size_leaves_the_threads_dpi_awareness_as_it_was() {
        use crate::sys::{AreDpiAwarenessContextsEqual, GetThreadDpiAwarenessContext};
        let before = unsafe { GetThreadDpiAwarenessContext() };
        let _ = screen_size();
        assert_ne!(unsafe { AreDpiAwarenessContextsEqual(before, GetThreadDpiAwarenessContext()) }, 0);
    }

    #[test]
    fn the_shipped_text_turns_on_auto_res_and_horizontal_safezone() {
        let o = parse(&missing(None));
        assert!(o.auto_res && o.res.is_none() && o.fov.is_none() && o.borderless == Borderless::Off && o.disable_upscaling == DisableUpscaling::Off);
        assert_eq!(parse("disable_upscaling = full\n").disable_upscaling, DisableUpscaling::Full);
        assert_eq!(parse("disable_upscaling = game\n").disable_upscaling, DisableUpscaling::Game);
        assert_eq!(parse("disable_upscaling = off\n").disable_upscaling, DisableUpscaling::Off);
        assert_eq!(parse("disable_upscaling = true\n").disable_upscaling, DisableUpscaling::Full);
        assert_eq!(parse("disable_fsr = true\n").disable_upscaling, DisableUpscaling::Full);
        assert_eq!(parse("disable_fsr =\n").disable_upscaling, DisableUpscaling::Off);
        assert_eq!(o.safezone_min_x, Some(0.5));
        assert!(o.safezone_min_y.is_none());
        assert!(!parse("auto_res =\n").auto_res && !parse("auto_res = false\n").auto_res);
        assert!(!o.ignore_gamever && parse("ignore_gamever = true\n").ignore_gamever);
    }

    #[test]
    fn disable_fsr_migrates_to_disable_upscaling_preserving_toggle() {
        for (val, expected) in [
            (" true", "disable_upscaling = true\n"),
            (" false", "disable_upscaling = false\n"),
            ("", "disable_upscaling =\n"),
            (" on // user note", "disable_upscaling = on // user note\n"),
        ] {
            let old = format!("auto_res = true\n\n// Render at full resolution: old desc\n// line 2\ndisable_fsr ={val}\n");
            let migrated = migrate_disable_fsr(&old).unwrap();
            assert!(!has_key(&migrated, "disable_fsr"));
            assert!(has_key(&migrated, "disable_upscaling"));
            assert!(migrated.contains(expected), "{migrated}");
            assert!(migrated.contains("Turn off upscaling so the game renders at full native resolution"), "{migrated}");
            assert!(!migrated.contains("old desc"), "{migrated}");
            assert!(migrate_disable_fsr(&migrated).is_none());
        }
    }

    #[test]
    fn an_old_file_gets_only_the_missing_options() {
        let old = "res_x = 3440\nres_y = 1440\nborderless_fullscreen = true\nfov_scale =\n";
        let add = missing(Some(old));
        assert!(add.contains("hud_scale =") && !add.contains("res_x =") && !add.contains("fov_scale ="));
        assert!(missing(Some(&(old.to_string() + &add))).is_empty());
        assert!(has_key("  RES_X = 1 // c", "res_x") && !has_key("// res_x = 1", "res_x"));
    }

    #[test]
    fn missing_options_go_in_their_place() {
        // a v0.1.1 file: header, res, borderless, patch_mode (since dropped), fov (no auto_res, no hud_scale)
        let old = HEADER.to_string() + BLOCKS[1].1 + BLOCKS[2].1 + "\n// How the game is patched\npatch_mode =\n" + BLOCKS[3].1;
        let new = top_up(&old.replace("res_x =", "res_x = 3440").replace("res_y =", "res_y = 1440"));
        assert!(missing(Some(&new)).is_empty());
        let (a, r, h) = (new.find("auto_res = true").unwrap(), new.find("// Output resolution").unwrap(), new.find("hud_scale =").unwrap());
        assert!(new.find("This file is created once").unwrap() < a && a < r && r < h, "{new}");
        assert!(new.contains("auto_res = true\n\n// Output resolution") && new.contains("res_x = 3440\nres_y = 1440\n"));
        assert_eq!(top_up(&new), new, "nothing to add twice");
    }

    #[test]
    fn a_hosted_start_keeps_the_ini_but_leaves_the_capacities_to_vodka() {
        // The Ultrawide toggle: the ini's size and features, hosted.
        let ini = || parse("res_x = 3440\nres_y = 1440\nfov_scale = 1.2\nhud_scale = 0.8\n");
        let o = hosted(Some(ini()), None);
        assert!(o.hosted && o.res == Some((3440, 1440)) && o.fov == Some(1.2) && o.hud_scale == Some(0.8));
        // The toggle with a Resolution the title does not list: that size, the ini's features kept.
        let o = hosted(Some(ini()), Some((2560, 1600)));
        assert!(o.hosted && o.res == Some((2560, 1600)) && o.fov == Some(1.2));
        // That Resolution alone: its size only, no ini.
        let o = hosted(None, Some((2560, 1600)));
        assert!(o.hosted && o.res == Some((2560, 1600)) && o.fov.is_none() && o.hud_scale.is_none());
        // The toggle without a size (auto_res off): the ini's features, nothing sized.
        let o = hosted(Some(parse("fov_scale = 1.2\n")), None);
        assert!(o.hosted && o.res.is_none() && o.fov == Some(1.2));
        // An unhosted read (VI-Ultrawide's own start) stays unhosted.
        assert!(!ini().hosted);
    }

    #[test]
    fn values_are_read_checked_and_unknown_keys_ignored() {
        let o = parse("res_x = 3440 // wide\nres_y=1440\nborderless_fullscreen = true\nfov_scale = 1.2\npatch_mode = EXE\nsmart_scaling = true\n");
        assert_eq!(o.res, Some((3440, 1440)));
        assert_eq!(o.borderless, Borderless::Fit);
        assert_eq!(parse("borderless_fullscreen = Stretch\n").borderless, Borderless::Stretch);
        assert_eq!(parse("borderless_fullscreen = false\n").borderless, Borderless::Off);
        assert_eq!(parse("scale_to_fit = true\n").borderless, Borderless::Fit);
        assert_eq!(parse("stretch_to_fit = true\n").borderless, Borderless::Stretch);
        assert_eq!(parse("scale_to_fit = true\nstretch_to_fit = true\n").borderless, Borderless::Stretch);
        assert_eq!(o.fov, Some(1.2));
        assert!(parse("res_x = 3440\n").res.is_none(), "both or neither");
        assert!(parse("res_x = 10\nres_y = 10\n").res.is_none(), "out of range");
        assert!(parse("fov_scale = 1\n").fov.is_none(), "1 is no change");
        assert!(parse("fov_scale = 9\n").fov.is_none(), "out of range");
    }
}
