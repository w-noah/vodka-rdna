//! Replacement shaders of VODKA's that this program carries itself, for Radeon cards.
//!
//! These twelve read a ray query's committed hit (its instance, geometry, primitive, front face, barycentrics) before
//! they know that there is one. DXR leaves that undefined, and on RDNA 4 it can end the device: on an RX 9070 XT 14 of
//! 100 world loads were lost with the stock shaders, none of 100 with two of them guarded (LiquidChrist, on
//! skuza-oss/vodka #3699). Ours (`shaders/replace`) are VODKA v0.7.7's with each such read behind the hit test; the
//! values were only used on a hit, so the picture is the same.
//!
//! They are built in because the launcher keeps the `shader-replace` folder as VODKA's latest release has it. On
//! another card, or with `LARP_GUARDED_SHADERS=0`, the folder's are used (`larp_gpu::shader_replace`).

use larp_hle::modules::d3d12x::shader_replace;

// GUARDED: (`<hash>.<stage>`, the container, its `.views`), made by build.rs.
include!(concat!(env!("OUT_DIR"), "/guarded.rs"));

/// Opens the replacement shaders: these, and the folder's.
pub fn open() -> anyhow::Result<()> {
    shader_replace::built_in(GUARDED);
    shader_replace::open().map_err(anyhow::Error::msg)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_built_in_replacement_is_usable() {
        assert_eq!(GUARDED.len(), 12);
        assert_eq!(shader_replace::built_in(GUARDED), GUARDED.len());
    }

    /// What only a committed triangle has (`CommittedRayT` is the ray's end without one).
    const HIT_ONLY: [&str; 8] = [
        "CommittedInstance", "CommittedGeometryIndex", "CommittedPrimitiveIndex", "CommittedTriangle",
        "CommittedObjectRay", "CommittedObjectToWorld", "CommittedWorldToObject", "CommittedInstanceContribution",
    ];

    #[test]
    fn hit_data_is_read_only_behind_the_hit_test() {
        let dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../../shaders/replace");
        for (name, _, _) in GUARDED {
            let text = std::fs::read_to_string(dir.join(format!("{name}.hlsl"))).unwrap();
            let lines: Vec<&str> = text.lines().map(str::trim).collect();
            let reads = |l: &str| !l.starts_with("//") && HIT_ONLY.iter().any(|g| l.contains(&format!(".{g}")));
            let mut found = 0;
            for (n, _) in lines.iter().enumerate().filter(|(_, l)| reads(l)) {
                let before = lines[..n].iter().rposition(|l| !reads(l)).unwrap();
                assert_eq!(lines[before], "{", "{name}:{}", n + 1);
                assert!(lines[before - 1].starts_with("[branch] if ("), "{name}:{}", n + 1);
                found += 1;
            }
            assert!(found > 0, "{name}");
        }
    }
}
