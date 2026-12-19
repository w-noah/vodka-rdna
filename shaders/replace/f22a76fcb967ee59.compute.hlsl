// f22a76fcb967ee59, compute: ScreenProbes_TraceRays_RayBinning_BVH_Mixed_ShaderBinning_WithFar.
//
// From VODKA v0.7.7 (github.com/skuza-oss/vodka, GPL-3.0-or-later). Modified for vodka-rdna on 2026-12-18: what only
// a committed triangle hit has is read behind the test for one (apps/larp/src/guarded.rs).
//
// The layer's translation of the console program with its query sites as host ray queries (the translator's
// substitution of the walks, emit/sites.rs, by the program's entry in emit/sites/table.rs), turned into
// HLSL (dxil-spirv, then SPIRV-Cross) with its bindings restored as
// the translation makes them (README "Bindings"): heap views through ResourceDescriptorHeap typed as the
// translation's handles, at the slots it reads from the table lists (t252 space1), with this host's view
// heap clamps (null slot 999999); user data b0 space0, 16 dwords as the translation without a table entry
// numbers them (the substituted translation numbers every dword the code reads the same); each RayQuery
// with the flags the DXIL allocates it with; [WaveSize(32)] [numthreads(32, 1, 1)]; the structure views in
// f22a76fcb967ee59.compute.views (view 0 at t248 space1, table at root parameter 1 dword 8; view 1 at t249
// space1, table at root parameter 1 dword 24; view 2 at t250 space1, table at root parameter 1 dword 48).
// Every name is a number of the decompile. Each TraceRayInline is marked with its site.
//
// The stop. Each console walk counts the passes of the wave's loop in a scalar from 0 at E (s43 / s44 / s42 /
// s36 / s23 at sites 1-5) and leaves where the count has reached the cap s32, T5 +0x1c0 byte 0x78
// (`s_buffer_load_dword` at 0x608; _cap here), which the title sets to 0xFFFF: `s_cmp_le_u32 s32, count` at
// 0xa74 / 0x31c4 / 0x3bcc, `s_cmp_gt_u32` going on at 0x18fc / 0x24ac. Each Proceed loop counts the candidates
// it is entered for from 0 and, before a candidate's body, ends the query (Abort) and leaves where _cap <= the
// count; the translation's flags at the loop's exits (_4433 / _4439 / _4440 / _4449 / _4452 and _3971 / _3975 /
// _3979 / _3983 / _3987) take there the values of the loop's own end. The code after X gets what the walk gives
// it there:
// - Sites 1, 4, 5 leave a cap flag (v45 / v49 / v51, all ones at the cap, else 0), which the code after X reads
//   (site 1 at 0x1234, 0x131c, 0x139c; site 4 at 0x3824; site 5 at 0x422c): _capped1 / _capped4 / _capped5. At
//   site 1 a capped lane takes the loads (as a hit does) with v18 = 0x3ff, which sends it to site 4, and keeps
//   v19 = v22 = -1, v23 = -1.0, v24 = 0; at sites 4-5 a capped lane takes the inside test as a hit does, with
//   the committed t (10000.0 where nothing committed).
// - Sites 2-3 leave the count in v25, which the code after the pair tests against the cap (0x2ca4): _count23,
//   site 3's loop's count where site 3 ran, else site 2's; the test and the capped paths after it are the
//   translation's.
// - The committed hit is the query's as it stands. Where a capped lane committed nothing, the record index the
//   console forms from the instance at pointer 0 (v39, 0x1324) is 0 here; it is read only on lanes that hit and
//   were not capped (0x38f4).
// A pass of the console's walk is a node visit and a pass of the loop a candidate, and a ray has no more
// candidates than node visits: the host's stop never ends a ray the console's would not have ended, and may let
// one go on that the console's would have ended.
//
// Optimised for the host, one kind of change at a time:
// - Slots. Each table entry's slot is read from its list (t252) once, with its heap index and, for a raw view, its
//   shift (t253), at the nearest point that dominates every use (in the innermost block that holds the uses, before
//   the statement that holds the first), and the handle is used again at the console's reads of the entry; the list
//   does not change within a dispatch (larp-gpu draw.rs, table_lists): 15 entries (slot_T<n>_<k>, the descriptor
//   at byte 0x<k> of T<n>), T5 +0x0, 0x40, 0x80, 0xa0, 0xe0, 0x100, 0x120, 0x140, 0x160, 0x180, 0x1c0 (each loaded
//   once by the console code, `s_load_dwordx4` at 0x60, 0x28, 0x310, 0x140, 0xb4, 0x4f74, 0x47ac, 0x4f3c, 0x4e48,
//   0x4e58, 0x278) and T4 +0xe0, 0x260, 0x380, 0xec0 (0xac, 0x5f8, 0x3ec, 0x4954). The translation read the slots 44
//   times and the shifts 20.
// - Lanes. Two first-lane reads become the lane's own value: v0 (read at 0x58 and 0x70, the thread's index in its
//   group of 32, one wave), which the translation built from the first lane's index and kept only above bit 5 (0 in a
//   group of 32); and the probe-list word _103, read at an index that is the same for the whole wave
//   (`buffer_load_format_x` at 0x38, descriptor s[0:3], index v5 = s8 at 0x24) and taken into s6 by the console
//   (`v_readfirstlane_b32` at 0x48). Stays: the first-lane read, the sum and the ballot of the loop at the end, the
//   title's add of each bin's count once per wave (`v_readfirstlane_b32 s9, v16` at 0x4f90, the DPP sum after it,
//   `buffer_atomic_add` from the first lane): the bin (_3652 here) differs between lanes.
// - Floats. Nothing changed: the translation handles NaN and infinity around no min, max or conversion here. What
//   stays, and why: the select before each min and max (`v_min_f32` at 0x350, 0x2030, 0x2ac0, 0x3694, 0x409c;
//   `v_max_f32` at 0x4558, 0x4610, 0x46cc, 0x476c) takes the console's sign of a zero where both operands are zero,
//   not a NaN or an infinity; the conversions to integers are plain casts; the conversion of the stored t to a 16-bit
//   float, in integer arithmetic (`v_cvt_f16_f32` of v23 at 0x4df4), rounds as the console does, and its input can be infinite (t max is
//   made from the title's data, 1 / a count it loads); the tests of the origin and direction for NaN before each
//   TraceRayInline are the query's guard, and the listing does not show every ray component ordered and t min <=
//   t max; the legacy multiplies (110 `v_mul_legacy_f32` in the listing; here a select of 0 where an operand is 0)
//   were not read operand by operand for infinity, NaN and a zero's sign.
// - Bounds. Each clamp of a heap index or buffer offset is replaced by its reason where the code shows one:
//   - the list offsets ((ud + K) >> 5) << 2: below 2^29 for every ud, so their clamp never acted (15);
//   - a constant byte offset plus the view's shift, a dword of t253 read inside it (0, 4, 8 or 12), as the console's
//     `s_buffer_load` at constant offsets (0x174-0x1bc (T5 +0xa0) and 0x41c on (T4 +0x380)): no wrap and below the
//     clamp (35);
//   - the probe word's halves are masked (_137 / _136: `v_and_b32 v6, 0xffff, v0` at 0x84, `v_lshrrev_b32 v5, 16, v0`
//     at 0x8c): the probe record's byte offset (w & 0xffff) * 12 (`buffer_load_dwordx3` at 0x108) and the probe index
//     _175 = ((w & 0xffff) << 7) + (w >> 16) (0xbc), at most 8,454,015, and 3 * that + 2 (0x4eb0), are below 2^27:
//     the loads at T4 +0xe0 (0x110) and T5 +0x80 (0x31c), the stores at T5 +0x160 (0x4f04-0x4f14), T5 +0x180 (0x4f1c)
//     and T5 +0x140 (0x4f5c) have no bound;
//   - the record bin _2132 = v39 & 0x3fff (0x38f4): its record's byte offset at T4 +0x260 (0x3908) has none.
//   Not established, so the clamp stays:
//   - the heap index of each list dword, min(slot, 999999) (15, once each): the list holds a null slot for an entry
//     the title did not set and anything past the table's own entries, and a word with bit 31 set is a constant
//     view's (T5 +0x1c0 tests it), so the word is not in range by construction;
//   - the shifts' index into t253, min(slot, 2097151) (5): t253 is a root view of the layer's, which has no bounds of
//     its own;
//   - the constant view in place, base_T5_1c0 + K (13): the base is the host's offset of the title's constants in the
//     heap view;
//   - the reads of T4 +0x380 at (i << 4) + K in the loops over its entries (16): the title's stop is a count it loads
//     (`s_buffer_load_dword` at 0x4d0, 0x43d8, 0x4900), not a bound;
//   - the record read at T4 +0x260 [contribution + geometry] in the candidate bodies (3; console 0xf98, 0x1e14,
//     0x29c4): 24 bits each, times 116, may pass 2^31;
//   - the bin's add at T5 +0x100 (`buffer_atomic_add` at 0x509c): the bin is not a masked value on every path to it;
//   - the typed indices of the probe-list reads (the group + user data dword 8 for _103; (_103 & 0x7ffffff) + the
//     lane after it, which may pass 2^27 - 1 by up to 31), and the stores at T5 +0x120 (0x4800) and T4 +0xec0
//     (0x4ac4, 0x4bbc, 0x4cbc, 0x4dac) at indices made from loaded counts.
//
// The reading of the sites (the comments of the program's entry in emit/sites/table.rs):
//
// CS_ScreenProbes_TraceRays_RayBinning_BVH_Mixed_ShaderBinning_WithFar (wave32, 64-bit node
// tests). A lane is one ray of a screen probe: its origin the probe's position, its direction
// decoded from the ray's word, t max from a cascade search (10000 when negative). Lanes outside
// a sphere trace the structure at s5-table +0x20 alone (site 1); the others trace the one at
// +0x60 (site 2) and, where that commits nothing, the +0x20 one again from where the ray leaves
// the sphere with what is left of t max (site 3). Sites 1 to 3 are closest-hit searches that
// cull back faces, with the instance's flags and the triangle's opaque bit deciding opacity as
// D3D12 does; a non-opaque candidate goes to a body that reads a record of a title buffer at the
// candidate instance's contribution plus its geometry index and decides by its flag bits whether
// to commit, keeping the nearest t of some rejected classes (some with the instance's ID or a
// word of the record index and primitive index) in registers of its own for the code after X.
// After sites 1 to 3 the code reads the committed instance's contribution and index and the
// triangle's geometry and primitive (by the pointer's kind). Then, on the lanes with no hit, the
// structure at +0xc0 is traced (site 4), and on the lanes site 2 hit, the same structure again
// (site 5): both with every triangle non-opaque and no culling, a body inside one block that
// keeps the nearest front face's t and commits a back face, as 3592's site 7.
//
// Site 1 (entry 0x8b0):
//   Outside the sphere: view at table +0x20 (s[20:23], loaded at 0x600); the root pointer
//   loaded at 0x7e8 from header +48. Entered at 0x8b0 (from 0x8a0); 0x8a8, which puts EXEC
//   back, only by the back edge from 0x120c (and from a block nothing reaches); leaves to
//   0x1210, which puts back the EXEC saved before the walk. Node test at 0xb1c. Instance
//   mask: +48 against 0xda000000 (0xc5c). The cull multiplier at 0xdd0 is 1: cull back
//   faces. The opacity bits are the instance's flags (0xdc8) and the triangle's opaque bit
//   decides with them (0xeb4, 0xedc), as D3D12 does: no opacity flag; an opaque triangle
//   commits without the body. A triangle is taken at 0 <= t < t max (0xe64, 0xe74). The
//   body runs from 0xee4 to the select at 0x109c, which commits where v59 is all ones.
//   Committed: triangle pointer v30 and instance pointer v31 (0 before the walk), t max
//   v28, hit kind v29, the barycentrics v17 and v27 (0 before the walk); v45 is all ones
//   when the iteration cap was reached. The candidate: t v44, triangle pointer v20,
//   instance pointer v22 (its hit kind, v55, only the select at J reads: the body
//   decides by the record alone). The body reads the candidate instance's +52, +60 and
//   +48 and its triangle's +48; after X the code reads the committed instance's +52, +60
//   (three times) and +112 and the triangle's +48 (twice) and +52 or +56.
//
// Site 2 (entry 0x1738):
//   Inside the sphere: view at table +0x60 (s[24:27], loaded at 0x1620); the root pointer
//   loaded at 0x16c4. Entered at 0x1738 (from 0x172c); 0x1730 only by the back edge from
//   0x21ac; leaves to 0x21b0, which puts EXEC back. Node test at 0x1994. Mask 0xda
//   (0x1ad4); cull back faces (0x1c50); opacity as site 1 (0x1c48, 0x1d34, 0x1d5c). The
//   body runs from 0x1d64 to the select at 0x203c (v68 all ones commits). Committed:
//   triangle pointer v35, instance pointer v36, t max v37, hit kind v30, barycentrics v33
//   and v34, iteration count v25. The candidate: t v52, triangle pointer v17, instance
//   pointer v26. The body reads the candidate instance's +52, +60 (twice) and +48
//   (twice), its triangle's +48 and +52 or +56. With the next site a pair: its loads after
//   X are those after both.
//
// Site 3 (entry 0x22e8):
//   The structure of site 1 again, on the lanes the previous site committed nothing, from
//   where the ray leaves the sphere: the view load of site 1; the root pointer loaded at
//   0x2280. Entered at 0x22e8 (from 0x22dc); 0x22e0 only by the back edge from 0x2c3c;
//   leaves to 0x2c40, which puts EXEC back. Node test at 0x2544. Mask 0xda (0x2684); cull
//   back faces (0x2800); opacity as site 1 (0x27f8, 0x28e4, 0x290c). The body runs from
//   0x2914 to the select at 0x2acc (v60 all ones commits); it starts from the registers
//   the previous site's body kept. Committed as the previous site (entering with its
//   hit kind and barycentrics), t max v26. The candidate: t v49, triangle pointer v27,
//   instance pointer v28. The body reads the candidate instance's +52, +60
//   and +48 and its triangle's +48.
//
// Site 4 (entry 0x2ff0):
//   The structure at table +0xc0 (s[20:23], loaded at 0x2ef4) from the probe's position,
//   on the lanes with no hit; the root pointer loaded at 0x2f6c. Entered at 0x2ff0 (from
//   0x2fe4); 0x2fe8 only by the back edge from 0x3814; leaves to 0x3818, which puts EXEC
//   back. Node test at 0x329c. Instance mask: any bit of +48's top byte (0x3404): 0xff. The
//   cull multiplier at 0x357c is 0: no culling. The opacity bits are the constant 2
//   (0x3580): force non-opaque. A triangle is taken at 0 <= t < t max (0x361c, 0x362c).
//   The non-opaque path is code inside one block: it keeps the nearest front face's t in
//   v28 and commits a back face. The body runs from 0x3694 to the select at 0x36b0, which
//   takes the candidate's triangle pointer where the hit kind v50 is not 0xfe. Before the
//   body the walk has the kind from the denominator's sign in v50 and the instance's
//   counter-clockwise bit in v52, which the body XORs together. Committed: triangle
//   pointer v31, t max v16, cap flag v49. The candidate: t v46, the kind v50, the bit v52
//   (0: the query's front face holds the instance's winding), triangle pointer v29.
//   Nothing reads structure memory outside the walk but the root.
//
// Site 5 (entry 0x39f8):
//   The structure of site 4 again, on the lanes site 2 hit: the view load of site 4; the
//   root pointer loaded at 0x3974. Entered at 0x39f8 (from 0x39ec); 0x39f0 only by the back
//   edge from 0x421c; leaves to 0x4220, which puts EXEC back. Node test at 0x3ca4. Mask
//   0xff (0x3e0c); no culling (0x3f88); force non-opaque (0x3f8c). As site 4: the body,
//   from 0x409c to the select at 0x40b8, keeps the nearest front face's t in v30 and
//   commits where the hit kind v52 is not 0xfe, a back face; it XORs the instance's
//   counter-clockwise bit v54 into the kind from the denominator's sign v52 itself.
//   Committed: triangle pointer v33, t max v28, cap flag v51. The candidate: t v48, the
//   kind v52, the bit v54 (0), triangle pointer v31.

static uint _587;

ByteAddressBuffer table_lists : register(t252, space1);
ByteAddressBuffer view_shifts : register(t253, space1);
cbuffer _42_44 : register(b0, space0)
{
    float4 _44_m0[4] : packoffset(c0);
};

// The host top level of structure view 0 (table at root parameter 1, dword 8; sites 1, 3).
uniform RaytracingAccelerationStructure _36 : register(t248, space1);
// The host top level of structure view 1 (table at root parameter 1, dword 24; site 2).
uniform RaytracingAccelerationStructure _37 : register(t249, space1);
// The host top level of structure view 2 (table at root parameter 1, dword 48; sites 4, 5).
uniform RaytracingAccelerationStructure _38 : register(t250, space1);

// The views the code takes from the view heap by index, typed as the translation's handles.
Buffer<float4> heap_Buffer_float4(uint i) { Buffer<float4> r = ResourceDescriptorHeap[i]; return r; }
ByteAddressBuffer heap_ByteAddressBuffer(uint i) { ByteAddressBuffer r = ResourceDescriptorHeap[i]; return r; }
RWBuffer<float4> heap_RWBuffer_float4(uint i) { RWBuffer<float4> r = ResourceDescriptorHeap[i]; return r; }
RWByteAddressBuffer heap_RWByteAddressBuffer(uint i) { RWByteAddressBuffer r = ResourceDescriptorHeap[i]; return r; }

static uint3 gl_WorkGroupID;
static uint gl_LocalInvocationIndex;
struct SPIRV_Cross_Input
{
    uint3 gl_WorkGroupID : SV_GroupID;
    uint gl_LocalInvocationIndex : SV_GroupIndex;
};

groupshared uint _48[512];
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1183;
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1492;
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1618;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1984;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _2174;

