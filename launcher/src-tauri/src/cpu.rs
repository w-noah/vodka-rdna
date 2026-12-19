//! Which build of the game program to start: `vodka-znver5.exe`, compiled for
//! AMD Zen 5 (`-C target-cpu=znver5`: AVX-512 and the rest of that core), when
//! this CPU runs it and the file sits beside `vodka.exe`; otherwise the
//! general `vodka.exe` (`x86-64-v3`).
//!
//! The Zen 5 build uses instructions an older CPU does not have, so the choice
//! asks for every one of them, not only the family: an Intel CPU or a Zen 4
//! never gets it, and neither does a Zen 5 whose AVX-512 state Windows leaves
//! off. Its pipeline cache is its own (blobs are named by the program's
//! hash), so preparing and playing go through the same choice.
//!
//! It is started only when it is the same release as `vodka.exe` (the build
//! ID `scripts/build-release.ps1` puts in both): a newer `vodka.exe` copied in
//! by hand is never passed over for an older Zen 5 build left beside it.

use std::path::{Path, PathBuf};

/// The general build's file name, as shipped.
pub const GENERAL: &str = "vodka.exe";
/// The Zen 5 build's file name, beside the general one.
pub const ZEN5: &str = "vodka-znver5.exe";

/// The program to start for the configured `vodka.exe`: its Zen 5 sibling when
/// `optimized` is on, this CPU runs it and the file is there with the same
/// release build ID, else `configured`. A configured path to some other file
/// name (a test build) is kept as it is.
pub fn game_exe(configured: &Path, optimized: bool) -> PathBuf {
    pick(configured, optimized, runs_zen5())
}

/// Why `game_exe` starts the general build although the setting is on and
/// this CPU runs the Zen 5 one (its file is missing, or it is another
/// release), for the session log; `None` when there is nothing to say (#232).
pub fn zen5_fallback(configured: &Path, optimized: bool) -> Option<String> {
    choose(configured, optimized, runs_zen5()).err()
}

fn pick(configured: &Path, optimized: bool, zen5: bool) -> PathBuf {
    choose(configured, optimized, zen5).unwrap_or_else(|_| configured.to_path_buf())
}

/// The program to start (`Ok`, the general build too when the Zen 5 one is
/// not asked for), or why the Zen 5 build was asked for and is not used.
fn choose(configured: &Path, optimized: bool, zen5: bool) -> Result<PathBuf, String> {
    if !optimized || !zen5 {
        return Ok(configured.to_path_buf());
    }
    let general = configured
        .file_name()
        .and_then(|n| n.to_str())
        .is_some_and(|n| n.eq_ignore_ascii_case(GENERAL));
    if !general {
        return Ok(configured.to_path_buf());
    }
    let sibling = configured.with_file_name(ZEN5);
    if !sibling.is_file() {
        return Err(format!(
            "Zen 5 build not used: {ZEN5} is not beside {GENERAL} ({}). Starting {GENERAL}; reinstall the release to get it, or turn off Zen 5 Optimized Build in Settings.",
            sibling.display()
        ));
    }
    let (ours, theirs) = (build_id(configured), build_id(&sibling));
    match (&ours, &theirs) {
        (Some(x), Some(y)) if x == y => Ok(sibling),
        _ => {
            let id = |id: &Option<String>| id.clone().unwrap_or_else(|| "none (a development build?)".into());
            Err(format!(
                "Zen 5 build not used: {ZEN5} is not the same release as {GENERAL} (build {} vs {}). Starting {GENERAL}; copy both from the same release, or turn off Zen 5 Optimized Build in Settings.",
                id(&theirs),
                id(&ours)
            ))
        }
    }
}

