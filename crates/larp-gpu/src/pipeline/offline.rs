//! Offline replay uses gameplay's shader objects, root signatures and blob names,
//! but neither starts gameplay workers nor retains compiled PSOs in RAM.

use std::collections::{HashMap, HashSet};
use std::path::Path;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use anyhow::{Context, Result, ensure};

use super::{Shader, blobs, created, host::HostPipeline, make};

/// Validate before creating a host device or translating any shaders.
pub fn check_recorded_list(dir: &Path) -> Result<bool> {
    created::offline_list_available(dir)
}

fn runtime_process(other: &str, current: &str) -> bool {
    [current, "larp.exe", "vodka.exe", "vodka-znver5.exe"]
        .iter()
        .any(|name| other.eq_ignore_ascii_case(name))
}

/// Hold while preparing: newer runtimes cannot append records underneath the
/// container store, even if launched after the initial process check.
pub fn offline_cache_lease(root: &Path) -> Result<std::fs::File> {
    ensure_offline()?;
    check_cache_available(root)?;
    let dir = root.join("pipelines");
    larp_core::ensure_outside_repo(&dir)?;
    std::fs::create_dir_all(&dir)?;
    created::lock_creations(&dir).context("another process owns the pipeline creation records")
}

/// Reject another runtime/preparation before opening or modifying any cache.
/// The runtime may use loose files, so testing only the pack lock is not enough.
pub fn ensure_offline() -> Result<()> {
    use windows_sys::Win32::Foundation::{CloseHandle, ERROR_NO_MORE_FILES, INVALID_HANDLE_VALUE};
    use windows_sys::Win32::System::Diagnostics::ToolHelp::{
        CreateToolhelp32Snapshot, PROCESSENTRY32W, Process32FirstW, Process32NextW,
        TH32CS_SNAPPROCESS,
    };
    let exe = std::env::current_exe()?;
    let name = exe
        .file_name()
        .context("preparation executable has no name")?
        .to_string_lossy();
    // SAFETY: the snapshot is closed on every return; the entry has its required size.
    unsafe {
        let snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        ensure!(
            snapshot != INVALID_HANDLE_VALUE,
            "cannot inspect running processes: {}",
            std::io::Error::last_os_error()
        );
        let result = (|| {
            let mut entry: PROCESSENTRY32W = std::mem::zeroed();
            entry.dwSize = std::mem::size_of_val(&entry) as u32;
            let mut more = Process32FirstW(snapshot, &mut entry);
            while more != 0 {
                let end = entry
                    .szExeFile
                    .iter()
                    .position(|&c| c == 0)
                    .unwrap_or(entry.szExeFile.len());
                let other = String::from_utf16_lossy(&entry.szExeFile[..end]);
                ensure!(
                    entry.th32ProcessID == std::process::id() || !runtime_process(&other, &name),
                    "offline preparation refused while {other} (PID {}) is running; close the game and other preparation processes",
                    entry.th32ProcessID
                );
                more = Process32NextW(snapshot, &mut entry);
            }
            let error = std::io::Error::last_os_error();
            ensure!(
                error.raw_os_error() == Some(ERROR_NO_MORE_FILES as i32),
                "cannot inspect running processes: {error}"
            );
            Ok(())
        })();
        CloseHandle(snapshot);
        result
    }
}

/// Checks existing pack locks without creating caches or lock files.
pub fn check_cache_available(root: &Path) -> Result<()> {
    use std::os::windows::fs::OpenOptionsExt;
    let mut locks = vec![root.join("shaders").join("shaders.lock")];
    match std::fs::read_dir(root.join("pipelines")) {
        Ok(dirs) => {
            for dir in dirs {
                let dir = dir?;
                if dir.file_name().to_string_lossy().starts_with("blobs")
                    && dir.file_type()?.is_dir()
                {
                    locks.push(dir.path().join("blobs.lock"));
                }
            }
        }
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
        Err(e) => return Err(e).context("checking pipeline cache ownership"),
    }
    for path in locks {
        match std::fs::OpenOptions::new()
            .write(true)
            .share_mode(0)
            .open(&path)
        {
            Ok(_) => {}
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {}
            Err(e) => {
                return Err(e).with_context(|| {
                    format!("cache is in use or inaccessible: {}", path.display())
                });
            }
        }
    }
    Ok(())
}

