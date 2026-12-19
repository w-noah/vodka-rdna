// b58eb3ca6ee46427, compute: IrradianceCache_GatherVBuffer_WithFar.
//
// From VODKA v0.7.7 (github.com/skuza-oss/vodka, GPL-3.0-or-later). Modified for vodka-rdna on 2026-12-18: what only
// a committed triangle hit has is read behind the test for one (apps/larp/src/guarded.rs).
//
// The layer's translation of the console program with its query sites as host ray queries (the translator's
// substitution of the walks, emit/sites.rs, by the program's entry in emit/sites/table.rs), turned into
// HLSL (dxil-spirv, then SPIRV-Cross) with its bindings restored as
// the translation makes them (README "Bindings"): heap views through ResourceDescriptorHeap typed as the
// translation's handles, at the slots it reads from the table lists (t252 space1), with this host's view
// heap clamps (null slot 999999; Bounds below says which went); user data b0 space0, 20 dwords as the translation without a table entry
// numbers them (the substituted translation numbers every dword the code reads the same); each RayQuery
// with the flags the DXIL allocates it with; [WaveSize(32)] [numthreads(32, 1, 1)]; the structure views in
// b58eb3ca6ee46427.compute.views (view 0 at t248 space1, table at root parameter 1 dword 32; view 1 at t249
// space1, table at root parameter 1 dword 16; view 2 at t250 space1, table at root parameter 1 dword 48).
// Every name is a number of the decompile. Each TraceRayInline is marked with its site.
// After it, the console's waterfall loops over the wave's textures (texture size reads) were made one read
// of the lane's own texture, its heap index marked NonUniformResourceIndex.
// Slots: each view table's slot is read from its list (t252) once, before the statement that holds its first
// use in the deepest block that holds every use (the nearest point that dominates them): slot_<d>_<b> is the
// descriptor at byte b of the table whose list offset is user-data dword d. Its shift (t253, shift_<d>_<b>), its
// heap index (hslot_<d>_<b>) and each handle made from it (raw_, buf_, rwbuf_, rwtex_, tex_) are made the same
// way and used again where the reads were. 67 reads of the lists became 23, 45 reads of these slots'
// shifts 12. The lists do not change within a dispatch (larp-gpu draw.rs, table_lists).
// Lanes: the first-lane reads (v_readfirstlane) of values every root of which is a scalar register, a constant or
// a load at a scalar index through a scalar descriptor, with only per-lane arithmetic between and no write masked
// per lane, are each lane's own value: from scalars alone at 0xf4, 0x144, 0x194 and 0x29c-0x2a4 (the reciprocals of
// the grid's sizes, the three floors of the probe's cell); loaded at 0x110 and 0x114 (buffer_load_format_xy at 0xa8,
// index s6 at 0x4c) and 0x5dc (buffer_load_format_x at 0x5d0, index s20 at 0x5cc). 9 wave reads went. Stays: the
// translation's first-lane read of the thread index, which it adds to the lane to make the console's v0 (a thread
// id); the wave's sum and the one atomic add of it by the first active lane (0x81f4-0x8274), a reduction across
// lanes.
// Floats: the translation's exact forms are the host's plain ones where the listing shows the two give the same
// result. The legacy multiply (0 times anything is +0; `a == 0 || b == 0 ? 0 : a * b`) differs from the plain
// product only where an operand is a zero: by NaN where the other is infinite or NaN, and by the sign of the zero.
// It is the plain product where no operand can be a zero: a nonzero literal, the reciprocal of an integer's
// conversion (at least 2^-32), 0.5 plus a conversion (0xdc, 0xe4, 0x154, 0x1c4, 0x230, 0x234), 31 times max(1/31, x)
// (0x6e5c-0x6e6c); where a positive literal meets a value never -0 (0x404: v12 is fma(.., .., 1.0) or 0); and where
// the zero's sign is read nowhere: 0x410 (only the trunc at 0x428 and the fma at 0x440 before v_cos, and v_sin whose
// result is read through its magnitude at 0x498 and 0x4b8), 2047 times x at 0x828c and 0x82c4 (read only by the
// conversion to an integer). 13 selects went. The select before min and max (two zeros give the console's sign, -0
// below +0) goes where the operands cannot be zeros of opposite sign: a literal of nonzero magnitude (0x4a0, 0x5f00,
// 0x6e34-0x6e44): 5 went.
// Stays: 58 legacy multiplies, 51 with an operand that can be a zero while the other can be infinite or NaN (title
// data, or the reciprocal of a loaded count), 7 whose product can be -0 with its sign read on (0x638, by the select of
// the min after it; 0x27d4, by bits carried out and the ray's origin; 0x6a60 and 0x6a68, a sample's coordinates;
// 0x6df4-0x6e04, by products whose bits are carried out); 27 min/max selects whose operands can be zeros of opposite
// sign, the result carried on. Stays: the forms of v_sin and v_cos (the reduction to a turn, the exact zeros at a
// quarter and a half turn), where the host's sin and cos give other values; the NaN tests before each trace, the
// trace's guard (the ray's components come from title memory and are not shown ordered); the conversion to half
// before a store, written out as the console's v_cvt_f16_f32 at 0x82c0 computes it (round to nearest even, set at
// 0x82b8).
// Bounds, by kind of access (the translation's, larp-shader emit/shader.rs heap_handle, op; emit/lower.rs heap_slot):
// - the reads of the table lists (t252) at ((ud + K) >> 5) << 2: no bound, below 2^29 by their arithmetic (23);
// - buffer offsets the listing bounds: their clamp (2^31 - 64) gone, and the translation's test that the offset
//   plus the view's shift (a dword of t253, the layer's 0, 4, 8 or 12: emit/shader.rs SLOT_SHIFTS) wraps gone
//   where the offset is below 2^32 - 12 (62 clamps, 79 tests): a constant of the code plus the shift, as the
//   console's loads at constant offsets, or the shift alone (27); offsets made from loaded words through the
//   listing's masks and shifts (35): the probe cell's view index (word >> 29, 0x120)
//   << 4 plus 0x594 to 0x5f0 (0x214, 0x228); a record index (a word & 0x3fff, 0x6410, 0x6f40) times 116 plus a
//   constant, and the words read from that record and from the geometry by masked fields and the 24-bit products of
//   the vertex indices (v_mad_u32_u24 at 0x676c-0x6948, 0x6b54-0x6bec, 0x7b0c);
// - the heap index of a descriptor word read from title memory (w >> 5, or (w << 5) >> 5): one bound, min(x, 606782);
//   the second, 999999, gone (9).
// Stays: min(word, 999999) on each slot read from a list (21) and on the constant view's select (4): the list
// holds a null slot for an entry the title did not set and anything past the table's own entries; every index into
// the layer's root views t253 and t255 (min(slot, 2097151) and the clamp after it): a root view has no bounds of its
// own; 46 buffer offsets and 19 wrap tests made from values the listing does not bound (words of title
// memory, the constant view's slot << 4, records at loaded indices), and the 15 typed element indices, made from
// loaded counts and indices. No index here is the title's (x - 1) * stride.
//
// Each candidate loop (the loop over a query's Proceed()) stops where the console's walk stops, in place of the
// translator's bound on it (4096 passes, whose trip ended the program): it counts in its site's count, 0 at the
// trace and +1 for each candidate before its body, makes the console walk's test of its count, and where the test
// ends the walk it ends the query (Abort()) with the committed state as it stands and leaves. The code after X gets
// what the console's walk leaves it, where the translation gave it 0 (emit/sites.rs, Meaning::Zero): the cap flag,
// all ones at the cap and else 0, and the count. A pass of the console's walk is a node visit and a pass of the
// loop a candidate, and a ray has at most as many candidates as node visits: the host's stop never ends a ray the
// console would not have ended, and it may let one go on that the console would have ended. Per site:
// - Sites 1, 2 and 3: the count past 0xfffe, a constant of the code, ends the walk (0xf3c-0xf44, 0x1cf4-0x1cfc,
//   0x2c24-0x2c2c) with the cap flag (v45, v41, v47; site1_cap, site2_cap, site3_cap) all ones. The code after X
//   takes the flag as a hit and gives the ray the nearest back face's result (0x18a4-0x1908, 0x2520-0x25a0,
//   0x3450-0x34d0).
// - Sites 4 and 6, 5 and 8: the walk goes on while the count is below 0xffff, a constant of the code (4: 0x3970
//   counts, 0x3b34 compares; 6: 0x5178, 0x533c; 5: 0x4570, 0x4734; 8: 0x84f0, 0x86b4), from 0 again at sites 6 and
//   8 (0x454c, 0x5154). The count (v33 of sites 4 and 6, site46_count; v28 of 5 and 8, site58_count) is read after
//   the pair: past 0xfffe, as a hit with the nearest back face's result (0x5b78-0x5bec, 0x8ef0-0x8f68).
// - Site 7: the count reaching 0xffffffff, a constant of the code, ends the walk (0x720c-0x7214) with the cap flag
//   v48 (site7_cap) all ones, which the code after X takes as a hit (0x77d8-0x77fc).
//
// The reading of the sites (the comments of the program's entry in emit/sites/table.rs):
//
// A probe gather (wave32, 64-bit node tests), built as 3592 is: a wave is one probe, a lane one
// ray from the probe's position along one of its directions; the same eight walks against the
// same three views (s5-table +0x80, +0x40, +0xc0), in the same two phases and the same pairs
// (sites 5 and 8 in the first, 4 and 6 in the second), site 7 last. Each walk is a closest-hit
// search with force non-opaque, no culling and t min 0. The candidate bodies (all but site 7)
// read a material record at the candidate instance's contribution plus its geometry index and
// decide by its flag bits and the face, keeping the nearest t of some rejected classes (some
// with the instance's ID or a word of the record index and primitive index) for the code
// after X; after sites 1 to 6 and 8 the code reads the committed instance's contribution and
// index and the triangle's geometry and primitive through the committed pointers.
//
// Site 1 (entry 0xd80):
//   Near structure, alone: view at table +0x80 (s[56:59], loaded at 0x98); the root pointer
//   loaded at 0x7f0 from header +48. Entered at 0xd80 (from 0x898); 0xd78, which puts EXEC
//   back, only by the back edge from 0x1848 (and from a block nothing reaches); leaves to
//   0x1860, which puts back the EXEC saved before the walk. Node test at 0xfe8. Instance mask:
//   +48 against 0x58000000 (0x112c). The cull multiplier at 0x12a0 is 0: no culling. The
//   opacity bits are the constant 2 (0x12a4): force non-opaque. A triangle is taken at
//   0 <= t < t max (0x1334). The body runs from 0x13b4 to the select at 0x16ec, which commits
//   where v61 is all ones. Committed: triangle pointer v23 and instance pointer v22 (0 before
//   the walk), t max v21, hit kind v12, barycentrics v13 and v14; v45 is all ones when the
//   iteration cap was reached. The candidate: t v43, hit kind v54, triangle pointer v15,
//   instance pointer v28. The body reads the candidate instance's +52, +60 (twice) and +48
//   (twice), its triangle's +48 and +52 or +56; after X the code reads the committed
//   instance's +52, +60 (three times) and +112 and the triangle's +48 (twice) and +52 or +56.
//
// Site 2 (entry 0x1b38):
//   Far structure, alone: view at table +0x40 (s[52:55], loaded at 0x7c); the root pointer
//   loaded at 0xa54. Entered at 0x1b38 (from 0xaec); 0x1b30 only by the back edge from 0x24f8;
//   leaves to 0x2510, which puts EXEC back. Node test at 0x1da0. Mask 0x58 (0x1ee4); no culling
//   (0x2058); force non-opaque (0x205c). The body runs from 0x216c to the select at 0x239c (v55
//   all ones commits). Committed: triangle pointer v15, instance pointer v17, t max v21, hit
//   kind v12, barycentrics v13 and v14, cap flag v41. The candidate: t v39, hit kind v50,
//   triangle pointer v20, instance pointer v24. The body reads the candidate instance's +52,
//   +60 and +48 and its triangle's +48; after X the loads are site 1's.
//
// Site 3 (entry 0x2a68):
//   Second phase, far structure alone: the view load of site 2; the root pointer loaded at
//   0x29d4. Entered at 0x2a68 (from 0x2a5c); 0x2a60 only by the back edge from 0x3428; leaves
//   to 0x3440, which puts EXEC back. Node test at 0x2cd0. Mask 0x58 (0x2e14); no culling
//   (0x2f88); force non-opaque (0x2f8c). The body runs from 0x309c to the select at 0x32cc (v61
//   all ones commits). Committed: triangle pointer v21, instance pointer v22, t max v18, hit
//   kind v12, barycentrics v13 and v14, cap flag v47. The candidate: t v45, hit kind v56,
//   triangle pointer v24, instance pointer v27. The body's loads are site 2's; after X the
//   loads are site 1's.
//
// Site 4 (entry 0x3970):
//   Second phase, near structure: the view load of site 1; the root pointer loaded at 0x38c8.
//   Entered at 0x3970 (from 0x3964); 0x3968 only by the back edge from 0x4428; leaves to
//   0x4440, which puts EXEC back. Node test at 0x3bc8. Mask 0x58 (0x3d0c); no culling (0x3e80);
//   force non-opaque (0x3e84). The body runs from 0x3f94 to the select at 0x42cc (v72 all ones
//   commits). Committed: triangle pointer v21, instance pointer v31, t max v37, hit kind v12,
//   barycentrics v13 and v14, iteration count v33. The candidate: t v54, hit kind v64,
//   triangle pointer v23, instance pointer v38. The body's loads are site 1's. With site 6 a
//   pair: its loads after X are those after both.
//
// Site 5 (entry 0x4570):
//   First phase, near structure, before site 8: the view load of site 1; the root pointer
//   loaded at 0xc64. Entered at 0x4570 (from 0xd0c); 0x4568 only by the back edge from 0x5028
//   (and from a block nothing reaches); leaves to 0x5040, which puts EXEC back. Node test at
//   0x47c8. Mask 0x58 (0x490c); no culling (0x4a80); force non-opaque (0x4a84). The body runs
//   from 0x4b94 to the select at 0x4ecc (v64 all ones commits). Committed: triangle pointer
//   v21, instance pointer v26, t max v29, hit kind v12, barycentrics v13 and v14, iteration
//   count v28. The candidate: t v47, hit kind v57, triangle pointer v11, instance pointer v17.
//   The body's loads are site 1's. With site 8 a pair: its loads after X are those after both.
//
// Site 6 (entry 0x5178):
//   Second phase, far structure after site 4, on the lanes it committed nothing, from where
//   the ray leaves the sphere: the view load of site 2; the root pointer loaded at 0x44f4.
//   Entered at 0x5178 (from 0x4560); 0x5170 only by the back edge from 0x5b20; leaves to
//   0x5b38, which puts EXEC back. Node test at 0x53d0. Mask 0x58 (0x5514); no culling (0x5688);
//   force non-opaque (0x568c). The body runs from 0x579c to the select at 0x59c4 (v62 all ones
//   commits); it starts from the registers site 4's body kept. Committed as site 4, t max v18.
//   The candidate: t v50, hit kind v60, triangle pointer v23, instance pointer v36. The body
//   reads the candidate instance's +52, +60 and +48 and its triangle's +48.
//
// Site 7 (entry 0x7050):
//   Last, the third view at table +0xc0 (s[0:3], loaded at 0x6f90); the root pointer loaded at
//   0x7010. Entered at 0x7050 (from 0x7044); 0x7048 only by the back edge from 0x77b8; leaves
//   to 0x77d0, which puts EXEC back. Node test at 0x72b8. Instance mask: any bit of +48's top
//   byte (0x73fc): 0xff. No culling (0x7568); force non-opaque (0x756c). As 3592's site 7: the
//   body, from 0x766c to the select at 0x7680, keeps the nearest front face's t in v19 and
//   commits where the hit kind v49 is not 0xfe, a back face; it XORs the instance's
//   counter-clockwise bit v51 into the kind from the denominator's sign v49 itself.
//   Committed: triangle pointer v29, t max v18, cap flag v48. The candidate: t v45, the kind
//   v49, the bit v51 (0), triangle pointer v20.
//
// Site 8 (entry 0x84f0):
//   First phase, far structure after site 5, on the lanes it committed nothing, from where the
//   ray leaves the sphere: the view load of site 2; the root pointer loaded at 0x50f8. Entered
//   at 0x84f0 (from 0x516c); 0x84e8 only by the back edge from 0x8e98; leaves to 0x8eb0, which
//   puts EXEC back. Node test at 0x8748. Mask 0x58 (0x888c); no culling (0x8a00); force
//   non-opaque (0x8a04). The body runs from 0x8b14 to the select at 0x8d3c (v59 all ones
//   commits); it starts from the registers site 5's body kept. Committed as site 5, t max v30.
//   The candidate: t v47, hit kind v57, triangle pointer v33, instance pointer v34. The body
//   reads the candidate instance's +52, +60 and +48 and its triangle's +48.

static uint _491;

ByteAddressBuffer table_lists : register(t252, space1);
ByteAddressBuffer view_shifts : register(t253, space1);
ByteAddressBuffer view_strides : register(t255, space1);
cbuffer _58_60 : register(b0, space0)
{
    float4 _60_m0[5] : packoffset(c0);
};

// The host top level of structure view 0 (table at root parameter 1, dword 32; sites 1, 4, 5).
uniform RaytracingAccelerationStructure _48 : register(t248, space1);
// The host top level of structure view 1 (table at root parameter 1, dword 16; sites 2, 3, 6, 8).
uniform RaytracingAccelerationStructure _49 : register(t249, space1);
// The host top level of structure view 2 (table at root parameter 1, dword 48; site 7).
uniform RaytracingAccelerationStructure _54 : register(t250, space1);
SamplerState _63 : register(s0, space0);

// The views the code takes from the view heap by index, typed as the translation's handles.
Buffer<float4> heap_Buffer_float4(uint i) { Buffer<float4> r = ResourceDescriptorHeap[i]; return r; }
ByteAddressBuffer heap_ByteAddressBuffer(uint i) { ByteAddressBuffer r = ResourceDescriptorHeap[i]; return r; }
RWBuffer<float4> heap_RWBuffer_float4(uint i) { RWBuffer<float4> r = ResourceDescriptorHeap[i]; return r; }
RWByteAddressBuffer heap_RWByteAddressBuffer(uint i) { RWByteAddressBuffer r = ResourceDescriptorHeap[i]; return r; }
RWTexture2D<float4> heap_RWTexture2D_float4(uint i) { RWTexture2D<float4> r = ResourceDescriptorHeap[i]; return r; }
Texture1D<float4> heap_Texture1D_float4(uint i) { Texture1D<float4> r = ResourceDescriptorHeap[i]; return r; }
Texture2D<float4> heap_Texture2D_float4(uint i) { Texture2D<float4> r = ResourceDescriptorHeap[i]; return r; }

static uint3 gl_WorkGroupID;
static uint gl_LocalInvocationIndex;
struct SPIRV_Cross_Input
{
    uint3 gl_WorkGroupID : SV_GroupID;
    uint gl_LocalInvocationIndex : SV_GroupIndex;
};

groupshared uint _67[512];
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1058;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1198;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1845;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _2284;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _2912;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _3431;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _3569;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _5707;

uint spvTextureSize(Texture1D<float4> Tex, uint Level, out uint Param)
{
    uint ret;
    Tex.GetDimensions(Level, ret.x, Param);
    return ret;
}

uint spvPackHalf2x16(float2 value)
{
    uint2 Packed = f32tof16(value);
    return Packed.x | (Packed.y << 16);
}

float2 spvUnpackHalf2x16(uint value)
{
    return f16tof32(uint2(value & 0xffff, value >> 16));
}

