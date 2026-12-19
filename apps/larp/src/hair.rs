//! Ported from larp-more-better v0.6.3 `apps/larp/src/hair.rs` (GPL-3.0-or-later).
//!
//! Hair shadowed in the sun with the title's own `rt_local_shadows` (Low): larp-more-better
//! issue #12 (its `docs/help-wanted-hair.md`). On by default; `LARP_HAIR_TILE_SHADOWS=off` (or `0`) leaves the
//! title as it is. The title's bytes are compared first: another build of the title is left alone.
//!
//! What the title does (target title 1.0.2.1, image offsets). The sun's tiled shadows send
//! a tile to the four hair programs (`CS_ShadowRenderTiledMiscHair*`) only when the tile
//! classifier (`9991e29feaa26e3e`) gives it bit 0x8000, and it does so only for pixels inside a
//! box of type 4 in the list the CPU hands it (`t1+2` boxes, `t1+3` types). The only box of
//! type 4 is the one the strand-hair submit (+0x3b0180) adds around a character's hair
//! (+0x3b14b9, `AddAABB(.., 2)`), when bit 28 of the hair's draw flags is set. That bit is
//! composed at +0x3b10a5 from three bytes (+0x8d59c28, +0x8d59c29, +0x8d7aae0) that +0x5b28110
//! sets once, at boot, only when the settings' `rt_local_shadows` (+0x58c) is above Low. At Low
//! (the title's own, and what larp holds it at: `LARP_RT_LOCAL_SHADOWS_ABOVE_RETAIL`) no hair
//! box is made, the hair's tiles go through `CS_ShadowRenderTiledMiscAlpha`, and hair lit by
//! the sun from behind or beside glows through its whole volume.
//!
//! The patch: bit 28 is set whatever those bytes say. The three bytes stay as the title made
//! them, so the local lights' ray-traced shadows (which the same bytes turn on, with the blocky
//! tiles of issue #4 above Low) are untouched. The box list is bounded (+0x516e2d0 drops a box
//! when the list is full), so more boxes cannot overrun it.

/// `cmp byte [rip+...], 0 ; je ; mov cl, [..c29] ; or cl, [..c28] ; mov eax, [rbp-10h] ;
/// movzx ecx, cl ; and ecx, 1 ; shl ecx, 1Ch ; jmp +5`: bit 28 of the hair's draw flags from
/// the three boot bytes. The flags-off path (`mov eax, [rbp-10h] ; xor ecx, ecx`) follows at
/// +0x3b10c8, and both meet at +0x3b10cd (`and eax, 0xefffffff ; ... ; or eax, ecx`).
const BIT28_AT: usize = 0x3b_10a5;
const BIT28: [u8; 35] = [
    0x80, 0x3d, 0x34, 0x9a, 0x9c, 0x08, 0x00, 0x74, 0x1a, 0x8a, 0x0d, 0x75, 0x8b, 0x9a, 0x08, 0x0a,
    0x0d, 0x6e, 0x8b, 0x9a, 0x08, 0x8b, 0x45, 0xf0, 0x0f, 0xb6, 0xc9, 0x83, 0xe1, 0x01, 0xc1, 0xe1,
    0x1c, 0xeb, 0x05,
];
/// `mov eax, [rbp-10h] ; mov ecx, 10000000h ; jmp +3b10cd ; nop5`: over the first fifteen
/// bytes, the `cmp`, `je` and `mov cl` they replace, so whole instructions give way to whole
/// instructions. The rest of the block is left in place, never reached.
const SET_BIT28: [u8; 15] = [
    0x8b, 0x45, 0xf0, 0xb9, 0x00, 0x00, 0x00, 0x10, 0xeb, 0x1e, 0x0f, 0x1f, 0x44, 0x00, 0x00,
];

/// The image's bytes at `at`, if they are `bytes`.
fn matches(base: usize, size: usize, at: usize, bytes: &[u8]) -> bool {
    if at.checked_add(bytes.len()).is_none_or(|end| end > size) {
        return false;
    }
    // SAFETY: inside the mapped image (checked against its size).
    unsafe { std::slice::from_raw_parts((base + at) as *const u8, bytes.len()) == bytes }
}

/// Applies the patch to the title image of `size` bytes at `base`, unless
/// `LARP_HAIR_TILE_SHADOWS=off`. Call before the title runs.
pub fn install(base: usize, size: usize) {
    let mode = std::env::var("LARP_HAIR_TILE_SHADOWS").unwrap_or_default();
    match mode.trim().to_ascii_lowercase().as_str() {
        "off" | "0" => tracing::info!(
            "title patch: hair tile shadows left as the title has them (LARP_HAIR_TILE_SHADOWS=off)"
        ),
        "" | "on" | "1" => tracing::info!("title patch: {}", hair_tile_shadows(base, size)),
        other => {
            tracing::warn!(
                "title patch: LARP_HAIR_TILE_SHADOWS={other} is not known (on, off); on"
            );
            tracing::info!("title patch: {}", hair_tile_shadows(base, size));
        }
    }
}

fn hair_tile_shadows(base: usize, size: usize) -> String {
    if !matches(base, size, BIT28_AT, &BIT28) {
        return "hair tile shadows left out: the title's bytes are not the ones expected (another build?)".into();
    }
    // SAFETY: the start of a block of this image, compared above, that the title enters only at
    // its first byte (a `jmp` from +0x3b10a1 and the fall-through; nothing else in the image
    // branches into it). The fifteen bytes replaced are three whole instructions, and those
    // written are whole instructions ending in a jump to where the block ends (and a `nop` never
    // reached); no title code runs yet.
    if let Err(e) =
        unsafe { larp_loader::patch(base + BIT28_AT, &BIT28[..SET_BIT28.len()], &SET_BIT28) }
    {
        return format!("hair tile shadows: title+{BIT28_AT:#x} not patched: {e}");
    }
    "hair in the hair tile shadows whatever rt_local_shadows is (LARP_HAIR_TILE_SHADOWS=off leaves it out)".into()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_jump_lands_where_the_block_ends() {
        // `jmp rel8` at +8 of the patch: the next instruction's address plus its operand.
        let after_jmp = BIT28_AT + 10;
        assert_eq!(SET_BIT28[8], 0xeb);
        assert_eq!(after_jmp + SET_BIT28[9] as usize, 0x3b_10cd);
        // The title's own `jmp +5` at the end of the block lands there too.
        assert_eq!(BIT28[33], 0xeb);
        assert_eq!(BIT28_AT + BIT28.len() + BIT28[34] as usize, 0x3b_10cd);
    }

    #[test]
    fn the_bytes_replaced_are_whole_instructions() {
        // `cmp byte [rip+d32], 0` (7), `je rel8` (2), `mov cl, [rip+d32]` (6).
        assert_eq!(&BIT28[..2], &[0x80, 0x3d]);
        assert_eq!(BIT28[7], 0x74);
        assert_eq!(&BIT28[9..11], &[0x8a, 0x0d]);
        assert_eq!(SET_BIT28.len(), 7 + 2 + 6);
        // `mov ecx, imm32`: bit 28 alone.
        assert_eq!(SET_BIT28[3], 0xb9);
        assert_eq!(
            u32::from_le_bytes(SET_BIT28[4..8].try_into().unwrap()),
            1 << 28
        );
    }

    #[test]
    fn other_bytes_are_left_alone() {
        let image = vec![0xccu8; 0x40_0000];
        let base = image.as_ptr() as usize;
        assert!(hair_tile_shadows(base, image.len()).contains("left out"));
        assert!(hair_tile_shadows(base, 0x3b_10c0).contains("left out"));
    }
}
