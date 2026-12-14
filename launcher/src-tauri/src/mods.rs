use std::{
    fs,
    path::{Component, Path, PathBuf},
};

use anyhow::{Context, Result, bail, ensure};
use serde::Serialize;

use crate::config::ModsConfig;

const DISABLED_SUFFIX: &str = ".disabled";

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ModEntry {
    pub file_name: String,
    pub name: String,
    pub ext: String,
    pub enabled: bool,
    pub size: u64,
    pub path: PathBuf,
    pub hosted_by_vicehook: bool,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ScriptHookEntry {
    pub name: String,
    pub path: PathBuf,
    pub folder: PathBuf,
    pub enabled: bool,
    pub exists: bool,
    pub size: u64,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ModsPayload {
    pub mods_dir: PathBuf,
    pub mods_enabled: bool,
    pub mods: Vec<ModEntry>,
    pub script_hooks: Vec<ScriptHookEntry>,
}

pub fn mods_dir(root: &Path) -> PathBuf {
    root.join("mods")
}

fn classify_mod_file_name(file_name: &str) -> Option<(String, &'static str, bool)> {
    let lower = file_name.to_ascii_lowercase();
    if let Some(stem) = lower.strip_suffix(DISABLED_SUFFIX) {
        let base_len = file_name.len() - DISABLED_SUFFIX.len();
        let active_name = file_name[..base_len].to_owned();
        if stem.ends_with(".dll") {
            return Some((active_name, "dll", false));
        }
        if stem.ends_with(".asi") {
            return Some((active_name, "asi", false));
        }
        return None;
    }
    if lower.ends_with(".dll") {
        return Some((file_name.to_owned(), "dll", true));
    }
    if lower.ends_with(".asi") {
        return Some((file_name.to_owned(), "asi", true));
    }
    None
}

fn validate_single_file_name(file_name: &str) -> Result<()> {
    ensure!(!file_name.is_empty(), "Mod file name cannot be empty");
    let path = Path::new(file_name);
    let mut comps = path.components();
    ensure!(
        matches!(comps.next(), Some(Component::Normal(_))) && comps.next().is_none(),
        "Invalid mod file name: {file_name}"
    );
    ensure!(
        classify_mod_file_name(file_name).is_some(),
        "Unsupported mod file: {file_name}"
    );
    Ok(())
}

pub fn list(root: &Path, config: &ModsConfig) -> ModsPayload {
    let dir = mods_dir(root);
    let mut mods = Vec::new();
    if let Ok(entries) = fs::read_dir(&dir) {
        for entry in entries.flatten() {
            let path = entry.path();
            if !path.is_file() {
                continue;
            }
            let Some(file_name) = path.file_name().and_then(|n| n.to_str()).map(str::to_owned)
            else {
                continue;
            };
            let Some((name, ext, enabled)) = classify_mod_file_name(&file_name) else {
                continue;
            };
            let size = entry.metadata().map(|m| m.len()).unwrap_or(0);
            mods.push(ModEntry {
                file_name,
                name,
                ext: ext.to_owned(),
                enabled,
                size,
                path,
                hosted_by_vicehook: false,
            });
        }
    }
    mods.sort_by(|a, b| {
        a.name
            .to_ascii_lowercase()
            .cmp(&b.name.to_ascii_lowercase())
            .then_with(|| a.file_name.cmp(&b.file_name))
    });
    let has_vicehook = mods
        .iter()
        .any(|m| m.enabled && m.name.eq_ignore_ascii_case("vicehook.dll"));
    if has_vicehook {
        for m in &mut mods {
            if m.enabled && m.ext == "asi" {
                m.hosted_by_vicehook = true;
            }
        }
    }

    let script_hooks = config
        .script_hooks
        .iter()
        .filter(|h| !h.path.as_os_str().is_empty())
        .map(|h| {
            let name = h
                .path
                .file_name()
                .and_then(|n| n.to_str())
                .unwrap_or("hook.dll")
                .to_owned();
            let folder = h.path.parent().map(Path::to_owned).unwrap_or_default();
            let meta = fs::metadata(&h.path).ok();
            let exists = meta.as_ref().is_some_and(|m| m.is_file());
            let size = meta.map(|m| m.len()).unwrap_or(0);
            ScriptHookEntry {
                name,
                path: h.path.clone(),
                folder,
                enabled: h.enabled,
                exists,
                size,
            }
        })
        .collect();

    ModsPayload {
        mods_dir: dir,
        mods_enabled: config.enabled,
        mods,
        script_hooks,
    }
}

pub fn add_mods(root: &Path, files: &[PathBuf]) -> Result<Vec<String>> {
    ensure!(!files.is_empty(), "Select at least one .dll or .asi file");
    let dir = mods_dir(root);
    fs::create_dir_all(&dir).with_context(|| format!("Creating {}", dir.display()))?;

    let mut added = Vec::new();
    for src in files {
        ensure!(src.is_file(), "File does not exist: {}", src.display());
        let ext_ok = src
            .extension()
            .and_then(|e| e.to_str())
            .is_some_and(|e| e.eq_ignore_ascii_case("dll") || e.eq_ignore_ascii_case("asi"));
        ensure!(
            ext_ok,
            "Only .dll and .asi files can be added to mods: {}",
            src.display()
        );
        let file_name = src
            .file_name()
            .and_then(|n| n.to_str())
            .context("Invalid file name")?
            .to_owned();
        let dest = dir.join(&file_name);
        let same_file = match (src.canonicalize(), dest.canonicalize()) {
            (Ok(a), Ok(b)) => a == b,
            _ => false,
        };
        if !same_file {
            fs::copy(src, &dest).with_context(|| {
                format!("Copying {} into {}", src.display(), dir.display())
            })?;
        }
        let disabled = dir.join(format!("{file_name}{DISABLED_SUFFIX}"));
        if disabled.is_file() {
            let _ = fs::remove_file(&disabled);
        }
        added.push(file_name);
    }
    Ok(added)
}

pub fn toggle_mod(root: &Path, file_name: &str, enabled: bool) -> Result<()> {
    validate_single_file_name(file_name)?;
    let (active_name, _, currently_enabled) =
        classify_mod_file_name(file_name).context("Unsupported mod file")?;
    if currently_enabled == enabled {
        return Ok(());
    }
    let dir = mods_dir(root);
    let src = dir.join(file_name);
    ensure!(src.is_file(), "Mod file not found: {}", src.display());
    let target_name = if enabled {
        active_name
    } else {
        format!("{active_name}{DISABLED_SUFFIX}")
    };
    let dest = dir.join(&target_name);
    if dest.exists() {
        bail!("Cannot toggle mod because {} already exists", target_name);
    }
    fs::rename(&src, &dest)
        .with_context(|| format!("Renaming {} to {}", src.display(), dest.display()))?;
    Ok(())
}

pub fn remove_mod(root: &Path, file_name: &str) -> Result<()> {
    validate_single_file_name(file_name)?;
    let path = mods_dir(root).join(file_name);
    ensure!(path.is_file(), "Mod file not found: {}", path.display());
    fs::remove_file(&path).with_context(|| format!("Removing {}", path.display()))?;
    Ok(())
}

pub fn validate_script_hook(path: &Path) -> Result<PathBuf> {
    ensure!(path.is_absolute(), "Choose an absolute path");
    ensure!(
        path.is_file()
            && path
                .extension()
                .and_then(|e| e.to_str())
                .is_some_and(|e| e.eq_ignore_ascii_case("dll")),
        "Select an existing .dll script hook"
    );
    Ok(path.to_owned())
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::config::ScriptHook;

    #[test]
    fn add_toggle_list_and_remove_mods() {
        let root = tempfile::tempdir().unwrap();
        let src_dir = tempfile::tempdir().unwrap();
        let dll = src_dir.path().join("ViceHook.dll");
        let asi = src_dir.path().join("trainer.asi");
        fs::write(&dll, b"hook").unwrap();
        fs::write(&asi, b"asi").unwrap();

        let added = add_mods(root.path(), &[dll, asi]).unwrap();
        assert_eq!(added, vec!["ViceHook.dll", "trainer.asi"]);

        let cfg = ModsConfig::default();
        let payload = list(root.path(), &cfg);
        assert_eq!(payload.mods.len(), 2);
        let trainer = payload.mods.iter().find(|m| m.name == "trainer.asi").unwrap();
        assert!(trainer.enabled);
        assert!(trainer.hosted_by_vicehook);

        toggle_mod(root.path(), "trainer.asi", false).unwrap();
        let payload = list(root.path(), &cfg);
        let trainer = payload.mods.iter().find(|m| m.name == "trainer.asi").unwrap();
        assert!(!trainer.enabled);
        assert_eq!(trainer.file_name, "trainer.asi.disabled");
        assert!(!trainer.hosted_by_vicehook);

        toggle_mod(root.path(), "trainer.asi.disabled", true).unwrap();
        let payload = list(root.path(), &cfg);
        assert!(payload.mods.iter().find(|m| m.name == "trainer.asi").unwrap().enabled);

        remove_mod(root.path(), "trainer.asi").unwrap();
        assert_eq!(list(root.path(), &cfg).mods.len(), 1);
        assert!(remove_mod(root.path(), "../escape.dll").is_err());
    }

    #[test]
    fn lists_script_hooks_with_existence_and_size() {
        let root = tempfile::tempdir().unwrap();
        let hook_dir = tempfile::tempdir().unwrap();
        let hook = hook_dir.path().join("ScriptHook.dll");
        fs::write(&hook, b"123456").unwrap();

        let cfg = ModsConfig {
            enabled: true,
            script_hooks: vec![
                ScriptHook { path: hook.clone(), enabled: true },
                ScriptHook { path: hook_dir.path().join("Missing.dll"), enabled: false },
            ],
        };
        let payload = list(root.path(), &cfg);
        assert_eq!(payload.script_hooks.len(), 2);
        assert!(payload.script_hooks[0].exists);
        assert_eq!(payload.script_hooks[0].size, 6);
        assert!(!payload.script_hooks[1].exists);
    }
}