/// Shader-only work in a different cache need not reject an unrelated game.
pub fn check_shader_cache_available(root: &Path) -> Result<()> {
    use std::os::windows::fs::OpenOptionsExt;
    let path = root.join("shaders").join("shaders.lock");
    match std::fs::OpenOptions::new()
        .write(true)
        .share_mode(0)
        .open(&path)
    {
        Ok(_) => Ok(()),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
        Err(e) => Err(e).context("shader cache is owned by another process or inaccessible"),
    }
}

#[derive(Default, Debug, PartialEq, Eq)]
pub struct ReplayReport {
    pub attempted: usize,
    pub reusable: usize,
    pub amd_skipped: usize,
    pub sampler_skipped: usize,
    pub missing_containers: usize,
    /// Recorded pipelines the host refused to make; gameplay tolerates these.
    pub failed: usize,
}

impl ReplayReport {
    pub fn unavailable(&self) -> Option<&'static str> {
        if self.missing_containers > 0 {
            Some("missing-containers")
        } else if self.sampler_skipped > 0 {
            Some("process-specific-samplers")
        } else if self.failed > 0 {
            Some("failed-pipelines")
        } else if self.reusable == 0 {
            Some("no-eligible-pipelines")
        } else {
            None
        }
    }
}

fn replay_attempt<T>(excluded: bool, make: impl FnOnce() -> Result<T>) -> Result<Option<T>> {
    if excluded { Ok(None) } else { make().map(Some) }
}

fn selected_jobs(lazy: bool, compute: bool, keep_base: bool, quad: bool) -> (bool, bool) {
    (
        make::preload_for_offline(lazy, compute, keep_base),
        !compute && quad,
    )
}

#[derive(Default)]
struct ProgressGate {
    last: Duration,
}

impl ProgressGate {
    fn ready(&mut self, elapsed: Duration, completed: usize, total: usize) -> bool {
        if completed < total && elapsed.saturating_sub(self.last) >= Duration::from_millis(250) {
            self.last = elapsed;
            true
        } else {
            false
        }
    }
}

/// One shared queue for a bounded shader/preparation worker pool. Shader warming
/// and replay share `Shader`'s OnceLock, so a recorded shader is translated once.
pub struct OfflineReplay {
    jobs: Vec<(Arc<make::Pending>, bool)>,
    shaders: HashMap<String, Arc<Shader>>,
    next: AtomicUsize,
    completed: AtomicUsize,
    report: Mutex<ReplayReport>,
    began: Instant,
    gate: Mutex<ProgressGate>,
    errors: Mutex<Vec<String>>,
    names: Mutex<HashSet<String>>,
    progress: fn(usize, usize),
}

impl OfflineReplay {
    pub fn open(progress: fn(usize, usize)) -> Result<Self> {
        ensure!(
            crate::host::host().is_some(),
            "offline replay requires the gameplay D3D12 device"
        );
        blobs::offline_ready()?;
        super::manifest::load();
        let dir = blobs::dir().context("pipeline cache is not configured")?;
        Self::from_disk(dir, make::lazy_pipelines(), progress)
    }

