//! Adapted from ka1qux/clancy-larp d2050385 (CLANCY_HEAP_NONUNIFORM), with the
//! RDNA 2 lighting program and the kept marks ([`protect_marks`]) from
//! MrEikka/jaxe v2026.12.18.6 and .7 (`JAXE_HEAP_NONUNIFORM`, issue #149;
//! GPL-3.0-or-later).
//! The workaround is program-specific. Forcing every dynamic index can
//! crash the driver on other generations of Radeon hardware.
//!
//! Projected decals and indirect lighting: a descriptor index joined after a
//! per-lane branch can be a slot in some lanes and zero in others. On RX 6000
//! cards sharing that slot can select an incompatible view and fault.

use super::super::{bitcode::V, by_hash, lower};
use std::sync::OnceLock;

/// Projected decals.
const DECAL: u64 = 0x3e28_ebd6_128b_d351;
/// Indirect lighting.
const LIGHTING: u64 = 0x3e7c_51f5_a390_d0f0;
/// The programs kept per lane by default on RDNA 2 (RX 6000) cards.
const RDNA2_PROGRAMS: &[u64] = &[DECAL, LIGHTING];

/// `LARP_HEAP_NONUNIFORM`: unset or `default`, [`RDNA2_PROGRAMS`] on RDNA 2 cards and
/// nothing elsewhere; `off`, nothing; `on`, the RDNA 2 list on RDNA 2 cards and the decals
/// on any other card; or a comma-separated list of 16-digit hashes (`default` among them
/// adds the host's list). A value with nothing understood keeps the host's default.
struct Policy {
    include_default: bool,
    forced: bool,
    hashes: Vec<u64>,
}

impl Policy {
    fn parse(value: &str) -> Self {
        let value = value.trim().to_ascii_lowercase();
        let mut hashes = Vec::new();
        let mut include_default = false;
        let mut forced = false;
        match value.as_str() {
            "off" | "0" | "none" | "false" | "no" => {}
            "on" | "1" | "true" | "yes" => forced = true,
            list => {
                for item in list.split(',').map(str::trim) {
                    if item == "default" {
                        include_default = true;
                    } else {
                        let digits = item.strip_prefix("0x").unwrap_or(item);
                        if digits.len() == 16
                            && digits.bytes().all(|b| b.is_ascii_hexdigit())
                            && let Ok(hash) = u64::from_str_radix(digits, 16)
                        {
                            hashes.push(hash);
                        }
                    }
                }
                // An empty or misspelled override keeps the host's conservative default.
                include_default |= hashes.is_empty();
            }
        }
        Self {
            include_default,
            forced,
            hashes,
        }
    }

    fn applies(&self, hash: u64, amd: bool, rdna2: bool) -> bool {
        let host_default = amd && rdna2 && RDNA2_PROGRAMS.contains(&hash);
        hash != 0
            && (((self.include_default || self.forced) && host_default)
                || (self.forced && hash == DECAL)
                || self.hashes.contains(&hash))
    }
}

fn policy() -> &'static Policy {
    static POLICY: OnceLock<Policy> = OnceLock::new();
    POLICY.get_or_init(|| Policy::parse(&std::env::var("LARP_HEAP_NONUNIFORM").unwrap_or_default()))
}

pub(super) fn for_index(index: V, per_lane: bool) -> bool {
    if per_lane || matches!(index, V::Const(_)) {
        return per_lane;
    }
    policy().applies(
        by_hash::current_hash(),
        lower::host_is_amd(),
        lower::host_is_rdna2(),
    )
}

/// Whether the clean-up keeps the non-uniform marks of this program's heap handles
/// (`bitcode::Module::set_keep_non_uniform`) even where it proves an index the same in
/// every lane: decals on any AMD card that selects them, and the RDNA 2 programs on RDNA 2.
/// Other programs in a custom list keep the usual clean-up.
pub(super) fn protect_marks() -> bool {
    let (hash, amd, rdna2) = (
        by_hash::current_hash(),
        lower::host_is_amd(),
        lower::host_is_rdna2(),
    );
    protects(policy(), hash, amd, rdna2)
}

fn protects(policy: &Policy, hash: u64, amd: bool, rdna2: bool) -> bool {
    policy.applies(hash, amd, rdna2)
        && ((hash == DECAL && amd) || (amd && rdna2 && RDNA2_PROGRAMS.contains(&hash)))
}

#[cfg(test)]
mod tests {
    use super::*;

    const OTHER: u64 = 0x1234_5678_90ab_cdef;

    #[test]
    fn constant_indices_and_explicit_lane_flags_are_preserved() {
        let _guard = by_hash::enter_hash(DECAL);
        assert!(!for_index(V::Const(0), false));
        assert!(for_index(V::Const(0), true));
        assert!(for_index(V::Inst(0), true));
    }

    #[test]
    fn defaults_are_specific_to_two_programs_and_one_generation() {
        for value in ["", " Default ", "all", "3e28ebd6", "invalid"] {
            let policy = Policy::parse(value);
            for program in [DECAL, LIGHTING] {
                assert!(policy.applies(program, true, true));
                assert!(!policy.applies(program, true, false));
                assert!(!policy.applies(program, false, true));
            }
            assert!(!policy.applies(OTHER, true, true));
        }
    }

    #[test]
    fn explicit_programs_replace_or_extend_the_default() {
        assert!(!Policy::parse("OFF").applies(DECAL, true, true));
        let forced = Policy::parse("1");
        // `on`: the decals on any card, both programs on RDNA 2.
        assert!(forced.applies(DECAL, false, false));
        assert!(forced.applies(DECAL, true, false));
        assert!(forced.applies(LIGHTING, true, true));
        assert!(!forced.applies(LIGHTING, true, false));
        assert!(!forced.applies(OTHER, true, true));
        let one = Policy::parse("0X3E7C51F5A390D0F0, garbage");
        assert!(one.applies(LIGHTING, false, false));
        assert!(!one.applies(DECAL, true, true));
        let both = Policy::parse("default, 1234567890abcdef, 0000000000000000");
        assert!(both.applies(DECAL, true, true));
        assert!(both.applies(LIGHTING, true, true));
        assert!(!both.applies(DECAL, false, false));
        assert!(both.applies(OTHER, true, false));
        assert!(!both.applies(0, true, true));
    }

    #[test]
    fn marks_are_kept_for_amd_decals_and_rdna2_programs_only() {
        let default = Policy::parse("");
        assert!(protects(&default, DECAL, true, true));
        assert!(protects(&default, LIGHTING, true, true));
        assert!(
            !protects(&default, DECAL, true, false),
            "not selected off RDNA 2 by default"
        );
        let forced = Policy::parse("on");
        assert!(
            protects(&forced, DECAL, true, false),
            "AMD decals once selected"
        );
        assert!(
            !protects(&forced, DECAL, false, false),
            "not on other vendors"
        );
        let custom = Policy::parse("1234567890abcdef");
        assert!(custom.applies(OTHER, true, true));
        assert!(
            !protects(&custom, OTHER, true, true),
            "custom lists keep the clean-up"
        );
        assert!(!protects(&Policy::parse("off"), LIGHTING, true, true));
    }
}