/// The one release build ID (`VODKA-BUILD-ID:<commit12>-<yyyyMMddHHmmss>;`)
/// in a program's bytes, as `scripts/build-release.ps1` checks it: `None`
/// without one, or with two different ones. Remembered per path while the
/// file's length and modification time stay the same: one Play asks several
/// times, and each read is a whole program of tens of MB.
pub fn build_id(path: &Path) -> Option<String> {
    use std::{collections::HashMap, sync::Mutex, time::SystemTime};
    type Seen = HashMap<PathBuf, (u64, SystemTime, Option<String>)>;
    static SEEN: Mutex<Option<Seen>> = Mutex::new(None);
    let meta = std::fs::metadata(path).ok()?;
    let stamp = (meta.len(), meta.modified().ok()?);
    if let Some((len, time, id)) = SEEN.lock().unwrap().as_ref().and_then(|seen| seen.get(path))
        && (*len, *time) == stamp
    {
        return id.clone();
    }
    let id = scan_build_id(&std::fs::read(path).ok()?);
    SEEN.lock().unwrap().get_or_insert_with(HashMap::new).insert(path.to_path_buf(), (stamp.0, stamp.1, id.clone()));
    id
}

fn scan_build_id(bytes: &[u8]) -> Option<String> {
    const TAG: &[u8] = b"VODKA-BUILD-ID:";
    const LEN: usize = 12 + 1 + 14;
    let mut found: Option<&[u8]> = None;
    let mut rest = bytes;
    while let Some(at) = rest.windows(TAG.len()).position(|w| w == TAG) {
        let tail = &rest[at + TAG.len()..];
        rest = tail;
        let Some(id) = tail.get(..LEN).filter(|_| tail.get(LEN) == Some(&b';')) else {
            continue;
        };
        let valid = id[..12].iter().all(|c| matches!(c, b'0'..=b'9' | b'a'..=b'f'))
            && id[12] == b'-'
            && id[13..].iter().all(u8::is_ascii_digit);
        if !valid {
            continue;
        }
        match found {
            Some(seen) if seen != id => return None,
            _ => found = Some(id),
        }
    }
    found.map(|id| String::from_utf8_lossy(id).into_owned())
}

/// Whether this CPU is an AMD Zen 5 (family 1Ah) or later with everything the
/// `znver5` build was compiled to use, and Windows has those enabled.
pub fn runs_zen5() -> bool {
    amd_family().is_some_and(|family| family >= 0x1A) && zen5_features()
}

/// The CPU family of an AMD processor (base plus extended), or `None` for
/// another vendor.
fn amd_family() -> Option<u32> {
    use std::arch::x86_64::__cpuid;
    // (CPUID leaves 0 and 1 exist on every x86-64 processor)
    let vendor = __cpuid(0);
    let name = [vendor.ebx, vendor.edx, vendor.ecx];
    let bytes: Vec<u8> = name.iter().flat_map(|r| r.to_le_bytes()).collect();
    if bytes != b"AuthenticAMD" {
        return None;
    }
    let eax = __cpuid(1).eax;
    let base = (eax >> 8) & 0xF;
    Some(if base == 0xF { base + ((eax >> 20) & 0xFF) } else { base })
}