    fn from_disk(dir: &Path, lazy: bool, progress: fn(usize, usize)) -> Result<Self> {
        let list = created::offline_list(dir)?;
        let mut containers = created::offline_containers(dir)?;
        let quads = created::offline_keys(dir, true)?;
        let drawn = created::offline_keys(dir, false)?;
        let targets: HashSet<_> = list
            .iter()
            .filter(|l| quads.contains(&l.key()))
            .filter_map(|l| Some(l.graphics()?.target_set()))
            .collect();
        let mut jobs = Vec::new();
        let mut shaders = HashMap::new();
        let mut keys = HashSet::new();
        let mut missing = HashSet::new();
        for listed in list {
            let mut stages = Vec::new();
            let mut absent = Vec::new();
            for (stage, hash) in &listed.shaders {
                if let Some(container) = containers.get_mut(hash) {
                    stages.push(container.resolve(stage));
                } else {
                    absent.push(hash.clone());
                }
            }
            // Missing stages also hide culling-critical startup metadata. Keep
            // the replay partial rather than assuming this pipeline is unused.
            if !absent.is_empty() {
                missing.extend(absent);
                continue;
            }
            let graphics = listed.graphics();
            let key = listed.key();
            let compute = matches!(listed.shaders.as_slice(), [(stage, _)] if *stage == "compute");
            let keep_base = drawn.contains(&key)
                || stages
                    .iter()
                    .any(|s| s.cull || crate::draw::BAKE_PIXEL_SHADERS.contains(&s.hash.as_str()));
            let quad = if lazy {
                quads.contains(&key)
            } else {
                graphics
                    .as_ref()
                    .is_some_and(|g| targets.contains(&g.target_set()))
            };
            let (base, quad) = selected_jobs(lazy, compute, keep_base, quad);
            if !base && !quad {
                continue;
            }
            for shader in &stages {
                shaders.insert(shader.hash.clone(), shader.clone());
            }
            let pending = Arc::new(make::Pending::new(stages, graphics));
            if keys.insert(pending.key().to_owned()) {
                if base {
                    jobs.push((pending.clone(), false));
                }
                if quad {
                    jobs.push((pending, true));
                }
            }
        }
        progress(0, jobs.len());
        Ok(Self {
            jobs,
            shaders,
            next: AtomicUsize::new(0),
            completed: AtomicUsize::new(0),
            report: Mutex::new(ReplayReport {
                missing_containers: missing.len(),
                ..ReplayReport::default()
            }),
            began: Instant::now(),
            gate: Mutex::new(ProgressGate::default()),
            errors: Mutex::new(Vec::new()),
            names: Mutex::new(HashSet::new()),
            progress,
        })
    }

    /// `Some` for a listed shader: use the same translation/replacement as replay.
    pub fn warm_container(&self, bytes: &[u8]) -> Option<bool> {
        let hash = blake3::hash(bytes).to_hex()[..16].to_owned();
        self.shaders.get(&hash).map(|s| s.translated().is_some())
    }

    /// Makes at most one pipeline on the caller's worker, releasing the PSO
    /// immediately. Compute follows gameplay's compute path, not a graphics stub.
    pub fn run_one(&self) -> bool {
        let Some((pending, quad)) = self.jobs.get(self.next.fetch_add(1, Ordering::Relaxed)) else {
            return false;
        };
        let result = replay_attempt(make::crashes_amd(&pending.shaders), || {
            blobs::offline_call(|| {
                let made = HostPipeline::new(&pending.shaders, pending.graphics.as_deref(), *quad);
                ensure!(
                    made.is_some(),
                    "gameplay pipeline construction failed (unsupported stage, translation, root signature or driver refusal; see log)"
                );
                blobs::take_last_name().context("pipeline construction did not produce a cache key")
            })
        });
        match result {
            Ok(Some(name)) => {
                let key = if *quad {
                    make::Pending::quad_of(pending).key().to_owned()
                } else {
                    pending.key().to_owned()
                };
                let run_own = super::samplers::take_run_own();
                super::manifest::note(&key, Some(name.clone()), run_own);
                if run_own {
                    self.report
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .sampler_skipped += 1;
                } else {
                    self.report
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .reusable += 1;
                    self.names
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .insert(name);
                }
            }
            Ok(None) => {
                self.report
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .amd_skipped += 1;
            }
            Err(e) => {
                self.errors
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .push(format!("{} quad={quad}: {e:#}", pending.key()));
            }
        }
        for shader in &pending.shaders {
            shader.shed_dxil_if_safe(false);
            shader.shed_dxil_if_safe(true);
        }
        self.completed.fetch_add(1, Ordering::Relaxed);
        if let Ok(mut gate) = self.gate.try_lock() {
            let completed = self.completed.load(Ordering::Relaxed);
            if gate.ready(self.began.elapsed(), completed, self.jobs.len()) {
                (self.progress)(completed, self.jobs.len());
            }
        }
        true
    }

