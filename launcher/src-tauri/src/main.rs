#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod bindings;
mod config;
mod cpu;
mod hardware;
mod mods;
mod pcsetup;
mod presets;
mod process;
mod report;
mod runtimes;
mod settings;
mod updater;

use std::{
    fs,
    path::{Path, PathBuf},
    sync::{Arc, Mutex},
};

use anyhow::{Context, Result, ensure};
use config::{Config, LaunchOptions, validate_path};
use serde::Serialize;
use settings::Values;
use tauri::{AppHandle, Manager, State, WindowEvent, async_runtime};

#[derive(Clone)]
struct Launcher {
    base: PathBuf,
    operations: Arc<Mutex<()>>,
    settings_io: Arc<Mutex<()>>,
    runner: process::Runner,
}

type Reply<T> = std::result::Result<T, String>;

fn reply<T>(result: Result<T>) -> Reply<T> {
    result.map_err(|error| format!("{error:#}"))
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Bootstrap {
    app_version: String,
    config: Config,
    config_path: PathBuf,
    default_launch: LaunchOptions,
    definitions: Vec<settings::Definition>,
    hardware: hardware::Hardware,
    presets: Vec<presets::TierSpec>,
    notice: Option<String>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct PresetApplyReply {
    config: Config,
    settings: Values,
}

#[tauri::command]
fn bootstrap(state: State<'_, Launcher>) -> Bootstrap {
    let hw = hardware::detect();
    let (mut config, notice) = match Config::load(&state.base) {
        Ok(config) => (config, None),
        Err(error) => (Config::initial(&state.base), Some(format!("{error:#}"))),
    };
    if !config.launch.graphics_override {
        let max_tier = presets::Tier::from_id(hw.max_preset).unwrap_or(presets::Tier::Low);
        let tier = presets::resolve_tier(&config.launch.graphics_preset, max_tier, false);
        let before = config.clone();
        presets::apply_to_launch(tier, &mut config.launch);
        if config != before {
            let _ = config.save(&state.base);
        }
        if let Ok(dir) = config::data_dir(&config.paths.data_dir) {
            let _ = settings::save(&dir, &presets::enforced_settings(tier));
        }
    }
    Bootstrap {
        app_version: updater::CURRENT_VERSION.to_owned(),
        config,
        config_path: state.base.join("launcher-config.json"),
        default_launch: LaunchOptions::default(),
        definitions: settings::definitions(),
        hardware: hw,
        presets: presets::tier_specs(),
        notice,
    }
}

#[tauri::command]
fn apply_graphics_preset(
    state: State<'_, Launcher>,
    mut config: Config,
    preset: String,
    override_enabled: bool,
    apply_preset_values: bool,
) -> Reply<PresetApplyReply> {
    let _lock = state.settings_io.lock().unwrap();
    reply((|| {
        let hw = hardware::detect();
        let max_tier = presets::Tier::from_id(hw.max_preset).unwrap_or(presets::Tier::Low);
        let tier = presets::resolve_tier(&preset, max_tier, override_enabled);
        config.launch.graphics_override = override_enabled;
        config.launch.graphics_preset = tier.id().to_owned();
        if !override_enabled || apply_preset_values {
            presets::apply_to_launch(tier, &mut config.launch);
        }
        config.save(&state.base)?;
        let settings_values = if let Ok(dir) = config::data_dir(&config.paths.data_dir) {
            if !override_enabled || apply_preset_values {
                settings::save(&dir, &presets::enforced_settings(tier))?
            } else {
                settings::load(&dir)?
            }
        } else {
            presets::enforced_settings(tier)
        };
        Ok(PresetApplyReply {
            config,
            settings: settings_values,
        })
    })())
}

#[tauri::command]
fn hardware_info() -> hardware::Hardware {
    hardware::detect()
}

#[tauri::command]
fn check_path(key: String, path: PathBuf) -> Reply<()> {
    reply(validate_path(&key, &path))
}

#[tauri::command]
fn save_config(state: State<'_, Launcher>, config: Config) -> Reply<()> {
    let _lock = state.settings_io.lock().unwrap();
    reply(config.save(&state.base))
}

#[tauri::command]
fn load_settings(state: State<'_, Launcher>, data_dir: PathBuf) -> Reply<Values> {
    let _lock = state.settings_io.lock().unwrap();
    reply(config::data_dir(&data_dir).and_then(|dir| settings::load(&dir)))
}

#[tauri::command]
fn save_settings(state: State<'_, Launcher>, data_dir: PathBuf, changes: Values) -> Reply<Values> {
    let _lock = state.settings_io.lock().unwrap();
    reply(config::data_dir(&data_dir).and_then(|dir| settings::save(&dir, &changes)))
}

#[tauri::command]
fn load_bindings(
    state: State<'_, Launcher>,
    bindings_path: PathBuf,
    game_dir: PathBuf,
    data_dir: Option<PathBuf>,
) -> Reply<bindings::BindingsPayload> {
    let _lock = state.settings_io.lock().unwrap();
    let data = data_dir.unwrap_or_default();
    let target = bindings::resolve_path(&bindings_path, &game_dir, &data, &state.base);
    reply(bindings::load(&target))
}

#[tauri::command]
fn save_bindings(
    state: State<'_, Launcher>,
    bindings_path: PathBuf,
    game_dir: PathBuf,
    data_dir: Option<PathBuf>,
    bindings: bindings::Bindings,
) -> Reply<bindings::BindingsPayload> {
    let _lock = state.settings_io.lock().unwrap();
    let data = data_dir.unwrap_or_default();
    reply(bindings::save_with_fallback(
        &bindings_path,
        &game_dir,
        &data,
        &state.base,
        bindings,
    ))
}

#[tauri::command]
fn reset_bindings(
    state: State<'_, Launcher>,
    bindings_path: PathBuf,
    game_dir: PathBuf,
    data_dir: Option<PathBuf>,
) -> Reply<bindings::BindingsPayload> {
    let _lock = state.settings_io.lock().unwrap();
    let data = data_dir.unwrap_or_default();
    reply(bindings::save_with_fallback(
        &bindings_path,
        &game_dir,
        &data,
        &state.base,
        bindings::Bindings::default(),
    ))
}

#[tauri::command]
fn start_process(
    app: AppHandle,
    state: State<'_, Launcher>,
    config: Config,
    kind: process::Kind,
    changes: Values,
) -> Reply<()> {
    let _operation = state
        .operations
        .try_lock()
        .map_err(|_| "Runtime installation is in progress".to_owned())?;
    let _settings = state.settings_io.lock().unwrap();
    reply(state.runner.start(app, &state.base, config, kind, changes))
}

#[tauri::command]
fn stop_process(state: State<'_, Launcher>) -> Reply<()> {
    reply(state.runner.stop())
}

#[tauri::command]
async fn runtime_status(larp_exe: PathBuf) -> Reply<Vec<runtimes::Status>> {
    async_runtime::spawn_blocking(move || {
        let root = process::runtime_dir(&larp_exe).ok();
        runtimes::list(root.as_deref())
    })
    .await
    .map_err(|error| error.to_string())
}

fn runtime_operation(
    state: &Launcher,
    exe: &Path,
    action: impl FnOnce(&Path) -> Result<()>,
) -> Result<Vec<runtimes::Status>> {
    let _operation = state
        .operations
        .try_lock()
        .map_err(|_| anyhow::anyhow!("An installation is already in progress"))?;
    ensure!(
        !state.runner.busy(),
        "Stop the current LARP operation before installing runtimes"
    );
    let root = process::runtime_dir(exe)?;
    action(&root)?;
    Ok(runtimes::list(Some(&root)))
}

#[tauri::command]
async fn install_runtimes(
    app: AppHandle,
    state: State<'_, Launcher>,
    larp_exe: PathBuf,
    id: Option<String>,
) -> Reply<Vec<runtimes::Status>> {
    let state = state.inner().clone();
    async_runtime::spawn_blocking(move || {
        reply(runtime_operation(&state, &larp_exe, |root| {
            runtimes::install(&app, root, id.as_deref())
        }))
    })
    .await
    .map_err(|error| error.to_string())?
}

#[tauri::command]
async fn import_runtime(
    app: AppHandle,
    state: State<'_, Launcher>,
    larp_exe: PathBuf,
    id: String,
    files: Vec<PathBuf>,
) -> Reply<Vec<runtimes::Status>> {
    let state = state.inner().clone();
    async_runtime::spawn_blocking(move || {
        reply(runtime_operation(&state, &larp_exe, |root| {
            runtimes::import(&app, root, &id, &files)
        }))
    })
    .await
    .map_err(|error| error.to_string())?
}

#[tauri::command]
async fn check_update() -> Reply<updater::UpdateInfo> {
    async_runtime::spawn_blocking(|| reply(updater::check()))
        .await
        .map_err(|error| error.to_string())?
}

#[tauri::command]
async fn install_update(
    app: AppHandle,
    state: State<'_, Launcher>,
    larp_exe: PathBuf,
) -> Reply<updater::UpdateInfo> {
    let state = state.inner().clone();
    async_runtime::spawn_blocking(move || {
        reply((|| {
            let _operation = state
                .operations
                .try_lock()
                .map_err(|_| anyhow::anyhow!("Another installation or update is already in progress"))?;
            ensure!(
                !state.runner.busy(),
                "Stop VODKA before installing an update"
            );
            updater::install_and_restart(&app, &state.base, &larp_exe)
        })())
    })
    .await
    .map_err(|error| error.to_string())?
}

/// Community links the launcher may open. Only these fixed URLs are accepted.
const COMMUNITY_LINKS: &[(&str, &str)] = &[
    ("larpcity-releases", "https://github.com/larpcity/larp/releases"),
    ("nvidia-driver", "https://www.nvidia.com/en-us/geforce/drivers/"),
    ("amd-driver", "https://www.amd.com/en/support/download/drivers.html"),
];

/// The folder `vodka.exe` runs from (its runtimes, the MFG ini), or the
/// launcher's own folder when vodka.exe is not chosen yet.
fn runtime_root(state: &Launcher, config: &Config) -> PathBuf {
    process::runtime_dir(&config.paths.larp_exe).unwrap_or_else(|_| state.base.clone())
}

#[tauri::command]
async fn pc_checks(state: State<'_, Launcher>, config: Config, console: String, texture: String) -> Reply<Vec<pcsetup::Check>> {
    let root = runtime_root(&state, &config);
    let base = state.base.clone();
    async_runtime::spawn_blocking(move || pcsetup::run_checks(&config, &root, &base, &console, &texture))
        .await
        .map_err(|error| error.to_string())
}

#[tauri::command]
async fn pc_fix(state: State<'_, Launcher>, config: Config, id: String) -> Reply<String> {
    let root = runtime_root(&state, &config);
    let base = state.base.clone();
    let result = async_runtime::spawn_blocking(move || pcsetup::apply(&id, &config, &root, &base))
        .await
        .map_err(|error| error.to_string())?;
    reply(result)
}

#[tauri::command]
fn find_saves(data_dir: PathBuf, extra: Option<PathBuf>) -> Vec<pcsetup::SaveSource> {
    pcsetup::find_saves(&data_dir, extra.as_deref())
}

#[tauri::command]
fn import_saves(state: State<'_, Launcher>, source: PathBuf, data_dir: PathBuf) -> Reply<String> {
    let _settings = state.settings_io.lock().unwrap();
    reply(pcsetup::import_saves(&source, &data_dir))
}

#[tauri::command]
fn open_link(name: String) -> Reply<()> {
    reply((|| {
        let url = COMMUNITY_LINKS
            .iter()
            .find(|(key, _)| *key == name)
            .map(|(_, url)| *url)
            .context("Unknown link")?;
        let explorer = std::env::var_os("WINDIR")
            .map(PathBuf::from)
            .context("The Windows folder could not be located")?
            .join("explorer.exe");
        process::command(explorer)
            .arg(url)
            .spawn()
            .context("Opening the link in your browser")?;
        Ok(())
    })())
}

#[tauri::command]
fn open_logs(state: State<'_, Launcher>) -> Reply<()> {
    reply((|| {
        let logs = state.base.join("logs");
        fs::create_dir_all(&logs).context("Creating the logs folder")?;
        open_in_explorer(&logs)
    })())
}

fn open_in_explorer(dir: &Path) -> Result<()> {
    let explorer = std::env::var_os("WINDIR")
        .map(PathBuf::from)
        .context("The Windows folder could not be located")?
        .join("explorer.exe");
    process::command(explorer)
        .arg(dir)
        .spawn()
        .with_context(|| format!("Opening {}", dir.display()))?;
    Ok(())
}

#[tauri::command]
fn list_mods(state: State<'_, Launcher>, config: Config) -> Reply<mods::ModsPayload> {
    let root = runtime_root(&state, &config);
    Ok(mods::list(&root, &config.mods))
}

#[tauri::command]
fn add_mods(
    state: State<'_, Launcher>,
    config: Config,
    files: Vec<PathBuf>,
) -> Reply<mods::ModsPayload> {
    let _lock = state.settings_io.lock().unwrap();
    let root = runtime_root(&state, &config);
    reply((|| {
        mods::add_mods(&root, &files)?;
        Ok(mods::list(&root, &config.mods))
    })())
}

#[tauri::command]
fn toggle_mod(
    state: State<'_, Launcher>,
    config: Config,
    file_name: String,
    enabled: bool,
) -> Reply<mods::ModsPayload> {
    let _lock = state.settings_io.lock().unwrap();
    let root = runtime_root(&state, &config);
    reply((|| {
        mods::toggle_mod(&root, &file_name, enabled)?;
        Ok(mods::list(&root, &config.mods))
    })())
}

#[tauri::command]
fn remove_mod(
    state: State<'_, Launcher>,
    config: Config,
    file_name: String,
) -> Reply<mods::ModsPayload> {
    let _lock = state.settings_io.lock().unwrap();
    let root = runtime_root(&state, &config);
    reply((|| {
        mods::remove_mod(&root, &file_name)?;
        Ok(mods::list(&root, &config.mods))
    })())
}

#[tauri::command]
fn validate_script_hook(path: PathBuf) -> Reply<PathBuf> {
    reply(mods::validate_script_hook(&path))
}

#[tauri::command]
fn open_mods_folder(state: State<'_, Launcher>, config: Config) -> Reply<()> {
    reply((|| {
        let root = runtime_root(&state, &config);
        let dir = mods::mods_dir(&root);
        fs::create_dir_all(&dir).context("Creating the mods folder")?;
        open_in_explorer(&dir)
    })())
}

#[tauri::command]
fn open_folder(path: PathBuf) -> Reply<()> {
    reply((|| {
        ensure!(path.is_dir(), "Folder does not exist: {}", path.display());
        open_in_explorer(&path)
    })())
}

#[tauri::command]
async fn zip_logs(state: State<'_, Launcher>, config: Config) -> Reply<String> {
    let root = runtime_root(&state, &config);
    let base = state.base.clone();
    let result = async_runtime::spawn_blocking(move || report::zip_logs(&base, &root, &config))
        .await
        .map_err(|error| error.to_string())?;
    reply(result.map(|path| path.display().to_string()))
}

/// The build's identity (`build.rs`), kept in the executable as
/// `VODKA-BUILD-ID:<id>;` for scripts/build-release.ps1 to check.
#[used]
static BUILD_ID: &str = concat!("VODKA-BUILD-ID:", env!("VODKA_BUILD_ID"), ";");

fn main() {
    std::hint::black_box(BUILD_ID);
    tauri::Builder::default()
        .plugin(tauri_plugin_dialog::init())
        .setup(|app| {
            updater::cleanup_old_launcher();
            let user_data = Path::new("F:/UserData");
            let portable = std::env::current_exe()
                .ok()
                .and_then(|exe| exe.parent().map(Path::to_owned))
                .filter(|dir| dir.join("launcher-config.json").is_file());
            let base = if let Some(dir) = portable {
                dir
            } else if user_data.is_dir() {
                user_data.join("vodka-rdna-launcher")
            } else {
                app.path().app_config_dir()?
            };
            let webview_data = base.join("webview");
            fs::create_dir_all(&webview_data)?;
            let cache_dir = Config::load(&base)
                .ok()
                .map(|cfg| cfg.paths.cache_dir)
                .filter(|dir| !dir.as_os_str().is_empty())
                .unwrap_or_else(|| base.join("cache"));
            process::check_version_change(&base, &cache_dir, updater::CURRENT_VERSION);
            app.manage(Launcher {
                base,
                operations: Arc::default(),
                settings_io: Arc::default(),
                runner: process::Runner::default(),
            });
            let window = &app.config().app.windows[0];
            tauri::WebviewWindowBuilder::from_config(app, window)?
                .data_directory(webview_data)
                .build()?;
            Ok(())
        })
        .on_window_event(|window, event| {
            if matches!(event, WindowEvent::CloseRequested { .. }) {
                let _ = window.state::<Launcher>().runner.stop();
            }
        })
        .invoke_handler(tauri::generate_handler![
            bootstrap,
            apply_graphics_preset,
            hardware_info,
            check_path,
            save_config,
            load_settings,
            save_settings,
            load_bindings,
            save_bindings,
            reset_bindings,
            start_process,
            stop_process,
            runtime_status,
            install_runtimes,
            import_runtime,
            check_update,
            install_update,
            open_logs,
            zip_logs,
            open_link,
            pc_checks,
            pc_fix,
            find_saves,
            import_saves,
            list_mods,
            add_mods,
            toggle_mod,
            remove_mod,
            validate_script_hook,
            open_mods_folder,
            open_folder,
        ])
        .run(tauri::generate_context!())
        .expect("LARP Launcher failed to start");
}
