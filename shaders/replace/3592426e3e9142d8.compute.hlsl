// 3592426e3e9142d8, compute: Primary_GatherVBuffer_WithFar.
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
// 3592426e3e9142d8.compute.views (view 0 at t248 space1, table at root parameter 1 dword 32; view 1 at t249
// space1, table at root parameter 1 dword 16; view 2 at t250 space1, table at root parameter 1 dword 48).
// Every name is a number of the decompile. Each TraceRayInline is marked with its site.
// After it, the console's waterfall loops over the wave's textures (texture size reads) were made one read
// of the lane's own texture, its heap index marked NonUniformResourceIndex.
// Slots: each view table's slot is read from its list (t252) once, before the statement that holds its first
// use in the deepest block that holds every use (the nearest point that dominates them): slot_<d>_<b> is the
// descriptor at byte b of the table whose list offset is user-data dword d. Its shift (t253, shift_<d>_<b>), its
// heap index (hslot_<d>_<b>) and each handle made from it (raw_, buf_, rwbuf_, rwtex_, tex_) are made the same
// way and used again where the reads were. 84 reads of the lists became 24, 53 reads of these slots'
// shifts 12. The lists do not change within a dispatch (larp-gpu draw.rs, table_lists).
// Lanes: the first-lane reads (v_readfirstlane) of values every root of which is a scalar register, a constant or
// a load at a scalar index through a scalar descriptor, with only per-lane arithmetic between and no write masked
// per lane, are each lane's own value: from scalars alone at 0xdc, 0xe0, 0x158, 0x200, 0x250 and 0x378-0x380 (the
// reciprocals of the grid's sizes, the three floors of the probe's cell); loaded at 0x1d0 and 0x368
// (buffer_load_format_xy at 0x134, index s19 at 0x124) and 0x6c4 (buffer_load_format_x at 0x6b8, index s6 at
// 0x6b4). 11 wave reads went. Stays: the translation's first-lane read of the thread index, which it adds to the
// lane to make the console's v0 and v1 (a thread id); the wave's sum and the one atomic add of it by the first
// active lane (0x8478-0x84f8), a reduction across lanes.
// Floats: the translation's exact forms are the host's plain ones where the listing shows the two give the same
// result. The legacy multiply (0 times anything is +0; `a == 0 || b == 0 ? 0 : a * b`) differs from the plain
// product only where an operand is a zero: by NaN where the other is infinite or NaN, and by the sign of the zero.
// It is the plain product where no operand can be a zero: a nonzero literal, the reciprocal of an integer's
// conversion (at least 2^-32), 0.5 plus a conversion (0xbc, 0xc4, 0xcc, 0x14c, 0x210, 0x280, 0x2e8, 0x2ec), 31 times
// max(1/31, x) (0x75d4-0x75e4); where a positive literal meets a value never -0 (0x4ec: v11 is fma(.., .., 1.0) or
// 0); and where the zero's sign is read nowhere: 0x4f8 (only the trunc at 0x514 and the fma at 0x528 before v_cos,
// and v_sin whose result is read through its magnitude at 0x588 and 0x5a0), 2047 times x at 0x8be0 and 0x8c54
// (read only by the conversion to an integer). 15 selects went. The select before min and max (two zeros give the
// console's sign, -0 below +0) goes where the operands cannot be zeros of opposite sign: a literal of nonzero
// magnitude (0x55c, 0x5fe0, 0x75b0-0x75c0) or one value twice (0x6528, 0x6530): 7 went.
// Stays: 72 legacy multiplies, 61 with an operand that can be a zero while the other can be infinite or NaN (title
// data, or the reciprocal of a loaded count), 11 whose product can be -0 with its sign read on (0x71c, by the select
// of the min after it; 0x28b4 and 0x6468-0x648c, by bits carried out and the ray's origin; 0x71a8 and 0x71b0, a
// sample's coordinates; 0x7538-0x754c, by products whose bits are carried out); 27 min/max selects whose operands
// can be zeros of opposite sign, the result carried on. Stays: the forms of v_sin and v_cos (the reduction to a
// turn, the exact zeros at a quarter and a half turn), where the host's sin and cos give other values; the NaN tests
// before each trace, the trace's guard (the ray's components come from title memory and are not shown ordered); the
// conversion to half before a store, written out as the console's v_cvt_f16_f32 at 0x8c20 computes it (round to
// nearest even, set at 0x8c18).
// Bounds, by kind of access (the translation's, larp-shader emit/shader.rs heap_handle, op; emit/lower.rs heap_slot):
// - the reads of the table lists (t252) at ((ud + K) >> 5) << 2: no bound, below 2^29 by their arithmetic (24);
// - buffer offsets the listing bounds: their clamp (2^31 - 64) gone, and the translation's test that the offset
//   plus the view's shift (a dword of t253, the layer's 0, 4, 8 or 12: emit/shader.rs SLOT_SHIFTS) wraps gone
//   where the offset is below 2^32 - 12 (75 clamps, 92 tests): a constant of the code plus the shift, as the
//   console's loads at constant offsets, or the shift alone (40); offsets made from loaded words through the
//   listing's masks and shifts (35): the probe cell's view index (word >> 29, 0x1dc)
//   << 4 plus 0x410 to 0x46c (0x2d0, 0x2dc); a record index (a word & 0x3fff, 0x6b58, 0x76d4) times 116 plus a
//   constant, and the words read from that record and from the geometry by masked fields and the 24-bit products of
//   the vertex indices (v_mad_u32_u24 at 0x6eb4-0x7090, 0x729c-0x7334, 0x82a4);
// - the heap index of a descriptor word read from title memory (w >> 5, or (w << 5) >> 5): one bound, min(x, 606782);
//   the second, 999999, gone (9).
// Stays: min(word, 999999) on each slot read from a list (22) and on the constant view's select (5): the list
// holds a null slot for an entry the title did not set and anything past the table's own entries; every index into
// the layer's root views t253 and t255 (min(slot, 2097151) and the clamp after it): a root view has no bounds of its
// own; 55 buffer offsets and 24 wrap tests made from values the listing does not bound (words of title
// memory, the constant view's slot << 4, records at loaded indices), and the 23 typed element indices, made from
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
// - Sites 1, 2 and 3: the count past 0xfffe, a constant of the code, ends the walk (0x101c-0x1024, 0x1dd4-0x1ddc,
//   0x2d04-0x2d0c) with the cap flag (v44, v40, v46; site1_cap, site2_cap, site3_cap) all ones. The code after X
//   takes the flag as a hit and gives the ray the nearest back face's result (0x198c-0x19e8, 0x2600-0x2680,
//   0x3530-0x35b0).
// - Sites 4 and 6, 5 and 8: the walk goes on while the count is below 0xffff, a constant of the code (4: 0x3a50
//   counts, 0x3c14 compares; 6: 0x5258, 0x541c; 5: 0x4650, 0x4814; 8: 0x8d28, 0x8eec), from 0 again at sites 6 and
//   8 (0x462c, 0x5234). The count (v32 of sites 4 and 6, site46_count; v27 of 5 and 8, site58_count) is read after
//   the pair: past 0xfffe, as a hit with the nearest back face's result (0x5c58-0x5ccc, 0x9728-0x97a0).
// - Site 7: the count reaching 0xffffffff, a constant of the code, ends the walk (0x79a4-0x79ac) with the cap flag
//   v46 (site7_cap) all ones, which the code after X takes as a hit (0x7f70-0x7f94).
//
// The reading of the sites (the comments of the program's entry in emit/sites/table.rs):
//
// CS_Primary_GatherVBuffer_WithFar (wave32, 64-bit node tests). A wave is one probe, a lane one
// ray from the probe's position along one of the probe's directions. Eight copies of one walk
// against three structure views (table +0x80, the near structure; +0x40, the far one; +0xc0),
// each a closest-hit search whose opacity bits are the constant 2 (force non-opaque) with no
// culling and t min 0. A first phase traces, by a uniform word of the probe and whether the
// origin lies outside a sphere: the near structure alone (site 1), the far one alone (site 2), or
// the near one (site 5) and then, where it committed nothing, the far one from where the ray
// leaves the sphere with what is left of t max (site 8). A second phase, on the lanes the first
// left with no hit and no back face, traces again from a moved origin: the far structure alone
// (site 3), or the near one (site 4) and then the far one (site 6) as before. Last, some lanes
// trace the third view (site 7). Sites 1 to 6 and 8 run a candidate body: it reads a record of a
// title buffer at the candidate instance's contribution plus its geometry index and decides by
// its flag bits and the face whether to commit; it keeps the nearest t of some rejected classes
// (some with the instance's ID, or a word of the record index and primitive index) in registers
// of its own, which the code after X reads. A commit sets the committed registers from the
// candidate's and shortens t max; the walk goes on. After sites 1 to 6 and 8 the code reads
// the committed instance's contribution and index and the triangle's geometry and primitive
// (by the pointer's kind) through the committed pointers.
//
// Site 1 (entry 0xe60):
//   Near structure, alone: view at table +0x80 (s[56:59], loaded at 0x34c); the root pointer
//   loaded at 0x8d8 from header +48. Entered at 0xe60 (from 0x97c); 0xe58, which puts EXEC back,
//   only by the back edge from 0x193c; leaves to 0x1940, which puts back the EXEC saved before
//   the walk. Node test at 0x10c8. Instance mask: +48 against 0x58000000 (0x120c). The cull
//   multiplier at 0x1380 is 0: no culling. The opacity bits are the constant 2 (0x1384), so
//   every triangle goes to the body: force non-opaque. A triangle is taken at 0 <= t < t max
//   (0x1414, 0x1424). The body runs from 0x1494 to the select at 0x17cc, which commits where
//   v60 is all ones. Committed: triangle pointer v22 and instance pointer v21 (0 before the
//   walk), t max v20, hit kind v12, the barycentrics v13 and v14; v44 is all ones when the
//   iteration cap was reached. The candidate: t v42, hit kind v53, triangle pointer v10,
//   instance pointer v27. The body reads the candidate instance's +52, +60 (twice) and +48
//   (twice), its triangle's +48 and +52 or +56; after X the code reads the committed
//   instance's +52, +60 (three times) and +112 and the triangle's +48 (twice) and +52 or +56.
//
// Site 2 (entry 0x1c18):
//   Far structure, alone: view at table +0x40 (s[24:27], loaded at 0x344); the root pointer
//   loaded at 0xb38. Entered at 0x1c18 (from 0xbd0); 0x1c10 only by the back edge from 0x25ec;
//   leaves to 0x25f0, which puts EXEC back. Node test at 0x1e80. Mask 0x58 (0x1fc4); no culling
//   (0x2138); force non-opaque (0x213c). The body runs from 0x224c to the select at 0x247c (v54
//   all ones commits). Committed: triangle pointer v11, instance pointer v16, t max v20, hit
//   kind v12, barycentrics v13 and v14, cap flag v40. The candidate: t v38, hit kind v49,
//   triangle pointer v19, instance pointer v22. The body reads the candidate instance's +52,
//   +60 and +48 and its triangle's +48; after X the loads are site 1's.
//
// Site 3 (entry 0x2b48):
//   Second phase, far structure alone: the view load of site 2; the root pointer loaded at
//   0x2ab4. Entered at 0x2b48 (from 0x2b3c); 0x2b40 only by the back edge from 0x351c; leaves
//   to 0x3520, which puts EXEC back. Node test at 0x2db0. Mask 0x58 (0x2ef4); no culling
//   (0x3068); force non-opaque (0x306c). The body runs from 0x317c to the select at 0x33ac (v60
//   all ones commits). Committed: triangle pointer v20, instance pointer v21, t max v17, hit
//   kind v12, barycentrics v13 and v14 (entering with the values the first phase left, 0 on
//   its misses), cap flag v46. The candidate: t v44, hit kind v55, triangle pointer v23,
//   instance pointer v26. The body's loads are site 2's; after X the loads are site 1's.
//
// Site 4 (entry 0x3a50):
//   Second phase, near structure: the view load of site 1; the root pointer loaded at 0x39a8.
//   Entered at 0x3a50 (from 0x3a44); 0x3a48 only by the back edge from 0x451c; leaves to
//   0x4520, which puts EXEC back. Node test at 0x3ca8. Mask 0x58 (0x3dec); no culling (0x3f60);
//   force non-opaque (0x3f64). The body runs from 0x4074 to the select at 0x43ac (v70 all ones
//   commits). Committed: triangle pointer v20, instance pointer v30, t max v36, hit kind v12,
//   barycentrics v13 and v14, iteration count v32 (0 before the walk). The candidate: t v53,
//   hit kind v63, triangle pointer v22, instance pointer v34. The body's loads are site 1's.
//   With site 6 a pair: its loads after X are those after both.
//
// Site 5 (entry 0x4650):
//   First phase, near structure, before site 8: the view load of site 1; the root pointer
//   loaded at 0xd48. Entered at 0x4650 (from 0xdf0); 0x4648 only by the back edge from 0x511c
//   (and from a block nothing reaches); leaves to 0x5120, which puts EXEC back. Node test at
//   0x48a8. Mask 0x58 (0x49ec); no culling (0x4b60); force non-opaque (0x4b64). The body runs
//   from 0x4c74 to the select at 0x4fac (v63 all ones commits). Committed: triangle pointer
//   v20, instance pointer v25, t max v28, hit kind v12, barycentrics v13 and v14, iteration
//   count v27. The candidate: t v46, hit kind v56, triangle pointer v10, instance pointer v30.
//   The body's loads are site 1's. With site 8 a pair: its loads after X are those after both.
//
// Site 6 (entry 0x5258):
//   Second phase, far structure after site 4, on the lanes it committed nothing, from where
//   the ray leaves the sphere: the view load of site 2; the root pointer loaded at 0x45d4.
//   Entered at 0x5258 (from 0x4640); 0x5250 only by the back edge from 0x5c14; leaves to
//   0x5c18, which puts EXEC back. Node test at 0x54b0. Mask 0x58 (0x55f4); no culling (0x5768);
//   force non-opaque (0x576c). The body runs from 0x587c to the select at 0x5aa4 (v61 all ones
//   commits); it starts from the registers site 4's body kept. Committed as site 4, t max v17.
//   The candidate: t v49, hit kind v59, triangle pointer v22, instance pointer v35. The body
//   reads the candidate instance's +52, +60 and +48 and its triangle's +48.
//
// Site 7 (entry 0x77e8):
//   Last, the third view at table +0xc0 (s[0:3], loaded at 0x7724); the root pointer loaded at
//   0x779c. Entered at 0x77e8 (from 0x77d8); 0x77e0 only by the back edge from 0x7f64; leaves
//   to 0x7f68, which puts EXEC back. Node test at 0x7a50. Instance mask: any bit of +48's top
//   byte (0x7b94): 0xff. No culling (0x7cf8); force non-opaque (0x7cfc). The non-opaque path
//   is code inside one block: it keeps the nearest front face's t in v17 and commits a back
//   face. The body runs from 0x7e04 to the select at 0x7e18, which takes the candidate's
//   triangle pointer where the hit kind v47 is not 0xfe. Before the body the walk has the
//   kind from the denominator's sign in v47 and the instance's counter-clockwise bit in v49,
//   which the body XORs together. Committed: triangle pointer v19, t max v14, cap flag v46.
//   The candidate: t v43, the kind v47, the bit v49 (0: the query's front face holds the
//   instance's winding), triangle pointer v18. Nothing reads structure memory outside the
//   walk but the root.
//
// Site 8 (entry 0x8d28):
//   First phase, far structure after site 5, on the lanes it committed nothing, from where the
//   ray leaves the sphere: the view load of site 2; the root pointer loaded at 0x51d8. Entered
//   at 0x8d28 (from 0x524c); 0x8d20 only by the back edge from 0x96e4 (and from a block nothing
//   reaches); leaves to 0x96e8, which puts EXEC back. Node test at 0x8f80. Mask 0x58 (0x90c4);
//   no culling (0x9238); force non-opaque (0x923c). The body runs from 0x934c to the select at
//   0x9574 (v58 all ones commits); it starts from the registers site 5's body kept. Committed
//   as site 5, t max v29. The candidate: t v46, hit kind v56, triangle pointer v32, instance
//   pointer v33. The body reads the candidate instance's +52, +60 and +48 and its triangle's
//   +48.

static uint _571;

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
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1133;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1274;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1919;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _2350;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _2986;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _3510;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _3647;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _6502;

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
    uint _90 = (_85 & 4294967264u) + WaveGetLaneIndex();
    uint4 _99 = asuint(_60_m0[1u]);
    uint _100 = _99.y;
    uint _101 = _99.x;
    uint slot_5_512 = asuint(asfloat(table_lists.Load<uint>(((_100 + 512u) >> 5u) << 2u)));
    bool _164 = (slot_5_512 >> 31u) != 0u;
    uint _169 = min((_164 ? 606783u : slot_5_512), 999999u);
    uint _174 = min(((_164 ? (slot_5_512 << 4u) : 0u) + 192u), 2147483584u) >> 2u;
    float3 _185 = asfloat(uint3(heap_ByteAddressBuffer(_169).Load<uint>(_174 * 4 + 0), heap_ByteAddressBuffer(_169).Load<uint>((_174 + 1u) * 4 + 0), heap_ByteAddressBuffer(_169).Load<uint>((_174 + 2u) * 4 + 0)));
    uint slot_4_640 = asuint(asfloat(table_lists.Load<uint>(((_101 + 640u) >> 5u) << 2u)));
    uint shift_4_640 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_640, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
    uint _189 = 1032u + shift_4_640;
    uint hslot_4_640 = min(slot_4_640, 999999u);
    ByteAddressBuffer raw_4_640 = heap_ByteAddressBuffer(hslot_4_640);
    uint _198 = asuint(asfloat(raw_4_640.Load<uint>((_189 >> 2u) * 4 + 0)));
    uint _199 = 1036u + shift_4_640;
    uint _208 = asuint(asfloat(raw_4_640.Load<uint>((_199 >> 2u) * 4 + 0)));
    uint _209 = 1416u + shift_4_640;
    uint _218 = asuint(asfloat(raw_4_640.Load<uint>((_209 >> 2u) * 4 + 0)));
    uint _219 = _208 * _198;
    uint _222 = (_218 * _218) >> 5u;
    float _226 = 1.0f / float(_219);
    float _228 = 1.0f / float(_208);
    float _229 = 1.0f / float(_222);
    float _230 = 4294966784.0f * _226;
    float _235 = 4294966784.0f * _228;
    bool _236 = _228 == 0.0f;
    float _238 = 4294966784.0f * _229;
    uint _243 = uint(_230);
    uint _244 = uint(_238);
    uint _259 = uint((uint64_t(_82) * uint64_t(_244 + uint((uint64_t(_244) * uint64_t((-_222) * _244)) >> 32ull))) >> 32ull);
    uint _262 = _82 - (_259 * _222);
    bool _263 = _222 <= _262;
    uint _264 = _263 ? (_259 + 1u) : _259;
    uint _266 = _263 ? (_262 - _222) : _262;
    bool _268 = _222 <= _266;
    uint _271 = _268 ? (_266 - _222) : _266;
    uint slot_5_0 = asuint(asfloat(table_lists.Load<uint>((_100 >> 5u) << 2u)));
    uint hslot_5_0 = min(slot_5_0, 999999u);
    Buffer<float4> buf_5_0 = heap_Buffer_float4(hslot_5_0);
    float4 _274 = buf_5_0.Load(min((_268 ? (_264 + 1u) : _264), 134217727u));
    uint _279 = _218 >> 3u;
    float _282 = 1.0f / float(_279);
    float _283 = 4294966784.0f * _282;
    uint _287 = uint(_283);
    float _290 = 1.0f / float(_198);
    uint _301 = uint((uint64_t(_271) * uint64_t(_287 + uint((uint64_t(_287) * uint64_t((-_279) * _287)) >> 32ull))) >> 32ull);
    uint _303 = _271 - (_301 * _279);
    bool _305 = _279 <= _303;
    uint _306 = _305 ? (_303 - _279) : _303;
    bool _308 = _279 <= _306;
    uint _312 = ((_308 ? (_306 - _279) : _306) << 3u) + (_90 % 8u);
    uint _313 = _305 ? (_301 + 1u) : _301;
    uint _318 = ((_308 ? (_313 + 1u) : _313) << 2u) + ((_90 / 8u) % 4u);
    uint _326 = asuint(_274.x);
    uint _327 = _326 & 268435455u;
    uint _329 = _326 >> 29u;
    uint64_t _331 = uint64_t(_327);
    uint _335 = uint((_331 * uint64_t(_243 + uint((uint64_t(_243) * uint64_t((-_219) * _243)) >> 32ull))) >> 32ull);
    uint _338 = _327 - (_335 * _219);
    bool _339 = _219 <= _338;
    uint _340 = _339 ? (_335 + 1u) : _335;
    uint _342 = uint(_235);
    float _346 = 4294966784.0f * _290;
    bool _347 = _290 == 0.0f;
    uint _349 = (_219 <= (_339 ? (_338 - _219) : _338)) ? (_340 + 1u) : _340;
    uint _362 = uint((_331 * uint64_t(_342 + uint((uint64_t(_342) * uint64_t((-_208) * _342)) >> 32ull))) >> 32ull);
    uint _364 = _327 - (_362 * _208);
    bool _366 = _208 <= _364;
    uint _367 = _366 ? (_362 + 1u) : _362;
    uint _369 = uint(_346);
    uint _370 = _366 ? (_364 - _208) : _364;
    bool _372 = _208 <= _370;
    uint _374 = _372 ? (_367 + 1u) : _367;
    float _377 = 0.5f + float(_349);
    float _390 = _377 * _290;
    uint _395 = _374 - (uint((uint64_t(_374) * uint64_t(_369 + uint((uint64_t(_369) * uint64_t((-_198) * _369)) >> 32ull))) >> 32ull) * _198);
    uint _401 = (_198 <= _395) ? (_395 - _198) : _395;
    uint _404 = (_198 <= _401) ? (_401 - _198) : _401;
    uint _407 = _372 ? (_370 - _208) : _370;
    uint _408 = _329 << 4u;
    uint _410 = _408 + 1040u;
    uint _412 = _408 + 1132u;
    uint _414 = _410 + shift_4_640;
    uint _422 = _410 + 4u;
    uint _423 = _422 + shift_4_640;
    uint _431 = _410 + 8u;
    uint _432 = _431 + shift_4_640;
    uint _440 = _410 + 12u;
    uint _442 = _440 + shift_4_640;
    float _449 = asfloat(raw_4_640.Load<uint>((_442 >> 2u) * 4 + 0));
    float _450 = 0.5f + float(_404);
    uint _451 = _412 + shift_4_640;
    float _459 = 0.5f + float(_407);
    float _460 = _450 * _290;
    float _464 = _459 * _228;
    float _470 = mad(_449, mad(_390, 2.0f, -1.0f), asfloat(raw_4_640.Load<uint>((_414 >> 2u) * 4 + 0)));
    uint _471 = asuint(_470);
    float _472 = mad(_449, mad(_460, 2.0f, -1.0f), asfloat(raw_4_640.Load<uint>((_423 >> 2u) * 4 + 0)));
    uint _473 = asuint(_472);
    float _474 = mad(asfloat(raw_4_640.Load<uint>((_451 >> 2u) * 4 + 0)), mad(_464, 2.0f, -1.0f), asfloat(raw_4_640.Load<uint>((_432 >> 2u) * 4 + 0)));
    uint _475 = asuint(_474);
    float _477 = (-0.25f) + _470;
    float _479 = (-0.25f) + _472;
    float _480 = (-0.25f) + _474;
    uint _481 = _80.y;
    uint _482 = _80.z;
    uint _483 = _80.w;
    uint4 _486 = asuint(_60_m0[4u]);
    uint _487 = _486.x;
    float _488 = _477 - _185.x;
    float _489 = _479 - _185.y;
    float _490 = _480 - _185.z;
    uint _492 = asuint(_274.y);
    uint _506 = (((((_218 * _312) + _318) << 8u) >> 8u) * 12616645u) + 1013904223u;
    uint _519 = 1013904223u + ((asuint(floor(_489)) & 16777215u) * 12616645u);
    uint _526 = (((_519 << 8u) >> 8u) * ((_506 << 8u) >> 8u)) + (1013904223u + ((asuint(floor(_488)) & 16777215u) * 12616645u));
    uint _533 = 1013904223u + ((asuint(floor(_490)) & 16777215u) * 12616645u);
    uint _540 = (_526 << 8u) >> 8u;
    uint _544 = (_540 * ((_533 << 8u) >> 8u)) + _519;
    uint _547 = (_544 << 8u) >> 8u;
    uint _549 = (_540 * _547) + _533;
    uint slot_5_544 = asuint(asfloat(table_lists.Load<uint>(((_100 + 544u) >> 5u) << 2u)));
    bool _563 = (slot_5_544 >> 31u) != 0u;
    uint _566 = _563 ? (slot_5_544 << 4u) : 0u;
    uint _567 = min((_563 ? 606783u : slot_5_544), 999999u);
    float3 _576 = asfloat(uint3(_571, _571, heap_ByteAddressBuffer(_567).Load<uint>(((min(_566, 2147483584u) >> 2u) + 2u) * 4 + 0)));
    float _577 = _576.z;
    uint _581 = (_547 * ((_549 << 8u) >> 8u)) + _506;
    uint _583 = (_544 >> 12u) ^ _544;
    float _588 = 0.5f + float(_318);
    uint _594 = (((_583 << 8u) >> 8u) * ((((_581 >> 12u) ^ _581) << 8u) >> 8u)) + ((_526 >> 12u) ^ _526);
    float _606 = 1.0f / float(_218);
    float _607 = 0.5f + float(_312);
    float _613 = mad(_577, mad(5.9604644775390625e-08f, float(16777215u & _594), -0.5f), _607);
    float _614 = mad(_577, mad(5.9604644775390625e-08f, float(16777215u & ((((_594 << 8u) >> 8u) * ((((_549 >> 12u) ^ _549) << 8u) >> 8u)) + _583)), -0.5f), _588);
    float _615 = _613 * _606;
    bool _617 = _606 == 0.0f;
    float _620 = _614 * _606;
    float _624 = mad(((_613 == 0.0f) || _617) ? 0.0f : _615, 2.0f, -1.0f);
    float _626 = mad(((_614 == 0.0f) || _617) ? 0.0f : _620, 2.0f, -1.0f);
    float _629 = 1.0f - abs(_624);
    uint _630 = 2147483647u & asuint(_624);
    float _634 = _629 - abs(_626);
    float _636 = 1.0f - abs(_634);
    bool _639 = (0.0f < _636) || (0.0f > _636);
    float _640 = 1.0f / _636;
    float _645 = asfloat(2147483647u & asuint(_626)) - asfloat(_630);
    float _653 = asfloat(_639 ? asuint(mad(asfloat(_639 ? asuint(_645) : _630), asfloat(_639 ? asuint(_640) : 0u), 1.0f)) : 0u);
    float _654 = 0.785398185253143310546875f * _653;
    float _660 = asfloat(_639 ? asuint(_654) : 0u);
    float _661 = 0.15915493667125701904296875f * _660;
    float _667 = (-0.0f) - _636;
    uint _670 = (_329 + 20u) << 4u;
    float _677 = asfloat(heap_ByteAddressBuffer(_567).Load<uint>((min((_566 + 64u), 2147483584u) >> 2u) * 4 + 0));
    uint _678 = asuint(_677);
    float _707 = sqrt(mad(_667, _636, 2.0f));
    float _709 = (-0.0f) - trunc(_661);
    float _710 = mad(_660, 0.15915493667125701904296875f, _709);
    float _711 = mad(_667, _636, 1.0f);
    float _714 = _710 - round(_710);
    float _716 = (_710 == 0.0f) ? _710 : _714;
    float _717 = _716 * 6.283185482025146484375f;
    float _720 = abs(_716);
    float _723 = (_720 == 0.25f) ? 0.0f : cos(_717);
    float _728 = (_720 == 0.5f) ? 0.0f : sin(_717);
    float _732 = (-0.0f) - abs(_711);
    float _733 = (0.0f > _634) ? _732 : asfloat(2147483647u & asuint(_711));
    uint _734 = asuint(_733);
    float _736 = _707 * _636;
    float _740 = ((_707 == 0.0f) || (_636 == 0.0f)) ? 0.0f : _736;
    uint _743 = 1101004800u | _678;
    uint _749 = asuint(min(20.0f, _677));
    uint _751 = asuint(asfloat(heap_ByteAddressBuffer(_567).Load<uint>((min((_566 + (_670 & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _349;
    uint _752 = asuint(asfloat(heap_ByteAddressBuffer(_567).Load<uint>((min((_566 + ((_670 + 4u) & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _404;
    uint _753 = asuint(asfloat(heap_ByteAddressBuffer(_567).Load<uint>((min((_566 + ((_670 + 8u) & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _407;
    float _757 = (-0.0f) - abs(_723);
    float _758 = (0.0f > _624) ? _757 : asfloat(2147483647u & asuint(_723));
    float _762 = _758 * _740;
    bool _764 = _740 == 0.0f;
    float _766 = ((_758 == 0.0f) || _764) ? 0.0f : _762;
    uint _767 = asuint(_766);
    float _771 = (-0.0f) - abs(_728);
    float _772 = (0.0f > _626) ? _771 : asfloat(2147483647u & asuint(_728));
    float _773 = _772 * _740;
    float _776 = ((_772 == 0.0f) || _764) ? 0.0f : _773;
    uint _777 = asuint(_776);
    uint _809;
    if (int((_751 | _752) | _753) < int(0u))
    {
        _809 = 0u;
    }
    else
    {
        uint _9990;
        if ((_198 <= _751) || ((_198 <= _752) || (_208 <= _753)))
        {
            _9990 = 0u;
        }
        else
        {
            uint _9989;
            if (_329 == 0u)
            {
                _9989 = 4294967295u;
            }
            else
            {
                uint _787 = _198 >> 2u;
                uint _788 = _208 >> 2u;
                uint _805;
                if ((_787 >= _751) || ((_787 >= _752) || (_788 >= _753)))
                {
                    _805 = 0u;
                }
                else
                {
                    uint _796 = (_787 * 3u) + 4294967295u;
                    _805 = ((_796 > _751) && ((_796 > _752) && (((_788 * 3u) + 4294967295u) > _753))) ? 4294967295u : 0u;
                }
                _9989 = (!(4294967295u == _805)) ? 4294967295u : 0u;
            }
            _9990 = _9989;
        }
        _809 = _9990;
    }
    uint _904;
    if (4294967295u == _809)
    {
        bool _821 = (slot_5_544 >> 31u) != 0u;
        uint _825 = min((_821 ? 606783u : slot_5_544), 999999u);
        uint slot_4_160 = asuint(asfloat(table_lists.Load<uint>(((_101 + 160u) >> 5u) << 2u)));
        uint hslot_4_160 = min(slot_4_160, 999999u);
        Buffer<float4> buf_4_160 = heap_Buffer_float4(hslot_4_160);
        uint _859 = asuint(buf_4_160.Load(min(((((_208 * _752) + _753) + ((_208 * _751) * _198)) + (asuint(asfloat(heap_ByteAddressBuffer(_825).Load<uint>((min(((_821 ? (slot_5_544 << 4u) : 0u) + 16u), 2147483584u) >> 2u) * 4 + 0))) * _329)), 134217727u)).x);
        uint _9988;
        if ((_859 & 536870912u) != 0u)
        {
            _9988 = _749;
        }
        else
        {
            uint _878 = _218 + 2u;
            uint slot_4_2848 = asuint(asfloat(table_lists.Load<uint>(((_101 + 2848u) >> 5u) << 2u)));
            uint hslot_4_2848 = min(slot_4_2848, 999999u);
            Texture2D<float4> tex_4_2848 = heap_Texture2D_float4(hslot_4_2848);
            float4 _888 = tex_4_2848.Load(int3(uint2((_312 + (_878 * (_859 & 127u))) + 1u, (_318 + (_878 * ((_859 >> 7u) & 1023u))) + 1u), 0u));
            float _891 = _888.x;
            float _892 = 1.10000002384185791015625f * _891;
            float _895 = (_891 == 0.0f) ? 0.0f : _892;
            uint _898 = _678 | asuint(_895);
            _9988 = asuint(((_898 & 2147483647u) == 0u) ? asfloat(_898) : min(_677, _895));
        }
        _904 = _9988;
    }
    else
    {
        _904 = _749;
    }
    uint _920 = 1992u + shift_4_640;
    float _928 = asfloat(raw_4_640.Load<uint>((_920 >> 2u) * 4 + 0));
    uint _933 = (_471 >> 23u) & 255u;
    bool _939 = _933 == 255u;
    bool _940 = (_471 & 8388607u) == 0u;
    uint _946 = _939 ? 9u : ((_933 == 0u) ? (_940 ? 6u : 7u) : 8u);
    uint _955 = ((!_940) && _939) ? uint((_471 & 4194304u) != 0u) : (((_471 >> 31u) != 0u) ? (11u - _946) : _946);
    bool _958 = ((3u >> _955) & 1u) != 0u;
    uint _960 = (_473 >> 23u) & 255u;
    bool _964 = _960 == 255u;
    bool _965 = (_473 & 8388607u) == 0u;
    uint _970 = _964 ? 9u : ((_960 == 0u) ? (_965 ? 6u : 7u) : 8u);
    uint _977 = ((!_965) && _964) ? uint((_473 & 4194304u) != 0u) : (((_473 >> 31u) != 0u) ? (11u - _970) : _970);
    bool _980 = ((3u >> _977) & 1u) != 0u;
    uint _982 = (_475 >> 23u) & 255u;
    bool _986 = _982 == 255u;
    bool _987 = (_475 & 8388607u) == 0u;
    uint _992 = _986 ? 9u : ((_982 == 0u) ? (_987 ? 6u : 7u) : 8u);
    uint _999 = ((!_987) && _986) ? uint((_475 & 4194304u) != 0u) : (((_475 >> 31u) != 0u) ? (11u - _992) : _992);
    bool _1002 = ((3u >> _999) & 1u) != 0u;
    uint _1003 = (0.0f <= asfloat(_904)) ? _904 : 1176256512u;
    uint _2759;
    uint _2760;
    uint _2761;
    uint _2762;
    uint _2763;
    uint _2764;
    uint _2765;
    uint _2766;
    uint _2767;
    uint _2768;
    uint _2769;
    uint _2770;
    uint _2771;
    uint _2772;
    uint _2773;
    uint _2774;
    uint _2775;
    uint _2776;
    uint _2777;
    uint _2778;
    uint _2779;
    uint _2780;
    uint _2781;
    uint _2782;
    uint _2783;
    bool _8781;
    uint slot_4_416 = asuint(asfloat(table_lists.Load<uint>(((_101 + 416u) >> 5u) << 2u)));
    uint hslot_4_416 = min(slot_4_416, 999999u);
    ByteAddressBuffer raw_4_416 = heap_ByteAddressBuffer(hslot_4_416);
    uint shift_4_416 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_416, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
    if (int(_326) > int(4294967295u))
    {
        bool _8783;
        uint _9340;
        uint _9357;
        uint _9374;
        uint _9391;
        uint _9408;
        uint _9425;
        uint _9442;
        uint _9459;
        uint _9476;
        uint _9493;
        uint _9510;
        uint _9527;
        uint _9544;
        uint _9561;
        uint _9578;
        uint _9595;
        uint _9612;
        uint _9629;
        uint _9646;
        uint _9663;
        uint _9680;
        uint _9697;
        uint _9714;
        uint _9731;
        uint _9748;
        bool _10006;
        if (_958 || (_980 || _1002))
        {
            _9340 = _571;
            _9357 = _571;
            _9374 = _571;
            _9391 = _571;
            _9408 = _571;
            _9425 = _571;
            _9442 = _571;
            _9459 = _571;
            _9476 = _571;
            _9493 = _571;
            _9510 = _571;
            _9527 = _571;
            _9544 = _571;
            _9561 = _571;
            _9578 = _571;
            _9595 = _571;
            _9612 = _571;
            _9629 = _571;
            _9646 = _571;
            _9663 = _571;
            _9680 = _571;
            _9697 = _571;
            _9714 = _571;
            _9731 = _571;
            _9748 = _571;
            _10006 = false;
            _8783 = true;
        }
        else
        {
            uint _9339;
            uint _9356;
            uint _9373;
            uint _9390;
            uint _9407;
            uint _9424;
            uint _9441;
            uint _9458;
            uint _9475;
            uint _9492;
            uint _9509;
            uint _9526;
            uint _9543;
            uint _9560;
            uint _9577;
            uint _9594;
            uint _9611;
            uint _9628;
            uint _9645;
            uint _9662;
            uint _9679;
            uint _9696;
            uint _9713;
            uint _9730;
            uint _9747;
            bool _10005;
            bool _10008;
            if ((((516u >> _955) & 1u) != 0u) || ((((516u >> _977) & 1u) != 0u) || (((516u >> _999) & 1u) != 0u)))
            {
                _9339 = _571;
                _9356 = _571;
                _9373 = _571;
                _9390 = _571;
                _9407 = _571;
                _9424 = _571;
                _9441 = _571;
                _9458 = _571;
                _9475 = _571;
                _9492 = _571;
                _9509 = _571;
                _9526 = _571;
                _9543 = _571;
                _9560 = _571;
                _9577 = _571;
                _9594 = _571;
                _9611 = _571;
                _9628 = _571;
                _9645 = _571;
                _9662 = _571;
                _9679 = _571;
                _9696 = _571;
                _9713 = _571;
                _9730 = _571;
                _9747 = _571;
                _10005 = false;
                _10008 = true;
            }
            else
            {
                uint _2261 = (_777 >> 23u) & 255u;
                bool _2265 = _2261 == 255u;
                bool _2266 = (_777 & 8388607u) == 0u;
                uint _2271 = _2265 ? 9u : ((_2261 == 0u) ? (_2266 ? 6u : 7u) : 8u);
                uint _2278 = ((!_2266) && _2265) ? uint((_777 & 4194304u) != 0u) : (((_777 >> 31u) != 0u) ? (11u - _2271) : _2271);
                uint _2283 = (_767 >> 23u) & 255u;
                bool _2287 = _2283 == 255u;
                bool _2288 = (_767 & 8388607u) == 0u;
                uint _2293 = _2287 ? 9u : ((_2283 == 0u) ? (_2288 ? 6u : 7u) : 8u);
                uint _2300 = ((!_2288) && _2287) ? uint((_767 & 4194304u) != 0u) : (((_767 >> 31u) != 0u) ? (11u - _2293) : _2293);
                uint _2305 = (_734 >> 23u) & 255u;
                bool _2309 = _2305 == 255u;
                bool _2310 = (_734 & 8388607u) == 0u;
                uint _2315 = _2309 ? 9u : ((_2305 == 0u) ? (_2310 ? 6u : 7u) : 8u);
                uint _2322 = ((!_2310) && _2309) ? uint((_734 & 4194304u) != 0u) : (((_734 >> 31u) != 0u) ? (11u - _2315) : _2315);
                uint _2717;
                uint _2718;
                uint _2719;
                uint _2720;
                uint _2721;
                uint _2722;
                uint _2723;
                uint _2724;
                uint _2725;
                uint _2726;
                uint _2727;
                uint _2728;
                uint _2729;
                uint _2730;
                uint _2731;
                uint _2732;
                uint _2733;
                uint _2734;
                uint _2735;
                uint _2736;
                uint _2737;
                bool _8785;
                if ((((3u >> _2278) & 1u) != 0u) || ((((3u >> _2300) & 1u) != 0u) || (((3u >> _2322) & 1u) != 0u)))
                {
                    _2717 = 31u;
                    _2718 = 0u;
                    _2719 = 0u;
                    _2720 = 0u;
                    _2721 = 0u;
                    _2722 = 0u;
                    _2723 = 0u;
                    _2724 = 4294967295u;
                    _2725 = 3212836864u;
                    _2726 = 4294967295u;
                    _2727 = 4294967295u;
                    _2728 = 4294967295u;
                    _2729 = 0u;
                    _2730 = 0u;
                    _2731 = 0u;
                    _2732 = 0u;
                    _2733 = 4294967295u;
                    _2734 = 0u;
                    _2735 = 0u;
                    _2736 = 0u;
                    _2737 = 0u;
                    _8785 = true;
                }
                else
                {
                    uint _9752;
                    uint _9755;
                    uint _9758;
                    uint _9761;
                    uint _9764;
                    uint _9767;
                    uint _9770;
                    uint _9773;
                    uint _9776;
                    uint _9779;
                    uint _9782;
                    uint _9785;
                    uint _9788;
                    uint _9791;
                    uint _9794;
                    uint _9797;
                    uint _9800;
                    uint _9803;
                    uint _9806;
                    uint _9809;
                    uint _9812;
                    bool _10011;
                    if ((((516u >> _2278) & 1u) != 0u) || ((((516u >> _2300) & 1u) != 0u) || (((516u >> _2322) & 1u) != 0u)))
                    {
                        _9752 = 31u;
                        _9755 = 0u;
                        _9758 = 0u;
                        _9761 = 0u;
                        _9764 = 0u;
                        _9767 = 0u;
                        _9770 = 0u;
                        _9773 = 4294967295u;
                        _9776 = 3212836864u;
                        _9779 = 4294967295u;
                        _9782 = 4294967295u;
                        _9785 = 4294967295u;
                        _9788 = 0u;
                        _9791 = 0u;
                        _9794 = 0u;
                        _9797 = 0u;
                        _9800 = 4294967295u;
                        _9803 = 0u;
                        _9806 = 0u;
                        _9809 = 0u;
                        _9812 = 0u;
                        _10011 = true;
                    }
                    else
                    {
                        _67[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                        float _2349 = asfloat(_1003);
                        bool _2381 = ((((((0.0f <= _2349) && (!(isnan(_470) || isnan(_470)))) && (!(isnan(_472) || isnan(_472)))) && (!(isnan(_474) || isnan(_474)))) && (!(isnan(_766) || isnan(_766)))) && (!(isnan(_776) || isnan(_776)))) && (!(isnan(_733) || isnan(_733)));
                        if (_2381)
                        {
                            RayDesc _16ident = {float3(_470, _472, _474), 0.0f, float3(_766, _776, _733), _2349};
                            // Site 1 (console entry 0xe60): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                            _2350.TraceRayInline(_48, 2u, 88u, _16ident);
                        }
                        uint _2386;
                        uint _2387;
                        uint _2389;
                        uint _2391;
                        uint _2393;
                        uint _2395;
                        uint _2397;
                        uint _2399;
                        uint _2401;
                        _2386 = 0u;
                        _2387 = 1176256512u;
                        _2389 = 0u;
                        _2391 = 0u;
                        _2393 = 1176256512u;
                        _2395 = 1176256512u;
                        _2397 = 1176256512u;
                        _2399 = 1176256512u;
                        _2401 = 31u;
                        uint _2396;
                        uint _2388;
                        uint _2390;
                        uint _2392;
                        uint _2394;
                        uint _2398;
                        uint _2400;
                        uint _2402;
                        uint _2404;
                        uint site1_count = 0u;
                        uint site1_cap = 0u;
                        uint _2403 = 0u;
                        for (;;)
                        {
                            bool _2406;
                            if (_2381)
                            {
                                bool _2405 = _2350.Proceed();
                                _2406 = _2405;
                            }
                            else
                            {
                                _2406 = false;
                            }
                            if (!(0u != uint(_2406)))
                            {
                                break;
                            }
                            // The title's stop (console 0x101c-0x1024): the count past 0xfffe ends the walk with the
                            // cap flag all ones.
                            site1_count = site1_count + 1u;
                            if (site1_count > 65534u)
                            {
                                _2350.Abort();
                                site1_cap = 4294967295u;
                                break;
                            }
                            float _2559 = _2350.CandidateTriangleRayT();
                            bool _2560 = _2350.CandidateTriangleFrontFace();
                            uint _2561 = asuint(_2559);
                            uint _2563 = _2350.CandidateInstanceID();
                            uint _2564 = _2350.CandidateInstanceContributionToHitGroupIndex();
                            uint _2565 = _2350.CandidateGeometryIndex();
                            uint _2567 = _2350.CandidatePrimitiveIndex();
                            uint _2570 = ((_2565 << 8u) >> 8u) + (16777215u & _2564);
                            uint _2571 = _2570 * 116u;
                            uint _2585 = _2571 + shift_4_416;
                            uint _2595 = asuint(asfloat(raw_4_416.Load<uint>((min(_2585, 2147483584u) >> 2u) * 4 + 0)));
                            bool _2597 = 0u == (4096u & _2595);
                            uint _2704;
                            if (_2597)
                            {
                                uint _2598 = 2048u & _2595;
                                bool _2599 = 0u == _2598;
                                uint _2684;
                                uint _2685;
                                uint _2686;
                                uint _2687;
                                uint _2688;
                                uint _2689;
                                if (_2599)
                                {
                                    uint _2600 = 245760u & _2595;
                                    bool _2601 = 0u == _2600;
                                    uint _2661;
                                    uint _2662;
                                    uint _2663;
                                    uint _2664;
                                    uint _2665;
                                    uint _2666;
                                    if (_2601)
                                    {
                                        uint _2602 = _2571 + 4u;
                                        uint _2616 = _2602 + shift_4_416;
                                        bool _2630 = 254u == (_2560 ? 254u : 255u);
                                        bool _2633 = 1u == (1u & (_2595 >> 9u));
                                        bool _2634 = 1u == (1u & (_2595 >> 8u));
                                        uint _2640 = (_2630 || (_2634 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_2616, 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _2595))))) ? 1176256512u : _2561;
                                        uint _2646 = _2397 | _2640;
                                        uint _2655;
                                        uint _2656;
                                        if (_2633 ? (!(_2559 < asfloat(_2387))) : true)
                                        {
                                            _2655 = _2401;
                                            _2656 = _2387;
                                        }
                                        else
                                        {
                                            _2655 = 1023u & _2563;
                                            _2656 = _2561;
                                        }
                                        _2661 = asuint(((_2646 & 2147483647u) == 0u) ? asfloat(_2646) : min(asfloat(_2397), asfloat(_2640)));
                                        _2662 = _2655;
                                        _2663 = _2391;
                                        _2664 = _2399;
                                        _2665 = (_2630 ? (!_2633) : (_2633 ? false : _2634)) ? 4294967295u : 0u;
                                        _2666 = _2656;
                                    }
                                    else
                                    {
                                        _2661 = _2595;
                                        _2662 = _2570;
                                        _2663 = _2600;
                                        _2664 = 0u;
                                        _2665 = 0u;
                                        _2666 = _2403;
                                    }
                                    uint _9822;
                                    uint _9823;
                                    uint _9824;
                                    uint _9825;
                                    uint _9826;
                                    uint _9827;
                                    if (_2601)
                                    {
                                        _9822 = _2661;
                                        _9823 = _2662;
                                        _9824 = _2663;
                                        _9825 = _2664;
                                        _9826 = _2665;
                                        _9827 = _2666;
                                    }
                                    else
                                    {
                                        uint _2676;
                                        uint _2677;
                                        if ((_2559 < asfloat(_2399)) ? (!(0u == (131072u & _2661))) : true)
                                        {
                                            _2676 = _2391;
                                            _2677 = _2399;
                                        }
                                        else
                                        {
                                            _2676 = (_2662 | (_2567 << 15u)) | 16384u;
                                            _2677 = _2561;
                                        }
                                        _9822 = _2397;
                                        _9823 = _2401;
                                        _9824 = _2676;
                                        _9825 = _2677;
                                        _9826 = 0u;
                                        _9827 = _2387;
                                    }
                                    _2684 = _9822;
                                    _2685 = _9823;
                                    _2686 = _9824;
                                    _2687 = _9825;
                                    _2688 = _9826;
                                    _2689 = _9827;
                                }
                                else
                                {
                                    _2684 = _2595;
                                    _2685 = _2570;
                                    _2686 = _2598;
                                    _2687 = 0u;
                                    _2688 = 0u;
                                    _2689 = _2403;
                                }
                                uint _9813;
                                uint _9814;
                                uint _9815;
                                uint _9816;
                                uint _9817;
                                uint _9818;
                                uint _9819;
                                uint _9820;
                                uint _9821;
                                if (_2599)
                                {
                                    _9813 = _2689;
                                    _9814 = _2389;
                                    _9815 = _2686;
                                    _9816 = _2393;
                                    _9817 = _2684;
                                    _9818 = _2687;
                                    _9819 = _2685;
                                    _9820 = _2688;
                                    _9821 = _2689;
                                }
                                else
                                {
                                    uint _2694;
                                    uint _2695;
                                    if (_2559 < asfloat(_2393))
                                    {
                                        _2694 = 1u + (1023u & _2563);
                                        _2695 = _2561;
                                    }
                                    else
                                    {
                                        _2694 = _2389;
                                        _2695 = _2393;
                                    }
                                    _9813 = _2387;
                                    _9814 = _2694;
                                    _9815 = _2391;
                                    _9816 = _2695;
                                    _9817 = _2397;
                                    _9818 = _2399;
                                    _9819 = _2401;
                                    _9820 = 0u;
                                    _9821 = _2387;
                                }
                                _2388 = _9813;
                                _2390 = _9814;
                                _2392 = _9815;
                                _2394 = _9816;
                                _2398 = _9817;
                                _2400 = _9818;
                                _2402 = _9819;
                                _2704 = _9820;
                                _2404 = _9821;
                            }
                            else
                            {
                                _2388 = _2387;
                                _2390 = _2389;
                                _2392 = _2391;
                                _2394 = _2393;
                                _2398 = _2397;
                                _2400 = _2399;
                                _2402 = _2401;
                                _2704 = 0u;
                                _2404 = _2403;
                            }
                            bool _2705 = !_2597;
                            uint _2708 = _2395 | _2561;
                            _2396 = _2705 ? asuint(((_2708 & 2147483647u) == 0u) ? asfloat(_2708) : min(asfloat(_2395), _2559)) : _2395;
                            if ((_2705 ? 0u : _2704) == 4294967295u)
                            {
                                _2350.CommitNonOpaqueTriangleHit();
                            }
                            _2386 = 1u;
                            _2387 = _2388;
                            _2389 = _2390;
                            _2391 = _2392;
                            _2393 = _2394;
                            _2395 = _2396;
                            _2397 = _2398;
                            _2399 = _2400;
                            _2401 = _2402;
                            _2403 = _2404;
                        }
                        uint _9751;
                        uint _9754;
                        uint _9757;
                        uint _9760;
                        uint _9763;
                        uint _9766;
                        uint _9769;
                        uint _9772;
                        uint _9775;
                        uint _9778;
                        uint _9781;
                        uint _9784;
                        uint _9787;
                        uint _9790;
                        uint _9793;
                        uint _9796;
                        uint _9799;
                        uint _9802;
                        uint _9805;
                        uint _9808;
                        uint _9811;
                        bool _10010;
                        {
                            bool _2422;
                            float _2423;
                            bool _2424;
                            float _2425;
                            float _2426;
                            uint _2427;
                            uint _2428;
                            uint _2429;
                            uint _2430;
                            if (_2381)
                            {
                                uint _2409 = _2350.CommittedStatus();
                                float _2411 = _2350.CommittedRayT();
                                bool _2412 = false;
                                float2 _2413 = 0.0f.xx;
                                float2 _2415 = 0.0f.xx;
                                uint _2417 = 0u;
                                uint _2418 = 0u;
                                uint _2419 = 0u;
                                uint _2421 = 0u;
                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                [branch] if (_2409 == 1u)
                                {
                                    _2412 = _2350.CommittedTriangleFrontFace();
                                    _2413 = _2350.CommittedTriangleBarycentrics();
                                    _2415 = _2350.CommittedTriangleBarycentrics();
                                    _2417 = _2350.CommittedInstanceContributionToHitGroupIndex();
                                    _2418 = _2350.CommittedInstanceIndex();
                                    _2419 = _2350.CommittedGeometryIndex();
                                    _2421 = _2350.CommittedPrimitiveIndex();
                                }
                                _2422 = _2409 == 1u;
                                _2423 = _2411;
                                _2424 = _2412;
                                _2425 = _2413.x;
                                _2426 = _2415.y;
                                _2427 = _2417;
                                _2428 = _2418;
                                _2429 = _2419 << 8u;
                                _2430 = _2421;
                            }
                            else
                            {
                                _2422 = false;
                                _2423 = 0.0f;
                                _2424 = false;
                                _2425 = 0.0f;
                                _2426 = 0.0f;
                                _2427 = 0u;
                                _2428 = 0u;
                                _2429 = 0u;
                                _2430 = 0u;
                            }
                            uint _2434 = _2422 ? _2427 : 0u;
                            uint _2436 = _2422 ? _2429 : 0u;
                            uint _2439 = uint(_2422);
                            uint _2440 = _2422 ? asuint(_2423) : _1003;
                            uint _2441 = _2422 ? (_2424 ? 254u : 255u) : 0u;
                            uint _2442 = _2422 ? asuint(_2425) : 0u;
                            uint _2443 = _2422 ? asuint(_2426) : 0u;
                            float _2446 = asfloat(_2440);
                            uint _2449 = (asfloat(_2399) < _2446) ? _2391 : 0u;
                            bool _2453 = 0u != _2439;
                            uint _2454 = _2453 ? ((4u > (4u & _2439)) ? 1u : 2u) : 0u;
                            uint _2457 = uint(asfloat(_2395) <= _2446);
                            // The walk's cap flag counts as a hit (0x198c-0x1990), and the ray then takes the nearest
                            // back face for its result (0x19bc, 0x19e8).
                            bool _2458 = (4294967295u == site1_cap) || (0u != _2454);
                            uint _2459 = (asfloat(_2387) <= _2446) ? _2401 : 31u;
                            uint _2538;
                            uint _2539;
                            uint _2540;
                            uint _2541;
                            uint _2542;
                            uint _2543;
                            uint _2544;
                            uint _2545;
                            uint _2546;
                            uint _2547;
                            uint _2548;
                            uint _2549;
                            uint _2550;
                            uint _2551;
                            uint _2552;
                            if (_2458 ? false : true)
                            {
                                _2538 = _2389;
                                _2539 = _2393;
                                _2540 = _2440;
                                _2541 = _2439;
                                _2542 = _2395;
                                _2543 = _2397;
                                _2544 = _2454;
                                _2545 = _2399;
                                _2546 = _2386;
                                _2547 = _2401;
                                _2548 = _471;
                                _2549 = _777;
                                _2550 = _473;
                                _2551 = _734;
                                _2552 = 0u;
                            }
                            else
                            {
                                float _2462 = asfloat(_2397);
                                float _2463 = 9.9999997473787516355514526367188e-05f + _2462;
                                uint64_t _2465 = uint64_t(_2439 >> 3u) << 6ull;
                                uint _2466 = uint(_2465);
                                uint _2468 = uint(_2465 >> 32ull);
                                bool _2469 = (4294967295u == site1_cap) || (_2446 > _2463);
                                bool _2473 = _2458 ? (_2453 ? (!_2453) : true) : true;
                                uint _2481;
                                uint _2482;
                                uint _2483;
                                uint _2484;
                                if (_2473)
                                {
                                    _2481 = 0u;
                                    _2482 = _777;
                                    _2483 = _473;
                                    _2484 = _734;
                                }
                                else
                                {
                                    _2481 = _2436 >> 8u;
                                    _2482 = _2468 + uint(_2458 ? (_2453 && (_2453 && (_2466 < 0u))) : false);
                                    _2483 = _2466;
                                    _2484 = _2468;
                                }
                                uint _2485 = _2481 + (16777215u & _2434);
                                bool _2486 = _2458 ? _2469 : false;
                                uint _2499;
                                uint _2500;
                                uint _2501;
                                uint _2502;
                                uint _2503;
                                if (_2458 ? (_2453 ? _2469 : true) : true)
                                {
                                    _2499 = _2486 ? 1023u : 0u;
                                    _2500 = _2482;
                                    _2501 = _2483;
                                    _2502 = _2484;
                                    _2503 = 0u;
                                }
                                else
                                {
                                    _2499 = _2436 >> 8u;
                                    _2500 = 48u | _2466;
                                    _2501 = _2468 + uint(_2458 ? (_2453 && (_2453 && (_2469 ? false : (_2466 < 0u)))) : false);
                                    _2502 = _2466;
                                    _2503 = _2468;
                                }
                                uint _2505 = _2440 | _2397;
                                uint _2511 = _2486 ? asuint(((_2505 & 2147483647u) == 0u) ? asfloat(_2505) : min(_2446, _2462)) : _2440;
                                uint _2514 = _2486 ? 0u : _2389;
                                uint _9828;
                                uint _9830;
                                uint _9831;
                                uint _9832;
                                uint _9833;
                                uint _9834;
                                uint _9835;
                                uint _9836;
                                uint _9837;
                                uint _9838;
                                uint _9839;
                                uint _9840;
                                uint _9841;
                                uint _9842;
                                if (_2458 ? _2469 : true)
                                {
                                    _9828 = _2514;
                                    _9830 = _2511;
                                    _9831 = _2499;
                                    _9832 = _2486 ? 4294967295u : _2481;
                                    _9833 = _2486 ? 4294967295u : _2397;
                                    _9834 = _2443;
                                    _9835 = _2442;
                                    _9836 = _2486 ? 0u : _2468;
                                    _9837 = _2434;
                                    _9838 = _2485;
                                    _9839 = _2500;
                                    _9840 = _2501;
                                    _9841 = _2502;
                                    _9842 = _2503;
                                }
                                else
                                {
                                    uint _2521;
                                    uint _2522;
                                    if (_2473)
                                    {
                                        _2521 = 4294967295u;
                                        _2522 = _2434;
                                    }
                                    else
                                    {
                                        _2521 = _2422 ? _2430 : 0u;
                                        _2522 = ((7u & _2439) << 2u) + 52u;
                                    }
                                    _9828 = (_2458 ? (_2469 ? false : (asfloat(_2393) <= asfloat(_2511))) : false) ? _2514 : 0u;
                                    _9830 = _2511;
                                    _9831 = _2499;
                                    _9832 = _2521;
                                    _9833 = 65535u & (_2422 ? _2428 : 0u);
                                    _9834 = _2443;
                                    _9835 = _2442;
                                    _9836 = uint(_2458 ? (_2469 ? false : (254u == _2441)) : false);
                                    _9837 = _2522;
                                    _9838 = _2485;
                                    _9839 = _2500;
                                    _9840 = _2501;
                                    _9841 = _2502;
                                    _9842 = _2503;
                                }
                                _2538 = _9828;
                                _2539 = 0u;
                                _2540 = _9830;
                                _2541 = _9831;
                                _2542 = _9832;
                                _2543 = _9833;
                                _2544 = _9834;
                                _2545 = _9835;
                                _2546 = _9836;
                                _2547 = _9837;
                                _2548 = _9838;
                                _2549 = _9839;
                                _2550 = _9840;
                                _2551 = _9841;
                                _2552 = _9842;
                            }
                            uint _9750;
                            uint _9753;
                            uint _9756;
                            uint _9759;
                            uint _9762;
                            uint _9765;
                            uint _9768;
                            uint _9771;
                            uint _9774;
                            uint _9777;
                            uint _9780;
                            uint _9783;
                            uint _9786;
                            uint _9789;
                            uint _9792;
                            uint _9795;
                            uint _9798;
                            uint _9801;
                            uint _9804;
                            uint _9807;
                            uint _9810;
                            if (_2458)
                            {
                                _9750 = _2459;
                                _9753 = _2457;
                                _9756 = _2441;
                                _9759 = _2442;
                                _9762 = _2443;
                                _9765 = _2538;
                                _9768 = _2449;
                                _9771 = _2539;
                                _9774 = _2540;
                                _9777 = _2541;
                                _9780 = _2542;
                                _9783 = _2543;
                                _9786 = _2544;
                                _9789 = _2545;
                                _9792 = _2546;
                                _9795 = _2547;
                                _9798 = _2548;
                                _9801 = _2549;
                                _9804 = _2550;
                                _9807 = _2551;
                                _9810 = _2552;
                            }
                            else
                            {
                                float _2553 = asfloat(_2543);
                                bool _2554 = 10000.0f > _2553;
                                _9750 = _2459;
                                _9753 = _2457;
                                _9756 = _2441;
                                _9759 = _2442;
                                _9762 = _2443;
                                _9765 = 0u;
                                _9768 = _2449;
                                _9771 = (10000.0f <= _2553) ? 4294967295u : 0u;
                                _9774 = _2554 ? _2543 : 3212836864u;
                                _9777 = _2554 ? 1023u : 4294967295u;
                                _9780 = 4294967295u;
                                _9783 = 4294967295u;
                                _9786 = 0u;
                                _9789 = 0u;
                                _9792 = 0u;
                                _9795 = _2547;
                                _9798 = 4294967295u;
                                _9801 = _2549;
                                _9804 = _2550;
                                _9807 = _2551;
                                _9810 = _2552;
                            }
                            _9751 = _9750;
                            _9754 = _9753;
                            _9757 = _9756;
                            _9760 = _9759;
                            _9763 = _9762;
                            _9766 = _9765;
                            _9769 = _9768;
                            _9772 = _9771;
                            _9775 = _9774;
                            _9778 = _9777;
                            _9781 = _9780;
                            _9784 = _9783;
                            _9787 = _9786;
                            _9790 = _9789;
                            _9793 = _9792;
                            _9796 = _9795;
                            _9799 = _9798;
                            _9802 = _9801;
                            _9805 = _9804;
                            _9808 = _9807;
                            _9811 = _9810;
                            _10010 = true;
                        }
                        _9752 = _9751;
                        _9755 = _9754;
                        _9758 = _9757;
                        _9761 = _9760;
                        _9764 = _9763;
                        _9767 = _9766;
                        _9770 = _9769;
                        _9773 = _9772;
                        _9776 = _9775;
                        _9779 = _9778;
                        _9782 = _9781;
                        _9785 = _9784;
                        _9788 = _9787;
                        _9791 = _9790;
                        _9794 = _9793;
                        _9797 = _9796;
                        _9800 = _9799;
                        _9803 = _9802;
                        _9806 = _9805;
                        _9809 = _9808;
                        _9812 = _9811;
                        _10011 = _10010;
                    }
                    _2717 = _9752;
                    _2718 = _9755;
                    _2719 = _9758;
                    _2720 = _9761;
                    _2721 = _9764;
                    _2722 = _9767;
                    _2723 = _9770;
                    _2724 = _9773;
                    _2725 = _9776;
                    _2726 = _9779;
                    _2727 = _9782;
                    _2728 = _9785;
                    _2729 = _9788;
                    _2730 = _9791;
                    _2731 = _9794;
                    _2732 = _9797;
                    _2733 = _9800;
                    _2734 = _9803;
                    _2735 = _9806;
                    _2736 = _9809;
                    _2737 = _9812;
                    _8785 = _10011;
                }
                uint _9338;
                uint _9355;
                uint _9372;
                uint _9389;
                uint _9406;
                uint _9423;
                uint _9440;
                uint _9457;
                uint _9474;
                uint _9491;
                uint _9508;
                uint _9525;
                uint _9542;
                uint _9559;
                uint _9576;
                uint _9593;
                uint _9610;
                uint _9627;
                uint _9644;
                uint _9661;
                uint _9678;
                uint _9695;
                uint _9712;
                uint _9729;
                uint _9746;
                bool _10004;
                if (_8785)
                {
                    _9338 = _2717;
                    _9355 = _2718;
                    _9372 = _2719;
                    _9389 = _2720;
                    _9406 = _2721;
                    _9423 = _2722;
                    _9440 = _2723;
                    _9457 = _2724;
                    _9474 = _2725;
                    _9491 = _2726;
                    _9508 = 0u;
                    _9525 = _2727;
                    _9542 = _2728;
                    _9559 = _2729;
                    _9576 = _2730;
                    _9593 = _2731;
                    _9610 = _2732;
                    _9627 = _2733;
                    _9644 = _2734;
                    _9661 = _2735;
                    _9678 = _2736;
                    _9695 = _2737;
                    _9712 = 0u;
                    _9729 = 0u;
                    _9746 = 0u;
                    _10004 = true;
                }
                else
                {
                    _9338 = _571;
                    _9355 = _571;
                    _9372 = _571;
                    _9389 = _571;
                    _9406 = _571;
                    _9423 = _571;
                    _9440 = _571;
                    _9457 = _571;
                    _9474 = _571;
                    _9491 = _571;
                    _9508 = _571;
                    _9525 = _571;
                    _9542 = _571;
                    _9559 = _571;
                    _9576 = _571;
                    _9593 = _571;
                    _9610 = _571;
                    _9627 = _571;
                    _9644 = _571;
                    _9661 = _571;
                    _9678 = _571;
                    _9695 = _571;
                    _9712 = _571;
                    _9729 = _571;
                    _9746 = _571;
                    _10004 = false;
                }
                _9339 = _9338;
                _9356 = _9355;
                _9373 = _9372;
                _9390 = _9389;
                _9407 = _9406;
                _9424 = _9423;
                _9441 = _9440;
                _9458 = _9457;
                _9475 = _9474;
                _9492 = _9491;
                _9509 = _9508;
                _9526 = _9525;
                _9543 = _9542;
                _9560 = _9559;
                _9577 = _9576;
                _9594 = _9593;
                _9611 = _9610;
                _9628 = _9627;
                _9645 = _9644;
                _9662 = _9661;
                _9679 = _9678;
                _9696 = _9695;
                _9713 = _9712;
                _9730 = _9729;
                _9747 = _9746;
                _10005 = _10004;
                _10008 = false;
            }
            _9340 = _9339;
            _9357 = _9356;
            _9374 = _9373;
            _9391 = _9390;
            _9408 = _9407;
            _9425 = _9424;
            _9442 = _9441;
            _9459 = _9458;
            _9476 = _9475;
            _9493 = _9492;
            _9510 = _9509;
            _9527 = _9526;
            _9544 = _9543;
            _9561 = _9560;
            _9578 = _9577;
            _9595 = _9594;
            _9612 = _9611;
            _9629 = _9628;
            _9646 = _9645;
            _9663 = _9662;
            _9680 = _9679;
            _9697 = _9696;
            _9714 = _9713;
            _9731 = _9730;
            _9748 = _9747;
            _10006 = _10005;
            _8783 = _10008;
        }
        uint _9341;
        uint _9358;
        uint _9375;
        uint _9392;
        uint _9409;
        uint _9426;
        uint _9443;
        uint _9460;
        uint _9477;
        uint _9494;
        uint _9511;
        uint _9528;
        uint _9545;
        uint _9562;
        uint _9579;
        uint _9596;
        uint _9613;
        uint _9630;
        uint _9647;
        uint _9664;
        uint _9681;
        uint _9698;
        uint _9715;
        uint _9732;
        uint _9749;
        bool _10007;
        if (_8783)
        {
            _9341 = 31u;
            _9358 = 0u;
            _9375 = 0u;
            _9392 = 0u;
            _9409 = 0u;
            _9426 = 0u;
            _9443 = 0u;
            _9460 = 4294967295u;
            _9477 = 3212836864u;
            _9494 = 4294967295u;
            _9511 = 0u;
            _9528 = 4294967295u;
            _9545 = 4294967295u;
            _9562 = 0u;
            _9579 = 0u;
            _9596 = 0u;
            _9613 = 0u;
            _9630 = 4294967295u;
            _9647 = 0u;
            _9664 = 0u;
            _9681 = 0u;
            _9698 = 0u;
            _9715 = 0u;
            _9732 = 0u;
            _9749 = 0u;
            _10007 = true;
        }
        else
        {
            _9341 = _9340;
            _9358 = _9357;
            _9375 = _9374;
            _9392 = _9391;
            _9409 = _9408;
            _9426 = _9425;
            _9443 = _9442;
            _9460 = _9459;
            _9477 = _9476;
            _9494 = _9493;
            _9511 = _9510;
            _9528 = _9527;
            _9545 = _9544;
            _9562 = _9561;
            _9579 = _9578;
            _9596 = _9595;
            _9613 = _9612;
            _9630 = _9629;
            _9647 = _9646;
            _9664 = _9663;
            _9681 = _9680;
            _9698 = _9697;
            _9715 = _9714;
            _9732 = _9731;
            _9749 = _9748;
            _10007 = _10006;
        }
        _2759 = _9341;
        _2760 = _9358;
        _2761 = _9375;
        _2762 = _9392;
        _2763 = _9409;
        _2764 = _9426;
        _2765 = _9443;
        _2766 = _9460;
        _2767 = _9477;
        _2768 = _9494;
        _2769 = _9511;
        _2770 = _9528;
        _2771 = _9545;
        _2772 = _9562;
        _2773 = _9579;
        _2774 = _9596;
        _2775 = _9613;
        _2776 = _9630;
        _2777 = _9647;
        _2778 = _9664;
        _2779 = _9681;
        _2780 = _9698;
        _2781 = _9715;
        _2782 = _9732;
        _2783 = _9749;
        _8781 = _10007;
    }
    else
    {
        float _1006 = _472 * _472;
        bool _1007 = _472 == 0.0f;
        float _1010 = mad(_474, _474, mad(_470, _470, _1007 ? 0.0f : _1006));
        uint _9337;
        uint _9354;
        uint _9371;
        uint _9388;
        uint _9405;
        uint _9422;
        uint _9439;
        uint _9456;
        uint _9473;
        uint _9490;
        uint _9507;
        uint _9524;
        uint _9541;
        uint _9558;
        uint _9575;
        uint _9592;
        uint _9609;
        uint _9626;
        uint _9643;
        uint _9660;
        uint _9677;
        uint _9694;
        uint _9711;
        uint _9728;
        uint _9745;
        bool _10003;
        if (sqrt(_1010) > abs(_928))
        {
            bool _8789;
            uint _9335;
            uint _9352;
            uint _9369;
            uint _9386;
            uint _9403;
            uint _9420;
            uint _9437;
            uint _9454;
            uint _9471;
            uint _9488;
            uint _9505;
            uint _9522;
            uint _9539;
            uint _9556;
            uint _9573;
            uint _9590;
            uint _9607;
            uint _9624;
            uint _9641;
            uint _9658;
            uint _9675;
            uint _9692;
            uint _9709;
            uint _9726;
            uint _9743;
            bool _10001;
            if (_958 || (_980 || _1002))
            {
                _9335 = _571;
                _9352 = _571;
                _9369 = _571;
                _9386 = _571;
                _9403 = _571;
                _9420 = _571;
                _9437 = _571;
                _9454 = _571;
                _9471 = _571;
                _9488 = _571;
                _9505 = _571;
                _9522 = _571;
                _9539 = _571;
                _9556 = _571;
                _9573 = _571;
                _9590 = _571;
                _9607 = _571;
                _9624 = _571;
                _9641 = _571;
                _9658 = _571;
                _9675 = _571;
                _9692 = _571;
                _9709 = _571;
                _9726 = _571;
                _9743 = _571;
                _10001 = false;
                _8789 = true;
            }
            else
            {
                uint _9334;
                uint _9351;
                uint _9368;
                uint _9385;
                uint _9402;
                uint _9419;
                uint _9436;
                uint _9453;
                uint _9470;
                uint _9487;
                uint _9504;
                uint _9521;
                uint _9538;
                uint _9555;
                uint _9572;
                uint _9589;
                uint _9606;
                uint _9623;
                uint _9640;
                uint _9657;
                uint _9674;
                uint _9691;
                uint _9708;
                uint _9725;
                uint _9742;
                bool _10000;
                bool _10012;
                if ((((516u >> _955) & 1u) != 0u) || ((((516u >> _977) & 1u) != 0u) || (((516u >> _999) & 1u) != 0u)))
                {
                    _9334 = _571;
                    _9351 = _571;
                    _9368 = _571;
                    _9385 = _571;
                    _9402 = _571;
                    _9419 = _571;
                    _9436 = _571;
                    _9453 = _571;
                    _9470 = _571;
                    _9487 = _571;
                    _9504 = _571;
                    _9521 = _571;
                    _9538 = _571;
                    _9555 = _571;
                    _9572 = _571;
                    _9589 = _571;
                    _9606 = _571;
                    _9623 = _571;
                    _9640 = _571;
                    _9657 = _571;
                    _9674 = _571;
                    _9691 = _571;
                    _9708 = _571;
                    _9725 = _571;
                    _9742 = _571;
                    _10000 = false;
                    _10012 = true;
                }
                else
                {
                    uint _1830 = (_777 >> 23u) & 255u;
                    bool _1834 = _1830 == 255u;
                    bool _1835 = (_777 & 8388607u) == 0u;
                    uint _1840 = _1834 ? 9u : ((_1830 == 0u) ? (_1835 ? 6u : 7u) : 8u);
                    uint _1847 = ((!_1835) && _1834) ? uint((_777 & 4194304u) != 0u) : (((_777 >> 31u) != 0u) ? (11u - _1840) : _1840);
                    uint _1852 = (_767 >> 23u) & 255u;
                    bool _1856 = _1852 == 255u;
                    bool _1857 = (_767 & 8388607u) == 0u;
                    uint _1862 = _1856 ? 9u : ((_1852 == 0u) ? (_1857 ? 6u : 7u) : 8u);
                    uint _1869 = ((!_1857) && _1856) ? uint((_767 & 4194304u) != 0u) : (((_767 >> 31u) != 0u) ? (11u - _1862) : _1862);
                    uint _1874 = (_734 >> 23u) & 255u;
                    bool _1878 = _1874 == 255u;
                    bool _1879 = (_734 & 8388607u) == 0u;
                    uint _1884 = _1878 ? 9u : ((_1874 == 0u) ? (_1879 ? 6u : 7u) : 8u);
                    uint _1891 = ((!_1879) && _1878) ? uint((_734 & 4194304u) != 0u) : (((_734 >> 31u) != 0u) ? (11u - _1884) : _1884);
                    uint _2213;
                    uint _2214;
                    uint _2215;
                    uint _2216;
                    uint _2217;
                    uint _2218;
                    uint _2219;
                    uint _2220;
                    uint _2221;
                    uint _2222;
                    uint _2223;
                    uint _2224;
                    uint _2225;
                    uint _2226;
                    uint _2227;
                    uint _2228;
                    uint _2229;
                    bool _8791;
                    if ((((3u >> _1847) & 1u) != 0u) || ((((3u >> _1869) & 1u) != 0u) || (((3u >> _1891) & 1u) != 0u)))
                    {
                        _2213 = 31u;
                        _2214 = 0u;
                        _2215 = 0u;
                        _2216 = 0u;
                        _2217 = 4294967295u;
                        _2218 = 3212836864u;
                        _2219 = 4294967295u;
                        _2220 = 0u;
                        _2221 = 4294967295u;
                        _2222 = 4294967295u;
                        _2223 = 0u;
                        _2224 = 0u;
                        _2225 = 0u;
                        _2226 = 0u;
                        _2227 = 4294967295u;
                        _2228 = 0u;
                        _2229 = 0u;
                        _8791 = true;
                    }
                    else
                    {
                        uint _9845;
                        uint _9848;
                        uint _9851;
                        uint _9854;
                        uint _9857;
                        uint _9860;
                        uint _9863;
                        uint _9866;
                        uint _9869;
                        uint _9872;
                        uint _9875;
                        uint _9878;
                        uint _9881;
                        uint _9884;
                        uint _9887;
                        uint _9890;
                        uint _9893;
                        bool _10015;
                        if ((((516u >> _1847) & 1u) != 0u) || ((((516u >> _1869) & 1u) != 0u) || (((516u >> _1891) & 1u) != 0u)))
                        {
                            _9845 = 31u;
                            _9848 = 0u;
                            _9851 = 0u;
                            _9854 = 0u;
                            _9857 = 4294967295u;
                            _9860 = 3212836864u;
                            _9863 = 4294967295u;
                            _9866 = 0u;
                            _9869 = 4294967295u;
                            _9872 = 4294967295u;
                            _9875 = 0u;
                            _9878 = 0u;
                            _9881 = 0u;
                            _9884 = 0u;
                            _9887 = 4294967295u;
                            _9890 = 0u;
                            _9893 = 0u;
                            _10015 = true;
                        }
                        else
                        {
                            uint _1915 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u;
                            _67[_1915 >> 2u] = 4294967295u;
                            float _1918 = asfloat(_1003);
                            bool _1950 = ((((((0.0f <= _1918) && (!(isnan(_470) || isnan(_470)))) && (!(isnan(_472) || isnan(_472)))) && (!(isnan(_474) || isnan(_474)))) && (!(isnan(_766) || isnan(_766)))) && (!(isnan(_776) || isnan(_776)))) && (!(isnan(_733) || isnan(_733)));
                            if (_1950)
                            {
                                RayDesc _17ident = {float3(_470, _472, _474), 0.0f, float3(_766, _776, _733), _1918};
                                // Site 2 (console entry 0x1c18): structure view 1, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                _1919.TraceRayInline(_49, 2u, 88u, _17ident);
                            }
                            uint _1955;
                            uint _1957;
                            uint _1959;
                            uint _1960;
                            uint _1962;
                            _1955 = 1176256512u;
                            _1957 = 1176256512u;
                            _1959 = 0u;
                            _1960 = 1176256512u;
                            _1962 = 31u;
                            uint _1956;
                            uint _1958;
                            uint _1961;
                            uint _1963;
                            uint site2_count = 0u;
                            uint site2_cap = 0u;
                            for (;;)
                            {
                                bool _1965;
                                if (_1950)
                                {
                                    bool _1964 = _1919.Proceed();
                                    _1965 = _1964;
                                }
                                else
                                {
                                    _1965 = false;
                                }
                                if (!(0u != uint(_1965)))
                                {
                                    break;
                                }
                                // The title's stop (console 0x1dd4-0x1ddc): the count past 0xfffe ends the walk with
                                // the cap flag all ones.
                                site2_count = site2_count + 1u;
                                if (site2_count > 65534u)
                                {
                                    _1919.Abort();
                                    site2_cap = 4294967295u;
                                    break;
                                }
                                float _2087 = _1919.CandidateTriangleRayT();
                                bool _2088 = _1919.CandidateTriangleFrontFace();
                                uint _2089 = asuint(_2087);
                                uint _2091 = _1919.CandidateInstanceID();
                                uint _2092 = _1919.CandidateInstanceContributionToHitGroupIndex();
                                uint _2093 = _1919.CandidateGeometryIndex();
                                uint _2097 = ((_2093 << 8u) >> 8u) + (16777215u & _2092);
                                uint _2098 = _2097 * 116u;
                                uint _2112 = _2098 + shift_4_416;
                                uint _2122 = asuint(asfloat(raw_4_416.Load<uint>((min(_2112, 2147483584u) >> 2u) * 4 + 0)));
                                uint _2123 = 4096u & _2122;
                                uint _2210;
                                if (0u == _2123)
                                {
                                    uint _2125 = 2048u & _2122;
                                    bool _2126 = 0u == _2125;
                                    uint _2203;
                                    uint _2204;
                                    uint _2205;
                                    uint _2206;
                                    uint _2207;
                                    if (_2126)
                                    {
                                        uint _2127 = 245760u & _2122;
                                        bool _2128 = 0u == _2127;
                                        uint _2188;
                                        uint _2189;
                                        uint _2190;
                                        uint _2191;
                                        if (_2128)
                                        {
                                            uint _2129 = _2098 + 4u;
                                            uint _2143 = _2129 + shift_4_416;
                                            bool _2157 = 254u == (_2088 ? 254u : 255u);
                                            bool _2160 = 1u == (1u & (_2122 >> 9u));
                                            bool _2161 = 1u == (1u & (_2122 >> 8u));
                                            uint _2167 = (_2157 || (_2161 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_2143, 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _2122))))) ? 1176256512u : _2089;
                                            uint _2173 = _1957 | _2167;
                                            uint _2182;
                                            uint _2183;
                                            if (_2160 ? (!(_2087 < asfloat(_1955))) : true)
                                            {
                                                _2182 = _1955;
                                                _2183 = _1962;
                                            }
                                            else
                                            {
                                                _2182 = _2089;
                                                _2183 = 1023u & _2091;
                                            }
                                            _2188 = _2182;
                                            _2189 = asuint(((_2173 & 2147483647u) == 0u) ? asfloat(_2173) : min(asfloat(_1957), asfloat(_2167)));
                                            _2190 = (_2157 ? (!_2160) : (_2160 ? false : _2161)) ? 4294967295u : 0u;
                                            _2191 = _2183;
                                        }
                                        else
                                        {
                                            _2188 = _2122;
                                            _2189 = _2097;
                                            _2190 = _2127;
                                            _2191 = _2123;
                                        }
                                        uint _9894;
                                        uint _9895;
                                        uint _9896;
                                        uint _9897;
                                        uint _9898;
                                        if (_2128)
                                        {
                                            _9894 = _2188;
                                            _9895 = _2189;
                                            _9896 = _1960;
                                            _9897 = _2191;
                                            _9898 = _2190;
                                        }
                                        else
                                        {
                                            _9894 = _1955;
                                            _9895 = _1957;
                                            _9896 = ((_2087 < asfloat(_1960)) && (0u == (131072u & _2188))) ? _2089 : _1960;
                                            _9897 = _1962;
                                            _9898 = 0u;
                                        }
                                        _2203 = _9894;
                                        _2204 = _9895;
                                        _2205 = _9896;
                                        _2206 = _9897;
                                        _2207 = _9898;
                                    }
                                    else
                                    {
                                        _2203 = _1955;
                                        _2204 = _1957;
                                        _2205 = _1960;
                                        _2206 = _1962;
                                        _2207 = _2125;
                                    }
                                    _1956 = _2203;
                                    _1958 = _2204;
                                    _1961 = _2205;
                                    _1963 = _2206;
                                    _2210 = (!_2126) ? 0u : _2207;
                                }
                                else
                                {
                                    _1956 = _1955;
                                    _1958 = _1957;
                                    _1961 = _1960;
                                    _1963 = _1962;
                                    _2210 = 0u;
                                }
                                if (_2210 == 4294967295u)
                                {
                                    _1919.CommitNonOpaqueTriangleHit();
                                }
                                _1955 = _1956;
                                _1957 = _1958;
                                _1959 = 1u;
                                _1960 = _1961;
                                _1962 = _1963;
                            }
                            uint _9844;
                            uint _9847;
                            uint _9850;
                            uint _9853;
                            uint _9856;
                            uint _9859;
                            uint _9862;
                            uint _9865;
                            uint _9868;
                            uint _9871;
                            uint _9874;
                            uint _9877;
                            uint _9880;
                            uint _9883;
                            uint _9886;
                            uint _9889;
                            uint _9892;
                            bool _10014;
                            {
                                bool _1981;
                                float _1982;
                                bool _1983;
                                float _1984;
                                float _1985;
                                uint _1986;
                                uint _1987;
                                uint _1988;
                                uint _1989;
                                if (_1950)
                                {
                                    uint _1968 = _1919.CommittedStatus();
                                    float _1970 = _1919.CommittedRayT();
                                    bool _1971 = false;
                                    float2 _1972 = 0.0f.xx;
                                    float2 _1974 = 0.0f.xx;
                                    uint _1976 = 0u;
                                    uint _1977 = 0u;
                                    uint _1978 = 0u;
                                    uint _1980 = 0u;
                                    // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                    [branch] if (_1968 == 1u)
                                    {
                                        _1971 = _1919.CommittedTriangleFrontFace();
                                        _1972 = _1919.CommittedTriangleBarycentrics();
                                        _1974 = _1919.CommittedTriangleBarycentrics();
                                        _1976 = _1919.CommittedInstanceContributionToHitGroupIndex();
                                        _1977 = _1919.CommittedInstanceIndex();
                                        _1978 = _1919.CommittedGeometryIndex();
                                        _1980 = _1919.CommittedPrimitiveIndex();
                                    }
                                    _1981 = _1968 == 1u;
                                    _1982 = _1970;
                                    _1983 = _1971;
                                    _1984 = _1972.x;
                                    _1985 = _1974.y;
                                    _1986 = _1976;
                                    _1987 = _1977;
                                    _1988 = _1978 << 8u;
                                    _1989 = _1980;
                                }
                                else
                                {
                                    _1981 = false;
                                    _1982 = 0.0f;
                                    _1983 = false;
                                    _1984 = 0.0f;
                                    _1985 = 0.0f;
                                    _1986 = 0u;
                                    _1987 = 0u;
                                    _1988 = 0u;
                                    _1989 = 0u;
                                }
                                uint _1993 = _1981 ? _1986 : 0u;
                                uint _1994 = _1981 ? _1987 : 0u;
                                uint _1995 = _1981 ? _1988 : 0u;
                                uint _1998 = uint(_1981);
                                uint _1999 = _1981 ? asuint(_1982) : _1003;
                                uint _2000 = _1981 ? (_1983 ? 254u : 255u) : 0u;
                                uint _2001 = _1981 ? asuint(_1984) : 0u;
                                uint _2002 = _1981 ? asuint(_1985) : 0u;
                                float _2005 = asfloat(_1999);
                                uint _2008 = (asfloat(_1955) <= _2005) ? _1962 : 31u;
                                bool _2010 = 0u != _1998;
                                uint _2011 = _2010 ? ((4u > (4u & _1998)) ? 1u : 2u) : 0u;
                                // The walk's cap flag counts as a hit (0x2600, 0x2628), and the ray then takes the
                                // nearest back face for its result (0x264c, 0x2680).
                                bool _2012 = (4294967295u == site2_cap) || (0u != _2011);
                                uint _2069;
                                uint _2070;
                                uint _2071;
                                uint _2072;
                                uint _2073;
                                uint _2074;
                                uint _2075;
                                uint _2076;
                                uint _2077;
                                uint _2078;
                                uint _2079;
                                uint _2080;
                                if (!_2012)
                                {
                                    _2069 = _1957;
                                    _2070 = _2011;
                                    _2071 = _1999;
                                    _2072 = _1960;
                                    _2073 = _1959;
                                    _2074 = _1915;
                                    _2075 = _1962;
                                    _2076 = _767;
                                    _2077 = _471;
                                    _2078 = _777;
                                    _2079 = _473;
                                    _2080 = 0u;
                                }
                                else
                                {
                                    uint64_t _2016 = uint64_t(_1998 >> 3u) << 6ull;
                                    uint _2017 = uint(_2016);
                                    uint _2019 = uint(_2016 >> 32ull);
                                    float _2020 = asfloat(_1957);
                                    float _2021 = 9.9999997473787516355514526367188e-05f + _2020;
                                    bool _2022 = (4294967295u == site2_cap) || (_2005 > _2021);
                                    bool _2025 = _2010 ? (!_2010) : true;
                                    uint _2028;
                                    uint _2029;
                                    uint _2030;
                                    uint _2031;
                                    if (_2025)
                                    {
                                        _2028 = 0u;
                                        _2029 = _1993;
                                        _2030 = _777;
                                        _2031 = _473;
                                    }
                                    else
                                    {
                                        _2028 = _1995 >> 8u;
                                        _2029 = 48u | _2017;
                                        _2030 = _2017;
                                        _2031 = _2019;
                                    }
                                    uint _2032 = _2028 + (16777215u & _1993);
                                    uint _2037;
                                    uint _2038;
                                    uint _2039;
                                    uint _2040;
                                    if (_2010 ? _2022 : true)
                                    {
                                        _2037 = _2022 ? 1023u : 0u;
                                        _2038 = _2029;
                                        _2039 = _2030;
                                        _2040 = _2031;
                                    }
                                    else
                                    {
                                        _2037 = _1995 >> 8u;
                                        _2038 = 48u | _2017;
                                        _2039 = _2017;
                                        _2040 = _2019;
                                    }
                                    uint _2042 = _1999 | _1957;
                                    uint _2048 = _2022 ? asuint(((_2042 & 2147483647u) == 0u) ? asfloat(_2042) : min(_2005, _2020)) : _1999;
                                    uint _9899;
                                    uint _9901;
                                    uint _9902;
                                    uint _9904;
                                    uint _9905;
                                    uint _9906;
                                    uint _9907;
                                    uint _9908;
                                    uint _9909;
                                    uint _9910;
                                    if (_2022)
                                    {
                                        _9899 = _1957;
                                        _9901 = _2048;
                                        _9902 = _2037;
                                        _9904 = _2022 ? 4294967295u : _2019;
                                        _9905 = _2022 ? 4294967295u : _2038;
                                        _9906 = _2002;
                                        _9907 = _2001;
                                        _9908 = _2022 ? 0u : _2039;
                                        _9909 = _2040;
                                        _9910 = _2032;
                                    }
                                    else
                                    {
                                        uint _2061;
                                        uint _2062;
                                        if (_2025)
                                        {
                                            _2061 = _1994;
                                            _2062 = 4294967295u;
                                        }
                                        else
                                        {
                                            uint _2053 = 7u & _1998;
                                            _2061 = ((_2010 && (_2010 && (2u > _2053))) ? ((_2053 << 2u) + 52u) : 52u) + _2017;
                                            _2062 = _1981 ? _1989 : 0u;
                                        }
                                        _9899 = _2061;
                                        _9901 = _2048;
                                        _9902 = _2037;
                                        _9904 = _2062;
                                        _9905 = 65535u & _1994;
                                        _9906 = _2002;
                                        _9907 = _2001;
                                        _9908 = uint(254u == _2000);
                                        _9909 = _2040;
                                        _9910 = _2032;
                                    }
                                    _2069 = _9899;
                                    _2070 = 0u;
                                    _2071 = _9901;
                                    _2072 = _9902;
                                    _2073 = 1u;
                                    _2074 = _9904;
                                    _2075 = _9905;
                                    _2076 = _9906;
                                    _2077 = _9907;
                                    _2078 = _9908;
                                    _2079 = _9909;
                                    _2080 = _9910;
                                }
                                uint _9843;
                                uint _9846;
                                uint _9849;
                                uint _9852;
                                uint _9855;
                                uint _9858;
                                uint _9861;
                                uint _9864;
                                uint _9867;
                                uint _9870;
                                uint _9873;
                                uint _9876;
                                uint _9879;
                                uint _9882;
                                uint _9885;
                                uint _9888;
                                if (_2012)
                                {
                                    _9843 = _2008;
                                    _9846 = _2000;
                                    _9849 = _2001;
                                    _9852 = _2002;
                                    _9855 = _2070;
                                    _9858 = _2071;
                                    _9861 = _2072;
                                    _9864 = _2073;
                                    _9867 = _2074;
                                    _9870 = _2075;
                                    _9873 = _2076;
                                    _9876 = _2077;
                                    _9879 = _2078;
                                    _9882 = _2079;
                                    _9885 = _2080;
                                    _9888 = _475;
                                }
                                else
                                {
                                    float _2081 = asfloat(_2069);
                                    bool _2082 = 10000.0f > _2081;
                                    _9843 = _2008;
                                    _9846 = _2000;
                                    _9849 = _2001;
                                    _9852 = _2002;
                                    _9855 = (10000.0f <= _2081) ? 4294967295u : 0u;
                                    _9858 = _2082 ? _2069 : 3212836864u;
                                    _9861 = _2082 ? 1023u : 4294967295u;
                                    _9864 = 0u;
                                    _9867 = 4294967295u;
                                    _9870 = 4294967295u;
                                    _9873 = 0u;
                                    _9876 = 0u;
                                    _9879 = 0u;
                                    _9882 = _2079;
                                    _9885 = 4294967295u;
                                    _9888 = _475;
                                }
                                _9844 = _9843;
                                _9847 = _9846;
                                _9850 = _9849;
                                _9853 = _9852;
                                _9856 = _9855;
                                _9859 = _9858;
                                _9862 = _9861;
                                _9865 = _9864;
                                _9868 = _9867;
                                _9871 = _9870;
                                _9874 = _9873;
                                _9877 = _9876;
                                _9880 = _9879;
                                _9883 = _9882;
                                _9886 = _9885;
                                _9889 = _9888;
                                _9892 = 1u;
                                _10014 = true;
                            }
                            _9845 = _9844;
                            _9848 = _9847;
                            _9851 = _9850;
                            _9854 = _9853;
                            _9857 = _9856;
                            _9860 = _9859;
                            _9863 = _9862;
                            _9866 = _9865;
                            _9869 = _9868;
                            _9872 = _9871;
                            _9875 = _9874;
                            _9878 = _9877;
                            _9881 = _9880;
                            _9884 = _9883;
                            _9887 = _9886;
                            _9890 = _9889;
                            _9893 = _9892;
                            _10015 = _10014;
                        }
                        _2213 = _9845;
                        _2214 = _9848;
                        _2215 = _9851;
                        _2216 = _9854;
                        _2217 = _9857;
                        _2218 = _9860;
                        _2219 = _9863;
                        _2220 = _9866;
                        _2221 = _9869;
                        _2222 = _9872;
                        _2223 = _9875;
                        _2224 = _9878;
                        _2225 = _9881;
                        _2226 = _9884;
                        _2227 = _9887;
                        _2228 = _9890;
                        _2229 = _9893;
                        _8791 = _10015;
                    }
                    uint _9333;
                    uint _9350;
                    uint _9367;
                    uint _9384;
                    uint _9401;
                    uint _9418;
                    uint _9435;
                    uint _9452;
                    uint _9469;
                    uint _9486;
                    uint _9503;
                    uint _9520;
                    uint _9537;
                    uint _9554;
                    uint _9571;
                    uint _9588;
                    uint _9605;
                    uint _9622;
                    uint _9639;
                    uint _9656;
                    uint _9673;
                    uint _9690;
                    uint _9707;
                    uint _9724;
                    uint _9741;
                    bool _9999;
                    if (_8791)
                    {
                        _9333 = _2213;
                        _9350 = 0u;
                        _9367 = _2214;
                        _9384 = _2215;
                        _9401 = _2216;
                        _9418 = 0u;
                        _9435 = 0u;
                        _9452 = _2217;
                        _9469 = _2218;
                        _9486 = _2219;
                        _9503 = _2220;
                        _9520 = _2221;
                        _9537 = _2222;
                        _9554 = _2223;
                        _9571 = _2224;
                        _9588 = _2225;
                        _9605 = _2226;
                        _9622 = _2227;
                        _9639 = _2228;
                        _9656 = 0u;
                        _9673 = 0u;
                        _9690 = 0u;
                        _9707 = _2229;
                        _9724 = 0u;
                        _9741 = 0u;
                        _9999 = true;
                    }
                    else
                    {
                        _9333 = _571;
                        _9350 = _571;
                        _9367 = _571;
                        _9384 = _571;
                        _9401 = _571;
                        _9418 = _571;
                        _9435 = _571;
                        _9452 = _571;
                        _9469 = _571;
                        _9486 = _571;
                        _9503 = _571;
                        _9520 = _571;
                        _9537 = _571;
                        _9554 = _571;
                        _9571 = _571;
                        _9588 = _571;
                        _9605 = _571;
                        _9622 = _571;
                        _9639 = _571;
                        _9656 = _571;
                        _9673 = _571;
                        _9690 = _571;
                        _9707 = _571;
                        _9724 = _571;
                        _9741 = _571;
                        _9999 = false;
                    }
                    _9334 = _9333;
                    _9351 = _9350;
                    _9368 = _9367;
                    _9385 = _9384;
                    _9402 = _9401;
                    _9419 = _9418;
                    _9436 = _9435;
                    _9453 = _9452;
                    _9470 = _9469;
                    _9487 = _9486;
                    _9504 = _9503;
                    _9521 = _9520;
                    _9538 = _9537;
                    _9555 = _9554;
                    _9572 = _9571;
                    _9589 = _9588;
                    _9606 = _9605;
                    _9623 = _9622;
                    _9640 = _9639;
                    _9657 = _9656;
                    _9674 = _9673;
                    _9691 = _9690;
                    _9708 = _9707;
                    _9725 = _9724;
                    _9742 = _9741;
                    _10000 = _9999;
                    _10012 = false;
                }
                _9335 = _9334;
                _9352 = _9351;
                _9369 = _9368;
                _9386 = _9385;
                _9403 = _9402;
                _9420 = _9419;
                _9437 = _9436;
                _9454 = _9453;
                _9471 = _9470;
                _9488 = _9487;
                _9505 = _9504;
                _9522 = _9521;
                _9539 = _9538;
                _9556 = _9555;
                _9573 = _9572;
                _9590 = _9589;
                _9607 = _9606;
                _9624 = _9623;
                _9641 = _9640;
                _9658 = _9657;
                _9675 = _9674;
                _9692 = _9691;
                _9709 = _9708;
                _9726 = _9725;
                _9743 = _9742;
                _10001 = _10000;
                _8789 = _10012;
            }
            uint _9336;
            uint _9353;
            uint _9370;
            uint _9387;
            uint _9404;
            uint _9421;
            uint _9438;
            uint _9455;
            uint _9472;
            uint _9489;
            uint _9506;
            uint _9523;
            uint _9540;
            uint _9557;
            uint _9574;
            uint _9591;
            uint _9608;
            uint _9625;
            uint _9642;
            uint _9659;
            uint _9676;
            uint _9693;
            uint _9710;
            uint _9727;
            uint _9744;
            bool _10002;
            if (_8789)
            {
                _9336 = 31u;
                _9353 = 0u;
                _9370 = 0u;
                _9387 = 0u;
                _9404 = 0u;
                _9421 = 0u;
                _9438 = 0u;
                _9455 = 4294967295u;
                _9472 = 3212836864u;
                _9489 = 4294967295u;
                _9506 = 0u;
                _9523 = 4294967295u;
                _9540 = 4294967295u;
                _9557 = 0u;
                _9574 = 0u;
                _9591 = 0u;
                _9608 = 0u;
                _9625 = 4294967295u;
                _9642 = 0u;
                _9659 = 0u;
                _9676 = 0u;
                _9693 = 0u;
                _9710 = 0u;
                _9727 = 0u;
                _9744 = 0u;
                _10002 = true;
            }
            else
            {
                _9336 = _9335;
                _9353 = _9352;
                _9370 = _9369;
                _9387 = _9386;
                _9404 = _9403;
                _9421 = _9420;
                _9438 = _9437;
                _9455 = _9454;
                _9472 = _9471;
                _9489 = _9488;
                _9506 = _9505;
                _9523 = _9522;
                _9540 = _9539;
                _9557 = _9556;
                _9574 = _9573;
                _9591 = _9590;
                _9608 = _9607;
                _9625 = _9624;
                _9642 = _9641;
                _9659 = _9658;
                _9676 = _9675;
                _9693 = _9692;
                _9710 = _9709;
                _9727 = _9726;
                _9744 = _9743;
                _10002 = _10001;
            }
            _9337 = _9336;
            _9354 = _9353;
            _9371 = _9370;
            _9388 = _9387;
            _9405 = _9404;
            _9422 = _9421;
            _9439 = _9438;
            _9456 = _9455;
            _9473 = _9472;
            _9490 = _9489;
            _9507 = _9506;
            _9524 = _9523;
            _9541 = _9540;
            _9558 = _9557;
            _9575 = _9574;
            _9592 = _9591;
            _9609 = _9608;
            _9626 = _9625;
            _9643 = _9642;
            _9660 = _9659;
            _9677 = _9676;
            _9694 = _9693;
            _9711 = _9710;
            _9728 = _9727;
            _9745 = _9744;
            _10003 = _10002;
        }
        else
        {
            bool _8795;
            uint _9331;
            uint _9348;
            uint _9365;
            uint _9382;
            uint _9399;
            uint _9416;
            uint _9433;
            uint _9450;
            uint _9467;
            uint _9484;
            uint _9501;
            uint _9518;
            uint _9535;
            uint _9552;
            uint _9569;
            uint _9586;
            uint _9603;
            uint _9620;
            uint _9637;
            uint _9654;
            uint _9671;
            uint _9688;
            uint _9705;
            uint _9722;
            uint _9739;
            bool _9997;
            if (_958 || (_980 || _1002))
            {
                _9331 = _571;
                _9348 = _571;
                _9365 = _571;
                _9382 = _571;
                _9399 = _571;
                _9416 = _571;
                _9433 = _571;
                _9450 = _571;
                _9467 = _571;
                _9484 = _571;
                _9501 = _571;
                _9518 = _571;
                _9535 = _571;
                _9552 = _571;
                _9569 = _571;
                _9586 = _571;
                _9603 = _571;
                _9620 = _571;
                _9637 = _571;
                _9654 = _571;
                _9671 = _571;
                _9688 = _571;
                _9705 = _571;
                _9722 = _571;
                _9739 = _571;
                _9997 = false;
                _8795 = true;
            }
            else
            {
                uint _9330;
                uint _9347;
                uint _9364;
                uint _9381;
                uint _9398;
                uint _9415;
                uint _9432;
                uint _9449;
                uint _9466;
                uint _9483;
                uint _9500;
                uint _9517;
                uint _9534;
                uint _9551;
                uint _9568;
                uint _9585;
                uint _9602;
                uint _9619;
                uint _9636;
                uint _9653;
                uint _9670;
                uint _9687;
                uint _9704;
                uint _9721;
                uint _9738;
                bool _9996;
                bool _10016;
                if ((((516u >> _955) & 1u) != 0u) || ((((516u >> _977) & 1u) != 0u) || (((516u >> _999) & 1u) != 0u)))
                {
                    _9330 = _571;
                    _9347 = _571;
                    _9364 = _571;
                    _9381 = _571;
                    _9398 = _571;
                    _9415 = _571;
                    _9432 = _571;
                    _9449 = _571;
                    _9466 = _571;
                    _9483 = _571;
                    _9500 = _571;
                    _9517 = _571;
                    _9534 = _571;
                    _9551 = _571;
                    _9568 = _571;
                    _9585 = _571;
                    _9602 = _571;
                    _9619 = _571;
                    _9636 = _571;
                    _9653 = _571;
                    _9670 = _571;
                    _9687 = _571;
                    _9704 = _571;
                    _9721 = _571;
                    _9738 = _571;
                    _9996 = false;
                    _10016 = true;
                }
                else
                {
                    uint _1029 = (_777 >> 23u) & 255u;
                    bool _1033 = _1029 == 255u;
                    bool _1034 = (_777 & 8388607u) == 0u;
                    uint _1039 = _1033 ? 9u : ((_1029 == 0u) ? (_1034 ? 6u : 7u) : 8u);
                    uint _1046 = ((!_1034) && _1033) ? uint((_777 & 4194304u) != 0u) : (((_777 >> 31u) != 0u) ? (11u - _1039) : _1039);
                    uint _1051 = (_767 >> 23u) & 255u;
                    bool _1055 = _1051 == 255u;
                    bool _1056 = (_767 & 8388607u) == 0u;
                    uint _1061 = _1055 ? 9u : ((_1051 == 0u) ? (_1056 ? 6u : 7u) : 8u);
                    uint _1068 = ((!_1056) && _1055) ? uint((_767 & 4194304u) != 0u) : (((_767 >> 31u) != 0u) ? (11u - _1061) : _1061);
                    uint _1073 = (_734 >> 23u) & 255u;
                    bool _1077 = _1073 == 255u;
                    bool _1078 = (_734 & 8388607u) == 0u;
                    uint _1083 = _1077 ? 9u : ((_1073 == 0u) ? (_1078 ? 6u : 7u) : 8u);
                    uint _1090 = ((!_1078) && _1077) ? uint((_734 & 4194304u) != 0u) : (((_734 >> 31u) != 0u) ? (11u - _1083) : _1083);
                    uint _9329;
                    uint _9346;
                    uint _9363;
                    uint _9380;
                    uint _9397;
                    uint _9414;
                    uint _9431;
                    uint _9448;
                    uint _9465;
                    uint _9482;
                    uint _9499;
                    uint _9516;
                    uint _9533;
                    uint _9550;
                    uint _9567;
                    uint _9584;
                    uint _9601;
                    uint _9618;
                    uint _9635;
                    uint _9652;
                    uint _9669;
                    uint _9686;
                    uint _9703;
                    uint _9720;
                    uint _9737;
                    bool _9995;
                    if ((((3u >> _1046) & 1u) != 0u) || ((((3u >> _1068) & 1u) != 0u) || (((3u >> _1090) & 1u) != 0u)))
                    {
                        _9329 = 31u;
                        _9346 = 0u;
                        _9363 = 0u;
                        _9380 = 0u;
                        _9397 = 0u;
                        _9414 = 0u;
                        _9431 = 0u;
                        _9448 = 4294967295u;
                        _9465 = 3212836864u;
                        _9482 = 4294967295u;
                        _9499 = 0u;
                        _9516 = 4294967295u;
                        _9533 = 4294967295u;
                        _9550 = 0u;
                        _9567 = 0u;
                        _9584 = 0u;
                        _9601 = 0u;
                        _9618 = 4294967295u;
                        _9635 = 0u;
                        _9652 = 0u;
                        _9669 = 0u;
                        _9686 = 0u;
                        _9703 = 0u;
                        _9720 = 0u;
                        _9737 = 0u;
                        _9995 = true;
                    }
                    else
                    {
                        uint _9328;
                        uint _9345;
                        uint _9362;
                        uint _9379;
                        uint _9396;
                        uint _9413;
                        uint _9430;
                        uint _9447;
                        uint _9464;
                        uint _9481;
                        uint _9498;
                        uint _9515;
                        uint _9532;
                        uint _9549;
                        uint _9566;
                        uint _9583;
                        uint _9600;
                        uint _9617;
                        uint _9634;
                        uint _9651;
                        uint _9668;
                        uint _9685;
                        uint _9702;
                        uint _9719;
                        uint _9736;
                        bool _9994;
                        if ((((516u >> _1046) & 1u) != 0u) || ((((516u >> _1068) & 1u) != 0u) || (((516u >> _1090) & 1u) != 0u)))
                        {
                            _9328 = 31u;
                            _9345 = 0u;
                            _9362 = 0u;
                            _9379 = 0u;
                            _9396 = 0u;
                            _9413 = 0u;
                            _9430 = 0u;
                            _9447 = 4294967295u;
                            _9464 = 3212836864u;
                            _9481 = 4294967295u;
                            _9498 = 0u;
                            _9515 = 4294967295u;
                            _9532 = 4294967295u;
                            _9549 = 0u;
                            _9566 = 0u;
                            _9583 = 0u;
                            _9600 = 0u;
                            _9617 = 4294967295u;
                            _9634 = 0u;
                            _9651 = 0u;
                            _9668 = 0u;
                            _9685 = 0u;
                            _9702 = 0u;
                            _9719 = 0u;
                            _9736 = 0u;
                            _9994 = true;
                        }
                        else
                        {
                            uint64_t _1121 = (uint64_t(_483) | (uint64_t(_487 & 65535u) << 32ull)) >> 8ull;
                            uint _1123 = uint(_1121);
                            uint _1125 = uint(_1121 >> 32ull);
                            uint _1127 = (countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u;
                            _67[_1127] = 4294967295u;
                            float _1130 = asfloat(_1003);
                            bool _1153 = !(isnan(_766) || isnan(_766));
                            bool _1158 = !(isnan(_776) || isnan(_776));
                            bool _1163 = !(isnan(_733) || isnan(_733));
                            bool _1164 = ((((((0.0f <= _1130) && (!(isnan(_470) || isnan(_470)))) && (!(isnan(_472) || isnan(_472)))) && (!(isnan(_474) || isnan(_474)))) && _1153) && _1158) && _1163;
                            if (_1164)
                            {
                                RayDesc _18ident = {float3(_470, _472, _474), 0.0f, float3(_766, _776, _733), _1130};
                                // Site 5 (console entry 0x4650): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                _1133.TraceRayInline(_48, 2u, 88u, _18ident);
                            }
                            uint _1170;
                            uint _1172;
                            uint _1174;
                            uint _1176;
                            uint _1178;
                            uint _1180;
                            uint _1182;
                            uint _1184;
                            _1170 = 1176256512u;
                            _1172 = 1176256512u;
                            _1174 = 0u;
                            _1176 = 0u;
                            _1178 = 1176256512u;
                            _1180 = 1176256512u;
                            _1182 = 1176256512u;
                            _1184 = 31u;
                            uint _1171;
                            uint _1173;
                            uint _1175;
                            uint _1177;
                            uint _1179;
                            uint _1181;
                            uint _1183;
                            uint _1185;
                            uint _1187;
                            uint site58_count = 0u;
                            uint _1186 = 0u;
                            for (;;)
                            {
                                bool _1189;
                                if (_1164)
                                {
                                    bool _1188 = _1133.Proceed();
                                    _1189 = _1188;
                                }
                                else
                                {
                                    _1189 = false;
                                }
                                if (!(0u != uint(_1189)))
                                {
                                    break;
                                }
                                // The title's stop (console 0x4650 counts, 0x4814 compares): the walk goes on while the
                                // count is below 0xffff; the count is read after site 5 or 8 (0x9728).
                                site58_count = site58_count + 1u;
                                if (!(site58_count < 65535u))
                                {
                                    _1133.Abort();
                                    break;
                                }
                                float _1631 = _1133.CandidateTriangleRayT();
                                bool _1632 = _1133.CandidateTriangleFrontFace();
                                uint _1633 = asuint(_1631);
                                uint _1635 = _1133.CandidateInstanceID();
                                uint _1636 = _1133.CandidateInstanceContributionToHitGroupIndex();
                                uint _1637 = _1133.CandidateGeometryIndex();
                                uint _1639 = _1133.CandidatePrimitiveIndex();
                                uint _1642 = ((_1637 << 8u) >> 8u) + (16777215u & _1636);
                                uint _1643 = _1642 * 116u;
                                uint _1657 = _1643 + shift_4_416;
                                uint _1667 = asuint(asfloat(raw_4_416.Load<uint>((min(_1657, 2147483584u) >> 2u) * 4 + 0)));
                                bool _1669 = 0u == (4096u & _1667);
                                uint _1778;
                                if (_1669)
                                {
                                    uint _1670 = 2048u & _1667;
                                    bool _1671 = 0u == _1670;
                                    uint _1758;
                                    uint _1759;
                                    uint _1760;
                                    uint _1761;
                                    uint _1762;
                                    uint _1763;
                                    if (_1671)
                                    {
                                        uint _1672 = 245760u & _1667;
                                        bool _1673 = 0u == _1672;
                                        uint _1733;
                                        uint _1734;
                                        uint _1735;
                                        uint _1736;
                                        uint _1737;
                                        uint _1738;
                                        if (_1673)
                                        {
                                            uint _1674 = _1643 + 4u;
                                            uint _1688 = _1674 + shift_4_416;
                                            bool _1702 = 254u == (_1632 ? 254u : 255u);
                                            bool _1705 = 1u == (1u & (_1667 >> 9u));
                                            bool _1706 = 1u == (1u & (_1667 >> 8u));
                                            uint _1712 = (_1702 || (_1706 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_1688, 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _1667))))) ? 1176256512u : _1633;
                                            uint _1718 = _1180 | _1712;
                                            uint _1727;
                                            uint _1728;
                                            if (_1705 ? (!(_1631 < asfloat(_1178))) : true)
                                            {
                                                _1727 = _1184;
                                                _1728 = _1178;
                                            }
                                            else
                                            {
                                                _1727 = 1023u & _1635;
                                                _1728 = _1633;
                                            }
                                            _1733 = asuint(((_1718 & 2147483647u) == 0u) ? asfloat(_1718) : min(asfloat(_1180), asfloat(_1712)));
                                            _1734 = _1727;
                                            _1735 = _1174;
                                            _1736 = _1182;
                                            _1737 = (_1702 ? (!_1705) : (_1705 ? false : _1706)) ? 4294967295u : 0u;
                                            _1738 = _1728;
                                        }
                                        else
                                        {
                                            _1733 = _1667;
                                            _1734 = _1642;
                                            _1735 = _1672;
                                            _1736 = 0u;
                                            _1737 = 0u;
                                            _1738 = _1186;
                                        }
                                        uint _9920;
                                        uint _9921;
                                        uint _9922;
                                        uint _9923;
                                        uint _9924;
                                        uint _9925;
                                        if (_1673)
                                        {
                                            _9920 = _1733;
                                            _9921 = _1734;
                                            _9922 = _1735;
                                            _9923 = _1736;
                                            _9924 = _1737;
                                            _9925 = _1738;
                                        }
                                        else
                                        {
                                            uint _1750;
                                            uint _1751;
                                            if ((_1631 < asfloat(_1182)) ? (!(0u == (131072u & _1733))) : true)
                                            {
                                                _1750 = _1174;
                                                _1751 = _1182;
                                            }
                                            else
                                            {
                                                _1750 = (_1734 | (_1639 << 15u)) | 16384u;
                                                _1751 = _1633;
                                            }
                                            _9920 = _1180;
                                            _9921 = _1184;
                                            _9922 = _1750;
                                            _9923 = _1751;
                                            _9924 = 0u;
                                            _9925 = _1178;
                                        }
                                        _1758 = _9920;
                                        _1759 = _9921;
                                        _1760 = _9922;
                                        _1761 = _9923;
                                        _1762 = _9924;
                                        _1763 = _9925;
                                    }
                                    else
                                    {
                                        _1758 = _1667;
                                        _1759 = _1642;
                                        _1760 = _1670;
                                        _1761 = 0u;
                                        _1762 = 0u;
                                        _1763 = _1186;
                                    }
                                    uint _9911;
                                    uint _9912;
                                    uint _9913;
                                    uint _9914;
                                    uint _9915;
                                    uint _9916;
                                    uint _9917;
                                    uint _9918;
                                    uint _9919;
                                    if (_1671)
                                    {
                                        _9911 = _1172;
                                        _9912 = _1760;
                                        _9913 = _1176;
                                        _9914 = _1763;
                                        _9915 = _1758;
                                        _9916 = _1761;
                                        _9917 = _1759;
                                        _9918 = _1762;
                                        _9919 = _1763;
                                    }
                                    else
                                    {
                                        uint _1768;
                                        uint _1769;
                                        if (_1631 < asfloat(_1172))
                                        {
                                            _1768 = _1633;
                                            _1769 = 1u + (1023u & _1635);
                                        }
                                        else
                                        {
                                            _1768 = _1172;
                                            _1769 = _1176;
                                        }
                                        _9911 = _1768;
                                        _9912 = _1174;
                                        _9913 = _1769;
                                        _9914 = _1178;
                                        _9915 = _1180;
                                        _9916 = _1182;
                                        _9917 = _1184;
                                        _9918 = 0u;
                                        _9919 = _1178;
                                    }
                                    _1173 = _9911;
                                    _1175 = _9912;
                                    _1177 = _9913;
                                    _1179 = _9914;
                                    _1181 = _9915;
                                    _1183 = _9916;
                                    _1185 = _9917;
                                    _1778 = _9918;
                                    _1187 = _9919;
                                }
                                else
                                {
                                    _1173 = _1172;
                                    _1175 = _1174;
                                    _1177 = _1176;
                                    _1179 = _1178;
                                    _1181 = _1180;
                                    _1183 = _1182;
                                    _1185 = _1184;
                                    _1778 = 0u;
                                    _1187 = _1186;
                                }
                                bool _1779 = !_1669;
                                uint _1782 = _1170 | _1633;
                                _1171 = _1779 ? asuint(((_1782 & 2147483647u) == 0u) ? asfloat(_1782) : min(asfloat(_1170), _1631)) : _1170;
                                if ((_1779 ? 0u : _1778) == 4294967295u)
                                {
                                    _1133.CommitNonOpaqueTriangleHit();
                                }
                                _1170 = _1171;
                                _1172 = _1173;
                                _1174 = _1175;
                                _1176 = _1177;
                                _1178 = _1179;
                                _1180 = _1181;
                                _1182 = _1183;
                                _1184 = _1185;
                                _1186 = _1187;
                            }
                            uint _9327;
                            uint _9344;
                            uint _9361;
                            uint _9378;
                            uint _9395;
                            uint _9412;
                            uint _9429;
                            uint _9446;
                            uint _9463;
                            uint _9480;
                            uint _9497;
                            uint _9514;
                            uint _9531;
                            uint _9548;
                            uint _9565;
                            uint _9582;
                            uint _9599;
                            uint _9616;
                            uint _9633;
                            uint _9650;
                            uint _9667;
                            uint _9684;
                            uint _9701;
                            uint _9718;
                            uint _9735;
                            bool _9993;
                            {
                                bool _1207;
                                float _1208;
                                bool _1209;
                                float _1210;
                                float _1211;
                                uint _1212;
                                uint _1213;
                                uint _1214;
                                uint _1215;
                                if (_1164)
                                {
                                    uint _1193 = _1133.CommittedStatus();
                                    float _1195 = _1133.CommittedRayT();
                                    bool _1196 = false;
                                    float2 _1198 = 0.0f.xx;
                                    float2 _1200 = 0.0f.xx;
                                    uint _1202 = 0u;
                                    uint _1203 = 0u;
                                    uint _1204 = 0u;
                                    uint _1206 = 0u;
                                    // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                    [branch] if (_1193 == 1u)
                                    {
                                        _1196 = _1133.CommittedTriangleFrontFace();
                                        _1198 = _1133.CommittedTriangleBarycentrics();
                                        _1200 = _1133.CommittedTriangleBarycentrics();
                                        _1202 = _1133.CommittedInstanceContributionToHitGroupIndex();
                                        _1203 = _1133.CommittedInstanceIndex();
                                        _1204 = _1133.CommittedGeometryIndex();
                                        _1206 = _1133.CommittedPrimitiveIndex();
                                    }
                                    _1207 = _1193 == 1u;
                                    _1208 = _1195;
                                    _1209 = _1196;
                                    _1210 = _1198.x;
                                    _1211 = _1200.y;
                                    _1212 = _1202;
                                    _1213 = _1203;
                                    _1214 = _1204 << 8u;
                                    _1215 = _1206;
                                }
                                else
                                {
                                    _1207 = false;
                                    _1208 = 0.0f;
                                    _1209 = false;
                                    _1210 = 0.0f;
                                    _1211 = 0.0f;
                                    _1212 = 0u;
                                    _1213 = 0u;
                                    _1214 = 0u;
                                    _1215 = 0u;
                                }
                                uint _1219 = _1207 ? _1212 : 0u;
                                uint _1220 = _1207 ? _1213 : 0u;
                                uint _1221 = _1207 ? _1214 : 0u;
                                uint _1222 = _1207 ? _1215 : 0u;
                                uint _1225 = uint(_1207);
                                uint _1226 = _1207 ? asuint(_1208) : _1003;
                                uint _1227 = _1207 ? (_1209 ? 254u : 255u) : 0u;
                                uint _1228 = _1207 ? asuint(_1210) : 0u;
                                uint _1229 = _1207 ? asuint(_1211) : 0u;
                                float _1231 = asfloat(_1226);
                                uint _1233 = 4u & _1225;
                                uint _1234 = (asfloat(_1182) < _1231) ? _1174 : 0u;
                                uint _1237 = (asfloat(_1178) <= _1231) ? _1184 : 31u;
                                uint _1348;
                                uint _1349;
                                uint _1350;
                                uint _1351;
                                uint _1352;
                                uint _1353;
                                uint _1354;
                                uint _1355;
                                uint _1356;
                                uint _1357;
                                uint _1358;
                                uint _1359;
                                uint _1360;
                                uint _1361;
                                uint _1362;
                                uint _1363;
                                uint _1364;
                                uint _1365;
                                uint _1366;
                                uint _1367;
                                uint _1368;
                                bool _8799;
                                if (0u == _1225)
                                {
                                    uint _1252;
                                    if (_928 <= 0.0f)
                                    {
                                        _1252 = 0u;
                                    }
                                    else
                                    {
                                        float _1240 = _472 * _776;
                                        float _1244 = (-0.0f) - _1010;
                                        float _1247 = mad(_474, _733, mad(_470, _766, (_1007 || (_776 == 0.0f)) ? 0.0f : _1240));
                                        float _1250 = sqrt(mad(_1247, _1247, mad(_928, _928, _1244))) - _1247;
                                        _1252 = asuint(_1250);
                                    }
                                    float _1253 = asfloat(_1252);
                                    float _1254 = _1130 - _1253;
                                    uint _9947;
                                    uint _9949;
                                    uint _9951;
                                    uint _9953;
                                    uint _9955;
                                    uint _9957;
                                    uint _9959;
                                    uint _9961;
                                    uint _9963;
                                    uint _9965;
                                    uint _9967;
                                    uint _9969;
                                    uint _9971;
                                    uint _9973;
                                    uint _9975;
                                    uint _9977;
                                    uint _9979;
                                    uint _9981;
                                    uint _9983;
                                    uint _9985;
                                    uint _9987;
                                    bool _10018;
                                    if (0.0f < _1254)
                                    {
                                        uint _1257 = _481 & 4294967040u;
                                        uint _1259 = _482 & 255u;
                                        float _1260 = mad(_1253, _766, _470);
                                        float _1262 = mad(_1253, _733, _474);
                                        float _1264 = mad(_1253, _776, _472);
                                        uint64_t _1270 = (uint64_t(_481) | (uint64_t(_482 & 65535u) << 32ull)) >> 8ull;
                                        _67[_1127] = 4294967295u;
                                        bool _1293 = ((((((0.0f <= _1254) && (!(isnan(_1260) || isnan(_1260)))) && (!(isnan(_1264) || isnan(_1264)))) && (!(isnan(_1262) || isnan(_1262)))) && _1153) && _1158) && _1163;
                                        if (_1293)
                                        {
                                            RayDesc _19ident = {float3(_1260, _1264, _1262), 0.0f, float3(_766, _776, _733), _1254};
                                            // Site 8 (console entry 0x8d28): structure view 1, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                            _1274.TraceRayInline(_49, 2u, 88u, _19ident);
                                        }
                                        uint _1298;
                                        uint _1300;
                                        uint _1302;
                                        uint _1304;
                                        uint _1306;
                                        _1298 = _1170;
                                        _1300 = _1172;
                                        _1302 = _1176;
                                        _1304 = _1180;
                                        _1306 = _1182;
                                        uint _1299;
                                        uint _1301;
                                        uint _1303;
                                        uint _1305;
                                        uint _1307;
                                        site58_count = 0u;
                                        for (;;)
                                        {
                                            bool _1309;
                                            if (_1293)
                                            {
                                                bool _1308 = _1274.Proceed();
                                                _1309 = _1308;
                                            }
                                            else
                                            {
                                                _1309 = false;
                                            }
                                            if (!(0u != uint(_1309)))
                                            {
                                                break;
                                            }
                                            // The title's stop (console 0x8d28 counts, 0x8eec compares): as site 5's,
                                            // from 0 again (0x5234).
                                            site58_count = site58_count + 1u;
                                            if (!(site58_count < 65535u))
                                            {
                                                _1274.Abort();
                                                break;
                                            }
                                            float _1490 = _1274.CandidateTriangleRayT();
                                            bool _1491 = _1274.CandidateTriangleFrontFace();
                                            uint _1492 = asuint(_1490);
                                            uint _1494 = _1274.CandidateInstanceID();
                                            uint _1495 = _1274.CandidateInstanceContributionToHitGroupIndex();
                                            uint _1496 = _1274.CandidateGeometryIndex();
                                            uint _1500 = _1259 + uint(_1257 < 0u);
                                            uint _1504 = (((_1496 << 8u) >> 8u) + (16777215u & _1495)) * 116u;
                                            uint _1519 = _1504 + shift_4_416;
                                            uint _1529 = asuint(asfloat(raw_4_416.Load<uint>((min(_1519, 2147483584u) >> 2u) * 4 + 0)));
                                            bool _1532 = 0u == (4096u & _1529);
                                            uint _1618;
                                            if (_1532)
                                            {
                                                bool _1535 = 0u == (2048u & _1529);
                                                uint _1604;
                                                uint _1605;
                                                uint _1606;
                                                if (_1535)
                                                {
                                                    uint _1536 = 245760u & _1529;
                                                    bool _1538 = 0u == _1536;
                                                    uint _1588;
                                                    uint _1589;
                                                    uint _1590;
                                                    if (_1538)
                                                    {
                                                        uint _1539 = _1504 + 4u;
                                                        uint _1553 = _1539 + shift_4_416;
                                                        uint _1564 = 512u & _1529;
                                                        bool _1566 = 254u == (_1491 ? 254u : 255u);
                                                        bool _1567 = 0u == _1564;
                                                        bool _1569 = 1u == (1u & (_1529 >> 8u));
                                                        uint _1575 = (_1566 || (_1569 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_1553, 2147483584u) >> 2u) * 4 + 0))) & 4u) | _1564)))) ? 1176256512u : _1492;
                                                        uint _1582 = _1304 | _1575;
                                                        _1588 = _1306;
                                                        _1589 = (_1566 ? _1567 : (_1567 && _1569)) ? 4294967295u : 0u;
                                                        _1590 = asuint(((_1582 & 2147483647u) == 0u) ? asfloat(_1582) : min(asfloat(_1304), asfloat(_1575)));
                                                    }
                                                    else
                                                    {
                                                        _1588 = _1529;
                                                        _1589 = _1536;
                                                        _1590 = _1257;
                                                    }
                                                    bool _1591 = !_1538;
                                                    _1604 = _1591 ? ((_1538 ? false : ((_1490 < asfloat(_1306)) && (0u == (_1591 ? (131072u & _1588) : _1588)))) ? _1492 : _1306) : _1588;
                                                    _1605 = _1591 ? 0u : _1589;
                                                    _1606 = _1591 ? _1304 : _1590;
                                                }
                                                else
                                                {
                                                    _1604 = _1529;
                                                    _1605 = _1500;
                                                    _1606 = _1257;
                                                }
                                                uint _9926;
                                                uint _9927;
                                                uint _9928;
                                                uint _9929;
                                                uint _9930;
                                                if (_1535)
                                                {
                                                    _9926 = _1300;
                                                    _9927 = _1302;
                                                    _9928 = _1606;
                                                    _9929 = _1604;
                                                    _9930 = _1605;
                                                }
                                                else
                                                {
                                                    uint _1611;
                                                    uint _1612;
                                                    if (_1490 < asfloat(_1300))
                                                    {
                                                        _1611 = _1492;
                                                        _1612 = 1u + (1023u & _1494);
                                                    }
                                                    else
                                                    {
                                                        _1611 = _1300;
                                                        _1612 = _1302;
                                                    }
                                                    _9926 = _1611;
                                                    _9927 = _1612;
                                                    _9928 = _1304;
                                                    _9929 = _1306;
                                                    _9930 = 0u;
                                                }
                                                _1301 = _9926;
                                                _1303 = _9927;
                                                _1305 = _9928;
                                                _1307 = _9929;
                                                _1618 = _9930;
                                            }
                                            else
                                            {
                                                _1301 = _1300;
                                                _1303 = _1302;
                                                _1305 = _1304;
                                                _1307 = _1306;
                                                _1618 = _1500;
                                            }
                                            bool _1619 = !_1532;
                                            uint _1622 = _1298 | _1492;
                                            _1299 = _1619 ? asuint(((_1622 & 2147483647u) == 0u) ? asfloat(_1622) : min(asfloat(_1298), _1490)) : _1298;
                                            if ((_1619 ? 0u : _1618) == 4294967295u)
                                            {
                                                _1274.CommitNonOpaqueTriangleHit();
                                            }
                                            _1298 = _1299;
                                            _1300 = _1301;
                                            _1302 = _1303;
                                            _1304 = _1305;
                                            _1306 = _1307;
                                        }
                                        uint _9946;
                                        uint _9948;
                                        uint _9950;
                                        uint _9952;
                                        uint _9954;
                                        uint _9956;
                                        uint _9958;
                                        uint _9960;
                                        uint _9962;
                                        uint _9964;
                                        uint _9966;
                                        uint _9968;
                                        uint _9970;
                                        uint _9972;
                                        uint _9974;
                                        uint _9976;
                                        uint _9978;
                                        uint _9980;
                                        uint _9982;
                                        uint _9984;
                                        uint _9986;
                                        bool _10017;
                                        {
                                            bool _1325;
                                            float _1326;
                                            bool _1327;
                                            float _1328;
                                            float _1329;
                                            uint _1330;
                                            uint _1331;
                                            uint _1332;
                                            uint _1333;
                                            if (_1293)
                                            {
                                                uint _1312 = _1274.CommittedStatus();
                                                float _1314 = _1274.CommittedRayT();
                                                bool _1315 = false;
                                                float2 _1316 = 0.0f.xx;
                                                float2 _1318 = 0.0f.xx;
                                                uint _1320 = 0u;
                                                uint _1321 = 0u;
                                                uint _1322 = 0u;
                                                uint _1324 = 0u;
                                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                [branch] if (_1312 == 1u)
                                                {
                                                    _1315 = _1274.CommittedTriangleFrontFace();
                                                    _1316 = _1274.CommittedTriangleBarycentrics();
                                                    _1318 = _1274.CommittedTriangleBarycentrics();
                                                    _1320 = _1274.CommittedInstanceContributionToHitGroupIndex();
                                                    _1321 = _1274.CommittedInstanceIndex();
                                                    _1322 = _1274.CommittedGeometryIndex();
                                                    _1324 = _1274.CommittedPrimitiveIndex();
                                                }
                                                _1325 = _1312 == 1u;
                                                _1326 = _1314;
                                                _1327 = _1315;
                                                _1328 = _1316.x;
                                                _1329 = _1318.y;
                                                _1330 = _1320;
                                                _1331 = _1321;
                                                _1332 = _1322 << 8u;
                                                _1333 = _1324;
                                            }
                                            else
                                            {
                                                _1325 = false;
                                                _1326 = 0.0f;
                                                _1327 = false;
                                                _1328 = 0.0f;
                                                _1329 = 0.0f;
                                                _1330 = 0u;
                                                _1331 = 0u;
                                                _1332 = 0u;
                                                _1333 = 0u;
                                            }
                                            uint _1342 = uint(_1325);
                                            _9946 = _1298;
                                            _9948 = _1325 ? (_1327 ? 254u : 255u) : _1227;
                                            _9950 = _1325 ? asuint(_1328) : _1228;
                                            _9952 = _1325 ? asuint(_1329) : _1229;
                                            _9954 = _1300;
                                            _9956 = _1302;
                                            _9958 = _1342;
                                            _9960 = 1u;
                                            _9962 = _1304;
                                            _9964 = _1306;
                                            _9966 = _1325 ? asuint(_1326) : asuint(_1254);
                                            _9968 = 4u & _1342;
                                            _9970 = _1252;
                                            _9972 = uint(_1270);
                                            _9974 = uint(_1270 >> 32ull);
                                            _9976 = asuint(_1260);
                                            _9978 = asuint(_1262);
                                            _9980 = _1325 ? _1330 : 0u;
                                            _9982 = _1325 ? _1331 : 0u;
                                            _9984 = _1325 ? _1332 : 0u;
                                            _9986 = _1325 ? _1333 : 0u;
                                            _10017 = true;
                                        }
                                        _9947 = _9946;
                                        _9949 = _9948;
                                        _9951 = _9950;
                                        _9953 = _9952;
                                        _9955 = _9954;
                                        _9957 = _9956;
                                        _9959 = _9958;
                                        _9961 = _9960;
                                        _9963 = _9962;
                                        _9965 = _9964;
                                        _9967 = _9966;
                                        _9969 = _9968;
                                        _9971 = _9970;
                                        _9973 = _9972;
                                        _9975 = _9974;
                                        _9977 = _9976;
                                        _9979 = _9978;
                                        _9981 = _9980;
                                        _9983 = _9982;
                                        _9985 = _9984;
                                        _9987 = _9986;
                                        _10018 = _10017;
                                    }
                                    else
                                    {
                                        _9947 = _1170;
                                        _9949 = _1227;
                                        _9951 = _1228;
                                        _9953 = _1229;
                                        _9955 = _1172;
                                        _9957 = _1176;
                                        _9959 = _1225;
                                        _9961 = 0u;
                                        _9963 = _1180;
                                        _9965 = _1182;
                                        _9967 = _1226;
                                        _9969 = _1233;
                                        _9971 = _1252;
                                        _9973 = _1123;
                                        _9975 = _1125;
                                        _9977 = _1184;
                                        _9979 = _473;
                                        _9981 = _1219;
                                        _9983 = _1220;
                                        _9985 = _1221;
                                        _9987 = _1222;
                                        _10018 = true;
                                    }
                                    _1348 = _9947;
                                    _1349 = _9949;
                                    _1350 = _9951;
                                    _1351 = _9953;
                                    _1352 = _9955;
                                    _1353 = _9957;
                                    _1354 = _9959;
                                    _1355 = _9961;
                                    _1356 = _9963;
                                    _1357 = _9965;
                                    _1358 = _9967;
                                    _1359 = _9969;
                                    _1360 = _9971;
                                    _1361 = _9973;
                                    _1362 = _9975;
                                    _1363 = _9977;
                                    _1364 = _9979;
                                    _1365 = _9981;
                                    _1366 = _9983;
                                    _1367 = _9985;
                                    _1368 = _9987;
                                    _8799 = _10018;
                                }
                                else
                                {
                                    _1348 = _1170;
                                    _1349 = _1227;
                                    _1350 = _1228;
                                    _1351 = _1229;
                                    _1352 = _1172;
                                    _1353 = _1176;
                                    _1354 = _1225;
                                    _1355 = 0u;
                                    _1356 = _1180;
                                    _1357 = _1182;
                                    _1358 = _1226;
                                    _1359 = _1233;
                                    _1360 = 0u;
                                    _1361 = _1123;
                                    _1362 = _1125;
                                    _1363 = _1184;
                                    _1364 = _473;
                                    _1365 = _1219;
                                    _1366 = _1220;
                                    _1367 = _1221;
                                    _1368 = _1222;
                                    _8799 = true;
                                }
                                uint _9326;
                                uint _9343;
                                uint _9360;
                                uint _9377;
                                uint _9394;
                                uint _9411;
                                uint _9428;
                                uint _9445;
                                uint _9462;
                                uint _9479;
                                uint _9496;
                                uint _9513;
                                uint _9530;
                                uint _9547;
                                uint _9564;
                                uint _9581;
                                uint _9598;
                                uint _9615;
                                uint _9632;
                                uint _9649;
                                uint _9666;
                                uint _9683;
                                uint _9700;
                                uint _9717;
                                uint _9734;
                                bool _9992;
                                if (_8799)
                                {
                                    float _1371 = asfloat(_1358);
                                    bool _1374 = 0u != _1354;
                                    uint _1375 = uint(asfloat(_1348) <= _1371);
                                    uint _1376 = _1374 ? ((4u > _1359) ? 1u : 2u) : 0u;
                                    // The count of site 5 or 8 past 0xfffe counts as a hit (0x9728-0x9738), and the ray
                                    // then takes the nearest back face for its result (0x97a0).
                                    bool _1377 = (65534u < site58_count) || (0u != _1376);
                                    uint _1464;
                                    uint _1465;
                                    uint _1466;
                                    uint _1467;
                                    uint _1468;
                                    uint _1469;
                                    uint _1470;
                                    uint _1471;
                                    uint _1472;
                                    uint _1473;
                                    uint _1474;
                                    uint _1475;
                                    uint _1476;
                                    uint _1477;
                                    uint _1478;
                                    if (!_1377)
                                    {
                                        _1464 = _1352;
                                        _1465 = _1353;
                                        _1466 = _1354;
                                        _1467 = _1376;
                                        _1468 = 0u;
                                        _1469 = _1356;
                                        _1470 = _1354;
                                        _1471 = _1357;
                                        _1472 = 0u;
                                        _1473 = _1359;
                                        _1474 = _1361;
                                        _1475 = _1362;
                                        _1476 = _1364;
                                        _1477 = 0u;
                                        _1478 = 1u;
                                    }
                                    else
                                    {
                                        uint64_t _1384 = (uint64_t(_1361) | (uint64_t(_1362) << 32ull)) << 8ull;
                                        uint64_t _1389 = uint64_t(_1354 >> 3u) << 6ull;
                                        uint _1391 = uint(_1389);
                                        uint _1393 = uint(_1389 >> 32ull);
                                        float _1394 = asfloat(_1356);
                                        float _1395 = 9.9999997473787516355514526367188e-05f + _1394;
                                        uint _1397 = 255u & uint(_1384 >> 32ull);
                                        uint _1398 = _1391 + uint(_1384);
                                        bool _1400 = (65534u < site58_count) || (_1371 > _1395);
                                        uint _1403 = (_1393 + _1397) + uint(_1398 < _1391);
                                        uint _1404 = 52u | _1398;
                                        bool _1407 = !_1374;
                                        bool _1408 = _1374 ? _1407 : true;
                                        uint _1413;
                                        uint _1414;
                                        if (_1408)
                                        {
                                            _1413 = 0u;
                                            _1414 = _1364;
                                        }
                                        else
                                        {
                                            _1413 = _1367 >> 8u;
                                            _1414 = 48u | _1391;
                                        }
                                        uint _1415 = _1413 + (16777215u & _1365);
                                        uint _1421;
                                        uint _1422;
                                        if (_1374 ? (_1400 || _1407) : true)
                                        {
                                            _1421 = _1400 ? 1023u : 0u;
                                            _1422 = _1414;
                                        }
                                        else
                                        {
                                            _1421 = _1367 >> 8u;
                                            _1422 = 48u | _1391;
                                        }
                                        uint _1424 = _1358 | _1356;
                                        uint _1433 = _1400 ? 0u : _1352;
                                        float _1436 = asfloat(_1360);
                                        float _1437 = asfloat(_1400 ? asuint(((_1424 & 2147483647u) == 0u) ? asfloat(_1424) : min(_1371, _1394)) : _1398) + _1436;
                                        uint _1439 = _1400 ? asuint(_1437) : _1354;
                                        uint _9931;
                                        uint _9933;
                                        uint _9934;
                                        uint _9935;
                                        uint _9936;
                                        uint _9937;
                                        uint _9938;
                                        uint _9939;
                                        uint _9940;
                                        uint _9941;
                                        uint _9942;
                                        uint _9943;
                                        uint _9944;
                                        uint _9945;
                                        if (_1400)
                                        {
                                            _9931 = _1433;
                                            _9933 = _1439;
                                            _9934 = _1421;
                                            _9935 = _1400 ? 4294967295u : _1397;
                                            _9936 = _1400 ? 4294967295u : _1356;
                                            _9937 = _1351;
                                            _9938 = _1350;
                                            _9939 = _1400 ? 0u : _1413;
                                            _9940 = _1415;
                                            _9941 = _1404;
                                            _9942 = _1403;
                                            _9943 = _1422;
                                            _9944 = _1391;
                                            _9945 = _1393;
                                        }
                                        else
                                        {
                                            uint _1447;
                                            uint _1448;
                                            uint _1449;
                                            if (_1408)
                                            {
                                                _1447 = 4294967295u;
                                                _1448 = _1404;
                                                _1449 = _1403;
                                            }
                                            else
                                            {
                                                uint64_t _1443 = uint64_t(_1439 >> 3u) << 6ull;
                                                _1447 = _1368;
                                                _1448 = uint(_1443);
                                                _1449 = uint(_1443 >> 32ull);
                                            }
                                            float _1452 = _1371 + _1436;
                                            _9931 = (asfloat(_1433) <= _1371) ? _1353 : 0u;
                                            _9933 = asuint(_1452);
                                            _9934 = _1421;
                                            _9935 = _1447;
                                            _9936 = 65535u & _1366;
                                            _9937 = _1351;
                                            _9938 = _1350;
                                            _9939 = uint(254u == _1349);
                                            _9940 = _1415;
                                            _9941 = _1448;
                                            _9942 = _1449;
                                            _9943 = _1422;
                                            _9944 = _1391;
                                            _9945 = _1393;
                                        }
                                        _1464 = _9931;
                                        _1465 = 0u;
                                        _1466 = _9933;
                                        _1467 = _9934;
                                        _1468 = _9935;
                                        _1469 = _9936;
                                        _1470 = _9937;
                                        _1471 = _9938;
                                        _1472 = _9939;
                                        _1473 = _9940;
                                        _1474 = _9941;
                                        _1475 = _9942;
                                        _1476 = _9943;
                                        _1477 = _9944;
                                        _1478 = _9945;
                                    }
                                    uint _9325;
                                    uint _9342;
                                    uint _9359;
                                    uint _9376;
                                    uint _9393;
                                    uint _9410;
                                    uint _9427;
                                    uint _9444;
                                    uint _9461;
                                    uint _9478;
                                    uint _9495;
                                    uint _9512;
                                    uint _9529;
                                    uint _9546;
                                    uint _9563;
                                    uint _9580;
                                    uint _9597;
                                    uint _9614;
                                    uint _9631;
                                    uint _9648;
                                    uint _9665;
                                    uint _9682;
                                    uint _9699;
                                    uint _9716;
                                    uint _9733;
                                    if (_1377)
                                    {
                                        _9325 = _1237;
                                        _9342 = _1375;
                                        _9359 = _1349;
                                        _9376 = _1350;
                                        _9393 = _1351;
                                        _9410 = _1464;
                                        _9427 = _1234;
                                        _9444 = _1465;
                                        _9461 = _1466;
                                        _9478 = _1467;
                                        _9495 = _1355;
                                        _9512 = _1468;
                                        _9529 = _1469;
                                        _9546 = _1470;
                                        _9563 = _1471;
                                        _9580 = _1472;
                                        _9597 = _1358;
                                        _9614 = _1473;
                                        _9631 = _1360;
                                        _9648 = _1474;
                                        _9665 = _1475;
                                        _9682 = _1363;
                                        _9699 = _1476;
                                        _9716 = _1477;
                                        _9733 = _1478;
                                    }
                                    else
                                    {
                                        float _1479 = asfloat(_1469);
                                        bool _1480 = 10000.0f > _1479;
                                        float _1483 = asfloat(_1360) + _1479;
                                        _9325 = _1237;
                                        _9342 = _1375;
                                        _9359 = _1349;
                                        _9376 = _1350;
                                        _9393 = _1351;
                                        _9410 = 0u;
                                        _9427 = _1234;
                                        _9444 = (10000.0f <= _1479) ? 4294967295u : 0u;
                                        _9461 = _1480 ? asuint(_1483) : 3212836864u;
                                        _9478 = _1480 ? 1023u : 4294967295u;
                                        _9495 = 0u;
                                        _9512 = 4294967295u;
                                        _9529 = 4294967295u;
                                        _9546 = 0u;
                                        _9563 = 0u;
                                        _9580 = 0u;
                                        _9597 = _1358;
                                        _9614 = 4294967295u;
                                        _9631 = _1360;
                                        _9648 = _1474;
                                        _9665 = _1475;
                                        _9682 = _1363;
                                        _9699 = _1476;
                                        _9716 = _1477;
                                        _9733 = _1478;
                                    }
                                    _9326 = _9325;
                                    _9343 = _9342;
                                    _9360 = _9359;
                                    _9377 = _9376;
                                    _9394 = _9393;
                                    _9411 = _9410;
                                    _9428 = _9427;
                                    _9445 = _9444;
                                    _9462 = _9461;
                                    _9479 = _9478;
                                    _9496 = _9495;
                                    _9513 = _9512;
                                    _9530 = _9529;
                                    _9547 = _9546;
                                    _9564 = _9563;
                                    _9581 = _9580;
                                    _9598 = _9597;
                                    _9615 = _9614;
                                    _9632 = _9631;
                                    _9649 = _9648;
                                    _9666 = _9665;
                                    _9683 = _9682;
                                    _9700 = _9699;
                                    _9717 = _9716;
                                    _9734 = _9733;
                                    _9992 = true;
                                }
                                else
                                {
                                    _9326 = _571;
                                    _9343 = _571;
                                    _9360 = _571;
                                    _9377 = _571;
                                    _9394 = _571;
                                    _9411 = _571;
                                    _9428 = _571;
                                    _9445 = _571;
                                    _9462 = _571;
                                    _9479 = _571;
                                    _9496 = _571;
                                    _9513 = _571;
                                    _9530 = _571;
                                    _9547 = _571;
                                    _9564 = _571;
                                    _9581 = _571;
                                    _9598 = _571;
                                    _9615 = _571;
                                    _9632 = _571;
                                    _9649 = _571;
                                    _9666 = _571;
                                    _9683 = _571;
                                    _9700 = _571;
                                    _9717 = _571;
                                    _9734 = _571;
                                    _9992 = false;
                                }
                                _9327 = _9326;
                                _9344 = _9343;
                                _9361 = _9360;
                                _9378 = _9377;
                                _9395 = _9394;
                                _9412 = _9411;
                                _9429 = _9428;
                                _9446 = _9445;
                                _9463 = _9462;
                                _9480 = _9479;
                                _9497 = _9496;
                                _9514 = _9513;
                                _9531 = _9530;
                                _9548 = _9547;
                                _9565 = _9564;
                                _9582 = _9581;
                                _9599 = _9598;
                                _9616 = _9615;
                                _9633 = _9632;
                                _9650 = _9649;
                                _9667 = _9666;
                                _9684 = _9683;
                                _9701 = _9700;
                                _9718 = _9717;
                                _9735 = _9734;
                                _9993 = _9992;
                            }
                            _9328 = _9327;
                            _9345 = _9344;
                            _9362 = _9361;
                            _9379 = _9378;
                            _9396 = _9395;
                            _9413 = _9412;
                            _9430 = _9429;
                            _9447 = _9446;
                            _9464 = _9463;
                            _9481 = _9480;
                            _9498 = _9497;
                            _9515 = _9514;
                            _9532 = _9531;
                            _9549 = _9548;
                            _9566 = _9565;
                            _9583 = _9582;
                            _9600 = _9599;
                            _9617 = _9616;
                            _9634 = _9633;
                            _9651 = _9650;
                            _9668 = _9667;
                            _9685 = _9684;
                            _9702 = _9701;
                            _9719 = _9718;
                            _9736 = _9735;
                            _9994 = _9993;
                        }
                        _9329 = _9328;
                        _9346 = _9345;
                        _9363 = _9362;
                        _9380 = _9379;
                        _9397 = _9396;
                        _9414 = _9413;
                        _9431 = _9430;
                        _9448 = _9447;
                        _9465 = _9464;
                        _9482 = _9481;
                        _9499 = _9498;
                        _9516 = _9515;
                        _9533 = _9532;
                        _9550 = _9549;
                        _9567 = _9566;
                        _9584 = _9583;
                        _9601 = _9600;
                        _9618 = _9617;
                        _9635 = _9634;
                        _9652 = _9651;
                        _9669 = _9668;
                        _9686 = _9685;
                        _9703 = _9702;
                        _9720 = _9719;
                        _9737 = _9736;
                        _9995 = _9994;
                    }
                    _9330 = _9329;
                    _9347 = _9346;
                    _9364 = _9363;
                    _9381 = _9380;
                    _9398 = _9397;
                    _9415 = _9414;
                    _9432 = _9431;
                    _9449 = _9448;
                    _9466 = _9465;
                    _9483 = _9482;
                    _9500 = _9499;
                    _9517 = _9516;
                    _9534 = _9533;
                    _9551 = _9550;
                    _9568 = _9567;
                    _9585 = _9584;
                    _9602 = _9601;
                    _9619 = _9618;
                    _9636 = _9635;
                    _9653 = _9652;
                    _9670 = _9669;
                    _9687 = _9686;
                    _9704 = _9703;
                    _9721 = _9720;
                    _9738 = _9737;
                    _9996 = _9995;
                    _10016 = false;
                }
                _9331 = _9330;
                _9348 = _9347;
                _9365 = _9364;
                _9382 = _9381;
                _9399 = _9398;
                _9416 = _9415;
                _9433 = _9432;
                _9450 = _9449;
                _9467 = _9466;
                _9484 = _9483;
                _9501 = _9500;
                _9518 = _9517;
                _9535 = _9534;
                _9552 = _9551;
                _9569 = _9568;
                _9586 = _9585;
                _9603 = _9602;
                _9620 = _9619;
                _9637 = _9636;
                _9654 = _9653;
                _9671 = _9670;
                _9688 = _9687;
                _9705 = _9704;
                _9722 = _9721;
                _9739 = _9738;
                _9997 = _9996;
                _8795 = _10016;
            }
            uint _9332;
            uint _9349;
            uint _9366;
            uint _9383;
            uint _9400;
            uint _9417;
            uint _9434;
            uint _9451;
            uint _9468;
            uint _9485;
            uint _9502;
            uint _9519;
            uint _9536;
            uint _9553;
            uint _9570;
            uint _9587;
            uint _9604;
            uint _9621;
            uint _9638;
            uint _9655;
            uint _9672;
            uint _9689;
            uint _9706;
            uint _9723;
            uint _9740;
            bool _9998;
            if (_8795)
            {
                _9332 = 31u;
                _9349 = 0u;
                _9366 = 0u;
                _9383 = 0u;
                _9400 = 0u;
                _9417 = 0u;
                _9434 = 0u;
                _9451 = 4294967295u;
                _9468 = 3212836864u;
                _9485 = 4294967295u;
                _9502 = 0u;
                _9519 = 4294967295u;
                _9536 = 4294967295u;
                _9553 = 0u;
                _9570 = 0u;
                _9587 = 0u;
                _9604 = 0u;
                _9621 = 4294967295u;
                _9638 = 0u;
                _9655 = 0u;
                _9672 = 0u;
                _9689 = 0u;
                _9706 = 0u;
                _9723 = 0u;
                _9740 = 0u;
                _9998 = true;
            }
            else
            {
                _9332 = _9331;
                _9349 = _9348;
                _9366 = _9365;
                _9383 = _9382;
                _9400 = _9399;
                _9417 = _9416;
                _9434 = _9433;
                _9451 = _9450;
                _9468 = _9467;
                _9485 = _9484;
                _9502 = _9501;
                _9519 = _9518;
                _9536 = _9535;
                _9553 = _9552;
                _9570 = _9569;
                _9587 = _9586;
                _9604 = _9603;
                _9621 = _9620;
                _9638 = _9637;
                _9655 = _9654;
                _9672 = _9671;
                _9689 = _9688;
                _9706 = _9705;
                _9723 = _9722;
                _9740 = _9739;
                _9998 = _9997;
            }
            _9337 = _9332;
            _9354 = _9349;
            _9371 = _9366;
            _9388 = _9383;
            _9405 = _9400;
            _9422 = _9417;
            _9439 = _9434;
            _9456 = _9451;
            _9473 = _9468;
            _9490 = _9485;
            _9507 = _9502;
            _9524 = _9519;
            _9541 = _9536;
            _9558 = _9553;
            _9575 = _9570;
            _9592 = _9587;
            _9609 = _9604;
            _9626 = _9621;
            _9643 = _9638;
            _9660 = _9655;
            _9677 = _9672;
            _9694 = _9689;
            _9711 = _9706;
            _9728 = _9723;
            _9745 = _9740;
            _10003 = _9998;
        }
        _2759 = _9337;
        _2760 = _9354;
        _2761 = _9371;
        _2762 = _9388;
        _2763 = _9405;
        _2764 = _9422;
        _2765 = _9439;
        _2766 = _9456;
        _2767 = _9473;
        _2768 = _9490;
        _2769 = _9507;
        _2770 = _9524;
        _2771 = _9541;
        _2772 = _9558;
        _2773 = _9575;
        _2774 = _9592;
        _2775 = _9609;
        _2776 = _9626;
        _2777 = _9643;
        _2778 = _9660;
        _2779 = _9677;
        _2780 = _9694;
        _2781 = _9711;
        _2782 = _9728;
        _2783 = _9745;
        _8781 = _10003;
    }
    if (_8781)
    {
        bool _2784 = 4294967295u == _2766;
        uint _4172;
        uint _4173;
        uint _4174;
        uint _4175;
        uint _4176;
        uint _4177;
        uint _4178;
        uint _4179;
        uint _4180;
        uint _4181;
        uint _4182;
        uint _4183;
        uint _4184;
        uint _4185;
        uint _4186;
        uint _4187;
        uint _4188;
        uint _4189;
        uint _4190;
        uint _4191;
        uint _4192;
        bool _8803;
        if (_2784)
        {
            float _2785 = asfloat(_1003);
            float _2786 = 0.89999997615814208984375f * _2785;
            float _2789 = (_2785 == 0.0f) ? 0.0f : _2786;
            float _2792 = mad(_2789, _776, _472);
            uint _2793 = asuint(_2792);
            float _2794 = mad(_2789, _766, _470);
            uint _2795 = asuint(_2794);
            float _2796 = mad(_2789, _733, _474);
            uint _2797 = asuint(_2796);
            uint _2798 = (_677 >= 0.0f) ? _678 : 1176256512u;
            float _2799 = _2792 * _2792;
            uint _2803 = (_2795 >> 23u) & 255u;
            bool _2807 = _2803 == 255u;
            bool _2808 = (_2795 & 8388607u) == 0u;
            uint _2813 = _2807 ? 9u : ((_2803 == 0u) ? (_2808 ? 6u : 7u) : 8u);
            uint _2820 = ((!_2808) && _2807) ? uint((_2795 & 4194304u) != 0u) : (((_2795 >> 31u) != 0u) ? (11u - _2813) : _2813);
            bool _2823 = ((3u >> _2820) & 1u) != 0u;
            uint _2825 = (_2793 >> 23u) & 255u;
            bool _2829 = _2825 == 255u;
            bool _2830 = (_2793 & 8388607u) == 0u;
            uint _2835 = _2829 ? 9u : ((_2825 == 0u) ? (_2830 ? 6u : 7u) : 8u);
            uint _2842 = ((!_2830) && _2829) ? uint((_2793 & 4194304u) != 0u) : (((_2793 >> 31u) != 0u) ? (11u - _2835) : _2835);
            bool _2845 = ((3u >> _2842) & 1u) != 0u;
            uint _2847 = (_2797 >> 23u) & 255u;
            bool _2851 = _2847 == 255u;
            bool _2852 = (_2797 & 8388607u) == 0u;
            uint _2857 = _2851 ? 9u : ((_2847 == 0u) ? (_2852 ? 6u : 7u) : 8u);
            uint _2864 = ((!_2852) && _2851) ? uint((_2797 & 4194304u) != 0u) : (((_2797 >> 31u) != 0u) ? (11u - _2857) : _2857);
            bool _2867 = ((3u >> _2864) & 1u) != 0u;
            float _2869 = mad(_2796, _2796, mad(_2794, _2794, (_2792 == 0.0f) ? 0.0f : _2799));
            uint _2870 = asuint(_2869);
            float _2871 = sqrt(_2869);
            bool _2874 = _2871 > abs(_928);
            uint _3314;
            uint _3315;
            uint _3316;
            uint _3317;
            uint _3318;
            uint _3319;
            uint _3320;
            uint _3321;
            uint _3322;
            uint _3323;
            uint _3324;
            uint _3325;
            uint _3326;
            uint _3327;
            uint _3328;
            uint _3329;
            uint _3330;
            uint _3331;
            uint _3332;
            uint _3333;
            uint _3334;
            uint _3335;
            uint _3336;
            uint _3337;
            bool _8805;
            if (_2874)
            {
                uint _9193;
                uint _9198;
                uint _9203;
                uint _9208;
                uint _9213;
                uint _9218;
                uint _9223;
                uint _9228;
                uint _9233;
                uint _9238;
                uint _9243;
                uint _9248;
                uint _9253;
                uint _9258;
                uint _9263;
                uint _9268;
                uint _9273;
                uint _9278;
                uint _9283;
                uint _9288;
                uint _9293;
                uint _9298;
                uint _9303;
                uint _9308;
                bool _10025;
                if (_2823 || (_2845 || _2867))
                {
                    _9193 = _2761;
                    _9198 = _2762;
                    _9203 = _2763;
                    _9208 = _2798;
                    _9213 = _2795;
                    _9218 = 3212836864u;
                    _9223 = 4294967295u;
                    _9228 = 0u;
                    _9233 = 4294967295u;
                    _9238 = 4294967295u;
                    _9243 = 0u;
                    _9248 = 0u;
                    _9253 = 0u;
                    _9258 = _2793;
                    _9263 = _2797;
                    _9268 = 4294967295u;
                    _9273 = 0u;
                    _9278 = 4294967295u;
                    _9283 = 31u;
                    _9288 = 0u;
                    _9293 = _2870;
                    _9298 = 0u;
                    _9303 = _2782;
                    _9308 = _2783;
                    _10025 = true;
                }
                else
                {
                    uint _9192;
                    uint _9197;
                    uint _9202;
                    uint _9207;
                    uint _9212;
                    uint _9217;
                    uint _9222;
                    uint _9227;
                    uint _9232;
                    uint _9237;
                    uint _9242;
                    uint _9247;
                    uint _9252;
                    uint _9257;
                    uint _9262;
                    uint _9267;
                    uint _9272;
                    uint _9277;
                    uint _9282;
                    uint _9287;
                    uint _9292;
                    uint _9297;
                    uint _9302;
                    uint _9307;
                    bool _10024;
                    if ((((516u >> _2842) & 1u) != 0u) || ((((516u >> _2820) & 1u) != 0u) || (((516u >> _2864) & 1u) != 0u)))
                    {
                        _9192 = _2761;
                        _9197 = _2762;
                        _9202 = _2763;
                        _9207 = _2798;
                        _9212 = _2795;
                        _9217 = 3212836864u;
                        _9222 = 4294967295u;
                        _9227 = 0u;
                        _9232 = 4294967295u;
                        _9237 = 4294967295u;
                        _9242 = 0u;
                        _9247 = 0u;
                        _9252 = 0u;
                        _9257 = _2793;
                        _9262 = _2797;
                        _9267 = 4294967295u;
                        _9272 = 0u;
                        _9277 = 4294967295u;
                        _9282 = 31u;
                        _9287 = 0u;
                        _9292 = _2870;
                        _9297 = 0u;
                        _9302 = _2782;
                        _9307 = _2783;
                        _10024 = true;
                    }
                    else
                    {
                        uint _2889 = (_777 >> 23u) & 255u;
                        bool _2893 = _2889 == 255u;
                        bool _2894 = (_777 & 8388607u) == 0u;
                        uint _2899 = _2893 ? 9u : ((_2889 == 0u) ? (_2894 ? 6u : 7u) : 8u);
                        uint _2906 = ((!_2894) && _2893) ? uint((_777 & 4194304u) != 0u) : (((_777 >> 31u) != 0u) ? (11u - _2899) : _2899);
                        uint _2911 = (_767 >> 23u) & 255u;
                        bool _2915 = _2911 == 255u;
                        bool _2916 = (_767 & 8388607u) == 0u;
                        uint _2921 = _2915 ? 9u : ((_2911 == 0u) ? (_2916 ? 6u : 7u) : 8u);
                        uint _2928 = ((!_2916) && _2915) ? uint((_767 & 4194304u) != 0u) : (((_767 >> 31u) != 0u) ? (11u - _2921) : _2921);
                        uint _2933 = (_734 >> 23u) & 255u;
                        bool _2937 = _2933 == 255u;
                        bool _2938 = (_734 & 8388607u) == 0u;
                        uint _2943 = _2937 ? 9u : ((_2933 == 0u) ? (_2938 ? 6u : 7u) : 8u);
                        uint _2950 = ((!_2938) && _2937) ? uint((_734 & 4194304u) != 0u) : (((_734 >> 31u) != 0u) ? (11u - _2943) : _2943);
                        uint _9191;
                        uint _9196;
                        uint _9201;
                        uint _9206;
                        uint _9211;
                        uint _9216;
                        uint _9221;
                        uint _9226;
                        uint _9231;
                        uint _9236;
                        uint _9241;
                        uint _9246;
                        uint _9251;
                        uint _9256;
                        uint _9261;
                        uint _9266;
                        uint _9271;
                        uint _9276;
                        uint _9281;
                        uint _9286;
                        uint _9291;
                        uint _9296;
                        uint _9301;
                        uint _9306;
                        bool _10023;
                        if ((((3u >> _2906) & 1u) != 0u) || ((((3u >> _2928) & 1u) != 0u) || (((3u >> _2950) & 1u) != 0u)))
                        {
                            _9191 = _2761;
                            _9196 = _2762;
                            _9201 = _2763;
                            _9206 = _2798;
                            _9211 = _2795;
                            _9216 = 3212836864u;
                            _9221 = 4294967295u;
                            _9226 = 0u;
                            _9231 = 4294967295u;
                            _9236 = 4294967295u;
                            _9241 = 0u;
                            _9246 = 0u;
                            _9251 = 0u;
                            _9256 = _2793;
                            _9261 = _2797;
                            _9266 = 4294967295u;
                            _9271 = 0u;
                            _9276 = 4294967295u;
                            _9281 = 31u;
                            _9286 = 0u;
                            _9291 = _2870;
                            _9296 = 0u;
                            _9301 = _2782;
                            _9306 = _2783;
                            _10023 = true;
                        }
                        else
                        {
                            uint _9190;
                            uint _9195;
                            uint _9200;
                            uint _9205;
                            uint _9210;
                            uint _9215;
                            uint _9220;
                            uint _9225;
                            uint _9230;
                            uint _9235;
                            uint _9240;
                            uint _9245;
                            uint _9250;
                            uint _9255;
                            uint _9260;
                            uint _9265;
                            uint _9270;
                            uint _9275;
                            uint _9280;
                            uint _9285;
                            uint _9290;
                            uint _9295;
                            uint _9300;
                            uint _9305;
                            bool _10022;
                            if ((((516u >> _2906) & 1u) != 0u) || ((((516u >> _2928) & 1u) != 0u) || (((516u >> _2950) & 1u) != 0u)))
                            {
                                _9190 = _2761;
                                _9195 = _2762;
                                _9200 = _2763;
                                _9205 = _2798;
                                _9210 = _2795;
                                _9215 = 3212836864u;
                                _9220 = 4294967295u;
                                _9225 = 0u;
                                _9230 = 4294967295u;
                                _9235 = 4294967295u;
                                _9240 = 0u;
                                _9245 = 0u;
                                _9250 = 0u;
                                _9255 = _2793;
                                _9260 = _2797;
                                _9265 = 4294967295u;
                                _9270 = 0u;
                                _9275 = 4294967295u;
                                _9280 = 31u;
                                _9285 = 0u;
                                _9290 = _2870;
                                _9295 = 0u;
                                _9300 = _2782;
                                _9305 = _2783;
                                _10022 = true;
                            }
                            else
                            {
                                uint _2982 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u;
                                _67[_2982 >> 2u] = 4294967295u;
                                float _2985 = asfloat(_2798);
                                bool _3017 = ((((((0.0f <= _2985) && (!(isnan(_2794) || isnan(_2794)))) && (!(isnan(_2792) || isnan(_2792)))) && (!(isnan(_2796) || isnan(_2796)))) && (!(isnan(_766) || isnan(_766)))) && (!(isnan(_776) || isnan(_776)))) && (!(isnan(_733) || isnan(_733)));
                                if (_3017)
                                {
                                    RayDesc _20ident = {float3(_2794, _2792, _2796), 0.0f, float3(_766, _776, _733), _2985};
                                    // Site 3 (console entry 0x2b48): structure view 1, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                    _2986.TraceRayInline(_49, 2u, 88u, _20ident);
                                }
                                uint _3022;
                                uint _3024;
                                uint _3025;
                                uint _3027;
                                uint _3029;
                                _3022 = 1176256512u;
                                _3024 = 0u;
                                _3025 = 1176256512u;
                                _3027 = 31u;
                                _3029 = _2783;
                                uint _3030;
                                uint _3023;
                                uint _3026;
                                uint _3028;
                                uint site3_count = 0u;
                                uint site3_cap = 0u;
                                for (;;)
                                {
                                    bool _3032;
                                    if (_3017)
                                    {
                                        bool _3031 = _2986.Proceed();
                                        _3032 = _3031;
                                    }
                                    else
                                    {
                                        _3032 = false;
                                    }
                                    if (!(0u != uint(_3032)))
                                    {
                                        break;
                                    }
                                    // The title's stop (console 0x2d04-0x2d0c): the count past 0xfffe ends the walk
                                    // with the cap flag all ones.
                                    site3_count = site3_count + 1u;
                                    if (site3_count > 65534u)
                                    {
                                        _2986.Abort();
                                        site3_cap = 4294967295u;
                                        break;
                                    }
                                    float _3176 = _2986.CandidateTriangleRayT();
                                    bool _3177 = _2986.CandidateTriangleFrontFace();
                                    _3030 = asuint(_3176);
                                    uint _3179 = _2986.CandidateInstanceID();
                                    uint _3180 = _2986.CandidateInstanceContributionToHitGroupIndex();
                                    uint _3181 = _2986.CandidateGeometryIndex();
                                    uint _3185 = ((_3181 << 8u) >> 8u) + (16777215u & _3180);
                                    uint _3186 = _3185 * 116u;
                                    uint _3200 = _3186 + shift_4_416;
                                    uint _3210 = asuint(asfloat(raw_4_416.Load<uint>((min(_3200, 2147483584u) >> 2u) * 4 + 0)));
                                    uint _3211 = 4096u & _3210;
                                    uint _3290;
                                    if (0u == _3211)
                                    {
                                        uint _3213 = 2048u & _3210;
                                        bool _3214 = 0u == _3213;
                                        uint _3284;
                                        uint _3285;
                                        uint _3286;
                                        uint _3287;
                                        if (_3214)
                                        {
                                            uint _3215 = 245760u & _3210;
                                            bool _3216 = 0u == _3215;
                                            uint _3276;
                                            uint _3277;
                                            uint _3278;
                                            uint _3279;
                                            if (_3216)
                                            {
                                                uint _3217 = _3186 + 4u;
                                                uint _3231 = _3217 + shift_4_416;
                                                bool _3245 = 254u == (_3177 ? 254u : 255u);
                                                bool _3248 = 1u == (1u & (_3210 >> 9u));
                                                bool _3249 = 1u == (1u & (_3210 >> 8u));
                                                uint _3255 = (_3245 || (_3249 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_3231, 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _3210))))) ? 1176256512u : _3030;
                                                uint _3261 = _3022 | _3255;
                                                uint _3270;
                                                uint _3271;
                                                if (_3248 ? (!(_3176 < asfloat(_3025))) : true)
                                                {
                                                    _3270 = _3025;
                                                    _3271 = _3027;
                                                }
                                                else
                                                {
                                                    _3270 = _3030;
                                                    _3271 = 1023u & _3179;
                                                }
                                                _3276 = _3270;
                                                _3277 = asuint(((_3261 & 2147483647u) == 0u) ? asfloat(_3261) : min(asfloat(_3022), asfloat(_3255)));
                                                _3278 = (_3245 ? (!_3248) : (_3248 ? false : _3249)) ? 4294967295u : 0u;
                                                _3279 = _3271;
                                            }
                                            else
                                            {
                                                _3276 = _3210;
                                                _3277 = _3185;
                                                _3278 = _3215;
                                                _3279 = _3211;
                                            }
                                            uint _9309;
                                            uint _9310;
                                            uint _9311;
                                            uint _9312;
                                            if (_3216)
                                            {
                                                _9309 = _3277;
                                                _9310 = _3276;
                                                _9311 = _3279;
                                                _9312 = _3278;
                                            }
                                            else
                                            {
                                                _9309 = _3022;
                                                _9310 = _3025;
                                                _9311 = _3027;
                                                _9312 = 0u;
                                            }
                                            _3284 = _9309;
                                            _3285 = _9310;
                                            _3286 = _9311;
                                            _3287 = _9312;
                                        }
                                        else
                                        {
                                            _3284 = _3022;
                                            _3285 = _3025;
                                            _3286 = _3027;
                                            _3287 = _3213;
                                        }
                                        _3023 = _3284;
                                        _3026 = _3285;
                                        _3028 = _3286;
                                        _3290 = (!_3214) ? 0u : _3287;
                                    }
                                    else
                                    {
                                        _3023 = _3022;
                                        _3026 = _3025;
                                        _3028 = _3027;
                                        _3290 = 0u;
                                    }
                                    if (_3290 == 4294967295u)
                                    {
                                        _2986.CommitNonOpaqueTriangleHit();
                                    }
                                    _3022 = _3023;
                                    _3024 = 1u;
                                    _3025 = _3026;
                                    _3027 = _3028;
                                    _3029 = _3030;
                                }
                                uint _9189;
                                uint _9194;
                                uint _9199;
                                uint _9204;
                                uint _9209;
                                uint _9214;
                                uint _9219;
                                uint _9224;
                                uint _9229;
                                uint _9234;
                                uint _9239;
                                uint _9244;
                                uint _9249;
                                uint _9254;
                                uint _9259;
                                uint _9264;
                                uint _9269;
                                uint _9274;
                                uint _9279;
                                uint _9284;
                                uint _9289;
                                uint _9294;
                                uint _9299;
                                uint _9304;
                                bool _10021;
                                {
                                    bool _3048;
                                    float _3049;
                                    bool _3050;
                                    float _3051;
                                    float _3052;
                                    uint _3053;
                                    uint _3054;
                                    uint _3055;
                                    uint _3056;
                                    if (_3017)
                                    {
                                        uint _3035 = _2986.CommittedStatus();
                                        float _3037 = _2986.CommittedRayT();
                                        bool _3038 = false;
                                        float2 _3039 = 0.0f.xx;
                                        float2 _3041 = 0.0f.xx;
                                        uint _3043 = 0u;
                                        uint _3044 = 0u;
                                        uint _3045 = 0u;
                                        uint _3047 = 0u;
                                        // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                        [branch] if (_3035 == 1u)
                                        {
                                            _3038 = _2986.CommittedTriangleFrontFace();
                                            _3039 = _2986.CommittedTriangleBarycentrics();
                                            _3041 = _2986.CommittedTriangleBarycentrics();
                                            _3043 = _2986.CommittedInstanceContributionToHitGroupIndex();
                                            _3044 = _2986.CommittedInstanceIndex();
                                            _3045 = _2986.CommittedGeometryIndex();
                                            _3047 = _2986.CommittedPrimitiveIndex();
                                        }
                                        _3048 = _3035 == 1u;
                                        _3049 = _3037;
                                        _3050 = _3038;
                                        _3051 = _3039.x;
                                        _3052 = _3041.y;
                                        _3053 = _3043;
                                        _3054 = _3044;
                                        _3055 = _3045 << 8u;
                                        _3056 = _3047;
                                    }
                                    else
                                    {
                                        _3048 = false;
                                        _3049 = 0.0f;
                                        _3050 = false;
                                        _3051 = 0.0f;
                                        _3052 = 0.0f;
                                        _3053 = 0u;
                                        _3054 = 0u;
                                        _3055 = 0u;
                                        _3056 = 0u;
                                    }
                                    uint _3060 = _3048 ? _3053 : 0u;
                                    uint _3062 = _3048 ? _3055 : 0u;
                                    uint _3065 = uint(_3048);
                                    uint _3066 = _3048 ? asuint(_3049) : _2798;
                                    uint _3067 = _3048 ? (_3050 ? 254u : 255u) : _2761;
                                    float _3072 = asfloat(_3066);
                                    bool _3077 = 0u != _3065;
                                    uint _3078 = _3077 ? ((4u > (4u & _3065)) ? 1u : 2u) : 0u;
                                    // The walk's cap flag counts as a hit (0x3530, 0x3558), and the ray then takes the
                                    // nearest back face for its result (0x3584, 0x35b0).
                                    bool _3079 = (4294967295u == site3_cap) || (0u != _3078);
                                    uint _3148;
                                    uint _3149;
                                    uint _3150;
                                    uint _3151;
                                    uint _3152;
                                    uint _3153;
                                    uint _3154;
                                    uint _3155;
                                    uint _3156;
                                    uint _3157;
                                    uint _3158;
                                    uint _3159;
                                    if (!_3079)
                                    {
                                        _3148 = _3066;
                                        _3149 = _3078;
                                        _3150 = _3065;
                                        _3151 = _3022;
                                        _3152 = _3024;
                                        _3153 = _3025;
                                        _3154 = _2982;
                                        _3155 = _2793;
                                        _3156 = _2797;
                                        _3157 = _3027;
                                        _3158 = _2795;
                                        _3159 = _734;
                                    }
                                    else
                                    {
                                        float _3082 = asfloat(_3022);
                                        float _3083 = 9.9999997473787516355514526367188e-05f + _3082;
                                        uint64_t _3085 = uint64_t(_3065 >> 3u) << 6ull;
                                        uint _3086 = uint(_3085);
                                        uint _3088 = uint(_3085 >> 32ull);
                                        uint _3089 = _3086 + (_481 & 4294967040u);
                                        bool _3090 = (4294967295u == site3_cap) || (_3072 > _3083);
                                        bool _3093 = _3077 ? (!_3077) : true;
                                        uint _3101;
                                        uint _3102;
                                        uint _3103;
                                        uint _3104;
                                        if (_3093)
                                        {
                                            _3101 = _3060;
                                            _3102 = _2793;
                                            _3103 = _2797;
                                            _3104 = 0u;
                                        }
                                        else
                                        {
                                            _3101 = 48u | _3086;
                                            _3102 = _3088 + uint(_3077 && (_3077 && (_3086 < 0u)));
                                            _3103 = _3086;
                                            _3104 = _3062 >> 8u;
                                        }
                                        uint _3105 = _3104 + (16777215u & _3060);
                                        uint _3116;
                                        uint _3117;
                                        uint _3118;
                                        uint _3119;
                                        if (_3077 ? _3090 : true)
                                        {
                                            _3116 = _3090 ? 1023u : 0u;
                                            _3117 = _3101;
                                            _3118 = _3102;
                                            _3119 = _734;
                                        }
                                        else
                                        {
                                            _3116 = _3062 >> 8u;
                                            _3117 = 48u | _3086;
                                            _3118 = _3088 + uint(_3077 && (_3077 && (_3090 ? false : (_3086 < 0u))));
                                            _3119 = _3088;
                                        }
                                        uint _3121 = _3066 | _3022;
                                        uint _3127 = _3090 ? asuint(((_3121 & 2147483647u) == 0u) ? asfloat(_3121) : min(_3072, _3082)) : _3066;
                                        uint _9313;
                                        uint _9314;
                                        uint _9315;
                                        uint _9317;
                                        uint _9318;
                                        uint _9319;
                                        uint _9320;
                                        uint _9321;
                                        uint _9322;
                                        uint _9324;
                                        if (_3090)
                                        {
                                            _9313 = _3127;
                                            _9314 = _3089;
                                            _9315 = _3116;
                                            _9317 = _3090 ? 4294967295u : _3086;
                                            _9318 = _3090 ? 4294967295u : _3088;
                                            _9319 = _3090 ? 0u : _3117;
                                            _9320 = _3118;
                                            _9321 = _3103;
                                            _9322 = _3105;
                                            _9324 = _3119;
                                        }
                                        else
                                        {
                                            uint _3140;
                                            uint _3141;
                                            if (_3093)
                                            {
                                                _3140 = _3089;
                                                _3141 = 4294967295u;
                                            }
                                            else
                                            {
                                                uint _3132 = 7u & _3065;
                                                _3140 = ((_3077 && (_3077 && (2u > _3132))) ? ((_3132 << 2u) + 52u) : 52u) + _3086;
                                                _3141 = _3048 ? _3056 : 0u;
                                            }
                                            _9313 = _3127;
                                            _9314 = _3140;
                                            _9315 = _3116;
                                            _9317 = _3141;
                                            _9318 = 65535u & (_3048 ? _3054 : 0u);
                                            _9319 = uint(254u == _3067);
                                            _9320 = _3118;
                                            _9321 = _3103;
                                            _9322 = _3105;
                                            _9324 = _3119;
                                        }
                                        _3148 = _9313;
                                        _3149 = _9314;
                                        _3150 = _9315;
                                        _3151 = 1u;
                                        _3152 = _9317;
                                        _3153 = _9318;
                                        _3154 = _9319;
                                        _3155 = _9320;
                                        _3156 = _9321;
                                        _3157 = _9322;
                                        _3158 = 0u;
                                        _3159 = _9324;
                                    }
                                    uint _3166;
                                    uint _3167;
                                    uint _3168;
                                    uint _3169;
                                    uint _3170;
                                    uint _3171;
                                    uint _3172;
                                    uint _3173;
                                    uint _3174;
                                    uint _3175;
                                    if (_3079)
                                    {
                                        _3166 = _3048 ? asuint(_3051) : _2762;
                                        _3167 = _3048 ? asuint(_3052) : _2763;
                                        _3168 = _3148;
                                        _3169 = _3150;
                                        _3170 = _3151;
                                        _3171 = _3152;
                                        _3172 = _3153;
                                        _3173 = _3154;
                                        _3174 = _3157;
                                        _3175 = _3158;
                                    }
                                    else
                                    {
                                        float _3160 = asfloat(_3151);
                                        bool _3161 = 10000.0f > _3160;
                                        _3166 = 0u;
                                        _3167 = 0u;
                                        _3168 = _3161 ? _3151 : 3212836864u;
                                        _3169 = _3161 ? 1023u : 4294967295u;
                                        _3170 = 0u;
                                        _3171 = 4294967295u;
                                        _3172 = 4294967295u;
                                        _3173 = 0u;
                                        _3174 = 4294967295u;
                                        _3175 = (10000.0f <= _3160) ? 4294967295u : 0u;
                                    }
                                    _9189 = _3067;
                                    _9194 = _3166;
                                    _9199 = _3167;
                                    _9204 = _3168;
                                    _9209 = _3149;
                                    _9214 = _3168;
                                    _9219 = _3169;
                                    _9224 = _3170;
                                    _9229 = _3171;
                                    _9234 = _3172;
                                    _9239 = _3167;
                                    _9244 = _3166;
                                    _9249 = _3173;
                                    _9254 = _3155;
                                    _9259 = _3156;
                                    _9264 = _3174;
                                    _9269 = 0u;
                                    _9274 = _3175;
                                    _9279 = (asfloat(_3025) <= _3072) ? _3027 : 31u;
                                    _9284 = 0u;
                                    _9289 = _3159;
                                    _9294 = 0u;
                                    _9299 = uint((uint64_t(_481) | (uint64_t(_482 & 65535u) << 32ull)) >> 8ull);
                                    _9304 = _3029;
                                    _10021 = true;
                                }
                                _9190 = _9189;
                                _9195 = _9194;
                                _9200 = _9199;
                                _9205 = _9204;
                                _9210 = _9209;
                                _9215 = _9214;
                                _9220 = _9219;
                                _9225 = _9224;
                                _9230 = _9229;
                                _9235 = _9234;
                                _9240 = _9239;
                                _9245 = _9244;
                                _9250 = _9249;
                                _9255 = _9254;
                                _9260 = _9259;
                                _9265 = _9264;
                                _9270 = _9269;
                                _9275 = _9274;
                                _9280 = _9279;
                                _9285 = _9284;
                                _9290 = _9289;
                                _9295 = _9294;
                                _9300 = _9299;
                                _9305 = _9304;
                                _10022 = _10021;
                            }
                            _9191 = _9190;
                            _9196 = _9195;
                            _9201 = _9200;
                            _9206 = _9205;
                            _9211 = _9210;
                            _9216 = _9215;
                            _9221 = _9220;
                            _9226 = _9225;
                            _9231 = _9230;
                            _9236 = _9235;
                            _9241 = _9240;
                            _9246 = _9245;
                            _9251 = _9250;
                            _9256 = _9255;
                            _9261 = _9260;
                            _9266 = _9265;
                            _9271 = _9270;
                            _9276 = _9275;
                            _9281 = _9280;
                            _9286 = _9285;
                            _9291 = _9290;
                            _9296 = _9295;
                            _9301 = _9300;
                            _9306 = _9305;
                            _10023 = _10022;
                        }
                        _9192 = _9191;
                        _9197 = _9196;
                        _9202 = _9201;
                        _9207 = _9206;
                        _9212 = _9211;
                        _9217 = _9216;
                        _9222 = _9221;
                        _9227 = _9226;
                        _9232 = _9231;
                        _9237 = _9236;
                        _9242 = _9241;
                        _9247 = _9246;
                        _9252 = _9251;
                        _9257 = _9256;
                        _9262 = _9261;
                        _9267 = _9266;
                        _9272 = _9271;
                        _9277 = _9276;
                        _9282 = _9281;
                        _9287 = _9286;
                        _9292 = _9291;
                        _9297 = _9296;
                        _9302 = _9301;
                        _9307 = _9306;
                        _10024 = _10023;
                    }
                    _9193 = _9192;
                    _9198 = _9197;
                    _9203 = _9202;
                    _9208 = _9207;
                    _9213 = _9212;
                    _9218 = _9217;
                    _9223 = _9222;
                    _9228 = _9227;
                    _9233 = _9232;
                    _9238 = _9237;
                    _9243 = _9242;
                    _9248 = _9247;
                    _9253 = _9252;
                    _9258 = _9257;
                    _9263 = _9262;
                    _9268 = _9267;
                    _9273 = _9272;
                    _9278 = _9277;
                    _9283 = _9282;
                    _9288 = _9287;
                    _9293 = _9292;
                    _9298 = _9297;
                    _9303 = _9302;
                    _9308 = _9307;
                    _10025 = _10024;
                }
                _3314 = _9193;
                _3315 = _9198;
                _3316 = _9203;
                _3317 = _9208;
                _3318 = _9213;
                _3319 = _9218;
                _3320 = _9223;
                _3321 = _9228;
                _3322 = _9233;
                _3323 = _9238;
                _3324 = _9243;
                _3325 = _9248;
                _3326 = _9253;
                _3327 = _9258;
                _3328 = _9263;
                _3329 = _9268;
                _3330 = _9273;
                _3331 = _9278;
                _3332 = _9283;
                _3333 = _9288;
                _3334 = _9293;
                _3335 = _9298;
                _3336 = _9303;
                _3337 = _9308;
                _8805 = _10025;
            }
            else
            {
                _3314 = _2761;
                _3315 = _2762;
                _3316 = _2763;
                _3317 = _2798;
                _3318 = _2795;
                _3319 = asuint(_2871);
                _3320 = _2768;
                _3321 = _2769;
                _3322 = _2770;
                _3323 = _2771;
                _3324 = _2772;
                _3325 = _2773;
                _3326 = _2774;
                _3327 = _2793;
                _3328 = _2797;
                _3329 = _2776;
                _3330 = _2777;
                _3331 = _2778;
                _3332 = _2779;
                _3333 = _2780;
                _3334 = _2870;
                _3335 = _2781;
                _3336 = _2782;
                _3337 = _2783;
                _8805 = true;
            }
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
            uint _8973;
            uint _8975;
            uint _8977;
            uint _8979;
            uint _8981;
            uint _8983;
            uint _8985;
            uint _8987;
            bool _10020;
            if (_8805)
            {
                uint _4142;
                uint _4143;
                uint _4144;
                uint _4145;
                uint _4146;
                uint _4147;
                uint _4148;
                uint _4149;
                uint _4150;
                uint _4151;
                uint _4152;
                uint _4153;
                uint _4154;
                uint _4155;
                uint _4156;
                uint _4157;
                uint _4158;
                uint _4159;
                uint _4160;
                bool _8809;
                if (_2874)
                {
                    _4142 = _3316;
                    _4143 = _3317;
                    _4144 = _3319;
                    _4145 = _3320;
                    _4146 = _3321;
                    _4147 = _3322;
                    _4148 = _3323;
                    _4149 = _3324;
                    _4150 = _3325;
                    _4151 = _3326;
                    _4152 = _3327;
                    _4153 = _3329;
                    _4154 = _3330;
                    _4155 = _3331;
                    _4156 = _3332;
                    _4157 = _3333;
                    _4158 = _3335;
                    _4159 = _3336;
                    _4160 = _3337;
                    _8809 = true;
                }
                else
                {
                    uint _8994;
                    uint _9001;
                    uint _9008;
                    uint _9015;
                    uint _9022;
                    uint _9029;
                    uint _9036;
                    uint _9043;
                    uint _9050;
                    uint _9057;
                    uint _9064;
                    uint _9071;
                    uint _9078;
                    uint _9085;
                    uint _9092;
                    uint _9099;
                    uint _9106;
                    uint _9113;
                    uint _9120;
                    bool _10032;
                    if (_2823 || (_2845 || _2867))
                    {
                        _8994 = _3316;
                        _9001 = _3317;
                        _9008 = 3212836864u;
                        _9015 = 4294967295u;
                        _9022 = 0u;
                        _9029 = 4294967295u;
                        _9036 = 4294967295u;
                        _9043 = 0u;
                        _9050 = 0u;
                        _9057 = 0u;
                        _9064 = _3327;
                        _9071 = 4294967295u;
                        _9078 = 0u;
                        _9085 = 4294967295u;
                        _9092 = 31u;
                        _9099 = 0u;
                        _9106 = 0u;
                        _9113 = _3336;
                        _9120 = _3337;
                        _10032 = true;
                    }
                    else
                    {
                        float _3340 = asfloat(_3327);
                        uint _3342 = (_3327 >> 23u) & 255u;
                        bool _3346 = _3342 == 255u;
                        bool _3347 = (_3327 & 8388607u) == 0u;
                        uint _3352 = _3346 ? 9u : ((_3342 == 0u) ? (_3347 ? 6u : 7u) : 8u);
                        float _3363 = asfloat(_3318);
                        uint _3365 = (_3318 >> 23u) & 255u;
                        bool _3369 = _3365 == 255u;
                        bool _3370 = (_3318 & 8388607u) == 0u;
                        uint _3375 = _3369 ? 9u : ((_3365 == 0u) ? (_3370 ? 6u : 7u) : 8u);
                        float _3386 = asfloat(_3328);
                        uint _3388 = (_3328 >> 23u) & 255u;
                        bool _3392 = _3388 == 255u;
                        bool _3393 = (_3328 & 8388607u) == 0u;
                        uint _3398 = _3392 ? 9u : ((_3388 == 0u) ? (_3393 ? 6u : 7u) : 8u);
                        uint _8993;
                        uint _9000;
                        uint _9007;
                        uint _9014;
                        uint _9021;
                        uint _9028;
                        uint _9035;
                        uint _9042;
                        uint _9049;
                        uint _9056;
                        uint _9063;
                        uint _9070;
                        uint _9077;
                        uint _9084;
                        uint _9091;
                        uint _9098;
                        uint _9105;
                        uint _9112;
                        uint _9119;
                        bool _10031;
                        if ((((516u >> (((!_3347) && _3346) ? uint((_3327 & 4194304u) != 0u) : (((_3327 >> 31u) != 0u) ? (11u - _3352) : _3352))) & 1u) != 0u) || ((((516u >> (((!_3370) && _3369) ? uint((_3318 & 4194304u) != 0u) : (((_3318 >> 31u) != 0u) ? (11u - _3375) : _3375))) & 1u) != 0u) || (((516u >> (((!_3393) && _3392) ? uint((_3328 & 4194304u) != 0u) : (((_3328 >> 31u) != 0u) ? (11u - _3398) : _3398))) & 1u) != 0u)))
                        {
                            _8993 = _3316;
                            _9000 = _3317;
                            _9007 = 3212836864u;
                            _9014 = 4294967295u;
                            _9021 = 0u;
                            _9028 = 4294967295u;
                            _9035 = 4294967295u;
                            _9042 = 0u;
                            _9049 = 0u;
                            _9056 = 0u;
                            _9063 = _3327;
                            _9070 = 4294967295u;
                            _9077 = 0u;
                            _9084 = 4294967295u;
                            _9091 = 31u;
                            _9098 = 0u;
                            _9105 = 0u;
                            _9112 = _3336;
                            _9119 = _3337;
                            _10031 = true;
                        }
                        else
                        {
                            uint _3412 = (_777 >> 23u) & 255u;
                            bool _3416 = _3412 == 255u;
                            bool _3417 = (_777 & 8388607u) == 0u;
                            uint _3422 = _3416 ? 9u : ((_3412 == 0u) ? (_3417 ? 6u : 7u) : 8u);
                            uint _3429 = ((!_3417) && _3416) ? uint((_777 & 4194304u) != 0u) : (((_777 >> 31u) != 0u) ? (11u - _3422) : _3422);
                            uint _3434 = (_767 >> 23u) & 255u;
                            bool _3438 = _3434 == 255u;
                            bool _3439 = (_767 & 8388607u) == 0u;
                            uint _3444 = _3438 ? 9u : ((_3434 == 0u) ? (_3439 ? 6u : 7u) : 8u);
                            uint _3451 = ((!_3439) && _3438) ? uint((_767 & 4194304u) != 0u) : (((_767 >> 31u) != 0u) ? (11u - _3444) : _3444);
                            uint _3456 = (_734 >> 23u) & 255u;
                            bool _3460 = _3456 == 255u;
                            bool _3461 = (_734 & 8388607u) == 0u;
                            uint _3466 = _3460 ? 9u : ((_3456 == 0u) ? (_3461 ? 6u : 7u) : 8u);
                            uint _3473 = ((!_3461) && _3460) ? uint((_734 & 4194304u) != 0u) : (((_734 >> 31u) != 0u) ? (11u - _3466) : _3466);
                            uint _8992;
                            uint _8999;
                            uint _9006;
                            uint _9013;
                            uint _9020;
                            uint _9027;
                            uint _9034;
                            uint _9041;
                            uint _9048;
                            uint _9055;
                            uint _9062;
                            uint _9069;
                            uint _9076;
                            uint _9083;
                            uint _9090;
                            uint _9097;
                            uint _9104;
                            uint _9111;
                            uint _9118;
                            bool _10030;
                            if ((((3u >> _3429) & 1u) != 0u) || ((((3u >> _3451) & 1u) != 0u) || (((3u >> _3473) & 1u) != 0u)))
                            {
                                _8992 = _3316;
                                _8999 = _3317;
                                _9006 = 3212836864u;
                                _9013 = 4294967295u;
                                _9020 = 0u;
                                _9027 = 4294967295u;
                                _9034 = 4294967295u;
                                _9041 = 0u;
                                _9048 = 0u;
                                _9055 = 0u;
                                _9062 = _3327;
                                _9069 = 4294967295u;
                                _9076 = 0u;
                                _9083 = 4294967295u;
                                _9090 = 31u;
                                _9097 = 0u;
                                _9104 = 0u;
                                _9111 = _3336;
                                _9118 = _3337;
                                _10030 = true;
                            }
                            else
                            {
                                uint _8991;
                                uint _8998;
                                uint _9005;
                                uint _9012;
                                uint _9019;
                                uint _9026;
                                uint _9033;
                                uint _9040;
                                uint _9047;
                                uint _9054;
                                uint _9061;
                                uint _9068;
                                uint _9075;
                                uint _9082;
                                uint _9089;
                                uint _9096;
                                uint _9103;
                                uint _9110;
                                uint _9117;
                                bool _10029;
                                if ((((516u >> _3429) & 1u) != 0u) || ((((516u >> _3451) & 1u) != 0u) || (((516u >> _3473) & 1u) != 0u)))
                                {
                                    _8991 = _3316;
                                    _8998 = _3317;
                                    _9005 = 3212836864u;
                                    _9012 = 4294967295u;
                                    _9019 = 0u;
                                    _9026 = 4294967295u;
                                    _9033 = 4294967295u;
                                    _9040 = 0u;
                                    _9047 = 0u;
                                    _9054 = 0u;
                                    _9061 = _3327;
                                    _9068 = 4294967295u;
                                    _9075 = 0u;
                                    _9082 = 4294967295u;
                                    _9089 = 31u;
                                    _9096 = 0u;
                                    _9103 = 0u;
                                    _9110 = _3336;
                                    _9117 = _3337;
                                    _10029 = true;
                                }
                                else
                                {
                                    uint64_t _3502 = (uint64_t(_483) | (uint64_t(_487 & 65535u) << 32ull)) >> 8ull;
                                    uint _3503 = uint(_3502);
                                    uint _3505 = uint(_3502 >> 32ull);
                                    uint _3506 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u;
                                    uint _3507 = _3506 >> 2u;
                                    _67[_3507] = 4294967295u;
                                    float _3509 = asfloat(_3317);
                                    bool _3530 = !(isnan(_766) || isnan(_766));
                                    bool _3535 = !(isnan(_776) || isnan(_776));
                                    bool _3540 = !(isnan(_733) || isnan(_733));
                                    bool _3541 = ((((((0.0f <= _3509) && (!(isnan(_3363) || isnan(_3363)))) && (!(isnan(_3340) || isnan(_3340)))) && (!(isnan(_3386) || isnan(_3386)))) && _3530) && _3535) && _3540;
                                    if (_3541)
                                    {
                                        RayDesc _21ident = {float3(_3363, _3340, _3386), 0.0f, float3(_766, _776, _733), _3509};
                                        // Site 4 (console entry 0x3a50): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                        _3510.TraceRayInline(_48, 2u, 88u, _21ident);
                                    }
                                    uint _3546;
                                    uint _3548;
                                    uint _3550;
                                    uint _3552;
                                    uint _3554;
                                    uint _3556;
                                    uint _3558;
                                    uint _3560;
                                    _3546 = 1176256512u;
                                    _3548 = 1176256512u;
                                    _3550 = 0u;
                                    _3552 = 1176256512u;
                                    _3554 = 1176256512u;
                                    _3556 = 1176256512u;
                                    _3558 = 0u;
                                    _3560 = 31u;
                                    uint _3547;
                                    uint _3549;
                                    uint _3551;
                                    uint _3553;
                                    uint _3555;
                                    uint _3557;
                                    uint _3559;
                                    uint _3561;
                                    uint _3563;
                                    uint site46_count = 0u;
                                    uint _3562 = 0u;
                                    for (;;)
                                    {
                                        bool _3565;
                                        if (_3541)
                                        {
                                            bool _3564 = _3510.Proceed();
                                            _3565 = _3564;
                                        }
                                        else
                                        {
                                            _3565 = false;
                                        }
                                        if (!(0u != uint(_3565)))
                                        {
                                            break;
                                        }
                                        // The title's stop (console 0x3a50 counts, 0x3c14 compares): the walk goes on
                                        // while the count is below 0xffff; the count is read after site 4 or 6
                                        // (0x5c58).
                                        site46_count = site46_count + 1u;
                                        if (!(site46_count < 65535u))
                                        {
                                            _3510.Abort();
                                            break;
                                        }
                                        float _3984 = _3510.CandidateTriangleRayT();
                                        bool _3985 = _3510.CandidateTriangleFrontFace();
                                        uint _3986 = asuint(_3984);
                                        uint _3988 = _3510.CandidateInstanceID();
                                        uint _3989 = _3510.CandidateInstanceContributionToHitGroupIndex();
                                        uint _3990 = _3510.CandidateGeometryIndex();
                                        uint _3992 = _3510.CandidatePrimitiveIndex();
                                        uint _3995 = ((_3990 << 8u) >> 8u) + (16777215u & _3989);
                                        uint _3996 = _3995 * 116u;
                                        uint _4010 = _3996 + shift_4_416;
                                        uint _4020 = asuint(asfloat(raw_4_416.Load<uint>((min(_4010, 2147483584u) >> 2u) * 4 + 0)));
                                        bool _4022 = 0u == (4096u & _4020);
                                        uint _4129;
                                        if (_4022)
                                        {
                                            uint _4023 = 2048u & _4020;
                                            bool _4024 = 0u == _4023;
                                            uint _4109;
                                            uint _4110;
                                            uint _4111;
                                            uint _4112;
                                            uint _4113;
                                            uint _4114;
                                            if (_4024)
                                            {
                                                uint _4025 = 245760u & _4020;
                                                bool _4026 = 0u == _4025;
                                                uint _4086;
                                                uint _4087;
                                                uint _4088;
                                                uint _4089;
                                                uint _4090;
                                                uint _4091;
                                                if (_4026)
                                                {
                                                    uint _4027 = _3996 + 4u;
                                                    uint _4041 = _4027 + shift_4_416;
                                                    bool _4055 = 254u == (_3985 ? 254u : 255u);
                                                    bool _4058 = 1u == (1u & (_4020 >> 9u));
                                                    bool _4059 = 1u == (1u & (_4020 >> 8u));
                                                    uint _4065 = (_4055 || (_4059 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_4041, 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _4020))))) ? 1176256512u : _3986;
                                                    uint _4071 = _3548 | _4065;
                                                    uint _4080;
                                                    uint _4081;
                                                    if (_4058 ? (!(_3984 < asfloat(_3556))) : true)
                                                    {
                                                        _4080 = _3560;
                                                        _4081 = _3556;
                                                    }
                                                    else
                                                    {
                                                        _4080 = 1023u & _3988;
                                                        _4081 = _3986;
                                                    }
                                                    _4086 = asuint(((_4071 & 2147483647u) == 0u) ? asfloat(_4071) : min(asfloat(_3548), asfloat(_4065)));
                                                    _4087 = _4080;
                                                    _4088 = _3558;
                                                    _4089 = _3554;
                                                    _4090 = (_4055 ? (!_4058) : (_4058 ? false : _4059)) ? 4294967295u : 0u;
                                                    _4091 = _4081;
                                                }
                                                else
                                                {
                                                    _4086 = _4020;
                                                    _4087 = _3995;
                                                    _4088 = _4025;
                                                    _4089 = 0u;
                                                    _4090 = 0u;
                                                    _4091 = _3562;
                                                }
                                                uint _9130;
                                                uint _9131;
                                                uint _9132;
                                                uint _9133;
                                                uint _9134;
                                                uint _9135;
                                                if (_4026)
                                                {
                                                    _9130 = _4086;
                                                    _9131 = _4087;
                                                    _9132 = _4088;
                                                    _9133 = _4089;
                                                    _9134 = _4090;
                                                    _9135 = _4091;
                                                }
                                                else
                                                {
                                                    uint _4101;
                                                    uint _4102;
                                                    if ((_3984 < asfloat(_3554)) ? (!(0u == (131072u & _4086))) : true)
                                                    {
                                                        _4101 = _3558;
                                                        _4102 = _3554;
                                                    }
                                                    else
                                                    {
                                                        _4101 = (_4087 | (_3992 << 15u)) | 16384u;
                                                        _4102 = _3986;
                                                    }
                                                    _9130 = _3548;
                                                    _9131 = _3560;
                                                    _9132 = _4101;
                                                    _9133 = _4102;
                                                    _9134 = 0u;
                                                    _9135 = _3556;
                                                }
                                                _4109 = _9130;
                                                _4110 = _9131;
                                                _4111 = _9132;
                                                _4112 = _9133;
                                                _4113 = _9134;
                                                _4114 = _9135;
                                            }
                                            else
                                            {
                                                _4109 = _4020;
                                                _4110 = _3995;
                                                _4111 = _4023;
                                                _4112 = 0u;
                                                _4113 = 0u;
                                                _4114 = _3562;
                                            }
                                            uint _9121;
                                            uint _9122;
                                            uint _9123;
                                            uint _9124;
                                            uint _9125;
                                            uint _9126;
                                            uint _9127;
                                            uint _9128;
                                            uint _9129;
                                            if (_4024)
                                            {
                                                _9121 = _4109;
                                                _9122 = _3550;
                                                _9123 = _3552;
                                                _9124 = _4112;
                                                _9125 = _4114;
                                                _9126 = _4111;
                                                _9127 = _4110;
                                                _9128 = _4113;
                                                _9129 = _4114;
                                            }
                                            else
                                            {
                                                uint _4119;
                                                uint _4120;
                                                if (_3984 < asfloat(_3552))
                                                {
                                                    _4119 = 1u + (1023u & _3988);
                                                    _4120 = _3986;
                                                }
                                                else
                                                {
                                                    _4119 = _3550;
                                                    _4120 = _3552;
                                                }
                                                _9121 = _3548;
                                                _9122 = _4119;
                                                _9123 = _4120;
                                                _9124 = _3554;
                                                _9125 = _3556;
                                                _9126 = _3558;
                                                _9127 = _3560;
                                                _9128 = 0u;
                                                _9129 = _3556;
                                            }
                                            _3549 = _9121;
                                            _3551 = _9122;
                                            _3553 = _9123;
                                            _3555 = _9124;
                                            _3557 = _9125;
                                            _3559 = _9126;
                                            _3561 = _9127;
                                            _4129 = _9128;
                                            _3563 = _9129;
                                        }
                                        else
                                        {
                                            _3549 = _3548;
                                            _3551 = _3550;
                                            _3553 = _3552;
                                            _3555 = _3554;
                                            _3557 = _3556;
                                            _3559 = _3558;
                                            _3561 = _3560;
                                            _4129 = 0u;
                                            _3563 = _3562;
                                        }
                                        bool _4130 = !_4022;
                                        uint _4133 = _3546 | _3986;
                                        _3547 = _4130 ? asuint(((_4133 & 2147483647u) == 0u) ? asfloat(_4133) : min(asfloat(_3546), _3984)) : _3546;
                                        if ((_4130 ? 0u : _4129) == 4294967295u)
                                        {
                                            _3510.CommitNonOpaqueTriangleHit();
                                        }
                                        _3546 = _3547;
                                        _3548 = _3549;
                                        _3550 = _3551;
                                        _3552 = _3553;
                                        _3554 = _3555;
                                        _3556 = _3557;
                                        _3558 = _3559;
                                        _3560 = _3561;
                                        _3562 = _3563;
                                    }
                                    uint _8990;
                                    uint _8997;
                                    uint _9004;
                                    uint _9011;
                                    uint _9018;
                                    uint _9025;
                                    uint _9032;
                                    uint _9039;
                                    uint _9046;
                                    uint _9053;
                                    uint _9060;
                                    uint _9067;
                                    uint _9074;
                                    uint _9081;
                                    uint _9088;
                                    uint _9095;
                                    uint _9102;
                                    uint _9109;
                                    uint _9116;
                                    bool _10028;
                                    {
                                        bool _3581;
                                        float _3582;
                                        bool _3583;
                                        float _3584;
                                        float _3585;
                                        uint _3586;
                                        uint _3587;
                                        uint _3588;
                                        uint _3589;
                                        if (_3541)
                                        {
                                            uint _3568 = _3510.CommittedStatus();
                                            float _3570 = _3510.CommittedRayT();
                                            bool _3571 = false;
                                            float2 _3572 = 0.0f.xx;
                                            float2 _3574 = 0.0f.xx;
                                            uint _3576 = 0u;
                                            uint _3577 = 0u;
                                            uint _3578 = 0u;
                                            uint _3580 = 0u;
                                            // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                            [branch] if (_3568 == 1u)
                                            {
                                                _3571 = _3510.CommittedTriangleFrontFace();
                                                _3572 = _3510.CommittedTriangleBarycentrics();
                                                _3574 = _3510.CommittedTriangleBarycentrics();
                                                _3576 = _3510.CommittedInstanceContributionToHitGroupIndex();
                                                _3577 = _3510.CommittedInstanceIndex();
                                                _3578 = _3510.CommittedGeometryIndex();
                                                _3580 = _3510.CommittedPrimitiveIndex();
                                            }
                                            _3581 = _3568 == 1u;
                                            _3582 = _3570;
                                            _3583 = _3571;
                                            _3584 = _3572.x;
                                            _3585 = _3574.y;
                                            _3586 = _3576;
                                            _3587 = _3577;
                                            _3588 = _3578 << 8u;
                                            _3589 = _3580;
                                        }
                                        else
                                        {
                                            _3581 = false;
                                            _3582 = 0.0f;
                                            _3583 = false;
                                            _3584 = 0.0f;
                                            _3585 = 0.0f;
                                            _3586 = 0u;
                                            _3587 = 0u;
                                            _3588 = 0u;
                                            _3589 = 0u;
                                        }
                                        uint _3593 = _3581 ? _3586 : 0u;
                                        uint _3594 = _3581 ? _3587 : 0u;
                                        uint _3595 = _3581 ? _3588 : 0u;
                                        uint _3596 = _3581 ? _3589 : 0u;
                                        uint _3598 = uint(_3581);
                                        uint _3599 = _3581 ? asuint(_3582) : _3317;
                                        uint _3600 = _3581 ? (_3583 ? 254u : 255u) : _3314;
                                        uint _3601 = _3581 ? asuint(_3584) : _3315;
                                        uint _3602 = _3581 ? asuint(_3585) : _3316;
                                        float _3604 = asfloat(_3599);
                                        uint _3606 = 4u & _3598;
                                        uint _3607 = (asfloat(_3554) < _3604) ? _3558 : 0u;
                                        uint _3610 = (asfloat(_3556) <= _3604) ? _3560 : 31u;
                                        uint _3719;
                                        uint _3720;
                                        uint _3721;
                                        uint _3722;
                                        uint _3723;
                                        uint _3724;
                                        uint _3725;
                                        uint _3726;
                                        uint _3727;
                                        uint _3728;
                                        uint _3729;
                                        uint _3730;
                                        uint _3731;
                                        uint _3732;
                                        uint _3733;
                                        uint _3734;
                                        uint _3735;
                                        uint _3736;
                                        uint _3737;
                                        bool _8813;
                                        if (0u == _3598)
                                        {
                                            uint _3627;
                                            if (_928 <= 0.0f)
                                            {
                                                _3627 = 0u;
                                            }
                                            else
                                            {
                                                float _3613 = _3340 * _776;
                                                float _3619 = (-0.0f) - asfloat(_3334);
                                                float _3622 = mad(_3386, _733, mad(_3363, _766, ((_3340 == 0.0f) || (_776 == 0.0f)) ? 0.0f : _3613));
                                                float _3625 = sqrt(mad(_3622, _3622, mad(_928, _928, _3619))) - _3622;
                                                _3627 = asuint(_3625);
                                            }
                                            float _3628 = asfloat(_3627);
                                            float _3629 = _3509 - _3628;
                                            uint _9152;
                                            uint _9154;
                                            uint _9156;
                                            uint _9158;
                                            uint _9160;
                                            uint _9162;
                                            uint _9164;
                                            uint _9166;
                                            uint _9168;
                                            uint _9170;
                                            uint _9172;
                                            uint _9174;
                                            uint _9176;
                                            uint _9178;
                                            uint _9180;
                                            uint _9182;
                                            uint _9184;
                                            uint _9186;
                                            uint _9188;
                                            bool _10034;
                                            if (0.0f < _3629)
                                            {
                                                uint _3632 = _481 & 4294967040u;
                                                uint _3633 = _482 & 255u;
                                                float _3634 = mad(_3628, _776, _3340);
                                                float _3636 = mad(_3628, _733, _3386);
                                                float _3637 = mad(_3628, _766, _3363);
                                                uint64_t _3643 = (uint64_t(_481) | (uint64_t(_482 & 65535u) << 32ull)) >> 8ull;
                                                _67[_3507] = 4294967295u;
                                                bool _3666 = ((((((0.0f <= _3629) && (!(isnan(_3637) || isnan(_3637)))) && (!(isnan(_3634) || isnan(_3634)))) && (!(isnan(_3636) || isnan(_3636)))) && _3530) && _3535) && _3540;
                                                if (_3666)
                                                {
                                                    RayDesc _22ident = {float3(_3637, _3634, _3636), 0.0f, float3(_766, _776, _733), _3629};
                                                    // Site 6 (console entry 0x5258): structure view 1, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                                    _3647.TraceRayInline(_49, 2u, 88u, _22ident);
                                                }
                                                uint _3671;
                                                uint _3673;
                                                uint _3675;
                                                uint _3677;
                                                _3671 = _3546;
                                                _3673 = _3548;
                                                _3675 = _3550;
                                                _3677 = _3552;
                                                uint _3672;
                                                uint _3674;
                                                uint _3676;
                                                uint _3678;
                                                site46_count = 0u;
                                                for (;;)
                                                {
                                                    bool _3680;
                                                    if (_3666)
                                                    {
                                                        bool _3679 = _3647.Proceed();
                                                        _3680 = _3679;
                                                    }
                                                    else
                                                    {
                                                        _3680 = false;
                                                    }
                                                    if (!(0u != uint(_3680)))
                                                    {
                                                        break;
                                                    }
                                                    // The title's stop (console 0x5258 counts, 0x541c compares): as
                                                    // site 4's, from 0 again (0x462c).
                                                    site46_count = site46_count + 1u;
                                                    if (!(site46_count < 65535u))
                                                    {
                                                        _3647.Abort();
                                                        break;
                                                    }
                                                    float _3860 = _3647.CandidateTriangleRayT();
                                                    bool _3861 = _3647.CandidateTriangleFrontFace();
                                                    uint _3862 = asuint(_3860);
                                                    uint _3864 = _3647.CandidateInstanceID();
                                                    uint _3865 = _3647.CandidateInstanceContributionToHitGroupIndex();
                                                    uint _3866 = _3647.CandidateGeometryIndex();
                                                    uint _3870 = _3633 + uint(_3632 < 0u);
                                                    uint _3874 = (((_3866 << 8u) >> 8u) + (16777215u & _3865)) * 116u;
                                                    uint _3888 = _3874 + shift_4_416;
                                                    uint _3898 = asuint(asfloat(raw_4_416.Load<uint>((min(_3888, 2147483584u) >> 2u) * 4 + 0)));
                                                    bool _3900 = 0u == (4096u & _3898);
                                                    uint _3971;
                                                    if (_3900)
                                                    {
                                                        bool _3902 = 0u == (2048u & _3898);
                                                        uint _3959;
                                                        uint _3960;
                                                        if (_3902)
                                                        {
                                                            bool _3904 = 0u == (245760u & _3898);
                                                            uint _3954;
                                                            uint _3955;
                                                            if (_3904)
                                                            {
                                                                uint _3905 = _3874 + 4u;
                                                                uint _3919 = _3905 + shift_4_416;
                                                                uint _3930 = 512u & _3898;
                                                                bool _3932 = 254u == (_3861 ? 254u : 255u);
                                                                bool _3933 = 0u == _3930;
                                                                bool _3935 = 1u == (1u & (_3898 >> 8u));
                                                                uint _3941 = (_3932 || (_3935 || (0u != ((asuint(asfloat(raw_4_416.Load<uint>((min(_3919, 2147483584u) >> 2u) * 4 + 0))) & 4u) | _3930)))) ? 1176256512u : _3862;
                                                                uint _3948 = _3673 | _3941;
                                                                _3954 = (_3932 ? _3933 : (_3933 && _3935)) ? 4294967295u : 0u;
                                                                _3955 = asuint(((_3948 & 2147483647u) == 0u) ? asfloat(_3948) : min(asfloat(_3673), asfloat(_3941)));
                                                            }
                                                            else
                                                            {
                                                                _3954 = _3898;
                                                                _3955 = _3870;
                                                            }
                                                            bool _3956 = !_3904;
                                                            _3959 = _3956 ? 0u : _3954;
                                                            _3960 = _3956 ? _3673 : _3955;
                                                        }
                                                        else
                                                        {
                                                            _3959 = _3898;
                                                            _3960 = _3870;
                                                        }
                                                        uint _9136;
                                                        uint _9137;
                                                        uint _9138;
                                                        uint _9139;
                                                        if (_3902)
                                                        {
                                                            _9136 = _3960;
                                                            _9137 = _3675;
                                                            _9138 = _3677;
                                                            _9139 = _3959;
                                                        }
                                                        else
                                                        {
                                                            uint _3965;
                                                            uint _3966;
                                                            if (_3860 < asfloat(_3677))
                                                            {
                                                                _3965 = 1u + (1023u & _3864);
                                                                _3966 = _3862;
                                                            }
                                                            else
                                                            {
                                                                _3965 = _3675;
                                                                _3966 = _3677;
                                                            }
                                                            _9136 = _3673;
                                                            _9137 = _3965;
                                                            _9138 = _3966;
                                                            _9139 = 0u;
                                                        }
                                                        _3674 = _9136;
                                                        _3676 = _9137;
                                                        _3678 = _9138;
                                                        _3971 = _9139;
                                                    }
                                                    else
                                                    {
                                                        _3674 = _3673;
                                                        _3676 = _3675;
                                                        _3678 = _3677;
                                                        _3971 = _3898;
                                                    }
                                                    bool _3972 = !_3900;
                                                    uint _3975 = _3671 | _3862;
                                                    _3672 = _3972 ? asuint(((_3975 & 2147483647u) == 0u) ? asfloat(_3975) : min(asfloat(_3671), _3860)) : _3671;
                                                    if ((_3972 ? 0u : _3971) == 4294967295u)
                                                    {
                                                        _3647.CommitNonOpaqueTriangleHit();
                                                    }
                                                    _3671 = _3672;
                                                    _3673 = _3674;
                                                    _3675 = _3676;
                                                    _3677 = _3678;
                                                }
                                                uint _9151;
                                                uint _9153;
                                                uint _9155;
                                                uint _9157;
                                                uint _9159;
                                                uint _9161;
                                                uint _9163;
                                                uint _9165;
                                                uint _9167;
                                                uint _9169;
                                                uint _9171;
                                                uint _9173;
                                                uint _9175;
                                                uint _9177;
                                                uint _9179;
                                                uint _9181;
                                                uint _9183;
                                                uint _9185;
                                                uint _9187;
                                                bool _10033;
                                                {
                                                    bool _3696;
                                                    float _3697;
                                                    bool _3698;
                                                    float _3699;
                                                    float _3700;
                                                    uint _3701;
                                                    uint _3702;
                                                    uint _3703;
                                                    uint _3704;
                                                    if (_3666)
                                                    {
                                                        uint _3683 = _3647.CommittedStatus();
                                                        float _3685 = _3647.CommittedRayT();
                                                        bool _3686 = false;
                                                        float2 _3687 = 0.0f.xx;
                                                        float2 _3689 = 0.0f.xx;
                                                        uint _3691 = 0u;
                                                        uint _3692 = 0u;
                                                        uint _3693 = 0u;
                                                        uint _3695 = 0u;
                                                        // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                        [branch] if (_3683 == 1u)
                                                        {
                                                            _3686 = _3647.CommittedTriangleFrontFace();
                                                            _3687 = _3647.CommittedTriangleBarycentrics();
                                                            _3689 = _3647.CommittedTriangleBarycentrics();
                                                            _3691 = _3647.CommittedInstanceContributionToHitGroupIndex();
                                                            _3692 = _3647.CommittedInstanceIndex();
                                                            _3693 = _3647.CommittedGeometryIndex();
                                                            _3695 = _3647.CommittedPrimitiveIndex();
                                                        }
                                                        _3696 = _3683 == 1u;
                                                        _3697 = _3685;
                                                        _3698 = _3686;
                                                        _3699 = _3687.x;
                                                        _3700 = _3689.y;
                                                        _3701 = _3691;
                                                        _3702 = _3692;
                                                        _3703 = _3693 << 8u;
                                                        _3704 = _3695;
                                                    }
                                                    else
                                                    {
                                                        _3696 = false;
                                                        _3697 = 0.0f;
                                                        _3698 = false;
                                                        _3699 = 0.0f;
                                                        _3700 = 0.0f;
                                                        _3701 = 0u;
                                                        _3702 = 0u;
                                                        _3703 = 0u;
                                                        _3704 = 0u;
                                                    }
                                                    uint _3713 = uint(_3696);
                                                    _9151 = _3696 ? (_3698 ? 254u : 255u) : _3600;
                                                    _9153 = _3696 ? asuint(_3699) : _3601;
                                                    _9155 = _3696 ? asuint(_3700) : _3602;
                                                    _9157 = _3713;
                                                    _9159 = _3671;
                                                    _9161 = 1u;
                                                    _9163 = _3673;
                                                    _9165 = _3675;
                                                    _9167 = _3677;
                                                    _9169 = asuint(_3634);
                                                    _9171 = _3696 ? asuint(_3697) : asuint(_3629);
                                                    _9173 = _3627;
                                                    _9175 = 4u & _3713;
                                                    _9177 = uint(_3643);
                                                    _9179 = uint(_3643 >> 32ull);
                                                    _9181 = _3696 ? _3701 : 0u;
                                                    _9183 = _3696 ? _3702 : 0u;
                                                    _9185 = _3696 ? _3703 : 0u;
                                                    _9187 = _3696 ? _3704 : 0u;
                                                    _10033 = true;
                                                }
                                                _9152 = _9151;
                                                _9154 = _9153;
                                                _9156 = _9155;
                                                _9158 = _9157;
                                                _9160 = _9159;
                                                _9162 = _9161;
                                                _9164 = _9163;
                                                _9166 = _9165;
                                                _9168 = _9167;
                                                _9170 = _9169;
                                                _9172 = _9171;
                                                _9174 = _9173;
                                                _9176 = _9175;
                                                _9178 = _9177;
                                                _9180 = _9179;
                                                _9182 = _9181;
                                                _9184 = _9183;
                                                _9186 = _9185;
                                                _9188 = _9187;
                                                _10034 = _10033;
                                            }
                                            else
                                            {
                                                _9152 = _3600;
                                                _9154 = _3601;
                                                _9156 = _3602;
                                                _9158 = _3598;
                                                _9160 = _3546;
                                                _9162 = 0u;
                                                _9164 = _3548;
                                                _9166 = _3550;
                                                _9168 = _3552;
                                                _9170 = _3327;
                                                _9172 = _3599;
                                                _9174 = _3627;
                                                _9176 = _3606;
                                                _9178 = _3503;
                                                _9180 = _3505;
                                                _9182 = _3593;
                                                _9184 = _3594;
                                                _9186 = _3595;
                                                _9188 = _3596;
                                                _10034 = true;
                                            }
                                            _3719 = _9152;
                                            _3720 = _9154;
                                            _3721 = _9156;
                                            _3722 = _9158;
                                            _3723 = _9160;
                                            _3724 = _9162;
                                            _3725 = _9164;
                                            _3726 = _9166;
                                            _3727 = _9168;
                                            _3728 = _9170;
                                            _3729 = _9172;
                                            _3730 = _9174;
                                            _3731 = _9176;
                                            _3732 = _9178;
                                            _3733 = _9180;
                                            _3734 = _9182;
                                            _3735 = _9184;
                                            _3736 = _9186;
                                            _3737 = _9188;
                                            _8813 = _10034;
                                        }
                                        else
                                        {
                                            _3719 = _3600;
                                            _3720 = _3601;
                                            _3721 = _3602;
                                            _3722 = _3598;
                                            _3723 = _3546;
                                            _3724 = 0u;
                                            _3725 = _3548;
                                            _3726 = _3550;
                                            _3727 = _3552;
                                            _3728 = _3327;
                                            _3729 = _3599;
                                            _3730 = 0u;
                                            _3731 = _3606;
                                            _3732 = _3503;
                                            _3733 = _3505;
                                            _3734 = _3593;
                                            _3735 = _3594;
                                            _3736 = _3595;
                                            _3737 = _3596;
                                            _8813 = true;
                                        }
                                        uint _8989;
                                        uint _8996;
                                        uint _9003;
                                        uint _9010;
                                        uint _9017;
                                        uint _9024;
                                        uint _9031;
                                        uint _9038;
                                        uint _9045;
                                        uint _9052;
                                        uint _9059;
                                        uint _9066;
                                        uint _9073;
                                        uint _9080;
                                        uint _9087;
                                        uint _9094;
                                        uint _9101;
                                        uint _9108;
                                        uint _9115;
                                        bool _10027;
                                        if (_8813)
                                        {
                                            float _3740 = asfloat(_3729);
                                            bool _3743 = 0u != _3722;
                                            uint _3744 = uint(asfloat(_3723) <= _3740);
                                            uint _3745 = _3743 ? ((4u > _3731) ? 1u : 2u) : 0u;
                                            // The count of site 4 or 6 past 0xfffe counts as a hit (0x5c58-0x5c68), and
                                            // the ray then takes the nearest back face for its result (0x5ccc).
                                            bool _3746 = (65534u < site46_count) || (0u != _3745);
                                            uint _3829;
                                            uint _3830;
                                            uint _3831;
                                            uint _3832;
                                            uint _3833;
                                            uint _3834;
                                            uint _3835;
                                            uint _3836;
                                            uint _3837;
                                            uint _3838;
                                            uint _3839;
                                            if (!_3746)
                                            {
                                                _3829 = _3745;
                                                _3830 = _3722;
                                                _3831 = _3723;
                                                _3832 = _3506;
                                                _3833 = _3725;
                                                _3834 = 0u;
                                                _3835 = _3728;
                                                _3836 = _3722;
                                                _3837 = _3729;
                                                _3838 = _3327;
                                                _3839 = _3506;
                                            }
                                            else
                                            {
                                                uint _3748 = _3722 >> 3u;
                                                float _3755 = asfloat(_3725);
                                                float _3756 = 9.9999997473787516355514526367188e-05f + _3755;
                                                uint64_t _3758 = uint64_t(_3748) << 6ull;
                                                uint _3759 = uint(_3758);
                                                uint _3761 = uint(_3758 >> 32ull);
                                                bool _3762 = (65534u < site46_count) || (_3740 > _3756);
                                                uint _3763 = _3759 + uint((uint64_t(_3732) | (uint64_t(_3733) << 32ull)) << 8ull);
                                                bool _3765 = !_3743;
                                                bool _3766 = _3743 ? _3765 : true;
                                                uint _3768;
                                                uint _3769;
                                                uint _3770;
                                                if (_3766)
                                                {
                                                    _3768 = 0u;
                                                    _3769 = _3748;
                                                    _3770 = 0u;
                                                }
                                                else
                                                {
                                                    _3768 = _3736 >> 8u;
                                                    _3769 = _3759;
                                                    _3770 = _3761;
                                                }
                                                uint _3771 = _3768 + (16777215u & _3734);
                                                uint _3776;
                                                uint _3777;
                                                uint _3778;
                                                if (_3743 ? (_3762 || _3765) : true)
                                                {
                                                    _3776 = _3762 ? 1023u : 0u;
                                                    _3777 = _3327;
                                                    _3778 = _3506;
                                                }
                                                else
                                                {
                                                    _3776 = _3736 >> 8u;
                                                    _3777 = _3759;
                                                    _3778 = _3761;
                                                }
                                                uint _3780 = _3729 | _3725;
                                                uint _3786 = _3762 ? asuint(((_3780 & 2147483647u) == 0u) ? asfloat(_3780) : min(_3740, _3755)) : _3719;
                                                uint _3789 = _3762 ? 0u : _3729;
                                                float _3792 = asfloat(_3730);
                                                float _3793 = asfloat(_3786) + _3792;
                                                uint _3795 = _3762 ? asuint(_3793) : _3722;
                                                uint _9140;
                                                uint _9141;
                                                uint _9142;
                                                uint _9143;
                                                uint _9144;
                                                uint _9145;
                                                uint _9146;
                                                uint _9147;
                                                uint _9148;
                                                uint _9149;
                                                uint _9150;
                                                if (_3762)
                                                {
                                                    _9140 = _3763;
                                                    _9141 = _3795;
                                                    _9142 = _3776;
                                                    _9143 = _3762 ? 4294967295u : _3768;
                                                    _9144 = _3762 ? 4294967295u : _3725;
                                                    _9145 = _3762 ? 0u : _3769;
                                                    _9146 = _3770;
                                                    _9147 = _3771;
                                                    _9148 = _3789;
                                                    _9149 = _3777;
                                                    _9150 = _3778;
                                                }
                                                else
                                                {
                                                    uint _3811;
                                                    uint _3812;
                                                    uint _3813;
                                                    if (_3766)
                                                    {
                                                        _3811 = _3763;
                                                        _3812 = 4294967295u;
                                                        _3813 = _3770;
                                                    }
                                                    else
                                                    {
                                                        uint _3797 = 7u & _3795;
                                                        uint64_t _3803 = uint64_t(_3795 >> 3u) << 6ull;
                                                        _3811 = ((_3743 && (_3743 && (2u > _3797))) ? ((_3797 << 2u) + 52u) : 52u) + uint(_3803);
                                                        _3812 = _3737;
                                                        _3813 = uint(_3803 >> 32ull);
                                                    }
                                                    float _3815 = asfloat(_3789);
                                                    float _3817 = _3815 + _3792;
                                                    _9140 = _3811;
                                                    _9141 = asuint(_3817);
                                                    _9142 = _3776;
                                                    _9143 = _3812;
                                                    _9144 = 65535u & _3735;
                                                    _9145 = uint(254u == _3786);
                                                    _9146 = _3813;
                                                    _9147 = _3771;
                                                    _9148 = (asfloat(_3727) <= _3815) ? _3726 : 0u;
                                                    _9149 = _3777;
                                                    _9150 = _3778;
                                                }
                                                _3829 = _9140;
                                                _3830 = _9141;
                                                _3831 = _9142;
                                                _3832 = _9143;
                                                _3833 = _9144;
                                                _3834 = _9145;
                                                _3835 = _9146;
                                                _3836 = _9147;
                                                _3837 = _9148;
                                                _3838 = _9149;
                                                _3839 = _9150;
                                            }
                                            uint _8988;
                                            uint _8995;
                                            uint _9002;
                                            uint _9009;
                                            uint _9016;
                                            uint _9023;
                                            uint _9030;
                                            uint _9037;
                                            uint _9044;
                                            uint _9051;
                                            uint _9058;
                                            uint _9065;
                                            uint _9072;
                                            uint _9079;
                                            uint _9086;
                                            uint _9093;
                                            uint _9100;
                                            uint _9107;
                                            uint _9114;
                                            if (_3746)
                                            {
                                                _8988 = _3721;
                                                _8995 = _3829;
                                                _9002 = _3830;
                                                _9009 = _3831;
                                                _9016 = _3724;
                                                _9023 = _3832;
                                                _9030 = _3833;
                                                _9037 = _3721;
                                                _9044 = _3720;
                                                _9051 = _3834;
                                                _9058 = _3835;
                                                _9065 = _3836;
                                                _9072 = _3744;
                                                _9079 = 0u;
                                                _9086 = _3610;
                                                _9093 = _3607;
                                                _9100 = _3837;
                                                _9107 = _3838;
                                                _9114 = _3839;
                                            }
                                            else
                                            {
                                                float _3840 = asfloat(_3833);
                                                bool _3841 = 10000.0f > _3840;
                                                float _3843 = asfloat(_3730) + _3840;
                                                _8988 = 0u;
                                                _8995 = _3829;
                                                _9002 = _3841 ? asuint(_3843) : 3212836864u;
                                                _9009 = _3841 ? 1023u : 4294967295u;
                                                _9016 = 0u;
                                                _9023 = 4294967295u;
                                                _9030 = 4294967295u;
                                                _9037 = 0u;
                                                _9044 = 0u;
                                                _9051 = 0u;
                                                _9058 = _3835;
                                                _9065 = 4294967295u;
                                                _9072 = _3744;
                                                _9079 = (10000.0f <= _3840) ? 4294967295u : 0u;
                                                _9086 = _3610;
                                                _9093 = _3607;
                                                _9100 = 0u;
                                                _9107 = _3838;
                                                _9114 = _3839;
                                            }
                                            _8989 = _8988;
                                            _8996 = _8995;
                                            _9003 = _9002;
                                            _9010 = _9009;
                                            _9017 = _9016;
                                            _9024 = _9023;
                                            _9031 = _9030;
                                            _9038 = _9037;
                                            _9045 = _9044;
                                            _9052 = _9051;
                                            _9059 = _9058;
                                            _9066 = _9065;
                                            _9073 = _9072;
                                            _9080 = _9079;
                                            _9087 = _9086;
                                            _9094 = _9093;
                                            _9101 = _9100;
                                            _9108 = _9107;
                                            _9115 = _9114;
                                            _10027 = true;
                                        }
                                        else
                                        {
                                            _8989 = _571;
                                            _8996 = _571;
                                            _9003 = _571;
                                            _9010 = _571;
                                            _9017 = _571;
                                            _9024 = _571;
                                            _9031 = _571;
                                            _9038 = _571;
                                            _9045 = _571;
                                            _9052 = _571;
                                            _9059 = _571;
                                            _9066 = _571;
                                            _9073 = _571;
                                            _9080 = _571;
                                            _9087 = _571;
                                            _9094 = _571;
                                            _9101 = _571;
                                            _9108 = _571;
                                            _9115 = _571;
                                            _10027 = false;
                                        }
                                        _8990 = _8989;
                                        _8997 = _8996;
                                        _9004 = _9003;
                                        _9011 = _9010;
                                        _9018 = _9017;
                                        _9025 = _9024;
                                        _9032 = _9031;
                                        _9039 = _9038;
                                        _9046 = _9045;
                                        _9053 = _9052;
                                        _9060 = _9059;
                                        _9067 = _9066;
                                        _9074 = _9073;
                                        _9081 = _9080;
                                        _9088 = _9087;
                                        _9095 = _9094;
                                        _9102 = _9101;
                                        _9109 = _9108;
                                        _9116 = _9115;
                                        _10028 = _10027;
                                    }
                                    _8991 = _8990;
                                    _8998 = _8997;
                                    _9005 = _9004;
                                    _9012 = _9011;
                                    _9019 = _9018;
                                    _9026 = _9025;
                                    _9033 = _9032;
                                    _9040 = _9039;
                                    _9047 = _9046;
                                    _9054 = _9053;
                                    _9061 = _9060;
                                    _9068 = _9067;
                                    _9075 = _9074;
                                    _9082 = _9081;
                                    _9089 = _9088;
                                    _9096 = _9095;
                                    _9103 = _9102;
                                    _9110 = _9109;
                                    _9117 = _9116;
                                    _10029 = _10028;
                                }
                                _8992 = _8991;
                                _8999 = _8998;
                                _9006 = _9005;
                                _9013 = _9012;
                                _9020 = _9019;
                                _9027 = _9026;
                                _9034 = _9033;
                                _9041 = _9040;
                                _9048 = _9047;
                                _9055 = _9054;
                                _9062 = _9061;
                                _9069 = _9068;
                                _9076 = _9075;
                                _9083 = _9082;
                                _9090 = _9089;
                                _9097 = _9096;
                                _9104 = _9103;
                                _9111 = _9110;
                                _9118 = _9117;
                                _10030 = _10029;
                            }
                            _8993 = _8992;
                            _9000 = _8999;
                            _9007 = _9006;
                            _9014 = _9013;
                            _9021 = _9020;
                            _9028 = _9027;
                            _9035 = _9034;
                            _9042 = _9041;
                            _9049 = _9048;
                            _9056 = _9055;
                            _9063 = _9062;
                            _9070 = _9069;
                            _9077 = _9076;
                            _9084 = _9083;
                            _9091 = _9090;
                            _9098 = _9097;
                            _9105 = _9104;
                            _9112 = _9111;
                            _9119 = _9118;
                            _10031 = _10030;
                        }
                        _8994 = _8993;
                        _9001 = _9000;
                        _9008 = _9007;
                        _9015 = _9014;
                        _9022 = _9021;
                        _9029 = _9028;
                        _9036 = _9035;
                        _9043 = _9042;
                        _9050 = _9049;
                        _9057 = _9056;
                        _9064 = _9063;
                        _9071 = _9070;
                        _9078 = _9077;
                        _9085 = _9084;
                        _9092 = _9091;
                        _9099 = _9098;
                        _9106 = _9105;
                        _9113 = _9112;
                        _9120 = _9119;
                        _10032 = _10031;
                    }
                    _4142 = _8994;
                    _4143 = _9001;
                    _4144 = _9008;
                    _4145 = _9015;
                    _4146 = _9022;
                    _4147 = _9029;
                    _4148 = _9036;
                    _4149 = _9043;
                    _4150 = _9050;
                    _4151 = _9057;
                    _4152 = _9064;
                    _4153 = _9071;
                    _4154 = _9078;
                    _4155 = _9085;
                    _4156 = _9092;
                    _4157 = _9099;
                    _4158 = _9106;
                    _4159 = _9113;
                    _4160 = _9120;
                    _8809 = _10032;
                }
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
                uint _8972;
                uint _8974;
                uint _8976;
                uint _8978;
                uint _8980;
                uint _8982;
                uint _8984;
                uint _8986;
                bool _10019;
                if (_8809)
                {
                    _8946 = (31u == _4156) ? _2759 : _4156;
                    _8948 = (0u != _4154) ? _4154 : _2760;
                    _8950 = uint(!(4294967295u == _4155));
                    _8952 = _4142;
                    _8954 = (0u == _4158) ? _2764 : _4158;
                    _8956 = (0u == _4157) ? _2765 : _4157;
                    _8958 = _4143;
                    _8960 = asuint(_2789);
                    _8962 = _4144;
                    _8964 = _4145;
                    _8966 = _4146;
                    _8968 = _4147;
                    _8970 = _4148;
                    _8972 = _4149;
                    _8974 = _4150;
                    _8976 = _4151;
                    _8978 = _4152;
                    _8980 = _4153;
                    _8982 = _4156;
                    _8984 = _4159;
                    _8986 = _4160;
                    _10019 = true;
                }
                else
                {
                    _8946 = _571;
                    _8948 = _571;
                    _8950 = _571;
                    _8952 = _571;
                    _8954 = _571;
                    _8956 = _571;
                    _8958 = _571;
                    _8960 = _571;
                    _8962 = _571;
                    _8964 = _571;
                    _8966 = _571;
                    _8968 = _571;
                    _8970 = _571;
                    _8972 = _571;
                    _8974 = _571;
                    _8976 = _571;
                    _8978 = _571;
                    _8980 = _571;
                    _8982 = _571;
                    _8984 = _571;
                    _8986 = _571;
                    _10019 = false;
                }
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
                _8973 = _8972;
                _8975 = _8974;
                _8977 = _8976;
                _8979 = _8978;
                _8981 = _8980;
                _8983 = _8982;
                _8985 = _8984;
                _8987 = _8986;
                _10020 = _10019;
            }
            else
            {
                _8947 = _571;
                _8949 = _571;
                _8951 = _571;
                _8953 = _571;
                _8955 = _571;
                _8957 = _571;
                _8959 = _571;
                _8961 = _571;
                _8963 = _571;
                _8965 = _571;
                _8967 = _571;
                _8969 = _571;
                _8971 = _571;
                _8973 = _571;
                _8975 = _571;
                _8977 = _571;
                _8979 = _571;
                _8981 = _571;
                _8983 = _571;
                _8985 = _571;
                _8987 = _571;
                _10020 = false;
            }
            _4172 = _8947;
            _4173 = _8949;
            _4174 = _8951;
            _4175 = _8953;
            _4176 = _8955;
            _4177 = _8957;
            _4178 = _8959;
            _4179 = _8961;
            _4180 = _8963;
            _4181 = _8965;
            _4182 = _8967;
            _4183 = _8969;
            _4184 = _8971;
            _4185 = _8973;
            _4186 = _8975;
            _4187 = _8977;
            _4188 = _8979;
            _4189 = _8981;
            _4190 = _8983;
            _4191 = _8985;
            _4192 = _8987;
            _8803 = _10020;
        }
        else
        {
            _4172 = _2759;
            _4173 = _2760;
            _4174 = _2762;
            _4175 = _2763;
            _4176 = _2764;
            _4177 = _2765;
            _4178 = _678;
            _4179 = _1003;
            _4180 = _2767;
            _4181 = _2768;
            _4182 = _2769;
            _4183 = _2770;
            _4184 = _2771;
            _4185 = _2772;
            _4186 = _2773;
            _4187 = _2774;
            _4188 = _2775;
            _4189 = _2776;
            _4190 = _2779;
            _4191 = _2782;
            _4192 = _2783;
            _8803 = true;
        }
        if (_8803)
        {
            bool _4193 = !_2784;
            uint _4194 = _4193 ? 0u : _4179;
            uint _4195 = _4193 ? 1u : _4174;
            bool _4196 = 0u != _4195;
            float _4199 = asfloat(_4194) + asfloat(_4180);
            uint _4201 = _4196 ? asuint(_4199) : _4180;
            uint _4202 = uint(_4196);
            uint _5367;
            uint _5368;
            uint _5369;
            uint _5370;
            uint _5371;
            uint _5372;
            uint _5373;
            uint _5374;
            bool _8817;
            uint slot_5_256 = asuint(asfloat(table_lists.Load<uint>(((_100 + 256u) >> 5u) << 2u)));
            uint hslot_5_256 = min(slot_5_256, 999999u);
            RWBuffer<float4> rwbuf_5_256 = heap_RWBuffer_float4(hslot_5_256);
            if (31u != _4172)
            {
                bool _4229 = (slot_5_512 >> 31u) != 0u;
                uint _4233 = min((_4229 ? 606783u : slot_5_512), 999999u);
                float _4244 = 1.0f / _733;
                uint _4250 = _4172 * 4u;
                uint slot_4_480 = asuint(asfloat(table_lists.Load<uint>(((_101 + 480u) >> 5u) << 2u)));
                uint shift_4_480 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_480, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                uint _4251 = _4250 + shift_4_480;
                uint hslot_4_480 = min(slot_4_480, 999999u);
                ByteAddressBuffer raw_4_480 = heap_ByteAddressBuffer(hslot_4_480);
                uint _4259 = asuint(asfloat(raw_4_480.Load<uint>((min(((_4251 < shift_4_480) ? _4250 : _4251), 2147483584u) >> 2u) * 4 + 0)));
                uint _4275 = 1588u + shift_4_640;
                uint _4284 = 1592u + shift_4_640;
                uint _4293 = 1596u + shift_4_640;
                uint _4302 = 1600u + shift_4_640;
                float _4310 = asfloat(raw_4_640.Load<uint>((_4302 >> 2u) * 4 + 0));
                uint _4311 = 1680u + shift_4_640;
                float _4322 = (-0.0f) - _474;
                uint _4324 = 65535u & _4259;
                float _4325 = asfloat(uint3(_571, _571, heap_ByteAddressBuffer(_4233).Load<uint>(((min(((_4229 ? (slot_5_512 << 4u) : 0u) + 192u), 2147483584u) >> 2u) + 2u) * 4 + 0))).z + mad(spvUnpackHalf2x16(_4259).x, 1.0f, _4322);
                float _4326 = asfloat(((0.0f < _733) || (0.0f > _733)) ? asuint(_4244) : 0u);
                float _4327 = _4325 * _4326;
                float _4331 = ((_4325 == 0.0f) || (_4326 == 0.0f)) ? 0.0f : _4327;
                uint _4332 = asuint(_4331);
                float _4340 = max(9.9999997473787516355514526367188e-05f, _4331);
                float _4341 = mad(_4340, _766, _470);
                uint _4342 = asuint(_4341);
                float _4343 = mad(_4340, _776, _472);
                uint _4344 = asuint(_4343);
                float _4345 = mad(_4340, _733, _474);
                uint _4347 = asuint(mad(_4310, _4341, asfloat(raw_4_640.Load<uint>((_4275 >> 2u) * 4 + 0))));
                uint _4349 = asuint(mad(_4310, _4343, asfloat(raw_4_640.Load<uint>((_4284 >> 2u) * 4 + 0))));
                uint _4351 = asuint(mad(asfloat(raw_4_640.Load<uint>((_4311 >> 2u) * 4 + 0)), _4345, asfloat(raw_4_640.Load<uint>((_4293 >> 2u) * 4 + 0))));
                uint _4354;
                _4354 = 0u;
                bool _8819;
                uint _4352 = 0u;
                uint _4356 = _4351;
                uint _4358 = _4349;
                uint _4360 = _4347;
                float _4362;
                float _4365;
                float _4368;
                uint _4371;
                uint _4372;
                uint _4373;
                bool _4376;
                for (;;)
                {
                    _4362 = asfloat(_4360);
                    _4365 = asfloat(_4358);
                    _4368 = asfloat(_4356);
                    _4371 = 2147483647u & _4360;
                    _4372 = 2147483647u & _4358;
                    _4373 = 2147483647u & _4356;
                    _4376 = (abs(_4362) >= 1.0f) ? false : ((abs(_4365) >= 1.0f) ? false : (!(abs(_4368) >= 1.0f)));
                    uint _4405;
                    if (_4376)
                    {
                        _4405 = 0u;
                    }
                    else
                    {
                        uint _4392 = 1840u + shift_4_640;
                        _4405 = ((asuint(asfloat(raw_4_640.Load<uint>((_4392 >> 2u) * 4 + 0))) + 4294967295u) > _4354) ? 4294967295u : 0u;
                    }
                    if (4294967295u == _4405)
                    {
                        uint _4355 = _4354 + 1u;
                        uint _8018 = _4355 << 4u;
                        uint _8019 = _8018 + 1588u;
                        uint _8020 = _8018 + 1680u;
                        uint _8036 = _8019 + shift_4_640;
                        uint _8044 = _8019 + 4u;
                        uint _8045 = _8044 + shift_4_640;
                        uint _8053 = _8019 + 8u;
                        uint _8054 = _8053 + shift_4_640;
                        uint _8062 = _8019 + 12u;
                        uint _8063 = _8062 + shift_4_640;
                        float _8070 = asfloat(raw_4_640.Load<uint>((min(((_8063 < shift_4_640) ? _8062 : _8063), 2147483584u) >> 2u) * 4 + 0));
                        uint _8071 = _8020 + shift_4_640;
                        uint _4353 = _4352 + 1u;
                        if (_4353 < 4096u)
                        {
                            _4352 = _4353;
                            _4354 = _4355;
                            _4356 = asuint(mad(asfloat(raw_4_640.Load<uint>((min(((_8071 < shift_4_640) ? _8020 : _8071), 2147483584u) >> 2u) * 4 + 0)), _4345, asfloat(raw_4_640.Load<uint>((min(((_8054 < shift_4_640) ? _8053 : _8054), 2147483584u) >> 2u) * 4 + 0))));
                            _4358 = asuint(mad(_8070, _4343, asfloat(raw_4_640.Load<uint>((min(((_8045 < shift_4_640) ? _8044 : _8045), 2147483584u) >> 2u) * 4 + 0))));
                            _4360 = asuint(mad(_8070, _4341, asfloat(raw_4_640.Load<uint>((min(((_8036 < shift_4_640) ? _8019 : _8036), 2147483584u) >> 2u) * 4 + 0))));
                            continue;
                        }
                        else
                        {
                            _8819 = false;
                            break;
                        }
                    }
                    else
                    {
                        _8819 = true;
                        break;
                    }
                }
                uint _8870;
                uint _8872;
                uint _8874;
                uint _8876;
                uint _8878;
                uint _8880;
                uint _8882;
                uint _8884;
                bool _10036;
                if (_8819)
                {
                    uint _4716;
                    uint _4717;
                    if ((1.0f < asfloat(_4371)) || ((1.0f < asfloat(_4372)) || (1.0f < asfloat(_4373))))
                    {
                        _4716 = _4191;
                        _4717 = _4192;
                    }
                    else
                    {
                        uint _4430 = 1420u + shift_4_640;
                        uint _4439 = asuint(asfloat(raw_4_640.Load<uint>((_4430 >> 2u) * 4 + 0)));
                        uint _4440 = 1424u + shift_4_640;
                        uint _4449 = asuint(asfloat(raw_4_640.Load<uint>((_4440 >> 2u) * 4 + 0)));
                        float _4450 = mad(_4368, 0.5f, 0.5f);
                        float _4451 = mad(_4362, 0.5f, 0.5f);
                        float _4452 = float(_4449);
                        float _4453 = float(_4439);
                        float _4455 = _4452 * _4450;
                        float _4459 = ((_4452 == 0.0f) || (_4450 == 0.0f)) ? 0.0f : _4455;
                        float _4460 = mad(_4365, 0.5f, 0.5f);
                        uint _4462 = uint(int(mad(_4452, _4450, -0.5f)));
                        float _4464 = _4453 * _4460;
                        bool _4465 = _4453 == 0.0f;
                        float _4468 = (_4465 || (_4460 == 0.0f)) ? 0.0f : _4464;
                        uint _4469 = uint(int(mad(_4453, _4451, -0.5f)));
                        float _4470 = _4453 * _4451;
                        float _4473 = (_4465 || (_4451 == 0.0f)) ? 0.0f : _4470;
                        uint _4474 = uint(int(mad(_4453, _4460, -0.5f)));
                        uint _4645;
                        uint _4480;
                        uint _4482;
                        uint _4484;
                        uint _4486;
                        uint _4488;
                        uint _4490;
                        uint _4475 = 0u;
                        uint _4477 = 0u;
                        uint _4479 = 4294967295u;
                        uint _4481 = 4294967295u;
                        uint _4483 = 4294967295u;
                        uint _4485 = _4191;
                        uint _4487 = _4192;
                        uint _4489 = 0u;
                        bool _4492;
                        uint _4493;
                        bool _4494;
                        bool _4495;
                        bool _4497;
                        for (;;)
                        {
                            _4492 = _4439 <= _4474;
                            _4493 = (_4477 >> 2u) + _4469;
                            _4494 = _4449 <= _4462;
                            _4495 = _4439 <= _4493;
                            _4497 = _4492 || (_4494 || _4495);
                            uint _4538;
                            uint _4539;
                            uint _4540;
                            uint _4541;
                            uint _4542;
                            uint _4543;
                            if (_4497)
                            {
                                _4538 = _4479;
                                _4539 = _4481;
                                _4540 = _4483;
                                _4541 = _4485;
                                _4542 = _4487;
                                _4543 = _4489;
                            }
                            else
                            {
                                uint _8940;
                                uint _8941;
                                uint _8942;
                                uint _8943;
                                uint _8944;
                                uint _8945;
                                if (int(4294967295u) < int((_4462 | _4493) | _4474))
                                {
                                    float _4502 = 0.5f - _4468;
                                    float _4504 = 0.5f - _4473;
                                    float _4506 = 0.5f - _4459;
                                    float _4508 = _4502 + float(int(_4474));
                                    float _4510 = _4504 + float(int(_4493));
                                    float _4511 = _4508 * _4508;
                                    float _4514 = _4506 + float(int(_4462));
                                    float _4517 = rsqrt(mad(_4514, _4514, mad(_4510, _4510, (_4508 == 0.0f) ? 0.0f : _4511)));
                                    float _4518 = _4517 * _4514;
                                    float _4523 = clamp(((_4517 == 0.0f) || (_4514 == 0.0f)) ? 0.0f : _4518, 0.0f, 1.0f);
                                    uint _4524 = asuint(_4523);
                                    float _4525 = asfloat(_4489);
                                    bool _4526 = _4523 > _4525;
                                    _8940 = _4526 ? _4462 : _4479;
                                    _8941 = _4526 ? _4474 : _4481;
                                    _8942 = _4526 ? _4493 : _4483;
                                    _8943 = asuint(_4504);
                                    _8944 = asuint(_4506);
                                    _8945 = asuint((((_4524 | _4489) & 2147483647u) == 0u) ? asfloat(_4524 & _4489) : max(_4523, _4525));
                                }
                                else
                                {
                                    _8940 = _4479;
                                    _8941 = _4481;
                                    _8942 = _4483;
                                    _8943 = _4485;
                                    _8944 = _4487;
                                    _8945 = _4489;
                                }
                                _4538 = _8940;
                                _4539 = _8941;
                                _4540 = _8942;
                                _4541 = _8943;
                                _4542 = _8944;
                                _4543 = _8945;
                            }
                            uint _4544 = 1u + _4462;
                            bool _4545 = _4449 <= _4544;
                            uint _4588;
                            uint _4589;
                            uint _4590;
                            uint _4591;
                            uint _4592;
                            uint _4593;
                            if (_4492 || (_4495 || _4545))
                            {
                                _4588 = _4538;
                                _4589 = _4539;
                                _4590 = _4540;
                                _4591 = _4541;
                                _4592 = _4542;
                                _4593 = _4543;
                            }
                            else
                            {
                                uint _8934;
                                uint _8935;
                                uint _8936;
                                uint _8937;
                                uint _8938;
                                uint _8939;
                                if (int(4294967295u) < int((_4544 | _4493) | _4474))
                                {
                                    float _4552 = 0.5f - _4468;
                                    float _4554 = 0.5f - _4473;
                                    float _4556 = 0.5f - _4459;
                                    float _4557 = _4552 + float(int(_4474));
                                    float _4559 = _4554 + float(int(_4493));
                                    float _4561 = _4557 * _4557;
                                    float _4564 = _4556 + float(int(_4544));
                                    float _4567 = rsqrt(mad(_4564, _4564, mad(_4559, _4559, (_4557 == 0.0f) ? 0.0f : _4561)));
                                    float _4568 = _4567 * _4564;
                                    float _4573 = clamp(((_4567 == 0.0f) || (_4564 == 0.0f)) ? 0.0f : _4568, 0.0f, 1.0f);
                                    uint _4574 = asuint(_4573);
                                    float _4575 = asfloat(_4543);
                                    bool _4576 = _4573 > _4575;
                                    _8934 = _4576 ? _4544 : _4538;
                                    _8935 = _4576 ? _4474 : _4539;
                                    _8936 = _4576 ? _4493 : _4540;
                                    _8937 = asuint(_4559);
                                    _8938 = asuint(_4554);
                                    _8939 = asuint((((_4574 | _4543) & 2147483647u) == 0u) ? asfloat(_4574 & _4543) : max(_4573, _4575));
                                }
                                else
                                {
                                    _8934 = _4538;
                                    _8935 = _4539;
                                    _8936 = _4540;
                                    _8937 = _4541;
                                    _8938 = _4542;
                                    _8939 = _4543;
                                }
                                _4588 = _8934;
                                _4589 = _8935;
                                _4590 = _8936;
                                _4591 = _8937;
                                _4592 = _8938;
                                _4593 = _8939;
                            }
                            uint _4594 = 1u + _4474;
                            bool _4596 = _4439 <= _4594;
                            uint _4639;
                            uint _4640;
                            uint _4641;
                            uint _4642;
                            uint _4643;
                            uint _4644;
                            if (_4494 || (_4495 || _4596))
                            {
                                _4639 = _4588;
                                _4640 = _4589;
                                _4641 = _4590;
                                _4642 = _4591;
                                _4643 = _4592;
                                _4644 = _4593;
                            }
                            else
                            {
                                uint _8928;
                                uint _8929;
                                uint _8930;
                                uint _8931;
                                uint _8932;
                                uint _8933;
                                if (int(4294967295u) < int((_4462 | _4493) | _4594))
                                {
                                    float _4603 = 0.5f - _4468;
                                    float _4605 = 0.5f - _4473;
                                    float _4606 = 0.5f - _4459;
                                    float _4607 = _4603 + float(int(_4594));
                                    float _4609 = _4605 + float(int(_4493));
                                    float _4611 = _4607 * _4607;
                                    float _4614 = _4606 + float(int(_4462));
                                    float _4618 = rsqrt(mad(_4614, _4614, mad(_4609, _4609, (_4607 == 0.0f) ? 0.0f : _4611)));
                                    float _4619 = _4618 * _4614;
                                    float _4624 = clamp(((_4618 == 0.0f) || (_4614 == 0.0f)) ? 0.0f : _4619, 0.0f, 1.0f);
                                    uint _4625 = asuint(_4624);
                                    float _4626 = asfloat(_4593);
                                    bool _4627 = _4624 > _4626;
                                    _8928 = _4627 ? _4462 : _4588;
                                    _8929 = _4627 ? _4594 : _4589;
                                    _8930 = _4627 ? _4493 : _4590;
                                    _8931 = asuint(_4614);
                                    _8932 = asuint(_4609);
                                    _8933 = asuint((((_4625 | _4593) & 2147483647u) == 0u) ? asfloat(_4625 & _4593) : max(_4624, _4626));
                                }
                                else
                                {
                                    _8928 = _4588;
                                    _8929 = _4589;
                                    _8930 = _4590;
                                    _8931 = _4591;
                                    _8932 = _4592;
                                    _8933 = _4593;
                                }
                                _4639 = _8928;
                                _4640 = _8929;
                                _4641 = _8930;
                                _4642 = _8931;
                                _4643 = _8932;
                                _4644 = _8933;
                            }
                            _4645 = (_4477 + 1u) + 1u;
                            if (_4495 || (_4545 || _4596))
                            {
                                _4480 = _4639;
                                _4482 = _4640;
                                _4484 = _4641;
                                _4486 = _4642;
                                _4488 = _4643;
                                _4490 = _4644;
                            }
                            else
                            {
                                uint _8922;
                                uint _8923;
                                uint _8924;
                                uint _8925;
                                uint _8926;
                                uint _8927;
                                if (int(4294967295u) < int((_4544 | _4493) | _4594))
                                {
                                    float _4652 = 0.5f - _4468;
                                    float _4654 = 0.5f - _4473;
                                    float _4655 = 0.5f - _4459;
                                    float _4656 = _4652 + float(int(_4594));
                                    float _4658 = _4654 + float(int(_4493));
                                    float _4660 = _4656 * _4656;
                                    float _4663 = _4655 + float(int(_4544));
                                    float _4667 = rsqrt(mad(_4663, _4663, mad(_4658, _4658, (_4656 == 0.0f) ? 0.0f : _4660)));
                                    float _4668 = _4667 * _4663;
                                    float _4673 = clamp(((_4667 == 0.0f) || (_4663 == 0.0f)) ? 0.0f : _4668, 0.0f, 1.0f);
                                    uint _4674 = asuint(_4673);
                                    float _4675 = asfloat(_4644);
                                    bool _4676 = _4673 > _4675;
                                    _8922 = _4676 ? _4544 : _4639;
                                    _8923 = _4676 ? _4594 : _4640;
                                    _8924 = _4676 ? _4493 : _4641;
                                    _8925 = asuint(_4663);
                                    _8926 = asuint(_4658);
                                    _8927 = asuint((((_4674 | _4644) & 2147483647u) == 0u) ? asfloat(_4674 & _4644) : max(_4673, _4675));
                                }
                                else
                                {
                                    _8922 = _4639;
                                    _8923 = _4640;
                                    _8924 = _4641;
                                    _8925 = _4642;
                                    _8926 = _4643;
                                    _8927 = _4644;
                                }
                                _4480 = _8922;
                                _4482 = _8923;
                                _4484 = _8924;
                                _4486 = _8925;
                                _4488 = _8926;
                                _4490 = _8927;
                            }
                            uint _4478 = (_4645 + 1u) + 1u;
                            uint _4476 = _4475 + 1u;
                            if ((_4478 == 8u) || (_4476 >= 4096u))
                            {
                                break;
                            }
                            else
                            {
                                _4475 = _4476;
                                _4477 = _4478;
                                _4479 = _4480;
                                _4481 = _4482;
                                _4483 = _4484;
                                _4485 = _4486;
                                _4487 = _4488;
                                _4489 = _4490;
                                continue;
                            }
                        }
                        uint _8920;
                        uint _8921;
                        if (4294967295u != _4484)
                        {
                            rwbuf_5_256[min((((_4480 + (((_4439 * uint(float(_4354))) * _4439) * _4449)) + (_4449 * _4482)) + ((_4449 * _4484) * _4439)), 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                            _8920 = _4486;
                            _8921 = _4488;
                        }
                        else
                        {
                            _8920 = _4486;
                            _8921 = _4488;
                        }
                        _4716 = _8920;
                        _4717 = _8921;
                    }
                    float _4718 = 0.3333333432674407958984375f * _4343;
                    float _4722 = 0.3333333432674407958984375f * _4341;
                    bool _4723 = _4341 == 0.0f;
                    float _4725 = round((_4343 == 0.0f) ? 0.0f : _4718);
                    float _4726 = round(_4723 ? 0.0f : _4722);
                    float _4727 = 3.0f * _4725;
                    float _4730 = (_4725 == 0.0f) ? 0.0f : _4727;
                    uint _4731 = asuint(_4730);
                    float _4732 = 3.0f * _4726;
                    float _4734 = (_4726 == 0.0f) ? 0.0f : _4732;
                    float _4735 = _4730 * _4730;
                    float _4739 = mad(_4345, _4345, mad(_4734, _4734, (_4730 == 0.0f) ? 0.0f : _4735));
                    uint _5347;
                    uint _5348;
                    uint _5349;
                    uint _5350;
                    uint _5351;
                    bool _8821;
                    if (400.0f > _4739)
                    {
                        bool _4749 = (slot_5_512 >> 31u) != 0u;
                        uint _4752 = _4749 ? (slot_5_512 << 4u) : 0u;
                        uint _4753 = min((_4749 ? 606783u : slot_5_512), 999999u);
                        uint _4758 = min((_4752 + 352u), 2147483584u) >> 2u;
                        float4 _4771 = asfloat(uint4(heap_ByteAddressBuffer(_4753).Load<uint>(_4758 * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4758 + 1u) * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4758 + 2u) * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4758 + 3u) * 4 + 0)));
                        float _4772 = _4771.x;
                        float _4773 = _4771.y;
                        float _4774 = _4771.z;
                        float _4775 = _4771.w;
                        uint _4779 = min((_4752 + 368u), 2147483584u) >> 2u;
                        float4 _4792 = asfloat(uint4(heap_ByteAddressBuffer(_4753).Load<uint>(_4779 * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4779 + 1u) * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4779 + 2u) * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4779 + 3u) * 4 + 0)));
                        uint _4800 = min((_4752 + 384u), 2147483584u) >> 2u;
                        float4 _4813 = asfloat(uint4(heap_ByteAddressBuffer(_4753).Load<uint>(_4800 * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4800 + 1u) * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4800 + 2u) * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4800 + 3u) * 4 + 0)));
                        uint _4821 = min((_4752 + 400u), 2147483584u) >> 2u;
                        float4 _4834 = asfloat(uint4(heap_ByteAddressBuffer(_4753).Load<uint>(_4821 * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4821 + 1u) * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4821 + 2u) * 4 + 0), heap_ByteAddressBuffer(_4753).Load<uint>((_4821 + 3u) * 4 + 0)));
                        float _4839 = _4775 * _4341;
                        float _4843 = _4774 * _4341;
                        float _4851 = _4834.w + mad(_4813.w, _4345, mad(_4792.w, _4343, ((_4775 == 0.0f) || _4723) ? 0.0f : _4839));
                        float _4853 = _4834.z + mad(_4813.z, _4345, mad(_4792.z, _4343, ((_4774 == 0.0f) || _4723) ? 0.0f : _4843));
                        float _4854 = 1.0f / _4851;
                        float _4855 = _4853 * _4854;
                        bool _4857 = _4854 == 0.0f;
                        uint _8890;
                        uint _8896;
                        uint _8902;
                        uint _8908;
                        uint _8914;
                        bool _10042;
                        if (0.0f < (((_4853 == 0.0f) || _4857) ? 0.0f : _4855))
                        {
                            float _4861 = _4772 * _4341;
                            float _4865 = _4773 * _4341;
                            float _4873 = _4834.x + mad(_4813.x, _4345, mad(_4792.x, _4343, ((_4772 == 0.0f) || _4723) ? 0.0f : _4861));
                            float _4874 = _4834.y + mad(_4813.y, _4345, mad(_4792.y, _4343, ((_4773 == 0.0f) || _4723) ? 0.0f : _4865));
                            float _4875 = _4873 * _4854;
                            float _4879 = _4874 * _4854;
                            float _4883 = mad(((_4873 == 0.0f) || _4857) ? 0.0f : _4875, 0.5f, 0.5f);
                            uint _4884 = asuint(_4883);
                            float _4885 = mad(((_4874 == 0.0f) || _4857) ? 0.0f : _4879, -0.5f, 0.5f);
                            uint _4886 = asuint(_4885);
                            float _4891 = clamp(max(_4883, _4883), 0.0f, 1.0f);
                            uint _8889;
                            uint _8895;
                            uint _8901;
                            uint _8907;
                            uint _8913;
                            bool _10041;
                            if ((_4891 == _4883) ? (!(clamp(max(_4885, _4885), 0.0f, 1.0f) == _4885)) : true)
                            {
                                _8889 = _4886;
                                _8895 = _4884;
                                _8901 = _4731;
                                _8907 = asuint(_4891);
                                _8913 = _4716;
                                _10041 = true;
                            }
                            else
                            {
                                uint _4917 = 1200u + shift_4_640;
                                uint _4926 = 1204u + shift_4_640;
                                uint _4935 = 1208u + shift_4_640;
                                uint _4944 = 1212u + shift_4_640;
                                float _4952 = asfloat(raw_4_640.Load<uint>((_4944 >> 2u) * 4 + 0));
                                uint _4953 = 1292u + shift_4_640;
                                uint _4967 = asuint(mad(_4952, _4730, asfloat(raw_4_640.Load<uint>((_4926 >> 2u) * 4 + 0))));
                                uint _4970;
                                uint _4972;
                                uint _4974;
                                _4970 = 0u;
                                _4972 = asuint(mad(_4952, _4734, asfloat(raw_4_640.Load<uint>((_4917 >> 2u) * 4 + 0))));
                                _4974 = asuint(mad(asfloat(raw_4_640.Load<uint>((_4953 >> 2u) * 4 + 0)), _4345, asfloat(raw_4_640.Load<uint>((_4935 >> 2u) * 4 + 0))));
                                bool _8823;
                                uint _4968 = 0u;
                                uint _4976 = _4967;
                                float _4978;
                                float _4981;
                                float _4984;
                                uint _4989;
                                bool _4992;
                                for (;;)
                                {
                                    _4978 = asfloat(_4972);
                                    bool _4980 = abs(_4978) > 1.0f;
                                    _4981 = asfloat(_4976);
                                    bool _4983 = abs(_4981) > 1.0f;
                                    _4984 = asfloat(_4974);
                                    bool _4986 = abs(_4984) > 1.0f;
                                    _4989 = (_4980 || (_4983 || _4986)) ? 4294967295u : 0u;
                                    _4992 = _4980 ? false : (_4983 ? false : (!_4986));
                                    uint _5021;
                                    if (_4992)
                                    {
                                        _5021 = 0u;
                                    }
                                    else
                                    {
                                        uint _5008 = 1836u + shift_4_640;
                                        _5021 = ((asuint(asfloat(raw_4_640.Load<uint>((_5008 >> 2u) * 4 + 0))) + 4294967295u) > _4970) ? 4294967295u : 0u;
                                    }
                                    if (4294967295u == _5021)
                                    {
                                        uint _4971 = _4970 + 1u;
                                        uint _5282 = _4971 << 4u;
                                        uint _5283 = _5282 + 1200u;
                                        uint _5284 = _5282 + 1292u;
                                        uint _5300 = _5283 + shift_4_640;
                                        uint _5308 = _5283 + 4u;
                                        uint _5309 = _5308 + shift_4_640;
                                        uint _5317 = _5283 + 8u;
                                        uint _5318 = _5317 + shift_4_640;
                                        uint _5326 = _5283 + 12u;
                                        uint _5327 = _5326 + shift_4_640;
                                        float _5334 = asfloat(raw_4_640.Load<uint>((min(((_5327 < shift_4_640) ? _5326 : _5327), 2147483584u) >> 2u) * 4 + 0));
                                        uint _5335 = _5284 + shift_4_640;
                                        uint _4969 = _4968 + 1u;
                                        if (_4969 < 4096u)
                                        {
                                            _4968 = _4969;
                                            _4970 = _4971;
                                            _4972 = asuint(mad(_5334, _4734, asfloat(raw_4_640.Load<uint>((min(((_5300 < shift_4_640) ? _5283 : _5300), 2147483584u) >> 2u) * 4 + 0))));
                                            _4974 = asuint(mad(asfloat(raw_4_640.Load<uint>((min(((_5335 < shift_4_640) ? _5284 : _5335), 2147483584u) >> 2u) * 4 + 0)), _4345, asfloat(raw_4_640.Load<uint>((min(((_5318 < shift_4_640) ? _5317 : _5318), 2147483584u) >> 2u) * 4 + 0))));
                                            _4976 = asuint(mad(_5334, _4730, asfloat(raw_4_640.Load<uint>((min(((_5309 < shift_4_640) ? _5308 : _5309), 2147483584u) >> 2u) * 4 + 0))));
                                            continue;
                                        }
                                        else
                                        {
                                            _8823 = false;
                                            break;
                                        }
                                    }
                                    else
                                    {
                                        _8823 = true;
                                        break;
                                    }
                                }
                                uint _8888;
                                uint _8894;
                                uint _8900;
                                uint _8906;
                                uint _8912;
                                bool _10040;
                                if (_8823)
                                {
                                    uint _8887;
                                    uint _8893;
                                    uint _8899;
                                    uint _8905;
                                    uint _8911;
                                    if (4294967295u == _4989)
                                    {
                                        _8887 = _4972;
                                        _8893 = _4970;
                                        _8899 = _4731;
                                        _8905 = _4974;
                                        _8911 = _4716;
                                    }
                                    else
                                    {
                                        uint _5039 = 1032u + shift_4_640;
                                        uint _5047 = asuint(asfloat(raw_4_640.Load<uint>((_5039 >> 2u) * 4 + 0)));
                                        uint _5048 = 1036u + shift_4_640;
                                        uint _5056 = asuint(asfloat(raw_4_640.Load<uint>((_5048 >> 2u) * 4 + 0)));
                                        float _5065 = float(_5047);
                                        float _5067 = mad(_5065, mad(_4981, 0.5f, 0.5f), -0.5f);
                                        uint _5068 = asuint(_5067);
                                        uint _5071 = uint(int(_5067));
                                        uint _5072 = uint(int(mad(_5065, mad(_4978, 0.5f, 0.5f), -0.5f)));
                                        uint _5073 = uint(int(mad(float(_5056), mad(_4984, 0.5f, 0.5f), -0.5f)));
                                        bool _5075 = _5047 <= _5071;
                                        bool _5076 = _5047 <= _5072;
                                        bool _5077 = _5056 <= _5073;
                                        uint _5078 = uint(float(_4970));
                                        uint _5104;
                                        uint slot_4_2912 = asuint(asfloat(table_lists.Load<uint>(((_101 + 2912u) >> 5u) << 2u)));
                                        uint hslot_4_2912 = min(slot_4_2912, 999999u);
                                        RWBuffer<float4> rwbuf_4_2912 = heap_RWBuffer_float4(hslot_4_2912);
                                        if (_5075 || (_5076 || _5077))
                                        {
                                            _5104 = _5068;
                                        }
                                        else
                                        {
                                            uint _8919;
                                            if (int(4294967295u) < int((_5073 | _5072) | _5071))
                                            {
                                                uint _5090 = _5073 + (((_5047 * _5078) * _5047) * _5056);
                                                rwbuf_4_2912[min(((_5090 + (_5056 * _5071)) + ((_5056 * _5072) * _5047)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _8919 = _5090;
                                            }
                                            else
                                            {
                                                _8919 = _5068;
                                            }
                                            _5104 = _8919;
                                        }
                                        uint _5105 = 1u + _5073;
                                        bool _5106 = _5056 <= _5105;
                                        uint _5131;
                                        if (_5075 || (_5076 || _5106))
                                        {
                                            _5131 = _5104;
                                        }
                                        else
                                        {
                                            uint _8918;
                                            if (int(4294967295u) < int((_5105 | _5072) | _5071))
                                            {
                                                uint _5118 = _5105 + (((_5047 * _5078) * _5047) * _5056);
                                                rwbuf_4_2912[min(((_5118 + (_5056 * _5071)) + ((_5056 * _5072) * _5047)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _8918 = _5118;
                                            }
                                            else
                                            {
                                                _8918 = _5104;
                                            }
                                            _5131 = _8918;
                                        }
                                        uint _5132 = 1u + _5071;
                                        bool _5133 = _5047 <= _5132;
                                        if (!(_5076 || (_5077 || _5133)))
                                        {
                                            if (int(4294967295u) < int((_5073 | _5072) | _5132))
                                            {
                                                rwbuf_4_2912[min((((_5073 + (((_5047 * _5078) * _5047) * _5056)) + (_5056 * _5132)) + ((_5056 * _5072) * _5047)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                            }
                                        }
                                        if (!(_5076 || (_5106 || _5133)))
                                        {
                                            if (int(4294967295u) < int((_5105 | _5072) | _5132))
                                            {
                                                rwbuf_4_2912[min((((_5105 + (((_5047 * _5078) * _5047) * _5056)) + (_5056 * _5132)) + ((_5056 * _5072) * _5047)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                            }
                                        }
                                        uint _5182 = 1u + _5072;
                                        bool _5183 = _5047 <= _5182;
                                        if (!(_5075 || (_5077 || _5183)))
                                        {
                                            if (int(4294967295u) < int((_5073 | _5182) | _5071))
                                            {
                                                rwbuf_4_2912[min((((_5073 + (((_5047 * _5078) * _5047) * _5056)) + (_5056 * _5071)) + ((_5056 * _5182) * _5047)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                            }
                                        }
                                        uint _5232;
                                        if (_5075 || (_5106 || _5183))
                                        {
                                            _5232 = _5071;
                                        }
                                        else
                                        {
                                            uint _8917;
                                            if (int(4294967295u) < int((_5105 | _5182) | _5071))
                                            {
                                                uint _5221 = ((_5105 + (((_5047 * _5078) * _5047) * _5056)) + (_5056 * _5071)) + ((_5056 * _5182) * _5047);
                                                rwbuf_4_2912[min(_5221, 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _8917 = _5221;
                                            }
                                            else
                                            {
                                                _8917 = _5071;
                                            }
                                            _5232 = _8917;
                                        }
                                        bool _5233 = _5133 || _5183;
                                        uint _5257;
                                        uint _5258;
                                        if (_5077 || _5233)
                                        {
                                            _5257 = _5131;
                                            _5258 = _5232;
                                        }
                                        else
                                        {
                                            uint _5236 = (_5073 | _5182) | _5132;
                                            uint _8915;
                                            uint _8916;
                                            if (int(4294967295u) < int(_5236))
                                            {
                                                uint _5243 = ((_5047 * _5078) * _5047) * _5056;
                                                uint _5246 = ((_5073 + _5243) + (_5056 * _5132)) + ((_5056 * _5182) * _5047);
                                                rwbuf_4_2912[min(_5246, 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _8915 = _5246;
                                                _8916 = _5243;
                                            }
                                            else
                                            {
                                                _8915 = _5131;
                                                _8916 = _5236;
                                            }
                                            _5257 = _8915;
                                            _5258 = _8916;
                                        }
                                        uint _8886;
                                        uint _8892;
                                        uint _8898;
                                        uint _8904;
                                        uint _8910;
                                        if (_5106 || _5233)
                                        {
                                            _8886 = _5257;
                                            _8892 = _5132;
                                            _8898 = _5258;
                                            _8904 = _5182;
                                            _8910 = _5105;
                                        }
                                        else
                                        {
                                            uint _5261 = (_5105 | _5182) | _5132;
                                            uint _8885;
                                            uint _8891;
                                            uint _8897;
                                            uint _8903;
                                            uint _8909;
                                            if (int(4294967295u) < int(_5261))
                                            {
                                                uint _5267 = (_5056 * _5182) * _5047;
                                                rwbuf_4_2912[min((((_5105 + (((_5047 * _5078) * _5047) * _5056)) + (_5056 * _5132)) + _5267), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _8885 = _5267;
                                                _8891 = _5132;
                                                _8897 = _5258;
                                                _8903 = _5182;
                                                _8909 = _5105;
                                            }
                                            else
                                            {
                                                _8885 = _5261;
                                                _8891 = _5132;
                                                _8897 = _5258;
                                                _8903 = _5182;
                                                _8909 = _5105;
                                            }
                                            _8886 = _8885;
                                            _8892 = _8891;
                                            _8898 = _8897;
                                            _8904 = _8903;
                                            _8910 = _8909;
                                        }
                                        _8887 = _8886;
                                        _8893 = _8892;
                                        _8899 = _8898;
                                        _8905 = _8904;
                                        _8911 = _8910;
                                    }
                                    _8888 = _8887;
                                    _8894 = _8893;
                                    _8900 = _8899;
                                    _8906 = _8905;
                                    _8912 = _8911;
                                    _10040 = true;
                                }
                                else
                                {
                                    _8888 = _571;
                                    _8894 = _571;
                                    _8900 = _571;
                                    _8906 = _571;
                                    _8912 = _571;
                                    _10040 = false;
                                }
                                _8889 = _8888;
                                _8895 = _8894;
                                _8901 = _8900;
                                _8907 = _8906;
                                _8913 = _8912;
                                _10041 = _10040;
                            }
                            _8890 = _8889;
                            _8896 = _8895;
                            _8902 = _8901;
                            _8908 = _8907;
                            _8914 = _8913;
                            _10042 = _10041;
                        }
                        else
                        {
                            _8890 = _4344;
                            _8896 = _4342;
                            _8902 = _4731;
                            _8908 = asuint(_4851);
                            _8914 = _4716;
                            _10042 = true;
                        }
                        _5347 = _8890;
                        _5348 = _8896;
                        _5349 = _8902;
                        _5350 = _8908;
                        _5351 = _8914;
                        _8821 = _10042;
                    }
                    else
                    {
                        _5347 = _4344;
                        _5348 = _4342;
                        _5349 = _4731;
                        _5350 = asuint(_4739);
                        _5351 = _4716;
                        _8821 = true;
                    }
                    uint _8869;
                    uint _8871;
                    uint _8873;
                    uint _8875;
                    uint _8877;
                    uint _8879;
                    uint _8881;
                    uint _8883;
                    bool _10035;
                    if (_8821)
                    {
                        uint slot_5_416 = asuint(asfloat(table_lists.Load<uint>(((_100 + 416u) >> 5u) << 2u)));
                        uint hslot_5_416 = min(slot_5_416, 999999u);
                        RWBuffer<float4> rwbuf_5_416 = heap_RWBuffer_float4(hslot_5_416);
                        rwbuf_5_416[min(_492, 134217727u)] = asfloat(_4324).xxxx;
                        _8869 = _492;
                        _8871 = _5347;
                        _8873 = _5348;
                        _8875 = _5349;
                        _8877 = _5350;
                        _8879 = _4324;
                        _8881 = _5351;
                        _8883 = _4717;
                        _10035 = true;
                    }
                    else
                    {
                        _8869 = _571;
                        _8871 = _571;
                        _8873 = _571;
                        _8875 = _571;
                        _8877 = _571;
                        _8879 = _571;
                        _8881 = _571;
                        _8883 = _571;
                        _10035 = false;
                    }
                    _8870 = _8869;
                    _8872 = _8871;
                    _8874 = _8873;
                    _8876 = _8875;
                    _8878 = _8877;
                    _8880 = _8879;
                    _8882 = _8881;
                    _8884 = _8883;
                    _10036 = _10035;
                }
                else
                {
                    _8870 = _571;
                    _8872 = _571;
                    _8874 = _571;
                    _8876 = _571;
                    _8878 = _571;
                    _8880 = _571;
                    _8882 = _571;
                    _8884 = _571;
                    _10036 = false;
                }
                _5367 = _8870;
                _5368 = _8872;
                _5369 = _8874;
                _5370 = _8876;
                _5371 = _8878;
                _5372 = _8880;
                _5373 = _8882;
                _5374 = _8884;
                _8817 = _10036;
            }
            else
            {
                _5367 = _4195;
                _5368 = _4175;
                _5369 = _4178;
                _5370 = _4194;
                _5371 = _4188;
                _5372 = _4190;
                _5373 = _4191;
                _5374 = _4192;
                _8817 = true;
            }
            if (_8817)
            {
                bool _5375 = 0u == _4202;
                bool _5376 = 1023u == _4181;
                bool _5377 = !_5376;
                uint _6428;
                uint _6429;
                uint _6430;
                uint _6431;
                uint _6432;
                uint _6433;
                uint slot_4_1152 = asuint(asfloat(table_lists.Load<uint>(((_101 + 1152u) >> 5u) << 2u)));
                uint hslot_4_1152 = min(slot_4_1152, 999999u);
                ByteAddressBuffer raw_4_1152 = heap_ByteAddressBuffer(hslot_4_1152);
                uint shift_4_1152 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_1152, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                if (_5375 ? false : _5377)
                {
                    _6428 = _5367;
                    _6429 = _5368;
                    _6430 = _4177;
                    _6431 = _4187;
                    _6432 = _5371;
                    _6433 = _4189;
                }
                else
                {
                    uint _6277;
                    uint _6278;
                    uint _6279;
                    uint _6280;
                    uint _6281;
                    if (_5375)
                    {
                        uint _8862;
                        uint _8864;
                        uint _8866;
                        if (1u == (1u & (_4177 >> 14u)))
                        {
                            uint _5385 = (16383u & _4177) * 116u;
                            uint _5399 = _5385 + shift_4_416;
                            uint _8861;
                            uint _8863;
                            uint _8865;
                            if (1u == (1u & (asuint(asfloat(raw_4_416.Load<uint>((_5399 >> 2u) * 4 + 0))) >> 16u)))
                            {
                                uint _5413 = _5385 + 12u;
                                uint _5427 = _5413 + shift_4_416;
                                uint _5438 = _5385 + 16u;
                                uint _5439 = _5438 + shift_4_416;
                                uint _5450 = min(((asuint(asfloat(raw_4_416.Load<uint>((_5427 >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                uint _5452 = _5450;
                                uint _5456 = min((min(_5450, 2097151u) << 2u), 2147483584u);
                                uint _5463 = asuint(asfloat(view_shifts.Load<uint>((_5456 >> 2u) * 4 + 0))) >> 2u;
                                float2 _5470 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_5452)).Load<uint>(_5463 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_5452)).Load<uint>((_5463 + 1u) * 4 + 0)));
                                uint _5480 = ((asuint(_5470.x) << 4u) & 2097136u) | 12u;
                                uint _5483 = _5480 + (262140u & (_4177 >> 13u));
                                uint _5488 = asuint(asfloat(view_shifts.Load<uint>((_5456 >> 2u) * 4 + 0)));
                                uint _5489 = _5483 + _5488;
                                uint _5497 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5452)).Load<uint>((_5489 >> 2u) * 4 + 0)));
                                uint _5506 = asuint(asfloat(view_shifts.Load<uint>((_5456 >> 2u) * 4 + 0)));
                                uint _5507 = 12u + (32752u & (_5497 >> 17u));
                                uint _5508 = _5507 + _5506;
                                uint _5512 = _5508 >> 2u;
                                float2 _5519 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_5452)).Load<uint>(_5512 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_5452)).Load<uint>((_5512 + 1u) * 4 + 0)));
                                uint _5534 = (_5480 + (asuint(_5470.y) << 2u)) + ((((asuint(_5519.x) << 2u) & 65536u) | (65535u & asuint(_5519.y))) << 1u);
                                uint _5535 = _5534 + (254u & (_5497 << 1u));
                                uint _5536 = 2147483644u & _5535;
                                uint _5542 = asuint(asfloat(view_shifts.Load<uint>((_5456 >> 2u) * 4 + 0)));
                                uint _5543 = _5536 + _5542;
                                uint _5551 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5452)).Load<uint>((min(_5543, 2147483584u) >> 2u) * 4 + 0)));
                                uint _5558 = _5534 + (254u & (_5497 >> 6u));
                                uint _5561 = 2147483644u & _5558;
                                uint _5566 = asuint(asfloat(view_shifts.Load<uint>((_5456 >> 2u) * 4 + 0)));
                                uint _5567 = _5561 + _5566;
                                uint _5575 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5452)).Load<uint>((min(_5567, 2147483584u) >> 2u) * 4 + 0)));
                                uint _5582 = _5534 + (254u & (_5497 >> 13u));
                                uint _5584 = 2147483644u & _5582;
                                uint _5590 = asuint(asfloat(view_shifts.Load<uint>((_5456 >> 2u) * 4 + 0)));
                                uint _5591 = _5584 + _5590;
                                uint _5599 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5452)).Load<uint>((min(_5591, 2147483584u) >> 2u) * 4 + 0)));
                                uint _5600 = _5385 + 108u;
                                uint _5615 = _5600 + shift_4_416;
                                uint _5627 = asuint(asfloat(raw_4_416.Load<uint>((_5615 >> 2u) * 4 + 0))) * 48u;
                                uint _5641 = _5627 + shift_4_1152;
                                uint _5660 = min(((asuint(asfloat(raw_4_416.Load<uint>((_5439 >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                uint _5661 = _5660;
                                uint _5665 = min((min(_5660, 2097151u) << 2u), 2147483584u);
                                uint _5670 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                uint _5671 = 12u + _5670;
                                uint _5679 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_5671 >> 2u) * 4 + 0)));
                                uint _5681 = _5679 >> 7u;
                                uint _5682 = 15u & _5679;
                                uint _5685 = 33554428u & _5681;
                                bool _5687 = 2u == _5682;
                                uint _5689 = ((60u & (_5679 >> 3u)) << 8u) >> 8u;
                                uint _5691 = (((1u == (1u & (_5535 >> 1u))) ? (_5551 >> 16u) : (65535u & _5551)) << 8u) >> 8u;
                                uint _5693 = (_5689 * _5691) + _5685;
                                uint _5715;
                                uint _5716;
                                if (_5687)
                                {
                                    uint _5698 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                    uint _5699 = _5693 + _5698;
                                    uint _5703 = _5699 >> 2u;
                                    float2 _5710 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>(_5703 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_5703 + 1u) * 4 + 0)));
                                    _5715 = asuint(_5710.x);
                                    _5716 = asuint(_5710.y);
                                }
                                else
                                {
                                    _5715 = _5681;
                                    _5716 = _5682;
                                }
                                uint _5771;
                                uint _5772;
                                uint _5773;
                                if (_5687)
                                {
                                    _5771 = _5715;
                                    _5772 = _5716;
                                    _5773 = _5372;
                                }
                                else
                                {
                                    uint _5721 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                    uint _5722 = 124u + _5721;
                                    float _5730 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_5722 >> 2u) * 4 + 0));
                                    uint _5735 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                    uint _5736 = _5693 + _5735;
                                    uint _5744 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_5736 >> 2u) * 4 + 0)));
                                    float _5749 = float(int(uint(int((_5744 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5751 = max(_5749, -1.0f);
                                    float _5758 = float(int(uint(int(((_5744 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5759 = max(_5758, -1.0f);
                                    float _5760 = _5751 * _5730;
                                    bool _5762 = _5730 == 0.0f;
                                    float _5766 = _5759 * _5730;
                                    _5771 = asuint(((_5751 == 0.0f) || _5762) ? 0.0f : _5760);
                                    _5772 = asuint(((_5759 == 0.0f) || _5762) ? 0.0f : _5766);
                                    _5773 = asuint(_5751);
                                }
                                uint _5775 = (((1u == (1u & (_5558 >> 1u))) ? (_5575 >> 16u) : (65535u & _5575)) << 8u) >> 8u;
                                uint _5777 = (_5689 * _5775) + _5685;
                                uint _5799;
                                uint _5800;
                                if (_5687)
                                {
                                    uint _5782 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                    uint _5783 = _5777 + _5782;
                                    uint _5787 = _5783 >> 2u;
                                    float2 _5794 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>(_5787 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_5787 + 1u) * 4 + 0)));
                                    _5799 = asuint(_5794.x);
                                    _5800 = asuint(_5794.y);
                                }
                                else
                                {
                                    _5799 = _5373;
                                    _5800 = _5374;
                                }
                                uint _5853;
                                uint _5854;
                                uint _5855;
                                if (_5687)
                                {
                                    _5853 = _5773;
                                    _5854 = _5799;
                                    _5855 = _5800;
                                }
                                else
                                {
                                    uint _5805 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                    uint _5806 = 124u + _5805;
                                    float _5813 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_5806 >> 2u) * 4 + 0));
                                    uint _5819 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                    uint _5820 = _5777 + _5819;
                                    uint _5828 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_5820 >> 2u) * 4 + 0)));
                                    float _5833 = float(int(uint(int((_5828 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5834 = max(_5833, -1.0f);
                                    float _5840 = float(int(uint(int(((_5828 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5841 = max(_5840, -1.0f);
                                    float _5842 = _5834 * _5813;
                                    bool _5844 = _5813 == 0.0f;
                                    float _5848 = _5841 * _5813;
                                    _5853 = asuint(_5813);
                                    _5854 = asuint(((_5834 == 0.0f) || _5844) ? 0.0f : _5842);
                                    _5855 = asuint(((_5841 == 0.0f) || _5844) ? 0.0f : _5848);
                                }
                                float _5858 = asfloat(_5854) + asfloat(_5771);
                                float _5861 = asfloat(_5855) + asfloat(_5772);
                                uint _5863 = (((1u == (1u & (_5582 >> 1u))) ? (_5599 >> 16u) : (65535u & _5599)) << 8u) >> 8u;
                                uint _5865 = (_5689 * _5863) + _5685;
                                uint _5887;
                                uint _5888;
                                if (_5687)
                                {
                                    uint _5870 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                    uint _5871 = _5865 + _5870;
                                    uint _5875 = _5871 >> 2u;
                                    float2 _5882 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>(_5875 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_5875 + 1u) * 4 + 0)));
                                    _5887 = asuint(_5882.x);
                                    _5888 = asuint(_5882.y);
                                }
                                else
                                {
                                    _5887 = _5777;
                                    _5888 = _5853;
                                }
                                uint _5940;
                                uint _5941;
                                if (_5687)
                                {
                                    _5940 = _5887;
                                    _5941 = _5888;
                                }
                                else
                                {
                                    uint _5893 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                    uint _5894 = 124u + _5893;
                                    float _5901 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_5894 >> 2u) * 4 + 0));
                                    uint _5906 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                    uint _5907 = _5865 + _5906;
                                    uint _5915 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_5907 >> 2u) * 4 + 0)));
                                    float _5920 = float(int(uint(int((_5915 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5921 = max(_5920, -1.0f);
                                    float _5927 = float(int(uint(int(((_5915 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _5928 = max(_5927, -1.0f);
                                    float _5929 = _5921 * _5901;
                                    bool _5931 = _5901 == 0.0f;
                                    float _5935 = _5928 * _5901;
                                    _5940 = asuint(((_5921 == 0.0f) || _5931) ? 0.0f : _5929);
                                    _5941 = asuint(((_5928 == 0.0f) || _5931) ? 0.0f : _5935);
                                }
                                uint _5942 = _5385 + 52u;
                                uint _5956 = _5942 + shift_4_416;
                                float _5973 = _5858 + asfloat(_5940);
                                float _5975 = _5861 + asfloat(_5941);
                                float _5976 = 0.3333333432674407958984375f * _5973;
                                float _5979 = 0.3333333432674407958984375f * _5975;
                                float4 _5991 = heap_Texture2D_float4(NonUniformResourceIndex(min(((asuint(asfloat(raw_4_416.Load<uint>((min(_5956, 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u))).SampleLevel(_63, float2((_5973 == 0.0f) ? 0.0f : _5976, (_5975 == 0.0f) ? 0.0f : _5979), 0.0f);
                                float _5993 = _5991.x;
                                float _5994 = _5991.y;
                                float _5995 = _5991.z;
                                uint _5996 = (65535u & asuint(asfloat(raw_4_1152.Load<uint>((min(((_5641 < shift_4_1152) ? _5627 : _5641), 2147483584u) >> 2u) * 4 + 0)))) * 8u;
                                uint slot_4_928 = asuint(asfloat(table_lists.Load<uint>(((_101 + 928u) >> 5u) << 2u)));
                                uint shift_4_928 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_928, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _6010 = _5996 + shift_4_928;
                                uint hslot_4_928 = min(slot_4_928, 999999u);
                                ByteAddressBuffer raw_4_928 = heap_ByteAddressBuffer(hslot_4_928);
                                float _6019 = asfloat(raw_4_928.Load<uint>((_6010 >> 2u) * 4 + 0));
                                uint _6052;
                                if (0.0f > _6019)
                                {
                                    uint _6022 = _5385 + 112u;
                                    uint _6037 = _6022 + shift_4_416;
                                    _6052 = asuint(spvUnpackHalf2x16(asuint(asfloat(raw_4_416.Load<uint>((_6037 >> 2u) * 4 + 0))) & 65535u).x);
                                }
                                else
                                {
                                    _6052 = asuint(_6019);
                                }
                                uint _6057 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                uint _6058 = 4u + _6057;
                                uint _6066 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_6058 >> 2u) * 4 + 0)));
                                uint _6070 = 33554428u & (_6066 >> 7u);
                                uint _6072 = ((60u & (_6066 >> 3u)) << 8u) >> 8u;
                                uint _6074 = (_6072 * _5691) + _6070;
                                uint _6079 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                uint _6080 = _6074 + _6079;
                                uint _6093 = (_6072 * _5775) + _6070;
                                uint _6098 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                uint _6099 = _6093 + _6098;
                                uint _6112 = (_6072 * _5863) + _6070;
                                uint _6117 = asuint(asfloat(view_shifts.Load<uint>((_5665 >> 2u) * 4 + 0)));
                                uint _6118 = _6112 + _6117;
                                uint _6127 = _5385 + 60u;
                                uint _6141 = _6127 + shift_4_416;
                                uint _6155 = asuint(asfloat(raw_4_416.Load<uint>((_6141 >> 2u) * 4 + 0))) << 5u;
                                uint _6159;
                                // The lane's own texture (on the console a waterfall loop over the wave's textures).
                                {
                                    uint _6160 = _6155;
                                    uint _6168_dummy_parameter;
                                    uint _6169 = spvTextureSize(heap_Texture1D_float4(NonUniformResourceIndex(min((_6160 >> 5u), 606782u))), 0u, _6168_dummy_parameter) - 1u;
                                    _6159 = ((_6169 << 30u) >> 30u) | (((_6169 >> 2u) & 16383u) << 2u);
                                }
                                uint _6197;
                                // The lane's own texture (on the console a waterfall loop over the wave's textures).
                                {
                                    uint _6184 = _6155;
                                    uint _6191;
                                    spvTextureSize(heap_Texture1D_float4(NonUniformResourceIndex(min((_6184 >> 5u), 606782u))), 0u, _6191);
                                    _6197 = ((2147487660u | ((_6191 - 1u) << 16u)) >> 12u) & 15u;
                                }
                                uint _6201 = (1u + ((_6159 << 16u) >> 16u)) >> (_6197 & 31u);
                                uint _6202 = _6201 & 7u;
                                uint _6204 = uint(asfloat(_6052));
                                uint _6209 = _6201 >> ((8u - _6202) & 31u);
                                float _6213 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_6080 >> 2u) * 4 + 0))) >> 16u) & 255u);
                                uint _6214 = ((_6204 >= _6209) ? (4294967295u + _6209) : _6204) * (256u >> (_6202 & 31u));
                                uint _6219 = min((_6155 >> 5u), 606782u);
                                float4 _6222 = heap_Texture1D_float4(NonUniformResourceIndex(_6219)).Load(int2(_6214 + uint(_6213), 0u));
                                float _6226 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_6099 >> 2u) * 4 + 0))) >> 16u) & 255u);
                                float4 _6229 = heap_Texture1D_float4(NonUniformResourceIndex(_6219)).Load(int2(_6214 + uint(_6226), 0u));
                                float _6233 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_5661)).Load<uint>((_6118 >> 2u) * 4 + 0))) >> 16u) & 255u);
                                float _6234 = _6229.y + _6222.y;
                                float _6235 = _6229.z + _6222.z;
                                float _6237 = _6229.x + _6222.x;
                                float4 _6239 = heap_Texture1D_float4(NonUniformResourceIndex(_6219)).Load(int2(_6214 + uint(_6233), 0u));
                                float _6243 = _6237 + _6239.x;
                                float _6244 = _6234 + _6239.y;
                                float _6245 = 0.3333333432674407958984375f * _5994;
                                float _6247 = (_5994 == 0.0f) ? 0.0f : _6245;
                                float _6248 = _6235 + _6239.z;
                                float _6249 = 0.3333333432674407958984375f * _5993;
                                float _6251 = (_5993 == 0.0f) ? 0.0f : _6249;
                                float _6252 = 0.3333333432674407958984375f * _5995;
                                float _6254 = (_5995 == 0.0f) ? 0.0f : _6252;
                                float _6255 = _6247 * _6244;
                                float _6261 = _6251 * _6243;
                                float _6267 = _6254 * _6248;
                                _8861 = asuint(((_6254 == 0.0f) || (_6248 == 0.0f)) ? 0.0f : _6267);
                                _8863 = asuint(((_6247 == 0.0f) || (_6244 == 0.0f)) ? 0.0f : _6255);
                                _8865 = asuint(((_6251 == 0.0f) || (_6243 == 0.0f)) ? 0.0f : _6261);
                            }
                            else
                            {
                                _8861 = 1065353216u;
                                _8863 = 1065353216u;
                                _8865 = 1065353216u;
                            }
                            _8862 = _8861;
                            _8864 = _8863;
                            _8866 = _8865;
                        }
                        else
                        {
                            _8862 = 1065353216u;
                            _8864 = 1065353216u;
                            _8866 = 1065353216u;
                        }
                        _6277 = 0u;
                        _6278 = _8862;
                        _6279 = _8864;
                        _6280 = _8866;
                        _6281 = 1176256512u;
                    }
                    else
                    {
                        _6277 = _5367;
                        _6278 = _5368;
                        _6279 = _5369;
                        _6280 = _5370;
                        _6281 = _5371;
                    }
                    uint _6309;
                    uint _6310;
                    uint _6311;
                    uint _6312;
                    uint _6313;
                    uint _6314;
                    if (_5375 || _5377)
                    {
                        _6309 = _6277;
                        _6310 = _6278;
                        _6311 = _6279;
                        _6312 = _6280;
                        _6313 = _4187;
                        _6314 = _6281;
                    }
                    else
                    {
                        uint _6298 = 1416u + shift_4_640;
                        uint _6306 = asuint(asfloat(raw_4_640.Load<uint>((_6298 >> 2u) * 4 + 0)));
                        _6309 = (_6306 * _6306) << 1u;
                        _6310 = 0u;
                        _6311 = 0u;
                        _6312 = 0u;
                        _6313 = 0u;
                        _6314 = 0u;
                    }
                    uint _6330 = 1416u + shift_4_640;
                    uint _6338 = asuint(asfloat(raw_4_640.Load<uint>((_6330 >> 2u) * 4 + 0)));
                    float _6348 = max(0.0322580635547637939453125f, asfloat(_6311));
                    float _6356 = max(0.0322580635547637939453125f, asfloat(_6312));
                    float _6364 = max(0.0322580635547637939453125f, asfloat(_6310));
                    float _6365 = 31.0f * _6348;
                    float _6369 = 31.0f * _6356;
                    float _6372 = 31.0f * _6364;
                    uint _6379 = (uint(_6365) << 5u) | uint(_6369);
                    uint _6399 = 255u & _6379;
                    uint _6403 = (((_6338 * _492) * _6338) + _312) + (_6338 * _318);
                    uint _6404 = 128u | ((((uint(_6372) << 10u) | _6379) >> 8u) & 127u);
                    uint _6408 = (_6403 << 2u) + (_6403 << 1u);
                    uint slot_5_320 = asuint(asfloat(table_lists.Load<uint>(((_100 + 320u) >> 5u) << 2u)));
                    uint hslot_5_320 = min(slot_5_320, 999999u);
                    RWBuffer<float4> rwbuf_5_320 = heap_RWBuffer_float4(hslot_5_320);
                    rwbuf_5_320[min(_6408, 134217727u)] = 0.0f.xxxx;
                    rwbuf_5_320[min((1u | _6408), 134217727u)] = 0.0f.xxxx;
                    rwbuf_5_320[min((2u + _6408), 134217727u)] = asfloat(_6399).xxxx;
                    rwbuf_5_320[min((3u + _6408), 134217727u)] = asfloat(_6404).xxxx;
                    rwbuf_5_320[min((4u + _6408), 134217727u)] = 0.0f.xxxx;
                    rwbuf_5_320[min((5u + _6408), 134217727u)] = 0.0f.xxxx;
                    _6428 = _6309;
                    _6429 = 0u;
                    _6430 = _6399;
                    _6431 = _6313;
                    _6432 = _6314;
                    _6433 = _6404;
                }
                uint _7151;
                uint _7152;
                uint _7153;
                bool _8825;
                if (_5375 || _5376)
                {
                    _7151 = _6428;
                    _7152 = _6429;
                    _7153 = _6432;
                    _8825 = true;
                }
                else
                {
                    uint _6435 = 16383u & _6433;
                    uint _6436 = _6435 * 116u;
                    uint _6450 = _6436 + shift_4_416;
                    if (4290772992u > asuint(asfloat(raw_4_416.Load<uint>((_6450 >> 2u) * 4 + 0))))
                    {
                        uint _6483 = _6435 * 4u;
                        uint slot_5_384 = asuint(asfloat(table_lists.Load<uint>(((_100 + 384u) >> 5u) << 2u)));
                        uint shift_5_384 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_5_384, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _6484 = _6483 + shift_5_384;
                        uint _6490;
                        uint hslot_5_384 = min(slot_5_384, 999999u);
                        RWByteAddressBuffer rwraw_5_384 = heap_RWByteAddressBuffer(hslot_5_384);
                        rwraw_5_384.InterlockedAdd((_6484 >> 2u) * 4 + 0, 1u, _6490);
                    }
                    uint _7090;
                    bool _8827;
                    if (0u == _4182)
                    {
                        _67[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                        bool _6531 = (((((!(isnan(_470) || isnan(_470))) && (!(isnan(_472) || isnan(_472)))) && (!(isnan(_474) || isnan(_474)))) && (!(isnan(_766) || isnan(_766)))) && (!(isnan(_776) || isnan(_776)))) && (!(isnan(_733) || isnan(_733)));
                        if (_6531)
                        {
                            RayDesc _23ident = {float3(_470, _472, _474), 0.0f, float3(_766, _776, _733), 10000.0f};
                            // Site 7 (console entry 0x77e8): structure view 2, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0xff; its candidate body runs in the Proceed() loop.
                            _6502.TraceRayInline(_54, 2u, 255u, _23ident);
                        }
                        uint _6536;
                        _6536 = 1176256512u;
                        uint _6537;
                        uint site7_count = 0u;
                        uint site7_cap = 0u;
                        for (;;)
                        {
                            bool _6539;
                            if (_6531)
                            {
                                bool _6538 = _6502.Proceed();
                                _6539 = _6538;
                            }
                            else
                            {
                                _6539 = false;
                            }
                            if (!(0u != uint(_6539)))
                            {
                                break;
                            }
                            // The title's stop (console 0x79a4-0x79ac): the count reaching 0xffffffff ends the walk
                            // with the cap flag all ones.
                            site7_count = site7_count + 1u;
                            if (site7_count == 4294967295u)
                            {
                                _6502.Abort();
                                site7_cap = 4294967295u;
                                break;
                            }
                            float _7136 = _6502.CandidateTriangleRayT();
                            bool _7137 = _6502.CandidateTriangleFrontFace();
                            uint _7139 = _7137 ? 254u : 255u;
                            uint _7142 = _6536 | asuint(_7136);
                            _6537 = (254u == _7139) ? asuint(((_7142 & 2147483647u) == 0u) ? asfloat(_7142) : min(asfloat(_6536), _7136)) : _6536;
                            if (_7139 != 254u)
                            {
                                _6502.CommitNonOpaqueTriangleHit();
                            }
                            _6536 = _6537;
                        }
                        uint _8857;
                        bool _10045;
                        {
                            bool _6545;
                            float _6546;
                            if (_6531)
                            {
                                uint _6542 = _6502.CommittedStatus();
                                float _6544 = _6502.CommittedRayT();
                                _6545 = _6542 == 1u;
                                _6546 = _6544;
                            }
                            else
                            {
                                _6545 = false;
                                _6546 = 0.0f;
                            }
                            uint _6548 = uint(_6545);
                            uint _6576;
                            // The walk's cap flag counts as a hit (0x7f70, 0x7f94).
                            if (!((4294967295u == site7_cap) || (0u != ((0u != _6548) ? ((4u > (4u & _6548)) ? 1u : 2u) : 0u))))
                            {
                                _6576 = 0u;
                            }
                            else
                            {
                                float _6557 = asfloat(_4201);
                                float _6558 = asfloat(_6536);
                                bool _6559 = _6557 > _6558;
                                float _6560 = asfloat(_6545 ? asuint(_6546) : 1176256512u);
                                bool _6561 = _6557 < _6560;
                                bool _6563 = _6559 ? (!_6561) : true;
                                float _6564 = (-0.100000001490116119384765625f) + _6557;
                                bool _6571 = (_6560 < _6558) && (_6560 >= asfloat(_6563 ? asuint(_6564) : _6548));
                                _6576 = _6563 ? ((_6559 ? (_6561 ? false : _6571) : _6571) ? 4294967295u : 0u) : 4294967295u;
                            }
                            bool _6577 = 4294967295u == _6576;
                            uint _7061;
                            if (_6577)
                            {
                                _7061 = uint(_6577);
                            }
                            else
                            {
                                uint _6579 = _6436 + 4u;
                                uint _6593 = _6579 + shift_4_416;
                                uint _7058;
                                if (1u == (1u & (asuint(asfloat(raw_4_416.Load<uint>((_6593 >> 2u) * 4 + 0))) >> 10u)))
                                {
                                    uint _6648 = ((32767u & _4184) * 64u) + 48u;
                                    uint slot_5_160 = asuint(asfloat(table_lists.Load<uint>(((_100 + 160u) >> 5u) << 2u)));
                                    uint shift_5_160 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_5_160, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _6649 = _6648 + shift_5_160;
                                    uint hslot_5_160 = min(slot_5_160, 999999u);
                                    ByteAddressBuffer raw_5_160 = heap_ByteAddressBuffer(hslot_5_160);
                                    uint _6659 = (asuint(asfloat(raw_5_160.Load<uint>((_6649 >> 2u) * 4 + 0))) >> 10u) & 8191u;
                                    uint _6661 = _6659 * 68u;
                                    uint _6663 = _6661 + 20u;
                                    uint slot_4_32 = asuint(asfloat(table_lists.Load<uint>(((_101 + 32u) >> 5u) << 2u)));
                                    uint shift_4_32 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_32, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _6664 = _6663 + shift_4_32;
                                    uint hslot_4_32 = min(slot_4_32, 999999u);
                                    ByteAddressBuffer raw_4_32 = heap_ByteAddressBuffer(hslot_4_32);
                                    uint _6672 = asuint(asfloat(raw_4_32.Load<uint>((_6664 >> 2u) * 4 + 0)));
                                    uint _6673 = _6661 + 48u;
                                    uint _6674 = _6673 + shift_4_32;
                                    uint _6682 = asuint(asfloat(raw_4_32.Load<uint>((_6674 >> 2u) * 4 + 0)));
                                    bool _6683 = int(4294967295u) < int(_6672);
                                    bool _6684 = 0u != _6682;
                                    uint _7026;
                                    uint _7027;
                                    if (_6683 ? (!_6684) : true)
                                    {
                                        _7026 = _6682;
                                        _7027 = _6659;
                                    }
                                    else
                                    {
                                        uint _6687 = _6436 + 12u;
                                        uint _6701 = _6687 + shift_4_416;
                                        uint _6712 = _6436 + 16u;
                                        uint _6713 = _6712 + shift_4_416;
                                        uint _6733 = min(((asuint(asfloat(raw_4_416.Load<uint>((_6701 >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                        uint _6734 = _6733;
                                        uint _6738 = min((min(_6733, 2097151u) << 2u), 2147483584u);
                                        uint _6745 = asuint(asfloat(view_shifts.Load<uint>((_6738 >> 2u) * 4 + 0))) >> 2u;
                                        float2 _6752 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_6734)).Load<uint>(_6745 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_6734)).Load<uint>((_6745 + 1u) * 4 + 0)));
                                        uint _6759 = ((asuint(_6752.x) << 4u) & 2097136u) | 12u;
                                        uint _6761 = (_4183 << 2u) + _6759;
                                        uint _6766 = asuint(asfloat(view_shifts.Load<uint>((_6738 >> 2u) * 4 + 0)));
                                        uint _6767 = _6761 + _6766;
                                        uint _6775 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_6734)).Load<uint>((min(((_6767 < _6766) ? _6761 : _6767), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _6782 = asuint(asfloat(view_shifts.Load<uint>((_6738 >> 2u) * 4 + 0)));
                                        uint _6783 = 12u + (32752u & (_6775 >> 17u));
                                        uint _6784 = _6783 + _6782;
                                        uint _6788 = _6784 >> 2u;
                                        float2 _6795 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_6734)).Load<uint>(_6788 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_6734)).Load<uint>((_6788 + 1u) * 4 + 0)));
                                        uint _6810 = (((asuint(_6752.y) << 2u) + _6759) + (254u & (_6775 << 1u))) + ((((asuint(_6795.x) << 2u) & 65536u) | (65535u & asuint(_6795.y))) << 1u);
                                        uint _6811 = 2147483644u & _6810;
                                        uint _6816 = asuint(asfloat(view_shifts.Load<uint>((_6738 >> 2u) * 4 + 0)));
                                        uint _6817 = _6811 + _6816;
                                        uint _6825 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_6734)).Load<uint>((min(_6817, 2147483584u) >> 2u) * 4 + 0)));
                                        uint _6827 = (_6672 * 48u) + 12u;
                                        uint _6841 = _6827 + shift_4_1152;
                                        uint _6864 = min(((asuint(asfloat(raw_4_416.Load<uint>((_6713 >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                        uint _6865 = _6864;
                                        uint _6869 = min((min(_6864, 2097151u) << 2u), 2147483584u);
                                        uint _6874 = asuint(asfloat(view_shifts.Load<uint>((_6869 >> 2u) * 4 + 0)));
                                        uint _6875 = 4u + _6874;
                                        uint _6883 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_6865)).Load<uint>((_6875 >> 2u) * 4 + 0)));
                                        uint _6893 = ((((60u & (_6883 >> 3u)) << 8u) >> 8u) * ((((_6683 && (_6684 && (1u == (1u & (_6810 >> 1u))))) ? (_6825 >> 16u) : (65535u & _6825)) << 8u) >> 8u)) + (33554428u & (_6883 >> 7u));
                                        uint _6898 = asuint(asfloat(view_shifts.Load<uint>((_6869 >> 2u) * 4 + 0)));
                                        uint _6899 = _6893 + _6898;
                                        uint _6914 = min(((_6682 << 5u) >> 5u), 606782u);
                                        uint _6915 = _6914;
                                        uint _6919 = min((min(_6914, 2097151u) << 2u), 2147483584u);
                                        uint _6924 = asuint(asfloat(view_shifts.Load<uint>((_6919 >> 2u) * 4 + 0)));
                                        uint _6930 = uint(float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_6865)).Load<uint>((_6899 >> 2u) * 4 + 0))) >> 24u) & 255u)) * asuint(asfloat(view_strides.Load<uint>((_6919 >> 2u) * 4 + 0)));
                                        uint _6931 = _6930 + _6924;
                                        uint _6939 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_6915)).Load<uint>((min(((_6931 < _6924) ? _6930 : _6931), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _6941 = ((asuint(asfloat(raw_4_1152.Load<uint>((min(((_6841 < shift_4_1152) ? _6827 : _6841), 2147483584u) >> 2u) * 4 + 0))) >> 16u) * 32u) + 24u;
                                        uint slot_4_192 = asuint(asfloat(table_lists.Load<uint>(((_101 + 192u) >> 5u) << 2u)));
                                        uint shift_4_192 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_192, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _6955 = _6941 + shift_4_192;
                                        uint _6975 = asuint(asfloat(view_shifts.Load<uint>((_6919 >> 2u) * 4 + 0)));
                                        uint _6981 = 256u * asuint(asfloat(view_strides.Load<uint>((_6919 >> 2u) * 4 + 0)));
                                        uint _6982 = _6981 + _6975;
                                        uint _6994 = ((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_6915)).Load<uint>((min(((_6982 < _6975) ? _6981 : _6982), 2147483584u) >> 2u) * 4 + 0))) + ((_6683 && (_6684 && (256u > _6939))) ? _6939 : 0u)) * 100u) + 48u;
                                        uint slot_4_1088 = asuint(asfloat(table_lists.Load<uint>(((_101 + 1088u) >> 5u) << 2u)));
                                        uint shift_4_1088 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_4_1088, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _7008 = _6994 + shift_4_1088;
                                        uint hslot_4_1088 = min(slot_4_1088, 999999u);
                                        ByteAddressBuffer raw_4_1088 = heap_ByteAddressBuffer(hslot_4_1088);
                                        uint hslot_4_192 = min(slot_4_192, 999999u);
                                        ByteAddressBuffer raw_4_192 = heap_ByteAddressBuffer(hslot_4_192);
                                        _7026 = (_6683 && (_6684 && (1u == (1u & ((asuint(asfloat(raw_4_192.Load<uint>((_6955 >> 2u) * 4 + 0))) >> 17u) & (asuint(asfloat(raw_4_1088.Load<uint>((min(((_7008 < shift_4_1088) ? _6994 : _7008), 2147483584u) >> 2u) * 4 + 0))) >> 3u)))))) ? 4294967295u : 0u;
                                        _7027 = 256u;
                                    }
                                    uint _8858;
                                    if (_6683 && _6684)
                                    {
                                        _8858 = _7026;
                                    }
                                    else
                                    {
                                        uint _7030 = (_7027 * 68u) + 8u;
                                        uint _7044 = _7030 + shift_4_32;
                                        bool _7054 = 0.0f < asfloat(raw_4_32.Load<uint>((_7044 >> 2u) * 4 + 0));
                                        _8858 = (_6683 ? (_6684 ? false : _7054) : _7054) ? 4294967295u : 0u;
                                    }
                                    _7058 = _8858;
                                }
                                else
                                {
                                    _7058 = 0u;
                                }
                                _7061 = uint(4294967295u == _7058);
                            }
                            uint _8856;
                            if (0u != _7061)
                            {
                                uint _7082 = _492 * 4u;
                                uint slot_5_352 = asuint(asfloat(table_lists.Load<uint>(((_100 + 352u) >> 5u) << 2u)));
                                uint shift_5_352 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_5_352, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _7083 = _7082 + shift_5_352;
                                uint _7089;
                                uint hslot_5_352 = min(slot_5_352, 999999u);
                                RWByteAddressBuffer rwraw_5_352 = heap_RWByteAddressBuffer(hslot_5_352);
                                rwraw_5_352.InterlockedAdd((min(((_7083 < shift_5_352) ? _7082 : _7083), 2147483584u) >> 2u) * 4 + 0, 1u, _7089);
                                _8856 = _7061;
                            }
                            else
                            {
                                _8856 = 0u;
                            }
                            _8857 = _8856;
                            _10045 = true;
                        }
                        _7090 = _8857;
                        _8827 = _10045;
                    }
                    else
                    {
                        _7090 = 0u;
                        _8827 = true;
                    }
                    uint _8853;
                    uint _8854;
                    uint _8855;
                    bool _10043;
                    if (_8827)
                    {
                        uint _7106 = 1416u + shift_4_640;
                        uint _7114 = asuint(asfloat(raw_4_640.Load<uint>((_7106 >> 2u) * 4 + 0)));
                        uint slot_5_448 = asuint(asfloat(table_lists.Load<uint>(((_100 + 448u) >> 5u) << 2u)));
                        uint hslot_5_448 = min(slot_5_448, 999999u);
                        RWBuffer<float4> rwbuf_5_448 = heap_RWBuffer_float4(hslot_5_448);
                        rwbuf_5_448[min((((_7114 * _318) + _312) + ((_7114 * _492) * _7114)), 134217727u)] = asfloat(_6430).xxxx;
                        _8853 = 1u;
                        _8854 = _7090;
                        _8855 = _4201;
                        _10043 = true;
                    }
                    else
                    {
                        _8853 = _571;
                        _8854 = _571;
                        _8855 = _571;
                        _10043 = false;
                    }
                    _7151 = _8853;
                    _7152 = _8854;
                    _7153 = _8855;
                    _8825 = _10043;
                }
                if (_8825)
                {
                    uint _7154 = WaveActiveSum(_7151);
                    if (!((_7154 != 0u) ? (!(firstbitlow(WaveActiveBallot(true).x) == countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)))) : true))
                    {
                        uint _7189 = _492 * 4u;
                        uint slot_5_288 = asuint(asfloat(table_lists.Load<uint>(((_100 + 288u) >> 5u) << 2u)));
                        uint shift_5_288 = asuint(asfloat(view_shifts.Load<uint>((min((min(slot_5_288, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _7190 = _7189 + shift_5_288;
                        uint _7196;
                        uint hslot_5_288 = min(slot_5_288, 999999u);
                        RWByteAddressBuffer rwraw_5_288 = heap_RWByteAddressBuffer(hslot_5_288);
                        rwraw_5_288.InterlockedAdd((min(((_7190 < shift_5_288) ? _7189 : _7190), 2147483584u) >> 2u) * 4 + 0, _7154, _7196);
                    }
                    uint _7212 = 1416u + shift_4_640;
                    uint _7220 = asuint(asfloat(raw_4_640.Load<uint>((_7212 >> 2u) * 4 + 0)));
                    uint _7221 = _7220 + 2u;
                    uint _7222 = _7221 * (_492 & 127u);
                    uint _7223 = _7221 * (_492 >> 7u);
                    uint _7224 = _7222 + 1u;
                    uint _7225 = _7223 + 1u;
                    float _7228 = asfloat(_7153);
                    uint slot_5_480 = asuint(asfloat(table_lists.Load<uint>(((_100 + 480u) >> 5u) << 2u)));
                    uint hslot_5_480 = min(slot_5_480, 999999u);
                    RWTexture2D<float4> rwtex_5_480 = heap_RWTexture2D_float4(hslot_5_480);
                    rwtex_5_480[uint2(_7224 + _312, _7225 + _318)] = float4(_7228, 0.0f, 0.0f, 0.0f);
                    if (0u == _312)
                    {
                        uint _7241 = _7220 + _7225;
                        rwtex_5_480[uint2(_7222, (~_318) + _7241)] = float4(_7228, 0.0f, 0.0f, 0.0f);
                        if (0u == _318)
                        {
                            rwtex_5_480[uint2(_7220 + _7224, _7241)] = float4(_7228, 0.0f, 0.0f, 0.0f);
                        }
                        if ((_7220 + 4294967295u) == _318)
                        {
                            rwtex_5_480[uint2(_7220 + _7224, _7223)] = float4(_7228, 0.0f, 0.0f, 0.0f);
                        }
                    }
                    bool _7279 = 0u == _318;
                    if (_7279)
                    {
                        rwtex_5_480[uint2((~_312) + (_7220 + _7224), _7223)] = float4(_7228, 0.0f, 0.0f, 0.0f);
                    }
                    uint _7293 = _7220 + 4294967295u;
                    if (_7293 == _312)
                    {
                        uint _7295 = _7220 + _7225;
                        rwtex_5_480[uint2(_7220 + _7224, (~_318) + _7295)] = float4(_7228, 0.0f, 0.0f, 0.0f);
                        if (_7293 == _318)
                        {
                            rwtex_5_480[uint2(_7222, _7223)] = float4(_7228, 0.0f, 0.0f, 0.0f);
                        }
                        if (_7279)
                        {
                            rwtex_5_480[uint2(_7222, _7295)] = float4(_7228, 0.0f, 0.0f, 0.0f);
                        }
                    }
                    if (_7293 == _318)
                    {
                        rwtex_5_480[uint2((~_312) + (_7220 + _7224), _7220 + _7225)] = float4(_7228, 0.0f, 0.0f, 0.0f);
                    }
                    bool _7345 = 0u != _4202;
                    bool _7346 = 0u != _6431;
                    uint _7892;
                    bool _8831;
                    if (_7345 ? (!_7346) : true)
                    {
                        _7892 = _475;
                        _8831 = true;
                    }
                    else
                    {
                        uint _7364 = 1588u + shift_4_640;
                        uint _7372 = 1592u + shift_4_640;
                        uint _7380 = 1596u + shift_4_640;
                        uint _7388 = 1600u + shift_4_640;
                        float _7395 = asfloat(raw_4_640.Load<uint>((_7388 >> 2u) * 4 + 0));
                        uint _7396 = 1680u + shift_4_640;
                        float _7404 = asfloat(_4201);
                        float _7408 = mad(-0.25f, _766, mad(_7404, _766, _470));
                        float _7409 = mad(-0.25f, _776, mad(_7404, _776, _472));
                        float _7410 = mad(-0.25f, _733, mad(_7404, _733, _474));
                        uint _7413 = asuint(mad(_7395, _7408, asfloat(raw_4_640.Load<uint>((_7364 >> 2u) * 4 + 0))));
                        uint _7415 = asuint(mad(_7395, _7409, asfloat(raw_4_640.Load<uint>((_7372 >> 2u) * 4 + 0))));
                        uint _7417 = asuint(mad(asfloat(raw_4_640.Load<uint>((_7396 >> 2u) * 4 + 0)), _7410, asfloat(raw_4_640.Load<uint>((_7380 >> 2u) * 4 + 0))));
                        uint _7420;
                        _7420 = 0u;
                        bool _8833;
                        uint _7418 = 0u;
                        uint _7422 = _7417;
                        uint _7424 = _7415;
                        uint _7426 = _7413;
                        float _7428;
                        float _7431;
                        float _7434;
                        uint _7437;
                        uint _7438;
                        uint _7439;
                        bool _7442;
                        for (;;)
                        {
                            _7428 = asfloat(_7426);
                            _7431 = asfloat(_7424);
                            _7434 = asfloat(_7422);
                            _7437 = 2147483647u & _7426;
                            _7438 = 2147483647u & _7424;
                            _7439 = 2147483647u & _7422;
                            _7442 = (abs(_7428) >= 1.0f) ? false : ((abs(_7431) >= 1.0f) ? false : (!(abs(_7434) >= 1.0f)));
                            uint _7470;
                            if (_7442)
                            {
                                _7470 = 0u;
                            }
                            else
                            {
                                uint _7458 = 1840u + shift_4_640;
                                _7470 = ((asuint(asfloat(raw_4_640.Load<uint>((_7458 >> 2u) * 4 + 0))) + 4294967295u) > _7420) ? 4294967295u : 0u;
                            }
                            if (4294967295u == _7470)
                            {
                                uint _7421 = _7420 + 1u;
                                uint _7827 = _7421 << 4u;
                                uint _7828 = _7827 + 1588u;
                                uint _7829 = _7827 + 1680u;
                                uint _7845 = _7828 + shift_4_640;
                                uint _7853 = _7828 + 4u;
                                uint _7854 = _7853 + shift_4_640;
                                uint _7862 = _7828 + 8u;
                                uint _7863 = _7862 + shift_4_640;
                                uint _7871 = _7828 + 12u;
                                uint _7872 = _7871 + shift_4_640;
                                float _7879 = asfloat(raw_4_640.Load<uint>((min(((_7872 < shift_4_640) ? _7871 : _7872), 2147483584u) >> 2u) * 4 + 0));
                                uint _7880 = _7829 + shift_4_640;
                                uint _7419 = _7418 + 1u;
                                if (_7419 < 4096u)
                                {
                                    _7418 = _7419;
                                    _7420 = _7421;
                                    _7422 = asuint(mad(asfloat(raw_4_640.Load<uint>((min(((_7880 < shift_4_640) ? _7829 : _7880), 2147483584u) >> 2u) * 4 + 0)), _7410, asfloat(raw_4_640.Load<uint>((min(((_7863 < shift_4_640) ? _7862 : _7863), 2147483584u) >> 2u) * 4 + 0))));
                                    _7424 = asuint(mad(_7879, _7409, asfloat(raw_4_640.Load<uint>((min(((_7854 < shift_4_640) ? _7853 : _7854), 2147483584u) >> 2u) * 4 + 0))));
                                    _7426 = asuint(mad(_7879, _7408, asfloat(raw_4_640.Load<uint>((min(((_7845 < shift_4_640) ? _7828 : _7845), 2147483584u) >> 2u) * 4 + 0))));
                                    continue;
                                }
                                else
                                {
                                    _8833 = false;
                                    break;
                                }
                            }
                            else
                            {
                                _8833 = true;
                                break;
                            }
                        }
                        uint _8836;
                        bool _10048;
                        if (_8833)
                        {
                            uint _8835;
                            if ((1.0f < asfloat(_7437)) || ((1.0f < asfloat(_7438)) || (1.0f < asfloat(_7439))))
                            {
                                _8835 = asuint(_7410);
                            }
                            else
                            {
                                uint _7495 = 1420u + shift_4_640;
                                uint _7503 = asuint(asfloat(raw_4_640.Load<uint>((_7495 >> 2u) * 4 + 0)));
                                uint _7504 = 1424u + shift_4_640;
                                uint _7512 = asuint(asfloat(raw_4_640.Load<uint>((_7504 >> 2u) * 4 + 0)));
                                float _7513 = mad(_7434, 0.5f, 0.5f);
                                float _7514 = mad(_7428, 0.5f, 0.5f);
                                float _7515 = float(_7512);
                                float _7516 = float(_7503);
                                float _7518 = _7515 * _7513;
                                float _7522 = ((_7515 == 0.0f) || (_7513 == 0.0f)) ? 0.0f : _7518;
                                float _7523 = mad(_7431, 0.5f, 0.5f);
                                uint _7525 = uint(int(mad(_7515, _7513, -0.5f)));
                                float _7527 = _7516 * _7523;
                                bool _7528 = _7516 == 0.0f;
                                float _7531 = (_7528 || (_7523 == 0.0f)) ? 0.0f : _7527;
                                uint _7532 = uint(int(mad(_7516, _7514, -0.5f)));
                                float _7533 = _7516 * _7514;
                                float _7536 = (_7528 || (_7514 == 0.0f)) ? 0.0f : _7533;
                                uint _7537 = uint(int(mad(_7516, _7523, -0.5f)));
                                uint _7743;
                                uint _7543;
                                uint _7545;
                                uint _7547;
                                uint _7549;
                                uint _7538 = 0u;
                                uint _7540 = 0u;
                                uint _7542 = 4294967295u;
                                uint _7544 = 4294967295u;
                                uint _7546 = 4294967295u;
                                uint _7548 = 0u;
                                bool _7551;
                                uint _7552;
                                bool _7553;
                                bool _7554;
                                bool _7556;
                                for (;;)
                                {
                                    _7551 = _7503 <= _7537;
                                    _7552 = (_7540 >> 2u) + _7532;
                                    _7553 = _7512 <= _7525;
                                    _7554 = _7503 <= _7552;
                                    _7556 = _7551 || (_7553 || _7554);
                                    uint _7612;
                                    uint _7613;
                                    uint _7614;
                                    uint _7615;
                                    if (_7556)
                                    {
                                        _7612 = _7542;
                                        _7613 = _7544;
                                        _7614 = _7546;
                                        _7615 = _7548;
                                    }
                                    else
                                    {
                                        uint _8849;
                                        uint _8850;
                                        uint _8851;
                                        uint _8852;
                                        if (int(4294967295u) < int((_7525 | _7552) | _7537))
                                        {
                                            float _7561 = 0.5f - _7531;
                                            float _7563 = 0.5f - _7536;
                                            float _7564 = 0.5f - _7522;
                                            float _7565 = _7561 + float(int(_7537));
                                            float _7567 = _7563 + float(int(_7552));
                                            float _7568 = _7565 * _7565;
                                            bool _7569 = _7565 == 0.0f;
                                            float _7571 = _7564 + float(int(_7525));
                                            float _7574 = rsqrt(mad(_7571, _7571, mad(_7567, _7567, _7569 ? 0.0f : _7568)));
                                            float _7575 = _7574 * _7565;
                                            bool _7576 = _7574 == 0.0f;
                                            float _7578 = (_7576 || _7569) ? 0.0f : _7575;
                                            float _7579 = _7574 * _7567;
                                            float _7583 = _7574 * _7571;
                                            float _7587 = (-0.0f) - _776;
                                            float _7588 = _7587 * _7578;
                                            float _7593 = (-0.0f) - _766;
                                            float _7595 = (-0.0f) - _733;
                                            float _7597 = clamp(mad((_7576 || (_7571 == 0.0f)) ? 0.0f : _7583, _7595, mad(_7593, (_7576 || (_7567 == 0.0f)) ? 0.0f : _7579, ((_7587 == 0.0f) || (_7578 == 0.0f)) ? 0.0f : _7588)), 0.0f, 1.0f);
                                            uint _7598 = asuint(_7597);
                                            float _7599 = asfloat(_7548);
                                            bool _7600 = _7597 > _7599;
                                            _8849 = _7600 ? _7525 : _7542;
                                            _8850 = _7600 ? _7537 : _7544;
                                            _8851 = _7600 ? _7552 : _7546;
                                            _8852 = asuint((((_7598 | _7548) & 2147483647u) == 0u) ? asfloat(_7598 & _7548) : max(_7597, _7599));
                                        }
                                        else
                                        {
                                            _8849 = _7542;
                                            _8850 = _7544;
                                            _8851 = _7546;
                                            _8852 = _7548;
                                        }
                                        _7612 = _8849;
                                        _7613 = _8850;
                                        _7614 = _8851;
                                        _7615 = _8852;
                                    }
                                    uint _7616 = 1u + _7525;
                                    bool _7617 = _7512 <= _7616;
                                    uint _7675;
                                    uint _7676;
                                    uint _7677;
                                    uint _7678;
                                    if (_7551 || (_7554 || _7617))
                                    {
                                        _7675 = _7612;
                                        _7676 = _7613;
                                        _7677 = _7614;
                                        _7678 = _7615;
                                    }
                                    else
                                    {
                                        uint _8845;
                                        uint _8846;
                                        uint _8847;
                                        uint _8848;
                                        if (int(4294967295u) < int((_7616 | _7552) | _7537))
                                        {
                                            float _7624 = 0.5f - _7531;
                                            float _7626 = 0.5f - _7536;
                                            float _7627 = 0.5f - _7522;
                                            float _7628 = _7624 + float(int(_7537));
                                            float _7630 = _7626 + float(int(_7552));
                                            float _7631 = _7628 * _7628;
                                            bool _7632 = _7628 == 0.0f;
                                            float _7634 = _7627 + float(int(_7616));
                                            float _7637 = rsqrt(mad(_7634, _7634, mad(_7630, _7630, _7632 ? 0.0f : _7631)));
                                            float _7638 = _7637 * _7628;
                                            bool _7639 = _7637 == 0.0f;
                                            float _7641 = (_7639 || _7632) ? 0.0f : _7638;
                                            float _7642 = _7637 * _7630;
                                            float _7646 = _7637 * _7634;
                                            float _7650 = (-0.0f) - _776;
                                            float _7651 = _7650 * _7641;
                                            float _7656 = (-0.0f) - _766;
                                            float _7658 = (-0.0f) - _733;
                                            float _7660 = clamp(mad((_7639 || (_7634 == 0.0f)) ? 0.0f : _7646, _7658, mad(_7656, (_7639 || (_7630 == 0.0f)) ? 0.0f : _7642, ((_7650 == 0.0f) || (_7641 == 0.0f)) ? 0.0f : _7651)), 0.0f, 1.0f);
                                            uint _7661 = asuint(_7660);
                                            float _7662 = asfloat(_7615);
                                            bool _7663 = _7660 > _7662;
                                            _8845 = _7663 ? _7616 : _7612;
                                            _8846 = _7663 ? _7537 : _7613;
                                            _8847 = _7663 ? _7552 : _7614;
                                            _8848 = asuint((((_7661 | _7615) & 2147483647u) == 0u) ? asfloat(_7661 & _7615) : max(_7660, _7662));
                                        }
                                        else
                                        {
                                            _8845 = _7612;
                                            _8846 = _7613;
                                            _8847 = _7614;
                                            _8848 = _7615;
                                        }
                                        _7675 = _8845;
                                        _7676 = _8846;
                                        _7677 = _8847;
                                        _7678 = _8848;
                                    }
                                    uint _7679 = 1u + _7537;
                                    bool _7681 = _7503 <= _7679;
                                    uint _7739;
                                    uint _7740;
                                    uint _7741;
                                    uint _7742;
                                    if (_7553 || (_7554 || _7681))
                                    {
                                        _7739 = _7675;
                                        _7740 = _7676;
                                        _7741 = _7677;
                                        _7742 = _7678;
                                    }
                                    else
                                    {
                                        uint _8841;
                                        uint _8842;
                                        uint _8843;
                                        uint _8844;
                                        if (int(4294967295u) < int((_7525 | _7552) | _7679))
                                        {
                                            float _7688 = 0.5f - _7531;
                                            float _7690 = 0.5f - _7536;
                                            float _7691 = 0.5f - _7522;
                                            float _7692 = _7688 + float(int(_7679));
                                            float _7694 = _7690 + float(int(_7552));
                                            float _7695 = _7692 * _7692;
                                            bool _7696 = _7692 == 0.0f;
                                            float _7698 = _7691 + float(int(_7525));
                                            float _7701 = rsqrt(mad(_7698, _7698, mad(_7694, _7694, _7696 ? 0.0f : _7695)));
                                            float _7702 = _7701 * _7692;
                                            bool _7703 = _7701 == 0.0f;
                                            float _7705 = (_7703 || _7696) ? 0.0f : _7702;
                                            float _7706 = _7701 * _7694;
                                            float _7710 = _7701 * _7698;
                                            float _7714 = (-0.0f) - _776;
                                            float _7715 = _7714 * _7705;
                                            float _7720 = (-0.0f) - _766;
                                            float _7722 = (-0.0f) - _733;
                                            float _7724 = clamp(mad((_7703 || (_7698 == 0.0f)) ? 0.0f : _7710, _7722, mad(_7720, (_7703 || (_7694 == 0.0f)) ? 0.0f : _7706, ((_7714 == 0.0f) || (_7705 == 0.0f)) ? 0.0f : _7715)), 0.0f, 1.0f);
                                            uint _7725 = asuint(_7724);
                                            float _7726 = asfloat(_7678);
                                            bool _7727 = _7724 > _7726;
                                            _8841 = _7727 ? _7525 : _7675;
                                            _8842 = _7727 ? _7679 : _7676;
                                            _8843 = _7727 ? _7552 : _7677;
                                            _8844 = asuint((((_7725 | _7678) & 2147483647u) == 0u) ? asfloat(_7725 & _7678) : max(_7724, _7726));
                                        }
                                        else
                                        {
                                            _8841 = _7675;
                                            _8842 = _7676;
                                            _8843 = _7677;
                                            _8844 = _7678;
                                        }
                                        _7739 = _8841;
                                        _7740 = _8842;
                                        _7741 = _8843;
                                        _7742 = _8844;
                                    }
                                    _7743 = (_7540 + 1u) + 1u;
                                    if (_7554 || (_7617 || _7681))
                                    {
                                        _7543 = _7739;
                                        _7545 = _7740;
                                        _7547 = _7741;
                                        _7549 = _7742;
                                    }
                                    else
                                    {
                                        uint _8837;
                                        uint _8838;
                                        uint _8839;
                                        uint _8840;
                                        if (int(4294967295u) < int((_7616 | _7552) | _7679))
                                        {
                                            float _7750 = 0.5f - _7531;
                                            float _7752 = 0.5f - _7536;
                                            float _7753 = 0.5f - _7522;
                                            float _7754 = _7750 + float(int(_7679));
                                            float _7756 = _7752 + float(int(_7552));
                                            float _7757 = _7754 * _7754;
                                            bool _7758 = _7754 == 0.0f;
                                            float _7760 = _7753 + float(int(_7616));
                                            float _7763 = rsqrt(mad(_7760, _7760, mad(_7756, _7756, _7758 ? 0.0f : _7757)));
                                            float _7764 = _7763 * _7754;
                                            bool _7765 = _7763 == 0.0f;
                                            float _7767 = (_7765 || _7758) ? 0.0f : _7764;
                                            float _7768 = _7763 * _7756;
                                            float _7772 = _7763 * _7760;
                                            float _7776 = (-0.0f) - _776;
                                            float _7777 = _7776 * _7767;
                                            float _7782 = (-0.0f) - _766;
                                            float _7784 = (-0.0f) - _733;
                                            float _7786 = clamp(mad((_7765 || (_7760 == 0.0f)) ? 0.0f : _7772, _7784, mad(_7782, (_7765 || (_7756 == 0.0f)) ? 0.0f : _7768, ((_7776 == 0.0f) || (_7767 == 0.0f)) ? 0.0f : _7777)), 0.0f, 1.0f);
                                            uint _7787 = asuint(_7786);
                                            float _7788 = asfloat(_7742);
                                            bool _7789 = _7786 > _7788;
                                            _8837 = _7789 ? _7616 : _7739;
                                            _8838 = _7789 ? _7679 : _7740;
                                            _8839 = _7789 ? _7552 : _7741;
                                            _8840 = asuint((((_7787 | _7742) & 2147483647u) == 0u) ? asfloat(_7787 & _7742) : max(_7786, _7788));
                                        }
                                        else
                                        {
                                            _8837 = _7739;
                                            _8838 = _7740;
                                            _8839 = _7741;
                                            _8840 = _7742;
                                        }
                                        _7543 = _8837;
                                        _7545 = _8838;
                                        _7547 = _8839;
                                        _7549 = _8840;
                                    }
                                    uint _7541 = (_7743 + 1u) + 1u;
                                    uint _7539 = _7538 + 1u;
                                    if ((_7541 == 8u) || (_7539 >= 4096u))
                                    {
                                        break;
                                    }
                                    else
                                    {
                                        _7538 = _7539;
                                        _7540 = _7541;
                                        _7542 = _7543;
                                        _7544 = _7545;
                                        _7546 = _7547;
                                        _7548 = _7549;
                                        continue;
                                    }
                                }
                                uint _8834;
                                if (4294967295u != _7547)
                                {
                                    uint _7810 = (_7512 * _7547) * _7503;
                                    rwbuf_5_256[min((((_7543 + (((_7503 * uint(float(_7420))) * _7503) * _7512)) + (_7512 * _7545)) + _7810), 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                                    _8834 = _7810;
                                }
                                else
                                {
                                    _8834 = _7547;
                                }
                                _8835 = _8834;
                            }
                            _8836 = _8835;
                            _10048 = true;
                        }
                        else
                        {
                            _8836 = _571;
                            _10048 = false;
                        }
                        _7892 = _8836;
                        _8831 = _10048;
                    }
                    if (_8831)
                    {
                        float _7893 = asfloat(_4186);
                        float _7894 = 2047.0f * _7893;
                        uint _7908 = _4201 & 2147483647u;
                        uint _7909 = _7908 - 939524096u;
                        uint _7916 = ((_7909 + 4095u) + ((_7909 >> 13u) & 1u)) >> 13u;
                        uint _7923 = _7908 >> 23u;
                        uint _7924 = 126u - _7923;
                        uint _7927 = (_7924 > 31u) ? 31u : _7924;
                        uint _7932 = (_7923 == 0u) ? 0u : ((_7908 & 8388607u) | 8388608u);
                        uint _7933 = _7932 >> _7927;
                        uint _7934 = _7927 - 1u;
                        float _7967 = asfloat(_4185);
                        float _7968 = 2047.0f * _7967;
                        uint _7979 = ((_7220 * _318) + _312) + ((_7220 * _492) * _7220);
                        uint _7994 = (_7979 << 1u) + _7979;
                        uint slot_5_224 = asuint(asfloat(table_lists.Load<uint>(((_100 + 224u) >> 5u) << 2u)));
                        uint hslot_5_224 = min(slot_5_224, 999999u);
                        RWBuffer<float4> rwbuf_5_224 = heap_RWBuffer_float4(hslot_5_224);
                        rwbuf_5_224[min(_7994, 134217727u)] = asfloat((((_4172 << 27u) | ((0u != _4173) ? 32768u : 0u)) | (uint(_7968) << 16u)) | (32767u & ((_7892 & 4294901760u) | ((((_7908 > 2139095040u) ? (((_7908 >> 13u) & 1023u) | 32256u) : ((_7908 < 947912704u) ? (_7933 + (((_7932 >> _7934) & 1u) & (uint((_7932 & ((1u << _7934) - 1u)) != 0u) | (_7933 & 1u)))) : ((_7908 == 2139095040u) ? 31744u : ((_7916 >= 31744u) ? 31744u : _7916)))) | ((_4201 >> 16u) & 32768u)) & 65535u)))).xxxx;
                        rwbuf_5_224[min((1u + _7994), 134217727u)] = asfloat(((_4184 << 17u) | (130048u & (_4176 << 10u))) | (1023u & _4181)).xxxx;
                        rwbuf_5_224[min((2u + _7994), 134217727u)] = asfloat(((((uint(_7894) | (_7345 ? 2147483648u : 0u)) | (268433408u & (_4183 << 11u))) | ((0u != _4182) ? 536870912u : 0u)) | ((0u != _7152) ? 268435456u : 0u)) | (_7346 ? 1073741824u : 0u)).xxxx;
                        return;
                    }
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
