use std::{
    collections::BTreeMap,
    env, fs,
    path::{Path, PathBuf},
};

use anyhow::{Context, Result, ensure};
use serde::{Deserialize, Serialize};

use crate::settings::{self, DEFAULT, SETTINGS};

/// The title's manifest, beside its executable in every GDK game folder.
pub const MANIFEST: &str = "MicrosoftGame.config";

/// The executable the title's manifest names (`<Executable Name="...">`), when it is in `dir`.
pub fn title_exe(dir: &Path) -> Option<PathBuf> {
    let text = fs::read_to_string(dir.join(MANIFEST)).ok()?;
    manifest_exe(&text).map(|name| dir.join(name)).filter(|exe| exe.is_file())
}

/// The first `<Executable Name="...">` of a manifest: a bare `.exe` file name, or None.
pub fn manifest_exe(text: &str) -> Option<&str> {
    let tag = &text[text.find("<Executable ")?..];
    let tag = &tag[..tag.find('>')?];
    let at = tag.find("Name=")? + "Name=".len();
    let quote = tag[at..].chars().next().filter(|c| *c == '"' || *c == '\'')?;
    let rest = &tag[at + 1..];
    let name = &rest[..rest.find(quote)?];
    let bare = !name.is_empty() && !name.contains(['/', '\\', ':']);
    (bare && name.to_ascii_lowercase().ends_with(".exe")).then_some(name)
}

/// Test helper: a game folder whose manifest names `title.exe`, with that file in it.
#[cfg(test)]
pub fn write_test_title(dir: &Path, exe_bytes: &[u8]) {
    fs::create_dir_all(dir).unwrap();
    fs::write(
        dir.join(MANIFEST),
        r#"<Game><ExecutableList><Executable Name="title.exe" Id="Game" /></ExecutableList></Game>"#,
    )
    .unwrap();
    fs::write(dir.join("title.exe"), exe_bytes).unwrap();
}

#[cfg(test)]
mod manifest_tests {
    use super::manifest_exe;

    #[test]
    fn reads_the_executable_name() {
        let m = r#"<Game><ExecutableList><Executable Name="a_b.exe" Id="Game" TargetDeviceFamily="XboxSeries"/></ExecutableList></Game>"#;
        assert_eq!(manifest_exe(m), Some("a_b.exe"));
        assert_eq!(manifest_exe("<Executable Name='x.EXE'/>"), Some("x.EXE"));
    }