void comp_main()
{
    uint4 _80 = asuint(_60_m0[3u]);
    uint _82 = gl_WorkGroupID.x + _80.x;
    uint _85 = WaveReadLaneFirst(gl_LocalInvocationIndex);
    uint4 _96 = asuint(_60_m0[1u]);
    uint _97 = _96.y;
    uint _117 = _96.x;
    uint _142 = ((_82 << 5u) & 32u) + (((_85 & 4294967264u) + WaveGetLaneIndex()) % 32u);
    uint _148 = _80.y;
    uint _149 = _80.z;
    uint _160 = (((_142 << 8u) >> 8u) * 12616645u) + 1013904223u;
    uint _162 = _80.w;
    uint4 _166 = asuint(_60_m0[4u]);
    uint _167 = _166.x;
    uint slot_5_0 = asuint(asfloat(table_lists.Load<uint>((_97 >> 5u) << 2u)));
    uint hslot_5_0 = min(slot_5_0, 999999u);
    Buffer<float4> buf_5_0 = heap_Buffer_float4(hslot_5_0);
    float4 _170 = buf_5_0.Load(min((_82 >> 1u), 134217727u));
    uint slot_4_640 = asuint(asfloat(table_lists.Load<uint>(((_117 + 640u) >> 5u) << 2u)));
    uint shift_4_640 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_640, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
    uint _175 = 1420u + shift_4_640;
    uint hslot_4_640 = min(slot_4_640, 999999u);
    ByteAddressBuffer raw_4_640 = heap_ByteAddressBuffer(hslot_4_640);
    uint _185 = asuint(asfloat(raw_4_640.Load<uint>((_175 >> 2u) * 4 + 0)));
    uint _186 = 1424u + shift_4_640;
    uint _195 = asuint(asfloat(raw_4_640.Load<uint>((_186 >> 2u) * 4 + 0)));
    uint slot_5_512 = asuint(asfloat(table_lists.Load<uint>(((_97 + 512u) >> 5u) << 2u)));
    bool _207 = (slot_5_512 >> 31u) != 0u;
    uint _212 = min((_207 ? 606783u : slot_5_512), 999999u);
    uint _217 = min(((_207 ? (slot_5_512 << 4u) : 0u) + 192u), 2147483584u) >> 2u;
    float3 _228 = asfloat(uint3(heap_ByteAddressBuffer(_212).Load<uint>(_217 * 4 + 0), heap_ByteAddressBuffer(_212).Load<uint>((_217 + 1u) * 4 + 0), heap_ByteAddressBuffer(_212).Load<uint>((_217 + 2u) * 4 + 0)));
    uint _232 = _195 * _185;
    float _236 = 1.0f / float(_195);
    float _238 = 1.0f / float(_232);
    float _239 = 4294966784.0f * _236;
    bool _241 = _236 == 0.0f;
    float _244 = 4294966784.0f * _238;
    uint _249 = uint(_244);
    float _252 = 1.0f / float(_185);
    uint _261 = asuint(_170.x);
    uint _262 = asuint(_170.y);
    uint _263 = _261 & 268435455u;
    uint _265 = _261 >> 29u;
    uint64_t _267 = uint64_t(_263);
    uint _271 = uint((_267 * uint64_t(_249 + uint((uint64_t(_249) * uint64_t((-_232) * _249)) >> 32ull))) >> 32ull);
    uint _274 = _263 - (_271 * _232);
    bool _275 = _232 <= _274;
    uint _276 = _275 ? (_271 + 1u) : _271;
    uint _278 = uint(_239);
    float _282 = 4294966784.0f * _252;
    bool _283 = _252 == 0.0f;
    uint _285 = (_232 <= (_275 ? (_274 - _232) : _274)) ? (_276 + 1u) : _276;
    uint _298 = uint((_267 * uint64_t(_278 + uint((uint64_t(_278) * uint64_t((-_195) * _278)) >> 32ull))) >> 32ull);
    uint _300 = _263 - (_298 * _195);
    bool _302 = _195 <= _300;
    uint _303 = _302 ? (_298 + 1u) : _298;
    uint _305 = uint(_282);
    uint _306 = _302 ? (_300 - _195) : _300;
    bool _308 = _195 <= _306;
    uint _310 = _308 ? (_303 + 1u) : _303;
    float _313 = 0.5f + float(_285);
    float _326 = _313 * _252;
    uint _331 = _310 - (uint((uint64_t(_310) * uint64_t(_305 + uint((uint64_t(_305) * uint64_t((-_185) * _305)) >> 32ull))) >> 32ull) * _185);
    uint _337 = (_185 <= _331) ? (_331 - _185) : _331;
    uint _340 = (_185 <= _337) ? (_337 - _185) : _337;
    uint _343 = _308 ? (_306 - _195) : _306;
    uint _344 = _265 << 4u;
    uint _346 = _344 + 1428u;
    float _348 = 0.5f + float(_340);
    uint _349 = _346 + shift_4_640;
    uint _357 = _346 + 4u;
    uint _358 = _357 + shift_4_640;
    uint _366 = _346 + 8u;
    uint _367 = _366 + shift_4_640;
    uint _375 = _346 + 12u;
    uint _377 = _375 + shift_4_640;
    float _384 = asfloat(raw_4_640.Load<uint>((_377 >> 2u) * 4 + 0));
    uint _385 = _344 + 1520u;
    float _387 = 0.5f + float(_343);
    uint _388 = _385 + shift_4_640;
    float _396 = _348 * _252;
    float _400 = _387 * _236;
    float _406 = mad(_384, mad(_396, 2.0f, -1.0f), asfloat(raw_4_640.Load<uint>((_358 >> 2u) * 4 + 0)));
    uint _407 = asuint(_406);
    float _408 = mad(_384, mad(_326, 2.0f, -1.0f), asfloat(raw_4_640.Load<uint>((_349 >> 2u) * 4 + 0)));
    uint _409 = asuint(_408);
    float _410 = mad(asfloat(raw_4_640.Load<uint>((_388 >> 2u) * 4 + 0)), mad(_400, 2.0f, -1.0f), asfloat(raw_4_640.Load<uint>((_367 >> 2u) * 4 + 0)));
    uint _411 = asuint(_410);
    float _412 = (-0.25f) + _406;
    float _414 = (-0.25f) + _408;
    float _415 = (-0.25f) + _410;
    float _416 = _412 - _228.y;
    float _417 = _414 - _228.x;
    float _418 = _415 - _228.z;
    uint _435 = 1013904223u + ((asuint(floor(_416)) & 16777215u) * 12616645u);
    uint _442 = (((_435 << 8u) >> 8u) * ((_160 << 8u) >> 8u)) + (1013904223u + ((asuint(floor(_417)) & 16777215u) * 12616645u));
    uint _443 = 1013904223u + ((asuint(floor(_418)) & 16777215u) * 12616645u);
    uint _460 = (_442 << 8u) >> 8u;
    uint _464 = (_460 * ((_443 << 8u) >> 8u)) + _435;
    uint _467 = (_464 << 8u) >> 8u;
    uint _469 = (_460 * _467) + _443;
    uint slot_5_544 = asuint(asfloat(table_lists.Load<uint>(((_97 + 544u) >> 5u) << 2u)));
    bool _483 = (slot_5_544 >> 31u) != 0u;
    uint _486 = _483 ? (slot_5_544 << 4u) : 0u;
    uint _487 = min((_483 ? 606783u : slot_5_544), 999999u);
    float3 _496 = asfloat(uint3(_491, _491, heap_ByteAddressBuffer(_487).Load<uint>(((min(_486, 2147483584u) >> 2u) + 2u) * 4 + 0)));
    float _497 = _496.z;
    uint _501 = (_467 * ((_469 << 8u) >> 8u)) + _160;
    uint _503 = (_464 >> 12u) ^ _464;
    uint _512 = (((_503 << 8u) >> 8u) * ((((_501 >> 12u) ^ _501) << 8u) >> 8u)) + ((_442 >> 12u) ^ _442);
    uint _513 = 7u & _142;
    uint _525 = _142 >> 3u;
    float _528 = 0.5f + float(_513 & 255u);
    float _534 = 0.5f + float(_525);
    float _538 = mad(0.25f, mad(_497, mad(5.9604644775390625e-08f, float(16777215u & _512), -0.5f), _528), -1.0f);
    float _541 = mad(0.25f, mad(_497, mad(5.9604644775390625e-08f, float(16777215u & ((((_512 << 8u) >> 8u) * ((((_469 >> 12u) ^ _469) << 8u) >> 8u)) + _503)), -0.5f), _534), -1.0f);
    float _544 = 1.0f - abs(_538);
    uint _545 = 2147483647u & asuint(_538);
    float _549 = _544 - abs(_541);
    float _551 = 1.0f - abs(_549);
    bool _554 = (0.0f < _551) || (0.0f > _551);
    float _555 = 1.0f / _551;
    float _560 = asfloat(2147483647u & asuint(_541)) - asfloat(_545);
    float _568 = asfloat(_554 ? asuint(mad(asfloat(_554 ? asuint(_560) : _545), asfloat(_554 ? asuint(_555) : 0u), 1.0f)) : 0u);
    float _569 = 0.785398185253143310546875f * _568;
    float _575 = asfloat(_554 ? asuint(_569) : 0u);
    float _576 = 0.15915493667125701904296875f * _575;
    float _582 = (-0.0f) - _551;
    uint _585 = (_265 + 25u) << 4u;
    float _615 = sqrt(mad(_582, _551, 2.0f));
    uint _619 = min((_486 + 64u), 2147483584u) >> 2u;
    float2 _628 = asfloat(uint2(heap_ByteAddressBuffer(_487).Load<uint>(_619 * 4 + 0), heap_ByteAddressBuffer(_487).Load<uint>((_619 + 1u) * 4 + 0)));
    float _629 = _628.x;
    float _631 = _628.y;
    uint _632 = asuint(_631);
    float _633 = (-0.0f) - trunc(_576);
    float _634 = mad(_575, 0.15915493667125701904296875f, _633);
    float _635 = mad(_582, _551, 1.0f);
    float _638 = _634 - round(_634);
    float _640 = (_634 == 0.0f) ? _634 : _638;
    float _641 = _640 * 6.283185482025146484375f;
    float _644 = abs(_640);
    float _646 = (_644 == 0.25f) ? 0.0f : cos(_641);
    float _651 = (_644 == 0.5f) ? 0.0f : sin(_641);
    float _655 = (-0.0f) - abs(_635);
    float _656 = (0.0f > _549) ? _655 : asfloat(2147483647u & asuint(_635));
    uint _657 = asuint(_656);
    float _659 = _615 * _551;
    float _663 = ((_615 == 0.0f) || (_551 == 0.0f)) ? 0.0f : _659;
    uint _665 = asuint(asfloat(heap_ByteAddressBuffer(_487).Load<uint>((min((_486 + (_585 & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _285;
    uint _666 = asuint(asfloat(heap_ByteAddressBuffer(_487).Load<uint>((min((_486 + ((_585 + 4u) & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _340;
    uint _667 = asuint(asfloat(heap_ByteAddressBuffer(_487).Load<uint>((min((_486 + ((_585 + 8u) & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _343;
    float _671 = (-0.0f) - abs(_646);
    float _672 = (0.0f > _538) ? _671 : asfloat(2147483647u & asuint(_646));
    uint _677 = 1101004800u | _632;
    uint _683 = asuint(min(20.0f, _631));
    float _685 = _672 * _663;
    bool _687 = _663 == 0.0f;
    float _689 = ((_672 == 0.0f) || _687) ? 0.0f : _685;
    uint _690 = asuint(_689);
    float _694 = (-0.0f) - abs(_651);
    float _695 = (0.0f > _541) ? _694 : asfloat(2147483647u & asuint(_651));
    float _696 = _695 * _663;
    float _699 = ((_695 == 0.0f) || _687) ? 0.0f : _696;
    uint _700 = asuint(_699);
    uint _732;
    if (int((_665 | _666) | _667) < int(0u))
    {
        _732 = 0u;
    }
    else
    {
        uint _8974;
        if ((_185 <= _665) || ((_185 <= _666) || (_195 <= _667)))
        {
            _8974 = 0u;
        }
        else
        {
            uint _8973;
            if (_265 == 0u)
            {
                _8973 = 4294967295u;
            }
            else
            {
                uint _710 = _185 >> 2u;
                uint _711 = _195 >> 2u;
                uint _728;
                if ((_710 >= _665) || ((_710 >= _666) || (_711 >= _667)))
                {
                    _728 = 0u;
                }
                else
                {
                    uint _719 = (_710 * 3u) + 4294967295u;
                    _728 = ((_719 > _665) && ((_719 > _666) && (((_711 * 3u) + 4294967295u) > _667))) ? 4294967295u : 0u;
                }
                _8973 = (!(4294967295u == _728)) ? 4294967295u : 0u;
            }
            _8974 = _8973;
        }
        _732 = _8974;
    }
    uint _831;
    if (4294967295u == _732)
    {
        bool _743 = (slot_5_544 >> 31u) != 0u;
        uint _747 = min((_743 ? 606783u : slot_5_544), 999999u);
        uint slot_4_64 = asuint(asfloat(table_lists.Load<uint>(((_117 + 64u) >> 5u) << 2u)));
        uint hslot_4_64 = min(slot_4_64, 999999u);
        Buffer<float4> buf_4_64 = heap_Buffer_float4(hslot_4_64);
        uint _783 = asuint(buf_4_64.Load(min(((((_195 * _666) + _667) + ((_195 * _665) * _185)) + (asuint(asfloat(uint2(_491, heap_ByteAddressBuffer(_747).Load<uint>(((min(((_743 ? (slot_5_544 << 4u) : 0u) + 16u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y) * _265)), 134217727u)).x);
        uint _8972;
        if ((_783 & 536870912u) != 0u)
        {
            _8972 = _683;
        }
        else
        {
            uint slot_4_1984 = asuint(asfloat(table_lists.Load<uint>(((_117 + 1984u) >> 5u) << 2u)));
            uint hslot_4_1984 = min(slot_4_1984, 999999u);
            Texture2D<float4> tex_4_1984 = heap_Texture2D_float4(hslot_4_1984);
            float4 _816 = tex_4_1984.Load(int3(uint2((1u | ((((_783 & 127u) << 8u) >> 8u) * 10u)) + _513, (1u | (((((_783 >> 7u) & 1023u) << 8u) >> 8u) * 10u)) + _525), 0u));
            float _818 = _816.x;
            float _819 = 1.10000002384185791015625f * _818;
            float _822 = (_818 == 0.0f) ? 0.0f : _819;
            uint _825 = _632 | asuint(_822);
            _8972 = asuint(((_825 & 2147483647u) == 0u) ? asfloat(_825) : min(_631, _822));
        }
        _831 = _8972;
    }
    else
    {
        _831 = _683;
    }
    uint _847 = 1992u + shift_4_640;
    float _855 = asfloat(raw_4_640.Load<uint>((_847 >> 2u) * 4 + 0));
    uint _860 = (_409 >> 23u) & 255u;
    bool _865 = _860 == 255u;
    bool _866 = (_409 & 8388607u) == 0u;
    uint _872 = _865 ? 9u : ((_860 == 0u) ? (_866 ? 6u : 7u) : 8u);
    uint _881 = ((!_866) && _865) ? uint((_409 & 4194304u) != 0u) : (((_409 >> 31u) != 0u) ? (11u - _872) : _872);
    bool _884 = ((3u >> _881) & 1u) != 0u;
    uint _886 = (_407 >> 23u) & 255u;
    bool _890 = _886 == 255u;
    bool _891 = (_407 & 8388607u) == 0u;
    uint _896 = _890 ? 9u : ((_886 == 0u) ? (_891 ? 6u : 7u) : 8u);
    uint _903 = ((!_891) && _890) ? uint((_407 & 4194304u) != 0u) : (((_407 >> 31u) != 0u) ? (11u - _896) : _896);
    bool _906 = ((3u >> _903) & 1u) != 0u;
    uint _908 = (_411 >> 23u) & 255u;
    bool _912 = _908 == 255u;
    bool _913 = (_411 & 8388607u) == 0u;
    uint _918 = _912 ? 9u : ((_908 == 0u) ? (_913 ? 6u : 7u) : 8u);
    uint _925 = ((!_913) && _912) ? uint((_411 & 4194304u) != 0u) : (((_411 >> 31u) != 0u) ? (11u - _918) : _918);
    bool _928 = ((3u >> _925) & 1u) != 0u;
    uint _929 = (0.0f <= asfloat(_831)) ? _831 : 1176256512u;
    uint _2693;
    uint _2694;
    uint _2695;
    uint _2696;
    uint _2697;
    uint _2698;
    uint _2699;
    uint _2700;
    uint _2701;
    uint _2702;
    uint _2703;
    uint _2704;
    uint _2705;
    uint _2706;
    uint _2707;
    uint _2708;
    uint _2709;
    uint _2710;
    uint _2711;
    uint _2712;
    uint _2713;
    uint _2714;
    uint _2715;
    bool _7888;
    uint slot_4_416 = asuint(asfloat(table_lists.Load<uint>(((_117 + 416u) >> 5u) << 2u)));
    uint hslot_4_416 = min(slot_4_416, 999999u);
    ByteAddressBuffer raw_4_416 = heap_ByteAddressBuffer(hslot_4_416);
    uint shift_4_416 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_416, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
    if (int(_261) > int(4294967295u))
    {
        bool _7890;
        uint _8359;
        uint _8376;
        uint _8393;
        uint _8410;
        uint _8427;
        uint _8444;
        uint _8461;
        uint _8478;
        uint _8495;
        uint _8512;
        uint _8529;
        uint _8546;
        uint _8563;
        uint _8580;
        uint _8597;
        uint _8614;
        uint _8631;
        uint _8648;
        uint _8665;
        uint _8682;
        uint _8699;
        uint _8716;
        uint _8733;
        bool _8990;
        if (_884 || (_906 || _928))
        {
            _8359 = _491;
            _8376 = _491;
            _8393 = _491;
            _8410 = _491;
            _8427 = _491;
            _8444 = _491;
            _8461 = _491;
            _8478 = _491;
            _8495 = _491;
            _8512 = _491;
            _8529 = _491;
            _8546 = _491;
            _8563 = _491;
            _8580 = _491;
            _8597 = _491;
            _8614 = _491;
            _8631 = _491;
            _8648 = _491;
            _8665 = _491;
            _8682 = _491;
            _8699 = _491;
            _8716 = _491;
            _8733 = _491;
            _8990 = false;
            _7890 = true;
        }
        else
        {
            uint _8358;
            uint _8375;
            uint _8392;
            uint _8409;
            uint _8426;
            uint _8443;
            uint _8460;
            uint _8477;
            uint _8494;
            uint _8511;
            uint _8528;
            uint _8545;
            uint _8562;
            uint _8579;
            uint _8596;
            uint _8613;
            uint _8630;
            uint _8647;
            uint _8664;
            uint _8681;
            uint _8698;
            uint _8715;
            uint _8732;
            bool _8989;
            bool _8992;
            if ((((516u >> _881) & 1u) != 0u) || ((((516u >> _903) & 1u) != 0u) || (((516u >> _925) & 1u) != 0u)))
            {
                _8358 = _491;
                _8375 = _491;
                _8392 = _491;
                _8409 = _491;
                _8426 = _491;
                _8443 = _491;
                _8460 = _491;
                _8477 = _491;
                _8494 = _491;
                _8511 = _491;
                _8528 = _491;
                _8545 = _491;
                _8562 = _491;
                _8579 = _491;
                _8596 = _491;
                _8613 = _491;
                _8630 = _491;
                _8647 = _491;
                _8664 = _491;
                _8681 = _491;
                _8698 = _491;
                _8715 = _491;
                _8732 = _491;
                _8989 = false;
                _8992 = true;
            }
            else
            {
                uint _2195 = (_700 >> 23u) & 255u;
                bool _2199 = _2195 == 255u;
                bool _2200 = (_700 & 8388607u) == 0u;
                uint _2205 = _2199 ? 9u : ((_2195 == 0u) ? (_2200 ? 6u : 7u) : 8u);
                uint _2212 = ((!_2200) && _2199) ? uint((_700 & 4194304u) != 0u) : (((_700 >> 31u) != 0u) ? (11u - _2205) : _2205);
                uint _2217 = (_690 >> 23u) & 255u;
                bool _2221 = _2217 == 255u;
                bool _2222 = (_690 & 8388607u) == 0u;
                uint _2227 = _2221 ? 9u : ((_2217 == 0u) ? (_2222 ? 6u : 7u) : 8u);
                uint _2234 = ((!_2222) && _2221) ? uint((_690 & 4194304u) != 0u) : (((_690 >> 31u) != 0u) ? (11u - _2227) : _2227);
                uint _2239 = (_657 >> 23u) & 255u;
                bool _2243 = _2239 == 255u;
                bool _2244 = (_657 & 8388607u) == 0u;
                uint _2249 = _2243 ? 9u : ((_2239 == 0u) ? (_2244 ? 6u : 7u) : 8u);
                uint _2256 = ((!_2244) && _2243) ? uint((_657 & 4194304u) != 0u) : (((_657 >> 31u) != 0u) ? (11u - _2249) : _2249);
                uint _2651;
                uint _2652;
                uint _2653;
                uint _2654;
                uint _2655;
                uint _2656;
                uint _2657;
                uint _2658;
                uint _2659;
                uint _2660;
                uint _2661;
                uint _2662;
                uint _2663;
                uint _2664;
                uint _2665;
                uint _2666;
                uint _2667;
                uint _2668;
                uint _2669;
                uint _2670;
                uint _2671;
                bool _7892;
                if ((((3u >> _2212) & 1u) != 0u) || ((((3u >> _2234) & 1u) != 0u) || (((3u >> _2256) & 1u) != 0u)))
                {
                    _2651 = 31u;
                    _2652 = 0u;
                    _2653 = 0u;
                    _2654 = 0u;
                    _2655 = 0u;
                    _2656 = 0u;
                    _2657 = 0u;
                    _2658 = 4294967295u;
                    _2659 = 3212836864u;
                    _2660 = 4294967295u;
                    _2661 = 4294967295u;
                    _2662 = 4294967295u;
                    _2663 = 0u;
                    _2664 = 0u;
                    _2665 = 0u;
                    _2666 = 0u;
                    _2667 = 4294967295u;
                    _2668 = 0u;
                    _2669 = 0u;
                    _2670 = 0u;
                    _2671 = 0u;
                    _7892 = true;
                }
                else
                {
                    uint _8737;
                    uint _8740;
                    uint _8743;
                    uint _8746;
                    uint _8749;
                    uint _8752;
                    uint _8755;
                    uint _8758;
                    uint _8761;
                    uint _8764;
                    uint _8767;
                    uint _8770;
                    uint _8773;
                    uint _8776;
                    uint _8779;
                    uint _8782;
                    uint _8785;
                    uint _8788;
                    uint _8791;
                    uint _8794;
                    uint _8797;
                    bool _8995;
                    if ((((516u >> _2212) & 1u) != 0u) || ((((516u >> _2234) & 1u) != 0u) || (((516u >> _2256) & 1u) != 0u)))
                    {
                        _8737 = 31u;
                        _8740 = 0u;
                        _8743 = 0u;
                        _8746 = 0u;
                        _8749 = 0u;
                        _8752 = 0u;
                        _8755 = 0u;
                        _8758 = 4294967295u;
                        _8761 = 3212836864u;
                        _8764 = 4294967295u;
                        _8767 = 4294967295u;
                        _8770 = 4294967295u;
                        _8773 = 0u;
                        _8776 = 0u;
                        _8779 = 0u;
                        _8782 = 0u;
                        _8785 = 4294967295u;
                        _8788 = 0u;
                        _8791 = 0u;
                        _8794 = 0u;
                        _8797 = 0u;
                        _8995 = true;
                    }
                    else
                    {
                        uint _2280 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u;
                        _67[_2280 >> 2u] = 4294967295u;
                        float _2283 = asfloat(_929);
                        bool _2315 = ((((((0.0f <= _2283) && (!(isnan(_408) || isnan(_408)))) && (!(isnan(_406) || isnan(_406)))) && (!(isnan(_410) || isnan(_410)))) && (!(isnan(_689) || isnan(_689)))) && (!(isnan(_699) || isnan(_699)))) && (!(isnan(_656) || isnan(_656)));
                        if (_2315)
                        {
                            RayDesc _16ident = {float3(_408, _406, _410), 0.0f, float3(_689, _699, _656), _2283};
                            // Site 1 (console entry 0xd80): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                            _2284.TraceRayInline(_48, 2u, 88u, _16ident);
                        }
                        uint _2320;
                        uint _2322;
                        uint _2323;
                        uint _2325;
                        uint _2327;
                        uint _2329;
                        uint _2331;
                        uint _2333;
                        uint _2335;
                        _2320 = 1176256512u;
                        _2322 = 0u;
                        _2323 = 1176256512u;
                        _2325 = 1176256512u;
                        _2327 = 0u;
                        _2329 = 1176256512u;
                        _2331 = 1176256512u;
                        _2333 = 0u;
                        _2335 = 31u;
                        uint _2330;
                        uint _2321;
                        uint _2324;
                        uint _2326;
                        uint _2328;
                        uint _2332;
                        uint _2334;
                        uint _2336;
                        uint _2338;
                        uint site1_count = 0u;
                        uint site1_cap = 0u;
                        uint _2337 = 0u;
                        for (;;)
                        {
                            bool _2340;
                            if (_2315)
                            {
                                bool _2339 = _2284.Proceed();
                                _2340 = _2339;
                            }
                            else
                            {
                                _2340 = false;
                            }
                            if (!(0u != uint(_2340)))
                            {
                                break;
                            }
                            // The title's stop (console 0xf3c-0xf44): the count past 0xfffe ends the walk with the cap
                            // flag all ones.
                            site1_count = site1_count + 1u;
                            if (site1_count > 65534u)
                            {
                                _2284.Abort();
                                site1_cap = 4294967295u;
                                break;
                            }
                            float _2493 = _2284.CandidateTriangleRayT();
                            bool _2494 = _2284.CandidateTriangleFrontFace();
                            uint _2495 = asuint(_2493);
                            uint _2497 = _2284.CandidateInstanceID();
                            uint _2498 = _2284.CandidateInstanceContributionToHitGroupIndex();
                            uint _2499 = _2284.CandidateGeometryIndex();
                            uint _2501 = _2284.CandidatePrimitiveIndex();
                            uint _2504 = ((_2499 << 8u) >> 8u) + (16777215u & _2498);
                            uint _2505 = _2504 * 116u;
                            uint _2519 = _2505 + shift_4_416;
                            uint _2529 = asuint(asfloat(raw_4_416.Load<uint>((min(_2519, 2147483584u) >> 2u) * 4 + 0)));
                            bool _2531 = 0u == (4096u & _2529);
                            uint _2638;
                            if (_2531)
                            {
                                uint _2532 = 2048u & _2529;
                                bool _2533 = 0u == _2532;
                                uint _2618;
                                uint _2619;
                                uint _2620;
                                uint _2621;
                                uint _2622;
                                uint _2623;
                                if (_2533)
                                {
                                    uint _2534 = 245760u & _2529;
                                    bool _2535 = 0u == _2534;
                                    uint _2595;
                                    uint _2596;
                                    uint _2597;
                                    uint _2598;
                                    uint _2599;
                                    uint _2600;
                                    if (_2535)
                                    {
                                        uint _2536 = _2505 + 4u;
                                        uint _2550 = _2536 + shift_4_416;
                                        bool _2564 = 254u == (_2494 ? 254u : 255u);
                                        bool _2567 = 1u == (1u & (_2529 >> 9u));
                                        bool _2568 = 1u == (1u & (_2529 >> 8u));
                                        uint _2574 = (_2564 || (_2568 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_2550, 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _2529))))) ? 1176256512u : _2495;
                                        uint _2580 = _2331 | _2574;
                                        uint _2589;
                                        uint _2590;
                                        if (_2567 ? (!(_2493 < asfloat(_2320))) : true)
                                        {
                                            _2589 = _2335;
                                            _2590 = _2320;
                                        }
                                        else
                                        {
                                            _2589 = 1023u & _2497;
                                            _2590 = _2495;
                                        }
                                        _2595 = asuint(((_2580 & 2147483647u) == 0u) ? asfloat(_2580) : min(asfloat(_2331), asfloat(_2574)));
                                        _2596 = _2589;
                                        _2597 = _2333;
                                        _2598 = _2325;
                                        _2599 = (_2564 ? (!_2567) : (_2567 ? false : _2568)) ? 4294967295u : 0u;
                                        _2600 = _2590;
                                    }
                                    else
                                    {
                                        _2595 = _2529;
                                        _2596 = _2504;
                                        _2597 = _2534;
                                        _2598 = 0u;
                                        _2599 = 0u;
                                        _2600 = _2337;
                                    }
                                    uint _8807;
                                    uint _8808;
                                    uint _8809;
                                    uint _8810;
                                    uint _8811;
                                    uint _8812;
                                    if (_2535)
                                    {
                                        _8807 = _2595;
                                        _8808 = _2596;
                                        _8809 = _2597;
                                        _8810 = _2598;
                                        _8811 = _2599;
                                        _8812 = _2600;
                                    }
                                    else
                                    {
                                        uint _2610;
                                        uint _2611;
                                        if ((_2493 < asfloat(_2325)) ? (!(0u == (131072u & _2595))) : true)
                                        {
                                            _2610 = _2333;
                                            _2611 = _2325;
                                        }
                                        else
                                        {
                                            _2610 = (_2596 | (_2501 << 15u)) | 16384u;
                                            _2611 = _2495;
                                        }
                                        _8807 = _2331;
                                        _8808 = _2335;
                                        _8809 = _2610;
                                        _8810 = _2611;
                                        _8811 = 0u;
                                        _8812 = _2320;
                                    }
                                    _2618 = _8807;
                                    _2619 = _8808;
                                    _2620 = _8809;
                                    _2621 = _8810;
                                    _2622 = _8811;
                                    _2623 = _8812;
                                }
                                else
                                {
                                    _2618 = _2529;
                                    _2619 = _2504;
                                    _2620 = _2532;
                                    _2621 = 0u;
                                    _2622 = 0u;
                                    _2623 = _2337;
                                }
                                uint _8798;
                                uint _8799;
                                uint _8800;
                                uint _8801;
                                uint _8802;
                                uint _8803;
                                uint _8804;
                                uint _8805;
                                uint _8806;
                                if (_2533)
                                {
                                    _8798 = _2623;
                                    _8799 = _2323;
                                    _8800 = _2621;
                                    _8801 = _2327;
                                    _8802 = _2618;
                                    _8803 = _2620;
                                    _8804 = _2619;
                                    _8805 = _2622;
                                    _8806 = _2623;
                                }
                                else
                                {
                                    uint _2628;
                                    uint _2629;
                                    if (_2493 < asfloat(_2323))
                                    {
                                        _2628 = _2495;
                                        _2629 = 1u + (1023u & _2497);
                                    }
                                    else
                                    {
                                        _2628 = _2323;
                                        _2629 = _2327;
                                    }
                                    _8798 = _2320;
                                    _8799 = _2628;
                                    _8800 = _2325;
                                    _8801 = _2629;
                                    _8802 = _2331;
                                    _8803 = _2333;
                                    _8804 = _2335;
                                    _8805 = 0u;
                                    _8806 = _2320;
                                }
                                _2321 = _8798;
                                _2324 = _8799;
                                _2326 = _8800;
                                _2328 = _8801;
                                _2332 = _8802;
                                _2334 = _8803;
                                _2336 = _8804;
                                _2638 = _8805;
                                _2338 = _8806;
                            }
                            else
                            {
                                _2321 = _2320;
                                _2324 = _2323;
                                _2326 = _2325;
                                _2328 = _2327;
                                _2332 = _2331;
                                _2334 = _2333;
                                _2336 = _2335;
                                _2638 = 0u;
                                _2338 = _2337;
                            }
                            bool _2639 = !_2531;
                            uint _2642 = _2329 | _2495;
                            _2330 = _2639 ? asuint(((_2642 & 2147483647u) == 0u) ? asfloat(_2642) : min(asfloat(_2329), _2493)) : _2329;
                            if ((_2639 ? 0u : _2638) == 4294967295u)
                            {
                                _2284.CommitNonOpaqueTriangleHit();
                            }
                            _2320 = _2321;
                            _2322 = 1u;
                            _2323 = _2324;
                            _2325 = _2326;
                            _2327 = _2328;
                            _2329 = _2330;
                            _2331 = _2332;
                            _2333 = _2334;
                            _2335 = _2336;
                            _2337 = _2338;
                        }
                        uint _8736;
                        uint _8739;
                        uint _8742;
                        uint _8745;
                        uint _8748;
                        uint _8751;
                        uint _8754;
                        uint _8757;
                        uint _8760;
                        uint _8763;
                        uint _8766;
                        uint _8769;
                        uint _8772;
                        uint _8775;
                        uint _8778;
                        uint _8781;
                        uint _8784;
                        uint _8787;
                        uint _8790;
                        uint _8793;
                        uint _8796;
                        bool _8994;
                        {
                            bool _2356;
                            float _2357;
                            bool _2358;
                            float _2359;
                            float _2360;
                            uint _2361;
                            uint _2362;
                            uint _2363;
                            uint _2364;
                            if (_2315)
                            {
                                uint _2343 = _2284.CommittedStatus();
                                float _2345 = _2284.CommittedRayT();
                                bool _2346 = false;
                                float2 _2347 = 0.0f.xx;
                                float2 _2349 = 0.0f.xx;
                                uint _2351 = 0u;
                                uint _2352 = 0u;
                                uint _2353 = 0u;
                                uint _2355 = 0u;
                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                [branch] if (_2343 == 1u)
                                {
                                    _2346 = _2284.CommittedTriangleFrontFace();
                                    _2347 = _2284.CommittedTriangleBarycentrics();
                                    _2349 = _2284.CommittedTriangleBarycentrics();
                                    _2351 = _2284.CommittedInstanceContributionToHitGroupIndex();
                                    _2352 = _2284.CommittedInstanceIndex();
                                    _2353 = _2284.CommittedGeometryIndex();
                                    _2355 = _2284.CommittedPrimitiveIndex();
                                }
                                _2356 = _2343 == 1u;
                                _2357 = _2345;
                                _2358 = _2346;
                                _2359 = _2347.x;
                                _2360 = _2349.y;
                                _2361 = _2351;
                                _2362 = _2352;
                                _2363 = _2353 << 8u;
                                _2364 = _2355;
                            }
                            else
                            {
                                _2356 = false;
                                _2357 = 0.0f;
                                _2358 = false;
                                _2359 = 0.0f;
                                _2360 = 0.0f;
                                _2361 = 0u;
                                _2362 = 0u;
                                _2363 = 0u;
                                _2364 = 0u;
                            }
                            uint _2368 = _2356 ? _2361 : 0u;
                            uint _2370 = _2356 ? _2363 : 0u;
                            uint _2373 = uint(_2356);
                            uint _2374 = _2356 ? asuint(_2357) : _929;
                            uint _2375 = _2356 ? (_2358 ? 254u : 255u) : 0u;
                            uint _2376 = _2356 ? asuint(_2359) : 0u;
                            uint _2377 = _2356 ? asuint(_2360) : 0u;
                            float _2380 = asfloat(_2374);
                            uint _2383 = (asfloat(_2325) < _2380) ? _2333 : 0u;
                            bool _2387 = 0u != _2373;
                            // The walk's cap flag counts as a hit (0x18a4, 0x18b0), and the ray then takes the nearest
                            // back face for its result (0x18dc, 0x1908).
                            bool _2391 = (4294967295u == site1_cap) || (0u != (_2387 ? ((4u > (4u & _2373)) ? 1u : 2u) : 0u));
                            uint _2392 = (asfloat(_2320) <= _2380) ? _2335 : 31u;
                            uint _2393 = uint(asfloat(_2329) <= _2380);
                            uint _2472;
                            uint _2473;
                            uint _2474;
                            uint _2475;
                            uint _2476;
                            uint _2477;
                            uint _2478;
                            uint _2479;
                            uint _2480;
                            uint _2481;
                            uint _2482;
                            uint _2483;
                            uint _2484;
                            uint _2485;
                            uint _2486;
                            if (_2391 ? false : true)
                            {
                                _2472 = _2323;
                                _2473 = _2327;
                                _2474 = _2374;
                                _2475 = _2373;
                                _2476 = _2329;
                                _2477 = _2331;
                                _2478 = _2333;
                                _2479 = _2280;
                                _2480 = _2322;
                                _2481 = _2335;
                                _2482 = _409;
                                _2483 = _700;
                                _2484 = _407;
                                _2485 = _657;
                                _2486 = 0u;
                            }
                            else
                            {
                                float _2396 = asfloat(_2331);
                                float _2397 = 9.9999997473787516355514526367188e-05f + _2396;
                                uint64_t _2399 = uint64_t(_2373 >> 3u) << 6ull;
                                uint _2400 = uint(_2399);
                                uint _2402 = uint(_2399 >> 32ull);
                                bool _2403 = (4294967295u == site1_cap) || (_2380 > _2397);
                                bool _2407 = _2391 ? (_2387 ? (!_2387) : true) : true;
                                uint _2415;
                                uint _2416;
                                uint _2417;
                                uint _2418;
                                if (_2407)
                                {
                                    _2415 = 0u;
                                    _2416 = _700;
                                    _2417 = _407;
                                    _2418 = _657;
                                }
                                else
                                {
                                    _2415 = _2370 >> 8u;
                                    _2416 = _2402 + uint(_2391 ? (_2387 && (_2387 && (_2400 < 0u))) : false);
                                    _2417 = _2400;
                                    _2418 = _2402;
                                }
                                uint _2419 = _2415 + (16777215u & _2368);
                                bool _2420 = _2391 ? _2403 : false;
                                uint _2433;
                                uint _2434;
                                uint _2435;
                                uint _2436;
                                uint _2437;
                                if (_2391 ? (_2387 ? _2403 : true) : true)
                                {
                                    _2433 = _2420 ? 1023u : 0u;
                                    _2434 = _2416;
                                    _2435 = _2417;
                                    _2436 = _2418;
                                    _2437 = 0u;
                                }
                                else
                                {
                                    _2433 = _2370 >> 8u;
                                    _2434 = 48u | _2400;
                                    _2435 = _2402 + uint(_2391 ? (_2387 && (_2387 && (_2403 ? false : (_2400 < 0u)))) : false);
                                    _2436 = _2400;
                                    _2437 = _2402;
                                }
                                uint _2439 = _2374 | _2331;
                                uint _2445 = _2420 ? asuint(((_2439 & 2147483647u) == 0u) ? asfloat(_2439) : min(_2380, _2396)) : _2374;
                                uint _2448 = _2420 ? 0u : _2323;
                                uint _8813;
                                uint _8815;
                                uint _8816;
                                uint _8817;
                                uint _8818;
                                uint _8819;
                                uint _8820;
                                uint _8821;
                                uint _8822;
                                uint _8823;
                                uint _8824;
                                uint _8825;
                                uint _8826;
                                uint _8827;
                                if (_2391 ? _2403 : true)
                                {
                                    _8813 = _2448;
                                    _8815 = _2445;
                                    _8816 = _2433;
                                    _8817 = _2420 ? 4294967295u : _2415;
                                    _8818 = _2420 ? 4294967295u : _2331;
                                    _8819 = _2377;
                                    _8820 = _2420 ? 0u : _2368;
                                    _8821 = _2376;
                                    _8822 = _2400;
                                    _8823 = _2419;
                                    _8824 = _2434;
                                    _8825 = _2435;
                                    _8826 = _2436;
                                    _8827 = _2437;
                                }
                                else
                                {
                                    uint _2455;
                                    uint _2456;
                                    if (_2407)
                                    {
                                        _2455 = 4294967295u;
                                        _2456 = _2400;
                                    }
                                    else
                                    {
                                        _2455 = _2356 ? _2364 : 0u;
                                        _2456 = ((7u & _2373) << 2u) + 52u;
                                    }
                                    _8813 = (_2391 ? (_2403 ? false : (asfloat(_2448) <= asfloat(_2445))) : false) ? _2327 : 0u;
                                    _8815 = _2445;
                                    _8816 = _2433;
                                    _8817 = _2455;
                                    _8818 = 65535u & (_2356 ? _2362 : 0u);
                                    _8819 = _2377;
                                    _8820 = uint(_2391 ? (_2403 ? false : (254u == _2375)) : false);
                                    _8821 = _2376;
                                    _8822 = _2456;
                                    _8823 = _2419;
                                    _8824 = _2434;
                                    _8825 = _2435;
                                    _8826 = _2436;
                                    _8827 = _2437;
                                }
                                _2472 = _8813;
                                _2473 = 0u;
                                _2474 = _8815;
                                _2475 = _8816;
                                _2476 = _8817;
                                _2477 = _8818;
                                _2478 = _8819;
                                _2479 = _8820;
                                _2480 = _8821;
                                _2481 = _8822;
                                _2482 = _8823;
                                _2483 = _8824;
                                _2484 = _8825;
                                _2485 = _8826;
                                _2486 = _8827;
                            }
                            uint _8735;
                            uint _8738;
                            uint _8741;
                            uint _8744;
                            uint _8747;
                            uint _8750;
                            uint _8753;
                            uint _8756;
                            uint _8759;
                            uint _8762;
                            uint _8765;
                            uint _8768;
                            uint _8771;
                            uint _8774;
                            uint _8777;
                            uint _8780;
                            uint _8783;
                            uint _8786;
                            uint _8789;
                            uint _8792;
                            uint _8795;
                            if (_2391)
                            {
                                _8735 = _2392;
                                _8738 = _2375;
                                _8741 = _2376;
                                _8744 = _2377;
                                _8747 = _2393;
                                _8750 = _2472;
                                _8753 = _2383;
                                _8756 = _2473;
                                _8759 = _2474;
                                _8762 = _2475;
                                _8765 = _2476;
                                _8768 = _2477;
                                _8771 = _2478;
                                _8774 = _2479;
                                _8777 = _2480;
                                _8780 = _2481;
                                _8783 = _2482;
                                _8786 = _2483;
                                _8789 = _2484;
                                _8792 = _2485;
                                _8795 = _2486;
                            }
                            else
                            {
                                float _2487 = asfloat(_2477);
                                bool _2488 = 10000.0f > _2487;
                                _8735 = _2392;
                                _8738 = _2375;
                                _8741 = _2376;
                                _8744 = _2377;
                                _8747 = _2393;
                                _8750 = 0u;
                                _8753 = _2383;
                                _8756 = (10000.0f <= _2487) ? 4294967295u : 0u;
                                _8759 = _2488 ? _2477 : 3212836864u;
                                _8762 = _2488 ? 1023u : 4294967295u;
                                _8765 = 4294967295u;
                                _8768 = 4294967295u;
                                _8771 = 0u;
                                _8774 = 0u;
                                _8777 = 0u;
                                _8780 = _2481;
                                _8783 = 4294967295u;
                                _8786 = _2483;
                                _8789 = _2484;
                                _8792 = _2485;
                                _8795 = _2486;
                            }
                            _8736 = _8735;
                            _8739 = _8738;
                            _8742 = _8741;
                            _8745 = _8744;
                            _8748 = _8747;
                            _8751 = _8750;
                            _8754 = _8753;
                            _8757 = _8756;
                            _8760 = _8759;
                            _8763 = _8762;
                            _8766 = _8765;
                            _8769 = _8768;
                            _8772 = _8771;
                            _8775 = _8774;
                            _8778 = _8777;
                            _8781 = _8780;
                            _8784 = _8783;
                            _8787 = _8786;
                            _8790 = _8789;
                            _8793 = _8792;
                            _8796 = _8795;
                            _8994 = true;
                        }
                        _8737 = _8736;
                        _8740 = _8739;
                        _8743 = _8742;
                        _8746 = _8745;
                        _8749 = _8748;
                        _8752 = _8751;
                        _8755 = _8754;
                        _8758 = _8757;
                        _8761 = _8760;
                        _8764 = _8763;
                        _8767 = _8766;
                        _8770 = _8769;
                        _8773 = _8772;
                        _8776 = _8775;
                        _8779 = _8778;
                        _8782 = _8781;
                        _8785 = _8784;
                        _8788 = _8787;
                        _8791 = _8790;
                        _8794 = _8793;
                        _8797 = _8796;
                        _8995 = _8994;
                    }
                    _2651 = _8737;
                    _2652 = _8740;
                    _2653 = _8743;
                    _2654 = _8746;
                    _2655 = _8749;
                    _2656 = _8752;
                    _2657 = _8755;
                    _2658 = _8758;
                    _2659 = _8761;
                    _2660 = _8764;
                    _2661 = _8767;
                    _2662 = _8770;
                    _2663 = _8773;
                    _2664 = _8776;
                    _2665 = _8779;
                    _2666 = _8782;
                    _2667 = _8785;
                    _2668 = _8788;
                    _2669 = _8791;
                    _2670 = _8794;
                    _2671 = _8797;
                    _7892 = _8995;
                }
                uint _8357;
                uint _8374;
                uint _8391;
                uint _8408;
                uint _8425;
                uint _8442;
                uint _8459;
                uint _8476;
                uint _8493;
                uint _8510;
                uint _8527;
                uint _8544;
                uint _8561;
                uint _8578;
                uint _8595;
                uint _8612;
                uint _8629;
                uint _8646;
                uint _8663;
                uint _8680;
                uint _8697;
                uint _8714;
                uint _8731;
                bool _8988;
                if (_7892)
                {
                    _8357 = _2651;
                    _8374 = _2652;
                    _8391 = _2653;
                    _8408 = _2654;
                    _8425 = _2655;
                    _8442 = _2656;
                    _8459 = _2657;
                    _8476 = _2658;
                    _8493 = _2659;
                    _8510 = _2660;
                    _8527 = 0u;
                    _8544 = _2661;
                    _8561 = _2662;
                    _8578 = _2663;
                    _8595 = _2664;
                    _8612 = _2665;
                    _8629 = _2666;
                    _8646 = _2667;
                    _8663 = _2668;
                    _8680 = _2669;
                    _8697 = _2670;
                    _8714 = _2671;
                    _8731 = 0u;
                    _8988 = true;
                }
                else
                {
                    _8357 = _491;
                    _8374 = _491;
                    _8391 = _491;
                    _8408 = _491;
                    _8425 = _491;
                    _8442 = _491;
                    _8459 = _491;
                    _8476 = _491;
                    _8493 = _491;
                    _8510 = _491;
                    _8527 = _491;
                    _8544 = _491;
                    _8561 = _491;
                    _8578 = _491;
                    _8595 = _491;
                    _8612 = _491;
                    _8629 = _491;
                    _8646 = _491;
                    _8663 = _491;
                    _8680 = _491;
                    _8697 = _491;
                    _8714 = _491;
                    _8731 = _491;
                    _8988 = false;
                }
                _8358 = _8357;
                _8375 = _8374;
                _8392 = _8391;
                _8409 = _8408;
                _8426 = _8425;
                _8443 = _8442;
                _8460 = _8459;
                _8477 = _8476;
                _8494 = _8493;
                _8511 = _8510;
                _8528 = _8527;
                _8545 = _8544;
                _8562 = _8561;
                _8579 = _8578;
                _8596 = _8595;
                _8613 = _8612;
                _8630 = _8629;
                _8647 = _8646;
                _8664 = _8663;
                _8681 = _8680;
                _8698 = _8697;
                _8715 = _8714;
                _8732 = _8731;
                _8989 = _8988;
                _8992 = false;
            }
            _8359 = _8358;
            _8376 = _8375;
            _8393 = _8392;
            _8410 = _8409;
            _8427 = _8426;
            _8444 = _8443;
            _8461 = _8460;
            _8478 = _8477;
            _8495 = _8494;
            _8512 = _8511;
            _8529 = _8528;
            _8546 = _8545;
            _8563 = _8562;
            _8580 = _8579;
            _8597 = _8596;
            _8614 = _8613;
            _8631 = _8630;
            _8648 = _8647;
            _8665 = _8664;
            _8682 = _8681;
            _8699 = _8698;
            _8716 = _8715;
            _8733 = _8732;
            _8990 = _8989;
            _7890 = _8992;
        }
        uint _8360;
        uint _8377;
        uint _8394;
        uint _8411;
        uint _8428;
        uint _8445;
        uint _8462;
        uint _8479;
        uint _8496;
        uint _8513;
        uint _8530;
        uint _8547;
        uint _8564;
        uint _8581;
        uint _8598;
        uint _8615;
        uint _8632;
        uint _8649;
        uint _8666;
        uint _8683;
        uint _8700;
        uint _8717;
        uint _8734;
        bool _8991;
        if (_7890)
        {
            _8360 = 31u;
            _8377 = 0u;
            _8394 = 0u;
            _8411 = 0u;
            _8428 = 0u;
            _8445 = 0u;
            _8462 = 0u;
            _8479 = 4294967295u;
            _8496 = 3212836864u;
            _8513 = 4294967295u;
            _8530 = 0u;
            _8547 = 4294967295u;
            _8564 = 4294967295u;
            _8581 = 0u;
            _8598 = 0u;
            _8615 = 0u;
            _8632 = 0u;
            _8649 = 4294967295u;
            _8666 = 0u;
            _8683 = 0u;
            _8700 = 0u;
            _8717 = 0u;
            _8734 = 0u;
            _8991 = true;
        }
        else
        {
            _8360 = _8359;
            _8377 = _8376;
            _8394 = _8393;
            _8411 = _8410;
            _8428 = _8427;
            _8445 = _8444;
            _8462 = _8461;
            _8479 = _8478;
            _8496 = _8495;
            _8513 = _8512;
            _8530 = _8529;
            _8547 = _8546;
            _8564 = _8563;
            _8581 = _8580;
            _8598 = _8597;
            _8615 = _8614;
            _8632 = _8631;
            _8649 = _8648;
            _8666 = _8665;
            _8683 = _8682;
            _8700 = _8699;
            _8717 = _8716;
            _8734 = _8733;
            _8991 = _8990;
        }
        _2693 = _8360;
        _2694 = _8377;
        _2695 = _8394;
        _2696 = _8411;
        _2697 = _8428;
        _2698 = _8445;
        _2699 = _8462;
        _2700 = _8479;
        _2701 = _8496;
        _2702 = _8513;
        _2703 = _8530;
        _2704 = _8547;
        _2705 = _8564;
        _2706 = _8581;
        _2707 = _8598;
        _2708 = _8615;
        _2709 = _8632;
        _2710 = _8649;
        _2711 = _8666;
        _2712 = _8683;
        _2713 = _8700;
        _2714 = _8717;
        _2715 = _8734;
        _7888 = _8991;
    }
    else
    {
        float _932 = _406 * _406;
        bool _933 = _406 == 0.0f;
        float _936 = mad(_410, _410, mad(_408, _408, _933 ? 0.0f : _932));
        uint _8356;
        uint _8373;
        uint _8390;
        uint _8407;
        uint _8424;
        uint _8441;
        uint _8458;
        uint _8475;
        uint _8492;
        uint _8509;
        uint _8526;
        uint _8543;
        uint _8560;
        uint _8577;
        uint _8594;
        uint _8611;
        uint _8628;
        uint _8645;
        uint _8662;
        uint _8679;
        uint _8696;
        uint _8713;
        uint _8730;
        bool _8987;
        if (sqrt(_936) > abs(_855))
        {
            bool _7896;
            uint _8354;
            uint _8371;
            uint _8388;
            uint _8405;
            uint _8422;
            uint _8439;
            uint _8456;
            uint _8473;
            uint _8490;
            uint _8507;
            uint _8524;
            uint _8541;
            uint _8558;
            uint _8575;
            uint _8592;
            uint _8609;
            uint _8626;
            uint _8643;
            uint _8660;
            uint _8677;
            uint _8694;
            uint _8711;
            uint _8728;
            bool _8985;
            if (_884 || (_906 || _928))
            {
                _8354 = _491;
                _8371 = _491;
                _8388 = _491;
                _8405 = _491;
                _8422 = _491;
                _8439 = _491;
                _8456 = _491;
                _8473 = _491;
                _8490 = _491;
                _8507 = _491;
                _8524 = _491;
                _8541 = _491;
                _8558 = _491;
                _8575 = _491;
                _8592 = _491;
                _8609 = _491;
                _8626 = _491;
                _8643 = _491;
                _8660 = _491;
                _8677 = _491;
                _8694 = _491;
                _8711 = _491;
                _8728 = _491;
                _8985 = false;
                _7896 = true;
            }
            else
            {
                uint _8353;
                uint _8370;
                uint _8387;
                uint _8404;
                uint _8421;
                uint _8438;
                uint _8455;
                uint _8472;
                uint _8489;
                uint _8506;
                uint _8523;
                uint _8540;
                uint _8557;
                uint _8574;
                uint _8591;
                uint _8608;
                uint _8625;
                uint _8642;
                uint _8659;
                uint _8676;
                uint _8693;
                uint _8710;
                uint _8727;
                bool _8984;
                bool _8996;
                if ((((516u >> _881) & 1u) != 0u) || ((((516u >> _903) & 1u) != 0u) || (((516u >> _925) & 1u) != 0u)))
                {
                    _8353 = _491;
                    _8370 = _491;
                    _8387 = _491;
                    _8404 = _491;
                    _8421 = _491;
                    _8438 = _491;
                    _8455 = _491;
                    _8472 = _491;
                    _8489 = _491;
                    _8506 = _491;
                    _8523 = _491;
                    _8540 = _491;
                    _8557 = _491;
                    _8574 = _491;
                    _8591 = _491;
                    _8608 = _491;
                    _8625 = _491;
                    _8642 = _491;
                    _8659 = _491;
                    _8676 = _491;
                    _8693 = _491;
                    _8710 = _491;
                    _8727 = _491;
                    _8984 = false;
                    _8996 = true;
                }
                else
                {
                    uint _1754 = (_700 >> 23u) & 255u;
                    bool _1758 = _1754 == 255u;
                    bool _1759 = (_700 & 8388607u) == 0u;
                    uint _1764 = _1758 ? 9u : ((_1754 == 0u) ? (_1759 ? 6u : 7u) : 8u);
                    uint _1771 = ((!_1759) && _1758) ? uint((_700 & 4194304u) != 0u) : (((_700 >> 31u) != 0u) ? (11u - _1764) : _1764);
                    uint _1776 = (_690 >> 23u) & 255u;
                    bool _1780 = _1776 == 255u;
                    bool _1781 = (_690 & 8388607u) == 0u;
                    uint _1786 = _1780 ? 9u : ((_1776 == 0u) ? (_1781 ? 6u : 7u) : 8u);
                    uint _1793 = ((!_1781) && _1780) ? uint((_690 & 4194304u) != 0u) : (((_690 >> 31u) != 0u) ? (11u - _1786) : _1786);
                    uint _1798 = (_657 >> 23u) & 255u;
                    bool _1802 = _1798 == 255u;
                    bool _1803 = (_657 & 8388607u) == 0u;
                    uint _1808 = _1802 ? 9u : ((_1798 == 0u) ? (_1803 ? 6u : 7u) : 8u);
                    uint _1815 = ((!_1803) && _1802) ? uint((_657 & 4194304u) != 0u) : (((_657 >> 31u) != 0u) ? (11u - _1808) : _1808);
                    uint _2147;
                    uint _2148;
                    uint _2149;
                    uint _2150;
                    uint _2151;
                    uint _2152;
                    uint _2153;
                    uint _2154;
                    uint _2155;
                    uint _2156;
                    uint _2157;
                    uint _2158;
                    uint _2159;
                    uint _2160;
                    uint _2161;
                    uint _2162;
                    uint _2163;
                    bool _7898;
                    if ((((3u >> _1771) & 1u) != 0u) || ((((3u >> _1793) & 1u) != 0u) || (((3u >> _1815) & 1u) != 0u)))
                    {
                        _2147 = 31u;
                        _2148 = 0u;
                        _2149 = 0u;
                        _2150 = 0u;
                        _2151 = 4294967295u;
                        _2152 = 3212836864u;
                        _2153 = 4294967295u;
                        _2154 = 0u;
                        _2155 = 4294967295u;
                        _2156 = 4294967295u;
                        _2157 = 0u;
                        _2158 = 0u;
                        _2159 = 0u;
                        _2160 = 0u;
                        _2161 = 4294967295u;
                        _2162 = 0u;
                        _2163 = 0u;
                        _7898 = true;
                    }
                    else
                    {
                        uint _8830;
                        uint _8833;
                        uint _8836;
                        uint _8839;
                        uint _8842;
                        uint _8845;
                        uint _8848;
                        uint _8851;
                        uint _8854;
                        uint _8857;
                        uint _8860;
                        uint _8863;
                        uint _8866;
                        uint _8869;
                        uint _8872;
                        uint _8875;
                        uint _8878;
                        bool _8999;
                        if ((((516u >> _1771) & 1u) != 0u) || ((((516u >> _1793) & 1u) != 0u) || (((516u >> _1815) & 1u) != 0u)))
                        {
                            _8830 = 31u;
                            _8833 = 0u;
                            _8836 = 0u;
                            _8839 = 0u;
                            _8842 = 4294967295u;
                            _8845 = 3212836864u;
                            _8848 = 4294967295u;
                            _8851 = 0u;
                            _8854 = 4294967295u;
                            _8857 = 4294967295u;
                            _8860 = 0u;
                            _8863 = 0u;
                            _8866 = 0u;
                            _8869 = 0u;
                            _8872 = 4294967295u;
                            _8875 = 0u;
                            _8878 = 0u;
                            _8999 = true;
                        }
                        else
                        {
                            uint _1841 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u;
                            _67[_1841 >> 2u] = 4294967295u;
                            float _1844 = asfloat(_929);
                            bool _1876 = ((((((0.0f <= _1844) && (!(isnan(_408) || isnan(_408)))) && (!(isnan(_406) || isnan(_406)))) && (!(isnan(_410) || isnan(_410)))) && (!(isnan(_689) || isnan(_689)))) && (!(isnan(_699) || isnan(_699)))) && (!(isnan(_656) || isnan(_656)));
                            if (_1876)
                            {
                                RayDesc _17ident = {float3(_408, _406, _410), 0.0f, float3(_689, _699, _656), _1844};
                                // Site 2 (console entry 0x1b38): structure view 1, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                _1845.TraceRayInline(_49, 2u, 88u, _17ident);
                            }
                            uint _1881;
                            uint _1883;
                            uint _1885;
                            uint _1886;
                            uint _1888;
                            _1881 = 1176256512u;
                            _1883 = 1176256512u;
                            _1885 = 0u;
                            _1886 = 1176256512u;
                            _1888 = 31u;
                            uint _1882;
                            uint _1884;
                            uint _1887;
                            uint _1889;
                            uint site2_count = 0u;
                            uint site2_cap = 0u;
                            for (;;)
                            {
                                bool _1891;
                                if (_1876)
                                {
                                    bool _1890 = _1845.Proceed();
                                    _1891 = _1890;
                                }
                                else
                                {
                                    _1891 = false;
                                }
                                if (!(0u != uint(_1891)))
                                {
                                    break;
                                }
                                // The title's stop (console 0x1cf4-0x1cfc): the count past 0xfffe ends the walk with
                                // the cap flag all ones.
                                site2_count = site2_count + 1u;
                                if (site2_count > 65534u)
                                {
                                    _1845.Abort();
                                    site2_cap = 4294967295u;
                                    break;
                                }
                                float _2021 = _1845.CandidateTriangleRayT();
                                bool _2022 = _1845.CandidateTriangleFrontFace();
                                uint _2023 = asuint(_2021);
                                uint _2025 = _1845.CandidateInstanceID();
                                uint _2026 = _1845.CandidateInstanceContributionToHitGroupIndex();
                                uint _2027 = _1845.CandidateGeometryIndex();
                                uint _2031 = ((_2027 << 8u) >> 8u) + (16777215u & _2026);
                                uint _2032 = _2031 * 116u;
                                uint _2046 = _2032 + shift_4_416;
                                uint _2056 = asuint(asfloat(raw_4_416.Load<uint>((min(_2046, 2147483584u) >> 2u) * 4 + 0)));
                                uint _2057 = 4096u & _2056;
                                uint _2144;
                                if (0u == _2057)
                                {
                                    uint _2059 = 2048u & _2056;
                                    bool _2060 = 0u == _2059;
                                    uint _2137;
                                    uint _2138;
                                    uint _2139;
                                    uint _2140;
                                    uint _2141;
                                    if (_2060)
                                    {
                                        uint _2061 = 245760u & _2056;
                                        bool _2062 = 0u == _2061;
                                        uint _2122;
                                        uint _2123;
                                        uint _2124;
                                        uint _2125;
                                        if (_2062)
                                        {
                                            uint _2063 = _2032 + 4u;
                                            uint _2077 = _2063 + shift_4_416;
                                            bool _2091 = 254u == (_2022 ? 254u : 255u);
                                            bool _2094 = 1u == (1u & (_2056 >> 9u));
                                            bool _2095 = 1u == (1u & (_2056 >> 8u));
                                            uint _2101 = (_2091 || (_2095 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_2077, 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _2056))))) ? 1176256512u : _2023;
                                            uint _2107 = _1883 | _2101;
                                            uint _2116;
                                            uint _2117;
                                            if (_2094 ? (!(_2021 < asfloat(_1881))) : true)
                                            {
                                                _2116 = _1881;
                                                _2117 = _1888;
                                            }
                                            else
                                            {
                                                _2116 = _2023;
                                                _2117 = 1023u & _2025;
                                            }
                                            _2122 = _2116;
                                            _2123 = asuint(((_2107 & 2147483647u) == 0u) ? asfloat(_2107) : min(asfloat(_1883), asfloat(_2101)));
                                            _2124 = (_2091 ? (!_2094) : (_2094 ? false : _2095)) ? 4294967295u : 0u;
                                            _2125 = _2117;
                                        }
                                        else
                                        {
                                            _2122 = _2056;
                                            _2123 = _2031;
                                            _2124 = _2061;
                                            _2125 = _2057;
                                        }
                                        uint _8879;
                                        uint _8880;
                                        uint _8881;
                                        uint _8882;
                                        uint _8883;
                                        if (_2062)
                                        {
                                            _8879 = _2122;
                                            _8880 = _2123;
                                            _8881 = _1886;
                                            _8882 = _2125;
                                            _8883 = _2124;
                                        }
                                        else
                                        {
                                            _8879 = _1881;
                                            _8880 = _1883;
                                            _8881 = ((_2021 < asfloat(_1886)) && (0u == (131072u & _2122))) ? _2023 : _1886;
                                            _8882 = _1888;
                                            _8883 = 0u;
                                        }
                                        _2137 = _8879;
                                        _2138 = _8880;
                                        _2139 = _8881;
                                        _2140 = _8882;
                                        _2141 = _8883;
                                    }
                                    else
                                    {
                                        _2137 = _1881;
                                        _2138 = _1883;
                                        _2139 = _1886;
                                        _2140 = _1888;
                                        _2141 = _2059;
                                    }
                                    _1882 = _2137;
                                    _1884 = _2138;
                                    _1887 = _2139;
                                    _1889 = _2140;
                                    _2144 = (!_2060) ? 0u : _2141;
                                }
                                else
                                {
                                    _1882 = _1881;
                                    _1884 = _1883;
                                    _1887 = _1886;
                                    _1889 = _1888;
                                    _2144 = 0u;
                                }
                                if (_2144 == 4294967295u)
                                {
                                    _1845.CommitNonOpaqueTriangleHit();
                                }
                                _1881 = _1882;
                                _1883 = _1884;
                                _1885 = 1u;
                                _1886 = _1887;
                                _1888 = _1889;
                            }
                            uint _8829;
                            uint _8832;
                            uint _8835;
                            uint _8838;
                            uint _8841;
                            uint _8844;
                            uint _8847;
                            uint _8850;
                            uint _8853;
                            uint _8856;
                            uint _8859;
                            uint _8862;
                            uint _8865;
                            uint _8868;
                            uint _8871;
                            uint _8874;
                            uint _8877;
                            bool _8998;
                            {
                                bool _1907;
                                float _1908;
                                bool _1909;
                                float _1910;
                                float _1911;
                                uint _1912;
                                uint _1913;
                                uint _1914;
                                uint _1915;
                                if (_1876)
                                {
                                    uint _1894 = _1845.CommittedStatus();
                                    float _1896 = _1845.CommittedRayT();
                                    bool _1897 = false;
                                    float2 _1898 = 0.0f.xx;
                                    float2 _1900 = 0.0f.xx;
                                    uint _1902 = 0u;
                                    uint _1903 = 0u;
                                    uint _1904 = 0u;
                                    uint _1906 = 0u;
                                    // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                    [branch] if (_1894 == 1u)
                                    {
                                        _1897 = _1845.CommittedTriangleFrontFace();
                                        _1898 = _1845.CommittedTriangleBarycentrics();
                                        _1900 = _1845.CommittedTriangleBarycentrics();
                                        _1902 = _1845.CommittedInstanceContributionToHitGroupIndex();
                                        _1903 = _1845.CommittedInstanceIndex();
                                        _1904 = _1845.CommittedGeometryIndex();
                                        _1906 = _1845.CommittedPrimitiveIndex();
                                    }
                                    _1907 = _1894 == 1u;
                                    _1908 = _1896;
                                    _1909 = _1897;
                                    _1910 = _1898.x;
                                    _1911 = _1900.y;
                                    _1912 = _1902;
                                    _1913 = _1903;
                                    _1914 = _1904 << 8u;
                                    _1915 = _1906;
                                }
                                else
                                {
                                    _1907 = false;
                                    _1908 = 0.0f;
                                    _1909 = false;
                                    _1910 = 0.0f;
                                    _1911 = 0.0f;
                                    _1912 = 0u;
                                    _1913 = 0u;
                                    _1914 = 0u;
                                    _1915 = 0u;
                                }
                                uint _1919 = _1907 ? _1912 : 0u;
                                uint _1920 = _1907 ? _1913 : 0u;
                                uint _1921 = _1907 ? _1914 : 0u;
                                uint _1924 = uint(_1907);
                                uint _1925 = _1907 ? asuint(_1908) : _929;
                                uint _1926 = _1907 ? (_1909 ? 254u : 255u) : 0u;
                                uint _1927 = _1907 ? asuint(_1910) : 0u;
                                uint _1928 = _1907 ? asuint(_1911) : 0u;
                                float _1931 = asfloat(_1925);
                                uint _1934 = (asfloat(_1881) <= _1931) ? _1888 : 31u;
                                bool _1936 = 0u != _1924;
                                uint _1937 = _1936 ? ((4u > (4u & _1924)) ? 1u : 2u) : 0u;
                                // The walk's cap flag counts as a hit (0x2520, 0x2548), and the ray then takes the
                                // nearest back face for its result (0x256c, 0x25a0).
                                bool _1938 = (4294967295u == site2_cap) || (0u != _1937);
                                uint _2003;
                                uint _2004;
                                uint _2005;
                                uint _2006;
                                uint _2007;
                                uint _2008;
                                uint _2009;
                                uint _2010;
                                uint _2011;
                                uint _2012;
                                uint _2013;
                                uint _2014;
                                if (!_1938)
                                {
                                    _2003 = _1883;
                                    _2004 = _1937;
                                    _2005 = _1925;
                                    _2006 = _1886;
                                    _2007 = _1841;
                                    _2008 = _1885;
                                    _2009 = _1888;
                                    _2010 = _690;
                                    _2011 = _409;
                                    _2012 = _700;
                                    _2013 = _407;
                                    _2014 = 0u;
                                }
                                else
                                {
                                    uint64_t _1942 = uint64_t(_1924 >> 3u) << 6ull;
                                    uint _1943 = uint(_1942);
                                    uint _1945 = uint(_1942 >> 32ull);
                                    float _1946 = asfloat(_1883);
                                    float _1947 = 9.9999997473787516355514526367188e-05f + _1946;
                                    bool _1953 = (4294967295u == site2_cap) || (_1931 > _1947);
                                    bool _1956 = _1936 ? (!_1936) : true;
                                    uint _1959;
                                    uint _1960;
                                    uint _1961;
                                    if (_1956)
                                    {
                                        _1959 = 0u;
                                        _1960 = _1919;
                                        _1961 = _407;
                                    }
                                    else
                                    {
                                        _1959 = _1921 >> 8u;
                                        _1960 = 48u | _1943;
                                        _1961 = _1945;
                                    }
                                    uint _1962 = _1959 + (16777215u & _1919);
                                    uint _1967;
                                    uint _1968;
                                    uint _1969;
                                    if (_1936 ? _1953 : true)
                                    {
                                        _1967 = _1953 ? 1023u : 0u;
                                        _1968 = _1960;
                                        _1969 = _1961;
                                    }
                                    else
                                    {
                                        _1967 = _1921 >> 8u;
                                        _1968 = 48u | _1943;
                                        _1969 = _1945;
                                    }
                                    uint _1971 = _1925 | _1883;
                                    uint _1977 = _1953 ? asuint(((_1971 & 2147483647u) == 0u) ? asfloat(_1971) : min(_1931, _1946)) : _1925;
                                    uint _8884;
                                    uint _8886;
                                    uint _8887;
                                    uint _8889;
                                    uint _8890;
                                    uint _8891;
                                    uint _8892;
                                    uint _8893;
                                    uint _8894;
                                    uint _8895;
                                    if (_1953)
                                    {
                                        _8884 = _1883;
                                        _8886 = _1977;
                                        _8887 = _1967;
                                        _8889 = _1953 ? 4294967295u : _1945;
                                        _8890 = _1953 ? 4294967295u : _1968;
                                        _8891 = _1928;
                                        _8892 = _1953 ? 0u : (((_149 & 255u) + _1945) + uint((_1943 + (_148 & 4294967040u)) < _1943));
                                        _8893 = _1927;
                                        _8894 = _1969;
                                        _8895 = _1962;
                                    }
                                    else
                                    {
                                        uint _1995;
                                        uint _1996;
                                        if (_1956)
                                        {
                                            _1995 = _1920;
                                            _1996 = 4294967295u;
                                        }
                                        else
                                        {
                                            uint _1982 = 7u & _1924;
                                            uint _1988 = (_1936 && (_1936 && (2u > _1982))) ? ((_1982 << 2u) + 52u) : 52u;
                                            _1995 = _1945 + uint(_1936 && (_1936 && ((_1988 + _1943) < _1988)));
                                            _1996 = _1907 ? _1915 : 0u;
                                        }
                                        _8884 = _1995;
                                        _8886 = _1977;
                                        _8887 = _1967;
                                        _8889 = _1996;
                                        _8890 = 65535u & _1920;
                                        _8891 = _1928;
                                        _8892 = uint(254u == _1926);
                                        _8893 = _1927;
                                        _8894 = _1969;
                                        _8895 = _1962;
                                    }
                                    _2003 = _8884;
                                    _2004 = 0u;
                                    _2005 = _8886;
                                    _2006 = _8887;
                                    _2007 = 1u;
                                    _2008 = _8889;
                                    _2009 = _8890;
                                    _2010 = _8891;
                                    _2011 = _8892;
                                    _2012 = _8893;
                                    _2013 = _8894;
                                    _2014 = _8895;
                                }
                                uint _8828;
                                uint _8831;
                                uint _8834;
                                uint _8837;
                                uint _8840;
                                uint _8843;
                                uint _8846;
                                uint _8849;
                                uint _8852;
                                uint _8855;
                                uint _8858;
                                uint _8861;
                                uint _8864;
                                uint _8867;
                                uint _8870;
                                uint _8873;
                                if (_1938)
                                {
                                    _8828 = _1934;
                                    _8831 = _1926;
                                    _8834 = _1927;
                                    _8837 = _1928;
                                    _8840 = _2004;
                                    _8843 = _2005;
                                    _8846 = _2006;
                                    _8849 = _2007;
                                    _8852 = _2008;
                                    _8855 = _2009;
                                    _8858 = _2010;
                                    _8861 = _2011;
                                    _8864 = _2012;
                                    _8867 = _2013;
                                    _8870 = _2014;
                                    _8873 = _411;
                                }
                                else
                                {
                                    float _2015 = asfloat(_2003);
                                    bool _2016 = 10000.0f > _2015;
                                    _8828 = _1934;
                                    _8831 = _1926;
                                    _8834 = _1927;
                                    _8837 = _1928;
                                    _8840 = (10000.0f <= _2015) ? 4294967295u : 0u;
                                    _8843 = _2016 ? _2003 : 3212836864u;
                                    _8846 = _2016 ? 1023u : 4294967295u;
                                    _8849 = 0u;
                                    _8852 = 4294967295u;
                                    _8855 = 4294967295u;
                                    _8858 = 0u;
                                    _8861 = 0u;
                                    _8864 = 0u;
                                    _8867 = _2013;
                                    _8870 = 4294967295u;
                                    _8873 = _411;
                                }
                                _8829 = _8828;
                                _8832 = _8831;
                                _8835 = _8834;
                                _8838 = _8837;
                                _8841 = _8840;
                                _8844 = _8843;
                                _8847 = _8846;
                                _8850 = _8849;
                                _8853 = _8852;
                                _8856 = _8855;
                                _8859 = _8858;
                                _8862 = _8861;
                                _8865 = _8864;
                                _8868 = _8867;
                                _8871 = _8870;
                                _8874 = _8873;
                                _8877 = 1u;
                                _8998 = true;
                            }
                            _8830 = _8829;
                            _8833 = _8832;
                            _8836 = _8835;
                            _8839 = _8838;
                            _8842 = _8841;
                            _8845 = _8844;
                            _8848 = _8847;
                            _8851 = _8850;
                            _8854 = _8853;
                            _8857 = _8856;
                            _8860 = _8859;
                            _8863 = _8862;
                            _8866 = _8865;
                            _8869 = _8868;
                            _8872 = _8871;
                            _8875 = _8874;
                            _8878 = _8877;
                            _8999 = _8998;
                        }
                        _2147 = _8830;
                        _2148 = _8833;
                        _2149 = _8836;
                        _2150 = _8839;
                        _2151 = _8842;
                        _2152 = _8845;
                        _2153 = _8848;
                        _2154 = _8851;
                        _2155 = _8854;
                        _2156 = _8857;
                        _2157 = _8860;
                        _2158 = _8863;
                        _2159 = _8866;
                        _2160 = _8869;
                        _2161 = _8872;
                        _2162 = _8875;
                        _2163 = _8878;
                        _7898 = _8999;
                    }
                    uint _8352;
                    uint _8369;
                    uint _8386;
                    uint _8403;
                    uint _8420;
                    uint _8437;
                    uint _8454;
                    uint _8471;
                    uint _8488;
                    uint _8505;
                    uint _8522;
                    uint _8539;
                    uint _8556;
                    uint _8573;
                    uint _8590;
                    uint _8607;
                    uint _8624;
                    uint _8641;
                    uint _8658;
                    uint _8675;
                    uint _8692;
                    uint _8709;
                    uint _8726;
                    bool _8983;
                    if (_7898)
                    {
                        _8352 = _2147;
                        _8369 = _2148;
                        _8386 = _2149;
                        _8403 = _2150;
                        _8420 = 0u;
                        _8437 = 0u;
                        _8454 = 0u;
                        _8471 = _2151;
                        _8488 = _2152;
                        _8505 = _2153;
                        _8522 = _2154;
                        _8539 = _2155;
                        _8556 = _2156;
                        _8573 = _2157;
                        _8590 = _2158;
                        _8607 = _2159;
                        _8624 = _2160;
                        _8641 = _2161;
                        _8658 = _2162;
                        _8675 = 0u;
                        _8692 = 0u;
                        _8709 = 0u;
                        _8726 = _2163;
                        _8983 = true;
                    }
                    else
                    {
                        _8352 = _491;
                        _8369 = _491;
                        _8386 = _491;
                        _8403 = _491;
                        _8420 = _491;
                        _8437 = _491;
                        _8454 = _491;
                        _8471 = _491;
                        _8488 = _491;
                        _8505 = _491;
                        _8522 = _491;
                        _8539 = _491;
                        _8556 = _491;
                        _8573 = _491;
                        _8590 = _491;
                        _8607 = _491;
                        _8624 = _491;
                        _8641 = _491;
                        _8658 = _491;
                        _8675 = _491;
                        _8692 = _491;
                        _8709 = _491;
                        _8726 = _491;
                        _8983 = false;
                    }
                    _8353 = _8352;
                    _8370 = _8369;
                    _8387 = _8386;
                    _8404 = _8403;
                    _8421 = _8420;
                    _8438 = _8437;
                    _8455 = _8454;
                    _8472 = _8471;
                    _8489 = _8488;
                    _8506 = _8505;
                    _8523 = _8522;
                    _8540 = _8539;
                    _8557 = _8556;
                    _8574 = _8573;
                    _8591 = _8590;
                    _8608 = _8607;
                    _8625 = _8624;
                    _8642 = _8641;
                    _8659 = _8658;
                    _8676 = _8675;
                    _8693 = _8692;
                    _8710 = _8709;
                    _8727 = _8726;
                    _8984 = _8983;
                    _8996 = false;
                }
                _8354 = _8353;
                _8371 = _8370;
                _8388 = _8387;
                _8405 = _8404;
                _8422 = _8421;
                _8439 = _8438;
                _8456 = _8455;
                _8473 = _8472;
                _8490 = _8489;
                _8507 = _8506;
                _8524 = _8523;
                _8541 = _8540;
                _8558 = _8557;
                _8575 = _8574;
                _8592 = _8591;
                _8609 = _8608;
                _8626 = _8625;
                _8643 = _8642;
                _8660 = _8659;
                _8677 = _8676;
                _8694 = _8693;
                _8711 = _8710;
                _8728 = _8727;
                _8985 = _8984;
                _7896 = _8996;
            }
            uint _8355;
            uint _8372;
            uint _8389;
            uint _8406;
            uint _8423;
            uint _8440;
            uint _8457;
            uint _8474;
            uint _8491;
            uint _8508;
            uint _8525;
            uint _8542;
            uint _8559;
            uint _8576;
            uint _8593;
            uint _8610;
            uint _8627;
            uint _8644;
            uint _8661;
            uint _8678;
            uint _8695;
            uint _8712;
            uint _8729;
            bool _8986;
            if (_7896)
            {
                _8355 = 31u;
                _8372 = 0u;
                _8389 = 0u;
                _8406 = 0u;
                _8423 = 0u;
                _8440 = 0u;
                _8457 = 0u;
                _8474 = 4294967295u;
                _8491 = 3212836864u;
                _8508 = 4294967295u;
                _8525 = 0u;
                _8542 = 4294967295u;
                _8559 = 4294967295u;
                _8576 = 0u;
                _8593 = 0u;
                _8610 = 0u;
                _8627 = 0u;
                _8644 = 4294967295u;
                _8661 = 0u;
                _8678 = 0u;
                _8695 = 0u;
                _8712 = 0u;
                _8729 = 0u;
                _8986 = true;
            }
            else
            {
                _8355 = _8354;
                _8372 = _8371;
                _8389 = _8388;
                _8406 = _8405;
                _8423 = _8422;
                _8440 = _8439;
                _8457 = _8456;
                _8474 = _8473;
                _8491 = _8490;
                _8508 = _8507;
                _8525 = _8524;
                _8542 = _8541;
                _8559 = _8558;
                _8576 = _8575;
                _8593 = _8592;
                _8610 = _8609;
                _8627 = _8626;
                _8644 = _8643;
                _8661 = _8660;
                _8678 = _8677;
                _8695 = _8694;
                _8712 = _8711;
                _8729 = _8728;
                _8986 = _8985;
            }
            _8356 = _8355;
            _8373 = _8372;
            _8390 = _8389;
            _8407 = _8406;
            _8424 = _8423;
            _8441 = _8440;
            _8458 = _8457;
            _8475 = _8474;
            _8492 = _8491;
            _8509 = _8508;
            _8526 = _8525;
            _8543 = _8542;
            _8560 = _8559;
            _8577 = _8576;
            _8594 = _8593;
            _8611 = _8610;
            _8628 = _8627;
            _8645 = _8644;
            _8662 = _8661;
            _8679 = _8678;
            _8696 = _8695;
            _8713 = _8712;
            _8730 = _8729;
            _8987 = _8986;
        }
        else
        {
            bool _7902;
            uint _8350;
            uint _8367;
            uint _8384;
            uint _8401;
            uint _8418;
            uint _8435;
            uint _8452;
            uint _8469;
            uint _8486;
            uint _8503;
            uint _8520;
            uint _8537;
            uint _8554;
            uint _8571;
            uint _8588;
            uint _8605;
            uint _8622;
            uint _8639;
            uint _8656;
            uint _8673;
            uint _8690;
            uint _8707;
            uint _8724;
            bool _8981;
            if (_884 || (_906 || _928))
            {
                _8350 = _491;
                _8367 = _491;
                _8384 = _491;
                _8401 = _491;
                _8418 = _491;
                _8435 = _491;
                _8452 = _491;
                _8469 = _491;
                _8486 = _491;
                _8503 = _491;
                _8520 = _491;
                _8537 = _491;
                _8554 = _491;
                _8571 = _491;
                _8588 = _491;
                _8605 = _491;
                _8622 = _491;
                _8639 = _491;
                _8656 = _491;
                _8673 = _491;
                _8690 = _491;
                _8707 = _491;
                _8724 = _491;
                _8981 = false;
                _7902 = true;
            }
            else
            {
                uint _8349;
                uint _8366;
                uint _8383;
                uint _8400;
                uint _8417;
                uint _8434;
                uint _8451;
                uint _8468;
                uint _8485;
                uint _8502;
                uint _8519;
                uint _8536;
                uint _8553;
                uint _8570;
                uint _8587;
                uint _8604;
                uint _8621;
                uint _8638;
                uint _8655;
                uint _8672;
                uint _8689;
                uint _8706;
                uint _8723;
                bool _8980;
                bool _9000;
                if ((((516u >> _881) & 1u) != 0u) || ((((516u >> _903) & 1u) != 0u) || (((516u >> _925) & 1u) != 0u)))
                {
                    _8349 = _491;
                    _8366 = _491;
                    _8383 = _491;
                    _8400 = _491;
                    _8417 = _491;
                    _8434 = _491;
                    _8451 = _491;
                    _8468 = _491;
                    _8485 = _491;
                    _8502 = _491;
                    _8519 = _491;
                    _8536 = _491;
                    _8553 = _491;
                    _8570 = _491;
                    _8587 = _491;
                    _8604 = _491;
                    _8621 = _491;
                    _8638 = _491;
                    _8655 = _491;
                    _8672 = _491;
                    _8689 = _491;
                    _8706 = _491;
                    _8723 = _491;
                    _8980 = false;
                    _9000 = true;
                }
                else
                {
                    uint _955 = (_700 >> 23u) & 255u;
                    bool _959 = _955 == 255u;
                    bool _960 = (_700 & 8388607u) == 0u;
                    uint _965 = _959 ? 9u : ((_955 == 0u) ? (_960 ? 6u : 7u) : 8u);
                    uint _972 = ((!_960) && _959) ? uint((_700 & 4194304u) != 0u) : (((_700 >> 31u) != 0u) ? (11u - _965) : _965);
                    uint _977 = (_690 >> 23u) & 255u;
                    bool _981 = _977 == 255u;
                    bool _982 = (_690 & 8388607u) == 0u;
                    uint _987 = _981 ? 9u : ((_977 == 0u) ? (_982 ? 6u : 7u) : 8u);
                    uint _994 = ((!_982) && _981) ? uint((_690 & 4194304u) != 0u) : (((_690 >> 31u) != 0u) ? (11u - _987) : _987);
                    uint _999 = (_657 >> 23u) & 255u;
                    bool _1003 = _999 == 255u;
                    bool _1004 = (_657 & 8388607u) == 0u;
                    uint _1009 = _1003 ? 9u : ((_999 == 0u) ? (_1004 ? 6u : 7u) : 8u);
                    uint _1016 = ((!_1004) && _1003) ? uint((_657 & 4194304u) != 0u) : (((_657 >> 31u) != 0u) ? (11u - _1009) : _1009);
                    uint _8348;
                    uint _8365;
                    uint _8382;
                    uint _8399;
                    uint _8416;
                    uint _8433;
                    uint _8450;
                    uint _8467;
                    uint _8484;
                    uint _8501;
                    uint _8518;
                    uint _8535;
                    uint _8552;
                    uint _8569;
                    uint _8586;
                    uint _8603;
                    uint _8620;
                    uint _8637;
                    uint _8654;
                    uint _8671;
                    uint _8688;
                    uint _8705;
                    uint _8722;
                    bool _8979;
                    if ((((3u >> _972) & 1u) != 0u) || ((((3u >> _994) & 1u) != 0u) || (((3u >> _1016) & 1u) != 0u)))
                    {
                        _8348 = 31u;
                        _8365 = 0u;
                        _8382 = 0u;
                        _8399 = 0u;
                        _8416 = 0u;
                        _8433 = 0u;
                        _8450 = 0u;
                        _8467 = 4294967295u;
                        _8484 = 3212836864u;
                        _8501 = 4294967295u;
                        _8518 = 0u;
                        _8535 = 4294967295u;
                        _8552 = 4294967295u;
                        _8569 = 0u;
                        _8586 = 0u;
                        _8603 = 0u;
                        _8620 = 0u;
                        _8637 = 4294967295u;
                        _8654 = 0u;
                        _8671 = 0u;
                        _8688 = 0u;
                        _8705 = 0u;
                        _8722 = 0u;
                        _8979 = true;
                    }
                    else
                    {
                        uint _8347;
                        uint _8364;
                        uint _8381;
                        uint _8398;
                        uint _8415;
                        uint _8432;
                        uint _8449;
                        uint _8466;
                        uint _8483;
                        uint _8500;
                        uint _8517;
                        uint _8534;
                        uint _8551;
                        uint _8568;
                        uint _8585;
                        uint _8602;
                        uint _8619;
                        uint _8636;
                        uint _8653;
                        uint _8670;
                        uint _8687;
                        uint _8704;
                        uint _8721;
                        bool _8978;
                        if ((((516u >> _972) & 1u) != 0u) || ((((516u >> _994) & 1u) != 0u) || (((516u >> _1016) & 1u) != 0u)))
                        {
                            _8347 = 31u;
                            _8364 = 0u;
                            _8381 = 0u;
                            _8398 = 0u;
                            _8415 = 0u;
                            _8432 = 0u;
                            _8449 = 0u;
                            _8466 = 4294967295u;
                            _8483 = 3212836864u;
                            _8500 = 4294967295u;
                            _8517 = 0u;
                            _8534 = 4294967295u;
                            _8551 = 4294967295u;
                            _8568 = 0u;
                            _8585 = 0u;
                            _8602 = 0u;
                            _8619 = 0u;
                            _8636 = 4294967295u;
                            _8653 = 0u;
                            _8670 = 0u;
                            _8687 = 0u;
                            _8704 = 0u;
                            _8721 = 0u;
                            _8978 = true;
                        }
                        else
                        {
                            uint64_t _1046 = (uint64_t(_162) | (uint64_t(_167 & 65535u) << 32ull)) >> 8ull;
                            uint _1048 = uint(_1046);
                            uint _1050 = uint(_1046 >> 32ull);
                            uint _1052 = (countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u;
                            _67[_1052] = 4294967295u;
                            float _1055 = asfloat(_929);
                            bool _1078 = !(isnan(_689) || isnan(_689));
                            bool _1083 = !(isnan(_699) || isnan(_699));
                            bool _1088 = !(isnan(_656) || isnan(_656));
                            bool _1089 = ((((((0.0f <= _1055) && (!(isnan(_408) || isnan(_408)))) && (!(isnan(_406) || isnan(_406)))) && (!(isnan(_410) || isnan(_410)))) && _1078) && _1083) && _1088;
                            if (_1089)
                            {
                                RayDesc _18ident = {float3(_408, _406, _410), 0.0f, float3(_689, _699, _656), _1055};
                                // Site 5 (console entry 0x4570): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                _1058.TraceRayInline(_48, 2u, 88u, _18ident);
                            }
                            uint _1095;
                            uint _1097;
                            uint _1099;
                            uint _1101;
                            uint _1103;
                            uint _1105;
                            uint _1107;
                            uint _1109;
                            _1095 = 1176256512u;
                            _1097 = 0u;
                            _1099 = 1176256512u;
                            _1101 = 1176256512u;
                            _1103 = 1176256512u;
                            _1105 = 1176256512u;
                            _1107 = 0u;
                            _1109 = 31u;
                            uint _1096;
                            uint _1098;
                            uint _1100;
                            uint _1102;
                            uint _1104;
                            uint _1106;
                            uint _1108;
                            uint _1110;
                            uint _1112;
                            uint site58_count = 0u;
                            uint _1111 = 0u;
                            for (;;)
                            {
                                bool _1114;
                                if (_1089)
                                {
                                    bool _1113 = _1058.Proceed();
                                    _1114 = _1113;
                                }
                                else
                                {
                                    _1114 = false;
                                }
                                if (!(0u != uint(_1114)))
                                {
                                    break;
                                }
                                // The title's stop (console 0x4570 counts, 0x4734 compares): the walk goes on while the
                                // count is below 0xffff; the count is read after site 5 or 8 (0x8ef0).
                                site58_count = site58_count + 1u;
                                if (!(site58_count < 65535u))
                                {
                                    _1058.Abort();
                                    break;
                                }
                                float _1557 = _1058.CandidateTriangleRayT();
                                bool _1558 = _1058.CandidateTriangleFrontFace();
                                uint _1559 = asuint(_1557);
                                uint _1561 = _1058.CandidateInstanceID();
                                uint _1562 = _1058.CandidateInstanceContributionToHitGroupIndex();
                                uint _1563 = _1058.CandidateGeometryIndex();
                                uint _1565 = _1058.CandidatePrimitiveIndex();
                                uint _1568 = ((_1563 << 8u) >> 8u) + (16777215u & _1562);
                                uint _1569 = _1568 * 116u;
                                uint _1583 = _1569 + shift_4_416;
                                uint _1593 = asuint(asfloat(raw_4_416.Load<uint>((min(_1583, 2147483584u) >> 2u) * 4 + 0)));
                                bool _1595 = 0u == (4096u & _1593);
                                uint _1704;
                                if (_1595)
                                {
                                    uint _1596 = 2048u & _1593;
                                    bool _1597 = 0u == _1596;
                                    uint _1684;
                                    uint _1685;
                                    uint _1686;
                                    uint _1687;
                                    uint _1688;
                                    uint _1689;
                                    if (_1597)
                                    {
                                        uint _1598 = 245760u & _1593;
                                        bool _1599 = 0u == _1598;
                                        uint _1659;
                                        uint _1660;
                                        uint _1661;
                                        uint _1662;
                                        uint _1663;
                                        uint _1664;
                                        if (_1599)
                                        {
                                            uint _1600 = _1569 + 4u;
                                            uint _1614 = _1600 + shift_4_416;
                                            bool _1628 = 254u == (_1558 ? 254u : 255u);
                                            bool _1631 = 1u == (1u & (_1593 >> 9u));
                                            bool _1632 = 1u == (1u & (_1593 >> 8u));
                                            uint _1638 = (_1628 || (_1632 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_1614, 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _1593))))) ? 1176256512u : _1559;
                                            uint _1644 = _1103 | _1638;
                                            uint _1653;
                                            uint _1654;
                                            if (_1631 ? (!(_1557 < asfloat(_1101))) : true)
                                            {
                                                _1653 = _1109;
                                                _1654 = _1101;
                                            }
                                            else
                                            {
                                                _1653 = 1023u & _1561;
                                                _1654 = _1559;
                                            }
                                            _1659 = asuint(((_1644 & 2147483647u) == 0u) ? asfloat(_1644) : min(asfloat(_1103), asfloat(_1638)));
                                            _1660 = _1653;
                                            _1661 = _1107;
                                            _1662 = _1105;
                                            _1663 = (_1628 ? (!_1631) : (_1631 ? false : _1632)) ? 4294967295u : 0u;
                                            _1664 = _1654;
                                        }
                                        else
                                        {
                                            _1659 = _1593;
                                            _1660 = _1568;
                                            _1661 = _1598;
                                            _1662 = 0u;
                                            _1663 = 0u;
                                            _1664 = _1111;
                                        }
                                        uint _8905;
                                        uint _8906;
                                        uint _8907;
                                        uint _8908;
                                        uint _8909;
                                        uint _8910;
                                        if (_1599)
                                        {
                                            _8905 = _1659;
                                            _8906 = _1660;
                                            _8907 = _1661;
                                            _8908 = _1662;
                                            _8909 = _1663;
                                            _8910 = _1664;
                                        }
                                        else
                                        {
                                            uint _1676;
                                            uint _1677;
                                            if ((_1557 < asfloat(_1105)) ? (!(0u == (131072u & _1659))) : true)
                                            {
                                                _1676 = _1107;
                                                _1677 = _1105;
                                            }
                                            else
                                            {
                                                _1676 = (_1660 | (_1565 << 15u)) | 16384u;
                                                _1677 = _1559;
                                            }
                                            _8905 = _1103;
                                            _8906 = _1109;
                                            _8907 = _1676;
                                            _8908 = _1677;
                                            _8909 = 0u;
                                            _8910 = _1101;
                                        }
                                        _1684 = _8905;
                                        _1685 = _8906;
                                        _1686 = _8907;
                                        _1687 = _8908;
                                        _1688 = _8909;
                                        _1689 = _8910;
                                    }
                                    else
                                    {
                                        _1684 = _1593;
                                        _1685 = _1568;
                                        _1686 = _1596;
                                        _1687 = 0u;
                                        _1688 = 0u;
                                        _1689 = _1111;
                                    }
                                    uint _8896;
                                    uint _8897;
                                    uint _8898;
                                    uint _8899;
                                    uint _8900;
                                    uint _8901;
                                    uint _8902;
                                    uint _8903;
                                    uint _8904;
                                    if (_1597)
                                    {
                                        _8896 = _1097;
                                        _8897 = _1099;
                                        _8898 = _1689;
                                        _8899 = _1684;
                                        _8900 = _1687;
                                        _8901 = _1686;
                                        _8902 = _1685;
                                        _8903 = _1688;
                                        _8904 = _1689;
                                    }
                                    else
                                    {
                                        uint _1694;
                                        uint _1695;
                                        if (_1557 < asfloat(_1099))
                                        {
                                            _1694 = 1u + (1023u & _1561);
                                            _1695 = _1559;
                                        }
                                        else
                                        {
                                            _1694 = _1097;
                                            _1695 = _1099;
                                        }
                                        _8896 = _1694;
                                        _8897 = _1695;
                                        _8898 = _1101;
                                        _8899 = _1103;
                                        _8900 = _1105;
                                        _8901 = _1107;
                                        _8902 = _1109;
                                        _8903 = 0u;
                                        _8904 = _1101;
                                    }
                                    _1098 = _8896;
                                    _1100 = _8897;
                                    _1102 = _8898;
                                    _1104 = _8899;
                                    _1106 = _8900;
                                    _1108 = _8901;
                                    _1110 = _8902;
                                    _1704 = _8903;
                                    _1112 = _8904;
                                }
                                else
                                {
                                    _1098 = _1097;
                                    _1100 = _1099;
                                    _1102 = _1101;
                                    _1104 = _1103;
                                    _1106 = _1105;
                                    _1108 = _1107;
                                    _1110 = _1109;
                                    _1704 = 0u;
                                    _1112 = _1111;
                                }
                                bool _1705 = !_1595;
                                uint _1708 = _1095 | _1559;
                                _1096 = _1705 ? asuint(((_1708 & 2147483647u) == 0u) ? asfloat(_1708) : min(asfloat(_1095), _1557)) : _1095;
                                if ((_1705 ? 0u : _1704) == 4294967295u)
                                {
                                    _1058.CommitNonOpaqueTriangleHit();
                                }
                                _1095 = _1096;
                                _1097 = _1098;
                                _1099 = _1100;
                                _1101 = _1102;
                                _1103 = _1104;
                                _1105 = _1106;
                                _1107 = _1108;
                                _1109 = _1110;
                                _1111 = _1112;
                            }
                            uint _8346;
                            uint _8363;
                            uint _8380;
                            uint _8397;
                            uint _8414;
                            uint _8431;
                            uint _8448;
                            uint _8465;
                            uint _8482;
                            uint _8499;
                            uint _8516;
                            uint _8533;
                            uint _8550;
                            uint _8567;
                            uint _8584;
                            uint _8601;
                            uint _8618;
                            uint _8635;
                            uint _8652;
                            uint _8669;
                            uint _8686;
                            uint _8703;
                            uint _8720;
                            bool _8977;
                            {
                                bool _1131;
                                float _1132;
                                bool _1133;
                                float _1134;
                                float _1135;
                                uint _1136;
                                uint _1137;
                                uint _1138;
                                uint _1139;
                                if (_1089)
                                {
                                    uint _1118 = _1058.CommittedStatus();
                                    float _1120 = _1058.CommittedRayT();
                                    bool _1121 = false;
                                    float2 _1122 = 0.0f.xx;
                                    float2 _1124 = 0.0f.xx;
                                    uint _1126 = 0u;
                                    uint _1127 = 0u;
                                    uint _1128 = 0u;
                                    uint _1130 = 0u;
                                    // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                    [branch] if (_1118 == 1u)
                                    {
                                        _1121 = _1058.CommittedTriangleFrontFace();
                                        _1122 = _1058.CommittedTriangleBarycentrics();
                                        _1124 = _1058.CommittedTriangleBarycentrics();
                                        _1126 = _1058.CommittedInstanceContributionToHitGroupIndex();
                                        _1127 = _1058.CommittedInstanceIndex();
                                        _1128 = _1058.CommittedGeometryIndex();
                                        _1130 = _1058.CommittedPrimitiveIndex();
                                    }
                                    _1131 = _1118 == 1u;
                                    _1132 = _1120;
                                    _1133 = _1121;
                                    _1134 = _1122.x;
                                    _1135 = _1124.y;
                                    _1136 = _1126;
                                    _1137 = _1127;
                                    _1138 = _1128 << 8u;
                                    _1139 = _1130;
                                }
                                else
                                {
                                    _1131 = false;
                                    _1132 = 0.0f;
                                    _1133 = false;
                                    _1134 = 0.0f;
                                    _1135 = 0.0f;
                                    _1136 = 0u;
                                    _1137 = 0u;
                                    _1138 = 0u;
                                    _1139 = 0u;
                                }
                                uint _1143 = _1131 ? _1136 : 0u;
                                uint _1144 = _1131 ? _1137 : 0u;
                                uint _1145 = _1131 ? _1138 : 0u;
                                uint _1146 = _1131 ? _1139 : 0u;
                                uint _1149 = uint(_1131);
                                uint _1150 = _1131 ? asuint(_1132) : _929;
                                uint _1151 = _1131 ? (_1133 ? 254u : 255u) : 0u;
                                uint _1152 = _1131 ? asuint(_1134) : 0u;
                                uint _1153 = _1131 ? asuint(_1135) : 0u;
                                float _1155 = asfloat(_1150);
                                uint _1157 = (asfloat(_1105) < _1155) ? _1107 : 0u;
                                uint _1160 = 4u & _1149;
                                uint _1161 = (asfloat(_1101) <= _1155) ? _1109 : 31u;
                                uint _1272;
                                uint _1273;
                                uint _1274;
                                uint _1275;
                                uint _1276;
                                uint _1277;
                                uint _1278;
                                uint _1279;
                                uint _1280;
                                uint _1281;
                                uint _1282;
                                uint _1283;
                                uint _1284;
                                uint _1285;
                                uint _1286;
                                uint _1287;
                                uint _1288;
                                uint _1289;
                                uint _1290;
                                uint _1291;
                                uint _1292;
                                bool _7906;
                                if (0u == _1149)
                                {
                                    uint _1176;
                                    if (_855 <= 0.0f)
                                    {
                                        _1176 = 0u;
                                    }
                                    else
                                    {
                                        float _1164 = _406 * _699;
                                        float _1168 = (-0.0f) - _936;
                                        float _1171 = mad(_410, _656, mad(_408, _689, (_933 || (_699 == 0.0f)) ? 0.0f : _1164));
                                        float _1174 = sqrt(mad(_1171, _1171, mad(_855, _855, _1168))) - _1171;
                                        _1176 = asuint(_1174);
                                    }
                                    float _1177 = asfloat(_1176);
                                    float _1178 = _1055 - _1177;
                                    uint _8931;
                                    uint _8933;
                                    uint _8935;
                                    uint _8937;
                                    uint _8939;
                                    uint _8941;
                                    uint _8943;
                                    uint _8945;
                                    uint _8947;
                                    uint _8949;
                                    uint _8951;
                                    uint _8953;
                                    uint _8955;
                                    uint _8957;
                                    uint _8959;
                                    uint _8961;
                                    uint _8963;
                                    uint _8965;
                                    uint _8967;
                                    uint _8969;
                                    uint _8971;
                                    bool _9002;
                                    if (0.0f < _1178)
                                    {
                                        uint _1181 = _148 & 4294967040u;
                                        uint _1183 = _149 & 255u;
                                        float _1184 = mad(_1177, _689, _408);
                                        float _1186 = mad(_1177, _656, _410);
                                        float _1188 = mad(_1177, _699, _406);
                                        uint64_t _1194 = (uint64_t(_148) | (uint64_t(_149 & 65535u) << 32ull)) >> 8ull;
                                        _67[_1052] = 4294967295u;
                                        bool _1217 = ((((((0.0f <= _1178) && (!(isnan(_1184) || isnan(_1184)))) && (!(isnan(_1188) || isnan(_1188)))) && (!(isnan(_1186) || isnan(_1186)))) && _1078) && _1083) && _1088;
                                        if (_1217)
                                        {
                                            RayDesc _19ident = {float3(_1184, _1188, _1186), 0.0f, float3(_689, _699, _656), _1178};
                                            // Site 8 (console entry 0x84f0): structure view 1, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                            _1198.TraceRayInline(_49, 2u, 88u, _19ident);
                                        }
                                        uint _1222;
                                        uint _1224;
                                        uint _1226;
                                        uint _1228;
                                        uint _1230;
                                        _1222 = _1095;
                                        _1224 = _1097;
                                        _1226 = _1099;
                                        _1228 = _1103;
                                        _1230 = _1105;
                                        uint _1223;
                                        uint _1225;
                                        uint _1227;
                                        uint _1229;
                                        uint _1231;
                                        site58_count = 0u;
                                        for (;;)
                                        {
                                            bool _1233;
                                            if (_1217)
                                            {
                                                bool _1232 = _1198.Proceed();
                                                _1233 = _1232;
                                            }
                                            else
                                            {
                                                _1233 = false;
                                            }
                                            if (!(0u != uint(_1233)))
                                            {
                                                break;
                                            }
                                            // The title's stop (console 0x84f0 counts, 0x86b4 compares): as site 5's,
                                            // from 0 again (0x5154).
                                            site58_count = site58_count + 1u;
                                            if (!(site58_count < 65535u))
                                            {
                                                _1198.Abort();
                                                break;
                                            }
                                            float _1416 = _1198.CandidateTriangleRayT();
                                            bool _1417 = _1198.CandidateTriangleFrontFace();
                                            uint _1418 = asuint(_1416);
                                            uint _1420 = _1198.CandidateInstanceID();
                                            uint _1421 = _1198.CandidateInstanceContributionToHitGroupIndex();
                                            uint _1422 = _1198.CandidateGeometryIndex();
                                            uint _1426 = _1183 + uint(_1181 < 0u);
                                            uint _1430 = (((_1422 << 8u) >> 8u) + (16777215u & _1421)) * 116u;
                                            uint _1445 = _1430 + shift_4_416;
                                            uint _1455 = asuint(asfloat(raw_4_416.Load<uint>((min(_1445, 2147483584u) >> 2u) * 4 + 0)));
                                            bool _1458 = 0u == (4096u & _1455);
                                            uint _1544;
                                            if (_1458)
                                            {
                                                bool _1461 = 0u == (2048u & _1455);
                                                uint _1530;
                                                uint _1531;
                                                uint _1532;
                                                if (_1461)
                                                {
                                                    uint _1462 = 245760u & _1455;
                                                    bool _1464 = 0u == _1462;
                                                    uint _1514;
                                                    uint _1515;
                                                    uint _1516;
                                                    if (_1464)
                                                    {
                                                        uint _1465 = _1430 + 4u;
                                                        uint _1479 = _1465 + shift_4_416;
                                                        uint _1490 = 512u & _1455;
                                                        bool _1492 = 254u == (_1417 ? 254u : 255u);
                                                        bool _1493 = 0u == _1490;
                                                        bool _1495 = 1u == (1u & (_1455 >> 8u));
                                                        uint _1501 = (_1492 || (_1495 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_1479, 2147483584u) >> 2u) * 4 + 0))) & 4u) | _1490)))) ? 1176256512u : _1418;
                                                        uint _1508 = _1228 | _1501;
                                                        _1514 = _1230;
                                                        _1515 = (_1492 ? _1493 : (_1493 && _1495)) ? 4294967295u : 0u;
                                                        _1516 = asuint(((_1508 & 2147483647u) == 0u) ? asfloat(_1508) : min(asfloat(_1228), asfloat(_1501)));
                                                    }
                                                    else
                                                    {
                                                        _1514 = _1455;
                                                        _1515 = _1462;
                                                        _1516 = _1181;
                                                    }
                                                    bool _1517 = !_1464;
                                                    _1530 = _1517 ? ((_1464 ? false : ((_1416 < asfloat(_1230)) && (0u == (_1517 ? (131072u & _1514) : _1514)))) ? _1418 : _1230) : _1514;
                                                    _1531 = _1517 ? 0u : _1515;
                                                    _1532 = _1517 ? _1228 : _1516;
                                                }
                                                else
                                                {
                                                    _1530 = _1455;
                                                    _1531 = _1426;
                                                    _1532 = _1181;
                                                }
                                                uint _8911;
                                                uint _8912;
                                                uint _8913;
                                                uint _8914;
                                                uint _8915;
                                                if (_1461)
                                                {
                                                    _8911 = _1224;
                                                    _8912 = _1226;
                                                    _8913 = _1532;
                                                    _8914 = _1530;
                                                    _8915 = _1531;
                                                }
                                                else
                                                {
                                                    uint _1537;
                                                    uint _1538;
                                                    if (_1416 < asfloat(_1226))
                                                    {
                                                        _1537 = 1u + (1023u & _1420);
                                                        _1538 = _1418;
                                                    }
                                                    else
                                                    {
                                                        _1537 = _1224;
                                                        _1538 = _1226;
                                                    }
                                                    _8911 = _1537;
                                                    _8912 = _1538;
                                                    _8913 = _1228;
                                                    _8914 = _1230;
                                                    _8915 = 0u;
                                                }
                                                _1225 = _8911;
                                                _1227 = _8912;
                                                _1229 = _8913;
                                                _1231 = _8914;
                                                _1544 = _8915;
                                            }
                                            else
                                            {
                                                _1225 = _1224;
                                                _1227 = _1226;
                                                _1229 = _1228;
                                                _1231 = _1230;
                                                _1544 = _1426;
                                            }
                                            bool _1545 = !_1458;
                                            uint _1548 = _1222 | _1418;
                                            _1223 = _1545 ? asuint(((_1548 & 2147483647u) == 0u) ? asfloat(_1548) : min(asfloat(_1222), _1416)) : _1222;
                                            if ((_1545 ? 0u : _1544) == 4294967295u)
                                            {
                                                _1198.CommitNonOpaqueTriangleHit();
                                            }
                                            _1222 = _1223;
                                            _1224 = _1225;
                                            _1226 = _1227;
                                            _1228 = _1229;
                                            _1230 = _1231;
                                        }
                                        uint _8930;
                                        uint _8932;
                                        uint _8934;
                                        uint _8936;
                                        uint _8938;
                                        uint _8940;
                                        uint _8942;
                                        uint _8944;
                                        uint _8946;
                                        uint _8948;
                                        uint _8950;
                                        uint _8952;
                                        uint _8954;
                                        uint _8956;
                                        uint _8958;
                                        uint _8960;
                                        uint _8962;
                                        uint _8964;
                                        uint _8966;
                                        uint _8968;
                                        uint _8970;
                                        bool _9001;
                                        {
                                            bool _1249;
                                            float _1250;
                                            bool _1251;
                                            float _1252;
                                            float _1253;
                                            uint _1254;
                                            uint _1255;
                                            uint _1256;
                                            uint _1257;
                                            if (_1217)
                                            {
                                                uint _1236 = _1198.CommittedStatus();
                                                float _1238 = _1198.CommittedRayT();
                                                bool _1239 = false;
                                                float2 _1240 = 0.0f.xx;
                                                float2 _1242 = 0.0f.xx;
                                                uint _1244 = 0u;
                                                uint _1245 = 0u;
                                                uint _1246 = 0u;
                                                uint _1248 = 0u;
                                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                [branch] if (_1236 == 1u)
                                                {
                                                    _1239 = _1198.CommittedTriangleFrontFace();
                                                    _1240 = _1198.CommittedTriangleBarycentrics();
                                                    _1242 = _1198.CommittedTriangleBarycentrics();
                                                    _1244 = _1198.CommittedInstanceContributionToHitGroupIndex();
                                                    _1245 = _1198.CommittedInstanceIndex();
                                                    _1246 = _1198.CommittedGeometryIndex();
                                                    _1248 = _1198.CommittedPrimitiveIndex();
                                                }
                                                _1249 = _1236 == 1u;
                                                _1250 = _1238;
                                                _1251 = _1239;
                                                _1252 = _1240.x;
                                                _1253 = _1242.y;
                                                _1254 = _1244;
                                                _1255 = _1245;
                                                _1256 = _1246 << 8u;
                                                _1257 = _1248;
                                            }
                                            else
                                            {
                                                _1249 = false;
                                                _1250 = 0.0f;
                                                _1251 = false;
                                                _1252 = 0.0f;
                                                _1253 = 0.0f;
                                                _1254 = 0u;
                                                _1255 = 0u;
                                                _1256 = 0u;
                                                _1257 = 0u;
                                            }
                                            uint _1266 = uint(_1249);
                                            _8930 = _1249 ? (_1251 ? 254u : 255u) : _1151;
                                            _8932 = _1249 ? asuint(_1252) : _1152;
                                            _8934 = _1249 ? asuint(_1253) : _1153;
                                            _8936 = _1222;
                                            _8938 = _1224;
                                            _8940 = _1226;
                                            _8942 = _1266;
                                            _8944 = 1u;
                                            _8946 = _1228;
                                            _8948 = _1230;
                                            _8950 = _1249 ? asuint(_1250) : asuint(_1178);
                                            _8952 = 4u & _1266;
                                            _8954 = _1176;
                                            _8956 = uint(_1194);
                                            _8958 = uint(_1194 >> 32ull);
                                            _8960 = asuint(_1184);
                                            _8962 = asuint(_1186);
                                            _8964 = _1249 ? _1254 : 0u;
                                            _8966 = _1249 ? _1255 : 0u;
                                            _8968 = _1249 ? _1256 : 0u;
                                            _8970 = _1249 ? _1257 : 0u;
                                            _9001 = true;
                                        }
                                        _8931 = _8930;
                                        _8933 = _8932;
                                        _8935 = _8934;
                                        _8937 = _8936;
                                        _8939 = _8938;
                                        _8941 = _8940;
                                        _8943 = _8942;
                                        _8945 = _8944;
                                        _8947 = _8946;
                                        _8949 = _8948;
                                        _8951 = _8950;
                                        _8953 = _8952;
                                        _8955 = _8954;
                                        _8957 = _8956;
                                        _8959 = _8958;
                                        _8961 = _8960;
                                        _8963 = _8962;
                                        _8965 = _8964;
                                        _8967 = _8966;
                                        _8969 = _8968;
                                        _8971 = _8970;
                                        _9002 = _9001;
                                    }
                                    else
                                    {
                                        _8931 = _1151;
                                        _8933 = _1152;
                                        _8935 = _1153;
                                        _8937 = _1095;
                                        _8939 = _1097;
                                        _8941 = _1099;
                                        _8943 = _1149;
                                        _8945 = 0u;
                                        _8947 = _1103;
                                        _8949 = _1105;
                                        _8951 = _1150;
                                        _8953 = _1160;
                                        _8955 = _1176;
                                        _8957 = _1048;
                                        _8959 = _1050;
                                        _8961 = _700;
                                        _8963 = _407;
                                        _8965 = _1143;
                                        _8967 = _1144;
                                        _8969 = _1145;
                                        _8971 = _1146;
                                        _9002 = true;
                                    }
                                    _1272 = _8931;
                                    _1273 = _8933;
                                    _1274 = _8935;
                                    _1275 = _8937;
                                    _1276 = _8939;
                                    _1277 = _8941;
                                    _1278 = _8943;
                                    _1279 = _8945;
                                    _1280 = _8947;
                                    _1281 = _8949;
                                    _1282 = _8951;
                                    _1283 = _8953;
                                    _1284 = _8955;
                                    _1285 = _8957;
                                    _1286 = _8959;
                                    _1287 = _8961;
                                    _1288 = _8963;
                                    _1289 = _8965;
                                    _1290 = _8967;
                                    _1291 = _8969;
                                    _1292 = _8971;
                                    _7906 = _9002;
                                }
                                else
                                {
                                    _1272 = _1151;
                                    _1273 = _1152;
                                    _1274 = _1153;
                                    _1275 = _1095;
                                    _1276 = _1097;
                                    _1277 = _1099;
                                    _1278 = _1149;
                                    _1279 = 0u;
                                    _1280 = _1103;
                                    _1281 = _1105;
                                    _1282 = _1150;
                                    _1283 = _1160;
                                    _1284 = 0u;
                                    _1285 = _1048;
                                    _1286 = _1050;
                                    _1287 = _700;
                                    _1288 = _407;
                                    _1289 = _1143;
                                    _1290 = _1144;
                                    _1291 = _1145;
                                    _1292 = _1146;
                                    _7906 = true;
                                }
                                uint _8345;
                                uint _8362;
                                uint _8379;
                                uint _8396;
                                uint _8413;
                                uint _8430;
                                uint _8447;
                                uint _8464;
                                uint _8481;
                                uint _8498;
                                uint _8515;
                                uint _8532;
                                uint _8549;
                                uint _8566;
                                uint _8583;
                                uint _8600;
                                uint _8617;
                                uint _8634;
                                uint _8651;
                                uint _8668;
                                uint _8685;
                                uint _8702;
                                uint _8719;
                                bool _8976;
                                if (_7906)
                                {
                                    float _1295 = asfloat(_1282);
                                    bool _1298 = 0u != _1278;
                                    uint _1299 = uint(asfloat(_1275) <= _1295);
                                    uint _1300 = _1298 ? ((4u > _1283) ? 1u : 2u) : 0u;
                                    // The count of site 5 or 8 past 0xfffe counts as a hit (0x8ef0, 0x8f00), and the
                                    // ray then takes the nearest back face for its result (0x8f68).
                                    bool _1301 = (65534u < site58_count) || (0u != _1300);
                                    uint _1391;
                                    uint _1392;
                                    uint _1393;
                                    uint _1394;
                                    uint _1395;
                                    uint _1396;
                                    uint _1397;
                                    uint _1398;
                                    uint _1399;
                                    uint _1400;
                                    uint _1401;
                                    uint _1402;
                                    uint _1403;
                                    uint _1404;
                                    if (!_1301)
                                    {
                                        _1391 = _1276;
                                        _1392 = _1277;
                                        _1393 = _1278;
                                        _1394 = _1300;
                                        _1395 = 0u;
                                        _1396 = _1280;
                                        _1397 = _1278;
                                        _1398 = _1281;
                                        _1399 = 0u;
                                        _1400 = _1283;
                                        _1401 = _1285;
                                        _1402 = _1286;
                                        _1403 = _1287;
                                        _1404 = _1288;
                                    }
                                    else
                                    {
                                        uint64_t _1308 = (uint64_t(_1285) | (uint64_t(_1286) << 32ull)) << 8ull;
                                        uint _1315 = uint(uint64_t(_1278 >> 3u) << 6ull);
                                        float _1316 = asfloat(_1280);
                                        float _1317 = 9.9999997473787516355514526367188e-05f + _1316;
                                        uint _1320 = _1315 + uint(_1308);
                                        bool _1321 = (65534u < site58_count) || (_1295 > _1317);
                                        uint _1322 = 52u | _1320;
                                        bool _1325 = !_1298;
                                        bool _1326 = _1298 ? _1325 : true;
                                        uint _1331;
                                        uint _1332;
                                        if (_1326)
                                        {
                                            _1331 = 0u;
                                            _1332 = _1288;
                                        }
                                        else
                                        {
                                            _1331 = _1291 >> 8u;
                                            _1332 = 48u | _1315;
                                        }
                                        uint _1333 = _1331 + (16777215u & _1289);
                                        uint _1339;
                                        uint _1340;
                                        if (_1298 ? (_1321 || _1325) : true)
                                        {
                                            _1339 = _1321 ? 1023u : 0u;
                                            _1340 = _1332;
                                        }
                                        else
                                        {
                                            _1339 = _1291 >> 8u;
                                            _1340 = 48u | _1315;
                                        }
                                        uint _1342 = _1282 | _1280;
                                        uint _1351 = _1321 ? 0u : _1276;
                                        float _1353 = asfloat(_1284);
                                        float _1354 = asfloat(_1321 ? asuint(((_1342 & 2147483647u) == 0u) ? asfloat(_1342) : min(_1295, _1316)) : _1320) + _1353;
                                        uint _1356 = _1321 ? asuint(_1354) : _1278;
                                        uint _8916;
                                        uint _8918;
                                        uint _8919;
                                        uint _8920;
                                        uint _8921;
                                        uint _8922;
                                        uint _8923;
                                        uint _8924;
                                        uint _8925;
                                        uint _8926;
                                        uint _8927;
                                        uint _8928;
                                        uint _8929;
                                        if (_1321)
                                        {
                                            _8916 = _1351;
                                            _8918 = _1356;
                                            _8919 = _1339;
                                            _8920 = _1321 ? 4294967295u : (255u & uint(_1308 >> 32ull));
                                            _8921 = _1321 ? 4294967295u : _1280;
                                            _8922 = _1274;
                                            _8923 = _1321 ? 0u : _1320;
                                            _8924 = _1273;
                                            _8925 = _1333;
                                            _8926 = _1285;
                                            _8927 = _1286;
                                            _8928 = _1322;
                                            _8929 = _1340;
                                        }
                                        else
                                        {
                                            uint _1372;
                                            uint _1373;
                                            uint _1374;
                                            uint _1375;
                                            if (_1326)
                                            {
                                                _1372 = 4294967295u;
                                                _1373 = _1285;
                                                _1374 = _1286;
                                                _1375 = _1322;
                                            }
                                            else
                                            {
                                                uint _1359 = 7u & _1356;
                                                uint64_t _1365 = uint64_t(_1356 >> 3u) << 6ull;
                                                _1372 = _1292;
                                                _1373 = uint(_1365);
                                                _1374 = uint(_1365 >> 32ull);
                                                _1375 = (_1298 && (_1298 && (2u > _1359))) ? ((_1359 << 2u) + 52u) : 52u;
                                            }
                                            float _1378 = _1295 + _1353;
                                            _8916 = (asfloat(_1277) <= _1295) ? _1351 : 0u;
                                            _8918 = asuint(_1378);
                                            _8919 = _1339;
                                            _8920 = _1372;
                                            _8921 = 65535u & _1290;
                                            _8922 = _1274;
                                            _8923 = uint(254u == _1272);
                                            _8924 = _1273;
                                            _8925 = _1333;
                                            _8926 = _1373;
                                            _8927 = _1374;
                                            _8928 = _1375;
                                            _8929 = _1340;
                                        }
                                        _1391 = _8916;
                                        _1392 = 0u;
                                        _1393 = _8918;
                                        _1394 = _8919;
                                        _1395 = _8920;
                                        _1396 = _8921;
                                        _1397 = _8922;
                                        _1398 = _8923;
                                        _1399 = _8924;
                                        _1400 = _8925;
                                        _1401 = _8926;
                                        _1402 = _8927;
                                        _1403 = _8928;
                                        _1404 = _8929;
                                    }
                                    uint _8344;
                                    uint _8361;
                                    uint _8378;
                                    uint _8395;
                                    uint _8412;
                                    uint _8429;
                                    uint _8446;
                                    uint _8463;
                                    uint _8480;
                                    uint _8497;
                                    uint _8514;
                                    uint _8531;
                                    uint _8548;
                                    uint _8565;
                                    uint _8582;
                                    uint _8599;
                                    uint _8616;
                                    uint _8633;
                                    uint _8650;
                                    uint _8667;
                                    uint _8684;
                                    uint _8701;
                                    uint _8718;
                                    if (_1301)
                                    {
                                        _8344 = _1161;
                                        _8361 = _1272;
                                        _8378 = _1273;
                                        _8395 = _1274;
                                        _8412 = _1299;
                                        _8429 = _1391;
                                        _8446 = _1157;
                                        _8463 = _1392;
                                        _8480 = _1393;
                                        _8497 = _1394;
                                        _8514 = _1279;
                                        _8531 = _1395;
                                        _8548 = _1396;
                                        _8565 = _1397;
                                        _8582 = _1398;
                                        _8599 = _1399;
                                        _8616 = _1282;
                                        _8633 = _1400;
                                        _8650 = _1284;
                                        _8667 = _1401;
                                        _8684 = _1402;
                                        _8701 = _1403;
                                        _8718 = _1404;
                                    }
                                    else
                                    {
                                        float _1405 = asfloat(_1396);
                                        bool _1406 = 10000.0f > _1405;
                                        float _1409 = asfloat(_1284) + _1405;
                                        _8344 = _1161;
                                        _8361 = _1272;
                                        _8378 = _1273;
                                        _8395 = _1274;
                                        _8412 = _1299;
                                        _8429 = 0u;
                                        _8446 = _1157;
                                        _8463 = (10000.0f <= _1405) ? 4294967295u : 0u;
                                        _8480 = _1406 ? asuint(_1409) : 3212836864u;
                                        _8497 = _1406 ? 1023u : 4294967295u;
                                        _8514 = 0u;
                                        _8531 = 4294967295u;
                                        _8548 = 4294967295u;
                                        _8565 = 0u;
                                        _8582 = 0u;
                                        _8599 = 0u;
                                        _8616 = _1282;
                                        _8633 = 4294967295u;
                                        _8650 = _1284;
                                        _8667 = _1401;
                                        _8684 = _1402;
                                        _8701 = _1403;
                                        _8718 = _1404;
                                    }
                                    _8345 = _8344;
                                    _8362 = _8361;
                                    _8379 = _8378;
                                    _8396 = _8395;
                                    _8413 = _8412;
                                    _8430 = _8429;
                                    _8447 = _8446;
                                    _8464 = _8463;
                                    _8481 = _8480;
                                    _8498 = _8497;
                                    _8515 = _8514;
                                    _8532 = _8531;
                                    _8549 = _8548;
                                    _8566 = _8565;
                                    _8583 = _8582;
                                    _8600 = _8599;
                                    _8617 = _8616;
                                    _8634 = _8633;
                                    _8651 = _8650;
                                    _8668 = _8667;
                                    _8685 = _8684;
                                    _8702 = _8701;
                                    _8719 = _8718;
                                    _8976 = true;
                                }
                                else
                                {
                                    _8345 = _491;
                                    _8362 = _491;
                                    _8379 = _491;
                                    _8396 = _491;
                                    _8413 = _491;
                                    _8430 = _491;
                                    _8447 = _491;
                                    _8464 = _491;
                                    _8481 = _491;
                                    _8498 = _491;
                                    _8515 = _491;
                                    _8532 = _491;
                                    _8549 = _491;
                                    _8566 = _491;
                                    _8583 = _491;
                                    _8600 = _491;
                                    _8617 = _491;
                                    _8634 = _491;
                                    _8651 = _491;
                                    _8668 = _491;
                                    _8685 = _491;
                                    _8702 = _491;
                                    _8719 = _491;
                                    _8976 = false;
                                }
                                _8346 = _8345;
                                _8363 = _8362;
                                _8380 = _8379;
                                _8397 = _8396;
                                _8414 = _8413;
                                _8431 = _8430;
                                _8448 = _8447;
                                _8465 = _8464;
                                _8482 = _8481;
                                _8499 = _8498;
                                _8516 = _8515;
                                _8533 = _8532;
                                _8550 = _8549;
                                _8567 = _8566;
                                _8584 = _8583;
                                _8601 = _8600;
                                _8618 = _8617;
                                _8635 = _8634;
                                _8652 = _8651;
                                _8669 = _8668;
                                _8686 = _8685;
                                _8703 = _8702;
                                _8720 = _8719;
                                _8977 = _8976;
                            }
                            _8347 = _8346;
                            _8364 = _8363;
                            _8381 = _8380;
                            _8398 = _8397;
                            _8415 = _8414;
                            _8432 = _8431;
                            _8449 = _8448;
                            _8466 = _8465;
                            _8483 = _8482;
                            _8500 = _8499;
                            _8517 = _8516;
                            _8534 = _8533;
                            _8551 = _8550;
                            _8568 = _8567;
                            _8585 = _8584;
                            _8602 = _8601;
                            _8619 = _8618;
                            _8636 = _8635;
                            _8653 = _8652;
                            _8670 = _8669;
                            _8687 = _8686;
                            _8704 = _8703;
                            _8721 = _8720;
                            _8978 = _8977;
                        }
                        _8348 = _8347;
                        _8365 = _8364;
                        _8382 = _8381;
                        _8399 = _8398;
                        _8416 = _8415;
                        _8433 = _8432;
                        _8450 = _8449;
                        _8467 = _8466;
                        _8484 = _8483;
                        _8501 = _8500;
                        _8518 = _8517;
                        _8535 = _8534;
                        _8552 = _8551;
                        _8569 = _8568;
                        _8586 = _8585;
                        _8603 = _8602;
                        _8620 = _8619;
                        _8637 = _8636;
                        _8654 = _8653;
                        _8671 = _8670;
                        _8688 = _8687;
                        _8705 = _8704;
                        _8722 = _8721;
                        _8979 = _8978;
                    }
                    _8349 = _8348;
                    _8366 = _8365;
                    _8383 = _8382;
                    _8400 = _8399;
                    _8417 = _8416;
                    _8434 = _8433;
                    _8451 = _8450;
                    _8468 = _8467;
                    _8485 = _8484;
                    _8502 = _8501;
                    _8519 = _8518;
                    _8536 = _8535;
                    _8553 = _8552;
                    _8570 = _8569;
                    _8587 = _8586;
                    _8604 = _8603;
                    _8621 = _8620;
                    _8638 = _8637;
                    _8655 = _8654;
                    _8672 = _8671;
                    _8689 = _8688;
                    _8706 = _8705;
                    _8723 = _8722;
                    _8980 = _8979;
                    _9000 = false;
                }
                _8350 = _8349;
                _8367 = _8366;
                _8384 = _8383;
                _8401 = _8400;
                _8418 = _8417;
                _8435 = _8434;
                _8452 = _8451;
                _8469 = _8468;
                _8486 = _8485;
                _8503 = _8502;
                _8520 = _8519;
                _8537 = _8536;
                _8554 = _8553;
                _8571 = _8570;
                _8588 = _8587;
                _8605 = _8604;
                _8622 = _8621;
                _8639 = _8638;
                _8656 = _8655;
                _8673 = _8672;
                _8690 = _8689;
                _8707 = _8706;
                _8724 = _8723;
                _8981 = _8980;
                _7902 = _9000;
            }
            uint _8351;
            uint _8368;
            uint _8385;
            uint _8402;
            uint _8419;
            uint _8436;
            uint _8453;
            uint _8470;
            uint _8487;
            uint _8504;
            uint _8521;
            uint _8538;
            uint _8555;
            uint _8572;
            uint _8589;
            uint _8606;
            uint _8623;
            uint _8640;
            uint _8657;
            uint _8674;
            uint _8691;
            uint _8708;
            uint _8725;
            bool _8982;
            if (_7902)
            {
                _8351 = 31u;
                _8368 = 0u;
                _8385 = 0u;
                _8402 = 0u;
                _8419 = 0u;
                _8436 = 0u;
                _8453 = 0u;
                _8470 = 4294967295u;
                _8487 = 3212836864u;
                _8504 = 4294967295u;
                _8521 = 0u;
                _8538 = 4294967295u;
                _8555 = 4294967295u;
                _8572 = 0u;
                _8589 = 0u;
                _8606 = 0u;
                _8623 = 0u;
                _8640 = 4294967295u;
                _8657 = 0u;
                _8674 = 0u;
                _8691 = 0u;
                _8708 = 0u;
                _8725 = 0u;
                _8982 = true;
            }
            else
            {
                _8351 = _8350;
                _8368 = _8367;
                _8385 = _8384;
                _8402 = _8401;
                _8419 = _8418;
                _8436 = _8435;
                _8453 = _8452;
                _8470 = _8469;
                _8487 = _8486;
                _8504 = _8503;
                _8521 = _8520;
                _8538 = _8537;
                _8555 = _8554;
                _8572 = _8571;
                _8589 = _8588;
                _8606 = _8605;
                _8623 = _8622;
                _8640 = _8639;
                _8657 = _8656;
                _8674 = _8673;
                _8691 = _8690;
                _8708 = _8707;
                _8725 = _8724;
                _8982 = _8981;
            }
            _8356 = _8351;
            _8373 = _8368;
            _8390 = _8385;
            _8407 = _8402;
            _8424 = _8419;
            _8441 = _8436;
            _8458 = _8453;
            _8475 = _8470;
            _8492 = _8487;
            _8509 = _8504;
            _8526 = _8521;
            _8543 = _8538;
            _8560 = _8555;
            _8577 = _8572;
            _8594 = _8589;
            _8611 = _8606;
            _8628 = _8623;
            _8645 = _8640;
            _8662 = _8657;
            _8679 = _8674;
            _8696 = _8691;
            _8713 = _8708;
            _8730 = _8725;
            _8987 = _8982;
        }
        _2693 = _8356;
        _2694 = _8373;
        _2695 = _8390;
        _2696 = _8407;
        _2697 = _8424;
        _2698 = _8441;
        _2699 = _8458;
        _2700 = _8475;
        _2701 = _8492;
        _2702 = _8509;
        _2703 = _8526;
        _2704 = _8543;
        _2705 = _8560;
        _2706 = _8577;
        _2707 = _8594;
        _2708 = _8611;
        _2709 = _8628;
        _2710 = _8645;
        _2711 = _8662;
        _2712 = _8679;
        _2713 = _8696;
        _2714 = _8713;
        _2715 = _8730;
        _7888 = _8987;
    }
    if (_7888)
    {
        bool _2716 = 4294967295u == _2700;
        uint _4087;
        uint _4088;
        uint _4089;
        uint _4090;
        uint _4091;
        uint _4092;
        uint _4093;
        uint _4094;
        uint _4095;
        uint _4096;
        uint _4097;
        uint _4098;
        uint _4099;
        uint _4100;
        uint _4101;
        uint _4102;
        uint _4103;
        uint _4104;
        bool _7910;
        if (_2716)
        {
            float _2717 = asfloat(_929);
            float _2718 = 0.89999997615814208984375f * _2717;
            float _2721 = (_2717 == 0.0f) ? 0.0f : _2718;
            float _2724 = mad(_2721, _699, _406);
            uint _2725 = asuint(_2724);
            float _2726 = mad(_2721, _689, _408);
            uint _2727 = asuint(_2726);
            float _2728 = mad(_2721, _656, _410);
            uint _2729 = asuint(_2728);
            uint _2730 = (_629 >= 0.0f) ? asuint(_629) : 1176256512u;
            float _2731 = _2724 * _2724;
            uint _2735 = (_2727 >> 23u) & 255u;
            bool _2739 = _2735 == 255u;
            bool _2740 = (_2727 & 8388607u) == 0u;
            uint _2745 = _2739 ? 9u : ((_2735 == 0u) ? (_2740 ? 6u : 7u) : 8u);
            uint _2752 = ((!_2740) && _2739) ? uint((_2727 & 4194304u) != 0u) : (((_2727 >> 31u) != 0u) ? (11u - _2745) : _2745);
            bool _2755 = ((3u >> _2752) & 1u) != 0u;
            uint _2757 = (_2725 >> 23u) & 255u;
            bool _2761 = _2757 == 255u;
            bool _2762 = (_2725 & 8388607u) == 0u;
            uint _2767 = _2761 ? 9u : ((_2757 == 0u) ? (_2762 ? 6u : 7u) : 8u);
            uint _2774 = ((!_2762) && _2761) ? uint((_2725 & 4194304u) != 0u) : (((_2725 >> 31u) != 0u) ? (11u - _2767) : _2767);
            bool _2777 = ((3u >> _2774) & 1u) != 0u;
            uint _2779 = (_2729 >> 23u) & 255u;
            bool _2783 = _2779 == 255u;
            bool _2784 = (_2729 & 8388607u) == 0u;
            uint _2789 = _2783 ? 9u : ((_2779 == 0u) ? (_2784 ? 6u : 7u) : 8u);
            uint _2796 = ((!_2784) && _2783) ? uint((_2729 & 4194304u) != 0u) : (((_2729 >> 31u) != 0u) ? (11u - _2789) : _2789);
            bool _2799 = ((3u >> _2796) & 1u) != 0u;
            float _2801 = mad(_2728, _2728, mad(_2726, _2726, (_2724 == 0.0f) ? 0.0f : _2731));
            uint _2802 = asuint(_2801);
            float _2803 = sqrt(_2801);
            bool _2806 = _2803 > abs(_855);
            uint _3237;
            uint _3238;
            uint _3239;
            uint _3240;
            uint _3241;
            uint _3242;
            uint _3243;
            uint _3244;
            uint _3245;
            uint _3246;
            uint _3247;
            uint _3248;
            uint _3249;
            uint _3250;
            uint _3251;
            uint _3252;
            uint _3253;
            uint _3254;
            uint _3255;
            uint _3256;
            uint _3257;
            uint _3258;
            bool _7912;
            if (_2806)
            {
                uint _8222;
                uint _8227;
                uint _8232;
                uint _8237;
                uint _8242;
                uint _8247;
                uint _8252;
                uint _8257;
                uint _8262;
                uint _8267;
                uint _8272;
                uint _8277;
                uint _8282;
                uint _8287;
                uint _8292;
                uint _8297;
                uint _8302;
                uint _8307;
                uint _8312;
                uint _8317;
                uint _8322;
                uint _8327;
                bool _9009;
                if (_2755 || (_2777 || _2799))
                {
                    _8222 = _2694;
                    _8227 = _2695;
                    _8232 = _2696;
                    _8237 = _2730;
                    _8242 = _2729;
                    _8247 = 3212836864u;
                    _8252 = 4294967295u;
                    _8257 = 0u;
                    _8262 = 4294967295u;
                    _8267 = 4294967295u;
                    _8272 = 0u;
                    _8277 = 0u;
                    _8282 = 0u;
                    _8287 = _2727;
                    _8292 = _2725;
                    _8297 = 4294967295u;
                    _8302 = 0u;
                    _8307 = 4294967295u;
                    _8312 = 31u;
                    _8317 = 0u;
                    _8322 = _2802;
                    _8327 = 0u;
                    _9009 = true;
                }
                else
                {
                    uint _8221;
                    uint _8226;
                    uint _8231;
                    uint _8236;
                    uint _8241;
                    uint _8246;
                    uint _8251;
                    uint _8256;
                    uint _8261;
                    uint _8266;
                    uint _8271;
                    uint _8276;
                    uint _8281;
                    uint _8286;
                    uint _8291;
                    uint _8296;
                    uint _8301;
                    uint _8306;
                    uint _8311;
                    uint _8316;
                    uint _8321;
                    uint _8326;
                    bool _9008;
                    if ((((516u >> _2774) & 1u) != 0u) || ((((516u >> _2752) & 1u) != 0u) || (((516u >> _2796) & 1u) != 0u)))
                    {
                        _8221 = _2694;
                        _8226 = _2695;
                        _8231 = _2696;
                        _8236 = _2730;
                        _8241 = _2729;
                        _8246 = 3212836864u;
                        _8251 = 4294967295u;
                        _8256 = 0u;
                        _8261 = 4294967295u;
                        _8266 = 4294967295u;
                        _8271 = 0u;
                        _8276 = 0u;
                        _8281 = 0u;
                        _8286 = _2727;
                        _8291 = _2725;
                        _8296 = 4294967295u;
                        _8301 = 0u;
                        _8306 = 4294967295u;
                        _8311 = 31u;
                        _8316 = 0u;
                        _8321 = _2802;
                        _8326 = 0u;
                        _9008 = true;
                    }
                    else
                    {
                        uint _2821 = (_700 >> 23u) & 255u;
                        bool _2825 = _2821 == 255u;
                        bool _2826 = (_700 & 8388607u) == 0u;
                        uint _2831 = _2825 ? 9u : ((_2821 == 0u) ? (_2826 ? 6u : 7u) : 8u);
                        uint _2838 = ((!_2826) && _2825) ? uint((_700 & 4194304u) != 0u) : (((_700 >> 31u) != 0u) ? (11u - _2831) : _2831);
                        uint _2843 = (_690 >> 23u) & 255u;
                        bool _2847 = _2843 == 255u;
                        bool _2848 = (_690 & 8388607u) == 0u;
                        uint _2853 = _2847 ? 9u : ((_2843 == 0u) ? (_2848 ? 6u : 7u) : 8u);
                        uint _2860 = ((!_2848) && _2847) ? uint((_690 & 4194304u) != 0u) : (((_690 >> 31u) != 0u) ? (11u - _2853) : _2853);
                        uint _2865 = (_657 >> 23u) & 255u;
                        bool _2869 = _2865 == 255u;
                        bool _2870 = (_657 & 8388607u) == 0u;
                        uint _2875 = _2869 ? 9u : ((_2865 == 0u) ? (_2870 ? 6u : 7u) : 8u);
                        uint _2882 = ((!_2870) && _2869) ? uint((_657 & 4194304u) != 0u) : (((_657 >> 31u) != 0u) ? (11u - _2875) : _2875);
                        uint _8220;
                        uint _8225;
                        uint _8230;
                        uint _8235;
                        uint _8240;
                        uint _8245;
                        uint _8250;
                        uint _8255;
                        uint _8260;
                        uint _8265;
                        uint _8270;
                        uint _8275;
                        uint _8280;
                        uint _8285;
                        uint _8290;
                        uint _8295;
                        uint _8300;
                        uint _8305;
                        uint _8310;
                        uint _8315;
                        uint _8320;
                        uint _8325;
                        bool _9007;
                        if ((((3u >> _2838) & 1u) != 0u) || ((((3u >> _2860) & 1u) != 0u) || (((3u >> _2882) & 1u) != 0u)))
                        {
                            _8220 = _2694;
                            _8225 = _2695;
                            _8230 = _2696;
                            _8235 = _2730;
                            _8240 = _2729;
                            _8245 = 3212836864u;
                            _8250 = 4294967295u;
                            _8255 = 0u;
                            _8260 = 4294967295u;
                            _8265 = 4294967295u;
                            _8270 = 0u;
                            _8275 = 0u;
                            _8280 = 0u;
                            _8285 = _2727;
                            _8290 = _2725;
                            _8295 = 4294967295u;
                            _8300 = 0u;
                            _8305 = 4294967295u;
                            _8310 = 31u;
                            _8315 = 0u;
                            _8320 = _2802;
                            _8325 = 0u;
                            _9007 = true;
                        }
                        else
                        {
                            uint _8219;
                            uint _8224;
                            uint _8229;
                            uint _8234;
                            uint _8239;
                            uint _8244;
                            uint _8249;
                            uint _8254;
                            uint _8259;
                            uint _8264;
                            uint _8269;
                            uint _8274;
                            uint _8279;
                            uint _8284;
                            uint _8289;
                            uint _8294;
                            uint _8299;
                            uint _8304;
                            uint _8309;
                            uint _8314;
                            uint _8319;
                            uint _8324;
                            bool _9006;
                            if ((((516u >> _2838) & 1u) != 0u) || ((((516u >> _2860) & 1u) != 0u) || (((516u >> _2882) & 1u) != 0u)))
                            {
                                _8219 = _2694;
                                _8224 = _2695;
                                _8229 = _2696;
                                _8234 = _2730;
                                _8239 = _2729;
                                _8244 = 3212836864u;
                                _8249 = 4294967295u;
                                _8254 = 0u;
                                _8259 = 4294967295u;
                                _8264 = 4294967295u;
                                _8269 = 0u;
                                _8274 = 0u;
                                _8279 = 0u;
                                _8284 = _2727;
                                _8289 = _2725;
                                _8294 = 4294967295u;
                                _8299 = 0u;
                                _8304 = 4294967295u;
                                _8309 = 31u;
                                _8314 = 0u;
                                _8319 = _2802;
                                _8324 = 0u;
                                _9006 = true;
                            }
                            else
                            {
                                _67[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                                float _2911 = asfloat(_2730);
                                bool _2943 = ((((((0.0f <= _2911) && (!(isnan(_2726) || isnan(_2726)))) && (!(isnan(_2724) || isnan(_2724)))) && (!(isnan(_2728) || isnan(_2728)))) && (!(isnan(_689) || isnan(_689)))) && (!(isnan(_699) || isnan(_699)))) && (!(isnan(_656) || isnan(_656)));
                                if (_2943)
                                {
                                    RayDesc _20ident = {float3(_2726, _2724, _2728), 0.0f, float3(_689, _699, _656), _2911};
                                    // Site 3 (console entry 0x2a68): structure view 1, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                    _2912.TraceRayInline(_49, 2u, 88u, _20ident);
                                }
                                uint _2948;
                                uint _2950;
                                uint _2951;
                                uint _2953;
                                _2948 = 1176256512u;
                                _2950 = 0u;
                                _2951 = 1176256512u;
                                _2953 = 31u;
                                uint _2949;
                                uint _2952;
                                uint _2954;
                                uint site3_count = 0u;
                                uint site3_cap = 0u;
                                for (;;)
                                {
                                    bool _2956;
                                    if (_2943)
                                    {
                                        bool _2955 = _2912.Proceed();
                                        _2956 = _2955;
                                    }
                                    else
                                    {
                                        _2956 = false;
                                    }
                                    if (!(0u != uint(_2956)))
                                    {
                                        break;
                                    }
                                    // The title's stop (console 0x2c24-0x2c2c): the count past 0xfffe ends the walk
                                    // with the cap flag all ones.
                                    site3_count = site3_count + 1u;
                                    if (site3_count > 65534u)
                                    {
                                        _2912.Abort();
                                        site3_cap = 4294967295u;
                                        break;
                                    }
                                    float _3100 = _2912.CandidateTriangleRayT();
                                    bool _3101 = _2912.CandidateTriangleFrontFace();
                                    uint _3102 = asuint(_3100);
                                    uint _3104 = _2912.CandidateInstanceID();
                                    uint _3105 = _2912.CandidateInstanceContributionToHitGroupIndex();
                                    uint _3106 = _2912.CandidateGeometryIndex();
                                    uint _3110 = ((_3106 << 8u) >> 8u) + (16777215u & _3105);
                                    uint _3111 = _3110 * 116u;
                                    uint _3125 = _3111 + shift_4_416;
                                    uint _3135 = asuint(asfloat(raw_4_416.Load<uint>((min(_3125, 2147483584u) >> 2u) * 4 + 0)));
                                    uint _3136 = 4096u & _3135;
                                    uint _3215;
                                    if (0u == _3136)
                                    {
                                        uint _3138 = 2048u & _3135;
                                        bool _3139 = 0u == _3138;
                                        uint _3209;
                                        uint _3210;
                                        uint _3211;
                                        uint _3212;
                                        if (_3139)
                                        {
                                            uint _3140 = 245760u & _3135;
                                            bool _3141 = 0u == _3140;
                                            uint _3201;
                                            uint _3202;
                                            uint _3203;
                                            uint _3204;
                                            if (_3141)
                                            {
                                                uint _3142 = _3111 + 4u;
                                                uint _3156 = _3142 + shift_4_416;
                                                bool _3170 = 254u == (_3101 ? 254u : 255u);
                                                bool _3173 = 1u == (1u & (_3135 >> 9u));
                                                bool _3174 = 1u == (1u & (_3135 >> 8u));
                                                uint _3180 = (_3170 || (_3174 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_3156, 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _3135))))) ? 1176256512u : _3102;
                                                uint _3186 = _2948 | _3180;
                                                uint _3195;
                                                uint _3196;
                                                if (_3173 ? (!(_3100 < asfloat(_2951))) : true)
                                                {
                                                    _3195 = _2951;
                                                    _3196 = _2953;
                                                }
                                                else
                                                {
                                                    _3195 = _3102;
                                                    _3196 = 1023u & _3104;
                                                }
                                                _3201 = _3195;
                                                _3202 = asuint(((_3186 & 2147483647u) == 0u) ? asfloat(_3186) : min(asfloat(_2948), asfloat(_3180)));
                                                _3203 = (_3170 ? (!_3173) : (_3173 ? false : _3174)) ? 4294967295u : 0u;
                                                _3204 = _3196;
                                            }
                                            else
                                            {
                                                _3201 = _3135;
                                                _3202 = _3110;
                                                _3203 = _3140;
                                                _3204 = _3136;
                                            }
                                            uint _8328;
                                            uint _8329;
                                            uint _8330;
                                            uint _8331;
                                            if (_3141)
                                            {
                                                _8328 = _3202;
                                                _8329 = _3201;
                                                _8330 = _3204;
                                                _8331 = _3203;
                                            }
                                            else
                                            {
                                                _8328 = _2948;
                                                _8329 = _2951;
                                                _8330 = _2953;
                                                _8331 = 0u;
                                            }
                                            _3209 = _8328;
                                            _3210 = _8329;
                                            _3211 = _8330;
                                            _3212 = _8331;
                                        }
                                        else
                                        {
                                            _3209 = _2948;
                                            _3210 = _2951;
                                            _3211 = _2953;
                                            _3212 = _3138;
                                        }
                                        _2949 = _3209;
                                        _2952 = _3210;
                                        _2954 = _3211;
                                        _3215 = (!_3139) ? 0u : _3212;
                                    }
                                    else
                                    {
                                        _2949 = _2948;
                                        _2952 = _2951;
                                        _2954 = _2953;
                                        _3215 = 0u;
                                    }
                                    if (_3215 == 4294967295u)
                                    {
                                        _2912.CommitNonOpaqueTriangleHit();
                                    }
                                    _2948 = _2949;
                                    _2950 = 1u;
                                    _2951 = _2952;
                                    _2953 = _2954;
                                }
                                uint _8218;
                                uint _8223;
                                uint _8228;
                                uint _8233;
                                uint _8238;
                                uint _8243;
                                uint _8248;
                                uint _8253;
                                uint _8258;
                                uint _8263;
                                uint _8268;
                                uint _8273;
                                uint _8278;
                                uint _8283;
                                uint _8288;
                                uint _8293;
                                uint _8298;
                                uint _8303;
                                uint _8308;
                                uint _8313;
                                uint _8318;
                                uint _8323;
                                bool _9005;
                                {
                                    bool _2972;
                                    float _2973;
                                    bool _2974;
                                    float _2975;
                                    float _2976;
                                    uint _2977;
                                    uint _2978;
                                    uint _2979;
                                    uint _2980;
                                    if (_2943)
                                    {
                                        uint _2959 = _2912.CommittedStatus();
                                        float _2961 = _2912.CommittedRayT();
                                        bool _2962 = false;
                                        float2 _2963 = 0.0f.xx;
                                        float2 _2965 = 0.0f.xx;
                                        uint _2967 = 0u;
                                        uint _2968 = 0u;
                                        uint _2969 = 0u;
                                        uint _2971 = 0u;
                                        // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                        [branch] if (_2959 == 1u)
                                        {
                                            _2962 = _2912.CommittedTriangleFrontFace();
                                            _2963 = _2912.CommittedTriangleBarycentrics();
                                            _2965 = _2912.CommittedTriangleBarycentrics();
                                            _2967 = _2912.CommittedInstanceContributionToHitGroupIndex();
                                            _2968 = _2912.CommittedInstanceIndex();
                                            _2969 = _2912.CommittedGeometryIndex();
                                            _2971 = _2912.CommittedPrimitiveIndex();
                                        }
                                        _2972 = _2959 == 1u;
                                        _2973 = _2961;
                                        _2974 = _2962;
                                        _2975 = _2963.x;
                                        _2976 = _2965.y;
                                        _2977 = _2967;
                                        _2978 = _2968;
                                        _2979 = _2969 << 8u;
                                        _2980 = _2971;
                                    }
                                    else
                                    {
                                        _2972 = false;
                                        _2973 = 0.0f;
                                        _2974 = false;
                                        _2975 = 0.0f;
                                        _2976 = 0.0f;
                                        _2977 = 0u;
                                        _2978 = 0u;
                                        _2979 = 0u;
                                        _2980 = 0u;
                                    }
                                    uint _2986 = _2972 ? _2979 : 0u;
                                    uint _2989 = uint(_2972);
                                    uint _2990 = _2972 ? asuint(_2973) : _2730;
                                    uint _2991 = _2972 ? (_2974 ? 254u : 255u) : _2694;
                                    float _2996 = asfloat(_2990);
                                    bool _3001 = 0u != _2989;
                                    uint _3002 = _3001 ? ((4u > (4u & _2989)) ? 1u : 2u) : 0u;
                                    // The walk's cap flag counts as a hit (0x3450, 0x3478), and the ray then takes the
                                    // nearest back face for its result (0x34a4, 0x34d0).
                                    bool _3003 = (4294967295u == site3_cap) || (0u != _3002);
                                    uint _3072;
                                    uint _3073;
                                    uint _3074;
                                    uint _3075;
                                    uint _3076;
                                    uint _3077;
                                    uint _3078;
                                    uint _3079;
                                    uint _3080;
                                    uint _3081;
                                    uint _3082;
                                    uint _3083;
                                    if (!_3003)
                                    {
                                        _3072 = _2990;
                                        _3073 = _3002;
                                        _3074 = _2989;
                                        _3075 = _2948;
                                        _3076 = _2950;
                                        _3077 = _2951;
                                        _3078 = _2950;
                                        _3079 = _2727;
                                        _3080 = _2725;
                                        _3081 = _2953;
                                        _3082 = _2727;
                                        _3083 = _657;
                                    }
                                    else
                                    {
                                        float _3006 = asfloat(_2948);
                                        float _3007 = 9.9999997473787516355514526367188e-05f + _3006;
                                        uint64_t _3009 = uint64_t(_2989 >> 3u) << 6ull;
                                        uint _3010 = uint(_3009);
                                        uint _3012 = uint(_3009 >> 32ull);
                                        uint _3013 = _3010 + (_148 & 4294967040u);
                                        bool _3018 = (4294967295u == site3_cap) || (_2996 > _3007);
                                        bool _3021 = _3001 ? (!_3001) : true;
                                        uint _3028;
                                        uint _3029;
                                        uint _3030;
                                        if (_3021)
                                        {
                                            _3028 = _2727;
                                            _3029 = _2725;
                                            _3030 = 0u;
                                        }
                                        else
                                        {
                                            _3028 = _3012 + uint(_3001 && (_3001 && (_3010 < 0u)));
                                            _3029 = _3010;
                                            _3030 = _2986 >> 8u;
                                        }
                                        uint _3031 = _3030 + (16777215u & (_2972 ? _2977 : 0u));
                                        uint _3041;
                                        uint _3042;
                                        uint _3043;
                                        if (_3001 ? _3018 : true)
                                        {
                                            _3041 = _3018 ? 1023u : 0u;
                                            _3042 = _3028;
                                            _3043 = _657;
                                        }
                                        else
                                        {
                                            _3041 = _2986 >> 8u;
                                            _3042 = _3012 + uint(_3001 && (_3001 && (_3018 ? false : (_3010 < 0u))));
                                            _3043 = _3012;
                                        }
                                        uint _3045 = _2990 | _2948;
                                        uint _3051 = _3018 ? asuint(((_3045 & 2147483647u) == 0u) ? asfloat(_3045) : min(_2996, _3006)) : _2990;
                                        uint _8332;
                                        uint _8333;
                                        uint _8334;
                                        uint _8336;
                                        uint _8337;
                                        uint _8338;
                                        uint _8339;
                                        uint _8340;
                                        uint _8341;
                                        uint _8343;
                                        if (_3018)
                                        {
                                            _8332 = _3051;
                                            _8333 = _3013;
                                            _8334 = _3041;
                                            _8336 = _3018 ? 4294967295u : _3010;
                                            _8337 = _3018 ? 4294967295u : _3012;
                                            _8338 = _3018 ? 0u : (((_149 & 255u) + _3012) + uint(_3013 < _3010));
                                            _8339 = _3042;
                                            _8340 = _3029;
                                            _8341 = _3031;
                                            _8343 = _3043;
                                        }
                                        else
                                        {
                                            uint _3064;
                                            uint _3065;
                                            if (_3021)
                                            {
                                                _3064 = _3013;
                                                _3065 = 4294967295u;
                                            }
                                            else
                                            {
                                                uint _3056 = 7u & _2989;
                                                _3064 = ((_3001 && (_3001 && (2u > _3056))) ? ((_3056 << 2u) + 52u) : 52u) + _3010;
                                                _3065 = _2972 ? _2980 : 0u;
                                            }
                                            _8332 = _3051;
                                            _8333 = _3064;
                                            _8334 = _3041;
                                            _8336 = _3065;
                                            _8337 = 65535u & (_2972 ? _2978 : 0u);
                                            _8338 = uint(254u == _2991);
                                            _8339 = _3042;
                                            _8340 = _3029;
                                            _8341 = _3031;
                                            _8343 = _3043;
                                        }
                                        _3072 = _8332;
                                        _3073 = _8333;
                                        _3074 = _8334;
                                        _3075 = 1u;
                                        _3076 = _8336;
                                        _3077 = _8337;
                                        _3078 = _8338;
                                        _3079 = _8339;
                                        _3080 = _8340;
                                        _3081 = _8341;
                                        _3082 = 0u;
                                        _3083 = _8343;
                                    }
                                    uint _3090;
                                    uint _3091;
                                    uint _3092;
                                    uint _3093;
                                    uint _3094;
                                    uint _3095;
                                    uint _3096;
                                    uint _3097;
                                    uint _3098;
                                    uint _3099;
                                    if (_3003)
                                    {
                                        _3090 = _2972 ? asuint(_2975) : _2695;
                                        _3091 = _2972 ? asuint(_2976) : _2696;
                                        _3092 = _3072;
                                        _3093 = _3074;
                                        _3094 = _3075;
                                        _3095 = _3076;
                                        _3096 = _3077;
                                        _3097 = _3078;
                                        _3098 = _3081;
                                        _3099 = _3082;
                                    }
                                    else
                                    {
                                        float _3084 = asfloat(_3075);
                                        bool _3085 = 10000.0f > _3084;
                                        _3090 = 0u;
                                        _3091 = 0u;
                                        _3092 = _3085 ? _3075 : 3212836864u;
                                        _3093 = _3085 ? 1023u : 4294967295u;
                                        _3094 = 0u;
                                        _3095 = 4294967295u;
                                        _3096 = 4294967295u;
                                        _3097 = 0u;
                                        _3098 = 4294967295u;
                                        _3099 = (10000.0f <= _3084) ? 4294967295u : 0u;
                                    }
                                    _8218 = _2991;
                                    _8223 = _3090;
                                    _8228 = _3091;
                                    _8233 = _3092;
                                    _8238 = _3073;
                                    _8243 = _3092;
                                    _8248 = _3093;
                                    _8253 = _3094;
                                    _8258 = _3095;
                                    _8263 = _3096;
                                    _8268 = _3091;
                                    _8273 = _3097;
                                    _8278 = _3090;
                                    _8283 = _3079;
                                    _8288 = _3080;
                                    _8293 = _3098;
                                    _8298 = 0u;
                                    _8303 = _3099;
                                    _8308 = (asfloat(_2951) <= _2996) ? _2953 : 31u;
                                    _8313 = 0u;
                                    _8318 = _3083;
                                    _8323 = 0u;
                                    _9005 = true;
                                }
                                _8219 = _8218;
                                _8224 = _8223;
                                _8229 = _8228;
                                _8234 = _8233;
                                _8239 = _8238;
                                _8244 = _8243;
                                _8249 = _8248;
                                _8254 = _8253;
                                _8259 = _8258;
                                _8264 = _8263;
                                _8269 = _8268;
                                _8274 = _8273;
                                _8279 = _8278;
                                _8284 = _8283;
                                _8289 = _8288;
                                _8294 = _8293;
                                _8299 = _8298;
                                _8304 = _8303;
                                _8309 = _8308;
                                _8314 = _8313;
                                _8319 = _8318;
                                _8324 = _8323;
                                _9006 = _9005;
                            }
                            _8220 = _8219;
                            _8225 = _8224;
                            _8230 = _8229;
                            _8235 = _8234;
                            _8240 = _8239;
                            _8245 = _8244;
                            _8250 = _8249;
                            _8255 = _8254;
                            _8260 = _8259;
                            _8265 = _8264;
                            _8270 = _8269;
                            _8275 = _8274;
                            _8280 = _8279;
                            _8285 = _8284;
                            _8290 = _8289;
                            _8295 = _8294;
                            _8300 = _8299;
                            _8305 = _8304;
                            _8310 = _8309;
                            _8315 = _8314;
                            _8320 = _8319;
                            _8325 = _8324;
                            _9007 = _9006;
                        }
                        _8221 = _8220;
                        _8226 = _8225;
                        _8231 = _8230;
                        _8236 = _8235;
                        _8241 = _8240;
                        _8246 = _8245;
                        _8251 = _8250;
                        _8256 = _8255;
                        _8261 = _8260;
                        _8266 = _8265;
                        _8271 = _8270;
                        _8276 = _8275;
                        _8281 = _8280;
                        _8286 = _8285;
                        _8291 = _8290;
                        _8296 = _8295;
                        _8301 = _8300;
                        _8306 = _8305;
                        _8311 = _8310;
                        _8316 = _8315;
                        _8321 = _8320;
                        _8326 = _8325;
                        _9008 = _9007;
                    }
                    _8222 = _8221;
                    _8227 = _8226;
                    _8232 = _8231;
                    _8237 = _8236;
                    _8242 = _8241;
                    _8247 = _8246;
                    _8252 = _8251;
                    _8257 = _8256;
                    _8262 = _8261;
                    _8267 = _8266;
                    _8272 = _8271;
                    _8277 = _8276;
                    _8282 = _8281;
                    _8287 = _8286;
                    _8292 = _8291;
                    _8297 = _8296;
                    _8302 = _8301;
                    _8307 = _8306;
                    _8312 = _8311;
                    _8317 = _8316;
                    _8322 = _8321;
                    _8327 = _8326;
                    _9009 = _9008;
                }
                _3237 = _8222;
                _3238 = _8227;
                _3239 = _8232;
                _3240 = _8237;
                _3241 = _8242;
                _3242 = _8247;
                _3243 = _8252;
                _3244 = _8257;
                _3245 = _8262;
                _3246 = _8267;
                _3247 = _8272;
                _3248 = _8277;
                _3249 = _8282;
                _3250 = _8287;
                _3251 = _8292;
                _3252 = _8297;
                _3253 = _8302;
                _3254 = _8307;
                _3255 = _8312;
                _3256 = _8317;
                _3257 = _8322;
                _3258 = _8327;
                _7912 = _9009;
            }
            else
            {
                _3237 = _2694;
                _3238 = _2695;
                _3239 = _2696;
                _3240 = _2730;
                _3241 = _2729;
                _3242 = asuint(_2803);
                _3243 = _2702;
                _3244 = _2703;
                _3245 = _2704;
                _3246 = _2705;
                _3247 = _2706;
                _3248 = _2707;
                _3249 = _2708;
                _3250 = _2727;
                _3251 = _2725;
                _3252 = _2710;
                _3253 = _2711;
                _3254 = _2712;
                _3255 = _2713;
                _3256 = _2714;
                _3257 = _2802;
                _3258 = _2715;
                _7912 = true;
            }
            uint _8004;
            uint _8006;
            uint _8008;
            uint _8010;
            uint _8012;
            uint _8014;
            uint _8016;
            uint _8018;
            uint _8020;
            uint _8022;
            uint _8024;
            uint _8026;
            uint _8028;
            uint _8030;
            uint _8032;
            uint _8034;
            uint _8036;
            uint _8038;
            bool _9004;
            if (_7912)
            {
                uint _4060;
                uint _4061;
                uint _4062;
                uint _4063;
                uint _4064;
                uint _4065;
                uint _4066;
                uint _4067;
                uint _4068;
                uint _4069;
                uint _4070;
                uint _4071;
                uint _4072;
                uint _4073;
                uint _4074;
                uint _4075;
                bool _7916;
                if (_2806)
                {
                    _4060 = _3241;
                    _4061 = _3242;
                    _4062 = _3243;
                    _4063 = _3244;
                    _4064 = _3245;
                    _4065 = _3246;
                    _4066 = _3247;
                    _4067 = _3248;
                    _4068 = _3249;
                    _4069 = _3250;
                    _4070 = _3252;
                    _4071 = _3253;
                    _4072 = _3254;
                    _4073 = _3255;
                    _4074 = _3256;
                    _4075 = _3258;
                    _7916 = true;
                }
                else
                {
                    uint _8045;
                    uint _8052;
                    uint _8059;
                    uint _8066;
                    uint _8073;
                    uint _8080;
                    uint _8087;
                    uint _8094;
                    uint _8101;
                    uint _8108;
                    uint _8115;
                    uint _8122;
                    uint _8129;
                    uint _8136;
                    uint _8143;
                    uint _8150;
                    bool _9016;
                    if (_2755 || (_2777 || _2799))
                    {
                        _8045 = _3241;
                        _8052 = 3212836864u;
                        _8059 = 4294967295u;
                        _8066 = 0u;
                        _8073 = 4294967295u;
                        _8080 = 4294967295u;
                        _8087 = 0u;
                        _8094 = 0u;
                        _8101 = 0u;
                        _8108 = _3250;
                        _8115 = 4294967295u;
                        _8122 = 0u;
                        _8129 = 4294967295u;
                        _8136 = 31u;
                        _8143 = 0u;
                        _8150 = 0u;
                        _9016 = true;
                    }
                    else
                    {
                        float _3261 = asfloat(_3251);
                        uint _3263 = (_3251 >> 23u) & 255u;
                        bool _3267 = _3263 == 255u;
                        bool _3268 = (_3251 & 8388607u) == 0u;
                        uint _3273 = _3267 ? 9u : ((_3263 == 0u) ? (_3268 ? 6u : 7u) : 8u);
                        float _3284 = asfloat(_3250);
                        uint _3286 = (_3250 >> 23u) & 255u;
                        bool _3290 = _3286 == 255u;
                        bool _3291 = (_3250 & 8388607u) == 0u;
                        uint _3296 = _3290 ? 9u : ((_3286 == 0u) ? (_3291 ? 6u : 7u) : 8u);
                        float _3307 = asfloat(_3241);
                        uint _3309 = (_3241 >> 23u) & 255u;
                        bool _3313 = _3309 == 255u;
                        bool _3314 = (_3241 & 8388607u) == 0u;
                        uint _3319 = _3313 ? 9u : ((_3309 == 0u) ? (_3314 ? 6u : 7u) : 8u);
                        uint _8044;
                        uint _8051;
                        uint _8058;
                        uint _8065;
                        uint _8072;
                        uint _8079;
                        uint _8086;
                        uint _8093;
                        uint _8100;
                        uint _8107;
                        uint _8114;
                        uint _8121;
                        uint _8128;
                        uint _8135;
                        uint _8142;
                        uint _8149;
                        bool _9015;
                        if ((((516u >> (((!_3268) && _3267) ? uint((_3251 & 4194304u) != 0u) : (((_3251 >> 31u) != 0u) ? (11u - _3273) : _3273))) & 1u) != 0u) || ((((516u >> (((!_3291) && _3290) ? uint((_3250 & 4194304u) != 0u) : (((_3250 >> 31u) != 0u) ? (11u - _3296) : _3296))) & 1u) != 0u) || (((516u >> (((!_3314) && _3313) ? uint((_3241 & 4194304u) != 0u) : (((_3241 >> 31u) != 0u) ? (11u - _3319) : _3319))) & 1u) != 0u)))
                        {
                            _8044 = _3241;
                            _8051 = 3212836864u;
                            _8058 = 4294967295u;
                            _8065 = 0u;
                            _8072 = 4294967295u;
                            _8079 = 4294967295u;
                            _8086 = 0u;
                            _8093 = 0u;
                            _8100 = 0u;
                            _8107 = _3250;
                            _8114 = 4294967295u;
                            _8121 = 0u;
                            _8128 = 4294967295u;
                            _8135 = 31u;
                            _8142 = 0u;
                            _8149 = 0u;
                            _9015 = true;
                        }
                        else
                        {
                            uint _3333 = (_700 >> 23u) & 255u;
                            bool _3337 = _3333 == 255u;
                            bool _3338 = (_700 & 8388607u) == 0u;
                            uint _3343 = _3337 ? 9u : ((_3333 == 0u) ? (_3338 ? 6u : 7u) : 8u);
                            uint _3350 = ((!_3338) && _3337) ? uint((_700 & 4194304u) != 0u) : (((_700 >> 31u) != 0u) ? (11u - _3343) : _3343);
                            uint _3355 = (_690 >> 23u) & 255u;
                            bool _3359 = _3355 == 255u;
                            bool _3360 = (_690 & 8388607u) == 0u;
                            uint _3365 = _3359 ? 9u : ((_3355 == 0u) ? (_3360 ? 6u : 7u) : 8u);
                            uint _3372 = ((!_3360) && _3359) ? uint((_690 & 4194304u) != 0u) : (((_690 >> 31u) != 0u) ? (11u - _3365) : _3365);
                            uint _3377 = (_657 >> 23u) & 255u;
                            bool _3381 = _3377 == 255u;
                            bool _3382 = (_657 & 8388607u) == 0u;
                            uint _3387 = _3381 ? 9u : ((_3377 == 0u) ? (_3382 ? 6u : 7u) : 8u);
                            uint _3394 = ((!_3382) && _3381) ? uint((_657 & 4194304u) != 0u) : (((_657 >> 31u) != 0u) ? (11u - _3387) : _3387);
                            uint _8043;
                            uint _8050;
                            uint _8057;
                            uint _8064;
                            uint _8071;
                            uint _8078;
                            uint _8085;
                            uint _8092;
                            uint _8099;
                            uint _8106;
                            uint _8113;
                            uint _8120;
                            uint _8127;
                            uint _8134;
                            uint _8141;
                            uint _8148;
                            bool _9014;
                            if ((((3u >> _3350) & 1u) != 0u) || ((((3u >> _3372) & 1u) != 0u) || (((3u >> _3394) & 1u) != 0u)))
                            {
                                _8043 = _3241;
                                _8050 = 3212836864u;
                                _8057 = 4294967295u;
                                _8064 = 0u;
                                _8071 = 4294967295u;
                                _8078 = 4294967295u;
                                _8085 = 0u;
                                _8092 = 0u;
                                _8099 = 0u;
                                _8106 = _3250;
                                _8113 = 4294967295u;
                                _8120 = 0u;
                                _8127 = 4294967295u;
                                _8134 = 31u;
                                _8141 = 0u;
                                _8148 = 0u;
                                _9014 = true;
                            }
                            else
                            {
                                uint _8042;
                                uint _8049;
                                uint _8056;
                                uint _8063;
                                uint _8070;
                                uint _8077;
                                uint _8084;
                                uint _8091;
                                uint _8098;
                                uint _8105;
                                uint _8112;
                                uint _8119;
                                uint _8126;
                                uint _8133;
                                uint _8140;
                                uint _8147;
                                bool _9013;
                                if ((((516u >> _3350) & 1u) != 0u) || ((((516u >> _3372) & 1u) != 0u) || (((516u >> _3394) & 1u) != 0u)))
                                {
                                    _8042 = _3241;
                                    _8049 = 3212836864u;
                                    _8056 = 4294967295u;
                                    _8063 = 0u;
                                    _8070 = 4294967295u;
                                    _8077 = 4294967295u;
                                    _8084 = 0u;
                                    _8091 = 0u;
                                    _8098 = 0u;
                                    _8105 = _3250;
                                    _8112 = 4294967295u;
                                    _8119 = 0u;
                                    _8126 = 4294967295u;
                                    _8133 = 31u;
                                    _8140 = 0u;
                                    _8147 = 0u;
                                    _9013 = true;
                                }
                                else
                                {
                                    uint64_t _3423 = (uint64_t(_162) | (uint64_t(_167 & 65535u) << 32ull)) >> 8ull;
                                    uint _3424 = uint(_3423);
                                    uint _3426 = uint(_3423 >> 32ull);
                                    uint _3427 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u;
                                    uint _3428 = _3427 >> 2u;
                                    _67[_3428] = 4294967295u;
                                    float _3430 = asfloat(_3240);
                                    bool _3451 = !(isnan(_689) || isnan(_689));
                                    bool _3456 = !(isnan(_699) || isnan(_699));
                                    bool _3461 = !(isnan(_656) || isnan(_656));
                                    bool _3462 = ((((((0.0f <= _3430) && (!(isnan(_3284) || isnan(_3284)))) && (!(isnan(_3261) || isnan(_3261)))) && (!(isnan(_3307) || isnan(_3307)))) && _3451) && _3456) && _3461;
                                    if (_3462)
                                    {
                                        RayDesc _21ident = {float3(_3284, _3261, _3307), 0.0f, float3(_689, _699, _656), _3430};
                                        // Site 4 (console entry 0x3970): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                        _3431.TraceRayInline(_48, 2u, 88u, _21ident);
                                    }
                                    uint _3467;
                                    uint _3469;
                                    uint _3471;
                                    uint _3473;
                                    uint _3475;
                                    uint _3477;
                                    uint _3479;
                                    uint _3481;
                                    _3467 = 1176256512u;
                                    _3469 = 1176256512u;
                                    _3471 = 1176256512u;
                                    _3473 = 0u;
                                    _3475 = 1176256512u;
                                    _3477 = 1176256512u;
                                    _3479 = 0u;
                                    _3481 = 31u;
                                    uint _3468;
                                    uint _3484;
                                    uint _3470;
                                    uint _3472;
                                    uint _3474;
                                    uint _3476;
                                    uint _3478;
                                    uint _3480;
                                    uint _3482;
                                    uint site46_count = 0u;
                                    uint _3483 = 0u;
                                    for (;;)
                                    {
                                        bool _3486;
                                        if (_3462)
                                        {
                                            bool _3485 = _3431.Proceed();
                                            _3486 = _3485;
                                        }
                                        else
                                        {
                                            _3486 = false;
                                        }
                                        if (!(0u != uint(_3486)))
                                        {
                                            break;
                                        }
                                        // The title's stop (console 0x3970 counts, 0x3b34 compares): the walk goes on
                                        // while the count is below 0xffff; the count is read after site 4 or 6
                                        // (0x5b78).
                                        site46_count = site46_count + 1u;
                                        if (!(site46_count < 65535u))
                                        {
                                            _3431.Abort();
                                            break;
                                        }
                                        float _3903 = _3431.CandidateTriangleRayT();
                                        bool _3904 = _3431.CandidateTriangleFrontFace();
                                        uint _3905 = asuint(_3903);
                                        uint _3907 = _3431.CandidateInstanceID();
                                        uint _3908 = _3431.CandidateInstanceContributionToHitGroupIndex();
                                        uint _3909 = _3431.CandidateGeometryIndex();
                                        uint _3911 = _3431.CandidatePrimitiveIndex();
                                        uint _3914 = ((_3909 << 8u) >> 8u) + (16777215u & _3908);
                                        uint _3915 = _3914 * 116u;
                                        uint _3929 = _3915 + shift_4_416;
                                        uint _3939 = asuint(asfloat(raw_4_416.Load<uint>((min(_3929, 2147483584u) >> 2u) * 4 + 0)));
                                        bool _3941 = 0u == (4096u & _3939);
                                        uint _4048;
                                        if (_3941)
                                        {
                                            uint _3942 = 2048u & _3939;
                                            bool _3943 = 0u == _3942;
                                            uint _4028;
                                            uint _4029;
                                            uint _4030;
                                            uint _4031;
                                            uint _4032;
                                            uint _4033;
                                            if (_3943)
                                            {
                                                uint _3944 = 245760u & _3939;
                                                bool _3945 = 0u == _3944;
                                                uint _4005;
                                                uint _4006;
                                                uint _4007;
                                                uint _4008;
                                                uint _4009;
                                                uint _4010;
                                                if (_3945)
                                                {
                                                    uint _3946 = _3915 + 4u;
                                                    uint _3960 = _3946 + shift_4_416;
                                                    bool _3974 = 254u == (_3904 ? 254u : 255u);
                                                    bool _3977 = 1u == (1u & (_3939 >> 9u));
                                                    bool _3978 = 1u == (1u & (_3939 >> 8u));
                                                    uint _3984 = (_3974 || (_3978 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_3960, 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _3939))))) ? 1176256512u : _3905;
                                                    uint _3990 = _3469 | _3984;
                                                    uint _3999;
                                                    uint _4000;
                                                    if (_3977 ? (!(_3903 < asfloat(_3477))) : true)
                                                    {
                                                        _3999 = _3481;
                                                        _4000 = _3477;
                                                    }
                                                    else
                                                    {
                                                        _3999 = 1023u & _3907;
                                                        _4000 = _3905;
                                                    }
                                                    _4005 = asuint(((_3990 & 2147483647u) == 0u) ? asfloat(_3990) : min(asfloat(_3469), asfloat(_3984)));
                                                    _4006 = _3999;
                                                    _4007 = _3475;
                                                    _4008 = _4000;
                                                    _4009 = _3479;
                                                    _4010 = (_3974 ? (!_3977) : (_3977 ? false : _3978)) ? 4294967295u : 0u;
                                                }
                                                else
                                                {
                                                    _4005 = _3939;
                                                    _4006 = _3914;
                                                    _4007 = _3944;
                                                    _4008 = 0u;
                                                    _4009 = 0u;
                                                    _4010 = _3483;
                                                }
                                                uint _8159;
                                                uint _8160;
                                                uint _8161;
                                                uint _8162;
                                                uint _8163;
                                                uint _8164;
                                                if (_3945)
                                                {
                                                    _8159 = _4005;
                                                    _8160 = _4006;
                                                    _8161 = _4007;
                                                    _8162 = _4008;
                                                    _8163 = _4009;
                                                    _8164 = _4010;
                                                }
                                                else
                                                {
                                                    uint _4020;
                                                    uint _4021;
                                                    if ((_3903 < asfloat(_3475)) ? (!(0u == (131072u & _4005))) : true)
                                                    {
                                                        _4020 = _3475;
                                                        _4021 = _3479;
                                                    }
                                                    else
                                                    {
                                                        _4020 = _3905;
                                                        _4021 = (_4006 | (_3911 << 15u)) | 16384u;
                                                    }
                                                    _8159 = _3469;
                                                    _8160 = _3481;
                                                    _8161 = _4020;
                                                    _8162 = _3477;
                                                    _8163 = _4021;
                                                    _8164 = 0u;
                                                }
                                                _4028 = _8159;
                                                _4029 = _8160;
                                                _4030 = _8161;
                                                _4031 = _8162;
                                                _4032 = _8163;
                                                _4033 = _8164;
                                            }
                                            else
                                            {
                                                _4028 = _3939;
                                                _4029 = _3914;
                                                _4030 = _3942;
                                                _4031 = 0u;
                                                _4032 = 0u;
                                                _4033 = _3483;
                                            }
                                            uint _8151;
                                            uint _8152;
                                            uint _8153;
                                            uint _8154;
                                            uint _8155;
                                            uint _8156;
                                            uint _8157;
                                            uint _8158;
                                            if (_3943)
                                            {
                                                _8151 = _4028;
                                                _8152 = _3471;
                                                _8153 = _3473;
                                                _8154 = _4030;
                                                _8155 = _4031;
                                                _8156 = _4032;
                                                _8157 = _4029;
                                                _8158 = _4033;
                                            }
                                            else
                                            {
                                                uint _4038;
                                                uint _4039;
                                                if (_3903 < asfloat(_3471))
                                                {
                                                    _4038 = _3905;
                                                    _4039 = 1u + (1023u & _3907);
                                                }
                                                else
                                                {
                                                    _4038 = _3471;
                                                    _4039 = _3473;
                                                }
                                                _8151 = _3469;
                                                _8152 = _4038;
                                                _8153 = _4039;
                                                _8154 = _3475;
                                                _8155 = _3477;
                                                _8156 = _3479;
                                                _8157 = _3481;
                                                _8158 = 0u;
                                            }
                                            _3470 = _8151;
                                            _3472 = _8152;
                                            _3474 = _8153;
                                            _3476 = _8154;
                                            _3478 = _8155;
                                            _3480 = _8156;
                                            _3482 = _8157;
                                            _4048 = _8158;
                                        }
                                        else
                                        {
                                            _3470 = _3469;
                                            _3472 = _3471;
                                            _3474 = _3473;
                                            _3476 = _3475;
                                            _3478 = _3477;
                                            _3480 = _3479;
                                            _3482 = _3481;
                                            _4048 = _3483;
                                        }
                                        bool _4049 = !_3941;
                                        uint _4052 = _3467 | _3905;
                                        _3468 = _4049 ? asuint(((_4052 & 2147483647u) == 0u) ? asfloat(_4052) : min(asfloat(_3467), _3903)) : _3467;
                                        _3484 = _4049 ? 0u : _4048;
                                        if (_3484 == 4294967295u)
                                        {
                                            _3431.CommitNonOpaqueTriangleHit();
                                        }
                                        _3467 = _3468;
                                        _3469 = _3470;
                                        _3471 = _3472;
                                        _3473 = _3474;
                                        _3475 = _3476;
                                        _3477 = _3478;
                                        _3479 = _3480;
                                        _3481 = _3482;
                                        _3483 = _3484;
                                    }
                                    uint _8041;
                                    uint _8048;
                                    uint _8055;
                                    uint _8062;
                                    uint _8069;
                                    uint _8076;
                                    uint _8083;
                                    uint _8090;
                                    uint _8097;
                                    uint _8104;
                                    uint _8111;
                                    uint _8118;
                                    uint _8125;
                                    uint _8132;
                                    uint _8139;
                                    uint _8146;
                                    bool _9012;
                                    {
                                        bool _3502;
                                        float _3503;
                                        bool _3504;
                                        float _3505;
                                        float _3506;
                                        uint _3507;
                                        uint _3508;
                                        uint _3509;
                                        uint _3510;
                                        if (_3462)
                                        {
                                            uint _3489 = _3431.CommittedStatus();
                                            float _3491 = _3431.CommittedRayT();
                                            bool _3492 = false;
                                            float2 _3493 = 0.0f.xx;
                                            float2 _3495 = 0.0f.xx;
                                            uint _3497 = 0u;
                                            uint _3498 = 0u;
                                            uint _3499 = 0u;
                                            uint _3501 = 0u;
                                            // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                            [branch] if (_3489 == 1u)
                                            {
                                                _3492 = _3431.CommittedTriangleFrontFace();
                                                _3493 = _3431.CommittedTriangleBarycentrics();
                                                _3495 = _3431.CommittedTriangleBarycentrics();
                                                _3497 = _3431.CommittedInstanceContributionToHitGroupIndex();
                                                _3498 = _3431.CommittedInstanceIndex();
                                                _3499 = _3431.CommittedGeometryIndex();
                                                _3501 = _3431.CommittedPrimitiveIndex();
                                            }
                                            _3502 = _3489 == 1u;
                                            _3503 = _3491;
                                            _3504 = _3492;
                                            _3505 = _3493.x;
                                            _3506 = _3495.y;
                                            _3507 = _3497;
                                            _3508 = _3498;
                                            _3509 = _3499 << 8u;
                                            _3510 = _3501;
                                        }
                                        else
                                        {
                                            _3502 = false;
                                            _3503 = 0.0f;
                                            _3504 = false;
                                            _3505 = 0.0f;
                                            _3506 = 0.0f;
                                            _3507 = 0u;
                                            _3508 = 0u;
                                            _3509 = 0u;
                                            _3510 = 0u;
                                        }
                                        uint _3514 = _3502 ? _3507 : 0u;
                                        uint _3515 = _3502 ? _3508 : 0u;
                                        uint _3516 = _3502 ? _3509 : 0u;
                                        uint _3517 = _3502 ? _3510 : 0u;
                                        uint _3519 = uint(_3502);
                                        uint _3520 = _3502 ? asuint(_3503) : _3240;
                                        uint _3521 = _3502 ? (_3504 ? 254u : 255u) : _3237;
                                        uint _3522 = _3502 ? asuint(_3505) : _3238;
                                        uint _3523 = _3502 ? asuint(_3506) : _3239;
                                        float _3525 = asfloat(_3520);
                                        uint _3527 = 4u & _3519;
                                        uint _3528 = (asfloat(_3475) < _3525) ? _3479 : 0u;
                                        uint _3531 = (asfloat(_3477) <= _3525) ? _3481 : 31u;
                                        uint _3641;
                                        uint _3642;
                                        uint _3643;
                                        uint _3644;
                                        uint _3645;
                                        uint _3646;
                                        uint _3647;
                                        uint _3648;
                                        uint _3649;
                                        uint _3650;
                                        uint _3651;
                                        uint _3652;
                                        uint _3653;
                                        uint _3654;
                                        uint _3655;
                                        uint _3656;
                                        uint _3657;
                                        uint _3658;
                                        uint _3659;
                                        uint _3660;
                                        bool _7920;
                                        if (0u == _3519)
                                        {
                                            uint _3548;
                                            if (_855 <= 0.0f)
                                            {
                                                _3548 = 0u;
                                            }
                                            else
                                            {
                                                float _3534 = _3261 * _699;
                                                float _3540 = (-0.0f) - asfloat(_3257);
                                                float _3543 = mad(_3307, _656, mad(_3284, _689, ((_3261 == 0.0f) || (_699 == 0.0f)) ? 0.0f : _3534));
                                                float _3546 = sqrt(mad(_3543, _3543, mad(_855, _855, _3540))) - _3543;
                                                _3548 = asuint(_3546);
                                            }
                                            float _3549 = asfloat(_3548);
                                            float _3550 = _3430 - _3549;
                                            uint _8179;
                                            uint _8181;
                                            uint _8183;
                                            uint _8185;
                                            uint _8187;
                                            uint _8189;
                                            uint _8191;
                                            uint _8193;
                                            uint _8195;
                                            uint _8197;
                                            uint _8199;
                                            uint _8201;
                                            uint _8203;
                                            uint _8205;
                                            uint _8207;
                                            uint _8209;
                                            uint _8211;
                                            uint _8213;
                                            uint _8215;
                                            uint _8217;
                                            bool _9018;
                                            if (0.0f < _3550)
                                            {
                                                uint _3553 = _148 & 4294967040u;
                                                uint _3554 = _149 & 255u;
                                                float _3555 = mad(_3549, _699, _3261);
                                                float _3556 = mad(_3549, _656, _3307);
                                                float _3558 = mad(_3549, _689, _3284);
                                                uint64_t _3565 = (uint64_t(_148) | (uint64_t(_149 & 65535u) << 32ull)) >> 8ull;
                                                _67[_3428] = 4294967295u;
                                                bool _3588 = ((((((0.0f <= _3550) && (!(isnan(_3558) || isnan(_3558)))) && (!(isnan(_3555) || isnan(_3555)))) && (!(isnan(_3556) || isnan(_3556)))) && _3451) && _3456) && _3461;
                                                if (_3588)
                                                {
                                                    RayDesc _22ident = {float3(_3558, _3555, _3556), 0.0f, float3(_689, _699, _656), _3550};
                                                    // Site 6 (console entry 0x5178): structure view 1, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                                    _3569.TraceRayInline(_49, 2u, 88u, _22ident);
                                                }
                                                uint _3593;
                                                uint _3595;
                                                uint _3597;
                                                uint _3599;
                                                _3593 = _3467;
                                                _3595 = _3469;
                                                _3597 = _3471;
                                                _3599 = _3473;
                                                uint _3594;
                                                uint _3596;
                                                uint _3598;
                                                uint _3600;
                                                site46_count = 0u;
                                                for (;;)
                                                {
                                                    bool _3602;
                                                    if (_3588)
                                                    {
                                                        bool _3601 = _3569.Proceed();
                                                        _3602 = _3601;
                                                    }
                                                    else
                                                    {
                                                        _3602 = false;
                                                    }
                                                    if (!(0u != uint(_3602)))
                                                    {
                                                        break;
                                                    }
                                                    // The title's stop (console 0x5178 counts, 0x533c compares): as
                                                    // site 4's, from 0 again (0x454c).
                                                    site46_count = site46_count + 1u;
                                                    if (!(site46_count < 65535u))
                                                    {
                                                        _3569.Abort();
                                                        break;
                                                    }
                                                    float _3779 = _3569.CandidateTriangleRayT();
                                                    bool _3780 = _3569.CandidateTriangleFrontFace();
                                                    uint _3781 = asuint(_3779);
                                                    uint _3783 = _3569.CandidateInstanceID();
                                                    uint _3784 = _3569.CandidateInstanceContributionToHitGroupIndex();
                                                    uint _3785 = _3569.CandidateGeometryIndex();
                                                    uint _3789 = _3554 + uint(_3553 < 0u);
                                                    uint _3793 = (((_3785 << 8u) >> 8u) + (16777215u & _3784)) * 116u;
                                                    uint _3807 = _3793 + shift_4_416;
                                                    uint _3817 = asuint(asfloat(raw_4_416.Load<uint>((min(_3807, 2147483584u) >> 2u) * 4 + 0)));
                                                    bool _3819 = 0u == (4096u & _3817);
                                                    uint _3890;
                                                    if (_3819)
                                                    {
                                                        bool _3821 = 0u == (2048u & _3817);
                                                        uint _3878;
                                                        uint _3879;
                                                        if (_3821)
                                                        {
                                                            bool _3823 = 0u == (245760u & _3817);
                                                            uint _3873;
                                                            uint _3874;
                                                            if (_3823)
                                                            {
                                                                uint _3824 = _3793 + 4u;
                                                                uint _3838 = _3824 + shift_4_416;
                                                                uint _3849 = 512u & _3817;
                                                                bool _3851 = 254u == (_3780 ? 254u : 255u);
                                                                bool _3852 = 0u == _3849;
                                                                bool _3854 = 1u == (1u & (_3817 >> 8u));
                                                                uint _3860 = (_3851 || (_3854 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_3838, 2147483584u) >> 2u) * 4 + 0))) & 4u) | _3849)))) ? 1176256512u : _3781;
                                                                uint _3867 = _3595 | _3860;
                                                                _3873 = (_3851 ? _3852 : (_3852 && _3854)) ? 4294967295u : 0u;
                                                                _3874 = asuint(((_3867 & 2147483647u) == 0u) ? asfloat(_3867) : min(asfloat(_3595), asfloat(_3860)));
                                                            }
                                                            else
                                                            {
                                                                _3873 = _3817;
                                                                _3874 = _3789;
                                                            }
                                                            bool _3875 = !_3823;
                                                            _3878 = _3875 ? 0u : _3873;
                                                            _3879 = _3875 ? _3595 : _3874;
                                                        }
                                                        else
                                                        {
                                                            _3878 = _3817;
                                                            _3879 = _3789;
                                                        }
                                                        uint _8165;
                                                        uint _8166;
                                                        uint _8167;
                                                        uint _8168;
                                                        if (_3821)
                                                        {
                                                            _8165 = _3879;
                                                            _8166 = _3597;
                                                            _8167 = _3599;
                                                            _8168 = _3878;
                                                        }
                                                        else
                                                        {
                                                            uint _3884;
                                                            uint _3885;
                                                            if (_3779 < asfloat(_3597))
                                                            {
                                                                _3884 = _3781;
                                                                _3885 = 1u + (1023u & _3783);
                                                            }
                                                            else
                                                            {
                                                                _3884 = _3597;
                                                                _3885 = _3599;
                                                            }
                                                            _8165 = _3595;
                                                            _8166 = _3884;
                                                            _8167 = _3885;
                                                            _8168 = 0u;
                                                        }
                                                        _3596 = _8165;
                                                        _3598 = _8166;
                                                        _3600 = _8167;
                                                        _3890 = _8168;
                                                    }
                                                    else
                                                    {
                                                        _3596 = _3595;
                                                        _3598 = _3597;
                                                        _3600 = _3599;
                                                        _3890 = _3817;
                                                    }
                                                    bool _3891 = !_3819;
                                                    uint _3894 = _3593 | _3781;
                                                    _3594 = _3891 ? asuint(((_3894 & 2147483647u) == 0u) ? asfloat(_3894) : min(asfloat(_3593), _3779)) : _3593;
                                                    if ((_3891 ? 0u : _3890) == 4294967295u)
                                                    {
                                                        _3569.CommitNonOpaqueTriangleHit();
                                                    }
                                                    _3593 = _3594;
                                                    _3595 = _3596;
                                                    _3597 = _3598;
                                                    _3599 = _3600;
                                                }
                                                uint _8178;
                                                uint _8180;
                                                uint _8182;
                                                uint _8184;
                                                uint _8186;
                                                uint _8188;
                                                uint _8190;
                                                uint _8192;
                                                uint _8194;
                                                uint _8196;
                                                uint _8198;
                                                uint _8200;
                                                uint _8202;
                                                uint _8204;
                                                uint _8206;
                                                uint _8208;
                                                uint _8210;
                                                uint _8212;
                                                uint _8214;
                                                uint _8216;
                                                bool _9017;
                                                {
                                                    bool _3618;
                                                    float _3619;
                                                    bool _3620;
                                                    float _3621;
                                                    float _3622;
                                                    uint _3623;
                                                    uint _3624;
                                                    uint _3625;
                                                    uint _3626;
                                                    if (_3588)
                                                    {
                                                        uint _3605 = _3569.CommittedStatus();
                                                        float _3607 = _3569.CommittedRayT();
                                                        bool _3608 = false;
                                                        float2 _3609 = 0.0f.xx;
                                                        float2 _3611 = 0.0f.xx;
                                                        uint _3613 = 0u;
                                                        uint _3614 = 0u;
                                                        uint _3615 = 0u;
                                                        uint _3617 = 0u;
                                                        // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                        [branch] if (_3605 == 1u)
                                                        {
                                                            _3608 = _3569.CommittedTriangleFrontFace();
                                                            _3609 = _3569.CommittedTriangleBarycentrics();
                                                            _3611 = _3569.CommittedTriangleBarycentrics();
                                                            _3613 = _3569.CommittedInstanceContributionToHitGroupIndex();
                                                            _3614 = _3569.CommittedInstanceIndex();
                                                            _3615 = _3569.CommittedGeometryIndex();
                                                            _3617 = _3569.CommittedPrimitiveIndex();
                                                        }
                                                        _3618 = _3605 == 1u;
                                                        _3619 = _3607;
                                                        _3620 = _3608;
                                                        _3621 = _3609.x;
                                                        _3622 = _3611.y;
                                                        _3623 = _3613;
                                                        _3624 = _3614;
                                                        _3625 = _3615 << 8u;
                                                        _3626 = _3617;
                                                    }
                                                    else
                                                    {
                                                        _3618 = false;
                                                        _3619 = 0.0f;
                                                        _3620 = false;
                                                        _3621 = 0.0f;
                                                        _3622 = 0.0f;
                                                        _3623 = 0u;
                                                        _3624 = 0u;
                                                        _3625 = 0u;
                                                        _3626 = 0u;
                                                    }
                                                    uint _3635 = uint(_3618);
                                                    _8178 = _3618 ? (_3620 ? 254u : 255u) : _3521;
                                                    _8180 = _3618 ? asuint(_3621) : _3522;
                                                    _8182 = _3618 ? asuint(_3622) : _3523;
                                                    _8184 = asuint(_3556);
                                                    _8186 = _3635;
                                                    _8188 = _3593;
                                                    _8190 = 1u;
                                                    _8192 = _3595;
                                                    _8194 = _3597;
                                                    _8196 = _3599;
                                                    _8198 = asuint(_3558);
                                                    _8200 = _3618 ? asuint(_3619) : asuint(_3550);
                                                    _8202 = _3548;
                                                    _8204 = 4u & _3635;
                                                    _8206 = uint(_3565);
                                                    _8208 = uint(_3565 >> 32ull);
                                                    _8210 = _3618 ? _3623 : 0u;
                                                    _8212 = _3618 ? _3624 : 0u;
                                                    _8214 = _3618 ? _3625 : 0u;
                                                    _8216 = _3618 ? _3626 : 0u;
                                                    _9017 = true;
                                                }
                                                _8179 = _8178;
                                                _8181 = _8180;
                                                _8183 = _8182;
                                                _8185 = _8184;
                                                _8187 = _8186;
                                                _8189 = _8188;
                                                _8191 = _8190;
                                                _8193 = _8192;
                                                _8195 = _8194;
                                                _8197 = _8196;
                                                _8199 = _8198;
                                                _8201 = _8200;
                                                _8203 = _8202;
                                                _8205 = _8204;
                                                _8207 = _8206;
                                                _8209 = _8208;
                                                _8211 = _8210;
                                                _8213 = _8212;
                                                _8215 = _8214;
                                                _8217 = _8216;
                                                _9018 = _9017;
                                            }
                                            else
                                            {
                                                _8179 = _3521;
                                                _8181 = _3522;
                                                _8183 = _3523;
                                                _8185 = _3241;
                                                _8187 = _3519;
                                                _8189 = _3467;
                                                _8191 = 0u;
                                                _8193 = _3469;
                                                _8195 = _3471;
                                                _8197 = _3473;
                                                _8199 = _3250;
                                                _8201 = _3520;
                                                _8203 = _3548;
                                                _8205 = _3527;
                                                _8207 = _3424;
                                                _8209 = _3426;
                                                _8211 = _3514;
                                                _8213 = _3515;
                                                _8215 = _3516;
                                                _8217 = _3517;
                                                _9018 = true;
                                            }
                                            _3641 = _8179;
                                            _3642 = _8181;
                                            _3643 = _8183;
                                            _3644 = _8185;
                                            _3645 = _8187;
                                            _3646 = _8189;
                                            _3647 = _8191;
                                            _3648 = _8193;
                                            _3649 = _8195;
                                            _3650 = _8197;
                                            _3651 = _8199;
                                            _3652 = _8201;
                                            _3653 = _8203;
                                            _3654 = _8205;
                                            _3655 = _8207;
                                            _3656 = _8209;
                                            _3657 = _8211;
                                            _3658 = _8213;
                                            _3659 = _8215;
                                            _3660 = _8217;
                                            _7920 = _9018;
                                        }
                                        else
                                        {
                                            _3641 = _3521;
                                            _3642 = _3522;
                                            _3643 = _3523;
                                            _3644 = _3241;
                                            _3645 = _3519;
                                            _3646 = _3467;
                                            _3647 = 0u;
                                            _3648 = _3469;
                                            _3649 = _3471;
                                            _3650 = _3473;
                                            _3651 = _3250;
                                            _3652 = _3520;
                                            _3653 = 0u;
                                            _3654 = _3527;
                                            _3655 = _3424;
                                            _3656 = _3426;
                                            _3657 = _3514;
                                            _3658 = _3515;
                                            _3659 = _3516;
                                            _3660 = _3517;
                                            _7920 = true;
                                        }
                                        uint _8040;
                                        uint _8047;
                                        uint _8054;
                                        uint _8061;
                                        uint _8068;
                                        uint _8075;
                                        uint _8082;
                                        uint _8089;
                                        uint _8096;
                                        uint _8103;
                                        uint _8110;
                                        uint _8117;
                                        uint _8124;
                                        uint _8131;
                                        uint _8138;
                                        uint _8145;
                                        bool _9011;
                                        if (_7920)
                                        {
                                            float _3663 = asfloat(_3652);
                                            bool _3666 = 0u != _3645;
                                            uint _3667 = uint(asfloat(_3646) <= _3663);
                                            // The count of site 4 or 6 past 0xfffe counts as a hit (0x5b78, 0x5b88),
                                            // and the ray then takes the nearest back face for its result (0x5bec).
                                            bool _3669 = (65534u < site46_count) || (0u != (_3666 ? ((4u > _3654) ? 1u : 2u) : 0u));
                                            uint _3750;
                                            uint _3751;
                                            uint _3752;
                                            uint _3753;
                                            uint _3754;
                                            uint _3755;
                                            uint _3756;
                                            uint _3757;
                                            uint _3758;
                                            if (!_3669)
                                            {
                                                _3750 = _3644;
                                                _3751 = _3645;
                                                _3752 = _3646;
                                                _3753 = _3427;
                                                _3754 = _3648;
                                                _3755 = _3650;
                                                _3756 = _3651;
                                                _3757 = _3645;
                                                _3758 = _3652;
                                            }
                                            else
                                            {
                                                uint64_t _3676 = (uint64_t(_3655) | (uint64_t(_3656) << 32ull)) << 8ull;
                                                float _3680 = asfloat(_3648);
                                                float _3681 = 9.9999997473787516355514526367188e-05f + _3680;
                                                bool _3686 = (65534u < site46_count) || (_3663 > _3681);
                                                uint _3688 = 52u | (uint(uint64_t(_3645 >> 3u) << 6ull) + uint(_3676));
                                                bool _3690 = !_3666;
                                                bool _3691 = _3666 ? _3690 : true;
                                                uint _3693;
                                                if (_3691)
                                                {
                                                    _3693 = 0u;
                                                }
                                                else
                                                {
                                                    _3693 = _3659 >> 8u;
                                                }
                                                uint _3694 = _3693 + (16777215u & _3657);
                                                uint _3699;
                                                if (_3666 ? (_3686 || _3690) : true)
                                                {
                                                    _3699 = _3686 ? 1023u : 0u;
                                                }
                                                else
                                                {
                                                    _3699 = _3659 >> 8u;
                                                }
                                                uint _3701 = _3652 | _3648;
                                                uint _3707 = _3686 ? asuint(((_3701 & 2147483647u) == 0u) ? asfloat(_3701) : min(_3663, _3680)) : _3641;
                                                uint _3710 = _3686 ? 0u : _3652;
                                                uint _3711 = _3686 ? 0u : _3650;
                                                float _3713 = asfloat(_3653);
                                                float _3714 = asfloat(_3707) + _3713;
                                                uint _3716 = _3686 ? asuint(_3714) : _3645;
                                                uint _8169;
                                                uint _8170;
                                                uint _8171;
                                                uint _8172;
                                                uint _8173;
                                                uint _8174;
                                                uint _8175;
                                                uint _8176;
                                                uint _8177;
                                                if (_3686)
                                                {
                                                    _8169 = 255u & uint(_3676 >> 32ull);
                                                    _8170 = _3716;
                                                    _8171 = _3699;
                                                    _8172 = _3686 ? 4294967295u : _3693;
                                                    _8173 = _3686 ? 4294967295u : _3648;
                                                    _8174 = _3711;
                                                    _8175 = _3688;
                                                    _8176 = _3694;
                                                    _8177 = _3710;
                                                }
                                                else
                                                {
                                                    uint _3732;
                                                    uint _3733;
                                                    uint _3734;
                                                    if (_3691)
                                                    {
                                                        _3732 = _3658;
                                                        _3733 = 4294967295u;
                                                        _3734 = _3688;
                                                    }
                                                    else
                                                    {
                                                        uint _3718 = 7u & _3716;
                                                        uint64_t _3724 = uint64_t(_3716 >> 3u) << 6ull;
                                                        _3732 = ((_3666 && (_3666 && (2u > _3718))) ? ((_3718 << 2u) + 52u) : 52u) + uint(_3724);
                                                        _3733 = _3660;
                                                        _3734 = uint(_3724 >> 32ull);
                                                    }
                                                    float _3736 = asfloat(_3710);
                                                    float _3738 = _3736 + _3713;
                                                    _8169 = _3732;
                                                    _8170 = asuint(_3738);
                                                    _8171 = _3699;
                                                    _8172 = _3733;
                                                    _8173 = 65535u & _3658;
                                                    _8174 = uint(254u == _3707);
                                                    _8175 = _3734;
                                                    _8176 = _3694;
                                                    _8177 = (asfloat(_3649) <= _3736) ? _3711 : 0u;
                                                }
                                                _3750 = _8169;
                                                _3751 = _8170;
                                                _3752 = _8171;
                                                _3753 = _8172;
                                                _3754 = _8173;
                                                _3755 = _8174;
                                                _3756 = _8175;
                                                _3757 = _8176;
                                                _3758 = _8177;
                                            }
                                            uint _8039;
                                            uint _8046;
                                            uint _8053;
                                            uint _8060;
                                            uint _8067;
                                            uint _8074;
                                            uint _8081;
                                            uint _8088;
                                            uint _8095;
                                            uint _8102;
                                            uint _8109;
                                            uint _8116;
                                            uint _8123;
                                            uint _8130;
                                            uint _8137;
                                            uint _8144;
                                            if (_3669)
                                            {
                                                _8039 = _3750;
                                                _8046 = _3751;
                                                _8053 = _3752;
                                                _8060 = _3647;
                                                _8067 = _3753;
                                                _8074 = _3754;
                                                _8081 = _3643;
                                                _8088 = _3755;
                                                _8095 = _3642;
                                                _8102 = _3756;
                                                _8109 = _3757;
                                                _8116 = _3667;
                                                _8123 = 0u;
                                                _8130 = _3531;
                                                _8137 = _3528;
                                                _8144 = _3758;
                                            }
                                            else
                                            {
                                                float _3759 = asfloat(_3754);
                                                bool _3760 = 10000.0f > _3759;
                                                float _3762 = asfloat(_3653) + _3759;
                                                _8039 = _3750;
                                                _8046 = _3760 ? asuint(_3762) : 3212836864u;
                                                _8053 = _3760 ? 1023u : 4294967295u;
                                                _8060 = 0u;
                                                _8067 = 4294967295u;
                                                _8074 = 4294967295u;
                                                _8081 = 0u;
                                                _8088 = 0u;
                                                _8095 = 0u;
                                                _8102 = _3756;
                                                _8109 = 4294967295u;
                                                _8116 = _3667;
                                                _8123 = (10000.0f <= _3759) ? 4294967295u : 0u;
                                                _8130 = _3531;
                                                _8137 = _3528;
                                                _8144 = 0u;
                                            }
                                            _8040 = _8039;
                                            _8047 = _8046;
                                            _8054 = _8053;
                                            _8061 = _8060;
                                            _8068 = _8067;
                                            _8075 = _8074;
                                            _8082 = _8081;
                                            _8089 = _8088;
                                            _8096 = _8095;
                                            _8103 = _8102;
                                            _8110 = _8109;
                                            _8117 = _8116;
                                            _8124 = _8123;
                                            _8131 = _8130;
                                            _8138 = _8137;
                                            _8145 = _8144;
                                            _9011 = true;
                                        }
                                        else
                                        {
                                            _8040 = _491;
                                            _8047 = _491;
                                            _8054 = _491;
                                            _8061 = _491;
                                            _8068 = _491;
                                            _8075 = _491;
                                            _8082 = _491;
                                            _8089 = _491;
                                            _8096 = _491;
                                            _8103 = _491;
                                            _8110 = _491;
                                            _8117 = _491;
                                            _8124 = _491;
                                            _8131 = _491;
                                            _8138 = _491;
                                            _8145 = _491;
                                            _9011 = false;
                                        }
                                        _8041 = _8040;
                                        _8048 = _8047;
                                        _8055 = _8054;
                                        _8062 = _8061;
                                        _8069 = _8068;
                                        _8076 = _8075;
                                        _8083 = _8082;
                                        _8090 = _8089;
                                        _8097 = _8096;
                                        _8104 = _8103;
                                        _8111 = _8110;
                                        _8118 = _8117;
                                        _8125 = _8124;
                                        _8132 = _8131;
                                        _8139 = _8138;
                                        _8146 = _8145;
                                        _9012 = _9011;
                                    }
                                    _8042 = _8041;
                                    _8049 = _8048;
                                    _8056 = _8055;
                                    _8063 = _8062;
                                    _8070 = _8069;
                                    _8077 = _8076;
                                    _8084 = _8083;
                                    _8091 = _8090;
                                    _8098 = _8097;
                                    _8105 = _8104;
                                    _8112 = _8111;
                                    _8119 = _8118;
                                    _8126 = _8125;
                                    _8133 = _8132;
                                    _8140 = _8139;
                                    _8147 = _8146;
                                    _9013 = _9012;
                                }
                                _8043 = _8042;
                                _8050 = _8049;
                                _8057 = _8056;
                                _8064 = _8063;
                                _8071 = _8070;
                                _8078 = _8077;
                                _8085 = _8084;
                                _8092 = _8091;
                                _8099 = _8098;
                                _8106 = _8105;
                                _8113 = _8112;
                                _8120 = _8119;
                                _8127 = _8126;
                                _8134 = _8133;
                                _8141 = _8140;
                                _8148 = _8147;
                                _9014 = _9013;
                            }
                            _8044 = _8043;
                            _8051 = _8050;
                            _8058 = _8057;
                            _8065 = _8064;
                            _8072 = _8071;
                            _8079 = _8078;
                            _8086 = _8085;
                            _8093 = _8092;
                            _8100 = _8099;
                            _8107 = _8106;
                            _8114 = _8113;
                            _8121 = _8120;
                            _8128 = _8127;
                            _8135 = _8134;
                            _8142 = _8141;
                            _8149 = _8148;
                            _9015 = _9014;
                        }
                        _8045 = _8044;
                        _8052 = _8051;
                        _8059 = _8058;
                        _8066 = _8065;
                        _8073 = _8072;
                        _8080 = _8079;
                        _8087 = _8086;
                        _8094 = _8093;
                        _8101 = _8100;
                        _8108 = _8107;
                        _8115 = _8114;
                        _8122 = _8121;
                        _8129 = _8128;
                        _8136 = _8135;
                        _8143 = _8142;
                        _8150 = _8149;
                        _9016 = _9015;
                    }
                    _4060 = _8045;
                    _4061 = _8052;
                    _4062 = _8059;
                    _4063 = _8066;
                    _4064 = _8073;
                    _4065 = _8080;
                    _4066 = _8087;
                    _4067 = _8094;
                    _4068 = _8101;
                    _4069 = _8108;
                    _4070 = _8115;
                    _4071 = _8122;
                    _4072 = _8129;
                    _4073 = _8136;
                    _4074 = _8143;
                    _4075 = _8150;
                    _7916 = _9016;
                }
                uint _8003;
                uint _8005;
                uint _8007;
                uint _8009;
                uint _8011;
                uint _8013;
                uint _8015;
                uint _8017;
                uint _8019;
                uint _8021;
                uint _8023;
                uint _8025;
                uint _8027;
                uint _8029;
                uint _8031;
                uint _8033;
                uint _8035;
                uint _8037;
                bool _9003;
                if (_7916)
                {
                    _8003 = (31u == _4073) ? _2693 : _4073;
                    _8005 = uint(!(4294967295u == _4072));
                    _8007 = (0u != _4071) ? _4071 : _2697;
                    _8009 = (0u == _4075) ? _2698 : _4075;
                    _8011 = (0u == _4074) ? _2699 : _4074;
                    _8013 = asuint(_2721);
                    _8015 = _4060;
                    _8017 = _4061;
                    _8019 = _4062;
                    _8021 = _4063;
                    _8023 = _4064;
                    _8025 = _4065;
                    _8027 = _4066;
                    _8029 = _4067;
                    _8031 = _4068;
                    _8033 = _4069;
                    _8035 = _4070;
                    _8037 = _4071;
                    _9003 = true;
                }
                else
                {
                    _8003 = _491;
                    _8005 = _491;
                    _8007 = _491;
                    _8009 = _491;
                    _8011 = _491;
                    _8013 = _491;
                    _8015 = _491;
                    _8017 = _491;
                    _8019 = _491;
                    _8021 = _491;
                    _8023 = _491;
                    _8025 = _491;
                    _8027 = _491;
                    _8029 = _491;
                    _8031 = _491;
                    _8033 = _491;
                    _8035 = _491;
                    _8037 = _491;
                    _9003 = false;
                }
                _8004 = _8003;
                _8006 = _8005;
                _8008 = _8007;
                _8010 = _8009;
                _8012 = _8011;
                _8014 = _8013;
                _8016 = _8015;
                _8018 = _8017;
                _8020 = _8019;
                _8022 = _8021;
                _8024 = _8023;
                _8026 = _8025;
                _8028 = _8027;
                _8030 = _8029;
                _8032 = _8031;
                _8034 = _8033;
                _8036 = _8035;
                _8038 = _8037;
                _9004 = _9003;
            }
            else
            {
                _8004 = _491;
                _8006 = _491;
                _8008 = _491;
                _8010 = _491;
                _8012 = _491;
                _8014 = _491;
                _8016 = _491;
                _8018 = _491;
                _8020 = _491;
                _8022 = _491;
                _8024 = _491;
                _8026 = _491;
                _8028 = _491;
                _8030 = _491;
                _8032 = _491;
                _8034 = _491;
                _8036 = _491;
                _8038 = _491;
                _9004 = false;
            }
            _4087 = _8004;
            _4088 = _8006;
            _4089 = _8008;
            _4090 = _8010;
            _4091 = _8012;
            _4092 = _8014;
            _4093 = _8016;
            _4094 = _8018;
            _4095 = _8020;
            _4096 = _8022;
            _4097 = _8024;
            _4098 = _8026;
            _4099 = _8028;
            _4100 = _8030;
            _4101 = _8032;
            _4102 = _8034;
            _4103 = _8036;
            _4104 = _8038;
            _7910 = _9004;
        }
        else
        {
            _4087 = _2693;
            _4088 = _2695;
            _4089 = _2697;
            _4090 = _2698;
            _4091 = _2699;
            _4092 = _929;
            _4093 = _2700;
            _4094 = _2701;
            _4095 = _2702;
            _4096 = _2703;
            _4097 = _2704;
            _4098 = _2705;
            _4099 = _2706;
            _4100 = _2707;
            _4101 = _2708;
            _4102 = _2709;
            _4103 = _2710;
            _4104 = _2711;
            _7910 = true;
        }
        if (_7910)
        {
            bool _4105 = !_2716;
            bool _4108 = 0u != (_4105 ? 1u : _4088);
            float _4111 = asfloat(_4105 ? 0u : _4092) + asfloat(_4094);
            uint _4113 = _4108 ? asuint(_4111) : _4094;
            uint _4114 = uint(_4108);
            uint _4623;
            uint _4624;
            uint _4625;
            bool _7924;
            uint slot_5_256 = asuint(asfloat(table_lists.Load<uint>(((_97 + 256u) >> 5u) << 2u)));
            uint hslot_5_256 = min(slot_5_256, 999999u);
            RWBuffer<float4> rwbuf_5_256 = heap_RWBuffer_float4(hslot_5_256);
            if (31u != _4087)
            {
                bool _4141 = (slot_5_512 >> 31u) != 0u;
                uint _4145 = min((_4141 ? 606783u : slot_5_512), 999999u);
                float _4156 = 1.0f / _656;
                uint _4162 = _4087 * 4u;
                uint slot_4_480 = asuint(asfloat(table_lists.Load<uint>(((_117 + 480u) >> 5u) << 2u)));
                uint shift_4_480 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_480, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                uint _4163 = _4162 + shift_4_480;
                uint hslot_4_480 = min(slot_4_480, 999999u);
                ByteAddressBuffer raw_4_480 = heap_ByteAddressBuffer(hslot_4_480);
                uint _4171 = asuint(asfloat(raw_4_480.Load<uint>((min(((_4163 < shift_4_480) ? _4162 : _4163), 2147483584u) >> 2u) * 4 + 0)));
                uint _4187 = 1588u + shift_4_640;
                uint _4196 = 1592u + shift_4_640;
                uint _4205 = 1596u + shift_4_640;
                uint _4214 = 1600u + shift_4_640;
                float _4222 = asfloat(raw_4_640.Load<uint>((_4214 >> 2u) * 4 + 0));
                uint _4223 = 1680u + shift_4_640;
                float _4234 = (-0.0f) - _410;
                uint _4236 = 65535u & _4171;
                float _4237 = asfloat(uint3(_491, _491, heap_ByteAddressBuffer(_4145).Load<uint>(((min(((_4141 ? (slot_5_512 << 4u) : 0u) + 192u), 2147483584u) >> 2u) + 2u) * 4 + 0))).z + mad(spvUnpackHalf2x16(_4171).x, 1.0f, _4234);
                float _4238 = asfloat(((0.0f < _656) || (0.0f > _656)) ? asuint(_4156) : 0u);
                float _4239 = _4237 * _4238;
                float _4243 = ((_4237 == 0.0f) || (_4238 == 0.0f)) ? 0.0f : _4239;
                uint _4244 = asuint(_4243);
                float _4252 = max(9.9999997473787516355514526367188e-05f, _4243);
                float _4253 = mad(_4252, _689, _408);
                float _4254 = mad(_4252, _699, _406);
                float _4255 = mad(_4252, _656, _410);
                uint _4257 = asuint(mad(_4222, _4253, asfloat(raw_4_640.Load<uint>((_4187 >> 2u) * 4 + 0))));
                uint _4259 = asuint(mad(_4222, _4254, asfloat(raw_4_640.Load<uint>((_4196 >> 2u) * 4 + 0))));
                uint _4264;
                uint _4266;
                _4264 = 0u;
                _4266 = asuint(mad(asfloat(raw_4_640.Load<uint>((_4223 >> 2u) * 4 + 0)), _4255, asfloat(raw_4_640.Load<uint>((_4205 >> 2u) * 4 + 0))));
                bool _7926;
                uint _4262 = 0u;
                uint _4268 = _4259;
                uint _4270 = _4257;
                float _4272;
                float _4275;
                float _4278;
                uint _4281;
                uint _4282;
                uint _4283;
                bool _4286;
                for (;;)
                {
                    _4272 = asfloat(_4270);
                    _4275 = asfloat(_4268);
                    _4278 = asfloat(_4266);
                    _4281 = 2147483647u & _4270;
                    _4282 = 2147483647u & _4268;
                    _4283 = 2147483647u & _4266;
                    _4286 = (abs(_4272) >= 1.0f) ? false : ((abs(_4275) >= 1.0f) ? false : (!(abs(_4278) >= 1.0f)));
                    uint _4315;
                    if (_4286)
                    {
                        _4315 = 0u;
                    }
                    else
                    {
                        uint _4302 = 1840u + shift_4_640;
                        _4315 = ((asuint(asfloat(raw_4_640.Load<uint>((_4302 >> 2u) * 4 + 0))) + 4294967295u) > _4264) ? 4294967295u : 0u;
                    }
                    if (4294967295u == _4315)
                    {
                        uint _4265 = _4264 + 1u;
                        uint _7178 = _4265 << 4u;
                        uint _7179 = _7178 + 1588u;
                        uint _7180 = _7178 + 1680u;
                        uint _7196 = _7179 + shift_4_640;
                        uint _7204 = _7179 + 4u;
                        uint _7205 = _7204 + shift_4_640;
                        uint _7213 = _7179 + 8u;
                        uint _7214 = _7213 + shift_4_640;
                        uint _7222 = _7179 + 12u;
                        uint _7223 = _7222 + shift_4_640;
                        float _7230 = asfloat(raw_4_640.Load<uint>((min(((_7223 < shift_4_640) ? _7222 : _7223), 2147483584u) >> 2u) * 4 + 0));
                        uint _7231 = _7180 + shift_4_640;
                        uint _4263 = _4262 + 1u;
                        if (_4263 < 4096u)
                        {
                            _4262 = _4263;
                            _4264 = _4265;
                            _4266 = asuint(mad(asfloat(raw_4_640.Load<uint>((min(((_7231 < shift_4_640) ? _7180 : _7231), 2147483584u) >> 2u) * 4 + 0)), _4255, asfloat(raw_4_640.Load<uint>((min(((_7214 < shift_4_640) ? _7213 : _7214), 2147483584u) >> 2u) * 4 + 0))));
                            _4268 = asuint(mad(_7230, _4254, asfloat(raw_4_640.Load<uint>((min(((_7205 < shift_4_640) ? _7204 : _7205), 2147483584u) >> 2u) * 4 + 0))));
                            _4270 = asuint(mad(_7230, _4253, asfloat(raw_4_640.Load<uint>((min(((_7196 < shift_4_640) ? _7179 : _7196), 2147483584u) >> 2u) * 4 + 0))));
                            continue;
                        }
                        else
                        {
                            _7926 = false;
                            break;
                        }
                    }
                    else
                    {
                        _7926 = true;
                        break;
                    }
                }
                uint _7982;
                uint _7983;
                uint _7984;
                bool _9019;
                if (_7926)
                {
                    uint _4606;
                    uint _4607;
                    if ((1.0f < asfloat(_4281)) || ((1.0f < asfloat(_4282)) || (1.0f < asfloat(_4283))))
                    {
                        _4606 = _4281;
                        _4607 = _4266;
                    }
                    else
                    {
                        uint _4340 = 1420u + shift_4_640;
                        uint _4348 = asuint(asfloat(raw_4_640.Load<uint>((_4340 >> 2u) * 4 + 0)));
                        uint _4349 = 1424u + shift_4_640;
                        uint _4357 = asuint(asfloat(raw_4_640.Load<uint>((_4349 >> 2u) * 4 + 0)));
                        float _4358 = mad(_4278, 0.5f, 0.5f);
                        float _4359 = mad(_4272, 0.5f, 0.5f);
                        float _4360 = float(_4357);
                        float _4361 = float(_4348);
                        float _4363 = _4360 * _4358;
                        float _4367 = ((_4360 == 0.0f) || (_4358 == 0.0f)) ? 0.0f : _4363;
                        float _4368 = mad(_4275, 0.5f, 0.5f);
                        uint _4370 = uint(int(mad(_4360, _4358, -0.5f)));
                        float _4372 = _4361 * _4368;
                        bool _4373 = _4361 == 0.0f;
                        float _4376 = (_4373 || (_4368 == 0.0f)) ? 0.0f : _4372;
                        uint _4377 = uint(int(mad(_4361, _4359, -0.5f)));
                        float _4378 = _4361 * _4359;
                        float _4381 = (_4373 || (_4359 == 0.0f)) ? 0.0f : _4378;
                        uint _4382 = uint(int(mad(_4361, _4368, -0.5f)));
                        uint _4444;
                        uint _4537;
                        uint _4388;
                        uint _4390;
                        uint _4392;
                        uint _4394;
                        uint _4383 = 0u;
                        uint _4385 = 0u;
                        uint _4387 = 4294967295u;
                        uint _4389 = 4294967295u;
                        uint _4391 = 4294967295u;
                        uint _4393 = 0u;
                        bool _4396;
                        uint _4397;
                        bool _4398;
                        bool _4399;
                        bool _4401;
                        for (;;)
                        {
                            _4396 = _4348 <= _4382;
                            _4397 = (_4385 >> 2u) + _4377;
                            _4398 = _4357 <= _4370;
                            _4399 = _4348 <= _4397;
                            _4401 = _4396 || (_4398 || _4399);
                            uint _4440;
                            uint _4441;
                            uint _4442;
                            uint _4443;
                            if (_4401)
                            {
                                _4440 = _4387;
                                _4441 = _4389;
                                _4442 = _4391;
                                _4443 = _4393;
                            }
                            else
                            {
                                uint _7999;
                                uint _8000;
                                uint _8001;
                                uint _8002;
                                if (int(4294967295u) < int((_4370 | _4397) | _4382))
                                {
                                    float _4406 = 0.5f - _4376;
                                    float _4408 = 0.5f - _4381;
                                    float _4409 = 0.5f - _4367;
                                    float _4410 = _4406 + float(int(_4382));
                                    float _4412 = _4408 + float(int(_4397));
                                    float _4413 = _4410 * _4410;
                                    float _4416 = _4409 + float(int(_4370));
                                    float _4419 = rsqrt(mad(_4416, _4416, mad(_4412, _4412, (_4410 == 0.0f) ? 0.0f : _4413)));
                                    float _4420 = _4419 * _4416;
                                    float _4425 = clamp(((_4419 == 0.0f) || (_4416 == 0.0f)) ? 0.0f : _4420, 0.0f, 1.0f);
                                    uint _4426 = asuint(_4425);
                                    float _4427 = asfloat(_4393);
                                    bool _4428 = _4425 > _4427;
                                    _7999 = _4428 ? _4370 : _4387;
                                    _8000 = _4428 ? _4382 : _4389;
                                    _8001 = _4428 ? _4397 : _4391;
                                    _8002 = asuint((((_4426 | _4393) & 2147483647u) == 0u) ? asfloat(_4426 & _4393) : max(_4425, _4427));
                                }
                                else
                                {
                                    _7999 = _4387;
                                    _8000 = _4389;
                                    _8001 = _4391;
                                    _8002 = _4393;
                                }
                                _4440 = _7999;
                                _4441 = _8000;
                                _4442 = _8001;
                                _4443 = _8002;
                            }
                            _4444 = 1u + _4370;
                            bool _4445 = _4357 <= _4444;
                            uint _4486;
                            uint _4487;
                            uint _4488;
                            uint _4489;
                            if (_4396 || (_4399 || _4445))
                            {
                                _4486 = _4440;
                                _4487 = _4441;
                                _4488 = _4442;
                                _4489 = _4443;
                            }
                            else
                            {
                                uint _7995;
                                uint _7996;
                                uint _7997;
                                uint _7998;
                                if (int(4294967295u) < int((_4444 | _4397) | _4382))
                                {
                                    float _4452 = 0.5f - _4376;
                                    float _4454 = 0.5f - _4381;
                                    float _4455 = 0.5f - _4367;
                                    float _4456 = _4452 + float(int(_4382));
                                    float _4458 = _4454 + float(int(_4397));
                                    float _4459 = _4456 * _4456;
                                    float _4462 = _4455 + float(int(_4444));
                                    float _4465 = rsqrt(mad(_4462, _4462, mad(_4458, _4458, (_4456 == 0.0f) ? 0.0f : _4459)));
                                    float _4466 = _4465 * _4462;
                                    float _4471 = clamp(((_4465 == 0.0f) || (_4462 == 0.0f)) ? 0.0f : _4466, 0.0f, 1.0f);
                                    uint _4472 = asuint(_4471);
                                    float _4473 = asfloat(_4443);
                                    bool _4474 = _4471 > _4473;
                                    _7995 = _4474 ? _4444 : _4440;
                                    _7996 = _4474 ? _4382 : _4441;
                                    _7997 = _4474 ? _4397 : _4442;
                                    _7998 = asuint((((_4472 | _4443) & 2147483647u) == 0u) ? asfloat(_4472 & _4443) : max(_4471, _4473));
                                }
                                else
                                {
                                    _7995 = _4440;
                                    _7996 = _4441;
                                    _7997 = _4442;
                                    _7998 = _4443;
                                }
                                _4486 = _7995;
                                _4487 = _7996;
                                _4488 = _7997;
                                _4489 = _7998;
                            }
                            uint _4490 = 1u + _4382;
                            bool _4492 = _4348 <= _4490;
                            uint _4533;
                            uint _4534;
                            uint _4535;
                            uint _4536;
                            if (_4398 || (_4399 || _4492))
                            {
                                _4533 = _4486;
                                _4534 = _4487;
                                _4535 = _4488;
                                _4536 = _4489;
                            }
                            else
                            {
                                uint _7991;
                                uint _7992;
                                uint _7993;
                                uint _7994;
                                if (int(4294967295u) < int((_4370 | _4397) | _4490))
                                {
                                    float _4499 = 0.5f - _4376;
                                    float _4501 = 0.5f - _4381;
                                    float _4502 = 0.5f - _4367;
                                    float _4503 = _4499 + float(int(_4490));
                                    float _4505 = _4501 + float(int(_4397));
                                    float _4506 = _4503 * _4503;
                                    float _4509 = _4502 + float(int(_4370));
                                    float _4512 = rsqrt(mad(_4509, _4509, mad(_4505, _4505, (_4503 == 0.0f) ? 0.0f : _4506)));
                                    float _4513 = _4512 * _4509;
                                    float _4518 = clamp(((_4512 == 0.0f) || (_4509 == 0.0f)) ? 0.0f : _4513, 0.0f, 1.0f);
                                    uint _4519 = asuint(_4518);
                                    float _4520 = asfloat(_4489);
                                    bool _4521 = _4518 > _4520;
                                    _7991 = _4521 ? _4370 : _4486;
                                    _7992 = _4521 ? _4490 : _4487;
                                    _7993 = _4521 ? _4397 : _4488;
                                    _7994 = asuint((((_4519 | _4489) & 2147483647u) == 0u) ? asfloat(_4519 & _4489) : max(_4518, _4520));
                                }
                                else
                                {
                                    _7991 = _4486;
                                    _7992 = _4487;
                                    _7993 = _4488;
                                    _7994 = _4489;
                                }
                                _4533 = _7991;
                                _4534 = _7992;
                                _4535 = _7993;
                                _4536 = _7994;
                            }
                            _4537 = (_4385 + 1u) + 1u;
                            if (_4399 || (_4445 || _4492))
                            {
                                _4388 = _4533;
                                _4390 = _4534;
                                _4392 = _4535;
                                _4394 = _4536;
                            }
                            else
                            {
                                uint _7987;
                                uint _7988;
                                uint _7989;
                                uint _7990;
                                if (int(4294967295u) < int((_4444 | _4397) | _4490))
                                {
                                    float _4544 = 0.5f - _4376;
                                    float _4546 = 0.5f - _4381;
                                    float _4547 = 0.5f - _4367;
                                    float _4548 = _4544 + float(int(_4490));
                                    float _4550 = _4546 + float(int(_4397));
                                    float _4551 = _4548 * _4548;
                                    float _4554 = _4547 + float(int(_4444));
                                    float _4557 = rsqrt(mad(_4554, _4554, mad(_4550, _4550, (_4548 == 0.0f) ? 0.0f : _4551)));
                                    float _4558 = _4557 * _4554;
                                    float _4563 = clamp(((_4557 == 0.0f) || (_4554 == 0.0f)) ? 0.0f : _4558, 0.0f, 1.0f);
                                    uint _4564 = asuint(_4563);
                                    float _4565 = asfloat(_4536);
                                    bool _4566 = _4563 > _4565;
                                    _7987 = _4566 ? _4444 : _4533;
                                    _7988 = _4566 ? _4490 : _4534;
                                    _7989 = _4566 ? _4397 : _4535;
                                    _7990 = asuint((((_4564 | _4536) & 2147483647u) == 0u) ? asfloat(_4564 & _4536) : max(_4563, _4565));
                                }
                                else
                                {
                                    _7987 = _4533;
                                    _7988 = _4534;
                                    _7989 = _4535;
                                    _7990 = _4536;
                                }
                                _4388 = _7987;
                                _4390 = _7988;
                                _4392 = _7989;
                                _4394 = _7990;
                            }
                            uint _4386 = (_4537 + 1u) + 1u;
                            uint _4384 = _4383 + 1u;
                            if ((_4386 == 8u) || (_4384 >= 4096u))
                            {
                                break;
                            }
                            else
                            {
                                _4383 = _4384;
                                _4385 = _4386;
                                _4387 = _4388;
                                _4389 = _4390;
                                _4391 = _4392;
                                _4393 = _4394;
                                continue;
                            }
                        }
                        uint _7985;
                        uint _7986;
                        if (4294967295u != _4392)
                        {
                            rwbuf_5_256[min((((_4388 + (((_4348 * uint(float(_4264))) * _4348) * _4357)) + (_4357 * _4390)) + ((_4357 * _4392) * _4348)), 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                            _7985 = _4444;
                            _7986 = _4370;
                        }
                        else
                        {
                            _7985 = _4444;
                            _7986 = _4370;
                        }
                        _4606 = _7985;
                        _4607 = _7986;
                    }
                    uint slot_5_416 = asuint(asfloat(table_lists.Load<uint>(((_97 + 416u) >> 5u) << 2u)));
                    uint hslot_5_416 = min(slot_5_416, 999999u);
                    RWBuffer<float4> rwbuf_5_416 = heap_RWBuffer_float4(hslot_5_416);
                    rwbuf_5_416[min(_262, 134217727u)] = asfloat(_4236).xxxx;
                    _7982 = _4606;
                    _7983 = _4607;
                    _7984 = _4236;
                    _9019 = true;
                }
                else
                {
                    _7982 = _491;
                    _7983 = _491;
                    _7984 = _491;
                    _9019 = false;
                }
                _4623 = _7982;
                _4624 = _7983;
                _4625 = _7984;
                _7924 = _9019;
            }
            else
            {
                _4623 = _4093;
                _4624 = _4102;
                _4625 = _4104;
                _7924 = true;
            }
            if (_7924)
            {
                bool _4626 = 0u == _4114;
                bool _4627 = 1023u == _4095;
                uint _5623;
                uint _5624;
                uint _5625;
                uint _5626;
                uint _5627;
                uint _5628;
                uint _5629;
                uint _5630;
                uint _5631;
                uint slot_4_1152 = asuint(asfloat(table_lists.Load<uint>(((_117 + 1152u) >> 5u) << 2u)));
                uint hslot_4_1152 = min(slot_4_1152, 999999u);
                ByteAddressBuffer raw_4_1152 = heap_ByteAddressBuffer(hslot_4_1152);
                uint shift_4_1152 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_1152, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                if (_4626 ? false : (!_4627))
                {
                    _5623 = _657;
                    _5624 = _700;
                    _5625 = _690;
                    _5626 = _407;
                    _5627 = _409;
                    _5628 = _411;
                    _5629 = _4091;
                    _5630 = _4624;
                    _5631 = _4103;
                }
                else
                {
                    uint _5531;
                    uint _5533;
                    uint _5534;
                    uint _5535;
                    uint _5536;
                    uint _5537;
                    if (_4626)
                    {
                        uint _7973;
                        uint _7975;
                        uint _7979;
                        if (1u == (1u & (_4091 >> 14u)))
                        {
                            uint _4636 = (16383u & _4091) * 116u;
                            uint _4650 = _4636 + shift_4_416;
                            uint _7972;
                            uint _7974;
                            uint _7978;
                            if (1u == (1u & (asuint(asfloat(raw_4_416.Load<uint>((_4650 >> 2u) * 4 + 0))) >> 16u)))
                            {
                                uint _4664 = _4636 + 12u;
                                uint _4678 = _4664 + shift_4_416;
                                uint _4689 = _4636 + 16u;
                                uint _4690 = _4689 + shift_4_416;
                                uint _4701 = min(((asuint(asfloat(raw_4_416.Load<uint>((_4678 >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                uint _4703 = _4701;
                                uint _4707 = min((min(_4701, 2097151u) << 2u), 2147483584u);
                                uint _4714 = asuint(asfloat(view_shifts.Load<uint>((_4707 >> 2u) * 4 + 0))) >> 2u;
                                float2 _4721 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_4703)).Load<uint>(_4714 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_4703)).Load<uint>((_4714 + 1u) * 4 + 0)));
                                uint _4731 = ((asuint(_4721.x) << 4u) & 2097136u) | 12u;
                                uint _4734 = _4731 + (262140u & (_4091 >> 13u));
                                uint _4739 = asuint(asfloat(view_shifts.Load<uint>((_4707 >> 2u) * 4 + 0)));
                                uint _4740 = _4734 + _4739;
                                uint _4748 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4703)).Load<uint>((_4740 >> 2u) * 4 + 0)));
                                uint _4757 = asuint(asfloat(view_shifts.Load<uint>((_4707 >> 2u) * 4 + 0)));
                                uint _4758 = 12u + (32752u & (_4748 >> 17u));
                                uint _4759 = _4758 + _4757;
                                uint _4763 = _4759 >> 2u;
                                float2 _4770 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_4703)).Load<uint>(_4763 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_4703)).Load<uint>((_4763 + 1u) * 4 + 0)));
                                uint _4784 = (_4731 + (asuint(_4721.y) << 2u)) + ((((asuint(_4770.x) << 2u) & 65536u) | (65535u & asuint(_4770.y))) << 1u);
                                uint _4786 = _4784 + (254u & (_4748 << 1u));
                                uint _4787 = 2147483644u & _4786;
                                uint _4793 = asuint(asfloat(view_shifts.Load<uint>((_4707 >> 2u) * 4 + 0)));
                                uint _4794 = _4787 + _4793;
                                uint _4802 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4703)).Load<uint>((min(_4794, 2147483584u) >> 2u) * 4 + 0)));
                                uint _4809 = _4784 + (254u & (_4748 >> 6u));
                                uint _4812 = 2147483644u & _4809;
                                uint _4817 = asuint(asfloat(view_shifts.Load<uint>((_4707 >> 2u) * 4 + 0)));
                                uint _4818 = _4812 + _4817;
                                uint _4826 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4703)).Load<uint>((min(_4818, 2147483584u) >> 2u) * 4 + 0)));
                                uint _4833 = _4784 + (254u & (_4748 >> 13u));
                                uint _4835 = 2147483644u & _4833;
                                uint _4841 = asuint(asfloat(view_shifts.Load<uint>((_4707 >> 2u) * 4 + 0)));
                                uint _4842 = _4835 + _4841;
                                uint _4850 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4703)).Load<uint>((min(_4842, 2147483584u) >> 2u) * 4 + 0)));
                                uint _4851 = _4636 + 108u;
                                uint _4866 = _4851 + shift_4_416;
                                uint _4879 = asuint(asfloat(raw_4_416.Load<uint>((_4866 >> 2u) * 4 + 0))) * 48u;
                                uint _4893 = _4879 + shift_4_1152;
                                uint _4911 = min(((asuint(asfloat(raw_4_416.Load<uint>((_4690 >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                uint _4912 = _4911;
                                uint _4916 = min((min(_4911, 2097151u) << 2u), 2147483584u);
                                uint _4921 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                uint _4922 = 12u + _4921;
                                uint _4930 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_4922 >> 2u) * 4 + 0)));
                                uint _4932 = _4930 >> 7u;
                                uint _4933 = 15u & _4930;
                                uint _4936 = 33554428u & _4932;
                                bool _4938 = 2u == _4933;
                                uint _4940 = ((60u & (_4930 >> 3u)) << 8u) >> 8u;
                                uint _4942 = (((1u == (1u & (_4786 >> 1u))) ? (_4802 >> 16u) : (65535u & _4802)) << 8u) >> 8u;
                                uint _4944 = (_4940 * _4942) + _4936;
                                uint _4966;
                                uint _4967;
                                if (_4938)
                                {
                                    uint _4949 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                    uint _4950 = _4944 + _4949;
                                    uint _4954 = _4950 >> 2u;
                                    float2 _4961 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>(_4954 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_4954 + 1u) * 4 + 0)));
                                    _4966 = asuint(_4961.x);
                                    _4967 = asuint(_4961.y);
                                }
                                else
                                {
                                    _4966 = _4932;
                                    _4967 = _4933;
                                }
                                uint _5023;
                                uint _5024;
                                uint _5025;
                                uint _5026;
                                if (_4938)
                                {
                                    _5023 = _4966;
                                    _5024 = _4967;
                                    _5025 = _4103;
                                    _5026 = _4625;
                                }
                                else
                                {
                                    uint _4972 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                    uint _4973 = 124u + _4972;
                                    float _4981 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_4973 >> 2u) * 4 + 0));
                                    uint _4986 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                    uint _4987 = _4944 + _4986;
                                    uint _4995 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_4987 >> 2u) * 4 + 0)));
                                    float _5000 = float(int(uint(int((_4995 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5002 = max(_5000, -1.0f);
                                    float _5009 = float(int(uint(int(((_4995 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5010 = max(_5009, -1.0f);
                                    float _5012 = _5002 * _4981;
                                    bool _5014 = _4981 == 0.0f;
                                    float _5018 = _5010 * _4981;
                                    _5023 = asuint(((_5002 == 0.0f) || _5014) ? 0.0f : _5012);
                                    _5024 = asuint(((_5010 == 0.0f) || _5014) ? 0.0f : _5018);
                                    _5025 = asuint(_5002);
                                    _5026 = asuint(_5010);
                                }
                                uint _5028 = (((1u == (1u & (_4809 >> 1u))) ? (_4826 >> 16u) : (65535u & _4826)) << 8u) >> 8u;
                                uint _5030 = (_4940 * _5028) + _4936;
                                uint _5052;
                                uint _5053;
                                if (_4938)
                                {
                                    uint _5035 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                    uint _5036 = _5030 + _5035;
                                    uint _5040 = _5036 >> 2u;
                                    float2 _5047 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>(_5040 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_5040 + 1u) * 4 + 0)));
                                    _5052 = asuint(_5047.x);
                                    _5053 = asuint(_5047.y);
                                }
                                else
                                {
                                    _5052 = _5025;
                                    _5053 = _5026;
                                }
                                uint _5106;
                                uint _5107;
                                uint _5108;
                                if (_4938)
                                {
                                    _5106 = _4623;
                                    _5107 = _5052;
                                    _5108 = _5053;
                                }
                                else
                                {
                                    uint _5058 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                    uint _5059 = 124u + _5058;
                                    float _5066 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_5059 >> 2u) * 4 + 0));
                                    uint _5072 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                    uint _5073 = _5030 + _5072;
                                    uint _5081 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_5073 >> 2u) * 4 + 0)));
                                    float _5086 = float(int(uint(int((_5081 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5087 = max(_5086, -1.0f);
                                    float _5093 = float(int(uint(int(((_5081 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5094 = max(_5093, -1.0f);
                                    float _5095 = _5087 * _5066;
                                    bool _5097 = _5066 == 0.0f;
                                    float _5101 = _5094 * _5066;
                                    _5106 = asuint(_5066);
                                    _5107 = asuint(((_5087 == 0.0f) || _5097) ? 0.0f : _5095);
                                    _5108 = asuint(((_5094 == 0.0f) || _5097) ? 0.0f : _5101);
                                }
                                float _5111 = asfloat(_5107) + asfloat(_5023);
                                float _5114 = asfloat(_5108) + asfloat(_5024);
                                uint _5116 = (((1u == (1u & (_4833 >> 1u))) ? (_4850 >> 16u) : (65535u & _4850)) << 8u) >> 8u;
                                uint _5118 = (_4940 * _5116) + _4936;
                                uint _5140;
                                uint _5141;
                                if (_4938)
                                {
                                    uint _5123 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                    uint _5124 = _5118 + _5123;
                                    uint _5128 = _5124 >> 2u;
                                    float2 _5135 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>(_5128 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_5128 + 1u) * 4 + 0)));
                                    _5140 = asuint(_5135.x);
                                    _5141 = asuint(_5135.y);
                                }
                                else
                                {
                                    _5140 = _5030;
                                    _5141 = _5106;
                                }
                                uint _5193;
                                uint _5194;
                                if (_4938)
                                {
                                    _5193 = _5140;
                                    _5194 = _5141;
                                }
                                else
                                {
                                    uint _5146 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                    uint _5147 = 124u + _5146;
                                    float _5154 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_5147 >> 2u) * 4 + 0));
                                    uint _5159 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                    uint _5160 = _5118 + _5159;
                                    uint _5168 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_5160 >> 2u) * 4 + 0)));
                                    float _5173 = float(int(uint(int((_5168 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5174 = max(_5173, -1.0f);
                                    float _5180 = float(int(uint(int(((_5168 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5181 = max(_5180, -1.0f);
                                    float _5182 = _5174 * _5154;
                                    bool _5184 = _5154 == 0.0f;
                                    float _5188 = _5181 * _5154;
                                    _5193 = asuint(((_5174 == 0.0f) || _5184) ? 0.0f : _5182);
                                    _5194 = asuint(((_5181 == 0.0f) || _5184) ? 0.0f : _5188);
                                }
                                uint _5195 = _4636 + 52u;
                                uint _5209 = _5195 + shift_4_416;
                                float _5226 = _5114 + asfloat(_5194);
                                float _5228 = _5111 + asfloat(_5193);
                                float _5229 = 0.3333333432674407958984375f * _5226;
                                float _5233 = 0.3333333432674407958984375f * _5228;
                                float4 _5245 = heap_Texture2D_float4(NonUniformResourceIndex(min(((asuint(asfloat(raw_4_416.Load<uint>((min(_5209, 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u))).SampleLevel(_63, float2((_5228 == 0.0f) ? 0.0f : _5233, (_5226 == 0.0f) ? 0.0f : _5229), 0.0f);
                                float _5247 = _5245.x;
                                float _5248 = _5245.y;
                                float _5249 = _5245.z;
                                uint _5250 = (65535u & asuint(asfloat(raw_4_1152.Load<uint>((min(((_4893 < shift_4_1152) ? _4879 : _4893), 2147483584u) >> 2u) * 4 + 0)))) * 8u;
                                uint slot_4_928 = asuint(asfloat(table_lists.Load<uint>(((_117 + 928u) >> 5u) << 2u)));
                                uint shift_4_928 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_928, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _5264 = _5250 + shift_4_928;
                                uint hslot_4_928 = min(slot_4_928, 999999u);
                                ByteAddressBuffer raw_4_928 = heap_ByteAddressBuffer(hslot_4_928);
                                float _5273 = asfloat(raw_4_928.Load<uint>((_5264 >> 2u) * 4 + 0));
                                uint _5306;
                                if (0.0f > _5273)
                                {
                                    uint _5276 = _4636 + 112u;
                                    uint _5291 = _5276 + shift_4_416;
                                    _5306 = asuint(spvUnpackHalf2x16(asuint(asfloat(raw_4_416.Load<uint>((_5291 >> 2u) * 4 + 0))) & 65535u).x);
                                }
                                else
                                {
                                    _5306 = asuint(_5273);
                                }
                                uint _5311 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                uint _5312 = 4u + _5311;
                                uint _5320 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_5312 >> 2u) * 4 + 0)));
                                uint _5324 = 33554428u & (_5320 >> 7u);
                                uint _5326 = ((60u & (_5320 >> 3u)) << 8u) >> 8u;
                                uint _5328 = (_5326 * _4942) + _5324;
                                uint _5333 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                uint _5334 = _5328 + _5333;
                                uint _5347 = (_5326 * _5028) + _5324;
                                uint _5352 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                uint _5353 = _5347 + _5352;
                                uint _5366 = (_5326 * _5116) + _5324;
                                uint _5371 = asuint(asfloat(view_shifts.Load<uint>((_4916 >> 2u) * 4 + 0)));
                                uint _5372 = _5366 + _5371;
                                uint _5381 = _4636 + 60u;
                                uint _5395 = _5381 + shift_4_416;
                                uint _5409 = asuint(asfloat(raw_4_416.Load<uint>((_5395 >> 2u) * 4 + 0))) << 5u;
                                uint _5413;
                                // The lane's own texture (on the console a waterfall loop over the wave's textures).
                                {
                                    uint _5414 = _5409;
                                    uint _5422_dummy_parameter;
                                    uint _5423 = spvTextureSize(heap_Texture1D_float4(NonUniformResourceIndex(min((_5414 >> 5u), 606782u))), 0u, _5422_dummy_parameter) - 1u;
                                    _5413 = ((_5423 << 30u) >> 30u) | (((_5423 >> 2u) & 16383u) << 2u);
                                }
                                uint _5451;
                                // The lane's own texture (on the console a waterfall loop over the wave's textures).
                                {
                                    uint _5438 = _5409;
                                    uint _5445;
                                    spvTextureSize(heap_Texture1D_float4(NonUniformResourceIndex(min((_5438 >> 5u), 606782u))), 0u, _5445);
                                    _5451 = ((2147487660u | ((_5445 - 1u) << 16u)) >> 12u) & 15u;
                                }
                                uint _5455 = (1u + ((_5413 << 16u) >> 16u)) >> (_5451 & 31u);
                                uint _5456 = _5455 & 7u;
                                uint _5458 = uint(asfloat(_5306));
                                float _5459 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_5334 >> 2u) * 4 + 0))) >> 16u) & 255u);
                                uint _5464 = _5455 >> ((8u - _5456) & 31u);
                                uint _5468 = ((_5458 >= _5464) ? (4294967295u + _5464) : _5458) * (256u >> (_5456 & 31u));
                                uint _5473 = min((_5409 >> 5u), 606782u);
                                float4 _5476 = heap_Texture1D_float4(NonUniformResourceIndex(_5473)).Load(int2(_5468 + uint(_5459), 0u));
                                float _5480 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_5353 >> 2u) * 4 + 0))) >> 16u) & 255u);
                                float4 _5483 = heap_Texture1D_float4(NonUniformResourceIndex(_5473)).Load(int2(_5468 + uint(_5480), 0u));
                                float _5487 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4912)).Load<uint>((_5372 >> 2u) * 4 + 0))) >> 16u) & 255u);
                                float _5488 = _5483.y + _5476.y;
                                float _5489 = _5483.z + _5476.z;
                                float _5491 = _5483.x + _5476.x;
                                float4 _5493 = heap_Texture1D_float4(NonUniformResourceIndex(_5473)).Load(int2(_5468 + uint(_5487), 0u));
                                float _5497 = _5491 + _5493.x;
                                float _5498 = _5488 + _5493.y;
                                float _5499 = _5489 + _5493.z;
                                float _5500 = 0.3333333432674407958984375f * _5247;
                                float _5502 = (_5247 == 0.0f) ? 0.0f : _5500;
                                float _5503 = 0.3333333432674407958984375f * _5248;
                                float _5505 = (_5248 == 0.0f) ? 0.0f : _5503;
                                float _5506 = 0.3333333432674407958984375f * _5249;
                                float _5508 = (_5249 == 0.0f) ? 0.0f : _5506;
                                float _5509 = _5502 * _5497;
                                float _5515 = _5505 * _5498;
                                float _5521 = _5508 * _5499;
                                _7972 = asuint(((_5508 == 0.0f) || (_5499 == 0.0f)) ? 0.0f : _5521);
                                _7974 = asuint(((_5505 == 0.0f) || (_5498 == 0.0f)) ? 0.0f : _5515);
                                _7978 = asuint(((_5502 == 0.0f) || (_5497 == 0.0f)) ? 0.0f : _5509);
                            }
                            else
                            {
                                _7972 = 1065353216u;
                                _7974 = 1065353216u;
                                _7978 = 1065353216u;
                            }
                            _7973 = _7972;
                            _7975 = _7974;
                            _7979 = _7978;
                        }
                        else
                        {
                            _7973 = 1065353216u;
                            _7975 = 1065353216u;
                            _7979 = 1065353216u;
                        }
                        _5531 = 0u;
                        _5533 = _7973;
                        _5534 = _7975;
                        _5535 = 1176256512u;
                        _5536 = _7979;
                        _5537 = 32768u;
                    }
                    else
                    {
                        _5531 = 128u;
                        _5533 = 0u;
                        _5534 = 0u;
                        _5535 = 0u;
                        _5536 = 0u;
                        _5537 = 0u;
                    }
                    float _5548 = max(0.0322580635547637939453125f, asfloat(_5533));
                    float _5556 = max(0.0322580635547637939453125f, asfloat(_5534));
                    float _5564 = max(0.0322580635547637939453125f, asfloat(_5536));
                    uint _5579 = (_262 << 6u) + _142;
                    float _5580 = 31.0f * _5548;
                    float _5584 = 31.0f * _5556;
                    float _5587 = 31.0f * _5564;
                    uint _5595 = (uint(_5584) << 5u) | uint(_5587);
                    uint _5600 = (_5579 << 2u) + (_5579 << 1u);
                    uint _5601 = 255u & _5595;
                    uint _5603 = ((((uint(_5580) << 10u) | _5537) | _5595) >> 8u) & 255u;
                    uint slot_5_320 = asuint(asfloat(table_lists.Load<uint>(((_97 + 320u) >> 5u) << 2u)));
                    uint hslot_5_320 = min(slot_5_320, 999999u);
                    RWBuffer<float4> rwbuf_5_320 = heap_RWBuffer_float4(hslot_5_320);
                    rwbuf_5_320[min(_5600, 134217727u)] = 0.0f.xxxx;
                    uint _5606 = 5u + _5600;
                    uint _5607 = 4u + _5600;
                    uint _5608 = 3u + _5600;
                    uint _5610 = 1u | _5600;
                    rwbuf_5_320[min(_5610, 134217727u)] = 0.0f.xxxx;
                    rwbuf_5_320[min((2u + _5600), 134217727u)] = asfloat(_5601).xxxx;
                    rwbuf_5_320[min(_5608, 134217727u)] = asfloat(_5603).xxxx;
                    rwbuf_5_320[min(_5607, 134217727u)] = 0.0f.xxxx;
                    rwbuf_5_320[min(_5606, 134217727u)] = 0.0f.xxxx;
                    _5623 = _5531;
                    _5624 = _5606;
                    _5625 = _5607;
                    _5626 = _5535;
                    _5627 = _5610;
                    _5628 = _5608;
                    _5629 = _5601;
                    _5630 = 0u;
                    _5631 = _5603;
                }
                uint _6887;
                uint _6888;
                uint _6889;
                uint _6890;
                bool _7928;
                if (_4626 || _4627)
                {
                    _6887 = _5623;
                    _6888 = _5626;
                    _6889 = _5628;
                    _6890 = _5630;
                    _7928 = true;
                }
                else
                {
                    uint _5633 = 16383u & _5631;
                    uint _5634 = _5633 * 116u;
                    uint _5648 = _5634 + shift_4_416;
                    uint _5658 = asuint(asfloat(raw_4_416.Load<uint>((_5648 >> 2u) * 4 + 0)));
                    if (4290772992u > _5658)
                    {
                        uint _5682 = _5633 * 4u;
                        uint slot_5_384 = asuint(asfloat(table_lists.Load<uint>(((_97 + 384u) >> 5u) << 2u)));
                        uint shift_5_384 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_5_384, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _5683 = _5682 + shift_5_384;
                        uint _5689;
                        uint hslot_5_384 = min(slot_5_384, 999999u);
                        RWByteAddressBuffer rwraw_5_384 = heap_RWByteAddressBuffer(hslot_5_384);
                        rwraw_5_384.InterlockedAdd((_5683 >> 2u) * 4 + 0, 1u, _5689);
                    }
                    uint _6298;
                    bool _7930;
                    if (0u == _4096)
                    {
                        _67[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                        float _5701 = asfloat(_5627);
                        float _5702 = asfloat(_5626);
                        float _5703 = asfloat(_5628);
                        float _5704 = asfloat(_5625);
                        float _5705 = asfloat(_5624);
                        float _5706 = asfloat(_5623);
                        bool _5736 = (((((!(isnan(_5701) || isnan(_5701))) && (!(isnan(_5702) || isnan(_5702)))) && (!(isnan(_5703) || isnan(_5703)))) && (!(isnan(_5704) || isnan(_5704)))) && (!(isnan(_5705) || isnan(_5705)))) && (!(isnan(_5706) || isnan(_5706)));
                        if (_5736)
                        {
                            RayDesc _23ident = {float3(_5701, _5702, _5703), 0.0f, float3(_5704, _5705, _5706), 10000.0f};
                            // Site 7 (console entry 0x7050): structure view 2, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0xff; its candidate body runs in the Proceed() loop.
                            _5707.TraceRayInline(_54, 2u, 255u, _23ident);
                        }
                        uint _5741;
                        _5741 = 1176256512u;
                        uint _5742;
                        uint site7_count = 0u;
                        uint site7_cap = 0u;
                        for (;;)
                        {
                            bool _5744;
                            if (_5736)
                            {
                                bool _5743 = _5707.Proceed();
                                _5744 = _5743;
                            }
                            else
                            {
                                _5744 = false;
                            }
                            if (!(0u != uint(_5744)))
                            {
                                break;
                            }
                            // The title's stop (console 0x720c-0x7214): the count reaching 0xffffffff ends the walk
                            // with the cap flag all ones.
                            site7_count = site7_count + 1u;
                            if (site7_count == 4294967295u)
                            {
                                _5707.Abort();
                                site7_cap = 4294967295u;
                                break;
                            }
                            float _6872 = _5707.CandidateTriangleRayT();
                            bool _6873 = _5707.CandidateTriangleFrontFace();
                            uint _6875 = _6873 ? 254u : 255u;
                            uint _6878 = _5741 | asuint(_6872);
                            _5742 = (254u == _6875) ? asuint(((_6878 & 2147483647u) == 0u) ? asfloat(_6878) : min(asfloat(_5741), _6872)) : _5741;
                            if (_6875 != 254u)
                            {
                                _5707.CommitNonOpaqueTriangleHit();
                            }
                            _5741 = _5742;
                        }
                        uint _7968;
                        bool _9025;
                        {
                            bool _5750;
                            float _5751;
                            if (_5736)
                            {
                                uint _5747 = _5707.CommittedStatus();
                                float _5749 = _5707.CommittedRayT();
                                _5750 = _5747 == 1u;
                                _5751 = _5749;
                            }
                            else
                            {
                                _5750 = false;
                                _5751 = 0.0f;
                            }
                            uint _5753 = uint(_5750);
                            uint _5781;
                            // The walk's cap flag counts as a hit (0x77d8, 0x77fc).
                            if (!((4294967295u == site7_cap) || (0u != ((0u != _5753) ? ((4u > (4u & _5753)) ? 1u : 2u) : 0u))))
                            {
                                _5781 = 0u;
                            }
                            else
                            {
                                float _5762 = asfloat(_4113);
                                float _5763 = asfloat(_5741);
                                bool _5764 = _5762 > _5763;
                                float _5765 = asfloat(_5750 ? asuint(_5751) : 1176256512u);
                                bool _5766 = _5762 < _5765;
                                bool _5768 = _5764 ? (!_5766) : true;
                                float _5769 = (-0.100000001490116119384765625f) + _5762;
                                bool _5776 = (_5765 < _5763) && (_5765 >= asfloat(_5768 ? asuint(_5769) : 4294967295u));
                                _5781 = _5768 ? ((_5764 ? (_5766 ? false : _5776) : _5776) ? 4294967295u : 0u) : 4294967295u;
                            }
                            bool _5782 = 4294967295u == _5781;
                            uint _6268;
                            if (_5782)
                            {
                                _6268 = uint(_5782);
                            }
                            else
                            {
                                uint _5784 = _5634 + 4u;
                                uint _5798 = _5784 + shift_4_416;
                                uint _6265;
                                if (1u == (1u & (asuint(asfloat(raw_4_416.Load<uint>((_5798 >> 2u) * 4 + 0))) >> 10u)))
                                {
                                    uint _5854 = ((32767u & _4098) * 64u) + 48u;
                                    uint slot_5_160 = asuint(asfloat(table_lists.Load<uint>(((_97 + 160u) >> 5u) << 2u)));
                                    uint shift_5_160 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_5_160, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _5855 = _5854 + shift_5_160;
                                    uint hslot_5_160 = min(slot_5_160, 999999u);
                                    ByteAddressBuffer raw_5_160 = heap_ByteAddressBuffer(hslot_5_160);
                                    uint _5865 = (asuint(asfloat(raw_5_160.Load<uint>((_5855 >> 2u) * 4 + 0))) >> 10u) & 8191u;
                                    uint _5867 = _5865 * 68u;
                                    uint _5869 = _5867 + 20u;
                                    uint slot_4_32 = asuint(asfloat(table_lists.Load<uint>(((_117 + 32u) >> 5u) << 2u)));
                                    uint shift_4_32 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_32, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _5871 = _5869 + shift_4_32;
                                    uint hslot_4_32 = min(slot_4_32, 999999u);
                                    ByteAddressBuffer raw_4_32 = heap_ByteAddressBuffer(hslot_4_32);
                                    uint _5879 = asuint(asfloat(raw_4_32.Load<uint>((_5871 >> 2u) * 4 + 0)));
                                    uint _5880 = _5867 + 48u;
                                    uint _5881 = _5880 + shift_4_32;
                                    uint _5889 = asuint(asfloat(raw_4_32.Load<uint>((_5881 >> 2u) * 4 + 0)));
                                    bool _5890 = int(4294967295u) < int(_5879);
                                    bool _5891 = 0u != _5889;
                                    uint _6233;
                                    uint _6234;
                                    if (_5890 ? (!_5891) : true)
                                    {
                                        _6233 = _5889;
                                        _6234 = _5865;
                                    }
                                    else
                                    {
                                        uint _5894 = _5634 + 12u;
                                        uint _5908 = _5894 + shift_4_416;
                                        uint _5919 = _5634 + 16u;
                                        uint _5920 = _5919 + shift_4_416;
                                        uint _5940 = min(((asuint(asfloat(raw_4_416.Load<uint>((_5908 >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                        uint _5941 = _5940;
                                        uint _5945 = min((min(_5940, 2097151u) << 2u), 2147483584u);
                                        uint _5952 = asuint(asfloat(view_shifts.Load<uint>((_5945 >> 2u) * 4 + 0))) >> 2u;
                                        float2 _5959 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_5941)).Load<uint>(_5952 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_5941)).Load<uint>((_5952 + 1u) * 4 + 0)));
                                        uint _5966 = ((asuint(_5959.x) << 4u) & 2097136u) | 12u;
                                        uint _5968 = (_4097 << 2u) + _5966;
                                        uint _5973 = asuint(asfloat(view_shifts.Load<uint>((_5945 >> 2u) * 4 + 0)));
                                        uint _5974 = _5968 + _5973;
                                        uint _5982 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5941)).Load<uint>((min(((_5974 < _5973) ? _5968 : _5974), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _5989 = asuint(asfloat(view_shifts.Load<uint>((_5945 >> 2u) * 4 + 0)));
                                        uint _5990 = 12u + (32752u & (_5982 >> 17u));
                                        uint _5991 = _5990 + _5989;
                                        uint _5995 = _5991 >> 2u;
                                        float2 _6002 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_5941)).Load<uint>(_5995 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_5941)).Load<uint>((_5995 + 1u) * 4 + 0)));
                                        uint _6017 = (((asuint(_5959.y) << 2u) + _5966) + (254u & (_5982 << 1u))) + ((((asuint(_6002.x) << 2u) & 65536u) | (65535u & asuint(_6002.y))) << 1u);
                                        uint _6018 = 2147483644u & _6017;
                                        uint _6023 = asuint(asfloat(view_shifts.Load<uint>((_5945 >> 2u) * 4 + 0)));
                                        uint _6024 = _6018 + _6023;
                                        uint _6032 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5941)).Load<uint>((min(_6024, 2147483584u) >> 2u) * 4 + 0)));
                                        uint _6034 = (_5879 * 48u) + 12u;
                                        uint _6048 = _6034 + shift_4_1152;
                                        uint _6071 = min(((asuint(asfloat(raw_4_416.Load<uint>((_5920 >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                        uint _6072 = _6071;
                                        uint _6076 = min((min(_6071, 2097151u) << 2u), 2147483584u);
                                        uint _6081 = asuint(asfloat(view_shifts.Load<uint>((_6076 >> 2u) * 4 + 0)));
                                        uint _6082 = 4u + _6081;
                                        uint _6090 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_6072)).Load<uint>((_6082 >> 2u) * 4 + 0)));
                                        uint _6100 = ((((60u & (_6090 >> 3u)) << 8u) >> 8u) * ((((_5890 && (_5891 && (1u == (1u & (_6017 >> 1u))))) ? (_6032 >> 16u) : (65535u & _6032)) << 8u) >> 8u)) + (33554428u & (_6090 >> 7u));
                                        uint _6105 = asuint(asfloat(view_shifts.Load<uint>((_6076 >> 2u) * 4 + 0)));
                                        uint _6106 = _6100 + _6105;
                                        uint _6121 = min(((_5889 << 5u) >> 5u), 606782u);
                                        uint _6122 = _6121;
                                        uint _6126 = min((min(_6121, 2097151u) << 2u), 2147483584u);
                                        uint _6131 = asuint(asfloat(view_shifts.Load<uint>((_6126 >> 2u) * 4 + 0)));
                                        uint _6137 = uint(float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_6072)).Load<uint>((_6106 >> 2u) * 4 + 0))) >> 24u) & 255u)) * asuint(asfloat(view_strides.Load<uint>((_6126 >> 2u) * 4 + 0)));
                                        uint _6138 = _6137 + _6131;
                                        uint _6146 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_6122)).Load<uint>((min(((_6138 < _6131) ? _6137 : _6138), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _6148 = ((asuint(asfloat(raw_4_1152.Load<uint>((min(((_6048 < shift_4_1152) ? _6034 : _6048), 2147483584u) >> 2u) * 4 + 0))) >> 16u) * 32u) + 24u;
                                        uint slot_4_192 = asuint(asfloat(table_lists.Load<uint>(((_117 + 192u) >> 5u) << 2u)));
                                        uint shift_4_192 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_192, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _6162 = _6148 + shift_4_192;
                                        uint _6182 = asuint(asfloat(view_shifts.Load<uint>((_6126 >> 2u) * 4 + 0)));
                                        uint _6188 = 256u * asuint(asfloat(view_strides.Load<uint>((_6126 >> 2u) * 4 + 0)));
                                        uint _6189 = _6188 + _6182;
                                        uint _6201 = ((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_6122)).Load<uint>((min(((_6189 < _6182) ? _6188 : _6189), 2147483584u) >> 2u) * 4 + 0))) + ((_5890 && (_5891 && (256u > _6146))) ? _6146 : 0u)) * 100u) + 48u;
                                        uint slot_4_1088 = asuint(asfloat(table_lists.Load<uint>(((_117 + 1088u) >> 5u) << 2u)));
                                        uint shift_4_1088 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_1088, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _6215 = _6201 + shift_4_1088;
                                        uint hslot_4_1088 = min(slot_4_1088, 999999u);
                                        ByteAddressBuffer raw_4_1088 = heap_ByteAddressBuffer(hslot_4_1088);
                                        uint hslot_4_192 = min(slot_4_192, 999999u);
                                        ByteAddressBuffer raw_4_192 = heap_ByteAddressBuffer(hslot_4_192);
                                        _6233 = (_5890 && (_5891 && (1u == (1u & ((asuint(asfloat(raw_4_192.Load<uint>((_6162 >> 2u) * 4 + 0))) >> 17u) & (asuint(asfloat(raw_4_1088.Load<uint>((min(((_6215 < shift_4_1088) ? _6201 : _6215), 2147483584u) >> 2u) * 4 + 0))) >> 3u)))))) ? 4294967295u : 0u;
                                        _6234 = 256u;
                                    }
                                    uint _7969;
                                    if (_5890 && _5891)
                                    {
                                        _7969 = _6233;
                                    }
                                    else
                                    {
                                        uint _6237 = (_6234 * 68u) + 8u;
                                        uint _6251 = _6237 + shift_4_32;
                                        bool _6261 = 0.0f < asfloat(raw_4_32.Load<uint>((_6251 >> 2u) * 4 + 0));
                                        _7969 = (_5890 ? (_5891 ? false : _6261) : _6261) ? 4294967295u : 0u;
                                    }
                                    _6265 = _7969;
                                }
                                else
                                {
                                    _6265 = 0u;
                                }
                                _6268 = uint(4294967295u == _6265);
                            }
                            uint _7967;
                            if (0u != _6268)
                            {
                                uint _6290 = _262 * 4u;
                                uint slot_5_352 = asuint(asfloat(table_lists.Load<uint>(((_97 + 352u) >> 5u) << 2u)));
                                uint shift_5_352 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_5_352, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _6291 = _6290 + shift_5_352;
                                uint _6297;
                                uint hslot_5_352 = min(slot_5_352, 999999u);
                                RWByteAddressBuffer rwraw_5_352 = heap_RWByteAddressBuffer(hslot_5_352);
                                rwraw_5_352.InterlockedAdd((min(((_6291 < shift_5_352) ? _6290 : _6291), 2147483584u) >> 2u) * 4 + 0, 1u, _6297);
                                _7967 = _6268;
                            }
                            else
                            {
                                _7967 = 0u;
                            }
                            _7968 = _7967;
                            _9025 = true;
                        }
                        _6298 = _7968;
                        _7930 = _9025;
                    }
                    else
                    {
                        _6298 = 0u;
                        _7930 = true;
                    }
                    uint _7938;
                    uint _7942;
                    uint _7946;
                    uint _7950;
                    bool _9023;
                    if (_7930)
                    {
                        uint _6314 = 1588u + shift_4_640;
                        uint _6322 = 1592u + shift_4_640;
                        uint _6330 = 1596u + shift_4_640;
                        uint _6338 = 1600u + shift_4_640;
                        float _6345 = asfloat(raw_4_640.Load<uint>((_6338 >> 2u) * 4 + 0));
                        uint _6346 = 1680u + shift_4_640;
                        float _6354 = asfloat(_4113);
                        float _6355 = asfloat(_5625);
                        float _6358 = asfloat(_5624);
                        float _6361 = asfloat(_5623);
                        float _6366 = mad(-0.25f, _6355, mad(_6354, _6355, asfloat(_5627)));
                        float _6367 = mad(-0.25f, _6358, mad(_6354, _6358, asfloat(_5626)));
                        float _6368 = mad(-0.25f, _6361, mad(_6354, _6361, asfloat(_5628)));
                        uint _6371 = asuint(mad(_6345, _6367, asfloat(raw_4_640.Load<uint>((_6322 >> 2u) * 4 + 0))));
                        uint _6373 = asuint(mad(asfloat(raw_4_640.Load<uint>((_6346 >> 2u) * 4 + 0)), _6368, asfloat(raw_4_640.Load<uint>((_6330 >> 2u) * 4 + 0))));
                        uint _6375 = asuint(mad(_6345, _6366, asfloat(raw_4_640.Load<uint>((_6314 >> 2u) * 4 + 0))));
                        uint slot_5_448 = asuint(asfloat(table_lists.Load<uint>(((_97 + 448u) >> 5u) << 2u)));
                        uint hslot_5_448 = min(slot_5_448, 999999u);
                        RWBuffer<float4> rwbuf_5_448 = heap_RWBuffer_float4(hslot_5_448);
                        rwbuf_5_448[min(((_262 << 6u) + _142), 134217727u)] = asfloat(_5629).xxxx;
                        uint _6395;
                        _6395 = 0u;
                        bool _7934;
                        uint _6393 = 0u;
                        uint _6397 = _6371;
                        uint _6399 = _6375;
                        uint _6401 = _6373;
                        float _6403;
                        float _6406;
                        float _6409;
                        uint _6412;
                        uint _6413;
                        uint _6414;
                        bool _6417;
                        for (;;)
                        {
                            _6403 = asfloat(_6399);
                            _6406 = asfloat(_6397);
                            _6409 = asfloat(_6401);
                            _6412 = 2147483647u & _6399;
                            _6413 = 2147483647u & _6397;
                            _6414 = 2147483647u & _6401;
                            _6417 = (abs(_6403) >= 1.0f) ? false : ((abs(_6406) >= 1.0f) ? false : (!(abs(_6409) >= 1.0f)));
                            uint _6445;
                            if (_6417)
                            {
                                _6445 = 0u;
                            }
                            else
                            {
                                uint _6433 = 1840u + shift_4_640;
                                _6445 = ((asuint(asfloat(raw_4_640.Load<uint>((_6433 >> 2u) * 4 + 0))) + 4294967295u) > _6395) ? 4294967295u : 0u;
                            }
                            if (4294967295u == _6445)
                            {
                                uint _6396 = _6395 + 1u;
                                uint _6807 = _6396 << 4u;
                                uint _6808 = _6807 + 1588u;
                                uint _6809 = _6807 + 1680u;
                                uint _6825 = _6808 + shift_4_640;
                                uint _6833 = _6808 + 4u;
                                uint _6834 = _6833 + shift_4_640;
                                uint _6842 = _6808 + 8u;
                                uint _6843 = _6842 + shift_4_640;
                                uint _6851 = _6808 + 12u;
                                uint _6852 = _6851 + shift_4_640;
                                float _6859 = asfloat(raw_4_640.Load<uint>((min(((_6852 < shift_4_640) ? _6851 : _6852), 2147483584u) >> 2u) * 4 + 0));
                                uint _6860 = _6809 + shift_4_640;
                                uint _6394 = _6393 + 1u;
                                if (_6394 < 4096u)
                                {
                                    _6393 = _6394;
                                    _6395 = _6396;
                                    _6397 = asuint(mad(_6859, _6367, asfloat(raw_4_640.Load<uint>((min(((_6834 < shift_4_640) ? _6833 : _6834), 2147483584u) >> 2u) * 4 + 0))));
                                    _6399 = asuint(mad(_6859, _6366, asfloat(raw_4_640.Load<uint>((min(((_6825 < shift_4_640) ? _6808 : _6825), 2147483584u) >> 2u) * 4 + 0))));
                                    _6401 = asuint(mad(asfloat(raw_4_640.Load<uint>((min(((_6860 < shift_4_640) ? _6809 : _6860), 2147483584u) >> 2u) * 4 + 0)), _6368, asfloat(raw_4_640.Load<uint>((min(((_6843 < shift_4_640) ? _6842 : _6843), 2147483584u) >> 2u) * 4 + 0))));
                                    continue;
                                }
                                else
                                {
                                    _7934 = false;
                                    break;
                                }
                            }
                            else
                            {
                                _7934 = true;
                                break;
                            }
                        }
                        uint _7937;
                        uint _7941;
                        uint _7945;
                        uint _7949;
                        bool _9022;
                        if (_7934)
                        {
                            float _6452 = (-0.0f) - _6354;
                            uint _6454 = asuint((3u == (7u & _5658)) ? _6452 : _6354);
                            uint _7940;
                            uint _7944;
                            uint _7948;
                            if ((1.0f < asfloat(_6413)) || ((1.0f < asfloat(_6414)) || (1.0f < asfloat(_6412))))
                            {
                                _7940 = _6454;
                                _7944 = asuint(_6368);
                                _7948 = _6298;
                            }
                            else
                            {
                                uint _6474 = 1420u + shift_4_640;
                                uint _6482 = asuint(asfloat(raw_4_640.Load<uint>((_6474 >> 2u) * 4 + 0)));
                                uint _6483 = 1424u + shift_4_640;
                                uint _6491 = asuint(asfloat(raw_4_640.Load<uint>((_6483 >> 2u) * 4 + 0)));
                                float _6492 = mad(_6409, 0.5f, 0.5f);
                                float _6493 = mad(_6406, 0.5f, 0.5f);
                                float _6494 = mad(_6403, 0.5f, 0.5f);
                                float _6495 = float(_6491);
                                float _6496 = float(_6482);
                                float _6499 = _6495 * _6492;
                                float _6503 = ((_6495 == 0.0f) || (_6492 == 0.0f)) ? 0.0f : _6499;
                                float _6505 = _6496 * _6493;
                                bool _6506 = _6496 == 0.0f;
                                float _6509 = (_6506 || (_6493 == 0.0f)) ? 0.0f : _6505;
                                uint _6510 = uint(int(mad(_6495, _6492, -0.5f)));
                                uint _6511 = uint(int(mad(_6496, _6494, -0.5f)));
                                float _6512 = _6496 * _6494;
                                float _6515 = (_6506 || (_6494 == 0.0f)) ? 0.0f : _6512;
                                uint _6516 = uint(int(mad(_6496, _6493, -0.5f)));
                                uint _6722;
                                uint _6522;
                                uint _6524;
                                uint _6526;
                                uint _6528;
                                uint _6517 = 0u;
                                uint _6519 = 0u;
                                uint _6521 = 4294967295u;
                                uint _6523 = 4294967295u;
                                uint _6525 = 0u;
                                uint _6527 = 4294967295u;
                                bool _6530;
                                uint _6531;
                                bool _6532;
                                bool _6533;
                                bool _6535;
                                for (;;)
                                {
                                    _6530 = _6482 <= _6516;
                                    _6531 = (_6519 >> 2u) + _6511;
                                    _6532 = _6491 <= _6510;
                                    _6533 = _6482 <= _6531;
                                    _6535 = _6530 || (_6532 || _6533);
                                    uint _6591;
                                    uint _6592;
                                    uint _6593;
                                    uint _6594;
                                    if (_6535)
                                    {
                                        _6591 = _6521;
                                        _6592 = _6523;
                                        _6593 = _6525;
                                        _6594 = _6527;
                                    }
                                    else
                                    {
                                        uint _7963;
                                        uint _7964;
                                        uint _7965;
                                        uint _7966;
                                        if (int(4294967295u) < int((_6510 | _6531) | _6516))
                                        {
                                            float _6540 = 0.5f - _6509;
                                            float _6542 = 0.5f - _6515;
                                            float _6543 = 0.5f - _6503;
                                            float _6544 = _6540 + float(int(_6516));
                                            float _6546 = _6542 + float(int(_6531));
                                            float _6547 = _6544 * _6544;
                                            bool _6548 = _6544 == 0.0f;
                                            float _6550 = _6543 + float(int(_6510));
                                            float _6553 = rsqrt(mad(_6550, _6550, mad(_6546, _6546, _6548 ? 0.0f : _6547)));
                                            float _6554 = _6553 * _6544;
                                            bool _6555 = _6553 == 0.0f;
                                            float _6557 = (_6555 || _6548) ? 0.0f : _6554;
                                            float _6558 = _6553 * _6546;
                                            float _6562 = _6553 * _6550;
                                            float _6566 = (-0.0f) - _6358;
                                            float _6567 = _6566 * _6557;
                                            float _6572 = (-0.0f) - _6355;
                                            float _6574 = (-0.0f) - _6361;
                                            float _6576 = clamp(mad((_6555 || (_6550 == 0.0f)) ? 0.0f : _6562, _6574, mad(_6572, (_6555 || (_6546 == 0.0f)) ? 0.0f : _6558, ((_6566 == 0.0f) || (_6557 == 0.0f)) ? 0.0f : _6567)), 0.0f, 1.0f);
                                            uint _6577 = asuint(_6576);
                                            float _6578 = asfloat(_6525);
                                            bool _6579 = _6576 > _6578;
                                            _7963 = _6579 ? _6516 : _6521;
                                            _7964 = _6579 ? _6531 : _6523;
                                            _7965 = asuint((((_6577 | _6525) & 2147483647u) == 0u) ? asfloat(_6577 & _6525) : max(_6576, _6578));
                                            _7966 = _6579 ? _6510 : _6527;
                                        }
                                        else
                                        {
                                            _7963 = _6521;
                                            _7964 = _6523;
                                            _7965 = _6525;
                                            _7966 = _6527;
                                        }
                                        _6591 = _7963;
                                        _6592 = _7964;
                                        _6593 = _7965;
                                        _6594 = _7966;
                                    }
                                    uint _6595 = 1u + _6510;
                                    bool _6596 = _6491 <= _6595;
                                    uint _6654;
                                    uint _6655;
                                    uint _6656;
                                    uint _6657;
                                    if (_6530 || (_6533 || _6596))
                                    {
                                        _6654 = _6591;
                                        _6655 = _6592;
                                        _6656 = _6593;
                                        _6657 = _6594;
                                    }
                                    else
                                    {
                                        uint _7959;
                                        uint _7960;
                                        uint _7961;
                                        uint _7962;
                                        if (int(4294967295u) < int((_6595 | _6531) | _6516))
                                        {
                                            float _6603 = 0.5f - _6509;
                                            float _6605 = 0.5f - _6515;
                                            float _6606 = 0.5f - _6503;
                                            float _6607 = _6603 + float(int(_6516));
                                            float _6609 = _6605 + float(int(_6531));
                                            float _6610 = _6607 * _6607;
                                            bool _6611 = _6607 == 0.0f;
                                            float _6613 = _6606 + float(int(_6595));
                                            float _6616 = rsqrt(mad(_6613, _6613, mad(_6609, _6609, _6611 ? 0.0f : _6610)));
                                            float _6617 = _6616 * _6607;
                                            bool _6618 = _6616 == 0.0f;
                                            float _6620 = (_6618 || _6611) ? 0.0f : _6617;
                                            float _6621 = _6616 * _6609;
                                            float _6625 = _6616 * _6613;
                                            float _6629 = (-0.0f) - _6358;
                                            float _6630 = _6629 * _6620;
                                            float _6635 = (-0.0f) - _6355;
                                            float _6637 = (-0.0f) - _6361;
                                            float _6639 = clamp(mad((_6618 || (_6613 == 0.0f)) ? 0.0f : _6625, _6637, mad(_6635, (_6618 || (_6609 == 0.0f)) ? 0.0f : _6621, ((_6629 == 0.0f) || (_6620 == 0.0f)) ? 0.0f : _6630)), 0.0f, 1.0f);
                                            uint _6640 = asuint(_6639);
                                            float _6641 = asfloat(_6593);
                                            bool _6642 = _6639 > _6641;
                                            _7959 = _6642 ? _6516 : _6591;
                                            _7960 = _6642 ? _6531 : _6592;
                                            _7961 = asuint((((_6640 | _6593) & 2147483647u) == 0u) ? asfloat(_6640 & _6593) : max(_6639, _6641));
                                            _7962 = _6642 ? _6595 : _6594;
                                        }
                                        else
                                        {
                                            _7959 = _6591;
                                            _7960 = _6592;
                                            _7961 = _6593;
                                            _7962 = _6594;
                                        }
                                        _6654 = _7959;
                                        _6655 = _7960;
                                        _6656 = _7961;
                                        _6657 = _7962;
                                    }
                                    uint _6658 = 1u + _6516;
                                    bool _6660 = _6482 <= _6658;
                                    uint _6718;
                                    uint _6719;
                                    uint _6720;
                                    uint _6721;
                                    if (_6532 || (_6533 || _6660))
                                    {
                                        _6718 = _6654;
                                        _6719 = _6655;
                                        _6720 = _6656;
                                        _6721 = _6657;
                                    }
                                    else
                                    {
                                        uint _7955;
                                        uint _7956;
                                        uint _7957;
                                        uint _7958;
                                        if (int(4294967295u) < int((_6510 | _6531) | _6658))
                                        {
                                            float _6667 = 0.5f - _6509;
                                            float _6669 = 0.5f - _6515;
                                            float _6670 = 0.5f - _6503;
                                            float _6671 = _6667 + float(int(_6658));
                                            float _6673 = _6669 + float(int(_6531));
                                            float _6674 = _6671 * _6671;
                                            bool _6675 = _6671 == 0.0f;
                                            float _6677 = _6670 + float(int(_6510));
                                            float _6680 = rsqrt(mad(_6677, _6677, mad(_6673, _6673, _6675 ? 0.0f : _6674)));
                                            float _6681 = _6680 * _6671;
                                            bool _6682 = _6680 == 0.0f;
                                            float _6684 = (_6682 || _6675) ? 0.0f : _6681;
                                            float _6685 = _6680 * _6673;
                                            float _6689 = _6680 * _6677;
                                            float _6693 = (-0.0f) - _6358;
                                            float _6694 = _6693 * _6684;
                                            float _6699 = (-0.0f) - _6355;
                                            float _6701 = (-0.0f) - _6361;
                                            float _6703 = clamp(mad((_6682 || (_6677 == 0.0f)) ? 0.0f : _6689, _6701, mad(_6699, (_6682 || (_6673 == 0.0f)) ? 0.0f : _6685, ((_6693 == 0.0f) || (_6684 == 0.0f)) ? 0.0f : _6694)), 0.0f, 1.0f);
                                            uint _6704 = asuint(_6703);
                                            float _6705 = asfloat(_6656);
                                            bool _6706 = _6703 > _6705;
                                            _7955 = _6706 ? _6658 : _6654;
                                            _7956 = _6706 ? _6531 : _6655;
                                            _7957 = asuint((((_6704 | _6656) & 2147483647u) == 0u) ? asfloat(_6704 & _6656) : max(_6703, _6705));
                                            _7958 = _6706 ? _6510 : _6657;
                                        }
                                        else
                                        {
                                            _7955 = _6654;
                                            _7956 = _6655;
                                            _7957 = _6656;
                                            _7958 = _6657;
                                        }
                                        _6718 = _7955;
                                        _6719 = _7956;
                                        _6720 = _7957;
                                        _6721 = _7958;
                                    }
                                    _6722 = (_6519 + 1u) + 1u;
                                    if (_6533 || (_6596 || _6660))
                                    {
                                        _6522 = _6718;
                                        _6524 = _6719;
                                        _6526 = _6720;
                                        _6528 = _6721;
                                    }
                                    else
                                    {
                                        uint _7951;
                                        uint _7952;
                                        uint _7953;
                                        uint _7954;
                                        if (int(4294967295u) < int((_6595 | _6531) | _6658))
                                        {
                                            float _6729 = 0.5f - _6509;
                                            float _6731 = 0.5f - _6515;
                                            float _6732 = 0.5f - _6503;
                                            float _6733 = _6729 + float(int(_6658));
                                            float _6735 = _6731 + float(int(_6531));
                                            float _6736 = _6733 * _6733;
                                            bool _6737 = _6733 == 0.0f;
                                            float _6739 = _6732 + float(int(_6595));
                                            float _6742 = rsqrt(mad(_6739, _6739, mad(_6735, _6735, _6737 ? 0.0f : _6736)));
                                            float _6743 = _6742 * _6733;
                                            bool _6744 = _6742 == 0.0f;
                                            float _6746 = (_6744 || _6737) ? 0.0f : _6743;
                                            float _6747 = _6742 * _6735;
                                            float _6751 = _6742 * _6739;
                                            float _6755 = (-0.0f) - _6358;
                                            float _6756 = _6755 * _6746;
                                            float _6761 = (-0.0f) - _6355;
                                            float _6763 = (-0.0f) - _6361;
                                            float _6765 = clamp(mad((_6744 || (_6739 == 0.0f)) ? 0.0f : _6751, _6763, mad(_6761, (_6744 || (_6735 == 0.0f)) ? 0.0f : _6747, ((_6755 == 0.0f) || (_6746 == 0.0f)) ? 0.0f : _6756)), 0.0f, 1.0f);
                                            uint _6766 = asuint(_6765);
                                            float _6767 = asfloat(_6720);
                                            bool _6768 = _6765 > _6767;
                                            _7951 = _6768 ? _6658 : _6718;
                                            _7952 = _6768 ? _6531 : _6719;
                                            _7953 = asuint((((_6766 | _6720) & 2147483647u) == 0u) ? asfloat(_6766 & _6720) : max(_6765, _6767));
                                            _7954 = _6768 ? _6595 : _6721;
                                        }
                                        else
                                        {
                                            _7951 = _6718;
                                            _7952 = _6719;
                                            _7953 = _6720;
                                            _7954 = _6721;
                                        }
                                        _6522 = _7951;
                                        _6524 = _7952;
                                        _6526 = _7953;
                                        _6528 = _7954;
                                    }
                                    uint _6520 = (_6722 + 1u) + 1u;
                                    uint _6518 = _6517 + 1u;
                                    if ((_6520 == 8u) || (_6518 >= 4096u))
                                    {
                                        break;
                                    }
                                    else
                                    {
                                        _6517 = _6518;
                                        _6519 = _6520;
                                        _6521 = _6522;
                                        _6523 = _6524;
                                        _6525 = _6526;
                                        _6527 = _6528;
                                        continue;
                                    }
                                }
                                uint _7939;
                                uint _7943;
                                uint _7947;
                                if (4294967295u != _6524)
                                {
                                    rwbuf_5_256[min((((_6528 + (((_6482 * uint(float(_6395))) * _6482) * _6491)) + (_6491 * _6522)) + ((_6491 * _6524) * _6482)), 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                                    _7939 = _6454;
                                    _7943 = _6522;
                                    _7947 = _6298;
                                }
                                else
                                {
                                    _7939 = _6454;
                                    _7943 = _6522;
                                    _7947 = _6298;
                                }
                                _7940 = _7939;
                                _7944 = _7943;
                                _7948 = _7947;
                            }
                            _7937 = 1u;
                            _7941 = _7940;
                            _7945 = _7944;
                            _7949 = _7948;
                            _9022 = true;
                        }
                        else
                        {
                            _7937 = _491;
                            _7941 = _491;
                            _7945 = _491;
                            _7949 = _491;
                            _9022 = false;
                        }
                        _7938 = _7937;
                        _7942 = _7941;
                        _7946 = _7945;
                        _7950 = _7949;
                        _9023 = _9022;
                    }
                    else
                    {
                        _7938 = _491;
                        _7942 = _491;
                        _7946 = _491;
                        _7950 = _491;
                        _9023 = false;
                    }
                    _6887 = _7938;
                    _6888 = _7942;
                    _6889 = _7946;
                    _6890 = _7950;
                    _7928 = _9023;
                }
                if (_7928)
                {
                    uint _6891 = WaveActiveSum(_6887);
                    if (!((_6891 != 0u) ? (!(firstbitlow(WaveActiveBallot(true).x) == countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)))) : true))
                    {
                        uint _6926 = _262 * 4u;
                        uint slot_5_288 = asuint(asfloat(table_lists.Load<uint>(((_97 + 288u) >> 5u) << 2u)));
                        uint shift_5_288 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_5_288, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _6927 = _6926 + shift_5_288;
                        uint _6933;
                        uint hslot_5_288 = min(slot_5_288, 999999u);
                        RWByteAddressBuffer rwraw_5_288 = heap_RWByteAddressBuffer(hslot_5_288);
                        rwraw_5_288.InterlockedAdd((min(((_6927 < shift_5_288) ? _6926 : _6927), 2147483584u) >> 2u) * 4 + 0, _6891, _6933);
                    }
                    float _6936 = asfloat(_4101);
                    float _6937 = 2047.0f * _6936;
                    uint _6950 = _4113 & 2147483647u;
                    uint _6951 = _6950 - 939524096u;
                    uint _6958 = ((_6951 + 4095u) + ((_6951 >> 13u) & 1u)) >> 13u;
                    uint _6965 = _6950 >> 23u;
                    uint _6966 = 126u - _6965;
                    uint _6969 = (_6966 > 31u) ? 31u : _6966;
                    uint _6974 = (_6965 == 0u) ? 0u : ((_6950 & 8388607u) | 8388608u);
                    uint _6975 = _6974 >> _6969;
                    uint _6976 = _6969 - 1u;
                    float _7002 = asfloat(_4099);
                    float _7003 = 2047.0f * _7002;
                    uint _7024 = (_262 << 6u) + _142;
                    uint _7027 = (((_262 & 127u) << 8u) >> 8u) * 10u;
                    uint _7036 = (_7024 << 1u) + _7024;
                    uint _7039 = 1u | _7027;
                    uint _7042 = (_262 >> 7u) * 10u;
                    uint _7043 = _7042 | 1u;
                    uint slot_5_224 = asuint(asfloat(table_lists.Load<uint>(((_97 + 224u) >> 5u) << 2u)));
                    uint hslot_5_224 = min(slot_5_224, 999999u);
                    RWBuffer<float4> rwbuf_5_224 = heap_RWBuffer_float4(hslot_5_224);
                    rwbuf_5_224[min(_7036, 134217727u)] = asfloat((((_4087 << 27u) | ((0u != _4089) ? 32768u : 0u)) | (uint(_7003) << 16u)) | (32767u & ((_6889 & 4294901760u) | ((((_6950 > 2139095040u) ? (((_6950 >> 13u) & 1023u) | 32256u) : ((_6950 < 947912704u) ? (_6975 + (((_6974 >> _6976) & 1u) & (uint((_6974 & ((1u << _6976) - 1u)) != 0u) | (_6975 & 1u)))) : ((_6950 == 2139095040u) ? 31744u : ((_6958 >= 31744u) ? 31744u : _6958)))) | ((_4113 >> 16u) & 32768u)) & 65535u)))).xxxx;
                    rwbuf_5_224[min((1u + _7036), 134217727u)] = asfloat(((_4098 << 17u) | (130048u & (_4090 << 10u))) | (1023u & _4095)).xxxx;
                    float _7062 = asfloat(_6888);
                    uint slot_5_480 = asuint(asfloat(table_lists.Load<uint>(((_97 + 480u) >> 5u) << 2u)));
                    uint hslot_5_480 = min(slot_5_480, 999999u);
                    RWTexture2D<float4> rwtex_5_480 = heap_RWTexture2D_float4(hslot_5_480);
                    rwtex_5_480[uint2(_7039 + _513, _7043 + _525)] = float4(_7062, 0.0f, 0.0f, 0.0f);
                    rwbuf_5_224[min((2u + _7036), 134217727u)] = asfloat(((((((0u != _4114) ? 2147483648u : 0u) | ((0u != _4100) ? 1073741824u : 0u)) | uint(_6937)) | (268433408u & (_4097 << 11u))) | ((0u != _4096) ? 536870912u : 0u)) | ((0u != _6890) ? 268435456u : 0u)).xxxx;
                    if (0u == _513)
                    {
                        rwtex_5_480[uint2(_7027, _7043 + (7u - _525))] = float4(_7062, 0.0f, 0.0f, 0.0f);
                        if (0u == _525)
                        {
                            rwtex_5_480[uint2(8u + _7039, _7043 + 8u)] = float4(_7062, 0.0f, 0.0f, 0.0f);
                        }
                        if (7u == _525)
                        {
                            rwtex_5_480[uint2(8u + _7039, _7042)] = float4(_7062, 0.0f, 0.0f, 0.0f);
                        }
                    }
                    bool _7115 = 0u == _525;
                    if (_7115)
                    {
                        rwtex_5_480[uint2((_513 ^ 7u) + _7039, _7042)] = float4(_7062, 0.0f, 0.0f, 0.0f);
                    }
                    if (7u == _513)
                    {
                        rwtex_5_480[uint2(8u + _7039, _7043 + (7u - _525))] = float4(_7062, 0.0f, 0.0f, 0.0f);
                        if (7u == _525)
                        {
                            rwtex_5_480[uint2(_7027, _7042)] = float4(_7062, 0.0f, 0.0f, 0.0f);
                        }
                        if (_7115)
                        {
                            rwtex_5_480[uint2(_7027, _7043 + 8u)] = float4(_7062, 0.0f, 0.0f, 0.0f);
                        }
                    }
                    if (7u == _525)
                    {
                        rwtex_5_480[uint2((_513 ^ 7u) + _7039, _7043 + 8u)] = float4(_7062, 0.0f, 0.0f, 0.0f);
                    }
                    return;
                }
            }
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
