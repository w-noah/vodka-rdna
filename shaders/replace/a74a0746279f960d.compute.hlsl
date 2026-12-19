// a74a0746279f960d, compute: IrradianceCache_GatherVBuffer.
//
// From VODKA v0.7.7 (github.com/skuza-oss/vodka, GPL-3.0-or-later). Modified for vodka-rdna on 2026-12-18: what only
// a committed triangle hit has is read behind the test for one (apps/larp/src/guarded.rs).
//
// The layer's translation of the console program with its query sites as host ray queries (the translator's
// substitution of the walks, emit/sites.rs, by the program's entry in emit/sites/table.rs), turned into
// HLSL (dxil-spirv, then SPIRV-Cross) with its bindings restored as
// the translation makes them (README "Bindings"): heap views through ResourceDescriptorHeap typed as the
// translation's handles, at the slots it reads from the table lists (t252 space1), with this host's view
// heap clamps (null slot 999999); user data b0 space0, 20 dwords as the translation without a table entry
// numbers them (the substituted translation numbers every dword the code reads the same); each RayQuery
// with the flags the DXIL allocates it with; [WaveSize(32)] [numthreads(32, 1, 1)]; the structure views in
// a74a0746279f960d.compute.views (view 0 at t248 space1, table at root parameter 1 dword 32; view 1 at t249
// space1, table at root parameter 1 dword 48). Every name is a number of the decompile. Each TraceRayInline
// is marked with its site.
// After it, the console's waterfall loops over the wave's textures (texture size reads) were made one read
// of the lane's own texture, its heap index marked NonUniformResourceIndex.
//
// Each candidate loop (the loop over a query's Proceed()) stops where the console's walk stops, in place of the
// translator's bound on it (4096 passes, whose trip ended the program): it counts in its site's count, 0 at the
// trace and +1 for each candidate before its body, makes the console walk's test of its count, and where the test
// ends the walk it ends the query (Abort()) with the committed state as it stands and leaves. The code after X gets
// what the console's walk leaves it, where the translation gave it 0 (emit/sites.rs, Meaning::Zero): the cap flag,
// all ones at the cap and else 0, and the count. A pass of the console's walk is a node visit and a pass of the
// loop a candidate, and a ray has at most as many candidates as node visits: the host's stop never ends a ray the
// console would not have ended, and it may let one go on that the console would have ended. Per site:
// - Sites 1 and 2: the count past 0xfffe, a constant of the code, ends the walk (0xa7c-0xa84, 0x1ad4-0x1adc) with
//   the cap flag (v44, v51; site1_cap, site2_cap) all ones. The code after X takes the flag as a hit and gives the
//   ray the nearest back face's result (0x13e4-0x1448, 0x2444-0x24a0).
// - Site 3: the count reaching 0xffffffff, a constant of the code, ends the walk (0x3a8c-0x3a94) with the cap flag
//   v47 (site3_cap) all ones, which the code after X takes as a hit (0x4058-0x407c).
//
// The reading of the sites:
//
// # Query sites: a74a0746279f960d (IrradianceCache_GatherVBuffer) [V unless marked]
// Offsets are the console program's. Branch targets are offset + 4 + 4 · simm16. Wave32, 64-bit form,
// three node tests, three sites. b58eb3ca6ee46427's sites 1, 4 and 7: the near
// structure's two phases and the third view, without the far structure's sites; so no pair. Each item below was read
// at this program's addresses. A wave is one probe, a lane one ray along one of its directions [I].
//
// ## Views
// - Table at s5, +0x80: the near structure, `s_load_dwordx4 s[52:55]` at 0x22c; sites 1 and 2.
// - Table at s5, +0xc0: the third structure, `s_load_dwordx4 s[0:3]` at 0x3810; site 3.
// - Address words as everywhere: base lo & ~0xff, hi & 0xff; node address (base >> 8) << 5 plus the pointer.
//
// ## The sites
//
// | Site 1 | |
// |---|---|
// | E, X | 0x8c0, 0x13a0 |
// | Node test | 0xb28 |
// | Ray | t max v5; origin v30, v32, v35; direction v29, v31, v33 |
// | View, root | view load 0x22c; root 0x7d4 |
// | Flags | FORCE_NON_OPAQUE |
// | Mask | 0x58 |
// | t min | Tmin::Const(0.0) |
// | Outputs | 19 Hit, 15 Instance, 5 CommittedTOrEntry, 24 HitKind, 23 BaryI, 22 BaryJ, 44 Zero |
// | Field loads after X | 0x144c Contribution, 0x1478 Base, 0x14a8 Geometry, 0x14f0 Base, 0x1520 Geometry, 0x1568 InstanceIndex, 0x1598 Base, 0x15e0 Primitive |
// | Body | C 0xef4, J 0x122c, decision v60, Commit::Eq(u32::MAX); candidates 42 T, 53 HitKind, 7 Hit, 27 Instance; loads 0xf2c Contribution, 0xf58 Base, 0xf88 Geometry, 0x108c InstanceId, 0x1110 Base, 0x1158 Primitive, 0x11c4 InstanceId |
//
// - Entered from 0x87c; the head 0x8b8 (puts EXEC back) only by the back edge from 0x139c (the block 0x8b4 is
//   reached by nothing). X 0x13a0 puts back the EXEC saved before the walk.
// - Mask: instance +48 against 0x58000000 (0xc6c). Cull multiplier 0 (0xde0): no culling. Opacity bits the constant 2
//   (0xde4): force non-opaque, every triangle goes to the body. t test 0 <= t < t max (0xe74, 0xe84).
// - Committed: triangle v19, instance v15 (both 0 before the walk), t v5, hit kind v24, I v23, J v22. v44 is all ones
//   where the iteration cap was reached.
// - Body: reads a material record at the candidate instance's contribution (+52) plus the triangle's geometry
//   index (+48 through +60), and decides by its flag bits and the face; it keeps the nearest t of some rejected
//   classes for the code after X (with the instance's ID, +48, or a word of record and primitive index).
//
// | Site 2 | |
// |---|---|
// | E, X | 0x1918, 0x23f8 |
// | Node test | 0x1b80 |
// | Ray | t max v5; origin v37, v39, v46; direction v36, v38, v40 |
// | View, root | view load 0x22c; root 0x1864 |
// | Flags | FORCE_NON_OPAQUE |
// | Mask | 0x58 |
// | t min | Tmin::Const(0.0) |
// | Outputs | 20 Hit, 15 Instance, 5 CommittedTOrEntry, 24 HitKind, 23 BaryI, 22 BaryJ, 51 Zero |
// | Field loads after X | 0x24a4 Contribution, 0x24d0 Base, 0x2500 Geometry, 0x2548 Base, 0x2578 Geometry, 0x25c0 InstanceIndex, 0x25f0 Base, 0x2638 Primitive |
// | Body | C 0x1f4c, J 0x2284, decision v67, Commit::Eq(u32::MAX); candidates 49 T, 60 HitKind, 16 Hit, 34 Instance; loads 0x1f84 Contribution, 0x1fb0 Base, 0x1fe0 Geometry, 0x20e4 InstanceId, 0x2164 Base, 0x21b0 Primitive, 0x221c InstanceId |
//
// - Entered from 0x1908; the head 0x1910 only by the back edge from 0x23f4 (the block 0x190c is reached by nothing);
//   X 0x23f8 puts EXEC back. Runs on the lanes the first phase left with no hit and no back face, from a moved origin.
// - Mask 0x58 (0x1cc4); cull multiplier 0 (0x1e38); force non-opaque (0x1e3c); t min 0 (0x1ecc).
// - Committed: triangle v20, instance v15, t v5, hit kind v24, I v23, J v22 (entering with what site 1 left); cap
//   flag v51. Body as site 1's, at its own addresses.
//
// | Site 3 | |
// |---|---|
// | E, X | 0x38d0, 0x4050 |
// | Node test | 0x3b38 |
// | Ray | t max v23; origin v32, v34, v41; direction v31, v33, v36 |
// | View, root | view load 0x3810; root 0x3890 |
// | Flags | FORCE_NON_OPAQUE |
// | Mask | 0xff |
// | t min | Tmin::Const(0.0) |
// | Outputs | 28 Hit, 23 CommittedTOrEntry, 47 Zero |
// | Field loads after X | none |
// | Body | C 0x3eec, J 0x3f00, decision v48, Commit::Ne(0xfe); candidates 44 T, 48 HitKind, 50 Zero, 27 Hit; loads  |
//
// - Entered from 0x38c4; the head 0x38c8 only by the back edge from 0x404c; X 0x4050 puts EXEC back.
// - Mask: any bit of +48's top byte (0x3c7c): 0xff. Cull multiplier 0 (0x3de8); force non-opaque (0x3dec); t min 0
//   (0x3e7c).
// - Body 0x3eec-0x3f00, as b58e's site 7: keeps the nearest front face's t in v24, commits where the hit kind v48
//   (from the denominator's sign) is not 0xfe, i.e. a back face; it XORs in the instance's counter-clockwise bit v50
//   itself (Zero: the host's front face holds the winding).
// - Committed: triangle v28, t v23, cap flag v47.
//
// ## After X
// - Sites 1 and 2: the committed instance's +52 (contribution), +60 (base, three times), +112 (index) and the
//   triangle's +48 (geometry, twice) and +52 or +56 (primitive, by the pointer's kind), and the hit kind and
//   barycentrics [I: the hit's material and surface point for the probe's gather].
// - Site 3: only whether a triangle was committed and its t, with the front-face t the body kept.

static uint _491;

ByteAddressBuffer table_lists : register(t252, space1);
ByteAddressBuffer view_shifts : register(t253, space1);
ByteAddressBuffer view_strides : register(t255, space1);
cbuffer _57_59 : register(b0, space0)
{
    float4 _59_m0[5] : packoffset(c0);
};

// The host top level of structure view 0 (table at root parameter 1, dword 32; sites 1, 2).
uniform RaytracingAccelerationStructure _48 : register(t248, space1);
// The host top level of structure view 1 (table at root parameter 1, dword 48; site 3).
uniform RaytracingAccelerationStructure _53 : register(t249, space1);
SamplerState _62 : register(s0, space0);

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

