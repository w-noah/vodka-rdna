//! Xbox Series shaders to host shaders.
//!
//! An Xbox Series shader is a standard DXBC container ([`dxbc`]). Its `DXIL`
//! part ([`dxil`]) may carry Xbox additions around the LLVM bitcode: an
//! `XDAT` table before it indexing blobs after it, among them `xbop`
//! (compiler options) and the zlib-compressed GFX10 code. The bitcode may use
//! console-only intrinsics, so the GFX10 code is translated in general.

pub mod bvh;
pub mod dxbc;
pub mod dxil;
pub mod emit;
pub mod gfx10;
pub mod io;
pub mod ir;
pub mod native;
pub mod resource;
pub mod spill;
pub mod structure;

pub use dxbc::{Container, FourCC, Part};
pub use dxil::{DxilProgram, ShaderKind, XboxExtras};
pub use native::{
    HwStage, NativeProgram, ResourceType, RootParam, RootType, UsedResource, native_programs,
};

#[derive(Debug, thiserror::Error, PartialEq, Eq)]
pub enum ShaderError {
    #[error("not a DXBC container")]
    NotDxbc,
    #[error("malformed shader: {0}")]
    Malformed(&'static str),
    #[error("GFX10 code at {offset:#x}: {reason}")]
    Isa { offset: usize, reason: &'static str },
    /// Valid code the translator cannot handle yet: an opcode name or a construct.
    #[error("GFX10 code at {offset:#x}: {what} is not supported")]
    Unsupported { offset: usize, what: &'static str },
}

/// Makes [`sources`] and [`SOURCE_PATHS`] from one list, so the test that every
/// translator file is keyed ([`key_tests`]) checks the list the key is made of.
macro_rules! keyed_sources {
    ($(#[$attr:meta])* $($path:literal),* $(,)?) => {
        /// The paths of [`sources`], relative to `src/`, in the same order.
        #[cfg_attr(not(test), allow(dead_code))]
        const SOURCE_PATHS: &[&str] = &[$($path),*];

        $(#[$attr])*
        pub fn sources() -> &'static [&'static str] {
            &[$(include_str!($path)),*]
        }
    };
}

keyed_sources![
    /// The translator's own sources, by which translations kept on disk tell
    /// whether this translator made them (`larp-gpu` `shader_cache`): a
    /// rebuild that changed no file here keeps them (the fork larp-amd,
    /// 4436f8f1). Every source file of the crate but the data files of the
    /// rules by hash (`emit/by_hash/*.rs` and `emit/sites/table.rs`, the
    /// tables read by the code of `emit::by_hash` and `emit::sites`): each
    /// translation is kept by what of them applies to its program instead
    /// ([`emit::rules_for`]).
    "bvh.rs",
    "dxbc.rs",
    "dxil.rs",
    "emit/alike.rs",
    "emit/bitcode.rs",
    "emit/bitcode/opt.rs",
    "emit/bitcode/pairs.rs",
    "emit/bitcode/tails.rs",
    "emit/by_hash.rs",
    "emit/container.rs",
    "emit/counted.rs",
    "emit/f16native.rs",
    "emit/halves.rs",
    "emit/host.rs",
    "emit/interphigh.rs",
    "emit/intersect.rs",
    "emit/lower.rs",
    "emit/made.rs",
    "emit/meshcounts.rs",
    "emit/meshexact.rs",
    "emit/mod.rs",
    "emit/own_bits.rs",
    "emit/postfx.rs",
    "emit/rect.rs",
    "emit/rayquery.rs",
    "emit/sampler.rs",
    "emit/shader.rs",
    "emit/shader/nonuniform.rs",
    "emit/sites.rs",
    "emit/threading.rs",
    "emit/validator.rs",
    "emit/wave.rs",
    "gfx10/fields.rs",
    "gfx10/mod.rs",
    "gfx10/opcodes.rs",
    "gfx10/sp3.rs",
    "io.rs",
    "ir.rs",
    "lib.rs",
    "native.rs",
    "resource.rs",
    "spill.rs",
    "structure.rs",
];

/// The switches the translation of a shader reads (`LARP_...`): part of
/// what a kept translation was made with. The screen effect options
/// (`LARP_DEPTH_OF_FIELD`, `LARP_VIGNETTE`, `LARP_DARK_EDGES` and their `F10`
/// rows) are not among them: the translator reads none of them, `larp-gpu`'s
/// `shader_cache` takes them from the settings and keys only the programs they change
/// ([`emit::with_postfx_strips`]).
pub const SWITCHES: &[&str] = &[
    "LARP_AMD_FAST_FP",
    "LARP_BVH_FENCES",
    "LARP_CLASSIFIER_UINT",
    "LARP_COHERENT_VIEWS",
    "LARP_F16_NATIVE",
    "LARP_HEAP_FIRST_LANE",
    "LARP_HEAP_NONUNIFORM",
    "LARP_INTERP_HIGH_HALF",
    "LARP_JOIN_EDGES",
    "LARP_LOOP_EXIT",
    "LARP_LOOP_FOLD",
    "LARP_LOOP_REPORT",
    "LARP_LOOP_TAILS",
    "LARP_MESH_EDGE_FLAGS",
    "LARP_MESH_EXACT",
    "LARP_NO_LIVE_QUADS",
    "LARP_PLAIN_INTS",
    "LARP_SHADER_LOOP_LIMIT",
    "LARP_SHADER_OPT",
    "LARP_TEST_NO_SITES",
    "LARP_UNIFORM_FIRST_LANE",
];

/// Guards for the shader cache's key (`larp-gpu` `shader_cache`): a translator file or
/// switch left out of it serves translations made without the change. Adapted from
/// MrEikka/jaxe v2026.12.18.5 (`key_sources.rs`, `switches_tests`; GPL-3.0-or-later).
#[cfg(test)]
mod key_tests {
    use std::collections::BTreeMap;
    use std::path::Path;

    /// Every `.rs` file under `src/`, as a path relative to it with `/` separators.
    fn translator_files() -> Vec<(String, std::path::PathBuf)> {
        let src = Path::new(env!("CARGO_MANIFEST_DIR")).join("src");
        let mut files = Vec::new();
        let mut dirs = vec![src.clone()];
        while let Some(dir) = dirs.pop() {
            for entry in std::fs::read_dir(&dir).unwrap() {
                let path = entry.unwrap().path();
                if path.is_dir() {
                    dirs.push(path);
                } else if path.extension().is_some_and(|e| e == "rs") {
                    let rel = path
                        .strip_prefix(&src)
                        .unwrap()
                        .to_string_lossy()
                        .replace('\\', "/");
                    files.push((rel, path));
                }
            }
        }
        files
    }

    /// Not in [`crate::sources`], and right so: the tables by program hash (each program's
    /// own key digests what of them applies, [`crate::emit::rules_for`]) and test-only files.
    fn keyed_otherwise(file: &str) -> bool {
        file.starts_with("emit/by_hash/")
            || file == "emit/sites/table.rs"
            || file.ends_with("tests.rs")
    }

    #[test]
    fn every_translator_file_is_keyed() {
        let missing: Vec<_> = translator_files()
            .into_iter()
            .map(|(rel, _)| rel)
            .filter(|f| !keyed_otherwise(f) && !crate::SOURCE_PATHS.contains(&f.as_str()))
            .collect();
        assert!(
            missing.is_empty(),
            "translator files not in the cache key (keyed_sources!): {missing:?}"
        );
    }

    /// Switches the translator reads whose effective value `larp-gpu`'s `shader_cache`
    /// keys itself (they depend on the host as well as on the environment).
    const KEYED_BY_THE_CACHE: &[&str] = &["LARP_HOST_FLOAT", "LARP_KILLS_GO_ON"];

    /// Switches the translator reads that change no translation: audits, the
    /// validator, the test device, and test output folders.
    const NOT_TRANSLATION: &[&str] = &[
        "LARP_AUDIT_DIR",
        "LARP_AUDIT_MAX_WAVE",
        "LARP_AUDIT_OUT",
        "LARP_D3D12_DEBUG",
        "LARP_DXIL",
        "LARP_TEST_HEATHAZE_DIR",
        "LARP_WARP",
    ];

    /// Every `"LARP_..."` string in the translator's sources, with how often it is written.
    fn named() -> BTreeMap<String, usize> {
        let mut names = BTreeMap::new();
        for (_, path) in translator_files() {
            let text = std::fs::read_to_string(&path).unwrap();
            for (at, _) in text.match_indices("\"LARP_") {
                let rest = &text[at + 1..];
                let len = rest
                    .find(|c: char| !(c.is_ascii_uppercase() || c.is_ascii_digit() || c == '_'))
                    .unwrap_or(rest.len());
                if len > "LARP_".len() && rest[len..].starts_with('"') {
                    *names.entry(rest[..len].to_owned()).or_insert(0) += 1;
                }
            }
        }
        names
    }

    #[test]
    fn switches_are_what_the_translator_reads() {
        let named = named();
        let unkeyed: Vec<_> = named
            .keys()
            .map(String::as_str)
            .filter(|n| {
                !crate::SWITCHES.contains(n)
                    && !KEYED_BY_THE_CACHE.contains(n)
                    && !NOT_TRANSLATION.contains(n)
            })
            .collect();
        assert!(
            unkeyed.is_empty(),
            "switches the translator reads, not in SWITCHES: {unkeyed:?}"
        );
        // Written once: only in SWITCHES itself, so nothing reads it.
        let unread: Vec<_> = crate::SWITCHES
            .iter()
            .filter(|n| named.get(**n).copied().unwrap_or(0) < 2)
            .collect();
        assert!(
            unread.is_empty(),
            "SWITCHES entries nothing reads: {unread:?}"
        );
    }
}