/// The target features `-C target-cpu=znver5` turns on beyond `x86-64-v3`
/// (`rustc --print cfg`), each detected with the OS's saved-state support.
fn zen5_features() -> bool {
    use std::arch::is_x86_feature_detected as has;
    has!("avx512f")
        && has!("avx512bw")
        && has!("avx512cd")
        && has!("avx512dq")
        && has!("avx512vl")
        && has!("avx512bf16")
        && has!("avx512bitalg")
        && has!("avx512ifma")
        && has!("avx512vbmi")
        && has!("avx512vbmi2")
        && has!("avx512vnni")
        && has!("avx512vp2intersect")
        && has!("avx512vpopcntdq")
        && has!("avxvnni")
        && has!("gfni")
        && has!("vaes")
        && has!("vpclmulqdq")
        && has!("adx")
        && has!("aes")
        && has!("pclmulqdq")
        && has!("rdrand")
        && has!("rdseed")
        && has!("sha")
        && has!("sse4a")
        && has!("xsavec")
        && has!("xsaveopt")
        && has!("xsaves")
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A stand-in program carrying build ID `id` among other bytes.
    fn program(id: &str) -> Vec<u8> {
        format!("MZ...VODKA-BUILD-ID:;...VODKA-BUILD-ID:{id};...").into_bytes()
    }

    const RELEASE: &str = "efdfc36ffa71-20261216185600";
    const OLDER: &str = "706416a850fd-20261215213743";

    #[test]
    fn reads_the_one_release_build_id() {
        let dir = tempfile::tempdir().unwrap();
        let exe = dir.path().join(GENERAL);
        std::fs::write(&exe, program(RELEASE)).unwrap();
        assert_eq!(build_id(&exe).as_deref(), Some(RELEASE));
        std::fs::write(&exe, program("dev")).unwrap();
        assert_eq!(build_id(&exe), None, "a development build has none");
        let mut two = program(RELEASE);
        two.extend(program(OLDER));
        std::fs::write(&exe, two).unwrap();
        assert_eq!(build_id(&exe), None, "two different ids");
        assert_eq!(build_id(&dir.path().join("missing.exe")), None);
    }

    #[test]
    fn picks_the_zen5_sibling_only_when_all_hold() {
        let dir = tempfile::tempdir().unwrap();
        let general = dir.path().join(GENERAL);
        std::fs::write(&general, program(RELEASE)).unwrap();
        // No sibling yet: always the general build.
        assert_eq!(pick(&general, true, true), general);
        let zen5 = dir.path().join(ZEN5);
        std::fs::write(&zen5, program(OLDER)).unwrap();
        assert_eq!(pick(&general, true, true), general, "an older Zen 5 build beside a newer vodka.exe");
        std::fs::write(&zen5, program("dev")).unwrap();
        assert_eq!(pick(&general, true, true), general, "a development build");
        std::fs::write(&zen5, program(RELEASE)).unwrap();
        assert_eq!(pick(&general, true, true), zen5);
        assert_eq!(pick(&general, false, true), general, "turned off in Settings");
        assert_eq!(pick(&general, true, false), general, "a CPU without Zen 5's instructions");
        // A configured test build keeps its own name.
        let other = dir.path().join("vodka-test.exe");
        assert_eq!(pick(&other, true, true), other);
        // Case does not matter on Windows.
        let upper = dir.path().join("VODKA.EXE");
        assert_eq!(pick(&upper, true, true), dir.path().join(ZEN5));
    }

    #[test]
    fn says_why_the_zen5_build_is_passed_over() {
        let dir = tempfile::tempdir().unwrap();
        let general = dir.path().join(GENERAL);
        std::fs::write(&general, program(RELEASE)).unwrap();
        let missing = choose(&general, true, true).unwrap_err();
        assert!(missing.contains("is not beside"), "{missing}");
        let zen5 = dir.path().join(ZEN5);
        std::fs::write(&zen5, program(OLDER)).unwrap();
        let other = choose(&general, true, true).unwrap_err();
        assert!(other.contains(&format!("build {OLDER} vs {RELEASE}")), "{other}");
        std::fs::write(&zen5, program("dev")).unwrap();
        let dev = choose(&general, true, true).unwrap_err();
        assert!(dev.contains("none (a development build?)"), "{dev}");
        // Nothing to say when the Zen 5 build is used or was not asked for.
        std::fs::write(&zen5, program(RELEASE)).unwrap();
        assert_eq!(choose(&general, true, true), Ok(zen5));
        std::fs::remove_file(dir.path().join(ZEN5)).unwrap();
        assert_eq!(choose(&general, false, true), Ok(general.clone()));
        assert_eq!(choose(&general, true, false), Ok(general.clone()));
        let test_build = dir.path().join("vodka-test.exe");
        assert_eq!(choose(&test_build, true, true), Ok(test_build.clone()));
    }
}