void comp_main()
{
    uint4 _61 = asuint(_44_m0[2u]);
    // v0 (0x58, 0x70): the thread's index in its group of 32, which is one wave.
    uint _73 = WaveGetLaneIndex();
    uint4 _78 = asuint(_44_m0[1u]);
    uint _79 = _78.y;
    uint _110 = _78.x;
    // Each table entry's slot is read once from its list (t252), where its uses meet: `slot_T<n>_<k>` the dword
    // for the descriptor at byte 0x<k> of the table at user SGPR s<n> (T5 = s5, T4 = s4, as the header names
    // them), `view_` its heap index, `shift_` its raw view's shift (t253), `base_` a constant view's byte offset in
    // the heap view where its constants lie in place.
    uint slot_T5_40 = table_lists.Load<uint>(((_79 + 64u) >> 5u) << 2u);
    uint view_T5_40 = min(slot_T5_40, 999999u);
    // A word read at the same index for the whole wave (`buffer_load_format_x` at 0x38: descriptor s[0:3], index v5 = s8
    // at 0x24), which the console takes into s6 (`v_readfirstlane_b32` at 0x48).
    uint _103 = asuint(heap_Buffer_float4(view_T5_40).Load(min((gl_WorkGroupID.x + _61.x), 134217727u)).x);
    uint _136;
    uint _137;
    if (((_103 >> 27u) + 4294967295u) >= _73)
    {
        uint slot_T5_0 = table_lists.Load<uint>((_79 >> 5u) << 2u);
        uint view_T5_0 = min(slot_T5_0, 999999u);
        uint _131 = asuint(heap_Buffer_float4(view_T5_0).Load(min(((_103 & 134217727u) + _73), 134217727u)).x);
        _136 = _131 >> 16u;
        _137 = 65535u & _131;
    }
    else
    {
        _136 = 4294967295u;
        _137 = 4294967295u;
    }
    uint _3652;
    if (4294967295u != _137)
    {
        uint _175 = (_137 << 7u) + _136;
        uint _176 = _137 * 12u;
        uint slot_T5_e0 = table_lists.Load<uint>(((_79 + 224u) >> 5u) << 2u);
        uint view_T5_e0 = min(slot_T5_e0, 999999u);
        uint shift_T5_e0 = view_shifts.Load<uint>((min((min(slot_T5_e0, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0);
        uint _178 = _176 + shift_T5_e0;
        uint _182 = _178 >> 2u;
        float3 _193 = asfloat(uint3(heap_ByteAddressBuffer(view_T5_e0).Load<uint>(_182 * 4 + 0), heap_ByteAddressBuffer(view_T5_e0).Load<uint>((_182 + 1u) * 4 + 0), heap_ByteAddressBuffer(view_T5_e0).Load<uint>((_182 + 2u) * 4 + 0)));
        uint _195 = asuint(_193.x);
        float _196 = _193.y;
        uint _197 = asuint(_196);
        uint slot_T4_e0 = table_lists.Load<uint>(((_110 + 224u) >> 5u) << 2u);
        uint view_T4_e0 = min(slot_T4_e0, 999999u);
        uint _203 = asuint(heap_Buffer_float4(view_T4_e0).Load(_175).x);
        uint _3492;
        uint _3493;
        uint _3494;
        uint _3495;
        uint _3496;
        uint _3497;
        uint _3498;
        uint _3499;
        uint _3500;
        uint _3501;
        uint _3502;
        uint _3503;
        uint _3504;
        uint _3505;
        uint _3506;
        uint _3507;
        if ((!(0.0f <= _196)) || (1073741823u < _203))
        {
            _3492 = _197;
            _3493 = 31u;
            _3494 = 65535u;
            _3495 = 0u;
            _3496 = 4294967295u;
            _3497 = 4294967295u;
            _3498 = 0u;
            _3499 = 0u;
            _3500 = 4294967295u;
            _3501 = 3212836864u;
            _3502 = 0u;
            _3503 = 0u;
            _3504 = 0u;
            _3505 = 0u;
            _3506 = 0u;
            _3507 = 0u;
        }
        else
        {
            uint _234 = _195 >> 26u;
            float _238 = 0.5f + float((_195 >> 13u) & 8191u);
            float _240 = 0.5f + float(8191u & _195);
            uint slot_T5_a0 = table_lists.Load<uint>(((_79 + 160u) >> 5u) << 2u);
            uint view_T5_a0 = min(slot_T5_a0, 999999u);
            uint shift_T5_a0 = view_shifts.Load<uint>((min((min(slot_T5_a0, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0);
            uint _241 = 76u + shift_T5_a0;
            float _249 = asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_241));
            uint _250 = 80u + shift_T5_a0;
            float _258 = asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_250));
            uint _259 = 40u + shift_T5_a0;
            uint _268 = 44u + shift_T5_a0;
            uint _277 = 48u + shift_T5_a0;
            float _286 = _258 + _258;
            float _287 = _249 + _249;
            float _288 = (-0.0f) - _286;
            float _290 = mad(_288, _238, 1.0f);
            float _292 = mad(_287, _240, -1.0f);
            float _295 = mad(asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_259)), _292, mad(_290, asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_268)), asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_277))));
            uint _296 = 16u + shift_T5_a0;
            uint _304 = 20u + shift_T5_a0;
            uint _313 = 24u + shift_T5_a0;
            uint _322 = 28u + shift_T5_a0;
            uint _331 = 32u + shift_T5_a0;
            uint _339 = 36u + shift_T5_a0;
            float _348 = _295 * _196;
            bool _350 = _196 == 0.0f;
            float _352 = ((_295 == 0.0f) || _350) ? 0.0f : _348;
            float _355 = mad(asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_296)), _292, mad(_290, asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_304)), asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_313))));
            float _356 = mad(asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_322)), _292, mad(_290, asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_331)), asfloat(heap_ByteAddressBuffer(view_T5_a0).Load<uint>(_339))));
            float _360 = _355 * _196;
            float _363 = ((_355 == 0.0f) || _350) ? 0.0f : _360;
            float _364 = _356 * _196;
            float _367 = ((_356 == 0.0f) || _350) ? 0.0f : _364;
            float _370 = mad(0.0002441704273223876953125f, float((_203 >> 13u) & 8191u), -1.0f);
            float _373 = mad(0.0002441704273223876953125f, float(8191u & _203), -1.0f);
            uint _375 = 2147483647u & asuint(_370);
            float _378 = 1.0f - abs(_373);
            float _381 = _378 - abs(_370);
            float _383 = 1.0f - abs(_381);
            bool _386 = (0.0f < _383) || (0.0f > _383);
            float _387 = 1.0f / _383;
            float _392 = asfloat(_375) - asfloat(2147483647u & asuint(_373));
            float _400 = asfloat(_386 ? asuint(mad(asfloat(_386 ? asuint(_392) : 65535u), asfloat(_386 ? asuint(_387) : 0u), 1.0f)) : 65535u);
            float _401 = 0.785398185253143310546875f * _400;
            float _407 = asfloat(_386 ? asuint((_400 == 0.0f) ? 0.0f : _401) : 0u);
            float _408 = 0.15915493667125701904296875f * _407;
            float _412 = (-0.0f) - _383;
            float _419 = sqrt(mad(_412, _383, 2.0f));
            float _420 = (-0.0f) - trunc((_407 == 0.0f) ? 0.0f : _408);
            float _421 = mad(_407, 0.15915493667125701904296875f, _420);
            float _423 = _421 - round(_421);
            float _425 = (_421 == 0.0f) ? _421 : _423;
            float _426 = _425 * 6.283185482025146484375f;
            float _429 = abs(_425);
            float _432 = (_429 == 0.25f) ? 0.0f : cos(_426);
            float _434 = _419 * _383;
            float _438 = ((_419 == 0.0f) || (_383 == 0.0f)) ? 0.0f : _434;
            float _440 = mad(_412, _383, 1.0f);
            uint _442 = 4u & _234;
            float _446 = (_429 == 0.5f) ? 0.0f : sin(_426);
            bool _448 = 0u == _442;
            float _452 = (-0.0f) - abs(_432);
            float _453 = (0.0f > _373) ? _452 : asfloat(2147483647u & asuint(_432));
            float _456 = _453 * _438;
            bool _458 = _438 == 0.0f;
            float _460 = ((_453 == 0.0f) || _458) ? 0.0f : _456;
            uint _461 = asuint(_460);
            float _464 = (-0.0f) - abs(_446);
            float _465 = (0.0f > _370) ? _464 : asfloat(2147483647u & asuint(_446));
            float _468 = _465 * _438;
            float _471 = ((_465 == 0.0f) || _458) ? 0.0f : _468;
            uint _472 = asuint(_471);
            float _475 = (-0.0f) - abs(_440);
            float _476 = (0.0f > _381) ? _475 : asfloat(2147483647u & asuint(_440));
            uint _477 = asuint(_476);
            bool _478 = 50331648u == (117440512u & asuint(_193.z));
            uint _551;
            uint slot_T5_1c0 = table_lists.Load<uint>(((_79 + 448u) >> 5u) << 2u);
            bool inplace_T5_1c0 = (slot_T5_1c0 >> 31u) != 0u;
            uint view_T5_1c0 = min((inplace_T5_1c0 ? 606783u : slot_T5_1c0), 999999u);
            uint base_T5_1c0 = inplace_T5_1c0 ? (slot_T5_1c0 << 4u) : 0u;
            if (_448 ? (!_478) : true)
            {
                _551 = 0u;
            }
            else
            {
                uint slot_T5_80 = table_lists.Load<uint>(((_79 + 128u) >> 5u) << 2u);
                uint view_T5_80 = min(slot_T5_80, 999999u);
                float4 _496 = heap_Buffer_float4(view_T5_80).Load(_175);
                float _497 = _496.x;
                uint _521 = min((base_T5_1c0 + 272u), 2147483584u) >> 2u;
                float4 _534 = asfloat(uint4(heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(_521 * 4 + 0), heap_ByteAddressBuffer(view_T5_1c0).Load<uint>((_521 + 1u) * 4 + 0), heap_ByteAddressBuffer(view_T5_1c0).Load<uint>((_521 + 2u) * 4 + 0), heap_ByteAddressBuffer(view_T5_1c0).Load<uint>((_521 + 3u) * 4 + 0)));
                float _535 = _534.x;
                float _539 = _534.y - _535;
                float _542 = mad(_539, clamp(mad(_497, _534.z, _534.w), 0.0f, 1.0f), _535);
                uint _545 = asuint(_542) | asuint(_497);
                _551 = asuint(((_545 & 2147483647u) == 0u) ? asfloat(_545) : min(_542, _497));
            }
            float _562 = asfloat(((119u < _136) && (1u == (1u & _234))) ? ((_448 && _478) ? 1034147594u : 1017370378u) : _551);
            uint _628;
            uint _629;
            uint _630;
            if (0.0f == _562)
            {
                float _564 = _367 * _367;
                bool _565 = _367 == 0.0f;
                float _598 = rsqrt(mad(_352, _352, mad(_363, _363, _565 ? 0.0f : _564)));
                float _599 = _363 * _598;
                bool _601 = _598 == 0.0f;
                float _603 = ((_363 == 0.0f) || _601) ? 0.0f : _599;
                float _604 = _367 * _598;
                float _606 = (_565 || _601) ? 0.0f : _604;
                float _607 = _352 * _598;
                float _610 = ((_352 == 0.0f) || _601) ? 0.0f : _607;
                float _611 = (-0.0f) - asfloat(uint2(_587, heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(((min((base_T5_1c0 + 96u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y;
                float _612 = _603 * _611;
                bool _614 = _611 == 0.0f;
                float _618 = _606 * _611;
                float _623 = _610 * _611;
                _628 = asuint(((_603 == 0.0f) || _614) ? 0.0f : _612);
                _629 = asuint(((_606 == 0.0f) || _614) ? 0.0f : _618);
                _630 = asuint(((_610 == 0.0f) || _614) ? 0.0f : _623);
            }
            else
            {
                _628 = 0u;
                _629 = 0u;
                _630 = 0u;
            }
            float _653 = mad(_562, _476, _352);
            float _658 = mad(_562, _460, _363) + asfloat(_628);
            uint _659 = asuint(_658);
            float _661 = mad(_562, _471, _367) + asfloat(_629);
            uint _662 = asuint(_661);
            float _664 = _653 + asfloat(_630);
            uint _665 = asuint(_664);
            uint slot_T4_380 = table_lists.Load<uint>(((_110 + 896u) >> 5u) << 2u);
            uint view_T4_380 = min(slot_T4_380, 999999u);
            uint shift_T4_380 = view_shifts.Load<uint>((min((min(slot_T4_380, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0);
            uint _666 = 1200u + shift_T4_380;
            uint _675 = 1204u + shift_T4_380;
            uint _684 = 1208u + shift_T4_380;
            uint _693 = 1212u + shift_T4_380;
            float _701 = asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_693));
            uint _702 = 1292u + shift_T4_380;
            uint _712 = asuint(mad(_701, _658, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_666))));
            uint _716 = asuint(mad(_701, _661, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_675))));
            uint _719;
            uint _725;
            _719 = 0u;
            _725 = asuint(mad(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_702)), _664, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_684))));
            bool _3967;
            bool _4432;
            uint _717 = 0u;
            uint _721 = _712;
            uint _723 = _716;
            float _727;
            float _730;
            float _733;
            bool _739;
            for (;;)
            {
                _727 = asfloat(_721);
                _730 = asfloat(_723);
                _733 = asfloat(_725);
                _739 = (abs(_727) > 1.0f) ? false : ((abs(_730) > 1.0f) ? false : (!(abs(_733) > 1.0f)));
                uint _768;
                if (_739)
                {
                    _768 = 0u;
                }
                else
                {
                    uint _755 = 1836u + shift_T4_380;
                    _768 = ((asuint(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_755))) + 4294967295u) > _719) ? 4294967295u : 0u;
                }
                if (4294967295u == _768)
                {
                    uint _720 = _719 + 1u;
                    uint _3427 = _720 << 4u;
                    uint _3428 = _3427 + 1200u;
                    uint _3429 = _3427 + 1292u;
                    uint _3445 = _3428 + shift_T4_380;
                    uint _3453 = _3428 + 4u;
                    uint _3454 = _3453 + shift_T4_380;
                    uint _3462 = _3428 + 8u;
                    uint _3463 = _3462 + shift_T4_380;
                    uint _3471 = _3428 + 12u;
                    uint _3472 = _3471 + shift_T4_380;
                    float _3479 = asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3472 < shift_T4_380) ? _3471 : _3472), 2147483584u) >> 2u) * 4 + 0));
                    uint _3480 = _3429 + shift_T4_380;
                    uint _718 = _717 + 1u;
                    if (_718 < 4096u)
                    {
                        _717 = _718;
                        _719 = _720;
                        _721 = asuint(mad(_3479, _658, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3445 < shift_T4_380) ? _3428 : _3445), 2147483584u) >> 2u) * 4 + 0))));
                        _723 = asuint(mad(_3479, _661, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3454 < shift_T4_380) ? _3453 : _3454), 2147483584u) >> 2u) * 4 + 0))));
                        _725 = asuint(mad(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3480 < shift_T4_380) ? _3429 : _3480), 2147483584u) >> 2u) * 4 + 0)), _664, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3463 < shift_T4_380) ? _3462 : _3463), 2147483584u) >> 2u) * 4 + 0))));
                        continue;
                    }
                    else
                    {
                        _4432 = true;
                        _3967 = false;
                        break;
                    }
                }
                else
                {
                    _4432 = false;
                    _3967 = true;
                    break;
                }
            }
            bool _3965;
            uint _4001;
            uint _4011;
            uint _4021;
            uint _4031;
            uint _4041;
            uint _4051;
            uint _4061;
            uint _4071;
            uint _4081;
            uint _4091;
            uint _4101;
            uint _4111;
            uint _4121;
            uint _4131;
            uint _4141;
            uint _4151;
            if (_3967)
            {
                float _770 = mad(_730, 0.5f, 0.5f);
                float _772 = mad(_727, 0.5f, 0.5f);
                uint _773 = asuint(_772);
                float _774 = mad(_733, 0.5f, 0.5f);
                bool _775 = 1.0f < _770;
                bool _776 = 1.0f < _772;
                bool _777 = 1.0f < _774;
                uint _807;
                if (_775 ? false : (_776 ? false : (!_777)))
                {
                    _807 = 8u & _234;
                }
                else
                {
                    _807 = asuint(asfloat(uint2(_587, heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(((min((base_T5_1c0 + 160u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y);
                }
                uint _927;
                uint _928;
                if (_775 || (_776 || _777))
                {
                    _927 = _807;
                    _928 = _773;
                }
                else
                {
                    bool _810 = 0.0f <= _772;
                    bool _811 = 0.0f <= _770;
                    bool _812 = 0.0f <= _774;
                    bool _813 = 0u != _807;
                    uint _896;
                    uint _897;
                    if (_810 ? (_811 ? (_812 ? (!_813) : true) : true) : true)
                    {
                        _896 = _807;
                        _897 = _773;
                    }
                    else
                    {
                        uint _834 = 1032u + shift_T4_380;
                        float _865 = asfloat(heap_ByteAddressBuffer(view_T5_1c0).Load<uint>((min((base_T5_1c0 + 160u), 2147483584u) >> 2u) * 4 + 0));
                        uint _868 = 1052u + (uint(int(float(_719))) << 4u);
                        uint _870 = _868 + shift_T4_380;
                        float _877 = asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_870 < shift_T4_380) ? _868 : _870), 2147483584u) >> 2u) * 4 + 0));
                        float _879 = 3.4641015529632568359375f * _865;
                        float _882 = (_865 == 0.0f) ? 0.0f : _879;
                        float _884 = 1.0f / float(asuint(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_834))));
                        float _885 = _882 * _877;
                        float _889 = ((_882 == 0.0f) || (_877 == 0.0f)) ? 0.0f : _885;
                        float _890 = _889 * _884;
                        _896 = asuint(((_889 == 0.0f) || (_884 == 0.0f)) ? 0.0f : _890);
                        _897 = asuint(_882);
                    }
                    uint _4430;
                    uint _4431;
                    if (_810 && (_811 && (_812 && _813)))
                    {
                        _4430 = _896;
                        _4431 = _897;
                    }
                    else
                    {
                        _4430 = asuint(asfloat(uint2(_587, heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(((min((base_T5_1c0 + 160u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y);
                        _4431 = _897;
                    }
                    _927 = _4430;
                    _928 = _4431;
                }
                float _929 = _658 * _658;
                // The walks' iteration cap s32 = T5 +0x1c0 byte 0x78 (`s_buffer_load_dword` at 0x608), which the title sets to 0xFFFF.
                uint _cap = asuint(asfloat(uint3(_587, _587, heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(((min((base_T5_1c0 + 112u), 2147483584u) >> 2u) + 2u) * 4 + 0))).z);
                uint _979 = 1992u + shift_T4_380;
                float _987 = asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_979));
                uint _993 = (_659 >> 23u) & 255u;
                bool _999 = _993 == 255u;
                bool _1000 = (_659 & 8388607u) == 0u;
                uint _1007 = _999 ? 9u : ((_993 == 0u) ? (_1000 ? 6u : 7u) : 8u);
                uint _1016 = ((!_1000) && _999) ? uint((_659 & 4194304u) != 0u) : (((_659 >> 31u) != 0u) ? (11u - _1007) : _1007);
                bool _1019 = ((3u >> _1016) & 1u) != 0u;
                uint _1021 = (_662 >> 23u) & 255u;
                bool _1025 = _1021 == 255u;
                bool _1026 = (_662 & 8388607u) == 0u;
                uint _1031 = _1025 ? 9u : ((_1021 == 0u) ? (_1026 ? 6u : 7u) : 8u);
                uint _1038 = ((!_1026) && _1025) ? uint((_662 & 4194304u) != 0u) : (((_662 >> 31u) != 0u) ? (11u - _1031) : _1031);
                bool _1041 = ((3u >> _1038) & 1u) != 0u;
                uint _1043 = (_665 >> 23u) & 255u;
                bool _1047 = _1043 == 255u;
                bool _1048 = (_665 & 8388607u) == 0u;
                uint _1053 = _1047 ? 9u : ((_1043 == 0u) ? (_1048 ? 6u : 7u) : 8u);
                uint _1060 = ((!_1048) && _1047) ? uint((_665 & 4194304u) != 0u) : (((_665 >> 31u) != 0u) ? (11u - _1053) : _1053);
                bool _1063 = ((3u >> _1060) & 1u) != 0u;
                float _1064 = mad(_664, _664, mad(_661, _661, (_658 == 0.0f) ? 0.0f : _929));
                uint _1066 = (0.0f <= asfloat(_927)) ? _927 : 1176256512u;
                float _1068 = sqrt(_1064);
                bool _1071 = _1068 > abs(_987);
                uint _1373;
                uint _1374;
                uint _1375;
                uint _1376;
                uint _1377;
                uint _1378;
                uint _1379;
                uint _1380;
                uint _1381;
                uint _1382;
                uint _1383;
                uint _1384;
                uint _1385;
                bool _3969;
                bool _4438;
                uint slot_T4_260 = table_lists.Load<uint>(((_110 + 608u) >> 5u) << 2u);
                uint view_T4_260 = min(slot_T4_260, 999999u);
                uint shift_T4_260 = view_shifts.Load<uint>((min((min(slot_T4_260, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0);
                if (_1071)
                {
                    uint _4354;
                    uint _4360;
                    uint _4366;
                    uint _4372;
                    uint _4378;
                    uint _4384;
                    uint _4390;
                    uint _4396;
                    uint _4402;
                    uint _4408;
                    uint _4414;
                    uint _4420;
                    uint _4426;
                    bool _4437;
                    bool _4469;
                    if (_1019 || (_1041 || _1063))
                    {
                        _4354 = 31u;
                        _4360 = 0u;
                        _4366 = 4294967295u;
                        _4372 = 4294967295u;
                        _4378 = 0u;
                        _4384 = 0u;
                        _4390 = 4294967295u;
                        _4396 = 3212836864u;
                        _4402 = 0u;
                        _4408 = 0u;
                        _4414 = 0u;
                        _4420 = _1066;
                        _4426 = 4294967295u;
                        _4437 = _4432;
                        _4469 = true;
                    }
                    else
                    {
                        uint _4353;
                        uint _4359;
                        uint _4365;
                        uint _4371;
                        uint _4377;
                        uint _4383;
                        uint _4389;
                        uint _4395;
                        uint _4401;
                        uint _4407;
                        uint _4413;
                        uint _4419;
                        uint _4425;
                        bool _4436;
                        bool _4468;
                        if ((((516u >> _1038) & 1u) != 0u) || ((((516u >> _1016) & 1u) != 0u) || (((516u >> _1060) & 1u) != 0u)))
                        {
                            _4353 = 31u;
                            _4359 = 0u;
                            _4365 = 4294967295u;
                            _4371 = 4294967295u;
                            _4377 = 0u;
                            _4383 = 0u;
                            _4389 = 4294967295u;
                            _4395 = 3212836864u;
                            _4401 = 0u;
                            _4407 = 0u;
                            _4413 = 0u;
                            _4419 = _1066;
                            _4425 = 4294967295u;
                            _4436 = _4432;
                            _4468 = true;
                        }
                        else
                        {
                            uint _1087 = (_472 >> 23u) & 255u;
                            bool _1091 = _1087 == 255u;
                            bool _1092 = (_472 & 8388607u) == 0u;
                            uint _1097 = _1091 ? 9u : ((_1087 == 0u) ? (_1092 ? 6u : 7u) : 8u);
                            uint _1104 = ((!_1092) && _1091) ? uint((_472 & 4194304u) != 0u) : (((_472 >> 31u) != 0u) ? (11u - _1097) : _1097);
                            uint _1109 = (_461 >> 23u) & 255u;
                            bool _1113 = _1109 == 255u;
                            bool _1114 = (_461 & 8388607u) == 0u;
                            uint _1119 = _1113 ? 9u : ((_1109 == 0u) ? (_1114 ? 6u : 7u) : 8u);
                            uint _1126 = ((!_1114) && _1113) ? uint((_461 & 4194304u) != 0u) : (((_461 >> 31u) != 0u) ? (11u - _1119) : _1119);
                            uint _1131 = (_477 >> 23u) & 255u;
                            bool _1135 = _1131 == 255u;
                            bool _1136 = (_477 & 8388607u) == 0u;
                            uint _1141 = _1135 ? 9u : ((_1131 == 0u) ? (_1136 ? 6u : 7u) : 8u);
                            uint _1148 = ((!_1136) && _1135) ? uint((_477 & 4194304u) != 0u) : (((_477 >> 31u) != 0u) ? (11u - _1141) : _1141);
                            uint _4352;
                            uint _4358;
                            uint _4364;
                            uint _4370;
                            uint _4376;
                            uint _4382;
                            uint _4388;
                            uint _4394;
                            uint _4400;
                            uint _4406;
                            uint _4412;
                            uint _4418;
                            uint _4424;
                            bool _4435;
                            bool _4467;
                            if ((((3u >> _1104) & 1u) != 0u) || ((((3u >> _1126) & 1u) != 0u) || (((3u >> _1148) & 1u) != 0u)))
                            {
                                _4352 = 31u;
                                _4358 = 0u;
                                _4364 = 4294967295u;
                                _4370 = 4294967295u;
                                _4376 = 0u;
                                _4382 = 0u;
                                _4388 = 4294967295u;
                                _4394 = 3212836864u;
                                _4400 = 0u;
                                _4406 = 0u;
                                _4412 = 0u;
                                _4418 = _1066;
                                _4424 = 4294967295u;
                                _4435 = _4432;
                                _4467 = true;
                            }
                            else
                            {
                                uint _4351;
                                uint _4357;
                                uint _4363;
                                uint _4369;
                                uint _4375;
                                uint _4381;
                                uint _4387;
                                uint _4393;
                                uint _4399;
                                uint _4405;
                                uint _4411;
                                uint _4417;
                                uint _4423;
                                bool _4434;
                                bool _4466;
                                if ((((516u >> _1104) & 1u) != 0u) || ((((516u >> _1126) & 1u) != 0u) || (((516u >> _1148) & 1u) != 0u)))
                                {
                                    _4351 = 31u;
                                    _4357 = 0u;
                                    _4363 = 4294967295u;
                                    _4369 = 4294967295u;
                                    _4375 = 0u;
                                    _4381 = 0u;
                                    _4387 = 4294967295u;
                                    _4393 = 3212836864u;
                                    _4399 = 0u;
                                    _4405 = 0u;
                                    _4411 = 0u;
                                    _4417 = _1066;
                                    _4423 = 4294967295u;
                                    _4434 = _4432;
                                    _4466 = true;
                                }
                                else
                                {
                                    float _1172 = mad(9.9999997473787516355514526367188e-05f, _476, _664);
                                    float _1174 = mad(9.9999997473787516355514526367188e-05f, _460, _658);
                                    float _1175 = mad(9.9999997473787516355514526367188e-05f, _471, _661);
                                    _48[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                                    float _1180 = asfloat(_1066);
                                    bool _1214 = ((((((0.0f <= _1180) && (!(isnan(_1174) || isnan(_1174)))) && (!(isnan(_1175) || isnan(_1175)))) && (!(isnan(_1172) || isnan(_1172)))) && (!(isnan(_460) || isnan(_460)))) && (!(isnan(_471) || isnan(_471)))) && (!(isnan(_476) || isnan(_476)));
                                    if (_1214)
                                    {
                                        RayDesc _10ident = {float3(_1174, _1175, _1172), 0.0f, float3(_460, _471, _476), _1180};
                                        // Site 1 (console entry 0x8b0): structure view 0, flags RAY_FLAG_CULL_BACK_FACING_TRIANGLES, mask 0xda; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                        _1183.TraceRayInline(_36, 16u, 218u, _10ident);
                                    }
                                    uint _1220;
                                    uint _1222;
                                    _1220 = 1176256512u;
                                    _1222 = 31u;
                                    uint _1221;
                                    uint _1223;
                                    bool _3971;
                                    bool _4433;
                                    // s43, the walk's iteration count (0 at E), and v45, its cap flag (all ones when the cap ended the walk).
                                    uint _1218 = 0u;
                                    bool _capped1 = false;
                                    for (;;)
                                    {
                                        bool _1225;
                                        if (_1214)
                                        {
                                            bool _1224 = _1183.Proceed();
                                            _1225 = _1224;
                                        }
                                        else
                                        {
                                            _1225 = false;
                                        }
                                        if (!(0u != uint(_1225)))
                                        {
                                            _4433 = false;
                                            _3971 = true;
                                            break;
                                        }
                                        // The title's stop: a pass counted (0xa6c), the walk left where the count has reached the cap
                                        // (`s_cmp_le_u32 s32, s43` at 0xa74) with its flag set (0xa80-0xa94).
                                        _1218 += 1u;
                                        if (_cap <= _1218)
                                        {
                                            _1183.Abort();
                                            _capped1 = true;
                                            _4433 = false;
                                            _3971 = true;
                                            break;
                                        }
                                        float _1291 = _1183.CandidateTriangleRayT();
                                        uint _1293 = _1183.CandidateInstanceID();
                                        uint _1294 = _1183.CandidateInstanceContributionToHitGroupIndex();
                                        uint _1295 = _1183.CandidateGeometryIndex();
                                        uint _1300 = (((_1295 << 8u) >> 8u) + (16777215u & _1294)) * 116u;
                                        uint _1315 = _1300 + shift_T4_260;
                                        uint _1325 = asuint(asfloat(heap_ByteAddressBuffer(view_T4_260).Load<uint>((min(((_1315 < shift_T4_260) ? _1300 : _1315), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _1326 = 4096u & _1325;
                                        uint _1358;
                                        if (0u == _1326)
                                        {
                                            uint _1329 = 2048u & _1325;
                                            bool _1331 = 0u == _1329;
                                            uint _1353;
                                            uint _1354;
                                            uint _1355;
                                            if (_1331)
                                            {
                                                uint _1332 = 245760u & _1325;
                                                bool _1334 = 0u == _1332;
                                                uint _1347;
                                                uint _1348;
                                                uint _1349;
                                                if (_1334)
                                                {
                                                    bool _1340 = !(1u == (1u & (_1325 >> 9u)));
                                                    uint _1344;
                                                    uint _1345;
                                                    if ((_1291 < asfloat(_1220)) ? _1340 : true)
                                                    {
                                                        _1344 = _1220;
                                                        _1345 = _1222;
                                                    }
                                                    else
                                                    {
                                                        _1344 = asuint(_1291);
                                                        _1345 = 1023u & _1293;
                                                    }
                                                    _1347 = _1344;
                                                    _1348 = _1340 ? 4294967295u : 0u;
                                                    _1349 = _1345;
                                                }
                                                else
                                                {
                                                    _1347 = _1325;
                                                    _1348 = _1332;
                                                    _1349 = _1326;
                                                }
                                                uint _4427;
                                                uint _4428;
                                                uint _4429;
                                                if (_1334)
                                                {
                                                    _4427 = _1347;
                                                    _4428 = _1349;
                                                    _4429 = _1348;
                                                }
                                                else
                                                {
                                                    _4427 = _1220;
                                                    _4428 = _1222;
                                                    _4429 = 0u;
                                                }
                                                _1353 = _4427;
                                                _1354 = _4428;
                                                _1355 = _4429;
                                            }
                                            else
                                            {
                                                _1353 = _1220;
                                                _1354 = _1222;
                                                _1355 = _1329;
                                            }
                                            _1221 = _1353;
                                            _1223 = _1354;
                                            _1358 = (!_1331) ? 0u : _1355;
                                        }
                                        else
                                        {
                                            _1221 = _1220;
                                            _1223 = _1222;
                                            _1358 = 0u;
                                        }
                                        if (_1358 == 4294967295u)
                                        {
                                            _1183.CommitNonOpaqueTriangleHit();
                                        }
                                        _1220 = _1221;
                                        _1222 = _1223;
                                    }
                                    uint _4350;
                                    uint _4356;
                                    uint _4362;
                                    uint _4368;
                                    uint _4374;
                                    uint _4380;
                                    uint _4386;
                                    uint _4392;
                                    uint _4398;
                                    uint _4404;
                                    uint _4410;
                                    uint _4416;
                                    uint _4422;
                                    bool _4465;
                                    if (_3971)
                                    {
                                        bool _1241;
                                        float _1242;
                                        bool _1243;
                                        float _1244;
                                        float _1245;
                                        uint _1246;
                                        uint _1247;
                                        uint _1248;
                                        uint _1249;
                                        if (_1214)
                                        {
                                            uint _1228 = _1183.CommittedStatus();
                                            float _1230 = _1183.CommittedRayT();
                                            bool _1231 = false;
                                            float2 _1232 = 0.0f.xx;
                                            float2 _1234 = 0.0f.xx;
                                            uint _1236 = 0u;
                                            uint _1237 = 0u;
                                            uint _1238 = 0u;
                                            uint _1240 = 0u;
                                            // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                            [branch] if (_1228 == 1u)
                                            {
                                                _1231 = _1183.CommittedTriangleFrontFace();
                                                _1232 = _1183.CommittedTriangleBarycentrics();
                                                _1234 = _1183.CommittedTriangleBarycentrics();
                                                _1236 = _1183.CommittedInstanceContributionToHitGroupIndex();
                                                _1237 = _1183.CommittedInstanceIndex();
                                                _1238 = _1183.CommittedGeometryIndex();
                                                _1240 = _1183.CommittedPrimitiveIndex();
                                            }
                                            _1241 = _1228 == 1u;
                                            _1242 = _1230;
                                            _1243 = _1231;
                                            _1244 = _1232.x;
                                            _1245 = _1234.y;
                                            _1246 = _1236;
                                            _1247 = _1237;
                                            _1248 = _1238 << 8u;
                                            _1249 = _1240;
                                        }
                                        else
                                        {
                                            _1241 = false;
                                            _1242 = 0.0f;
                                            _1243 = false;
                                            _1244 = 0.0f;
                                            _1245 = 0.0f;
                                            _1246 = 0u;
                                            _1247 = 0u;
                                            _1248 = 0u;
                                            _1249 = 0u;
                                        }
                                        uint _1255 = _1241 ? _1248 : 0u;
                                        uint _1259 = uint(_1241);
                                        uint _1260 = _1241 ? asuint(_1242) : _1066;
                                        float _1265 = asfloat(_1260);
                                        uint _1268 = (asfloat(_1220) <= _1265) ? _1222 : 31u;
                                        bool _1271 = 0u != _1259;
                                        uint _4349;
                                        uint _4361;
                                        uint _4367;
                                        uint _4373;
                                        uint _4379;
                                        uint _4385;
                                        uint _4391;
                                        uint _4397;
                                        uint _4403;
                                        uint _4409;
                                        uint _4415;
                                        uint _4421;
                                        // A lane that hit or was capped takes the loads (0x1234-0x1270).
                                        if (!(_capped1 || (0u != (_1271 ? ((4u > (4u & _1259)) ? 1u : 2u) : 0u))))
                                        {
                                            _4349 = _1268;
                                            _4361 = 4294967295u;
                                            _4367 = 4294967295u;
                                            _4373 = 0u;
                                            _4379 = 0u;
                                            _4385 = 4294967295u;
                                            _4391 = 3212836864u;
                                            _4397 = 0u;
                                            _4403 = 0u;
                                            _4409 = 0u;
                                            _4415 = _1260;
                                            _4421 = 4294967295u;
                                        }
                                        else
                                        {
                                            bool _1278 = _1271 ? (!_1271) : true;
                                            uint _1280;
                                            if (_1278)
                                            {
                                                _1280 = 0u;
                                            }
                                            else
                                            {
                                                _1280 = _1255 >> 8u;
                                            }
                                            uint _1284;
                                            if (_1271 ? false : true)
                                            {
                                                _1284 = 0u;
                                            }
                                            else
                                            {
                                                _1284 = _1255 >> 8u;
                                            }
                                            uint _1286;
                                            if (_1278)
                                            {
                                                _1286 = 4294967295u;
                                            }
                                            else
                                            {
                                                _1286 = _1241 ? _1249 : 0u;
                                            }
                                            float _1288 = 9.9999997473787516355514526367188e-05f + _1265;
                                            _4349 = _1268;
                                            // v18: 0x3ff where the cap ended the walk (0x131c-0x1328), else the geometry.
                                            _4361 = _capped1 ? 1023u : _1284;
                                            // v19, v22, v23, v24: what the lanes the cap ended keep (0x1398-0x13ac), where the others take the committed
                                            // hit's (0x139c-0x1460).
                                            _4367 = _capped1 ? 4294967295u : (65535u & (_1241 ? _1247 : 0u));
                                            _4373 = _1241 ? asuint(_1245) : 0u;
                                            _4379 = 1u;
                                            _4385 = _capped1 ? 4294967295u : _1286;
                                            _4391 = _capped1 ? 3212836864u : asuint(_1288);
                                            _4397 = _capped1 ? 0u : uint(254u == (_1241 ? (_1243 ? 254u : 255u) : 0u));
                                            _4403 = _1241 ? asuint(_1244) : 0u;
                                            _4409 = 1u;
                                            _4415 = _1260;
                                            _4421 = _1280 + (16777215u & (_1241 ? _1246 : 0u));
                                        }
                                        _4350 = _4349;
                                        _4356 = 0u;
                                        _4362 = _4361;
                                        _4368 = _4367;
                                        _4374 = _4373;
                                        _4380 = _4379;
                                        _4386 = _4385;
                                        _4392 = _4391;
                                        _4398 = _4397;
                                        _4404 = _4403;
                                        _4410 = _4409;
                                        _4416 = _4415;
                                        _4422 = _4421;
                                        _4465 = true;
                                    }
                                    else
                                    {
                                        _4350 = _587;
                                        _4356 = _587;
                                        _4362 = _587;
                                        _4368 = _587;
                                        _4374 = _587;
                                        _4380 = _587;
                                        _4386 = _587;
                                        _4392 = _587;
                                        _4398 = _587;
                                        _4404 = _587;
                                        _4410 = _587;
                                        _4416 = _587;
                                        _4422 = _587;
                                        _4465 = false;
                                    }
                                    _4351 = _4350;
                                    _4357 = _4356;
                                    _4363 = _4362;
                                    _4369 = _4368;
                                    _4375 = _4374;
                                    _4381 = _4380;
                                    _4387 = _4386;
                                    _4393 = _4392;
                                    _4399 = _4398;
                                    _4405 = _4404;
                                    _4411 = _4410;
                                    _4417 = _4416;
                                    _4423 = _4422;
                                    _4434 = _4433;
                                    _4466 = _4465;
                                }
                                _4352 = _4351;
                                _4358 = _4357;
                                _4364 = _4363;
                                _4370 = _4369;
                                _4376 = _4375;
                                _4382 = _4381;
                                _4388 = _4387;
                                _4394 = _4393;
                                _4400 = _4399;
                                _4406 = _4405;
                                _4412 = _4411;
                                _4418 = _4417;
                                _4424 = _4423;
                                _4435 = _4434;
                                _4467 = _4466;
                            }
                            _4353 = _4352;
                            _4359 = _4358;
                            _4365 = _4364;
                            _4371 = _4370;
                            _4377 = _4376;
                            _4383 = _4382;
                            _4389 = _4388;
                            _4395 = _4394;
                            _4401 = _4400;
                            _4407 = _4406;
                            _4413 = _4412;
                            _4419 = _4418;
                            _4425 = _4424;
                            _4436 = _4435;
                            _4468 = _4467;
                        }
                        _4354 = _4353;
                        _4360 = _4359;
                        _4366 = _4365;
                        _4372 = _4371;
                        _4378 = _4377;
                        _4384 = _4383;
                        _4390 = _4389;
                        _4396 = _4395;
                        _4402 = _4401;
                        _4408 = _4407;
                        _4414 = _4413;
                        _4420 = _4419;
                        _4426 = _4425;
                        _4437 = _4436;
                        _4469 = _4468;
                    }
                    _1373 = _4354;
                    _1374 = _4360;
                    _1375 = _4366;
                    _1376 = _4372;
                    _1377 = _4378;
                    _1378 = _4384;
                    _1379 = _4390;
                    _1380 = _4396;
                    _1381 = _4402;
                    _1382 = _4408;
                    _1383 = _4414;
                    _1384 = _4420;
                    _1385 = _4426;
                    _4438 = _4437;
                    _3969 = _4469;
                }
                else
                {
                    _1373 = _927;
                    _1374 = asuint(_1068);
                    _1375 = _928;
                    _1376 = asuint(_1064);
                    _1377 = _725;
                    _1378 = asuint(_770);
                    _1379 = asuint(_438);
                    _1380 = _375;
                    _1381 = asuint(_653);
                    _1382 = 0u;
                    _1383 = 0u;
                    _1384 = _1066;
                    _1385 = 0u;
                    _4438 = _4432;
                    _3969 = true;
                }
                uint _4000;
                uint _4010;
                uint _4020;
                uint _4030;
                uint _4040;
                uint _4050;
                uint _4060;
                uint _4070;
                uint _4080;
                uint _4090;
                uint _4100;
                uint _4110;
                uint _4120;
                uint _4130;
                uint _4140;
                uint _4150;
                bool _4463;
                if (_3969)
                {
                    uint _1931;
                    uint _1932;
                    uint _1933;
                    uint _1934;
                    uint _1935;
                    uint _1936;
                    uint _1937;
                    uint _1938;
                    uint _1939;
                    uint _1940;
                    uint _1941;
                    uint _1942;
                    uint _1943;
                    uint _1944;
                    uint _1945;
                    bool _3973;
                    bool _4448;
                    if (_1071)
                    {
                        _1931 = _1373;
                        _1932 = _1374;
                        _1933 = _1375;
                        _1934 = _1376;
                        _1935 = _1377;
                        _1936 = _1378;
                        _1937 = _1379;
                        _1938 = _1380;
                        _1939 = _1381;
                        _1940 = _1382;
                        _1941 = _1383;
                        _1942 = 0u;
                        _1943 = _1384;
                        _1944 = 0u;
                        _1945 = _1385;
                        _4448 = _4438;
                        _3973 = true;
                    }
                    else
                    {
                        uint _4186;
                        uint _4194;
                        uint _4202;
                        uint _4210;
                        uint _4218;
                        uint _4226;
                        uint _4234;
                        uint _4242;
                        uint _4250;
                        uint _4258;
                        uint _4266;
                        uint _4274;
                        uint _4282;
                        uint _4290;
                        uint _4298;
                        bool _4447;
                        bool _4477;
                        if (_1019 || (_1041 || _1063))
                        {
                            _4186 = 31u;
                            _4194 = 0u;
                            _4202 = 4294967295u;
                            _4210 = 4294967295u;
                            _4218 = 0u;
                            _4226 = 0u;
                            _4234 = 4294967295u;
                            _4242 = 3212836864u;
                            _4250 = 0u;
                            _4258 = 0u;
                            _4266 = 0u;
                            _4274 = 0u;
                            _4282 = _1384;
                            _4290 = 0u;
                            _4298 = 4294967295u;
                            _4447 = _4438;
                            _4477 = true;
                        }
                        else
                        {
                            uint _4185;
                            uint _4193;
                            uint _4201;
                            uint _4209;
                            uint _4217;
                            uint _4225;
                            uint _4233;
                            uint _4241;
                            uint _4249;
                            uint _4257;
                            uint _4265;
                            uint _4273;
                            uint _4281;
                            uint _4289;
                            uint _4297;
                            bool _4446;
                            bool _4476;
                            if ((((516u >> _1038) & 1u) != 0u) || ((((516u >> _1016) & 1u) != 0u) || (((516u >> _1060) & 1u) != 0u)))
                            {
                                _4185 = 31u;
                                _4193 = 0u;
                                _4201 = 4294967295u;
                                _4209 = 4294967295u;
                                _4217 = 0u;
                                _4225 = 0u;
                                _4233 = 4294967295u;
                                _4241 = 3212836864u;
                                _4249 = 0u;
                                _4257 = 0u;
                                _4265 = 0u;
                                _4273 = 0u;
                                _4281 = _1384;
                                _4289 = 0u;
                                _4297 = 4294967295u;
                                _4446 = _4438;
                                _4476 = true;
                            }
                            else
                            {
                                uint _1400 = (_472 >> 23u) & 255u;
                                bool _1404 = _1400 == 255u;
                                bool _1405 = (_472 & 8388607u) == 0u;
                                uint _1410 = _1404 ? 9u : ((_1400 == 0u) ? (_1405 ? 6u : 7u) : 8u);
                                uint _1417 = ((!_1405) && _1404) ? uint((_472 & 4194304u) != 0u) : (((_472 >> 31u) != 0u) ? (11u - _1410) : _1410);
                                uint _1422 = (_461 >> 23u) & 255u;
                                bool _1426 = _1422 == 255u;
                                bool _1427 = (_461 & 8388607u) == 0u;
                                uint _1432 = _1426 ? 9u : ((_1422 == 0u) ? (_1427 ? 6u : 7u) : 8u);
                                uint _1439 = ((!_1427) && _1426) ? uint((_461 & 4194304u) != 0u) : (((_461 >> 31u) != 0u) ? (11u - _1432) : _1432);
                                uint _1444 = (_477 >> 23u) & 255u;
                                bool _1448 = _1444 == 255u;
                                bool _1449 = (_477 & 8388607u) == 0u;
                                uint _1454 = _1448 ? 9u : ((_1444 == 0u) ? (_1449 ? 6u : 7u) : 8u);
                                uint _1461 = ((!_1449) && _1448) ? uint((_477 & 4194304u) != 0u) : (((_477 >> 31u) != 0u) ? (11u - _1454) : _1454);
                                uint _4184;
                                uint _4192;
                                uint _4200;
                                uint _4208;
                                uint _4216;
                                uint _4224;
                                uint _4232;
                                uint _4240;
                                uint _4248;
                                uint _4256;
                                uint _4264;
                                uint _4272;
                                uint _4280;
                                uint _4288;
                                uint _4296;
                                bool _4445;
                                bool _4475;
                                if ((((3u >> _1417) & 1u) != 0u) || ((((3u >> _1439) & 1u) != 0u) || (((3u >> _1461) & 1u) != 0u)))
                                {
                                    _4184 = 31u;
                                    _4192 = 0u;
                                    _4200 = 4294967295u;
                                    _4208 = 4294967295u;
                                    _4216 = 0u;
                                    _4224 = 0u;
                                    _4232 = 4294967295u;
                                    _4240 = 3212836864u;
                                    _4248 = 0u;
                                    _4256 = 0u;
                                    _4264 = 0u;
                                    _4272 = 0u;
                                    _4280 = _1384;
                                    _4288 = 0u;
                                    _4296 = 4294967295u;
                                    _4445 = _4438;
                                    _4475 = true;
                                }
                                else
                                {
                                    uint _4183;
                                    uint _4191;
                                    uint _4199;
                                    uint _4207;
                                    uint _4215;
                                    uint _4223;
                                    uint _4231;
                                    uint _4239;
                                    uint _4247;
                                    uint _4255;
                                    uint _4263;
                                    uint _4271;
                                    uint _4279;
                                    uint _4287;
                                    uint _4295;
                                    bool _4444;
                                    bool _4474;
                                    if ((((516u >> _1417) & 1u) != 0u) || ((((516u >> _1439) & 1u) != 0u) || (((516u >> _1461) & 1u) != 0u)))
                                    {
                                        _4183 = 31u;
                                        _4191 = 0u;
                                        _4199 = 4294967295u;
                                        _4207 = 4294967295u;
                                        _4215 = 0u;
                                        _4223 = 0u;
                                        _4231 = 4294967295u;
                                        _4239 = 3212836864u;
                                        _4247 = 0u;
                                        _4255 = 0u;
                                        _4263 = 0u;
                                        _4271 = 0u;
                                        _4279 = _1384;
                                        _4287 = 0u;
                                        _4295 = 4294967295u;
                                        _4444 = _4438;
                                        _4474 = true;
                                    }
                                    else
                                    {
                                        float _1485 = mad(9.9999997473787516355514526367188e-05f, _460, _658);
                                        float _1486 = mad(9.9999997473787516355514526367188e-05f, _471, _661);
                                        float _1487 = mad(9.9999997473787516355514526367188e-05f, _476, _664);
                                        uint _1489 = (countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u;
                                        _48[_1489] = 4294967295u;
                                        float _1491 = asfloat(_1384);
                                        bool _1512 = !(isnan(_460) || isnan(_460));
                                        bool _1517 = !(isnan(_471) || isnan(_471));
                                        bool _1522 = !(isnan(_476) || isnan(_476));
                                        bool _1523 = ((((((0.0f <= _1491) && (!(isnan(_1485) || isnan(_1485)))) && (!(isnan(_1486) || isnan(_1486)))) && (!(isnan(_1487) || isnan(_1487)))) && _1512) && _1517) && _1522;
                                        if (_1523)
                                        {
                                            RayDesc _11ident = {float3(_1485, _1486, _1487), 0.0f, float3(_460, _471, _476), _1491};
                                            // Site 2 (console entry 0x1738): structure view 1, flags RAY_FLAG_CULL_BACK_FACING_TRIANGLES, mask 0xda; its candidate body runs in the Proceed() loop.
                                            _1492.TraceRayInline(_37, 16u, 218u, _11ident);
                                        }
                                        uint _1528;
                                        uint _1530;
                                        uint _1532;
                                        uint _1534;
                                        uint _1536;
                                        uint _1538;
                                        uint _1540;
                                        _1528 = 1176256512u;
                                        _1530 = 1176256512u;
                                        _1532 = 1176256512u;
                                        _1534 = 31u;
                                        _1536 = 0u;
                                        _1538 = 1176256512u;
                                        _1540 = 0u;
                                        uint _1531;
                                        uint _1529;
                                        uint _1533;
                                        uint _1535;
                                        uint _1537;
                                        uint _1539;
                                        uint _1541;
                                        bool _3975;
                                        bool _4439;
                                        // s44, the walk's iteration count (0 at E), which v25 takes each pass (0x1740).
                                        uint _1526 = 0u;
                                        for (;;)
                                        {
                                            bool _1543;
                                            if (_1523)
                                            {
                                                bool _1542 = _1492.Proceed();
                                                _1543 = _1542;
                                            }
                                            else
                                            {
                                                _1543 = false;
                                            }
                                            if (!(0u != uint(_1543)))
                                            {
                                                _4439 = false;
                                                _3975 = true;
                                                break;
                                            }
                                            // The title's stop: a pass counted (0x1738), the walk left where the count has reached the cap
                                            // (`s_cmp_gt_u32 s32, s44` at 0x18fc goes on below it).
                                            _1526 += 1u;
                                            if (_cap <= _1526)
                                            {
                                                _1492.Abort();
                                                _4439 = false;
                                                _3975 = true;
                                                break;
                                            }
                                            float _1817 = _1492.CandidateTriangleRayT();
                                            uint _1818 = asuint(_1817);
                                            uint _1819 = _1492.CandidateInstanceID();
                                            uint _1820 = _1492.CandidateInstanceContributionToHitGroupIndex();
                                            uint _1821 = _1492.CandidateGeometryIndex();
                                            uint _1823 = _1492.CandidatePrimitiveIndex();
                                            uint _1826 = ((_1821 << 8u) >> 8u) + (16777215u & _1820);
                                            uint _1827 = _1826 * 116u;
                                            uint _1841 = _1827 + shift_T4_260;
                                            uint _1851 = asuint(asfloat(heap_ByteAddressBuffer(view_T4_260).Load<uint>((min(((_1841 < shift_T4_260) ? _1827 : _1841), 2147483584u) >> 2u) * 4 + 0)));
                                            bool _1853 = 0u == (4096u & _1851);
                                            uint _1918;
                                            if (_1853)
                                            {
                                                uint _1854 = 2048u & _1851;
                                                bool _1855 = 0u == _1854;
                                                uint _1900;
                                                uint _1901;
                                                uint _1902;
                                                uint _1903;
                                                uint _1904;
                                                if (_1855)
                                                {
                                                    uint _1856 = 245760u & _1851;
                                                    bool _1857 = 0u == _1856;
                                                    uint _1869;
                                                    uint _1870;
                                                    uint _1871;
                                                    uint _1872;
                                                    uint _1873;
                                                    if (_1857)
                                                    {
                                                        bool _1863 = !(1u == (1u & (_1851 >> 9u)));
                                                        uint _1866;
                                                        uint _1867;
                                                        if ((_1817 < asfloat(_1528)) ? _1863 : true)
                                                        {
                                                            _1866 = _1534;
                                                            _1867 = _1528;
                                                        }
                                                        else
                                                        {
                                                            _1866 = 1023u & _1819;
                                                            _1867 = _1818;
                                                        }
                                                        _1869 = _1532;
                                                        _1870 = _1540;
                                                        _1871 = _1866;
                                                        _1872 = _1863 ? 4294967295u : 0u;
                                                        _1873 = _1867;
                                                    }
                                                    else
                                                    {
                                                        _1869 = _1851;
                                                        _1870 = _1856;
                                                        _1871 = _1826;
                                                        _1872 = 0u;
                                                        _1873 = 0u;
                                                    }
                                                    uint _4306;
                                                    uint _4307;
                                                    uint _4308;
                                                    uint _4309;
                                                    uint _4310;
                                                    if (_1857)
                                                    {
                                                        _4306 = _1869;
                                                        _4307 = _1870;
                                                        _4308 = _1871;
                                                        _4309 = _1872;
                                                        _4310 = _1873;
                                                    }
                                                    else
                                                    {
                                                        uint _1874 = 131072u & _1869;
                                                        uint _1878 = (_1874 << 14u) | _1540;
                                                        uint _1893;
                                                        uint _1894;
                                                        if (_1817 < asfloat(_1532))
                                                        {
                                                            uint _4311;
                                                            uint _4312;
                                                            if (0u == _1874)
                                                            {
                                                                _4311 = _1818;
                                                                _4312 = (((_1878 & 2147483648u) | _1871) | (2147450880u & (_1823 << 15u))) | 16384u;
                                                            }
                                                            else
                                                            {
                                                                _4311 = _1818;
                                                                _4312 = _1878;
                                                            }
                                                            _1893 = _4311;
                                                            _1894 = _4312;
                                                        }
                                                        else
                                                        {
                                                            _1893 = _1532;
                                                            _1894 = _1878;
                                                        }
                                                        _4306 = _1893;
                                                        _4307 = _1894;
                                                        _4308 = _1534;
                                                        _4309 = 0u;
                                                        _4310 = _1528;
                                                    }
                                                    _1900 = _4306;
                                                    _1901 = _4307;
                                                    _1902 = _4308;
                                                    _1903 = _4309;
                                                    _1904 = _4310;
                                                }
                                                else
                                                {
                                                    _1900 = _1851;
                                                    _1901 = _1854;
                                                    _1902 = _1826;
                                                    _1903 = 0u;
                                                    _1904 = 0u;
                                                }
                                                uint _4299;
                                                uint _4300;
                                                uint _4301;
                                                uint _4302;
                                                uint _4303;
                                                uint _4304;
                                                uint _4305;
                                                if (_1855)
                                                {
                                                    _4299 = _1904;
                                                    _4300 = _1900;
                                                    _4301 = _1902;
                                                    _4302 = _1536;
                                                    _4303 = _1538;
                                                    _4304 = _1901;
                                                    _4305 = _1903;
                                                }
                                                else
                                                {
                                                    uint _1909;
                                                    uint _1910;
                                                    if (_1817 < asfloat(_1538))
                                                    {
                                                        _1909 = 1u + (1023u & _1819);
                                                        _1910 = _1818;
                                                    }
                                                    else
                                                    {
                                                        _1909 = _1536;
                                                        _1910 = _1538;
                                                    }
                                                    _4299 = _1528;
                                                    _4300 = _1532;
                                                    _4301 = _1534;
                                                    _4302 = _1909;
                                                    _4303 = _1910;
                                                    _4304 = _1540;
                                                    _4305 = 0u;
                                                }
                                                _1529 = _4299;
                                                _1533 = _4300;
                                                _1535 = _4301;
                                                _1537 = _4302;
                                                _1539 = _4303;
                                                _1541 = _4304;
                                                _1918 = _4305;
                                            }
                                            else
                                            {
                                                _1529 = _1528;
                                                _1533 = _1532;
                                                _1535 = _1534;
                                                _1537 = _1536;
                                                _1539 = _1538;
                                                _1541 = _1540;
                                                _1918 = 0u;
                                            }
                                            bool _1919 = !_1853;
                                            uint _1922 = _1530 | _1818;
                                            _1531 = _1919 ? asuint(((_1922 & 2147483647u) == 0u) ? asfloat(_1922) : min(asfloat(_1530), _1817)) : _1530;
                                            if ((_1919 ? 0u : _1918) == 4294967295u)
                                            {
                                                _1492.CommitNonOpaqueTriangleHit();
                                            }
                                            _1528 = _1529;
                                            _1530 = _1531;
                                            _1532 = _1533;
                                            _1534 = _1535;
                                            _1536 = _1537;
                                            _1538 = _1539;
                                            _1540 = _1541;
                                        }
                                        uint _4182;
                                        uint _4190;
                                        uint _4198;
                                        uint _4206;
                                        uint _4214;
                                        uint _4222;
                                        uint _4230;
                                        uint _4238;
                                        uint _4246;
                                        uint _4254;
                                        uint _4262;
                                        uint _4270;
                                        uint _4278;
                                        uint _4286;
                                        uint _4294;
                                        bool _4443;
                                        bool _4473;
                                        if (_3975)
                                        {
                                            bool _1559;
                                            float _1560;
                                            bool _1561;
                                            float _1562;
                                            float _1563;
                                            uint _1564;
                                            uint _1565;
                                            uint _1566;
                                            uint _1567;
                                            if (_1523)
                                            {
                                                uint _1546 = _1492.CommittedStatus();
                                                float _1548 = _1492.CommittedRayT();
                                                bool _1549 = false;
                                                float2 _1550 = 0.0f.xx;
                                                float2 _1552 = 0.0f.xx;
                                                uint _1554 = 0u;
                                                uint _1555 = 0u;
                                                uint _1556 = 0u;
                                                uint _1558 = 0u;
                                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                [branch] if (_1546 == 1u)
                                                {
                                                    _1549 = _1492.CommittedTriangleFrontFace();
                                                    _1550 = _1492.CommittedTriangleBarycentrics();
                                                    _1552 = _1492.CommittedTriangleBarycentrics();
                                                    _1554 = _1492.CommittedInstanceContributionToHitGroupIndex();
                                                    _1555 = _1492.CommittedInstanceIndex();
                                                    _1556 = _1492.CommittedGeometryIndex();
                                                    _1558 = _1492.CommittedPrimitiveIndex();
                                                }
                                                _1559 = _1546 == 1u;
                                                _1560 = _1548;
                                                _1561 = _1549;
                                                _1562 = _1550.x;
                                                _1563 = _1552.y;
                                                _1564 = _1554;
                                                _1565 = _1555;
                                                _1566 = _1556 << 8u;
                                                _1567 = _1558;
                                            }
                                            else
                                            {
                                                _1559 = false;
                                                _1560 = 0.0f;
                                                _1561 = false;
                                                _1562 = 0.0f;
                                                _1563 = 0.0f;
                                                _1564 = 0u;
                                                _1565 = 0u;
                                                _1566 = 0u;
                                                _1567 = 0u;
                                            }
                                            uint _1571 = _1559 ? _1564 : 0u;
                                            uint _1572 = _1559 ? _1565 : 0u;
                                            uint _1573 = _1559 ? _1566 : 0u;
                                            uint _1574 = _1559 ? _1567 : 0u;
                                            uint _1576 = uint(_1559);
                                            uint _1577 = _1559 ? asuint(_1560) : _1384;
                                            uint _1578 = _1559 ? (_1561 ? 254u : 255u) : 0u;
                                            uint _1579 = _1559 ? asuint(_1562) : 0u;
                                            uint _1580 = _1559 ? asuint(_1563) : 0u;
                                            float _1582 = asfloat(_1577);
                                            uint _1584 = (asfloat(_1532) < _1582) ? _1540 : 0u;
                                            uint _1587 = (asfloat(_1528) <= _1582) ? _1534 : 31u;
                                            uint _1588 = 4u & _1576;
                                            uint _1689;
                                            uint _1690;
                                            uint _1691;
                                            uint _1692;
                                            uint _1693;
                                            uint _1694;
                                            uint _1695;
                                            uint _1696;
                                            uint _1697;
                                            uint _1698;
                                            uint _1699;
                                            uint _1700;
                                            uint _1701;
                                            uint _1702;
                                            uint _1703;
                                            uint _1704;
                                            // v25 after the pair: the count of the walk whose result stands (site 3's where it ran).
                                            uint _count23 = _1526;
                                            bool _3977;
                                            bool _4442;
                                            if (0u == _1576)
                                            {
                                                uint _1608;
                                                if (_987 <= 0.0f)
                                                {
                                                    _1608 = 0u;
                                                }
                                                else
                                                {
                                                    float _1591 = _1486 * _1486;
                                                    bool _1592 = _1486 == 0.0f;
                                                    float _1594 = _1486 * _471;
                                                    float _1601 = mad(_1487, _476, mad(_1485, _460, (_1592 || (_471 == 0.0f)) ? 0.0f : _1594));
                                                    float _1602 = (-0.0f) - mad(_1487, _1487, mad(_1485, _1485, _1592 ? 0.0f : _1591));
                                                    float _1606 = sqrt(mad(_1601, _1601, mad(_987, _987, _1602))) - _1601;
                                                    _1608 = asuint(_1606);
                                                }
                                                float _1609 = asfloat(_1608);
                                                float _1610 = _1491 - _1609;
                                                uint _4318;
                                                uint _4320;
                                                uint _4322;
                                                uint _4324;
                                                uint _4326;
                                                uint _4328;
                                                uint _4330;
                                                uint _4332;
                                                uint _4334;
                                                uint _4336;
                                                uint _4338;
                                                uint _4340;
                                                uint _4342;
                                                uint _4344;
                                                uint _4346;
                                                uint _4348;
                                                bool _4441;
                                                bool _4479;
                                                if (0.0f < _1610)
                                                {
                                                    uint _1613 = _61.y & 4294967040u;
                                                    float _1615 = mad(_1609, _460, _1485);
                                                    float _1616 = mad(_1609, _471, _1486);
                                                    float _1617 = mad(_1609, _476, _1487);
                                                    _48[_1489] = 4294967295u;
                                                    bool _1637 = ((((((0.0f <= _1610) && (!(isnan(_1615) || isnan(_1615)))) && (!(isnan(_1616) || isnan(_1616)))) && (!(isnan(_1617) || isnan(_1617)))) && _1512) && _1517) && _1522;
                                                    if (_1637)
                                                    {
                                                        RayDesc _12ident = {float3(_1615, _1616, _1617), 0.0f, float3(_460, _471, _476), _1610};
                                                        // Site 3 (console entry 0x22e8): structure view 0, flags RAY_FLAG_CULL_BACK_FACING_TRIANGLES, mask 0xda; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                                        _1618.TraceRayInline(_36, 16u, 218u, _12ident);
                                                    }
                                                    uint _1642;
                                                    uint _1644;
                                                    uint _1645;
                                                    uint _1647;
                                                    _1642 = _1530;
                                                    _1644 = 0u;
                                                    _1645 = _1536;
                                                    _1647 = _1538;
                                                    uint _1643;
                                                    uint _1646;
                                                    uint _1648;
                                                    bool _3979;
                                                    bool _4440;
                                                    // s42, the walk's iteration count (0 at E), which v25 takes each pass (0x22f0).
                                                    uint _1640 = 0u;
                                                    for (;;)
                                                    {
                                                        bool _1650;
                                                        if (_1637)
                                                        {
                                                            bool _1649 = _1618.Proceed();
                                                            _1650 = _1649;
                                                        }
                                                        else
                                                        {
                                                            _1650 = false;
                                                        }
                                                        if (!(0u != uint(_1650)))
                                                        {
                                                            _4440 = false;
                                                            _3979 = true;
                                                            break;
                                                        }
                                                        // The title's stop: a pass counted (0x22e8), the walk left where the count has reached the cap
                                                        // (`s_cmp_gt_u32 s32, s42` at 0x24ac goes on below it).
                                                        _1640 += 1u;
                                                        if (_cap <= _1640)
                                                        {
                                                            _1618.Abort();
                                                            _4440 = false;
                                                            _3979 = true;
                                                            break;
                                                        }
                                                        float _1747 = _1618.CandidateTriangleRayT();
                                                        uint _1748 = asuint(_1747);
                                                        uint _1749 = _1618.CandidateInstanceID();
                                                        uint _1750 = _1618.CandidateInstanceContributionToHitGroupIndex();
                                                        uint _1751 = _1618.CandidateGeometryIndex();
                                                        uint _1756 = (((_1751 << 8u) >> 8u) + (16777215u & _1750)) * 116u;
                                                        uint _1770 = _1756 + shift_T4_260;
                                                        uint _1780 = asuint(asfloat(heap_ByteAddressBuffer(view_T4_260).Load<uint>((min(((_1770 < shift_T4_260) ? _1756 : _1770), 2147483584u) >> 2u) * 4 + 0)));
                                                        bool _1782 = 0u == (4096u & _1780);
                                                        uint _1804;
                                                        if (_1782)
                                                        {
                                                            bool _1784 = 0u == (2048u & _1780);
                                                            uint _1794;
                                                            if (_1784)
                                                            {
                                                                uint _1785 = 245760u & _1780;
                                                                bool _1786 = 0u == _1785;
                                                                uint _4316;
                                                                if (_1786)
                                                                {
                                                                    _4316 = _1786 ? ((_1786 && (0u == (_1786 ? (512u & _1780) : _1785))) ? 4294967295u : 0u) : _1785;
                                                                }
                                                                else
                                                                {
                                                                    _4316 = 0u;
                                                                }
                                                                _1794 = _4316;
                                                            }
                                                            else
                                                            {
                                                                _1794 = _1613;
                                                            }
                                                            uint _4313;
                                                            uint _4314;
                                                            uint _4315;
                                                            if (_1784)
                                                            {
                                                                _4313 = _1645;
                                                                _4314 = _1647;
                                                                _4315 = _1794;
                                                            }
                                                            else
                                                            {
                                                                uint _1799;
                                                                uint _1800;
                                                                if (_1747 < asfloat(_1647))
                                                                {
                                                                    _1799 = 1u + (1023u & _1749);
                                                                    _1800 = _1748;
                                                                }
                                                                else
                                                                {
                                                                    _1799 = _1645;
                                                                    _1800 = _1647;
                                                                }
                                                                _4313 = _1799;
                                                                _4314 = _1800;
                                                                _4315 = 0u;
                                                            }
                                                            _1646 = _4313;
                                                            _1648 = _4314;
                                                            _1804 = _4315;
                                                        }
                                                        else
                                                        {
                                                            _1646 = _1645;
                                                            _1648 = _1647;
                                                            _1804 = _1613;
                                                        }
                                                        bool _1805 = !_1782;
                                                        uint _1808 = _1642 | _1748;
                                                        _1643 = _1805 ? asuint(((_1808 & 2147483647u) == 0u) ? asfloat(_1808) : min(asfloat(_1642), _1747)) : _1642;
                                                        if ((_1805 ? 0u : _1804) == 4294967295u)
                                                        {
                                                            _1618.CommitNonOpaqueTriangleHit();
                                                        }
                                                        _1642 = _1643;
                                                        _1644 = 1u;
                                                        _1645 = _1646;
                                                        _1647 = _1648;
                                                    }
                                                    _count23 = _1640;
                                                    uint _4317;
                                                    uint _4319;
                                                    uint _4321;
                                                    uint _4323;
                                                    uint _4325;
                                                    uint _4327;
                                                    uint _4329;
                                                    uint _4331;
                                                    uint _4333;
                                                    uint _4335;
                                                    uint _4337;
                                                    uint _4339;
                                                    uint _4341;
                                                    uint _4343;
                                                    uint _4345;
                                                    uint _4347;
                                                    bool _4478;
                                                    if (_3979)
                                                    {
                                                        bool _1666;
                                                        float _1667;
                                                        bool _1668;
                                                        float _1669;
                                                        float _1670;
                                                        uint _1671;
                                                        uint _1672;
                                                        uint _1673;
                                                        uint _1674;
                                                        if (_1637)
                                                        {
                                                            uint _1653 = _1618.CommittedStatus();
                                                            float _1655 = _1618.CommittedRayT();
                                                            bool _1656 = false;
                                                            float2 _1657 = 0.0f.xx;
                                                            float2 _1659 = 0.0f.xx;
                                                            uint _1661 = 0u;
                                                            uint _1662 = 0u;
                                                            uint _1663 = 0u;
                                                            uint _1665 = 0u;
                                                            // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                            [branch] if (_1653 == 1u)
                                                            {
                                                                _1656 = _1618.CommittedTriangleFrontFace();
                                                                _1657 = _1618.CommittedTriangleBarycentrics();
                                                                _1659 = _1618.CommittedTriangleBarycentrics();
                                                                _1661 = _1618.CommittedInstanceContributionToHitGroupIndex();
                                                                _1662 = _1618.CommittedInstanceIndex();
                                                                _1663 = _1618.CommittedGeometryIndex();
                                                                _1665 = _1618.CommittedPrimitiveIndex();
                                                            }
                                                            _1666 = _1653 == 1u;
                                                            _1667 = _1655;
                                                            _1668 = _1656;
                                                            _1669 = _1657.x;
                                                            _1670 = _1659.y;
                                                            _1671 = _1661;
                                                            _1672 = _1662;
                                                            _1673 = _1663 << 8u;
                                                            _1674 = _1665;
                                                        }
                                                        else
                                                        {
                                                            _1666 = false;
                                                            _1667 = 0.0f;
                                                            _1668 = false;
                                                            _1669 = 0.0f;
                                                            _1670 = 0.0f;
                                                            _1671 = 0u;
                                                            _1672 = 0u;
                                                            _1673 = 0u;
                                                            _1674 = 0u;
                                                        }
                                                        uint _1683 = uint(_1666);
                                                        _4317 = _1642;
                                                        _4319 = 4u & _1683;
                                                        _4321 = _1644;
                                                        _4323 = _1666 ? (_1668 ? 254u : 255u) : _1578;
                                                        _4325 = _1645;
                                                        _4327 = _1647;
                                                        _4329 = _1666 ? asuint(_1669) : _1579;
                                                        _4331 = _1666 ? asuint(_1670) : _1580;
                                                        _4333 = _1683;
                                                        _4335 = _1666 ? asuint(_1667) : asuint(_1610);
                                                        _4337 = _1608;
                                                        _4339 = 1u;
                                                        _4341 = _1666 ? _1671 : 0u;
                                                        _4343 = _1666 ? _1672 : 0u;
                                                        _4345 = _1666 ? _1673 : 0u;
                                                        _4347 = _1666 ? _1674 : 0u;
                                                        _4478 = true;
                                                    }
                                                    else
                                                    {
                                                        _4317 = _587;
                                                        _4319 = _587;
                                                        _4321 = _587;
                                                        _4323 = _587;
                                                        _4325 = _587;
                                                        _4327 = _587;
                                                        _4329 = _587;
                                                        _4331 = _587;
                                                        _4333 = _587;
                                                        _4335 = _587;
                                                        _4337 = _587;
                                                        _4339 = _587;
                                                        _4341 = _587;
                                                        _4343 = _587;
                                                        _4345 = _587;
                                                        _4347 = _587;
                                                        _4478 = false;
                                                    }
                                                    _4318 = _4317;
                                                    _4320 = _4319;
                                                    _4322 = _4321;
                                                    _4324 = _4323;
                                                    _4326 = _4325;
                                                    _4328 = _4327;
                                                    _4330 = _4329;
                                                    _4332 = _4331;
                                                    _4334 = _4333;
                                                    _4336 = _4335;
                                                    _4338 = _4337;
                                                    _4340 = _4339;
                                                    _4342 = _4341;
                                                    _4344 = _4343;
                                                    _4346 = _4345;
                                                    _4348 = _4347;
                                                    _4441 = _4440;
                                                    _4479 = _4478;
                                                }
                                                else
                                                {
                                                    _4318 = _1530;
                                                    _4320 = _1588;
                                                    _4322 = _1384;
                                                    _4324 = _1578;
                                                    _4326 = _1536;
                                                    _4328 = _1538;
                                                    _4330 = _1579;
                                                    _4332 = _1580;
                                                    _4334 = _1576;
                                                    _4336 = _1577;
                                                    _4338 = _1608;
                                                    _4340 = 0u;
                                                    _4342 = _1571;
                                                    _4344 = _1572;
                                                    _4346 = _1573;
                                                    _4348 = _1574;
                                                    _4441 = _4439;
                                                    _4479 = true;
                                                }
                                                _1689 = _4318;
                                                _1690 = _4320;
                                                _1691 = _4322;
                                                _1692 = _4324;
                                                _1693 = _4326;
                                                _1694 = _4328;
                                                _1695 = _4330;
                                                _1696 = _4332;
                                                _1697 = _4334;
                                                _1698 = _4336;
                                                _1699 = _4338;
                                                _1700 = _4340;
                                                _1701 = _4342;
                                                _1702 = _4344;
                                                _1703 = _4346;
                                                _1704 = _4348;
                                                _4442 = _4441;
                                                _3977 = _4479;
                                            }
                                            else
                                            {
                                                _1689 = _1530;
                                                _1690 = _1588;
                                                _1691 = _1384;
                                                _1692 = _1578;
                                                _1693 = _1536;
                                                _1694 = _1538;
                                                _1695 = _1579;
                                                _1696 = _1580;
                                                _1697 = _1576;
                                                _1698 = _1577;
                                                _1699 = 0u;
                                                _1700 = 0u;
                                                _1701 = _1571;
                                                _1702 = _1572;
                                                _1703 = _1573;
                                                _1704 = _1574;
                                                _4442 = _4439;
                                                _3977 = true;
                                            }
                                            uint _4181;
                                            uint _4189;
                                            uint _4197;
                                            uint _4205;
                                            uint _4213;
                                            uint _4221;
                                            uint _4229;
                                            uint _4237;
                                            uint _4245;
                                            uint _4253;
                                            uint _4261;
                                            uint _4269;
                                            uint _4277;
                                            uint _4285;
                                            uint _4293;
                                            bool _4472;
                                            if (_3977)
                                            {
                                                float _1708 = asfloat(_1698);
                                                uint _1710 = uint(asfloat(_1689) <= _1708);
                                                bool _1711 = 0u != _1697;
                                                // The cap test after the pair (`v_cmp_le_u32 s32, v25` at 0x2ca4).
                                                bool _1713 = _cap <= _count23;
                                                bool _1714 = 0u != (_1711 ? ((4u > _1690) ? 1u : 2u) : 0u);
                                                bool _1715 = !_1714;
                                                uint _4180;
                                                uint _4188;
                                                uint _4196;
                                                uint _4204;
                                                uint _4212;
                                                uint _4220;
                                                uint _4228;
                                                uint _4236;
                                                uint _4244;
                                                uint _4252;
                                                uint _4260;
                                                uint _4268;
                                                uint _4276;
                                                uint _4284;
                                                uint _4292;
                                                if (_1713 ? false : _1715)
                                                {
                                                    _4180 = _1587;
                                                    _4188 = _1584;
                                                    _4196 = 4294967295u;
                                                    _4204 = 4294967295u;
                                                    _4212 = 0u;
                                                    _4220 = 0u;
                                                    _4228 = 4294967295u;
                                                    _4236 = 3212836864u;
                                                    _4244 = 0u;
                                                    _4252 = 0u;
                                                    _4260 = 0u;
                                                    _4268 = 0u;
                                                    _4276 = _1691;
                                                    _4284 = _1710;
                                                    _4292 = 4294967295u;
                                                }
                                                else
                                                {
                                                    bool _1719 = _1711 ? (!_1711) : true;
                                                    bool _1720 = _1714 ? _1719 : true;
                                                    uint _1723;
                                                    if (_1713 ? _1719 : _1720)
                                                    {
                                                        _1723 = 0u;
                                                    }
                                                    else
                                                    {
                                                        _1723 = _1703 >> 8u;
                                                    }
                                                    uint _1724 = _1723 + (16777215u & _1701);
                                                    uint _1728;
                                                    if (_1713 || _1720)
                                                    {
                                                        _1728 = _1713 ? 1023u : 0u;
                                                    }
                                                    else
                                                    {
                                                        _1728 = _1703 >> 8u;
                                                    }
                                                    uint _1729 = 7u & _1697;
                                                    uint _4179;
                                                    uint _4187;
                                                    uint _4195;
                                                    uint _4203;
                                                    uint _4211;
                                                    uint _4219;
                                                    uint _4227;
                                                    uint _4235;
                                                    uint _4243;
                                                    uint _4251;
                                                    uint _4267;
                                                    uint _4275;
                                                    uint _4283;
                                                    uint _4291;
                                                    if (_1713 || _1715)
                                                    {
                                                        _4179 = _1587;
                                                        _4187 = _1584;
                                                        _4195 = _1728;
                                                        _4203 = 4294967295u;
                                                        _4211 = _1696;
                                                        _4219 = _1700;
                                                        _4227 = 4294967295u;
                                                        _4235 = 3212836864u;
                                                        _4243 = 0u;
                                                        _4251 = _1695;
                                                        _4267 = 0u;
                                                        _4275 = _1729;
                                                        _4283 = _1710;
                                                        _4291 = _1724;
                                                    }
                                                    else
                                                    {
                                                        uint _1732;
                                                        if (_1719)
                                                        {
                                                            _1732 = 4294967295u;
                                                        }
                                                        else
                                                        {
                                                            _1732 = _1704;
                                                        }
                                                        float _1736 = 9.9999997473787516355514526367188e-05f + asfloat(_1699);
                                                        float _1739 = _1736 + _1708;
                                                        _4179 = _1587;
                                                        _4187 = _1584;
                                                        _4195 = _1728;
                                                        _4203 = 65535u & _1702;
                                                        _4211 = _1696;
                                                        _4219 = _1700;
                                                        _4227 = _1732;
                                                        _4235 = asuint(_1739);
                                                        _4243 = uint(254u == _1692);
                                                        _4251 = _1695;
                                                        _4267 = (asfloat(_1694) <= _1708) ? _1693 : 0u;
                                                        _4275 = _1729;
                                                        _4283 = _1710;
                                                        _4291 = _1724;
                                                    }
                                                    _4180 = _4179;
                                                    _4188 = _4187;
                                                    _4196 = _4195;
                                                    _4204 = _4203;
                                                    _4212 = _4211;
                                                    _4220 = _4219;
                                                    _4228 = _4227;
                                                    _4236 = _4235;
                                                    _4244 = _4243;
                                                    _4252 = _4251;
                                                    _4260 = 1u;
                                                    _4268 = _4267;
                                                    _4276 = _4275;
                                                    _4284 = _4283;
                                                    _4292 = _4291;
                                                }
                                                _4181 = _4180;
                                                _4189 = _4188;
                                                _4197 = _4196;
                                                _4205 = _4204;
                                                _4213 = _4212;
                                                _4221 = _4220;
                                                _4229 = _4228;
                                                _4237 = _4236;
                                                _4245 = _4244;
                                                _4253 = _4252;
                                                _4261 = _4260;
                                                _4269 = _4268;
                                                _4277 = _4276;
                                                _4285 = _4284;
                                                _4293 = _4292;
                                                _4472 = true;
                                            }
                                            else
                                            {
                                                _4181 = _587;
                                                _4189 = _587;
                                                _4197 = _587;
                                                _4205 = _587;
                                                _4213 = _587;
                                                _4221 = _587;
                                                _4229 = _587;
                                                _4237 = _587;
                                                _4245 = _587;
                                                _4253 = _587;
                                                _4261 = _587;
                                                _4269 = _587;
                                                _4277 = _587;
                                                _4285 = _587;
                                                _4293 = _587;
                                                _4472 = false;
                                            }
                                            _4182 = _4181;
                                            _4190 = _4189;
                                            _4198 = _4197;
                                            _4206 = _4205;
                                            _4214 = _4213;
                                            _4222 = _4221;
                                            _4230 = _4229;
                                            _4238 = _4237;
                                            _4246 = _4245;
                                            _4254 = _4253;
                                            _4262 = _4261;
                                            _4270 = _4269;
                                            _4278 = _4277;
                                            _4286 = _4285;
                                            _4294 = _4293;
                                            _4443 = _4442;
                                            _4473 = _4472;
                                        }
                                        else
                                        {
                                            _4182 = _587;
                                            _4190 = _587;
                                            _4198 = _587;
                                            _4206 = _587;
                                            _4214 = _587;
                                            _4222 = _587;
                                            _4230 = _587;
                                            _4238 = _587;
                                            _4246 = _587;
                                            _4254 = _587;
                                            _4262 = _587;
                                            _4270 = _587;
                                            _4278 = _587;
                                            _4286 = _587;
                                            _4294 = _587;
                                            _4443 = _4439;
                                            _4473 = false;
                                        }
                                        _4183 = _4182;
                                        _4191 = _4190;
                                        _4199 = _4198;
                                        _4207 = _4206;
                                        _4215 = _4214;
                                        _4223 = _4222;
                                        _4231 = _4230;
                                        _4239 = _4238;
                                        _4247 = _4246;
                                        _4255 = _4254;
                                        _4263 = _4262;
                                        _4271 = _4270;
                                        _4279 = _4278;
                                        _4287 = _4286;
                                        _4295 = _4294;
                                        _4444 = _4443;
                                        _4474 = _4473;
                                    }
                                    _4184 = _4183;
                                    _4192 = _4191;
                                    _4200 = _4199;
                                    _4208 = _4207;
                                    _4216 = _4215;
                                    _4224 = _4223;
                                    _4232 = _4231;
                                    _4240 = _4239;
                                    _4248 = _4247;
                                    _4256 = _4255;
                                    _4264 = _4263;
                                    _4272 = _4271;
                                    _4280 = _4279;
                                    _4288 = _4287;
                                    _4296 = _4295;
                                    _4445 = _4444;
                                    _4475 = _4474;
                                }
                                _4185 = _4184;
                                _4193 = _4192;
                                _4201 = _4200;
                                _4209 = _4208;
                                _4217 = _4216;
                                _4225 = _4224;
                                _4233 = _4232;
                                _4241 = _4240;
                                _4249 = _4248;
                                _4257 = _4256;
                                _4265 = _4264;
                                _4273 = _4272;
                                _4281 = _4280;
                                _4289 = _4288;
                                _4297 = _4296;
                                _4446 = _4445;
                                _4476 = _4475;
                            }
                            _4186 = _4185;
                            _4194 = _4193;
                            _4202 = _4201;
                            _4210 = _4209;
                            _4218 = _4217;
                            _4226 = _4225;
                            _4234 = _4233;
                            _4242 = _4241;
                            _4250 = _4249;
                            _4258 = _4257;
                            _4266 = _4265;
                            _4274 = _4273;
                            _4282 = _4281;
                            _4290 = _4289;
                            _4298 = _4297;
                            _4447 = _4446;
                            _4477 = _4476;
                        }
                        _1931 = _4186;
                        _1932 = _4194;
                        _1933 = _4202;
                        _1934 = _4210;
                        _1935 = _4218;
                        _1936 = _4226;
                        _1937 = _4234;
                        _1938 = _4242;
                        _1939 = _4250;
                        _1940 = _4258;
                        _1941 = _4266;
                        _1942 = _4274;
                        _1943 = _4282;
                        _1944 = _4290;
                        _1945 = _4298;
                        _4448 = _4447;
                        _3973 = _4477;
                    }
                    uint _3999;
                    uint _4009;
                    uint _4019;
                    uint _4029;
                    uint _4039;
                    uint _4049;
                    uint _4059;
                    uint _4069;
                    uint _4079;
                    uint _4089;
                    uint _4099;
                    uint _4109;
                    uint _4119;
                    uint _4129;
                    uint _4139;
                    uint _4149;
                    bool _4462;
                    if (_3973)
                    {
                        bool _1946 = 0u == _1941;
                        bool _1947 = 1023u == _1933;
                        uint _2128;
                        uint _2129;
                        uint _2130;
                        bool _3981;
                        bool _4451;
                        if (_1946 ? false : (!_1947))
                        {
                            _2128 = _442;
                            _2129 = _1943;
                            _2130 = _1944;
                            _4451 = _4448;
                            _3981 = true;
                        }
                        else
                        {
                            uint _1972 = asuint(asfloat(uint4(_587, _587, _587, heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(((min((base_T5_1c0 + 64u), 2147483584u) >> 2u) + 3u) * 4 + 0))).w);
                            uint _4174;
                            uint _4176;
                            uint _4178;
                            bool _4450;
                            bool _4481;
                            if (_448 ? false : true)
                            {
                                _4174 = _1972;
                                _4176 = 0u;
                                _4178 = _1944;
                                _4450 = _4448;
                                _4481 = true;
                            }
                            else
                            {
                                _48[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                                bool _2013 = (((((!(isnan(_658) || isnan(_658))) && (!(isnan(_661) || isnan(_661)))) && (!(isnan(_664) || isnan(_664)))) && (!(isnan(_460) || isnan(_460)))) && (!(isnan(_471) || isnan(_471)))) && (!(isnan(_476) || isnan(_476)));
                                if (_2013)
                                {
                                    RayDesc _13ident = {float3(_658, _661, _664), 0.0f, float3(_460, _471, _476), 10000.0f};
                                    // Site 4 (console entry 0x2ff0): structure view 2, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0xff; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                    _1984.TraceRayInline(_38, 2u, 255u, _13ident);
                                }
                                uint _2019;
                                _2019 = 1176256512u;
                                uint _2020;
                                bool _3983;
                                bool _4449;
                                // s36, the walk's iteration count (0 at E), and v49, its cap flag.
                                uint _2017 = 0u;
                                bool _capped4 = false;
                                for (;;)
                                {
                                    bool _2022;
                                    if (_2013)
                                    {
                                        bool _2021 = _1984.Proceed();
                                        _2022 = _2021;
                                    }
                                    else
                                    {
                                        _2022 = false;
                                    }
                                    bool _2025 = !(0u != uint(_2022));
                                    if (_1946 ? _2025 : (_1947 ? _2025 : true))
                                    {
                                        _4449 = false;
                                        _3983 = true;
                                        break;
                                    }
                                    // The title's stop: a pass counted (0x31bc), the walk left where the count has reached the cap
                                    // (`s_cmp_le_u32 s32, s36` at 0x31c4) with its flag set (0x31d0-0x31e8).
                                    _2017 += 1u;
                                    if (_cap <= _2017)
                                    {
                                        _1984.Abort();
                                        _capped4 = true;
                                        _4449 = false;
                                        _3983 = true;
                                        break;
                                    }
                                    float _2028 = _1984.CandidateTriangleRayT();
                                    bool _2029 = _1984.CandidateTriangleFrontFace();
                                    uint _2031 = _2029 ? 254u : 255u;
                                    uint _2034 = _2019 | asuint(_2028);
                                    bool _2040 = 254u == _2031;
                                    _2020 = (_448 && (_1946 ? _2040 : (_1947 && _2040))) ? asuint(((_2034 & 2147483647u) == 0u) ? asfloat(_2034) : min(asfloat(_2019), _2028)) : _2019;
                                    if (_2031 != 254u)
                                    {
                                        _1984.CommitNonOpaqueTriangleHit();
                                    }
                                    _2019 = _2020;
                                }
                                uint _4173;
                                uint _4175;
                                uint _4177;
                                bool _4480;
                                if (_3983)
                                {
                                    bool _2049;
                                    float _2050;
                                    if (_2013)
                                    {
                                        uint _2046 = _1984.CommittedStatus();
                                        float _2048 = _1984.CommittedRayT();
                                        _2049 = _2046 == 1u;
                                        _2050 = _2048;
                                    }
                                    else
                                    {
                                        _2049 = false;
                                        _2050 = 0.0f;
                                    }
                                    bool _2054 = 0u != uint(_2049);
                                    // A lane that hit or was capped takes the test (0x381c-0x3838).
                                    bool _2055 = (_2054 || _capped4) ? false : true;
                                    uint _2113;
                                    uint _2114;
                                    if (_1946 ? _2055 : (_1947 ? _2055 : true))
                                    {
                                        _2113 = 0u;
                                        _2114 = 0u;
                                    }
                                    else
                                    {
                                        float4 _2077 = asfloat(uint4(_587, _587, _587, heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(((min((base_T5_1c0 + 448u), 2147483584u) >> 2u) + 3u) * 4 + 0)));
                                        float _2078 = _2077.w;
                                        float _2089 = asfloat(_2049 ? asuint(_2050) : 1176256512u);
                                        float _2090 = asfloat(_2019);
                                        float _2092 = 0.001000000047497451305389404296875f - _2078;
                                        float _2094 = 0.001000000047497451305389404296875f + _2078;
                                        float _2095 = 0.001000000047497451305389404296875f - asfloat(uint4(_587, _587, _587, heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(((min((base_T5_1c0 + 480u), 2147483584u) >> 2u) + 3u) * 4 + 0))).w;
                                        bool _2096 = _2092 < _2089;
                                        bool _2097 = _2094 > _2090;
                                        bool _2098 = _2089 >= _2095;
                                        bool _2099 = (_2054 || _capped4) ? _2098 : false;
                                        bool _2108 = (_2054 || _capped4) ? ((_2089 < _2090) ? (_2096 ? (_2097 || _2098) : _2098) : (_2096 && _2097)) : false;
                                        _2113 = uint(_448 && (_1946 ? _2099 : (_1947 && _2099)));
                                        _2114 = (_448 && (_1946 ? _2108 : (_1947 && _2108))) ? 4294967295u : 0u;
                                    }
                                    bool _2115 = 4294967295u == _2114;
                                    bool _2121 = _2115 && (0u != _2113);
                                    _4173 = _1972;
                                    _4175 = uint(_448 && (_1946 ? _2115 : (_1947 && _2115)));
                                    _4177 = uint(_448 && (_1946 ? _2121 : (_1947 && _2121)));
                                    _4480 = true;
                                }
                                else
                                {
                                    _4173 = _587;
                                    _4175 = _587;
                                    _4177 = _587;
                                    _4480 = false;
                                }
                                _4174 = _4173;
                                _4176 = _4175;
                                _4178 = _4177;
                                _4450 = _4449;
                                _4481 = _4480;
                            }
                            _2128 = _4174;
                            _2129 = _4176;
                            _2130 = _4178;
                            _4451 = _4450;
                            _3981 = _4481;
                        }
                        uint _3998;
                        uint _4008;
                        uint _4018;
                        uint _4028;
                        uint _4038;
                        uint _4048;
                        uint _4058;
                        uint _4068;
                        uint _4078;
                        uint _4088;
                        uint _4098;
                        uint _4108;
                        uint _4118;
                        uint _4128;
                        uint _4138;
                        uint _4148;
                        bool _4461;
                        if (_3981)
                        {
                            uint _2301;
                            uint _2302;
                            bool _3985;
                            bool _4454;
                            if (_1946 || _1947)
                            {
                                _2301 = _2128;
                                _2302 = _2129;
                                _4454 = _4451;
                                _3985 = true;
                            }
                            else
                            {
                                uint _2132 = 16383u & _1945;
                                uint _2135 = _2132 * 116u;
                                uint _2149 = _2135 + shift_T4_260;
                                uint _2162 = (4290772992u > asuint(asfloat(heap_ByteAddressBuffer(view_T4_260).Load<uint>(_2149)))) ? _2132 : 65535u;
                                uint _4169;
                                uint _4171;
                                bool _4453;
                                bool _4483;
                                if (0u == (_1936 | _2128))
                                {
                                    _48[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                                    bool _2203 = (((((!(isnan(_658) || isnan(_658))) && (!(isnan(_661) || isnan(_661)))) && (!(isnan(_664) || isnan(_664)))) && (!(isnan(_460) || isnan(_460)))) && (!(isnan(_471) || isnan(_471)))) && (!(isnan(_476) || isnan(_476)));
                                    if (_2203)
                                    {
                                        RayDesc _14ident = {float3(_658, _661, _664), 0.0f, float3(_460, _471, _476), 10000.0f};
                                        // Site 5 (console entry 0x39f8): structure view 2, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0xff; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                        _2174.TraceRayInline(_38, 2u, 255u, _14ident);
                                    }
                                    uint _2208;
                                    _2208 = 1176256512u;
                                    uint _2209;
                                    bool _3987;
                                    bool _4452;
                                    // s23, the walk's iteration count (0 at E), and v51, its cap flag.
                                    uint _2206 = 0u;
                                    bool _capped5 = false;
                                    for (;;)
                                    {
                                        bool _2211;
                                        if (_2203)
                                        {
                                            bool _2210 = _2174.Proceed();
                                            _2211 = _2210;
                                        }
                                        else
                                        {
                                            _2211 = false;
                                        }
                                        if (!(0u != uint(_2211)))
                                        {
                                            _4452 = false;
                                            _3987 = true;
                                            break;
                                        }
                                        // The title's stop: a pass counted (0x3bc4), the walk left where the count has reached the cap
                                        // (`s_cmp_le_u32 s32, s23` at 0x3bcc) with its flag set (0x3be0-0x3c00).
                                        _2206 += 1u;
                                        if (_cap <= _2206)
                                        {
                                            _2174.Abort();
                                            _capped5 = true;
                                            _4452 = false;
                                            _3987 = true;
                                            break;
                                        }
                                        float _2286 = _2174.CandidateTriangleRayT();
                                        bool _2287 = _2174.CandidateTriangleFrontFace();
                                        uint _2289 = _2287 ? 254u : 255u;
                                        uint _2292 = _2208 | asuint(_2286);
                                        _2209 = (254u == _2289) ? asuint(((_2292 & 2147483647u) == 0u) ? asfloat(_2292) : min(asfloat(_2208), _2286)) : _2208;
                                        if (_2289 != 254u)
                                        {
                                            _2174.CommitNonOpaqueTriangleHit();
                                        }
                                        _2208 = _2209;
                                    }
                                    uint _4168;
                                    uint _4170;
                                    bool _4482;
                                    if (_3987)
                                    {
                                        bool _2217;
                                        float _2218;
                                        if (_2203)
                                        {
                                            uint _2214 = _2174.CommittedStatus();
                                            float _2216 = _2174.CommittedRayT();
                                            _2217 = _2214 == 1u;
                                            _2218 = _2216;
                                        }
                                        else
                                        {
                                            _2217 = false;
                                            _2218 = 0.0f;
                                        }
                                        bool _2222 = 0u != uint(_2217);
                                        // A lane that hit or was capped takes the test (0x4224-0x423c).
                                        bool _2222c = _2222 || _capped5;
                                        uint _2283;
                                        if (_2222c ? false : true)
                                        {
                                            _2283 = 0u;
                                        }
                                        else
                                        {
                                            float4 _2243 = asfloat(uint4(_587, _587, _587, heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(((min((base_T5_1c0 + 448u), 2147483584u) >> 2u) + 3u) * 4 + 0)));
                                            float _2244 = _2243.w;
                                            float _2245 = asfloat(_1938);
                                            float _2246 = _2244 + _2245;
                                            float _2247 = _2245 - _2244;
                                            float _2248 = asfloat(_2208);
                                            bool _2249 = _2246 > _2248;
                                            float _2250 = asfloat(_2217 ? asuint(_2218) : 1176256512u);
                                            bool _2251 = _2247 < _2250;
                                            uint _4172;
                                            if (_2222c ? (_2249 && _2251) : true)
                                            {
                                                _4172 = 4294967295u;
                                            }
                                            else
                                            {
                                                float _2275 = _2245 - asfloat(uint4(_587, _587, _587, heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(((min((base_T5_1c0 + 480u), 2147483584u) >> 2u) + 3u) * 4 + 0))).w;
                                                bool _2278 = (_2250 < _2248) && (_2250 >= _2275);
                                                _4172 = (_2222c ? (_2249 ? (_2251 ? false : _2278) : _2278) : false) ? 4294967295u : 0u;
                                            }
                                            _2283 = _4172;
                                        }
                                        _4168 = _2162;
                                        _4170 = uint(4294967295u == _2283);
                                        _4482 = true;
                                    }
                                    else
                                    {
                                        _4168 = _587;
                                        _4170 = _587;
                                        _4482 = false;
                                    }
                                    _4169 = _4168;
                                    _4171 = _4170;
                                    _4453 = _4452;
                                    _4483 = _4482;
                                }
                                else
                                {
                                    _4169 = _2162;
                                    _4171 = 0u;
                                    _4453 = _4451;
                                    _4483 = true;
                                }
                                _2301 = _4169;
                                _2302 = _4171;
                                _4454 = _4453;
                                _3985 = _4483;
                            }
                            uint _3997;
                            uint _4007;
                            uint _4017;
                            uint _4027;
                            uint _4037;
                            uint _4047;
                            uint _4057;
                            uint _4067;
                            uint _4077;
                            uint _4087;
                            uint _4097;
                            uint _4107;
                            uint _4117;
                            uint _4127;
                            uint _4137;
                            uint _4147;
                            bool _4460;
                            if (_3985)
                            {
                                uint _3996;
                                uint _4006;
                                uint _4016;
                                uint _4026;
                                uint _4036;
                                uint _4046;
                                uint _4056;
                                uint _4066;
                                uint _4076;
                                uint _4086;
                                uint _4096;
                                uint _4106;
                                uint _4116;
                                uint _4126;
                                uint _4136;
                                uint _4146;
                                bool _4459;
                                if (0u != _1941)
                                {
                                    uint _2318 = 1588u + shift_T4_380;
                                    uint _2327 = 1592u + shift_T4_380;
                                    uint _2336 = 1596u + shift_T4_380;
                                    uint _2345 = 1600u + shift_T4_380;
                                    float _2353 = asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2345));
                                    uint _2354 = 1680u + shift_T4_380;
                                    float _2363 = asfloat(_1938);
                                    float _2364 = mad(_2363, _460, _658);
                                    float _2365 = mad(_2363, _471, _661);
                                    float _2366 = mad(_2363, _476, _664);
                                    float _2367 = mad(-0.25f, _460, _2364);
                                    float _2369 = mad(-0.25f, _471, _2365);
                                    float _2370 = mad(-0.25f, _476, _2366);
                                    uint _2372 = asuint(mad(_2353, _2369, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2327))));
                                    uint _2374 = asuint(mad(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2354)), _2370, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2336))));
                                    uint _2376 = asuint(mad(_2353, _2367, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2318))));
                                    uint _2379;
                                    _2379 = 0u;
                                    bool _3989;
                                    bool _4455;
                                    uint _2377 = 0u;
                                    uint _2381 = _2374;
                                    uint _2383 = _2372;
                                    uint _2385 = _2376;
                                    float _2387;
                                    float _2390;
                                    float _2393;
                                    uint _2396;
                                    uint _2397;
                                    uint _2398;
                                    bool _2401;
                                    for (;;)
                                    {
                                        _2387 = asfloat(_2385);
                                        _2390 = asfloat(_2383);
                                        _2393 = asfloat(_2381);
                                        _2396 = 2147483647u & _2385;
                                        _2397 = 2147483647u & _2383;
                                        _2398 = 2147483647u & _2381;
                                        _2401 = (abs(_2387) >= 1.0f) ? false : ((abs(_2390) >= 1.0f) ? false : (!(abs(_2393) >= 1.0f)));
                                        uint _2430;
                                        if (_2401)
                                        {
                                            _2430 = 0u;
                                        }
                                        else
                                        {
                                            uint _2417 = 1840u + shift_T4_380;
                                            _2430 = ((asuint(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2417))) + 4294967295u) > _2379) ? 4294967295u : 0u;
                                        }
                                        if (4294967295u == _2430)
                                        {
                                            uint _2380 = _2379 + 1u;
                                            uint _3362 = _2380 << 4u;
                                            uint _3363 = _3362 + 1588u;
                                            uint _3364 = _3362 + 1680u;
                                            uint _3380 = _3363 + shift_T4_380;
                                            uint _3388 = _3363 + 4u;
                                            uint _3389 = _3388 + shift_T4_380;
                                            uint _3397 = _3363 + 8u;
                                            uint _3398 = _3397 + shift_T4_380;
                                            uint _3406 = _3363 + 12u;
                                            uint _3407 = _3406 + shift_T4_380;
                                            float _3414 = asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3407 < shift_T4_380) ? _3406 : _3407), 2147483584u) >> 2u) * 4 + 0));
                                            uint _3415 = _3364 + shift_T4_380;
                                            uint _2378 = _2377 + 1u;
                                            if (_2378 < 4096u)
                                            {
                                                _2377 = _2378;
                                                _2379 = _2380;
                                                _2381 = asuint(mad(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3415 < shift_T4_380) ? _3364 : _3415), 2147483584u) >> 2u) * 4 + 0)), _2370, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3398 < shift_T4_380) ? _3397 : _3398), 2147483584u) >> 2u) * 4 + 0))));
                                                _2383 = asuint(mad(_3414, _2369, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3389 < shift_T4_380) ? _3388 : _3389), 2147483584u) >> 2u) * 4 + 0))));
                                                _2385 = asuint(mad(_3414, _2367, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3380 < shift_T4_380) ? _3363 : _3380), 2147483584u) >> 2u) * 4 + 0))));
                                                continue;
                                            }
                                            else
                                            {
                                                _4455 = true;
                                                _3989 = false;
                                                break;
                                            }
                                        }
                                        else
                                        {
                                            _4455 = false;
                                            _3989 = true;
                                            break;
                                        }
                                    }
                                    uint _3995;
                                    uint _4005;
                                    uint _4015;
                                    uint _4025;
                                    uint _4035;
                                    uint _4045;
                                    uint _4055;
                                    uint _4065;
                                    uint _4075;
                                    uint _4085;
                                    uint _4095;
                                    uint _4105;
                                    uint _4115;
                                    uint _4125;
                                    uint _4135;
                                    uint _4145;
                                    bool _4458;
                                    if (_3989)
                                    {
                                        if (!((1.0f < asfloat(_2396)) || ((1.0f < asfloat(_2397)) || (1.0f < asfloat(_2398)))))
                                        {
                                            uint _2455 = 1420u + shift_T4_380;
                                            uint _2464 = asuint(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2455)));
                                            uint _2465 = 1424u + shift_T4_380;
                                            uint _2474 = asuint(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2465)));
                                            float _2475 = mad(_2393, 0.5f, 0.5f);
                                            float _2476 = mad(_2387, 0.5f, 0.5f);
                                            float _2477 = float(_2474);
                                            float _2478 = float(_2464);
                                            float _2481 = _2477 * _2475;
                                            float _2485 = ((_2477 == 0.0f) || (_2475 == 0.0f)) ? 0.0f : _2481;
                                            float _2486 = mad(_2390, 0.5f, 0.5f);
                                            uint _2488 = uint(int(mad(_2477, _2475, -0.5f)));
                                            float _2490 = _2478 * _2486;
                                            bool _2491 = _2478 == 0.0f;
                                            float _2494 = (_2491 || (_2486 == 0.0f)) ? 0.0f : _2490;
                                            uint _2495 = uint(int(mad(_2478, _2476, -0.5f)));
                                            float _2496 = _2478 * _2476;
                                            float _2499 = (_2491 || (_2476 == 0.0f)) ? 0.0f : _2496;
                                            uint _2500 = uint(int(mad(_2478, _2486, -0.5f)));
                                            uint _2706;
                                            uint _2506;
                                            uint _2508;
                                            uint _2510;
                                            uint _2512;
                                            uint _2501 = 0u;
                                            uint _2503 = 0u;
                                            uint _2505 = 4294967295u;
                                            uint _2507 = 4294967295u;
                                            uint _2509 = 4294967295u;
                                            uint _2511 = 0u;
                                            bool _2514;
                                            uint _2515;
                                            bool _2516;
                                            bool _2517;
                                            bool _2519;
                                            for (;;)
                                            {
                                                _2514 = _2464 <= _2500;
                                                _2515 = (_2503 >> 2u) + _2495;
                                                _2516 = _2474 <= _2488;
                                                _2517 = _2464 <= _2515;
                                                _2519 = _2514 || (_2516 || _2517);
                                                uint _2575;
                                                uint _2576;
                                                uint _2577;
                                                uint _2578;
                                                if (_2519)
                                                {
                                                    _2575 = _2505;
                                                    _2576 = _2507;
                                                    _2577 = _2509;
                                                    _2578 = _2511;
                                                }
                                                else
                                                {
                                                    uint _4164;
                                                    uint _4165;
                                                    uint _4166;
                                                    uint _4167;
                                                    if (int(4294967295u) < int((_2488 | _2515) | _2500))
                                                    {
                                                        float _2524 = 0.5f - _2494;
                                                        float _2526 = 0.5f - _2499;
                                                        float _2527 = 0.5f - _2485;
                                                        float _2528 = _2524 + float(int(_2500));
                                                        float _2530 = _2526 + float(int(_2515));
                                                        float _2531 = _2528 * _2528;
                                                        bool _2532 = _2528 == 0.0f;
                                                        float _2534 = _2527 + float(int(_2488));
                                                        float _2537 = rsqrt(mad(_2534, _2534, mad(_2530, _2530, _2532 ? 0.0f : _2531)));
                                                        float _2538 = _2537 * _2528;
                                                        bool _2539 = _2537 == 0.0f;
                                                        float _2541 = (_2539 || _2532) ? 0.0f : _2538;
                                                        float _2542 = _2537 * _2530;
                                                        float _2546 = _2537 * _2534;
                                                        float _2550 = (-0.0f) - _471;
                                                        float _2551 = _2550 * _2541;
                                                        float _2556 = (-0.0f) - _460;
                                                        float _2558 = (-0.0f) - _476;
                                                        float _2560 = clamp(mad((_2539 || (_2534 == 0.0f)) ? 0.0f : _2546, _2558, mad(_2556, (_2539 || (_2530 == 0.0f)) ? 0.0f : _2542, ((_2550 == 0.0f) || (_2541 == 0.0f)) ? 0.0f : _2551)), 0.0f, 1.0f);
                                                        uint _2561 = asuint(_2560);
                                                        float _2562 = asfloat(_2511);
                                                        bool _2563 = _2560 > _2562;
                                                        _4164 = _2563 ? _2488 : _2505;
                                                        _4165 = _2563 ? _2500 : _2507;
                                                        _4166 = _2563 ? _2515 : _2509;
                                                        _4167 = asuint((((_2561 | _2511) & 2147483647u) == 0u) ? asfloat(_2561 & _2511) : max(_2560, _2562));
                                                    }
                                                    else
                                                    {
                                                        _4164 = _2505;
                                                        _4165 = _2507;
                                                        _4166 = _2509;
                                                        _4167 = _2511;
                                                    }
                                                    _2575 = _4164;
                                                    _2576 = _4165;
                                                    _2577 = _4166;
                                                    _2578 = _4167;
                                                }
                                                uint _2579 = 1u + _2488;
                                                bool _2580 = _2474 <= _2579;
                                                uint _2638;
                                                uint _2639;
                                                uint _2640;
                                                uint _2641;
                                                if (_2514 || (_2517 || _2580))
                                                {
                                                    _2638 = _2575;
                                                    _2639 = _2576;
                                                    _2640 = _2577;
                                                    _2641 = _2578;
                                                }
                                                else
                                                {
                                                    uint _4160;
                                                    uint _4161;
                                                    uint _4162;
                                                    uint _4163;
                                                    if (int(4294967295u) < int((_2579 | _2515) | _2500))
                                                    {
                                                        float _2587 = 0.5f - _2494;
                                                        float _2589 = 0.5f - _2499;
                                                        float _2590 = 0.5f - _2485;
                                                        float _2591 = _2587 + float(int(_2500));
                                                        float _2593 = _2589 + float(int(_2515));
                                                        float _2594 = _2591 * _2591;
                                                        bool _2595 = _2591 == 0.0f;
                                                        float _2597 = _2590 + float(int(_2579));
                                                        float _2600 = rsqrt(mad(_2597, _2597, mad(_2593, _2593, _2595 ? 0.0f : _2594)));
                                                        float _2601 = _2600 * _2591;
                                                        bool _2602 = _2600 == 0.0f;
                                                        float _2604 = (_2602 || _2595) ? 0.0f : _2601;
                                                        float _2605 = _2600 * _2593;
                                                        float _2609 = _2600 * _2597;
                                                        float _2613 = (-0.0f) - _471;
                                                        float _2614 = _2613 * _2604;
                                                        float _2619 = (-0.0f) - _460;
                                                        float _2621 = (-0.0f) - _476;
                                                        float _2623 = clamp(mad((_2602 || (_2597 == 0.0f)) ? 0.0f : _2609, _2621, mad(_2619, (_2602 || (_2593 == 0.0f)) ? 0.0f : _2605, ((_2613 == 0.0f) || (_2604 == 0.0f)) ? 0.0f : _2614)), 0.0f, 1.0f);
                                                        uint _2624 = asuint(_2623);
                                                        float _2625 = asfloat(_2578);
                                                        bool _2626 = _2623 > _2625;
                                                        _4160 = _2626 ? _2579 : _2575;
                                                        _4161 = _2626 ? _2500 : _2576;
                                                        _4162 = _2626 ? _2515 : _2577;
                                                        _4163 = asuint((((_2624 | _2578) & 2147483647u) == 0u) ? asfloat(_2624 & _2578) : max(_2623, _2625));
                                                    }
                                                    else
                                                    {
                                                        _4160 = _2575;
                                                        _4161 = _2576;
                                                        _4162 = _2577;
                                                        _4163 = _2578;
                                                    }
                                                    _2638 = _4160;
                                                    _2639 = _4161;
                                                    _2640 = _4162;
                                                    _2641 = _4163;
                                                }
                                                uint _2642 = 1u + _2500;
                                                bool _2644 = _2464 <= _2642;
                                                uint _2702;
                                                uint _2703;
                                                uint _2704;
                                                uint _2705;
                                                if (_2516 || (_2517 || _2644))
                                                {
                                                    _2702 = _2638;
                                                    _2703 = _2639;
                                                    _2704 = _2640;
                                                    _2705 = _2641;
                                                }
                                                else
                                                {
                                                    uint _4156;
                                                    uint _4157;
                                                    uint _4158;
                                                    uint _4159;
                                                    if (int(4294967295u) < int((_2488 | _2515) | _2642))
                                                    {
                                                        float _2651 = 0.5f - _2494;
                                                        float _2653 = 0.5f - _2499;
                                                        float _2654 = 0.5f - _2485;
                                                        float _2655 = _2651 + float(int(_2642));
                                                        float _2657 = _2653 + float(int(_2515));
                                                        float _2658 = _2655 * _2655;
                                                        bool _2659 = _2655 == 0.0f;
                                                        float _2661 = _2654 + float(int(_2488));
                                                        float _2664 = rsqrt(mad(_2661, _2661, mad(_2657, _2657, _2659 ? 0.0f : _2658)));
                                                        float _2665 = _2664 * _2655;
                                                        bool _2666 = _2664 == 0.0f;
                                                        float _2668 = (_2666 || _2659) ? 0.0f : _2665;
                                                        float _2669 = _2664 * _2657;
                                                        float _2673 = _2664 * _2661;
                                                        float _2677 = (-0.0f) - _471;
                                                        float _2678 = _2677 * _2668;
                                                        float _2683 = (-0.0f) - _460;
                                                        float _2685 = (-0.0f) - _476;
                                                        float _2687 = clamp(mad((_2666 || (_2661 == 0.0f)) ? 0.0f : _2673, _2685, mad(_2683, (_2666 || (_2657 == 0.0f)) ? 0.0f : _2669, ((_2677 == 0.0f) || (_2668 == 0.0f)) ? 0.0f : _2678)), 0.0f, 1.0f);
                                                        uint _2688 = asuint(_2687);
                                                        float _2689 = asfloat(_2641);
                                                        bool _2690 = _2687 > _2689;
                                                        _4156 = _2690 ? _2488 : _2638;
                                                        _4157 = _2690 ? _2642 : _2639;
                                                        _4158 = _2690 ? _2515 : _2640;
                                                        _4159 = asuint((((_2688 | _2641) & 2147483647u) == 0u) ? asfloat(_2688 & _2641) : max(_2687, _2689));
                                                    }
                                                    else
                                                    {
                                                        _4156 = _2638;
                                                        _4157 = _2639;
                                                        _4158 = _2640;
                                                        _4159 = _2641;
                                                    }
                                                    _2702 = _4156;
                                                    _2703 = _4157;
                                                    _2704 = _4158;
                                                    _2705 = _4159;
                                                }
                                                _2706 = (_2503 + 1u) + 1u;
                                                if (_2517 || (_2580 || _2644))
                                                {
                                                    _2506 = _2702;
                                                    _2508 = _2703;
                                                    _2510 = _2704;
                                                    _2512 = _2705;
                                                }
                                                else
                                                {
                                                    uint _4152;
                                                    uint _4153;
                                                    uint _4154;
                                                    uint _4155;
                                                    if (int(4294967295u) < int((_2579 | _2515) | _2642))
                                                    {
                                                        float _2713 = 0.5f - _2494;
                                                        float _2715 = 0.5f - _2499;
                                                        float _2716 = 0.5f - _2485;
                                                        float _2717 = _2713 + float(int(_2642));
                                                        float _2719 = _2715 + float(int(_2515));
                                                        float _2720 = _2717 * _2717;
                                                        bool _2721 = _2717 == 0.0f;
                                                        float _2723 = _2716 + float(int(_2579));
                                                        float _2726 = rsqrt(mad(_2723, _2723, mad(_2719, _2719, _2721 ? 0.0f : _2720)));
                                                        float _2727 = _2726 * _2717;
                                                        bool _2728 = _2726 == 0.0f;
                                                        float _2730 = (_2728 || _2721) ? 0.0f : _2727;
                                                        float _2731 = _2726 * _2719;
                                                        float _2735 = _2726 * _2723;
                                                        float _2739 = (-0.0f) - _471;
                                                        float _2740 = _2739 * _2730;
                                                        float _2745 = (-0.0f) - _460;
                                                        float _2747 = (-0.0f) - _476;
                                                        float _2749 = clamp(mad((_2728 || (_2723 == 0.0f)) ? 0.0f : _2735, _2747, mad(_2745, (_2728 || (_2719 == 0.0f)) ? 0.0f : _2731, ((_2739 == 0.0f) || (_2730 == 0.0f)) ? 0.0f : _2740)), 0.0f, 1.0f);
                                                        uint _2750 = asuint(_2749);
                                                        float _2751 = asfloat(_2705);
                                                        bool _2752 = _2749 > _2751;
                                                        _4152 = _2752 ? _2579 : _2702;
                                                        _4153 = _2752 ? _2642 : _2703;
                                                        _4154 = _2752 ? _2515 : _2704;
                                                        _4155 = asuint((((_2750 | _2705) & 2147483647u) == 0u) ? asfloat(_2750 & _2705) : max(_2749, _2751));
                                                    }
                                                    else
                                                    {
                                                        _4152 = _2702;
                                                        _4153 = _2703;
                                                        _4154 = _2704;
                                                        _4155 = _2705;
                                                    }
                                                    _2506 = _4152;
                                                    _2508 = _4153;
                                                    _2510 = _4154;
                                                    _2512 = _4155;
                                                }
                                                uint _2504 = (_2706 + 1u) + 1u;
                                                uint _2502 = _2501 + 1u;
                                                if ((_2504 == 8u) || (_2502 >= 4096u))
                                                {
                                                    break;
                                                }
                                                else
                                                {
                                                    _2501 = _2502;
                                                    _2503 = _2504;
                                                    _2505 = _2506;
                                                    _2507 = _2508;
                                                    _2509 = _2510;
                                                    _2511 = _2512;
                                                    continue;
                                                }
                                            }
                                            if (4294967295u != _2510)
                                            {
                                                uint slot_T5_120 = table_lists.Load<uint>(((_79 + 288u) >> 5u) << 2u);
                                                uint view_T5_120 = min(slot_T5_120, 999999u);
                                                heap_RWBuffer_float4(view_T5_120)[min((((_2506 + (((_2464 * uint(float(_2379))) * _2464) * _2474)) + (_2474 * _2508)) + ((_2474 * _2510) * _2464)), 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                                            }
                                        }
                                        float _2815 = _2363 + _562;
                                        uint _2816 = asuint(_2815);
                                        uint _3994;
                                        uint _4004;
                                        uint _4014;
                                        uint _4024;
                                        uint _4034;
                                        uint _4044;
                                        uint _4054;
                                        uint _4064;
                                        uint _4074;
                                        uint _4084;
                                        uint _4094;
                                        uint _4104;
                                        uint _4114;
                                        uint _4124;
                                        uint _4134;
                                        uint _4144;
                                        bool _4457;
                                        if ((32.0f > _196) ? (!(asfloat(heap_ByteAddressBuffer(view_T5_1c0).Load<uint>((min((base_T5_1c0 + 160u), 2147483584u) >> 2u) * 4 + 0)) >= _2815)) : true)
                                        {
                                            _3994 = _197;
                                            _4004 = _1931;
                                            _4014 = _2301;
                                            _4024 = _1932;
                                            _4034 = _1933;
                                            _4044 = _1934;
                                            _4054 = _1935;
                                            _4064 = _1936;
                                            _4074 = _1937;
                                            _4084 = _2816;
                                            _4094 = _1939;
                                            _4104 = _1940;
                                            _4114 = _1942;
                                            _4124 = _2302;
                                            _4134 = _2130;
                                            _4144 = _1941;
                                            _4457 = _4455;
                                        }
                                        else
                                        {
                                            uint _2837 = 1200u + shift_T4_380;
                                            uint _2845 = 1204u + shift_T4_380;
                                            uint _2853 = 1208u + shift_T4_380;
                                            uint _2861 = 1212u + shift_T4_380;
                                            float _2868 = asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2861));
                                            uint _2869 = 1292u + shift_T4_380;
                                            uint _2878 = asuint(mad(_2868, _2364, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2837))));
                                            uint _2882 = asuint(mad(_2868, _2365, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2845))));
                                            uint _2885;
                                            uint _2887;
                                            _2885 = 0u;
                                            _2887 = asuint(mad(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2869)), _2366, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2853))));
                                            bool _3991;
                                            bool _4456;
                                            uint _2883 = 0u;
                                            uint _2889 = _2882;
                                            uint _2891 = _2878;
                                            float _2893;
                                            float _2896;
                                            float _2899;
                                            uint _2904;
                                            bool _2907;
                                            for (;;)
                                            {
                                                _2893 = asfloat(_2891);
                                                bool _2895 = abs(_2893) > 1.0f;
                                                _2896 = asfloat(_2889);
                                                bool _2898 = abs(_2896) > 1.0f;
                                                _2899 = asfloat(_2887);
                                                bool _2901 = abs(_2899) > 1.0f;
                                                _2904 = (_2895 || (_2898 || _2901)) ? 4294967295u : 0u;
                                                _2907 = _2895 ? false : (_2898 ? false : (!_2901));
                                                uint _2935;
                                                if (_2907)
                                                {
                                                    _2935 = 0u;
                                                }
                                                else
                                                {
                                                    uint _2923 = 1836u + shift_T4_380;
                                                    _2935 = ((asuint(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2923))) + 4294967295u) > _2885) ? 4294967295u : 0u;
                                                }
                                                if (4294967295u == _2935)
                                                {
                                                    uint _2886 = _2885 + 1u;
                                                    uint _3296 = _2886 << 4u;
                                                    uint _3297 = _3296 + 1200u;
                                                    uint _3298 = _3296 + 1292u;
                                                    uint _3314 = _3297 + shift_T4_380;
                                                    uint _3322 = _3297 + 4u;
                                                    uint _3323 = _3322 + shift_T4_380;
                                                    uint _3331 = _3297 + 8u;
                                                    uint _3332 = _3331 + shift_T4_380;
                                                    uint _3340 = _3297 + 12u;
                                                    uint _3341 = _3340 + shift_T4_380;
                                                    float _3348 = asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3341 < shift_T4_380) ? _3340 : _3341), 2147483584u) >> 2u) * 4 + 0));
                                                    uint _3349 = _3298 + shift_T4_380;
                                                    uint _2884 = _2883 + 1u;
                                                    if (_2884 < 4096u)
                                                    {
                                                        _2883 = _2884;
                                                        _2885 = _2886;
                                                        _2887 = asuint(mad(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3349 < shift_T4_380) ? _3298 : _3349), 2147483584u) >> 2u) * 4 + 0)), _2366, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3332 < shift_T4_380) ? _3331 : _3332), 2147483584u) >> 2u) * 4 + 0))));
                                                        _2889 = asuint(mad(_3348, _2365, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3323 < shift_T4_380) ? _3322 : _3323), 2147483584u) >> 2u) * 4 + 0))));
                                                        _2891 = asuint(mad(_3348, _2364, asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>((min(((_3314 < shift_T4_380) ? _3297 : _3314), 2147483584u) >> 2u) * 4 + 0))));
                                                        continue;
                                                    }
                                                    else
                                                    {
                                                        _4456 = true;
                                                        _3991 = false;
                                                        break;
                                                    }
                                                }
                                                else
                                                {
                                                    _4456 = false;
                                                    _3991 = true;
                                                    break;
                                                }
                                            }
                                            uint _3993;
                                            uint _4003;
                                            uint _4013;
                                            uint _4023;
                                            uint _4033;
                                            uint _4043;
                                            uint _4053;
                                            uint _4063;
                                            uint _4073;
                                            uint _4083;
                                            uint _4093;
                                            uint _4103;
                                            uint _4113;
                                            uint _4123;
                                            uint _4133;
                                            uint _4143;
                                            if (_3991)
                                            {
                                                uint _3992;
                                                uint _4002;
                                                uint _4012;
                                                uint _4022;
                                                uint _4032;
                                                uint _4042;
                                                uint _4052;
                                                uint _4062;
                                                uint _4072;
                                                uint _4082;
                                                uint _4092;
                                                uint _4102;
                                                uint _4112;
                                                uint _4122;
                                                uint _4132;
                                                uint _4142;
                                                if (4294967295u == _2904)
                                                {
                                                    _3992 = _2887;
                                                    _4002 = _1931;
                                                    _4012 = _2301;
                                                    _4022 = _1932;
                                                    _4032 = _1933;
                                                    _4042 = _1934;
                                                    _4052 = _1935;
                                                    _4062 = _1936;
                                                    _4072 = _1937;
                                                    _4082 = _2816;
                                                    _4092 = _1939;
                                                    _4102 = _1940;
                                                    _4112 = _1942;
                                                    _4122 = _2302;
                                                    _4132 = _2130;
                                                    _4142 = _1941;
                                                }
                                                else
                                                {
                                                    uint _2953 = 1032u + shift_T4_380;
                                                    uint _2961 = asuint(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2953)));
                                                    uint _2962 = 1036u + shift_T4_380;
                                                    uint _2971 = asuint(asfloat(heap_ByteAddressBuffer(view_T4_380).Load<uint>(_2962)));
                                                    float2 _2996 = asfloat(uint2(_587, heap_ByteAddressBuffer(view_T5_1c0).Load<uint>(((min((base_T5_1c0 + 112u), 2147483584u) >> 2u) + 1u) * 4 + 0)));
                                                    float _2997 = _2996.y;
                                                    float _2999 = mad(_2899, 0.5f, 0.5f);
                                                    float _3000 = mad(_2896, 0.5f, 0.5f);
                                                    float _3001 = mad(_2893, 0.5f, 0.5f);
                                                    uint _3002 = uint(float(_2885));
                                                    float _3003 = float(_2971);
                                                    float _3004 = float(_2961);
                                                    float _3007 = _3003 * _2999;
                                                    float _3011 = ((_3003 == 0.0f) || (_2999 == 0.0f)) ? 0.0f : _3007;
                                                    float _3013 = _3004 * _3000;
                                                    bool _3014 = _3004 == 0.0f;
                                                    float _3017 = (_3014 || (_3000 == 0.0f)) ? 0.0f : _3013;
                                                    uint _3018 = uint(int(mad(_3003, _2999, -0.5f)));
                                                    uint _3019 = uint(int(mad(_3004, _3001, -0.5f)));
                                                    float _3020 = _3004 * _3001;
                                                    float _3023 = (_3014 || (_3001 == 0.0f)) ? 0.0f : _3020;
                                                    uint _3024 = uint(int(mad(_3004, _3000, -0.5f)));
                                                    uint _3228;
                                                    uint _3025 = 0u;
                                                    uint _3027 = 0u;
                                                    bool _3030;
                                                    uint _3031;
                                                    bool _3032;
                                                    bool _3033;
                                                    bool _3035;
                                                    for (;;)
                                                    {
                                                        _3030 = _2961 <= _3024;
                                                        _3031 = (_3027 >> 2u) + _3019;
                                                        _3032 = _2971 <= _3018;
                                                        _3033 = _2961 <= _3031;
                                                        _3035 = _3030 || (_3032 || _3033);
                                                        uint slot_T4_ec0 = table_lists.Load<uint>(((_110 + 3776u) >> 5u) << 2u);
                                                        uint view_T4_ec0 = min(slot_T4_ec0, 999999u);
                                                        if (!_3035)
                                                        {
                                                            if (int(4294967295u) < int((_3018 | _3031) | _3024))
                                                            {
                                                                float _3040 = 0.5f - _3017;
                                                                float _3042 = 0.5f - _3023;
                                                                float _3043 = _3040 + float(int(_3024));
                                                                float _3045 = _3042 + float(int(_3031));
                                                                float _3046 = 0.5f - _3011;
                                                                float _3047 = _3043 * _3043;
                                                                bool _3048 = _3043 == 0.0f;
                                                                float _3050 = _3046 + float(int(_3018));
                                                                float _3053 = rsqrt(mad(_3050, _3050, mad(_3045, _3045, _3048 ? 0.0f : _3047)));
                                                                float _3054 = _3053 * _3043;
                                                                bool _3055 = _3053 == 0.0f;
                                                                float _3057 = (_3055 || _3048) ? 0.0f : _3054;
                                                                float _3058 = _3053 * _3045;
                                                                float _3062 = _3053 * _3050;
                                                                float _3066 = (-0.0f) - _471;
                                                                float _3067 = _3066 * _3057;
                                                                float _3072 = (-0.0f) - _460;
                                                                float _3074 = (-0.0f) - _476;
                                                                if (0.0f < clamp(mad((_3055 || (_3050 == 0.0f)) ? 0.0f : _3062, _3074, mad(_3072, (_3055 || (_3045 == 0.0f)) ? 0.0f : _3058, ((_3066 == 0.0f) || (_3057 == 0.0f)) ? 0.0f : _3067)), 0.0f, 1.0f))
                                                                {
                                                                    heap_RWBuffer_float4(view_T4_ec0)[min((((_3018 + (((_2961 * _3002) * _2961) * _2971)) + (_2971 * _3024)) + ((_2971 * _3031) * _2961)), 134217727u)] = _2997.xxxx;
                                                                }
                                                            }
                                                        }
                                                        uint _3097 = 1u + _3018;
                                                        bool _3098 = _2971 <= _3097;
                                                        if (!(_3030 || (_3033 || _3098)))
                                                        {
                                                            if (int(4294967295u) < int((_3097 | _3031) | _3024))
                                                            {
                                                                float _3105 = 0.5f - _3017;
                                                                float _3107 = 0.5f - _3023;
                                                                float _3108 = _3105 + float(int(_3024));
                                                                float _3110 = _3107 + float(int(_3031));
                                                                float _3111 = 0.5f - _3011;
                                                                float _3112 = _3108 * _3108;
                                                                bool _3113 = _3108 == 0.0f;
                                                                float _3115 = _3111 + float(int(_3097));
                                                                float _3118 = rsqrt(mad(_3115, _3115, mad(_3110, _3110, _3113 ? 0.0f : _3112)));
                                                                float _3119 = _3118 * _3108;
                                                                bool _3120 = _3118 == 0.0f;
                                                                float _3122 = (_3120 || _3113) ? 0.0f : _3119;
                                                                float _3123 = _3118 * _3110;
                                                                float _3127 = _3118 * _3115;
                                                                float _3131 = (-0.0f) - _471;
                                                                float _3132 = _3131 * _3122;
                                                                float _3137 = (-0.0f) - _460;
                                                                float _3139 = (-0.0f) - _476;
                                                                if (0.0f < clamp(mad((_3120 || (_3115 == 0.0f)) ? 0.0f : _3127, _3139, mad(_3137, (_3120 || (_3110 == 0.0f)) ? 0.0f : _3123, ((_3131 == 0.0f) || (_3122 == 0.0f)) ? 0.0f : _3132)), 0.0f, 1.0f))
                                                                {
                                                                    heap_RWBuffer_float4(view_T4_ec0)[min((((_3097 + (((_2961 * _3002) * _2961) * _2971)) + (_2971 * _3024)) + ((_2971 * _3031) * _2961)), 134217727u)] = _2997.xxxx;
                                                                }
                                                            }
                                                        }
                                                        uint _3162 = 1u + _3024;
                                                        bool _3164 = _2961 <= _3162;
                                                        if (!(_3032 || (_3033 || _3164)))
                                                        {
                                                            if (int(4294967295u) < int((_3018 | _3031) | _3162))
                                                            {
                                                                float _3171 = 0.5f - _3017;
                                                                float _3173 = 0.5f - _3023;
                                                                float _3174 = _3171 + float(int(_3162));
                                                                float _3176 = _3173 + float(int(_3031));
                                                                float _3177 = 0.5f - _3011;
                                                                float _3178 = _3174 * _3174;
                                                                bool _3179 = _3174 == 0.0f;
                                                                float _3181 = _3177 + float(int(_3018));
                                                                float _3184 = rsqrt(mad(_3181, _3181, mad(_3176, _3176, _3179 ? 0.0f : _3178)));
                                                                float _3185 = _3184 * _3174;
                                                                bool _3186 = _3184 == 0.0f;
                                                                float _3188 = (_3186 || _3179) ? 0.0f : _3185;
                                                                float _3189 = _3184 * _3176;
                                                                float _3193 = _3184 * _3181;
                                                                float _3197 = (-0.0f) - _471;
                                                                float _3198 = _3197 * _3188;
                                                                float _3203 = (-0.0f) - _460;
                                                                float _3205 = (-0.0f) - _476;
                                                                if (0.0f < clamp(mad((_3186 || (_3181 == 0.0f)) ? 0.0f : _3193, _3205, mad(_3203, (_3186 || (_3176 == 0.0f)) ? 0.0f : _3189, ((_3197 == 0.0f) || (_3188 == 0.0f)) ? 0.0f : _3198)), 0.0f, 1.0f))
                                                                {
                                                                    heap_RWBuffer_float4(view_T4_ec0)[min((((_3018 + (((_2961 * _3002) * _2961) * _2971)) + (_2971 * _3162)) + ((_2971 * _3031) * _2961)), 134217727u)] = _2997.xxxx;
                                                                }
                                                            }
                                                        }
                                                        _3228 = (_3027 + 1u) + 1u;
                                                        if (!(_3033 || (_3098 || _3164)))
                                                        {
                                                            if (int(4294967295u) < int((_3097 | _3031) | _3162))
                                                            {
                                                                float _3235 = 0.5f - _3017;
                                                                float _3237 = 0.5f - _3023;
                                                                float _3238 = _3235 + float(int(_3162));
                                                                float _3240 = _3237 + float(int(_3031));
                                                                float _3241 = 0.5f - _3011;
                                                                float _3242 = _3238 * _3238;
                                                                bool _3243 = _3238 == 0.0f;
                                                                float _3245 = _3241 + float(int(_3097));
                                                                float _3248 = rsqrt(mad(_3245, _3245, mad(_3240, _3240, _3243 ? 0.0f : _3242)));
                                                                float _3249 = _3248 * _3238;
                                                                bool _3250 = _3248 == 0.0f;
                                                                float _3252 = (_3250 || _3243) ? 0.0f : _3249;
                                                                float _3253 = _3248 * _3240;
                                                                float _3257 = _3248 * _3245;
                                                                float _3261 = (-0.0f) - _471;
                                                                float _3262 = _3261 * _3252;
                                                                float _3267 = (-0.0f) - _460;
                                                                float _3269 = (-0.0f) - _476;
                                                                if (0.0f < clamp(mad((_3250 || (_3245 == 0.0f)) ? 0.0f : _3257, _3269, mad(_3267, (_3250 || (_3240 == 0.0f)) ? 0.0f : _3253, ((_3261 == 0.0f) || (_3252 == 0.0f)) ? 0.0f : _3262)), 0.0f, 1.0f))
                                                                {
                                                                    heap_RWBuffer_float4(view_T4_ec0)[min((((_3097 + (((_2961 * _3002) * _2961) * _2971)) + (_2971 * _3162)) + ((_2971 * _3031) * _2961)), 134217727u)] = _2997.xxxx;
                                                                }
                                                            }
                                                        }
                                                        uint _3028 = (_3228 + 1u) + 1u;
                                                        uint _3026 = _3025 + 1u;
                                                        if ((_3028 == 8u) || (_3026 >= 4096u))
                                                        {
                                                            break;
                                                        }
                                                        else
                                                        {
                                                            _3025 = _3026;
                                                            _3027 = _3028;
                                                            continue;
                                                        }
                                                    }
                                                    _3992 = _3018;
                                                    _4002 = _1931;
                                                    _4012 = _2301;
                                                    _4022 = _1932;
                                                    _4032 = _1933;
                                                    _4042 = _1934;
                                                    _4052 = _1935;
                                                    _4062 = _1936;
                                                    _4072 = _1937;
                                                    _4082 = _2816;
                                                    _4092 = _1939;
                                                    _4102 = _1940;
                                                    _4112 = _1942;
                                                    _4122 = _2302;
                                                    _4132 = _2130;
                                                    _4142 = _1941;
                                                }
                                                _3993 = _3992;
                                                _4003 = _4002;
                                                _4013 = _4012;
                                                _4023 = _4022;
                                                _4033 = _4032;
                                                _4043 = _4042;
                                                _4053 = _4052;
                                                _4063 = _4062;
                                                _4073 = _4072;
                                                _4083 = _4082;
                                                _4093 = _4092;
                                                _4103 = _4102;
                                                _4113 = _4112;
                                                _4123 = _4122;
                                                _4133 = _4132;
                                                _4143 = _4142;
                                            }
                                            else
                                            {
                                                _3993 = _587;
                                                _4003 = _587;
                                                _4013 = _587;
                                                _4023 = _587;
                                                _4033 = _587;
                                                _4043 = _587;
                                                _4053 = _587;
                                                _4063 = _587;
                                                _4073 = _587;
                                                _4083 = _587;
                                                _4093 = _587;
                                                _4103 = _587;
                                                _4113 = _587;
                                                _4123 = _587;
                                                _4133 = _587;
                                                _4143 = _587;
                                            }
                                            _3994 = _3993;
                                            _4004 = _4003;
                                            _4014 = _4013;
                                            _4024 = _4023;
                                            _4034 = _4033;
                                            _4044 = _4043;
                                            _4054 = _4053;
                                            _4064 = _4063;
                                            _4074 = _4073;
                                            _4084 = _4083;
                                            _4094 = _4093;
                                            _4104 = _4103;
                                            _4114 = _4113;
                                            _4124 = _4123;
                                            _4134 = _4133;
                                            _4144 = _4143;
                                            _4457 = _4456;
                                        }
                                        _3995 = _3994;
                                        _4005 = _4004;
                                        _4015 = _4014;
                                        _4025 = _4024;
                                        _4035 = _4034;
                                        _4045 = _4044;
                                        _4055 = _4054;
                                        _4065 = _4064;
                                        _4075 = _4074;
                                        _4085 = _4084;
                                        _4095 = _4094;
                                        _4105 = _4104;
                                        _4115 = _4114;
                                        _4125 = _4124;
                                        _4135 = _4134;
                                        _4145 = _4144;
                                        _4458 = _4457;
                                    }
                                    else
                                    {
                                        _3995 = _587;
                                        _4005 = _587;
                                        _4015 = _587;
                                        _4025 = _587;
                                        _4035 = _587;
                                        _4045 = _587;
                                        _4055 = _587;
                                        _4065 = _587;
                                        _4075 = _587;
                                        _4085 = _587;
                                        _4095 = _587;
                                        _4105 = _587;
                                        _4115 = _587;
                                        _4125 = _587;
                                        _4135 = _587;
                                        _4145 = _587;
                                        _4458 = _4455;
                                    }
                                    _3996 = _3995;
                                    _4006 = _4005;
                                    _4016 = _4015;
                                    _4026 = _4025;
                                    _4036 = _4035;
                                    _4046 = _4045;
                                    _4056 = _4055;
                                    _4066 = _4065;
                                    _4076 = _4075;
                                    _4086 = _4085;
                                    _4096 = _4095;
                                    _4106 = _4105;
                                    _4116 = _4115;
                                    _4126 = _4125;
                                    _4136 = _4135;
                                    _4146 = _4145;
                                    _4459 = _4458;
                                }
                                else
                                {
                                    _3996 = _197;
                                    _4006 = _1931;
                                    _4016 = _2301;
                                    _4026 = _1932;
                                    _4036 = _1933;
                                    _4046 = _1934;
                                    _4056 = _1935;
                                    _4066 = _1936;
                                    _4076 = _1937;
                                    _4086 = _1938;
                                    _4096 = _1939;
                                    _4106 = _1940;
                                    _4116 = _1942;
                                    _4126 = _2302;
                                    _4136 = _2130;
                                    _4146 = 0u;
                                    _4459 = _4454;
                                }
                                _3997 = _3996;
                                _4007 = _4006;
                                _4017 = _4016;
                                _4027 = _4026;
                                _4037 = _4036;
                                _4047 = _4046;
                                _4057 = _4056;
                                _4067 = _4066;
                                _4077 = _4076;
                                _4087 = _4086;
                                _4097 = _4096;
                                _4107 = _4106;
                                _4117 = _4116;
                                _4127 = _4126;
                                _4137 = _4136;
                                _4147 = _4146;
                                _4460 = _4459;
                            }
                            else
                            {
                                _3997 = _587;
                                _4007 = _587;
                                _4017 = _587;
                                _4027 = _587;
                                _4037 = _587;
                                _4047 = _587;
                                _4057 = _587;
                                _4067 = _587;
                                _4077 = _587;
                                _4087 = _587;
                                _4097 = _587;
                                _4107 = _587;
                                _4117 = _587;
                                _4127 = _587;
                                _4137 = _587;
                                _4147 = _587;
                                _4460 = _4454;
                            }
                            _3998 = _3997;
                            _4008 = _4007;
                            _4018 = _4017;
                            _4028 = _4027;
                            _4038 = _4037;
                            _4048 = _4047;
                            _4058 = _4057;
                            _4068 = _4067;
                            _4078 = _4077;
                            _4088 = _4087;
                            _4098 = _4097;
                            _4108 = _4107;
                            _4118 = _4117;
                            _4128 = _4127;
                            _4138 = _4137;
                            _4148 = _4147;
                            _4461 = _4460;
                        }
                        else
                        {
                            _3998 = _587;
                            _4008 = _587;
                            _4018 = _587;
                            _4028 = _587;
                            _4038 = _587;
                            _4048 = _587;
                            _4058 = _587;
                            _4068 = _587;
                            _4078 = _587;
                            _4088 = _587;
                            _4098 = _587;
                            _4108 = _587;
                            _4118 = _587;
                            _4128 = _587;
                            _4138 = _587;
                            _4148 = _587;
                            _4461 = _4451;
                        }
                        _3999 = _3998;
                        _4009 = _4008;
                        _4019 = _4018;
                        _4029 = _4028;
                        _4039 = _4038;
                        _4049 = _4048;
                        _4059 = _4058;
                        _4069 = _4068;
                        _4079 = _4078;
                        _4089 = _4088;
                        _4099 = _4098;
                        _4109 = _4108;
                        _4119 = _4118;
                        _4129 = _4128;
                        _4139 = _4138;
                        _4149 = _4148;
                        _4462 = _4461;
                    }
                    else
                    {
                        _3999 = _587;
                        _4009 = _587;
                        _4019 = _587;
                        _4029 = _587;
                        _4039 = _587;
                        _4049 = _587;
                        _4059 = _587;
                        _4069 = _587;
                        _4079 = _587;
                        _4089 = _587;
                        _4099 = _587;
                        _4109 = _587;
                        _4119 = _587;
                        _4129 = _587;
                        _4139 = _587;
                        _4149 = _587;
                        _4462 = _4448;
                    }
                    _4000 = _3999;
                    _4010 = _4009;
                    _4020 = _4019;
                    _4030 = _4029;
                    _4040 = _4039;
                    _4050 = _4049;
                    _4060 = _4059;
                    _4070 = _4069;
                    _4080 = _4079;
                    _4090 = _4089;
                    _4100 = _4099;
                    _4110 = _4109;
                    _4120 = _4119;
                    _4130 = _4129;
                    _4140 = _4139;
                    _4150 = _4149;
                    _4463 = _4462;
                }
                else
                {
                    _4000 = _587;
                    _4010 = _587;
                    _4020 = _587;
                    _4030 = _587;
                    _4040 = _587;
                    _4050 = _587;
                    _4060 = _587;
                    _4070 = _587;
                    _4080 = _587;
                    _4090 = _587;
                    _4100 = _587;
                    _4110 = _587;
                    _4120 = _587;
                    _4130 = _587;
                    _4140 = _587;
                    _4150 = _587;
                    _4463 = _4438;
                }
                _4001 = _4000;
                _4011 = _4010;
                _4021 = _4020;
                _4031 = _4030;
                _4041 = _4040;
                _4051 = _4050;
                _4061 = _4060;
                _4071 = _4070;
                _4081 = _4080;
                _4091 = _4090;
                _4101 = _4100;
                _4111 = _4110;
                _4121 = _4120;
                _4131 = _4130;
                _4141 = _4140;
                _4151 = _4150;
                _3965 = _4463;
            }
            else
            {
                _4001 = _587;
                _4011 = _587;
                _4021 = _587;
                _4031 = _587;
                _4041 = _587;
                _4051 = _587;
                _4061 = _587;
                _4071 = _587;
                _4081 = _587;
                _4091 = _587;
                _4101 = _587;
                _4111 = _587;
                _4121 = _587;
                _4131 = _587;
                _4141 = _587;
                _4151 = _587;
                _3965 = _4432;
            }
            if (_3965)
            {
                return;
            }
            _3492 = _4001;
            _3493 = _4011;
            _3494 = _4021;
            _3495 = _4031;
            _3496 = _4041;
            _3497 = _4051;
            _3498 = _4061;
            _3499 = _4071;
            _3500 = _4081;
            _3501 = _4091;
            _3502 = _4101;
            _3503 = _4111;
            _3504 = _4121;
            _3505 = _4131;
            _3506 = _4141;
            _3507 = _4151;
        }
        float _3510 = asfloat(_3503);
        float _3511 = 2047.0f * _3510;
        uint _3518 = _3501 & 2147483647u;
        uint _3519 = _3518 - 939524096u;
        uint _3526 = ((_3519 + 4095u) + ((_3519 >> 13u) & 1u)) >> 13u;
        uint _3533 = _3518 >> 23u;
        uint _3534 = 126u - _3533;
        uint _3537 = (_3534 > 31u) ? 31u : _3534;
        uint _3542 = (_3533 == 0u) ? 0u : ((_3518 & 8388607u) | 8388608u);
        uint _3543 = _3542 >> _3537;
        uint _3544 = _3537 - 1u;
        float _3570 = asfloat(_3498);
        float _3571 = 2047.0f * _3570;
        uint _3634 = (_175 << 1u) + _175;
        uint slot_T5_160 = table_lists.Load<uint>(((_79 + 352u) >> 5u) << 2u);
        uint view_T5_160 = min(slot_T5_160, 999999u);
        heap_RWBuffer_float4(view_T5_160)[_3634] = asfloat((((_3493 << 27u) | ((0u != _3506) ? 32768u : 0u)) | (uint((_3570 == 0.0f) ? 0.0f : _3571) << 16u)) | (32767u & ((_3492 & 4294901760u) | ((((_3518 > 2139095040u) ? (((_3518 >> 13u) & 1023u) | 32256u) : ((_3518 < 947912704u) ? (_3543 + (((_3542 >> _3544) & 1u) & (uint((_3542 & ((1u << _3544) - 1u)) != 0u) | (_3543 & 1u)))) : ((_3518 == 2139095040u) ? 31744u : ((_3526 >= 31744u) ? 31744u : _3526)))) | ((_3501 >> 16u) & 32768u)) & 65535u)))).xxxx;
        heap_RWBuffer_float4(view_T5_160)[1u + _3634] = asfloat(((130048u & (_3504 << 10u)) | (_3497 << 17u)) | (1023u & _3496)).xxxx;
        heap_RWBuffer_float4(view_T5_160)[2u + _3634] = asfloat(((((((0u != _3505) ? 268435456u : 0u) | ((0u != _3502) ? 1073741824u : 0u)) | ((0u != _3507) ? 2147483648u : 0u)) | uint((_3510 == 0.0f) ? 0.0f : _3511)) | (268433408u & (_3500 << 11u))) | ((0u != _3499) ? 536870912u : 0u)).xxxx;
        uint slot_T5_180 = table_lists.Load<uint>(((_79 + 384u) >> 5u) << 2u);
        uint view_T5_180 = min(slot_T5_180, 999999u);
        heap_RWBuffer_float4(view_T5_180)[_175] = asfloat(_3495).xxxx;
        _3652 = _3494;
    }
    else
    {
        _3652 = 65535u;
    }
    bool _3653 = 65535u != _3652;
    if (_3653)
    {
        uint slot_T5_140 = table_lists.Load<uint>(((_79 + 320u) >> 5u) << 2u);
        uint view_T5_140 = min(slot_T5_140, 999999u);
        heap_RWBuffer_float4(view_T5_140)[(_137 << 7u) + _136] = asfloat(_3652).xxxx;
    }
    uint slot_T5_100 = table_lists.Load<uint>(((_79 + 256u) >> 5u) << 2u);
    uint view_T5_100 = min(slot_T5_100, 999999u);
    uint shift_T5_100 = view_shifts.Load<uint>((min((min(slot_T5_100, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0);
    uint _3680;
    uint _3677 = 0u;
    uint _3679 = 1u;
    bool _3681;
    for (;;)
    {
        _3681 = 0u != _3679;
        if (_3681)
        {
            uint _3682 = WaveReadLaneFirst(_3652);
            bool _3683 = _3682 == _3652;
            if (!(_3653 ? (!_3683) : true))
            {
                bool _3686 = _3653 && _3683;
                uint _3688 = WaveActiveSum(uint(_3686));
                if (firstbitlow(WaveActiveBallot(_3686).x) == countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)))
                {
                    uint _3700 = _3682 * 4u;
                    uint _3714 = _3700 + shift_T5_100;
                    uint _3723;
                    heap_RWByteAddressBuffer(view_T5_100).InterlockedAdd((min(((_3714 < shift_T5_100) ? _3700 : _3714), 2147483584u) >> 2u) * 4 + 0, _3688, _3723);
                }
            }
            _3680 = 1u ^ uint(_3683);
        }
        else
        {
            _3680 = 0u;
        }
        uint _3678 = _3677 + 1u;
        if ((countbits(WaveActiveBallot(0u != _3680).x) != 0u) && (_3678 < 4096u))
        {
            _3677 = _3678;
            _3679 = _3680;
            continue;
        }
        else
        {
            break;
        }
    }
}

[WaveSize(32)]
[numthreads(32, 1, 1)]
void main(SPIRV_Cross_Input stage_input)
{
    gl_WorkGroupID = stage_input.gl_WorkGroupID;
    gl_LocalInvocationIndex = stage_input.gl_LocalInvocationIndex;
    comp_main();
}