groupshared uint _66[512];
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1010;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1611;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _3611;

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
    uint4 _79 = asuint(_59_m0[3u]);
    uint _81 = gl_WorkGroupID.x + _79.x;
    uint _84 = WaveReadLaneFirst(gl_LocalInvocationIndex);
    uint4 _95 = asuint(_59_m0[1u]);
    uint _96 = _95.y;
    uint _116 = _95.x;
    uint _121 = min((((_116 + 640u) >> 5u) << 2u), 2147483584u);
    uint _126 = asuint(asfloat(table_lists.Load<uint>((_121 >> 2u) * 4 + 0)));
    uint _127 = min(_126, 999999u);
    uint _138 = asuint(asfloat(view_shifts.Load<uint>((min((min(_126, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
    uint _140 = ((_81 << 5u) & 32u) + (((_84 & 4294967264u) + WaveGetLaneIndex()) % 32u);
    uint _145 = min((((_116 + 1152u) >> 5u) << 2u), 2147483584u);
    uint _150 = min((((_116 + 416u) >> 5u) << 2u), 2147483584u);
    uint _156 = (((_140 << 8u) >> 8u) * 12616645u) + 1013904223u;
    uint _158 = 7u & _140;
    uint _160 = _140 >> 3u;
    float4 _167 = heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min(((_96 >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(min((_81 >> 1u), 134217727u));
    uint _172 = 1420u + _138;
    uint _182 = asuint(asfloat(heap_ByteAddressBuffer(_127).Load<uint>((min(((_172 < _138) ? 1420u : _172), 2147483584u) >> 2u) * 4 + 0)));
    uint _183 = 1424u + _138;
    uint _192 = asuint(asfloat(heap_ByteAddressBuffer(_127).Load<uint>((min(((_183 < _138) ? 1424u : _183), 2147483584u) >> 2u) * 4 + 0)));
    uint _201 = asuint(asfloat(table_lists.Load<uint>((min((((_96 + 512u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
    bool _204 = (_201 >> 31u) != 0u;
    uint _210 = min((_204 ? 606783u : _201), 999999u);
    uint _215 = min(((_204 ? (_201 << 4u) : 0u) + 192u), 2147483584u) >> 2u;
    float3 _226 = asfloat(uint3(heap_ByteAddressBuffer(_210).Load<uint>(_215 * 4 + 0), heap_ByteAddressBuffer(_210).Load<uint>((_215 + 1u) * 4 + 0), heap_ByteAddressBuffer(_210).Load<uint>((_215 + 2u) * 4 + 0)));
    float _229 = _226.z;
    uint _230 = _192 * _182;
    float _234 = 1.0f / float(_192);
    float _236 = 1.0f / float(_230);
    float _237 = 4294966784.0f * _234;
    bool _239 = _234 == 0.0f;
    float _242 = 4294966784.0f * _236;
    uint _246 = WaveReadLaneFirst(uint((_236 == 0.0f) ? 0.0f : _242));
    uint _257 = WaveReadLaneFirst(asuint(_167.x));
    uint _259 = _257 & 268435455u;
    uint _261 = _257 >> 29u;
    uint64_t _263 = uint64_t(_259);
    uint _267 = uint((_263 * uint64_t(_246 + uint((uint64_t(_246) * uint64_t((-_230) * _246)) >> 32ull))) >> 32ull);
    float _268 = 1.0f / float(_182);
    uint _270 = _259 - (_267 * _230);
    bool _272 = _230 <= _270;
    uint _273 = _272 ? (_267 + 1u) : _267;
    uint _275 = WaveReadLaneFirst(uint(_239 ? 0.0f : _237));
    float _279 = 4294966784.0f * _268;
    bool _280 = _268 == 0.0f;
    uint _282 = (_230 <= (_272 ? (_270 - _230) : _270)) ? (_273 + 1u) : _273;
    uint _295 = uint((_263 * uint64_t(_275 + uint((uint64_t(_275) * uint64_t((-_192) * _275)) >> 32ull))) >> 32ull);
    uint _297 = _259 - (_295 * _192);
    bool _299 = _192 <= _297;
    uint _300 = _299 ? (_295 + 1u) : _295;
    uint _302 = WaveReadLaneFirst(uint(_280 ? 0.0f : _279));
    uint _303 = _299 ? (_297 - _192) : _297;
    bool _305 = _192 <= _303;
    uint _307 = _305 ? (_300 + 1u) : _300;
    float _310 = 0.5f + float(_282);
    float _323 = _310 * _268;
    uint _328 = _307 - (uint((uint64_t(_307) * uint64_t(_302 + uint((uint64_t(_302) * uint64_t((-_182) * _302)) >> 32ull))) >> 32ull) * _182);
    uint _334 = (_182 <= _328) ? (_328 - _182) : _328;
    uint _337 = (_182 <= _334) ? (_334 - _182) : _334;
    uint _340 = _305 ? (_303 - _192) : _303;
    uint _341 = _261 << 4u;
    uint _343 = _341 + 1428u;
    uint _345 = _341 + 1520u;
    uint _347 = _343 + _138;
    uint _355 = _343 + 4u;
    uint _356 = _355 + _138;
    uint _364 = _343 + 8u;
    uint _365 = _364 + _138;
    uint _373 = _343 + 12u;
    uint _375 = _373 + _138;
    float _382 = asfloat(heap_ByteAddressBuffer(_127).Load<uint>((min(((_375 < _138) ? _373 : _375), 2147483584u) >> 2u) * 4 + 0));
    uint _383 = _345 + _138;
    float _391 = 0.5f + float(_337);
    float _392 = 0.5f + float(_340);
    uint _393 = _79.y;
    uint _394 = _79.z;
    uint _400 = WaveReadLaneFirst(asuint(_167.y));
    float _401 = _391 * _268;
    float _405 = _392 * _234;
    float _411 = mad(_382, mad(((_391 == 0.0f) || _280) ? 0.0f : _401, 2.0f, -1.0f), asfloat(heap_ByteAddressBuffer(_127).Load<uint>((min(((_356 < _138) ? _355 : _356), 2147483584u) >> 2u) * 4 + 0)));
    uint _412 = asuint(_411);
    float _413 = mad(_382, mad(((_310 == 0.0f) || _280) ? 0.0f : _323, 2.0f, -1.0f), asfloat(heap_ByteAddressBuffer(_127).Load<uint>((min(((_347 < _138) ? _343 : _347), 2147483584u) >> 2u) * 4 + 0)));
    uint _414 = asuint(_413);
    float _415 = mad(asfloat(heap_ByteAddressBuffer(_127).Load<uint>((min(((_383 < _138) ? _345 : _383), 2147483584u) >> 2u) * 4 + 0)), mad(((_392 == 0.0f) || _239) ? 0.0f : _405, 2.0f, -1.0f), asfloat(heap_ByteAddressBuffer(_127).Load<uint>((min(((_365 < _138) ? _364 : _365), 2147483584u) >> 2u) * 4 + 0)));
    uint _416 = asuint(_415);
    float _417 = (-0.25f) + _411;
    float _419 = (-0.25f) + _413;
    float _420 = (-0.25f) + _415;
    float _421 = _417 - _226.y;
    float _422 = _419 - _226.x;
    float _423 = _420 - _229;
    uint _440 = 1013904223u + ((WaveReadLaneFirst(asuint(floor(_421))) & 16777215u) * 12616645u);
    uint _447 = (((_440 << 8u) >> 8u) * ((_156 << 8u) >> 8u)) + (1013904223u + ((WaveReadLaneFirst(asuint(floor(_422))) & 16777215u) * 12616645u));
    uint _448 = 1013904223u + ((WaveReadLaneFirst(asuint(floor(_423))) & 16777215u) * 12616645u);
    uint _453 = min((((_96 + 256u) >> 5u) << 2u), 2147483584u);
    uint _458 = min((((_96 + 480u) >> 5u) << 2u), 2147483584u);
    uint _460 = (_447 << 8u) >> 8u;
    uint _464 = (_460 * ((_448 << 8u) >> 8u)) + _440;
    uint _467 = (_464 << 8u) >> 8u;
    uint _469 = (_460 * _467) + _448;
    uint _476 = min((((_96 + 544u) >> 5u) << 2u), 2147483584u);
    uint _481 = asuint(asfloat(table_lists.Load<uint>((_476 >> 2u) * 4 + 0)));
    bool _483 = (_481 >> 31u) != 0u;
    uint _486 = _483 ? (_481 << 4u) : 0u;
    uint _487 = min((_483 ? 606783u : _481), 999999u);
    float3 _496 = asfloat(uint3(_491, _491, heap_ByteAddressBuffer(_487).Load<uint>(((min(_486, 2147483584u) >> 2u) + 2u) * 4 + 0)));
    float _497 = _496.z;
    uint _501 = (_467 * ((_469 << 8u) >> 8u)) + _156;
    uint _503 = (_464 >> 12u) ^ _464;
    uint _512 = (((_503 << 8u) >> 8u) * ((((_501 >> 12u) ^ _501) << 8u) >> 8u)) + ((_447 >> 12u) ^ _447);
    float _520 = 0.5f + float(_158 & 255u);
    float _521 = 0.5f + float(_160);
    float _531 = mad(0.25f, mad(_497, mad(5.9604644775390625e-08f, float(16777215u & _512), -0.5f), _520), -1.0f);
    float _534 = mad(0.25f, mad(_497, mad(5.9604644775390625e-08f, float(16777215u & ((((_512 << 8u) >> 8u) * ((((_469 >> 12u) ^ _469) << 8u) >> 8u)) + _503)), -0.5f), _521), -1.0f);
    float _537 = 1.0f - abs(_531);
    uint _538 = 2147483647u & asuint(_531);
    float _542 = _537 - abs(_534);
    float _544 = 1.0f - abs(_542);
    bool _547 = (0.0f < _544) || (0.0f > _544);
    float _548 = 1.0f / _544;
    float _553 = asfloat(2147483647u & asuint(_534)) - asfloat(_538);
    float _561 = asfloat(_547 ? asuint(mad(asfloat(_547 ? asuint(_553) : _538), asfloat(_547 ? asuint(_548) : 0u), 1.0f)) : 0u);
    float _562 = 0.785398185253143310546875f * _561;
    float _568 = asfloat(_547 ? asuint((_561 == 0.0f) ? 0.0f : _562) : 0u);
    float _569 = 0.15915493667125701904296875f * _568;
    float _573 = (-0.0f) - _544;
    uint _579 = (_261 + 25u) << 4u;
    float _581 = sqrt(mad(_573, _544, 2.0f));
    uint _612 = min((_486 + 64u), 2147483584u) >> 2u;
    float2 _621 = asfloat(uint2(heap_ByteAddressBuffer(_487).Load<uint>(_612 * 4 + 0), heap_ByteAddressBuffer(_487).Load<uint>((_612 + 1u) * 4 + 0)));
    float _622 = _621.x;
    float _624 = _621.y;
    uint _625 = asuint(_624);
    float _626 = (-0.0f) - trunc((_568 == 0.0f) ? 0.0f : _569);
    float _627 = mad(_568, 0.15915493667125701904296875f, _626);
    float _628 = mad(_573, _544, 1.0f);
    float _631 = _627 - round(_627);
    float _633 = (_627 == 0.0f) ? _627 : _631;
    float _634 = _633 * 6.283185482025146484375f;
    float _637 = abs(_633);
    float _639 = (_637 == 0.25f) ? 0.0f : cos(_634);
    float _641 = _581 * _544;
    float _645 = ((_581 == 0.0f) || (_544 == 0.0f)) ? 0.0f : _641;
    float _648 = (_637 == 0.5f) ? 0.0f : sin(_634);
    float _654 = (-0.0f) - abs(_628);
    float _655 = (0.0f > _542) ? _654 : asfloat(2147483647u & asuint(_628));
    uint _656 = asuint(_655);
    uint _658 = asuint(asfloat(heap_ByteAddressBuffer(_487).Load<uint>((min((_486 + (_579 & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _282;
    uint _659 = asuint(asfloat(heap_ByteAddressBuffer(_487).Load<uint>((min((_486 + ((_579 + 4u) & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _337;
    uint _661 = asuint(asfloat(heap_ByteAddressBuffer(_487).Load<uint>((min((_486 + ((_579 + 8u) & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _340;
    float _664 = (-0.0f) - abs(_639);
    float _665 = (0.0f > _531) ? _664 : asfloat(2147483647u & asuint(_639));
    uint _670 = 1101004800u | _625;
    uint _676 = asuint(((_670 & 2147483647u) == 0u) ? asfloat(_670) : min(20.0f, _624));
    float _680 = (-0.0f) - abs(_648);
    float _681 = (0.0f > _534) ? _680 : asfloat(2147483647u & asuint(_648));
    float _682 = _665 * _645;
    bool _684 = _645 == 0.0f;
    float _686 = ((_665 == 0.0f) || _684) ? 0.0f : _682;
    uint _687 = asuint(_686);
    float _689 = _681 * _645;
    float _692 = ((_681 == 0.0f) || _684) ? 0.0f : _689;
    uint _693 = asuint(_692);
    uint _724;
    if (int((_658 | _659) | _661) < int(0u))
    {
        _724 = 0u;
    }
    else
    {
        uint _5758;
        if ((_182 <= _658) || ((_182 <= _659) || (_192 <= _661)))
        {
            _5758 = 0u;
        }
        else
        {
            uint _5757;
            if (_261 == 0u)
            {
                _5757 = 4294967295u;
            }
            else
            {
                uint _702 = _182 >> 2u;
                uint _703 = _192 >> 2u;
                uint _720;
                if ((_702 >= _658) || ((_702 >= _659) || (_703 >= _661)))
                {
                    _720 = 0u;
                }
                else
                {
                    uint _711 = (_702 * 3u) + 4294967295u;
                    _720 = ((_711 > _658) && ((_711 > _659) && (((_703 * 3u) + 4294967295u) > _661))) ? 4294967295u : 0u;
                }
                _5757 = (!(4294967295u == _720)) ? 4294967295u : 0u;
            }
            _5758 = _5757;
        }
        _724 = _5758;
    }
    uint _823;
    if (4294967295u == _724)
    {
        uint _733 = asuint(asfloat(table_lists.Load<uint>((_476 >> 2u) * 4 + 0)));
        bool _735 = (_733 >> 31u) != 0u;
        uint _739 = min((_735 ? 606783u : _733), 999999u);
        uint _775 = WaveReadLaneFirst(asuint(heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_116 + 64u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(min(((((_192 * _659) + _661) + ((_192 * _658) * _182)) + (asuint(asfloat(uint2(_491, heap_ByteAddressBuffer(_739).Load<uint>(((min(((_735 ? (_733 << 4u) : 0u) + 16u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y) * _261)), 134217727u)).x));
        uint _5756;
        if ((_775 & 536870912u) != 0u)
        {
            _5756 = _676;
        }
        else
        {
            float4 _808 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_116 + 1984u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2((1u | ((((_775 & 127u) << 8u) >> 8u) * 10u)) + _158, (1u | (((((_775 >> 7u) & 1023u) << 8u) >> 8u) * 10u)) + _160), 0u));
            float _810 = _808.x;
            float _811 = 1.10000002384185791015625f * _810;
            float _814 = (_810 == 0.0f) ? 0.0f : _811;
            uint _817 = _625 | asuint(_814);
            _5756 = asuint(((_817 & 2147483647u) == 0u) ? asfloat(_817) : min(_624, _814));
        }
        _823 = _5756;
    }
    else
    {
        _823 = _676;
    }
    uint _826 = (_414 >> 23u) & 255u;
    bool _831 = _826 == 255u;
    bool _832 = (_414 & 8388607u) == 0u;
    uint _839 = _831 ? 9u : ((_826 == 0u) ? (_832 ? 6u : 7u) : 8u);
    uint _848 = ((!_832) && _831) ? uint((_414 & 4194304u) != 0u) : (((_414 >> 31u) != 0u) ? (11u - _839) : _839);
    uint _853 = (_412 >> 23u) & 255u;
    bool _857 = _853 == 255u;
    bool _858 = (_412 & 8388607u) == 0u;
    uint _863 = _857 ? 9u : ((_853 == 0u) ? (_858 ? 6u : 7u) : 8u);
    uint _870 = ((!_858) && _857) ? uint((_412 & 4194304u) != 0u) : (((_412 >> 31u) != 0u) ? (11u - _863) : _863);
    uint _877 = (_416 >> 23u) & 255u;
    bool _881 = _877 == 255u;
    bool _882 = (_416 & 8388607u) == 0u;
    uint _887 = _881 ? 9u : ((_877 == 0u) ? (_882 ? 6u : 7u) : 8u);
    uint _894 = ((!_882) && _881) ? uint((_416 & 4194304u) != 0u) : (((_416 >> 31u) != 0u) ? (11u - _887) : _887);
    uint _898 = (0.0f <= asfloat(_823)) ? _823 : 1176256512u;
    bool _5431;
    uint _5626;
    uint _5632;
    uint _5638;
    uint _5644;
    uint _5650;
    uint _5656;
    uint _5662;
    uint _5668;
    uint _5674;
    uint _5680;
    uint _5686;
    uint _5692;
    uint _5698;
    uint _5704;
    uint _5710;
    uint _5716;
    uint _5722;
    uint _5728;
    bool _5764;
    if ((((3u >> _848) & 1u) != 0u) || ((((3u >> _870) & 1u) != 0u) || (((3u >> _894) & 1u) != 0u)))
    {
        _5626 = _491;
        _5632 = _491;
        _5638 = _491;
        _5644 = _491;
        _5650 = _491;
        _5656 = _491;
        _5662 = _491;
        _5668 = _491;
        _5674 = _491;
        _5680 = _491;
        _5686 = _491;
        _5692 = _491;
        _5698 = _491;
        _5704 = _491;
        _5710 = _491;
        _5716 = _491;
        _5722 = _491;
        _5728 = _491;
        _5764 = false;
        _5431 = true;
    }
    else
    {
        uint _5625;
        uint _5631;
        uint _5637;
        uint _5643;
        uint _5649;
        uint _5655;
        uint _5661;
        uint _5667;
        uint _5673;
        uint _5679;
        uint _5685;
        uint _5691;
        uint _5697;
        uint _5703;
        uint _5709;
        uint _5715;
        uint _5721;
        uint _5727;
        bool _5763;
        bool _5765;
        if ((((516u >> _848) & 1u) != 0u) || ((((516u >> _870) & 1u) != 0u) || (((516u >> _894) & 1u) != 0u)))
        {
            _5625 = _491;
            _5631 = _491;
            _5637 = _491;
            _5643 = _491;
            _5649 = _491;
            _5655 = _491;
            _5661 = _491;
            _5667 = _491;
            _5673 = _491;
            _5679 = _491;
            _5685 = _491;
            _5691 = _491;
            _5697 = _491;
            _5703 = _491;
            _5709 = _491;
            _5715 = _491;
            _5721 = _491;
            _5727 = _491;
            _5763 = false;
            _5765 = true;
        }
        else
        {
            uint _915 = (_693 >> 23u) & 255u;
            bool _919 = _915 == 255u;
            bool _920 = (_693 & 8388607u) == 0u;
            uint _925 = _919 ? 9u : ((_915 == 0u) ? (_920 ? 6u : 7u) : 8u);
            uint _932 = ((!_920) && _919) ? uint((_693 & 4194304u) != 0u) : (((_693 >> 31u) != 0u) ? (11u - _925) : _925);
            uint _937 = (_687 >> 23u) & 255u;
            bool _941 = _937 == 255u;
            bool _942 = (_687 & 8388607u) == 0u;
            uint _947 = _941 ? 9u : ((_937 == 0u) ? (_942 ? 6u : 7u) : 8u);
            uint _954 = ((!_942) && _941) ? uint((_687 & 4194304u) != 0u) : (((_687 >> 31u) != 0u) ? (11u - _947) : _947);
            uint _959 = (_656 >> 23u) & 255u;
            bool _963 = _959 == 255u;
            bool _964 = (_656 & 8388607u) == 0u;
            uint _969 = _963 ? 9u : ((_959 == 0u) ? (_964 ? 6u : 7u) : 8u);
            uint _976 = ((!_964) && _963) ? uint((_656 & 4194304u) != 0u) : (((_656 >> 31u) != 0u) ? (11u - _969) : _969);
            uint _5624;
            uint _5630;
            uint _5636;
            uint _5642;
            uint _5648;
            uint _5654;
            uint _5660;
            uint _5666;
            uint _5672;
            uint _5678;
            uint _5684;
            uint _5690;
            uint _5696;
            uint _5702;
            uint _5708;
            uint _5714;
            uint _5720;
            uint _5726;
            bool _5762;
            if ((((3u >> _932) & 1u) != 0u) || ((((3u >> _954) & 1u) != 0u) || (((3u >> _976) & 1u) != 0u)))
            {
                _5624 = 3212836864u;
                _5630 = 31u;
                _5636 = 0u;
                _5642 = 0u;
                _5648 = 4294967295u;
                _5654 = 4294967295u;
                _5660 = 4294967295u;
                _5666 = 0u;
                _5672 = 0u;
                _5678 = 0u;
                _5684 = 0u;
                _5690 = 0u;
                _5696 = 0u;
                _5702 = 0u;
                _5708 = 4294967295u;
                _5714 = 0u;
                _5720 = 0u;
                _5726 = 4294967295u;
                _5762 = true;
            }
            else
            {
                uint _5623;
                uint _5629;
                uint _5635;
                uint _5641;
                uint _5647;
                uint _5653;
                uint _5659;
                uint _5665;
                uint _5671;
                uint _5677;
                uint _5683;
                uint _5689;
                uint _5695;
                uint _5701;
                uint _5707;
                uint _5713;
                uint _5719;
                uint _5725;
                bool _5761;
                if ((((516u >> _932) & 1u) != 0u) || ((((516u >> _954) & 1u) != 0u) || (((516u >> _976) & 1u) != 0u)))
                {
                    _5623 = 3212836864u;
                    _5629 = 31u;
                    _5635 = 0u;
                    _5641 = 0u;
                    _5647 = 4294967295u;
                    _5653 = 4294967295u;
                    _5659 = 4294967295u;
                    _5665 = 0u;
                    _5671 = 0u;
                    _5677 = 0u;
                    _5683 = 0u;
                    _5689 = 0u;
                    _5695 = 0u;
                    _5701 = 0u;
                    _5707 = 4294967295u;
                    _5713 = 0u;
                    _5719 = 0u;
                    _5725 = 4294967295u;
                    _5761 = true;
                }
                else
                {
                    _66[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                    float _1007 = asfloat(_898);
                    bool _1041 = ((((((0.0f <= _1007) && (!(isnan(_413) || isnan(_413)))) && (!(isnan(_411) || isnan(_411)))) && (!(isnan(_415) || isnan(_415)))) && (!(isnan(_686) || isnan(_686)))) && (!(isnan(_692) || isnan(_692)))) && (!(isnan(_655) || isnan(_655)));
                    if (_1041)
                    {
                        RayDesc _6ident = {float3(_413, _411, _415), 0.0f, float3(_686, _692, _655), _1007};
                        // Site 1 (console entry 0x8c0): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                        _1010.TraceRayInline(_48, 2u, 88u, _6ident);
                    }
                    uint _1047;
                    uint _1049;
                    uint _1050;
                    uint _1052;
                    uint _1054;
                    uint _1056;
                    uint _1058;
                    uint _1060;
                    uint _1062;
                    _1047 = 1176256512u;
                    _1049 = 0u;
                    _1050 = 0u;
                    _1052 = 1176256512u;
                    _1054 = 1176256512u;
                    _1056 = 1176256512u;
                    _1058 = 1176256512u;
                    _1060 = 0u;
                    _1062 = 31u;
                    uint _1053;
                    uint _1048;
                    uint _1051;
                    uint _1055;
                    uint _1057;
                    uint _1059;
                    uint _1061;
                    uint _1063;
                    uint _1065;
                    uint site1_count = 0u;
                    uint site1_cap = 0u;
                    uint _1064 = 0u;
                    for (;;)
                    {
                        bool _1067;
                        if (_1041)
                        {
                            bool _1066 = _1010.Proceed();
                            _1067 = _1066;
                        }
                        else
                        {
                            _1067 = false;
                        }
                        if (!(0u != uint(_1067)))
                        {
                            break;
                        }
                        // The title's stop (console 0xa7c-0xa84): the count past 0xfffe ends the walk with the cap flag
                        // all ones.
                        site1_count = site1_count + 1u;
                        if (site1_count > 65534u)
                        {
                            _1010.Abort();
                            site1_cap = 4294967295u;
                            break;
                        }
                        float _1224 = _1010.CandidateTriangleRayT();
                        bool _1225 = _1010.CandidateTriangleFrontFace();
                        uint _1226 = asuint(_1224);
                        uint _1228 = _1010.CandidateInstanceID();
                        uint _1229 = _1010.CandidateInstanceContributionToHitGroupIndex();
                        uint _1230 = _1010.CandidateGeometryIndex();
                        uint _1232 = _1010.CandidatePrimitiveIndex();
                        uint _1235 = ((_1230 << 8u) >> 8u) + (16777215u & _1229);
                        uint _1236 = _1235 * 116u;
                        uint _1242 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                        uint _1250 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1242, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _1251 = _1236 + _1250;
                        uint _1254 = min(_1242, 999999u);
                        uint _1261 = asuint(asfloat(heap_ByteAddressBuffer(_1254).Load<uint>((min(((_1251 < _1250) ? _1236 : _1251), 2147483584u) >> 2u) * 4 + 0)));
                        bool _1264 = 0u == (4096u & _1261);
                        uint _1376;
                        if (_1264)
                        {
                            uint _1265 = 2048u & _1261;
                            bool _1267 = 0u == _1265;
                            uint _1356;
                            uint _1357;
                            uint _1358;
                            uint _1359;
                            uint _1360;
                            uint _1361;
                            if (_1267)
                            {
                                uint _1268 = 245760u & _1261;
                                bool _1270 = 0u == _1268;
                                uint _1330;
                                uint _1331;
                                uint _1332;
                                uint _1333;
                                uint _1334;
                                uint _1335;
                                if (_1270)
                                {
                                    uint _1271 = _1236 + 4u;
                                    uint _1276 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                                    uint _1284 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1276, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _1285 = _1271 + _1284;
                                    uint _1288 = min(_1276, 999999u);
                                    bool _1299 = 254u == (_1225 ? 254u : 255u);
                                    bool _1302 = 1u == (1u & (_1261 >> 9u));
                                    bool _1303 = 1u == (1u & (_1261 >> 8u));
                                    uint _1309 = (_1299 || (_1303 || (0u != ((asuint(asfloat(heap_ByteAddressBuffer(_1288).Load<uint>((min(((_1285 < _1284) ? _1271 : _1285), 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _1261))))) ? 1176256512u : _1226;
                                    uint _1315 = _1054 | _1309;
                                    uint _1324;
                                    uint _1325;
                                    if (_1302 ? (!(_1224 < asfloat(_1047))) : true)
                                    {
                                        _1324 = _1062;
                                        _1325 = _1047;
                                    }
                                    else
                                    {
                                        _1324 = 1023u & _1228;
                                        _1325 = _1226;
                                    }
                                    _1330 = asuint(((_1315 & 2147483647u) == 0u) ? asfloat(_1315) : min(asfloat(_1054), asfloat(_1309)));
                                    _1331 = _1324;
                                    _1332 = _1060;
                                    _1333 = _1058;
                                    _1334 = (_1299 ? (!_1302) : (_1302 ? false : _1303)) ? 4294967295u : 0u;
                                    _1335 = _1325;
                                }
                                else
                                {
                                    _1330 = _1261;
                                    _1331 = _1235;
                                    _1332 = _1268;
                                    _1333 = 0u;
                                    _1334 = 0u;
                                    _1335 = _1064;
                                }
                                uint _5738;
                                uint _5739;
                                uint _5740;
                                uint _5741;
                                uint _5742;
                                uint _5743;
                                if (_1270)
                                {
                                    _5738 = _1330;
                                    _5739 = _1331;
                                    _5740 = _1332;
                                    _5741 = _1333;
                                    _5742 = _1334;
                                    _5743 = _1335;
                                }
                                else
                                {
                                    uint _1348;
                                    uint _1349;
                                    if ((_1224 < asfloat(_1058)) ? (!(0u == (131072u & _1330))) : true)
                                    {
                                        _1348 = _1060;
                                        _1349 = _1058;
                                    }
                                    else
                                    {
                                        _1348 = (_1331 | (_1232 << 15u)) | 16384u;
                                        _1349 = _1226;
                                    }
                                    _5738 = _1054;
                                    _5739 = _1062;
                                    _5740 = _1348;
                                    _5741 = _1349;
                                    _5742 = 0u;
                                    _5743 = _1047;
                                }
                                _1356 = _5738;
                                _1357 = _5739;
                                _1358 = _5740;
                                _1359 = _5741;
                                _1360 = _5742;
                                _1361 = _5743;
                            }
                            else
                            {
                                _1356 = _1261;
                                _1357 = _1235;
                                _1358 = _1265;
                                _1359 = 0u;
                                _1360 = 0u;
                                _1361 = _1064;
                            }
                            uint _5729;
                            uint _5730;
                            uint _5731;
                            uint _5732;
                            uint _5733;
                            uint _5734;
                            uint _5735;
                            uint _5736;
                            uint _5737;
                            if (_1267)
                            {
                                _5729 = _1361;
                                _5730 = _1050;
                                _5731 = _1356;
                                _5732 = _1056;
                                _5733 = _1359;
                                _5734 = _1358;
                                _5735 = _1357;
                                _5736 = _1360;
                                _5737 = _1361;
                            }
                            else
                            {
                                uint _1366;
                                uint _1367;
                                if (_1224 < asfloat(_1056))
                                {
                                    _1366 = 1u + (1023u & _1228);
                                    _1367 = _1226;
                                }
                                else
                                {
                                    _1366 = _1050;
                                    _1367 = _1056;
                                }
                                _5729 = _1047;
                                _5730 = _1366;
                                _5731 = _1054;
                                _5732 = _1367;
                                _5733 = _1058;
                                _5734 = _1060;
                                _5735 = _1062;
                                _5736 = 0u;
                                _5737 = _1047;
                            }
                            _1048 = _5729;
                            _1051 = _5730;
                            _1055 = _5731;
                            _1057 = _5732;
                            _1059 = _5733;
                            _1061 = _5734;
                            _1063 = _5735;
                            _1376 = _5736;
                            _1065 = _5737;
                        }
                        else
                        {
                            _1048 = _1047;
                            _1051 = _1050;
                            _1055 = _1054;
                            _1057 = _1056;
                            _1059 = _1058;
                            _1061 = _1060;
                            _1063 = _1062;
                            _1376 = 0u;
                            _1065 = _1064;
                        }
                        bool _1377 = !_1264;
                        uint _1380 = _1052 | _1226;
                        _1053 = _1377 ? asuint(((_1380 & 2147483647u) == 0u) ? asfloat(_1380) : min(asfloat(_1052), _1224)) : _1052;
                        if ((_1377 ? 0u : _1376) == 4294967295u)
                        {
                            _1010.CommitNonOpaqueTriangleHit();
                        }
                        _1047 = _1048;
                        _1049 = 1u;
                        _1050 = _1051;
                        _1052 = _1053;
                        _1054 = _1055;
                        _1056 = _1057;
                        _1058 = _1059;
                        _1060 = _1061;
                        _1062 = _1063;
                        _1064 = _1065;
                    }
                    uint _5622;
                    uint _5628;
                    uint _5634;
                    uint _5640;
                    uint _5646;
                    uint _5652;
                    uint _5658;
                    uint _5664;
                    uint _5670;
                    uint _5676;
                    uint _5682;
                    uint _5688;
                    uint _5694;
                    uint _5700;
                    uint _5706;
                    uint _5712;
                    uint _5718;
                    uint _5724;
                    bool _5760;
                    {
                        bool _1084;
                        float _1085;
                        bool _1086;
                        float _1087;
                        float _1088;
                        uint _1089;
                        uint _1090;
                        uint _1091;
                        uint _1092;
                        if (_1041)
                        {
                            uint _1071 = _1010.CommittedStatus();
                            float _1073 = _1010.CommittedRayT();
                            bool _1074 = false;
                            float2 _1075 = 0.0f.xx;
                            float2 _1077 = 0.0f.xx;
                            uint _1079 = 0u;
                            uint _1080 = 0u;
                            uint _1081 = 0u;
                            uint _1083 = 0u;
                            // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                            [branch] if (_1071 == 1u)
                            {
                                _1074 = _1010.CommittedTriangleFrontFace();
                                _1075 = _1010.CommittedTriangleBarycentrics();
                                _1077 = _1010.CommittedTriangleBarycentrics();
                                _1079 = _1010.CommittedInstanceContributionToHitGroupIndex();
                                _1080 = _1010.CommittedInstanceIndex();
                                _1081 = _1010.CommittedGeometryIndex();
                                _1083 = _1010.CommittedPrimitiveIndex();
                            }
                            _1084 = _1071 == 1u;
                            _1085 = _1073;
                            _1086 = _1074;
                            _1087 = _1075.x;
                            _1088 = _1077.y;
                            _1089 = _1079;
                            _1090 = _1080;
                            _1091 = _1081 << 8u;
                            _1092 = _1083;
                        }
                        else
                        {
                            _1084 = false;
                            _1085 = 0.0f;
                            _1086 = false;
                            _1087 = 0.0f;
                            _1088 = 0.0f;
                            _1089 = 0u;
                            _1090 = 0u;
                            _1091 = 0u;
                            _1092 = 0u;
                        }
                        uint _1098 = _1084 ? _1091 : 0u;
                        uint _1102 = uint(_1084);
                        uint _1103 = _1084 ? asuint(_1085) : _898;
                        uint _1104 = _1084 ? (_1086 ? 254u : 255u) : 0u;
                        uint _1105 = _1084 ? asuint(_1087) : 0u;
                        uint _1106 = _1084 ? asuint(_1088) : 0u;
                        float _1109 = asfloat(_1103);
                        uint _1112 = (asfloat(_1058) < _1109) ? _1060 : 0u;
                        bool _1116 = 0u != _1102;
                        // The walk's cap flag counts as a hit (0x13e4, 0x13f0), and the ray then takes the nearest back
                        // face for its result (0x141c, 0x1448).
                        bool _1120 = (4294967295u == site1_cap) || (0u != (_1116 ? ((4u > (4u & _1102)) ? 1u : 2u) : 0u));
                        uint _1121 = (asfloat(_1047) <= _1109) ? _1062 : 31u;
                        uint _1122 = uint(asfloat(_1052) <= _1109);
                        uint _1204;
                        uint _1205;
                        uint _1206;
                        uint _1207;
                        uint _1208;
                        uint _1209;
                        uint _1210;
                        uint _1211;
                        uint _1212;
                        uint _1213;
                        uint _1214;
                        uint _1215;
                        if (_1120 ? false : true)
                        {
                            _1204 = _1103;
                            _1205 = _1050;
                            _1206 = _1102;
                            _1207 = _1052;
                            _1208 = _1054;
                            _1209 = _1056;
                            _1210 = _1102;
                            _1211 = _1058;
                            _1212 = _1060;
                            _1213 = _1049;
                            _1214 = _1062;
                            _1215 = _687;
                        }
                        else
                        {
                            float _1126 = asfloat(_1054);
                            float _1127 = 9.9999997473787516355514526367188e-05f + _1126;
                            uint64_t _1130 = uint64_t(_1102 >> 3u) << 6ull;
                            uint _1132 = uint(_1130);
                            uint _1134 = uint(_1130 >> 32ull);
                            uint _1140 = ((_394 & 255u) + _1134) + uint(_1120 ? ((_1132 + (_393 & 4294967040u)) < _1132) : false);
                            bool _1141 = (4294967295u == site1_cap) || (_1109 > _1127);
                            bool _1145 = _1120 ? (_1116 ? (!_1116) : true) : true;
                            uint _1149;
                            uint _1150;
                            if (_1145)
                            {
                                _1149 = 0u;
                                _1150 = _1062;
                            }
                            else
                            {
                                _1149 = _1098 >> 8u;
                                _1150 = 48u | _1132;
                            }
                            uint _1151 = _1149 + (16777215u & (_1084 ? _1089 : 0u));
                            bool _1152 = _1120 ? _1141 : false;
                            uint _1164;
                            uint _1165;
                            if (_1120 ? (_1116 ? _1141 : true) : true)
                            {
                                _1164 = _1152 ? 1023u : 0u;
                                _1165 = _1149;
                            }
                            else
                            {
                                _1164 = _1098 >> 8u;
                                _1165 = _1134 + uint(_1120 ? (_1116 && (_1116 && (_1141 ? false : (_1132 < 0u)))) : false);
                            }
                            uint _1167 = _1103 | _1054;
                            uint _1173 = _1152 ? asuint(((_1167 & 2147483647u) == 0u) ? asfloat(_1167) : min(_1109, _1126)) : _1103;
                            uint _1176 = _1152 ? 0u : _1050;
                            uint _1177 = _1152 ? 0u : _1102;
                            uint _5744;
                            uint _5745;
                            uint _5746;
                            uint _5747;
                            uint _5748;
                            uint _5749;
                            uint _5750;
                            uint _5751;
                            uint _5753;
                            uint _5754;
                            uint _5755;
                            if (_1120 ? _1141 : true)
                            {
                                _5744 = _1173;
                                _5745 = _1176;
                                _5746 = _1164;
                                _5747 = _1152 ? 4294967295u : _1165;
                                _5748 = _1152 ? 4294967295u : _1054;
                                _5749 = _1106;
                                _5750 = _1177;
                                _5751 = _1105;
                                _5753 = _1140;
                                _5754 = _1150;
                                _5755 = _1151;
                            }
                            else
                            {
                                uint _1185;
                                uint _1186;
                                uint _1187;
                                if (_1145)
                                {
                                    _1185 = 4294967295u;
                                    _1186 = _1140;
                                    _1187 = _1150;
                                }
                                else
                                {
                                    _1185 = _1084 ? _1092 : 0u;
                                    _1186 = 0u;
                                    _1187 = ((7u & _1177) << 2u) + 52u;
                                }
                                _5744 = _1173;
                                _5745 = (_1120 ? (_1141 ? false : (asfloat(_1056) <= asfloat(_1173))) : false) ? _1176 : 0u;
                                _5746 = _1164;
                                _5747 = _1185;
                                _5748 = 65535u & (_1084 ? _1090 : 0u);
                                _5749 = _1106;
                                _5750 = uint(_1120 ? (_1141 ? false : (254u == _1104)) : false);
                                _5751 = _1105;
                                _5753 = _1186;
                                _5754 = _1187;
                                _5755 = _1151;
                            }
                            _1204 = _5744;
                            _1205 = _5745;
                            _1206 = _5746;
                            _1207 = _5747;
                            _1208 = _5748;
                            _1209 = _5749;
                            _1210 = _5750;
                            _1211 = _5751;
                            _1212 = 0u;
                            _1213 = _5753;
                            _1214 = _5754;
                            _1215 = _5755;
                        }
                        uint _5621;
                        uint _5627;
                        uint _5633;
                        uint _5639;
                        uint _5645;
                        uint _5651;
                        uint _5657;
                        uint _5663;
                        uint _5669;
                        uint _5675;
                        uint _5681;
                        uint _5687;
                        uint _5693;
                        uint _5699;
                        uint _5705;
                        uint _5711;
                        uint _5717;
                        uint _5723;
                        if (_1120)
                        {
                            _5621 = _1204;
                            _5627 = _1121;
                            _5633 = _1122;
                            _5639 = _1205;
                            _5645 = _1206;
                            _5651 = _1207;
                            _5657 = _1208;
                            _5663 = _1209;
                            _5669 = _1210;
                            _5675 = _1211;
                            _5681 = _1112;
                            _5687 = _1106;
                            _5693 = _1105;
                            _5699 = _1104;
                            _5705 = _1212;
                            _5711 = _1213;
                            _5717 = _1214;
                            _5723 = _1215;
                        }
                        else
                        {
                            float _1216 = asfloat(_1208);
                            bool _1217 = 10000.0f > _1216;
                            _5621 = _1217 ? _1208 : 3212836864u;
                            _5627 = _1121;
                            _5633 = _1122;
                            _5639 = 0u;
                            _5645 = _1217 ? 1023u : 4294967295u;
                            _5651 = 4294967295u;
                            _5657 = 4294967295u;
                            _5663 = 0u;
                            _5669 = 0u;
                            _5675 = 0u;
                            _5681 = _1112;
                            _5687 = _1106;
                            _5693 = _1105;
                            _5699 = _1104;
                            _5705 = (10000.0f <= _1216) ? 4294967295u : 0u;
                            _5711 = _1213;
                            _5717 = _1214;
                            _5723 = 4294967295u;
                        }
                        _5622 = _5621;
                        _5628 = _5627;
                        _5634 = _5633;
                        _5640 = _5639;
                        _5646 = _5645;
                        _5652 = _5651;
                        _5658 = _5657;
                        _5664 = _5663;
                        _5670 = _5669;
                        _5676 = _5675;
                        _5682 = _5681;
                        _5688 = _5687;
                        _5694 = _5693;
                        _5700 = _5699;
                        _5706 = _5705;
                        _5712 = _5711;
                        _5718 = _5717;
                        _5724 = _5723;
                        _5760 = true;
                    }
                    _5623 = _5622;
                    _5629 = _5628;
                    _5635 = _5634;
                    _5641 = _5640;
                    _5647 = _5646;
                    _5653 = _5652;
                    _5659 = _5658;
                    _5665 = _5664;
                    _5671 = _5670;
                    _5677 = _5676;
                    _5683 = _5682;
                    _5689 = _5688;
                    _5695 = _5694;
                    _5701 = _5700;
                    _5707 = _5706;
                    _5713 = _5712;
                    _5719 = _5718;
                    _5725 = _5724;
                    _5761 = _5760;
                }
                _5624 = _5623;
                _5630 = _5629;
                _5636 = _5635;
                _5642 = _5641;
                _5648 = _5647;
                _5654 = _5653;
                _5660 = _5659;
                _5666 = _5665;
                _5672 = _5671;
                _5678 = _5677;
                _5684 = _5683;
                _5690 = _5689;
                _5696 = _5695;
                _5702 = _5701;
                _5708 = _5707;
                _5714 = _5713;
                _5720 = _5719;
                _5726 = _5725;
                _5762 = _5761;
            }
            _5625 = _5624;
            _5631 = _5630;
            _5637 = _5636;
            _5643 = _5642;
            _5649 = _5648;
            _5655 = _5654;
            _5661 = _5660;
            _5667 = _5666;
            _5673 = _5672;
            _5679 = _5678;
            _5685 = _5684;
            _5691 = _5690;
            _5697 = _5696;
            _5703 = _5702;
            _5709 = _5708;
            _5715 = _5714;
            _5721 = _5720;
            _5727 = _5726;
            _5763 = _5762;
            _5765 = false;
        }
        _5626 = _5625;
        _5632 = _5631;
        _5638 = _5637;
        _5644 = _5643;
        _5650 = _5649;
        _5656 = _5655;
        _5662 = _5661;
        _5668 = _5667;
        _5674 = _5673;
        _5680 = _5679;
        _5686 = _5685;
        _5692 = _5691;
        _5698 = _5697;
        _5704 = _5703;
        _5710 = _5709;
        _5716 = _5715;
        _5722 = _5721;
        _5728 = _5727;
        _5764 = _5763;
        _5431 = _5765;
    }
    uint _1407;
    uint _1408;
    uint _1409;
    uint _1410;
    uint _1411;
    uint _1412;
    uint _1413;
    uint _1414;
    uint _1415;
    uint _1416;
    uint _1417;
    uint _1418;
    uint _1419;
    uint _1420;
    uint _1421;
    uint _1422;
    uint _1423;
    uint _1424;
    bool _5429;
    if (_5431)
    {
        _1407 = 3212836864u;
        _1408 = 31u;
        _1409 = 0u;
        _1410 = 0u;
        _1411 = 4294967295u;
        _1412 = 4294967295u;
        _1413 = 4294967295u;
        _1414 = 0u;
        _1415 = 0u;
        _1416 = 0u;
        _1417 = 0u;
        _1418 = 0u;
        _1419 = 0u;
        _1420 = 0u;
        _1421 = 4294967295u;
        _1422 = 0u;
        _1423 = 0u;
        _1424 = 4294967295u;
        _5429 = true;
    }
    else
    {
        _1407 = _5626;
        _1408 = _5632;
        _1409 = _5638;
        _1410 = _5644;
        _1411 = _5650;
        _1412 = _5656;
        _1413 = _5662;
        _1414 = _5668;
        _1415 = _5674;
        _1416 = _5680;
        _1417 = _5686;
        _1418 = _5692;
        _1419 = _5698;
        _1420 = _5704;
        _1421 = _5710;
        _1422 = _5716;
        _1423 = _5722;
        _1424 = _5728;
        _5429 = _5764;
    }
    if (_5429)
    {
        bool _1425 = 4294967295u == _1421;
        uint _2018;
        uint _2019;
        uint _2020;
        uint _2021;
        uint _2022;
        uint _2023;
        uint _2024;
        uint _2025;
        uint _2026;
        uint _2027;
        uint _2028;
        uint _2029;
        uint _2030;
        uint _2031;
        uint _2032;
        uint _2033;
        bool _5435;
        if (_1425)
        {
            float _1426 = asfloat(_898);
            float _1427 = 0.89999997615814208984375f * _1426;
            float _1430 = (_1426 == 0.0f) ? 0.0f : _1427;
            float _1432 = mad(_1430, _686, _413);
            uint _1433 = asuint(_1432);
            float _1434 = mad(_1430, _692, _411);
            uint _1435 = asuint(_1434);
            float _1436 = mad(_1430, _655, _415);
            uint _1437 = asuint(_1436);
            uint _1439 = (_1433 >> 23u) & 255u;
            bool _1443 = _1439 == 255u;
            bool _1444 = (_1433 & 8388607u) == 0u;
            uint _1449 = _1443 ? 9u : ((_1439 == 0u) ? (_1444 ? 6u : 7u) : 8u);
            uint _1456 = ((!_1444) && _1443) ? uint((_1433 & 4194304u) != 0u) : (((_1433 >> 31u) != 0u) ? (11u - _1449) : _1449);
            uint _1461 = (_1435 >> 23u) & 255u;
            bool _1465 = _1461 == 255u;
            bool _1466 = (_1435 & 8388607u) == 0u;
            uint _1471 = _1465 ? 9u : ((_1461 == 0u) ? (_1466 ? 6u : 7u) : 8u);
            uint _1478 = ((!_1466) && _1465) ? uint((_1435 & 4194304u) != 0u) : (((_1435 >> 31u) != 0u) ? (11u - _1471) : _1471);
            uint _1483 = (_1437 >> 23u) & 255u;
            bool _1487 = _1483 == 255u;
            bool _1488 = (_1437 & 8388607u) == 0u;
            uint _1493 = _1487 ? 9u : ((_1483 == 0u) ? (_1488 ? 6u : 7u) : 8u);
            uint _1500 = ((!_1488) && _1487) ? uint((_1437 & 4194304u) != 0u) : (((_1437 >> 31u) != 0u) ? (11u - _1493) : _1493);
            uint _1992;
            uint _1993;
            uint _1994;
            uint _1995;
            uint _1996;
            uint _1997;
            uint _1998;
            uint _1999;
            uint _2000;
            uint _2001;
            uint _2002;
            uint _2003;
            uint _2004;
            uint _2005;
            uint _2006;
            bool _5437;
            if ((((3u >> _1456) & 1u) != 0u) || ((((3u >> _1478) & 1u) != 0u) || (((3u >> _1500) & 1u) != 0u)))
            {
                _1992 = 3212836864u;
                _1993 = 4294967295u;
                _1994 = 4294967295u;
                _1995 = 4294967295u;
                _1996 = 0u;
                _1997 = 0u;
                _1998 = 0u;
                _1999 = _1435;
                _2000 = _1437;
                _2001 = 4294967295u;
                _2002 = 0u;
                _2003 = 0u;
                _2004 = 31u;
                _2005 = 0u;
                _2006 = 4294967295u;
                _5437 = true;
            }
            else
            {
                uint _5525;
                uint _5530;
                uint _5535;
                uint _5540;
                uint _5545;
                uint _5550;
                uint _5555;
                uint _5560;
                uint _5565;
                uint _5570;
                uint _5575;
                uint _5580;
                uint _5585;
                uint _5590;
                uint _5595;
                bool _5771;
                if ((((516u >> _1478) & 1u) != 0u) || ((((516u >> _1456) & 1u) != 0u) || (((516u >> _1500) & 1u) != 0u)))
                {
                    _5525 = 3212836864u;
                    _5530 = 4294967295u;
                    _5535 = 4294967295u;
                    _5540 = 4294967295u;
                    _5545 = 0u;
                    _5550 = 0u;
                    _5555 = 0u;
                    _5560 = _1435;
                    _5565 = _1437;
                    _5570 = 4294967295u;
                    _5575 = 0u;
                    _5580 = 0u;
                    _5585 = 31u;
                    _5590 = 0u;
                    _5595 = 4294967295u;
                    _5771 = true;
                }
                else
                {
                    uint _1518 = (_693 >> 23u) & 255u;
                    bool _1522 = _1518 == 255u;
                    bool _1523 = (_693 & 8388607u) == 0u;
                    uint _1528 = _1522 ? 9u : ((_1518 == 0u) ? (_1523 ? 6u : 7u) : 8u);
                    uint _1535 = ((!_1523) && _1522) ? uint((_693 & 4194304u) != 0u) : (((_693 >> 31u) != 0u) ? (11u - _1528) : _1528);
                    uint _1540 = (_687 >> 23u) & 255u;
                    bool _1544 = _1540 == 255u;
                    bool _1545 = (_687 & 8388607u) == 0u;
                    uint _1550 = _1544 ? 9u : ((_1540 == 0u) ? (_1545 ? 6u : 7u) : 8u);
                    uint _1557 = ((!_1545) && _1544) ? uint((_687 & 4194304u) != 0u) : (((_687 >> 31u) != 0u) ? (11u - _1550) : _1550);
                    uint _1562 = (_656 >> 23u) & 255u;
                    bool _1566 = _1562 == 255u;
                    bool _1567 = (_656 & 8388607u) == 0u;
                    uint _1572 = _1566 ? 9u : ((_1562 == 0u) ? (_1567 ? 6u : 7u) : 8u);
                    uint _1579 = ((!_1567) && _1566) ? uint((_656 & 4194304u) != 0u) : (((_656 >> 31u) != 0u) ? (11u - _1572) : _1572);
                    uint _5524;
                    uint _5529;
                    uint _5534;
                    uint _5539;
                    uint _5544;
                    uint _5549;
                    uint _5554;
                    uint _5559;
                    uint _5564;
                    uint _5569;
                    uint _5574;
                    uint _5579;
                    uint _5584;
                    uint _5589;
                    uint _5594;
                    bool _5770;
                    if ((((3u >> _1535) & 1u) != 0u) || ((((3u >> _1557) & 1u) != 0u) || (((3u >> _1579) & 1u) != 0u)))
                    {
                        _5524 = 3212836864u;
                        _5529 = 4294967295u;
                        _5534 = 4294967295u;
                        _5539 = 4294967295u;
                        _5544 = 0u;
                        _5549 = 0u;
                        _5554 = 0u;
                        _5559 = _1435;
                        _5564 = _1437;
                        _5569 = 4294967295u;
                        _5574 = 0u;
                        _5579 = 0u;
                        _5584 = 31u;
                        _5589 = 0u;
                        _5594 = 4294967295u;
                        _5770 = true;
                    }
                    else
                    {
                        uint _5523;
                        uint _5528;
                        uint _5533;
                        uint _5538;
                        uint _5543;
                        uint _5548;
                        uint _5553;
                        uint _5558;
                        uint _5563;
                        uint _5568;
                        uint _5573;
                        uint _5578;
                        uint _5583;
                        uint _5588;
                        uint _5593;
                        bool _5769;
                        if ((((516u >> _1535) & 1u) != 0u) || ((((516u >> _1557) & 1u) != 0u) || (((516u >> _1579) & 1u) != 0u)))
                        {
                            _5523 = 3212836864u;
                            _5528 = 4294967295u;
                            _5533 = 4294967295u;
                            _5538 = 4294967295u;
                            _5543 = 0u;
                            _5548 = 0u;
                            _5553 = 0u;
                            _5558 = _1435;
                            _5563 = _1437;
                            _5568 = 4294967295u;
                            _5573 = 0u;
                            _5578 = 0u;
                            _5583 = 31u;
                            _5588 = 0u;
                            _5593 = 4294967295u;
                            _5769 = true;
                        }
                        else
                        {
                            uint _1607 = (_622 >= 0.0f) ? asuint(_622) : 1176256512u;
                            _66[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                            float _1610 = asfloat(_1607);
                            bool _1642 = ((((((0.0f <= _1610) && (!(isnan(_1432) || isnan(_1432)))) && (!(isnan(_1434) || isnan(_1434)))) && (!(isnan(_1436) || isnan(_1436)))) && (!(isnan(_686) || isnan(_686)))) && (!(isnan(_692) || isnan(_692)))) && (!(isnan(_655) || isnan(_655)));
                            if (_1642)
                            {
                                RayDesc _7ident = {float3(_1432, _1434, _1436), 0.0f, float3(_686, _692, _655), _1610};
                                // Site 2 (console entry 0x1918): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                _1611.TraceRayInline(_48, 2u, 88u, _7ident);
                            }
                            uint _1647;
                            uint _1648;
                            uint _1650;
                            uint _1652;
                            uint _1654;
                            uint _1656;
                            uint _1658;
                            uint _1660;
                            uint _1662;
                            _1647 = 0u;
                            _1648 = 1176256512u;
                            _1650 = 0u;
                            _1652 = 1176256512u;
                            _1654 = 1176256512u;
                            _1656 = 1176256512u;
                            _1658 = 1176256512u;
                            _1660 = 0u;
                            _1662 = 31u;
                            uint _1657;
                            uint _1649;
                            uint _1651;
                            uint _1653;
                            uint _1655;
                            uint _1659;
                            uint _1661;
                            uint _1663;
                            uint _1665;
                            uint site2_count = 0u;
                            uint site2_cap = 0u;
                            uint _1664 = 0u;
                            for (;;)
                            {
                                bool _1667;
                                if (_1642)
                                {
                                    bool _1666 = _1611.Proceed();
                                    _1667 = _1666;
                                }
                                else
                                {
                                    _1667 = false;
                                }
                                if (!(0u != uint(_1667)))
                                {
                                    break;
                                }
                                // The title's stop (console 0x1ad4-0x1adc): the count past 0xfffe ends the walk with
                                // the cap flag all ones.
                                site2_count = site2_count + 1u;
                                if (site2_count > 65534u)
                                {
                                    _1611.Abort();
                                    site2_cap = 4294967295u;
                                    break;
                                }
                                float _1834 = _1611.CandidateTriangleRayT();
                                bool _1835 = _1611.CandidateTriangleFrontFace();
                                uint _1836 = asuint(_1834);
                                uint _1838 = _1611.CandidateInstanceID();
                                uint _1839 = _1611.CandidateInstanceContributionToHitGroupIndex();
                                uint _1840 = _1611.CandidateGeometryIndex();
                                uint _1842 = _1611.CandidatePrimitiveIndex();
                                uint _1845 = ((_1840 << 8u) >> 8u) + (16777215u & _1839);
                                uint _1846 = _1845 * 116u;
                                uint _1851 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                                uint _1859 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1851, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1860 = _1846 + _1859;
                                uint _1863 = min(_1851, 999999u);
                                uint _1870 = asuint(asfloat(heap_ByteAddressBuffer(_1863).Load<uint>((min(((_1860 < _1859) ? _1846 : _1860), 2147483584u) >> 2u) * 4 + 0)));
                                bool _1872 = 0u == (4096u & _1870);
                                uint _1979;
                                if (_1872)
                                {
                                    uint _1873 = 2048u & _1870;
                                    bool _1874 = 0u == _1873;
                                    uint _1959;
                                    uint _1960;
                                    uint _1961;
                                    uint _1962;
                                    uint _1963;
                                    uint _1964;
                                    if (_1874)
                                    {
                                        uint _1875 = 245760u & _1870;
                                        bool _1876 = 0u == _1875;
                                        uint _1936;
                                        uint _1937;
                                        uint _1938;
                                        uint _1939;
                                        uint _1940;
                                        uint _1941;
                                        if (_1876)
                                        {
                                            uint _1877 = _1846 + 4u;
                                            uint _1882 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                                            uint _1890 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1882, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _1891 = _1877 + _1890;
                                            uint _1894 = min(_1882, 999999u);
                                            bool _1905 = 254u == (_1835 ? 254u : 255u);
                                            bool _1908 = 1u == (1u & (_1870 >> 9u));
                                            bool _1909 = 1u == (1u & (_1870 >> 8u));
                                            uint _1915 = (_1905 || (_1909 || (0u != ((asuint(asfloat(heap_ByteAddressBuffer(_1894).Load<uint>((min(((_1891 < _1890) ? _1877 : _1891), 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _1870))))) ? 1176256512u : _1836;
                                            uint _1921 = _1648 | _1915;
                                            uint _1930;
                                            uint _1931;
                                            if (_1908 ? (!(_1834 < asfloat(_1654))) : true)
                                            {
                                                _1930 = _1662;
                                                _1931 = _1654;
                                            }
                                            else
                                            {
                                                _1930 = 1023u & _1838;
                                                _1931 = _1836;
                                            }
                                            _1936 = asuint(((_1921 & 2147483647u) == 0u) ? asfloat(_1921) : min(asfloat(_1648), asfloat(_1915)));
                                            _1937 = _1930;
                                            _1938 = _1660;
                                            _1939 = _1658;
                                            _1940 = (_1905 ? (!_1908) : (_1908 ? false : _1909)) ? 4294967295u : 0u;
                                            _1941 = _1931;
                                        }
                                        else
                                        {
                                            _1936 = _1870;
                                            _1937 = _1845;
                                            _1938 = _1875;
                                            _1939 = 0u;
                                            _1940 = 0u;
                                            _1941 = _1664;
                                        }
                                        uint _5605;
                                        uint _5606;
                                        uint _5607;
                                        uint _5608;
                                        uint _5609;
                                        uint _5610;
                                        if (_1876)
                                        {
                                            _5605 = _1936;
                                            _5606 = _1937;
                                            _5607 = _1938;
                                            _5608 = _1939;
                                            _5609 = _1940;
                                            _5610 = _1941;
                                        }
                                        else
                                        {
                                            uint _1951;
                                            uint _1952;
                                            if ((_1834 < asfloat(_1658)) ? (!(0u == (131072u & _1936))) : true)
                                            {
                                                _1951 = _1660;
                                                _1952 = _1658;
                                            }
                                            else
                                            {
                                                _1951 = (_1937 | (_1842 << 15u)) | 16384u;
                                                _1952 = _1836;
                                            }
                                            _5605 = _1648;
                                            _5606 = _1662;
                                            _5607 = _1951;
                                            _5608 = _1952;
                                            _5609 = 0u;
                                            _5610 = _1654;
                                        }
                                        _1959 = _5605;
                                        _1960 = _5606;
                                        _1961 = _5607;
                                        _1962 = _5608;
                                        _1963 = _5609;
                                        _1964 = _5610;
                                    }
                                    else
                                    {
                                        _1959 = _1870;
                                        _1960 = _1845;
                                        _1961 = _1873;
                                        _1962 = 0u;
                                        _1963 = 0u;
                                        _1964 = _1664;
                                    }
                                    uint _5596;
                                    uint _5597;
                                    uint _5598;
                                    uint _5599;
                                    uint _5600;
                                    uint _5601;
                                    uint _5602;
                                    uint _5603;
                                    uint _5604;
                                    if (_1874)
                                    {
                                        _5596 = _1959;
                                        _5597 = _1650;
                                        _5598 = _1652;
                                        _5599 = _1964;
                                        _5600 = _1962;
                                        _5601 = _1961;
                                        _5602 = _1960;
                                        _5603 = _1963;
                                        _5604 = _1964;
                                    }
                                    else
                                    {
                                        uint _1969;
                                        uint _1970;
                                        if (_1834 < asfloat(_1652))
                                        {
                                            _1969 = 1u + (1023u & _1838);
                                            _1970 = _1836;
                                        }
                                        else
                                        {
                                            _1969 = _1650;
                                            _1970 = _1652;
                                        }
                                        _5596 = _1648;
                                        _5597 = _1969;
                                        _5598 = _1970;
                                        _5599 = _1654;
                                        _5600 = _1658;
                                        _5601 = _1660;
                                        _5602 = _1662;
                                        _5603 = 0u;
                                        _5604 = _1654;
                                    }
                                    _1649 = _5596;
                                    _1651 = _5597;
                                    _1653 = _5598;
                                    _1655 = _5599;
                                    _1659 = _5600;
                                    _1661 = _5601;
                                    _1663 = _5602;
                                    _1979 = _5603;
                                    _1665 = _5604;
                                }
                                else
                                {
                                    _1649 = _1648;
                                    _1651 = _1650;
                                    _1653 = _1652;
                                    _1655 = _1654;
                                    _1659 = _1658;
                                    _1661 = _1660;
                                    _1663 = _1662;
                                    _1979 = 0u;
                                    _1665 = _1664;
                                }
                                bool _1980 = !_1872;
                                uint _1983 = _1656 | _1836;
                                _1657 = _1980 ? asuint(((_1983 & 2147483647u) == 0u) ? asfloat(_1983) : min(asfloat(_1656), _1834)) : _1656;
                                if ((_1980 ? 0u : _1979) == 4294967295u)
                                {
                                    _1611.CommitNonOpaqueTriangleHit();
                                }
                                _1647 = 1u;
                                _1648 = _1649;
                                _1650 = _1651;
                                _1652 = _1653;
                                _1654 = _1655;
                                _1656 = _1657;
                                _1658 = _1659;
                                _1660 = _1661;
                                _1662 = _1663;
                                _1664 = _1665;
                            }
                            uint _5522;
                            uint _5527;
                            uint _5532;
                            uint _5537;
                            uint _5542;
                            uint _5547;
                            uint _5552;
                            uint _5557;
                            uint _5562;
                            uint _5567;
                            uint _5572;
                            uint _5577;
                            uint _5582;
                            uint _5587;
                            uint _5592;
                            bool _5768;
                            {
                                bool _1683;
                                float _1684;
                                bool _1685;
                                float _1686;
                                float _1687;
                                uint _1688;
                                uint _1689;
                                uint _1690;
                                uint _1691;
                                if (_1642)
                                {
                                    uint _1670 = _1611.CommittedStatus();
                                    float _1672 = _1611.CommittedRayT();
                                    bool _1673 = false;
                                    float2 _1674 = 0.0f.xx;
                                    float2 _1676 = 0.0f.xx;
                                    uint _1678 = 0u;
                                    uint _1679 = 0u;
                                    uint _1680 = 0u;
                                    uint _1682 = 0u;
                                    // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                    [branch] if (_1670 == 1u)
                                    {
                                        _1673 = _1611.CommittedTriangleFrontFace();
                                        _1674 = _1611.CommittedTriangleBarycentrics();
                                        _1676 = _1611.CommittedTriangleBarycentrics();
                                        _1678 = _1611.CommittedInstanceContributionToHitGroupIndex();
                                        _1679 = _1611.CommittedInstanceIndex();
                                        _1680 = _1611.CommittedGeometryIndex();
                                        _1682 = _1611.CommittedPrimitiveIndex();
                                    }
                                    _1683 = _1670 == 1u;
                                    _1684 = _1672;
                                    _1685 = _1673;
                                    _1686 = _1674.x;
                                    _1687 = _1676.y;
                                    _1688 = _1678;
                                    _1689 = _1679;
                                    _1690 = _1680 << 8u;
                                    _1691 = _1682;
                                }
                                else
                                {
                                    _1683 = false;
                                    _1684 = 0.0f;
                                    _1685 = false;
                                    _1686 = 0.0f;
                                    _1687 = 0.0f;
                                    _1688 = 0u;
                                    _1689 = 0u;
                                    _1690 = 0u;
                                    _1691 = 0u;
                                }
                                uint _1695 = _1683 ? _1688 : 0u;
                                uint _1697 = _1683 ? _1690 : 0u;
                                uint _1700 = uint(_1683);
                                uint _1701 = _1683 ? asuint(_1684) : _1607;
                                float _1707 = asfloat(_1701);
                                uint _1710 = (asfloat(_1658) < _1707) ? _1660 : 0u;
                                bool _1714 = 0u != _1700;
                                uint _1715 = uint(asfloat(_1656) <= _1707);
                                uint _1716 = _1714 ? ((4u > (4u & _1700)) ? 1u : 2u) : 0u;
                                // The walk's cap flag counts as a hit (0x2444, 0x2448), and the ray then takes the
                                // nearest back face for its result (0x2474, 0x24a0).
                                bool _1719 = (4294967295u == site2_cap) || (0u != _1716);
                                uint _1720 = (asfloat(_1654) <= _1707) ? _1662 : 31u;
                                uint _1808;
                                uint _1809;
                                uint _1810;
                                uint _1811;
                                uint _1812;
                                uint _1813;
                                uint _1814;
                                uint _1815;
                                uint _1816;
                                uint _1817;
                                if (_1719 ? false : true)
                                {
                                    _1808 = _1701;
                                    _1809 = _1700;
                                    _1810 = _1716;
                                    _1811 = _1648;
                                    _1812 = _1652;
                                    _1813 = _1435;
                                    _1814 = _1437;
                                    _1815 = _1654;
                                    _1816 = _1660;
                                    _1817 = _1647;
                                }
                                else
                                {
                                    float _1723 = asfloat(_1648);
                                    float _1724 = 9.9999997473787516355514526367188e-05f + _1723;
                                    uint64_t _1726 = uint64_t(_1700 >> 3u) << 6ull;
                                    uint _1727 = uint(_1726);
                                    uint _1729 = uint(_1726 >> 32ull);
                                    uint _1735 = ((_394 & 255u) + _1729) + uint(_1719 ? ((_1727 + (_393 & 4294967040u)) < _1727) : false);
                                    bool _1736 = (4294967295u == site2_cap) || (_1707 > _1724);
                                    bool _1740 = _1719 ? (_1714 ? (!_1714) : true) : true;
                                    uint _1742;
                                    if (_1740)
                                    {
                                        _1742 = 0u;
                                    }
                                    else
                                    {
                                        _1742 = _1697 >> 8u;
                                    }
                                    uint _1743 = _1742 + (16777215u & _1695);
                                    bool _1744 = _1719 ? _1736 : false;
                                    uint _1756;
                                    uint _1757;
                                    if (_1719 ? (_1714 ? _1736 : true) : true)
                                    {
                                        _1756 = _1744 ? 1023u : 0u;
                                        _1757 = _1742;
                                    }
                                    else
                                    {
                                        _1756 = _1697 >> 8u;
                                        _1757 = _1729 + uint(_1719 ? (_1714 && (_1714 && (_1736 ? false : (_1727 < 0u)))) : false);
                                    }
                                    uint _1759 = _1701 | _1648;
                                    uint _1765 = _1744 ? asuint(((_1759 & 2147483647u) == 0u) ? asfloat(_1759) : min(_1707, _1723)) : _1701;
                                    uint _1769 = _1744 ? 0u : _1652;
                                    uint _5611;
                                    uint _5612;
                                    uint _5613;
                                    uint _5614;
                                    uint _5615;
                                    uint _5616;
                                    uint _5617;
                                    uint _5618;
                                    uint _5619;
                                    if (_1719 ? _1736 : true)
                                    {
                                        _5611 = _1765;
                                        _5612 = _1756;
                                        _5613 = _1744 ? 4294967295u : _1757;
                                        _5614 = _1744 ? 4294967295u : _1648;
                                        _5615 = _1769;
                                        _5616 = _1695;
                                        _5617 = _1735;
                                        _5618 = _1743;
                                        _5619 = _1744 ? 0u : _1727;
                                    }
                                    else
                                    {
                                        uint _1789;
                                        uint _1790;
                                        uint _1791;
                                        if (_1740)
                                        {
                                            _1789 = 4294967295u;
                                            _1790 = _1695;
                                            _1791 = _1735;
                                        }
                                        else
                                        {
                                            uint _1772 = 7u & _1700;
                                            uint _1780 = (_1719 ? (_1714 && (_1714 && (_1736 ? false : (2u > _1772)))) : false) ? ((_1772 << 2u) + 52u) : 52u;
                                            uint _1781 = _1780 + _1727;
                                            _1789 = _1683 ? _1691 : 0u;
                                            _1790 = _1781;
                                            _1791 = _1729 + uint(_1719 ? (_1714 && (_1714 && (_1736 ? false : (_1781 < _1780)))) : false);
                                        }
                                        _5611 = _1765;
                                        _5612 = _1756;
                                        _5613 = _1789;
                                        _5614 = 65535u & (_1683 ? _1689 : 0u);
                                        _5615 = uint(_1719 ? (_1736 ? false : (254u == (_1683 ? (_1685 ? 254u : 255u) : _1420))) : false);
                                        _5616 = _1790;
                                        _5617 = _1791;
                                        _5618 = _1743;
                                        _5619 = (_1719 ? (_1736 ? false : (asfloat(_1769) <= asfloat(_1765))) : false) ? _1650 : 0u;
                                    }
                                    _1808 = _5611;
                                    _1809 = _5612;
                                    _1810 = _5613;
                                    _1811 = _5614;
                                    _1812 = _5615;
                                    _1813 = _5616;
                                    _1814 = _5617;
                                    _1815 = _5618;
                                    _1816 = _5619;
                                    _1817 = 0u;
                                }
                                uint _5521;
                                uint _5526;
                                uint _5531;
                                uint _5536;
                                uint _5541;
                                uint _5546;
                                uint _5551;
                                uint _5556;
                                uint _5561;
                                uint _5566;
                                uint _5571;
                                uint _5576;
                                uint _5581;
                                uint _5586;
                                uint _5591;
                                if (_1719)
                                {
                                    _5521 = _1808;
                                    _5526 = _1809;
                                    _5531 = _1810;
                                    _5536 = _1811;
                                    _5541 = _1683 ? asuint(_1687) : _1418;
                                    _5546 = _1812;
                                    _5551 = _1683 ? asuint(_1686) : _1419;
                                    _5556 = _1813;
                                    _5561 = _1814;
                                    _5566 = _1815;
                                    _5571 = _1715;
                                    _5576 = _1710;
                                    _5581 = _1720;
                                    _5586 = _1816;
                                    _5591 = _1817;
                                }
                                else
                                {
                                    float _1818 = asfloat(_1811);
                                    bool _1819 = 10000.0f > _1818;
                                    _5521 = _1819 ? _1811 : 3212836864u;
                                    _5526 = _1819 ? 1023u : 4294967295u;
                                    _5531 = 4294967295u;
                                    _5536 = 4294967295u;
                                    _5541 = 0u;
                                    _5546 = 0u;
                                    _5551 = 0u;
                                    _5556 = _1813;
                                    _5561 = _1814;
                                    _5566 = 4294967295u;
                                    _5571 = _1715;
                                    _5576 = _1710;
                                    _5581 = _1720;
                                    _5586 = 0u;
                                    _5591 = (10000.0f <= _1818) ? 4294967295u : 0u;
                                }
                                _5522 = _5521;
                                _5527 = _5526;
                                _5532 = _5531;
                                _5537 = _5536;
                                _5542 = _5541;
                                _5547 = _5546;
                                _5552 = _5551;
                                _5557 = _5556;
                                _5562 = _5561;
                                _5567 = _5566;
                                _5572 = _5571;
                                _5577 = _5576;
                                _5582 = _5581;
                                _5587 = _5586;
                                _5592 = _5591;
                                _5768 = true;
                            }
                            _5523 = _5522;
                            _5528 = _5527;
                            _5533 = _5532;
                            _5538 = _5537;
                            _5543 = _5542;
                            _5548 = _5547;
                            _5553 = _5552;
                            _5558 = _5557;
                            _5563 = _5562;
                            _5568 = _5567;
                            _5573 = _5572;
                            _5578 = _5577;
                            _5583 = _5582;
                            _5588 = _5587;
                            _5593 = _5592;
                            _5769 = _5768;
                        }
                        _5524 = _5523;
                        _5529 = _5528;
                        _5534 = _5533;
                        _5539 = _5538;
                        _5544 = _5543;
                        _5549 = _5548;
                        _5554 = _5553;
                        _5559 = _5558;
                        _5564 = _5563;
                        _5569 = _5568;
                        _5574 = _5573;
                        _5579 = _5578;
                        _5584 = _5583;
                        _5589 = _5588;
                        _5594 = _5593;
                        _5770 = _5769;
                    }
                    _5525 = _5524;
                    _5530 = _5529;
                    _5535 = _5534;
                    _5540 = _5539;
                    _5545 = _5544;
                    _5550 = _5549;
                    _5555 = _5554;
                    _5560 = _5559;
                    _5565 = _5564;
                    _5570 = _5569;
                    _5575 = _5574;
                    _5580 = _5579;
                    _5585 = _5584;
                    _5590 = _5589;
                    _5595 = _5594;
                    _5771 = _5770;
                }
                _1992 = _5525;
                _1993 = _5530;
                _1994 = _5535;
                _1995 = _5540;
                _1996 = _5545;
                _1997 = _5550;
                _1998 = _5555;
                _1999 = _5560;
                _2000 = _5565;
                _2001 = _5570;
                _2002 = _5575;
                _2003 = _5580;
                _2004 = _5585;
                _2005 = _5590;
                _2006 = _5595;
                _5437 = _5771;
            }
            uint _5505;
            uint _5506;
            uint _5507;
            uint _5508;
            uint _5509;
            uint _5510;
            uint _5511;
            uint _5512;
            uint _5513;
            uint _5514;
            uint _5515;
            uint _5516;
            uint _5517;
            uint _5518;
            uint _5519;
            uint _5520;
            bool _5766;
            if (_5437)
            {
                _5505 = _1992;
                _5506 = (31u == _2004) ? _1408 : _2004;
                _5507 = (0u != _2002) ? _2002 : _1409;
                _5508 = (0u == _2005) ? _1410 : _2005;
                _5509 = _1993;
                _5510 = _1994;
                _5511 = _1995;
                _5512 = _1996;
                _5513 = _1997;
                _5514 = _1998;
                _5515 = (0u == _2003) ? _1417 : _2003;
                _5516 = uint(!(4294967295u == _2006));
                _5517 = asuint(_1430);
                _5518 = _1999;
                _5519 = _2000;
                _5520 = _2001;
                _5766 = true;
            }
            else
            {
                _5505 = _491;
                _5506 = _491;
                _5507 = _491;
                _5508 = _491;
                _5509 = _491;
                _5510 = _491;
                _5511 = _491;
                _5512 = _491;
                _5513 = _491;
                _5514 = _491;
                _5515 = _491;
                _5516 = _491;
                _5517 = _491;
                _5518 = _491;
                _5519 = _491;
                _5520 = _491;
                _5766 = false;
            }
            _2018 = _5505;
            _2019 = _5506;
            _2020 = _5507;
            _2021 = _5508;
            _2022 = _5509;
            _2023 = _5510;
            _2024 = _5511;
            _2025 = _5512;
            _2026 = _5513;
            _2027 = _5514;
            _2028 = _5515;
            _2029 = _5516;
            _2030 = _5517;
            _2031 = _5518;
            _2032 = _5519;
            _2033 = _5520;
            _5435 = _5766;
        }
        else
        {
            _2018 = _1407;
            _2019 = _1408;
            _2020 = _1409;
            _2021 = _1410;
            _2022 = _1411;
            _2023 = _1412;
            _2024 = _1413;
            _2025 = _1414;
            _2026 = _1415;
            _2027 = _1416;
            _2028 = _1417;
            _2029 = _1418;
            _2030 = _1421;
            _2031 = _1422;
            _2032 = _1423;
            _2033 = _1424;
            _5435 = true;
        }
        if (_5435)
        {
            bool _2034 = !_1425;
            bool _2037 = 0u != (_2034 ? 1u : _2029);
            float _2040 = asfloat(_2034 ? 0u : _2030) + asfloat(_2018);
            uint _2042 = _2037 ? asuint(_2040) : _2018;
            uint _2043 = uint(_2037);
            uint _2531;
            uint _2532;
            bool _5441;
            if (31u != _2019)
            {
                uint _2053 = asuint(asfloat(table_lists.Load<uint>((min((((_116 + 480u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                uint _2054 = min(_2053, 999999u);
                uint _2063 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2053, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                float _2064 = 1.0f / _655;
                uint _2070 = _2019 * 4u;
                uint _2071 = _2070 + _2063;
                uint _2079 = asuint(asfloat(heap_ByteAddressBuffer(_2054).Load<uint>((min(((_2071 < _2063) ? _2070 : _2071), 2147483584u) >> 2u) * 4 + 0)));
                uint _2084 = asuint(asfloat(table_lists.Load<uint>((_121 >> 2u) * 4 + 0)));
                uint _2085 = min(_2084, 999999u);
                uint _2094 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2084, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                uint _2095 = 1588u + _2094;
                uint _2104 = 1592u + _2094;
                uint _2113 = 1596u + _2094;
                uint _2122 = 1600u + _2094;
                float _2130 = asfloat(heap_ByteAddressBuffer(_2085).Load<uint>((min(((_2122 < _2094) ? 1600u : _2122), 2147483584u) >> 2u) * 4 + 0));
                uint _2131 = 1680u + _2094;
                float _2142 = (-0.0f) - _415;
                float _2145 = _229 + mad(spvUnpackHalf2x16(_2079).x, 1.0f, _2142);
                float _2146 = asfloat(((0.0f < _655) || (0.0f > _655)) ? asuint(_2064) : 0u);
                float _2147 = _2145 * _2146;
                float _2151 = ((_2145 == 0.0f) || (_2146 == 0.0f)) ? 0.0f : _2147;
                uint _2152 = asuint(_2151);
                float _2160 = (((953267991u | _2152) & 2147483647u) == 0u) ? asfloat(953267991u & _2152) : max(9.9999997473787516355514526367188e-05f, _2151);
                float _2161 = mad(_2160, _686, _413);
                float _2162 = mad(_2160, _692, _411);
                float _2163 = mad(_2160, _655, _415);
                uint _2165 = asuint(mad(_2130, _2161, asfloat(heap_ByteAddressBuffer(_2085).Load<uint>((min(((_2095 < _2094) ? 1588u : _2095), 2147483584u) >> 2u) * 4 + 0))));
                uint _2167 = asuint(mad(_2130, _2162, asfloat(heap_ByteAddressBuffer(_2085).Load<uint>((min(((_2104 < _2094) ? 1592u : _2104), 2147483584u) >> 2u) * 4 + 0))));
                uint _2172;
                uint _2174;
                _2172 = 0u;
                _2174 = asuint(mad(asfloat(heap_ByteAddressBuffer(_2085).Load<uint>((min(((_2131 < _2094) ? 1680u : _2131), 2147483584u) >> 2u) * 4 + 0)), _2163, asfloat(heap_ByteAddressBuffer(_2085).Load<uint>((min(((_2113 < _2094) ? 1596u : _2113), 2147483584u) >> 2u) * 4 + 0))));
                bool _5443;
                uint _2170 = 0u;
                uint _2176 = _2167;
                uint _2178 = _2165;
                float _2180;
                float _2183;
                float _2186;
                uint _2189;
                uint _2190;
                uint _2191;
                bool _2194;
                for (;;)
                {
                    _2180 = asfloat(_2178);
                    _2183 = asfloat(_2176);
                    _2186 = asfloat(_2174);
                    _2189 = 2147483647u & _2178;
                    _2190 = 2147483647u & _2176;
                    _2191 = 2147483647u & _2174;
                    _2194 = (abs(_2180) >= 1.0f) ? false : ((abs(_2183) >= 1.0f) ? false : (!(abs(_2186) >= 1.0f)));
                    uint _2223;
                    if (_2194)
                    {
                        _2223 = 0u;
                    }
                    else
                    {
                        uint _2199 = asuint(asfloat(table_lists.Load<uint>((_121 >> 2u) * 4 + 0)));
                        uint _2200 = min(_2199, 999999u);
                        uint _2209 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2199, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2210 = 1840u + _2209;
                        _2223 = ((asuint(asfloat(heap_ByteAddressBuffer(_2200).Load<uint>((min(((_2210 < _2209) ? 1840u : _2210), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _2172) ? 4294967295u : 0u;
                    }
                    if (4294967295u == _2223)
                    {
                        uint _2173 = _2172 + 1u;
                        uint _5070 = _2173 << 4u;
                        uint _5071 = _5070 + 1588u;
                        uint _5072 = _5070 + 1680u;
                        uint _5077 = asuint(asfloat(table_lists.Load<uint>((_121 >> 2u) * 4 + 0)));
                        uint _5078 = min(_5077, 999999u);
                        uint _5087 = asuint(asfloat(view_shifts.Load<uint>((min((min(_5077, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _5088 = _5071 + _5087;
                        uint _5096 = _5071 + 4u;
                        uint _5097 = _5096 + _5087;
                        uint _5105 = _5071 + 8u;
                        uint _5106 = _5105 + _5087;
                        uint _5114 = _5071 + 12u;
                        uint _5115 = _5114 + _5087;
                        float _5122 = asfloat(heap_ByteAddressBuffer(_5078).Load<uint>((min(((_5115 < _5087) ? _5114 : _5115), 2147483584u) >> 2u) * 4 + 0));
                        uint _5123 = _5072 + _5087;
                        uint _2171 = _2170 + 1u;
                        if (_2171 < 4096u)
                        {
                            _2170 = _2171;
                            _2172 = _2173;
                            _2174 = asuint(mad(asfloat(heap_ByteAddressBuffer(_5078).Load<uint>((min(((_5123 < _5087) ? _5072 : _5123), 2147483584u) >> 2u) * 4 + 0)), _2163, asfloat(heap_ByteAddressBuffer(_5078).Load<uint>((min(((_5106 < _5087) ? _5105 : _5106), 2147483584u) >> 2u) * 4 + 0))));
                            _2176 = asuint(mad(_5122, _2162, asfloat(heap_ByteAddressBuffer(_5078).Load<uint>((min(((_5097 < _5087) ? _5096 : _5097), 2147483584u) >> 2u) * 4 + 0))));
                            _2178 = asuint(mad(_5122, _2161, asfloat(heap_ByteAddressBuffer(_5078).Load<uint>((min(((_5088 < _5087) ? _5071 : _5088), 2147483584u) >> 2u) * 4 + 0))));
                            continue;
                        }
                        else
                        {
                            _5443 = false;
                            break;
                        }
                    }
                    else
                    {
                        _5443 = true;
                        break;
                    }
                }
                uint _5485;
                uint _5486;
                bool _5772;
                if (_5443)
                {
                    uint _2514;
                    uint _2515;
                    if ((1.0f < asfloat(_2189)) || ((1.0f < asfloat(_2190)) || (1.0f < asfloat(_2191))))
                    {
                        _2514 = _2189;
                        _2515 = _2174;
                    }
                    else
                    {
                        uint _2237 = asuint(asfloat(table_lists.Load<uint>((_121 >> 2u) * 4 + 0)));
                        uint _2238 = min(_2237, 999999u);
                        uint _2247 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2237, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2248 = 1420u + _2247;
                        uint _2256 = asuint(asfloat(heap_ByteAddressBuffer(_2238).Load<uint>((min(((_2248 < _2247) ? 1420u : _2248), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2257 = 1424u + _2247;
                        uint _2265 = asuint(asfloat(heap_ByteAddressBuffer(_2238).Load<uint>((min(((_2257 < _2247) ? 1424u : _2257), 2147483584u) >> 2u) * 4 + 0)));
                        float _2266 = mad(_2186, 0.5f, 0.5f);
                        float _2267 = mad(_2180, 0.5f, 0.5f);
                        float _2268 = float(_2265);
                        float _2269 = float(_2256);
                        float _2271 = _2268 * _2266;
                        float _2275 = ((_2268 == 0.0f) || (_2266 == 0.0f)) ? 0.0f : _2271;
                        float _2276 = mad(_2183, 0.5f, 0.5f);
                        uint _2278 = uint(int(mad(_2268, _2266, -0.5f)));
                        float _2280 = _2269 * _2276;
                        bool _2281 = _2269 == 0.0f;
                        float _2284 = (_2281 || (_2276 == 0.0f)) ? 0.0f : _2280;
                        uint _2285 = uint(int(mad(_2269, _2267, -0.5f)));
                        float _2286 = _2269 * _2267;
                        float _2289 = (_2281 || (_2267 == 0.0f)) ? 0.0f : _2286;
                        uint _2290 = uint(int(mad(_2269, _2276, -0.5f)));
                        uint _2445;
                        uint _2296;
                        uint _2298;
                        uint _2300;
                        uint _2302;
                        uint _2291 = 0u;
                        uint _2293 = 0u;
                        uint _2295 = 4294967295u;
                        uint _2297 = 4294967295u;
                        uint _2299 = 4294967295u;
                        uint _2301 = 0u;
                        bool _2304;
                        uint _2305;
                        bool _2306;
                        bool _2307;
                        bool _2309;
                        for (;;)
                        {
                            _2304 = _2256 <= _2290;
                            _2305 = (_2293 >> 2u) + _2285;
                            _2306 = _2265 <= _2278;
                            _2307 = _2256 <= _2305;
                            _2309 = _2304 || (_2306 || _2307);
                            uint _2348;
                            uint _2349;
                            uint _2350;
                            uint _2351;
                            if (_2309)
                            {
                                _2348 = _2295;
                                _2349 = _2297;
                                _2350 = _2299;
                                _2351 = _2301;
                            }
                            else
                            {
                                uint _5501;
                                uint _5502;
                                uint _5503;
                                uint _5504;
                                if (int(4294967295u) < int((_2278 | _2305) | _2290))
                                {
                                    float _2314 = 0.5f - _2284;
                                    float _2316 = 0.5f - _2289;
                                    float _2317 = 0.5f - _2275;
                                    float _2318 = _2314 + float(int(_2290));
                                    float _2320 = _2316 + float(int(_2305));
                                    float _2321 = _2318 * _2318;
                                    float _2324 = _2317 + float(int(_2278));
                                    float _2327 = rsqrt(mad(_2324, _2324, mad(_2320, _2320, (_2318 == 0.0f) ? 0.0f : _2321)));
                                    float _2328 = _2327 * _2324;
                                    float _2333 = clamp(((_2327 == 0.0f) || (_2324 == 0.0f)) ? 0.0f : _2328, 0.0f, 1.0f);
                                    uint _2334 = asuint(_2333);
                                    float _2335 = asfloat(_2301);
                                    bool _2336 = _2333 > _2335;
                                    _5501 = _2336 ? _2278 : _2295;
                                    _5502 = _2336 ? _2290 : _2297;
                                    _5503 = _2336 ? _2305 : _2299;
                                    _5504 = asuint((((_2334 | _2301) & 2147483647u) == 0u) ? asfloat(_2334 & _2301) : max(_2333, _2335));
                                }
                                else
                                {
                                    _5501 = _2295;
                                    _5502 = _2297;
                                    _5503 = _2299;
                                    _5504 = _2301;
                                }
                                _2348 = _5501;
                                _2349 = _5502;
                                _2350 = _5503;
                                _2351 = _5504;
                            }
                            uint _2352 = 1u + _2278;
                            bool _2353 = _2265 <= _2352;
                            uint _2394;
                            uint _2395;
                            uint _2396;
                            uint _2397;
                            if (_2304 || (_2307 || _2353))
                            {
                                _2394 = _2348;
                                _2395 = _2349;
                                _2396 = _2350;
                                _2397 = _2351;
                            }
                            else
                            {
                                uint _5497;
                                uint _5498;
                                uint _5499;
                                uint _5500;
                                if (int(4294967295u) < int((_2352 | _2305) | _2290))
                                {
                                    float _2360 = 0.5f - _2284;
                                    float _2362 = 0.5f - _2289;
                                    float _2363 = 0.5f - _2275;
                                    float _2364 = _2360 + float(int(_2290));
                                    float _2366 = _2362 + float(int(_2305));
                                    float _2367 = _2364 * _2364;
                                    float _2370 = _2363 + float(int(_2352));
                                    float _2373 = rsqrt(mad(_2370, _2370, mad(_2366, _2366, (_2364 == 0.0f) ? 0.0f : _2367)));
                                    float _2374 = _2373 * _2370;
                                    float _2379 = clamp(((_2373 == 0.0f) || (_2370 == 0.0f)) ? 0.0f : _2374, 0.0f, 1.0f);
                                    uint _2380 = asuint(_2379);
                                    float _2381 = asfloat(_2351);
                                    bool _2382 = _2379 > _2381;
                                    _5497 = _2382 ? _2352 : _2348;
                                    _5498 = _2382 ? _2290 : _2349;
                                    _5499 = _2382 ? _2305 : _2350;
                                    _5500 = asuint((((_2380 | _2351) & 2147483647u) == 0u) ? asfloat(_2380 & _2351) : max(_2379, _2381));
                                }
                                else
                                {
                                    _5497 = _2348;
                                    _5498 = _2349;
                                    _5499 = _2350;
                                    _5500 = _2351;
                                }
                                _2394 = _5497;
                                _2395 = _5498;
                                _2396 = _5499;
                                _2397 = _5500;
                            }
                            uint _2398 = 1u + _2290;
                            bool _2400 = _2256 <= _2398;
                            uint _2441;
                            uint _2442;
                            uint _2443;
                            uint _2444;
                            if (_2306 || (_2307 || _2400))
                            {
                                _2441 = _2394;
                                _2442 = _2395;
                                _2443 = _2396;
                                _2444 = _2397;
                            }
                            else
                            {
                                uint _5493;
                                uint _5494;
                                uint _5495;
                                uint _5496;
                                if (int(4294967295u) < int((_2278 | _2305) | _2398))
                                {
                                    float _2407 = 0.5f - _2284;
                                    float _2409 = 0.5f - _2289;
                                    float _2410 = 0.5f - _2275;
                                    float _2411 = _2407 + float(int(_2398));
                                    float _2413 = _2409 + float(int(_2305));
                                    float _2414 = _2411 * _2411;
                                    float _2417 = _2410 + float(int(_2278));
                                    float _2420 = rsqrt(mad(_2417, _2417, mad(_2413, _2413, (_2411 == 0.0f) ? 0.0f : _2414)));
                                    float _2421 = _2420 * _2417;
                                    float _2426 = clamp(((_2420 == 0.0f) || (_2417 == 0.0f)) ? 0.0f : _2421, 0.0f, 1.0f);
                                    uint _2427 = asuint(_2426);
                                    float _2428 = asfloat(_2397);
                                    bool _2429 = _2426 > _2428;
                                    _5493 = _2429 ? _2278 : _2394;
                                    _5494 = _2429 ? _2398 : _2395;
                                    _5495 = _2429 ? _2305 : _2396;
                                    _5496 = asuint((((_2427 | _2397) & 2147483647u) == 0u) ? asfloat(_2427 & _2397) : max(_2426, _2428));
                                }
                                else
                                {
                                    _5493 = _2394;
                                    _5494 = _2395;
                                    _5495 = _2396;
                                    _5496 = _2397;
                                }
                                _2441 = _5493;
                                _2442 = _5494;
                                _2443 = _5495;
                                _2444 = _5496;
                            }
                            _2445 = (_2293 + 1u) + 1u;
                            if (_2307 || (_2353 || _2400))
                            {
                                _2296 = _2441;
                                _2298 = _2442;
                                _2300 = _2443;
                                _2302 = _2444;
                            }
                            else
                            {
                                uint _5489;
                                uint _5490;
                                uint _5491;
                                uint _5492;
                                if (int(4294967295u) < int((_2352 | _2305) | _2398))
                                {
                                    float _2452 = 0.5f - _2284;
                                    float _2454 = 0.5f - _2289;
                                    float _2455 = 0.5f - _2275;
                                    float _2456 = _2452 + float(int(_2398));
                                    float _2458 = _2454 + float(int(_2305));
                                    float _2459 = _2456 * _2456;
                                    float _2462 = _2455 + float(int(_2352));
                                    float _2465 = rsqrt(mad(_2462, _2462, mad(_2458, _2458, (_2456 == 0.0f) ? 0.0f : _2459)));
                                    float _2466 = _2465 * _2462;
                                    float _2471 = clamp(((_2465 == 0.0f) || (_2462 == 0.0f)) ? 0.0f : _2466, 0.0f, 1.0f);
                                    uint _2472 = asuint(_2471);
                                    float _2473 = asfloat(_2444);
                                    bool _2474 = _2471 > _2473;
                                    _5489 = _2474 ? _2352 : _2441;
                                    _5490 = _2474 ? _2398 : _2442;
                                    _5491 = _2474 ? _2305 : _2443;
                                    _5492 = asuint((((_2472 | _2444) & 2147483647u) == 0u) ? asfloat(_2472 & _2444) : max(_2471, _2473));
                                }
                                else
                                {
                                    _5489 = _2441;
                                    _5490 = _2442;
                                    _5491 = _2443;
                                    _5492 = _2444;
                                }
                                _2296 = _5489;
                                _2298 = _5490;
                                _2300 = _5491;
                                _2302 = _5492;
                            }
                            uint _2294 = (_2445 + 1u) + 1u;
                            uint _2292 = _2291 + 1u;
                            if ((_2294 == 8u) || (_2292 >= 4096u))
                            {
                                break;
                            }
                            else
                            {
                                _2291 = _2292;
                                _2293 = _2294;
                                _2295 = _2296;
                                _2297 = _2298;
                                _2299 = _2300;
                                _2301 = _2302;
                                continue;
                            }
                        }
                        uint _5487;
                        uint _5488;
                        if (4294967295u != _2300)
                        {
                            heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_453 >> 2u) * 4 + 0))), 999999u))[min((((_2296 + (((_2256 * uint(float(_2172))) * _2256) * _2265)) + (_2265 * _2298)) + ((_2265 * _2300) * _2256)), 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                            _5487 = _2305;
                            _5488 = _2278;
                        }
                        else
                        {
                            _5487 = _2305;
                            _5488 = _2278;
                        }
                        _2514 = _5487;
                        _2515 = _5488;
                    }
                    heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_96 + 416u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min(_400, 134217727u)] = asfloat(65535u & _2079).xxxx;
                    _5485 = _2514;
                    _5486 = _2515;
                    _5772 = true;
                }
                else
                {
                    _5485 = _491;
                    _5486 = _491;
                    _5772 = false;
                }
                _2531 = _5485;
                _2532 = _5486;
                _5441 = _5772;
            }
            else
            {
                _2531 = _2031;
                _2532 = _2032;
                _5441 = true;
            }
            if (_5441)
            {
                bool _2533 = 0u == _2043;
                bool _2534 = 1023u == _2022;
                uint _3528;
                uint _3529;
                uint _3530;
                uint _3531;
                uint _3532;
                uint _3533;
                uint _3534;
                uint _3535;
                uint _3536;
                if (_2533 ? false : (!_2534))
                {
                    _3528 = _656;
                    _3529 = _693;
                    _3530 = _687;
                    _3531 = _416;
                    _3532 = _412;
                    _3533 = _414;
                    _3534 = _2028;
                    _3535 = _2531;
                    _3536 = _2033;
                }
                else
                {
                    uint _3436;
                    uint _3438;
                    uint _3439;
                    uint _3440;
                    uint _3441;
                    uint _3442;
                    if (_2533)
                    {
                        uint _5476;
                        uint _5478;
                        uint _5482;
                        if (1u == (1u & (_2028 >> 14u)))
                        {
                            uint _2543 = (16383u & _2028) * 116u;
                            uint _2548 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                            uint _2556 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2548, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _2557 = _2543 + _2556;
                            uint _2560 = min(_2548, 999999u);
                            uint _5475;
                            uint _5477;
                            uint _5481;
                            if (1u == (1u & (asuint(asfloat(heap_ByteAddressBuffer(_2560).Load<uint>((min(((_2557 < _2556) ? _2543 : _2557), 2147483584u) >> 2u) * 4 + 0))) >> 16u)))
                            {
                                uint _2571 = _2543 + 12u;
                                uint _2576 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                                uint _2584 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2576, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2585 = _2571 + _2584;
                                uint _2588 = min(_2576, 999999u);
                                uint _2596 = _2543 + 16u;
                                uint _2597 = _2596 + _2584;
                                uint _2608 = min(((asuint(asfloat(heap_ByteAddressBuffer(_2588).Load<uint>((min(((_2585 < _2584) ? _2571 : _2585), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                uint _2610 = min(_2608, 999999u);
                                uint _2614 = min((min(_2608, 2097151u) << 2u), 2147483584u);
                                uint _2621 = min(asuint(asfloat(view_shifts.Load<uint>((_2614 >> 2u) * 4 + 0))), 2147483584u) >> 2u;
                                float2 _2628 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_2610)).Load<uint>(_2621 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_2610)).Load<uint>((_2621 + 1u) * 4 + 0)));
                                uint _2640 = ((asuint(_2628.x) << 4u) & 2097136u) | 12u;
                                uint _2641 = _2640 + (262140u & (_2028 >> 13u));
                                uint _2646 = asuint(asfloat(view_shifts.Load<uint>((_2614 >> 2u) * 4 + 0)));
                                uint _2647 = _2641 + _2646;
                                uint _2655 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2610)).Load<uint>((min(((_2647 < _2646) ? _2641 : _2647), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2664 = asuint(asfloat(view_shifts.Load<uint>((_2614 >> 2u) * 4 + 0)));
                                uint _2665 = 12u + (32752u & (_2655 >> 17u));
                                uint _2666 = _2665 + _2664;
                                uint _2670 = min(((_2666 < _2664) ? _2665 : _2666), 2147483584u) >> 2u;
                                float2 _2677 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_2610)).Load<uint>(_2670 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_2610)).Load<uint>((_2670 + 1u) * 4 + 0)));
                                uint _2692 = (_2640 + (asuint(_2628.y) << 2u)) + ((((asuint(_2677.x) << 2u) & 65536u) | (65535u & asuint(_2677.y))) << 1u);
                                uint _2693 = _2692 + (254u & (_2655 << 1u));
                                uint _2694 = 2147483644u & _2693;
                                uint _2700 = asuint(asfloat(view_shifts.Load<uint>((_2614 >> 2u) * 4 + 0)));
                                uint _2701 = _2694 + _2700;
                                uint _2709 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2610)).Load<uint>((min(((_2701 < _2700) ? _2694 : _2701), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2716 = _2692 + (254u & (_2655 >> 6u));
                                uint _2719 = 2147483644u & _2716;
                                uint _2724 = asuint(asfloat(view_shifts.Load<uint>((_2614 >> 2u) * 4 + 0)));
                                uint _2725 = _2719 + _2724;
                                uint _2733 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2610)).Load<uint>((min(((_2725 < _2724) ? _2719 : _2725), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2740 = _2692 + (254u & (_2655 >> 13u));
                                uint _2742 = 2147483644u & _2740;
                                uint _2748 = asuint(asfloat(view_shifts.Load<uint>((_2614 >> 2u) * 4 + 0)));
                                uint _2749 = _2742 + _2748;
                                uint _2757 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2610)).Load<uint>((min(((_2749 < _2748) ? _2742 : _2749), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2758 = _2543 + 108u;
                                uint _2764 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                                uint _2772 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2764, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2773 = _2758 + _2772;
                                uint _2776 = min(_2764, 999999u);
                                uint _2786 = asuint(asfloat(heap_ByteAddressBuffer(_2776).Load<uint>((min(((_2773 < _2772) ? _2758 : _2773), 2147483584u) >> 2u) * 4 + 0))) * 48u;
                                uint _2791 = asuint(asfloat(table_lists.Load<uint>((_145 >> 2u) * 4 + 0)));
                                uint _2799 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2791, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2800 = _2786 + _2799;
                                uint _2803 = min(_2791, 999999u);
                                uint _2818 = min(((asuint(asfloat(heap_ByteAddressBuffer(_2588).Load<uint>((min(((_2597 < _2584) ? _2596 : _2597), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                uint _2819 = min(_2818, 999999u);
                                uint _2823 = min((min(_2818, 2097151u) << 2u), 2147483584u);
                                uint _2828 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                uint _2829 = 12u + _2828;
                                uint _2837 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_2829 < _2828) ? 12u : _2829), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2839 = _2837 >> 7u;
                                uint _2840 = 15u & _2837;
                                uint _2843 = 33554428u & _2839;
                                bool _2845 = 2u == _2840;
                                uint _2847 = ((60u & (_2837 >> 3u)) << 8u) >> 8u;
                                uint _2849 = (((1u == (1u & (_2693 >> 1u))) ? (_2709 >> 16u) : (65535u & _2709)) << 8u) >> 8u;
                                uint _2851 = (_2847 * _2849) + _2843;
                                uint _2873;
                                uint _2874;
                                if (_2845)
                                {
                                    uint _2856 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                    uint _2857 = _2851 + _2856;
                                    uint _2861 = min(((_2857 < _2856) ? _2851 : _2857), 2147483584u) >> 2u;
                                    float2 _2868 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>(_2861 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((_2861 + 1u) * 4 + 0)));
                                    _2873 = asuint(_2868.x);
                                    _2874 = asuint(_2868.y);
                                }
                                else
                                {
                                    _2873 = _2839;
                                    _2874 = _2840;
                                }
                                uint _2929;
                                uint _2930;
                                uint _2931;
                                if (_2845)
                                {
                                    _2929 = _2873;
                                    _2930 = _2874;
                                    _2931 = _2033;
                                }
                                else
                                {
                                    uint _2879 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                    uint _2880 = 124u + _2879;
                                    float _2888 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_2880 < _2879) ? 124u : _2880), 2147483584u) >> 2u) * 4 + 0));
                                    uint _2893 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                    uint _2894 = _2851 + _2893;
                                    uint _2902 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_2894 < _2893) ? _2851 : _2894), 2147483584u) >> 2u) * 4 + 0)));
                                    float _2907 = float(int(uint(int((_2902 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _2909 = max(_2907, -1.0f);
                                    float _2916 = float(int(uint(int(((_2902 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _2917 = max(_2916, -1.0f);
                                    float _2918 = _2909 * _2888;
                                    bool _2920 = _2888 == 0.0f;
                                    float _2924 = _2917 * _2888;
                                    _2929 = asuint(((_2909 == 0.0f) || _2920) ? 0.0f : _2918);
                                    _2930 = asuint(((_2917 == 0.0f) || _2920) ? 0.0f : _2924);
                                    _2931 = asuint(_2909);
                                }
                                uint _2933 = (((1u == (1u & (_2716 >> 1u))) ? (_2733 >> 16u) : (65535u & _2733)) << 8u) >> 8u;
                                uint _2935 = (_2847 * _2933) + _2843;
                                uint _2957;
                                uint _2958;
                                if (_2845)
                                {
                                    uint _2940 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                    uint _2941 = _2935 + _2940;
                                    uint _2945 = min(((_2941 < _2940) ? _2935 : _2941), 2147483584u) >> 2u;
                                    float2 _2952 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>(_2945 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((_2945 + 1u) * 4 + 0)));
                                    _2957 = asuint(_2952.x);
                                    _2958 = asuint(_2952.y);
                                }
                                else
                                {
                                    _2957 = _2532;
                                    _2958 = _2931;
                                }
                                uint _3011;
                                uint _3012;
                                uint _3013;
                                if (_2845)
                                {
                                    _3011 = _2640;
                                    _3012 = _2957;
                                    _3013 = _2958;
                                }
                                else
                                {
                                    uint _2963 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                    uint _2964 = 124u + _2963;
                                    float _2971 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_2964 < _2963) ? 124u : _2964), 2147483584u) >> 2u) * 4 + 0));
                                    uint _2977 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                    uint _2978 = _2935 + _2977;
                                    uint _2986 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_2978 < _2977) ? _2935 : _2978), 2147483584u) >> 2u) * 4 + 0)));
                                    float _2991 = float(int(uint(int((_2986 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _2992 = max(_2991, -1.0f);
                                    float _2998 = float(int(uint(int(((_2986 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _2999 = max(_2998, -1.0f);
                                    float _3000 = _2992 * _2971;
                                    bool _3002 = _2971 == 0.0f;
                                    float _3006 = _2999 * _2971;
                                    _3011 = asuint(_2971);
                                    _3012 = asuint(((_2992 == 0.0f) || _3002) ? 0.0f : _3000);
                                    _3013 = asuint(((_2999 == 0.0f) || _3002) ? 0.0f : _3006);
                                }
                                float _3016 = asfloat(_3012) + asfloat(_2929);
                                float _3019 = asfloat(_3013) + asfloat(_2930);
                                uint _3021 = (((1u == (1u & (_2740 >> 1u))) ? (_2757 >> 16u) : (65535u & _2757)) << 8u) >> 8u;
                                uint _3023 = (_2847 * _3021) + _2843;
                                uint _3045;
                                uint _3046;
                                if (_2845)
                                {
                                    uint _3028 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                    uint _3029 = _3023 + _3028;
                                    uint _3033 = min(((_3029 < _3028) ? _3023 : _3029), 2147483584u) >> 2u;
                                    float2 _3040 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>(_3033 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((_3033 + 1u) * 4 + 0)));
                                    _3045 = asuint(_3040.x);
                                    _3046 = asuint(_3040.y);
                                }
                                else
                                {
                                    _3045 = _2935;
                                    _3046 = _3011;
                                }
                                uint _3098;
                                uint _3099;
                                if (_2845)
                                {
                                    _3098 = _3045;
                                    _3099 = _3046;
                                }
                                else
                                {
                                    uint _3051 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                    uint _3052 = 124u + _3051;
                                    float _3059 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_3052 < _3051) ? 124u : _3052), 2147483584u) >> 2u) * 4 + 0));
                                    uint _3064 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                    uint _3065 = _3023 + _3064;
                                    uint _3073 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_3065 < _3064) ? _3023 : _3065), 2147483584u) >> 2u) * 4 + 0)));
                                    float _3078 = float(int(uint(int((_3073 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _3079 = max(_3078, -1.0f);
                                    float _3085 = float(int(uint(int(((_3073 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _3086 = max(_3085, -1.0f);
                                    float _3087 = _3079 * _3059;
                                    bool _3089 = _3059 == 0.0f;
                                    float _3093 = _3086 * _3059;
                                    _3098 = asuint(((_3079 == 0.0f) || _3089) ? 0.0f : _3087);
                                    _3099 = asuint(((_3086 == 0.0f) || _3089) ? 0.0f : _3093);
                                }
                                uint _3100 = _2543 + 52u;
                                uint _3105 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                                uint _3113 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3105, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3114 = _3100 + _3113;
                                uint _3117 = min(_3105, 999999u);
                                float _3131 = _3016 + asfloat(_3098);
                                float _3133 = _3019 + asfloat(_3099);
                                float _3134 = 0.3333333432674407958984375f * _3131;
                                float _3138 = 0.3333333432674407958984375f * _3133;
                                float4 _3150 = heap_Texture2D_float4(NonUniformResourceIndex(min(min(((asuint(asfloat(heap_ByteAddressBuffer(_3117).Load<uint>((min(((_3114 < _3113) ? _3100 : _3114), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u), 999999u))).SampleLevel(_62, float2((_3131 == 0.0f) ? 0.0f : _3134, (_3133 == 0.0f) ? 0.0f : _3138), 0.0f);
                                float _3152 = _3150.x;
                                float _3153 = _3150.y;
                                float _3154 = _3150.z;
                                uint _3155 = (65535u & asuint(asfloat(heap_ByteAddressBuffer(_2803).Load<uint>((min(((_2800 < _2799) ? _2786 : _2800), 2147483584u) >> 2u) * 4 + 0)))) * 8u;
                                uint _3160 = asuint(asfloat(table_lists.Load<uint>((min((((_116 + 928u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3168 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3160, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3169 = _3155 + _3168;
                                uint _3172 = min(_3160, 999999u);
                                float _3178 = asfloat(heap_ByteAddressBuffer(_3172).Load<uint>((min(((_3169 < _3168) ? _3155 : _3169), 2147483584u) >> 2u) * 4 + 0));
                                uint _3211;
                                if (0.0f > _3178)
                                {
                                    uint _3181 = _2543 + 112u;
                                    uint _3187 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                                    uint _3195 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3187, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _3196 = _3181 + _3195;
                                    uint _3199 = min(_3187, 999999u);
                                    _3211 = asuint(spvUnpackHalf2x16(asuint(asfloat(heap_ByteAddressBuffer(_3199).Load<uint>((min(((_3196 < _3195) ? _3181 : _3196), 2147483584u) >> 2u) * 4 + 0))) & 65535u).x);
                                }
                                else
                                {
                                    _3211 = asuint(_3178);
                                }
                                uint _3216 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                uint _3217 = 4u + _3216;
                                uint _3225 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_3217 < _3216) ? 4u : _3217), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3229 = 33554428u & (_3225 >> 7u);
                                uint _3231 = ((60u & (_3225 >> 3u)) << 8u) >> 8u;
                                uint _3233 = (_3231 * _2849) + _3229;
                                uint _3238 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                uint _3239 = _3233 + _3238;
                                uint _3252 = (_3231 * _2933) + _3229;
                                uint _3257 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                uint _3258 = _3252 + _3257;
                                uint _3271 = (_3231 * _3021) + _3229;
                                uint _3276 = asuint(asfloat(view_shifts.Load<uint>((_2823 >> 2u) * 4 + 0)));
                                uint _3277 = _3271 + _3276;
                                uint _3286 = _2543 + 60u;
                                uint _3291 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                                uint _3299 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3291, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3300 = _3286 + _3299;
                                uint _3303 = min(_3291, 999999u);
                                uint _3314 = asuint(asfloat(heap_ByteAddressBuffer(_3303).Load<uint>((min(((_3300 < _3299) ? _3286 : _3300), 2147483584u) >> 2u) * 4 + 0))) << 5u;
                                uint _3318;
                                // The lane's own texture (on the console a waterfall loop over the wave's textures).
                                {
                                    uint _3319 = _3314;
                                    uint _3327_dummy_parameter;
                                    uint _3328 = spvTextureSize(heap_Texture1D_float4(NonUniformResourceIndex(min(min((_3319 >> 5u), 606782u), 999999u))), 0u, _3327_dummy_parameter) - 1u;
                                    _3318 = ((_3328 << 30u) >> 30u) | (((_3328 >> 2u) & 16383u) << 2u);
                                }
                                uint _3356;
                                // The lane's own texture (on the console a waterfall loop over the wave's textures).
                                {
                                    uint _3343 = _3314;
                                    uint _3350;
                                    spvTextureSize(heap_Texture1D_float4(NonUniformResourceIndex(min(min((_3343 >> 5u), 606782u), 999999u))), 0u, _3350);
                                    _3356 = ((2147487660u | ((_3350 - 1u) << 16u)) >> 12u) & 15u;
                                }
                                uint _3360 = (1u + ((_3318 << 16u) >> 16u)) >> (_3356 & 31u);
                                uint _3361 = _3360 & 7u;
                                uint _3363 = uint(asfloat(_3211));
                                float _3364 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_3239 < _3238) ? _3233 : _3239), 2147483584u) >> 2u) * 4 + 0))) >> 16u) & 255u);
                                uint _3369 = _3360 >> ((8u - _3361) & 31u);
                                uint _3373 = ((_3363 >= _3369) ? (4294967295u + _3369) : _3363) * (256u >> (_3361 & 31u));
                                uint _3378 = min(min((_3314 >> 5u), 606782u), 999999u);
                                float4 _3381 = heap_Texture1D_float4(NonUniformResourceIndex(_3378)).Load(int2(_3373 + uint(_3364), 0u));
                                float _3385 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_3258 < _3257) ? _3252 : _3258), 2147483584u) >> 2u) * 4 + 0))) >> 16u) & 255u);
                                float4 _3388 = heap_Texture1D_float4(NonUniformResourceIndex(_3378)).Load(int2(_3373 + uint(_3385), 0u));
                                float _3392 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_2819)).Load<uint>((min(((_3277 < _3276) ? _3271 : _3277), 2147483584u) >> 2u) * 4 + 0))) >> 16u) & 255u);
                                float _3393 = _3388.y + _3381.y;
                                float _3394 = _3388.z + _3381.z;
                                float _3396 = _3388.x + _3381.x;
                                float4 _3398 = heap_Texture1D_float4(NonUniformResourceIndex(_3378)).Load(int2(_3373 + uint(_3392), 0u));
                                float _3402 = _3396 + _3398.x;
                                float _3403 = _3393 + _3398.y;
                                float _3404 = 0.3333333432674407958984375f * _3152;
                                float _3406 = (_3152 == 0.0f) ? 0.0f : _3404;
                                float _3407 = _3394 + _3398.z;
                                float _3408 = 0.3333333432674407958984375f * _3153;
                                float _3410 = (_3153 == 0.0f) ? 0.0f : _3408;
                                float _3411 = 0.3333333432674407958984375f * _3154;
                                float _3413 = (_3154 == 0.0f) ? 0.0f : _3411;
                                float _3414 = _3406 * _3402;
                                float _3420 = _3410 * _3403;
                                float _3426 = _3413 * _3407;
                                _5475 = asuint(((_3413 == 0.0f) || (_3407 == 0.0f)) ? 0.0f : _3426);
                                _5477 = asuint(((_3410 == 0.0f) || (_3403 == 0.0f)) ? 0.0f : _3420);
                                _5481 = asuint(((_3406 == 0.0f) || (_3402 == 0.0f)) ? 0.0f : _3414);
                            }
                            else
                            {
                                _5475 = 1065353216u;
                                _5477 = 1065353216u;
                                _5481 = 1065353216u;
                            }
                            _5476 = _5475;
                            _5478 = _5477;
                            _5482 = _5481;
                        }
                        else
                        {
                            _5476 = 1065353216u;
                            _5478 = 1065353216u;
                            _5482 = 1065353216u;
                        }
                        _3436 = 0u;
                        _3438 = _5476;
                        _3439 = _5478;
                        _3440 = 1176256512u;
                        _3441 = _5482;
                        _3442 = 32768u;
                    }
                    else
                    {
                        _3436 = 128u;
                        _3438 = 0u;
                        _3439 = 0u;
                        _3440 = 0u;
                        _3441 = 0u;
                        _3442 = 0u;
                    }
                    float _3453 = (((1023680776u | _3438) & 2147483647u) == 0u) ? asfloat(1023680776u & _3438) : max(0.0322580635547637939453125f, asfloat(_3438));
                    float _3461 = (((1023680776u | _3439) & 2147483647u) == 0u) ? asfloat(1023680776u & _3439) : max(0.0322580635547637939453125f, asfloat(_3439));
                    float _3469 = (((1023680776u | _3441) & 2147483647u) == 0u) ? asfloat(1023680776u & _3441) : max(0.0322580635547637939453125f, asfloat(_3441));
                    uint _3480 = min(asuint(asfloat(table_lists.Load<uint>((min((((_96 + 320u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u);
                    uint _3484 = (_400 << 6u) + _140;
                    float _3485 = 31.0f * _3453;
                    float _3489 = 31.0f * _3461;
                    float _3492 = 31.0f * _3469;
                    uint _3500 = (uint((_3461 == 0.0f) ? 0.0f : _3489) << 5u) | uint((_3469 == 0.0f) ? 0.0f : _3492);
                    uint _3505 = (_3484 << 2u) + (_3484 << 1u);
                    uint _3506 = 255u & _3500;
                    uint _3508 = ((((uint((_3453 == 0.0f) ? 0.0f : _3485) << 10u) | _3442) | _3500) >> 8u) & 255u;
                    heap_RWBuffer_float4(_3480)[min(_3505, 134217727u)] = 0.0f.xxxx;
                    uint _3511 = 5u + _3505;
                    uint _3512 = 4u + _3505;
                    uint _3513 = 3u + _3505;
                    uint _3515 = 1u | _3505;
                    heap_RWBuffer_float4(_3480)[min(_3515, 134217727u)] = 0.0f.xxxx;
                    heap_RWBuffer_float4(_3480)[min((2u + _3505), 134217727u)] = asfloat(_3506).xxxx;
                    heap_RWBuffer_float4(_3480)[min(_3513, 134217727u)] = asfloat(_3508).xxxx;
                    heap_RWBuffer_float4(_3480)[min(_3512, 134217727u)] = 0.0f.xxxx;
                    heap_RWBuffer_float4(_3480)[min(_3511, 134217727u)] = 0.0f.xxxx;
                    _3528 = _3436;
                    _3529 = _3511;
                    _3530 = _3512;
                    _3531 = _3440;
                    _3532 = _3515;
                    _3533 = _3513;
                    _3534 = _3506;
                    _3535 = 0u;
                    _3536 = _3508;
                }
                uint _4783;
                uint _4784;
                uint _4785;
                bool _5445;
                if (_2533 || _2534)
                {
                    _4783 = _3528;
                    _4784 = _3531;
                    _4785 = _3535;
                    _5445 = true;
                }
                else
                {
                    uint _3538 = 16383u & _3536;
                    uint _3539 = _3538 * 116u;
                    uint _3544 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                    uint _3552 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3544, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _3553 = _3539 + _3552;
                    uint _3556 = min(_3544, 999999u);
                    uint _3563 = asuint(asfloat(heap_ByteAddressBuffer(_3556).Load<uint>((min(((_3553 < _3552) ? _3539 : _3553), 2147483584u) >> 2u) * 4 + 0)));
                    if (4290772992u > _3563)
                    {
                        uint _3575 = asuint(asfloat(table_lists.Load<uint>((min((((_96 + 384u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _3586 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3575, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _3587 = _3538 * 4u;
                        uint _3588 = _3587 + _3586;
                        uint _3594;
                        heap_RWByteAddressBuffer(min(_3575, 999999u)).InterlockedAdd((min(((_3588 < _3586) ? _3587 : _3588), 2147483584u) >> 2u) * 4 + 0, 1u, _3594);
                    }
                    uint _3602 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u;
                    _66[_3602 >> 2u] = 4294967295u;
                    float _3605 = asfloat(_3533);
                    float _3606 = asfloat(_3532);
                    float _3607 = asfloat(_3531);
                    float _3608 = asfloat(_3530);
                    float _3609 = asfloat(_3529);
                    float _3610 = asfloat(_3528);
                    bool _3640 = (((((!(isnan(_3605) || isnan(_3605))) && (!(isnan(_3606) || isnan(_3606)))) && (!(isnan(_3607) || isnan(_3607)))) && (!(isnan(_3608) || isnan(_3608)))) && (!(isnan(_3609) || isnan(_3609)))) && (!(isnan(_3610) || isnan(_3610)));
                    if (_3640)
                    {
                        RayDesc _8ident = {float3(_3605, _3606, _3607), 0.0f, float3(_3608, _3609, _3610), 10000.0f};
                        // Site 3 (console entry 0x38d0): structure view 1, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0xff; its candidate body runs in the Proceed() loop.
                        _3611.TraceRayInline(_53, 2u, 255u, _8ident);
                    }
                    uint _3645;
                    _3645 = 1176256512u;
                    uint _3646;
                    uint site3_count = 0u;
                    uint site3_cap = 0u;
                    for (;;)
                    {
                        bool _3648;
                        if (_3640)
                        {
                            bool _3647 = _3611.Proceed();
                            _3648 = _3647;
                        }
                        else
                        {
                            _3648 = false;
                        }
                        if (!(0u != uint(_3648)))
                        {
                            break;
                        }
                        // The title's stop (console 0x3a8c-0x3a94): the count reaching 0xffffffff ends the walk with
                        // the cap flag all ones.
                        site3_count = site3_count + 1u;
                        if (site3_count == 4294967295u)
                        {
                            _3611.Abort();
                            site3_cap = 4294967295u;
                            break;
                        }
                        float _4768 = _3611.CandidateTriangleRayT();
                        bool _4769 = _3611.CandidateTriangleFrontFace();
                        uint _4771 = _4769 ? 254u : 255u;
                        uint _4774 = _3645 | asuint(_4768);
                        _3646 = (254u == _4771) ? asuint(((_4774 & 2147483647u) == 0u) ? asfloat(_4774) : min(asfloat(_3645), _4768)) : _3645;
                        if (_4771 != 254u)
                        {
                            _3611.CommitNonOpaqueTriangleHit();
                        }
                        _3645 = _3646;
                    }
                    uint _5451;
                    uint _5453;
                    uint _5455;
                    bool _5774;
                    {
                        bool _3654;
                        float _3655;
                        if (_3640)
                        {
                            uint _3651 = _3611.CommittedStatus();
                            float _3653 = _3611.CommittedRayT();
                            _3654 = _3651 == 1u;
                            _3655 = _3653;
                        }
                        else
                        {
                            _3654 = false;
                            _3655 = 0.0f;
                        }
                        uint _3657 = uint(_3654);
                        uint _3685;
                        // The walk's cap flag counts as a hit (0x4058, 0x407c).
                        if (!((4294967295u == site3_cap) || (0u != ((0u != _3657) ? ((4u > (4u & _3657)) ? 1u : 2u) : 0u))))
                        {
                            _3685 = 0u;
                        }
                        else
                        {
                            float _3666 = asfloat(_2042);
                            float _3667 = asfloat(_3645);
                            bool _3668 = _3666 > _3667;
                            float _3669 = asfloat(_3654 ? asuint(_3655) : 1176256512u);
                            bool _3670 = _3666 < _3669;
                            bool _3672 = _3668 ? (!_3670) : true;
                            float _3673 = (-0.100000001490116119384765625f) + _3666;
                            bool _3680 = (_3669 < _3667) && (_3669 >= asfloat(_3672 ? asuint(_3673) : _3602));
                            _3685 = _3672 ? ((_3668 ? (_3670 ? false : _3680) : _3680) ? 4294967295u : 0u) : 4294967295u;
                        }
                        bool _3686 = 4294967295u == _3685;
                        uint _4172;
                        if (_3686)
                        {
                            _4172 = uint(_3686);
                        }
                        else
                        {
                            uint _3688 = _3539 + 4u;
                            uint _3693 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                            uint _3701 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3693, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _3702 = _3688 + _3701;
                            uint _3705 = min(_3693, 999999u);
                            uint _4169;
                            if (1u == (1u & (asuint(asfloat(heap_ByteAddressBuffer(_3705).Load<uint>((min(((_3702 < _3701) ? _3688 : _3702), 2147483584u) >> 2u) * 4 + 0))) >> 10u)))
                            {
                                uint _3719 = min((((_116 + 32u) >> 5u) << 2u), 2147483584u);
                                uint _3724 = asuint(asfloat(table_lists.Load<uint>((_3719 >> 2u) * 4 + 0)));
                                uint _3725 = min(_3724, 999999u);
                                uint _3734 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3724, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3744 = asuint(asfloat(table_lists.Load<uint>((min((((_96 + 160u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3745 = min(_3744, 999999u);
                                uint _3754 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3744, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3758 = ((32767u & _2024) * 64u) + 48u;
                                uint _3759 = _3758 + _3754;
                                uint _3769 = (asuint(asfloat(heap_ByteAddressBuffer(_3745).Load<uint>((min(((_3759 < _3754) ? _3758 : _3759), 2147483584u) >> 2u) * 4 + 0))) >> 10u) & 8191u;
                                uint _3771 = _3769 * 68u;
                                uint _3773 = _3771 + 20u;
                                uint _3775 = _3773 + _3734;
                                uint _3783 = asuint(asfloat(heap_ByteAddressBuffer(_3725).Load<uint>((min(((_3775 < _3734) ? _3773 : _3775), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3784 = _3771 + 48u;
                                uint _3785 = _3784 + _3734;
                                uint _3793 = asuint(asfloat(heap_ByteAddressBuffer(_3725).Load<uint>((min(((_3785 < _3734) ? _3784 : _3785), 2147483584u) >> 2u) * 4 + 0)));
                                bool _3794 = int(4294967295u) < int(_3783);
                                bool _3795 = 0u != _3793;
                                uint _4137;
                                uint _4138;
                                if (_3794 ? (!_3795) : true)
                                {
                                    _4137 = _3793;
                                    _4138 = _3769;
                                }
                                else
                                {
                                    uint _3798 = _3539 + 12u;
                                    uint _3803 = asuint(asfloat(table_lists.Load<uint>((_150 >> 2u) * 4 + 0)));
                                    uint _3811 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3803, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _3812 = _3798 + _3811;
                                    uint _3815 = min(_3803, 999999u);
                                    uint _3823 = _3539 + 16u;
                                    uint _3824 = _3823 + _3811;
                                    uint _3844 = min(((asuint(asfloat(heap_ByteAddressBuffer(_3815).Load<uint>((min(((_3812 < _3811) ? _3798 : _3812), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                    uint _3845 = min(_3844, 999999u);
                                    uint _3849 = min((min(_3844, 2097151u) << 2u), 2147483584u);
                                    uint _3856 = min(asuint(asfloat(view_shifts.Load<uint>((_3849 >> 2u) * 4 + 0))), 2147483584u) >> 2u;
                                    float2 _3863 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_3845)).Load<uint>(_3856 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_3845)).Load<uint>((_3856 + 1u) * 4 + 0)));
                                    uint _3870 = ((asuint(_3863.x) << 4u) & 2097136u) | 12u;
                                    uint _3872 = (_2023 << 2u) + _3870;
                                    uint _3877 = asuint(asfloat(view_shifts.Load<uint>((_3849 >> 2u) * 4 + 0)));
                                    uint _3878 = _3872 + _3877;
                                    uint _3886 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3845)).Load<uint>((min(((_3878 < _3877) ? _3872 : _3878), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _3893 = asuint(asfloat(view_shifts.Load<uint>((_3849 >> 2u) * 4 + 0)));
                                    uint _3894 = 12u + (32752u & (_3886 >> 17u));
                                    uint _3895 = _3894 + _3893;
                                    uint _3899 = min(((_3895 < _3893) ? _3894 : _3895), 2147483584u) >> 2u;
                                    float2 _3906 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_3845)).Load<uint>(_3899 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_3845)).Load<uint>((_3899 + 1u) * 4 + 0)));
                                    uint _3921 = (((asuint(_3863.y) << 2u) + _3870) + (254u & (_3886 << 1u))) + ((((asuint(_3906.x) << 2u) & 65536u) | (65535u & asuint(_3906.y))) << 1u);
                                    uint _3922 = 2147483644u & _3921;
                                    uint _3927 = asuint(asfloat(view_shifts.Load<uint>((_3849 >> 2u) * 4 + 0)));
                                    uint _3928 = _3922 + _3927;
                                    uint _3936 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3845)).Load<uint>((min(((_3928 < _3927) ? _3922 : _3928), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _3938 = (_3783 * 48u) + 12u;
                                    uint _3943 = asuint(asfloat(table_lists.Load<uint>((_145 >> 2u) * 4 + 0)));
                                    uint _3951 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3943, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _3952 = _3938 + _3951;
                                    uint _3955 = min(_3943, 999999u);
                                    uint _3975 = min(((asuint(asfloat(heap_ByteAddressBuffer(_3815).Load<uint>((min(((_3824 < _3811) ? _3823 : _3824), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                    uint _3976 = min(_3975, 999999u);
                                    uint _3980 = min((min(_3975, 2097151u) << 2u), 2147483584u);
                                    uint _3985 = asuint(asfloat(view_shifts.Load<uint>((_3980 >> 2u) * 4 + 0)));
                                    uint _3986 = 4u + _3985;
                                    uint _3994 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3976)).Load<uint>((min(((_3986 < _3985) ? 4u : _3986), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4004 = ((((60u & (_3994 >> 3u)) << 8u) >> 8u) * ((((_3794 && (_3795 && (1u == (1u & (_3921 >> 1u))))) ? (_3936 >> 16u) : (65535u & _3936)) << 8u) >> 8u)) + (33554428u & (_3994 >> 7u));
                                    uint _4009 = asuint(asfloat(view_shifts.Load<uint>((_3980 >> 2u) * 4 + 0)));
                                    uint _4010 = _4004 + _4009;
                                    uint _4025 = min(((_3793 << 5u) >> 5u), 606782u);
                                    uint _4026 = min(_4025, 999999u);
                                    uint _4030 = min((min(_4025, 2097151u) << 2u), 2147483584u);
                                    uint _4035 = asuint(asfloat(view_shifts.Load<uint>((_4030 >> 2u) * 4 + 0)));
                                    uint _4041 = uint(float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3976)).Load<uint>((min(((_4010 < _4009) ? _4004 : _4010), 2147483584u) >> 2u) * 4 + 0))) >> 24u) & 255u)) * asuint(asfloat(view_strides.Load<uint>((_4030 >> 2u) * 4 + 0)));
                                    uint _4042 = _4041 + _4035;
                                    uint _4050 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4026)).Load<uint>((min(((_4042 < _4035) ? _4041 : _4042), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4052 = ((asuint(asfloat(heap_ByteAddressBuffer(_3955).Load<uint>((min(((_3952 < _3951) ? _3938 : _3952), 2147483584u) >> 2u) * 4 + 0))) >> 16u) * 32u) + 24u;
                                    uint _4057 = asuint(asfloat(table_lists.Load<uint>((min((((_116 + 192u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4065 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4057, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4066 = _4052 + _4065;
                                    uint _4069 = min(_4057, 999999u);
                                    uint _4086 = asuint(asfloat(view_shifts.Load<uint>((_4030 >> 2u) * 4 + 0)));
                                    uint _4092 = 256u * asuint(asfloat(view_strides.Load<uint>((_4030 >> 2u) * 4 + 0)));
                                    uint _4093 = _4092 + _4086;
                                    uint _4105 = ((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4026)).Load<uint>((min(((_4093 < _4086) ? _4092 : _4093), 2147483584u) >> 2u) * 4 + 0))) + ((_3794 && (_3795 && (256u > _4050))) ? _4050 : 0u)) * 100u) + 48u;
                                    uint _4110 = asuint(asfloat(table_lists.Load<uint>((min((((_116 + 1088u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4118 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4110, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4119 = _4105 + _4118;
                                    uint _4122 = min(_4110, 999999u);
                                    _4137 = (_3794 && (_3795 && (1u == (1u & ((asuint(asfloat(heap_ByteAddressBuffer(_4069).Load<uint>((min(((_4066 < _4065) ? _4052 : _4066), 2147483584u) >> 2u) * 4 + 0))) >> 17u) & (asuint(asfloat(heap_ByteAddressBuffer(_4122).Load<uint>((min(((_4119 < _4118) ? _4105 : _4119), 2147483584u) >> 2u) * 4 + 0))) >> 3u)))))) ? 4294967295u : 0u;
                                    _4138 = 256u;
                                }
                                uint _5472;
                                if (_3794 && _3795)
                                {
                                    _5472 = _4137;
                                }
                                else
                                {
                                    uint _4141 = (_4138 * 68u) + 8u;
                                    uint _4146 = asuint(asfloat(table_lists.Load<uint>((_3719 >> 2u) * 4 + 0)));
                                    uint _4154 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4146, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4155 = _4141 + _4154;
                                    uint _4158 = min(_4146, 999999u);
                                    bool _4165 = 0.0f < asfloat(heap_ByteAddressBuffer(_4158).Load<uint>((min(((_4155 < _4154) ? _4141 : _4155), 2147483584u) >> 2u) * 4 + 0));
                                    _5472 = (_3794 ? (_3795 ? false : _4165) : _4165) ? 4294967295u : 0u;
                                }
                                _4169 = _5472;
                            }
                            else
                            {
                                _4169 = 0u;
                            }
                            _4172 = uint(4294967295u == _4169);
                        }
                        uint _4202;
                        if (0u != _4172)
                        {
                            uint _4183 = asuint(asfloat(table_lists.Load<uint>((min((((_96 + 352u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _4193 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4183, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _4194 = _400 * 4u;
                            uint _4195 = _4194 + _4193;
                            uint _4201;
                            heap_RWByteAddressBuffer(min(_4183, 999999u)).InterlockedAdd((min(((_4195 < _4193) ? _4194 : _4195), 2147483584u) >> 2u) * 4 + 0, 1u, _4201);
                            _4202 = _4172;
                        }
                        else
                        {
                            _4202 = 0u;
                        }
                        uint _4207 = asuint(asfloat(table_lists.Load<uint>((_121 >> 2u) * 4 + 0)));
                        uint _4208 = min(_4207, 999999u);
                        uint _4217 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4207, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _4218 = 1588u + _4217;
                        uint _4226 = 1592u + _4217;
                        uint _4234 = 1596u + _4217;
                        uint _4242 = 1600u + _4217;
                        float _4249 = asfloat(heap_ByteAddressBuffer(_4208).Load<uint>((min(((_4242 < _4217) ? 1600u : _4242), 2147483584u) >> 2u) * 4 + 0));
                        uint _4250 = 1680u + _4217;
                        float _4258 = asfloat(_2042);
                        float _4264 = mad(-0.25f, _3608, mad(_4258, _3608, _3605));
                        float _4265 = mad(-0.25f, _3609, mad(_4258, _3609, _3606));
                        float _4266 = mad(-0.25f, _3610, mad(_4258, _3610, _3607));
                        uint _4268 = asuint(mad(_4249, _4265, asfloat(heap_ByteAddressBuffer(_4208).Load<uint>((min(((_4226 < _4217) ? 1592u : _4226), 2147483584u) >> 2u) * 4 + 0))));
                        uint _4270 = asuint(mad(asfloat(heap_ByteAddressBuffer(_4208).Load<uint>((min(((_4250 < _4217) ? 1680u : _4250), 2147483584u) >> 2u) * 4 + 0)), _4266, asfloat(heap_ByteAddressBuffer(_4208).Load<uint>((min(((_4234 < _4217) ? 1596u : _4234), 2147483584u) >> 2u) * 4 + 0))));
                        uint _4272 = asuint(mad(_4249, _4264, asfloat(heap_ByteAddressBuffer(_4208).Load<uint>((min(((_4218 < _4217) ? 1588u : _4218), 2147483584u) >> 2u) * 4 + 0))));
                        heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_96 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min(((_400 << 6u) + _140), 134217727u)] = asfloat(_3534).xxxx;
                        uint _4292;
                        _4292 = 0u;
                        bool _5449;
                        uint _4290 = 0u;
                        uint _4294 = _4268;
                        uint _4296 = _4270;
                        uint _4298 = _4272;
                        float _4300;
                        float _4303;
                        float _4306;
                        uint _4309;
                        uint _4310;
                        uint _4311;
                        bool _4314;
                        for (;;)
                        {
                            _4300 = asfloat(_4298);
                            _4303 = asfloat(_4294);
                            _4306 = asfloat(_4296);
                            _4309 = 2147483647u & _4298;
                            _4310 = 2147483647u & _4294;
                            _4311 = 2147483647u & _4296;
                            _4314 = (abs(_4300) >= 1.0f) ? false : ((abs(_4303) >= 1.0f) ? false : (!(abs(_4306) >= 1.0f)));
                            uint _4342;
                            if (_4314)
                            {
                                _4342 = 0u;
                            }
                            else
                            {
                                uint _4319 = asuint(asfloat(table_lists.Load<uint>((_121 >> 2u) * 4 + 0)));
                                uint _4320 = min(_4319, 999999u);
                                uint _4329 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4319, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _4330 = 1840u + _4329;
                                _4342 = ((asuint(asfloat(heap_ByteAddressBuffer(_4320).Load<uint>((min(((_4330 < _4329) ? 1840u : _4330), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _4292) ? 4294967295u : 0u;
                            }
                            if (4294967295u == _4342)
                            {
                                uint _4293 = _4292 + 1u;
                                uint _4703 = _4293 << 4u;
                                uint _4704 = _4703 + 1588u;
                                uint _4705 = _4703 + 1680u;
                                uint _4710 = asuint(asfloat(table_lists.Load<uint>((_121 >> 2u) * 4 + 0)));
                                uint _4711 = min(_4710, 999999u);
                                uint _4720 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4710, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _4721 = _4704 + _4720;
                                uint _4729 = _4704 + 4u;
                                uint _4730 = _4729 + _4720;
                                uint _4738 = _4704 + 8u;
                                uint _4739 = _4738 + _4720;
                                uint _4747 = _4704 + 12u;
                                uint _4748 = _4747 + _4720;
                                float _4755 = asfloat(heap_ByteAddressBuffer(_4711).Load<uint>((min(((_4748 < _4720) ? _4747 : _4748), 2147483584u) >> 2u) * 4 + 0));
                                uint _4756 = _4705 + _4720;
                                uint _4291 = _4290 + 1u;
                                if (_4291 < 4096u)
                                {
                                    _4290 = _4291;
                                    _4292 = _4293;
                                    _4294 = asuint(mad(_4755, _4265, asfloat(heap_ByteAddressBuffer(_4711).Load<uint>((min(((_4730 < _4720) ? _4729 : _4730), 2147483584u) >> 2u) * 4 + 0))));
                                    _4296 = asuint(mad(asfloat(heap_ByteAddressBuffer(_4711).Load<uint>((min(((_4756 < _4720) ? _4705 : _4756), 2147483584u) >> 2u) * 4 + 0)), _4266, asfloat(heap_ByteAddressBuffer(_4711).Load<uint>((min(((_4739 < _4720) ? _4738 : _4739), 2147483584u) >> 2u) * 4 + 0))));
                                    _4298 = asuint(mad(_4755, _4264, asfloat(heap_ByteAddressBuffer(_4711).Load<uint>((min(((_4721 < _4720) ? _4704 : _4721), 2147483584u) >> 2u) * 4 + 0))));
                                    continue;
                                }
                                else
                                {
                                    _5449 = false;
                                    break;
                                }
                            }
                            else
                            {
                                _5449 = true;
                                break;
                            }
                        }
                        uint _5450;
                        uint _5452;
                        uint _5454;
                        bool _5773;
                        if (_5449)
                        {
                            float _4349 = (-0.0f) - _4258;
                            if (!((1.0f < asfloat(_4310)) || ((1.0f < asfloat(_4311)) || (1.0f < asfloat(_4309)))))
                            {
                                uint _4360 = asuint(asfloat(table_lists.Load<uint>((_121 >> 2u) * 4 + 0)));
                                uint _4361 = min(_4360, 999999u);
                                uint _4370 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4360, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _4371 = 1420u + _4370;
                                uint _4379 = asuint(asfloat(heap_ByteAddressBuffer(_4361).Load<uint>((min(((_4371 < _4370) ? 1420u : _4371), 2147483584u) >> 2u) * 4 + 0)));
                                uint _4380 = 1424u + _4370;
                                uint _4388 = asuint(asfloat(heap_ByteAddressBuffer(_4361).Load<uint>((min(((_4380 < _4370) ? 1424u : _4380), 2147483584u) >> 2u) * 4 + 0)));
                                float _4389 = mad(_4306, 0.5f, 0.5f);
                                float _4390 = mad(_4300, 0.5f, 0.5f);
                                float _4391 = float(_4388);
                                float _4392 = float(_4379);
                                float _4394 = _4391 * _4389;
                                float _4398 = ((_4391 == 0.0f) || (_4389 == 0.0f)) ? 0.0f : _4394;
                                float _4399 = mad(_4303, 0.5f, 0.5f);
                                uint _4401 = uint(int(mad(_4391, _4389, -0.5f)));
                                float _4403 = _4392 * _4399;
                                bool _4404 = _4392 == 0.0f;
                                float _4407 = (_4404 || (_4399 == 0.0f)) ? 0.0f : _4403;
                                uint _4408 = uint(int(mad(_4392, _4390, -0.5f)));
                                float _4409 = _4392 * _4390;
                                float _4412 = (_4404 || (_4390 == 0.0f)) ? 0.0f : _4409;
                                uint _4413 = uint(int(mad(_4392, _4399, -0.5f)));
                                uint _4619;
                                uint _4419;
                                uint _4421;
                                uint _4423;
                                uint _4425;
                                uint _4414 = 0u;
                                uint _4416 = 0u;
                                uint _4418 = 4294967295u;
                                uint _4420 = 4294967295u;
                                uint _4422 = 4294967295u;
                                uint _4424 = 0u;
                                bool _4427;
                                uint _4428;
                                bool _4429;
                                bool _4430;
                                bool _4432;
                                for (;;)
                                {
                                    _4427 = _4379 <= _4413;
                                    _4428 = (_4416 >> 2u) + _4408;
                                    _4429 = _4388 <= _4401;
                                    _4430 = _4379 <= _4428;
                                    _4432 = _4427 || (_4429 || _4430);
                                    uint _4488;
                                    uint _4489;
                                    uint _4490;
                                    uint _4491;
                                    if (_4432)
                                    {
                                        _4488 = _4418;
                                        _4489 = _4420;
                                        _4490 = _4422;
                                        _4491 = _4424;
                                    }
                                    else
                                    {
                                        uint _5468;
                                        uint _5469;
                                        uint _5470;
                                        uint _5471;
                                        if (int(4294967295u) < int((_4401 | _4428) | _4413))
                                        {
                                            float _4437 = 0.5f - _4407;
                                            float _4439 = 0.5f - _4412;
                                            float _4440 = 0.5f - _4398;
                                            float _4441 = _4437 + float(int(_4413));
                                            float _4443 = _4439 + float(int(_4428));
                                            float _4444 = _4441 * _4441;
                                            bool _4445 = _4441 == 0.0f;
                                            float _4447 = _4440 + float(int(_4401));
                                            float _4450 = rsqrt(mad(_4447, _4447, mad(_4443, _4443, _4445 ? 0.0f : _4444)));
                                            float _4451 = _4450 * _4441;
                                            bool _4452 = _4450 == 0.0f;
                                            float _4454 = (_4452 || _4445) ? 0.0f : _4451;
                                            float _4455 = _4450 * _4443;
                                            float _4459 = _4450 * _4447;
                                            float _4463 = (-0.0f) - _3609;
                                            float _4464 = _4463 * _4454;
                                            float _4469 = (-0.0f) - _3608;
                                            float _4471 = (-0.0f) - _3610;
                                            float _4473 = clamp(mad((_4452 || (_4447 == 0.0f)) ? 0.0f : _4459, _4471, mad(_4469, (_4452 || (_4443 == 0.0f)) ? 0.0f : _4455, ((_4463 == 0.0f) || (_4454 == 0.0f)) ? 0.0f : _4464)), 0.0f, 1.0f);
                                            uint _4474 = asuint(_4473);
                                            float _4475 = asfloat(_4424);
                                            bool _4476 = _4473 > _4475;
                                            _5468 = _4476 ? _4401 : _4418;
                                            _5469 = _4476 ? _4413 : _4420;
                                            _5470 = _4476 ? _4428 : _4422;
                                            _5471 = asuint((((_4474 | _4424) & 2147483647u) == 0u) ? asfloat(_4474 & _4424) : max(_4473, _4475));
                                        }
                                        else
                                        {
                                            _5468 = _4418;
                                            _5469 = _4420;
                                            _5470 = _4422;
                                            _5471 = _4424;
                                        }
                                        _4488 = _5468;
                                        _4489 = _5469;
                                        _4490 = _5470;
                                        _4491 = _5471;
                                    }
                                    uint _4492 = 1u + _4401;
                                    bool _4493 = _4388 <= _4492;
                                    uint _4551;
                                    uint _4552;
                                    uint _4553;
                                    uint _4554;
                                    if (_4427 || (_4430 || _4493))
                                    {
                                        _4551 = _4488;
                                        _4552 = _4489;
                                        _4553 = _4490;
                                        _4554 = _4491;
                                    }
                                    else
                                    {
                                        uint _5464;
                                        uint _5465;
                                        uint _5466;
                                        uint _5467;
                                        if (int(4294967295u) < int((_4492 | _4428) | _4413))
                                        {
                                            float _4500 = 0.5f - _4407;
                                            float _4502 = 0.5f - _4412;
                                            float _4503 = 0.5f - _4398;
                                            float _4504 = _4500 + float(int(_4413));
                                            float _4506 = _4502 + float(int(_4428));
                                            float _4507 = _4504 * _4504;
                                            bool _4508 = _4504 == 0.0f;
                                            float _4510 = _4503 + float(int(_4492));
                                            float _4513 = rsqrt(mad(_4510, _4510, mad(_4506, _4506, _4508 ? 0.0f : _4507)));
                                            float _4514 = _4513 * _4504;
                                            bool _4515 = _4513 == 0.0f;
                                            float _4517 = (_4515 || _4508) ? 0.0f : _4514;
                                            float _4518 = _4513 * _4506;
                                            float _4522 = _4513 * _4510;
                                            float _4526 = (-0.0f) - _3609;
                                            float _4527 = _4526 * _4517;
                                            float _4532 = (-0.0f) - _3608;
                                            float _4534 = (-0.0f) - _3610;
                                            float _4536 = clamp(mad((_4515 || (_4510 == 0.0f)) ? 0.0f : _4522, _4534, mad(_4532, (_4515 || (_4506 == 0.0f)) ? 0.0f : _4518, ((_4526 == 0.0f) || (_4517 == 0.0f)) ? 0.0f : _4527)), 0.0f, 1.0f);
                                            uint _4537 = asuint(_4536);
                                            float _4538 = asfloat(_4491);
                                            bool _4539 = _4536 > _4538;
                                            _5464 = _4539 ? _4492 : _4488;
                                            _5465 = _4539 ? _4413 : _4489;
                                            _5466 = _4539 ? _4428 : _4490;
                                            _5467 = asuint((((_4537 | _4491) & 2147483647u) == 0u) ? asfloat(_4537 & _4491) : max(_4536, _4538));
                                        }
                                        else
                                        {
                                            _5464 = _4488;
                                            _5465 = _4489;
                                            _5466 = _4490;
                                            _5467 = _4491;
                                        }
                                        _4551 = _5464;
                                        _4552 = _5465;
                                        _4553 = _5466;
                                        _4554 = _5467;
                                    }
                                    uint _4555 = 1u + _4413;
                                    bool _4557 = _4379 <= _4555;
                                    uint _4615;
                                    uint _4616;
                                    uint _4617;
                                    uint _4618;
                                    if (_4429 || (_4430 || _4557))
                                    {
                                        _4615 = _4551;
                                        _4616 = _4552;
                                        _4617 = _4553;
                                        _4618 = _4554;
                                    }
                                    else
                                    {
                                        uint _5460;
                                        uint _5461;
                                        uint _5462;
                                        uint _5463;
                                        if (int(4294967295u) < int((_4401 | _4428) | _4555))
                                        {
                                            float _4564 = 0.5f - _4407;
                                            float _4566 = 0.5f - _4412;
                                            float _4567 = 0.5f - _4398;
                                            float _4568 = _4564 + float(int(_4555));
                                            float _4570 = _4566 + float(int(_4428));
                                            float _4571 = _4568 * _4568;
                                            bool _4572 = _4568 == 0.0f;
                                            float _4574 = _4567 + float(int(_4401));
                                            float _4577 = rsqrt(mad(_4574, _4574, mad(_4570, _4570, _4572 ? 0.0f : _4571)));
                                            float _4578 = _4577 * _4568;
                                            bool _4579 = _4577 == 0.0f;
                                            float _4581 = (_4579 || _4572) ? 0.0f : _4578;
                                            float _4582 = _4577 * _4570;
                                            float _4586 = _4577 * _4574;
                                            float _4590 = (-0.0f) - _3609;
                                            float _4591 = _4590 * _4581;
                                            float _4596 = (-0.0f) - _3608;
                                            float _4598 = (-0.0f) - _3610;
                                            float _4600 = clamp(mad((_4579 || (_4574 == 0.0f)) ? 0.0f : _4586, _4598, mad(_4596, (_4579 || (_4570 == 0.0f)) ? 0.0f : _4582, ((_4590 == 0.0f) || (_4581 == 0.0f)) ? 0.0f : _4591)), 0.0f, 1.0f);
                                            uint _4601 = asuint(_4600);
                                            float _4602 = asfloat(_4554);
                                            bool _4603 = _4600 > _4602;
                                            _5460 = _4603 ? _4401 : _4551;
                                            _5461 = _4603 ? _4555 : _4552;
                                            _5462 = _4603 ? _4428 : _4553;
                                            _5463 = asuint((((_4601 | _4554) & 2147483647u) == 0u) ? asfloat(_4601 & _4554) : max(_4600, _4602));
                                        }
                                        else
                                        {
                                            _5460 = _4551;
                                            _5461 = _4552;
                                            _5462 = _4553;
                                            _5463 = _4554;
                                        }
                                        _4615 = _5460;
                                        _4616 = _5461;
                                        _4617 = _5462;
                                        _4618 = _5463;
                                    }
                                    _4619 = (_4416 + 1u) + 1u;
                                    if (_4430 || (_4493 || _4557))
                                    {
                                        _4419 = _4615;
                                        _4421 = _4616;
                                        _4423 = _4617;
                                        _4425 = _4618;
                                    }
                                    else
                                    {
                                        uint _5456;
                                        uint _5457;
                                        uint _5458;
                                        uint _5459;
                                        if (int(4294967295u) < int((_4492 | _4428) | _4555))
                                        {
                                            float _4626 = 0.5f - _4407;
                                            float _4628 = 0.5f - _4412;
                                            float _4629 = 0.5f - _4398;
                                            float _4630 = _4626 + float(int(_4555));
                                            float _4632 = _4628 + float(int(_4428));
                                            float _4633 = _4630 * _4630;
                                            bool _4634 = _4630 == 0.0f;
                                            float _4636 = _4629 + float(int(_4492));
                                            float _4639 = rsqrt(mad(_4636, _4636, mad(_4632, _4632, _4634 ? 0.0f : _4633)));
                                            float _4640 = _4639 * _4630;
                                            bool _4641 = _4639 == 0.0f;
                                            float _4643 = (_4641 || _4634) ? 0.0f : _4640;
                                            float _4644 = _4639 * _4632;
                                            float _4648 = _4639 * _4636;
                                            float _4652 = (-0.0f) - _3609;
                                            float _4653 = _4652 * _4643;
                                            float _4658 = (-0.0f) - _3608;
                                            float _4660 = (-0.0f) - _3610;
                                            float _4662 = clamp(mad((_4641 || (_4636 == 0.0f)) ? 0.0f : _4648, _4660, mad(_4658, (_4641 || (_4632 == 0.0f)) ? 0.0f : _4644, ((_4652 == 0.0f) || (_4643 == 0.0f)) ? 0.0f : _4653)), 0.0f, 1.0f);
                                            uint _4663 = asuint(_4662);
                                            float _4664 = asfloat(_4618);
                                            bool _4665 = _4662 > _4664;
                                            _5456 = _4665 ? _4492 : _4615;
                                            _5457 = _4665 ? _4555 : _4616;
                                            _5458 = _4665 ? _4428 : _4617;
                                            _5459 = asuint((((_4663 | _4618) & 2147483647u) == 0u) ? asfloat(_4663 & _4618) : max(_4662, _4664));
                                        }
                                        else
                                        {
                                            _5456 = _4615;
                                            _5457 = _4616;
                                            _5458 = _4617;
                                            _5459 = _4618;
                                        }
                                        _4419 = _5456;
                                        _4421 = _5457;
                                        _4423 = _5458;
                                        _4425 = _5459;
                                    }
                                    uint _4417 = (_4619 + 1u) + 1u;
                                    uint _4415 = _4414 + 1u;
                                    if ((_4417 == 8u) || (_4415 >= 4096u))
                                    {
                                        break;
                                    }
                                    else
                                    {
                                        _4414 = _4415;
                                        _4416 = _4417;
                                        _4418 = _4419;
                                        _4420 = _4421;
                                        _4422 = _4423;
                                        _4424 = _4425;
                                        continue;
                                    }
                                }
                                if (4294967295u != _4423)
                                {
                                    heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_453 >> 2u) * 4 + 0))), 999999u))[min((((_4419 + (((_4379 * uint(float(_4292))) * _4379) * _4388)) + (_4388 * _4421)) + ((_4388 * _4423) * _4379)), 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                                }
                            }
                            _5450 = 1u;
                            _5452 = asuint((3u == (7u & _3563)) ? _4349 : _4258);
                            _5454 = _4202;
                            _5773 = true;
                        }
                        else
                        {
                            _5450 = _491;
                            _5452 = _491;
                            _5454 = _491;
                            _5773 = false;
                        }
                        _5451 = _5450;
                        _5453 = _5452;
                        _5455 = _5454;
                        _5774 = _5773;
                    }
                    _4783 = _5451;
                    _4784 = _5453;
                    _4785 = _5455;
                    _5445 = _5774;
                }
                if (_5445)
                {
                    uint _4786 = WaveActiveSum(_4783);
                    if (!((_4786 != 0u) ? (!(firstbitlow(WaveActiveBallot(true).x) == countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)))) : true))
                    {
                        uint _4810 = asuint(asfloat(table_lists.Load<uint>((min((((_96 + 288u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _4820 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4810, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _4821 = _400 * 4u;
                        uint _4822 = _4821 + _4820;
                        uint _4828;
                        heap_RWByteAddressBuffer(min(_4810, 999999u)).InterlockedAdd((min(((_4822 < _4820) ? _4821 : _4822), 2147483584u) >> 2u) * 4 + 0, _4786, _4828);
                    }
                    float _4829 = asfloat(_2027);
                    float _4830 = 2047.0f * _4829;
                    float _4837 = asfloat(_2025);
                    float _4838 = 2047.0f * _4837;
                    uint _4852 = _2042 & 2147483647u;
                    uint _4853 = _4852 - 939524096u;
                    uint _4860 = ((_4853 + 4095u) + ((_4853 >> 13u) & 1u)) >> 13u;
                    uint _4867 = _4852 >> 23u;
                    uint _4868 = 126u - _4867;
                    uint _4871 = (_4868 > 31u) ? 31u : _4868;
                    uint _4876 = (_4867 == 0u) ? 0u : ((_4852 & 8388607u) | 8388608u);
                    uint _4877 = _4876 >> _4871;
                    uint _4878 = _4871 - 1u;
                    uint _4912 = (_400 << 6u) + _140;
                    uint _4922 = (((_400 & 127u) << 8u) >> 8u) * 10u;
                    uint _4930 = (_4912 << 1u) + _4912;
                    uint _4931 = 1u | _4922;
                    uint _4934 = (_400 >> 7u) * 10u;
                    uint _4935 = _4934 | 1u;
                    uint _4945 = min(asuint(asfloat(table_lists.Load<uint>((min((((_96 + 224u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u);
                    heap_RWBuffer_float4(_4945)[min(_4930, 134217727u)] = asfloat((((_2019 << 27u) | ((0u != _2020) ? 32768u : 0u)) | (uint((_4837 == 0.0f) ? 0.0f : _4838) << 16u)) | (32767u & ((_2042 & 4294901760u) | ((((_4852 > 2139095040u) ? (((_4852 >> 13u) & 1023u) | 32256u) : ((_4852 < 947912704u) ? (_4877 + (((_4876 >> _4878) & 1u) & (uint((_4876 & ((1u << _4878) - 1u)) != 0u) | (_4877 & 1u)))) : ((_4852 == 2139095040u) ? 31744u : ((_4860 >= 31744u) ? 31744u : _4860)))) | ((_2042 >> 16u) & 32768u)) & 65535u)))).xxxx;
                    heap_RWBuffer_float4(_4945)[min((1u + _4930), 134217727u)] = asfloat(((_2024 << 17u) | (130048u & (_2021 << 10u))) | (1023u & _2022)).xxxx;
                    float _4954 = asfloat(_4784);
                    heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_458 >> 2u) * 4 + 0))), 999999u))[uint2(_4931 + _158, _4935 + _160)] = float4(_4954, 0.0f, 0.0f, 0.0f);
                    heap_RWBuffer_float4(_4945)[min((2u + _4930), 134217727u)] = asfloat((((((0u != _2043) ? 2147483648u : 0u) | ((0u != _2026) ? 1073741824u : 0u)) | uint((_4829 == 0.0f) ? 0.0f : _4830)) | (268433408u & (_2023 << 11u))) | ((0u != _4785) ? 268435456u : 0u)).xxxx;
                    if (0u == _158)
                    {
                        heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_458 >> 2u) * 4 + 0))), 999999u))[uint2(_4922, _4935 + (7u - _160))] = float4(_4954, 0.0f, 0.0f, 0.0f);
                        if (0u == _160)
                        {
                            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_458 >> 2u) * 4 + 0))), 999999u))[uint2(8u + _4931, _4935 + 8u)] = float4(_4954, 0.0f, 0.0f, 0.0f);
                        }
                        if (7u == _160)
                        {
                            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_458 >> 2u) * 4 + 0))), 999999u))[uint2(8u + _4931, _4934)] = float4(_4954, 0.0f, 0.0f, 0.0f);
                        }
                    }
                    bool _5007 = 0u == _160;
                    if (_5007)
                    {
                        heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_458 >> 2u) * 4 + 0))), 999999u))[uint2((_158 ^ 7u) + _4931, _4934)] = float4(_4954, 0.0f, 0.0f, 0.0f);
                    }
                    if (7u == _158)
                    {
                        heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_458 >> 2u) * 4 + 0))), 999999u))[uint2(8u + _4931, _4935 + (7u - _160))] = float4(_4954, 0.0f, 0.0f, 0.0f);
                        if (7u == _160)
                        {
                            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_458 >> 2u) * 4 + 0))), 999999u))[uint2(_4922, _4934)] = float4(_4954, 0.0f, 0.0f, 0.0f);
                        }
                        if (_5007)
                        {
                            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_458 >> 2u) * 4 + 0))), 999999u))[uint2(_4922, _4935 + 8u)] = float4(_4954, 0.0f, 0.0f, 0.0f);
                        }
                    }
                    if (7u == _160)
                    {
                        heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_458 >> 2u) * 4 + 0))), 999999u))[uint2((_158 ^ 7u) + _4931, _4935 + 8u)] = float4(_4954, 0.0f, 0.0f, 0.0f);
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
