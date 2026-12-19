//! Builds libopus (the reference library of Xiph.Org, BSD-3-Clause; its COPYING beside its sources) from the source
//! folder `LARP_OPUS_SRC` names, by default `third-party/opus-1.5.2` of this workspace (the sources this build
//! compiles, their headers and their licence, as Xiph.Org released them). The float build, as its own CMake makes it, without its DNN parts (no deep PLC, no DRED,
//! no OSCE): the CELT, SILK and Opus sources its `*_sources.mk` name, the x86 fast paths with run-time detection
//! (`OPUS_HAVE_RTCD`, `CPU_INFO_BY_C`): SSE and SSE2 presumed on x86-64 as its CMake does, SSE4.1 and AVX2 asked of
//! the processor at the decoder's making, the AVX2 files compiled with their own flags (MSVC `/arch:AVX2`, else
//! `-mavx2 -mfma -mavx`), so one binary suits every x86-64 processor. Other targets: the plain C build.

use std::path::{Path, PathBuf};

/// A make line's continuation mark.
const BACKSLASH: char = 92 as char;

/// The source names a `*_sources.mk` lists under `var` (`VAR = \ a.c \ b.c`).
fn listed(root: &Path, mk: &str, var: &str) -> Vec<PathBuf> {
    let text = std::fs::read_to_string(root.join(mk)).unwrap_or_else(|e| panic!("libopus: {mk}: {e}"));
    let mut out = Vec::new();
    let mut inside = false;
    for line in text.lines() {
        let line = line.trim();
        if !inside {
            if let Some(rest) = line.strip_prefix(var) {
                let rest = rest.trim_start();
                if let Some(rest) = rest.strip_prefix('=') {
                    inside = true;
                    for word in rest.split_whitespace().filter(|w| *w != "\\") {
                        out.push(root.join(word));
                    }
                    if !line.ends_with(BACKSLASH) {
                        inside = false;
                    }
                }
            }
            continue;
        }
        for word in line.split_whitespace().filter(|w| *w != "\\") {
            out.push(root.join(word));
        }
        if !line.ends_with(BACKSLASH) {
            inside = false;
        }
    }
    out
}

fn main() {
    let root = std::env::var_os("LARP_OPUS_SRC").map(PathBuf::from).unwrap_or_else(|| {
        // Read when the script runs, not with env!(): see apps/larp/build.rs.
        let manifest = std::env::var_os("CARGO_MANIFEST_DIR").expect("cargo sets CARGO_MANIFEST_DIR");
        PathBuf::from(manifest).join("..").join("..").join("third-party").join("opus-1.5.2")
    });
    println!("cargo:rerun-if-env-changed=LARP_OPUS_SRC");
    println!("cargo:rerun-if-changed={}", root.display());
    if !root.join("include").join("opus.h").exists() {
        panic!("libopus: no sources at {} (set LARP_OPUS_SRC)", root.display());
    }
    let arch = std::env::var("CARGO_CFG_TARGET_ARCH").unwrap_or_default();
    let msvc = std::env::var("CARGO_CFG_TARGET_ENV").as_deref() == Ok("msvc");
    let x86 = arch == "x86_64";

    let mut common: Vec<PathBuf> = Vec::new();
    common.extend(listed(&root, "celt_sources.mk", "CELT_SOURCES"));
    common.extend(listed(&root, "silk_sources.mk", "SILK_SOURCES"));
    common.extend(listed(&root, "silk_sources.mk", "SILK_SOURCES_FLOAT"));
    common.extend(listed(&root, "opus_sources.mk", "OPUS_SOURCES"));
    common.extend(listed(&root, "opus_sources.mk", "OPUS_SOURCES_FLOAT"));
    let mut avx2: Vec<PathBuf> = Vec::new();
    let mut sse41: Vec<PathBuf> = Vec::new();
    if x86 {
        common.extend(listed(&root, "celt_sources.mk", "CELT_SOURCES_X86_RTCD"));
        common.extend(listed(&root, "celt_sources.mk", "CELT_SOURCES_SSE"));
        common.extend(listed(&root, "celt_sources.mk", "CELT_SOURCES_SSE2"));
        common.extend(listed(&root, "silk_sources.mk", "SILK_SOURCES_X86_RTCD"));
        sse41.extend(listed(&root, "celt_sources.mk", "CELT_SOURCES_SSE4_1"));
        sse41.extend(listed(&root, "silk_sources.mk", "SILK_SOURCES_SSE4_1"));
        avx2.extend(listed(&root, "celt_sources.mk", "CELT_SOURCES_AVX2"));
        avx2.extend(listed(&root, "silk_sources.mk", "SILK_SOURCES_AVX2"));
        avx2.extend(listed(&root, "silk_sources.mk", "SILK_SOURCES_FLOAT_AVX2"));
    }
    let setup = |b: &mut cc::Build| {
        b.include(root.join("include"))
            .include(&root)
            .include(root.join("celt"))
            .include(root.join("silk"))
            .include(root.join("silk").join("float"))
            .include(root.join("src"))
            .define("OPUS_BUILD", None)
            .define("USE_ALLOCA", None)
            .define("HAVE_LRINTF", None)
            .define("HAVE_LRINT", None)
            .define("ENABLE_HARDENING", None)
            .warnings(false)
            .opt_level(2);
        if x86 {
            b.define("OPUS_HAVE_RTCD", None)
                .define("CPU_INFO_BY_C", None)
                .define("OPUS_X86_MAY_HAVE_SSE", None)
                .define("OPUS_X86_MAY_HAVE_SSE2", None)
                .define("OPUS_X86_PRESUME_SSE", None)
                .define("OPUS_X86_PRESUME_SSE2", None)
                .define("OPUS_X86_MAY_HAVE_SSE4_1", None)
                .define("OPUS_X86_MAY_HAVE_AVX2", None);
        }
    };
    // SSE4.1: MSVC compiles the intrinsics with no flag (they run only where the processor has them, by the run-time
    // check); other compilers need `-msse4.1`, on those files only.
    if !sse41.is_empty() {
        if msvc {
            common.extend(sse41);
        } else {
            let mut b = cc::Build::new();
            setup(&mut b);
            b.flag("-msse4.1").files(&sse41).compile("larp_opus_sse41");
        }
    }
    if !avx2.is_empty() {
        let mut b = cc::Build::new();
        setup(&mut b);
        if msvc {
            b.flag("/arch:AVX2");
        } else {
            b.flag("-mavx2").flag("-mfma").flag("-mavx");
        }
        b.files(&avx2).compile("larp_opus_avx2");
    }
    let mut b = cc::Build::new();
    setup(&mut b);
    b.files(&common).compile("larp_opus");
}