    /// Flushes and reads back every reusable blob. Exclusions are returned
    /// separately; callers must check `unavailable` before claiming completion.
    pub fn finish(&self) -> Result<ReplayReport> {
        let names = self.names.lock().unwrap_or_else(|e| e.into_inner());
        blobs::offline_finish(names.iter().map(String::as_str))?;
        let completed = self.completed.load(Ordering::Relaxed);
        ensure!(
            completed == self.jobs.len(),
            "offline replay did not drain its queue"
        );
        (self.progress)(completed, self.jobs.len());
        let errors = self.errors.lock().unwrap_or_else(|e| e.into_inner());
        // One refused pipeline among thousands is not fatal: gameplay makes it
        // itself. Report it as partial so Play is never blocked by it.
        if let Some(first) = errors.first() {
            eprintln!(
                "{} of {} recorded pipeline attempts failed; first: {first}",
                errors.len(),
                self.jobs.len()
            );
        }
        self.report.lock().unwrap_or_else(|e| e.into_inner()).failed = errors.len();
        if let Some(result) = super::manifest::flush() {
            result.context("persisting offline pipeline manifest")?;
        }
        let mut report = self.report.lock().unwrap_or_else(|e| e.into_inner());
        report.attempted = completed;
        Ok(std::mem::take(&mut *report))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    struct MixedList {
        dir: std::path::PathBuf,
        available: String,
    }

    impl MixedList {
        fn new() -> Self {
            static NEXT: AtomicUsize = AtomicUsize::new(0);
            let dir = std::path::PathBuf::from("target").join(format!(
                "offline-mixed-list-{}-{}",
                std::process::id(),
                NEXT.fetch_add(1, Ordering::Relaxed)
            ));
            std::fs::create_dir_all(&dir).unwrap();
            let available_bytes = b"synthetic available container for CPU discovery";
            let available = blake3::hash(available_bytes).to_hex()[..16].to_owned();
            let absent = blake3::hash(b"absent container").to_hex()[..16].to_owned();
            let mut list = b"VICPSOS1".to_vec();
            for hash in [&available, &absent] {
                let mut body = vec![1u8, 5]; // One compute stage, no graphics state.
                body.extend_from_slice(&u64::from_str_radix(hash, 16).unwrap().to_le_bytes());
                body.push(0);
                list.extend_from_slice(&(body.len() as u32).to_le_bytes());
                list.extend_from_slice(&body);
            }
            std::fs::write(dir.join("created-pipelines.bin"), list).unwrap();
            created::store_containers(&dir, &[(available.clone(), available_bytes.to_vec())])
                .unwrap();
            Self { dir, available }
        }
    }

    impl Drop for MixedList {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.dir);
        }
    }

    #[test]
    fn offline_mixed_list_queues_available_entry_and_marks_replay_partial() {
        let fixture = MixedList::new();
        let replay = OfflineReplay::from_disk(&fixture.dir, true, |_, _| {}).unwrap();
        assert_eq!(replay.jobs.len(), 1);
        assert_eq!(replay.jobs[0].0.shaders[0].hash, fixture.available);
        assert_eq!(replay.shaders.len(), 1);
        let report = replay.report.lock().unwrap();
        assert_eq!(report.missing_containers, 1);
        assert_eq!(report.unavailable(), Some("missing-containers"));
        assert!(
            replay.errors.lock().unwrap().is_empty(),
            "missing data is not driver failure"
        );
    }

    #[test]
    fn offline_missing_all_containers_is_partial_but_corrupt_store_is_fatal() {
        let fixture = MixedList::new();
        let store = fixture.dir.join("created-shaders.bin");
        std::fs::remove_file(&store).unwrap();
        let replay = OfflineReplay::from_disk(&fixture.dir, false, |_, _| {}).unwrap();
        assert!(replay.jobs.is_empty());
        assert_eq!(replay.report.lock().unwrap().missing_containers, 2);
        std::fs::write(&store, b"corrupt store").unwrap();
        assert!(OfflineReplay::from_disk(&fixture.dir, false, |_, _| {}).is_err());
    }

    #[test]
    fn offline_excluded_shader_is_a_skip_without_driver_work() {
        let result = replay_attempt(true, || -> Result<()> { panic!("excluded driver compile") });
        assert_eq!(result.unwrap(), None);
        assert_eq!(replay_attempt(false, || Ok(7)).unwrap(), Some(7));
        assert!(replay_attempt::<()>(false, || anyhow::bail!("driver failure")).is_err());
    }

    #[test]
    fn offline_process_check_covers_both_distributed_binaries_only() {
        for name in ["vodka.exe", "VODKA-ZNVER5.EXE", "larp.exe", "renamed.exe"] {
            assert!(runtime_process(name, "renamed.exe"));
        }
        assert!(!runtime_process("other-game.exe", "vodka.exe"));
        assert!(!runtime_process("vodka-launcher.exe", "vodka.exe"));
    }

    #[test]
    fn offline_lazy_selection_keeps_startup_work_not_every_graphics_permutation() {
        assert_eq!(selected_jobs(true, true, false, false), (true, false));
        assert_eq!(selected_jobs(true, false, true, false), (true, false));
        assert_eq!(selected_jobs(true, false, false, false), (false, false));
        assert_eq!(selected_jobs(true, false, false, true), (false, true));
        assert_eq!(selected_jobs(false, false, false, true), (true, true));
    }

    #[test]
    fn offline_progress_is_throttled_and_terminal_count_waits_for_persistence() {
        let mut gate = ProgressGate::default();
        let mut emitted = Vec::new();
        for completed in 1..=1000 {
            if gate.ready(Duration::from_millis(completed as u64), completed, 1000) {
                emitted.push(completed);
            }
        }
        assert_eq!(emitted, [250, 500, 750]);
        assert!(!gate.ready(Duration::from_secs(2), 1000, 1000));
    }

    #[test]
    fn offline_process_specific_blobs_cannot_report_reusable_completion() {
        let partial = ReplayReport {
            attempted: 3,
            reusable: 1,
            sampler_skipped: 1,
            amd_skipped: 1,
            missing_containers: 0,
            failed: 0,
        };
        assert_eq!(partial.unavailable(), Some("process-specific-samplers"));
        let refused = ReplayReport { sampler_skipped: 0, failed: 1, ..partial };
        assert_eq!(refused.unavailable(), Some("failed-pipelines"));
        let eligible = ReplayReport {
            sampler_skipped: 0,
            ..partial
        };
        assert_eq!(
            eligible.unavailable(),
            None,
            "AMD exclusions are not failures"
        );
    }

    #[test]
    fn offline_cache_preflight_rejects_an_existing_shader_writer() {
        let root = std::path::PathBuf::from("target")
            .join(format!("offline-ownership-test-{}", std::process::id()));
        std::fs::create_dir_all(root.join("shaders")).unwrap();
        let owner = larp_pipeline::Pack::open(&root.join("shaders"), "shaders").unwrap();
        assert!(check_cache_available(&root).is_err());
        drop(owner);
        assert!(check_cache_available(&root).is_ok());
        std::fs::remove_dir_all(root).unwrap();
    }
}
