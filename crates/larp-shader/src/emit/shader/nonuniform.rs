//! Adapted from ka1qux/clancy-larp d2050385 (CLANCY_HEAP_NONUNIFORM).
//! The workaround is program-specific. Forcing every dynamic index can
//! crash the driver on other generations of Radeon hardware.

use super::super::{bitcode::V, by_hash, lower};
use std::sync::OnceLock;

const RDNA2_PROGRAM: u64 = 0x3e28_ebd6_128b_d351;

struct Policy {
    include_default: bool,
    hashes: Vec<u64>,
}

impl Policy {
    fn parse(value: &str) -> Self {
        let value = value.trim().to_ascii_lowercase();
        let mut hashes = Vec::new();
        let mut include_default = false;
        match value.as_str() {
            "off" | "0" | "none" | "false" | "no" => {}
            "on" | "1" | "true" | "yes" => hashes.push(RDNA2_PROGRAM),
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
            hashes,
        }
    }

    fn applies(&self, hash: u64, amd: bool, rdna2: bool) -> bool {
        hash != 0
            && ((self.include_default && hash == RDNA2_PROGRAM && amd && rdna2)
                || self.hashes.contains(&hash))
    }
}

pub(super) fn for_index(index: V, per_lane: bool) -> bool {
    if per_lane || matches!(index, V::Const(_)) {
        return per_lane;
    }
    static POLICY: OnceLock<Policy> = OnceLock::new();
    let policy = POLICY
        .get_or_init(|| Policy::parse(&std::env::var("LARP_HEAP_NONUNIFORM").unwrap_or_default()));
    policy.applies(
        by_hash::current_hash(),
        lower::host_is_amd(),
        lower::host_is_rdna2(),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    const OTHER: u64 = 0x3e7c_51f5_a390_d0f0;

    #[test]
    fn constant_indices_and_explicit_lane_flags_are_preserved() {
        let _guard = by_hash::enter_hash(RDNA2_PROGRAM);
        assert!(!for_index(V::Const(0), false));
        assert!(for_index(V::Const(0), true));
        assert!(for_index(V::Inst(0), true));
    }

    #[test]
    fn defaults_are_specific_to_one_program_and_generation() {
        for value in ["", " Default ", "all", "3e28ebd6", "invalid"] {
            let policy = Policy::parse(value);
            assert!(policy.applies(RDNA2_PROGRAM, true, true));
            assert!(!policy.applies(OTHER, true, true));
            assert!(!policy.applies(RDNA2_PROGRAM, true, false));
            assert!(!policy.applies(RDNA2_PROGRAM, false, true));
        }
    }

    #[test]
    fn explicit_programs_replace_or_extend_the_default() {
        assert!(!Policy::parse("OFF").applies(RDNA2_PROGRAM, true, true));
        let forced = Policy::parse("1");
        assert!(forced.applies(RDNA2_PROGRAM, false, false));
        assert!(!forced.applies(OTHER, true, true));
        let one = Policy::parse("0X3E7C51F5A390D0F0, garbage");
        assert!(one.applies(OTHER, false, false));
        assert!(!one.applies(RDNA2_PROGRAM, true, true));
        let both = Policy::parse("default, 3e7c51f5a390d0f0, 0000000000000000");
        assert!(both.applies(RDNA2_PROGRAM, true, true));
        assert!(!both.applies(RDNA2_PROGRAM, false, false));
        assert!(both.applies(OTHER, true, false));
        assert!(!both.applies(0, true, true));
    }
}
