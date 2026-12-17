use std::collections::VecDeque;

use super::*;

/// The BC7 dictionary as the console's decoder reads it: the word after
/// the widths is pixel 0's index (the widths again in all entries but the
/// first), so set 1 holds only the spilled 32nd word. The old reading
/// (`LARP_BCPACK_OLD_BC7=1`) is the same words one pixel earlier.
#[test]
fn bc7_dictionary_indices_line_up() {
    let (new, old) = (
        Tables::parse_with(BUILTIN, false).unwrap(),
        Tables::parse_with(BUILTIN, true).unwrap(),
    );
    for (k, ((_, ix), (_, was))) in new.bc7.iter().zip(&old.bc7).enumerate() {
        assert!(
            ix.bits[1] != 0 || ix.ix[1][1..] == [0; 15],
            "entry {k}: {:?}",
            ix.ix
        );
        if k > 0 {
            let widths = i16::from(ix.bits[0]) | i16::from(ix.bits[1]) << 8;
            assert_eq!(ix.ix[0][0], widths, "entry {k}");
        }
        assert_eq!(
            ix.ix.as_flattened()[1..],
            was.ix.as_flattened()[..31],
            "entry {k}"
        );
    }
}

/// Collects the strips a lane decoder hands on into one record per block,
/// as the decoder wrote them before it worked in strips.
fn collect(
    stride: usize,
    records: &mut [u8],
    decode: impl FnOnce(&mut [u8], &mut Sink<'_>) -> Result<(), Error>,
) -> Result<(), Error> {
    let mut ring = vec![0u8; STRIP * stride];
    let mut at = 0;
    decode(&mut ring, &mut |strip| {
        assert!(strip.len().is_multiple_of(stride) && strip.len() <= STRIP * stride);
        records[at..at + strip.len()].copy_from_slice(strip);
        at += strip.len();
        Ok(())
    })
}

fn lanes_all(
    t: &Tables,
    widths: &[u8],
    per: usize,
    blocks: usize,
    fetch: impl FnMut(usize) -> Option<u8>,
    records: &mut [u8],
) -> Result<(), Error> {
    collect(widths.len() * per, records, |ring, sink| lanes(t, widths, per, blocks, fetch, ring, sink))
}

fn lanes_decode_all(
    t: &Tables,
    widths: &[u8],
    per: usize,
    blocks: usize,
    src: &[u8],
    records: &mut [u8],
) -> Result<(), Error> {
    collect(widths.len() * per, records, |ring, sink| lanes_decode(t, widths, per, blocks, src, ring, sink))
}

/// # Safety
/// The CPU has AVX2.
#[cfg(target_arch = "x86_64")]
unsafe fn lanes_avx2_all(
    t: &Tables,
    widths: &[u8],
    per: usize,
    blocks: usize,
    src: &[u8],
    records: &mut [u8],
) -> Result<(), Error> {
    // SAFETY: the caller checked AVX2.
    collect(widths.len() * per, records, |ring, sink| unsafe {
        simd::lanes_avx2(t, widths, per, blocks, src, ring, sink)
    })
}

/// Blocks across strip edges are made with the history of the strips
/// before: a stream decoded whole and strip by strip gives the same
/// blocks, and every strip but the last is full.
#[test]
fn strips_carry_the_history_across_their_edges() {
    let t = Tables::builtin().unwrap();
    for &bc in &[1u8, 3, 4, 5, 6, 7] {
        let (block_sz, widths, per) = bc_params(bc);
        let stride = widths.len() * per;
        for &blocks in &[STRIP - 1, STRIP, STRIP + 1, 3 * STRIP + 17] {
            let (src, _) = build_stream(&t, bc, blocks, 0x5157 ^ blocks as u64, 512, true);
            let mut sizes = Vec::new();
            let mut ring = vec![0u8; STRIP * stride];
            let mut next = src.iter().copied();
            lanes(&t, widths, per, blocks, |_| next.next(), &mut ring, &mut |s| {
                sizes.push(s.len() / stride);
                Ok(())
            })
            .unwrap();
            assert_eq!(sizes.iter().sum::<usize>(), blocks, "BC{bc} {blocks}");
            assert!(sizes[..sizes.len() - 1].iter().all(|&n| n == STRIP), "BC{bc} {blocks}: {sizes:?}");
            // Whole: all records first, then one stage over them.
            let mut records = vec![0u8; blocks * stride];
            lanes_all(&t, widths, per, blocks, { let mut n = src.iter().copied(); move |_| n.next() }, &mut records).unwrap();
            let mut whole = vec![0u8; blocks * block_sz];
            let (rs, os) = (records.chunks_exact(stride), whole.chunks_exact_mut(block_sz));
            match bc {
                1 => plain(rs, os, &t.bc1, &BC1, |s| bc1_residual(&t, s), bc1_pack, &mut History::new()),
                3 => plain(rs, os, &t.bc3, &BC3, |s| bc3_residual(&t, s), bc3_pack, &mut History::new()),
                4 => plain(rs, os, &t.bc4, &BC4, |s| bc4_residual(&t, s), bc4_pack, &mut History::new()),
                5 => plain(rs, os, &t.bc5, &BC5, |s| bc5_residual(&t, s), bc5_pack, &mut History::new()),
                6 => bc6(rs, os, &t.bc6, &mut History::new()),
                _ => bc7(rs, os, &t, &mut History::new()),
            }
            .unwrap();
            let mut stripped = vec![0u8; blocks * block_sz];
            decode(bc, &src, &mut stripped, &t).unwrap();
            assert_eq!(stripped, whole, "BC{bc} {blocks}");
        }
    }
}

struct Rng(u64);
impl Rng {
    fn next_u64(&mut self) -> u64 {
        let mut x = self.0;
        x ^= x << 13;
        x ^= x >> 7;
        x ^= x << 17;
        self.0 = x;
        x
    }
    fn u32(&mut self) -> u32 {
        self.next_u64() as u32
    }
    fn range(&mut self, n: usize) -> usize {
        (self.next_u64() as usize) % n
    }
    /// Geometric-ish small symbol biased toward 0..16, like real residuals.
    fn small_sym(&mut self, max_exclusive: usize) -> u8 {
        let r = self.u32();
        let v = if r & 3 != 0 {
            (r >> 2) as usize % max_exclusive.min(4)
        } else if r & 0x3c != 0 {
            (r >> 6) as usize % max_exclusive.min(16)
        } else {
            (r >> 10) as usize % max_exclusive
        };
        v as u8
    }
}

fn bc_params(bc: u8) -> (usize, &'static [u8], usize) {
    match bc {
        1 => (8, &[7, 7, 4, 5, 4, 4, 5, 4, 7, 7, 7, 7], 1),
        3 => (16, &[3, 3, 7, 5, 5, 5, 5, 4, 5, 4, 7, 7], 2),
        4 => (8, &[7, 7, 7, 7, 5, 5, 5, 5, 5, 5, 5, 5], 1),
        5 => (16, &[3, 3, 7, 7, 5, 5, 5, 5, 5, 5, 5, 5], 2),
        6 => (16, &[3, 3, 7, 7, 7, 4, 4, 4, 5, 5, 5, 7, 7, 7, 7, 4], 2),
        7 => (16, &[3, 3, 7, 7, 7, 7, 7, 6, 6, 4, 5, 7, 7, 7, 7, 4], 2),
        _ => unreachable!(),
    }
}

fn sym_freq_slot(t: &Tables, model: usize, sym: u8) -> (u32, u32) {
    if sym == 0 {
        (t.freq[model][0] - 1, 1)
    } else {
        let b = (u32::BITS - u32::from(sym).leading_zeros()) as usize;
        let q_sym = u32::from(sym) - (1u32 << (b - 1));
        let f = t.freq[model][b];
        (f, t.start[model][b] + q_sym * f)
    }
}

/// Encode one fragment for a single lane starting from `x_init == 0`
/// (`reset` controls whether `x` resets at fragment end).
fn encode_fragment(
    t: &Tables,
    width: u8,
    shrink: u8,
    shape: u8,
    reset: bool,
    syms: &[u8],
) -> Vec<u8> {
    let group = usize::from(width - shrink);
    let model = group * 16 + usize::from(shape & 15);
    assert!(!syms.is_empty());
    let (f_last, _) = sym_freq_slot(t, model, *syms.last().unwrap());
    assert!(f_last >= 1);
    let mut x = f_last << 8;
    let mut rev = Vec::with_capacity(syms.len() + 4);
    for &sym in syms.iter().rev() {
        let (f, slot_base) = sym_freq_slot(t, model, sym);
        assert!(f >= 1);
        let limit = u64::from(f) << 16;
        while u64::from(x) >= limit {
            rev.push((x & 0xff) as u8);
            x >>= 8;
        }
        let q = x / f;
        let r = x % f;
        x = (q << 16) | (slot_base + r);
        debug_assert!(x > LOW);
    }
    while x > 0 {
        rev.push((x & 0xff) as u8);
        x >>= 8;
    }
    rev.reverse();
    assert!(!rev.is_empty() && rev.len() <= 65792);
    let long = rev.len() > 256;
    let hdr = (shrink << 6) | (u8::from(long) << 5) | (u8::from(reset) << 4) | (shape & 15);
    let mut out = Vec::with_capacity(rev.len() + 3);
    out.push(hdr);
    if long {
        let v = rev.len() - 257;
        out.push((v & 0xff) as u8);
        out.push((v >> 8) as u8);
    } else {
        out.push((rev.len() - 1) as u8);
    }
    out.extend_from_slice(&rev);
    out
}

/// Interleave per-lane byte queues using the exact scalar `lanes_all()` schedule,
/// optionally checking decoded records against `expected`.
fn interleave_lanes(
    t: &Tables,
    widths: &[u8],
    per: usize,
    blocks: usize,
    mut lane_bytes: Vec<VecDeque<u8>>,
    expected: Option<&[u8]>,
) -> Vec<u8> {
    let mut interleaved = Vec::new();
    let mut check = vec![0u8; blocks * widths.len() * per];
    lanes_all(
        t,
        widths,
        per,
        blocks,
        |j| {
            let b = lane_bytes[j].pop_front()?;
            interleaved.push(b);
            Some(b)
        },
        &mut check,
    )
    .expect("synthetic stream must schedule cleanly");
    if let Some(expected) = expected {
        assert_eq!(check, expected);
    }
    interleaved
}

fn min_group_for_max(max_s: u8) -> u8 {
    if max_s == 0 {
        0
    } else {
        (u8::BITS - max_s.leading_zeros()) as u8 - 1
    }
}

/// Build a valid BCPack stream for `bc` with `blocks` blocks using either a
/// realistic compressible symbol distribution (`realistic == true`) or a
/// higher-entropy random-shape stress distribution (`realistic == false`).
fn build_stream(
    t: &Tables,
    bc: u8,
    blocks: usize,
    seed: u64,
    frag_len: usize,
    realistic: bool,
) -> (Vec<u8>, Vec<u8>) {
    let mut rng = Rng(seed);
    let (_, widths, per) = bc_params(bc);
    let n_lanes = widths.len();
    let stride = n_lanes * per;
    let valid_ctrl7: Vec<u16> = (0..512u16)
        .filter(|&i| t.ctrl7[usize::from(i)] != 0)
        .collect();

    let mut expected_records = vec![0u8; blocks * stride];
    for blk in 0..blocks {
        let rec = &mut expected_records[blk * stride..(blk + 1) * stride];
        for j in 0..n_lanes {
            let max_sym = 1usize << (widths[j] + 1);
            for p in 0..per {
                rec[j * per + p] = if realistic {
                    let r = rng.u32();
                    let v = if (r & 0xff) < 150 {
                        0
                    } else if (r & 0xff) < 220 {
                        1 + ((r >> 8) as usize % max_sym.min(3))
                    } else if (r & 0xff) < 248 {
                        (r >> 8) as usize % max_sym.min(8)
                    } else {
                        (r >> 8) as usize % max_sym.min(32)
                    };
                    v as u8
                } else {
                    rng.small_sym(max_sym)
                };
            }
        }
        if bc == 6 {
            rec[30] = rng.range(if realistic { 4 } else { 14 }) as u8;
        } else if bc == 7 {
            let limit = if realistic {
                valid_ctrl7.len().min(4)
            } else {
                valid_ctrl7.len()
            };
            let idx = valid_ctrl7[rng.range(limit)];
            rec[30] = (idx & 31) as u8;
            rec[31] = ((idx >> 5) & 15) as u8;
        }
    }

    // Encode each lane into fragments (with 1 trailing pad symbol so lanes that
    // finish early wait quietly instead of requesting bytes past EOF).
    let total_syms = blocks * per;
    let mut lane_bytes = Vec::with_capacity(n_lanes);
    for j in 0..n_lanes {
        let mut syms = Vec::with_capacity(total_syms + 1);
        for blk in 0..blocks {
            for p in 0..per {
                syms.push(expected_records[blk * stride + j * per + p]);
            }
        }
        syms.push(0);

        let mut stream = Vec::new();
        if realistic {
            let max_s = syms.iter().copied().max().unwrap_or(0);
            let shrink = widths[j].saturating_sub(min_group_for_max(max_s)).min(3);
            let group = usize::from(widths[j] - shrink);
            let mut best_shape = 0u8;
            let mut best_cost = f64::INFINITY;
            for sh in 0..16u8 {
                let m = group * 16 + usize::from(sh);
                if t.freq[m][0] <= 1 {
                    continue;
                }
                let mut cost = 0.0f64;
                for &s in &syms[..syms.len().min(2048)] {
                    let (f, _) = sym_freq_slot(t, m, s);
                    cost -= (f as f64).log2();
                }
                if cost < best_cost {
                    best_cost = cost;
                    best_shape = sh;
                }
            }
            for chunk in syms.chunks(frag_len) {
                stream.extend_from_slice(&encode_fragment(
                    t, widths[j], shrink, best_shape, true, chunk,
                ));
            }
        } else {
            for chunk in syms.chunks(frag_len) {
                let max_s = chunk.iter().copied().max().unwrap_or(0);
                let max_shrink = widths[j].saturating_sub(min_group_for_max(max_s)).min(3);
                let shrink = if max_shrink > 0 && rng.range(4) == 0 {
                    rng.range(usize::from(max_shrink) + 1) as u8
                } else {
                    0
                };
                let group = usize::from(widths[j] - shrink);
                let mut shape = rng.range(16) as u8;
                for _ in 0..16 {
                    if t.freq[group * 16 + usize::from(shape)][0] > 1 {
                        break;
                    }
                    shape = (shape + 1) & 15;
                }
                stream
                    .extend_from_slice(&encode_fragment(t, widths[j], shrink, shape, true, chunk));
            }
        }
        lane_bytes.push(stream.into());
    }

    let interleaved = interleave_lanes(t, widths, per, blocks, lane_bytes, Some(&expected_records));
    (interleaved, expected_records)
}

fn verify_all_backends_lanes(
    t: &Tables,
    widths: &[u8],
    per: usize,
    blocks: usize,
    src: &[u8],
    label: &str,
) {
    let stride = widths.len() * per;
    let mut rec_scalar = vec![0xAAu8; blocks * stride];
    let mut next = src.iter().copied();
    let res_scalar = lanes_all(t, widths, per, blocks, |_| next.next(), &mut rec_scalar);

    let mut rec_dispatch = vec![0x77u8; blocks * stride];
    let res_dispatch = lanes_decode_all(t, widths, per, blocks, src, &mut rec_dispatch);
    assert_eq!(
        res_dispatch, res_scalar,
        "{label}: lanes_decode result mismatch vs scalar"
    );
    if res_scalar.is_ok() {
        assert_eq!(
            rec_dispatch, rec_scalar,
            "{label}: lanes_decode output bytes differ from scalar"
        );
    }

    #[cfg(target_arch = "x86_64")]
    if std::arch::is_x86_feature_detected!("avx2") {
        let mut rec_avx2 = vec![0x55u8; blocks * stride];
        let res_avx2 = unsafe { lanes_avx2_all(t, widths, per, blocks, src, &mut rec_avx2) };
        assert_eq!(
            res_avx2, res_scalar,
            "{label}: AVX2 result mismatch vs scalar"
        );
        if res_scalar.is_ok() {
            assert_eq!(
                rec_avx2, rec_scalar,
                "{label}: AVX2 output bytes differ from scalar"
            );
        }
    }
}

#[test]
fn simd_matches_scalar_all_bc_formats() {
    let t = Tables::builtin().unwrap();
    for &bc in &[1u8, 3, 4, 5, 6, 7] {
        let (block_sz, widths, per) = bc_params(bc);
        for &blocks in &[1usize, 2, 3, 7, 15, 16, 17, 64, 255, 256, 257, 1024] {
            for &frag_len in &[13usize, 128, 512] {
                let seed = 0xDEAD_BEEF
                    ^ (u64::from(bc) << 32)
                    ^ (blocks as u64)
                    ^ ((frag_len as u64) << 16);
                let (src, expected) = build_stream(&t, bc, blocks, seed, frag_len, false);
                verify_all_backends_lanes(
                    &t,
                    widths,
                    per,
                    blocks,
                    &src,
                    &format!("BC{bc} blocks={blocks} frag={frag_len}"),
                );
                let mut dst_ref = vec![0u8; blocks * block_sz];
                let mut dst_simd = vec![0u8; blocks * block_sz];
                decode_impl(bc, &src, &mut dst_ref, &t, false).unwrap();
                decode(bc, &src, &mut dst_simd, &t).unwrap();
                assert_eq!(
                    dst_simd, dst_ref,
                    "BC{bc} blocks={blocks} full decode mismatch"
                );
                assert_eq!(expected.len(), blocks * widths.len() * per);
            }
        }
        let (src, _) = build_stream(&t, bc, 2048, 0xCAFE_BABE + u64::from(bc), 4096, true);
        verify_all_backends_lanes(&t, widths, per, 2048, &src, &format!("BC{bc} realistic"));
        let mut dst_ref = vec![0u8; 2048 * block_sz];
        let mut dst_simd = vec![0u8; 2048 * block_sz];
        decode_impl(bc, &src, &mut dst_ref, &t, false).unwrap();
        decode(bc, &src, &mut dst_simd, &t).unwrap();
        assert_eq!(dst_simd, dst_ref, "BC{bc} realistic full decode mismatch");
    }
}

#[test]
fn simd_matches_scalar_tail_and_truncation() {
    let t = Tables::builtin().unwrap();
    for &bc in &[1u8, 3, 4, 5, 6, 7] {
        let (_, widths, per) = bc_params(bc);
        let blocks = 24;
        let (src, _) = build_stream(&t, bc, blocks, 0x7777 + u64::from(bc), 19, false);

        // Trailing extra bytes must be ignored identically.
        for extra in [1usize, 3, 7, 8, 9, 64] {
            let mut padded = src.clone();
            padded.extend((0..extra).map(|i| ((i * 37) ^ 0xA5) as u8));
            verify_all_backends_lanes(
                &t,
                widths,
                per,
                blocks,
                &padded,
                &format!("BC{bc} trailing+{extra}"),
            );
        }

        // Every truncated prefix 0..src.len() must agree on Ok/Err and bytes.
        for cut in 0..src.len() {
            verify_all_backends_lanes(
                &t,
                widths,
                per,
                blocks,
                &src[..cut],
                &format!("BC{bc} truncated@{cut}/{}", src.len()),
            );
        }
    }
}

#[test]
fn simd_matches_scalar_renorm_and_fragment_edge_cases() {
    let t = Tables::builtin().unwrap();

    // 1. Models with freq[m][b] == 1 (127 buckets in BUILTIN, e.g. m=11 b=1, m=28 b=1,2).
    //    Craft payloads exercising every bucket b=0..8, freq==1, and x >= 0x8000_0000.
    for &bc in &[1u8, 5, 7] {
        let (_, widths, per) = bc_params(bc);
        let n_lanes = widths.len();
        let blocks = 32;
        let total = blocks * per;
        let mut lane_bytes = Vec::with_capacity(n_lanes);
        for j in 0..n_lanes {
            let shape = (11 + (j % 5)) as u8;
            let max_sym = 1usize << (widths[j] + 1);
            let mut syms: Vec<u8> = (0..total)
                .map(|k| ((k * 7 + j * 13) % max_sym) as u8)
                .collect();
            syms.push(0);
            let mut stream = Vec::new();
            let mut off = 0;
            let mut step = 1usize;
            while off < syms.len() {
                let end = (off + step).min(syms.len());
                stream.extend_from_slice(&encode_fragment(
                    &t,
                    widths[j],
                    0,
                    shape,
                    true,
                    &syms[off..end],
                ));
                off = end;
                step = match step {
                    1 => 7,
                    7 => 3,
                    _ => 1,
                };
            }
            lane_bytes.push(stream.into());
        }
        let interleaved = interleave_lanes(&t, widths, per, blocks, lane_bytes, None);
        verify_all_backends_lanes(
            &t,
            widths,
            per,
            blocks,
            &interleaved,
            &format!("BC{bc} freq1+shortfrags"),
        );
    }

    // 2. Non-reset fragments (reset=false), slot==0 (x=0x0200_0000), x==LOW (0x0100_0000),
    //    x >= 0x8000_0000, and end-of-fragment byte-read-does-not-reach-carried-state.
    let crafted_cases: &[(&str, u8, usize, &[u8])] = &[
        ("all_zeros_bc1", 1, 4, &[0u8; 256]),
        ("all_zeros_bc7", 7, 4, &[0u8; 512]),
        ("all_ff_bc7", 7, 8, &[0xffu8; 1024]),
        (
            "slot_zero_bc7",
            7,
            8,
            &[0x00, 0x08, 0x02, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00].repeat(64),
        ),
        (
            "x_eq_low_bc1",
            1,
            4,
            &[
                0x00, 0x03, 0x01, 0x00, 0x00, 0x00, 0x10, 0x03, 0x01, 0x00, 0x00, 0x00,
            ]
            .repeat(32),
        ),
        ("empty_bc1", 1, 1, &[]),
        ("empty_bc7", 7, 1, &[]),
        ("short3_bc7", 7, 1, &[0x10, 0x05, 0x80]),
        (
            "short7_bc7",
            7,
            1,
            &[0x10, 0x05, 0x80, 0x00, 0x01, 0x02, 0x03],
        ),
        (
            "short8_bc7",
            7,
            1,
            &[0x10, 0x05, 0x80, 0x00, 0x01, 0x02, 0x03, 0x04],
        ),
        (
            "short9_bc7",
            7,
            1,
            &[0x10, 0x05, 0x80, 0x00, 0x01, 0x02, 0x03, 0x04, 0x05],
        ),
    ];
    for &(name, bc, blocks, src) in crafted_cases {
        let (_, widths, per) = bc_params(bc);
        verify_all_backends_lanes(&t, widths, per, blocks, src, name);
    }

    // 3. Long fragment (> 256 payload bytes) with reset=false carried into a second fragment.
    {
        let (_, widths, per) = bc_params(7);
        let blocks = 400;
        let (src, _) = build_stream(&t, 7, blocks, 0x4242, 400, false);
        let mut mutated = src.clone();
        for b in mutated.iter_mut().take(16) {
            *b &= !0x10;
        }
        verify_all_backends_lanes(&t, widths, per, blocks, &mutated, "BC7 long+no-reset");
    }

    // 4. Custom synthetic Tables with freq[m][0] == 1 and freq[m][b] == 1.
    {
        let mut custom_bytes = BUILTIN.to_vec();
        custom_bytes[0..2].copy_from_slice(&1u16.to_le_bytes());
        custom_bytes[2..4].copy_from_slice(&65535u16.to_le_bytes());
        custom_bytes[18..20].copy_from_slice(&65535u16.to_le_bytes());
        custom_bytes[20..22].copy_from_slice(&1u16.to_le_bytes());
        let custom_t = Tables::parse(&custom_bytes).unwrap();
        let (_, widths, per) = bc_params(7);
        let mut rng = Rng(0x9999);
        for case in 0..64 {
            let len = 16 + rng.range(256);
            let data: Vec<u8> = (0..len)
                .map(|i| {
                    if i < 16 {
                        0xC0 | (case as u8 & 1)
                    } else {
                        rng.u32() as u8
                    }
                })
                .collect();
            verify_all_backends_lanes(
                &custom_t,
                widths,
                per,
                4,
                &data,
                &format!("custom_tbl_{case}"),
            );
        }
    }
}

#[test]
fn simd_matches_scalar_malformed_and_fuzz() {
    let t = Tables::builtin().unwrap();
    let mut rng = Rng(0xF00D_FACE_1234_5678);
    let bcs = [1u8, 3, 4, 5, 6, 7];
    for iter in 0..120usize {
        let bc = bcs[iter % bcs.len()];
        let (_, widths, per) = bc_params(bc);
        let blocks = 1 + rng.range(64);
        let src: Vec<u8> = if iter % 3 == 0 {
            let len = rng.range(512);
            (0..len).map(|_| rng.u32() as u8).collect()
        } else if iter % 3 == 1 {
            let (mut s, _) =
                build_stream(&t, bc, blocks, rng.next_u64(), 17 + rng.range(64), false);
            if !s.is_empty() {
                let flips = 1 + rng.range(8);
                for _ in 0..flips {
                    let idx = rng.range(s.len());
                    s[idx] ^= (1 + rng.range(255)) as u8;
                }
            }
            s
        } else {
            const BIAS: [u8; 8] = [0x00, 0x01, 0x10, 0x20, 0x40, 0x80, 0xFE, 0xFF];
            let len = rng.range(384);
            (0..len).map(|_| BIAS[rng.range(BIAS.len())]).collect()
        };
        verify_all_backends_lanes(
            &t,
            widths,
            per,
            blocks,
            &src,
            &format!("fuzz_{iter}_BC{bc}"),
        );
    }
}

#[test]
#[ignore = "benchmark"]
fn bcpack_throughput_compare() {
    let t = Tables::builtin().unwrap();
    #[cfg(target_arch = "x86_64")]
    let has_avx2 = std::arch::is_x86_feature_detected!("avx2");
    #[cfg(not(target_arch = "x86_64"))]
    let has_avx2 = false;
    println!("CPU features: avx2={has_avx2}");

    fn median_mbs(out_mb_per_trial: f64, trials: usize, mut f: impl FnMut()) -> f64 {
        let mut vals = Vec::with_capacity(trials);
        for _ in 0..trials {
            let t0 = std::time::Instant::now();
            f();
            vals.push(out_mb_per_trial / t0.elapsed().as_secs_f64());
        }
        vals.sort_by(f64::total_cmp);
        vals[trials / 2]
    }

    for &(mode_name, realistic) in &[
        ("Real-shaped compressible (~42-56% ratio)", true),
        ("High-entropy stress (~100-152% ratio)", false),
    ] {
        println!("\n=== {mode_name} (median of 5 trials, 1 core) ===");
        println!(
            "{:<4} | {:>7} | {:>10} | {:>10} | {:>10} | {:>10} | {:>8}",
            "Fmt", "Ratio", "Sc lanes", "AVX2 lanes", "Sc full", "SIMD full", "Speedup"
        );
        for &bc in &[1u8, 3, 4, 5, 6, 7] {
            let (block_sz, widths, per) = bc_params(bc);
            let blocks = 32768; // 256 KB (BC1/4) or 512 KB (BC3/5/6/7)
            let (src, _) = if realistic {
                build_stream(&t, bc, blocks, 0xABCD_0000 + u64::from(bc), 4096, true)
            } else {
                build_stream(&t, bc, blocks, 0x1234_5678 + u64::from(bc), 2048, false)
            };
            let mut dst = vec![0u8; blocks * block_sz];
            let mut rec = vec![0u8; blocks * widths.len() * per];
            let iters = 10usize;
            let out_mb = (blocks * block_sz * iters) as f64 / (1024.0 * 1024.0);

            decode(bc, &src, &mut dst, &t).unwrap();

            let sc_lanes_mbs = median_mbs(out_mb, 5, || {
                for _ in 0..iters {
                    let mut next = src.iter().copied();
                    lanes_all(&t, widths, per, blocks, |_| next.next(), &mut rec).unwrap();
                    std::hint::black_box(&rec);
                }
            });

            let avx2_lanes_mbs = if has_avx2 {
                #[cfg(target_arch = "x86_64")]
                {
                    median_mbs(out_mb, 5, || {
                        for _ in 0..iters {
                            unsafe { lanes_avx2_all(&t, widths, per, blocks, &src, &mut rec) }
                                .unwrap();
                            std::hint::black_box(&rec);
                        }
                    })
                }
                #[cfg(not(target_arch = "x86_64"))]
                {
                    0.0
                }
            } else {
                0.0
            };

            let sc_full_mbs = median_mbs(out_mb, 5, || {
                for _ in 0..iters {
                    decode_impl(bc, &src, &mut dst, &t, false).unwrap();
                    std::hint::black_box(&dst);
                }
            });

            let simd_full_mbs = median_mbs(out_mb, 5, || {
                for _ in 0..iters {
                    decode(bc, &src, &mut dst, &t).unwrap();
                    std::hint::black_box(&dst);
                }
            });

            let ratio = 100.0 * src.len() as f64 / dst.len() as f64;
            println!(
                "BC{bc:<2} | {:>6.1}% | {:>8.1}/s | {:>8.1}/s | {:>8.1}/s | {:>8.1}/s | {:>7.2}x",
                ratio,
                sc_lanes_mbs,
                avx2_lanes_mbs,
                sc_full_mbs,
                simd_full_mbs,
                simd_full_mbs / sc_full_mbs,
            );
        }
    }
}
