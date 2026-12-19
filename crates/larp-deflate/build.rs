//! Builds libdeflate's decompression (Eric Biggers, MIT; its COPYING beside its sources) from the source folder
//! `LARP_DEFLATE_SRC` names, by default `third-party/libdeflate-1.27` of this workspace: the DEFLATE
//! and zlib decompressors, Adler-32, its utilities and its processors' feature detection (x86 and ARM; the fast paths
//! are chosen at run time, so one binary suits every processor). No compression, no gzip, no CRC-32.

use std::path::PathBuf;

fn main() {
    let root = std::env::var_os("LARP_DEFLATE_SRC").map(PathBuf::from).unwrap_or_else(|| {
        // Read when the script runs, not with env!(): see apps/larp/build.rs.
        let manifest = std::env::var_os("CARGO_MANIFEST_DIR").expect("cargo sets CARGO_MANIFEST_DIR");
        PathBuf::from(manifest).join("..").join("..").join("third-party").join("libdeflate-1.27")
    });
    println!("cargo:rerun-if-env-changed=LARP_DEFLATE_SRC");
    println!("cargo:rerun-if-changed={}", root.display());
    if !root.join("libdeflate.h").exists() {
        panic!("libdeflate: no sources at {} (set LARP_DEFLATE_SRC)", root.display());
    }
    let lib = root.join("lib");
    cc::Build::new()
        .include(&root)
        // (Its atomics, `stdatomic.h`, need C11: `/std:c11` under MSVC.)
        .std("c11")
        .files([
            lib.join("utils.c"),
            lib.join("x86").join("cpu_features.c"),
            lib.join("arm").join("cpu_features.c"),
            lib.join("deflate_decompress.c"),
            lib.join("zlib_decompress.c"),
            lib.join("adler32.c"),
        ])
        .warnings(false)
        .opt_level(2)
        .compile("larp_deflate");
}