    #[test]
    fn refuses_paths_and_non_executables() {
        assert_eq!(manifest_exe(r#"<Executable Name="..\evil.exe"/>"#), None);
        assert_eq!(manifest_exe(r#"<Executable Name="C:evil.exe"/>"#), None);
        assert_eq!(manifest_exe(r#"<Executable Name="data.dll"/>"#), None);
        assert_eq!(manifest_exe("<Game/>"), None);
    }
}
pub const THEME_TOKENS: &[&str] = &[
    "bg",
    "bg-elevated",
    "surface",
    "surface-hover",
    "border",
    "border-strong",
    "fg",
    "fg-muted",
    "fg-subtle",
    "accent",
    "accent-fg",
    "ok",
    "warn",
    "danger",
];

#[derive(Clone, Debug, Default, Deserialize, PartialEq, Serialize)]
#[serde(default, rename_all = "camelCase")]
pub struct Paths {
    pub game_dir: PathBuf,
    pub larp_exe: PathBuf,
    pub data_dir: PathBuf,
    pub cache_dir: PathBuf,
    pub bindings: PathBuf,
    pub shader_replace: PathBuf,
}

#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
#[serde(default, rename_all = "camelCase")]
pub struct LaunchOptions {
    pub console: String,
    pub resolution: String,
    pub skip_intro: bool,
    pub stream_budget: Option<u64>,
    pub card_budget: Option<u64>,
    pub kept_mips_mb: Option<u64>,
    pub ultimate_edition: bool,
    pub add_on_pack: bool,
    pub dlss_preset: String,
    pub dlss_int8: String,
    pub rt: String,
    pub mip_bias: Option<f32>,
    pub subrender_workers: u8,
    pub pipeline_workers: Option<u8>,
    pub lazy_pipelines: bool,
    pub perf_overlay: bool,
    pub hide_pipeline_banner: bool,
    pub auto_minimize: bool,
    pub game_language: String,
    pub overlay_language: String,
    pub ultrawide: bool,
    pub allow_tearing: bool,
    pub vsync: bool,
    pub async_compute: bool,
    pub weather_fix: bool,
    pub ds_triggers: bool,
    pub ds_trigger_strength: String,
    pub ds_lightbar: String,
    pub ds_haptics: bool,
    pub dstorage_cache_gb: Option<u64>,
    pub use_mfg_unlocker: bool,
    pub mfg_unlocker: PathBuf,
    pub diagnostic_mode: bool,
    /// Start `vodka-znver5.exe` on an AMD Zen 5 CPU that runs it (`crate::cpu`).
    pub cpu_optimized: bool,
    #[serde(default)]
    pub graphics_preset: String,
    #[serde(default)]
    pub graphics_override: bool,
    #[serde(default)]
    pub custom_env: BTreeMap<String, String>,
}

impl Default for LaunchOptions {
    fn default() -> Self {
        Self {
            console: "series-s".into(),
            resolution: DEFAULT.into(),
            skip_intro: true,
            stream_budget: None,
            card_budget: None,
            kept_mips_mb: None,
            ultimate_edition: false,
            add_on_pack: false,
            dlss_preset: DEFAULT.into(),
            dlss_int8: "off".into(),
            rt: "hardware".into(),
            mip_bias: None,
            subrender_workers: 8,
            pipeline_workers: None,
            lazy_pipelines: true,
            perf_overlay: false,
            hide_pipeline_banner: false,
            auto_minimize: true,
            game_language: "auto".into(),
            overlay_language: "auto".into(),
            ultrawide: false,
            allow_tearing: true,
            vsync: false,
            async_compute: true,
            weather_fix: false,
            ds_triggers: true,
            ds_trigger_strength: "strong".into(),
            ds_lightbar: "dynamic".into(),
            ds_haptics: true,
            dstorage_cache_gb: None,
            use_mfg_unlocker: false,
            mfg_unlocker: PathBuf::new(),
            diagnostic_mode: false,
            cpu_optimized: true,
            graphics_preset: String::new(),
            graphics_override: false,
            custom_env: BTreeMap::new(),
        }
    }
}

#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
#[serde(default)]
pub struct Theme {
    pub preset: String,
    pub colors: settings::Values,
}

impl Default for Theme {
    fn default() -> Self {
        Self {
            preset: "ember".into(),
            colors: Default::default(),
        }
    }
}

fn default_language() -> String {
    "en".into()
}

pub const SUPPORTED_LANGUAGES: &[&str] = &[
    "en", "zh-CN", "zh-TW", "es", "pt-BR", "fr", "de", "ru", "it", "pl", "tr", "ko",
];

pub const SUPPORTED_GAME_LANGUAGES: &[&str] = &[
    "auto", "en-US", "fr-FR", "de-DE", "it-IT", "es-ES", "es-MX", "pt-BR", "pt-PT", "ru-RU",
    "pl-PL", "ko-KR", "zh-CN", "zh-TW",
];

pub const SUPPORTED_OVERLAY_LANGUAGES: &[&str] = &["auto", "en", "zh-CN"];

#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
#[serde(default, rename_all = "camelCase")]
pub struct ScriptHook {
    pub path: PathBuf,
    pub enabled: bool,
}

impl Default for ScriptHook {
    fn default() -> Self {
        Self {
            path: PathBuf::new(),
            enabled: true,
        }
    }
}

#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
#[serde(default, rename_all = "camelCase")]
pub struct ModsConfig {
    pub enabled: bool,
    pub script_hooks: Vec<ScriptHook>,
}

impl Default for ModsConfig {
    fn default() -> Self {
        Self {
            enabled: true,
            script_hooks: Vec::new(),
        }
    }
}

#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
#[serde(default)]
pub struct Config {
    pub paths: Paths,
    pub launch: LaunchOptions,
    pub theme: Theme,
    #[serde(default)]
    pub mods: ModsConfig,
    #[serde(default = "default_language")]
    pub language: String,
}

impl Default for Config {
    fn default() -> Self {
        Self {
            paths: Paths::default(),
            launch: LaunchOptions::default(),
            theme: Theme::default(),
            mods: ModsConfig::default(),
            language: default_language(),
        }
    }
}

impl Config {
    pub fn initial(base: &Path) -> Self {
        let from_env = |key| {
            env::var_os(key)
                .filter(|v| !v.is_empty())
                .map(PathBuf::from)
        };
        let cwd = env::current_dir().ok();
        let launcher = env::current_exe().ok();
        let beside = launcher.as_deref().and_then(Path::parent);
        let game_dir = from_env("LARP_GAME_DIR")
            .or_else(|| {
                [cwd.as_deref(), beside, beside.and_then(Path::parent)]
                    .into_iter()
                    .flatten()
                    .find(|dir| title_exe(dir).is_some())
                    .map(Path::to_owned)
            })
            .unwrap_or_default();
        let larp_exe = [beside, cwd.as_deref(), Some(game_dir.as_path())]
            .into_iter()
            .flatten()
            .filter(|dir| !dir.as_os_str().is_empty())
            .flat_map(|dir| {
                [
                    dir.join("vodka.exe"),
                    dir.join("bin").join("vodka.exe"),
                    dir.join("larp.exe"),
                    dir.join("bin").join("larp.exe"),
                ]
            })
            .find(|file| file.is_file())
            .unwrap_or_default();
        let bindings = from_env("LARP_MNK_BINDINGS").unwrap_or_else(|| {
            let file = game_dir.join("bindings.ini");
            if file.is_absolute() && file.is_file() {
                file
            } else {
                PathBuf::new()
            }
        });
        let data_dir = from_env("LARP_DATA_DIR").unwrap_or_else(|| {
            let packaged = game_dir.join("data");
            if packaged.is_absolute() && packaged.is_dir() {
                packaged
            } else {
                base.join("data")
            }
        });
        Self {
            paths: Paths {
                game_dir,
                larp_exe,
                data_dir,
                bindings,
                cache_dir: from_env("LARP_CACHE_DIR").unwrap_or_else(|| base.join("cache")),
                shader_replace: from_env("LARP_SHADER_REPLACE").unwrap_or_default(),
            },
            ..Self::default()
        }
    }

    pub fn load(base: &Path) -> Result<Self> {
        let path = base.join("launcher-config.json");
        match fs::read(&path) {
            Ok(bytes) => {
                let mut config: Self = serde_json::from_slice(&bytes)
                    .with_context(|| format!("Reading {}", path.display()))?;
                let beside = env::current_exe()
                    .ok()
                    .and_then(|exe| exe.parent().map(Path::to_owned));
                let mut dirty = migrate_core_exe(&mut config.paths, beside.as_deref());
                let clamped = config.launch.subrender_workers.clamp(5, 8);
                if clamped != config.launch.subrender_workers {
                    config.launch.subrender_workers = clamped;
                    dirty = true;
                }
                if let Some(workers) = config.launch.pipeline_workers {
                    let clamped_pw = workers.clamp(1, 32);
                    if clamped_pw != workers {
                        config.launch.pipeline_workers = Some(clamped_pw);
                        dirty = true;
                    }
                }
                if config.launch.rt != "hardware" {
                    config.launch.rt = "hardware".into();
                    dirty = true;
                }
                if !SUPPORTED_LANGUAGES.contains(&config.language.as_str()) {
                    config.language = default_language();
                    dirty = true;
                }
                if !SUPPORTED_GAME_LANGUAGES.contains(&config.launch.game_language.as_str()) {
                    config.launch.game_language = "auto".into();
                    dirty = true;
                }
                if !SUPPORTED_OVERLAY_LANGUAGES.contains(&config.launch.overlay_language.as_str()) {
                    config.launch.overlay_language = "auto".into();
                    dirty = true;
                }
                if dirty {
                    let _ = config.save(base);
                }
                Ok(config)
            }
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => {
                // A first start: apply the highest graphics preset unlocked by the PC's VRAM and RAM.
                let mut config = Self::initial(base);
                let hw = crate::hardware::detect();
                let tier = crate::presets::Tier::from_id(hw.max_preset)
                    .unwrap_or(crate::presets::Tier::Low);
                crate::presets::apply_to_launch(tier, &mut config.launch);
                Ok(config)
            }
            Err(error) => Err(error).with_context(|| format!("Opening {}", path.display())),
        }
    }

    pub fn save(&self, base: &Path) -> Result<()> {
        self.validate()?;
        let mut bytes = serde_json::to_vec_pretty(self)?;
        bytes.push(b'\n');
        settings::atomic_write(&base.join("launcher-config.json"), &bytes)
    }

    pub fn validate(&self) -> Result<()> {
        let options = &self.launch;
        ensure!(
            options.graphics_preset.is_empty()
                || matches!(
                    options.graphics_preset.as_str(),
                    "low" | "medium" | "high" | "ultra"
                ),
            "Choose a supported graphics preset"
        );
        ensure!(
            matches!(options.console.as_str(), "series-x" | "series-s"),
            "Choose a console"
        );
        ensure!(
            options.resolution == DEFAULT
                || SETTINGS.iter().any(|def| {
                    def.key == "resolution"
                        && def
                            .choices
                            .iter()
                            .any(|choice| choice.text == options.resolution)
                }),
            "Choose a supported resolution"
        );
        ensure!(
            matches!(
                options.dlss_preset.as_str(),
                "default" | "M" | "L" | "K" | "J" | "E" | "D" | "C" | "B" | "A"
            ),
            "Choose a supported DLSS preset"
        );
        ensure!(
            matches!(
                options.dlss_int8.as_str(),
                "off"
                    | "auto-precision"
                    | "auto-performance"
                    | "m-int8"
                    | "m-perf"
                    | "l-int8"
                    | "l-perf"
            ),
            "Choose a supported DLSS INT8 mode"
        );
        ensure!(
            matches!(options.rt.as_str(), "hardware" | "off"),
            "Choose a ray tracing mode"
        );
        ensure!(
            SUPPORTED_LANGUAGES.contains(&self.language.as_str()),
            "Choose a supported launcher language"
        );
        ensure!(
            SUPPORTED_GAME_LANGUAGES.contains(&options.game_language.as_str()),
            "Choose a supported game language"
        );
        ensure!(
            SUPPORTED_OVERLAY_LANGUAGES.contains(&options.overlay_language.as_str()),
            "Choose a supported F10 menu language"
        );
        ensure!(
            options.mip_bias.is_none_or(f32::is_finite),
            "Mip bias must be a finite number"
        );
        ensure!(
            (5..=8).contains(&options.subrender_workers),
            "Subrender workers must be between 5 and 8"
        );
        ensure!(
            options
                .pipeline_workers
                .is_none_or(|n| (1..=32).contains(&n)),
            "Shader compilation threads must be between 1 and 32"
        );
        for (label, value) in [
            ("Stream budget", options.stream_budget),
            ("Card budget", options.card_budget),
        ] {
            ensure!(
                value.is_none_or(|amount| (1..=(u64::MAX >> 20)).contains(&amount)),
                "{label} must be a positive number of MB"
            );
        }
        ensure!(
            options
                .dstorage_cache_gb
                .is_none_or(|amount| amount <= (u64::MAX >> 30)),
            "DirectStorage cache cap is too large"
        );
        const RESERVED_ENV_KEYS: &[&str] = &[
            "PATH",
            "PATHEXT",
            "SYSTEMROOT",
            "WINDIR",
            "COMSPEC",
            "APPDATA",
            "LOCALAPPDATA",
            "USERPROFILE",
            "TEMP",
            "TMP",
            "LARP_GAME_DIR",
            "LARP_DATA_DIR",
            "LARP_CACHE_DIR",
            "LARP_SHADER_REPLACE",
            "LARP_MFG_UNLOCKER",
            "LARP_DLSS_PATH",
            "LARP_FSR_PATH",
            "LARP_XESS_PATH",
            "LARP_STREAMLINE_DIR",
            "LARP_MNK_BINDINGS",
        ];
        let mut seen_upper = std::collections::HashSet::with_capacity(options.custom_env.len());
        for (key, value) in &options.custom_env {
            ensure!(
                !key.is_empty()
                    && key.len() <= 128
                    && key
                        .bytes()
                        .all(|b| b.is_ascii_alphanumeric() || b == b'_'),
                "Invalid environment variable name: {key}"
            );
            let upper = key.to_ascii_uppercase();
            ensure!(
                !RESERVED_ENV_KEYS.contains(&upper.as_str()),
                "Cannot override managed or system environment variable: {key}"
            );
            ensure!(
                seen_upper.insert(upper),
                "Duplicate environment variable name (case-insensitive): {key}"
            );
            ensure!(
                !value.contains(['\0', '\r', '\n']),
                "Invalid environment variable value for {key}"
            );
        }
        ensure!(
            matches!(
                self.theme.preset.as_str(),
                "ember" | "obsidian" | "paper" | "zinc" | "chalk"
            ),
            "Unknown theme"
        );
        for (key, value) in &self.theme.colors {
            let digits = value.strip_prefix('#').unwrap_or("");
            ensure!(
                THEME_TOKENS.contains(&key.as_str())
                    && digits.len() == 6
                    && digits.bytes().all(|digit| digit.is_ascii_hexdigit()),
                "Invalid theme color {key}"
            );
        }
        Ok(())
    }
}

pub fn absolute(path: &Path) -> Result<PathBuf> {
    ensure!(path.is_absolute(), "Choose an absolute path");
    // Keep the user-facing Windows path syntax for arguments and environment variables.
    Ok(path.to_owned())
}

fn is_in_source_tree(path: &Path) -> bool {
    path.ancestors().any(|dir| dir.join(".larp-root").is_file())
}

pub fn writable_dir(path: &Path) -> Result<PathBuf> {
    let path = absolute(path)?;
    let parent = path
        .ancestors()
        .find(|dir| dir.exists())
        .context("This drive does not exist")?;
    let resolved = parent.canonicalize()?;
    ensure!(resolved.is_dir(), "{} is a file", parent.display());
    ensure!(
        !is_in_source_tree(&resolved),
        "Choose a folder outside the LARP source tree"
    );
    Ok(path)
}

pub fn data_dir(path: &Path) -> Result<PathBuf> {
    let dir = writable_dir(path)?;
    writable_dir(&dir.join("7952987A"))?;
    Ok(dir)
}

pub fn is_launcher_exe(path: &Path) -> bool {
    let by_name = path
        .file_name()
        .and_then(|n| n.to_str())
        .is_some_and(|n| {
            n.eq_ignore_ascii_case("vodka-launcher.exe")
                || n.eq_ignore_ascii_case("larp-launcher.exe")
        });
    if by_name {
        return true;
    }
    if let (Ok(given), Ok(current)) = (path.canonicalize(), std::env::current_exe().and_then(|p| p.canonicalize())) {
        return given == current;
    }
    false
}

pub fn validate_path(key: &str, path: &Path) -> Result<()> {
    match key {
        "gameDir" => {
            ensure!(
                title_exe(&absolute(path)?).is_some(),
                "Select the game folder (the one with {MANIFEST} and the executable it names)"
            );
        }
        "larpExe" => {
            ensure!(
                absolute(path)?.is_file()
                    && path
                        .extension()
                        .is_some_and(|ext| ext.eq_ignore_ascii_case("exe")),
                "Select the VODKA executable (vodka.exe)"
            );
            ensure!(
                !is_launcher_exe(path),
                "That is the launcher itself (vodka-launcher.exe). Select vodka.exe instead."
            );
        }
        "dataDir" => {
            data_dir(path)?;
        }
        "cacheDir" => {
            writable_dir(path)?;
        }
        "shaderReplace" => {
            ensure!(
                path.as_os_str().is_empty() || absolute(path)?.is_dir(),
                "Select a shader replacement folder"
            );
        }
        "bindings" | "mfgUnlocker" => {
            let ext = if key == "bindings" { "ini" } else { "dll" };
            ensure!(
                path.as_os_str().is_empty()
                    || (absolute(path)?.is_file()
                        && path
                            .extension()
                            .is_some_and(|given| given.eq_ignore_ascii_case(ext))),
                "Select an existing .{ext} file"
            );
        }
        _ => anyhow::bail!("Unknown path field"),
    }
    Ok(())
}

pub fn migrate_core_exe(paths: &mut Paths, beside: Option<&Path>) -> bool {
    let is_legacy_name = paths
        .larp_exe
        .file_name()
        .and_then(|n| n.to_str())
        .is_some_and(|n| n.eq_ignore_ascii_case("larp.exe"));
    if is_legacy_name
        && let Some(parent) = paths.larp_exe.parent()
    {
        let sibling = parent.join("vodka.exe");
        if sibling.is_file() {
            paths.larp_exe = sibling;
            return true;
        }
    }
    if (paths.larp_exe.as_os_str().is_empty() || !paths.larp_exe.is_file())
        && let Some(dir) = beside
    {
        let beside_vodka = dir.join("vodka.exe");
        if beside_vodka.is_file() {
            paths.larp_exe = beside_vodka;
            return true;
        }
    }
    false
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dlss_int8_defaults_to_off_and_validates_modes() {
        let mut config: Config =
            serde_json::from_str(r#"{"launch": {"dlssPreset": "K"}}"#).unwrap();
        assert_eq!(config.launch.dlss_int8, "off");
        for mode in [
            "off",
            "auto-precision",
            "auto-performance",
            "m-int8",
            "m-perf",
            "l-int8",
            "l-perf",
        ] {
            config.launch.dlss_int8 = mode.into();
            config.validate().unwrap();
        }
        config.launch.dlss_int8 = "unsupported".into();
        assert_eq!(
            config.validate().unwrap_err().to_string(),
            "Choose a supported DLSS INT8 mode"
        );
    }

    #[test]
    fn migrates_legacy_rt_off_to_hardware() {
        let dir = tempfile::tempdir().unwrap();
        fs::write(
            dir.path().join("launcher-config.json"),
            r#"{"launch": {"rt": "off"}}"#,
        )
        .unwrap();
        let loaded = Config::load(dir.path()).unwrap();
        assert_eq!(loaded.launch.rt, "hardware");
    }

    #[test]
    fn migrates_legacy_larp_exe_to_vodka_exe() {
        let dir = tempfile::tempdir().unwrap();
        let legacy = dir.path().join("larp.exe");
        let vodka = dir.path().join("vodka.exe");
        fs::write(&legacy, b"old").unwrap();
        fs::write(&vodka, b"new").unwrap();
        let mut paths = Paths {
            larp_exe: legacy,
            ..Paths::default()
        };
        assert!(migrate_core_exe(&mut paths, None));
        assert_eq!(paths.larp_exe, vodka);
    }

    #[test]
    fn config_round_trips_paths_launch_and_palette() {
        let dir = tempfile::tempdir().unwrap();
        let mut config = Config::initial(dir.path());
        config.launch.resolution = "2560x1440".into();
        config.launch.card_budget = Some(6144);
        config.theme.preset = "paper".into();
        config
            .theme
            .colors
            .insert("accent".into(), "#333333".into());
        config.save(dir.path()).unwrap();
        assert_eq!(Config::load(dir.path()).unwrap(), config);
        config
            .theme
            .colors
            .insert("accent".into(), "#xyzxyz".into());
        assert!(config.save(dir.path()).is_err());
        assert_eq!(
            Config::load(dir.path()).unwrap().theme.colors["accent"],
            "#333333"
        );
    }

    #[test]
    fn custom_env_round_trips_and_validates_names() {
        let dir = tempfile::tempdir().unwrap();
        let mut config = Config::initial(dir.path());
        config
            .launch
            .custom_env
            .insert("LARP_D3D12_DRED".into(), "1".into());
        config.save(dir.path()).unwrap();
        let loaded = Config::load(dir.path()).unwrap();
        assert_eq!(loaded.launch.custom_env["LARP_D3D12_DRED"], "1");

        config
            .launch
            .custom_env
            .insert("BAD=NAME".into(), "1".into());
        assert!(config.validate().is_err());
        config.launch.custom_env.remove("BAD=NAME");

        config
            .launch
            .custom_env
            .insert("PATH".into(), "C:\\evil".into());
        assert!(config.validate().is_err());
        config.launch.custom_env.remove("PATH");

        config
            .launch
            .custom_env
            .insert("LARP_GAME_DIR".into(), "D:\\other".into());
        assert!(config.validate().is_err());
        config.launch.custom_env.remove("LARP_GAME_DIR");

        config
            .launch
            .custom_env
            .insert("larp_d3d12_dred".into(), "0".into());
        assert!(config.validate().is_err());
        config.launch.custom_env.remove("larp_d3d12_dred");

        config
            .launch
            .custom_env
            .insert("LARP_TEST_CTRL".into(), "a\nb".into());
        assert!(config.validate().is_err());
    }

    #[test]
    fn pipeline_workers_validates_and_lazy_pipelines_defaults_on() {
        let mut config = Config::default();
        assert!(config.launch.lazy_pipelines);
        assert_eq!(config.launch.pipeline_workers, None);
        config.validate().unwrap();

        config.launch.pipeline_workers = Some(12);
        config.validate().unwrap();

        config.launch.pipeline_workers = Some(0);
        assert!(config.validate().is_err());

        config.launch.pipeline_workers = Some(33);
        assert!(config.validate().is_err());
    }
}
