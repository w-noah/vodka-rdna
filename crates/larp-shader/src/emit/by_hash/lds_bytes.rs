// The entries of `by_hash::LDS_BYTES`: data only, read by the code there (which says what
// an entry means); not part of the translator's identity (`crate::sources`): each
// program's cache key takes what applies to it (`crate::emit::rules_for`).
&[
    // The reflections' temporal resolves, whose cache of reflection texels `by_hash::CODE`
    // widens from 8 to 16 entries a column (the layout and the reason: with the rules there).
    // LDS[0] is the group's flag or mask, the colours are at 260 + 12 * entry and the positions
    // at 3332 + 4 * entry, for entries 0..255: 4,356 bytes, in the 512-byte steps of a header.
    // Both headers allocate 1,536 (the 8 x 8 entries end at byte 1028).
    // 71883e40620a567a, CS_TemporalResolve2_Opaque_FrameStatistics
    (8512, 0x425f_4f8e_ab8c_7578, 4608),
    // 34992f2b65a789a5, TemporalResolve1_Alpha
    (9728, 0x4a91_3b36_d8c4_f41d, 4608),
]
